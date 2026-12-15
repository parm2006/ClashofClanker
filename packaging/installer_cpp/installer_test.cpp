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

void TestManifestParsing() {
    std::wstring ver, url;
    std::string hex;

    const std::string valid =
        "\xEF\xBB\xBF"
        "version=3.0.2\r\n"
        "url=https://raw.githubusercontent.com/parm2006/ClashofClanker/5de131cd3545b3e1489e9a0f537142ddb709e419/ClashOfClanker.pkg\r\n"
        "sha256=BBCA4ED203B83A66E19DEA3A757535D178D1A2D4C4E5C0D2DDC8076FDCEB5C03\r\n";
    CHECK(coc_installer::ParseChannelManifest(valid, ver, url, hex));
    CHECK(ver == L"3.0.2");
    CHECK(coc_installer::StripLeadingV(L"v3.0.2") == L"3.0.2");
    CHECK(url == L"https://raw.githubusercontent.com/parm2006/ClashofClanker/5de131cd3545b3e1489e9a0f537142ddb709e419/ClashOfClanker.pkg");
    CHECK(hex == "bbca4ed203b83a66e19dea3a757535d178d1a2d4c4e5c0d2ddc8076fdceb5c03");

    const std::string untrustedHost =
        "version=3.0.2\n"
        "url=https://evil.example/ClashOfClanker.pkg\n"
        "sha256=bbca4ed203b83a66e19dea3a757535d178d1a2d4c4e5c0d2ddc8076fdceb5c03\n";
    CHECK(!coc_installer::ParseChannelManifest(untrustedHost, ver, url, hex));

    const std::string badSha =
        "version=3.0.2\n"
        "url=https://raw.githubusercontent.com/parm2006/ClashofClanker/abc/ClashOfClanker.pkg\n"
        "sha256=abcd\n";
    CHECK(!coc_installer::ParseChannelManifest(badSha, ver, url, hex));

    const std::string missingField =
        "version=3.0.2\n"
        "sha256=bbca4ed203b83a66e19dea3a757535d178d1a2d4c4e5c0d2ddc8076fdceb5c03\n";
    CHECK(!coc_installer::ParseChannelManifest(missingField, ver, url, hex));
}

void TestNistSha256() {
    std::string hex;
    std::wstring err;

    CHECK(coc_installer::ComputeSha256Hex("", 0, hex, err));
    CHECK(hex == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");

    const char abc[] = "abc";
    CHECK(coc_installer::ComputeSha256Hex(abc, 3, hex, err));
    CHECK(hex == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
}

void TestZipPathSafety() {
    std::wstring rel;
    CHECK(coc_installer::NormalizeAndValidateZipEntryPath("ClashOfClanker.exe", rel));
    CHECK(rel == L"ClashOfClanker.exe");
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

    // Seed config.ini to verify upgrade preservation.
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
    CHECK(!version.empty());
    std::wprintf(L"Live verified app-channel version=%s, pkgBytes=%zu\n",
                 version.c_str(), pkgBytes.size());

    bool extOk = coc_installer::ExtractPackageToDir(
        pkgBytes.data(), pkgBytes.size(), testDir, nullptr, nullptr, err);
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

    // Assert config.ini remained untouched.
    {
        HANDLE h = CreateFileW(cfgPath.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                               OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        CHECK(h != INVALID_HANDLE_VALUE);
        if (h != INVALID_HANDLE_VALUE) {
            char buf[64]{};
            DWORD readBytes = 0;
            ReadFile(h, buf, sizeof(buf), &readBytes, nullptr);
            CloseHandle(h);
            std::string actual(buf, readBytes);
            CHECK(actual == sentinel);
        }
    }

    RemoveTree(testDir);
}

}  // namespace

int main() {
    TestManifestParsing();
    TestNistSha256();
    TestZipPathSafety();
    TestLiveGitHubDownloadAndExtract();

    if (gFailures != 0) {
        std::fprintf(stderr, "FAILED %d check(s).\n", gFailures);
        return 1;
    }
    std::printf("PASS: all C++ setup unit and live app-channel verification checks passed.\n");
    return 0;
}
