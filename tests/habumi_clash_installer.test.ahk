#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include "..\src\habumi_clash_installer.ahk"

global IsRunning := false
global IsBBRunning := false
global IsStarting := false
global ADBProvider := "Habumi"
global HABUMI_PROVIDER := "Habumi"
global EditADBProvider := ""
global EditBlueStacksSerial := ""
global ADBStatusText := ""
global MyGui := ""

ApplyADBTarget(*) => ""
SaveConfig(*) => ""
GetSelectedADBSerial(*) => "127.0.0.1:15555"
ResolveADBPath(*) => "C:\Habumi\adb.exe"
LogMessage(*) => ""

AssertEq(actual, expected, msg) {
    if (actual !== expected)
        throw Error(msg " (expected '" String(expected) "', got '" String(actual) "')")
}

try {
    repoRoot := A_ScriptDir "\.."
    foundScript := HabumiFindClashInstallerScript(repoRoot)
    if (foundScript == "" || !FileExist(foundScript))
        throw Error("Expected HabumiFindClashInstallerScript to locate src\habumi_clash_installer.ps1")

    okRes := HabumiParseInstallerResult("ok=1`r`ncode=INSTALLED`r`nversion=19.32.21`r`ncached_path=C:\Temp\clash.xapk`r`nmessage=Installed Clash of Clans v19.32.21.`r`n")
    AssertEq(okRes.ok, true, "parsed ok flag")
    AssertEq(okRes.code, "INSTALLED", "parsed code")
    AssertEq(okRes.version, "19.32.21", "parsed version")
    AssertEq(okRes.cachedPath, "C:\Temp\clash.xapk", "parsed cached_path")
    AssertEq(okRes.message, "Installed Clash of Clans v19.32.21.", "parsed message")

    incRes := HabumiParseInstallerResult("ok=0`ncode=INCOMPATIBLE_EXISTING_INSTALL`nversion=19.32.21`ncached_path=C:\Cache\coc.xapk`nmessage=Signature mismatch`n")
    AssertEq(incRes.ok, false, "incompatible result ok=false")
    AssertEq(incRes.code, "INCOMPATIBLE_EXISTING_INSTALL", "incompatible result code")
    AssertEq(incRes.cachedPath, "C:\Cache\coc.xapk", "incompatible cached_path preserved")

    autoArgs := HabumiBuildInstallerArgs(
        "C:\My Apps\habumi_clash_installer.ps1",
        "C:\My Emulators\adb.exe",
        "127.0.0.1:15555",
        "Auto",
        "",
        false,
        false,
        "C:\Temp Folder\install.log",
        "C:\Temp Folder\result.txt"
    )
    AssertEq(
        autoArgs,
        'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\My Apps\habumi_clash_installer.ps1" -AdbPath "C:\My Emulators\adb.exe" -Serial "127.0.0.1:15555" -Mode Auto -LogFile "C:\Temp Folder\install.log" -ResultFile "C:\Temp Folder\result.txt"',
        "auto mode args quoting"
    )

    localArgs := HabumiBuildInstallerArgs(
        "C:\App\habumi_clash_installer.ps1",
        "C:\App\adb.exe",
        "127.0.0.1:15555",
        "Local",
        "C:\Users\Test User\Downloads\Clash of Clans.xapk",
        true,
        true
    )
    AssertEq(
        localArgs,
        'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\App\habumi_clash_installer.ps1" -AdbPath "C:\App\adb.exe" -Serial "127.0.0.1:15555" -Mode Local -LocalPath "C:\Users\Test User\Downloads\Clash of Clans.xapk" -CleanReinstall -Force',
        "local clean reinstall args"
    )

    auroraArgs := HabumiBuildInstallerArgs(
        "C:\App\habumi_clash_installer.ps1",
        "C:\App\adb.exe",
        "127.0.0.1:15555",
        "Aurora"
    )
    AssertEq(
        auroraArgs,
        'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\App\habumi_clash_installer.ps1" -AdbPath "C:\App\adb.exe" -Serial "127.0.0.1:15555" -Mode Aurora',
        "aurora mode args"
    )

    fullArgs := HabumiBuildInstallerArgs(
        "C:\App\habumi_clash_installer.ps1",
        "",
        "127.0.0.1:15555",
        "FullSetup"
    )
    AssertEq(
        fullArgs,
        'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\App\habumi_clash_installer.ps1" -Serial "127.0.0.1:15555" -Mode FullSetup',
        "full setup omits empty adb path"
    )

    tail := HabumiTailLines("line1`nline2`nline3`nline4`nline5`n", 4)
    AssertEq(tail, "line2`nline3`nline4`nline5", "tail last 4 lines")

    FileAppend("PASS: Habumi Clash installer AHK helpers passed all checks.`n", "*")
    ExitApp(0)
} catch as err {
    FileAppend("FAIL: " err.Message "`n", "*")
    ExitApp(1)
}
