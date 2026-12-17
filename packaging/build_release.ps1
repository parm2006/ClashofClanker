param(
    [string]$Version = "dev",
    [switch]$DownloadAdb,
    [switch]$IncludeVisualizer,
    [switch]$SkipPinnedSetup,
    [switch]$SkipDefenderScan,
    [string]$AhkBasePath,
    [switch]$BuildCustomAhkBase,
    [switch]$RequireHardenedBase
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$DistRoot = Join-Path $RepoRoot "dist"
$AppDir = Join-Path $DistRoot "ClashOfClanker"
$BuildTmp = Join-Path $RepoRoot "build\packaging"
# Build packages from a clean tree, never from a user's working installation.
$StageDir = Join-Path $BuildTmp "ClashOfClanker"
$BinDir = Join-Path $StageDir "bin"
$StandaloneExe = Join-Path $DistRoot "ClashOfClanker.exe"
$PinnedSetupExe = Join-Path $PSScriptRoot "web\ClashOfClankerSetup.exe"
$PinnedSetupSha = Join-Path $PSScriptRoot "web\ClashOfClankerSetup.exe.sha256"

Write-Host "=== Building Clash of Clanker ($Version) ==="

# 1. Locate required build tools
$Ahk2Exe = @(
    "C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe",
    "$env:LOCALAPPDATA\Programs\AutoHotkey\Compiler\Ahk2Exe.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $Ahk2Exe) {
    throw "Ahk2Exe.exe not found. Install AutoHotkey v2 with the compiler enabled."
}

$CustomAhkBase = Join-Path $RepoRoot "build\ahk_base\AutoHotkey64.exe"
if ($AhkBasePath) {
    if (-not (Test-Path -LiteralPath $AhkBasePath -PathType Leaf)) {
        throw "Supplied AhkBasePath does not exist: $AhkBasePath"
    }
    $AhkBase = (Resolve-Path -LiteralPath $AhkBasePath).Path
} elseif ($BuildCustomAhkBase -or (Test-Path -LiteralPath $CustomAhkBase -PathType Leaf)) {
    if ($BuildCustomAhkBase) {
        & (Join-Path $PSScriptRoot "build_ahk_base.ps1") -OutExe $CustomAhkBase
        if ($LASTEXITCODE -ne 0) { throw "Custom AHK base build failed." }
    }
    if (-not (Test-Path -LiteralPath $CustomAhkBase -PathType Leaf)) {
        throw "Expected custom AHK base binary missing at $CustomAhkBase"
    }
    $AhkBase = $CustomAhkBase
} else {
    $AhkBase = @(
        "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe",
        "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $AhkBase) {
        throw "AutoHotkey64.exe (v2) base binary not found."
    }
}
Write-Host "Using AHK base binary: $AhkBase"

$CargoExe = @(
    (Get-Command cargo -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
    "$env:USERPROFILE\.cargo\bin\cargo.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $CargoExe) {
    throw "cargo.exe not found. Install the Rust toolchain (rustup.rs) to build bin/vision_hook.exe."
}

# Clean stage, temp, and old package outputs
if (Test-Path -LiteralPath $BuildTmp) {
    $stageItem = Get-Item -LiteralPath $BuildTmp
    if ($stageItem.FullName -ne (Join-Path $RepoRoot "build\packaging") -or $stageItem.LinkType) {
        throw "Unexpected build directory: $BuildTmp"
    }
    Remove-Item -LiteralPath $BuildTmp -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $BinDir, $BuildTmp, $DistRoot | Out-Null

# 2. Generate custom Windows app icon (.ico) from website/assets/mark.png (pure bytes, works in PS 5.1 & pwsh 7)
$IconPath = Join-Path $BuildTmp "clash_of_clanker.ico"
$MarkPng = Join-Path $RepoRoot "website\assets\mark.png"
if (Test-Path $MarkPng) {
    Write-Host "[1/6] Generating Windows app icon from website/assets/mark.png..."
    $pngBytes = [System.IO.File]::ReadAllBytes($MarkPng)
    $w = ([UInt32]$pngBytes[16] -shl 24) -bor ([UInt32]$pngBytes[17] -shl 16) -bor ([UInt32]$pngBytes[18] -shl 8) -bor $pngBytes[19]
    $h = ([UInt32]$pngBytes[20] -shl 24) -bor ([UInt32]$pngBytes[21] -shl 16) -bor ([UInt32]$pngBytes[22] -shl 8) -bor $pngBytes[23]
    $icoW = if ($w -ge 256) { [Byte]0 } else { [Byte]$w }
    $icoH = if ($h -ge 256) { [Byte]0 } else { [Byte]$h }
    $fs = [System.IO.File]::Open($IconPath, [System.IO.FileMode]::Create)
    $bw = New-Object System.IO.BinaryWriter($fs)
    $bw.Write([UInt16]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]1)
    $bw.Write($icoW)
    $bw.Write($icoH)
    $bw.Write([Byte]0)
    $bw.Write([Byte]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]32)
    $bw.Write([UInt32]$pngBytes.Length)
    $bw.Write([UInt32]22)
    $bw.Write($pngBytes)
    $bw.Dispose()
    $fs.Dispose()
} else {
    $IconPath = $null
}

# 3. Compile AHK v2 controller (and optionally developer visualizer) with Ahk2Exe
function Compile-Ahk($InFile, $OutExe) {
    $argString = "/silent verbose /in `"$InFile`" /out `"$OutExe`" /base `"$AhkBase`""
    if ($IconPath -and (Test-Path $IconPath)) {
        $argString += " /icon `"$IconPath`""
    }
    $p = Start-Process -FilePath $Ahk2Exe -ArgumentList $argString -Wait -PassThru -WindowStyle Hidden
    $null = $p.Handle
    if ($p.ExitCode -ne 0 -or !(Test-Path $OutExe)) {
        throw "Ahk2Exe failed for $InFile (exit $($p.ExitCode))"
    }
}

function Build-Controllers {
    Write-Host "[5/6] Compiling ClashOfClanker.exe with the embedded runtime..."
    $BotOutExe = Join-Path $StageDir "ClashOfClanker.exe"
    Compile-Ahk (Join-Path $RepoRoot "ADBcoc_bot.ahk") $BotOutExe
    $bb = [System.IO.File]::ReadAllBytes($BotOutExe)
    $bPeOff = [BitConverter]::ToInt32($bb, 0x3C)
    $bPeMagic = [BitConverter]::ToUInt16($bb, $bPeOff + 24)
    if ($bPeMagic -ne 0x20B) {
        throw "Unexpected PE format (0x$($bPeMagic.ToString('X'))) in $BotOutExe"
    }
    $bDllChars = [BitConverter]::ToUInt16($bb, $bPeOff + 24 + 70)
    $bAslr = (($bDllChars -band 0x0040) -ne 0)
    $bNx = (($bDllChars -band 0x0100) -ne 0)
    $bCfg = (($bDllChars -band 0x4000) -ne 0)
    Write-Host ("      ClashOfClanker.exe PE64 (DllChars=0x{0:X4}, ASLR={1}, NX={2}, GuardCF={3})" -f $bDllChars, $bAslr, $bNx, $bCfg)
    if ($RequireHardenedBase -and (($bDllChars -band 0x4140) -ne 0x4140)) {
        throw ("ClashOfClanker.exe is missing required ASLR+NX+GuardCF flags (DllChars=0x{0:X4})." -f $bDllChars)
    }
    if ($IncludeVisualizer) {
        Write-Host "      Compiling optional developer visualizer..."
        Compile-Ahk (Join-Path $RepoRoot "ADBcoc_bot_click_visualizer.ahk") (Join-Path $StageDir "ClashOfClankerVisualizer.exe")
    }
}

# Build the tools before compiling the controller that embeds them.
Write-Host "[2/6] Building standalone Rust bin/vision_hook.exe..."
$VisionCrateDir = Join-Path $RepoRoot "src\vision_rs"
Push-Location $VisionCrateDir
try {
    & $CargoExe build --release
    if ($LASTEXITCODE -ne 0) { throw "cargo build --release failed for vision_rs" }
} finally {
    Pop-Location
}
$RustVisionExe = Join-Path $VisionCrateDir "target\release\vision_hook.exe"
if (!(Test-Path $RustVisionExe)) {
    throw "Expected Rust binary missing at $RustVisionExe"
}
Copy-Item -Force $RustVisionExe (Join-Path $BinDir "vision_hook.exe")
$CopiedVisionExe = Join-Path $BinDir "vision_hook.exe"
$vb = [System.IO.File]::ReadAllBytes($CopiedVisionExe)
$peOffset = [BitConverter]::ToInt32($vb, 0x3C)
$peMagic = [BitConverter]::ToUInt16($vb, $peOffset + 24)
if ($peMagic -ne 0x20B) {
    throw "Unexpected PE format (0x$($peMagic.ToString('X'))) in $CopiedVisionExe"
}
$dllChars = [BitConverter]::ToUInt16($vb, $peOffset + 24 + 70)
if (($dllChars -band 0x4000) -eq 0) {
    throw "bin/vision_hook.exe is missing Control Flow Guard (GuardCF = 0x4000)."
}
$rustKB = [Math]::Round((Get-Item $CopiedVisionExe).Length / 1KB, 1)
Write-Host ("      Bundled standalone bin/vision_hook.exe ({0} KB, GuardCF=0x{1:X4})" -f $rustKB, $dllChars)

# 5. Bundle adb.exe + required Win32 USB DLLs
Write-Host "[3/6] Bundling ADB runtime..."
$AdbSourceDir = $null
$AdbCandidates = @(
    "C:\Program Files\Google\Play Games Developer Emulator\current\emulator",
    (Get-Command adb.exe -ErrorAction SilentlyContinue | ForEach-Object { Split-Path $_.Source -Parent })
)
foreach ($cand in $AdbCandidates) {
    if ($cand -and (Test-Path (Join-Path $cand "adb.exe")) -and (Test-Path (Join-Path $cand "AdbWinApi.dll")) -and (Test-Path (Join-Path $cand "AdbWinUsbApi.dll"))) {
        $AdbSourceDir = $cand
        break
    }
}

if (-not $AdbSourceDir -and $DownloadAdb) {
    Write-Host "Downloading official Android Platform-Tools..."
    $ptZip = Join-Path $BuildTmp "platform-tools.zip"
    $ptDir = Join-Path $BuildTmp "platform-tools-extract"
    Invoke-WebRequest -Uri "https://dl.google.com/android/repository/platform-tools-latest-windows.zip" -OutFile $ptZip
    Expand-Archive -Path $ptZip -DestinationPath $ptDir -Force
    $AdbSourceDir = Join-Path $ptDir "platform-tools"
}

if ($AdbSourceDir) {
    foreach ($f in @("adb.exe", "AdbWinApi.dll", "AdbWinUsbApi.dll")) {
        $srcFile = Join-Path $AdbSourceDir $f
        if (Test-Path $srcFile) {
            Copy-Item -Force $srcFile (Join-Path $BinDir $f)
        }
    }
    Write-Host "      Bundled ADB from $AdbSourceDir"
} else {
    throw "ADB not found locally (re-run with -DownloadAdb to fetch official Platform-Tools)."
}

# 6. Copy essential runtime assets AND verify + bundle frozen ClashOfClankerSetup.exe (Conduit model)
Write-Host "[4/6] Copying essential runtime assets and pinned self-updater..."
New-Item -ItemType Directory -Force -Path (Join-Path $StageDir "OCRimages\cropped images") | Out-Null
Copy-Item -Force (Join-Path $RepoRoot "OCRimages\cropped images\*.png") (Join-Path $StageDir "OCRimages\cropped images\")
New-Item -ItemType Directory -Force -Path (Join-Path $StageDir "pinch_test\dist") | Out-Null
Copy-Item -Force (Join-Path $RepoRoot "pinch_test\dist\*.apk") (Join-Path $StageDir "pinch_test\dist\")
Copy-Item -Force (Join-Path $RepoRoot "LICENSE") $StageDir
Copy-Item -Force (Join-Path $RepoRoot "src\habumi_clash_installer.ps1") (Join-Path $BinDir "habumi_clash_installer.ps1")

$DistSetupExe = Join-Path $DistRoot "ClashOfClankerSetup.exe"
$StageSetupExe = Join-Path $StageDir "ClashOfClankerSetup.exe"
if (-not $SkipPinnedSetup) {
    if (!(Test-Path -LiteralPath $PinnedSetupExe -PathType Leaf) -or !(Test-Path -LiteralPath $PinnedSetupSha -PathType Leaf)) {
        throw "Missing pinned web installer or checksum file under packaging\web\. Run packaging\build_installer_cpp.ps1 -UpdatePinned."
    }
    $ExpectedPinHex = ((Get-Content -LiteralPath $PinnedSetupSha -TotalCount 1) -split '\s+')[0].ToLowerInvariant()
    $ActualPinHex = (Get-FileHash -Algorithm SHA256 -LiteralPath $PinnedSetupExe).Hash.ToLowerInvariant()
    if ($ActualPinHex -ne $ExpectedPinHex) {
        throw ("Pinned packaging\web\ClashOfClankerSetup.exe SHA-256 mismatch: expected {0}, got {1}." -f $ExpectedPinHex, $ActualPinHex)
    }
    Copy-Item -Force -LiteralPath $PinnedSetupExe -Destination $StageSetupExe
    Copy-Item -Force -LiteralPath $PinnedSetupExe -Destination $DistSetupExe
    Write-Host "      Verified & bundled frozen ClashOfClankerSetup.exe (SHA256 $ActualPinHex)"
}

& (Join-Path $PSScriptRoot "embed_runtime.ps1") -SkipPinnedSetup:$SkipPinnedSetup
Build-Controllers
$BotOutExe = Join-Path $StageDir "ClashOfClanker.exe"

# The immutable web installer validates the separate vision helper in its
# compatibility payload. Direct downloads use the standalone EXE alone.
$CleanVer = $Version.TrimStart("v")
$PkgFileName = "ClashOfClanker-v$CleanVer.pkg"
$PkgTmpZip = Join-Path $BuildTmp "ClashOfClanker.zip"
$PkgPath = Join-Path $DistRoot $PkgFileName
if (Test-Path $PkgTmpZip) { Remove-Item -Force $PkgTmpZip }
if (Test-Path $PkgPath) { Remove-Item -Force $PkgPath }
Compress-Archive -Path "$StageDir\*" -DestinationPath $PkgTmpZip -CompressionLevel Optimal
Move-Item -Force $PkgTmpZip $PkgPath
$pkgMB = [Math]::Round((Get-Item $PkgPath).Length / 1MB, 2)
Write-Host "Built versioned app package: $PkgPath ($pkgMB MB)"

# Generate SHA256SUMS.txt (UTF-8 without BOM, LF)
$ChecksumsPath = Join-Path $DistRoot "SHA256SUMS.txt"
$HashTargets = @($BotOutExe)
if (-not $SkipPinnedSetup -and (Test-Path -LiteralPath $DistSetupExe -PathType Leaf)) {
    $HashTargets += $DistSetupExe
}
$HashTargets += $PkgPath
$SumLines = foreach ($Target in $HashTargets) {
    $HashHex = (Get-FileHash -Algorithm SHA256 -LiteralPath $Target).Hash.ToLowerInvariant()
    "$HashHex  $([IO.Path]::GetFileName($Target))"
}
$SumText = ($SumLines -join "`n") + "`n"
[System.IO.File]::WriteAllText($ChecksumsPath, $SumText, [System.Text.UTF8Encoding]::new($false))
Write-Host "Wrote SHA-256 checksums: $ChecksumsPath"

# Mandatory Windows Defender CLI scan gate
if (-not $SkipDefenderScan) {
    $MpCmdRun = Join-Path $env:ProgramFiles "Windows Defender\MpCmdRun.exe"
    if (Test-Path -LiteralPath $MpCmdRun -PathType Leaf) {
        Write-Host "[6/6] Running Windows Defender CLI scan (MpCmdRun.exe)..."
        $ScanTargets = @(
            (Join-Path $StageDir "ClashOfClanker.exe"),
            $CopiedVisionExe,
            $PkgPath
        )
        if (-not $SkipPinnedSetup -and (Test-Path -LiteralPath $DistSetupExe -PathType Leaf)) {
            $ScanTargets += $DistSetupExe
        }
        foreach ($Target in $ScanTargets) {
            Write-Host "      Scanning $([IO.Path]::GetFileName($Target))..."
            & $MpCmdRun -Scan -ScanType 3 -File $Target
            if ($LASTEXITCODE -ne 0) {
                throw "Windows Defender scan failed for $Target (exit $LASTEXITCODE)."
            }
        }
    } else {
        Write-Warning "MpCmdRun.exe not found at $MpCmdRun; skipping Defender CLI scan."
    }
}

# Refresh only bundled files. Leave config.ini and scratch history in place.
Copy-Item -LiteralPath $BotOutExe -Destination $StandaloneExe -Force
New-Item -ItemType Directory -Force -Path $AppDir | Out-Null
Copy-Item -LiteralPath $StandaloneExe -Destination $AppDir -Force
if ($IncludeVisualizer) {
    Copy-Item -LiteralPath (Join-Path $StageDir "ClashOfClankerVisualizer.exe") -Destination $AppDir -Force
}
Write-Host "Standalone executable: $StandaloneExe"
Write-Host "Updated local app: $AppDir"
Write-Host "=== Build Complete ==="
