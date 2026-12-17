$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot

. (Join-Path $RepoRoot 'src\habumi_clash_installer.ps1')

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) {
        throw "Assertion failed: $Message"
    }
}

function New-ProtoVarintBytes {
    param([int64]$Value)
    $list = New-Object System.Collections.Generic.List[byte]
    [uint64]$v = [uint64]$Value
    while ($true) {
        $b = [byte]($v -band 0x7F)
        $v = $v -shr 7
        if ($v -eq 0) {
            $list.Add($b)
            break
        }
        $list.Add([byte]($b -bor 0x80))
    }
    return ,$list.ToArray()
}

function New-ProtoVarintField {
    param([int]$Field, [int64]$Value)
    $tag = New-ProtoVarintBytes -Value (($Field -shl 3) -bor 0)
    $val = New-ProtoVarintBytes -Value $Value
    return ,($tag + $val)
}

function New-ProtoBytesField {
    param([int]$Field, [byte[]]$Data)
    $tag = New-ProtoVarintBytes -Value (($Field -shl 3) -bor 2)
    $len = New-ProtoVarintBytes -Value $Data.Length
    return ,($tag + $len + $Data)
}

function New-ProtoStrField {
    param([int]$Field, [string]$Text)
    return ,(New-ProtoBytesField -Field $Field -Data ([System.Text.Encoding]::UTF8.GetBytes($Text)))
}

function Build-TestPureApkPayload {
    param(
        [string]$Pkg = 'com.supercell.clashofclans',
        [string]$VersionCode = '190032022',
        [string]$VersionName = '19.32.21',
        [string]$CertSha1 = '456120d30cda8720255b60d0324c7d154307f525',
        [string]$AssetSha1 = '297ecbfcf1db42e25c10ceb3cf254c3749d65fe3',
        [int64]$AssetSize = 882274373,
        [string]$AssetType = 'XAPK',
        [string]$Url = 'https://download.pureapk.com/b/XAPK/sample_package'
    )
    $asset = (New-ProtoStrField 3 $AssetSha1) +
             (New-ProtoVarintField 4 $AssetSize) +
             (New-ProtoStrField 8 $AssetType) +
             (New-ProtoStrField 9 $Url)
    $app = (New-ProtoStrField 4 $Pkg) +
           (New-ProtoStrField 5 $VersionCode) +
           (New-ProtoStrField 6 $VersionName) +
           (New-ProtoStrField 7 $CertSha1) +
           (New-ProtoBytesField 24 $asset)
    $f3 = New-ProtoBytesField 2 $app
    $f2 = (New-ProtoStrField 1 'version_list') + (New-ProtoBytesField 3 $f3)
    $f7 = New-ProtoBytesField 2 $f2
    $f1 = New-ProtoBytesField 7 $f7
    return ,(New-ProtoBytesField 1 $f1)
}

# 1. PureAPK protobuf parser: valid payload
$validPayload = Build-TestPureApkPayload
$parsed = Parse-PureApkLatestRelease -RawBytes $validPayload
Assert-True ($parsed.PackageName -eq 'com.supercell.clashofclans') 'Expected package name match'
Assert-True ($parsed.VersionCode -eq 190032022) 'Expected versionCode 190032022'
Assert-True ($parsed.VersionName -eq '19.32.21') 'Expected versionName 19.32.21'
Assert-True ($parsed.CertSha1 -eq '456120d30cda8720255b60d0324c7d154307f525') 'Expected Supercell cert SHA-1'
Assert-True ($parsed.AssetSha1 -eq '297ecbfcf1db42e25c10ceb3cf254c3749d65fe3') 'Expected asset SHA-1'
Assert-True ($parsed.AssetSize -eq 882274373) 'Expected asset size'
Assert-True ($parsed.AssetType -eq 'XAPK') 'Expected XAPK asset type'
Assert-True ($parsed.DownloadUrl -eq 'https://download.pureapk.com/b/XAPK/sample_package') 'Expected download URL'

# 2. PureAPK protobuf parser: reject mismatched signing cert and untrusted URL
$tamperedCert = Build-TestPureApkPayload -CertSha1 '0000000000000000000000000000000000000000'
$certRejected = $false
try {
    $null = Parse-PureApkLatestRelease -RawBytes $tamperedCert
} catch {
    $certRejected = $_.Exception.Message -match 'Signing certificate mismatch'
}
Assert-True $certRejected 'Tampered Supercell signing cert must be rejected'

$badUrl = Build-TestPureApkPayload -Url 'https://evil.example/clash.xapk'
$urlRejected = $false
try {
    $null = Parse-PureApkLatestRelease -RawBytes $badUrl
} catch {
    $urlRejected = $_.Exception.Message -match 'unexpected download URL'
}
Assert-True $urlRejected 'Untrusted download URL host must be rejected'

# 3. XAPK extraction, Zip-Slip protection, and ABI split filtering
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tempRoot = Join-Path $env:TEMP ("coc_habumi_installer_test_" + [System.Diagnostics.Process]::GetCurrentProcess().Id)
if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force }
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null

try {
    $xapkPath = Join-Path $tempRoot 'test.xapk'
    $zip = [System.IO.Compression.ZipFile]::Open($xapkPath, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        $manifestJson = '{"split_apks":[{"file":"com.supercell.clashofclans.apk"},{"file":"config.arm64_v8a.apk"},{"file":"config.x86_64.apk"},{"file":"config.hdpi.apk"},{"file":"install_time_asset_pack.apk"},{"file":"config.en.apk"}]}'
        foreach ($item in @(
            @('manifest.json', $manifestJson),
            @('com.supercell.clashofclans.apk', 'base'),
            @('config.arm64_v8a.apk', 'arm64'),
            @('config.x86_64.apk', 'x86_64'),
            @('config.hdpi.apk', 'hdpi'),
            @('install_time_asset_pack.apk', 'pack'),
            @('config.en.apk', 'en'),
            @('Android/obb/com.supercell.clashofclans/main.obb', 'obb')
        )) {
            $e = $zip.CreateEntry($item[0])
            $sw = New-Object System.IO.StreamWriter($e.Open())
            $sw.Write($item[1])
            $sw.Dispose()
        }
    } finally {
        $zip.Dispose()
    }

    $extractDir = Join-Path $tempRoot 'extracted'
    Expand-AndroidArchiveSafe -ArchivePath $xapkPath -DestinationDir $extractDir
    Assert-True (Test-Path -LiteralPath (Join-Path $extractDir 'Android\obb\com.supercell.clashofclans\main.obb')) 'OBB file should extract'

    $selected = Select-InstallApks -ExtractDir $extractDir -DeviceAbis @('arm64-v8a', 'armeabi-v7a')
    $names = @($selected | ForEach-Object { [System.IO.Path]::GetFileName($_) })
    Assert-True ($names[0] -eq 'com.supercell.clashofclans.apk') 'Base APK must be ordered first'
    Assert-True ($names -contains 'config.arm64_v8a.apk') 'arm64-v8a ABI split must be selected'
    Assert-True ($names -notcontains 'config.x86_64.apk') 'x86_64 ABI split must be excluded on ARM device'
    Assert-True ($names -contains 'install_time_asset_pack.apk') 'Asset pack APK must be kept'
    Assert-True ($names -contains 'config.hdpi.apk') 'Density split APK must be kept'

    $abiMissing = $false
    try {
        $null = Select-InstallApks -ExtractDir $extractDir -DeviceAbis @('x86')
    } catch {
        $abiMissing = $_.Exception.Message -match 'matching device ABIs'
    }
    Assert-True $abiMissing 'Missing matching ABI split must throw'

    $slipPath = Join-Path $tempRoot 'slip.xapk'
    $slipZip = [System.IO.Compression.ZipFile]::Open($slipPath, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        $e = $slipZip.CreateEntry('../../evil.apk')
        $sw = New-Object System.IO.StreamWriter($e.Open())
        $sw.Write('evil')
        $sw.Dispose()
    } finally {
        $slipZip.Dispose()
    }
    $slipBlocked = $false
    try {
        Expand-AndroidArchiveSafe -ArchivePath $slipPath -DestinationDir (Join-Path $tempRoot 'slip_out')
    } catch {
        $slipBlocked = $_.Exception.Message -match 'unsafe archive entry path'
    }
    Assert-True $slipBlocked 'Zip-Slip path traversal must be blocked'
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 4. Incompatible install detection
Assert-True (Test-IncompatibleInstallOutput 'adb: failed to install ... Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE: Signatures do not match]') 'Must detect INSTALL_FAILED_UPDATE_INCOMPATIBLE'
Assert-True (-not (Test-IncompatibleInstallOutput 'Success')) 'Must not flag Success as incompatible'

# 5. Habumi emulator release asset selector & SHA256SUMS parser
$fakeReleases = @(
    [PSCustomObject]@{
        tag_name = '0.3.0-rc.3'
        assets   = @(
            [PSCustomObject]@{ name = 'Habumi-0.3.0-rc.3-corresponding-source.zip'; size = 405222411; browser_download_url = 'https://github.com/Goribesh/Habumi/releases/download/0.3.0-rc.3/Habumi-0.3.0-rc.3-corresponding-source.zip' },
            [PSCustomObject]@{ name = 'Habumi-0.3.0-rc.3.zip'; size = 134113213; browser_download_url = 'https://github.com/Goribesh/Habumi/releases/download/0.3.0-rc.3/Habumi-0.3.0-rc.3.zip' },
            [PSCustomObject]@{ name = 'SHA256SUMS.txt'; size = 199; browser_download_url = 'https://github.com/Goribesh/Habumi/releases/download/0.3.0-rc.3/SHA256SUMS.txt' }
        )
    }
)
$habAssets = Select-HabumiReleaseAssets -Releases $fakeReleases
Assert-True ($habAssets.Tag -eq '0.3.0-rc.3') 'Expected latest Habumi release tag'
Assert-True ($habAssets.ZipName -eq 'Habumi-0.3.0-rc.3.zip') 'Must ignore corresponding-source zip and pick Habumi binary zip'

$goodHash = ('a' * 64)
$sumsText = "$goodHash  Habumi-0.3.0-rc.3.zip`n" + ('b' * 64) + "  Habumi-0.3.0-rc.3-corresponding-source.zip`n"
Assert-True ((Parse-HabumiSha256Sums -Content $sumsText -FileName 'Habumi-0.3.0-rc.3.zip') -eq $goodHash) 'Expected exact SHA-256 hash match for Habumi zip'
$missingSumThrown = $false
try { $null = Parse-HabumiSha256Sums -Content $sumsText -FileName 'Missing.zip' } catch { $missingSumThrown = $true }
Assert-True $missingSumThrown 'Missing file in SHA256SUMS.txt must throw'

# 6. Controller & packaging integration contracts
foreach ($rel in @('ADBcoc_bot.ahk', 'ADBcoc_bot_click_visualizer.ahk')) {
    $src = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot $rel)
    Assert-True ($src -match 'install\(\?:-\|\?-multiple\)\?' -or $src -match 'install\(\?:-multiple\)\?') "$rel must allow 300s timeout for install-multiple"
    Assert-True ($src -match 'display := GetADBDisplaySize\(\)' -and $src -match 'display\.width / 1280') "$rel SelectBattleSlot must scale by display size"
    Assert-True ($src -match 'ResolveHabumiBinDir\(\)') "$rel ResolveADBPath must check ResolveHabumiBinDir()"
    Assert-True ($src -match '(?s)RunBuilderBaseLoop\(\).*?RecoverHabumiAfterFlowError\(\)') "$rel RunBuilderBaseLoop must recover crashed Habumi"
}
$mainBot = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'ADBcoc_bot.ahk')
Assert-True ($mainBot -match '#include "src/habumi_clash_installer\.ahk"') 'ADBcoc_bot.ahk must include src/habumi_clash_installer.ahk'
Assert-True ($mainBot -match 'OpenHabumiClashInstaller') 'ADBcoc_bot.ahk must wire OpenHabumiClashInstaller on the ADB tab'
$ahkInstallerSrc = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'src\habumi_clash_installer.ahk')
Assert-True ($ahkInstallerSrc -match 'FullSetup' -and $ahkInstallerSrc -match 'InstallHabumi') 'src/habumi_clash_installer.ahk must expose FullSetup and InstallHabumi modes'

$buildScript = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'packaging\build_release.ps1')
Assert-True ($buildScript -match 'habumi_clash_installer\.ps1') 'build_release.ps1 must bundle habumi_clash_installer.ps1 into bin/'

Write-Host 'PASS: Habumi Clash installer protobuf parser, cert/URL checks, Habumi release verification, XAPK Zip-Slip/ABI filtering, and runtime contracts verified.'
