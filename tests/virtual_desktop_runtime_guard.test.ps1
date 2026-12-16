$ErrorActionPreference = 'Stop'

$sourcePath = Join-Path $PSScriptRoot '..\ADBcoc_bot.ahk'
$source = Get-Content -Raw $sourcePath

$expectedReconnectCrop = 'global ReconnectCropLeftRatio := 0\.10, ReconnectCropRightRatio := 0\.90\s*\r?\nglobal ReconnectCropTopRatio := 0\.35, ReconnectCropBottomRatio := 0\.65'
if ($source -notmatch $expectedReconnectCrop) {
    throw 'Reload OCR crop must be centered at 80% of the viewport width and 30% of its height.'
}

function Get-AhkFunctionBody([string] $name) {
    $start = $source.IndexOf("$name() {")
    if ($start -lt 0) {
        throw "Function '$name' was not found."
    }

    $openBrace = $source.IndexOf('{', $start)
    $depth = 0
    for ($index = $openBrace; $index -lt $source.Length; $index++) {
        if ($source[$index] -eq '{') { $depth++ }
        elseif ($source[$index] -eq '}') {
            $depth--
            if ($depth -eq 0) {
                return $source.Substring($openBrace + 1, $index - $openBrace - 1)
            }
        }
    }

    throw "Function '$name' has an unmatched opening brace."
}

$verifyEmulator = Get-AhkFunctionBody 'VerifyEmulator'
foreach ($controller in @('ADBcoc_bot.ahk','ADBcoc_bot_click_visualizer.ahk')) {
    $code = Get-Content -Raw (Join-Path $PSScriptRoot "..\$controller")
    if (!$code.Contains('GooglePlayWindow.ShowPlayer(false)') -or
        !$code.Contains('GooglePlayWindow.ShowPlayer(true)') -or
        $code -match 'GooglePlayWindow\.(Require|CheckCommand)' -or
        $code -notmatch '\^\+F3::') {
        throw "$controller must offer player restoration without blocking ADB."
    }
}
if ($verifyEmulator -notmatch 'IsClashForeground\(ready\.Serial\)') {
    throw 'VerifyEmulator must require Clash of Clans to be the foreground Android app.'
}

$validateViewport = Get-AhkFunctionBody 'ValidateADBViewportRuntime'
if ($validateViewport -match 'The configured emulator window was not found') {
    throw 'Viewport validation must use calibrated dimensions when the emulator is on another virtual desktop.'
}
if ($validateViewport -notmatch 'ResolveADBValidationClientSize\(') {
    throw 'Viewport validation must preserve calibrated dimensions when the window is unavailable.'
}

$expectedHotkeys = @(
    '\^\+F1::\s*\{\s*UnifiedStart\(\)',
    '\^\+F2::\s*\{\s*PauseBot\(\)',
    '\^!\+F1::\s*\{\s*StartCalibration\(\)',
    '\^!\+F2::\s*\{\s*StartBBCalibration\(\)'
)
foreach ($pattern in $expectedHotkeys) {
    if ($source -notmatch $pattern) {
        throw "Required virtual-desktop-safe hotkey is missing: $pattern"
    }
}

Write-Host 'PASS: Google Play restoration is optional, with calibrated mapping and global hotkeys preserved.'
