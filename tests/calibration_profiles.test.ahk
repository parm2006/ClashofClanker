#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include "..\src\calibration_profiles.ahk"
global ADBProvider := "Google Play Games Developer Emulator", ADB_VIEWPORT_VERSION := 1, ADB_COORDINATE_VERSION := 2
global loaded := "", fixtureSerial := "localhost:6520", invalidated := 0
GetSelectedADBSerial() => fixtureSerial
LogMessage(*) => 0
IsADBViewportValid(l,t,r,b,w,h) => r > l && b > t && r <= w && b <= h
LoadConfig(path) {
    global loaded
    loaded := IniRead(path, "Coordinates", "AttackBtnX")
}
InvalidateADBClientMapping() {
    global invalidated
    invalidated++
}

temp := A_Temp "\clanker-calibration-" A_TickCount "-" DllCall("GetCurrentProcessId", "uint")
DirCreate(temp)
SetWorkingDir(temp)
EnvSet("LOCALAPPDATA", temp)
profile := CalibrationProfiles.PathFor(ADBProvider, fixtureSerial)
try {
    IniWrite("Provider=" ADBProvider Chr(10) "Serial=" fixtureSerial Chr(10) "Version=1" Chr(10)
        "Left=3" Chr(10) "Right=1225" Chr(10) "Top=39" Chr(10) "Bottom=722" Chr(10)
        "ClientWidth=1230" Chr(10) "ClientHeight=726", "config.ini", "ADBViewport")
    IniWrite(2, "config.ini", "ADB", "MainCalibrationVersion")
    IniWrite(70, "config.ini", "Coordinates", "AttackBtnX")
    IniWrite(632, "config.ini", "Coordinates", "ReturnHomeClickY")
    IniWrite(999, "config.ini", "Farming", "MinGold")
    CalibrationProfiles.Activate()
    if !FileExist(profile) || IniRead(profile, "Farming", "MinGold", "") != ""
        throw Error("Expected a calibration profile without farming preferences")
    FileSetTime("20200101000000", profile)
    IniWrite(0, "config.ini", "ADBViewport", "Version")
    IniWrite(1, "config.ini", "Coordinates", "AttackBtnX")
    if CalibrationProfiles.Save()
        throw Error("An incomplete wizard must not overwrite completed points")
    CalibrationProfiles.Activate()
    if loaded != 70 || invalidated != 1
        throw Error("Expired or lost the last completed calibration")
    fixtureSerial := "localhost:6521"
    CalibrationProfiles.Activate()
    if invalidated != 1 || CalibrationProfiles.Complete(profile, ADBProvider, fixtureSerial)
        throw Error("Applied another device's calibration")
    FileAppend("PASS: completed calibration survives restarts and incomplete edits.", "*")
} catch as e {
    FileAppend("FAIL: " e.Message " at " e.Line, "*")
    ExitApp 1
} finally {
    SetWorkingDir(A_ScriptDir)
    try FileDelete(profile)
    try FileDelete(temp "\config.ini")
    try DirDelete(temp "\ClashOfClanker\calibrations")
    try DirDelete(temp "\ClashOfClanker")
    try DirDelete(temp)
}
