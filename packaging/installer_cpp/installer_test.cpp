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

void TestSha256Parsing() {
    std::string hex;

    const std::string valid =
        "\xEF\xBB\xBF"
        "44C1B754D01AFE6C37063330E0323A0114E40D1CE24F8B648AA4693BE66E68F2  ClashOfClanker-Setup.exe\r\n"
        "E7DF6781E47CF8781E76F9146857793C6109CBCD0F89BC865C0964F3DBE8A8FF  ClashOfClanker-Portable.zip\r\n";
    CHECK(coc_installer::ParseSha256ForFile(valid, "ClashOfClanker-Portable.zip", hex));
    CHECK(hex == "e7df6781e47cf8781e76f9146857793c6109cbcd0f89bc865c0964f3dbe8a8ff");

    CHECK(!coc_installer::ParseSha256ForFile(valid, "Missing.zip", hex));
    const std::string badLen = "abcd  ClashOfClanker-Portable.zip\n";
    CHECK(!coc_installer::ParseSha256ForFile(badLen, "ClashOfClanker-Portable.zip", hex));
}

void TestTagExtraction() {
    std::wstring tag = coc_installer::ExtractReleaseTagFromUrl(
        L"https://github.com/parm2006/ClashofClanker/releases/download/v3.0.2/SHA256SUMS.txt");
    CHECK(tag == L"v3.0.2");
    CHECK(coc_installer::StripLeadingV(tag) == L"3.0.2");
    CHECK(coc_installer::ExtractReleaseTagFromUrl(L"https://example.com/no-tag") == L"");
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

    std::vector<uint8_t> zipBytes;
    std::wstring version;
    bool dlOk = coc_installer::DownloadAndVerifyLatestRelease(
        zipBytes, version, nullptr, nullptr, err);
    CHECK(dlOk);
    if (!dlOk) {
        std::fwprintf(stderr, L"Live download error: %s\n", err.c_str());
        RemoveTree(testDir);
        return;
    }
    CHECK(!zipBytes.empty());
    CHECK(!version.empty());
    std::wprintf(L"Live verified latest release version=%s, zipBytes=%zu\n",
                 version.c_str(), zipBytes.size());

    bool extOk = coc_installer::ExtractPortableZipToDir(
        zipBytes.data(), zipBytes.size(), testDir, nullptr, nullptr, err);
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
    TestSha256Parsing();
    TestTagExtraction();
    TestNistSha256();
    TestZipPathSafety();
    TestLiveGitHubDownloadAndExtract();

    if (gFailures != 0) {
        std::fprintf(stderr, "FAILED %d check(s).\n", gFailures);
        return 1;
    }
    std::printf("PASS: all C++ web installer unit and live release verification checks passed.\n");
    return 0;
}
