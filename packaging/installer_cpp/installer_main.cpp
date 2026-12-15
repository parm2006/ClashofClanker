#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "installer_core.h"

#include <windows.h>
#include <commctrl.h>
#include <knownfolders.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <shlwapi.h>
#include <shellapi.h>

#include <atomic>
#include <cstdlib>
#include <cwctype>
#include <string>
#include <thread>
#include <vector>

namespace {

constexpr int kIdIcon = 101;
constexpr int kIdTitle = 1001;
constexpr int kIdSubtitle = 1002;
constexpr int kIdSourceNote = 1003;
constexpr int kIdDirLabel = 1004;
constexpr int kIdDirEdit = 1005;
constexpr int kIdBrowseBtn = 1006;
constexpr int kIdPreserveNote = 1007;
constexpr int kIdDesktopCheck = 1008;
constexpr int kIdStartMenuCheck = 1009;
constexpr int kIdLaunchCheck = 1010;
constexpr int kIdProgress = 1011;
constexpr int kIdStatus = 1012;
constexpr int kIdInstallBtn = 1013;
constexpr int kIdCancelBtn = 1014;

constexpr UINT kMsgProgress = WM_APP + 1;
constexpr UINT kMsgFinished = WM_APP + 2;
constexpr UINT kMsgAutoStart = WM_APP + 3;

struct CliOptions {
    bool uninstall = false;
    bool checkUpdate = false;
    bool verifyOnly = false;
    bool updateMode = false;
    bool forceUpdate = false;
    bool relaunch = false;
    unsigned long targetPid = 0;
    std::wstring targetDir;
    std::wstring outFile;
};

struct ProgressPayload {
    int percent;
    std::wstring status;
};

struct FinishedPayload {
    bool success;
    bool cancelled;
    std::wstring version;
    std::wstring installDir;
    std::wstring error;
};

struct AppState {
    HINSTANCE hInstance = nullptr;
    HWND hwnd = nullptr;
    UINT dpi = 96;

    CliOptions cli;

    HFONT hFontTitle = nullptr;
    HFONT hFontBody = nullptr;
    HFONT hFontSmall = nullptr;
    HBRUSH hBrushBg = nullptr;

    HWND hTitle = nullptr;
    HWND hSubtitle = nullptr;
    HWND hSourceNote = nullptr;
    HWND hDirLabel = nullptr;
    HWND hDirEdit = nullptr;
    HWND hBrowseBtn = nullptr;
    HWND hPreserveNote = nullptr;
    HWND hDesktopCheck = nullptr;
    HWND hStartMenuCheck = nullptr;
    HWND hLaunchCheck = nullptr;
    HWND hProgress = nullptr;
    HWND hStatus = nullptr;
    HWND hInstallBtn = nullptr;
    HWND hCancelBtn = nullptr;

    std::atomic<bool> running{false};
    std::atomic<bool> cancelled{false};
    bool closeRequested = false;
    bool installCompleted = false;
    std::thread worker;
};

int ScaleDpi(int px, UINT dpi) {
    return MulDiv(px, static_cast<int>(dpi), 96);
}

std::wstring TrimPath(std::wstring p) {
    while (!p.empty() && (p.back() == L' ' || p.back() == L'\t')) {
        p.pop_back();
    }
    while (!p.empty() && (p.front() == L' ' || p.front() == L'\t')) {
        p.erase(p.begin());
    }
    while (p.size() > 3 && (p.back() == L'\\' || p.back() == L'/')) {
        p.pop_back();
    }
    return p;
}

std::wstring JoinPath(const std::wstring& a, const std::wstring& b) {
    if (a.empty()) {
        return b;
    }
    if (b.empty()) {
        return a;
    }
    if (a.back() == L'\\' || a.back() == L'/') {
        return a + b;
    }
    return a + L'\\' + b;
}

std::wstring GetKnownFolderPathString(REFKNOWNFOLDERID folderId) {
    PWSTR raw = nullptr;
    std::wstring out;
    if (SUCCEEDED(SHGetKnownFolderPath(folderId, KF_FLAG_DEFAULT, nullptr, &raw)) && raw) {
        out = raw;
        CoTaskMemFree(raw);
    }
    return out;
}

std::wstring ReadRegString(HKEY root, const wchar_t* subKey, const wchar_t* valueName) {
    HKEY hKey = nullptr;
    if (RegOpenKeyExW(root, subKey, 0, KEY_QUERY_VALUE, &hKey) != ERROR_SUCCESS) {
        return L"";
    }
    DWORD type = 0;
    DWORD cb = 0;
    if (RegQueryValueExW(hKey, valueName, nullptr, &type, nullptr, &cb) != ERROR_SUCCESS ||
        (type != REG_SZ && type != REG_EXPAND_SZ) || cb < sizeof(wchar_t)) {
        RegCloseKey(hKey);
        return L"";
    }
    std::wstring buf(cb / sizeof(wchar_t), L'\0');
    if (RegQueryValueExW(hKey, valueName, nullptr, &type,
                         reinterpret_cast<LPBYTE>(&buf[0]), &cb) != ERROR_SUCCESS) {
        RegCloseKey(hKey);
        return L"";
    }
    RegCloseKey(hKey);
    while (!buf.empty() && buf.back() == L'\0') {
        buf.pop_back();
    }
    return buf;
}

bool WriteRegString(HKEY hKey, const wchar_t* name, const std::wstring& value) {
    DWORD cb = static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t));
    return RegSetValueExW(hKey, name, 0, REG_SZ,
                          reinterpret_cast<const BYTE*>(value.c_str()), cb) == ERROR_SUCCESS;
}

bool WriteRegDword(HKEY hKey, const wchar_t* name, DWORD value) {
    return RegSetValueExW(hKey, name, 0, REG_DWORD,
                          reinterpret_cast<const BYTE*>(&value), sizeof(value)) == ERROR_SUCCESS;
}

std::wstring GetSelfExePath() {
    std::wstring buf(MAX_PATH, L'\0');
    for (;;) {
        DWORD len = GetModuleFileNameW(nullptr, &buf[0], static_cast<DWORD>(buf.size()));
        if (len == 0) {
            return L"";
        }
        if (len < buf.size() - 1) {
            buf.resize(len);
            return buf;
        }
        buf.resize(buf.size() * 2);
    }
}

std::wstring GetParentDir(const std::wstring& path) {
    size_t slash = path.find_last_of(L"\\/");
    if (slash == std::wstring::npos) {
        return L"";
    }
    return TrimPath(path.substr(0, slash));
}

bool FileExists(const std::wstring& path) {
    DWORD attr = GetFileAttributesW(path.c_str());
    return attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY) == 0;
}

std::wstring GetDefaultInstallDir() {
    std::wstring existing = ReadRegString(HKEY_CURRENT_USER, L"Software\\ClashOfClanker", L"InstallDir");
    if (!existing.empty()) {
        return TrimPath(existing);
    }
    std::wstring uninstLoc = ReadRegString(
        HKEY_CURRENT_USER,
        L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\ClashOfClanker",
        L"InstallLocation");
    if (!uninstLoc.empty()) {
        return TrimPath(uninstLoc);
    }
    std::wstring selfDir = GetParentDir(GetSelfExePath());
    if (!selfDir.empty() && FileExists(JoinPath(selfDir, L"ClashOfClanker.exe"))) {
        return selfDir;
    }
    std::wstring localAppData = GetKnownFolderPathString(FOLDERID_LocalAppData);
    if (!localAppData.empty()) {
        return JoinPath(localAppData, L"ClashOfClanker");
    }
    return L"C:\\ClashOfClanker";
}

bool CreateShortcutFile(const std::wstring& lnkPath,
                        const std::wstring& targetPath,
                        const std::wstring& args,
                        const std::wstring& workingDir,
                        const std::wstring& description,
                        std::wstring& outError) {
    IShellLinkW* pLink = nullptr;
    HRESULT hr = CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&pLink));
    if (FAILED(hr) || !pLink) {
        outError = L"Failed creating COM IShellLinkW instance.";
        return false;
    }

    pLink->SetPath(targetPath.c_str());
    if (!args.empty()) {
        pLink->SetArguments(args.c_str());
    }
    if (!workingDir.empty()) {
        pLink->SetWorkingDirectory(workingDir.c_str());
    }
    if (!description.empty()) {
        pLink->SetDescription(description.c_str());
    }
    pLink->SetIconLocation(targetPath.c_str(), 0);

    IPersistFile* pPersist = nullptr;
    hr = pLink->QueryInterface(IID_PPV_ARGS(&pPersist));
    if (FAILED(hr) || !pPersist) {
        pLink->Release();
        outError = L"Failed acquiring IPersistFile for shortcut.";
        return false;
    }

    hr = pPersist->Save(lnkPath.c_str(), TRUE);
    pPersist->Release();
    pLink->Release();
    if (FAILED(hr)) {
        outError = L"Failed saving shortcut \"" + lnkPath + L"\".";
        return false;
    }
    return true;
}

bool RegisterInstallationMetadata(const std::wstring& installDir,
                                  const std::wstring& version,
                                  const std::wstring& setupExePath,
                                  std::wstring& outError) {
    HKEY hAppKey = nullptr;
    LONG rc = RegCreateKeyExW(HKEY_CURRENT_USER, L"Software\\ClashOfClanker", 0, nullptr,
                              REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr, &hAppKey, nullptr);
    if (rc != ERROR_SUCCESS) {
        outError = L"Failed writing HKCU\\Software\\ClashOfClanker: " + coc_installer::FormatWin32Error(rc);
        return false;
    }
    WriteRegString(hAppKey, L"InstallDir", installDir);
    RegCloseKey(hAppKey);

    HKEY hUninstKey = nullptr;
    rc = RegCreateKeyExW(HKEY_CURRENT_USER,
                         L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\ClashOfClanker",
                         0, nullptr, REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr, &hUninstKey, nullptr);
    if (rc != ERROR_SUCCESS) {
        outError = L"Failed registering Windows Apps uninstaller entry: " + coc_installer::FormatWin32Error(rc);
        return false;
    }

    std::wstring displayIcon = JoinPath(installDir, L"ClashOfClanker.exe") + L",0";
    std::wstring uninstCmd = L"\"" + setupExePath + L"\" /uninstall";
    std::wstring cleanVer = version.empty() ? L"latest" : version;

    WriteRegString(hUninstKey, L"DisplayName", L"Clash of Clanker");
    WriteRegString(hUninstKey, L"DisplayVersion", cleanVer);
    WriteRegString(hUninstKey, L"Publisher", L"parm2006");
    WriteRegString(hUninstKey, L"InstallLocation", installDir);
    WriteRegString(hUninstKey, L"DisplayIcon", displayIcon);
    WriteRegString(hUninstKey, L"UninstallString", uninstCmd);
    WriteRegString(hUninstKey, L"URLInfoAbout", L"https://parm2006.github.io/ClashofClanker/");
    WriteRegDword(hUninstKey, L"NoModify", 1);
    WriteRegDword(hUninstKey, L"NoRepair", 1);
    RegCloseKey(hUninstKey);
    return true;
}

bool DeleteDirectoryRecursive(const std::wstring& dirPath) {
    DWORD attr = GetFileAttributesW(dirPath.c_str());
    if (attr == INVALID_FILE_ATTRIBUTES) {
        return true;
    }
    if ((attr & FILE_ATTRIBUTE_DIRECTORY) == 0) {
        SetFileAttributesW(dirPath.c_str(), FILE_ATTRIBUTE_NORMAL);
        return DeleteFileW(dirPath.c_str()) != FALSE;
    }

    std::wstring pattern = JoinPath(dirPath, L"*");
    WIN32_FIND_DATAW fd{};
    HANDLE hFind = FindFirstFileW(pattern.c_str(), &fd);
    if (hFind != INVALID_HANDLE_VALUE) {
        do {
            if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) {
                continue;
            }
            std::wstring child = JoinPath(dirPath, fd.cFileName);
            if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
                DeleteDirectoryRecursive(child);
            } else {
                SetFileAttributesW(child.c_str(), FILE_ATTRIBUTE_NORMAL);
                DeleteFileW(child.c_str());
            }
        } while (FindNextFileW(hFind, &fd));
        FindClose(hFind);
    }

    return RemoveDirectoryW(dirPath.c_str()) != FALSE;
}

void WriteStdoutIfAttached(const std::string& utf8Text) {
    HANDLE hOut = GetStdHandle(STD_OUTPUT_HANDLE);
    if (hOut == nullptr || hOut == INVALID_HANDLE_VALUE) {
        return;
    }
    DWORD fileType = GetFileType(hOut);
    if (fileType == FILE_TYPE_UNKNOWN) {
        return;
    }
    DWORD written = 0;
    WriteFile(hOut, utf8Text.data(), static_cast<DWORD>(utf8Text.size()), &written, nullptr);
}

int RunCheckUpdateMode(const CliOptions& cli) {
    std::wstring version;
    std::wstring err;
    bool ok = coc_installer::ResolveLatestStableVersion(version, nullptr, err);

    std::string outPayload;
    if (ok) {
        std::string verUtf8;
        coc_installer::WideToUtf8(version, verUtf8);
        outPayload = "ok=1\nversion=" + verUtf8 + "\n";
    } else {
        std::string errUtf8;
        coc_installer::WideToUtf8(err, errUtf8);
        for (char& ch : errUtf8) {
            if (ch == '\r' || ch == '\n') {
                ch = ' ';
            }
        }
        outPayload = "ok=0\nerror=" + errUtf8 + "\n";
    }

    WriteStdoutIfAttached(outPayload);

    if (!cli.outFile.empty()) {
        std::wstring writeErr;
        if (!coc_installer::WriteUtf8FileAtomic(cli.outFile, outPayload, writeErr)) {
            return 1;
        }
    }
    return ok ? 0 : 1;
}

int RunVerifyOnlyMode() {
    std::vector<uint8_t> pkgBytes;
    std::wstring version;
    std::wstring err;
    if (!coc_installer::DownloadAndVerifyLatestRelease(pkgBytes, version, nullptr, nullptr, err)) {
        std::string errUtf8;
        coc_installer::WideToUtf8(err, errUtf8);
        WriteStdoutIfAttached("VERIFY_FAIL: " + errUtf8 + "\n");
        return 1;
    }
    if (!coc_installer::ValidatePackageArchive(pkgBytes.data(), pkgBytes.size(), err)) {
        std::string errUtf8;
        coc_installer::WideToUtf8(err, errUtf8);
        WriteStdoutIfAttached("VERIFY_FAIL: " + errUtf8 + "\n");
        return 1;
    }
    std::string verUtf8;
    coc_installer::WideToUtf8(version, verUtf8);
    WriteStdoutIfAttached("VERIFY_OK version=" + verUtf8 + " bytes=" + std::to_string(pkgBytes.size()) + "\n");
    return 0;
}

int RunUninstallMode() {
    std::wstring installDir = ReadRegString(HKEY_CURRENT_USER, L"Software\\ClashOfClanker", L"InstallDir");
    if (installDir.empty()) {
        installDir = ReadRegString(
            HKEY_CURRENT_USER,
            L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\ClashOfClanker",
            L"InstallLocation");
    }
    std::wstring selfExe = GetSelfExePath();
    if (installDir.empty() && !selfExe.empty()) {
        std::wstring candidate = GetParentDir(selfExe);
        if (!candidate.empty() && FileExists(JoinPath(candidate, L"ClashOfClanker.exe"))) {
            installDir = candidate;
        }
    }
    installDir = TrimPath(installDir);
    if (installDir.empty()) {
        MessageBoxW(nullptr,
                    L"Could not locate an existing Clash of Clanker installation folder.",
                    L"Uninstall Clash of Clanker",
                    MB_OK | MB_ICONINFORMATION);
        return 0;
    }

    std::wstring confirmMsg = L"Uninstall Clash of Clanker from:\n" + installDir +
                              L"\n\nYour config.ini calibration and settings will be preserved.";
    if (MessageBoxW(nullptr, confirmMsg.c_str(), L"Uninstall Clash of Clanker",
                    MB_YESNO | MB_ICONQUESTION) != IDYES) {
        return 0;
    }

    std::wstring stopErr;
    if (!coc_installer::StopRunningAppInDir(installDir, 0, stopErr)) {
        MessageBoxW(nullptr, stopErr.c_str(), L"Uninstall Clash of Clanker", MB_OK | MB_ICONWARNING);
        return 1;
    }

    std::wstring mainExe = JoinPath(installDir, L"ClashOfClanker.exe");
    if (FileExists(mainExe) && !DeleteFileW(mainExe.c_str())) {
        DWORD err = GetLastError();
        if (err == ERROR_SHARING_VIOLATION || err == ERROR_ACCESS_DENIED) {
            MessageBoxW(nullptr,
                        L"ClashOfClanker.exe is currently running. Please close Clash of Clanker and run Uninstall again.",
                        L"Uninstall Clash of Clanker",
                        MB_OK | MB_ICONWARNING);
            return 1;
        }
    }

    std::wstring desktop = GetKnownFolderPathString(FOLDERID_Desktop);
    if (!desktop.empty()) {
        DeleteFileW(JoinPath(desktop, L"Clash of Clanker.lnk").c_str());
    }
    std::wstring programs = GetKnownFolderPathString(FOLDERID_Programs);
    if (!programs.empty()) {
        DeleteDirectoryRecursive(JoinPath(programs, L"Clash of Clanker"));
    }

    DeleteDirectoryRecursive(JoinPath(installDir, L"bin"));
    DeleteDirectoryRecursive(JoinPath(installDir, L"OCRimages"));
    DeleteDirectoryRecursive(JoinPath(installDir, L"pinch_test"));
    DeleteFileW(JoinPath(installDir, L"ClashOfClankerVisualizer.exe").c_str());
    DeleteFileW(JoinPath(installDir, L"LICENSE").c_str());

    std::wstring legacyUninstall = JoinPath(installDir, L"Uninstall.exe");
    if (!coc_installer::IsSamePathIgnoreCase(selfExe, legacyUninstall)) {
        DeleteFileW(legacyUninstall.c_str());
    }
    std::wstring bundledSetup = JoinPath(installDir, L"ClashOfClankerSetup.exe");
    if (!coc_installer::IsSamePathIgnoreCase(selfExe, bundledSetup)) {
        DeleteFileW(bundledSetup.c_str());
    }

    RegDeleteKeyW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\ClashOfClanker");
    RegDeleteKeyW(HKEY_CURRENT_USER, L"Software\\ClashOfClanker");

    // Attempt to remove folder; fails harmlessly when config.ini or running setup binary remains.
    RemoveDirectoryW(installDir.c_str());

    std::wstring doneMsg = L"Clash of Clanker has been uninstalled.\n\nIf you had a saved config.ini in \"" +
                           installDir + L"\", it was left intact.";
    MessageBoxW(nullptr, doneMsg.c_str(), L"Uninstall Clash of Clanker", MB_OK | MB_ICONINFORMATION);
    return 0;
}

void PostProgress(HWND hwnd, int percent, const std::wstring& status) {
    auto* payload = new ProgressPayload{percent, status};
    if (!PostMessageW(hwnd, kMsgProgress, 0, reinterpret_cast<LPARAM>(payload))) {
        delete payload;
    }
}

void SetControlsEnabled(AppState* state, bool enabled) {
    if (state->cli.updateMode) {
        EnableWindow(state->hDirEdit, FALSE);
        EnableWindow(state->hBrowseBtn, FALSE);
        EnableWindow(state->hDesktopCheck, FALSE);
        EnableWindow(state->hStartMenuCheck, FALSE);
        EnableWindow(state->hLaunchCheck, FALSE);
        EnableWindow(state->hInstallBtn, enabled ? TRUE : FALSE);
        return;
    }
    EnableWindow(state->hDirEdit, enabled ? TRUE : FALSE);
    EnableWindow(state->hBrowseBtn, enabled ? TRUE : FALSE);
    EnableWindow(state->hDesktopCheck, enabled ? TRUE : FALSE);
    EnableWindow(state->hStartMenuCheck, enabled ? TRUE : FALSE);
    EnableWindow(state->hLaunchCheck, enabled ? TRUE : FALSE);
    EnableWindow(state->hInstallBtn, enabled ? TRUE : FALSE);
}

std::wstring GetWindowTextString(HWND hCtrl) {
    int len = GetWindowTextLengthW(hCtrl);
    if (len <= 0) {
        return L"";
    }
    std::wstring text(static_cast<size_t>(len) + 1, L'\0');
    int copied = GetWindowTextW(hCtrl, &text[0], len + 1);
    text.resize(copied > 0 ? static_cast<size_t>(copied) : 0);
    return text;
}

void BrowseForInstallDir(AppState* state) {
    IFileOpenDialog* pDialog = nullptr;
    HRESULT hr = CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&pDialog));
    if (FAILED(hr) || !pDialog) {
        return;
    }
    DWORD options = 0;
    if (SUCCEEDED(pDialog->GetOptions(&options))) {
        pDialog->SetOptions(options | FOS_PICKFOLDERS | FOS_PATHMUSTEXIST);
    }
    pDialog->SetTitle(L"Choose Clash of Clanker Installation Folder");
    if (SUCCEEDED(pDialog->Show(state->hwnd))) {
        IShellItem* pItem = nullptr;
        if (SUCCEEDED(pDialog->GetResult(&pItem)) && pItem) {
            PWSTR path = nullptr;
            if (SUCCEEDED(pItem->GetDisplayName(SIGDN_FILESYSPATH, &path)) && path) {
                std::wstring chosen(path);
                CoTaskMemFree(path);
                const std::wstring leaf = L"ClashOfClanker";
                if (chosen.size() < leaf.size() ||
                    _wcsicmp(chosen.c_str() + chosen.size() - leaf.size(), leaf.c_str()) != 0) {
                    chosen = JoinPath(TrimPath(chosen), leaf);
                }
                SetWindowTextW(state->hDirEdit, chosen.c_str());
            }
            pItem->Release();
        }
    }
    pDialog->Release();
}

void StartInstallWorker(AppState* state) {
    if (state->running.load()) {
        return;
    }

    std::wstring installDir = TrimPath(GetWindowTextString(state->hDirEdit));
    if (installDir.empty()) {
        MessageBoxW(state->hwnd, L"Please enter a valid installation folder.",
                    L"Clash of Clanker Setup", MB_OK | MB_ICONWARNING);
        return;
    }

    bool createDesktop = !state->cli.updateMode &&
                         (SendMessageW(state->hDesktopCheck, BM_GETCHECK, 0, 0) == BST_CHECKED);
    bool createStartMenu = !state->cli.updateMode &&
                           (SendMessageW(state->hStartMenuCheck, BM_GETCHECK, 0, 0) == BST_CHECKED);
    unsigned long targetPid = state->cli.targetPid;

    state->cancelled.store(false);
    state->running.store(true);
    state->installCompleted = false;
    SetControlsEnabled(state, false);
    SendMessageW(state->hProgress, PBM_SETPOS, 2, 0);
    SetWindowTextW(state->hStatus, L"Connecting to GitHub Releases...");

    if (state->worker.joinable()) {
        state->worker.join();
    }

    HWND hwnd = state->hwnd;
    state->worker = std::thread([state, hwnd, installDir, createDesktop, createStartMenu, targetPid]() {
        HRESULT comHr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);

        auto* result = new FinishedPayload{};
        result->installDir = installDir;

        auto progressCb = [hwnd](uint64_t done, uint64_t total, const std::wstring& msg) {
            int pct = (total > 0) ? static_cast<int>((done * 100) / total) : static_cast<int>(done);
            if (pct < 0) pct = 0;
            if (pct > 100) pct = 100;
            PostProgress(hwnd, pct, msg);
        };

        std::vector<uint8_t> pkgBytes;
        std::wstring version;
        std::wstring err;
        std::wstring selfExe = GetSelfExePath();

        // Always download and SHA-256 verify BEFORE stopping the running bot process.
        bool ok = coc_installer::DownloadAndVerifyLatestRelease(
            pkgBytes, version, progressCb, &state->cancelled, err);

        if (ok) {
            PostProgress(hwnd, 79, L"Closing running Clash of Clanker processes...");
            ok = coc_installer::StopRunningAppInDir(installDir, targetPid, err);
        }

        if (ok) {
            ok = coc_installer::ExtractPackageToDir(
                pkgBytes.data(), pkgBytes.size(), installDir, selfExe, progressCb, &state->cancelled, err);
            pkgBytes.clear();
            pkgBytes.shrink_to_fit();
        }

        if (ok) {
            PostProgress(hwnd, 98, L"Finalizing installation and shortcuts...");
            std::wstring bundledSetup = JoinPath(installDir, L"ClashOfClankerSetup.exe");
            if (!FileExists(bundledSetup) && !selfExe.empty() &&
                !coc_installer::IsSamePathIgnoreCase(selfExe, bundledSetup)) {
                CopyFileW(selfExe.c_str(), bundledSetup.c_str(), FALSE);
            }

            std::wstring legacyUninstall = JoinPath(installDir, L"Uninstall.exe");
            if (!coc_installer::IsSamePathIgnoreCase(selfExe, legacyUninstall) && FileExists(legacyUninstall)) {
                DeleteFileW(legacyUninstall.c_str());
            }

            std::wstring mainExe = JoinPath(installDir, L"ClashOfClanker.exe");
            std::wstring metaErr;
            if (!RegisterInstallationMetadata(installDir, version, bundledSetup, metaErr)) {
                ok = false;
                err = metaErr;
            }

            if (ok && createDesktop) {
                std::wstring desktop = GetKnownFolderPathString(FOLDERID_Desktop);
                if (!desktop.empty()) {
                    std::wstring linkErr;
                    CreateShortcutFile(JoinPath(desktop, L"Clash of Clanker.lnk"),
                                       mainExe, L"", installDir,
                                       L"Clash of Clanker — Background ADB Bot", linkErr);
                }
            }

            if (ok && createStartMenu) {
                std::wstring programs = GetKnownFolderPathString(FOLDERID_Programs);
                if (!programs.empty()) {
                    std::wstring menuDir = JoinPath(programs, L"Clash of Clanker");
                    std::wstring dirErr;
                    if (coc_installer::EnsureDirectories(menuDir, dirErr)) {
                        std::wstring linkErr;
                        CreateShortcutFile(JoinPath(menuDir, L"Clash of Clanker.lnk"),
                                           mainExe, L"", installDir,
                                           L"Clash of Clanker — Background ADB Bot", linkErr);
                        CreateShortcutFile(JoinPath(menuDir, L"Uninstall Clash of Clanker.lnk"),
                                           bundledSetup, L"/uninstall", installDir,
                                           L"Uninstall Clash of Clanker", linkErr);
                    }
                }
            }
        }

        if (SUCCEEDED(comHr)) {
            CoUninitialize();
        }

        result->success = ok;
        result->cancelled = state->cancelled.load();
        result->version = version;
        result->error = err;

        if (!PostMessageW(hwnd, kMsgFinished, 0, reinterpret_cast<LPARAM>(result))) {
            delete result;
        }
    });
}

void CreateGuiControls(HWND hwnd, AppState* state) {
    state->dpi = GetDpiForWindow(hwnd);
    if (state->dpi == 0) {
        state->dpi = 96;
    }
    auto s = [state](int px) { return ScaleDpi(px, state->dpi); };

    state->hFontTitle = CreateFontW(
        -MulDiv(14, static_cast<int>(state->dpi), 72), 0, 0, 0, FW_SEMIBOLD,
        FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
        CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
    state->hFontBody = CreateFontW(
        -MulDiv(9, static_cast<int>(state->dpi), 72), 0, 0, 0, FW_NORMAL,
        FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
        CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
    state->hFontSmall = CreateFontW(
        -MulDiv(8, static_cast<int>(state->dpi), 72), 0, 0, 0, FW_NORMAL,
        FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
        CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
    state->hBrushBg = GetSysColorBrush(COLOR_BTNFACE);

    const int margin = s(22);
    const int contentW = s(496);
    int y = s(18);

    const wchar_t* titleText = state->cli.updateMode ? L"Clash of Clanker Updater" : L"Clash of Clanker Setup";
    const wchar_t* subtitleText = state->cli.updateMode
        ? L"Downloads, SHA-256 verifies, stops the running bot, updates, and relaunches."
        : L"Downloads, SHA-256 verifies, and installs the latest release from GitHub.";

    state->hTitle = CreateWindowExW(
        0, L"STATIC", titleText,
        WS_CHILD | WS_VISIBLE | SS_LEFT,
        margin, y, contentW, s(26), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdTitle)), state->hInstance, nullptr);
    SendMessageW(state->hTitle, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontTitle), TRUE);
    y += s(30);

    state->hSubtitle = CreateWindowExW(
        0, L"STATIC", subtitleText,
        WS_CHILD | WS_VISIBLE | SS_LEFT,
        margin, y, contentW, s(20), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdSubtitle)), state->hInstance, nullptr);
    SendMessageW(state->hSubtitle, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);
    y += s(20);

    state->hSourceNote = CreateWindowExW(
        0, L"STATIC", L"Source: https://github.com/parm2006/ClashofClanker",
        WS_CHILD | WS_VISIBLE | SS_LEFT,
        margin, y, contentW, s(18), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdSourceNote)), state->hInstance, nullptr);
    SendMessageW(state->hSourceNote, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontSmall), TRUE);
    y += s(28);

    state->hDirLabel = CreateWindowExW(
        0, L"STATIC", L"Installation Folder:",
        WS_CHILD | WS_VISIBLE | SS_LEFT,
        margin, y, contentW, s(18), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdDirLabel)), state->hInstance, nullptr);
    SendMessageW(state->hDirLabel, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);
    y += s(22);

    const int browseW = s(92);
    const int editW = contentW - browseW - s(8);
    std::wstring defaultDir = state->cli.targetDir.empty()
        ? GetDefaultInstallDir()
        : TrimPath(state->cli.targetDir);

    state->hDirEdit = CreateWindowExW(
        WS_EX_CLIENTEDGE, L"EDIT", defaultDir.c_str(),
        WS_CHILD | WS_VISIBLE | WS_TABSTOP | ES_AUTOHSCROLL,
        margin, y, editW, s(26), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdDirEdit)), state->hInstance, nullptr);
    SendMessageW(state->hDirEdit, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);

    state->hBrowseBtn = CreateWindowExW(
        0, L"BUTTON", L"Browse...",
        WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
        margin + editW + s(8), y, browseW, s(26), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdBrowseBtn)), state->hInstance, nullptr);
    SendMessageW(state->hBrowseBtn, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);
    y += s(30);

    state->hPreserveNote = CreateWindowExW(
        0, L"STATIC",
        L"Existing config.ini calibration and settings are automatically preserved.",
        WS_CHILD | WS_VISIBLE | SS_LEFT,
        margin, y, contentW, s(18), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdPreserveNote)), state->hInstance, nullptr);
    SendMessageW(state->hPreserveNote, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontSmall), TRUE);
    y += s(26);

    state->hDesktopCheck = CreateWindowExW(
        0, L"BUTTON", L"Create Desktop shortcut",
        WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_AUTOCHECKBOX,
        margin, y, s(240), s(20), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdDesktopCheck)), state->hInstance, nullptr);
    SendMessageW(state->hDesktopCheck, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);
    SendMessageW(state->hDesktopCheck, BM_SETCHECK, state->cli.updateMode ? BST_UNCHECKED : BST_CHECKED, 0);

    state->hStartMenuCheck = CreateWindowExW(
        0, L"BUTTON", L"Create Start Menu shortcuts",
        WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_AUTOCHECKBOX,
        margin + s(248), y, s(240), s(20), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdStartMenuCheck)), state->hInstance, nullptr);
    SendMessageW(state->hStartMenuCheck, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);
    SendMessageW(state->hStartMenuCheck, BM_SETCHECK, state->cli.updateMode ? BST_UNCHECKED : BST_CHECKED, 0);
    y += s(24);

    state->hLaunchCheck = CreateWindowExW(
        0, L"BUTTON", L"Launch Clash of Clanker after installation",
        WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_AUTOCHECKBOX,
        margin, y, contentW, s(20), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdLaunchCheck)), state->hInstance, nullptr);
    SendMessageW(state->hLaunchCheck, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);
    SendMessageW(state->hLaunchCheck, BM_SETCHECK, BST_CHECKED, 0);
    y += s(30);

    state->hProgress = CreateWindowExW(
        0, PROGRESS_CLASSW, nullptr,
        WS_CHILD | WS_VISIBLE | PBS_SMOOTH,
        margin, y, contentW, s(20), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdProgress)), state->hInstance, nullptr);
    SendMessageW(state->hProgress, PBM_SETRANGE, 0, MAKELPARAM(0, 100));
    SendMessageW(state->hProgress, PBM_SETPOS, 0, 0);
    y += s(26);

    state->hStatus = CreateWindowExW(
        0, L"STATIC", L"Ready. Click Install / Update to begin.",
        WS_CHILD | WS_VISIBLE | SS_LEFT | SS_ENDELLIPSIS,
        margin, y, contentW, s(18), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdStatus)), state->hInstance, nullptr);
    SendMessageW(state->hStatus, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);
    y += s(30);

    const int installW = s(132);
    const int cancelW = s(92);
    state->hCancelBtn = CreateWindowExW(
        0, L"BUTTON", L"Cancel",
        WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_PUSHBUTTON,
        margin + contentW - cancelW, y, cancelW, s(30), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdCancelBtn)), state->hInstance, nullptr);
    SendMessageW(state->hCancelBtn, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);

    state->hInstallBtn = CreateWindowExW(
        0, L"BUTTON", L"Install / Update",
        WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_DEFPUSHBUTTON,
        margin + contentW - cancelW - s(8) - installW, y, installW, s(30), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdInstallBtn)), state->hInstance, nullptr);
    SendMessageW(state->hInstallBtn, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);

    if (state->cli.updateMode) {
        SetControlsEnabled(state, false);
        PostMessageW(hwnd, kMsgAutoStart, 0, 0);
    }
}

LRESULT CALLBACK MainWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    auto* state = reinterpret_cast<AppState*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));

    switch (msg) {
        case WM_NCCREATE: {
            auto* cs = reinterpret_cast<CREATESTRUCTW*>(lParam);
            SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(cs->lpCreateParams));
            return DefWindowProcW(hwnd, msg, wParam, lParam);
        }

        case WM_CREATE:
            CreateGuiControls(hwnd, state);
            return 0;

        case kMsgAutoStart:
            if (state && !state->running.load() && !state->installCompleted) {
                StartInstallWorker(state);
            }
            return 0;

        case WM_CTLCOLORSTATIC: {
            if (!state) {
                break;
            }
            HDC hdc = reinterpret_cast<HDC>(wParam);
            HWND hCtrl = reinterpret_cast<HWND>(lParam);
            SetBkColor(hdc, GetSysColor(COLOR_BTNFACE));
            if (hCtrl == state->hSourceNote || hCtrl == state->hPreserveNote) {
                SetTextColor(hdc, RGB(85, 92, 88));
            } else {
                SetTextColor(hdc, GetSysColor(COLOR_WINDOWTEXT));
            }
            return reinterpret_cast<LRESULT>(state->hBrushBg);
        }

        case WM_COMMAND: {
            if (!state) {
                break;
            }
            int id = LOWORD(wParam);
            if (id == kIdBrowseBtn && !state->running.load() && !state->cli.updateMode) {
                BrowseForInstallDir(state);
                return 0;
            }
            if ((id == kIdInstallBtn || id == IDOK) && !state->running.load() && !state->installCompleted) {
                StartInstallWorker(state);
                return 0;
            }
            if (id == kIdCancelBtn || id == IDCANCEL) {
                if (state->running.load()) {
                    state->cancelled.store(true);
                    EnableWindow(state->hCancelBtn, FALSE);
                    SetWindowTextW(state->hStatus, L"Cancelling...");
                } else {
                    DestroyWindow(hwnd);
                }
                return 0;
            }
            break;
        }

        case kMsgProgress: {
            auto* payload = reinterpret_cast<ProgressPayload*>(lParam);
            if (state && payload) {
                SendMessageW(state->hProgress, PBM_SETPOS, payload->percent, 0);
                if (!state->cancelled.load()) {
                    SetWindowTextW(state->hStatus, payload->status.c_str());
                }
            }
            delete payload;
            return 0;
        }

        case kMsgFinished: {
            auto* payload = reinterpret_cast<FinishedPayload*>(lParam);
            if (!state || !payload) {
                delete payload;
                return 0;
            }
            if (state->worker.joinable()) {
                state->worker.join();
            }
            state->running.store(false);

            if (state->closeRequested) {
                delete payload;
                DestroyWindow(hwnd);
                return 0;
            }

            if (payload->success) {
                state->installCompleted = true;
                SendMessageW(state->hProgress, PBM_SETPOS, 100, 0);
                std::wstring verLabel = payload->version.empty() ? L"latest" : (L"v" + payload->version);
                std::wstring doneStatus = L"Installed Clash of Clanker (" + verLabel + L") cleanly.";
                SetWindowTextW(state->hStatus, doneStatus.c_str());
                EnableWindow(state->hCancelBtn, TRUE);
                SetWindowTextW(state->hCancelBtn, L"Close");

                bool launchChecked = state->cli.updateMode ? state->cli.relaunch
                    : (SendMessageW(state->hLaunchCheck, BM_GETCHECK, 0, 0) == BST_CHECKED);
                if (launchChecked) {
                    std::wstring exePath = JoinPath(payload->installDir, L"ClashOfClanker.exe");
                    ShellExecuteW(hwnd, L"open", exePath.c_str(), nullptr,
                                  payload->installDir.c_str(), SW_SHOWNORMAL);
                    delete payload;
                    DestroyWindow(hwnd);
                    return 0;
                }

                std::wstring msgText = L"Clash of Clanker (" + verLabel + L") was installed to:\n" +
                                       payload->installDir;
                MessageBoxW(hwnd, msgText.c_str(), L"Clash of Clanker Setup",
                            MB_OK | MB_ICONINFORMATION);
                delete payload;
                return 0;
            }

            SendMessageW(state->hProgress, PBM_SETPOS, 0, 0);
            if (!state->cli.updateMode) {
                SetControlsEnabled(state, true);
            } else {
                EnableWindow(state->hInstallBtn, TRUE);
            }
            EnableWindow(state->hCancelBtn, TRUE);
            if (payload->cancelled) {
                SetWindowTextW(state->hStatus, L"Cancelled. Click Install / Update to retry.");
                if (state->cli.updateMode) {
                    delete payload;
                    DestroyWindow(hwnd);
                    return 0;
                }
            } else {
                SetWindowTextW(state->hStatus, L"Update / installation failed.");
                MessageBoxW(hwnd, payload->error.c_str(),
                            state->cli.updateMode ? L"Clash of Clanker Updater" : L"Clash of Clanker Setup",
                            MB_OK | MB_ICONERROR);
            }
            delete payload;
            return 0;
        }

        case WM_CLOSE:
            if (state && state->running.load()) {
                state->closeRequested = true;
                state->cancelled.store(true);
                EnableWindow(state->hCancelBtn, FALSE);
                SetWindowTextW(state->hStatus, L"Cancelling...");
                return 0;
            }
            DestroyWindow(hwnd);
            return 0;

        case WM_DESTROY:
            if (state) {
                if (state->worker.joinable()) {
                    state->cancelled.store(true);
                    state->worker.join();
                }
                if (state->hFontTitle) DeleteObject(state->hFontTitle);
                if (state->hFontBody) DeleteObject(state->hFontBody);
                if (state->hFontSmall) DeleteObject(state->hFontSmall);
            }
            PostQuitMessage(0);
            return 0;

        default:
            break;
    }

    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

CliOptions ParseCommandLine() {
    CliOptions cli;
    int argc = 0;
    LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!argv) {
        return cli;
    }

    for (int i = 1; i < argc; ++i) {
        const wchar_t* arg = argv[i];
        if (_wcsicmp(arg, L"/uninstall") == 0 ||
            _wcsicmp(arg, L"-uninstall") == 0 ||
            _wcsicmp(arg, L"--uninstall") == 0) {
            cli.uninstall = true;
        } else if (_wcsicmp(arg, L"--check-update") == 0) {
            cli.checkUpdate = true;
        } else if (_wcsicmp(arg, L"--verify-only") == 0) {
            cli.verifyOnly = true;
        } else if (_wcsicmp(arg, L"--update") == 0) {
            cli.updateMode = true;
            cli.relaunch = true;
        } else if (_wcsicmp(arg, L"--force-update") == 0) {
            cli.updateMode = true;
            cli.forceUpdate = true;
            cli.relaunch = true;
        } else if (_wcsicmp(arg, L"--relaunch") == 0) {
            cli.relaunch = true;
        } else if (_wcsicmp(arg, L"--pid") == 0 && i + 1 < argc) {
            cli.targetPid = wcstoul(argv[++i], nullptr, 10);
        } else if (_wcsicmp(arg, L"--dir") == 0 && i + 1 < argc) {
            cli.targetDir = argv[++i];
        } else if (_wcsicmp(arg, L"--out") == 0 && i + 1 < argc) {
            cli.outFile = argv[++i];
        }
    }

    LocalFree(argv);
    return cli;
}

}  // namespace

int WINAPI wWinMain(HINSTANCE hInstance, HINSTANCE, PWSTR, int nCmdShow) {
    HeapSetInformation(nullptr, HeapEnableTerminationOnCorruption, nullptr, 0);
    SetDllDirectoryW(L"");

    CliOptions cli = ParseCommandLine();

    if (cli.checkUpdate) {
        return RunCheckUpdateMode(cli);
    }

    if (cli.verifyOnly) {
        return RunVerifyOnlyMode();
    }

    HRESULT comHr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);

    if (cli.uninstall) {
        int rc = RunUninstallMode();
        if (SUCCEEDED(comHr)) {
            CoUninitialize();
        }
        return rc;
    }

    INITCOMMONCONTROLSEX icc{};
    icc.dwSize = sizeof(icc);
    icc.dwICC = ICC_PROGRESS_CLASS | ICC_STANDARD_CLASSES;
    InitCommonControlsEx(&icc);

    AppState state{};
    state.hInstance = hInstance;
    state.cli = cli;

    const wchar_t kClassName[] = L"ClashOfClankerWebInstallerClass";
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = MainWndProc;
    wc.hInstance = hInstance;
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.hbrBackground = GetSysColorBrush(COLOR_BTNFACE);
    wc.lpszClassName = kClassName;
    wc.hIcon = reinterpret_cast<HICON>(LoadImageW(
        hInstance, MAKEINTRESOURCEW(kIdIcon), IMAGE_ICON,
        GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), 0));
    wc.hIconSm = reinterpret_cast<HICON>(LoadImageW(
        hInstance, MAKEINTRESOURCEW(kIdIcon), IMAGE_ICON,
        GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0));

    if (!RegisterClassExW(&wc)) {
        if (SUCCEEDED(comHr)) CoUninitialize();
        return 1;
    }

    RECT workArea{0, 0, 1280, 720};
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &workArea, 0);
    HDC screenDc = GetDC(nullptr);
    UINT sysDpi = screenDc ? static_cast<UINT>(GetDeviceCaps(screenDc, LOGPIXELSX)) : 96;
    if (screenDc) ReleaseDC(nullptr, screenDc);

    const DWORD style = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX;
    RECT rc{0, 0, ScaleDpi(540, sysDpi), ScaleDpi(352, sysDpi)};
    AdjustWindowRectEx(&rc, style, FALSE, 0);
    int winW = rc.right - rc.left;
    int winH = rc.bottom - rc.top;
    int x = workArea.left + ((workArea.right - workArea.left) - winW) / 2;
    int y = workArea.top + ((workArea.bottom - workArea.top) - winH) / 2;

    const wchar_t* winTitle = cli.updateMode ? L"Clash of Clanker Updater" : L"Clash of Clanker Setup";
    HWND hwnd = CreateWindowExW(
        0, kClassName, winTitle, style,
        x, y, winW, winH, nullptr, nullptr, hInstance, &state);
    if (!hwnd) {
        if (SUCCEEDED(comHr)) CoUninitialize();
        return 1;
    }
    state.hwnd = hwnd;

    ShowWindow(hwnd, nCmdShow);
    UpdateWindow(hwnd);

    MSG msg{};
    while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
        if (!IsDialogMessageW(hwnd, &msg)) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }

    if (SUCCEEDED(comHr)) {
        CoUninitialize();
    }
    return static_cast<int>(msg.wParam);
}
