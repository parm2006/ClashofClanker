param(
    [string]$Version = "dev",
    [switch]$DownloadAdb,
    [switch]$IncludeVisualizer,
    [switch]$SkipInstaller
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$DistRoot = Join-Path $RepoRoot "dist"
$StageDir = Join-Path $DistRoot "ClashOfClanker"
$BinDir = Join-Path $StageDir "bin"
$BuildTmp = Join-Path $RepoRoot "build\packaging"

Write-Host "=== Building Clash of Clanker ($Version) ==="

# 1. Locate required build tools
$Ahk2Exe = @(
    "C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe",
    "$env:LOCALAPPDATA\Programs\AutoHotkey\Compiler\Ahk2Exe.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $Ahk2Exe) {
    throw "Ahk2Exe.exe not found. Install AutoHotkey v2 with the compiler enabled."
}

$AhkBase = @(
    "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe",
    "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $AhkBase) {
    throw "AutoHotkey64.exe (v2) base binary not found."
}

$CargoExe = @(
    (Get-Command cargo -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
    "$env:USERPROFILE\.cargo\bin\cargo.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $CargoExe) {
    throw "cargo.exe not found. Install the Rust toolchain (rustup.rs) to build bin/vision_hook.exe."
}

# Clean stage and build dirs
if (Test-Path $StageDir) { Remove-Item -Recurse -Force $StageDir }
if (Test-Path $BuildTmp) { Remove-Item -Recurse -Force $BuildTmp }
New-Item -ItemType Directory -Force -Path $BinDir, $BuildTmp | Out-Null

# 2. Generate custom Windows app icon (.ico) from website/assets/mark.png
$IconPath = Join-Path $BuildTmp "clash_of_clanker.ico"
$MarkPng = Join-Path $RepoRoot "website\assets\mark.png"
if (Test-Path $MarkPng) {
    Write-Host "[1/5] Generating Windows app icon from website/assets/mark.png..."
    Add-Type -AssemblyName System.Drawing
    $srcImg = [System.Drawing.Image]::FromFile($MarkPng)
    $bmp = New-Object System.Drawing.Bitmap(64, 64)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.DrawImage($srcImg, 0, 0, 64, 64)
    $g.Dispose()
    $srcImg.Dispose()
    $pngStream = New-Object System.IO.MemoryStream
    $bmp.Save($pngStream, [System.Drawing.Imaging.ImageFormat]::Png)
    $pngBytes = $pngStream.ToArray()
    $pngStream.Dispose()
    $bmp.Dispose()
    $fs = [System.IO.File]::Open($IconPath, [System.IO.FileMode]::Create)
    $bw = New-Object System.IO.BinaryWriter($fs)
    $bw.Write([UInt16]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]1)
    $bw.Write([Byte]64)
    $bw.Write([Byte]64)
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
    $argString = "/in `"$InFile`" /out `"$OutExe`" /base `"$AhkBase`" /silent verbose"
    if ($IconPath -and (Test-Path $IconPath)) {
        $argString += " /icon `"$IconPath`""
    }
    $p = Start-Process -FilePath $Ahk2Exe -ArgumentList $argString -Wait -PassThru -NoNewWindow
    $null = $p.Handle
    if ($p.ExitCode -ne 0 -or !(Test-Path $OutExe)) {
        throw "Ahk2Exe failed for $InFile (exit $($p.ExitCode))"
    }
}

Write-Host "[2/5] Compiling ClashOfClanker.exe..."
Compile-Ahk (Join-Path $RepoRoot "ADBcoc_bot.ahk") (Join-Path $StageDir "ClashOfClanker.exe")
if ($IncludeVisualizer) {
    Write-Host "      Compiling optional developer visualizer..."
    Compile-Ahk (Join-Path $RepoRoot "ADBcoc_bot_click_visualizer.ahk") (Join-Path $StageDir "ClashOfClankerVisualizer.exe")
}

# 4. Build standalone native Rust vision_hook.exe (zero Python/OpenCV/Rust needed by end users!)
Write-Host "[3/5] Building standalone Rust bin/vision_hook.exe..."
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
$rustKB = [Math]::Round((Get-Item (Join-Path $BinDir "vision_hook.exe")).Length / 1KB, 1)
Write-Host "      Bundled standalone bin/vision_hook.exe ($rustKB KB)"

# 5. Bundle adb.exe + required Win32 USB DLLs
Write-Host "[4/5] Bundling ADB runtime..."
$AdbSourceDir = $null
$AdbCandidates = @(
    "C:\Program Files\Google\Play Games Developer Emulator\current\emulator",
    (Get-Command adb.exe -ErrorAction SilentlyContinue | ForEach-Object { Split-Path $_.Source -Parent })
)
foreach ($cand in $AdbCandidates) {
    if ($cand -and (Test-Path (Join-Path $cand "adb.exe")) -and (Test-Path (Join-Path $cand "AdbWinApi.dll"))) {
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
    Write-Warning "adb.exe not found locally (re-run with -DownloadAdb to fetch official Platform-Tools)."
}

# 6. Copy ONLY essential runtime assets (cropped OCR templates, pinch helper APKs, GPL license)
Write-Host "[5/5] Copying essential runtime assets (OCR templates, pinch APKs, LICENSE)..."
New-Item -ItemType Directory -Force -Path (Join-Path $StageDir "OCRimages\cropped images") | Out-Null
Copy-Item -Force (Join-Path $RepoRoot "OCRimages\cropped images\*.png") (Join-Path $StageDir "OCRimages\cropped images\")
New-Item -ItemType Directory -Force -Path (Join-Path $StageDir "pinch_test\dist") | Out-Null
Copy-Item -Force (Join-Path $RepoRoot "pinch_test\dist\*.apk") (Join-Path $StageDir "pinch_test\dist\")
Copy-Item -Force (Join-Path $RepoRoot "LICENSE") $StageDir

# Create portable ZIP
$ZipPath = Join-Path $DistRoot "ClashOfClanker-Portable.zip"
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
Compress-Archive -Path "$StageDir\*" -DestinationPath $ZipPath -CompressionLevel Optimal
$zipMB = [Math]::Round((Get-Item $ZipPath).Length / 1MB, 2)
Write-Host "Built portable package: $ZipPath ($zipMB MB)"

# Build single-file Windows Installer (prefers NSIS if installed, else Inno Setup)
if (-not $SkipInstaller) {
    $SetupOut = Join-Path $DistRoot "ClashOfClanker-Setup.exe"
    if (Test-Path $SetupOut) { Remove-Item -Force $SetupOut }

    $MakeNsis = @(
        (Get-Command makensis.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
        "C:\Program Files (x86)\NSIS\makensis.exe",
        "C:\Program Files\NSIS\makensis.exe"
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

    $Iscc = @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1

    if ($MakeNsis) {
        Write-Host "Building NSIS single-file installer ClashOfClanker-Setup.exe..."
        $nsisArgs = @("/DAPP_VERSION=$Version", "/DSTAGE_DIR=$StageDir", "/DOUT_FILE=$SetupOut")
        if ($IconPath -and (Test-Path $IconPath)) { $nsisArgs += "/DICON_FILE=$IconPath" }
        $nsisArgs += (Join-Path $PSScriptRoot "ClashOfClanker.nsi")
        & $MakeNsis @nsisArgs
        if ($LASTEXITCODE -ne 0 -or !(Test-Path $SetupOut)) { throw "NSIS build failed." }
        $setupMB = [Math]::Round((Get-Item $SetupOut).Length / 1MB, 2)
        Write-Host "Built single-file installer: $SetupOut ($setupMB MB)"
    } elseif ($Iscc) {
        Write-Host "Building Inno Setup single-file installer ClashOfClanker-Setup.exe..."
        & $Iscc "/DAppVersion=$Version" "/DStageDir=$StageDir" "/DOutDir=$DistRoot" (Join-Path $PSScriptRoot "ClashOfClanker.iss")
        if ($LASTEXITCODE -ne 0 -or !(Test-Path $SetupOut)) { throw "Inno Setup build failed." }
        $setupMB = [Math]::Round((Get-Item $SetupOut).Length / 1MB, 2)
        Write-Host "Built single-file installer: $SetupOut ($setupMB MB)"
    } else {
        Write-Warning "Neither NSIS (makensis.exe) nor Inno Setup (ISCC.exe) found; skipped ClashOfClanker-Setup.exe."
    }
}

Write-Host "=== Build Complete ==="
