param(
    [string]$AhkTag = "v2.0.34",
    [string]$OutExe = (Join-Path (Split-Path -Parent $PSScriptRoot) "build\ahk_base\AutoHotkey64.exe"),
    [switch]$ForceRebuild
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot

function Get-HardenedPeFlags {
    param([string]$ExePath)
    if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) {
        return $null
    }
    $bytes = [System.IO.File]::ReadAllBytes($ExePath)
    $peOff = [BitConverter]::ToInt32($bytes, 0x3C)
    $magic = [BitConverter]::ToUInt16($bytes, $peOff + 24)
    if ($magic -ne 0x20B) {
        return $null
    }
    $dllChars = [BitConverter]::ToUInt16($bytes, $peOff + 24 + 70)
    $fileVer = (Get-Item -LiteralPath $ExePath).VersionInfo.FileVersion
    $cleanVer = [bool]($fileVer -match '^\d+\.\d+\.\d+(\.\d+)?$')
    return [PSCustomObject]@{
        Magic        = $magic
        DllChars     = $dllChars
        HighEnt      = (($dllChars -band 0x0020) -ne 0)
        Aslr         = (($dllChars -band 0x0040) -ne 0)
        Nx           = (($dllChars -band 0x0100) -ne 0)
        GuardCf      = (($dllChars -band 0x4000) -ne 0)
        TsAware      = (($dllChars -band 0x8000) -ne 0)
        FileVersion  = $fileVer
        CleanVersion = $cleanVer
        AllRequired  = ((($dllChars -band 0xC160) -eq 0xC160) -and $cleanVer)
    }
}

if (-not $ForceRebuild -and (Test-Path -LiteralPath $OutExe -PathType Leaf)) {
    $existing = Get-HardenedPeFlags -ExePath $OutExe
    if ($existing -and $existing.AllRequired) {
        Write-Host ("Reusing hardened AHK base {0} (Ver={1}, DllChars=0x{2:X4}, ASLR={3}, NX={4}, CFG={5}, TSAWARE={6})" -f `
            $OutExe, $existing.FileVersion, $existing.DllChars, $existing.Aslr, $existing.Nx, $existing.GuardCf, $existing.TsAware)
        exit 0
    }
}

# Locate MSBuild.exe
$MsBuild = $null
$VsWhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (Test-Path -LiteralPath $VsWhere -PathType Leaf) {
    $MsBuild = (& $VsWhere -latest -products * -requires Microsoft.Component.MSBuild -find "MSBuild\**\Bin\MSBuild.exe" | Select-Object -First 1)
}
if (-not $MsBuild) {
    $MsBuild = (Get-Command msbuild.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
}
if (-not $MsBuild -or -not (Test-Path -LiteralPath $MsBuild -PathType Leaf)) {
    throw "MSBuild.exe not found. Install Visual Studio Build Tools / Desktop development with C++."
}
Write-Host "Using MSBuild: $MsBuild"

$SrcDir = Join-Path $RepoRoot "build\ahk_src"
if (Test-Path -LiteralPath $SrcDir) {
    Remove-Item -Recurse -Force $SrcDir
}
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $SrcDir) | Out-Null

Write-Host "Cloning AutoHotkey ($AhkTag) with submodules..."
$prevPref = $ErrorActionPreference
$ErrorActionPreference = "Continue"
try {
    & git clone --depth 1 --branch $AhkTag --recurse-submodules --shallow-submodules https://github.com/AutoHotkey/AutoHotkey.git $SrcDir
    if ($LASTEXITCODE -ne 0) {
        throw "git clone failed for AutoHotkey $AhkTag (exit $LASTEXITCODE)."
    }
} finally {
    $ErrorActionPreference = $prevPref
}

# Patch Config.vcxproj: enable /GS buffer security check
$CfgProj = Join-Path $SrcDir "Config.vcxproj"
$cfgText = [System.IO.File]::ReadAllText($CfgProj)
if (-not $cfgText.Contains("<BufferSecurityCheck>false</BufferSecurityCheck>")) {
    throw "Expected <BufferSecurityCheck>false</BufferSecurityCheck> not found in Config.vcxproj"
}
$cfgPatched = $cfgText.Replace("<BufferSecurityCheck>false</BufferSecurityCheck>", "<BufferSecurityCheck>true</BufferSecurityCheck>")
[System.IO.File]::WriteAllText($CfgProj, $cfgPatched, [System.Text.UTF8Encoding]::new($false))

# Patch AutoHotkeyx.vcxproj: enable TSAWARE, DEP/NX, ASLR, HighEntropyVA, and Control Flow Guard (/guard:cf)
$MainProj = Join-Path $SrcDir "AutoHotkeyx.vcxproj"
$projText = [System.IO.File]::ReadAllText($MainProj)

$checks = @(
    @{ Old = "<PreprocessorDefinitions>WIN32;_WINDOWS;%(PreprocessorDefinitions)</PreprocessorDefinitions>"; New = "<PreprocessorDefinitions>WIN32;_WINDOWS;%(PreprocessorDefinitions)</PreprocessorDefinitions>`n      <ControlFlowGuard>Guard</ControlFlowGuard>" },
    @{ Old = "<TerminalServerAware Condition=""!`$(ConfigDll)"">false</TerminalServerAware>"; New = "<TerminalServerAware Condition=""!`$(ConfigDll)"">true</TerminalServerAware>" },
    @{ Old = "<DataExecutionPrevention>false</DataExecutionPrevention>"; New = "<DataExecutionPrevention>true</DataExecutionPrevention>" },
    @{ Old = "<RandomizedBaseAddress>false</RandomizedBaseAddress>"; New = "<RandomizedBaseAddress>true</RandomizedBaseAddress>`n      <AdditionalOptions>/GUARD:CF /HIGHENTROPYVA %(AdditionalOptions)</AdditionalOptions>" },
    @{ Old = 'Command="git describe --dirty --match v*"'; New = 'Command="git describe --match v*"' }
)
foreach ($c in $checks) {
    if (-not $projText.Contains($c.Old)) {
        throw "Expected MSBuild XML snippet missing in AutoHotkeyx.vcxproj: $($c.Old)"
    }
    $projText = $projText.Replace($c.Old, $c.New)
}
[System.IO.File]::WriteAllText($MainProj, $projText, [System.Text.UTF8Encoding]::new($false))

Write-Host "Compiling hardened AutoHotkey64.exe (Release|x64) with MSVC GS + ASLR + DEP + GuardCF..."
$SlnPath = Join-Path $SrcDir "AutoHotkeyx.sln"
& $MsBuild $SlnPath /m /p:Configuration=Release /p:Platform=x64
if ($LASTEXITCODE -ne 0) {
    throw "MSBuild failed compiling AutoHotkeyx.sln (exit $LASTEXITCODE)."
}

$BuiltExe = Join-Path $SrcDir "bin\AutoHotkey64.exe"
if (-not (Test-Path -LiteralPath $BuiltExe -PathType Leaf)) {
    throw "Expected compiled binary missing at $BuiltExe"
}

$OutDir = Split-Path -Parent $OutExe
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Copy-Item -Force $BuiltExe $OutExe

$flags = Get-HardenedPeFlags -ExePath $OutExe
if (-not $flags -or -not $flags.AllRequired) {
    throw ("Hardened PE verification failed on {0}: {1}" -f $OutExe, ($flags | ConvertTo-Json -Compress))
}

Write-Host ("Built hardened AHK base: {0} ({1} bytes, Ver={2}, DllChars=0x{3:X4}, HighEnt={4}, ASLR={5}, NX={6}, CFG={7}, TSAWARE={8})" -f `
    $OutExe, (Get-Item $OutExe).Length, $flags.FileVersion, $flags.DllChars, $flags.HighEnt, $flags.Aslr, $flags.Nx, $flags.GuardCf, $flags.TsAware)
