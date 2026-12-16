#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include "..\src\settings_autosave.ahk"
global EditBattleLoad := {Value: "1500"}, EditButtonDelta := {Value: "5"}, EditDeployDelta := {Value: "15"}
global EditMinGold := {Value: "500000"}, EditMinElixir := {Value: "500000"}
global EditTroop1Count := {Value: "1"}, EditTroop2Count := {Value: "1"}, EditTroop3Count := {Value: "1"}
global EditBBClickCount := {Value: "1"}, EditWindow := {Value: "Android"}
global EditADBProvider := {Text: "Habumi"}, EditBlueStacksSerial := {Value: "127.0.0.1:15555"}
global GPGDE_PROVIDER := "GPGDE", saved := 0
global CheckLootSearch := false, CheckWallUpgrade := false
global IsStarting := false, IsRunning := true, IsBBRunning := false, IsCalibrating := false, IsBBCalibrating := false
global ADBProvider := GPGDE_PROVIDER, HABUMI_PROVIDER := "Habumi", BlueStacksSerial := "127.0.0.1:5555", HabumiSerial := "127.0.0.1:15555"
global ADBConnectionSerial := "localhost:6520", ADBHelperSerial := "cached", ADBDisplaySerial := "cached", resets := 0
ResolveADBSerial(provider, value) => provider == GPGDE_PROVIDER ? "localhost:6520" : value
GetSelectedADBSerial() => ResolveADBSerial(ADBProvider, ADBProvider == HABUMI_PROVIDER ? HabumiSerial : BlueStacksSerial)
InvalidateADBClientMapping() {
    global resets
    resets++
}
ApplyAndSaveSettings() {
    global saved
    saved += 1
}
ValidateBlueStacksSerial(value) {
    if !InStr(value, ":")
        throw Error("Invalid serial")
}
LogMessage(*) {
}
try {
    Loop 3
        ApplyADBTarget(GPGDE_PROVIDER, "localhost:6520")
    if resets || ADBHelperSerial != "cached"
        throw Error("Unrelated settings edits invalidated the live Google Play session")
    try ApplyADBTarget("BlueStacks", "127.0.0.1:5556")
    if ADBProvider != GPGDE_PROVIDER || BlueStacksSerial != "127.0.0.1:5555"
        throw Error("Changed device during battle")
    IsRunning := false
    ApplyADBTarget("BlueStacks", "127.0.0.1:5556")
    ApplyADBTarget("BlueStacks", "127.0.0.1:5557")
    if resets != 2 || GetSelectedADBSerial() != "127.0.0.1:5557" || ADBHelperSerial != ""
        throw Error("Changing a serial must refresh the connection")
    AutoSaveSettings()
    if saved != 1
        throw Error("Valid settings did not save")
    EditMinGold.Value := ""
    AutoSaveSettings()
    if saved != 1
        throw Error("Empty numeric edit saved")
    EditMinGold.Value := "600000"
    EditBlueStacksSerial.Value := "invalid"
    AutoSaveSettings()
    if saved != 1
        throw Error("Invalid target saved")
    EditBlueStacksSerial.Value := "127.0.0.1:15555"
    AutoSaveSettings()
    if saved != 2
        throw Error("Corrected settings did not save")
    FileAppend("PASS: autosave accepts valid edits, retains settings during incomplete/invalid edits, and resumes after correction.`n", "*")
    ExitApp(0)
} catch as testFailure {
    FileAppend("FAIL: " testFailure.Message "`n", "*")
    ExitApp(1)
}
