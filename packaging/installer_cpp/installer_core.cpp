#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "installer_core.h"

#include <windows.h>
#include <bcrypt.h>
#include <tlhelp32.h>
#include <winhttp.h>

#include <algorithm>
#include <cctype>
#include <cwchar>
#include <cwctype>
#include <string>
#include <vector>

#pragma warning(push, 3)
#include "third_party/miniz/miniz.h"
#pragma warning(pop)

namespace coc_installer {

namespace {

constexpr wchar_t kUserAgent[] = L"ClashOfClankerSetup/1.0";
constexpr const wchar_t* kAllowedHosts[] = {
    L"github.com",
    L"objects.githubusercontent.com",
    L"release-assets.githubusercontent.com",
};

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

bool IsHexDigest64(const std::string& s, std::string& outLower) {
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

bool IsDigitsSegment(const std::wstring& text, size_t begin, size_t end) {
    if (end <= begin || end - begin > 5) {
        return false;
    }
    for (size_t i = begin; i < end; ++i) {
        if (text[i] < L'0' || text[i] > L'9') {
            return false;
        }
    }
    return true;
}

struct ParsedUrl {
    bool https = false;
    INTERNET_PORT port = 0;
    std::wstring host;
    std::wstring path;
};

bool CrackUrlParts(const std::wstring& url, ParsedUrl& out) {
    URL_COMPONENTS uc{};
    uc.dwStructSize = sizeof(uc);
    uc.dwSchemeLength = static_cast<DWORD>(-1);
    uc.dwHostNameLength = static_cast<DWORD>(-1);
    uc.dwUrlPathLength = static_cast<DWORD>(-1);
    uc.dwExtraInfoLength = static_cast<DWORD>(-1);
    if (!WinHttpCrackUrl(url.c_str(), static_cast<DWORD>(url.size()), 0, &uc)) {
        return false;
    }
    out.https = (uc.nScheme == INTERNET_SCHEME_HTTPS);
    out.port = uc.nPort;
    if (uc.lpszHostName && uc.dwHostNameLength > 0) {
        out.host.assign(uc.lpszHostName, uc.dwHostNameLength);
    }
    if (uc.lpszUrlPath && uc.dwUrlPathLength > 0) {
        out.path.assign(uc.lpszUrlPath, uc.dwUrlPathLength);
    } else {
        out.path = L"/";
    }
    if (uc.lpszExtraInfo && uc.dwExtraInfoLength > 0) {
        out.path.append(uc.lpszExtraInfo, uc.dwExtraInfoLength);
    }
    return true;
}

bool IsAllowedParsedUrl(const ParsedUrl& u) {
    if (!u.https || u.port != INTERNET_DEFAULT_HTTPS_PORT || u.host.empty()) {
        return false;
    }
    for (const wchar_t* allowed : kAllowedHosts) {
        if (_wcsicmp(u.host.c_str(), allowed) == 0) {
            return true;
        }
    }
    return false;
}

std::wstring QueryHeaderString(HINTERNET hRequest, DWORD info) {
    DWORD bytes = 0;
    WinHttpQueryHeaders(hRequest, info, WINHTTP_HEADER_NAME_BY_INDEX,
                        WINHTTP_NO_OUTPUT_BUFFER, &bytes, WINHTTP_NO_HEADER_INDEX);
    if (GetLastError() != ERROR_INSUFFICIENT_BUFFER || bytes == 0) {
        return L"";
    }
    std::wstring val(bytes / sizeof(wchar_t) + 1, L'\0');
    if (!WinHttpQueryHeaders(hRequest, info, WINHTTP_HEADER_NAME_BY_INDEX,
                             &val[0], &bytes, WINHTTP_NO_HEADER_INDEX)) {
        return L"";
    }
    val.resize(wcslen(val.c_str()));
    return val;
}

std::wstring ResolveRedirectUrl(const ParsedUrl& current, const std::wstring& location) {
    if (location.empty()) {
        return L"";
    }
    if (location.front() == L'/') {
        return L"https://" + current.host + location;
    }
    return location;
}

bool HttpGetSingleHop(HINTERNET hSession,
                      const std::wstring& url,
                      bool readBody,
                      size_t maxBytes,
                      const ProgressCallback& onProgress,
                      const std::atomic<bool>* cancelFlag,
                      DWORD& outStatus,
                      std::wstring& outLocation,
                      std::vector<uint8_t>& outBytes,
                      std::wstring& outError) {
    outStatus = 0;
    outLocation.clear();
    outBytes.clear();

    ParsedUrl parsed{};
    if (!CrackUrlParts(url, parsed) || !IsAllowedParsedUrl(parsed)) {
        outError = L"Refused non-HTTPS or untrusted URL: " + url;
        return false;
    }

    HINTERNET hConnect = WinHttpConnect(hSession, parsed.host.c_str(), parsed.port, 0);
    if (!hConnect) {
        outError = L"Failed connecting to " + parsed.host + L": " + FormatWin32Error(GetLastError());
        return false;
    }

    HINTERNET hRequest = WinHttpOpenRequest(hConnect,
                                            L"GET",
                                            parsed.path.c_str(),
                                            nullptr,
                                            WINHTTP_NO_REFERER,
                                            WINHTTP_DEFAULT_ACCEPT_TYPES,
                                            WINHTTP_FLAG_SECURE | WINHTTP_FLAG_REFRESH);
    if (!hRequest) {
        DWORD err = GetLastError();
        WinHttpCloseHandle(hConnect);
        outError = L"WinHttpOpenRequest failed: " + FormatWin32Error(err);
        return false;
    }

    // Handle redirects manually so every single hop is validated against kAllowedHosts before connecting.
    DWORD disableRedirects = WINHTTP_DISABLE_REDIRECTS;
    WinHttpSetOption(hRequest, WINHTTP_OPTION_DISABLE_FEATURE, &disableRedirects, sizeof(disableRedirects));

    auto cleanup = [&]() {
        WinHttpCloseHandle(hRequest);
        WinHttpCloseHandle(hConnect);
    };

    if (cancelFlag && cancelFlag->load()) {
        cleanup();
        outError = L"Cancelled.";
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
        outError = L"No response from GitHub: " + FormatWin32Error(err);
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

    outStatus = statusCode;
    outLocation = ResolveRedirectUrl(parsed, QueryHeaderString(hRequest, WINHTTP_QUERY_LOCATION));

    if (!readBody || statusCode != 200) {
        cleanup();
        return true;
    }

    uint64_t declaredTotal = 0;
    std::wstring lenStr = QueryHeaderString(hRequest, WINHTTP_QUERY_CONTENT_LENGTH);
    if (!lenStr.empty()) {
        declaredTotal = _wcstoui64(lenStr.c_str(), nullptr, 10);
        if (declaredTotal > maxBytes) {
            cleanup();
            outError = L"Remote file exceeds safety size limit.";
            return false;
        }
        if (declaredTotal > 0) {
            outBytes.reserve(static_cast<size_t>(declaredTotal));
        }
    }

    for (;;) {
        if (cancelFlag && cancelFlag->load()) {
            cleanup();
            outError = L"Cancelled.";
            return false;
        }

        DWORD avail = 0;
        if (!WinHttpQueryDataAvailable(hRequest, &avail)) {
            DWORD err = GetLastError();
            cleanup();
            outError = L"Error reading network stream: " + FormatWin32Error(err);
            return false;
        }
        if (avail == 0) {
            break;
        }

        while (avail > 0) {
            if (cancelFlag && cancelFlag->load()) {
                cleanup();
                outError = L"Cancelled.";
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
                onProgress(outBytes.size(), declaredTotal, L"Downloading release...");
            }
        }
    }

    cleanup();
    if (declaredTotal != 0 && outBytes.size() != declaredTotal) {
        outError = L"Downloaded file was incomplete.";
        outBytes.clear();
        return false;
    }
    return true;
}

HINTERNET OpenWinHttpSession(std::wstring& outError) {
    HINTERNET hSession = WinHttpOpen(kUserAgent,
                                     WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                     WINHTTP_NO_PROXY_NAME,
                                     WINHTTP_NO_PROXY_BYPASS,
                                     0);
    if (!hSession) {
        hSession = WinHttpOpen(kUserAgent,
                               WINHTTP_ACCESS_TYPE_DEFAULT_PROXY,
                               WINHTTP_NO_PROXY_NAME,
                               WINHTTP_NO_PROXY_BYPASS,
                               0);
    }
    if (!hSession) {
        outError = L"WinHttpOpen failed: " + FormatWin32Error(GetLastError());
        return nullptr;
    }

    DWORD secProto = WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2 | WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3;
    if (!WinHttpSetOption(hSession, WINHTTP_OPTION_SECURE_PROTOCOLS, &secProto, sizeof(secProto))) {
        secProto = WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2;
        WinHttpSetOption(hSession, WINHTTP_OPTION_SECURE_PROTOCOLS, &secProto, sizeof(secProto));
    }
    WinHttpSetTimeouts(hSession, 15000, 15000, 30000, 60000);
    return hSession;
}

bool HttpGetFollowed(HINTERNET hSession,
                     const std::wstring& startUrl,
                     size_t maxBytes,
                     const ProgressCallback& onProgress,
                     const std::atomic<bool>* cancelFlag,
                     std::vector<uint8_t>& outBytes,
                     std::wstring& outError) {
    std::wstring currentUrl = startUrl;
    for (int hop = 0; hop < 8; ++hop) {
        DWORD status = 0;
        std::wstring location;
        if (!HttpGetSingleHop(hSession, currentUrl, true, maxBytes, onProgress, cancelFlag,
                              status, location, outBytes, outError)) {
            return false;
        }
        if (status == 200) {
            return true;
        }
        if (status == 301 || status == 302 || status == 303 || status == 307 || status == 308) {
            if (location.empty() || !IsAllowedHttpsUrl(location)) {
                outError = L"Blocked unsafe redirect while fetching release.";
                return false;
            }
            currentUrl = location;
            continue;
        }
        outError = L"Download failed with HTTP status " + std::to_wstring(status) + L" for " + currentUrl;
        return false;
    }
    outError = L"Too many redirects while fetching release from GitHub.";
    return false;
}

bool WriteAllBytes(const std::wstring& filePath,
                   const uint8_t* data,
                   size_t size,
                   std::wstring& outError) {
    HANDLE hFile = INVALID_HANDLE_VALUE;
    DWORD lastErr = 0;
    for (int attempt = 0; attempt < 10; ++attempt) {
        hFile = CreateFileW(filePath.c_str(),
                            GENERIC_WRITE,
                            0,
                            nullptr,
                            CREATE_ALWAYS,
                            FILE_ATTRIBUTE_NORMAL,
                            nullptr);
        if (hFile != INVALID_HANDLE_VALUE) {
            break;
        }
        lastErr = GetLastError();
        if (lastErr != ERROR_SHARING_VIOLATION &&
            lastErr != ERROR_LOCK_VIOLATION &&
            lastErr != ERROR_ACCESS_DENIED) {
            break;
        }
        Sleep(200);
    }

    if (hFile == INVALID_HANDLE_VALUE) {
        if (lastErr == ERROR_SHARING_VIOLATION ||
            lastErr == ERROR_LOCK_VIOLATION ||
            lastErr == ERROR_ACCESS_DENIED) {
            outError = L"Cannot write \"" + filePath +
                       L"\" (it may still be running). Close Clash of Clanker and try again. (" +
                       FormatWin32Error(lastErr) + L")";
        } else {
            outError = L"Failed to create \"" + filePath + L"\": " + FormatWin32Error(lastErr);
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

struct EnumCloseData {
    const std::vector<DWORD>* pids;
};

BOOL CALLBACK EnumCloseWindowsProc(HWND hwnd, LPARAM lParam) {
    auto* data = reinterpret_cast<EnumCloseData*>(lParam);
    if (!data || !data->pids) {
        return FALSE;
    }
    DWORD wndPid = 0;
    GetWindowThreadProcessId(hwnd, &wndPid);
    for (DWORD pid : *data->pids) {
        if (wndPid == pid) {
            PostMessageW(hwnd, WM_CLOSE, 0, 0);
            break;
        }
    }
    return TRUE;
}

bool EndsWithIgnoreCase(const std::wstring& value, const std::wstring& suffix) {
    if (value.size() < suffix.size()) {
        return false;
    }
    return _wcsicmp(value.c_str() + (value.size() - suffix.size()), suffix.c_str()) == 0;
}

void CleanupStaleTempFilesInDir(const std::wstring& dirPath) {
    std::wstring pattern = JoinPath(dirPath, L"*");
    WIN32_FIND_DATAW fd{};
    HANDLE hFind = FindFirstFileW(pattern.c_str(), &fd);
    if (hFind == INVALID_HANDLE_VALUE) {
        return;
    }
    do {
        if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
            continue;
        }
        std::wstring name(fd.cFileName);
        if (name.find(L".old.") != std::wstring::npos ||
            name.find(L".new.") != std::wstring::npos) {
            std::wstring full = JoinPath(dirPath, name);
            SetFileAttributesW(full.c_str(), FILE_ATTRIBUTE_NORMAL);
            DeleteFileW(full.c_str());
        }
    } while (FindNextFileW(hFind, &fd));
    FindClose(hFind);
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

bool WideToUtf8(const std::wstring& wide, std::string& outUtf8) {
    if (wide.empty()) {
        outUtf8.clear();
        return true;
    }
    int needed = WideCharToMultiByte(CP_UTF8, 0,
                                     wide.data(), static_cast<int>(wide.size()),
                                     nullptr, 0, nullptr, nullptr);
    if (needed <= 0) {
        return false;
    }
    outUtf8.resize(static_cast<size_t>(needed));
    int converted = WideCharToMultiByte(CP_UTF8, 0,
                                        wide.data(), static_cast<int>(wide.size()),
                                        &outUtf8[0], needed, nullptr, nullptr);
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

bool IsAllowedHttpsUrl(const std::wstring& url) {
    ParsedUrl parsed{};
    return CrackUrlParts(url, parsed) && IsAllowedParsedUrl(parsed);
}

bool IsStableVersion(const std::wstring& version) {
    const size_t first = version.find(L'.');
    if (first == std::wstring::npos) {
        return false;
    }
    const size_t second = version.find(L'.', first + 1);
    if (second == std::wstring::npos) {
        return false;
    }
    return IsDigitsSegment(version, 0, first) &&
           IsDigitsSegment(version, first + 1, second) &&
           IsDigitsSegment(version, second + 1, version.size());
}

bool ParseLatestTagRedirect(const std::wstring& location, std::wstring& outVersion) {
    outVersion.clear();
    if (location.empty()) {
        return false;
    }
    size_t stopPos = location.find_first_of(L"?#");
    std::wstring clean = (stopPos == std::wstring::npos) ? location : location.substr(0, stopPos);
    while (!clean.empty() && clean.back() == L'/') {
        clean.pop_back();
    }

    const std::wstring fullPrefix(kTagPrefix);
    const std::wstring relPrefix(kTagRelativePrefix);
    std::wstring candidate;
    if (clean.size() > fullPrefix.size() && clean.compare(0, fullPrefix.size(), fullPrefix) == 0) {
        candidate = clean.substr(fullPrefix.size());
    } else if (clean.size() > relPrefix.size() && clean.compare(0, relPrefix.size(), relPrefix) == 0) {
        candidate = clean.substr(relPrefix.size());
    } else {
        return false;
    }

    if (!IsStableVersion(candidate)) {
        return false;
    }
    outVersion = candidate;
    return true;
}

bool ParseSha256SumsForFile(const std::string& sumsText,
                            const std::wstring& targetFilename,
                            std::string& outHexLower) {
    outHexLower.clear();
    std::string targetUtf8;
    if (targetFilename.empty() || !WideToUtf8(targetFilename, targetUtf8)) {
        return false;
    }

    size_t pos = 0;
    if (sumsText.size() >= 3 &&
        static_cast<unsigned char>(sumsText[0]) == 0xEF &&
        static_cast<unsigned char>(sumsText[1]) == 0xBB &&
        static_cast<unsigned char>(sumsText[2]) == 0xBF) {
        pos = 3;
    }

    std::vector<std::string> matches;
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
        size_t start = 0;
        while (start < line.size() && (line[start] == ' ' || line[start] == '\t')) {
            ++start;
        }
        line = line.substr(start);
        if (line.size() < 66) {
            continue;
        }

        std::string digestPart = line.substr(0, 64);
        std::string hexLower;
        if (!IsHexDigest64(digestPart, hexLower)) {
            continue;
        }
        size_t nameStart = 64;
        while (nameStart < line.size() && (line[nameStart] == ' ' || line[nameStart] == '\t')) {
            ++nameStart;
        }
        if (nameStart == 64) {
            continue;
        }
        if (nameStart < line.size() && line[nameStart] == '*') {
            ++nameStart;
        }
        std::string namePart = line.substr(nameStart);
        if (namePart == targetUtf8) {
            matches.push_back(hexLower);
        }
    }

    if (matches.size() != 1) {
        return false;
    }
    outHexLower = matches[0];
    return true;
}

bool ConstantTimeHexEqual(const std::string& a, const std::string& b) {
    if (a.size() != b.size() || a.empty()) {
        return false;
    }
    unsigned char diff = 0;
    for (size_t i = 0; i < a.size(); ++i) {
        diff |= static_cast<unsigned char>(a[i]) ^ static_cast<unsigned char>(b[i]);
    }
    return diff == 0;
}

std::wstring StripLeadingV(const std::wstring& tag) {
    if (tag.size() > 1 && (tag[0] == L'v' || tag[0] == L'V')) {
        return tag.substr(1);
    }
    return tag;
}

std::wstring NormalizePathForCompare(const std::wstring& path) {
    if (path.empty()) {
        return L"";
    }
    std::wstring cleaned = path;
    for (wchar_t& ch : cleaned) {
        if (ch == L'/') {
            ch = L'\\';
        }
    }
    if (cleaned.size() > 4 && cleaned.compare(0, 4, L"\\\\?\\") == 0) {
        cleaned = cleaned.substr(4);
    }

    DWORD needed = GetFullPathNameW(cleaned.c_str(), 0, nullptr, nullptr);
    std::wstring resolved = cleaned;
    if (needed > 0) {
        std::wstring buf(static_cast<size_t>(needed), L'\0');
        DWORD copied = GetFullPathNameW(cleaned.c_str(), needed, &buf[0], nullptr);
        if (copied > 0 && copied < needed) {
            buf.resize(copied);
            resolved = buf;
        }
    }
    return TrimTrailingSlashes(resolved);
}

bool IsSamePathIgnoreCase(const std::wstring& a, const std::wstring& b) {
    if (a.empty() || b.empty()) {
        return false;
    }
    std::wstring na = NormalizePathForCompare(a);
    std::wstring nb = NormalizePathForCompare(b);
    return !na.empty() && _wcsicmp(na.c_str(), nb.c_str()) == 0;
}

bool IsPathInsideDir(const std::wstring& candidatePath, const std::wstring& dirPath) {
    std::wstring normFile = NormalizePathForCompare(candidatePath);
    std::wstring normDir = NormalizePathForCompare(dirPath);
    if (normFile.empty() || normDir.empty()) {
        return false;
    }
    if (normDir.back() != L'\\') {
        normDir.push_back(L'\\');
    }
    if (normFile.size() <= normDir.size()) {
        return false;
    }
    return _wcsnicmp(normFile.c_str(), normDir.c_str(), normDir.size()) == 0;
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

    while (!wide.empty() && (wide.back() == L'/' || wide.back() == L'\\')) {
        wide.pop_back();
    }
    if (wide.empty()) {
        return false;
    }

    if (wide.front() == L'/' || wide.front() == L'\\') {
        return false;
    }
    for (wchar_t ch : wide) {
        if (ch < 0x20 || ch == L':' || ch == L'*' || ch == L'?' ||
            ch == L'"' || ch == L'<' || ch == L'>' || ch == L'|') {
            return false;
        }
    }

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

bool WriteUtf8FileAtomic(const std::wstring& filePath,
                         const std::string& utf8Content,
                         std::wstring& outError) {
    if (filePath.empty()) {
        outError = L"Output file path is empty.";
        return false;
    }
    std::wstring tmpPath = filePath + L".tmp";
    const uint8_t* ptr = utf8Content.empty()
        ? reinterpret_cast<const uint8_t*>("")
        : reinterpret_cast<const uint8_t*>(utf8Content.data());
    if (!WriteAllBytes(tmpPath, ptr, utf8Content.size(), outError)) {
        return false;
    }
    if (!MoveFileExW(tmpPath.c_str(), filePath.c_str(), MOVEFILE_REPLACE_EXISTING)) {
        DWORD err = GetLastError();
        DeleteFileW(tmpPath.c_str());
        outError = L"Failed replacing \"" + filePath + L"\": " + FormatWin32Error(err);
        return false;
    }
    return true;
}

bool ResolveLatestStableVersion(std::wstring& outVersion,
                                const std::atomic<bool>* cancelFlag,
                                std::wstring& outError) {
    outVersion.clear();
    HINTERNET hSession = OpenWinHttpSession(outError);
    if (!hSession) {
        return false;
    }

    DWORD status = 0;
    std::wstring location;
    std::vector<uint8_t> unused;
    bool ok = HttpGetSingleHop(hSession, kLatestReleaseUrl, false, 0, nullptr, cancelFlag,
                               status, location, unused, outError);
    WinHttpCloseHandle(hSession);
    if (!ok) {
        return false;
    }

    if (status < 300 || status > 399 || !ParseLatestTagRedirect(location, outVersion)) {
        outError = L"GitHub did not report a valid latest stable release.";
        return false;
    }
    return true;
}

bool DownloadAndVerifyLatestRelease(std::vector<uint8_t>& outPkgBytes,
                                    std::wstring& outVersion,
                                    const ProgressCallback& onProgress,
                                    const std::atomic<bool>* cancelFlag,
                                    std::wstring& outError) {
    outPkgBytes.clear();
    outVersion.clear();

    if (onProgress) {
        onProgress(5, 100, L"Checking latest GitHub release...");
    }

    HINTERNET hSession = OpenWinHttpSession(outError);
    if (!hSession) {
        return false;
    }

    DWORD status = 0;
    std::wstring location;
    std::vector<uint8_t> unused;
    bool ok = HttpGetSingleHop(hSession, kLatestReleaseUrl, false, 0, nullptr, cancelFlag,
                               status, location, unused, outError);
    if (!ok) {
        WinHttpCloseHandle(hSession);
        return false;
    }
    if (status < 300 || status > 399 || !ParseLatestTagRedirect(location, outVersion)) {
        WinHttpCloseHandle(hSession);
        outError = L"GitHub did not report a valid latest stable release.";
        return false;
    }

    const std::wstring verLabel = L"v" + outVersion;
    const std::wstring releaseBase = std::wstring(kDownloadPrefix) + outVersion + L"/";
    const std::wstring pkgName = L"ClashOfClanker-v" + outVersion + L".pkg";

    if (onProgress) {
        onProgress(8, 100, L"Reading SHA256SUMS.txt for " + verLabel + L"...");
    }

    std::vector<uint8_t> sumsBytes;
    if (!HttpGetFollowed(hSession, releaseBase + L"SHA256SUMS.txt", kMaxChecksumBytes,
                         nullptr, cancelFlag, sumsBytes, outError)) {
        WinHttpCloseHandle(hSession);
        return false;
    }

    std::string sumsText(reinterpret_cast<const char*>(sumsBytes.data()), sumsBytes.size());
    std::string expectedHex;
    if (!ParseSha256SumsForFile(sumsText, pkgName, expectedHex)) {
        WinHttpCloseHandle(hSession);
        outError = L"SHA256SUMS.txt on release " + verLabel + L" does not list " + pkgName + L".";
        return false;
    }

    if (onProgress) {
        onProgress(10, 100, L"Downloading Clash of Clanker " + verLabel + L"...");
    }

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
                       verLabel.c_str(), mbDone, mbTotal);
        } else {
            swprintf_s(msg, L"Downloading Clash of Clanker (%s)... %.2f MB",
                       verLabel.c_str(), mbDone);
        }
        onProgress(pct, 100, msg);
    };

    if (!HttpGetFollowed(hSession, releaseBase + pkgName, kMaxPackageBytes,
                         dlProgress, cancelFlag, outPkgBytes, outError)) {
        WinHttpCloseHandle(hSession);
        outPkgBytes.clear();
        return false;
    }
    WinHttpCloseHandle(hSession);

    if (onProgress) {
        onProgress(77, 100, L"Verifying SHA-256 signature...");
    }

    std::string actualHex;
    if (!ComputeSha256Hex(outPkgBytes.data(), outPkgBytes.size(), actualHex, outError)) {
        outPkgBytes.clear();
        return false;
    }

    if (!ConstantTimeHexEqual(actualHex, expectedHex)) {
        outPkgBytes.clear();
        std::wstring expW, actW;
        Utf8ToWide(expectedHex, expW);
        Utf8ToWide(actualHex, actW);
        outError = L"SHA-256 verification failed for " + pkgName +
                   L".\nExpected: " + expW + L"\nActual:   " + actW;
        return false;
    }

    return true;
}

bool ValidatePackageArchive(const uint8_t* pkgData,
                            size_t pkgSize,
                            std::wstring& outError) {
    if (!pkgData || pkgSize == 0) {
        outError = L"Package buffer is empty.";
        return false;
    }
    mz_zip_archive zip{};
    if (!mz_zip_reader_init_mem(&zip, pkgData, pkgSize, 0)) {
        outError = L"Downloaded package is corrupt or unreadable.";
        return false;
    }
    const mz_uint numFiles = mz_zip_reader_get_num_files(&zip);
    if (numFiles == 0) {
        mz_zip_reader_end(&zip);
        outError = L"Downloaded package archive contains no entries.";
        return false;
    }

    bool hasMainExe = false;
    bool hasVisionExe = false;
    for (mz_uint i = 0; i < numFiles; ++i) {
        mz_zip_archive_file_stat stat{};
        if (!mz_zip_reader_file_stat(&zip, i, &stat)) {
            mz_zip_reader_end(&zip);
            outError = L"Failed reading entry metadata inside package archive.";
            return false;
        }
        std::wstring relPath;
        if (!NormalizeAndValidateZipEntryPath(stat.m_filename, relPath)) {
            mz_zip_reader_end(&zip);
            outError = L"Rejected unsafe path inside package archive.";
            return false;
        }
        if (_wcsicmp(relPath.c_str(), L"ClashOfClanker.exe") == 0) {
            hasMainExe = true;
        } else if (_wcsicmp(relPath.c_str(), L"bin\\vision_hook.exe") == 0) {
            hasVisionExe = true;
        }
    }
    mz_zip_reader_end(&zip);

    if (!hasMainExe || !hasVisionExe) {
        outError = L"Package is missing required binaries (ClashOfClanker.exe / bin\\vision_hook.exe).";
        return false;
    }
    return true;
}

bool IsManagedAppProcessName(const std::wstring& exeNameOrPath) {
    if (exeNameOrPath.empty()) {
        return false;
    }
    size_t sep = exeNameOrPath.find_last_of(L"\\/");
    std::wstring base = (sep == std::wstring::npos) ? exeNameOrPath : exeNameOrPath.substr(sep + 1);
    return _wcsicmp(base.c_str(), L"ClashOfClanker.exe") == 0 ||
           _wcsicmp(base.c_str(), L"ClashOfClankerVisualizer.exe") == 0;
}

bool ReplaceFileWithBytes(const std::wstring& filePath,
                          const uint8_t* data,
                          size_t size,
                          std::wstring& outError) {
    HANDLE hFile = INVALID_HANDLE_VALUE;
    DWORD lastErr = 0;
    for (int attempt = 0; attempt < 20; ++attempt) {
        hFile = CreateFileW(filePath.c_str(),
                            GENERIC_WRITE,
                            0,
                            nullptr,
                            CREATE_ALWAYS,
                            FILE_ATTRIBUTE_NORMAL,
                            nullptr);
        if (hFile != INVALID_HANDLE_VALUE) {
            break;
        }
        lastErr = GetLastError();
        if (lastErr != ERROR_SHARING_VIOLATION &&
            lastErr != ERROR_LOCK_VIOLATION &&
            lastErr != ERROR_ACCESS_DENIED) {
            break;
        }
        Sleep(200);
    }

    if (hFile != INVALID_HANDLE_VALUE) {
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

    if (lastErr != ERROR_SHARING_VIOLATION &&
        lastErr != ERROR_LOCK_VIOLATION &&
        lastErr != ERROR_ACCESS_DENIED) {
        outError = L"Failed to create \"" + filePath + L"\": " + FormatWin32Error(lastErr);
        return false;
    }

    // Fallback for transient Defender scans or mapped EXE locks: stage beside
    // the target, rename the locked file aside, and move the new file in place.
    const std::wstring stamp = std::to_wstring(GetCurrentProcessId()) + L"." +
                               std::to_wstring(GetTickCount());
    const std::wstring tmpNew = filePath + L".new." + stamp;
    if (!WriteAllBytes(tmpNew, data, size, outError)) {
        return false;
    }

    const std::wstring oldPath = filePath + L".old." + std::to_wstring(GetTickCount());
    const bool targetExists = (GetFileAttributesW(filePath.c_str()) != INVALID_FILE_ATTRIBUTES);
    bool movedOld = false;
    if (targetExists) {
        if (!MoveFileExW(filePath.c_str(), oldPath.c_str(), MOVEFILE_REPLACE_EXISTING)) {
            DWORD moveOldErr = GetLastError();
            DeleteFileW(tmpNew.c_str());
            outError = L"Cannot replace \"" + filePath +
                       L"\" (it may still be running or locked). Close Clash of Clanker and try again. (" +
                       FormatWin32Error(moveOldErr) + L")";
            return false;
        }
        movedOld = true;
    }

    if (!MoveFileExW(tmpNew.c_str(), filePath.c_str(), MOVEFILE_REPLACE_EXISTING)) {
        DWORD moveNewErr = GetLastError();
        if (movedOld) {
            MoveFileExW(oldPath.c_str(), filePath.c_str(), MOVEFILE_REPLACE_EXISTING);
        }
        DeleteFileW(tmpNew.c_str());
        outError = L"Failed moving updated file into \"" + filePath + L"\": " +
                   FormatWin32Error(moveNewErr);
        return false;
    }

    if (movedOld) {
        if (!DeleteFileW(oldPath.c_str())) {
            MoveFileExW(oldPath.c_str(), nullptr, MOVEFILE_DELAY_UNTIL_REBOOT);
        }
    }
    return true;
}

bool StopRunningAppInDir(const std::wstring& installDir,
                         unsigned long targetPid,
                         std::wstring& outError) {
    struct ProcEntry {
        DWORD pid;
        HANDLE handle;
        bool canTerminate;
    };

    const DWORD selfPid = GetCurrentProcessId();
    bool closedAny = false;
    bool hadPermissionIssue = false;

    for (int pass = 0; pass < 3; ++pass) {
        HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if (snap == INVALID_HANDLE_VALUE) {
            outError = L"Failed enumerating running processes: " + FormatWin32Error(GetLastError());
            return false;
        }

        std::vector<DWORD> pids;
        std::vector<ProcEntry> entries;
        bool inaccessibleMatch = false;

        PROCESSENTRY32W pe{};
        pe.dwSize = sizeof(pe);
        if (Process32FirstW(snap, &pe)) {
            do {
                const DWORD pid = pe.th32ProcessID;
                if (pid == 0 || pid == selfPid) {
                    continue;
                }
                const bool isManagedName = IsManagedAppProcessName(pe.szExeFile);
                const bool isTargetPid = (targetPid != 0 && pid == targetPid);

                bool canTerminate = true;
                HANDLE hProc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE | PROCESS_TERMINATE,
                                           FALSE, pid);
                if (!hProc) {
                    if (isManagedName || isTargetPid) {
                        canTerminate = false;
                        hProc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE, FALSE, pid);
                    }
                    if (!hProc) {
                        if (isManagedName || isTargetPid) {
                            inaccessibleMatch = true;
                        }
                        continue;
                    }
                }

                std::wstring imgPath(MAX_PATH * 2, L'\0');
                DWORD len = static_cast<DWORD>(imgPath.size());
                const bool queried = (QueryFullProcessImageNameW(hProc, 0, &imgPath[0], &len) != FALSE);
                if (queried) {
                    imgPath.resize(len);
                } else {
                    imgPath.clear();
                }

                const bool insideDir = (!imgPath.empty() && IsPathInsideDir(imgPath, installDir));
                const bool isManagedPath = IsManagedAppProcessName(imgPath);
                const bool match = isManagedName || isManagedPath || insideDir ||
                                   (isTargetPid && imgPath.empty());

                if (match) {
                    if (!canTerminate) {
                        inaccessibleMatch = true;
                    }
                    pids.push_back(pid);
                    entries.push_back({pid, hProc, canTerminate});
                } else {
                    CloseHandle(hProc);
                }
            } while (Process32NextW(snap, &pe));
        }
        CloseHandle(snap);

        if (entries.empty()) {
            if (inaccessibleMatch) {
                hadPermissionIssue = true;
                if (pass < 2) {
                    Sleep(250);
                    continue;
                }
                outError = L"A Clash of Clanker instance is still running without permission to close it. "
                           L"Close it in Task Manager (or run the updater as Administrator) and try again.";
                return false;
            }
            if (closedAny) {
                Sleep(300);
            }
            return true;
        }

        closedAny = true;
        EnumCloseData enumData{&pids};
        EnumWindows(EnumCloseWindowsProc, reinterpret_cast<LPARAM>(&enumData));

        auto waitAllExited = [&](DWORD timeoutMs) {
            const DWORD startTick = GetTickCount();
            for (;;) {
                bool anyAlive = false;
                for (const ProcEntry& e : entries) {
                    if (WaitForSingleObject(e.handle, 0) != WAIT_OBJECT_0) {
                        anyAlive = true;
                        break;
                    }
                }
                if (!anyAlive) {
                    return true;
                }
                if (GetTickCount() - startTick >= timeoutMs) {
                    return false;
                }
                Sleep(100);
            }
        };

        if (!waitAllExited(2500)) {
            for (const ProcEntry& e : entries) {
                if (WaitForSingleObject(e.handle, 0) != WAIT_OBJECT_0) {
                    if (e.canTerminate) {
                        TerminateProcess(e.handle, 0);
                    } else {
                        hadPermissionIssue = true;
                    }
                }
            }
            waitAllExited(3500);
        }

        bool anyAlive = false;
        for (const ProcEntry& e : entries) {
            if (WaitForSingleObject(e.handle, 0) != WAIT_OBJECT_0) {
                anyAlive = true;
                if (!e.canTerminate) {
                    hadPermissionIssue = true;
                }
            }
            CloseHandle(e.handle);
        }

        if (inaccessibleMatch) {
            hadPermissionIssue = true;
        }

        if (pass < 2) {
            Sleep(250);
            continue;
        }

        if (anyAlive || inaccessibleMatch) {
            outError = hadPermissionIssue
                ? L"Clash of Clanker is still running (likely as Administrator) and could not be closed automatically. "
                  L"Close it in Task Manager or run the updater as Administrator, then try again."
                : L"Clash of Clanker could not be closed automatically. Close it manually and try again.";
            return false;
        }
    }

    if (closedAny) {
        Sleep(300);
    }
    return true;
}

bool ExtractPackageToDir(const uint8_t* pkgData,
                         size_t pkgSize,
                         const std::wstring& installDir,
                         const std::wstring& skipFilePath,
                         const ProgressCallback& onProgress,
                         const std::atomic<bool>* cancelFlag,
                         std::wstring& outError) {
    if (!pkgData || pkgSize == 0) {
        outError = L"Package buffer is empty.";
        return false;
    }

    std::wstring cleanInstallDir = TrimTrailingSlashes(installDir);
    if (!EnsureDirectories(cleanInstallDir, outError)) {
        return false;
    }
    CleanupStaleTempFilesInDir(cleanInstallDir);
    CleanupStaleTempFilesInDir(JoinPath(cleanInstallDir, L"bin"));

    mz_zip_archive zip{};
    if (!mz_zip_reader_init_mem(&zip, pkgData, pkgSize, 0)) {
        outError = L"Downloaded package is corrupt or unreadable.";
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

        // Never overwrite the currently running ClashOfClankerSetup.exe binary in-place.
        if (!skipFilePath.empty() && IsSamePathIgnoreCase(destPath, skipFilePath)) {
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

        bool ok = ReplaceFileWithBytes(destPath,
                                       reinterpret_cast<const uint8_t*>(heapBuf),
                                       uncompSize,
                                       outError);
        mz_free(heapBuf);
        if (!ok) {
            closeZip();
            return false;
        }

        if (onProgress) {
            uint64_t pct = 80 + ((static_cast<uint64_t>(i) + 1) * 17) / numFiles;
            if (pct > 97) {
                pct = 97;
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
