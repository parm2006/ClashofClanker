$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot

# 1. Verify pinned permanent setup binary matches its committed .sha256
$PinnedExe = Join-Path $RepoRoot 'packaging\web\ClashOfClankerSetup.exe'
$PinnedSha = Join-Path $RepoRoot 'packaging\web\ClashOfClankerSetup.exe.sha256'
if (!(Test-Path -LiteralPath $PinnedExe -PathType Leaf)) { throw 'Missing packaging\web\ClashOfClankerSetup.exe' }
if (!(Test-Path -LiteralPath $PinnedSha -PathType Leaf)) { throw 'Missing packaging\web\ClashOfClankerSetup.exe.sha256' }
$ExpectedPin = ((Get-Content -LiteralPath $PinnedSha -TotalCount 1) -split '\s+')[0].ToLowerInvariant()
$ActualPin = (Get-FileHash -Algorithm SHA256 -LiteralPath $PinnedExe).Hash.ToLowerInvariant()
if ($ActualPin -ne $ExpectedPin) {
    throw "Pinned ClashOfClankerSetup.exe SHA-256 mismatch: expected $ExpectedPin, got $ActualPin"
}

# 2. Verify deprecated installer/branch artifacts are removed
foreach ($oldFile in @(
    '.github\workflows\installer.yml',
    'packaging\ClashOfClanker.iss',
    'packaging\ClashOfClanker.nsi'
)) {
    if (Test-Path -LiteralPath (Join-Path $RepoRoot $oldFile)) {
        throw "Deprecated installer file should be removed: $oldFile"
    }
}

# 3. Verify version consistency across AHK, Rust Cargo/WinResource, and website JSON-LD
$BotAhk = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'ADBcoc_bot.ahk')
if ($BotAhk -notmatch ';@Ahk2Exe-SetVersion (\d+\.\d+\.\d+)\.0') {
    throw 'Missing @Ahk2Exe-SetVersion in ADBcoc_bot.ahk'
}
$AhkHeaderVer = $Matches[1]
if ($BotAhk -notmatch 'global BOT_VERSION := "(\d+\.\d+\.\d+)"') {
    throw 'Missing global BOT_VERSION in ADBcoc_bot.ahk'
}
$BotVarVer = $Matches[1]
if ($AhkHeaderVer -ne $BotVarVer) {
    throw "ADBcoc_bot.ahk @Ahk2Exe-SetVersion ($AhkHeaderVer) != BOT_VERSION ($BotVarVer)"
}

$CargoToml = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'src\vision_rs\Cargo.toml')
if ($CargoToml -notmatch '(?m)^version = "(\d+\.\d+\.\d+)"') {
    throw 'Missing version in src\vision_rs\Cargo.toml'
}
if ($Matches[1] -ne $BotVarVer) {
    throw "Cargo.toml version ($($Matches[1])) != BOT_VERSION ($BotVarVer)"
}

$BuildRs = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'src\vision_rs\build.rs')
if ($BuildRs -notmatch '"ProductVersion", "(\d+\.\d+\.\d+)"') {
    throw 'Missing ProductVersion in src\vision_rs\build.rs'
}
if ($Matches[1] -ne $BotVarVer) {
    throw "build.rs ProductVersion ($($Matches[1])) != BOT_VERSION ($BotVarVer)"
}

$IndexHtml = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'website\index.html')
if ($IndexHtml -notmatch '"softwareVersion":\s*"(\d+\.\d+\.\d+)"') {
    throw 'Missing softwareVersion in website\index.html'
}
if ($Matches[1] -ne $BotVarVer) {
    throw "website\index.html softwareVersion ($($Matches[1])) != BOT_VERSION ($BotVarVer)"
}
if ($IndexHtml -notmatch 'google-site-verification" content="AiB6LEmytm2HuwIow7iiQG_7K6pFsRf2hGeuXiLvHd8"') {
    throw 'Google site verification meta tag was altered or removed in website\index.html'
}

# 4. Verify zero Portable.zip, app-channel, or deprecated download/setup references
$ScanFiles = @()
$ScanFiles += Get-Item -LiteralPath (Join-Path $RepoRoot 'README.md')
$ScanFiles += Get-Item -LiteralPath (Join-Path $RepoRoot 'docs\Tutorial.md')
$ScanFiles += Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'website') -Recurse -File -Filter '*.html'
$ScanFiles += Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'packaging') -File -Include '*.ps1','*.h','*.cpp','*.rc'
$ScanFiles += Get-ChildItem -LiteralPath (Join-Path $RepoRoot '.github\workflows') -File -Filter '*.yml'
$ScanFiles += Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'src') -File -Filter '*.ahk'

$ForbiddenPatterns = @(
    'ClashOfClanker-Portable\.zip',
    'ClashOfClanker-Setup\.exe',
    'releases/download/setup/',
    'app-channel/latest\.txt',
    'raw\.githubusercontent\.com/parm2006/ClashofClanker/app-channel'
)
foreach ($f in $ScanFiles) {
    $content = Get-Content -Raw -LiteralPath $f.FullName
    foreach ($pat in $ForbiddenPatterns) {
        if ($content -match $pat) {
            throw "Forbidden deprecated reference '$pat' found in $($f.FullName)"
        }
    }
}

Write-Host "PASS: pinned setup hash, version alignment ($BotVarVer), GSC tag, and release/doc links verified."
