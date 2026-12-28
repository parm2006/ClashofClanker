#Include "bundled_runtime.ahk"
; ==============================================================================
; Clash of Clanker — Built-In Self-Updater & GUI Update Tab
; ==============================================================================

global UpdateStatusText := ""
global UpdateLogText := ""
global UpdatePrimaryBtn := ""
global UpdateForceBtn := ""
global UpdateBusy := false
global UpdateAvailableVersion := ""
global UpdateCheckPid := 0
global UpdateCheckOutPath := ""
global UpdateCheckStartedTick := 0
global UpdateCheckSilent := false
global UpdateInstallPid := 0

UpdaterGetCurrentVersion() {
    global BOT_VERSION
    return IsSet(BOT_VERSION) ? BOT_VERSION : "3.0.15"
}

UpdaterNormalizeVersion(verStr) {
    local clean := Trim(String(verStr), " `t`r`n")
    if (clean == "")
        return ""
    if (SubStr(clean, 1, 1) == "v" || SubStr(clean, 1, 1) == "V")
        clean := SubStr(clean, 2)
    if RegExMatch(clean, "^(\d+)\.(\d+)\.(\d+)(?:\.\d+)?$", &m)
        return m[1] "." m[2] "." m[3]
    return ""
}

UpdaterCompareSemVer(vA, vB) {
    local normA := UpdaterNormalizeVersion(vA)
    local normB := UpdaterNormalizeVersion(vB)
    if (normA == "" || normB == "")
        return 0
    local partsA := StrSplit(normA, ".")
    local partsB := StrSplit(normB, ".")
    Loop 3 {
        local nA := Integer(partsA[A_Index])
        local nB := Integer(partsB[A_Index])
        if (nA < nB)
            return -1
        if (nA > nB)
            return 1
    }
    return 0
}

UpdaterParseCheckResult(text) {
    local isOk := false
    local rawVer := ""
    local errMsg := ""
    for _, rawLine in StrSplit(String(text), "`n", "`r") {
        local line := Trim(rawLine)
        if (line == "")
            continue
        if (SubStr(line, 1, 3) == "ok=") {
            isOk := (Trim(SubStr(line, 4)) == "1")
        } else if (SubStr(line, 1, 8) == "version=") {
            rawVer := Trim(SubStr(line, 9))
        } else if (SubStr(line, 1, 6) == "error=") {
            errMsg := Trim(SubStr(line, 7))
        }
    }
    local normVer := UpdaterNormalizeVersion(rawVer)
    if (isOk && normVer != "")
        return {ok: true, version: normVer, error: ""}
    if (errMsg == "")
        errMsg := "Could not read latest GitHub release version."
    return {ok: false, version: "", error: errMsg}
}

UpdaterFindSetupExe(scriptDir, isCompiled := "") {
    if (isCompiled == "")
        isCompiled := A_IsCompiled
    local cleanDir := RTrim(String(scriptDir), "\/")
    local primary := cleanDir "\ClashOfClankerSetup.exe"
    if FileExist(primary)
        return primary
    if !isCompiled {
        local pinned := cleanDir "\packaging\web\ClashOfClankerSetup.exe"
        if FileExist(pinned)
            return pinned
        local built := cleanDir "\dist\ClashOfClankerSetup.exe"
        if FileExist(built)
            return built
    }
    return ""
}

UpdaterCanSelfUpdate(scriptDir, isCompiled, setupExePath) {
    return !!(isCompiled && setupExePath != "" && scriptDir != "")
}

UpdaterBuildCheckArgs(setupExe, outFile) {
    return '"' setupExe '" --check-update --out "' outFile '"'
}

UpdaterBuildUpdateArgs(setupExe, targetPid, installDir, forceUpdate := false) {
    local flag := forceUpdate ? "--force-update" : "--update"
    local cleanDir := RTrim(String(installDir), "\/")
    return '"' setupExe '" ' flag ' --pid ' targetPid ' --dir "' cleanDir '" --relaunch'
}

AddUpdateTabControls(guiObj, tabIdx := 6) {
    global UpdateStatusText, UpdateLogText, UpdatePrimaryBtn, UpdateForceBtn
    global THEMED_CLR_INK, THEMED_CLR_MUTED, THEMED_CLR_CARD
    global THEMED_CLR_LOG_BG, THEMED_CLR_LOG_FG, THEMED_FONT_MONO

    local curVer := UpdaterGetCurrentVersion()
    local setupExe := UpdaterFindSetupExe(BotRuntimeDir(), A_IsCompiled)
    local setupDesc := (setupExe != "") ? setupExe : "Not found in app folder (download ClashOfClankerSetup.exe)"

    ThemedAddCard(guiObj, tabIdx, 16, 132, 432, 144, "CLASH OF CLANKER UPDATES")
    ThemedAddTabText(guiObj, tabIdx, 30, 160, 404, 24, "Clash of Clanker v" curVer, "c" THEMED_CLR_INK " Background" THEMED_CLR_CARD, "s11 Bold")
    ThemedAddTabText(guiObj, tabIdx, 30, 188, 404, 20, "Channel: Stable releases (GitHub)  •  config.ini preserved", "c" THEMED_CLR_MUTED " Background" THEMED_CLR_CARD, "s9")
    UpdateStatusText := ThemedAddTabText(guiObj, tabIdx, 30, 214, 404, 48, "Click Check for Updates to check GitHub Releases.", "+Wrap c" THEMED_CLR_INK " Background" THEMED_CLR_CARD, "s9.5")

    UpdatePrimaryBtn := ThemedAddActionButton(guiObj, tabIdx, 16, 288, 210, 50, "CHECK FOR UPDATES", "Check GitHub", "blue", true, (*) => UpdaterOnPrimaryClick())
    UpdateForceBtn := ThemedAddActionButton(guiObj, tabIdx, 238, 288, 210, 50, "FORCE UPDATE", "Reinstall latest", "amber", true, (*) => UpdaterRunInstall(true))

    ThemedAddCard(guiObj, tabIdx, 16, 350, 432, 152, "UPDATE STATUS & VERIFICATION")
    local initialLog := "Installed Version: v" curVer
        . "`nMode: " (A_IsCompiled ? "Installed app" : "Running from source (read-only check)")
        . "`nBundled Updater: " setupDesc
        . "`nLast Check: Pending..."
    UpdateLogText := ThemedAddTabCtrl(tabIdx, guiObj.Add("Text", "x28 y378 w408 h112 +Border +Wrap Background" THEMED_CLR_LOG_BG " c" THEMED_CLR_LOG_FG, initialLog))
    UpdateLogText.SetFont("s8.5", THEMED_FONT_MONO)

    ThemedAddCard(guiObj, tabIdx, 16, 514, 432, 80, "BUILT-IN SELF-UPDATER")
    ThemedAddTabText(guiObj, tabIdx, 30, 542, 404, 42, "Updates download and SHA-256 verify the latest release, close Clash of Clanker, replace app files while keeping config.ini, and relaunch.", "+Wrap c" THEMED_CLR_MUTED " Background" THEMED_CLR_CARD, "s9")
}

UpdaterSetLog(summaryLine) {
    global UpdateLogText
    if !IsObject(UpdateLogText)
        return
    local curVer := UpdaterGetCurrentVersion()
    local setupExe := UpdaterFindSetupExe(BotRuntimeDir(), A_IsCompiled)
    local setupDesc := (setupExe != "") ? setupExe : "Missing (download ClashOfClankerSetup.exe)"
    UpdateLogText.Value := "Installed Version: v" curVer
        . "`nMode: " (A_IsCompiled ? "Installed app" : "Running from source (read-only check)")
        . "`nBundled Updater: " setupDesc
        . "`n" summaryLine
}

UpdaterOnPrimaryClick(*) {
    global UpdateAvailableVersion, UpdateBusy
    if UpdateBusy
        return
    if (UpdateAvailableVersion != "") {
        UpdaterRunInstall(false)
        return
    }
    UpdaterStartCheck(false)
}

UpdaterStartCheck(silent := false) {
    global UpdateBusy, UpdateAvailableVersion, UpdateStatusText, UpdatePrimaryBtn, UpdateForceBtn
    global UpdateCheckPid, UpdateCheckOutPath, UpdateCheckStartedTick, UpdateCheckSilent

    if UpdateBusy
        return

    local setupExe := UpdaterFindSetupExe(BotRuntimeDir(), A_IsCompiled)
    if (setupExe == "") {
        if IsObject(UpdateStatusText) && !silent
            UpdateStatusText.Value := "ClashOfClankerSetup.exe was not found in the app folder."
        UpdaterSetLog("Last Check: Updater missing in " A_ScriptDir)
        return
    }

    local tempDir := EnvGet("TEMP")
    if (tempDir == "")
        tempDir := A_Temp
    UpdateCheckOutPath := RTrim(tempDir, "\/") "\coc_update_check_" ProcessExist() ".txt"
    try FileDelete(UpdateCheckOutPath)

    UpdateBusy := true
    UpdateCheckSilent := silent
    UpdateCheckStartedTick := A_TickCount
    if IsObject(UpdatePrimaryBtn)
        UpdatePrimaryBtn.Enabled := false
    if IsObject(UpdateForceBtn)
        UpdateForceBtn.Enabled := false
    if IsObject(UpdateStatusText) && !silent
        UpdateStatusText.Value := "Checking GitHub Releases..."
    UpdaterSetLog("Last Check: Querying GitHub Releases...")

    try {
        local pid := 0
        Run(UpdaterBuildCheckArgs(setupExe, UpdateCheckOutPath), A_ScriptDir, "Hide", &pid)
        UpdateCheckPid := pid
        SetTimer(UpdaterPollCheck, 150)
    } catch as checkErr {
        UpdateBusy := false
        UpdateCheckPid := 0
        if IsObject(UpdatePrimaryBtn)
            UpdatePrimaryBtn.Enabled := true
        if IsObject(UpdateForceBtn)
            UpdateForceBtn.Enabled := true
        if IsObject(UpdateStatusText) && !UpdateCheckSilent
            UpdateStatusText.Value := "Failed starting update check: " checkErr.Message
        UpdaterSetLog("Last Check Error: " checkErr.Message)
    }
}

UpdaterPollCheck() {
    global UpdateBusy, UpdateAvailableVersion, UpdateStatusText, UpdatePrimaryBtn, UpdateForceBtn
    global UpdateCheckPid, UpdateCheckOutPath, UpdateCheckStartedTick, UpdateCheckSilent

    local stillRunning := (UpdateCheckPid != 0 && ProcessExist(UpdateCheckPid) != 0)
    if (stillRunning && (A_TickCount - UpdateCheckStartedTick) < 20000)
        return

    SetTimer(UpdaterPollCheck, 0)
    if stillRunning {
        try ProcessClose(UpdateCheckPid)
    }
    UpdateCheckPid := 0
    UpdateBusy := false

    local rawText := ""
    if (UpdateCheckOutPath != "" && FileExist(UpdateCheckOutPath)) {
        try rawText := FileRead(UpdateCheckOutPath, "UTF-8")
        try FileDelete(UpdateCheckOutPath)
    }

    local res := UpdaterParseCheckResult(rawText)
    local curVer := UpdaterGetCurrentVersion()

    if IsObject(UpdatePrimaryBtn)
        UpdatePrimaryBtn.Enabled := true
    if IsObject(UpdateForceBtn)
        UpdateForceBtn.Enabled := true

    if !res.ok {
        UpdateAvailableVersion := ""
        if IsObject(UpdatePrimaryBtn)
            UpdatePrimaryBtn.SetState("CHECK AGAIN", "Retry GitHub", "blue")
        if !UpdateCheckSilent && IsObject(UpdateStatusText)
            UpdateStatusText.Value := "Could not check GitHub Releases. Check your connection and try again."
        UpdaterSetLog("Last Check Failed: " res.error)
        return
    }

    local cmp := UpdaterCompareSemVer(res.version, curVer)
    if (cmp > 0) {
        UpdateAvailableVersion := res.version
        if IsObject(UpdateStatusText)
            UpdateStatusText.Value := "Clash of Clanker v" res.version " is available!"
        if IsObject(UpdatePrimaryBtn)
            UpdatePrimaryBtn.SetState("UPDATE NOW", "Install v" res.version, "green")
        UpdaterSetLog("Latest on GitHub: v" res.version " (update available)")
        LogMessage("Update available: v" res.version " (open Update tab to install).")
    } else {
        UpdateAvailableVersion := ""
        if IsObject(UpdateStatusText)
            UpdateStatusText.Value := "You have the latest version (v" curVer ")."
        if IsObject(UpdatePrimaryBtn)
            UpdatePrimaryBtn.SetState("CHECK AGAIN", "Up to date", "blue")
        UpdaterSetLog("Latest on GitHub: v" res.version " (up to date)")
    }
}

UpdaterRunInstall(forceUpdate := false) {
    global UpdateBusy, UpdateStatusText, UpdatePrimaryBtn, UpdateForceBtn, UpdateInstallPid
    global IsRunning, IsBBRunning, IsStarting

    if UpdateBusy
        return

    local setupExe := UpdaterFindSetupExe(BotRuntimeDir(), A_IsCompiled)
    if !UpdaterCanSelfUpdate(A_ScriptDir, A_IsCompiled, setupExe) {
        MsgBox(
            "The built-in updater is unavailable. Download a fresh copy of ClashOfClanker.exe.`n`n"
            . "When running from source (ADBcoc_bot.ahk), pull updates via Git or run ClashOfClankerSetup.exe manually.",
            "Clash of Clanker Updater",
            "Iconi")
        return
    }

    local prompt := forceUpdate
        ? "Download, SHA-256 verify, and reinstall the latest Clash of Clanker release?`n`nClash of Clanker will close briefly, update files while keeping config.ini, and relaunch automatically."
        : "Download, SHA-256 verify, and install the latest Clash of Clanker update?`n`nClash of Clanker will close briefly, update files while keeping config.ini, and relaunch automatically."
    if (MsgBox(prompt, "Update Clash of Clanker", "YesNo Icon?") != "Yes")
        return

    if (IsRunning || IsBBRunning || IsStarting)
        PauseBot()
    try StopHabumiWatchdog()
    try InactivityRecovery.Disarm()

    UpdateBusy := true
    if IsObject(UpdatePrimaryBtn)
        UpdatePrimaryBtn.Enabled := false
    if IsObject(UpdateForceBtn)
        UpdateForceBtn.Enabled := false
    if IsObject(UpdateStatusText)
        UpdateStatusText.Value := "Starting updater (closing bot to update)..."
    UpdaterSetLog("Updater launched: closing Clash of Clanker so update can replace files.")
    LogMessage("Updater launched: " setupExe)

    try {
        local cmd := UpdaterBuildUpdateArgs(setupExe, ProcessExist(), A_ScriptDir, forceUpdate)
        local tempDir := EnvGet("TEMP")
        if (tempDir == "")
            tempDir := A_Temp
        local pid := 0
        Run(cmd, tempDir, , &pid)
        UpdateInstallPid := pid
        SetTimer(() => ExitApp(), -250)
    } catch as launchErr {
        UpdateBusy := false
        UpdateInstallPid := 0
        if IsObject(UpdatePrimaryBtn)
            UpdatePrimaryBtn.Enabled := true
        if IsObject(UpdateForceBtn)
            UpdateForceBtn.Enabled := true
        if IsObject(UpdateStatusText)
            UpdateStatusText.Value := "Failed launching updater: " launchErr.Message
        UpdaterSetLog("Updater launch error: " launchErr.Message)
    }
}

UpdaterPollInstall() {
    global UpdateBusy, UpdateInstallPid, UpdateStatusText, UpdatePrimaryBtn, UpdateForceBtn
    if (UpdateInstallPid != 0 && ProcessExist(UpdateInstallPid) != 0)
        return

    ; Only reached if the updater was cancelled or failed before stopping ClashOfClanker.exe.
    SetTimer(UpdaterPollInstall, 0)
    UpdateInstallPid := 0
    UpdateBusy := false
    if IsObject(UpdatePrimaryBtn)
        UpdatePrimaryBtn.Enabled := true
    if IsObject(UpdateForceBtn)
        UpdateForceBtn.Enabled := true
    if IsObject(UpdateStatusText)
        UpdateStatusText.Value := "Update was cancelled or did not complete."
    UpdaterSetLog("Updater exited without replacing ClashOfClanker.exe.")
}
