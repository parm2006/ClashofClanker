param(
    [string]$AdbPath = '',
    [string]$Serial = '127.0.0.1:15555',
    [ValidateSet('Auto', 'Local', 'Aurora', 'InstallHabumi', 'FullSetup')]
    [string]$Mode = 'Auto',
    [string]$LocalPath = '',
    [string]$HabumiInstallDir = '',
    [switch]$CleanReinstall,
    [switch]$Force,
    [switch]$SkipLaunch,
    [switch]$CheckOnly,
    [string]$LogFile = '',
    [string]$ResultFile = ''
)

$ErrorActionPreference = 'Stop'

$script:PackageName = 'com.supercell.clashofclans'
$script:ExpectedSupercellCertSha1 = '456120d30cda8720255b60d0324c7d154307f525'
$script:PureApkApiBase = 'https://api.pureapk.com/m/v3/cms/app_version'
$script:AuroraFDroidApi = 'https://f-droid.org/api/v1/packages/com.aurora.store'
$script:HabumiReleasesApi = 'https://api.github.com/repos/Goribesh/Habumi/releases?per_page=10'
$script:CacheDir = Join-Path $env:TEMP 'ClashOfClanker_CoC_Cache'
$script:InstallerLogFile = $LogFile
$script:InstallerResultFile = $ResultFile

function Write-InstallerLog {
    param([string]$Message)
    $stamp = Get-Date -Format 'HH:mm:ss'
    $line = "[$stamp] $Message"
    Write-Host $line
    if ($script:InstallerLogFile) {
        $dir = Split-Path -Parent $script:InstallerLogFile
        if ($dir -and -not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
        }
        [System.IO.File]::AppendAllText($script:InstallerLogFile, $line + [Environment]::NewLine, [System.Text.UTF8Encoding]::new($false))
    }
}

function Write-InstallerResult {
    param(
        [bool]$Ok,
        [string]$Code,
        [string]$Version = '',
        [string]$CachedPath = '',
        [string]$Message = ''
    )
    if (-not $script:InstallerResultFile) {
        return
    }
    $dir = Split-Path -Parent $script:InstallerResultFile
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $cleanMsg = ($Message -replace '[\r\n]+', ' ').Trim()
    $lines = @(
        "ok=$(if ($Ok) { '1' } else { '0' })",
        "code=$Code",
        "version=$Version",
        "cached_path=$CachedPath",
        "message=$cleanMsg"
    )
    [System.IO.File]::WriteAllText($script:InstallerResultFile, ($lines -join "`n") + "`n", [System.Text.UTF8Encoding]::new($false))
}

function Resolve-CurlExe {
    $sysCurl = Join-Path $env:SystemRoot 'System32\curl.exe'
    if (Test-Path -LiteralPath $sysCurl -PathType Leaf) {
        return $sysCurl
    }
    $cmd = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($cmd -and (Test-Path -LiteralPath $cmd.Source -PathType Leaf)) {
        return $cmd.Source
    }
    throw 'curl.exe was not found on this Windows system.'
}

function Read-ProtoVarint {
    param(
        [byte[]]$Bytes,
        [ref]$Offset
    )
    [int64]$val = 0
    [int]$shift = 0
    while ($Offset.Value -lt $Bytes.Length) {
        $b = $Bytes[$Offset.Value]
        $Offset.Value += 1
        $val = $val -bor (([int64]($b -band 0x7F)) -shl $shift)
        if (($b -band 0x80) -eq 0) {
            return $val
        }
        $shift += 7
        if ($shift -gt 63) {
            throw 'Malformed protobuf varint.'
        }
    }
    throw 'Unexpected end of protobuf stream while reading varint.'
}

function Parse-ProtoFields {
    param([byte[]]$Bytes)
    $fields = New-Object System.Collections.Generic.List[object]
    [int]$i = 0
    while ($i -lt $Bytes.Length) {
        $tag = Read-ProtoVarint -Bytes $Bytes -Offset ([ref]$i)
        $fn = [int]($tag -shr 3)
        $wt = [int]($tag -band 7)
        if ($wt -eq 0) {
            $v = Read-ProtoVarint -Bytes $Bytes -Offset ([ref]$i)
            $fields.Add([PSCustomObject]@{ Field = $fn; WireType = $wt; Value = $v })
        } elseif ($wt -eq 1) {
            if (($i + 8) -gt $Bytes.Length) { break }
            $chunk = New-Object byte[] 8
            [Array]::Copy($Bytes, $i, $chunk, 0, 8)
            $i += 8
            $fields.Add([PSCustomObject]@{ Field = $fn; WireType = $wt; Value = $chunk })
        } elseif ($wt -eq 2) {
            $len = [int](Read-ProtoVarint -Bytes $Bytes -Offset ([ref]$i))
            if ($len -lt 0 -or ($i + $len) -gt $Bytes.Length) { break }
            $chunk = New-Object byte[] $len
            if ($len -gt 0) {
                [Array]::Copy($Bytes, $i, $chunk, 0, $len)
            }
            $i += $len
            $fields.Add([PSCustomObject]@{ Field = $fn; WireType = $wt; Value = $chunk })
        } elseif ($wt -eq 5) {
            if (($i + 4) -gt $Bytes.Length) { break }
            $chunk = New-Object byte[] 4
            [Array]::Copy($Bytes, $i, $chunk, 0, 4)
            $i += 4
            $fields.Add([PSCustomObject]@{ Field = $fn; WireType = $wt; Value = $chunk })
        } else {
            break
        }
    }
    return ,$fields.ToArray()
}

function Get-ProtoFieldFirst {
    param(
        [object[]]$Fields,
        [int]$FieldNumber,
        [int]$WireType = -1
    )
    foreach ($f in $Fields) {
        if ($f.Field -eq $FieldNumber -and ($WireType -lt 0 -or $f.WireType -eq $WireType)) {
            return $f.Value
        }
    }
    return $null
}

function Get-ProtoStringFirst {
    param(
        [object[]]$Fields,
        [int]$FieldNumber
    )
    $bytes = Get-ProtoFieldFirst -Fields $Fields -FieldNumber $FieldNumber -WireType 2
    if ($null -eq $bytes) {
        return ''
    }
    return [System.Text.Encoding]::UTF8.GetString($bytes)
}

function Test-AllowedDownloadUrl {
    param([string]$Url)
    if ([string]::IsNullOrWhiteSpace($Url)) {
        return $false
    }
    $uri = $null
    if (-not [System.Uri]::TryCreate($Url, [System.UriKind]::Absolute, [ref]$uri)) {
        return $false
    }
    if ($uri.Scheme -ne 'https') {
        return $false
    }
    $hostLower = $uri.Host.ToLowerInvariant()
    return ($hostLower -eq 'download.pureapk.com' -or
            $hostLower -eq 'data.winudf.com' -or
            $hostLower -eq 'api.pureapk.com' -or
            $hostLower -eq 'f-droid.org' -or
            $hostLower.EndsWith('.pureapk.com') -or
            $hostLower.EndsWith('.winudf.com'))
}

function Parse-PureApkLatestRelease {
    param(
        [byte[]]$RawBytes,
        [string]$ExpectedPackage = 'com.supercell.clashofclans',
        [string]$ExpectedCertSha1 = '456120d30cda8720255b60d0324c7d154307f525'
    )
    if ($null -eq $RawBytes -or $RawBytes.Length -eq 0) {
        throw 'Metadata response was empty.'
    }
    $root = Parse-ProtoFields -Bytes $RawBytes
    $f1 = Get-ProtoFieldFirst -Fields $root -FieldNumber 1 -WireType 2
    if ($null -eq $f1) { throw 'Unexpected PureAPK response layout (missing root.f1).' }
    $f7 = Get-ProtoFieldFirst -Fields (Parse-ProtoFields -Bytes $f1) -FieldNumber 7 -WireType 2
    if ($null -eq $f7) { throw 'Unexpected PureAPK response layout (missing f7).' }

    $candidates = @()
    foreach ($item in (Parse-ProtoFields -Bytes $f7)) {
        if ($item.Field -ne 2 -or $item.WireType -ne 2) { continue }
        $f2Fields = Parse-ProtoFields -Bytes $item.Value
        $f3 = Get-ProtoFieldFirst -Fields $f2Fields -FieldNumber 3 -WireType 2
        if ($null -eq $f3) { continue }
        $appBytes = Get-ProtoFieldFirst -Fields (Parse-ProtoFields -Bytes $f3) -FieldNumber 2 -WireType 2
        if ($null -eq $appBytes) { continue }

        $af = Parse-ProtoFields -Bytes $appBytes
        $pkg = Get-ProtoStringFirst -Fields $af -FieldNumber 4
        if ($pkg -ne $ExpectedPackage) { continue }

        $vcText = Get-ProtoStringFirst -Fields $af -FieldNumber 5
        $verName = Get-ProtoStringFirst -Fields $af -FieldNumber 6
        $certSha1 = (Get-ProtoStringFirst -Fields $af -FieldNumber 7).Trim().ToLowerInvariant()
        $assetBytes = Get-ProtoFieldFirst -Fields $af -FieldNumber 24 -WireType 2
        if ($null -eq $assetBytes) { continue }

        $asf = Parse-ProtoFields -Bytes $assetBytes
        $assetSha1 = (Get-ProtoStringFirst -Fields $asf -FieldNumber 3).Trim().ToLowerInvariant()
        $assetSizeVal = Get-ProtoFieldFirst -Fields $asf -FieldNumber 4 -WireType 0
        $assetType = (Get-ProtoStringFirst -Fields $asf -FieldNumber 8).Trim().ToUpperInvariant()
        $dlUrl = (Get-ProtoStringFirst -Fields $asf -FieldNumber 9).Trim()
        if ([string]::IsNullOrWhiteSpace($dlUrl)) { continue }

        [int64]$vc = 0
        if (-not [int64]::TryParse($vcText, [ref]$vc) -or $vc -le 0) {
            throw "Invalid versionCode '$vcText' in PureAPK metadata."
        }
        if ($ExpectedCertSha1 -and $certSha1 -ne $ExpectedCertSha1.ToLowerInvariant()) {
            throw "Signing certificate mismatch! Expected $ExpectedCertSha1, got $certSha1."
        }
        if (-not (Test-AllowedDownloadUrl -Url $dlUrl)) {
            throw "Rejected unexpected download URL host: $dlUrl"
        }
        if ($assetSha1 -notmatch '^[0-9a-f]{40}$') {
            throw "Invalid asset SHA-1 checksum '$assetSha1' in metadata."
        }

        $candidates += [PSCustomObject]@{
            PackageName = $pkg
            VersionCode = $vc
            VersionName = $verName
            CertSha1    = $certSha1
            AssetSha1   = $assetSha1
            AssetSize   = [int64]$assetSizeVal
            AssetType   = if ($assetType) { $assetType } else { 'XAPK' }
            DownloadUrl = $dlUrl
        }
    }

    if ($candidates.Count -eq 0) {
        throw "No matching downloadable release was found for $ExpectedPackage."
    }
    return ($candidates | Sort-Object VersionCode -Descending | Select-Object -First 1)
}

function Expand-AndroidArchiveSafe {
    param(
        [string]$ArchivePath,
        [string]$DestinationDir,
        [switch]$AllFiles
    )
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (Test-Path -LiteralPath $DestinationDir) {
        Remove-Item -LiteralPath $DestinationDir -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $DestinationDir | Out-Null
    $destRoot = [System.IO.Path]::GetFullPath($DestinationDir).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar

    $zip = [System.IO.Compression.ZipFile]::OpenRead($ArchivePath)
    try {
        foreach ($entry in $zip.Entries) {
            if ([string]::IsNullOrEmpty($entry.Name) -or $entry.FullName.EndsWith('/') -or $entry.FullName.EndsWith('\')) {
                continue
            }
            $normName = $entry.FullName -replace '\\', '/'
            if (-not $AllFiles -and $normName -notmatch '(?i)\.apk$' -and $normName -ine 'manifest.json' -and $normName -notmatch '(?i)^Android/obb/.*\.obb$') {
                continue
            }
            $targetPath = [System.IO.Path]::GetFullPath((Join-Path $DestinationDir $entry.FullName))
            if (-not $targetPath.StartsWith($destRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "Rejected unsafe archive entry path: $($entry.FullName)"
            }
            $parent = Split-Path -Parent $targetPath
            if (-not (Test-Path -LiteralPath $parent)) {
                New-Item -ItemType Directory -Force -Path $parent | Out-Null
            }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $targetPath, $true)
        }
    } finally {
        $zip.Dispose()
    }
}

function Select-InstallApks {
    param(
        [string]$ExtractDir,
        [string[]]$DeviceAbis = @('arm64-v8a')
    )
    if ($null -eq $DeviceAbis -or $DeviceAbis.Count -eq 0) {
        $DeviceAbis = @('arm64-v8a')
    }

    $candidates = New-Object System.Collections.Generic.List[System.IO.FileInfo]
    $manifestPath = Join-Path $ExtractDir 'manifest.json'
    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
        try {
            $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($manifest.split_apks) {
                foreach ($split in $manifest.split_apks) {
                    if ($split.file) {
                        $p = Join-Path $ExtractDir $split.file
                        if (Test-Path -LiteralPath $p -PathType Leaf) {
                            $candidates.Add((Get-Item -LiteralPath $p))
                        }
                    }
                }
            }
        } catch {
            $candidates.Clear()
        }
    }

    if ($candidates.Count -eq 0) {
        foreach ($f in (Get-ChildItem -LiteralPath $ExtractDir -Recurse -File -Filter '*.apk')) {
            $candidates.Add($f)
        }
    }

    if ($candidates.Count -eq 0) {
        throw 'No .apk files were found inside the Android package archive.'
    }

    $abiPattern = '(?i)(?:^|[._-])(arm64[_-]v8a|armeabi[_-]v7a|armeabi|x86[_-]64|x86)(?=\.apk$)'
    $abiSplits = @()
    $nonAbiSplits = @()
    foreach ($file in $candidates) {
        if ($file.Name -match $abiPattern) {
            $normSplitAbi = ($Matches[1].ToLowerInvariant() -replace '-', '_')
            $abiSplits += [PSCustomObject]@{ File = $file; NormAbi = $normSplitAbi }
        } else {
            $nonAbiSplits += $file
        }
    }

    $selectedAbiFiles = @()
    if ($abiSplits.Count -gt 0) {
        foreach ($abi in $DeviceAbis) {
            $normDevAbi = ($abi.Trim().ToLowerInvariant() -replace '-', '_')
            if (-not $normDevAbi) { continue }
            $matchesForAbi = @($abiSplits | Where-Object { $_.NormAbi -eq $normDevAbi } | ForEach-Object { $_.File })
            if ($matchesForAbi.Count -gt 0) {
                $selectedAbiFiles = $matchesForAbi
                break
            }
        }
        if ($selectedAbiFiles.Count -eq 0) {
            throw "Package does not contain an APK matching device ABIs ($($DeviceAbis -join ', '))."
        }
    }

    $allSelected = @($nonAbiSplits) + @($selectedAbiFiles)
    $baseApks = @($allSelected | Where-Object { $_.Name -ieq 'com.supercell.clashofclans.apk' -or $_.Name -ieq 'base.apk' })
    $otherApks = @($allSelected | Where-Object { $_.Name -ine 'com.supercell.clashofclans.apk' -and $_.Name -ine 'base.apk' } | Sort-Object Name)
    return ,@($baseApks + $otherApks | Select-Object -ExpandProperty FullName -Unique)
}

function Test-IncompatibleInstallOutput {
    param([string]$Output)
    if ([string]::IsNullOrWhiteSpace($Output)) {
        return $false
    }
    return ($Output -match 'INSTALL_FAILED_UPDATE_INCOMPATIBLE|INSTALL_FAILED_VERSION_DOWNGRADE|INSTALL_FAILED_SHARED_USER_INCOMPATIBLE|INSTALL_FAILED_MISSING_SPLIT|INSTALL_FAILED_INVALID_APK|INSTALL_FAILED_CONFLICTING_PROVIDER')
}

function Invoke-AdbTool {
    param(
        [string]$AdbExe,
        [string]$DeviceSerial,
        [string[]]$Arguments,
        [switch]$NoSerial
    )
    $fullArgs = if ($NoSerial) { $Arguments } else { @('-s', $DeviceSerial) + $Arguments }
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $outLines = & $AdbExe @fullArgs 2>&1
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevPref
    }
    $text = (($outLines | ForEach-Object { "$_" }) -join "`n").Trim()
    return [PSCustomObject]@{
        Ok       = ($code -eq 0)
        ExitCode = $code
        Output   = $text
    }
}

function Invoke-CurlDownload {
    param(
        [string]$CurlExe,
        [string]$Url,
        [string]$OutFile,
        [string[]]$Headers = @(),
        [int64]$ExpectedSize = 0,
        [string]$ProgressLabel = 'Downloading'
    )
    $dir = Split-Path -Parent $OutFile
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $partPath = "$OutFile.part"
    if (Test-Path -LiteralPath $partPath) {
        Remove-Item -LiteralPath $partPath -Force
    }
    $errLog = "$OutFile.curlerr.txt"
    if (Test-Path -LiteralPath $errLog) {
        Remove-Item -LiteralPath $errLog -Force
    }

    $argList = New-Object System.Collections.Generic.List[string]
    $argList.Add('-4')
    $argList.Add('-sS')
    $argList.Add('-L')
    $argList.Add('--fail')
    $argList.Add('--connect-timeout')
    $argList.Add('25')
    $argList.Add('--speed-time')
    $argList.Add('30')
    $argList.Add('--speed-limit')
    $argList.Add('1024')
    $argList.Add('--retry')
    $argList.Add('3')
    $argList.Add('--retry-delay')
    $argList.Add('2')
    foreach ($h in $Headers) {
        $argList.Add('-H')
        $argList.Add($h)
    }
    $argList.Add('-o')
    $argList.Add($partPath)
    $argList.Add($Url)

    $quotedArgs = ($argList | ForEach-Object {
        if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
    }) -join ' '

    $proc = Start-Process -FilePath $CurlExe -ArgumentList $quotedArgs -NoNewWindow -PassThru -RedirectStandardError $errLog
    $null = $proc.Handle

    $lastReport = [DateTime]::UtcNow.AddSeconds(-10)
    while (-not $proc.WaitForExit(1000)) {
        $now = [DateTime]::UtcNow
        if ($ExpectedSize -gt 1048576 -and ($now - $lastReport).TotalSeconds -ge 3) {
            $lastReport = $now
            if (Test-Path -LiteralPath $partPath -PathType Leaf) {
                $curBytes = (Get-Item -LiteralPath $partPath).Length
                $curMB = [Math]::Round($curBytes / 1MB, 1)
                $totMB = [Math]::Round($ExpectedSize / 1MB, 1)
                $pct = [Math]::Min(99, [int]([Math]::Floor(($curBytes * 100.0) / $ExpectedSize)))
                Write-InstallerLog "$ProgressLabel`: $curMB / $totMB MB ($pct%)..."
            }
        }
    }
    $proc.WaitForExit()
    $exitCode = $proc.ExitCode
    $errText = ''
    if (Test-Path -LiteralPath $errLog -PathType Leaf) {
        $errText = (Get-Content -LiteralPath $errLog -Raw -ErrorAction SilentlyContinue)
        Remove-Item -LiteralPath $errLog -Force -ErrorAction SilentlyContinue
    }
    if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $partPath -PathType Leaf)) {
        if (Test-Path -LiteralPath $partPath) {
            Remove-Item -LiteralPath $partPath -Force -ErrorAction SilentlyContinue
        }
        $detail = if ($errText) { $errText.Trim() } else { "curl exit code $exitCode" }
        throw "$ProgressLabel failed: $detail"
    }
    Move-Item -LiteralPath $partPath -Destination $OutFile -Force
}

function Ensure-AdbReady {
    param(
        [string]$AdbExe,
        [string]$DeviceSerial
    )
    if (-not $AdbExe -or -not (Test-Path -LiteralPath $AdbExe -PathType Leaf)) {
        throw "adb.exe was not found: $AdbExe"
    }
    $state = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('get-state')
    if (-not $state.Ok -or $state.Output -notmatch '\bdevice\b') {
        $null = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('connect', $DeviceSerial) -NoSerial
        $state = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('get-state')
    }
    if (-not $state.Ok -or $state.Output -notmatch '\bdevice\b') {
        throw "ADB device '$DeviceSerial' is not reachable ($($state.Output)). Make sure Habumi is open and finished booting."
    }

    $abiRes = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('shell', 'getprop', 'ro.product.cpu.abilist')
    $rawAbi = ($abiRes.Output -split '[\r\n]+' | Select-Object -First 1).Trim()
    if (-not $rawAbi) {
        $abiRes2 = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('shell', 'getprop', 'ro.product.cpu.abi')
        $rawAbi = ($abiRes2.Output -split '[\r\n]+' | Select-Object -First 1).Trim()
    }
    if (-not $rawAbi) { $rawAbi = 'arm64-v8a' }
    $abis = @($rawAbi -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })

    $sdkRes = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('shell', 'getprop', 'ro.build.version.sdk')
    $sdk = ($sdkRes.Output -replace '\D', '')
    if (-not $sdk) { $sdk = '33' }

    $pkgRes = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('shell', 'dumpsys', 'package', $script:PackageName)
    [int64]$installedCode = 0
    $installedName = ''
    if ($pkgRes.Ok -and $pkgRes.Output) {
        if ($pkgRes.Output -match 'versionCode=(\d+)') {
            $installedCode = [int64]$Matches[1]
        }
        if ($pkgRes.Output -match 'versionName=([^\s\r\n]+)') {
            $installedName = $Matches[1].Trim()
        }
    }

    return [PSCustomObject]@{
        Abis          = $abis
        AbiHeader     = ($abis -join ',')
        Sdk           = $sdk
        InstalledCode = $installedCode
        InstalledName = $installedName
    }
}

function Install-AndroidPackage {
    param(
        [string]$AdbExe,
        [string]$DeviceSerial,
        [string]$PackageFilePath,
        [string[]]$DeviceAbis,
        [string]$VersionLabel,
        [switch]$DoCleanReinstall,
        [switch]$NoLaunch
    )
    if (-not (Test-Path -LiteralPath $PackageFilePath -PathType Leaf)) {
        throw "Package file does not exist: $PackageFilePath"
    }

    $ext = [System.IO.Path]::GetExtension($PackageFilePath).ToLowerInvariant()
    $extractDir = Join-Path $script:CacheDir ("extract_" + [System.Diagnostics.Process]::GetCurrentProcess().Id + "_" + [DateTime]::UtcNow.Ticks)
    $apkFiles = @()
    $obbFiles = @()

    try {
        if ($ext -eq '.apk') {
            $apkFiles = @((Resolve-Path -LiteralPath $PackageFilePath).Path)
        } elseif ($ext -in @('.xapk', '.apks', '.apkm', '.zip')) {
            Write-InstallerLog "Extracting split APKs from $([System.IO.Path]::GetFileName($PackageFilePath))..."
            Expand-AndroidArchiveSafe -ArchivePath $PackageFilePath -DestinationDir $extractDir
            $apkFiles = Select-InstallApks -ExtractDir $extractDir -DeviceAbis $DeviceAbis
            $obbRoot = Join-Path $extractDir ("Android\obb\" + $script:PackageName)
            if (Test-Path -LiteralPath $obbRoot -PathType Container) {
                $obbFiles = @(Get-ChildItem -LiteralPath $obbRoot -File -Filter '*.obb' | Select-Object -ExpandProperty FullName)
            }
        } else {
            throw "Unsupported package extension '$ext'. Select an .xapk, .apks, .apkm, .zip, or .apk file."
        }

        if ($DoCleanReinstall) {
            Write-InstallerLog "Uninstalling existing $($script:PackageName) before clean reinstall..."
            $uninst = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('uninstall', $script:PackageName)
            if ($uninst.Output) {
                Write-InstallerLog "ADB uninstall: $($uninst.Output)"
            }
        }

        Write-InstallerLog "Installing $($apkFiles.Count) APK file(s) via ADB (this can take 1-2 minutes)..."
        $adbArgs = if ($apkFiles.Count -gt 1) {
            @('install-multiple', '-r', '-g') + $apkFiles
        } else {
            @('install', '-r', '-g', $apkFiles[0])
        }
        $inst = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments $adbArgs
        if (-not $inst.Ok -or $inst.Output -notmatch 'Success') {
            if (-not $DoCleanReinstall -and (Test-IncompatibleInstallOutput -Output $inst.Output)) {
                $msg = "Existing Clash of Clans install is incompatible with the new package ($($inst.Output)). Uninstall existing app (link Supercell ID first) and retry."
                Write-InstallerLog $msg
                Write-InstallerResult -Ok $false -Code 'INCOMPATIBLE_EXISTING_INSTALL' -Version $VersionLabel -CachedPath $PackageFilePath -Message $msg
                return 20
            }
            throw "ADB install failed: $($inst.Output)"
        }

        if ($obbFiles.Count -gt 0) {
            $remoteObbDir = "/sdcard/Android/obb/$($script:PackageName)"
            $null = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('shell', 'mkdir', '-p', $remoteObbDir)
            foreach ($obb in $obbFiles) {
                Write-InstallerLog "Pushing OBB expansion file $([System.IO.Path]::GetFileName($obb))..."
                $pushRes = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('push', $obb, "$remoteObbDir/")
                if (-not $pushRes.Ok) {
                    throw "Failed pushing OBB file: $($pushRes.Output)"
                }
            }
        }

        if (-not $NoLaunch) {
            Write-InstallerLog 'Launching Clash of Clans inside emulator...'
            $launch = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('shell', 'am', 'start', '-n', "$($script:PackageName)/com.supercell.titan.GameApp")
            if (-not $launch.Ok -or $launch.Output -match 'Error:') {
                $null = Invoke-AdbTool -AdbExe $AdbExe -DeviceSerial $DeviceSerial -Arguments @('shell', 'monkey', '-p', $script:PackageName, '-c', 'android.intent.category.LAUNCHER', '1')
            }
        }

        $doneMsg = if ($VersionLabel) { "Installed Clash of Clans v$VersionLabel." } else { 'Installed Clash of Clans package.' }
        Write-InstallerLog $doneMsg
        Write-InstallerResult -Ok $true -Code 'INSTALLED' -Version $VersionLabel -CachedPath $PackageFilePath -Message $doneMsg
        return 0
    } finally {
        if (Test-Path -LiteralPath $extractDir) {
            Remove-Item -LiteralPath $extractDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Select-HabumiReleaseAssets {
    param([object[]]$Releases)
    if ($null -eq $Releases -or $Releases.Count -eq 0) {
        throw 'No releases were returned from GitHub for Goribesh/Habumi.'
    }
    foreach ($rel in $Releases) {
        if ($null -eq $rel -or $null -eq $rel.assets) { continue }
        $zipAsset = $rel.assets | Where-Object {
            $_.name -match '^Habumi-[^/\\]+\.zip$' -and $_.name -notmatch 'corresponding-source'
        } | Select-Object -First 1
        $sumAsset = $rel.assets | Where-Object {
            $_.name -ieq 'SHA256SUMS.txt'
        } | Select-Object -First 1
        if ($zipAsset -and $sumAsset) {
            $zipUrl = "$($zipAsset.browser_download_url)"
            $sumsUrl = "$($sumAsset.browser_download_url)"
            if ($zipUrl -notmatch '^https://github\.com/Goribesh/Habumi/releases/download/' -or
                $sumsUrl -notmatch '^https://github\.com/Goribesh/Habumi/releases/download/') {
                throw "Rejected unexpected Habumi download URL: $zipUrl"
            }
            return [PSCustomObject]@{
                Tag     = "$($rel.tag_name)"
                ZipName = "$($zipAsset.name)"
                ZipUrl  = $zipUrl
                ZipSize = [int64]$zipAsset.size
                SumsUrl = $sumsUrl
            }
        }
    }
    throw 'No Goribesh/Habumi release containing both Habumi-*.zip and SHA256SUMS.txt was found.'
}

function Parse-HabumiSha256Sums {
    param(
        [string]$Content,
        [string]$FileName
    )
    if ([string]::IsNullOrWhiteSpace($Content)) {
        throw 'Habumi SHA256SUMS.txt was empty.'
    }
    foreach ($line in ($Content -split "`r?`n")) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^([0-9a-fA-F]{64})\s+\*?(.+)$') {
            $hash = $Matches[1].ToLowerInvariant()
            $entryName = $Matches[2].Trim()
            $leaf = [System.IO.Path]::GetFileName($entryName)
            if ($entryName -ieq $FileName -or $leaf -ieq $FileName) {
                return $hash
            }
        }
    }
    throw "Habumi SHA256SUMS.txt does not contain a checksum for '$FileName'."
}

function Find-HabumiLauncherInDir {
    param([string]$RootDir)
    if (-not $RootDir -or -not (Test-Path -LiteralPath $RootDir -PathType Container)) {
        return ''
    }
    $topExe = Join-Path $RootDir 'Habumi.exe'
    if (Test-Path -LiteralPath $topExe -PathType Leaf) {
        return $topExe
    }
    $subMatch = Get-ChildItem -LiteralPath $RootDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $cand = Join-Path $_.FullName 'Habumi.exe'
        if (Test-Path -LiteralPath $cand -PathType Leaf) { $cand }
    } | Select-Object -First 1
    if ($subMatch) { return $subMatch }
    return ''
}

function Resolve-HabumiExistingExe {
    param([string]$PreferredDir = '')
    $userHome = if ($env:USERPROFILE) { $env:USERPROFILE } else { [Environment]::GetFolderPath('UserProfile') }
    $candidates = New-Object System.Collections.Generic.List[string]
    if ($PreferredDir) { $candidates.Add($PreferredDir) }
    try {
        foreach ($proc in (Get-CimInstance Win32_Process -Filter "Name='Habumi.exe'" -ErrorAction SilentlyContinue)) {
            if ($proc.ExecutablePath) {
                $dir = Split-Path -Parent $proc.ExecutablePath
                if ($dir -match '[\\/]runtime-package[\\/]runtime[\\/]bin$') {
                    $candidates.Add((Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $dir))))
                } else {
                    $candidates.Add($dir)
                }
            }
        }
    } catch {}
    $candidates.Add((Join-Path $userHome 'Habumi'))
    foreach ($root in @($userHome, (Join-Path $userHome 'Downloads'), (Join-Path $userHome 'Desktop'), $env:LOCALAPPDATA)) {
        if ($root -and (Test-Path -LiteralPath $root -PathType Container)) {
            foreach ($dir in (Get-ChildItem -LiteralPath $root -Directory -Filter 'Habumi*' -ErrorAction SilentlyContinue)) {
                $candidates.Add($dir.FullName)
            }
        }
    }
    foreach ($candDir in $candidates) {
        $found = Find-HabumiLauncherInDir -RootDir $candDir
        if ($found) { return $found }
    }
    return ''
}

function Find-HabumiAdbExe {
    param(
        [string]$HabumiRoot,
        [string]$FallbackAdbPath = ''
    )
    foreach ($rel in @('runtime-package\runtime\bin\adb.exe', 'runtime\bin\adb.exe', 'adb.exe')) {
        $p = Join-Path $HabumiRoot $rel
        if (Test-Path -LiteralPath $p -PathType Leaf) {
            return $p
        }
    }
    if ($FallbackAdbPath -and (Test-Path -LiteralPath $FallbackAdbPath -PathType Leaf)) {
        return $FallbackAdbPath
    }
    return ''
}

function Install-HabumiEmulator {
    param(
        [string]$CurlExe,
        [string]$PreferredDir,
        [string]$FallbackAdbPath,
        [string]$DeviceSerial,
        [switch]$ForceReinstall
    )
    $arch = "$($env:PROCESSOR_ARCHITECTURE)$($env:PROCESSOR_ARCHITEW6432)"
    if ($arch -notmatch 'ARM64' -and -not $ForceReinstall) {
        throw 'Habumi requires Windows 11 ARM64 (Snapdragon with Qualcomm Vulkan). On x64 PCs use Google Play Games Developer Emulator or BlueStacks 5.'
    }

    $habumiExe = if (-not $ForceReinstall) { Resolve-HabumiExistingExe -PreferredDir $PreferredDir } else { '' }
    $tagLabel = 'existing'

    if (-not $habumiExe) {
        $relFile = Join-Path $script:CacheDir ("habumi_releases_" + [System.Diagnostics.Process]::GetCurrentProcess().Id + ".json")
        Write-InstallerLog 'Querying latest Goribesh/Habumi Windows ARM64 release...'
        Invoke-CurlDownload -CurlExe $CurlExe -Url $script:HabumiReleasesApi -OutFile $relFile -Headers @(
            'Accept: application/vnd.github+json',
            'User-Agent: ClashOfClanker-Installer'
        ) -ProgressLabel 'Fetching Habumi releases'
        $releasesJson = Get-Content -LiteralPath $relFile -Raw -Encoding UTF8 | ConvertFrom-Json
        Remove-Item -LiteralPath $relFile -Force -ErrorAction SilentlyContinue
        if ($releasesJson -isnot [System.Array]) { $releasesJson = @($releasesJson) }

        $assets = Select-HabumiReleaseAssets -Releases $releasesJson
        $tagLabel = $assets.Tag
        Write-InstallerLog "Found Habumi $($assets.Tag) ($($assets.ZipName), $([Math]::Round($assets.ZipSize / 1MB, 1)) MB)."

        $sumsFile = Join-Path $script:CacheDir "Habumi_$($assets.Tag)_SHA256SUMS.txt"
        Invoke-CurlDownload -CurlExe $CurlExe -Url $assets.SumsUrl -OutFile $sumsFile -Headers @('User-Agent: ClashOfClanker-Installer') -ProgressLabel 'Downloading Habumi SHA256SUMS'
        $expectedSha256 = Parse-HabumiSha256Sums -Content (Get-Content -LiteralPath $sumsFile -Raw -Encoding UTF8) -FileName $assets.ZipName
        Remove-Item -LiteralPath $sumsFile -Force -ErrorAction SilentlyContinue

        $zipPath = Join-Path $script:CacheDir $assets.ZipName
        $needZip = $true
        if (Test-Path -LiteralPath $zipPath -PathType Leaf) {
            $curHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zipPath).Hash.ToLowerInvariant()
            if ($curHash -eq $expectedSha256) {
                $needZip = $false
                Write-InstallerLog 'Cached Habumi ZIP SHA-256 verified; reusing archive.'
            } else {
                Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
            }
        }
        if ($needZip) {
            Write-InstallerLog "Downloading $($assets.ZipName)..."
            Invoke-CurlDownload -CurlExe $CurlExe -Url $assets.ZipUrl -OutFile $zipPath -ExpectedSize $assets.ZipSize -Headers @('User-Agent: ClashOfClanker-Installer') -ProgressLabel 'Downloading Habumi'
            Write-InstallerLog 'Verifying Habumi SHA-256 checksum...'
            $actualHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zipPath).Hash.ToLowerInvariant()
            if ($actualHash -ne $expectedSha256) {
                Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
                throw "Habumi SHA-256 mismatch (expected $expectedSha256, got $actualHash)."
            }
            Write-InstallerLog 'Habumi SHA-256 verified.'
        }

        $userHome = if ($env:USERPROFILE) { $env:USERPROFILE } else { [Environment]::GetFolderPath('UserProfile') }
        $targetDir = if ($PreferredDir) { $PreferredDir } else { Join-Path $userHome 'Habumi' }
        Write-InstallerLog "Extracting Habumi to $targetDir..."
        Expand-AndroidArchiveSafe -ArchivePath $zipPath -DestinationDir $targetDir -AllFiles
        $habumiExe = Find-HabumiLauncherInDir -RootDir $targetDir
        if (-not $habumiExe) {
            throw "Extracted Habumi archive did not contain Habumi.exe inside $targetDir."
        }
    } else {
        Write-InstallerLog "Using existing Habumi installation: $habumiExe"
    }

    $habumiRoot = Split-Path -Parent $habumiExe
    $running = @(Get-Process -Name 'Habumi', 'qemu-nostro' -ErrorAction SilentlyContinue)
    if ($running.Count -eq 0) {
        Write-InstallerLog "Launching Habumi ($habumiExe). First-run Android image download can take several minutes..."
        Start-Process -FilePath $habumiExe -WorkingDirectory $habumiRoot | Out-Null
    } else {
        Write-InstallerLog 'Habumi is already running; waiting for Android ADB readiness...'
    }

    $adbExe = Find-HabumiAdbExe -HabumiRoot $habumiRoot -FallbackAdbPath $FallbackAdbPath
    $deadline = [DateTime]::UtcNow.AddSeconds(600)
    $lastNote = [DateTime]::UtcNow.AddSeconds(-20)
    while ([DateTime]::UtcNow -lt $deadline) {
        if (-not $adbExe) {
            $adbExe = Find-HabumiAdbExe -HabumiRoot $habumiRoot -FallbackAdbPath $FallbackAdbPath
        }
        if ($adbExe) {
            $null = Invoke-AdbTool -AdbExe $adbExe -DeviceSerial $DeviceSerial -Arguments @('connect', $DeviceSerial) -NoSerial
            $bootRes = Invoke-AdbTool -AdbExe $adbExe -DeviceSerial $DeviceSerial -Arguments @('shell', 'getprop', 'sys.boot_completed')
            if ($bootRes.Ok -and $bootRes.Output.Trim() -eq '1') {
                Write-InstallerLog "Habumi Android boot completed on $DeviceSerial."
                return [PSCustomObject]@{
                    Tag       = $tagLabel
                    HabumiExe = $habumiExe
                    HabumiDir = $habumiRoot
                    AdbExe    = $adbExe
                }
            }
        }
        if (([DateTime]::UtcNow - $lastNote).TotalSeconds -ge 15) {
            $lastNote = [DateTime]::UtcNow
            Write-InstallerLog 'Waiting for Habumi Android boot and ADB readiness...'
        }
        Start-Sleep -Seconds 3
    }
    throw "Timed out waiting for Habumi Android boot on $DeviceSerial."
}

function Invoke-ClashAutoInstall {
    param(
        [string]$CurlExe,
        [string]$AdbExe,
        [string]$DeviceSerial,
        [switch]$CleanReinstallFlag,
        [switch]$ForceFlag,
        [switch]$SkipLaunchFlag,
        [switch]$CheckOnlyFlag
    )
    $dev = $null
    if ($CheckOnlyFlag -and [string]::IsNullOrWhiteSpace($AdbExe)) {
        $dev = [PSCustomObject]@{
            Abis          = @('arm64-v8a')
            AbiHeader     = 'arm64-v8a'
            Sdk           = '33'
            InstalledCode = [int64]0
            InstalledName = ''
        }
    } else {
        $dev = Ensure-AdbReady -AdbExe $AdbExe -DeviceSerial $DeviceSerial
        Write-InstallerLog "Connected to $DeviceSerial (SDK $($dev.Sdk), ABI $($dev.AbiHeader); installed Clash: $(if ($dev.InstalledCode -gt 0) { "v$($dev.InstalledName) ($($dev.InstalledCode))" } else { 'none' }))."
    }

    $metaUrl = "$($script:PureApkApiBase)?hl=en-US&package_name=$($script:PackageName)"
    $metaPath = Join-Path $script:CacheDir ("pureapk_meta_" + [System.Diagnostics.Process]::GetCurrentProcess().Id + ".bin")
    Write-InstallerLog 'Checking latest Clash of Clans release metadata...'
    Invoke-CurlDownload -CurlExe $CurlExe -Url $metaUrl -OutFile $metaPath -Headers @(
        'x-cv: 3172501',
        "x-sv: $($dev.Sdk)",
        "x-abis: $($dev.AbiHeader)",
        "x-supported-abis: $($dev.AbiHeader)"
    ) -ProgressLabel 'Fetching metadata'

    $rawBytes = [System.IO.File]::ReadAllBytes($metaPath)
    Remove-Item -LiteralPath $metaPath -Force -ErrorAction SilentlyContinue
    $rel = Parse-PureApkLatestRelease -RawBytes $rawBytes -ExpectedPackage $script:PackageName -ExpectedCertSha1 $script:ExpectedSupercellCertSha1
    $sizeMB = [Math]::Round($rel.AssetSize / 1MB, 1)
    Write-InstallerLog "Latest official Clash of Clans: v$($rel.VersionName) ($($rel.VersionCode)), $($rel.AssetType), $sizeMB MB, Supercell cert SHA-1 verified."

    if ($CheckOnlyFlag) {
        Write-InstallerResult -Ok $true -Code 'CHECK_OK' -Version $rel.VersionName -CachedPath '' -Message "Latest v$($rel.VersionName) ($($rel.VersionCode)) verified."
        return 0
    }

    if ($dev.InstalledCode -ge $rel.VersionCode -and -not $ForceFlag -and -not $CleanReinstallFlag) {
        $upMsg = "Clash of Clans is already up to date (v$($dev.InstalledName), code $($dev.InstalledCode))."
        Write-InstallerLog $upMsg
        Write-InstallerResult -Ok $true -Code 'UP_TO_DATE' -Version $rel.VersionName -CachedPath '' -Message $upMsg
        return 0
    }

    $ext = if ($rel.AssetType -eq 'APK') { 'apk' } else { 'xapk' }
    $pkgPath = Join-Path $script:CacheDir "$($script:PackageName)_$($rel.VersionCode).$ext"
    $needDownload = $true
    if (Test-Path -LiteralPath $pkgPath -PathType Leaf) {
        Write-InstallerLog 'Found cached Clash of Clans package; verifying SHA-1...'
        $existingHash = (Get-FileHash -Algorithm SHA1 -LiteralPath $pkgPath).Hash.ToLowerInvariant()
        if ($existingHash -eq $rel.AssetSha1) {
            $needDownload = $false
            Write-InstallerLog 'Cached package SHA-1 matched; skipping re-download.'
        } else {
            Remove-Item -LiteralPath $pkgPath -Force -ErrorAction SilentlyContinue
        }
    }

    if ($needDownload) {
        Write-InstallerLog "Downloading Clash of Clans v$($rel.VersionName) ($sizeMB MB)..."
        Invoke-CurlDownload -CurlExe $CurlExe -Url $rel.DownloadUrl -OutFile $pkgPath -ExpectedSize $rel.AssetSize -ProgressLabel 'Downloading Clash of Clans'
        Write-InstallerLog 'Verifying package SHA-1 checksum...'
        $actualHash = (Get-FileHash -Algorithm SHA1 -LiteralPath $pkgPath).Hash.ToLowerInvariant()
        if ($actualHash -ne $rel.AssetSha1) {
            Remove-Item -LiteralPath $pkgPath -Force -ErrorAction SilentlyContinue
            throw "Downloaded package SHA-1 mismatch (expected $($rel.AssetSha1), got $actualHash)."
        }
        Write-InstallerLog 'Package SHA-1 verified.'
    }

    return (Install-AndroidPackage -AdbExe $AdbExe -DeviceSerial $DeviceSerial -PackageFilePath $pkgPath -DeviceAbis $dev.Abis -VersionLabel $rel.VersionName -DoCleanReinstall:$CleanReinstallFlag -NoLaunch:$SkipLaunchFlag)
}

function Invoke-HabumiClashInstaller {
    $script:InstallerLogFile = $LogFile
    $script:InstallerResultFile = $ResultFile
    try {
        $curlExe = Resolve-CurlExe
        if (-not (Test-Path -LiteralPath $script:CacheDir)) {
            New-Item -ItemType Directory -Force -Path $script:CacheDir | Out-Null
        }

        if ($Mode -eq 'Aurora') {
            $dev = Ensure-AdbReady -AdbExe $AdbPath -DeviceSerial $Serial
            Write-InstallerLog "Connected to $Serial (SDK $($dev.Sdk), ABI $($dev.AbiHeader))."
            Write-InstallerLog 'Querying F-Droid API for latest Aurora Store...'
            $metaFile = Join-Path $script:CacheDir 'aurora_fdroid.json'
            Invoke-CurlDownload -CurlExe $curlExe -Url $script:AuroraFDroidApi -OutFile $metaFile -ProgressLabel 'Querying F-Droid'
            $json = Get-Content -LiteralPath $metaFile -Raw -Encoding UTF8 | ConvertFrom-Json
            Remove-Item -LiteralPath $metaFile -Force -ErrorAction SilentlyContinue
            [int]$vc = $json.suggestedVersionCode
            if ($vc -le 0) { throw 'F-Droid API did not return a valid Aurora Store versionCode.' }
            $apkUrl = "https://f-droid.org/repo/com.aurora.store_$vc.apk"
            $apkPath = Join-Path $script:CacheDir "com.aurora.store_$vc.apk"
            $expectedSha256 = ''
            if ($json.packages) {
                $pkgInfo = $json.packages | Where-Object { [int]$_.versionCode -eq $vc } | Select-Object -First 1
                if ($pkgInfo -and $pkgInfo.hashType -eq 'sha256' -and $pkgInfo.hash) {
                    $expectedSha256 = $pkgInfo.hash.Trim().ToLowerInvariant()
                }
            }
            $needDl = $true
            if ($expectedSha256 -and (Test-Path -LiteralPath $apkPath -PathType Leaf)) {
                $curHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $apkPath).Hash.ToLowerInvariant()
                if ($curHash -eq $expectedSha256) {
                    $needDl = $false
                }
            }
            if ($needDl) {
                Write-InstallerLog "Downloading Aurora Store v$vc from F-Droid..."
                Invoke-CurlDownload -CurlExe $curlExe -Url $apkUrl -OutFile $apkPath -ProgressLabel 'Downloading Aurora Store'
                if ($expectedSha256) {
                    $curHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $apkPath).Hash.ToLowerInvariant()
                    if ($curHash -ne $expectedSha256) {
                        Remove-Item -LiteralPath $apkPath -Force -ErrorAction SilentlyContinue
                        throw "Aurora Store SHA-256 mismatch (expected $expectedSha256, got $curHash)."
                    }
                }
            }
            $bytes = New-Object byte[] 4
            $fs = [System.IO.File]::OpenRead($apkPath)
            try { $null = $fs.Read($bytes, 0, 4) } finally { $fs.Dispose() }
            if ($bytes[0] -ne 0x50 -or $bytes[1] -ne 0x4B -or $bytes[2] -ne 0x03 -or $bytes[3] -ne 0x04) {
                Remove-Item -LiteralPath $apkPath -Force -ErrorAction SilentlyContinue
                throw 'Downloaded Aurora Store file is not a valid APK archive.'
            }
            Write-InstallerLog 'Installing Aurora Store via ADB...'
            $inst = Invoke-AdbTool -AdbExe $AdbPath -DeviceSerial $Serial -Arguments @('install', '-r', '-g', $apkPath)
            if (-not $inst.Ok -or $inst.Output -notmatch 'Success') {
                throw "Failed installing Aurora Store: $($inst.Output)"
            }
            if (-not $SkipLaunch) {
                $null = Invoke-AdbTool -AdbExe $AdbPath -DeviceSerial $Serial -Arguments @('shell', 'monkey', '-p', 'com.aurora.store', '-c', 'android.intent.category.LAUNCHER', '1')
            }
            $msg = "Installed Aurora Store (versionCode $vc). Sign in anonymously inside Aurora Store to update Clash of Clans."
            Write-InstallerLog $msg
            Write-InstallerResult -Ok $true -Code 'AURORA_INSTALLED' -Version "$vc" -CachedPath $apkPath -Message $msg
            return 0
        }

        if ($Mode -eq 'Local') {
            if (-not $LocalPath -or -not (Test-Path -LiteralPath $LocalPath -PathType Leaf)) {
                throw "Local package file not found: $LocalPath"
            }
            $dev = Ensure-AdbReady -AdbExe $AdbPath -DeviceSerial $Serial
            Write-InstallerLog "Connected to $Serial (SDK $($dev.Sdk), ABI $($dev.AbiHeader))."
            return (Install-AndroidPackage -AdbExe $AdbPath -DeviceSerial $Serial -PackageFilePath $LocalPath -DeviceAbis $dev.Abis -VersionLabel '' -DoCleanReinstall:$CleanReinstall -NoLaunch:$SkipLaunch)
        }

        if ($Mode -eq 'InstallHabumi') {
            $hab = Install-HabumiEmulator -CurlExe $curlExe -PreferredDir $HabumiInstallDir -FallbackAdbPath $AdbPath -DeviceSerial $Serial -ForceReinstall:$Force
            $msg = "Habumi ($($hab.Tag)) is installed and Android is ready at $Serial ($($hab.HabumiExe))."
            Write-InstallerLog $msg
            Write-InstallerResult -Ok $true -Code 'HABUMI_READY' -Version $hab.Tag -CachedPath $hab.HabumiExe -Message $msg
            return 0
        }

        if ($Mode -eq 'FullSetup') {
            $hab = Install-HabumiEmulator -CurlExe $curlExe -PreferredDir $HabumiInstallDir -FallbackAdbPath $AdbPath -DeviceSerial $Serial -ForceReinstall:$Force
            return (Invoke-ClashAutoInstall -CurlExe $curlExe -AdbExe $hab.AdbExe -DeviceSerial $Serial -CleanReinstallFlag:$CleanReinstall -ForceFlag:$Force -SkipLaunchFlag:$SkipLaunch -CheckOnlyFlag:$false)
        }

        # Mode == Auto
        return (Invoke-ClashAutoInstall -CurlExe $curlExe -AdbExe $AdbPath -DeviceSerial $Serial -CleanReinstallFlag:$CleanReinstall -ForceFlag:$Force -SkipLaunchFlag:$SkipLaunch -CheckOnlyFlag:$CheckOnly)
    } catch {
        $errMsg = $_.Exception.Message
        Write-InstallerLog "ERROR: $errMsg"
        Write-InstallerResult -Ok $false -Code 'ERROR' -Version '' -CachedPath '' -Message $errMsg
        return 1
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    exit (Invoke-HabumiClashInstaller)
}
