param([switch]$SkipPinnedSetup)
$ErrorActionPreference = 'Stop'
$BuildTmp = Join-Path (Split-Path -Parent $PSScriptRoot) 'build\packaging'
$StageDir = Join-Path $BuildTmp 'ClashOfClanker'

# Ahk2Exe requires literal FileInstall paths. Only embed staged release inputs.
$Required = @(
    'bin\adb.exe', 'bin\AdbWinApi.dll', 'bin\AdbWinUsbApi.dll', 'bin\vision_hook.exe',
    'bin\habumi_clash_installer.ps1', 'pinch_test\dist\pinch-target.apk', 'pinch_test\dist\pinch-instrumentation.apk',
    'OCRimages\cropped images\slash.png', 'OCRimages\cropped images\info_button_template.png',
    'OCRimages\cropped images\hammer_template_trans.png', 'OCRimages\cropped images\upgrade_btn_template.png', 'LICENSE'
)
$Required += 0..7 | ForEach-Object { "OCRimages\cropped images\$_.png" }
if (!$SkipPinnedSetup) { $Required += 'ClashOfClankerSetup.exe' }
$entries = foreach ($relative in $Required) {
    $path = Join-Path $StageDir $relative
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing runtime dependency: $relative" }
    [pscustomobject]@{ Path = $relative; Hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }
}
$manifest = ($entries | ForEach-Object { $_.Hash + ' ' + $_.Path }) -join [Environment]::NewLine
$sha = [Security.Cryptography.SHA256]::Create()
try {
    $id = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($manifest))).Replace('-', '').Substring(0, 24)
} finally { $sha.Dispose() }
$bundle = @(
    'class ClankerBundle {'
    ('    static Id := "' + $id + '"')
    '    static Install(root) {'
    '        DirCreate(root "\bin")'
    '        DirCreate(root "\OCRimages\cropped images")'
    '        DirCreate(root "\pinch_test\dist")'
    foreach ($entry in $entries) {
        '        path := root "\' + $entry.Path + '"'
        '        if !RuntimeFileMatches(path, "' + $entry.Hash + '") {'
        '            FileInstall("build\packaging\ClashOfClanker\' + $entry.Path + '", path, 1)'
        '            if !RuntimeFileMatches(path, "' + $entry.Hash + '")'
        '                throw Error("Invalid embedded file: " path)'
        '        }'
    }
    '    }'
    '}'
)
[IO.File]::WriteAllLines((Join-Path $BuildTmp 'runtime_files.ahk'), [string[]]$bundle, [Text.Encoding]::UTF8)
