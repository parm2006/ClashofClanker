param(
    [switch]$RunTests,
    [switch]$RunLiveTest,
    [switch]$UpdatePinned,
    [switch]$WriteChecksums,
    [switch]$SkipDefenderScan
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$SrcDir = Join-Path $PSScriptRoot "installer_cpp"
$MinizDir = Join-Path $SrcDir "third_party\miniz"
$BuildDir = Join-Path $RepoRoot "build\installer_cpp"
$DistDir = Join-Path $RepoRoot "dist"
$WebDir = Join-Path $PSScriptRoot "web"
$OutExe = Join-Path $DistDir "ClashOfClankerSetup.exe"

Write-Host "=== Building Clash of Clanker Setup ==="

foreach ($req in @("installer.manifest", "installer.rc", "installer_core.h", "installer_core.cpp", "installer_main.cpp", "installer_test.cpp")) {
    $p = Join-Path $SrcDir $req
    if (!(Test-Path -LiteralPath $p -PathType Leaf)) {
        throw "Required source file missing: $p"
    }
}
foreach ($req in @("miniz.h", "miniz.c")) {
    $p = Join-Path $MinizDir $req
    if (!(Test-Path -LiteralPath $p -PathType Leaf)) {
        throw "Required vendored miniz file missing: $p"
    }
}

# 1. Locate Visual Studio C++ x64 toolchain and load vcvars64.bat into this process
$VsWhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$VsPath = $null
if (Test-Path -LiteralPath $VsWhere -PathType Leaf) {
    $VsPath = (& $VsWhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath | Select-Object -First 1)
}
if (-not $VsPath) {
    throw "Visual Studio C++ x64 build tools not found via vswhere.exe."
}
$Vcvars64 = Join-Path $VsPath "VC\Auxiliary\Build\vcvars64.bat"
if (!(Test-Path -LiteralPath $Vcvars64 -PathType Leaf)) {
    throw "vcvars64.bat not found at $Vcvars64"
}
Write-Host "Loading MSVC x64 environment from $Vcvars64..."
$envLines = & cmd.exe /c "`"$Vcvars64`" >nul 2>&1 && set"
if ($LASTEXITCODE -ne 0) {
    throw "Failed to initialize MSVC x64 environment via vcvars64.bat."
}
foreach ($line in $envLines) {
    if ($line -match '^([^=]+)=(.*)$') {
        [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], "Process")
    }
}

if (Test-Path -LiteralPath $BuildDir) { Remove-Item -Recurse -Force $BuildDir }
New-Item -ItemType Directory -Force -Path $BuildDir, $DistDir | Out-Null

# 2. Generate .ico from website/assets/mark.png (PNG-in-ICO, identical to build_release.ps1)
$MarkPng = Join-Path $RepoRoot "website\assets\mark.png"
if (!(Test-Path -LiteralPath $MarkPng -PathType Leaf)) {
    throw "Required icon PNG missing at $MarkPng"
}
$IcoPath = Join-Path $BuildDir "clash_of_clanker.ico"
$pngBytes = [System.IO.File]::ReadAllBytes($MarkPng)
$w = ([UInt32]$pngBytes[16] -shl 24) -bor ([UInt32]$pngBytes[17] -shl 16) -bor ([UInt32]$pngBytes[18] -shl 8) -bor $pngBytes[19]
$h = ([UInt32]$pngBytes[20] -shl 24) -bor ([UInt32]$pngBytes[21] -shl 16) -bor ([UInt32]$pngBytes[22] -shl 8) -bor $pngBytes[23]
$icoW = if ($w -ge 256) { [Byte]0 } else { [Byte]$w }
$icoH = if ($h -ge 256) { [Byte]0 } else { [Byte]$h }
$fs = [System.IO.File]::Open($IcoPath, [System.IO.FileMode]::Create)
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

# 3. Compile Win32 resources (icon, asInvoker DPI-aware manifest, VS_VERSION_INFO)
$ResFile = Join-Path $BuildDir "installer.res"
Write-Host "[1/4] Compiling resources..."
& rc.exe /nologo /i "$BuildDir" /i "$SrcDir" /fo "$ResFile" (Join-Path $SrcDir "installer.rc")
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $ResFile -PathType Leaf)) {
    throw "rc.exe failed (exit $LASTEXITCODE)."
}

# 4. Compile miniz (C) + installer C++ sources with MSVC /O2 /Oi /MT /GS /sdl /guard:cf /Brepro /W4 /WX
$MinizDefs = @("/DMINIZ_NO_ARCHIVE_WRITING_APIS", "/DMINIZ_NO_ZLIB_APIS", "/DMINIZ_NO_STDIO")
$CommonCxxFlags = @(
    "/nologo", "/c", "/TP", "/std:c++17", "/O2", "/Oi", "/MT", "/EHsc",
    "/W4", "/WX", "/permissive-", "/GS", "/sdl", "/guard:cf", "/Brepro",
    "/DUNICODE", "/D_UNICODE", "/DWIN32_LEAN_AND_MEAN", "/I$SrcDir"
) + $MinizDefs

Write-Host "[2/4] Compiling miniz & installer C++ translation units..."
$MinizObj = Join-Path $BuildDir "miniz.obj"
& cl.exe /nologo /c /TC /O2 /Oi /MT /W3 /GS /guard:cf /Brepro @MinizDefs "/Fo$MinizObj" (Join-Path $MinizDir "miniz.c")
if ($LASTEXITCODE -ne 0) { throw "cl.exe failed on miniz.c (exit $LASTEXITCODE)." }

$CoreObj = Join-Path $BuildDir "installer_core.obj"
& cl.exe @CommonCxxFlags "/Fo$CoreObj" (Join-Path $SrcDir "installer_core.cpp")
if ($LASTEXITCODE -ne 0) { throw "cl.exe failed on installer_core.cpp (exit $LASTEXITCODE)." }

$MainObj = Join-Path $BuildDir "installer_main.obj"
& cl.exe @CommonCxxFlags "/Fo$MainObj" (Join-Path $SrcDir "installer_main.cpp")
if ($LASTEXITCODE -ne 0) { throw "cl.exe failed on installer_main.cpp (exit $LASTEXITCODE)." }

# 5. Link ClashOfClankerSetup.exe cleanly with ASLR + HighEntropyVA + DEP/NX + GuardCF + TSAWARE + BREPRO
Write-Host "[3/4] Linking ClashOfClankerSetup.exe..."
if (Test-Path -LiteralPath $OutExe) { Remove-Item -Force $OutExe }
$LinkLibs = @("user32.lib", "gdi32.lib", "comctl32.lib", "shell32.lib", "ole32.lib", "advapi32.lib", "winhttp.lib", "bcrypt.lib", "shlwapi.lib")
& link.exe /NOLOGO /BREPRO "/OUT:$OutExe" /SUBSYSTEM:WINDOWS /MACHINE:X64 /DYNAMICBASE /HIGHENTROPYVA /NXCOMPAT /GUARD:CF /TSAWARE /OPT:REF /OPT:ICF /RELEASE `
    "$MinizObj" "$CoreObj" "$MainObj" "$ResFile" @LinkLibs
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $OutExe -PathType Leaf)) {
    throw "link.exe failed building ClashOfClankerSetup.exe (exit $LASTEXITCODE)."
}

# Verify PE64 hardening flags and Win32 VersionInfo
$peBytes = [System.IO.File]::ReadAllBytes($OutExe)
$peOff = [BitConverter]::ToInt32($peBytes, 0x3C)
$magic = [BitConverter]::ToUInt16($peBytes, $peOff + 24)
if ($magic -ne 0x20B) {
    throw ("Expected PE64 (0x20B) but got 0x{0:X}" -f $magic)
}
$dllChars = [BitConverter]::ToUInt16($peBytes, $peOff + 24 + 70)
$vi = (Get-Item -LiteralPath $OutExe).VersionInfo
$kb = [Math]::Round((Get-Item -LiteralPath $OutExe).Length / 1KB, 1)
$HashHex = (Get-FileHash -Algorithm SHA256 -LiteralPath $OutExe).Hash.ToLowerInvariant()
Write-Host ("Built {0} ({1} KB, DllChars=0x{2:X4}, FileVer='{3}', Orig='{4}', Company='{5}', SHA256={6})" -f `
    $OutExe, $kb, $dllChars, $vi.FileVersion, $vi.OriginalFilename, $vi.CompanyName, $HashHex)
if (($dllChars -band 0xC160) -ne 0xC160) {
    throw ("Missing hardened PE flags (expected 0xC160, got 0x{0:X4})." -f $dllChars)
}
if ($vi.FileVersion -ne "1.0.0.0" -or $vi.OriginalFilename -ne "ClashOfClankerSetup.exe" -or $vi.CompanyName -ne "parm2006") {
    throw ("Unexpected VersionInfo on ClashOfClankerSetup.exe: FileVer='{0}', Orig='{1}', Company='{2}'" -f $vi.FileVersion, $vi.OriginalFilename, $vi.CompanyName)
}

# 6. Optional C++ unit (and optional --live GitHub download/verify/extract) tests
if ($RunTests) {
    Write-Host "[4/4] Compiling & running installer_test.exe..."
    $TestObj = Join-Path $BuildDir "installer_test.obj"
    $TestExe = Join-Path $BuildDir "installer_test.exe"
    & cl.exe @CommonCxxFlags "/Fo$TestObj" (Join-Path $SrcDir "installer_test.cpp")
    if ($LASTEXITCODE -ne 0) { throw "cl.exe failed on installer_test.cpp (exit $LASTEXITCODE)." }
    & link.exe /NOLOGO /BREPRO "/OUT:$TestExe" /SUBSYSTEM:CONSOLE /MACHINE:X64 /DYNAMICBASE /HIGHENTROPYVA /NXCOMPAT /GUARD:CF /TSAWARE /OPT:REF /OPT:ICF `
        "$MinizObj" "$CoreObj" "$TestObj" @LinkLibs
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $TestExe -PathType Leaf)) {
        throw "link.exe failed building installer_test.exe (exit $LASTEXITCODE)."
    }
    if ($RunLiveTest) {
        & $TestExe --live
    } else {
        & $TestExe
    }
    if ($LASTEXITCODE -ne 0) {
        throw "installer_test.exe failed (exit $LASTEXITCODE)."
    }
} else {
    Write-Host "[4/4] Tests skipped (pass -RunTests to execute)."
}

# 7. Mandatory Windows Defender CLI scan gate (run BEFORE pinning into packaging/web!)
if (-not $SkipDefenderScan) {
    $MpCmdRun = Join-Path $env:ProgramFiles "Windows Defender\MpCmdRun.exe"
    if (Test-Path -LiteralPath $MpCmdRun -PathType Leaf) {
        Write-Host "Running Windows Defender CLI scan on ClashOfClankerSetup.exe..."
        & $MpCmdRun -Scan -ScanType 3 -File $OutExe
        if ($LASTEXITCODE -ne 0) {
            throw "Windows Defender scan failed on $OutExe (exit $LASTEXITCODE)."
        }
    } else {
        Write-Warning "MpCmdRun.exe not found at $MpCmdRun; skipping Defender CLI scan."
    }
}

# 8. Optional SHA256SUMS.txt (UTF-8 without BOM, LF)
if ($WriteChecksums) {
    $ChecksumsPath = Join-Path $DistDir "SHA256SUMS.txt"
    $SumText = "$HashHex  ClashOfClankerSetup.exe`n"
    [System.IO.File]::WriteAllText($ChecksumsPath, $SumText, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Wrote checksum: $ChecksumsPath ($HashHex)"
}

# 9. Optional pinned copy in packaging/web/ (Conduit model: committed frozen bootstrapper)
if ($UpdatePinned) {
    New-Item -ItemType Directory -Force -Path $WebDir | Out-Null
    $PinnedExe = Join-Path $WebDir "ClashOfClankerSetup.exe"
    $PinnedSha = Join-Path $WebDir "ClashOfClankerSetup.exe.sha256"
    Copy-Item -Force -LiteralPath $OutExe -Destination $PinnedExe
    $PinText = "$HashHex  ClashOfClankerSetup.exe`n"
    [System.IO.File]::WriteAllText($PinnedSha, $PinText, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Updated pinned web installer: $PinnedExe (SHA256 $HashHex)"
}

Write-Host "=== C++ Web Installer Build Complete ==="
