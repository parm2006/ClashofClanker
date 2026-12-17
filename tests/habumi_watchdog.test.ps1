$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$source = Get-Content (Join-Path $root 'src/habumi_watchdog.ahk') -Raw
if ($source -match 'winmgmts|Win32_Process|ExecQuery') {
    throw 'src/habumi_watchdog.ahk must not rely on WMI/winmgmts (fails with 0x80004005).'
}
$start = $source.IndexOf('TickHabumiWatchdog() {')
$end = $source.IndexOf('WaitForHabumiWatchdog(', $start)
$tick = $source.Substring($start, $end - $start)
$helpersEnd = $source.IndexOf('ResolveHabumiBinDir()')
$processHelpers = $source.Substring(0, $helpersEnd)
# Execute the actual state machine with native boundaries replaced by recording fakes.
$tick = $tick.Replace('A_TickCount', 'FakeTick').Replace('ProcessGetPath(', 'FakeProcessPath(').Replace('ProcessClose(', 'FakeClose(').Replace('Run(', 'FakeLaunch(')
$test = @'
#Requires AutoHotkey v2.0
#Warn All, StdOut
global FakeTick := 10000, fakeAlive := true, fakeADB := true, killed := [], launched := 0, paused := 0
global ADBConnectionSerial := "cached", ADBHelperSerial := "cached", ADBDisplaySerial := "cached"
Reset() {
    global HabumiWatchdog, killed, launched, fakeAlive, fakeADB, FakeTick
    HabumiWatchdog := {enabled:true, booting:false, missing:0, probe:0, deadline:0, launched:0, epoch:0, consumed:0, bin:"C:\fixture"}
    killed := [], launched := 0, fakeAlive := true, fakeADB := true, FakeTick := 10000
}
HabumiAndroidAlive() {
    global fakeAlive
    return fakeAlive
}
HabumiADBAlive() {
    global fakeADB
    return fakeADB
}
MoveHabumiToControllerDesktop() {
}
HabumiInstallationPids(name) => name == "Habumi.exe" ? [100] : [200]
FakeProcessPath(pid) => pid == 100 ? "C:\fixture\Habumi.exe" : "C:\fixture\qemu-nostro.exe"
FakeClose(pid) {
    global killed
    killed.Push(pid)
}
FakeLaunch(*) {
    global launched
    launched += 1
}
GetSelectedADBSerial() => "127.0.0.1:15555"
QuoteADBArgument(value) => value
RunADB(*) => {Ok:true, Output:"1"}
LogMessage(*) {
}
StopHabumiWatchdog() {
    global HabumiWatchdog
    HabumiWatchdog.enabled := false
}
PauseBot() {
    global paused
    paused += 1
}
Check(value, message) {
    if !value
        throw Error(message)
}
'@
$test += "`n" + $processHelpers + "`n" + $tick + @'

try {
    Reset()
    TickHabumiWatchdog()
    Check(launched == 0 && killed.Length == 0, "Healthy emulator must remain untouched")
    HabumiWatchdog.forceRestart := true
    FakeTick += 2000
    TickHabumiWatchdog()
    Check(launched == 1 && killed.Length == 2 && !HabumiWatchdog.forceRestart, "Hourly reboot must cycle healthy Habumi once")
    Reset()
    fakeAlive := false
    Loop 3 {
        FakeTick += 2000
        TickHabumiWatchdog()
    }
    Check(launched == 1 && killed.Length == 2 && HabumiWatchdog.booting, "Confirmed loss restarts launcher and QEMU once")
    Check(ADBConnectionSerial == "" && HabumiWatchdog.epoch == 1, "Restart clears connection cache and marks interrupted flow")
    Check(HabumiWatchdog.deadline == FakeTick + 240000, "Boot allowance must be doubled to 240 seconds")
    FakeTick += 10000
    TickHabumiWatchdog()
    Check(launched == 1, "Boot grace period must prevent restart loops")
    fakeAlive := true
    FakeTick += 20000
    TickHabumiWatchdog()
    Check(!HabumiWatchdog.booting && HabumiWatchdog.missing == 0, "Boot-complete signal restores health")
    StopHabumiWatchdog()
    fakeAlive := false
    FakeTick += 2000
    TickHabumiWatchdog()
    Check(launched == 1 && killed.Length == 2, "Pause prevents all recovery actions")
    Reset()
    HabumiWatchdog.booting := true
    HabumiWatchdog.deadline := FakeTick - 1
    TickHabumiWatchdog()
    Check(HabumiWatchdog.enabled && paused == 0 && !HabumiWatchdog.booting, "Boot timeout should allow another recovery attempt")
    Reset()
    fakeADB := false
    TickHabumiWatchdog()
    Check(launched == 0, "A single ADB failure must not restart")
    fakeADB := true
    FakeTick += 2000
    TickHabumiWatchdog()
    Check(HabumiWatchdog.missing == 0 && launched == 0, "Recovered ADB clears failed-check count")
    fakeADB := false
    Loop 3 {
        FakeTick += 2000
        TickHabumiWatchdog()
    }
    Check(launched == 1, "Persistent ADB loss restarts even with the Android window present")

    ; Test Win32 Toolhelp32 process helper & Habumi 0.2.x nested installation path matcher.
    selfPids := HabumiListProcessIdsByName("AutoHotkey64.exe")
    Check(selfPids.Length >= 1, "Toolhelp32 must enumerate running processes without WMI")
    Check(HabumiRootDirFromBin("C:\Users\u\Habumi\runtime\bin") == "C:\Users\u\Habumi", "Strip nested runtime\bin suffix")
    Check(HabumiRootDirFromBin("C:\Users\u\Habumi-Trial\runtime-package\runtime\bin") == "C:\Users\u\Habumi-Trial", "Strip runtime-package\runtime\bin suffix")
    HabumiWatchdog := {bin:"C:\Users\u\Habumi", root:"C:\Users\u\Habumi"}
    Check(HabumiPathMatchesInstallation("C:\Users\u\Habumi\Habumi.exe", "Habumi.exe"), "Match top-level Habumi.exe")
    Check(HabumiPathMatchesInstallation("C:\Users\u\Habumi\runtime\bin\qemu-nostro.exe", "qemu-nostro.exe"), "Match nested runtime\bin qemu-nostro.exe")
    Check(!HabumiPathMatchesInstallation("C:\Other\Habumi\runtime\bin\qemu-nostro.exe", "qemu-nostro.exe"), "Reject unrelated Habumi installation")
    HabumiWatchdog := {bin:"C:\fixture", root:""}
    Check(HabumiPathMatchesInstallation("C:\fixture\qemu-nostro.exe", "qemu-nostro.exe"), "Match flat installation layout")

    FileAppend("PASS: missing window OR ADB loss, WMI-free Toolhelp32 + Habumi 0.2.x matching, transient failures, healthy, confirmed crash, exact-PID cleanup, boot grace, reconnection cache, Pause, and boot timeout.`n", "*")
    ExitApp(0)
} catch as failure {
    FileAppend("FAIL: " failure.Message "`n", "*")
    ExitApp(1)
}
'@
New-Item -ItemType Directory -Force -Path (Join-Path $root 'scratch') | Out-Null
$path = Join-Path $root 'scratch/habumi-watchdog-isolated.test.ahk'
[IO.File]::WriteAllText($path, $test)
$exe = Join-Path $env:LOCALAPPDATA "Programs/AutoHotkey/v2/AutoHotkey64.exe"
if (!(Test-Path $exe)) { $exe = Join-Path $env:ProgramFiles "AutoHotkey/v2/AutoHotkey64.exe" }
$output = Join-Path $root 'scratch/habumi-watchdog-isolated.txt'
$errors = Join-Path $root 'scratch/habumi-watchdog-isolated-error.txt'
$process = Start-Process -FilePath $exe -ArgumentList '/ErrorStdOut', $path -WindowStyle Hidden -PassThru -RedirectStandardOutput $output -RedirectStandardError $errors
$null = $process.Handle
if (!$process.WaitForExit(10000)) {
    $process.Kill()
    throw 'Watchdog test timed out.'
}
Get-Content $output, $errors
if ($process.ExitCode -ne 0) { throw 'Watchdog tests failed.' }
