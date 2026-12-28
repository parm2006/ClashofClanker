#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "installer_core.h"

#include <windows.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace {

int gFailures = 0;

void Check(bool cond, const char* expr) {
    if (!cond) {
        std::fprintf(stderr, "FAIL: %s\n", expr);
        ++gFailures;
    }
}

#define CHECK(expr) Check((expr), #expr)

bool FileExists(const std::wstring& path) {
    DWORD attr = GetFileAttributesW(path.c_str());
    return attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY) == 0;
}

std::wstring Join(const std::wstring& a, const std::wstring& b) {
    return a + L"\\" + b;
}

void RemoveTree(const std::wstring& path) {
    DWORD attr = GetFileAttributesW(path.c_str());
    if (attr == INVALID_FILE_ATTRIBUTES) {
        return;
    }
    if ((attr & FILE_ATTRIBUTE_DIRECTORY) == 0) {
        SetFileAttributesW(path.c_str(), FILE_ATTRIBUTE_NORMAL);
        DeleteFileW(path.c_str());
        return;
    }
    std::wstring pat = path + L"\\*";
    WIN32_FIND_DATAW fd{};
    HANDLE h = FindFirstFileW(pat.c_str(), &fd);
    if (h != INVALID_HANDLE_VALUE) {
        do {
            if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0) {
                continue;
            }
            std::wstring child = Join(path, fd.cFileName);
            if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
                RemoveTree(child);
            } else {
                SetFileAttributesW(child.c_str(), FILE_ATTRIBUTE_NORMAL);
                DeleteFileW(child.c_str());
            }
        } while (FindNextFileW(h, &fd));
        FindClose(h);
    }
    RemoveDirectoryW(path.c_str());
}

void TestStableVersionAndRedirectParsing() {
    CHECK(coc_installer::IsStableVersion(L"3.0.3"));
    CHECK(coc_installer::IsStableVersion(L"0.1.0"));
    CHECK(coc_installer::IsStableVersion(L"12.345.6789"));

    CHECK(!coc_installer::IsStableVersion(L""));
    CHECK(!coc_installer::IsStableVersion(L"3.0"));
    CHECK(!coc_installer::IsStableVersion(L"3.0.3.0"));
    CHECK(!coc_installer::IsStableVersion(L"3.0.3-rc.1"));
    CHECK(!coc_installer::IsStableVersion(L"v3.0.3"));
    CHECK(!coc_installer::IsStableVersion(L"setup"));

    std::wstring ver;
    CHECK(coc_installer::ParseLatestTagRedirect(
        L"https://github.com/parm2006/ClashofClanker/releases/tag/v3.0.3", ver));
    CHECK(ver == L"3.0.3");

    CHECK(coc_installer::ParseLatestTagRedirect(
        L"/parm2006/ClashofClanker/releases/tag/v3.0.3?utm_source=test#top", ver));
    CHECK(ver == L"3.0.3");

    CHECK(!coc_installer::ParseLatestTagRedirect(
        L"https://github.com/parm2006/ClashofClanker/releases/tag/setup", ver));
    CHECK(!coc_installer::ParseLatestTagRedirect(
        L"https://github.com/parm2006/ClashofClanker/releases/tag/v3.0.3-alpha.1", ver));
    CHECK(!coc_installer::ParseLatestTagRedirect(
        L"https://evil.example/parm2006/ClashofClanker/releases/tag/v3.0.3", ver));
    CHECK(!coc_installer::ParseLatestTagRedirect(
        L"http://github.com/parm2006/ClashofClanker/releases/tag/v3.0.3", ver));

    CHECK(coc_installer::StripLeadingV(L"v3.0.3") == L"3.0.3");
}

void TestAllowedHosts() {
    CHECK(coc_installer::IsAllowedHttpsUrl(L"https://github.com/parm2006/ClashofClanker/releases/latest"));
    CHECK(coc_installer::IsAllowedHttpsUrl(L"https://objects.githubusercontent.com/github-production-release-asset/123"));
    CHECK(coc_installer::IsAllowedHttpsUrl(L"https://release-assets.githubusercontent.com/github-production-release-asset/123"));

    CHECK(!coc_installer::IsAllowedHttpsUrl(L"http://github.com/parm2006/ClashofClanker"));
    CHECK(!coc_installer::IsAllowedHttpsUrl(L"https://github.com:8443/parm2006/ClashofClanker"));
    CHECK(!coc_installer::IsAllowedHttpsUrl(L"https://evil.example/ClashOfClanker-v3.0.3.pkg"));
    CHECK(!coc_installer::IsAllowedHttpsUrl(L"https://raw.githubusercontent.com/parm2006/ClashofClanker/app-channel/latest.txt"));
}

void TestSha256SumsParsing() {
    std::string hex;
    const std::string sums =
        "\xEF\xBB\xBF"
        "aaaa1111bbbb2222cccc3333dddd4444eeee5555ffff66660000111122223333  ClashOfClankerSetup.exe\r\n"
        "BBCA4ED203B83A66E19DEA3A757535D178D1A2D4C4E5C0D2DDC8076FDCEB5C03 *ClashOfClanker-v3.0.3.pkg\r\n";

    CHECK(coc_installer::ParseSha256SumsForFile(sums, L"ClashOfClanker-v3.0.3.pkg", hex));
    CHECK(hex == "bbca4ed203b83a66e19dea3a757535d178d1a2d4c4e5c0d2ddc8076fdceb5c03");

    CHECK(coc_installer::ParseSha256SumsForFile(sums, L"ClashOfClankerSetup.exe", hex));
    CHECK(hex == "aaaa1111bbbb2222cccc3333dddd4444eeee5555ffff66660000111122223333");

    CHECK(!coc_installer::ParseSha256SumsForFile(sums, L"ClashOfClanker-v3.0.2.pkg", hex));
    CHECK(!coc_installer::ParseSha256SumsForFile(sums, L"clashofclankersetup.exe", hex));

    const std::string ambiguous =
        "aaaa1111bbbb2222cccc3333dddd4444eeee5555ffff66660000111122223333  ClashOfClanker-v3.0.3.pkg\n"
        "bbbb1111bbbb2222cccc3333dddd4444eeee5555ffff66660000111122223333  ClashOfClanker-v3.0.3.pkg\n";
    CHECK(!coc_installer::ParseSha256SumsForFile(ambiguous, L"ClashOfClanker-v3.0.3.pkg", hex));

    const std::string shortHex =
        "abcd  ClashOfClanker-v3.0.3.pkg\n";
    CHECK(!coc_installer::ParseSha256SumsForFile(shortHex, L"ClashOfClanker-v3.0.3.pkg", hex));
}

void TestNistSha256() {
    std::string hex;
    std::wstring err;

    CHECK(coc_installer::ComputeSha256Hex("", 0, hex, err));
    CHECK(hex == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");

    const char abc[] = "abc";
    CHECK(coc_installer::ComputeSha256Hex(abc, 3, hex, err));
    CHECK(hex == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");

    CHECK(coc_installer::ConstantTimeHexEqual(
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"));
    CHECK(!coc_installer::ConstantTimeHexEqual(
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ae"));
    CHECK(!coc_installer::ConstantTimeHexEqual("", ""));
}

void TestZipPathSafetyAndBoundaryChecks() {
    std::wstring rel;
    CHECK(coc_installer::NormalizeAndValidateZipEntryPath("ClashOfClanker.exe", rel));
    CHECK(rel == L"ClashOfClanker.exe");
    CHECK(coc_installer::NormalizeAndValidateZipEntryPath("ClashOfClankerSetup.exe", rel));
    CHECK(rel == L"ClashOfClankerSetup.exe");
    CHECK(coc_installer::NormalizeAndValidateZipEntryPath("bin/vision_hook.exe", rel));
    CHECK(rel == L"bin\\vision_hook.exe");
    CHECK(coc_installer::NormalizeAndValidateZipEntryPath("OCRimages/cropped images/", rel));
    CHECK(rel == L"OCRimages\\cropped images");

    CHECK(!coc_installer::NormalizeAndValidateZipEntryPath("", rel));
    CHECK(!coc_installer::NormalizeAndValidateZipEntryPath("../evil.exe", rel));
    CHECK(!coc_installer::NormalizeAndValidateZipEntryPath("foo/../bar.exe", rel));
    CHECK(!coc_installer::NormalizeAndValidateZipEntryPath("foo/./bar.exe", rel));
    CHECK(!coc_installer::NormalizeAndValidateZipEntryPath("/abs/path.exe", rel));
    CHECK(!coc_installer::NormalizeAndValidateZipEntryPath("\\unc\\path.exe", rel));
    CHECK(!coc_installer::NormalizeAndValidateZipEntryPath("C:\\Windows\\system32\\cmd.exe", rel));

    CHECK(coc_installer::IsPreservedUserFile(L"config.ini"));
    CHECK(coc_installer::IsPreservedUserFile(L"CONFIG.INI"));
    CHECK(!coc_installer::IsPreservedUserFile(L"bin\\config.ini"));
    CHECK(!coc_installer::IsPreservedUserFile(L"ClashOfClanker.exe"));

    CHECK(coc_installer::IsSamePathIgnoreCase(
        L"C:\\Users\\Test\\ClashOfClanker\\ClashOfClankerSetup.exe",
        L"c:/users/test/clashofclanker/clashofclankersetup.exe"));
    CHECK(!coc_installer::IsSamePathIgnoreCase(
        L"C:\\Users\\Test\\ClashOfClanker\\ClashOfClankerSetup.exe",
        L"C:\\Users\\Test\\ClashOfClanker\\ClashOfClanker.exe"));

    CHECK(coc_installer::IsPathInsideDir(
        L"C:\\Apps\\ClashOfClanker\\bin\\adb.exe",
        L"C:\\Apps\\ClashOfClanker"));
    CHECK(!coc_installer::IsPathInsideDir(
        L"C:\\Apps\\ClashOfClanker2\\bin\\adb.exe",
        L"C:\\Apps\\ClashOfClanker"));
    CHECK(!coc_installer::IsPathInsideDir(
        L"C:\\Apps\\ClashOfClanker",
        L"C:\\Apps\\ClashOfClanker"));

    CHECK(coc_installer::IsManagedAppProcessName(L"ClashOfClanker.exe"));
    CHECK(coc_installer::IsManagedAppProcessName(L"clashofclanker.exe"));
    CHECK(coc_installer::IsManagedAppProcessName(L"C:\\Anywhere\\ClashOfClankerVisualizer.exe"));
    CHECK(!coc_installer::IsManagedAppProcessName(L"ClashOfClankerSetup.exe"));
    CHECK(!coc_installer::IsManagedAppProcessName(L"notepad.exe"));
    CHECK(!coc_installer::IsManagedAppProcessName(L"adb.exe"));
}

void TestReplaceLockedFile() {
    wchar_t tempRoot[MAX_PATH]{};
    DWORD len = GetTempPathW(MAX_PATH, tempRoot);
    CHECK(len > 0 && len < MAX_PATH);
    if (len == 0) {
        return;
    }
    const std::wstring dir = std::wstring(tempRoot) + L"coc_replace_test_" +
                             std::to_wstring(GetCurrentProcessId());
    RemoveTree(dir);
    std::wstring err;
    CHECK(coc_installer::EnsureDirectories(dir, err));

    const std::wstring target = Join(dir, L"ClashOfClanker.exe");
    const std::string oldBytes = "OLD_IMAGE_BYTES";
    const std::string newBytes = "NEW_UPDATED_BYTES_12345";
    {
        HANDLE h = CreateFileW(target.c_str(), GENERIC_WRITE, 0, nullptr,
                               CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        CHECK(h != INVALID_HANDLE_VALUE);
        if (h != INVALID_HANDLE_VALUE) {
            DWORD written = 0;
            WriteFile(h, oldBytes.data(), static_cast<DWORD>(oldBytes.size()), &written, nullptr);
            CloseHandle(h);
        }
    }

    // Hold the file open with read+delete sharing (simulating a mapped EXE or Defender lock).
    HANDLE hLock = CreateFileW(target.c_str(), GENERIC_READ,
                               FILE_SHARE_READ | FILE_SHARE_DELETE, nullptr,
                               OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    CHECK(hLock != INVALID_HANDLE_VALUE);

    const bool replaced = coc_installer::ReplaceFileWithBytes(
        target, reinterpret_cast<const uint8_t*>(newBytes.data()), newBytes.size(), err);
    CHECK(replaced);
    if (hLock != INVALID_HANDLE_VALUE) {
        CloseHandle(hLock);
    }

    if (replaced) {
        HANDLE hRead = CreateFileW(target.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                                   OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        CHECK(hRead != INVALID_HANDLE_VALUE);
        if (hRead != INVALID_HANDLE_VALUE) {
            char buf[64]{};
            DWORD readBytes = 0;
            ReadFile(hRead, buf, sizeof(buf), &readBytes, nullptr);
            CloseHandle(hRead);
            CHECK(std::string(buf, readBytes) == newBytes);
        }
    }
    RemoveTree(dir);
}

void TestAtomicFileWrite() {
    wchar_t tempRoot[MAX_PATH]{};
    DWORD len = GetTempPathW(MAX_PATH, tempRoot);
    CHECK(len > 0 && len < MAX_PATH);
    if (len == 0) {
        return;
    }
    std::wstring testFile = std::wstring(tempRoot) + L"coc_check_out_" +
                            std::to_wstring(GetCurrentProcessId()) + L".txt";
    DeleteFileW(testFile.c_str());

    std::wstring err;
    const std::string expected = "ok=1\nversion=3.0.3\n";
    CHECK(coc_installer::WriteUtf8FileAtomic(testFile, expected, err));
    CHECK(FileExists(testFile));

    HANDLE h = CreateFileW(testFile.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    CHECK(h != INVALID_HANDLE_VALUE);
    if (h != INVALID_HANDLE_VALUE) {
        char buf[64]{};
        DWORD readBytes = 0;
        ReadFile(h, buf, sizeof(buf), &readBytes, nullptr);
        CloseHandle(h);
        CHECK(std::string(buf, readBytes) == expected);
    }
    DeleteFileW(testFile.c_str());
}

void TestLiveGitHubDownloadAndExtract() {
    wchar_t tempRoot[MAX_PATH]{};
    DWORD len = GetTempPathW(MAX_PATH, tempRoot);
    CHECK(len > 0 && len < MAX_PATH);
    if (len == 0) {
        return;
    }

    std::wstring testDir = std::wstring(tempRoot) + L"coc_installer_test_" +
                           std::to_wstring(GetCurrentProcessId());
    RemoveTree(testDir);

    std::wstring err;
    CHECK(coc_installer::EnsureDirectories(testDir, err));

    // Seed config.ini to verify upgrade preservation AND seed ClashOfClankerSetup.exe to verify skipFilePath.
    const std::string sentinel = "sentinel=preserve-me-123\n";
    std::wstring cfgPath = Join(testDir, L"config.ini");
    {
        HANDLE h = CreateFileW(cfgPath.c_str(), GENERIC_WRITE, 0, nullptr,
                               CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        CHECK(h != INVALID_HANDLE_VALUE);
        if (h != INVALID_HANDLE_VALUE) {
            DWORD written = 0;
            WriteFile(h, sentinel.data(), static_cast<DWORD>(sentinel.size()), &written, nullptr);
            CloseHandle(h);
        }
    }

    const std::string setupSentinel = "LOCKED_SELF_SENTINEL";
    std::wstring setupSkipPath = Join(testDir, L"ClashOfClankerSetup.exe");
    {
        HANDLE h = CreateFileW(setupSkipPath.c_str(), GENERIC_WRITE, 0, nullptr,
                               CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        CHECK(h != INVALID_HANDLE_VALUE);
        if (h != INVALID_HANDLE_VALUE) {
            DWORD written = 0;
            WriteFile(h, setupSentinel.data(), static_cast<DWORD>(setupSentinel.size()), &written, nullptr);
            CloseHandle(h);
        }
    }

    std::vector<uint8_t> pkgBytes;
    std::wstring version;
    bool dlOk = coc_installer::DownloadAndVerifyLatestRelease(
        pkgBytes, version, nullptr, nullptr, err);
    CHECK(dlOk);
    if (!dlOk) {
        std::fwprintf(stderr, L"Live download error: %s\n", err.c_str());
        RemoveTree(testDir);
        return;
    }
    CHECK(!pkgBytes.empty());
    CHECK(coc_installer::IsStableVersion(version));
    CHECK(coc_installer::ValidatePackageArchive(pkgBytes.data(), pkgBytes.size(), err));
    std::wprintf(L"Live verified GitHub release version=%s, pkgBytes=%zu\n",
                 version.c_str(), pkgBytes.size());

    bool extOk = coc_installer::ExtractPackageToDir(
        pkgBytes.data(), pkgBytes.size(), testDir, setupSkipPath, nullptr, nullptr, err);
    CHECK(extOk);
    if (!extOk) {
        std::fwprintf(stderr, L"Extraction error: %s\n", err.c_str());
        RemoveTree(testDir);
        return;
    }

    CHECK(FileExists(Join(testDir, L"ClashOfClanker.exe")));
    CHECK(FileExists(Join(testDir, L"bin\\vision_hook.exe")));
    CHECK(FileExists(Join(testDir, L"bin\\adb.exe")));
    CHECK(FileExists(Join(testDir, L"pinch_test\\dist\\pinch-target.apk")));
    CHECK(FileExists(Join(testDir, L"LICENSE")));

    // Verify config.ini and skipped self-path remained untouched.
    {
        HANDLE h = CreateFileW(cfgPath.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                               OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        CHECK(h != INVALID_HANDLE_VALUE);
        if (h != INVALID_HANDLE_VALUE) {
            char buf[64]{};
            DWORD readBytes = 0;
            ReadFile(h, buf, sizeof(buf), &readBytes, nullptr);
            CloseHandle(h);
            CHECK(std::string(buf, readBytes) == sentinel);
        }
    }
    {
        HANDLE h = CreateFileW(setupSkipPath.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                               OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        CHECK(h != INVALID_HANDLE_VALUE);
        if (h != INVALID_HANDLE_VALUE) {
            char buf[64]{};
            DWORD readBytes = 0;
            ReadFile(h, buf, sizeof(buf), &readBytes, nullptr);
            CloseHandle(h);
            CHECK(std::string(buf, readBytes) == setupSentinel);
        }
    }

    RemoveTree(testDir);
}

}  // namespace

int main(int argc, char** argv) {
    bool runLive = false;
    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--live") == 0) {
            runLive = true;
        }
    }

    TestStableVersionAndRedirectParsing();
    TestAllowedHosts();
    TestSha256SumsParsing();
    TestNistSha256();
    TestZipPathSafetyAndBoundaryChecks();
    TestAtomicFileWrite();
    TestReplaceLockedFile();

    if (runLive) {
        TestLiveGitHubDownloadAndExtract();
    }

    if (gFailures != 0) {
        std::fprintf(stderr, "FAILED %d check(s).\n", gFailures);
        return 1;
    }
    std::printf("PASS: all C++ setup unit checks%s passed.\n",
                runLive ? " (and live GitHub release checks)" : "");
    return 0;
}
