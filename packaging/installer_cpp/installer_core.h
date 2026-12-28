#pragma once

#include <atomic>
#include <cstdint>
#include <functional>
#include <string>
#include <vector>

namespace coc_installer {

inline constexpr wchar_t kLatestReleaseUrl[] =
    L"https://github.com/parm2006/ClashofClanker/releases/latest";
inline constexpr wchar_t kTagPrefix[] =
    L"https://github.com/parm2006/ClashofClanker/releases/tag/v";
inline constexpr wchar_t kTagRelativePrefix[] =
    L"/parm2006/ClashofClanker/releases/tag/v";
inline constexpr wchar_t kDownloadPrefix[] =
    L"https://github.com/parm2006/ClashofClanker/releases/download/v";
inline constexpr wchar_t kReleasesPageUrl[] =
    L"https://github.com/parm2006/ClashofClanker/releases/latest";

inline constexpr size_t kMaxChecksumBytes = 64 * 1024;           // 64 KB
inline constexpr size_t kMaxPackageBytes = 128 * 1024 * 1024;    // 128 MB

using ProgressCallback = std::function<void(uint64_t done, uint64_t total, const std::wstring& status)>;

bool IsAllowedHttpsUrl(const std::wstring& url);

bool IsStableVersion(const std::wstring& version);

bool ParseLatestTagRedirect(const std::wstring& location, std::wstring& outVersion);

bool ParseSha256SumsForFile(const std::string& sumsText,
                            const std::wstring& targetFilename,
                            std::string& outHexLower);

bool ConstantTimeHexEqual(const std::string& a, const std::string& b);

std::wstring StripLeadingV(const std::wstring& tag);

std::wstring NormalizePathForCompare(const std::wstring& path);

bool IsSamePathIgnoreCase(const std::wstring& a, const std::wstring& b);

bool IsPathInsideDir(const std::wstring& candidatePath, const std::wstring& dirPath);

bool ComputeSha256Hex(const void* data,
                      size_t size,
                      std::string& outHexLower,
                      std::wstring& outError);

bool NormalizeAndValidateZipEntryPath(const std::string& rawUtf8,
                                      std::wstring& outRelPath);

bool IsPreservedUserFile(const std::wstring& relPath);

bool EnsureDirectories(const std::wstring& dirPath, std::wstring& outError);

bool WriteUtf8FileAtomic(const std::wstring& filePath,
                         const std::string& utf8Content,
                         std::wstring& outError);

bool ResolveLatestStableVersion(std::wstring& outVersion,
                                const std::atomic<bool>* cancelFlag,
                                std::wstring& outError);

bool DownloadAndVerifyLatestRelease(std::vector<uint8_t>& outPkgBytes,
                                    std::wstring& outVersion,
                                    const ProgressCallback& onProgress,
                                    const std::atomic<bool>* cancelFlag,
                                    std::wstring& outError);

bool ValidatePackageArchive(const uint8_t* pkgData,
                            size_t pkgSize,
                            std::wstring& outError);

bool IsManagedAppProcessName(const std::wstring& exeNameOrPath);

bool ReplaceFileWithBytes(const std::wstring& filePath,
                          const uint8_t* data,
                          size_t size,
                          std::wstring& outError);

bool StopRunningAppInDir(const std::wstring& installDir,
                         unsigned long targetPid,
                         std::wstring& outError);

bool ExtractPackageToDir(const uint8_t* pkgData,
                         size_t pkgSize,
                         const std::wstring& installDir,
                         const std::wstring& skipFilePath,
                         const ProgressCallback& onProgress,
                         const std::atomic<bool>* cancelFlag,
                         std::wstring& outError);

bool Utf8ToWide(const std::string& utf8, std::wstring& outWide);
bool WideToUtf8(const std::wstring& wide, std::string& outUtf8);
std::wstring FormatWin32Error(unsigned long errorCode);

}  // namespace coc_installer
