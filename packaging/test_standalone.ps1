# Run after build_release.ps1. Only start the idle controller, never a farming session.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (Get-Process -Name ClashOfClanker -ErrorAction SilentlyContinue) {
    throw 'Close the running controller before testing a standalone build.'
}
$stage = Join-Path $repo 'build\packaging\ClashOfClanker'
$temp = Join-Path $repo ('build\standalone-test-' + [guid]::NewGuid())
$folder = Join-Path $temp 'empty folder'
$profileDir = Join-Path $temp 'profile'
$exe = Join-Path $folder 'ClashOfClanker.exe'
$log = Join-Path $folder 'scratch\bot_activity.log'
$oldLocal = $env:LOCALAPPDATA
New-Item -ItemType Directory -Path $folder, $profileDir | Out-Null
Copy-Item -LiteralPath (Join-Path $repo 'dist\ClashOfClanker.exe') -Destination $exe
function Test-Startup {
    $p = Start-Process -FilePath $exe -WorkingDirectory $folder -WindowStyle Hidden -PassThru
    try {
        for ($i = 0; $i -lt 150; $i++) {
            if ($p.HasExited) { throw "Controller exited early ($($p.ExitCode))" }
            if ((Test-Path -LiteralPath $log) -and (Select-String -LiteralPath $log -SimpleMatch 'initialized. Ready.' -Quiet)) {
                return
            }
            Start-Sleep -Milliseconds 100
        }
        throw "Controller did not initialize. Window: $($p.MainWindowTitle). Test directory: $temp"
    } finally {
        if (!$p.HasExited) {
            $null = $p.CloseMainWindow()
            if (!$p.WaitForExit(2000)) { $p.Kill(); $p.WaitForExit() }
        }
        $p.Dispose()
    }
}
try {
    $env:LOCALAPPDATA = $profileDir
    Test-Startup
    $guide = Join-Path $folder 'scratch\wall-step-9.png'
    if ((Get-FileHash -LiteralPath $guide).Hash -ne (Get-FileHash -LiteralPath (Join-Path $repo 'website\assets\wall-step-9.png')).Hash) {
        throw 'Wall calibration guide did not extract correctly.'
    }
    $roots = @(Get-ChildItem -LiteralPath (Join-Path $profileDir 'ClashOfClanker\runtime') -Directory)
    if ($roots.Count -ne 1) { throw 'Expected one runtime cache in the test profile.' }
    $runtime = $roots[0].FullName
    $vision = Join-Path $runtime 'bin\vision_hook.exe'
    $adb = Join-Path $runtime 'bin\adb.exe'
    $files = Get-ChildItem -LiteralPath $stage -File -Recurse | Where-Object {
        $_.Name -notin 'ClashOfClanker.exe','ClashOfClankerVisualizer.exe'
    }
    foreach ($file in $files) {
        $copy = Join-Path $runtime $file.FullName.Substring($stage.Length + 1)
        if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath $copy).Hash) {
            throw "Bundled file mismatch: $copy"
        }
    }
    Write-Host "Fresh startup verified $($files.Count) bundled files."
    $version = & $adb version
    if ($LASTEXITCODE -ne 0 -or "$version" -notmatch 'Android Debug Bridge') { throw "ADB failed: $version" }
    # Simulate a damaged OCR template in our private test profile, then restart.
    $template = Join-Path $runtime 'OCRimages\cropped images\slash.png'
    $originalHash = (Get-FileHash -LiteralPath $template).Hash
    Set-Content -LiteralPath $template -Value 'damaged'
    Clear-Content -LiteralPath $log
    Test-Startup
    if ((Get-FileHash -LiteralPath $template).Hash -ne $originalHash) { throw 'Template repair failed.' }
    $result = & $vision builders (Join-Path $repo 'tests\fixtures\availability\builders_3_of_6.png') 1080
    if ($LASTEXITCODE -ne 0 -or "$result" -notmatch 'SUCCESS:\s*3/6') { throw "OCR failed: $result" }
    Write-Host "Verified ADB, cache repair and builder OCR ($result)."
} finally {
    $env:LOCALAPPDATA = $oldLocal
}
if ((Resolve-Path -LiteralPath $temp).Path -eq $temp -and (Split-Path -Parent $temp) -eq (Join-Path $repo 'build')) {
    Remove-Item -LiteralPath $temp -Recurse -Force
}
