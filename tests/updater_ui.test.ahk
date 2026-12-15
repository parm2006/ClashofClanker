#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include "..\src\updater_ui.ahk"

global BOT_VERSION := "3.0.3"
global IsRunning := false
global IsBBRunning := false
global IsStarting := false
global THEMED_CLR_INK := "2A2018"
global THEMED_CLR_MUTED := "62503D"
global THEMED_CLR_CARD := "EAE0CA"
global THEMED_CLR_LOG_BG := "211B16"
global THEMED_CLR_LOG_FG := "EFE6D4"
global THEMED_FONT_MONO := "Consolas"

ThemedAddCard(*) => ""
ThemedAddTabText(*) => ""
ThemedAddTabCtrl(tabIdx, ctrl) => ctrl
ThemedAddActionButton(*) => ""
LogMessage(*) => ""
PauseBot(*) => ""

AssertEq(actual, expected, msg) {
    if (actual !== expected)
        throw Error(msg " (expected '" String(expected) "', got '" String(actual) "')")
}

try {
    ; Version normalization
    AssertEq(UpdaterNormalizeVersion("3.0.3"), "3.0.3", "plain semver")
    AssertEq(UpdaterNormalizeVersion("  v3.0.3 `r`n"), "3.0.3", "trimmed leading v")
    AssertEq(UpdaterNormalizeVersion("V3.0.3.0"), "3.0.3", "4-part version")
    AssertEq(UpdaterNormalizeVersion("3.0.3-rc.1"), "", "prerelease rejected")
    AssertEq(UpdaterNormalizeVersion("setup"), "", "non-version rejected")

    ; SemVer comparison
    AssertEq(UpdaterCompareSemVer("3.0.4", "3.0.3"), 1, "patch bump greater")
    AssertEq(UpdaterCompareSemVer("v3.1.0", "3.0.99"), 1, "minor bump greater")
    AssertEq(UpdaterCompareSemVer("3.0.3", "v3.0.3"), 0, "equal versions")
    AssertEq(UpdaterCompareSemVer("3.0.2", "3.0.3"), -1, "older version lesser")
    AssertEq(UpdaterCompareSemVer("bad", "3.0.3"), 0, "invalid version safe zero")

    ; Check result parsing
    okRes := UpdaterParseCheckResult("ok=1`r`nversion=3.0.4`r`n")
    AssertEq(okRes.ok, true, "parsed ok flag")
    AssertEq(okRes.version, "3.0.4", "parsed version")

    errRes := UpdaterParseCheckResult("ok=0`nerror=GitHub offline`n")
    AssertEq(errRes.ok, false, "parsed failure ok=false")
    AssertEq(errRes.error, "GitHub offline", "parsed error message")

    badRes := UpdaterParseCheckResult("ok=1`nversion=setup`n")
    AssertEq(badRes.ok, false, "invalid version tag fails check")

    ; Setup exe lookup in source tree vs compiled install dir
    repoRoot := A_ScriptDir "\.."
    foundPinned := UpdaterFindSetupExe(repoRoot, false)
    if (foundPinned == "" || !FileExist(foundPinned))
        throw Error("Expected UpdaterFindSetupExe to locate pinned ClashOfClankerSetup.exe in source mode")

    ; Self-update gating: never overwrite an uncompiled source checkout
    AssertEq(UpdaterCanSelfUpdate("C:\Repo\coc", false, "C:\Repo\coc\packaging\web\ClashOfClankerSetup.exe"), false, "source mode blocks self-update")
    AssertEq(UpdaterCanSelfUpdate("C:\Apps\ClashOfClanker", true, ""), false, "missing setup exe blocks self-update")
    AssertEq(UpdaterCanSelfUpdate("C:\Apps\ClashOfClanker", true, "C:\Apps\ClashOfClanker\ClashOfClankerSetup.exe"), true, "compiled install enables self-update")

    ; CLI argument quoting with spaces
    chkArgs := UpdaterBuildCheckArgs("C:\My Apps\ClashOfClankerSetup.exe", "C:\Temp Folder\out.txt")
    AssertEq(chkArgs, '"C:\My Apps\ClashOfClankerSetup.exe" --check-update --out "C:\Temp Folder\out.txt"', "check args format")

    updArgs := UpdaterBuildUpdateArgs("C:\My Apps\ClashOfClankerSetup.exe", 4321, "C:\My Apps\ClashOfClanker\", false)
    AssertEq(updArgs, '"C:\My Apps\ClashOfClankerSetup.exe" --update --pid 4321 --dir "C:\My Apps\ClashOfClanker" --relaunch', "update args format")

    forceArgs := UpdaterBuildUpdateArgs("C:\My Apps\ClashOfClankerSetup.exe", 4321, "C:\My Apps\ClashOfClanker", true)
    AssertEq(forceArgs, '"C:\My Apps\ClashOfClankerSetup.exe" --force-update --pid 4321 --dir "C:\My Apps\ClashOfClanker" --relaunch', "force-update args format")

    FileAppend("PASS: updater UI helpers passed all unit checks.`n", "*")
    ExitApp(0)
} catch as err {
    FileAppend("FAIL: " err.Message "`n", "*")
    ExitApp(1)
}
