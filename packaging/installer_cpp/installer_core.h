#pragma once

#include <atomic>
#include <cstdint>
#include <functional>
#include <string>
#include <vector>

namespace coc_installer {

inline constexpr wchar_t kChecksumsUrl[] =
    L"https://github.com/parm2006/ClashofClanker/releases/latest/download/SHA256SUMS.txt";
inline constexpr wchar_t kPortableBaseUrlPrefix[] =
    L"https://github.com/parm2006/ClashofClanker/releases/download/";
inline constexpr wchar_t kPortableLatestFallbackUrl[] =
    L"https://github.com/parm2006/ClashofClanker/releases/latest/download/ClashOfClanker-Portable.zip";
inline constexpr char kPortableName[] = "ClashOfClanker-Portable.zip";

inline constexpr size_t kMaxChecksumsBytes = 1024 * 1024;          // 1 MB
inline constexpr size_t kMaxPortableZipBytes = 128 * 1024 * 1024;  // 128 MB

using ProgressCallback = std::function<void(uint64_t done, uint64_t total, const std::wstring& status)>;

bool ParseSha256ForFile(const std::string& sumsText,
                        const std::string& targetFilename,
                        std::string& outHexLower);

std::wstring ExtractReleaseTagFromUrl(const std::wstring& url);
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

bool DownloadAndVerifyLatestRelease(std::vector<uint8_t>& outZipBytes,
                                    std::wstring& outVersion,
                                    const ProgressCallback& onProgress,
                                    const std::atomic<bool>* cancelFlag,
                                    std::wstring& outError);

bool ExtractPortableZipToDir(const uint8_t* zipData,
                             size_t zipSize,
                             const std::wstring& installDir,
                             const ProgressCallback& onProgress,
                             const std::atomic<bool>* cancelFlag,
                             std::wstring& outError);

bool Utf8ToWide(const std::string& utf8, std::wstring& outWide);
std::wstring FormatWin32Error(unsigned long errorCode);

}  // namespace coc_installer
