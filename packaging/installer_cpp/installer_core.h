#pragma once

#include <atomic>
#include <cstdint>
#include <functional>
#include <string>
#include <vector>

namespace coc_installer {

inline constexpr wchar_t kChannelManifestUrl[] =
    L"https://raw.githubusercontent.com/parm2006/ClashofClanker/app-channel/latest.txt";
inline constexpr wchar_t kAllowedPayloadUrlPrefix[] =
    L"https://raw.githubusercontent.com/parm2006/ClashofClanker/";

inline constexpr size_t kMaxManifestBytes = 64 * 1024;           // 64 KB
inline constexpr size_t kMaxPackageBytes = 128 * 1024 * 1024;    // 128 MB

using ProgressCallback = std::function<void(uint64_t done, uint64_t total, const std::wstring& status)>;

bool ParseChannelManifest(const std::string& text,
                          std::wstring& outVersion,
                          std::wstring& outUrl,
                          std::string& outSha256HexLower);

std::wstring StripLeadingV(const std::wstring& tag);

bool ComputeSha256Hex(const void* data,
                      size_t size,
                      std::string& outHexLower,
                      std::wstring& outError);

bool NormalizeAndValidateZipEntryPath(const std::string& rawUtf8,
                                      std::wstring& outRelPath);

bool IsPreservedUserFile(const std::wstring& relPath);

bool EnsureDirectories(const std::wstring& dirPath, std::wstring& outError);

bool HttpGetBytes(const std::wstring& url,
                  std::vector<uint8_t>& outBytes,
                  std::vector<std::wstring>& outRedirects,
                  size_t maxBytes,
                  const ProgressCallback& onProgress,
                  const std::atomic<bool>* cancelFlag,
                  std::wstring& outError);

bool DownloadAndVerifyLatestRelease(std::vector<uint8_t>& outPkgBytes,
                                    std::wstring& outVersion,
                                    const ProgressCallback& onProgress,
                                    const std::atomic<bool>* cancelFlag,
                                    std::wstring& outError);

bool ExtractPackageToDir(const uint8_t* pkgData,
                         size_t pkgSize,
                         const std::wstring& installDir,
                         const ProgressCallback& onProgress,
                         const std::atomic<bool>* cancelFlag,
                         std::wstring& outError);

bool Utf8ToWide(const std::string& utf8, std::wstring& outWide);
std::wstring FormatWin32Error(unsigned long errorCode);

}  // namespace coc_installer
