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
    if (a.back() == L'\\' || a.back() == L'/') {
        return a + b;
    }
    return a + L'\\' + b;
}

bool EqualsIgnoreCase(const std::wstring& a, const std::wstring& b) {
    return _wcsicmp(a.c_str(), b.c_str()) == 0;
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
                                  const std::wstring& uninstallExePath,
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
    std::wstring uninstCmd = L"\"" + uninstallExePath + L"\" /uninstall";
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
        size_t slash = selfExe.find_last_of(L"\\/");
        if (slash != std::wstring::npos) {
            std::wstring candidate = selfExe.substr(0, slash);
            if (GetFileAttributesW(JoinPath(candidate, L"ClashOfClanker.exe").c_str()) != INVALID_FILE_ATTRIBUTES) {
                installDir = candidate;
            }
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

    // Try removing main app first so we fail early with a clear message if the bot is still running.
    std::wstring mainExe = JoinPath(installDir, L"ClashOfClanker.exe");
    if (GetFileAttributesW(mainExe.c_str()) != INVALID_FILE_ATTRIBUTES) {
        if (!DeleteFileW(mainExe.c_str())) {
            DWORD err = GetLastError();
            if (err == ERROR_SHARING_VIOLATION || err == ERROR_ACCESS_DENIED) {
                MessageBoxW(nullptr,
                            L"ClashOfClanker.exe is currently running. Please close Clash of Clanker and run Uninstall again.",
                            L"Uninstall Clash of Clanker",
                            MB_OK | MB_ICONWARNING);
                return 1;
            }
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

    std::wstring uninstallExe = JoinPath(installDir, L"Uninstall.exe");
    if (!selfExe.empty() && !EqualsIgnoreCase(selfExe, uninstallExe)) {
        DeleteFileW(uninstallExe.c_str());
    }

    RegDeleteKeyW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\ClashOfClanker");
    RegDeleteKeyW(HKEY_CURRENT_USER, L"Software\\ClashOfClanker");

    // Attempt to remove folder; naturally fails harmlessly when config.ini or Uninstall.exe stays behind.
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
                // Append \ClashOfClanker if user picked a generic parent folder without it.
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
                    L"Clash of Clanker Installer", MB_OK | MB_ICONWARNING);
        return;
    }

    bool createDesktop = (SendMessageW(state->hDesktopCheck, BM_GETCHECK, 0, 0) == BST_CHECKED);
    bool createStartMenu = (SendMessageW(state->hStartMenuCheck, BM_GETCHECK, 0, 0) == BST_CHECKED);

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
    state->worker = std::thread([state, hwnd, installDir, createDesktop, createStartMenu]() {
        HRESULT comHr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);

        auto* result = new FinishedPayload{};
        result->installDir = installDir;

        auto progressCb = [hwnd](uint64_t done, uint64_t total, const std::wstring& msg) {
            int pct = (total > 0) ? static_cast<int>((done * 100) / total) : static_cast<int>(done);
            if (pct < 0) pct = 0;
            if (pct > 100) pct = 100;
            PostProgress(hwnd, pct, msg);
        };

        std::vector<uint8_t> zipBytes;
        std::wstring version;
        std::wstring err;

        bool ok = coc_installer::DownloadAndVerifyLatestRelease(
            zipBytes, version, progressCb, &state->cancelled, err);
        if (ok) {
            ok = coc_installer::ExtractPortableZipToDir(
                zipBytes.data(), zipBytes.size(), installDir, progressCb, &state->cancelled, err);
            zipBytes.clear();
            zipBytes.shrink_to_fit();
        }

        if (ok) {
            PostProgress(hwnd, 99, L"Creating shortcuts and uninstaller entry...");
            std::wstring selfExe = GetSelfExePath();
            std::wstring uninstallExe = JoinPath(installDir, L"Uninstall.exe");
            if (!selfExe.empty() && !EqualsIgnoreCase(selfExe, uninstallExe)) {
                CopyFileW(selfExe.c_str(), uninstallExe.c_str(), FALSE);
            }

            std::wstring mainExe = JoinPath(installDir, L"ClashOfClanker.exe");
            std::wstring metaErr;
            if (!RegisterInstallationMetadata(installDir, version, uninstallExe, metaErr)) {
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
                                           uninstallExe, L"/uninstall", installDir,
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

    state->hTitle = CreateWindowExW(
        0, L"STATIC", L"Clash of Clanker Web Installer",
        WS_CHILD | WS_VISIBLE | SS_LEFT,
        margin, y, contentW, s(26), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdTitle)), state->hInstance, nullptr);
    SendMessageW(state->hTitle, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontTitle), TRUE);
    y += s(30);

    state->hSubtitle = CreateWindowExW(
        0, L"STATIC",
        L"Downloads, SHA-256 verifies, and installs the latest release from GitHub.",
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
    std::wstring defaultDir = GetDefaultInstallDir();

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
        L"Updating? Existing config.ini calibration and settings are automatically preserved.",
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
    SendMessageW(state->hDesktopCheck, BM_SETCHECK, BST_CHECKED, 0);

    state->hStartMenuCheck = CreateWindowExW(
        0, L"BUTTON", L"Create Start Menu shortcuts",
        WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_AUTOCHECKBOX,
        margin + s(248), y, s(240), s(20), hwnd,
        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdStartMenuCheck)), state->hInstance, nullptr);
    SendMessageW(state->hStartMenuCheck, WM_SETFONT, reinterpret_cast<WPARAM>(state->hFontBody), TRUE);
    SendMessageW(state->hStartMenuCheck, BM_SETCHECK, BST_CHECKED, 0);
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
            if (id == kIdBrowseBtn && !state->running.load()) {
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

                bool launchChecked = (SendMessageW(state->hLaunchCheck, BM_GETCHECK, 0, 0) == BST_CHECKED);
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
                MessageBoxW(hwnd, msgText.c_str(), L"Clash of Clanker Installer",
                            MB_OK | MB_ICONINFORMATION);
                delete payload;
                return 0;
            }

            SendMessageW(state->hProgress, PBM_SETPOS, 0, 0);
            SetControlsEnabled(state, true);
            EnableWindow(state->hCancelBtn, TRUE);
            if (payload->cancelled) {
                SetWindowTextW(state->hStatus, L"Cancelled. Click Install / Update to retry.");
            } else {
                SetWindowTextW(state->hStatus, L"Installation failed.");
                MessageBoxW(hwnd, payload->error.c_str(), L"Clash of Clanker Installer",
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

bool HasUninstallFlag() {
    int argc = 0;
    LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!argv) {
        return false;
    }
    bool found = false;
    for (int i = 1; i < argc; ++i) {
        if (_wcsicmp(argv[i], L"/uninstall") == 0 || _wcsicmp(argv[i], L"-uninstall") == 0) {
            found = true;
            break;
        }
    }
    LocalFree(argv);
    return found;
}

}  // namespace

int WINAPI wWinMain(HINSTANCE hInstance, HINSTANCE, PWSTR, int nCmdShow) {
    HRESULT comHr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);

    if (HasUninstallFlag()) {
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

    // Center window scaled to primary monitor DPI.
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

    HWND hwnd = CreateWindowExW(
        0, kClassName, L"Clash of Clanker Installer", style,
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
