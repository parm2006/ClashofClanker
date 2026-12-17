#Include "bundled_runtime.ahk"
; ==============================================================================
; Clash of Clanker — Portable Habumi Clash of Clans Installer / Sideload UI
; ==============================================================================

global HabumiInstallBusy := false
global HabumiInstallPid := 0
global HabumiInstallLogPath := ""
global HabumiInstallResultPath := ""
global HabumiInstallBtn := ""
global HabumiInstallDialog := ""

HabumiFindClashInstallerScript(scriptDir) {
    local cleanDir := RTrim(String(scriptDir), "\/")
    local bundled := cleanDir "\bin\habumi_clash_installer.ps1"
    if FileExist(bundled)
        return bundled
    local srcPath := cleanDir "\src\habumi_clash_installer.ps1"
    if FileExist(srcPath)
        return srcPath
    return ""
}

HabumiParseInstallerResult(text) {
    local isOk := false
    local code := ""
    local version := ""
    local cachedPath := ""
    local message := ""
    for _, rawLine in StrSplit(String(text), "`n", "`r") {
        local line := Trim(rawLine)
        if (line == "")
            continue
        if (SubStr(line, 1, 3) == "ok=") {
            isOk := (Trim(SubStr(line, 4)) == "1")
        } else if (SubStr(line, 1, 5) == "code=") {
            code := Trim(SubStr(line, 6))
        } else if (SubStr(line, 1, 8) == "version=") {
            version := Trim(SubStr(line, 9))
        } else if (SubStr(line, 1, 12) == "cached_path=") {
            cachedPath := Trim(SubStr(line, 13))
        } else if (SubStr(line, 1, 8) == "message=") {
            message := Trim(SubStr(line, 9))
        }
    }
    return {
        ok: isOk,
        code: code,
        version: version,
        cachedPath: cachedPath,
        message: message
    }
}

HabumiBuildInstallerArgs(scriptPath, adbPath, serial, mode, localPath := "", cleanReinstall := false, force := false, logFile := "", resultFile := "") {
    local cmd := 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' scriptPath '"'
    if (adbPath != "")
        cmd .= ' -AdbPath "' adbPath '"'
    cmd .= ' -Serial "' serial '"'
        . ' -Mode ' mode
    if (localPath != "")
        cmd .= ' -LocalPath "' localPath '"'
    if cleanReinstall
        cmd .= ' -CleanReinstall'
    if force
        cmd .= ' -Force'
    if (logFile != "")
        cmd .= ' -LogFile "' logFile '"'
    if (resultFile != "")
        cmd .= ' -ResultFile "' resultFile '"'
    return cmd
}

OpenHabumiClashInstaller(*) {
    global HabumiInstallBusy, IsRunning, IsBBRunning, IsStarting
    global EditADBProvider, EditBlueStacksSerial, ADBProvider, HABUMI_PROVIDER
    global HabumiInstallDialog, MyGui

    if HabumiInstallBusy {
        MsgBox("A Clash of Clans installation is already running. Watch the ADB status panel for progress.", "Habumi Clash Installer", "Iconi")
        return
    }
    if (IsRunning || IsBBRunning || IsStarting) {
        MsgBox("Pause the bot before installing or updating Clash of Clans.", "Habumi Clash Installer", "Icon!")
        return
    }

    local scriptPath := HabumiFindClashInstallerScript(BotRuntimeDir())
    if (scriptPath == "") {
        MsgBox("Installer helper script was not found (`bin\habumi_clash_installer.ps1` or `src\habumi_clash_installer.ps1`).", "Habumi Clash Installer", "Iconx")
        return
    }

    try {
        if IsObject(EditADBProvider) && IsObject(EditBlueStacksSerial) {
            ApplyADBTarget(EditADBProvider.Text, EditBlueStacksSerial.Value)
            SaveConfig()
        }
    } catch as cfgErr {
        MsgBox(cfgErr.Message, "ADB Configuration Error", "Iconx")
        return
    }

    if (ADBProvider != HABUMI_PROVIDER && ADBProvider != "Habuki") {
        local resp := MsgBox(
            "This Clash of Clans sideload helper is intended for Habumi (where Google Play Store is unavailable or hard to update).`n`n"
            . "Current provider: " ADBProvider " (" GetSelectedADBSerial() ")`n`nContinue anyway on this ADB target?",
            "Habumi Clash Installer",
            "YesNo Icon?")
        if (resp != "Yes")
            return
    }

    if IsObject(HabumiInstallDialog) {
        try HabumiInstallDialog.Destroy()
        HabumiInstallDialog := ""
    }

    local dlg := Gui("+Owner" MyGui.Hwnd " -MaximizeBox -MinimizeBox", "Habumi Emulator & Clash Installer")
    dlg.SetFont("s9.5", "Segoe UI")
    dlg.Add("Text", "x16 y14 w420", "Download Habumi (Windows 11 ARM64) and/or install & update Clash of Clans over ADB without signing into Google Play Store.")
    local chkClean := dlg.Add("Checkbox", "x16 y54 w420", "Uninstall existing Clash of Clans first (Clean Reinstall — link Supercell ID first!)")

    local btnFull := dlg.Add("Button", "x16 y90 w420 h36 Default", "Full Setup: Install Habumi (ARM64) + Clash of Clans")
    local btnHabumi := dlg.Add("Button", "x16 y132 w420 h34", "Install Habumi Emulator Only (Windows on ARM64)")
    local btnAuto := dlg.Add("Button", "x16 y174 w420 h34", "Auto Install / Update Clash of Clans Only (~850 MB XAPK)")
    local btnLocal := dlg.Add("Button", "x16 y216 w420 h34", "Install Clash from Local .xapk / .apks / .apk File...")
    local btnAurora := dlg.Add("Button", "x16 y258 w420 h34", "Install Aurora Store (F-Droid Fallback)")
    local btnCancel := dlg.Add("Button", "x316 y304 w120 h30", "Cancel")

    btnFull.OnEvent("Click", (*) => HabumiOnSelectMode(dlg, chkClean.Value, "FullSetup"))
    btnHabumi.OnEvent("Click", (*) => HabumiOnSelectMode(dlg, false, "InstallHabumi"))
    btnAuto.OnEvent("Click", (*) => HabumiOnSelectMode(dlg, chkClean.Value, "Auto"))
    btnLocal.OnEvent("Click", (*) => HabumiOnSelectMode(dlg, chkClean.Value, "Local"))
    btnAurora.OnEvent("Click", (*) => HabumiOnSelectMode(dlg, false, "Aurora"))
    btnCancel.OnEvent("Click", (*) => dlg.Destroy())
    dlg.OnEvent("Close", (*) => dlg.Destroy())

    HabumiInstallDialog := dlg
    dlg.Show("w452 h348")
}

HabumiOnSelectMode(dlg, cleanReinstall, mode) {
    global HabumiInstallDialog
    local chosenLocal := ""
    local forceFlag := false
    if (mode == "FullSetup" || mode == "InstallHabumi") {
        local arch := StrUpper(EnvGet("PROCESSOR_ARCHITECTURE") EnvGet("PROCESSOR_ARCHITEW6432"))
        if !InStr(arch, "ARM64") {
            local armResp := MsgBox(
                "Habumi requires Windows 11 ARM64 (Snapdragon). This PC reports x86-64.`n`n"
                . "Continue downloading/installing Habumi anyway?",
                "Windows on ARM64 Required",
                "YesNo Icon!")
            if (armResp != "Yes")
                return
            forceFlag := true
        }
    }
    if (mode == "Local") {
        chosenLocal := FileSelect(1, A_ScriptDir, "Select Clash of Clans Package", "Android Packages (*.xapk; *.apks; *.apkm; *.apk; *.zip)")
        if (chosenLocal == "")
            return
    }
    if cleanReinstall && (mode != "InstallHabumi" && mode != "Aurora") {
        local warn := MsgBox(
            "Clean Reinstall will UNINSTALL Clash of Clans first.`n`n"
            . "Make sure your village is backed up with Supercell ID or Google Play Games so progress is not lost.`n`nProceed?",
            "Confirm Clean Reinstall",
            "YesNo Icon!")
        if (warn != "Yes")
            return
    }
    try dlg.Destroy()
    HabumiInstallDialog := ""
    HabumiStartClashInstall(mode, chosenLocal, cleanReinstall, forceFlag)
}

HabumiStartClashInstall(mode, localPath := "", cleanReinstall := false, force := false) {
    global HabumiInstallBusy, HabumiInstallPid, HabumiInstallLogPath, HabumiInstallResultPath
    global HabumiInstallBtn, ADBStatusText

    if HabumiInstallBusy
        return

    local scriptPath := HabumiFindClashInstallerScript(BotRuntimeDir())
    if (scriptPath == "") {
        MsgBox("Installer helper script was not found.", "Habumi Clash Installer", "Iconx")
        return
    }

    local adbPath := ""
    local serial := ""
    try {
        serial := GetSelectedADBSerial()
    } catch as serialErr {
        if IsObject(ADBStatusText)
            ADBStatusText.Value := "Installer failed: " serialErr.Message
        LogMessage("Clash installer aborted: " serialErr.Message)
        return
    }
    try {
        adbPath := ResolveADBPath()
    } catch as adbErr {
        if (mode != "InstallHabumi" && mode != "FullSetup") {
            if IsObject(ADBStatusText)
                ADBStatusText.Value := "Installer failed: " adbErr.Message
            LogMessage("Clash installer aborted: " adbErr.Message)
            return
        }
        adbPath := ""
    }

    local tempDir := EnvGet("TEMP")
    if (tempDir == "")
        tempDir := A_Temp
    tempDir := RTrim(tempDir, "\/")
    local pidToken := ProcessExist() "_" A_TickCount
    HabumiInstallLogPath := tempDir "\coc_habumi_install_" pidToken ".log"
    HabumiInstallResultPath := tempDir "\coc_habumi_install_" pidToken ".result.txt"
    try FileDelete(HabumiInstallLogPath)
    try FileDelete(HabumiInstallResultPath)

    HabumiInstallBusy := true
    if IsObject(HabumiInstallBtn)
        HabumiInstallBtn.Enabled := false
    if IsObject(ADBStatusText)
        ADBStatusText.Value := "Starting Clash of Clans installer (" mode ") on " serial "..."
    LogMessage("Clash installer started (" mode ") on " serial ".")

    try {
        local cmd := HabumiBuildInstallerArgs(scriptPath, adbPath, serial, mode, localPath, cleanReinstall, force, HabumiInstallLogPath, HabumiInstallResultPath)
        local pid := 0
        Run(cmd, A_ScriptDir, "Hide", &pid)
        HabumiInstallPid := pid
        SetTimer(HabumiPollClashInstall, 400)
    } catch as launchErr {
        HabumiInstallBusy := false
        HabumiInstallPid := 0
        if IsObject(HabumiInstallBtn)
            HabumiInstallBtn.Enabled := true
        if IsObject(ADBStatusText)
            ADBStatusText.Value := "Failed starting Clash installer: " launchErr.Message
        LogMessage("Clash installer launch error: " launchErr.Message)
    }
}

HabumiTailLines(text, maxLines := 4) {
    local lines := []
    for _, rawLine in StrSplit(String(text), "`n", "`r") {
        local t := Trim(rawLine)
        if (t != "")
            lines.Push(t)
    }
    if (lines.Length == 0)
        return ""
    local start := Max(1, lines.Length - maxLines + 1)
    local out := ""
    Loop (lines.Length - start + 1) {
        local idx := start + A_Index - 1
        out .= (out != "" ? "`n" : "") lines[idx]
    }
    return out
}

HabumiPollClashInstall() {
    global HabumiInstallBusy, HabumiInstallPid, HabumiInstallLogPath, HabumiInstallResultPath
    global HabumiInstallBtn, ADBStatusText

    if (HabumiInstallLogPath != "" && FileExist(HabumiInstallLogPath)) {
        try {
            local tail := HabumiTailLines(FileRead(HabumiInstallLogPath, "UTF-8"), 4)
            if (tail != "" && IsObject(ADBStatusText))
                ADBStatusText.Value := tail
        }
    }

    if (HabumiInstallPid != 0 && ProcessExist(HabumiInstallPid) != 0)
        return

    SetTimer(HabumiPollClashInstall, 0)
    HabumiInstallPid := 0
    HabumiInstallBusy := false
    if IsObject(HabumiInstallBtn)
        HabumiInstallBtn.Enabled := true

    local rawResult := ""
    if (HabumiInstallResultPath != "" && FileExist(HabumiInstallResultPath)) {
        try rawResult := FileRead(HabumiInstallResultPath, "UTF-8")
        try FileDelete(HabumiInstallResultPath)
    }
    if (HabumiInstallLogPath != "" && FileExist(HabumiInstallLogPath)) {
        try FileDelete(HabumiInstallLogPath)
    }

    local res := HabumiParseInstallerResult(rawResult)
    if res.ok {
        local msg := (res.message != "") ? res.message : "Clash of Clans installation completed."
        if IsObject(ADBStatusText)
            ADBStatusText.Value := msg
        LogMessage("Clash installer: " msg)
        return
    }

    if (res.code == "INCOMPATIBLE_EXISTING_INSTALL" && res.cachedPath != "" && FileExist(res.cachedPath)) {
        local prompt := MsgBox(
            "Android rejected the in-place update due to an incompatible existing install (e.g. Play Store split mismatch or downgrade).`n`n"
            . "Make sure your village is linked to Supercell ID, then click Yes to uninstall the old copy and cleanly reinstall using the already-downloaded package.",
            "Clean Reinstall Required",
            "YesNo Icon!")
        if (prompt == "Yes") {
            HabumiStartClashInstall("Local", res.cachedPath, true, true)
            return
        }
    }

    local errText := (res.message != "") ? res.message : "Clash of Clans installation failed."
    if IsObject(ADBStatusText)
        ADBStatusText.Value := "Installer error: " errText
    LogMessage("Clash installer failed: " errText)
}
