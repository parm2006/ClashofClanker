#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "installer_core.h"

#include <windows.h>
#include <winhttp.h>
#include <bcrypt.h>

#include <algorithm>
#include <cctype>
#include <cwctype>
#include <string>
#include <vector>

#include "third_party/miniz/miniz.h"

namespace coc_installer {

namespace {

std::string ToLowerAscii(const std::string& s) {
    std::string out;
    out.reserve(s.size());
    for (unsigned char c : s) {
        out.push_back(static_cast<char>(std::tolower(c)));
    }
    return out;
}

std::wstring ToLowerWide(const std::wstring& s) {
    std::wstring out;
    out.reserve(s.size());
    for (wchar_t ch : s) {
        out.push_back(static_cast<wchar_t>(std::towlower(ch)));
    }
    return out;
}

bool IsLowerHexDigit(char c) {
    return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f');
}

bool IsHexString(const std::string& s, std::string& outLower) {
    if (s.size() != 64) {
        return false;
    }
    outLower.clear();
    outLower.reserve(64);
    for (unsigned char c : s) {
        char lc = static_cast<char>(std::tolower(c));
        if (!IsLowerHexDigit(lc)) {
            return false;
        }
        outLower.push_back(lc);
    }
    return true;
}

std::wstring TrimTrailingSlashes(std::wstring path) {
    while (path.size() > 3 && (path.back() == L'\\' || path.back() == L'/')) {
        path.pop_back();
    }
    return path;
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

bool WriteAllBytes(const std::wstring& filePath,
                   const uint8_t* data,
                   size_t size,
                   std::wstring& outError) {
    HANDLE hFile = CreateFileW(filePath.c_str(),
                               GENERIC_WRITE,
                               0,
                               nullptr,
                               CREATE_ALWAYS,
                               FILE_ATTRIBUTE_NORMAL,
                               nullptr);
    if (hFile == INVALID_HANDLE_VALUE) {
        DWORD err = GetLastError();
        if (err == ERROR_SHARING_VIOLATION || err == ERROR_LOCK_VIOLATION || err == ERROR_ACCESS_DENIED) {
            outError = L"Cannot write \"" + filePath +
                       L"\" (it may be open or running). Close Clash of Clanker and try again. (" +
                       FormatWin32Error(err) + L")";
        } else {
            outError = L"Failed to create \"" + filePath + L"\": " + FormatWin32Error(err);
        }
        return false;
    }

    size_t offset = 0;
    while (offset < size) {
        DWORD chunk = static_cast<DWORD>(std::min<size_t>(size - offset, 1u << 20));
        DWORD written = 0;
        if (!WriteFile(hFile, data + offset, chunk, &written, nullptr)) {
            DWORD err = GetLastError();
            CloseHandle(hFile);
            outError = L"Failed writing \"" + filePath + L"\": " + FormatWin32Error(err);
            return false;
        }
        if (written == 0) {
            CloseHandle(hFile);
            outError = L"WriteFile wrote 0 bytes to \"" + filePath + L"\".";
            return false;
        }
        offset += written;
    }

    CloseHandle(hFile);
    return true;
}

struct RedirectCaptureContext {
    std::vector<std::wstring>* redirects;
};

void CALLBACK HttpStatusCallback(HINTERNET /*hInternet*/,
                                 DWORD_PTR dwContext,
                                 DWORD dwInternetStatus,
                                 LPVOID lpvStatusInformation,
                                 DWORD dwStatusInformationLength) {
    if (dwInternetStatus != WINHTTP_CALLBACK_STATUS_REDIRECT || !dwContext || !lpvStatusInformation) {
        return;
    }
    auto* ctx = reinterpret_cast<RedirectCaptureContext*>(dwContext);
    if (!ctx->redirects) {
        return;
    }
    const wchar_t* urlPtr = reinterpret_cast<const wchar_t*>(lpvStatusInformation);
    if (dwStatusInformationLength == 0) {
        ctx->redirects->emplace_back(urlPtr);
        return;
    }
    size_t maxChars = static_cast<size_t>(dwStatusInformationLength);
    size_t len = wcsnlen(urlPtr, maxChars);
    if (len > 0) {
        ctx->redirects->emplace_back(urlPtr, len);
    }
}

}  // namespace

bool Utf8ToWide(const std::string& utf8, std::wstring& outWide) {
    if (utf8.empty()) {
        outWide.clear();
        return true;
    }
    int needed = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                     utf8.data(), static_cast<int>(utf8.size()),
                                     nullptr, 0);
    if (needed <= 0) {
        return false;
    }
    outWide.resize(static_cast<size_t>(needed));
    int converted = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                        utf8.data(), static_cast<int>(utf8.size()),
                                        &outWide[0], needed);
    return converted == needed;
}

std::wstring FormatWin32Error(unsigned long errorCode) {
    wchar_t* msgBuf = nullptr;
    DWORD flags = FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM |
                  FORMAT_MESSAGE_IGNORE_INSERTS;
    DWORD len = FormatMessageW(flags, nullptr, errorCode,
                               MAKELANGID(LANG_NEUTRAL, SUBLANG_DEFAULT),
                               reinterpret_cast<LPWSTR>(&msgBuf), 0, nullptr);
    if (len == 0 || !msgBuf) {
        HMODULE winHttpMod = GetModuleHandleW(L"winhttp.dll");
        if (winHttpMod) {
            len = FormatMessageW(flags | FORMAT_MESSAGE_FROM_HMODULE, winHttpMod, errorCode,
                                 MAKELANGID(LANG_NEUTRAL, SUBLANG_DEFAULT),
                                 reinterpret_cast<LPWSTR>(&msgBuf), 0, nullptr);
        }
    }
    std::wstring result;
    if (len > 0 && msgBuf) {
        result.assign(msgBuf, len);
        while (!result.empty() &&
               (result.back() == L'\r' || result.back() == L'\n' || result.back() == L' ')) {
            result.pop_back();
        }
        LocalFree(msgBuf);
    } else {
        result = L"Error " + std::to_wstring(errorCode);
    }
    return result;
}

bool ParseSha256ForFile(const std::string& sumsText,
                        const std::string& targetFilename,
                        std::string& outHexLower) {
    outHexLower.clear();
    if (targetFilename.empty()) {
        return false;
    }
    const std::string targetLower = ToLowerAscii(targetFilename);

    size_t pos = 0;
    if (sumsText.size() >= 3 &&
        static_cast<unsigned char>(sumsText[0]) == 0xEF &&
        static_cast<unsigned char>(sumsText[1]) == 0xBB &&
        static_cast<unsigned char>(sumsText[2]) == 0xBF) {
        pos = 3;
    }

    while (pos < sumsText.size()) {
        size_t end = sumsText.find('\n', pos);
        if (end == std::string::npos) {
            end = sumsText.size();
        }
        std::string line = sumsText.substr(pos, end - pos);
        pos = end + 1;

        while (!line.empty() && (line.back() == '\r' || line.back() == ' ' || line.back() == '\t')) {
            line.pop_back();
        }
        size_t firstNonWs = 0;
        while (firstNonWs < line.size() && (line[firstNonWs] == ' ' || line[firstNonWs] == '\t')) {
            ++firstNonWs;
        }
        if (firstNonWs >= line.size()) {
            continue;
        }
        line = line.substr(firstNonWs);

        size_t ws = line.find_first_of(" \t");
        if (ws == std::string::npos) {
            continue;
        }
        std::string hashPart = line.substr(0, ws);
        std::string hashLower;
        if (!IsHexString(hashPart, hashLower)) {
            continue;
        }

        size_t nameStart = line.find_first_not_of(" \t*", ws);
        if (nameStart == std::string::npos) {
            continue;
        }
        std::string filePart = line.substr(nameStart);
        // Strip optional leading ./ or folder prefix if present.
        size_t slashPos = filePart.find_last_of("/\\");
        std::string basePart = (slashPos == std::string::npos) ? filePart : filePart.substr(slashPos + 1);
        if (ToLowerAscii(filePart) == targetLower || ToLowerAscii(basePart) == targetLower) {
            outHexLower = hashLower;
            return true;
        }
    }

    return false;
}

std::wstring ExtractReleaseTagFromUrl(const std::wstring& url) {
    const std::wstring marker = L"/releases/download/";
    size_t idx = url.find(marker);
    if (idx == std::wstring::npos) {
        return L"";
    }
    size_t tagStart = idx + marker.size();
    size_t tagEnd = url.find(L'/', tagStart);
    if (tagEnd == std::wstring::npos || tagEnd <= tagStart) {
        return L"";
    }
    std::wstring tag = url.substr(tagStart, tagEnd - tagStart);
    // Guard against path traversal characters in redirected tag strings.
    for (wchar_t ch : tag) {
        if (ch == L'?' || ch == L'#' || ch == L'\\' || ch <= 0x1F) {
            return L"";
        }
    }
    return tag;
}

std::wstring StripLeadingV(const std::wstring& tag) {
    if (tag.size() > 1 && (tag[0] == L'v' || tag[0] == L'V')) {
        return tag.substr(1);
    }
    return tag;
}

bool ComputeSha256Hex(const void* data,
                      size_t size,
                      std::string& outHexLower,
                      std::wstring& outError) {
    outHexLower.clear();
    BCRYPT_ALG_HANDLE hAlg = nullptr;
    BCRYPT_HASH_HANDLE hHash = nullptr;
    NTSTATUS status = BCryptOpenAlgorithmProvider(&hAlg, BCRYPT_SHA256_ALGORITHM, nullptr, 0);
    if (status < 0) {
        outError = L"BCryptOpenAlgorithmProvider failed: 0x" + std::to_wstring(static_cast<uint32_t>(status));
        return false;
    }

    DWORD objLen = 0;
    DWORD cbData = 0;
    status = BCryptGetProperty(hAlg, BCRYPT_OBJECT_LENGTH, reinterpret_cast<PUCHAR>(&objLen),
                               sizeof(objLen), &cbData, 0);
    if (status < 0 || objLen == 0) {
        BCryptCloseAlgorithmProvider(hAlg, 0);
        outError = L"BCryptGetProperty(OBJECT_LENGTH) failed.";
        return false;
    }

    DWORD hashLen = 0;
    status = BCryptGetProperty(hAlg, BCRYPT_HASH_LENGTH, reinterpret_cast<PUCHAR>(&hashLen),
                               sizeof(hashLen), &cbData, 0);
    if (status < 0 || hashLen != 32) {
        BCryptCloseAlgorithmProvider(hAlg, 0);
        outError = L"Unexpected SHA-256 digest length.";
        return false;
    }

    std::vector<UCHAR> hashObj(objLen);
    std::vector<UCHAR> digest(hashLen);
    status = BCryptCreateHash(hAlg, &hHash, hashObj.data(), objLen, nullptr, 0, 0);
    if (status < 0) {
        BCryptCloseAlgorithmProvider(hAlg, 0);
        outError = L"BCryptCreateHash failed.";
        return false;
    }

    if (size > 0 && data) {
        const auto* ptr = reinterpret_cast<const UCHAR*>(data);
        size_t remaining = size;
        while (remaining > 0) {
            ULONG chunk = static_cast<ULONG>(std::min<size_t>(remaining, 1u << 24));
            status = BCryptHashData(hHash, const_cast<PUCHAR>(ptr), chunk, 0);
            if (status < 0) {
                BCryptDestroyHash(hHash);
                BCryptCloseAlgorithmProvider(hAlg, 0);
                outError = L"BCryptHashData failed.";
                return false;
            }
            ptr += chunk;
            remaining -= chunk;
        }
    }

    status = BCryptFinishHash(hHash, digest.data(), hashLen, 0);
    BCryptDestroyHash(hHash);
    BCryptCloseAlgorithmProvider(hAlg, 0);
    if (status < 0) {
        outError = L"BCryptFinishHash failed.";
        return false;
    }

    static constexpr char kHex[] = "0123456789abcdef";
    outHexLower.reserve(64);
    for (UCHAR b : digest) {
        outHexLower.push_back(kHex[(b >> 4) & 0xF]);
        outHexLower.push_back(kHex[b & 0xF]);
    }
    return true;
}

bool NormalizeAndValidateZipEntryPath(const std::string& rawUtf8,
                                      std::wstring& outRelPath) {
    outRelPath.clear();
    if (rawUtf8.empty()) {
        return false;
    }

    std::wstring wide;
    if (!Utf8ToWide(rawUtf8, wide)) {
        return false;
    }

    // Trim trailing directory slashes.
    while (!wide.empty() && (wide.back() == L'/' || wide.back() == L'\\')) {
        wide.pop_back();
    }
    if (wide.empty()) {
        return false;
    }

    // Reject leading slashes, drive colons, UNC prefixes, and control chars.
    if (wide.front() == L'/' || wide.front() == L'\\') {
        return false;
    }
    for (wchar_t ch : wide) {
        if (ch < 0x20 || ch == L':' || ch == L'*' || ch == L'?' ||
            ch == L'"' || ch == L'<' || ch == L'>' || ch == L'|') {
            return false;
        }
    }

    // Validate each slash-separated path segment (Zip-Slip protection).
    std::wstring normalized;
    size_t pos = 0;
    while (pos <= wide.size()) {
        size_t sep = wide.find_first_of(L"/\\", pos);
        if (sep == std::wstring::npos) {
            sep = wide.size();
        }
        std::wstring seg = wide.substr(pos, sep - pos);
        if (seg.empty() || seg == L"." || seg == L"..") {
            return false;
        }
        if (!normalized.empty()) {
            normalized.push_back(L'\\');
        }
        normalized += seg;
        if (sep == wide.size()) {
            break;
        }
        pos = sep + 1;
    }

    outRelPath = normalized;
    return !outRelPath.empty();
}

bool IsPreservedUserFile(const std::wstring& relPath) {
    return ToLowerWide(relPath) == L"config.ini";
}

bool EnsureDirectories(const std::wstring& dirPath, std::wstring& outError) {
    std::wstring clean = TrimTrailingSlashes(dirPath);
    if (clean.empty()) {
        outError = L"Target folder path is empty.";
        return false;
    }

    DWORD attr = GetFileAttributesW(clean.c_str());
    if (attr != INVALID_FILE_ATTRIBUTES) {
        if ((attr & FILE_ATTRIBUTE_DIRECTORY) != 0) {
            return true;
        }
        outError = L"Path exists and is not a folder: \"" + clean + L"\"";
        return false;
    }

    // Walk segments after optional drive root (e.g. "C:\").
    size_t start = 0;
    if (clean.size() >= 3 && clean[1] == L':' && (clean[2] == L'\\' || clean[2] == L'/')) {
        start = 3;
    }
    for (size_t i = start; i <= clean.size(); ++i) {
        if (i == clean.size() || clean[i] == L'\\' || clean[i] == L'/') {
            std::wstring sub = clean.substr(0, i);
            if (!sub.empty()) {
                if (!CreateDirectoryW(sub.c_str(), nullptr)) {
                    DWORD err = GetLastError();
                    if (err != ERROR_ALREADY_EXISTS) {
                        outError = L"Failed to create folder \"" + sub + L"\": " + FormatWin32Error(err);
                        return false;
                    }
                }
            }
        }
    }
    return true;
}

bool HttpGetBytes(const std::wstring& url,
                  std::vector<uint8_t>& outBytes,
                  std::vector<std::wstring>& outRedirects,
                  size_t maxBytes,
                  const ProgressCallback& onProgress,
                  const std::atomic<bool>* cancelFlag,
                  std::wstring& outError) {
    outBytes.clear();
    outRedirects.clear();

    URL_COMPONENTS uc{};
    uc.dwStructSize = sizeof(uc);
    uc.dwSchemeLength = static_cast<DWORD>(-1);
    uc.dwHostNameLength = static_cast<DWORD>(-1);
    uc.dwUrlPathLength = static_cast<DWORD>(-1);
    uc.dwExtraInfoLength = static_cast<DWORD>(-1);

    if (!WinHttpCrackUrl(url.c_str(), static_cast<DWORD>(url.size()), 0, &uc)) {
        outError = L"Invalid URL: " + url;
        return false;
    }
    if (uc.nScheme != INTERNET_SCHEME_HTTPS) {
        outError = L"Refusing non-HTTPS download URL: " + url;
        return false;
    }

    std::wstring host(uc.lpszHostName, uc.dwHostNameLength);
    std::wstring path;
    if (uc.lpszUrlPath && uc.dwUrlPathLength > 0) {
        path.assign(uc.lpszUrlPath, uc.dwUrlPathLength);
    } else {
        path = L"/";
    }
    if (uc.lpszExtraInfo && uc.dwExtraInfoLength > 0) {
        path.append(uc.lpszExtraInfo, uc.dwExtraInfoLength);
    }

    HINTERNET hSession = WinHttpOpen(L"ClashOfClanker-Installer/1.0",
                                     WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                     WINHTTP_NO_PROXY_NAME,
                                     WINHTTP_NO_PROXY_BYPASS,
                                     0);
    if (!hSession) {
        outError = L"WinHttpOpen failed: " + FormatWin32Error(GetLastError());
        return false;
    }

    // Prefer TLS 1.2 + 1.3; fall back cleanly if TLS 1.3 flag is unavailable on older Windows 10 builds.
    DWORD secProto = WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2 | WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3;
    if (!WinHttpSetOption(hSession, WINHTTP_OPTION_SECURE_PROTOCOLS, &secProto, sizeof(secProto))) {
        secProto = WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2;
        WinHttpSetOption(hSession, WINHTTP_OPTION_SECURE_PROTOCOLS, &secProto, sizeof(secProto));
    }

    WinHttpSetTimeouts(hSession, 15000, 15000, 30000, 60000);

    HINTERNET hConnect = WinHttpConnect(hSession, host.c_str(), uc.nPort, 0);
    if (!hConnect) {
        DWORD err = GetLastError();
        WinHttpCloseHandle(hSession);
        outError = L"Failed connecting to " + host + L": " + FormatWin32Error(err);
        return false;
    }

    HINTERNET hRequest = WinHttpOpenRequest(hConnect,
                                            L"GET",
                                            path.c_str(),
                                            nullptr,
                                            WINHTTP_NO_REFERER,
                                            WINHTTP_DEFAULT_ACCEPT_TYPES,
                                            WINHTTP_FLAG_SECURE | WINHTTP_FLAG_REFRESH);
    if (!hRequest) {
        DWORD err = GetLastError();
        WinHttpCloseHandle(hConnect);
        WinHttpCloseHandle(hSession);
        outError = L"WinHttpOpenRequest failed: " + FormatWin32Error(err);
        return false;
    }

    DWORD redirPolicy = WINHTTP_OPTION_REDIRECT_POLICY_DISALLOW_HTTPS_TO_HTTP;
    WinHttpSetOption(hRequest, WINHTTP_OPTION_REDIRECT_POLICY, &redirPolicy, sizeof(redirPolicy));

    RedirectCaptureContext redirCtx{&outRedirects};
    DWORD_PTR ctxPtr = reinterpret_cast<DWORD_PTR>(&redirCtx);
    WinHttpSetOption(hRequest, WINHTTP_OPTION_CONTEXT_VALUE, &ctxPtr, sizeof(ctxPtr));
    WinHttpSetStatusCallback(hRequest, HttpStatusCallback, WINHTTP_CALLBACK_FLAG_REDIRECT, 0);

    auto cleanup = [&]() {
        WinHttpSetStatusCallback(hRequest, nullptr, WINHTTP_CALLBACK_FLAG_ALL_NOTIFICATIONS, 0);
        WinHttpCloseHandle(hRequest);
        WinHttpCloseHandle(hConnect);
        WinHttpCloseHandle(hSession);
    };

    if (cancelFlag && cancelFlag->load()) {
        cleanup();
        outError = L"Installation cancelled.";
        return false;
    }

    if (!WinHttpSendRequest(hRequest,
                            WINHTTP_NO_ADDITIONAL_HEADERS,
                            0,
                            WINHTTP_NO_REQUEST_DATA,
                            0,
                            0,
                            0)) {
        DWORD err = GetLastError();
        cleanup();
        outError = L"Network request failed: " + FormatWin32Error(err);
        return false;
    }

    if (!WinHttpReceiveResponse(hRequest, nullptr)) {
        DWORD err = GetLastError();
        cleanup();
        outError = L"No response from server: " + FormatWin32Error(err);
        return false;
    }

    DWORD statusCode = 0;
    DWORD statusSize = sizeof(statusCode);
    if (!WinHttpQueryHeaders(hRequest,
                             WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                             WINHTTP_HEADER_NAME_BY_INDEX,
                             &statusCode,
                             &statusSize,
                             WINHTTP_NO_HEADER_INDEX)) {
        DWORD err = GetLastError();
        cleanup();
        outError = L"Failed reading HTTP status: " + FormatWin32Error(err);
        return false;
    }

    if (statusCode != 200) {
        cleanup();
        outError = L"Download failed with HTTP status " + std::to_wstring(statusCode) + L" for " + url;
        return false;
    }

    uint64_t totalSize = 0;
    wchar_t lenBuf[32]{};
    DWORD lenBufBytes = sizeof(lenBuf);
    if (WinHttpQueryHeaders(hRequest,
                            WINHTTP_QUERY_CONTENT_LENGTH,
                            WINHTTP_HEADER_NAME_BY_INDEX,
                            lenBuf,
                            &lenBufBytes,
                            WINHTTP_NO_HEADER_INDEX)) {
        totalSize = _wcstoui64(lenBuf, nullptr, 10);
        if (totalSize > maxBytes) {
            cleanup();
            outError = L"Remote file exceeds safety size limit.";
            return false;
        }
        if (totalSize > 0) {
            outBytes.reserve(static_cast<size_t>(totalSize));
        }
    }

    for (;;) {
        if (cancelFlag && cancelFlag->load()) {
            cleanup();
            outError = L"Installation cancelled.";
            return false;
        }

        DWORD avail = 0;
        if (!WinHttpQueryDataAvailable(hRequest, &avail)) {
            DWORD err = GetLastError();
            cleanup();
            outError = L"Error checking network data: " + FormatWin32Error(err);
            return false;
        }
        if (avail == 0) {
            break;
        }

        while (avail > 0) {
            if (cancelFlag && cancelFlag->load()) {
                cleanup();
                outError = L"Installation cancelled.";
                return false;
            }
            DWORD toRead = std::min<DWORD>(avail, 64 * 1024);
            if (outBytes.size() + toRead > maxBytes) {
                cleanup();
                outError = L"Downloaded payload exceeded safety size limit.";
                return false;
            }
            size_t oldSize = outBytes.size();
            outBytes.resize(oldSize + toRead);
            DWORD readBytes = 0;
            if (!WinHttpReadData(hRequest, outBytes.data() + oldSize, toRead, &readBytes)) {
                DWORD err = GetLastError();
                cleanup();
                outError = L"Error reading network stream: " + FormatWin32Error(err);
                return false;
            }
            outBytes.resize(oldSize + readBytes);
            if (readBytes == 0) {
                break;
            }
            avail -= std::min<DWORD>(avail, readBytes);
            if (onProgress) {
                onProgress(outBytes.size(), totalSize, L"Downloading release...");
            }
        }
    }

    cleanup();
    return true;
}

bool DownloadAndVerifyLatestRelease(std::vector<uint8_t>& outZipBytes,
                                    std::wstring& outVersion,
                                    const ProgressCallback& onProgress,
                                    const std::atomic<bool>* cancelFlag,
                                    std::wstring& outError) {
    outZipBytes.clear();
    outVersion.clear();

    if (onProgress) {
        onProgress(5, 100, L"Checking latest release checksums...");
    }

    std::vector<uint8_t> sumsBytes;
    std::vector<std::wstring> redirects;
    if (!HttpGetBytes(kChecksumsUrl, sumsBytes, redirects, kMaxChecksumsBytes, nullptr, cancelFlag, outError)) {
        return false;
    }

    std::wstring tag;
    for (const auto& redirUrl : redirects) {
        std::wstring candidate = ExtractReleaseTagFromUrl(redirUrl);
        if (!candidate.empty()) {
            tag = candidate;
            break;
        }
    }
    if (!tag.empty()) {
        outVersion = StripLeadingV(tag);
    } else {
        outVersion = L"latest";
    }

    std::string sumsText(reinterpret_cast<const char*>(sumsBytes.data()), sumsBytes.size());
    std::string expectedHex;
    if (!ParseSha256ForFile(sumsText, kPortableName, expectedHex)) {
        outError = L"SHA256SUMS.txt did not contain a valid digest for ClashOfClanker-Portable.zip.";
        return false;
    }

    // Use the pinned tag discovered alongside SHA256SUMS.txt so release race conditions cannot mismatch hashes.
    std::wstring zipUrl = tag.empty()
        ? std::wstring(kPortableLatestFallbackUrl)
        : (std::wstring(kPortableBaseUrlPrefix) + tag + L"/" + L"ClashOfClanker-Portable.zip");

    if (onProgress) {
        std::wstring verLabel = tag.empty() ? L"latest" : tag;
        onProgress(10, 100, L"Downloading Clash of Clanker " + verLabel + L"...");
    }

    std::vector<std::wstring> zipRedirects;
    auto dlProgress = [&](uint64_t done, uint64_t total, const std::wstring&) {
        if (!onProgress) {
            return;
        }
        uint64_t pct = 20;
        if (total > 0) {
            pct = 10 + (done * 65) / total;
            if (pct > 75) {
                pct = 75;
            }
        }
        double mbDone = static_cast<double>(done) / (1024.0 * 1024.0);
        wchar_t msg[128]{};
        if (total > 0) {
            double mbTotal = static_cast<double>(total) / (1024.0 * 1024.0);
            swprintf_s(msg, L"Downloading Clash of Clanker (%s)... %.2f / %.2f MB",
                       tag.empty() ? L"latest" : tag.c_str(), mbDone, mbTotal);
        } else {
            swprintf_s(msg, L"Downloading Clash of Clanker (%s)... %.2f MB",
                       tag.empty() ? L"latest" : tag.c_str(), mbDone);
        }
        onProgress(pct, 100, msg);
    };

    if (!HttpGetBytes(zipUrl, outZipBytes, zipRedirects, kMaxPortableZipBytes, dlProgress, cancelFlag, outError)) {
        outZipBytes.clear();
        return false;
    }

    if (onProgress) {
        onProgress(78, 100, L"Verifying SHA-256 signature...");
    }

    std::string actualHex;
    if (!ComputeSha256Hex(outZipBytes.data(), outZipBytes.size(), actualHex, outError)) {
        outZipBytes.clear();
        return false;
    }

    if (actualHex != expectedHex) {
        outZipBytes.clear();
        std::wstring expW, actW;
        Utf8ToWide(expectedHex, expW);
        Utf8ToWide(actualHex, actW);
        outError = L"SHA-256 verification failed for ClashOfClanker-Portable.zip.\nExpected: " +
                   expW + L"\nActual:   " + actW;
        return false;
    }

    return true;
}

bool ExtractPortableZipToDir(const uint8_t* zipData,
                             size_t zipSize,
                             const std::wstring& installDir,
                             const ProgressCallback& onProgress,
                             const std::atomic<bool>* cancelFlag,
                             std::wstring& outError) {
    if (!zipData || zipSize == 0) {
        outError = L"Archive buffer is empty.";
        return false;
    }

    std::wstring cleanInstallDir = TrimTrailingSlashes(installDir);
    if (!EnsureDirectories(cleanInstallDir, outError)) {
        return false;
    }

    mz_zip_archive zip{};
    if (!mz_zip_reader_init_mem(&zip, zipData, zipSize, 0)) {
        outError = L"Downloaded ZIP archive is corrupt or unreadable.";
        return false;
    }

    auto closeZip = [&]() { mz_zip_reader_end(&zip); };

    const mz_uint numFiles = mz_zip_reader_get_num_files(&zip);
    if (numFiles == 0) {
        closeZip();
        outError = L"Downloaded ZIP archive contains no entries.";
        return false;
    }

    for (mz_uint i = 0; i < numFiles; ++i) {
        if (cancelFlag && cancelFlag->load()) {
            closeZip();
            outError = L"Installation cancelled.";
            return false;
        }

        mz_zip_archive_file_stat stat{};
        if (!mz_zip_reader_file_stat(&zip, i, &stat)) {
            closeZip();
            outError = L"Failed reading entry metadata inside ZIP archive.";
            return false;
        }

        std::wstring relPath;
        if (!NormalizeAndValidateZipEntryPath(stat.m_filename, relPath)) {
            closeZip();
            std::wstring badName;
            Utf8ToWide(stat.m_filename, badName);
            outError = L"Rejected unsafe path inside archive: \"" + badName + L"\"";
            return false;
        }

        std::wstring destPath = JoinPath(cleanInstallDir, relPath);
        if (mz_zip_reader_is_file_a_directory(&zip, i)) {
            if (!EnsureDirectories(destPath, outError)) {
                closeZip();
                return false;
            }
            continue;
        }

        if (IsPreservedUserFile(relPath) &&
            GetFileAttributesW(destPath.c_str()) != INVALID_FILE_ATTRIBUTES) {
            continue;
        }

        size_t slash = destPath.find_last_of(L"\\/");
        if (slash != std::wstring::npos) {
            if (!EnsureDirectories(destPath.substr(0, slash), outError)) {
                closeZip();
                return false;
            }
        }

        size_t uncompSize = 0;
        // flags = 0 enables miniz CRC-32 validation during decompression.
        void* heapBuf = mz_zip_reader_extract_to_heap(&zip, i, &uncompSize, 0);
        if (!heapBuf) {
            mz_zip_error err = mz_zip_get_last_error(&zip);
            const char* errStr = mz_zip_get_error_string(err);
            std::wstring errW;
            Utf8ToWide(errStr ? errStr : "unknown miniz error", errW);
            closeZip();
            outError = L"Failed extracting \"" + relPath + L"\": " + errW;
            return false;
        }

        bool ok = WriteAllBytes(destPath,
                                reinterpret_cast<const uint8_t*>(heapBuf),
                                uncompSize,
                                outError);
        mz_free(heapBuf);
        if (!ok) {
            closeZip();
            return false;
        }

        if (onProgress) {
            uint64_t pct = 80 + ((static_cast<uint64_t>(i) + 1) * 18) / numFiles;
            if (pct > 98) {
                pct = 98;
            }
            onProgress(pct, 100, L"Extracting files...");
        }
    }

    closeZip();

    std::wstring mainExe = JoinPath(cleanInstallDir, L"ClashOfClanker.exe");
    DWORD exeAttr = GetFileAttributesW(mainExe.c_str());
    if (exeAttr == INVALID_FILE_ATTRIBUTES || (exeAttr & FILE_ATTRIBUTE_DIRECTORY) != 0) {
        outError = L"Archive did not contain ClashOfClanker.exe after extraction.";
        return false;
    }

    return true;
}

}  // namespace coc_installer
