#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent(true)
; Disposable staged click visualizer copied from the active production ADB bot.
; This file deliberately executes the same live ADB/OCR helpers while keeping all
; visualizer-specific control and drawing code isolated from the production bot.
#include "src/bundled_runtime.ahk"
#include "src/OCR.ahk"
#include "src/reload_ocr_logic.ahk"
#include "src/loot_reader.ahk"
#include "src/resource_threshold_logic.ahk"
#include "src/builder_info_ocr_logic.ahk"
#include "src/builder_base_loop_logic.ahk"
#include "src/builder_stars.ahk"
; Every gameplay input must enter through the client-coordinate interaction
; contract in this support file. Callers must never pretranslate coordinates.
; Main Village spells shift inward 75 ADB pixels vertically and 2.5 times as far horizontally.
#include "src/ADBcocbotrefactor_support.ahk"
#include "src/google_play_window.ahk"
#include "src/clash_app_recovery.ahk"
#include "src/habumi_watchdog.ahk"
#include "src/bot_runtime.ahk"
#include "src/session_reload.ahk"
#include "src/emulator_session.ahk"
#include "src/calibration_profiles.ahk"
#include "src/clash_startup.ahk"
#include "src/main_battle.ahk"
#include "src/star_bonus_claim.ahk"
#include "src/upgrade_settings.ahk"
#include "src/settings_autosave.ahk"
#include "src/upgrade_rows.ahk"
#include "src/wall_upgrades.ahk"
#include "src/wall_step_guide.ahk"
#include "src/visualizer_manual_actions.ahk"
#include "src/visualizer_read_regions.ahk"
; Set coordinate modes relative to the active window's client area and match substring titles
CoordMode "Mouse", "Client"
SetTitleMatchMode 2
; ==============================================================================
; CONFIGURATION VARIABLES (GLOBAL DEFAULTS)
; ==============================================================================
global TargetWindowTitle := "Clash of Clans"
global ButtonDelta := 5
global DeployDelta := 15
global TransitionDelay := 500
global BattleLoadDelay := 1500
global BBClickCount := 1
; --- ADB target and pinch helper ---
global GPGDE_PROVIDER := "Google Play Games Developer Emulator"
global BLUESTACKS_PROVIDER := "BlueStacks"
global HABUMI_PROVIDER := "Habumi"
global GPGDE_SERIAL := "localhost:6520"
global HABUMI_SERIAL := "127.0.0.1:15555"
global ADBProvider := HABUMI_PROVIDER
global BlueStacksSerial := "127.0.0.1:5555"
global HabumiSerial := "127.0.0.1:15555"
global ADBConnectionSerial := ""
global ADBHelperSerial := ""
global ADBDisplaySerial := ""
global ADBDisplayWidth := 0
global ADBDisplayHeight := 0
global ADB_TARGET_PACKAGE := "com.supercell.clashofclans"
global ADB_PINCH_TARGET_PACKAGE := "com.cocbot.pinchtest.target"
global ADB_PINCH_INSTRUMENTATION_PACKAGE := "com.cocbot.pinchtest.instrumentation"
global ADB_PINCH_COMPONENT := ADB_PINCH_INSTRUMENTATION_PACKAGE "/com.cocbot.pinchtest.PinchInstrumentation"
global ADB_PINCH_TARGET_APK := BotRuntimeDir() "\pinch_test\dist\pinch-target.apk"
global ADB_PINCH_INSTRUMENTATION_APK := BotRuntimeDir() "\pinch_test\dist\pinch-instrumentation.apk"
; --- Farming Thresholds & Toggles ---
global MinGold := 500000
global MinElixir := 500000
global EnableLootSearch := true
global EnableWallUpgrade := true
; --- Troop Deployment Counts ---
global Troop1Count := 14
global Troop2Count := 14
global Troop3Count := 14
; --- Button & Target Coordinates ---
global AttackBtnX := 100
global AttackBtnY := 970
global FindMatchBtnX := 250
global FindMatchBtnY := 750
global AttackStartBtnX := 1630
global AttackStartBtnY := 920
global ReturnHomeClickX := 960
global ReturnHomeClickY := 920
global ReturnHomeColor := 0x5FA41A
global ReturnHomeTolerance := 35
global StarBonusClaimX := 0
global StarBonusClaimY := 0
global StarBonusClaimDisplayW := 0
global StarBonusClaimDisplayH := 0
global ClearTapX := 657
global ClearTapY := 108
; --- Builder Base Coordinates & Stars ---
global BBAttackBtnX := 100
global BBAttackBtnY := 970
global BBFindMatchBtnX := 250
global BBFindMatchBtnY := 750
global BBStar1X := 960
global BBStar1Y := 540
global BBStar2X := 960
global BBStar2Y := 540
global BBStar3X := 960
global BBStar3Y := 540
global WarLogoX := 1245
global WarLogoY := 125
global MVLogoX := 1245
global MVLogoY := 125
global WarLogoColor := 0x2E242F
; --- OCR Target Areas ---
global BuilderFaceX := 960
global BuilderFaceY := 30
global LabFaceX := 960
global LabFaceY := 30
global DrawerCloseBtnX := 1240
global DrawerCloseBtnY := 38
global DrawerTabBuilderX := 905
global DrawerTabLabX := 1010
global DrawerTabPetX := 1220
global DrawerTabY := 750
global UpgradeConfirmX := 960
global UpgradeConfirmY := 540
global GoldAreaX := 50
global GoldAreaY := 50
global GoldAreaW := 150
global GoldAreaH := 30
global ElixirAreaX := 50
global ElixirAreaY := 90
global ElixirAreaW := 150
global ElixirAreaH := 30
global GoldIconX := 45
global GoldIconY := 145
global ElixirIconX := 45
global ElixirIconY := 195
global LootCropOffsetX := 10
global LootCropOffsetY := -27
global LootCropW := 161
global LootCropH := 59
global NextMatchBtnX := 1630
global NextMatchBtnY := 850
; --- Storage Bar Check Coordinates ---
global DarkElixirBarThreshX := 1750
global DarkElixirBarThreshY := 100
global GoldBarThreshX := 1750
global GoldBarThreshY := 100
global ElixirBarThreshX := 1750
global ElixirBarThreshY := 160
; --- Wall Upgrade Coordinates ---
global UpgradeMoreBtnX := 960
global UpgradeMoreBtnY := 850
global AddWall1X := 960
global AddWall1Y := 800
global RemoveWallX := 960
global RemoveWallY := 800
global GoldUpgradeX := 960
global GoldUpgradeY := 800
global ElixirUpgradeX := 960
global ElixirUpgradeY := 800
; --- Pet House State Globals ---
global PetHouseChecked := false
global NeedPetUpgrade := false
global PetIsUpgrading := false
; --- Clouds Checking Coordinates ---
global CloudPt1X := 500
global CloudPt1Y := 300
global CloudPt2X := 1420
global CloudPt2Y := 300
global CloudPt3X := 500
global CloudPt3Y := 780
global CloudPt4X := 1420
global CloudPt4Y := 780
global CloudGreyTolerance := 15
; --- Resource Collection Coordinates ---
global CollectorCoords := []
global ADBMainCalibrationVersion := 0
global ADBBBCalibrationVersion := 0
global ADB_COORDINATE_VERSION := 2
global ADBViewportLeft := 0
global ADBViewportTop := 0
global ADBViewportRight := -1
global ADBViewportBottom := -1
global ADBViewportClientWidth := 0
global ADBViewportClientHeight := 0
global ADBViewportProvider := ""
global ADBViewportSerial := ""
global ADBViewportVersion := 0
global ADB_VIEWPORT_VERSION := 1
global ReconnectCropLeftRatio := 0.10, ReconnectCropRightRatio := 0.90
global ReconnectCropTopRatio := 0.35, ReconnectCropBottomRatio := 0.65
global PendingViewportLeft := 0
global PendingViewportTop := 0
global BuilderMenuBottomX := 960, BuilderMenuBottomY := 800
; --- Attack Sides Calibration Globals ---
global Side1StartX := 1750, Side1StartY := 520, Side1EndX := 1400, Side1EndY := 800
global Side2StartX := 150, Side2StartY := 510, Side2EndX := 600, Side2EndY := 850
global Side3StartX := 150, Side3StartY := 510, Side3EndX := 507, Side3EndY := 230
global Side4StartX := 1131, Side4StartY := 40, Side4EndX := 1506, Side4EndY := 312
; --- Attack Sides Configuration (Randomized Sides) ---
global Sides := [
    {startX: Side1StartX, startY: Side1StartY, endX: Side1EndX, endY: Side1EndY},
    {startX: Side2StartX, startY: Side2StartY, endX: Side2EndX, endY: Side2EndY},
    {startX: Side3StartX, startY: Side3StartY, endX: Side3EndX, endY: Side3EndY},
    {startX: Side4StartX, startY: Side4StartY, endX: Side4EndX, endY: Side4EndY}
]
; --- Builder Base Attack Sides Calibration Globals ---
global BBSide1StartX := 1750, BBSide1StartY := 520, BBSide1EndX := 1400, BBSide1EndY := 800
global BBSide2StartX := 150, BBSide2StartY := 510, BBSide2EndX := 600, BBSide2EndY := 850
global BBSide3StartX := 150, BBSide3StartY := 510, BBSide3EndX := 507, BBSide3EndY := 230
global BBSide4StartX := 1131, BBSide4StartY := 40, BBSide4EndX := 1506, BBSide4EndY := 312
global BBSides := [
    {startX: BBSide1StartX, startY: BBSide1StartY, endX: BBSide1EndX, endY: BBSide1EndY},
    {startX: BBSide2StartX, startY: BBSide2StartY, endX: BBSide2EndX, endY: BBSide2EndY},
    {startX: BBSide3StartX, startY: BBSide3StartY, endX: BBSide3EndX, endY: BBSide3EndY},
    {startX: BBSide4StartX, startY: BBSide4StartY, endX: BBSide4EndX, endY: BBSide4EndY}
]
; ==============================================================================
; STATE CONTROL
; ==============================================================================
global IsRunning := false
global IsBBRunning := false
global IsStarting := false
global IsCalibrating := false
global IsBBCalibrating := false
global IsWaitingForReset := false
global CalibStep := 0
global BBCalibStep := 0
global TimerStartTick := 0
global TimerDurationMs := 0
global SessionCompletedAttacks := 0


; ==============================================================================
; GUI ELEMENT REFERENCES
; ==============================================================================
global MyGui := ""
global EditWindow := ""
global EditBattleLoad := ""
global EditButtonDelta := ""
global EditDeployDelta := ""
global EditMinGold := ""
global EditMinElixir := ""
global CheckLootSearch := ""
global CheckWallUpgrade := ""
global TextCollectorCount := ""
global EditTroop1Count := ""
global EditTroop2Count := ""
global EditTroop3Count := ""
global LogEdit := ""
global StatusText := ""
global StartBtn := ""
global PauseBtn := ""
global CalibrationText := ""
global DDHours := ""
global DDMinutes := ""
global EditADBProvider := ""
global EditBlueStacksSerial := ""
global ADBStatusText := ""
global ADBFramePath := ""
global LastADBFrameTick := 0

; ==============================================================================
; STANDALONE CLICK VISUALIZER STATE
; ==============================================================================
global VisualizerActionButtons := [], VisualizerReviewButtons := []
global VisualizerSideChoice := "", VisualizerCollectorChoice := "", VisualizerResultText := "", VisualizerNote := ""
global VisualizerLastAction := "", VisualizerLastLabel := "", VisualizerLastMode := ""
global VisualizerInputCount := 0, VisualizerInputFailed := false, VisualizerCancelled := false
global VisualizerActionExecuting := false, VisualizerCache := Map()
global VisualizerReadRegionKeys := Map()
global VisualizerCalibrationWasActive := false
global VisualizerStage := "home"
global VisualizerStageRunning := false
global VisualizerAutoLoopActive := false
global VisualizerOverlay := ""
global VisualizerOverlayHwnd := 0
global VisualizerOverlayMarks := []
global VisualizerOverlayX := 0
global VisualizerOverlayY := 0
global VisualizerOverlayW := 0
global VisualizerOverlayH := 0
global VisualizerOverlayBitmap := 0
global VisualizerOverlayOldBitmap := 0
global VisualizerOverlayDC := 0
global VisualizerOverlayGraphics := 0
global VisualizerOverlayBits := 0
global VisualizerPlayBtn := ""
global VisualizerStageText := ""
global VisualizerMarkCountText := ""

if VisualizerHasArg("--self-test") {
    RunClickVisualizerSelfTest()
    ExitApp
}

; Load the same configuration as the main bot, but create only the disposable
; staged controller and overlay owned by this copy.
AcquireADBControllerLock()
SetWorkingDir(A_ScriptDir)
LoadConfig()
CreateClickVisualizerGUI()
ConfigureSessionRecovery()
InitializeClickOverlay()
OnExit(ShutdownClickVisualizer)
SetTimer(SyncClickOverlayPosition, 250)
LogMessage("Manual visualizer ready. Choose a test; automatic farming is off.")

ResolveADBSerial(provider, customSerial) {
    global GPGDE_PROVIDER, BLUESTACKS_PROVIDER, HABUMI_PROVIDER, GPGDE_SERIAL, HABUMI_SERIAL
    if (provider == GPGDE_PROVIDER)
        return GPGDE_SERIAL
    if (provider == HABUMI_PROVIDER || provider == "Habuki")
        return (customSerial != "") ? ValidateBlueStacksSerial(customSerial) : HABUMI_SERIAL
    if (provider == BLUESTACKS_PROVIDER)
        return ValidateBlueStacksSerial(customSerial)
    throw Error("Choose Habumi, Google Play Games Developer Emulator, or BlueStacks.")
}

ValidateBlueStacksSerial(serial) {
    serial := Trim(serial)
    if !RegExMatch(serial, "^(localhost|\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}):(\d{1,5})$", &match)
        throw Error("Emulator serial must use localhost:PORT or IP:PORT.")
    port := Integer(match[2])
    if (port < 1 || port > 65535)
        throw Error("Emulator port must be between 1 and 65535.")
    return serial
}

FindTargetWindow(preferredTitle := "") {
    global TargetWindowTitle, ADBProvider, HABUMI_PROVIDER, GPGDE_PROVIDER
    if ADBProvider == GPGDE_PROVIDER
        return GooglePlayWindow.Find()
    target := preferredTitle != "" ? preferredTitle : TargetWindowTitle
    if (target != "" && (hwnd := WinExist(target)))
        return hwnd
    if (ADBProvider == HABUMI_PROVIDER || ADBProvider == "Habuki") {
        for candidate in ["Android", "Habumi", "ahk_exe Habumi.exe", "ahk_exe qemu-nostro.exe", "ahk_class winq-finestra", "ahk_class AndroidRuntimeGuscio"] {
            if (hwnd := WinExist(candidate))
                return hwnd
        }
    }
    for candidate in ["Clash of Clans", "BlueStacks App Player", "ahk_exe HD-Player.exe", "ahk_exe crosvm.exe"] {
        if (hwnd := WinExist(candidate))
            return hwnd
    }
    return 0
}

IsSelectedEmulatorOpen() => EmulatorSession.IsOpen()

_IsStartingFlag(*) {
    global IsStarting
    return IsStarting
}

_ClearStartingFlag(*) {
    global IsStarting
    IsStarting := false
}

_IsAnyCalibrating(*) {
    global IsCalibrating, IsBBCalibrating
    return IsCalibrating || IsBBCalibrating
}

_SetSupervisedStatus(nextStatusText) {
    global StatusText
    StatusText.Value := nextStatusText
}

_SetSupervisedButtons(startEnabled, pauseEnabled) {
    global StartBtn, PauseBtn
    StartBtn.Enabled := startEnabled
    PauseBtn.Enabled := pauseEnabled
}

StopSupervisedSessionUI(nextStatusText := "Status: Idle") {
    global IsRunning, IsBBRunning, IsStarting, StatusText, StartBtn, PauseBtn
    StopHabumiWatchdog()
    IsRunning := false
    IsBBRunning := false
    IsStarting := false
    StatusText.Value := nextStatusText
    StartBtn.Enabled := true
    PauseBtn.Enabled := false
}

ConfigureSessionRecovery() {
    InactivityRecovery.Configure({
        isEmulatorOpen: IsSelectedEmulatorOpen,
        isTimerUp: IsTimerUp,
        isStarting: _IsStartingFlag,
        clearStarting: _ClearStartingFlag,
        isCalibrating: _IsAnyCalibrating,
        setStatus: _SetSupervisedStatus,
        setButtons: _SetSupervisedButtons,
        forceRestartClash: ForceRestartClashApp,
        onStop: StopSupervisedSessionUI
    })
}

QuoteADBArgument(value) {
    return '"' value '"'
}

IsADBViewportValid(left, top, right, bottom, clientWidth, clientHeight) {
    return clientWidth > 0
        && clientHeight > 0
        && left >= 0
        && top >= 0
        && right > left
        && bottom > top
        && right <= clientWidth
        && bottom <= clientHeight
}

DoesADBViewportMatchRuntime(calibratedClientWidth, calibratedClientHeight, calibratedProvider, calibratedSerial,
    currentClientWidth, currentClientHeight, currentProvider, currentSerial) {
    ; Validate that we are targeting the same emulator provider and ADB serial
    if (calibratedProvider != currentProvider || calibratedSerial != currentSerial)
        return false
    ; ADB translates coordinates directly to the 1280x800 display based on the calibrated viewport
    ; bounds, so desktop window size differences (e.g. maximized vs restored) do not affect ADB mapping.
    return true
}

ParseBuilderFraction(text, &free, &total) {
    normalized := StrReplace(text, " ", "")
    for replacement in [["I", "1"], ["i", "1"], ["l", "1"], ["|", "1"], ["!", "1"], ["O", "0"], ["o", "0"]]
        normalized := StrReplace(normalized, replacement[1], replacement[2])
    if !RegExMatch(normalized, "([0-7])[/\\]([1-7])", &match)
        return false
    free := Integer(match[1])
    total := Integer(match[2])
    return free <= total
}

ClientToADBPoint(x, y) {
    global IsCalibrating
    viewportState := ValidateADBViewportRuntime()
    if (!viewportState.Ok && !IsCalibrating)
        throw Error(viewportState.Message)
    return TranslateClientPointToADB(x, y)
}

GetADBClientViewportRect() {
    global ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom, IsCalibrating
    viewportState := ValidateADBViewportRuntime()
    if (!viewportState.Ok && !IsCalibrating)
        throw Error(viewportState.Message)
    return {
        x: ADBViewportLeft,
        y: ADBViewportTop,
        width: ADBViewportRight - ADBViewportLeft,
        height: ADBViewportBottom - ADBViewportTop
    }
}

ClientRectToADBRect(x, y, width, height) {
    viewportState := ValidateADBViewportRuntime()
    if !viewportState.Ok
        throw Error(viewportState.Message)
    return TranslateClientRectToADB(x, y, width, height)
}

ADBFramePointToClient(adbRect, localX, localY) {
    viewportState := ValidateADBViewportRuntime()
    if !viewportState.Ok
        throw Error(viewportState.Message)
    return TranslateADBPointToClient(
        adbRect.x + localX,
        adbRect.y + localY
    )
}

ClientViewportPointFromFraction(xRatio, yRatio) {
    viewport := GetADBClientViewportRect()
    return {
        x: Round(viewport.x + (viewport.width - 1) * Max(0, Min(1, xRatio))),
        y: Round(viewport.y + (viewport.height - 1) * Max(0, Min(1, yRatio)))
    }
}

ValidateADBViewportRuntime() {
    global TargetWindowTitle, ADBProvider
    global ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom
    global ADBViewportClientWidth, ADBViewportClientHeight, ADBViewportProvider, ADBViewportSerial
    global ADBViewportVersion, ADB_VIEWPORT_VERSION, IsCalibrating, IsBBCalibrating
    if (IsCalibrating || IsBBCalibrating) {
        try {
            display := GetADBDisplaySize()
            ConfigureADBClientMapping(
                ADBViewportLeft,
                ADBViewportTop,
                ADBViewportRight,
                ADBViewportBottom,
                display.width,
                display.height,
                ADBViewportClientWidth,
                ADBViewportClientHeight,
                ADBProvider,
                GetSelectedADBSerial()
            )
        }
        return {Ok: true, Message: "Android viewport is valid (calibrating)."}
    }
    if (ADBViewportVersion != ADB_VIEWPORT_VERSION)
        return {Ok: false, Message: "Android viewport calibration is missing or stale. Run Main Calibration."}
    if !IsADBViewportValid(ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom,
        ADBViewportClientWidth, ADBViewportClientHeight)
        return {Ok: false, Message: "Android viewport bounds are invalid. Run Main Calibration."}
    ; A window on another Windows virtual desktop can be cloaked from WinExist.
    ; Runtime input and capture use ADB, so retain the calibrated client size then.
    hwnd := FindTargetWindow()
    isMinimized := !hwnd || WinGetMinMax(hwnd) == -1
    currentClientWidth := 0
    currentClientHeight := 0
    if hwnd && !isMinimized
        WinGetClientPos ,, &currentClientWidth, &currentClientHeight, hwnd
    validationSize := ResolveADBValidationClientSize(
        isMinimized,
        currentClientWidth,
        currentClientHeight,
        ADBViewportClientWidth,
        ADBViewportClientHeight
    )
    clientWidth := validationSize.width
    clientHeight := validationSize.height
    currentSerial := GetSelectedADBSerial()
    if !DoesADBViewportMatchRuntime(
        ADBViewportClientWidth,
        ADBViewportClientHeight,
        ADBViewportProvider,
        ADBViewportSerial,
        clientWidth,
        clientHeight,
        ADBProvider,
        currentSerial
    ) {
        InvalidateADBClientMapping()
        return {Ok: false, Message: "The ADB provider or serial differs from calibration. Switch back or run Main Calibration."}
    }
    try {
        display := GetADBDisplaySize()
    } catch as err {
        InvalidateADBClientMapping()
        return {Ok: false, Message: err.Message}
    }
    if !ValidateADBClientMappingIdentity(
        clientWidth,
        clientHeight,
        ADBProvider,
        currentSerial,
        display.width,
        display.height
    ) {
        ConfigureADBClientMapping(
            ADBViewportLeft,
            ADBViewportTop,
            ADBViewportRight,
            ADBViewportBottom,
            display.width,
            display.height,
            clientWidth,
            clientHeight,
            ADBProvider,
            currentSerial
        )
    }
    return {Ok: true, Message: "Android viewport is valid."}
}

InvalidateADBViewport() {
    global ADBViewportVersion, ADBMainCalibrationVersion, ADBBBCalibrationVersion
    InvalidateADBClientMapping()
    ADBViewportVersion := 0
    ADBMainCalibrationVersion := 0
    ADBBBCalibrationVersion := 0
}

BuildBuilderMenuSwipe(builderFaceX, menuBottomY, builderFaceY) {
    return {
        startX: Round(builderFaceX),
        startY: Round(menuBottomY),
        endX: Round(builderFaceX),
        endY: Round(menuBottomY + ((builderFaceY - menuBottomY) * 0.75))
    }
}

ResolveADBPath() {
    global ADBProvider, HABUMI_PROVIDER
    customADB := IniRead("config.ini", "ADB", "AdbPath", "")
    if (customADB != "" && FileExist(customADB))
        return customADB

    bundledADB := BotRuntimeDir() "\bin\adb.exe"
    if (ADBProvider == HABUMI_PROVIDER || ADBProvider == "Habuki") {
        habumiBin := ResolveHabumiBinDir()
        if (habumiBin != "") {
            habumiRoot := HabumiRootDirFromBin(habumiBin)
            for adbCandidate in [
                habumiBin "\adb.exe",
                habumiBin "\runtime\bin\adb.exe",
                habumiBin "\runtime-package\runtime\bin\adb.exe",
                habumiRoot "\runtime\bin\adb.exe",
                habumiRoot "\runtime-package\runtime\bin\adb.exe"
            ] {
                if FileExist(adbCandidate)
                    return adbCandidate
            }
        }
    }
    if (ADBProvider != HABUMI_PROVIDER && ADBProvider != "Habuki" && FileExist(bundledADB))
        return bundledADB

    for directory in StrSplit(EnvGet("PATH"), ";") {
        directory := Trim(directory, ' "')
        if (directory == "")
            continue
        candidate := RTrim(directory, "\/") "\adb.exe"
        if FileExist(candidate)
            return candidate
    }
    knownPaths := [
        "C:\Users\" A_UserName "\Habumi-Trial-20261030\runtime-package\runtime\bin\adb.exe",
        "C:\Program Files\Google\Play Games Developer Emulator\current\emulator\adb.exe",
        "C:\Program Files\BlueStacks_nxt\HD-Adb.exe",
        "C:\LDPlayer\LDPlayer9\adb.exe",
        "C:\Program Files\Netease\MuMuPlayerARM\shell\adb.exe",
        "C:\Program Files\Netease\MuMuPlayerGlobal-12.0\shell\adb.exe"
    ]
    for candidate in knownPaths {
        if FileExist(candidate)
            return candidate
    }
    Loop Files, "C:\Users\" A_UserName "\Habumi*\runtime\bin\adb.exe", "F" {
        return A_LoopFileFullPath
    }
    Loop Files, "C:\Users\" A_UserName "\Habumi*\runtime-package\runtime\bin\adb.exe", "F" {
        return A_LoopFileFullPath
    }
    if FileExist(bundledADB)
        return bundledADB
    throw Error("adb.exe was not found in PATH or known emulator folders.")
}

RunADB(arguments, captureOutput := false) {
    global VisualizerStageRunning, VisualizerInputFailed, VisualizerCancelled
    isInput := RegExMatch(arguments, "i)\bshell (?:(?:cmd )?input (?:tap|keyevent|swipe)|am (?:instrument|start))\b")
    if isInput && VisualizerStageRunning && VisualizerCancelled
        throw Error("Manual test was stopped before this input.")
    if isInput
        TraceManualVisualizerInput(arguments)
    adbPath := ResolveADBPath()
    try {
        if !captureOutput {
            command := '"' adbPath '" ' arguments
            exitCode := RunADBProcess(command, InStr(arguments, " am instrument ") ? 40 : RegExMatch(arguments, "(?:^|\s)install(?:-multiple)?\b") ? 300 : 24)
            if isInput && exitCode != 0
                VisualizerInputFailed := true
            return {Ok: exitCode == 0, ExitCode: exitCode, Output: ""}
        }
        outputPath := A_ScriptDir "\scratch\adb_out_" A_TickCount "_" Random(10000, 99999) ".txt"
        DirCreate(A_ScriptDir "\scratch")
        command := A_ComSpec ' /D /S /C ""' adbPath '" ' arguments ' > "' outputPath '" 2>&1"'
        exitCode := RunADBProcess(command, InStr(arguments, " am instrument ") ? 40 : RegExMatch(arguments, "(?:^|\s)install(?:-multiple)?\b") ? 300 : 24)
        output := ""
        if FileExist(outputPath) {
            try output := Trim(FileRead(outputPath), " `t`r`n")
            try FileDelete(outputPath)
        }
        if isInput && (exitCode != 0 || InStr(output, "Pinch failed:") || InStr(output, "INSTRUMENTATION_ABORTED"))
            VisualizerInputFailed := true
        return {Ok: exitCode == 0, ExitCode: exitCode, Output: output}
    } catch as err {
        if isInput
            VisualizerInputFailed := true
        throw Error("Could not run ADB: " err.Message)
    }
}

FormatADBResult(result) {
    return result.Output != "" ? result.Output : "ADB exit code " result.ExitCode "."
}

GetSelectedADBSerial() {
    global ADBProvider, BlueStacksSerial, HabumiSerial, HABUMI_PROVIDER
    if (ADBProvider == HABUMI_PROVIDER || ADBProvider == "Habuki")
        return ResolveADBSerial(ADBProvider, HabumiSerial)
    return ResolveADBSerial(ADBProvider, BlueStacksSerial)
}

EnsureADBConnection(force := false) {
    global ADBConnectionSerial, ADBHelperSerial, ADBDisplaySerial
    WaitForHabumiWatchdog(false)
    serial := GetSelectedADBSerial()
    if !force && ADBConnectionSerial == serial
        return {Ok: true, Message: "Connected (cached).", Serial: serial}
    state := RunADB('-s ' QuoteADBArgument(serial) ' get-state', true)
    Loop 2 {
        if state.Ok
            break
        RunADB('connect ' QuoteADBArgument(serial), true)
        state := RunADB('-s ' QuoteADBArgument(serial) ' get-state', true)
    }
    if !state.Ok
        return {Ok: false, Message: "The selected emulator is unavailable. " FormatADBResult(state), Serial: serial}
    if (ADBConnectionSerial != serial) {
        ADBHelperSerial := ""
        ADBDisplaySerial := ""
    }
    ADBConnectionSerial := serial
    return {Ok: true, Message: "Connected.", Serial: serial}
}

GetADBDisplaySize() {
    global ADBDisplaySerial, ADBDisplayWidth, ADBDisplayHeight
    ready := EnsureADBConnection()
    if !ready.Ok
        throw Error(ready.Message)
    if (ADBDisplaySerial == ready.Serial && ADBDisplayWidth > 0 && ADBDisplayHeight > 0)
        return {width: ADBDisplayWidth, height: ADBDisplayHeight}
    result := RunADB('-s ' QuoteADBArgument(ready.Serial) ' shell wm size', true)
    if !result.Ok
        throw Error("Could not read the Android display size. " FormatADBResult(result))
    if RegExMatch(result.Output, "i)Override size:\s*(\d+)x(\d+)", &match)
        ADBDisplayWidth := Integer(match[1]), ADBDisplayHeight := Integer(match[2])
    else if RegExMatch(result.Output, "i)Physical size:\s*(\d+)x(\d+)", &match)
        ADBDisplayWidth := Integer(match[1]), ADBDisplayHeight := Integer(match[2])
    else
        throw Error("ADB returned an unrecognized display size: " result.Output)
    ADBDisplaySerial := ready.Serial
    LogMessage("ADB display mapping: " ADBDisplayWidth "x" ADBDisplayHeight ".")
    return {width: ADBDisplayWidth, height: ADBDisplayHeight}
}

InitGDIPlus() {
    static token := 0
    if (token == 0) {
        pi := Buffer(24, 0)
        NumPut("uint", 1, pi, 0)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", pi, "ptr", 0)
    }
    return token
}

CaptureADBFrame(force := false) {
    global ADBFramePath, LastADBFrameTick
    if (ADBFramePath == "")
        ADBFramePath := A_ScriptDir "\scratch\adb_frame.png"

    DirCreate(A_ScriptDir "\scratch")
    PruneRefactorDiagnosticImages()
    if (!force && FileExist(ADBFramePath) && (A_TickCount - LastADBFrameTick < 150))
        return ADBFramePath

    ready := EnsureADBActionReady()
    if !ready.Ok
        return ADBFramePath

    adbPath := ResolveADBPath()
    outputPath := ADBFramePath
    command := A_ComSpec ' /D /S /C ""' adbPath '" -s ' QuoteADBArgument(ready.Serial) ' exec-out screencap -p > "' outputPath '" 2>&1"'
    RunADBProcess(command, 24)
    LastADBFrameTick := A_TickCount
    return ADBFramePath
}

GetADBPixelColor(clientX, clientY, forceRefresh := false) {
    try {
        adbPoint := ClientToADBPoint(clientX, clientY)
        AddVisualizerADBReadRegion(adbPoint.x, adbPoint.y, 1, 1)
        framePath := CaptureADBFrame(forceRefresh)
        if !FileExist(framePath)
            return 0x000000

        InitGDIPlus()
        pBitmap := 0
        if DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", framePath, "ptr*", &pBitmap) != 0
            return 0x000000

        argb := 0
        DllCall(
            "gdiplus\GdipBitmapGetPixel",
            "ptr",
            pBitmap,
            "int",
            adbPoint.x,
            "int",
            adbPoint.y,
            "uint*",
            &argb
        )
        DllCall("gdiplus\GdipDisposeImage", "ptr", pBitmap)
        return argb & 0x00FFFFFF
    } catch {
        return 0x000000
    }
}

GetADBFramePixelColor(framePath, clientX, clientY) {
    if (framePath == "" || !FileExist(framePath))
        return 0x000000
    adbPoint := ClientToADBPoint(clientX, clientY)
    InitGDIPlus()
    pBitmap := 0
    if DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", framePath, "ptr*", &pBitmap) != 0
        return 0x000000
    argb := 0
    DllCall(
        "gdiplus\GdipBitmapGetPixel",
        "ptr",
        pBitmap,
        "int",
        adbPoint.x,
        "int",
        adbPoint.y,
        "uint*",
        &argb
    )
    DllCall("gdiplus\GdipDisposeImage", "ptr", pBitmap)
    return argb & 0x00FFFFFF
}

GetADBFrameThresholdNeighborhood(
    framePath,
    clientX,
    clientY,
    clientRadiusX := 24,
    clientRadiusY := 0,
    clientStep := 1
) {
    if (framePath == "" || !FileExist(framePath))
        throw Error("Fresh ADB threshold frame is missing.")

    AddVisualizerClientReadRegion(clientX - clientRadiusX, clientY - clientRadiusY, clientRadiusX * 2 + 1, clientRadiusY * 2 + 1)
    center := ClientToADBPoint(clientX, clientY)
    InitGDIPlus()
    pBitmap := 0
    if DllCall(
        "gdiplus\GdipCreateBitmapFromFile",
        "wstr",
        framePath,
        "ptr*",
        &pBitmap
    ) != 0
        throw Error("Fresh ADB threshold frame could not be opened.")

    colors := []
    try {
        clientOffsetY := -clientRadiusY
        while (clientOffsetY <= clientRadiusY) {
            clientOffsetX := -clientRadiusX
            while (clientOffsetX <= clientRadiusX) {
                point := ClientToADBPoint(
                    clientX + clientOffsetX,
                    clientY + clientOffsetY
                )
                argb := 0
                status := DllCall(
                    "gdiplus\GdipBitmapGetPixel",
                    "ptr",
                    pBitmap,
                    "int",
                    point.x,
                    "int",
                    point.y,
                    "uint*",
                    &argb
                )
                if (status != 0)
                    throw Error(
                        "ADB threshold neighborhood sample failed with "
                            "status " status "."
                    )
                colors.Push(argb & 0x00FFFFFF)
                clientOffsetX += clientStep
            }
            clientOffsetY += clientStep
        }
    } finally {
        DllCall("gdiplus\GdipDisposeImage", "ptr", pBitmap)
    }

    analysis := AnalyzeThresholdNeighborhood(colors)
    analysis.adbX := center.x
    analysis.adbY := center.y
    return analysis
}

ReadResourceThresholdsFromADBFrame(framePath) {
    global NoUpgrades
    if NoUpgrades {
        LogMessage("No upgrades enabled: Gold=NO, Elixir=NO, Dark Elixir=NO.")
        return {gold: false, elixir: false, darkElixir: false}
    }
    global GoldBarThreshX, GoldBarThreshY
    global ElixirBarThreshX, ElixirBarThreshY
    global DarkElixirBarThreshX, DarkElixirBarThreshY

    goldSample := GetADBFrameThresholdNeighborhood(
        framePath,
        GoldBarThreshX,
        GoldBarThreshY
    )
    goldColor := goldSample.color
    goldR := (goldColor >> 16) & 0xFF
    goldG := (goldColor >> 8) & 0xFF
    goldB := goldColor & 0xFF
    goldFilled := goldSample.valid
        && goldR > 120
        && goldG > 100
        && goldR > goldB + 20
        && goldG > goldB + 10

    elixirSample := GetADBFrameThresholdNeighborhood(
        framePath,
        ElixirBarThreshX,
        ElixirBarThreshY
    )
    elixirColor := elixirSample.color
    elixirR := (elixirColor >> 16) & 0xFF
    elixirG := (elixirColor >> 8) & 0xFF
    elixirB := elixirColor & 0xFF
    elixirFilled := elixirSample.valid
        && elixirR >= 180
        && elixirG >= 80
        && elixirG <= 220
        && elixirB >= 100
        && elixirB <= 230
        && elixirR > elixirG
        && elixirR >= elixirB * 0.75
        && (elixirR + elixirG + elixirB) / 3 > 140
    elixirFilled := elixirFilled
        || (elixirR > 120 && elixirB > 100 && elixirR > elixirG + 20)

    darkSample := GetADBFrameThresholdNeighborhood(
        framePath,
        DarkElixirBarThreshX,
        DarkElixirBarThreshY
    )
    darkColor := darkSample.color
    darkR := (darkColor >> 16) & 0xFF
    darkG := (darkColor >> 8) & 0xFF
    darkB := darkColor & 0xFF
    darkFilled := darkSample.valid && IsDarkElixirThresholdColor(darkColor)

    LogMessage(
        Format(
            "Resource threshold Gold: median RGB=({}, {}, {}), "
                "ignored-light={}/{}, evaluated={}, result={}.",
            goldR,
            goldG,
            goldB,
            goldSample.ignored,
            goldSample.total,
            goldSample.evaluated,
            goldFilled ? "YES" : "NO"
        )
    )
    LogMessage(
        Format(
            "Resource threshold Elixir: median RGB=({}, {}, {}), "
                "ignored-light={}/{}, evaluated={}, result={}.",
            elixirR,
            elixirG,
            elixirB,
            elixirSample.ignored,
            elixirSample.total,
            elixirSample.evaluated,
            elixirFilled ? "YES" : "NO"
        )
    )
    LogMessage(
        Format(
            "Resource threshold Dark Elixir: median RGB=({}, {}, {}), "
                "ignored-light={}/{}, evaluated={}, result={}.",
            darkR,
            darkG,
            darkB,
            darkSample.ignored,
            darkSample.total,
            darkSample.evaluated,
            darkFilled ? "YES" : "NO"
        )
    )

    return {
        gold: goldFilled,
        elixir: elixirFilled,
        darkElixir: darkFilled
    }
}

IsGoblinFaceInADBFrame(framePath, centerX, centerY) {
    if (centerX <= 0 || centerY <= 0)
        return false
    offsets := [
        [0, 0], [-7, 0], [7, 0], [0, -7], [0, 7],
        [-5, -5], [5, -5], [-5, 5], [5, 5], [0, -4]
    ]
    AddVisualizerClientReadRegion(centerX - 7, centerY - 7, 15, 15)
    greenCount := 0
    for pt in offsets {
        color := GetADBFramePixelColor(
            framePath,
            centerX + pt[1],
            centerY + pt[2]
        )
        r := (color >> 16) & 0xFF
        g := (color >> 8) & 0xFF
        b := color & 0xFF
        if (g > r && g > b + 15 && g >= 80)
            greenCount += 1
    }
    return greenCount >= 4
}

DetectVillageFromADBFrame(framePath) {
    if !FileExist(framePath)
        return "battle"
    return BattleScreen(framePath).Village()
}

AreCloudsPresentInADBFrame(framePath) {
    global CloudPt1X, CloudPt1Y, CloudPt2X, CloudPt2Y
    global CloudPt3X, CloudPt3Y, CloudPt4X, CloudPt4Y, CloudGreyTolerance
    greyCount := 0
    for point in [
        {x: CloudPt1X, y: CloudPt1Y},
        {x: CloudPt2X, y: CloudPt2Y},
        {x: CloudPt3X, y: CloudPt3Y},
        {x: CloudPt4X, y: CloudPt4Y}
    ] {
        AddVisualizerClientReadRegion(point.x - 1, point.y - 1, 3, 3)
        color := GetADBFramePixelColor(framePath, point.x, point.y)
        r := (color >> 16) & 0xFF
        g := (color >> 8) & 0xFF
        b := color & 0xFF
        if (r >= 120
            && Abs(r - g) <= CloudGreyTolerance
            && Abs(g - b) <= CloudGreyTolerance
            && Abs(r - b) <= CloudGreyTolerance)
            greyCount += 1
    }
    return greyCount >= 3
}

IsBrown(clientX, clientY) {
    try {
        color := GetADBPixelColor(clientX, clientY)
        actualHex := Integer(color)
        r := (actualHex >> 16) & 0xFF
        g := (actualHex >> 8) & 0xFF
        b := actualHex & 0xFF
        return (r > g) && (g > b) && (r - b >= 30) && (g - b >= 10) && (r >= 70 && r <= 250)
    } catch {
        return false
    }
}

IsGrey(clientX, clientY, tolerance := 15) {
    try {
        color := GetADBPixelColor(clientX, clientY)
        actualHex := Integer(color)
        r := (actualHex >> 16) & 0xFF
        g := (actualHex >> 8) & 0xFF
        b := actualHex & 0xFF
        return (r >= 120) && (Abs(r - g) <= tolerance) && (Abs(g - b) <= tolerance) && (Abs(r - b) <= tolerance)
    } catch {
        return false
    }
}

ColorMatches(clientX, clientY, targetColorRGB, tolerance := 20) {
    try {
        color := GetADBPixelColor(clientX, clientY)
        actualHex := Integer(color)
        tr := (targetColorRGB >> 16) & 0xFF
        tg := (targetColorRGB >> 8) & 0xFF
        tb := targetColorRGB & 0xFF
        ar := (actualHex >> 16) & 0xFF
        ag := (actualHex >> 8) & 0xFF
        ab := actualHex & 0xFF
        diffR := Abs(tr - ar)
        diffG := Abs(tg - ag)
        diffB := Abs(tb - ab)
        return (diffR <= tolerance) && (diffG <= tolerance) && (diffB <= tolerance)
    } catch {
        return false
    }
}

EnsureADBActionReady() {
    result := EnsureADBConnection()
    if !result.Ok
        LogMessage("ADB: " result.Message)
    return result
}

IsClashForeground(serial) {
    global ADB_TARGET_PACKAGE
    result := RunADB('-s ' QuoteADBArgument(serial) ' shell dumpsys activity activities', true)
    return result.Ok && RegExMatch(result.Output,
        "im)^\s*(topResumedActivity|mResumedActivity|ResumedActivity).*\b" ADB_TARGET_PACKAGE "/") > 0
}

RunADBInteractionCommand(arguments) {
    global ADBConnectionSerial, ADBHelperSerial, ADBDisplaySerial
    ; Avoid starting the Android input CLI VM for every tap on devices
    ; that expose the same commands through the input system service.
    static fastSerial := "", useCmd := false
    if InStr(arguments, " shell input ") {
        serial := GetSelectedADBSerial()
        if fastSerial != serial {
            probe := RunADB('-s ' QuoteADBArgument(serial) ' shell cmd input help', true)
            useCmd := InStr(probe.Output, "tap") && InStr(probe.Output, "keyevent")
            fastSerial := serial
        }
        if useCmd
            arguments := StrReplace(arguments, " shell input ", " shell cmd input ")
    }
    captureOutput := InStr(arguments, " am instrument ") > 0
    result := RunADB(arguments, captureOutput)
    if !result.Ok {
        ADBConnectionSerial := ""
        ADBHelperSerial := ""
        ADBDisplaySerial := ""
        throw Error(FormatADBResult(result))
    }
    if captureOutput && (InStr(result.Output, "Pinch failed:") || !InStr(result.Output, "Pinch injected successfully."))
        throw Error(FormatADBResult(result))
    return result
}

SleepADBInteractionJitter(milliseconds) {
    if (milliseconds > 0)
        Sleep(milliseconds)
}

RandomADBInteractionInt(minimum, maximum) {
    return Random(minimum, maximum)
}

CreateLiveADBClientInteraction() {
    ready := EnsureADBActionReady()
    if !ready.Ok
        throw Error(ready.Message)
    viewportState := ValidateADBViewportRuntime()
    if !viewportState.Ok
        throw Error(viewportState.Message)
    return CreateADBClientInteraction(
        ready.Serial,
        RunADBInteractionCommand,
        SleepADBInteractionJitter,
        RandomADBInteractionInt
    )
}

WaitForADBActionPreDelay(intendedDelayMs) {
    timing := GetADBActionTiming(intendedDelayMs)
    if (timing.PreDelay > 0)
        Sleep(timing.PreDelay)
    return timing.PreDelay
}

RunADBTapAt(clientX, clientY, intendedDelayMs := 0) {
    try {
        interaction := CreateLiveADBClientInteraction()
        WaitForADBActionPreDelay(intendedDelayMs)
        point := interaction.Tap(clientX, clientY, intendedDelayMs)
        AddVisualizerTapJitter(clientX, clientY)
        return point
    } catch as err {
        LogMessage("ADB tap failed: " err.Message)
        return false
    }
}

RunADBDirectTapAt(adbX, adbY, intendedDelayMs := 0) {
    try {
        ready := EnsureADBActionReady()
        if !ready.Ok
            throw Error(ready.Message)

        WaitForADBActionPreDelay(intendedDelayMs)
        point := {x: Round(adbX), y: Round(adbY)}
        RunADBInteractionCommand(
            BuildADBTapArguments(ready.Serial, point.x, point.y)
        )
        AddVisualizerADBRectangle(point.x - 3, point.y - 3, point.x + 3, point.y + 3)
        LogMessage("Direct ADB tap executed at (" point.x ", " point.y ").")
        return point
    } catch as err {
        LogMessage("Direct ADB tap failed: " err.Message)
        return false
    }
}

RunADBClearTapAt(clientX, clientY, intendedDelayMs := 0) {
    try {
        interaction := CreateLiveADBClientInteraction()
        points := interaction.ClearTap(
            clientX,
            clientY,
            intendedDelayMs,
            WaitForADBActionPreDelay
        )
        AddVisualizerTapJitter(clientX, clientY)
        return true
    } catch as err {
        LogMessage("ADB clear tap failed: " err.Message)
        return false
    }
}

RunADBShiftedPlacementAt(clientX, clientY, adbShiftPixels, intendedDelayMs := 0) {
    try {
        interaction := CreateLiveADBClientInteraction()
        WaitForADBActionPreDelay(intendedDelayMs)
        point := interaction.PlaceShiftedTowardCenter(
            clientX,
            clientY,
            adbShiftPixels,
            intendedDelayMs
        )
        shiftedPoint := ResolveVisualizerShiftedADBPoint(
            clientX,
            clientY,
            adbShiftPixels
        )
        AddVisualizerADBRectangle(
            shiftedPoint.x - 7,
            shiftedPoint.y - 7,
            shiftedPoint.x + 8,
            shiftedPoint.y + 8
        )
        return true
    } catch as err {
        LogMessage("ADB shifted placement failed: " err.Message)
        return false
    }
}

RunADBSwipeAt(startClientX, startClientY, endClientX, endClientY, durationMs := 200, intendedDelayMs := 0) {
    try {
        interaction := CreateLiveADBClientInteraction()
        WaitForADBActionPreDelay(intendedDelayMs)
        gesture := interaction.Swipe(
            startClientX,
            startClientY,
            endClientX,
            endClientY,
            durationMs,
            intendedDelayMs
        )
        AddVisualizerADBLine(
            gesture.Start.x,
            gesture.Start.y,
            gesture.End.x,
            gesture.End.y
        )
        return true
    } catch as err {
        LogMessage("ADB swipe failed: " err.Message)
        return false
    }
}

IsADBPackageInstalled(serial, packageName) {
    result := RunADB('-s ' QuoteADBArgument(serial) ' shell pm path ' QuoteADBArgument(packageName), true)
    return result.Ok && InStr(result.Output, "package:")
}

InstallADBHelper(serial, apkPath, packageName) {
    if IsADBPackageInstalled(serial, packageName)
        return
    if !FileExist(apkPath)
        throw Error("Pinch helper APK is missing: " apkPath)
    result := RunADB('-s ' QuoteADBArgument(serial) ' install -r ' QuoteADBArgument(apkPath), true)
    if !result.Ok || !InStr(result.Output, "Success")
        throw Error("Could not install pinch helper. " FormatADBResult(result))
}

EnsureADBPinchHelper(serial) {
    global ADBHelperSerial, ADB_PINCH_TARGET_APK, ADB_PINCH_INSTRUMENTATION_APK
    global ADB_PINCH_TARGET_PACKAGE, ADB_PINCH_INSTRUMENTATION_PACKAGE
    if (ADBHelperSerial == serial)
        return true
    InstallADBHelper(serial, ADB_PINCH_TARGET_APK, ADB_PINCH_TARGET_PACKAGE)
    InstallADBHelper(serial, ADB_PINCH_INSTRUMENTATION_APK, ADB_PINCH_INSTRUMENTATION_PACKAGE)
    ADBHelperSerial := serial
    return true
}

RunADBPinchAt(centerClientX, centerClientY, intendedDelayMs := 0) {
    try {
        ready := EnsureADBActionReady()
        if !ready.Ok
            return false
        EnsureADBPinchHelper(ready.Serial)
        interaction := CreateLiveADBClientInteraction()
        WaitForADBActionPreDelay(intendedDelayMs)
        Loop 2 {
            center := interaction.Pinch(centerClientX, centerClientY, 150, 34, 200, intendedDelayMs)
            AddVisualizerADBLine(center.x - 150, center.y, center.x - 34, center.y)
            AddVisualizerADBLine(center.x + 150, center.y, center.x + 34, center.y)
            if A_Index < 2
                RandomizedDelay(300)
        }
        return true
    } catch as err {
        LogMessage("ADB pinch failed: " err.Message)
        return false
    }
}

; ==============================================================================
; CONFIGURATION LOADING AND SAVING
; ==============================================================================
LoadConfig(calibrationFile := "config.ini") {
    global DrawerCloseBtnX, DrawerCloseBtnY
    global DrawerTabBuilderX, DrawerTabLabX, DrawerTabPetX, DrawerTabY
    global TargetWindowTitle, ButtonDelta, DeployDelta, TransitionDelay, BattleLoadDelay
    global MinGold, MinElixir, EnableLootSearch, EnableWallUpgrade, UpgradeConfirmX, UpgradeConfirmY
    global AttackBtnX, AttackBtnY, FindMatchBtnX, FindMatchBtnY, AttackStartBtnX, AttackStartBtnY
    global ReturnHomeClickX, ReturnHomeClickY, ReturnHomeColor, ReturnHomeTolerance
    global StarBonusClaimX, StarBonusClaimY, StarBonusClaimDisplayW, StarBonusClaimDisplayH
    global BBAttackBtnX, BBAttackBtnY, BBFindMatchBtnX, BBFindMatchBtnY
    global BBStar1X, BBStar1Y, BBStar2X, BBStar2Y, BBStar3X, BBStar3Y
    global WarLogoX, WarLogoY, WarLogoColor
    global BuilderFaceX, BuilderFaceY, BuilderMenuBottomX, BuilderMenuBottomY, LabFaceX, LabFaceY, UpgradeConfirmX, UpgradeConfirmY
    global DarkElixirBarThreshX, DarkElixirBarThreshY, GoldBarThreshX, GoldBarThreshY, ElixirBarThreshX, ElixirBarThreshY
    global GoldAreaX, GoldAreaY, GoldAreaW, GoldAreaH
    global ElixirAreaX, ElixirAreaY, ElixirAreaW, ElixirAreaH
    global GoldIconX, GoldIconY, ElixirIconX, ElixirIconY
    global LootCropOffsetX, LootCropOffsetY, LootCropW, LootCropH
    global NextMatchBtnX, NextMatchBtnY
    global UpgradeMoreBtnX, UpgradeMoreBtnY, AddWall1X, AddWall1Y, RemoveWallX, RemoveWallY, GoldUpgradeX, GoldUpgradeY, ElixirUpgradeX, ElixirUpgradeY
    global CloudPt1X, CloudPt1Y, CloudPt2X, CloudPt2Y, CloudPt3X, CloudPt3Y, CloudPt4X, CloudPt4Y, CloudGreyTolerance
    global CollectorCoords
    global Troop1Count, Troop2Count, Troop3Count
    global Side1StartX, Side1StartY, Side1EndX, Side1EndY
    global Side2StartX, Side2StartY, Side2EndX, Side2EndY
    global Side3StartX, Side3StartY, Side3EndX, Side3EndY
    global Side4StartX, Side4StartY, Side4EndX, Side4EndY
    global Sides
    global BBSide1StartX, BBSide1StartY, BBSide1EndX, BBSide1EndY
    global BBSide2StartX, BBSide2StartY, BBSide2EndX, BBSide2EndY
    global BBSide3StartX, BBSide3StartY, BBSide3EndX, BBSide3EndY
    global BBSide4StartX, BBSide4StartY, BBSide4EndX, BBSide4EndY
    global BBSides
    global ADBProvider, BlueStacksSerial, HabumiSerial, GPGDE_PROVIDER, BLUESTACKS_PROVIDER, HABUMI_PROVIDER
    global ADBMainCalibrationVersion, ADBBBCalibrationVersion
    global ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom
    global ADBViewportClientWidth, ADBViewportClientHeight, ADBViewportProvider, ADBViewportSerial, ADBViewportVersion
    global ClearTapX, ClearTapY
    ADBProvider := IniRead("config.ini", "ADB", "Provider", HABUMI_PROVIDER)
    if (ADBProvider != GPGDE_PROVIDER && ADBProvider != BLUESTACKS_PROVIDER && ADBProvider != HABUMI_PROVIDER && ADBProvider != "Habuki")
        ADBProvider := HABUMI_PROVIDER
    if (ADBProvider == "Habuki")
        ADBProvider := HABUMI_PROVIDER
    defaultTitle := (ADBProvider == HABUMI_PROVIDER) ? "Android" : "Clash of Clans"
    TargetWindowTitle := IniRead("config.ini", "Settings", "TargetWindowTitle", defaultTitle)
    ButtonDelta := SafeInteger(IniRead("config.ini", "Settings", "ButtonDelta", ""), 5)
    DeployDelta := SafeInteger(IniRead("config.ini", "Settings", "DeployDelta", ""), 15)
    TransitionDelay := SafeInteger(IniRead("config.ini", "Settings", "TransitionDelay", ""), 500)
    BattleLoadDelay := SafeInteger(IniRead("config.ini", "Settings", "BattleLoadDelay", ""), 1500)
    BBClickCount := SafeInteger(IniRead("config.ini", "Settings", "BBClickCount", ""), 1)
    MinGold := SafeInteger(IniRead("config.ini", "Farming", "MinGold", ""), 500000)
    MinElixir := SafeInteger(IniRead("config.ini", "Farming", "MinElixir", ""), 500000)
    EnableLootSearch := IniRead("config.ini", "Farming", "EnableLootSearch", "1") == "1"
    EnableWallUpgrade := IniRead("config.ini", "Farming", "EnableWallUpgrade", "1") == "1"
    BlueStacksSerial := IniRead("config.ini", "ADB", "BlueStacksSerial", "127.0.0.1:5555")
    HabumiSerial := IniRead("config.ini", "ADB", "HabumiSerial", "127.0.0.1:15555")
    ADBMainCalibrationVersion := SafeInteger(IniRead(calibrationFile, "ADB", "MainCalibrationVersion", ""), 0)
    ADBBBCalibrationVersion := SafeInteger(IniRead(calibrationFile, "ADB", "BBCalibrationVersion", ""), 0)
    ADBViewportLeft := SafeInteger(IniRead(calibrationFile, "ADBViewport", "Left", ""), 0)
    ADBViewportTop := SafeInteger(IniRead(calibrationFile, "ADBViewport", "Top", ""), 0)
    ADBViewportRight := SafeInteger(IniRead(calibrationFile, "ADBViewport", "Right", ""), -1)
    ADBViewportBottom := SafeInteger(IniRead(calibrationFile, "ADBViewport", "Bottom", ""), -1)
    ADBViewportClientWidth := SafeInteger(IniRead(calibrationFile, "ADBViewport", "ClientWidth", ""), 0)
    ADBViewportClientHeight := SafeInteger(IniRead(calibrationFile, "ADBViewport", "ClientHeight", ""), 0)
    ADBViewportProvider := IniRead(calibrationFile, "ADBViewport", "Provider", "")
    ADBViewportSerial := IniRead(calibrationFile, "ADBViewport", "Serial", "")
    ADBViewportVersion := SafeInteger(IniRead(calibrationFile, "ADBViewport", "Version", ""), 0)
    defaultClearTapX := Round(
        ADBViewportLeft + (ADBViewportRight - ADBViewportLeft - 1) * 0.31
    )
    defaultClearTapY := Round(
        ADBViewportTop + (ADBViewportBottom - ADBViewportTop - 1) * 0.10
    )
    ClearTapX := SafeInteger(
        IniRead("config.ini", "VisualTests", "ClearTapX", ""),
        defaultClearTapX
    )
    ClearTapY := SafeInteger(
        IniRead("config.ini", "VisualTests", "ClearTapY", ""),
        defaultClearTapY
    )
    try BlueStacksSerial := ValidateBlueStacksSerial(BlueStacksSerial)
    catch
        BlueStacksSerial := "127.0.0.1:5555"
    try HabumiSerial := ValidateBlueStacksSerial(HabumiSerial)
    catch
        HabumiSerial := "127.0.0.1:15555"
    Troop1Count := SafeInteger(IniRead("config.ini", "Farming", "Troop1Count", ""), 14)
    Troop2Count := SafeInteger(IniRead("config.ini", "Farming", "Troop2Count", ""), 14)
    Troop3Count := SafeInteger(IniRead("config.ini", "Farming", "Troop3Count", ""), 14)
    AttackBtnX := SafeInteger(IniRead(calibrationFile, "Coordinates", "AttackBtnX", ""), 65)
    AttackBtnY := SafeInteger(IniRead(calibrationFile, "Coordinates", "AttackBtnY", ""), 740)
    FindMatchBtnX := SafeInteger(IniRead(calibrationFile, "Coordinates", "FindMatchBtnX", ""), 165)
    FindMatchBtnY := SafeInteger(IniRead(calibrationFile, "Coordinates", "FindMatchBtnY", ""), 545)
    AttackStartBtnX := SafeInteger(IniRead(calibrationFile, "Coordinates", "AttackStartBtnX", ""), 1085)
    AttackStartBtnY := SafeInteger(IniRead(calibrationFile, "Coordinates", "AttackStartBtnY", ""), 655)
    ReturnHomeClickX := SafeInteger(IniRead(calibrationFile, "Coordinates", "ReturnHomeClickX", ""), 83)
    ReturnHomeClickY := SafeInteger(IniRead(calibrationFile, "Coordinates", "ReturnHomeClickY", ""), 612)
    ReturnHomeColor := SafeInteger(IniRead(calibrationFile, "Coordinates", "ReturnHomeColor", ""), 0xFFFFFF)
    ReturnHomeTolerance := SafeInteger(IniRead(calibrationFile, "Coordinates", "ReturnHomeTolerance", ""), 35)
    StarBonusClaimX := SafeInteger(IniRead(calibrationFile, "Coordinates", "StarBonusClaimX", ""), 0)
    StarBonusClaimY := SafeInteger(IniRead(calibrationFile, "Coordinates", "StarBonusClaimY", ""), 0)
    StarBonusClaimDisplayW := SafeInteger(IniRead(calibrationFile, "Coordinates", "StarBonusClaimDisplayW", ""), 0)
    StarBonusClaimDisplayH := SafeInteger(IniRead(calibrationFile, "Coordinates", "StarBonusClaimDisplayH", ""), 0)
    BBAttackBtnX := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBAttackBtnX", ""), 100)
    BBAttackBtnY := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBAttackBtnY", ""), 970)
    BBFindMatchBtnX := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBFindMatchBtnX", ""), 250)
    BBFindMatchBtnY := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBFindMatchBtnY", ""), 750)
    BBStar1X := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBStar1X", ""), 960)
    BBStar1Y := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBStar1Y", ""), 540)
    BBStar2X := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBStar2X", ""), 960)
    BBStar2Y := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBStar2Y", ""), 540)
    BBStar3X := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBStar3X", ""), 960)
    BBStar3Y := SafeInteger(IniRead(calibrationFile, "Coordinates", "BBStar3Y", ""), 540)
    MVLogoX := SafeInteger(IniRead(calibrationFile, "Coordinates", "MVLogoX", ""), 100)
    MVLogoY := SafeInteger(IniRead(calibrationFile, "Coordinates", "MVLogoY", ""), 700)
    WarLogoX := MVLogoX
    WarLogoY := MVLogoY
    WarLogoColor := SafeInteger(IniRead(calibrationFile, "Coordinates", "MVLogoColor", ""), 0x000000)
    BuilderFaceX := SafeInteger(IniRead(calibrationFile, "Coordinates", "BuilderFaceX", ""), 1180)
    BuilderFaceY := SafeInteger(IniRead(calibrationFile, "Coordinates", "BuilderFaceY", ""), 642)
    BuilderMenuBottomX := SafeInteger(IniRead(calibrationFile, "Coordinates", "BuilderMenuBottomX", ""), 1205)
    BuilderMenuBottomY := SafeInteger(IniRead(calibrationFile, "Coordinates", "BuilderMenuBottomY", ""), 730)
    DrawerCloseBtnX := SafeInteger(IniRead(calibrationFile, "Coordinates", "DrawerCloseBtnX", ""), 1240)
    DrawerCloseBtnY := SafeInteger(IniRead(calibrationFile, "Coordinates", "DrawerCloseBtnY", ""), 38)
    DrawerTabBuilderX := SafeInteger(IniRead(calibrationFile, "Coordinates", "DrawerTabBuilderX", ""), 905)
    DrawerTabLabX := SafeInteger(IniRead(calibrationFile, "Coordinates", "DrawerTabLabX", ""), 1010)
    DrawerTabPetX := SafeInteger(IniRead(calibrationFile, "Coordinates", "DrawerTabPetX", ""), 1220)
    DrawerTabY := SafeInteger(IniRead(calibrationFile, "Coordinates", "DrawerTabY", ""), 750)
    LabFaceX := SafeInteger(IniRead(calibrationFile, "Coordinates", "LabFaceX", ""), 1245)
    LabFaceY := SafeInteger(IniRead(calibrationFile, "Coordinates", "LabFaceY", ""), 642)
    UpgradeConfirmX := SafeInteger(IniRead(calibrationFile, "Coordinates", "UpgradeConfirmX", ""), 816)
    UpgradeConfirmY := SafeInteger(IniRead(calibrationFile, "Coordinates", "UpgradeConfirmY", ""), 711)
    DarkElixirBarThreshX := SafeInteger(IniRead(calibrationFile, "Coordinates", "DarkElixirBarThreshX", ""), 1170)
    DarkElixirBarThreshY := SafeInteger(IniRead(calibrationFile, "Coordinates", "DarkElixirBarThreshY", ""), 155)
    GoldBarThreshX := SafeInteger(IniRead(calibrationFile, "Coordinates", "GoldBarThreshX", ""), 1170)
    GoldBarThreshY := SafeInteger(IniRead(calibrationFile, "Coordinates", "GoldBarThreshY", ""), 42)
    ElixirBarThreshX := SafeInteger(IniRead(calibrationFile, "Coordinates", "ElixirBarThreshX", ""), 1170)
    ElixirBarThreshY := SafeInteger(IniRead(calibrationFile, "Coordinates", "ElixirBarThreshY", ""), 98)
    GoldAreaX := SafeInteger(IniRead(calibrationFile, "Coordinates", "GoldAreaX", ""), 45)
    GoldAreaY := SafeInteger(IniRead(calibrationFile, "Coordinates", "GoldAreaY", ""), 105)
    GoldAreaW := SafeInteger(IniRead(calibrationFile, "Coordinates", "GoldAreaW", ""), 161)
    GoldAreaH := SafeInteger(IniRead(calibrationFile, "Coordinates", "GoldAreaH", ""), 59)
    ElixirAreaX := SafeInteger(IniRead(calibrationFile, "Coordinates", "ElixirAreaX", ""), 45)
    ElixirAreaY := SafeInteger(IniRead(calibrationFile, "Coordinates", "ElixirAreaY", ""), 145)
    ElixirAreaW := SafeInteger(IniRead(calibrationFile, "Coordinates", "ElixirAreaW", ""), 161)
    ElixirAreaH := SafeInteger(IniRead(calibrationFile, "Coordinates", "ElixirAreaH", ""), 59)
    GoldIconX := SafeInteger(IniRead(calibrationFile, "Coordinates", "GoldIconX", ""), 45)
    GoldIconY := SafeInteger(IniRead(calibrationFile, "Coordinates", "GoldIconY", ""), 105)
    ElixirIconX := SafeInteger(IniRead(calibrationFile, "Coordinates", "ElixirIconX", ""), 45)
    ElixirIconY := SafeInteger(IniRead(calibrationFile, "Coordinates", "ElixirIconY", ""), 145)
    LootCropOffsetX := SafeInteger(IniRead(calibrationFile, "Settings", "LootCropOffsetX", ""), 10)
    LootCropOffsetY := SafeInteger(IniRead(calibrationFile, "Settings", "LootCropOffsetY", ""), -27)
    LootCropW := SafeInteger(IniRead(calibrationFile, "Settings", "LootCropW", ""), 161)
    LootCropH := SafeInteger(IniRead(calibrationFile, "Settings", "LootCropH", ""), 59)
    NextMatchBtnX := Integer(IniRead(calibrationFile, "Coordinates", "NextMatchBtnX", 1160))
    NextMatchBtnY := Integer(IniRead(calibrationFile, "Coordinates", "NextMatchBtnY", 745))
    UpgradeMoreBtnX := Integer(IniRead(calibrationFile, "Coordinates", "UpgradeMoreBtnX", 512))
    UpgradeMoreBtnY := Integer(IniRead(calibrationFile, "Coordinates", "UpgradeMoreBtnY", 650))
    AddWall1X := Integer(IniRead(calibrationFile, "Coordinates", "AddWall1X", 410))
    AddWall1Y := Integer(IniRead(calibrationFile, "Coordinates", "AddWall1Y", 650))
    RemoveWallX := Integer(IniRead(calibrationFile, "Coordinates", "RemoveWallX", 417))
    RemoveWallY := Integer(IniRead(calibrationFile, "Coordinates", "RemoveWallY", 650))
    GoldUpgradeX := Integer(IniRead(calibrationFile, "Coordinates", "GoldUpgradeX", 500))
    GoldUpgradeY := Integer(IniRead(calibrationFile, "Coordinates", "GoldUpgradeY", 650))
    ElixirUpgradeX := Integer(IniRead(calibrationFile, "Coordinates", "ElixirUpgradeX", 590))
    ElixirUpgradeY := Integer(IniRead(calibrationFile, "Coordinates", "ElixirUpgradeY", 650))
    CloudPt1X := Integer(IniRead(calibrationFile, "Coordinates", "CloudPt1X", 500))
    CloudPt1Y := Integer(IniRead(calibrationFile, "Coordinates", "CloudPt1Y", 300))
    CloudPt2X := Integer(IniRead(calibrationFile, "Coordinates", "CloudPt2X", 1420))
    CloudPt2Y := Integer(IniRead(calibrationFile, "Coordinates", "CloudPt2Y", 300))
    CloudPt3X := Integer(IniRead(calibrationFile, "Coordinates", "CloudPt3X", 500))
    CloudPt3Y := Integer(IniRead(calibrationFile, "Coordinates", "CloudPt3Y", 780))
    CloudPt4X := Integer(IniRead(calibrationFile, "Coordinates", "CloudPt4X", 1420))
    CloudPt4Y := Integer(IniRead(calibrationFile, "Coordinates", "CloudPt4Y", 780))
    CloudGreyTolerance := Integer(IniRead(calibrationFile, "Coordinates", "CloudGreyTolerance", 15))
    ; Load dynamic resource collectors list
    CollectorCoords := []
    collectorStr := IniRead(calibrationFile, "Coordinates", "CollectorCoords", "")
    if (collectorStr != "") {
        pairs := StrSplit(collectorStr, ";")
        for pair in pairs {
            if (pair == "")
                continue
            coords := StrSplit(pair, ",")
            if (coords.Length == 2) {
                CollectorCoords.Push({x: Integer(coords[1]), y: Integer(coords[2])})
            }
        }
    }
    Side1StartX := Integer(IniRead(calibrationFile, "Coordinates", "Side1StartX", 1750))
    Side1StartY := Integer(IniRead(calibrationFile, "Coordinates", "Side1StartY", 520))
    Side1EndX := Integer(IniRead(calibrationFile, "Coordinates", "Side1EndX", 1400))
    Side1EndY := Integer(IniRead(calibrationFile, "Coordinates", "Side1EndY", 800))
    Side2StartX := Integer(IniRead(calibrationFile, "Coordinates", "Side2StartX", 150))
    Side2StartY := Integer(IniRead(calibrationFile, "Coordinates", "Side2StartY", 510))
    Side2EndX := Integer(IniRead(calibrationFile, "Coordinates", "Side2EndX", 600))
    Side2EndY := Integer(IniRead(calibrationFile, "Coordinates", "Side2EndY", 850))
    Side3StartX := Integer(IniRead(calibrationFile, "Coordinates", "Side3StartX", 150))
    Side3StartY := Integer(IniRead(calibrationFile, "Coordinates", "Side3StartY", 510))
    Side3EndX := Integer(IniRead(calibrationFile, "Coordinates", "Side3EndX", 507))
    Side3EndY := Integer(IniRead(calibrationFile, "Coordinates", "Side3EndY", 230))
    Side4StartX := Integer(IniRead(calibrationFile, "Coordinates", "Side4StartX", 1131))
    Side4StartY := Integer(IniRead(calibrationFile, "Coordinates", "Side4StartY", 40))
    Side4EndX := Integer(IniRead(calibrationFile, "Coordinates", "Side4EndX", 1506))
    Side4EndY := Integer(IniRead(calibrationFile, "Coordinates", "Side4EndY", 312))
    Sides := [
        {startX: Side1StartX, startY: Side1StartY, endX: Side1EndX, endY: Side1EndY},
        {startX: Side2StartX, startY: Side2StartY, endX: Side2EndX, endY: Side2EndY},
        {startX: Side3StartX, startY: Side3StartY, endX: Side3EndX, endY: Side3EndY},
        {startX: Side4StartX, startY: Side4StartY, endX: Side4EndX, endY: Side4EndY}
    ]
    BBSide1StartX := Integer(IniRead(calibrationFile, "Coordinates", "BBSide1StartX", 1750))
    BBSide1StartY := Integer(IniRead(calibrationFile, "Coordinates", "BBSide1StartY", 520))
    BBSide1EndX := Integer(IniRead(calibrationFile, "Coordinates", "BBSide1EndX", 1400))
    BBSide1EndY := Integer(IniRead(calibrationFile, "Coordinates", "BBSide1EndY", 800))
    BBSide2StartX := Integer(IniRead(calibrationFile, "Coordinates", "BBSide2StartX", 150))
    BBSide2StartY := Integer(IniRead(calibrationFile, "Coordinates", "BBSide2StartY", 510))
    BBSide2EndX := Integer(IniRead(calibrationFile, "Coordinates", "BBSide2EndX", 600))
    BBSide2EndY := Integer(IniRead(calibrationFile, "Coordinates", "BBSide2EndY", 850))
    BBSide3StartX := Integer(IniRead(calibrationFile, "Coordinates", "BBSide3StartX", 150))
    BBSide3StartY := Integer(IniRead(calibrationFile, "Coordinates", "BBSide3StartY", 510))
    BBSide3EndX := Integer(IniRead(calibrationFile, "Coordinates", "BBSide3EndX", 507))
    BBSide3EndY := Integer(IniRead(calibrationFile, "Coordinates", "BBSide3EndY", 230))
    BBSide4StartX := Integer(IniRead(calibrationFile, "Coordinates", "BBSide4StartX", 1131))
    BBSide4StartY := Integer(IniRead(calibrationFile, "Coordinates", "BBSide4StartY", 40))
    BBSide4EndX := Integer(IniRead(calibrationFile, "Coordinates", "BBSide4EndX", 1506))
    BBSide4EndY := Integer(IniRead(calibrationFile, "Coordinates", "BBSide4EndY", 312))
    BBSides := [
        {startX: BBSide1StartX, startY: BBSide1StartY, endX: BBSide1EndX, endY: BBSide1EndY},
        {startX: BBSide2StartX, startY: BBSide2StartY, endX: BBSide2EndX, endY: BBSide2EndY},
        {startX: BBSide3StartX, startY: BBSide3StartY, endX: BBSide3EndX, endY: BBSide3EndY},
        {startX: BBSide4StartX, startY: BBSide4StartY, endX: BBSide4EndX, endY: BBSide4EndY}
    ]
}
SaveConfig() {
    global DrawerCloseBtnX, DrawerCloseBtnY
    global DrawerTabBuilderX, DrawerTabLabX, DrawerTabPetX, DrawerTabY
    global TargetWindowTitle, ButtonDelta, DeployDelta, TransitionDelay, BattleLoadDelay
    global MinGold, MinElixir, EnableLootSearch, EnableWallUpgrade, UpgradeConfirmX, UpgradeConfirmY
    global AttackBtnX, AttackBtnY, FindMatchBtnX, FindMatchBtnY, AttackStartBtnX, AttackStartBtnY
    global ReturnHomeClickX, ReturnHomeClickY, ReturnHomeColor, ReturnHomeTolerance
    global StarBonusClaimX, StarBonusClaimY, StarBonusClaimDisplayW, StarBonusClaimDisplayH
    global BBAttackBtnX, BBAttackBtnY, BBFindMatchBtnX, BBFindMatchBtnY
    global BBStar1X, BBStar1Y, BBStar2X, BBStar2Y, BBStar3X, BBStar3Y
    global BuilderFaceX, BuilderFaceY, BuilderMenuBottomX, BuilderMenuBottomY, LabFaceX, LabFaceY, UpgradeConfirmX, UpgradeConfirmY
    global DarkElixirBarThreshX, DarkElixirBarThreshY, GoldBarThreshX, GoldBarThreshY, ElixirBarThreshX, ElixirBarThreshY
    global GoldAreaX, GoldAreaY, GoldAreaW, GoldAreaH
    global ElixirAreaX, ElixirAreaY, ElixirAreaW, ElixirAreaH
    global GoldIconX, GoldIconY, ElixirIconX, ElixirIconY
    global LootCropOffsetX, LootCropOffsetY, LootCropW, LootCropH
    global NextMatchBtnX, NextMatchBtnY
    global UpgradeMoreBtnX, UpgradeMoreBtnY, AddWall1X, AddWall1Y, RemoveWallX, RemoveWallY, GoldUpgradeX, GoldUpgradeY, ElixirUpgradeX, ElixirUpgradeY
    global CloudPt1X, CloudPt1Y, CloudPt2X, CloudPt2Y, CloudPt3X, CloudPt3Y, CloudPt4X, CloudPt4Y, CloudGreyTolerance
    global CollectorCoords
    global Troop1Count, Troop2Count, Troop3Count
    global Side1StartX, Side1StartY, Side1EndX, Side1EndY
    global Side2StartX, Side2StartY, Side2EndX, Side2EndY
    global Side3StartX, Side3StartY, Side3EndX, Side3EndY
    global Side4StartX, Side4StartY, Side4EndX, Side4EndY
    global BBSide1StartX, BBSide1StartY, BBSide1EndX, BBSide1EndY
    global BBSide2StartX, BBSide2StartY, BBSide2EndX, BBSide2EndY
    global BBSide3StartX, BBSide3StartY, BBSide3EndX, BBSide3EndY
    global BBSide4StartX, BBSide4StartY, BBSide4EndX, BBSide4EndY
    global ADBProvider, BlueStacksSerial, HabumiSerial, ADBMainCalibrationVersion, ADBBBCalibrationVersion
    global ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom
    global ADBViewportClientWidth, ADBViewportClientHeight, ADBViewportProvider, ADBViewportSerial, ADBViewportVersion
    IniWrite(TargetWindowTitle, "config.ini", "Settings", "TargetWindowTitle")
    IniWrite(ButtonDelta, "config.ini", "Settings", "ButtonDelta")
    IniWrite(DeployDelta, "config.ini", "Settings", "DeployDelta")
    IniWrite(TransitionDelay, "config.ini", "Settings", "TransitionDelay")
    IniWrite(BattleLoadDelay, "config.ini", "Settings", "BattleLoadDelay")
    IniWrite(BBClickCount, "config.ini", "Settings", "BBClickCount")
    IniWrite(ADBProvider, "config.ini", "ADB", "Provider")
    IniWrite(BlueStacksSerial, "config.ini", "ADB", "BlueStacksSerial")
    IniWrite(HabumiSerial, "config.ini", "ADB", "HabumiSerial")
    IniWrite(ADBMainCalibrationVersion, "config.ini", "ADB", "MainCalibrationVersion")
    IniWrite(ADBBBCalibrationVersion, "config.ini", "ADB", "BBCalibrationVersion")
    IniWrite(ADBViewportLeft, "config.ini", "ADBViewport", "Left")
    IniWrite(ADBViewportTop, "config.ini", "ADBViewport", "Top")
    IniWrite(ADBViewportRight, "config.ini", "ADBViewport", "Right")
    IniWrite(ADBViewportBottom, "config.ini", "ADBViewport", "Bottom")
    IniWrite(ADBViewportClientWidth, "config.ini", "ADBViewport", "ClientWidth")
    IniWrite(ADBViewportClientHeight, "config.ini", "ADBViewport", "ClientHeight")
    IniWrite(ADBViewportProvider, "config.ini", "ADBViewport", "Provider")
    IniWrite(ADBViewportSerial, "config.ini", "ADBViewport", "Serial")
    IniWrite(ADBViewportVersion, "config.ini", "ADBViewport", "Version")
    IniWrite(MinGold, "config.ini", "Farming", "MinGold")
    IniWrite(MinElixir, "config.ini", "Farming", "MinElixir")
    IniWrite(EnableLootSearch ? "1" : "0", "config.ini", "Farming", "EnableLootSearch")
    IniWrite(EnableWallUpgrade ? "1" : "0", "config.ini", "Farming", "EnableWallUpgrade")
    IniWrite(Troop1Count, "config.ini", "Farming", "Troop1Count")
    IniWrite(Troop2Count, "config.ini", "Farming", "Troop2Count")
    IniWrite(Troop3Count, "config.ini", "Farming", "Troop3Count")
    IniWrite(AttackBtnX, "config.ini", "Coordinates", "AttackBtnX")
    IniWrite(AttackBtnY, "config.ini", "Coordinates", "AttackBtnY")
    IniWrite(FindMatchBtnX, "config.ini", "Coordinates", "FindMatchBtnX")
    IniWrite(FindMatchBtnY, "config.ini", "Coordinates", "FindMatchBtnY")
    IniWrite(AttackStartBtnX, "config.ini", "Coordinates", "AttackStartBtnX")
    IniWrite(AttackStartBtnY, "config.ini", "Coordinates", "AttackStartBtnY")
    IniWrite(ReturnHomeClickX, "config.ini", "Coordinates", "ReturnHomeClickX")
    IniWrite(ReturnHomeClickY, "config.ini", "Coordinates", "ReturnHomeClickY")
    IniWrite(Format("0x{:06X}", ReturnHomeColor), "config.ini", "Coordinates", "ReturnHomeColor")
    IniWrite(ReturnHomeTolerance, "config.ini", "Coordinates", "ReturnHomeTolerance")
    IniWrite(StarBonusClaimX, "config.ini", "Coordinates", "StarBonusClaimX")
    IniWrite(StarBonusClaimY, "config.ini", "Coordinates", "StarBonusClaimY")
    IniWrite(StarBonusClaimDisplayW, "config.ini", "Coordinates", "StarBonusClaimDisplayW")
    IniWrite(StarBonusClaimDisplayH, "config.ini", "Coordinates", "StarBonusClaimDisplayH")
    IniWrite(BBAttackBtnX, "config.ini", "Coordinates", "BBAttackBtnX")
    IniWrite(BBAttackBtnY, "config.ini", "Coordinates", "BBAttackBtnY")
    IniWrite(BBFindMatchBtnX, "config.ini", "Coordinates", "BBFindMatchBtnX")
    IniWrite(BBFindMatchBtnY, "config.ini", "Coordinates", "BBFindMatchBtnY")
    IniWrite(BBStar1X, "config.ini", "Coordinates", "BBStar1X")
    IniWrite(BBStar1Y, "config.ini", "Coordinates", "BBStar1Y")
    IniWrite(BBStar2X, "config.ini", "Coordinates", "BBStar2X")
    IniWrite(BBStar2Y, "config.ini", "Coordinates", "BBStar2Y")
    IniWrite(BBStar3X, "config.ini", "Coordinates", "BBStar3X")
    IniWrite(BBStar3Y, "config.ini", "Coordinates", "BBStar3Y")
    IniWrite(WarLogoX, "config.ini", "Coordinates", "MVLogoX")
    IniWrite(WarLogoY, "config.ini", "Coordinates", "MVLogoY")
    IniWrite(Format("0x{:06X}", WarLogoColor), "config.ini", "Coordinates", "MVLogoColor")
    IniWrite(BuilderFaceX, "config.ini", "Coordinates", "BuilderFaceX")
    IniWrite(BuilderFaceY, "config.ini", "Coordinates", "BuilderFaceY")
    IniWrite(BuilderMenuBottomX, "config.ini", "Coordinates", "BuilderMenuBottomX")
    IniWrite(BuilderMenuBottomY, "config.ini", "Coordinates", "BuilderMenuBottomY")
    IniWrite(DrawerCloseBtnX, "config.ini", "Coordinates", "DrawerCloseBtnX")
    IniWrite(DrawerCloseBtnY, "config.ini", "Coordinates", "DrawerCloseBtnY")
    IniWrite(DrawerTabBuilderX, "config.ini", "Coordinates", "DrawerTabBuilderX")
    IniWrite(DrawerTabLabX, "config.ini", "Coordinates", "DrawerTabLabX")
    IniWrite(DrawerTabPetX, "config.ini", "Coordinates", "DrawerTabPetX")
    IniWrite(DrawerTabY, "config.ini", "Coordinates", "DrawerTabY")
    IniWrite(LabFaceX, "config.ini", "Coordinates", "LabFaceX")
    IniWrite(LabFaceY, "config.ini", "Coordinates", "LabFaceY")
    IniWrite(UpgradeConfirmX, "config.ini", "Coordinates", "UpgradeConfirmX")
    IniWrite(UpgradeConfirmY, "config.ini", "Coordinates", "UpgradeConfirmY")
    IniWrite(DarkElixirBarThreshX, "config.ini", "Coordinates", "DarkElixirBarThreshX")
    IniWrite(DarkElixirBarThreshY, "config.ini", "Coordinates", "DarkElixirBarThreshY")
    IniWrite(GoldBarThreshX, "config.ini", "Coordinates", "GoldBarThreshX")
    IniWrite(GoldBarThreshY, "config.ini", "Coordinates", "GoldBarThreshY")
    IniWrite(ElixirBarThreshX, "config.ini", "Coordinates", "ElixirBarThreshX")
    IniWrite(ElixirBarThreshY, "config.ini", "Coordinates", "ElixirBarThreshY")
    IniWrite(GoldAreaX, "config.ini", "Coordinates", "GoldAreaX")
    IniWrite(GoldAreaY, "config.ini", "Coordinates", "GoldAreaY")
    IniWrite(GoldAreaW, "config.ini", "Coordinates", "GoldAreaW")
    IniWrite(GoldAreaH, "config.ini", "Coordinates", "GoldAreaH")
    IniWrite(ElixirAreaX, "config.ini", "Coordinates", "ElixirAreaX")
    IniWrite(ElixirAreaY, "config.ini", "Coordinates", "ElixirAreaY")
    IniWrite(ElixirAreaW, "config.ini", "Coordinates", "ElixirAreaW")
    IniWrite(ElixirAreaH, "config.ini", "Coordinates", "ElixirAreaH")
    IniWrite(GoldIconX, "config.ini", "Coordinates", "GoldIconX")
    IniWrite(GoldIconY, "config.ini", "Coordinates", "GoldIconY")
    IniWrite(ElixirIconX, "config.ini", "Coordinates", "ElixirIconX")
    IniWrite(ElixirIconY, "config.ini", "Coordinates", "ElixirIconY")
    IniWrite(LootCropOffsetX, "config.ini", "Settings", "LootCropOffsetX")
    IniWrite(LootCropOffsetY, "config.ini", "Settings", "LootCropOffsetY")
    IniWrite(LootCropW, "config.ini", "Settings", "LootCropW")
    IniWrite(LootCropH, "config.ini", "Settings", "LootCropH")
    IniWrite(NextMatchBtnX, "config.ini", "Coordinates", "NextMatchBtnX")
    IniWrite(NextMatchBtnY, "config.ini", "Coordinates", "NextMatchBtnY")
    IniWrite(UpgradeMoreBtnX, "config.ini", "Coordinates", "UpgradeMoreBtnX")
    IniWrite(UpgradeMoreBtnY, "config.ini", "Coordinates", "UpgradeMoreBtnY")
    IniWrite(AddWall1X, "config.ini", "Coordinates", "AddWall1X")
    IniWrite(AddWall1Y, "config.ini", "Coordinates", "AddWall1Y")
    IniWrite(RemoveWallX, "config.ini", "Coordinates", "RemoveWallX")
    IniWrite(RemoveWallY, "config.ini", "Coordinates", "RemoveWallY")
    IniWrite(GoldUpgradeX, "config.ini", "Coordinates", "GoldUpgradeX")
    IniWrite(GoldUpgradeY, "config.ini", "Coordinates", "GoldUpgradeY")
    IniWrite(ElixirUpgradeX, "config.ini", "Coordinates", "ElixirUpgradeX")
    IniWrite(ElixirUpgradeY, "config.ini", "Coordinates", "ElixirUpgradeY")
    IniWrite(CloudPt1X, "config.ini", "Coordinates", "CloudPt1X")
    IniWrite(CloudPt1Y, "config.ini", "Coordinates", "CloudPt1Y")
    IniWrite(CloudPt2X, "config.ini", "Coordinates", "CloudPt2X")
    IniWrite(CloudPt2Y, "config.ini", "Coordinates", "CloudPt2Y")
    IniWrite(CloudPt3X, "config.ini", "Coordinates", "CloudPt3X")
    IniWrite(CloudPt3Y, "config.ini", "Coordinates", "CloudPt3Y")
    IniWrite(CloudPt4X, "config.ini", "Coordinates", "CloudPt4X")
    IniWrite(CloudPt4Y, "config.ini", "Coordinates", "CloudPt4Y")
    IniWrite(CloudGreyTolerance, "config.ini", "Coordinates", "CloudGreyTolerance")
    IniWrite(Side1StartX, "config.ini", "Coordinates", "Side1StartX")
    IniWrite(Side1StartY, "config.ini", "Coordinates", "Side1StartY")
    IniWrite(Side1EndX, "config.ini", "Coordinates", "Side1EndX")
    IniWrite(Side1EndY, "config.ini", "Coordinates", "Side1EndY")
    IniWrite(Side2StartX, "config.ini", "Coordinates", "Side2StartX")
    IniWrite(Side2StartY, "config.ini", "Coordinates", "Side2StartY")
    IniWrite(Side2EndX, "config.ini", "Coordinates", "Side2EndX")
    IniWrite(Side2EndY, "config.ini", "Coordinates", "Side2EndY")
    IniWrite(Side3StartX, "config.ini", "Coordinates", "Side3StartX")
    IniWrite(Side3StartY, "config.ini", "Coordinates", "Side3StartY")
    IniWrite(Side3EndX, "config.ini", "Coordinates", "Side3EndX")
    IniWrite(Side3EndY, "config.ini", "Coordinates", "Side3EndY")
    IniWrite(Side4StartX, "config.ini", "Coordinates", "Side4StartX")
    IniWrite(Side4StartY, "config.ini", "Coordinates", "Side4StartY")
    IniWrite(Side4EndX, "config.ini", "Coordinates", "Side4EndX")
    IniWrite(Side4EndY, "config.ini", "Coordinates", "Side4EndY")
    IniWrite(BBSide1StartX, "config.ini", "Coordinates", "BBSide1StartX")
    IniWrite(BBSide1StartY, "config.ini", "Coordinates", "BBSide1StartY")
    IniWrite(BBSide1EndX, "config.ini", "Coordinates", "BBSide1EndX")
    IniWrite(BBSide1EndY, "config.ini", "Coordinates", "BBSide1EndY")
    IniWrite(BBSide2StartX, "config.ini", "Coordinates", "BBSide2StartX")
    IniWrite(BBSide2StartY, "config.ini", "Coordinates", "BBSide2StartY")
    IniWrite(BBSide2EndX, "config.ini", "Coordinates", "BBSide2EndX")
    IniWrite(BBSide2EndY, "config.ini", "Coordinates", "BBSide2EndY")
    IniWrite(BBSide3StartX, "config.ini", "Coordinates", "BBSide3StartX")
    IniWrite(BBSide3StartY, "config.ini", "Coordinates", "BBSide3StartY")
    IniWrite(BBSide3EndX, "config.ini", "Coordinates", "BBSide3EndX")
    IniWrite(BBSide3EndY, "config.ini", "Coordinates", "BBSide3EndY")
    IniWrite(BBSide4StartX, "config.ini", "Coordinates", "BBSide4StartX")
    IniWrite(BBSide4StartY, "config.ini", "Coordinates", "BBSide4StartY")
    IniWrite(BBSide4EndX, "config.ini", "Coordinates", "BBSide4EndX")
    IniWrite(BBSide4EndY, "config.ini", "Coordinates", "BBSide4EndY")
    collectorStr := ""
    for coord in CollectorCoords {
        collectorStr .= coord.x "," coord.y ";"
    }
    IniWrite(collectorStr, "config.ini", "Coordinates", "CollectorCoords")
}
; ==============================================================================
; USER INTERFACE
; ==============================================================================
VisualizerHasArg(expected) {
    for argument in A_Args {
        if (argument == expected)
            return true
    }
    return false
}

VisualizerTapJitterBounds(adbX, adbY, adbWidth, adbHeight) {
    return {
        left: Max(0, Min(adbWidth - 1, Round(adbX) - 7)),
        top: Max(0, Min(adbHeight - 1, Round(adbY) - 7)),
        right: Max(0, Min(adbWidth - 1, Round(adbX) + 8)),
        bottom: Max(0, Min(adbHeight - 1, Round(adbY) + 8))
    }
}

VisualizerHomeStageSteps() {
    return [
        "clear_tap",
        "reset_main_viewport",
        "detect_village",
        "reset_main_viewport",
        "collect_resources",
        "check_resource_thresholds",
        "run_builder_upgrade",
        "run_wall_upgrades",
        "run_lab_upgrade",
        "tap_main_attack",
        "tap_find_match"
    ]
}

VisualizerAttackStageSteps() {
    return [
        "tap_attack_start",
        "find_eligible_base",
        "attack_main_base",
        "return_main_home"
    ]
}

RunClickVisualizerSelfTest() {
    global VisualizerCache
    global ADBRefactorDisplayWidth, ADBRefactorDisplayHeight, VisualizerOverlayMarks, VisualizerReadRegionKeys
    bounds := VisualizerTapJitterBounds(100, 200, 1920, 1080)
    VisualizerAssert(bounds.left == 93, "tap jitter left bound")
    VisualizerAssert(bounds.top == 193, "tap jitter top bound")
    VisualizerAssert(bounds.right == 108, "tap jitter right bound")
    VisualizerAssert(bounds.bottom == 208, "tap jitter bottom bound")

    edgeBounds := VisualizerTapJitterBounds(2, 3, 1920, 1080)
    VisualizerAssert(edgeBounds.left == 0, "tap jitter clamps left")
    VisualizerAssert(edgeBounds.top == 0, "tap jitter clamps top")

    homeSteps := VisualizerHomeStageSteps()
    VisualizerAssert(
        homeSteps[homeSteps.Length - 1] == "tap_main_attack",
        "home stage taps the brown Attack button before Find Match"
    )
    VisualizerAssert(
        homeSteps[homeSteps.Length] == "tap_find_match",
        "home stage pauses immediately before the green Attack button"
    )
    for step in homeSteps
        VisualizerAssert(step != "tap_attack_start", "home stage excludes green Attack")

    attackSteps := VisualizerAttackStageSteps()
    VisualizerAssert(attackSteps[1] == "tap_attack_start", "attack stage begins at green Attack")
    VisualizerAssert(attackSteps[2] == "find_eligible_base", "attack stage searches bases second")
    VisualizerAssert(attackSteps[3] == "attack_main_base", "attack stage deploys third")
    VisualizerAssert(attackSteps[4] == "return_main_home", "attack stage returns home last")
    ids := Map(), actionCount := 0
    VisualizerAssert(ManualVisualizerGroups()[1].name == "Overview", "complete paths are the default page")
    for group in ManualVisualizerGroups() {
        VisualizerAssert(group.items.Length <= 18, "manual action group fits its tab")
        for item in group.items {
            VisualizerAssert(item.Length == 3, "manual action has id, label, and mode")
            ids[item[1]] := true
            actionCount += 1
        }
    }
    for required in ["path_cycle", "path_bb", "path_builder", "path_lab", "path_walls", "cast:a", "spell_line:a", "ability:q", "bb_phase2", "workshop"]
        VisualizerAssert(ids.Has(required), "manual coverage: " required)
    VisualizerAssert(actionCount >= 90, "manual test coverage")
    VisualizerAssert(InStr(FormatManualVisualizerResult(false), "FALSE"), "false never reports success")
    VisualizerAssert(FormatManualVisualizerResult({x: 123, y: 456}) == "x=123; y=456", "coordinates remain numeric")
    VisualizerCache := Map("builder", {point: {x: 123, y: 456}, capturedAt: A_TickCount})
    point := GetManualVisualizerPoint("builder")
    VisualizerAssert(point.x == 123 && !VisualizerCache.Has("builder"), "OCR target is consumed once")
    VisualizerCache["builder"] := {point: {x: 123, y: 456}, capturedAt: A_TickCount - 31000}
    staleRejected := false
    try GetManualVisualizerPoint("builder")
    catch
        staleRejected := true
    VisualizerAssert(staleRejected, "stale OCR targets cannot be clicked")
    readBounds := VisualizerReadRegionBounds(-5, -2, 20, 10, 1280, 800)
    VisualizerAssert(readBounds.left == 0 && readBounds.top == 0 && readBounds.right == 14 && readBounds.bottom == 7, "read boxes clip to the framebuffer")
    VisualizerAssert(!IsObject(VisualizerReadRegionBounds(1300, 5, 20, 10, 1280, 800)), "offscreen read boxes are rejected")
    VisualizerAssert(!IsObject(VisualizerReadRegionBounds(5, 5, 0, 10, 1280, 800)), "empty read boxes are rejected")
    ADBRefactorDisplayWidth := 1280, ADBRefactorDisplayHeight := 800
    AddVisualizerADBReadRegion(50, 60, 100, 30)
    AddVisualizerADBReadRegion(50, 60, 100, 30)
    VisualizerAssert(VisualizerOverlayMarks.Length == 1 && VisualizerOverlayMarks[1].kind == "read", "repeated reads share one eye marker")
    ClearOverlayMarks()
    VisualizerAssert(VisualizerReadRegionKeys.Count == 0, "new tests clear read marker deduplication")
    FileAppend("PASS: standalone manual visualizer self-test (" actionCount " buttons).`n", "*")
}

VisualizerAssert(condition, message) {
    if !condition
        throw Error("Click visualizer self-test failed: " message ".")
}

RunVisualizerHomeStage() {
    RenderClickOverlay()
    return ADBRefactorFlowAPI.RunHomeStage(CreateADBMainFlowSections(LiveADBFlowPrimitives()), GetLiveMainCycleState())
}

RunVisualizerAttackStage() {
    RenderClickOverlay()
    return ADBRefactorFlowAPI.RunAttackStage(CreateADBMainFlowSections(LiveADBFlowPrimitives()), GetLiveMainCycleState())
}

InitializeClickOverlay() {
    global VisualizerOverlay, VisualizerOverlayHwnd

    ; WS_EX_TRANSPARENT (+E0x20) makes the per-pixel-alpha layered overlay
    ; click-through. +E0x80000 enables UpdateLayeredWindow transparency.
    VisualizerOverlay := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20 +E0x80000")
    VisualizerOverlayHwnd := VisualizerOverlay.Hwnd
    VisualizerOverlay.Show("NA x0 y0 w1 h1")
    RenderClickOverlay()
}

VisualizerFitAndroidDisplay(x, y, width, height, adbWidth, adbHeight) {
    scale := Min(width / adbWidth, height / adbHeight)
    displayW := Round(adbWidth * scale)
    displayH := Round(adbHeight * scale)
    return {ok: true, x: x + (width - displayW) // 2,
        y: y + (height - displayH) // 2, width: displayW, height: displayH}
}

GetVisualizerOverlayGeometry() {
    global ADBProvider, HABUMI_PROVIDER, ADBRefactorDisplayWidth, ADBRefactorDisplayHeight
    global ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom
    hwnd := FindTargetWindow()
    if !hwnd || WinGetMinMax("ahk_id " hwnd) == -1
        return {ok: false}
    try WinGetClientPos(&clientX, &clientY, &clientW, &clientH, "ahk_id " hwnd)
    catch
        return {ok: false}
    if (ADBProvider == HABUMI_PROVIDER || ADBProvider == "Habuki") {
        if (ADBRefactorDisplayWidth <= 1 || ADBRefactorDisplayHeight <= 1)
            return {ok: false}
        return VisualizerFitAndroidDisplay(clientX, clientY, clientW, clientH,
            ADBRefactorDisplayWidth, ADBRefactorDisplayHeight)
    }
    if (ADBViewportRight <= ADBViewportLeft || ADBViewportBottom <= ADBViewportTop)
        return {ok: false}
    return {
        ok: true,
        x: clientX + ADBViewportLeft,
        y: clientY + ADBViewportTop,
        width: ADBViewportRight - ADBViewportLeft + 1,
        height: ADBViewportBottom - ADBViewportTop + 1
    }
}

SyncClickOverlayPosition() {
    global VisualizerOverlay, VisualizerOverlayX, VisualizerOverlayY
    global VisualizerOverlayW, VisualizerOverlayH

    if !IsObject(VisualizerOverlay)
        return
    geometry := GetVisualizerOverlayGeometry()
    if !geometry.ok {
        VisualizerOverlay.Hide()
        return
    }
    if (geometry.x != VisualizerOverlayX
        || geometry.y != VisualizerOverlayY
        || geometry.width != VisualizerOverlayW
        || geometry.height != VisualizerOverlayH) {
        RenderClickOverlay()
    } else {
        ; Restore a previously hidden overlay when the emulator is unminimized.
        VisualizerOverlay.Show("NA")
    }
}

ClearOverlayMarks() {
    global VisualizerOverlayMarks, VisualizerReadRegionKeys
    VisualizerOverlayMarks := []
    VisualizerReadRegionKeys := Map()
    RenderClickOverlay()
    UpdateVisualizerMarkCount()
}

AddVisualizerTapJitter(clientX, clientY) {
    global ADBRefactorDisplayWidth, ADBRefactorDisplayHeight
    nominal := TranslateClientPointToADB(clientX, clientY)
    bounds := VisualizerTapJitterBounds(
        nominal.x,
        nominal.y,
        ADBRefactorDisplayWidth,
        ADBRefactorDisplayHeight
    )
    AddVisualizerADBRectangle(
        bounds.left,
        bounds.top,
        bounds.right,
        bounds.bottom
    )
}

ResolveVisualizerShiftedADBPoint(clientX, clientY, adbShiftPixels) {
    return MainSpellTarget(clientX, clientY, adbShiftPixels)
}

AddVisualizerADBRectangle(left, top, right, bottom) {
    global VisualizerOverlayMarks
    global ADBRefactorDisplayWidth, ADBRefactorDisplayHeight

    if (ADBRefactorDisplayWidth <= 0 || ADBRefactorDisplayHeight <= 0)
        return
    VisualizerOverlayMarks.Push({
        kind: "rectangle",
        left: Max(0, Min(ADBRefactorDisplayWidth - 1, Round(left))),
        top: Max(0, Min(ADBRefactorDisplayHeight - 1, Round(top))),
        right: Max(0, Min(ADBRefactorDisplayWidth - 1, Round(right))),
        bottom: Max(0, Min(ADBRefactorDisplayHeight - 1, Round(bottom)))
    })
    RenderClickOverlay()
    UpdateVisualizerMarkCount()
}

AddVisualizerADBLine(startX, startY, endX, endY) {
    global VisualizerOverlayMarks
    global ADBRefactorDisplayWidth, ADBRefactorDisplayHeight

    if (ADBRefactorDisplayWidth <= 0 || ADBRefactorDisplayHeight <= 0)
        return
    VisualizerOverlayMarks.Push({
        kind: "line",
        startX: Max(0, Min(ADBRefactorDisplayWidth - 1, Round(startX))),
        startY: Max(0, Min(ADBRefactorDisplayHeight - 1, Round(startY))),
        endX: Max(0, Min(ADBRefactorDisplayWidth - 1, Round(endX))),
        endY: Max(0, Min(ADBRefactorDisplayHeight - 1, Round(endY)))
    })
    RenderClickOverlay()
    UpdateVisualizerMarkCount()
}

UpdateVisualizerMarkCount() {
    global VisualizerOverlayMarks, VisualizerMarkCountText
    if IsObject(VisualizerMarkCountText)
        VisualizerMarkCountText.Value := "Visible marks: " VisualizerOverlayMarks.Length
}

VisualizerADBToOverlayPoint(adbX, adbY) {
    global ADBRefactorDisplayWidth, ADBRefactorDisplayHeight
    geometry := GetVisualizerOverlayGeometry()
    return {
        x: Round(Max(0, Min(ADBRefactorDisplayWidth - 1, adbX))
            * (geometry.width - 1) / (ADBRefactorDisplayWidth - 1)),
        y: Round(Max(0, Min(ADBRefactorDisplayHeight - 1, adbY))
            * (geometry.height - 1) / (ADBRefactorDisplayHeight - 1))
    }
}

RenderClickOverlay() {
    global VisualizerOverlay, VisualizerOverlayHwnd, VisualizerOverlayMarks
    global VisualizerOverlayX, VisualizerOverlayY, VisualizerOverlayW, VisualizerOverlayH
    global VisualizerOverlayGraphics, VisualizerOverlayDC

    if !IsObject(VisualizerOverlay)
        return
    geometry := GetVisualizerOverlayGeometry()
    if !geometry.ok {
        VisualizerOverlay.Hide()
        return
    }

    EnsureClickOverlaySurface(geometry.width, geometry.height)
    DllCall("gdiplus\GdipGraphicsClear", "ptr", VisualizerOverlayGraphics, "uint", 0x00000000)

    tapBrush := 0
    gesturePen := 0
    readPen := 0, eyeBackground := 0, eyePupil := 0
    ; Tap jitter regions are opaque, solid colored rectangles. Gesture paths
    ; remain exactly one pixel wide.
    DllCall("gdiplus\GdipCreateSolidFill", "uint", 0xFFFF2D55, "ptr*", &tapBrush)
    DllCall("gdiplus\GdipCreatePen1", "uint", 0xE600E5FF, "float", 1.0, "int", 2, "ptr*", &gesturePen)
    DllCall("gdiplus\GdipCreatePen1", "uint", 0xFFFFD84D, "float", 2.0, "int", 2, "ptr*", &readPen)
    DllCall("gdiplus\GdipCreateSolidFill", "uint", 0xF0202020, "ptr*", &eyeBackground)
    DllCall("gdiplus\GdipCreateSolidFill", "uint", 0xFFFFD84D, "ptr*", &eyePupil)
    try {
        for mark in VisualizerOverlayMarks {
            if (mark.kind == "rectangle") {
                topLeft := VisualizerADBToOverlayPoint(mark.left, mark.top)
                bottomRight := VisualizerADBToOverlayPoint(mark.right, mark.bottom)
                DllCall(
                    "gdiplus\GdipFillRectangle",
                    "ptr", VisualizerOverlayGraphics,
                    "ptr", tapBrush,
                    "float", topLeft.x,
                    "float", topLeft.y,
                    "float", Max(1, bottomRight.x - topLeft.x + 1),
                    "float", Max(1, bottomRight.y - topLeft.y + 1)
                )
            } else if (mark.kind == "read") {
                topLeft := VisualizerADBToOverlayPoint(mark.left, mark.top)
                bottomRight := VisualizerADBToOverlayPoint(mark.right, mark.bottom)
                DllCall("gdiplus\GdipDrawRectangle", "ptr", VisualizerOverlayGraphics, "ptr", readPen,
                    "float", topLeft.x, "float", topLeft.y,
                    "float", Max(1, bottomRight.x - topLeft.x), "float", Max(1, bottomRight.y - topLeft.y))
                eyeX := Max(1, Min(geometry.width - 30, bottomRight.x - 28))
                eyeY := Max(1, Min(geometry.height - 20, topLeft.y - 20))
                DrawVisualizerEye(VisualizerOverlayGraphics, eyeX, eyeY, readPen, eyeBackground, eyePupil)
            } else {
                startPoint := VisualizerADBToOverlayPoint(mark.startX, mark.startY)
                endPoint := VisualizerADBToOverlayPoint(mark.endX, mark.endY)
                DllCall(
                    "gdiplus\GdipDrawLine",
                    "ptr", VisualizerOverlayGraphics,
                    "ptr", gesturePen,
                    "float", startPoint.x,
                    "float", startPoint.y,
                    "float", endPoint.x,
                    "float", endPoint.y
                )
            }
        }
    } finally {
        if tapBrush
            DllCall("gdiplus\GdipDeleteBrush", "ptr", tapBrush)
        if gesturePen
            DllCall("gdiplus\GdipDeletePen", "ptr", gesturePen)
        if readPen
            DllCall("gdiplus\GdipDeletePen", "ptr", readPen)
        if eyeBackground
            DllCall("gdiplus\GdipDeleteBrush", "ptr", eyeBackground)
        if eyePupil
            DllCall("gdiplus\GdipDeleteBrush", "ptr", eyePupil)
    }

    destination := Buffer(8, 0)
    NumPut("int", geometry.x, destination, 0)
    NumPut("int", geometry.y, destination, 4)
    size := Buffer(8, 0)
    NumPut("int", geometry.width, size, 0)
    NumPut("int", geometry.height, size, 4)
    source := Buffer(8, 0)
    blend := Buffer(4, 0)
    NumPut("uchar", 255, blend, 2)
    NumPut("uchar", 1, blend, 3)
    DllCall(
        "user32\UpdateLayeredWindow",
        "ptr", VisualizerOverlayHwnd,
        "ptr", 0,
        "ptr", destination.Ptr,
        "ptr", size.Ptr,
        "ptr", VisualizerOverlayDC,
        "ptr", source.Ptr,
        "uint", 0,
        "ptr", blend.Ptr,
        "uint", 2
    )
    VisualizerOverlayX := geometry.x
    VisualizerOverlayY := geometry.y
    VisualizerOverlayW := geometry.width
    VisualizerOverlayH := geometry.height
    VisualizerOverlay.Show("NA")
}

EnsureClickOverlaySurface(width, height) {
    global VisualizerOverlayBitmap, VisualizerOverlayOldBitmap
    global VisualizerOverlayDC, VisualizerOverlayGraphics, VisualizerOverlayBits
    global VisualizerOverlayW, VisualizerOverlayH

    if (VisualizerOverlayDC && width == VisualizerOverlayW && height == VisualizerOverlayH)
        return
    DestroyClickOverlaySurface()
    InitGDIPlus()

    screenDC := DllCall("user32\GetDC", "ptr", 0, "ptr")
    VisualizerOverlayDC := DllCall("gdi32\CreateCompatibleDC", "ptr", screenDC, "ptr")
    bitmapInfo := Buffer(40, 0)
    NumPut("uint", 40, bitmapInfo, 0)
    NumPut("int", width, bitmapInfo, 4)
    NumPut("int", -height, bitmapInfo, 8)
    NumPut("ushort", 1, bitmapInfo, 12)
    NumPut("ushort", 32, bitmapInfo, 14)
    VisualizerOverlayBitmap := DllCall(
        "gdi32\CreateDIBSection",
        "ptr", screenDC,
        "ptr", bitmapInfo.Ptr,
        "uint", 0,
        "ptr*", &VisualizerOverlayBits,
        "ptr", 0,
        "uint", 0,
        "ptr"
    )
    DllCall("user32\ReleaseDC", "ptr", 0, "ptr", screenDC)
    if !VisualizerOverlayDC || !VisualizerOverlayBitmap
        throw Error("Could not allocate the click visualizer overlay surface.")
    VisualizerOverlayOldBitmap := DllCall(
        "gdi32\SelectObject",
        "ptr", VisualizerOverlayDC,
        "ptr", VisualizerOverlayBitmap,
        "ptr"
    )
    if DllCall(
        "gdiplus\GdipCreateFromHDC",
        "ptr", VisualizerOverlayDC,
        "ptr*", &VisualizerOverlayGraphics
    ) != 0
        throw Error("Could not initialize GDI+ for the click visualizer overlay.")
    VisualizerOverlayW := width
    VisualizerOverlayH := height
}

DestroyClickOverlaySurface() {
    global VisualizerOverlayBitmap, VisualizerOverlayOldBitmap
    global VisualizerOverlayDC, VisualizerOverlayGraphics, VisualizerOverlayBits

    if VisualizerOverlayGraphics
        DllCall("gdiplus\GdipDeleteGraphics", "ptr", VisualizerOverlayGraphics)
    VisualizerOverlayGraphics := 0
    if VisualizerOverlayDC && VisualizerOverlayOldBitmap
        DllCall("gdi32\SelectObject", "ptr", VisualizerOverlayDC, "ptr", VisualizerOverlayOldBitmap)
    if VisualizerOverlayBitmap
        DllCall("gdi32\DeleteObject", "ptr", VisualizerOverlayBitmap)
    if VisualizerOverlayDC
        DllCall("gdi32\DeleteDC", "ptr", VisualizerOverlayDC)
    VisualizerOverlayBitmap := 0
    VisualizerOverlayOldBitmap := 0
    VisualizerOverlayDC := 0
    VisualizerOverlayBits := 0
}

ShutdownClickVisualizer(exitReason, exitCode) {
    SetTimer(SyncClickOverlayPosition, 0)
    DestroyClickOverlaySurface()
}

CreateGUI() {
    global MyGui, EditWindow, EditBattleLoad, EditButtonDelta, EditDeployDelta
    global EditMinGold, EditMinElixir, CheckLootSearch, CheckWallUpgrade, TextCollectorCount
    global LogEdit, StatusText, StartBtn, PauseBtn, CalibrationText, EditBBClickCount
    global EditTroop1Count, EditTroop2Count, EditTroop3Count, DDHours, DDMinutes
    global EditADBProvider, EditBlueStacksSerial, ADBStatusText
    global ADBProvider, BlueStacksSerial, GPGDE_PROVIDER, BLUESTACKS_PROVIDER

    MyGui := Gui("+Resize +MinSize380x470", "CoC Bot Controller")
    ; Tab control
    Tab := MyGui.Add("Tab3", "w360 h440", ["Control", "Calibration", "Farming", "Settings", "ADB"])
    ; --- TAB 1: Control ---
    Tab.UseTab(1)
    MyGui.Add("Text", "x20 y50 w120 h20", "Target Window Title:")
    EditWindow := MyGui.Add("Edit", "x140 y48 w200 h20", TargetWindowTitle)
    StatusText := MyGui.Add("Text", "x20 y80 w320 h30 +Center", "STATUS: IDLE")
    StatusText.SetFont("s12 bold", "Segoe UI")
    StartBtn := MyGui.Add("Button", "x20 y120 w150 h40", "Start Bot (Ctrl+Shift+F1)")
    StartBtn.OnEvent("Click", (*) => SetTimer(UnifiedStart, -10))
    PauseBtn := MyGui.Add("Button", "x190 y120 w150 h40", "Pause Bot (Ctrl+Shift+F2)")
    PauseBtn.OnEvent("Click", (*) => PauseBot())
    PauseBtn.Enabled := false
    MyGui.Add("GroupBox", "x20 y170 w320 h195", "Activity Log")
    LogEdit := MyGui.Add("Edit", "x30 y190 w300 h165 +ReadOnly +Multi +WantReturn", "")
    MyGui.Add("GroupBox", "x20 y375 w320 h65", "Auto-Stop Timer")
    MyGui.Add("Text", "x35 y398 w135 h20", "Stop Bot After (H : M):")
    hoursOpts := ["0"]
    Loop 24 {
        hoursOpts.Push(String(A_Index))
    }
    minsOpts := ["0"]
    Loop 59 {
        minsOpts.Push(String(A_Index))
    }
    DDHours := MyGui.Add("DropDownList", "x175 y395 w60 Choose1", hoursOpts)
    MyGui.Add("Text", "x240 y398 w10 h20 +Center", ":")
    DDMinutes := MyGui.Add("DropDownList", "x255 y395 w60 Choose1", minsOpts)

    ; --- TAB 2: Calibration ---
    Tab.UseTab(2)
    MyGui.Add("Text", "x20 y35 w320 h40", "Click a button below or use its shortcut to calibrate coordinates relative to the game window.")
    CalibStartBtn := MyGui.Add("Button", "x20 y75 w150 h35", "Main Calib (Ctrl+Shift+Alt+F1)")
    CalibStartBtn.OnEvent("Click", (*) => StartCalibration())
    CalibBBBtn := MyGui.Add("Button", "x180 y75 w150 h35", "BB Calib (Ctrl+Shift+Alt+F2)")
    CalibBBBtn.OnEvent("Click", (*) => StartBBCalibration())
    CalibrationText := MyGui.Add("Text", "x20 y120 w320 h100 +Border", "Calibration is inactive.`n`nClick a start button to begin.")
    CalibrationText.SetFont("s10", "Segoe UI")
    guideText := MyGui.Add("Text", "x20 y230 w320 h195", "Hover each target and press SPACE.`n`nMain Village (30 steps)`n1-6. Viewport, village and resource bars`n7-8. Builder and laboratory`n9-14. Wall controls and confirmation`n15-20. Attack and loot`n21-28. Deployment lines`n29-30. Return Home and collectors`n`nBuilder Base (13 steps)`n1-5. Attack, Find Match and stars`n6-13. Deployment lines")
    WallStepGuide.Bind(MyGui, guideText, "x20 y230 w320 h145")
    ; --- TAB 3: Farming ---
    Tab.UseTab(3)
    MyGui.Add("GroupBox", "x20 y40 w320 h135", "Multiplayer Loot Search")
    CheckLootSearch := MyGui.Add("Checkbox", "x35 y65 w250 h20", "Enable Auto Loot Search")
    CheckLootSearch.Value := EnableLootSearch
    MyGui.Add("Text", "x35 y95 w150 h20", "Minimum Gold Limit:")
    EditMinGold := MyGui.Add("Edit", "x190 y93 w130 h20 Number", String(MinGold))
    MyGui.Add("Text", "x35 y125 w150 h20", "Minimum Elixir Limit:")
    EditMinElixir := MyGui.Add("Edit", "x190 y123 w130 h20 Number", String(MinElixir))
    MyGui.Add("GroupBox", "x20 y185 w320 h150", "Auto Wall Upgrader")
    CheckWallUpgrade := MyGui.Add("Checkbox", "x35 y210 w280 h20", "Enable Auto Wall Upgrade")
    CheckWallUpgrade.Value := EnableWallUpgrade
    MyGui.Add("Text", "x35 y240 w290 h80 +Wrap", "Upgrades cheapest walls dynamically. Before starting the upgrade sequence, it reads the pixel color at your calibrated Storage Bar Threshold points. Wall upgrading is only triggered if the bars have reached the yellow/pink color at those positions.")
    MyGui.Add("GroupBox", "x20 y345 w320 h60", "Resource Collection")
    MyGui.Add("Text", "x35 y370 w180 h20", "Calibrated Collectors:")
    TextCollectorCount := MyGui.Add("Text", "x220 y370 w80 h20", String(CollectorCoords.Length))
    TextCollectorCount.SetFont("bold")
    ; --- TAB 4: Settings ---
    Tab.UseTab(4)
    MyGui.Add("GroupBox", "x20 y45 w320 h70", "Delays (milliseconds)")
    MyGui.Add("Text", "x35 y70 w180 h20", "Battle Load Delay:")
    EditBattleLoad := MyGui.Add("Edit", "x220 y68 w100 h20 Number", String(BattleLoadDelay))
    MyGui.Add("GroupBox", "x20 y120 w320 h60", "Builder Base Settings")
    MyGui.Add("Text", "x35 y145 w180 h20", "Clicks per Troop Slot:")
    EditBBClickCount := MyGui.Add("Edit", "x220 y143 w100 h20 Number", String(BBClickCount))
    MyGui.Add("GroupBox", "x20 y185 w320 h90", "Randomization Offsets (pixels)")
    MyGui.Add("Text", "x35 y210 w180 h20", "Button Click Delta (+/-):")
    EditButtonDelta := MyGui.Add("Edit", "x220 y208 w100 h20 Number", String(ButtonDelta))
    MyGui.Add("Text", "x35 y240 w180 h20", "Troop Deploy Delta (+/-):")
    EditDeployDelta := MyGui.Add("Edit", "x220 y238 w100 h20 Number", String(DeployDelta))
    MyGui.Add("GroupBox", "x20 y280 w320 h80", "Troop Deployment Clicks")
    MyGui.Add("Text", "x35 y305 w60 h20", "Troop 1:")
    EditTroop1Count := MyGui.Add("Edit", "x95 y303 w45 h20 Number", String(Troop1Count))
    MyGui.Add("Text", "x150 y305 w60 h20", "Troop 2:")
    EditTroop2Count := MyGui.Add("Edit", "x210 y303 w45 h20 Number", String(Troop2Count))
    MyGui.Add("Text", "x35 y335 w60 h20", "Troop 3:")
    EditTroop3Count := MyGui.Add("Edit", "x95 y333 w45 h20 Number", String(Troop3Count))
    ; --- TAB 5: ADB ---
    Tab.UseTab(5)
    MyGui.Add("GroupBox", "x20 y45 w320 h150", "Single Emulator Target")
    MyGui.Add("Text", "x35 y70 w120 h20", "Emulator:")
    providerChoice := ADBProvider == BLUESTACKS_PROVIDER ? 3 : (ADBProvider == GPGDE_PROVIDER ? 2 : 1)
    EditADBProvider := MyGui.Add("DropDownList", "x35 y92 w290 Choose" providerChoice, [HABUMI_PROVIDER, GPGDE_PROVIDER, BLUESTACKS_PROVIDER])
    MyGui.Add("Text", "x35 y127 w120 h20", "Target serial:")
    currentSerial := (ADBProvider == HABUMI_PROVIDER || ADBProvider == "Habuki") ? HabumiSerial : (ADBProvider == GPGDE_PROVIDER ? GPGDE_SERIAL : BlueStacksSerial)
    EditBlueStacksSerial := MyGui.Add("Edit", "x155 y125 w170 h22", currentSerial)
    EditADBProvider.OnEvent("Change", OnADBProviderChanged)
    TestADBBtn := MyGui.Add("Button", "x35 y158 w135 h28", "Test Connection")
    TestADBBtn.OnEvent("Click", TestADBConnection)
    MyGui.Add("GroupBox", "x20 y210 w320 h120", "Status")
    ADBStatusText := MyGui.Add("Text", "x35 y235 w290 h75 +Wrap", "Not tested. Habumi uses 127.0.0.1:15555. GPGDE uses localhost:6520. BlueStacks uses its configured local port.")
    MyGui.Add("Text", "x20 y350 w320 h60 +Wrap", "One emulator is controlled at a time. Multi-instance and simultaneous control are not supported yet.")
    OnADBProviderChanged()
    SetupSettingsAutoSave()
    MyGui.OnEvent("Close", (*) => ExitApp())
    MyGui.Show("w380 h470")
    SetTimer(CheckBotAPI, 250)
}

CheckBotAPI() {
    global IsRunning, IsBBRunning, IsStarting, StatusText, SessionCompletedAttacks
    global AttackBtnX, AttackBtnY, FindMatchBtnX, FindMatchBtnY, AttackStartBtnX, AttackStartBtnY
    static lastStateTick := 0
    now := A_TickCount

    ; Periodically update bot_state.json every 500ms
    if (now - lastStateTick >= 500) {
        lastStateTick := now
        try {
            if !DirExist(A_ScriptDir "\scratch")
                DirCreate(A_ScriptDir "\scratch")
            st := StatusText ? StatusText.Value : "Unknown"
            json := '{"isRunning":' (IsRunning ? "true" : "false") ',"isBBRunning":' (IsBBRunning ? "true" : "false") ',"isStarting":' (IsStarting ? "true" : "false") ',"status":"' st '","completedAttacks":' SessionCompletedAttacks '}'
            try FileDelete(A_ScriptDir "\scratch\bot_state.json.tmp")
            FileAppend(json, A_ScriptDir "\scratch\bot_state.json.tmp", "UTF-8")
            FileMove(A_ScriptDir "\scratch\bot_state.json.tmp", A_ScriptDir "\scratch\bot_state.json", true)
        }
    }

    ; Check for incoming command file
    cmdFile := A_ScriptDir "\scratch\bot_cmd.txt"
    if FileExist(cmdFile) {
        cmd := ""
        try {
            cmd := Trim(FileRead(cmdFile, "UTF-8"), " `t`r`n")
            FileDelete(cmdFile)
        }
        if (cmd != "") {
            LogMessage("API Command received: " cmd)
            result := "ok"
            try {
                if (cmd = "START") {
                    UnifiedStart()
                } else if (cmd = "PAUSE") {
                    PauseBot()
                } else if (cmd = "CLEAR_TAP") {
                    FlowClearTap()
                } else if (cmd = "RESET_VIEWPORT") {
                    ResetViewport()
                } else if (cmd = "DETECT_VILLAGE") {
                    v := DetectVillageFromADBFrame(CaptureADBFrame(true))
                    LogMessage("API detect_village result: " v)
                    result := v
                } else if (cmd = "TAP_ATTACK") {
                    RunADBTapAt(AttackBtnX, AttackBtnY, 80)
                } else if (cmd = "TAP_FIND_MATCH") {
                    RunADBTapAt(FindMatchBtnX, FindMatchBtnY, 400)
                } else if (cmd = "TAP_ATTACK_START") {
                    RunADBTapAt(AttackStartBtnX, AttackStartBtnY, 500)
                } else if SubStr(cmd, 1, 12) = "SELECT_SLOT " {
                    slotKey := Trim(SubStr(cmd, 13))
                    SelectBattleSlot(slotKey)
                } else if (cmd = "EXIT") {
                    ExitApp()
                } else {
                    result := "unknown command: " cmd
                }
            } catch as err {
                result := "error: " err.Message
                LogMessage("API Command error: " err.Message)
            }
            try {
                resp := '{"command":"' cmd '","result":"' result '","time":' A_TickCount '}'
                try FileDelete(A_ScriptDir "\scratch\bot_cmd_result.json")
                FileAppend(resp, A_ScriptDir "\scratch\bot_cmd_result.json", "UTF-8")
            }
        }
    }
}
PruneRefactorDiagnosticImages() {
    static lastPruneTick := 0

    if (lastPruneTick != 0 && A_TickCount - lastPruneTick < 900000)
        return
    lastPruneTick := A_TickCount
    cutoff := DateAdd(A_Now, -30, "Minutes")
    Loop Files, A_Temp "\coc_refactor_*.png", "F" {
        if (A_LoopFileTimeModified < cutoff)
            try FileDelete(A_LoopFileFullPath)
    }
}

SanitizeLogMessage(message) {
    safeMessage := String(message)
    safeMessage := StrReplace(safeMessage, A_ScriptDir, "<workspace>")
    safeMessage := StrReplace(safeMessage, A_Temp, "<temp>")
    return RegExReplace(safeMessage, "i)[A-Z]:\\Users\\[^`r`n]+", "<user-path>")
}

LogMessage(message) {
    global LogEdit
    message := SanitizeLogMessage(message)
    timeStr := FormatTime(, "HH:mm:ss")
    newLine := "[" timeStr "] " message "`r`n"

    try {
        if !DirExist(A_ScriptDir "\scratch")
            DirCreate(A_ScriptDir "\scratch")
        FileAppend(newLine, A_ScriptDir "\scratch\bot_activity.log", "UTF-8")
    }

    if !LogEdit
        return

    totalLines := SendMessage(0x00BA, 0, 0, LogEdit) ; EM_GETLINECOUNT
    firstVisibleLine := SendMessage(0x00CE, 0, 0, LogEdit) ; EM_GETFIRSTVISIBLELINE
    wasAtBottom := (totalLines <= 1 || (totalLines - firstVisibleLine <= 14))

    currentText := LogEdit.Value
    lines := StrSplit(currentText, "`n")
    if lines.Length > 100 {
        newText := ""
        Loop 90 {
            newText .= lines[lines.Length - 90 + A_Index] "`n"
        }
        currentText := newText
    }
    LogEdit.Value := currentText . newLine

    if wasAtBottom {
        SendMessage(0x0115, 7, 0, LogEdit) ; SB_BOTTOM
    } else {
        SendMessage(0x00B6, 0, firstVisibleLine, LogEdit) ; EM_LINESCROLL
    }
}
ApplyAndSaveSettings() {
    global TargetWindowTitle, BattleLoadDelay, ButtonDelta, DeployDelta
    global MinGold, MinElixir, EnableLootSearch, EnableWallUpgrade, UpgradeConfirmX, UpgradeConfirmY
    global Troop1Count, Troop2Count, Troop3Count, BBClickCount
    global EditWindow, EditBattleLoad, EditButtonDelta, EditDeployDelta
    global EditMinGold, EditMinElixir, CheckLootSearch, CheckWallUpgrade
    global EditTroop1Count, EditTroop2Count, EditTroop3Count, EditBBClickCount
    global EditADBProvider, EditBlueStacksSerial
    ApplyADBTarget(EditADBProvider.Text, EditBlueStacksSerial.Value)
    TargetWindowTitle := EditWindow.Value
    BBClickCount := Integer(EditBBClickCount.Value)
    BattleLoadDelay := Integer(EditBattleLoad.Value)
    ButtonDelta := Integer(EditButtonDelta.Value)
    DeployDelta := Integer(EditDeployDelta.Value)
    MinGold := Integer(EditMinGold.Value)
    MinElixir := Integer(EditMinElixir.Value)
    EnableLootSearch := CheckLootSearch.Value
    EnableWallUpgrade := CheckWallUpgrade.Value
    Troop1Count := Integer(EditTroop1Count.Value)
    Troop2Count := Integer(EditTroop2Count.Value)
    Troop3Count := Integer(EditTroop3Count.Value)
    SaveConfig()
    LogMessage("Settings applied and saved automatically.")
}

OnADBProviderChanged(*) {
    global EditADBProvider, EditBlueStacksSerial, EditWindow
    global GPGDE_PROVIDER, BLUESTACKS_PROVIDER, HABUMI_PROVIDER
    global GPGDE_SERIAL, BlueStacksSerial, HabumiSerial
    if !EditADBProvider
        return
    provider := EditADBProvider.Text
    if (provider == GPGDE_PROVIDER) {
        EditBlueStacksSerial.Enabled := false
        EditBlueStacksSerial.Value := GPGDE_SERIAL
        if (EditWindow && EditWindow.Value == "Android")
            EditWindow.Value := "Clash of Clans"
    } else if (provider == HABUMI_PROVIDER || provider == "Habuki") {
        EditBlueStacksSerial.Enabled := true
        EditBlueStacksSerial.Value := HabumiSerial
        if (EditWindow && EditWindow.Value == "Clash of Clans")
            EditWindow.Value := "Android"
    } else {
        EditBlueStacksSerial.Enabled := true
        EditBlueStacksSerial.Value := BlueStacksSerial
        if (EditWindow && EditWindow.Value == "Android")
            EditWindow.Value := "Clash of Clans"
    }
}

TestADBConnection(*) {
    global EditADBProvider, EditBlueStacksSerial, ADBStatusText
    global ADBConnectionSerial, ADBHelperSerial, ADBDisplaySerial
    try {
        newProvider := EditADBProvider.Text
        ApplyADBTarget(newProvider, EditBlueStacksSerial.Value)
        ADBConnectionSerial := ""
        ADBHelperSerial := ""
        ADBDisplaySerial := ""
        ADBStatusText.Value := "Testing connection..."
        result := EnsureADBConnection(true)
        if !result.Ok
            throw Error(result.Message)
        SaveConfig()
        if IsClashForeground(result.Serial)
            ADBStatusText.Value := "Connected to " result.Serial " (" newProvider "). Clash of Clans is ready."
        else
            ADBStatusText.Value := "Connected to " result.Serial ", but Clash of Clans is not the foreground Android app."
    } catch as err {
        ADBStatusText.Value := "Connection failed: " err.Message
    }
}
; ==============================================================================
; STATE CONTROL ACTIONS
; ==============================================================================
StartBot() {
    global IsRunning, StatusText, StartBtn, PauseBtn, DDHours, DDMinutes, TimerDurationMs, TimerStartTick

    if IsRunning {
        LogMessage("Bot is already running!")
        return
    }
    adbReady := EnsureADBConnection()
    if !adbReady.Ok {
        MsgBox(adbReady.Message, "ADB Error", "Iconx")
        return
    }
    if !IsClashForeground(adbReady.Serial) {
        MsgBox("Clash of Clans is not the foreground Android app on the selected ADB device.", "ADB Error", "Iconx")
        return
    }
    IsRunning := true
    hrs := Integer(DDHours.Text)
    mins := Integer(DDMinutes.Text)
    TimerDurationMs := (hrs * 3600 + mins * 60) * 1000

    TimerStartTick := A_TickCount
    if (TimerDurationMs > 0) {
        LogMessage(Format("Auto-Stop Timer set for {}h {}m.", hrs, mins))
    } else {
        LogMessage("Auto-Stop Timer set to 0h 0m (Running indefinitely).")
    }
    StatusText.Text := "STATUS: RUNNING"
    StatusText.SetFont("cGreen")
    StartBtn.Enabled := false
    PauseBtn.Enabled := true
    LogMessage("Bot loop started.")
    SetTimer(StartBotLoop, -10) ; Start asynchronously

}
PauseBot() {
    global IsRunning, IsBBRunning, IsStarting, StatusText, StartBtn, PauseBtn
    wasActive := IsRunning || IsBBRunning || IsStarting || InactivityRecovery.SessionActive || InactivityRecovery.PendingRestart
    BotRunGuard.Cancelled := true
    BotRunGuard.ReloadRequested := false
    InactivityRecovery.Disarm()
    SetTimer(StartBotLoop, 0)
    SetTimer(RunBuilderBaseLoop, 0)
    StopHabumiWatchdog()
    SetTimer(UnifiedStart, 0)
    if !wasActive {
        LogMessage("Bot is not running.")
        return
    }
    IsStarting := false
    IsRunning := false
    IsBBRunning := false
    StatusText.Text := "STATUS: PAUSED"
    StatusText.SetFont("cFF9900")
    StartBtn.Enabled := true
    PauseBtn.Enabled := false
    LogMessage("Bot loop paused.")
}
; ==============================================================================
; INTERACTIVE CALIBRATION STATE MACHINE
; ==============================================================================
StartCalibration() {
    global IsCalibrating, CalibStep, TargetWindowTitle
    if IsCalibrating {
        CancelCalibration()
        return
    }
    targetHwnd := FindTargetWindow()
    if !targetHwnd {
        MsgBox("Game window '" TargetWindowTitle "' must be open before calibrating.", "Calibration Error", "Iconx")
        return
    }
    WinActivate(targetHwnd)
    try {
        display := GetADBDisplaySize()
        LogMessage(Format("ADB display detected at {}x{}. Main Calibration will now capture the Android viewport.",
            display.width, display.height))
    } catch as err {
        MsgBox("ADB display size could not be read: " err.Message, "Calibration Error", "Iconx")
        return
    }
    IsCalibrating := true
    CalibStep := 1
    LogMessage("Calibration started with the game window foregrounded once.")
    UpdateCalibrationUI()
}
CancelCalibration() {
    global IsCalibrating, CalibStep, CalibrationText, IsWaitingForReset
    WallStepGuide.Show(false)
    IsCalibrating := false
    CalibStep := 0
    IsWaitingForReset := false
    SetTimer(RunCollectorReset, 0)
    SetTimer(RunSidesReset, 0)
    CalibrationText.Value := "Calibration cancelled.`n`nClick start to try again."
    LogMessage("Calibration cancelled.")
    ToolTip()
}
StartBBCalibration() {
    global IsCalibrating, IsBBCalibrating, BBCalibStep, TargetWindowTitle
    global ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom
    global ADBViewportClientWidth, ADBViewportClientHeight
    if IsCalibrating {
        MsgBox("Finish or cancel main calibration first.", "Calibration Error", "Iconx")
        return
    }
    if IsBBCalibrating {
        CancelBBCalibration()
        return
    }
    targetHwnd := FindTargetWindow()
    if !targetHwnd {
        MsgBox("Game window '" TargetWindowTitle "' must be open before calibrating.", "Calibration Error", "Iconx")
        return
    }
    WinActivate(targetHwnd)
    viewportState := ValidateADBViewportRuntime()
    if !viewportState.Ok {
        MsgBox(viewportState.Message, "Builder Base Calibration Error", "Iconx")
        return
    }
    WinGetClientPos ,, &curW, &curH, targetHwnd
    if (ADBViewportClientWidth > 0 && ADBViewportClientHeight > 0
        && (curW != ADBViewportClientWidth || curH != ADBViewportClientHeight)) {
        MsgBox(Format("Window client size ({}x{}) differs from Main Calibration ({}x{}). Resize the window to match or re-run Main Calibration first.",
            curW, curH, ADBViewportClientWidth, ADBViewportClientHeight), "Builder Base Calibration Error", "Iconx")
        return
    }
    try {
        display := GetADBDisplaySize()
        LogMessage(Format("BB calibration mapping: viewport ({}, {})-({}, {}) -> Android {}x{}.",
            ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom,
            display.width, display.height))
    } catch as err {
        MsgBox("ADB display size could not be read: " err.Message, "Calibration Error", "Iconx")
        return
    }
    IsBBCalibrating := true
    BBCalibStep := 1
    LogMessage("Builder Base Calibration started with the game window foregrounded once.")
    UpdateBBCalibrationUI()
}
CancelBBCalibration() {
    global IsBBCalibrating, BBCalibStep, CalibrationText
    IsBBCalibrating := false
    BBCalibStep := 0
    CalibrationText.Value := "BB Calibration cancelled.`n`nClick start to try again."
    LogMessage("BB Calibration cancelled.")
    ToolTip()
}
UpdateBBCalibrationUI() {
    global BBCalibStep, CalibrationText
    instructions := ""
    switch BBCalibStep {
        case 1:
            instructions := "Step 1/13: Builder Base Attack Button`n`nHover mouse over the 'Attack!' button in Builder Base and press SPACE."
        case 2:
            instructions := "Step 2/13: Builder Base Find Match Button`n`nHover mouse over the 'Find a Match!' button and press SPACE."
        case 3:
            instructions := "Step 3/13: Star 1 Center (Overall Damage Screen)`n`nDuring battle, hover over the first star under Overall Damage and press SPACE. Empty stars work too."
        case 4:
            instructions := "Step 4/13: Star 2 Center`n`nHover mouse exactly over the center of the second star and press SPACE."
        case 5:
            instructions := "Step 5/13: Star 3 Center`n`nHover mouse exactly over the center of the third star and press SPACE."
        case 6:
            instructions := "Step 6/13: BB Side 1 (Bottom-Right) Start`n`nZoom all the way out, then hover over the start of the bottom-right deployment line and press SPACE."
        case 7:
            instructions := "Step 7/13: BB Side 1 (Bottom-Right) End`n`nHover mouse over ending point of bottom-right deployment line and press SPACE."
        case 8:
            instructions := "Step 8/13: BB Side 2 (Bottom-Left) Start`n`nHover mouse over starting point of bottom-left deployment line and press SPACE."
        case 9:
            instructions := "Step 9/13: BB Side 2 (Bottom-Left) End`n`nHover mouse over ending point of bottom-left deployment line and press SPACE."
        case 10:
            instructions := "Step 10/13: BB Side 3 (Top-Left) Start`n`nHover mouse over starting point of top-left deployment line and press SPACE."
        case 11:
            instructions := "Step 11/13: BB Side 3 (Top-Left) End`n`nHover mouse over ending point of top-left deployment line and press SPACE."
        case 12:
            instructions := "Step 12/13: BB Side 4 (Top-Right) Start`n`nHover mouse over starting point of top-right deployment line and press SPACE."
        case 13:
            instructions := "Step 13/13: BB Side 4 (Top-Right) End`n`nHover mouse over ending point of top-right deployment line and press SPACE.`n`nPress ENTER to finish and save."
    }
    CalibrationText.Value := instructions
    if (instructions != "") {
        ToolTip(instructions "`n`nPress ESC to cancel.")
    }
}
FinishBBCalibration() {
    global IsBBCalibrating, BBCalibStep, CalibrationText
    global ADBBBCalibrationVersion, ADB_COORDINATE_VERSION, BBSides
    IsBBCalibrating := false
    BBCalibStep := 0
    ADBBBCalibrationVersion := ADB_COORDINATE_VERSION
    SaveConfig()
    CalibrationProfiles.Save()
    CalibrationText.Value := "Builder Base Calibration complete and saved!"
    LogMessage("Builder Base Calibration finished successfully.")
    ToolTip("Calibration saved!")
    SetTimer () => ToolTip(), -3000
}
RunCollectorReset() {
    global CalibStep, IsCalibrating, IsWaitingForReset, CollectorCoords, CalibrationText
    if !IsCalibrating || CalibStep != 30 || IsWaitingForReset != true
        return
    ; Space and the automatic timer can race while ADB is zooming.
    SetTimer(RunCollectorReset, 0)
    IsWaitingForReset := "resetting"
    try {
        ResetViewport()
    }
    if !IsCalibrating || CalibStep != 30
        return
    IsWaitingForReset := false
    instructions := "Step 30/30: Resource Collectors (Home Screen)`n`nHover over a Gold Mine, Elixir Collector, or DE Drill and press SPACE to record.`n`nCurrently added: " CollectorCoords.Length "`n`nPlease don't move the screen.`n`nPress ENTER to finish and save."
    CalibrationText.Value := instructions
    ToolTip(instructions "`n`nPress ESC to cancel.")
}
RunSidesReset() {
    global CalibStep, IsCalibrating, IsWaitingForReset, CalibrationText
    if !IsCalibrating || CalibStep != 21 || IsWaitingForReset != true
        return
    ; Space and the automatic timer can race while ADB is zooming.
    SetTimer(RunSidesReset, 0)
    IsWaitingForReset := "resetting"
    try {
        ResetViewport()
    }
    if !IsCalibrating || CalibStep != 21
        return
    IsWaitingForReset := false
    instructions := "Step 21/30: Side 1 (Bottom-Right) Start Point`n`nHover mouse over the starting point of the Bottom-Right deployment line and press SPACE.`n`nKeep both endpoints and the entire straight line outside the red no-deploy area, with at least 10 ADB pixels of clearance."
    CalibrationText.Value := instructions
    ToolTip(instructions "`n`nPress ESC to cancel.")
}
UpdateCalibrationUI() {
    global CalibStep, CalibrationText, CollectorCoords, IsWaitingForReset
    WallStepGuide.Show(CalibStep == 9)
    instructions := ""
    switch CalibStep {
        case 1:
            instructions := "Step 1/30: Android Viewport Top-Left`n`nHide the BlueStacks sidebar if applicable. Hover over the first visible pixel at the TOP-LEFT of the Android game picture, excluding emulator bars and black borders, then press SPACE."
        case 2:
            instructions := "Step 2/30: Android Viewport Bottom-Right`n`nWithout resizing or changing window mode, hover over the last visible pixel at the BOTTOM-RIGHT of the Android game picture, excluding emulator bars and black borders, then press SPACE."
        case 3:
            instructions := "Step 3/30: Village Identifier (Dark Elixir Drop Icon / Bar)`n`nHover mouse over the black Dark Elixir drop icon (or bar, 3rd resource bar at top right) and press SPACE."
        case 4:
            instructions := "Step 4/30: Dark Elixir Storage Bar Threshold Point (Home Screen)`n`nHover over your Dark Elixir storage bar at the point where you want lab upgrades to trigger (e.g. 85% full) and press SPACE."
        case 5:
            instructions := "Step 5/30: Elixir Storage Bar Threshold Point (Home Screen)`n`nHover over your Elixir storage bar at the point where you want wall/lab upgrades to trigger (e.g. 85% full) and press SPACE."
        case 6:
            instructions := "Step 6/30: Gold Storage Bar Threshold Point (Home Screen)`n`nHover over your Gold storage bar at the point where you want wall upgrades to trigger (e.g. 85% full) and press SPACE."
        case 7:
            instructions := "Step 7/30: Builder Face (Home Screen)`n`nHover over the builder face above the builder count at the bottom right. Leave the hammer alone. Press SPACE."
        case 8:
            instructions := "Step 8/30: Lab Count Badge (Home Screen)`n`nHover mouse over the Lab Count badge (bottom right, directly above the Build hammer, next to the builder badge) and press SPACE."
        case 9:
            instructions := "Step 9/30: Wall Action Bar - Upgrade More`nKeep Buildings & Heroes open. Tap Wall until Select Row appears. Hover just inside the LEFT edge of Upgrade More and press SPACE."
        case 10:
            instructions := "Step 10/30: Add Wall / Expand Row Button`n`nClick Upgrade More. Hover over the center of Add Wall (+1) and press SPACE."
        case 11:
            instructions := "Step 11/30: Remove Wall / Rotate Row Button`n`nHover mouse over the Remove Wall / rotate button and press SPACE."
        case 12:
            instructions := "Step 12/30: Gold Wall Upgrade Button`n`nHover mouse over the Gold upgrade button (showing the gold cost) and press SPACE."
        case 13:
            instructions := "Step 13/30: Elixir Wall Upgrade Button`n`nHover mouse over the Elixir upgrade button (showing the elixir cost) and press SPACE."
        case 14:
            instructions := "Step 14/30: Upgrade Confirmation Button`n`nHover mouse over the green 'Confirm' upgrade button and press SPACE."
        case 15:
            instructions := "Step 15/30: Battle / Attack Button (Home Screen)`n`nHover mouse over the golden 'Battle' button (bottom left) in your home village and press SPACE."
        case 16:
            instructions := "Step 16/30: Find Match Button (Multiplayer Card)`n`nClick Battle to open multiplayer menu. Hover mouse over the yellow 'Find a Match' card button and press SPACE."
        case 17:
            instructions := "Step 17/30: Green 'Attack!' Start Button (My Army Popup)`n`nHover mouse over the green 'Attack!' button (if My Army dialog appears) and press SPACE."
        case 18:
            instructions := "Step 18/30: Gold Coin Symbol (Matchmaking Search)`n`nHover mouse over the CENTER of the round Gold Coin Icon symbol in a multiplayer match search and press SPACE."
        case 19:
            instructions := "Step 19/30: Elixir Drop Symbol (Matchmaking Search)`n`nHover mouse over the CENTER of the purple Elixir Drop Icon symbol in a multiplayer match search and press SPACE."
        case 20:
            instructions := "Step 20/30: Next Match Button (In Battle)`n`nHover mouse over the 'Next' button (bottom right) in a multiplayer match search and press SPACE."
        case 21:
            IsWaitingForReset := true
            instructions := "Top-Left Screen Zoom-Out Calibration`n`nPlease Wait."
            SetTimer RunSidesReset, -100
        case 22:
            instructions := "Step 22/30: Side 1 (Bottom-Right) End Point`n`nHover mouse over the ending point of the Bottom-Right deployment line and press SPACE.`n`nKeep both endpoints and the entire straight line outside the red no-deploy area, with at least 10 ADB pixels of clearance."
        case 23:
            instructions := "Step 23/30: Side 2 (Bottom-Left) Start Point`n`nHover mouse over the starting point of the Bottom-Left deployment line and press SPACE.`n`nKeep both endpoints and the entire straight line outside the red no-deploy area, with at least 10 ADB pixels of clearance."
        case 24:
            instructions := "Step 24/30: Side 2 (Bottom-Left) End Point`n`nHover mouse over the ending point of the Bottom-Left deployment line and press SPACE.`n`nKeep both endpoints and the entire straight line outside the red no-deploy area, with at least 10 ADB pixels of clearance."
        case 25:
            instructions := "Step 25/30: Side 3 (Top-Left) Start Point`n`nHover mouse over the starting point of the Top-Left deployment line and press SPACE.`n`nKeep both endpoints and the entire straight line outside the red no-deploy area, with at least 10 ADB pixels of clearance."
        case 26:
            instructions := "Step 26/30: Side 3 (Top-Left) End Point`n`nHover mouse over the ending point of the Top-Left deployment line and press SPACE.`n`nKeep both endpoints and the entire straight line outside the red no-deploy area, with at least 10 ADB pixels of clearance."
        case 27:
            instructions := "Step 27/30: Side 4 (Top-Right) Start Point`n`nHover mouse over the starting point of the Top-Right deployment line and press SPACE.`n`nKeep both endpoints and the entire straight line outside the red no-deploy area, with at least 10 ADB pixels of clearance."
        case 28:
            instructions := "Step 28/30: Side 4 (Top-Right) End Point`n`nHover mouse over the ending point of the Top-Right deployment line and press SPACE.`n`nKeep both endpoints and the entire straight line outside the red no-deploy area, with at least 10 ADB pixels of clearance."
        case 29:
            instructions := "Step 29/30: Return Home Button (Battle Results)`n`nWait for the battle results screen. Hover over the green 'Return Home' button and press SPACE."
        case 30:
            if (CollectorCoords.Length == 0) {
                IsWaitingForReset := true
                instructions := "Top-Left Screen Zoom-Out Calibration`n`nPress Button and Please Wait."
                SetTimer RunCollectorReset, -3000
            } else {
                instructions := "Step 30/30: Resource Collectors (Home Screen)`n`nHover over a Gold Mine, Elixir Collector, or DE Drill and press SPACE to record.`n`nCurrently added: " CollectorCoords.Length "`n`nPlease don't move the screen.`n`nPress ENTER to finish and save."
            }
    }
    CalibrationText.Value := instructions
    ToolTip(instructions "`n`nPress ESC to cancel.")
}
FinishCalibration() {
    global IsCalibrating, CalibStep, TextCollectorCount, CollectorCoords, IsWaitingForReset
    global ADBMainCalibrationVersion, ADB_COORDINATE_VERSION, Sides
    IsCalibrating := false
    CalibStep := 0
    IsWaitingForReset := false
    SetTimer(RunCollectorReset, 0)
    SetTimer(RunSidesReset, 0)
    ToolTip()
    ADBMainCalibrationVersion := ADB_COORDINATE_VERSION
    SaveConfig()
    CalibrationProfiles.Save()
    if TextCollectorCount {
        TextCollectorCount.Value := String(CollectorCoords.Length)
    }
    LogMessage("Calibration complete. Saved " CollectorCoords.Length " resource collectors.")
    MsgBox("Calibration completed successfully and saved to config.ini!", "Success", "Iconi")
}
; ==============================================================================
; ADVANCED FARMING HELPER FUNCTIONS (OCR & AUTOMATION)
; ==============================================================================
SafeInteger(str, defaultVal) {
    if (str = "" || str = "0")
        return defaultVal
    try {
        return Integer(str)
    } catch as err {
        return defaultVal
    }
}
ConfiguredTroopCounts() {
    global Troop1Count, Troop2Count, Troop3Count
    return [Troop1Count, Troop2Count, Troop3Count]
}

GetStoragePixelColor(x, y, framePath := "") {
    try {
        if (framePath = "")
            framePath := CaptureADBFrame(true)
        return GetADBFramePixelColor(framePath, x, y)
    } catch {
    }
    return 0x000000
}

IsGoldBarFilled(x, y, framePath := "") {
    try {
        if (framePath = "")
            framePath := CaptureADBFrame(true)
        if !FileExist(framePath)
            return false
        color := GetADBFramePixelColor(framePath, x, y)
        actualHex := Integer(color)
        r := (actualHex >> 16) & 0xFF
        g := (actualHex >> 8) & 0xFF
        b := actualHex & 0xFF
        return (r > 120) && (g > 100) && (r > b + 20) && (g > b + 10)
    }
    catch {
        return false
    }
}
IsElixirBarFilled(x, y, framePath := "") {
    try {
        if (framePath = "")
            framePath := CaptureADBFrame(true)
        if !FileExist(framePath)
            return false
        color := GetADBFramePixelColor(framePath, x, y)
        actualHex := Integer(color)
        r := (actualHex >> 16) & 0xFF
        g := (actualHex >> 8) & 0xFF
        b := actualHex & 0xFF
        isPink := (r >= 180) && (g >= 80 && g <= 220) && (b >= 100 && b <= 230)
        isPink := isPink && (r > g) && (r >= b * 0.75)
        isPink := isPink && ((r + g + b) / 3 > 140)
        isDarkPink := (r > 120) && (b > 100) && (r > g + 20)
        return isPink || isDarkPink
    }
    catch {
        return false
    }
}
IsDarkElixirBarFilled(x, y, framePath := "") {
    try {
        targetX := (x > 0) ? x : DarkElixirBarThreshX
        targetY := (y > 0) ? y : DarkElixirBarThreshY
        if (targetX <= 0 || targetY <= 0)
            return false
        if (framePath = "")
            framePath := CaptureADBFrame(true)
        if !FileExist(framePath)
            return false
        color := GetADBFramePixelColor(framePath, targetX, targetY)
        return IsDarkElixirThresholdColor(color)
    } catch {
        return false
    }
}
GetBuilderCropRegion(h, &scrW, &scrH, &offX, &offY) {
    ; Center the complete fraction and its padding around the calibrated badge.
    scrW := Max(1, Round(h * 0.10))
    scrH := Max(1, Round(h * 0.05))
    offX := Round(scrW / 2)
    offY := Round(scrH / 2)
}

IsGoblinFace(centerX, centerY) {
    if (centerX <= 0 || centerY <= 0)
        return false

    offsets := [
        [0, 0], [-7, 0], [7, 0], [0, -7], [0, 7],
        [-5, -5], [5, -5], [-5, 5], [5, 5], [0, -4]
    ]

    framePath := CaptureADBFrame(true)
    if !FileExist(framePath)
        return false
    greenCount := 0
    try {
        for pt in offsets {
            c := GetADBFramePixelColor(framePath, centerX + pt[1], centerY + pt[2])
            r := (c >> 16) & 0xFF
            g := (c >> 8) & 0xFF
            b := c & 0xFF
            if (g > r && g > b + 15 && g >= 80)
                greenCount++
        }
    } catch {
        return false
    }
    return greenCount >= 4
}

GetBuilderCount(&free, &total) {
    badge := ReadBuilderAvailabilityFromADBFrame(CaptureADBFrame(true))
    free := badge.goblin ? 0 : badge.free
    total := badge.total
    return badge.valid
}

CanUpgradeBuilding() {
    free := 0
    total := 0
    if !GetBuilderCount(&free, &total)
        return false

    return free >= 1
}

CanUpgradeWall() {
    free := 0
    total := 0
    if !GetBuilderCount(&free, &total)
        return false

    return free >= 1
}
CollectResources() {
    if (CollectorCoords.Length == 0)
        return
    ; If you ever want to make this run 100% of the time, change this to Random(1, 1)
    ; DO NOT completely remove this random block!
    roll := Random(1, 40)
    if (roll != 1) {
        LogMessage("Farming: Skipping resource collection this cycle (Rolled " roll "/40, needs 1).")
        return
    }
    LogMessage("Farming: Collecting resources from " CollectorCoords.Length " mines/collectors...")
    for coord in CollectorCoords {
        if !IsRunning
            break
        ADBClickPoint(coord.x, coord.y)
        SafeSleep(250)
    }
}
IsReturnHomePresent() {
    global ReturnHomeClickX, ReturnHomeClickY
    return ReturnHomeClickX > 0 && ReturnHomeClickY > 0 && IsReturnHomePresentADB()
}
IsReturnHomePresentADB() {
    global ReturnHomeClickX, ReturnHomeClickY
    AddVisualizerClientReadRegion(ReturnHomeClickX - 20, ReturnHomeClickY - 20, 41, 41)
    if (ReturnHomeClickX <= 0)
        return false
    framePath := CaptureADBFrame(true)
    if !FileExist(framePath)
        return false
    matchCount := 0
    points := [
        {x: 0, y: 0},
        {x: -15, y: 0},
        {x: 15, y: 0},
        {x: 0, y: -10},
        {x: 0, y: 10}
    ]
    for pt in points {
        try {
            c := GetADBFramePixelColor(framePath, ReturnHomeClickX + pt.x, ReturnHomeClickY + pt.y)
            actualHex := Integer(c)
            r := (actualHex >> 16) & 0xFF
            g := (actualHex >> 8) & 0xFF
            b := actualHex & 0xFF
            if (g > 135) && (g > r + 25) && (g > b + 40) && (r > 30)
                matchCount++
        }
    }
    return (matchCount >= 3)
}
; ==============================================================================
; MAIN AUTOMATION LOOP
; ==============================================================================
CheckGameTimeout(force := false) {
    global IsRunning, IsStarting, IsBBRunning, ADBFramePath, LastADBFrameTick
    if !(IsRunning || IsBBRunning || IsStarting || InactivityRecovery.TimerInterruptActive)
        return false
    timerFrameActive := InactivityRecovery.TimerInterruptActive
    savedFramePath := ADBFramePath
    savedFrameTick := LastADBFrameTick
    timerFramePath := A_ScriptDir "\scratch\adb_reload_timer_frame.png"
    try {
        if timerFrameActive {
            ADBFramePath := timerFramePath
            if FileExist(timerFramePath)
                FileDelete(timerFramePath)
        } else if ADBFramePath != "" && FileExist(ADBFramePath) {
            FileDelete(ADBFramePath)
        }
        framePath := CaptureADBFrame(true)
        frame := {
            section: "reload",
            inactivity: force,
            skipColorGate: force && InactivityRecovery.SkipColorGate,
            path: framePath,
            capturedAt: A_TickCount
        }
        reloadAction := FindReloadActionFromADBFrame(frame)
        if !IsObject(reloadAction) {
            LogMessage("Timeout check: no explicit Reload/Retry action found.")
            return false
        }
        LogMessage(
            "Timeout check: fresh OCR found '" reloadAction.name
                "'; tapping its current center."
        )
        BotRunGuard.Check()
        TapLiveReloadAction(reloadAction)
        LogMessage("Reload tapped. Waiting 10 seconds before restarting.")
        deadline := A_TickCount + 10000
        while A_TickCount < deadline {
            if BotRunGuard.Cancelled || !(IsRunning || IsBBRunning || IsStarting || InactivityRecovery.TimerInterruptActive)
                return false
            Sleep 50
        }
        return true
    } catch as err {
        LogMessage("Unified reload recovery failed: " err.Message)
        return false
    } finally {
        if timerFrameActive {
            ADBFramePath := savedFramePath
            LastADBFrameTick := savedFrameTick
            if FileExist(timerFramePath)
                try FileDelete(timerFramePath)
        }
    }
}
SaveRegionToPNG(x, y, w, h, filepath) {
    adbRect := ClientRectToADBRect(x, y, w, h)
    AddVisualizerADBReadRegion(adbRect.x, adbRect.y, adbRect.width, adbRect.height)
    framePath := CaptureADBFrame()
    if !FileExist(framePath)
        throw Error("ADB frame capture did not produce an image.")
    InitGDIPlus()
    pSourceBitmap := 0
    if DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", framePath, "ptr*", &pSourceBitmap) != 0
        throw Error("ADB frame could not be opened.")
    pCroppedBitmap := 0
    status := DllCall(
        "gdiplus\GdipCloneBitmapArea",
        "float", Float(adbRect.x),
        "float", Float(adbRect.y),
        "float", Float(adbRect.width),
        "float", Float(adbRect.height),
        "int", 0x26200A,
        "ptr", pSourceBitmap,
        "ptr*", &pCroppedBitmap
    )
    if (status != 0) {
        DllCall("gdiplus\GdipDisposeImage", "ptr", pSourceBitmap)
        throw Error("ADB frame crop failed with GDI+ status " status ".")
    }
    clsid := Buffer(16, 0)
    DllCall("ole32\CLSIDFromString", "wstr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "ptr", clsid)
    saveStatus := DllCall("gdiplus\GdipSaveImageToFile", "ptr", pCroppedBitmap, "wstr", filepath, "ptr", clsid, "ptr", 0)
    DllCall("gdiplus\GdipDisposeImage", "ptr", pCroppedBitmap)
    DllCall("gdiplus\GdipDisposeImage", "ptr", pSourceBitmap)
    if (saveStatus != 0)
        throw Error("ADB crop could not be saved; GDI+ status " saveStatus ".")
    return adbRect
}
ResolveVisionUVExecutable() {
    localAppData := EnvGet("LOCALAPPDATA")
    if (localAppData != "") {
        wingetLink := localAppData "\\Microsoft\\WinGet\\Links\\uv.exe"
        if FileExist(wingetLink)
            return '"' wingetLink '"'

        wingetPackages := localAppData "\\Microsoft\\WinGet\\Packages"
        if DirExist(wingetPackages) {
            Loop Files, wingetPackages "\\astral-sh.uv_*", "D" {
                uvPath := A_LoopFileFullPath "\\uv.exe"
                if FileExist(uvPath)
                    return '"' uvPath '"'
            }
        }
    }
    return "uv"
}

EnsureVisionPythonEnvironment() {
    global A_ScriptDir
    static pythonPath := ""

    if (pythonPath != "")
        return pythonPath

    projectPath := A_ScriptDir "\\pyproject.toml"
    if !FileExist(projectPath)
        throw Error("Vision runtime manifest is missing: " projectPath)

    setupOutputPath := A_Temp "\\coc_refactor_uv_sync_output.txt"
    try FileDelete(setupOutputPath)
    uvExecutable := ResolveVisionUVExecutable()
    setupCommand := (
        A_ComSpec ' /D /S /C "' uvExecutable ' sync --project "'
            A_ScriptDir '" --locked > "' setupOutputPath '" 2>&1"'
    )
    shell := ComObject("WScript.Shell")
    exitCode := shell.Run(setupCommand, 0, true)
    setupOutput := ""
    if FileExist(setupOutputPath) {
        setupOutput := Trim(FileRead(setupOutputPath))
        try FileDelete(setupOutputPath)
    }
    if (exitCode != 0) {
        throw Error(
            "Vision runtime setup failed (uv sync exit " exitCode "): "
                setupOutput
        )
    }

    pythonPath := A_ScriptDir "\\.venv\\Scripts\\python.exe"
    if !FileExist(pythonPath)
        throw Error("uv sync completed without creating the vision Python runtime.")
    return pythonPath
}

RunWaitPythonScript(args) {
    global A_ScriptDir
    outFile := A_Temp "\coc_refactor_exec_out.txt"
    try FileDelete(outFile)
    root := BotRuntimeDir()
    bundledVision := FileExist(root "\bin\vision\vision_hook.exe")
        ? root "\bin\vision\vision_hook.exe"
        : root "\bin\vision_hook.exe"
    if FileExist(bundledVision) {
        cmd := 'cmd.exe /c ""' bundledVision '" ' args ' > "' outFile '" 2>&1"'
    } else {
        pythonPath := EnsureVisionPythonEnvironment()
        cmd := 'cmd.exe /c ""' pythonPath '" "' A_ScriptDir '\src\vision_hook.py" ' args ' > "' outFile '" 2>&1"'
    }
    shell := ComObject("WScript.Shell")
    shell.Run(cmd, 0, true)
    output := ""
    if FileExist(outFile) {
        output := FileRead(outFile)
        try FileDelete(outFile)
    }
    return output
}

SaveADBFrameRegionToPNG(framePath, x, y, w, h, filepath) {
    if (framePath == "" || !FileExist(framePath))
        throw Error("ADB frame is unavailable.")
    adbRect := ClientRectToADBRect(x, y, w, h)
    AddVisualizerADBReadRegion(adbRect.x, adbRect.y, adbRect.width, adbRect.height)
    InitGDIPlus()
    pSourceBitmap := 0
    if DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", framePath, "ptr*", &pSourceBitmap) != 0
        throw Error("ADB frame could not be opened.")
    pCroppedBitmap := 0
    status := DllCall(
        "gdiplus\GdipCloneBitmapArea",
        "float", Float(adbRect.x),
        "float", Float(adbRect.y),
        "float", Float(adbRect.width),
        "float", Float(adbRect.height),
        "int", 0x26200A,
        "ptr", pSourceBitmap,
        "ptr*", &pCroppedBitmap
    )
    if (status != 0) {
        DllCall("gdiplus\GdipDisposeImage", "ptr", pSourceBitmap)
        throw Error("ADB frame crop failed with GDI+ status " status ".")
    }
    clsid := Buffer(16, 0)
    DllCall(
        "ole32\CLSIDFromString",
        "wstr",
        "{557CF406-1A04-11D3-9A73-0000F81EF32E}",
        "ptr",
        clsid
    )
    saveStatus := DllCall(
        "gdiplus\GdipSaveImageToFile",
        "ptr",
        pCroppedBitmap,
        "wstr",
        filepath,
        "ptr",
        clsid,
        "ptr",
        0
    )
    DllCall("gdiplus\GdipDisposeImage", "ptr", pCroppedBitmap)
    DllCall("gdiplus\GdipDisposeImage", "ptr", pSourceBitmap)
    if (saveStatus != 0)
        throw Error("ADB crop could not be saved; GDI+ status " saveStatus ".")
    return adbRect
}

ReadBuilderAvailabilityFromADBFrame(framePath) {
    global BuilderFaceX, BuilderFaceY
    viewport := GetADBClientViewportRect()
    anchor := ClientToADBPoint(BuilderFaceX, BuilderFaceY)
    badgeY := BuilderBadgeCenterY(FramePixels(framePath), anchor.x, anchor.y)
    centerY := TranslateADBPointToClient(anchor.x, badgeY).y
    if Abs(centerY - BuilderFaceY) > 3
        LogMessage("Builder badge: adjusted count center from y=" BuilderFaceY " to y=" centerY ".")
    GetBuilderCropRegion(viewport.height, &cropW, &cropH, &offsetX, &offsetY)
    imagePath := A_Temp "\coc_refactor_flow_builder.png"
    SaveADBFrameRegionToPNG(
        framePath,
        BuilderFaceX - offsetX,
        centerY - offsetY,
        cropW,
        cropH,
        imagePath
    )
    adbDisplay := GetADBDisplaySize()
    output := Trim(RunWaitPythonScript('builders "' imagePath '" ' adbDisplay.height))
    hasZeroGlyph := false
    if RegExMatch(output, "SUCCESS: (\d)/(\d)", &preMatch) && Integer(preMatch[1]) > 0 && preMatch[1] == preMatch[2]
        hasZeroGlyph := BuilderBadgeHasZero(FramePixels(imagePath))
    LogMessage("Builder badge OCR: " StrReplace(StrReplace(output, "`r", ""), "`n", " | "))
    try FileDelete(imagePath)
    if !RegExMatch(output, "SUCCESS: (\d)/(\d)", &match)
        return {valid: false, free: 0, total: 0, goblin: false, error: output}
    free := Integer(match[1])
    total := Integer(match[2])
    if (total <= 0 || free > total)
        return {valid: false, free: 0, total: 0, goblin: false, error: "Invalid vision availability result: " output}
    if hasZeroGlyph {
        LogMessage("Builder badge: corrected " free "/" total " to 0/" total " after checking the first digit. No builders free.")
        free := 0
    }
    faceOffsetY := Round(24 * viewport.height / 800)
    isGoblin := (free > 0 && IsGoblinFaceInADBFrame(framePath, BuilderFaceX, centerY - faceOffsetY))
        || (total == 7 && free == 1)
    return {
        valid: true,
        free: free,
        total: total,
        goblin: isGoblin
    }
}

ReadLabAvailabilityFromADBFrame(framePath) {
    global LabFaceX, LabFaceY
    viewport := GetADBClientViewportRect()
    GetLabCropRegion(viewport.height, &cropW, &cropH, &offsetX, &offsetY)
    imagePath := A_Temp "\coc_refactor_flow_lab.png"
    SaveADBFrameRegionToPNG(
        framePath,
        LabFaceX - offsetX,
        LabFaceY - offsetY,
        cropW,
        cropH,
        imagePath
    )
    adbDisplay := GetADBDisplaySize()
    output := Trim(RunWaitPythonScript('lab "' imagePath '" ' adbDisplay.height))
    LogMessage("Lab badge OCR: " StrReplace(StrReplace(output, "`r", ""), "`n", " | "))
    try FileDelete(imagePath)
    if !RegExMatch(output, "SUCCESS: (\d)/(\d)", &match)
        return {valid: false, free: 0, total: 0, goblin: false, error: output}
    free := Integer(match[1])
    total := Integer(match[2])
    if (total <= 0 || free > total)
        return {valid: false, free: 0, total: 0, goblin: false, error: "Invalid vision availability result: " output}
    faceOffsetY := Round(24 * viewport.height / 800)
    isGoblin := (free > 0 && IsGoblinFaceInADBFrame(framePath, LabFaceX, LabFaceY - faceOffsetY))
        || (total == 2 && free == 1)
    return {
        valid: true,
        free: free,
        total: total,
        goblin: isGoblin
    }
}

FindFlowSuggestedUpgrade(menuKind) {
    return FindUpgradeRow(menuKind, false, true)
}

FindBuilderInfoFromADBFrame(framePath) {
    viewport := GetADBClientViewportRect()
    clientCropX := viewport.x + Round(viewport.width * 0.15)
    clientCropY := viewport.y + Round(viewport.height * 0.65)
    clientCropW := Round(viewport.width * 0.70)
    clientCropH := Round(viewport.height * 0.30)
    imagePath := A_Temp "\coc_refactor_builder_info.png"
    adbRect := SaveADBFrameRegionToPNG(
        framePath,
        clientCropX,
        clientCropY,
        clientCropW,
        clientCropH,
        imagePath
    )
    adbDisplay := GetADBDisplaySize()
    output := Trim(
        RunWaitPythonScript(
            'info "' imagePath '" ' adbDisplay.height
        )
    )
    try FileDelete(imagePath)
    LogMessage("Builder Info template detector output: '" output "'.")
    if !RegExMatch(
        output,
        "SUCCESS:\s*(\d+)/(\d+)/([\d.]+)/(\d+)/(\d+)/(\d+)/(\d+)",
        &match
    ) {
        return ""
    }

    localX := Integer(match[1])
    localY := Integer(match[2])
    confidence := Number(match[3])
    clientPoint := ADBFramePointToClient(adbRect, localX, localY)
    LogMessage(
        "Builder Info template match: confidence "
            Format("{:.4f}", confidence) ", local center ("
            localX ", " localY "), client center ("
            clientPoint.x ", " clientPoint.y ")."
    )
    return {
        name: "Info icon",
        x: clientPoint.x,
        y: clientPoint.y,
        confidence: confidence
    }
}

ReadLootValueFromADBFrame(frame, icon, pitch, label) {
    result := frame.ReadAmount(icon, pitch)
    LogMessage("Loot OCR " label " (cutoff:raw)" result.detail " -> "
        (result.valid ? result.value : result.reason) " (" result.agreement " agreeing).")
    return result
}

ReadLootFromADBFrame(framePath) {
    global GoldIconX, GoldIconY, ElixirIconX, ElixirIconY
    viewportState := ValidateADBViewportRuntime()
    if !viewportState.Ok
        throw Error(viewportState.Message)
    gold := TranslateClientPointToADB(GoldIconX, GoldIconY)
    elixir := TranslateClientPointToADB(ElixirIconX, ElixirIconY)
    frame := LootFrame(framePath)
    pitch := elixir.y - gold.y
    if pitch < 8 || pitch > frame.h * .1
        throw Error("Check the Gold and Elixir icons in Main Calibration.")
    return {
        gold: ReadLootValueFromADBFrame(frame, gold, pitch, "gold"),
        elixir: ReadLootValueFromADBFrame(frame, elixir, pitch, "elixir")
    }
}

FindTemplateUpgradeButton(&outX, &outY) {
    viewport := GetADBClientViewportRect()
    w := viewport.width
    h := viewport.height
    scrLeft := viewport.x
    scrTop := viewport.y + Integer(h * 0.65)
    image_path := A_Temp "\coc_refactor_upgrade_area.png"
    adbCrop := SaveRegionToPNG(scrLeft, scrTop, w, Integer(h * 0.35), image_path)
    adbDisplay := GetADBDisplaySize()
    output := Trim(RunWaitPythonScript('hammer "' image_path '" ' adbDisplay.height))
    try FileDelete(image_path)
    if RegExMatch(output, "SUCCESS:\s*(\d+)/(\d+)", &match) {
        match_x := Integer(match[1])
        match_y := Integer(match[2])
        ; Offset downwards by ~18px at 1080p to click the bottom half of the detected upgrade button
        buttonHeightOffset := Max(10, Round(adbDisplay.height * 0.016))
        clientPoint := ADBFramePointToClient(
            adbCrop,
            match_x,
            match_y + buttonHeightOffset
        )
        outX := clientPoint.x
        outY := clientPoint.y
        return true
    }
    return false
}
GetLabCropRegion(h, &scrW, &scrH, &offX, &offY) {
    ; Center the complete fraction and its padding around the calibrated badge.
    scrW := Max(1, Round(h * 0.10))
    scrH := Max(1, Round(h * 0.05))
    offX := Round(scrW / 2)
    offY := Round(scrH / 2)
}

IsLabBusy() {
    if (LabFaceX <= 0 || LabFaceY <= 0)
        return true
    viewport := GetADBClientViewportRect()
    h := viewport.height
    GetLabCropRegion(h, &scrW, &scrH, &offX, &offY)
    scrX := LabFaceX - offX
    scrY := LabFaceY - offY
    centerX := LabFaceX
    centerY := LabFaceY

    imgName := A_Temp "\coc_refactor_lab_area.png"
    SaveRegionToPNG(scrX, scrY, scrW, scrH, imgName)
    adbDisplay := GetADBDisplaySize()
    clean_out := Trim(RunWaitPythonScript('lab "' imgName '" ' adbDisplay.height))
    try FileDelete(imgName)

    if RegExMatch(clean_out, "SUCCESS: (\d)/(\d)", &match) {
        free := Integer(match[1])
        total := Integer(match[2])

        faceOffsetY := Round(24 * h / 800)
        isGoblin := (free > 0 && IsGoblinFace(centerX, centerY - faceOffsetY)) || (total == 2 && free == 1)
        if isGoblin {
            LogMessage(Format("Goblin Researcher detected at ({}, {})! Free={}. Treating Lab as busy to prevent spending gems.", centerX, centerY, free))
            return true
        }

        LogMessage(Format("Lab OCR parsed: {}/{}", free, total))
        return free == 0
    }
    LogMessage("Lab OCR failed. Output: " clean_out)
    return true ; Default to busy if OCR fails
}

UpgradeLab() {
    operations := CreateADBMainFlowSections(LiveADBFlowPrimitives())
    return operations.Do("run_lab_upgrade", ReadResourceThresholdsFromADBFrame(CaptureADBFrame(true)))
}

UpgradeBuilding() {
    global EnableWallUpgrade
    operations := CreateADBMainFlowSections(LiveADBFlowPrimitives())
    return operations.Do("run_builder_upgrade", ReadResourceThresholdsFromADBFrame(CaptureADBFrame(true)), EnableWallUpgrade)
}

CloseDrawer() {
    ; The X is attached to the top-right of the game, not the old menu.
    viewport := GetADBClientViewportRect()
    return RunADBTapAt(viewport.x + viewport.width - viewport.height*.027,
        viewport.y + viewport.height*.034, 200) && SafeFlowWait(400)
}

class LiveADBFlowPrimitives {
    __New() {
        this.TroopCounts := ""
        this.Battle := ""
    }

    Do(name, args*) {
        BotRunGuard.Check()
        CheckClashAppBeforeFlow(name)
        BotRunGuard.Check()
        InactivityRecovery.Check(name)
        BotRunGuard.Check()
        switch name {
            case "log":
                LogMessage(args[1])
                return true
            case "verify_emulator":
                return this.VerifyEmulator()
            case "verify_main_calibration":
                global ADBMainCalibrationVersion, ADB_COORDINATE_VERSION
                if (ADBMainCalibrationVersion != ADB_COORDINATE_VERSION)
                    throw Error("Main Village coordinates are missing or stale. Run Main Calibration.")
                return true
            case "wait_for_clash":
                return ClashStartup.Wait(this)
            case "verify_calibration":
                return this.VerifyCalibration()
            case "start_timer":
                return this.StartTimer(args[1])
            case "clear_tap":
                return FlowClearTap()
            case "clear_tap_fallback":
                return FlowClearTapFallback()
            case "clear_upgrade_selection":
                return ClearUpgradeSelection()
            case "capture_fresh_frame":
                return this.CaptureFreshFrame(args[1])
            case "detect_village_from_frame":
                frameObj := args[1]
                village := DetectVillageFromADBFrame(this.RequireFramePath(frameObj))
                if (village != "main" && village != "builder"
                    && (frameObj.section == "village" || frameObj.section == "reconnect")
                    && ClearLiveTreatBoxIfPresent("village_detect")) {
                    fresh := this.CaptureFreshFrame(frameObj.section)
                    return DetectVillageFromADBFrame(this.RequireFramePath(fresh))
                }
                return village
            case "start_main_loop":
                return this.StartMainLoop()
            case "start_builder_loop":
                return this.StartBuilderLoop()
            case "reset_main_viewport":
                return ResetViewport()
            case "collection_roll":
                return Random(1, 40)
            case "tap_collector":
                return this.TapCollector(args[1])
            case "read_resource_thresholds_from_frame":
                return ReadResourceThresholdsFromADBFrame(
                    this.RequireFramePath(args[1], "thresholds")
                )
            case "check_pet_house":
                return this.CheckPetHouse()
            case "run_pet_upgrade":
                return this.RunPetUpgrade(args[1])
            case "close_drawer":
                return this.CloseDrawer()
            case "read_builders_from_frame":
                return ReadBuilderAvailabilityFromADBFrame(
                    this.RequireFramePath(args[1], "builder")
                )
            case "open_builder_menu":
                return this.OpenUpgradeMenu("builder")
            case "ocr_builder_suggestion":
                return FindUpgradeRow("builder", false, true, args[1])
            case "confirm_building":
                return ConfirmSuggestedBuilding(args[1])
            case "tap_builder_suggestion", "tap_lab_suggestion":
                return this.TapSuggestion(args[1])
            case "find_builder_info_from_frame":
                return FindBuilderInfoFromADBFrame(
                    this.RequireFramePath(args[1], "builder_info")
                )
            case "tap_builder_info":
                return this.TapBuilderInfo(args[1])
            case "tap_upgrade_confirm":
                return this.TapUpgradeConfirm()
            case "read_wall_state_from_frame":
                return this.ReadWallState(args[1])
            case "perform_wall_upgrades":
                return UpgradeWalls(args[1])
            case "read_lab_from_frame":
                return ReadLabAvailabilityFromADBFrame(
                    this.RequireFramePath(args[1], "lab")
                )
            case "open_lab_menu":
                return this.OpenUpgradeMenu("lab")
            case "ocr_lab_suggestion":
                return FindFlowSuggestedUpgrade("lab")
            case "tap_main_attack":
                return this.TapMainAttack()
            case "tap_find_match":
                return this.TapFindMatch()
            case "tap_attack_start":
                return this.TapAttackStart()
            case "wait":
                return this.Wait(args[1])
            case "check_clouds_from_frame":
                return AreCloudsPresentInADBFrame(
                    this.RequireFramePath(args[1], "clouds")
                )
            case "read_loot_from_frame":
                return ReadLootFromADBFrame(this.RequireFramePath(args[1], "base"))
            case "begin_battle":
                screen := BattleScreen.Capture()
                village := screen.Village()
                if (village == "main" || village == "builder")
                    throw Error("Battle did not start (still on " village " village); aborting deployment.")
                this.TroopCounts := ConfiguredTroopCounts()
                this.Battle := MainBattleMonitor()
                return true
            case "finish_deployment":
                if this.Battle.Ended
                    LogMessage("Battle ended during deployment.")
                else
                    LogMessage("Deployment completed in " Round((A_TickCount - this.Battle.FirstDrop) / 1000, 1) " seconds.")
                return true
            case "poll_battle":
                if !IsObject(this.Battle)
                    this.Battle := MainBattleMonitor()
                return this.Battle.Poll()
            case "tap_next_match":
                return this.TapNextMatch()
            case "random_side":
                return Random(1, 4)
            case "deploy_main":
                return this.DeployMain(args[1], args[2])
            case "deploy_spell":
                return this.DeploySpell(args[1], args[2], args[3])
            case "hero_ability":
                return SendKey(args[1])
            case "tap_return_home":
                return this.TapReturnHome()
            case "tap_star_bonus_claim":
                return ResolveAndTapStarBonusClaim("", args.Length >= 1 ? args[1] : false)
            case "detect_main_home_from_frame":
                return DetectVillageFromADBFrame(
                    this.RequireFramePath(args[1], "home")
                ) == "main"
            case "complete_global_cycle":
                return CompleteLiveGlobalCycle(args[1])
            case "record_completed_attack":
                return this.RecordCompletedAttack(args[1])
            case "timer_triggered":
                return IsTimerUp()
            case "exit_game_after_timer":
                return this.ExitGameAfterTimer()
            case "find_reload_action_from_frame":
                return FindReloadActionFromADBFrame(args[1])
            case "tap_reload_action":
                return TapLiveReloadAction(args[1])
            case "route_village":
                return RouteLiveVillage(args[1])
            case "stop_bot":
                return this.StopBot()
        }
        throw Error("Unknown live flow operation: " name)
    }

    CaptureFreshFrame(section) {
        global ADBFramePath
        if (section == "")
            throw Error("A fresh frame requires a decision section.")
        if (ADBFramePath == "")
            ADBFramePath := A_ScriptDir "\scratch\adb_frame.png"
        if FileExist(ADBFramePath)
            FileDelete(ADBFramePath)
        framePath := CaptureADBFrame(true)
        if !this.IsValidPNG(framePath)
            throw Error("ADB did not return a fresh PNG frame for " section ".")
        return {
            section: section,
            path: framePath,
            capturedAt: A_TickCount
        }
    }

    RequireFramePath(frame, expectedSection := "") {
        if !IsObject(frame)
            throw Error("A captured ADB frame object is required.")
        if !frame.HasOwnProp("section") || !frame.HasOwnProp("path")
            throw Error("ADB frame metadata is incomplete.")
        if (expectedSection != "" && frame.section != expectedSection)
            throw Error("ADB frame belongs to " frame.section ", not " expectedSection ".")
        if !this.IsValidPNG(frame.path)
            throw Error("ADB frame is missing or invalid.")
        return frame.path
    }

    IsValidPNG(framePath) {
        if (framePath == "" || !FileExist(framePath) || FileGetSize(framePath) < 8)
            return false
        file := FileOpen(framePath, "r")
        if !IsObject(file)
            return false
        signature := []
        Loop 8
            signature.Push(file.ReadUChar())
        file.Close()
        expected := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        Loop 8 {
            if (signature[A_Index] != expected[A_Index])
                return false
        }
        return true
    }

    ReadWallState(frame) {
        framePath := this.RequireFramePath(frame, "walls")
        thresholds := ReadResourceThresholdsFromADBFrame(framePath)
        builders := ReadBuilderAvailabilityFromADBFrame(framePath)
        return WallUpgradeState(builders, thresholds)
    }

    VerifyEmulator() {
        global ADB_TARGET_PACKAGE, ADBProvider, HABUMI_PROVIDER
        ready := EnsureADBConnection()
        if !ready.Ok
            throw Error(ready.Message)
        GooglePlayWindow.ShowPlayer(false)
        if !IsADBPackageInstalled(ready.Serial, ADB_TARGET_PACKAGE) {
            if (ADBProvider == HABUMI_PROVIDER || ADBProvider == "Habuki")
                throw Error("Clash of Clans is not installed on Habumi. Open the ADB tab and click Install / Update CoC.")
            throw Error("Clash of Clans is not installed on the selected ADB device.")
        }
        if !IsClashForeground(ready.Serial)
            EnsureClashAppForeground(ready.Serial)
        return true
    }

    VerifyCalibration() {
        global IsStarting, IsRunning, IsBBRunning
        if IsStarting
            CalibrationProfiles.Activate()
        viewportState := ValidateADBViewportRuntime()
        if !viewportState.Ok
            throw Error(viewportState.Message)
        if IsStarting
            InactivityRecovery.Probe(true)
        if (IsStarting || IsRunning || IsBBRunning)
            ClearLiveTreatBoxIfPresent(IsStarting ? "startup" : "home")
        return true
    }

    StartTimer(durationMs) {
        global TimerDurationMs, TimerStartTick
        TimerDurationMs := durationMs
        TimerStartTick := A_TickCount
        LogMessage("Auto-Stop Timer started for " durationMs " ms.")
        return true
    }

    StartMainLoop() {
        global IsRunning, IsBBRunning
        global ADBMainCalibrationVersion, ADB_COORDINATE_VERSION
        global StatusText, StartBtn, PauseBtn
        if (ADBMainCalibrationVersion != ADB_COORDINATE_VERSION)
            throw Error("Main Village calibration is missing or stale.")
        IsBBRunning := false
        IsRunning := true
        StatusText.Value := "Status: Running Main"
        StartBtn.Enabled := false
        PauseBtn.Enabled := true
        LogMessage("Main Village flow started.")
        SetTimer(StartBotLoop, -10)
        return true
    }

    StartBuilderLoop() {
        global IsRunning, IsBBRunning
        global ADBBBCalibrationVersion, ADB_COORDINATE_VERSION
        global StatusText, StartBtn, PauseBtn
        if (ADBBBCalibrationVersion != ADB_COORDINATE_VERSION)
            throw Error("Builder Base calibration is missing or stale.")
        IsRunning := false
        IsBBRunning := true
        StatusText.Value := "Status: Running BB"
        StartBtn.Enabled := false
        PauseBtn.Enabled := true
        LogMessage("Builder Base flow started.")
        SetTimer(RunBuilderBaseLoop, -100)
        return true
    }

    TapCollector(index) {
        global CollectorCoords
        if (index < 1 || index > CollectorCoords.Length)
            throw Error("Collector index is outside calibrated coordinates.")
        point := CollectorCoords[index]
        return RunADBTapAt(point.x, point.y, 250)
    }

    OpenUpgradeMenu(menuKind) {
        return OpenUpgradeDrawer(menuKind)
    }

    CheckPetHouse() {
        global PetHouseChecked, NeedPetUpgrade, PetIsUpgrading
        if PetHouseChecked
            return true
        LogMessage("Pet House check: initial session inspection starting...")
        PetHouseChecked := true
        NeedPetUpgrade := false
        PetIsUpgrading := false
        LogMessage("Pet House check: pass stub active for this account (no active pet upgrade).")
        return true
    }

    RunPetUpgrade(thresholds) {
        global NeedPetUpgrade, PetIsUpgrading
        if (!NeedPetUpgrade || !thresholds.darkElixir)
            return false
        LogMessage("Pet House: Dark Elixir threshold met! Upgrading pet as top priority...")
        NeedPetUpgrade := false
        PetIsUpgrading := true
        return true
    }

    CloseDrawer() {
        return CloseDrawer()
    }

    TapSuggestion(suggestion) {
        if !IsObject(suggestion)
            throw Error("Suggested upgrade did not include a client point.")
        if !RunADBTapAt(suggestion.x, suggestion.y, 200)
            throw Error("Could not tap the suggested upgrade.")
        if !SafeFlowWait(2000)
            throw Error("Bot stopped while the suggested upgrade opened.")
        return true
    }

    TapBuilderInfo(info) {
        if !IsObject(info)
            throw Error("Info template match did not include a client point.")
        if !RunADBTapAt(info.x, info.y, 200)
            throw Error("Could not tap the matched Info button.")
        if !SafeFlowWait(1200)
            throw Error("Bot stopped while the Info panel opened.")
        return true
    }

    TapUpgradeConfirm() {
        global UpgradeConfirmX, UpgradeConfirmY
        ; A failed confirmation makes the builder/lab flow clear and skip.
        if WallScreen(CaptureADBFrame(true)).IsResourcePurchase() {
            LogMessage("Missing resources. Skipping the gem offer.")
            return false
        }
        nominalPoint := ClientToADBPoint(
            UpgradeConfirmX,
            UpgradeConfirmY
        )
        LogMessage(
            "Upgrade confirmation: calibrated client ("
                UpgradeConfirmX ", " UpgradeConfirmY
                ") translates to nominal ADB ("
                nominalPoint.x ", " nominalPoint.y ")."
        )
        actualPoint := RunADBTapAt(
            UpgradeConfirmX,
            UpgradeConfirmY,
            200
        )
        if !IsObject(actualPoint) {
            LogMessage("Upgrade confirmation tap failed.")
            return false
        }
        LogMessage(
            "Upgrade confirmation tap: client ("
                UpgradeConfirmX ", " UpgradeConfirmY
                "), nominal ADB (" nominalPoint.x ", "
                nominalPoint.y "), randomized ADB actually sent ("
                actualPoint.x ", " actualPoint.y
                "). ADB command accepted."
        )
        return actualPoint
    }

    TapMainAttack() {
        global AttackBtnX, AttackBtnY
        return RunADBTapAt(AttackBtnX, AttackBtnY, 80)
    }

    TapFindMatch() {
        global FindMatchBtnX, FindMatchBtnY
        return RunADBTapAt(FindMatchBtnX, FindMatchBtnY, 700)
    }

    TapAttackStart() {
        global AttackStartBtnX, AttackStartBtnY
        return RunADBTapAt(AttackStartBtnX, AttackStartBtnY, 700)
    }

    TapNextMatch() {
        global NextMatchBtnX, NextMatchBtnY
        return RunADBTapAt(NextMatchBtnX, NextMatchBtnY, 200)
    }

    TapReturnHome() {
        global ReturnHomeClickX, ReturnHomeClickY
        return RunADBTapAt(ReturnHomeClickX, ReturnHomeClickY, 200)
    }

    Wait(milliseconds) {
        if !SafeFlowWait(milliseconds)
            throw Error("Bot stopped during a flow wait.")
        return true
    }

    DeployMain(key, sideName) {
        global Sides
        sideIndex := Integer(SubStr(sideName, 5))
        side := Sides[sideIndex]
        if (key == "1" || key == "2" || key == "3") {
            if !IsObject(this.TroopCounts)
                this.TroopCounts := ConfiguredTroopCounts()
            slot := Integer(key)
            count := this.TroopCounts[slot]
            if (count <= 0)
                return true
            DeployTroopLine(key, count, 65, side.startX, side.startY, side.endX, side.endY, this.Battle)
        } else {
            middle := MainDeploymentMidpoint(side)
            DeploySinglePoint(key, middle.x, middle.y, this.Battle)
        }
        return true
    }

    DeploySpell(key, sideName, adbShiftPixels) {
        global Sides
        sideIndex := Integer(SubStr(sideName, 5))
        DeployShiftedSpellLine(key, 7, Sides[sideIndex], adbShiftPixels, 115, this.Battle)
        return true
    }

    RecordCompletedAttack(village) {
        global SessionCompletedAttacks
        if (village != "main" && village != "builder")
            throw Error("Completed attack village must be main or builder.")
        SessionCompletedAttacks += 1
        InactivityRecovery.MarkProgress()
        LogMessage(
            "Session completed attacks: " SessionCompletedAttacks
                " (latest: " village ")."
        )
        if SafeSleep(1000)
            ClearLiveTreatBoxIfPresent("post_attack", 4000)
        return SessionCompletedAttacks
    }

    ExitGameAfterTimer() {
        global ADBViewportLeft, ADBViewportTop
        global ADBViewportRight, ADBViewportBottom

        okayPoint := ResolveTimerExitOkayClientPoint(
            ADBViewportLeft,
            ADBViewportTop,
            ADBViewportRight,
            ADBViewportBottom
        )
        nominalPoint := ClientToADBPoint(okayPoint.x, okayPoint.y)
        LogMessage(
            "Timer exit: Okay target uses viewport-relative client ("
                okayPoint.x ", " okayPoint.y
                "), nominal ADB (" nominalPoint.x ", "
                nominalPoint.y ")."
        )
        LogMessage("Timer exit: sending Escape through ADB.")
        if !SendKey("ESCAPE")
            throw Error("Timer exit could not send Escape.")
        LogMessage(
            "Timer exit: tapping the green Okay button through ADB."
        )
        actualPoint := RunADBTapAt(
            okayPoint.x,
            okayPoint.y,
            650
        )
        if !IsObject(actualPoint)
            throw Error("Timer exit could not tap the Okay button.")
        LogMessage(
            "Timer exit Okay tap: client (" okayPoint.x ", "
                okayPoint.y "), nominal ADB (" nominalPoint.x ", "
                nominalPoint.y "), randomized ADB actually sent ("
                actualPoint.x ", " actualPoint.y ")."
        )
        return actualPoint
    }

    StopBot() {
        global IsRunning, IsBBRunning
        InactivityRecovery.Disarm()
        StopHabumiWatchdog()
        IsRunning := false
        IsBBRunning := false
        return true
    }
}

CompleteLiveGlobalCycle(village) {
    return ADBRefactorFlowAPI.RunCycleCompletion(
        LiveADBFlowPrimitives(),
        {currentVillage: village}
    )
}

FindReloadActionFromADBFrame(frame) {
    global ReconnectCropLeftRatio, ReconnectCropRightRatio
    global ReconnectCropTopRatio, ReconnectCropBottomRatio
    framePath := LiveADBFlowPrimitives().RequireFramePath(frame, "reload")
    viewport := GetADBClientViewportRect()

    AddVisualizerClientReadRegion(viewport.x + viewport.width / 2 - 15, viewport.y + viewport.height / 2 - 15, 31, 31)
    cardCheck := IsErrorCardColorMatch(framePath, viewport.x, viewport.y, viewport.width, viewport.height)
    allowFallbackOCR := frame.HasOwnProp("skipColorGate") && frame.skipColorGate
    if !cardCheck.isMatch {
        if !allowFallbackOCR {
            LogMessage("Reconnect card check: center color #191C1E matched " cardCheck.count "/" cardCheck.total " points; no error popup card (safe skip).")
            return false
        }
        LogMessage("Reconnect card check: center color #191C1E matched " cardCheck.count "/" cardCheck.total " points; running strict fallback OCR.")
    } else {
        LogMessage("Reconnect card check: center color #191C1E matched " cardCheck.count "/" cardCheck.total " points; error popup card DETECTED. Running OCR...")
    }

    searchX := Round(viewport.x + viewport.width * ReconnectCropLeftRatio)
    searchY := Round(viewport.y + viewport.height * ReconnectCropTopRatio)
    searchW := Max(1, Round(viewport.width * (ReconnectCropRightRatio - ReconnectCropLeftRatio)))
    searchH := Max(1, Round(viewport.height * (ReconnectCropBottomRatio - ReconnectCropTopRatio)))
    processId := DllCall("GetCurrentProcessId", "uint")
    imagePath := (
        A_Temp "\coc_reload_recovery_" processId "_"
            A_TickCount ".png"
    )
    try {
        adbCrop := SaveADBFrameRegionToPNG(
            framePath,
            searchX,
            searchY,
            searchW,
            searchH,
            imagePath
        )
        strictMode := !cardCheck.isMatch || (frame.HasOwnProp("inactivity") && frame.inactivity)
        ocrPasses := [{scale: 1.5, monochrome: 0}, {scale: 2.0, monochrome: 115}]
        if cardCheck.isMatch
            ocrPasses.Push({scale: 2.5, monochrome: 150})
        for pass in ocrPasses {
            ocrScale := pass.scale
            ocrOpts := pass.monochrome > 0 ? {scale: ocrScale, monochrome: pass.monochrome} : {scale: ocrScale}
            result := OCR.FromFile(imagePath, ocrOpts)
            prevWord := 0
            for word in result.Words {
                normalizedWord := NormalizeOCRFromFileWord(word, ocrScale)
                candidates := [normalizedWord]
                if IsObject(prevWord) {
                    pairedWord := CombineReloadWordPair(prevWord, normalizedWord)
                    if IsObject(pairedWord)
                        candidates.Push(pairedWord)
                }
                prevWord := normalizedWord
                for candidate in candidates {
                    matched := strictMode
                        ? IsInactivityAction(candidate, adbCrop.height)
                        : IsExplicitReloadActionText(candidate.text)
                    if !matched
                        continue
                    adbX := adbCrop.x + candidate.x + candidate.w / 2
                    adbY := adbCrop.y + candidate.y + candidate.h / 2
                    clientPoint := ADBFramePointToClient(
                        adbCrop,
                        candidate.x + candidate.w / 2,
                        candidate.y + candidate.h / 2
                    )
                    actionName := Trim(candidate.text, " `t`r`n")
                    LogMessage(
                        "Reconnect OCR: explicit action '" actionName
                            "' at ADB (" Round(adbX) ", " Round(adbY)
                            ") and client (" clientPoint.x ", " clientPoint.y ")."
                    )
                    return {
                        name: actionName,
                        adbX: adbX,
                        adbY: adbY,
                        x: clientPoint.x,
                        y: clientPoint.y
                    }
                }
            }
        }
        LogMessage("Reconnect OCR: no explicit Reload/Retry action found.")
        return false
    } finally {
        try FileDelete(imagePath)
    }
}

TapLiveReloadAction(action) {
    if (!IsObject(action)
        || !action.HasOwnProp("adbX")
        || !action.HasOwnProp("adbY")) {
        throw Error("Reload action is missing its direct ADB point.")
    }
    tapped := RunADBDirectTapAt(action.adbX, action.adbY, 300)
    if !IsObject(tapped)
        throw Error("Could not tap the explicit Reload/Retry action.")
    return tapped
}

RouteLiveVillage(village) {
    global IsRunning, IsBBRunning
    global StatusText, StartBtn, PauseBtn
    global ADBMainCalibrationVersion, ADBBBCalibrationVersion
    global ADB_COORDINATE_VERSION
    if (village == "main") {
        if (ADBMainCalibrationVersion != ADB_COORDINATE_VERSION) {
            throw Error(
                "Reconnect cannot route Main Village: calibration is "
                    "missing or stale."
            )
        }
        IsBBRunning := false
        IsRunning := true
        StatusText.Value := "Status: Running Main"
        LogMessage("Reconnect route: scheduling Main Village flow.")
        SetTimer(StartBotLoop, -10)
    } else if (village == "builder") {
        if (ADBBBCalibrationVersion != ADB_COORDINATE_VERSION) {
            throw Error(
                "Reconnect cannot route Builder Base: calibration is "
                    "missing or stale."
            )
        }
        IsRunning := false
        IsBBRunning := true
        StatusText.Value := "Status: Running BB"
        LogMessage("Reconnect route: scheduling Builder Base flow.")
        SetTimer(RunBuilderBaseLoop, -100)
    } else {
        throw Error("Reconnect route must be main or builder.")
    }
    StartBtn.Enabled := false
    PauseBtn.Enabled := true
    return true
}

StartBotLoop() {
    global IsRunning, IsBBRunning, SessionCompletedAttacks
    global CollectorCoords, EnableWallUpgrade, MinGold, MinElixir
    global TimerDurationMs, StatusText, StartBtn, PauseBtn
    static active := false
    if active {
        LogMessage("Main loop is already active; duplicate start ignored.")
        return
    }
    guard := BotRunGuard()
    active := true
    try {
        operations := CreateADBMainFlowSections(LiveADBFlowPrimitives())
        while IsRunning {
            state := GetLiveMainCycleState()
            try {
                ADBRefactorFlowAPI.RunMainLoop(operations, state)
            } catch ClashAppRecoveredError as err {
                LogMessage(err.Message)
                try {
                    operations.Do("return_main_home")
                } catch as recoveryError {
                    LogMessage("Recovery could not return home: " recoveryError.Message)
                    if InactivityRecovery.HandleFailure("Main Village recovery", recoveryError.Message)
                        break
                    IsRunning := false
                    StatusText.Value := "Status: Recovery Failed"
                }
            } catch as err {
                if BotRunGuard.Cancelled
                    break
                if BotRunGuard.ReloadRequested || InactivityRecovery.PendingRestart
                    break
                if !IsRunning
                    break
                if err is GameReloadedError {
                    InactivityRecovery.Restart()
                    break
                }
                try {
                    if RecoverHabumiAfterFlowError() {
                        LogMessage("Habumi recovered; restarting the interrupted Main cycle.")
                        continue
                    }
                } catch as recoveryError {
                    LogMessage("Habumi recovery failed: " recoveryError.Message)
                }
                if InactivityRecovery.HandleFailure("Main Village", err.Message)
                    break
                if IsRunning
                    LogMessage("Main Village flow stopped: " err.Message)
                StatusText.Value := "Status: Error (see activity log)"
                IsRunning := false
            }
        }
        if !IsBBRunning {
            if InactivityRecovery.PendingRestart {
                LogMessage("Main Village flow paused for automatic recovery.")
            } else {
                if !InStr(StatusText.Value, "Failed") && !InStr(StatusText.Value, "Error")
                    StatusText.Value := "Status: Idle"
                StartBtn.Enabled := true
                PauseBtn.Enabled := false
                LogMessage("Main Village flow ended.")
            }
        } else {
            LogMessage("Main Village flow handed control to Builder Base.")
        }
    } finally {
        active := false
    }
}
LegacyStartBotLoop() {
    global MAIN_SPELL_INWARD_OFFSET_PIXELS
    global IsRunning, StatusText, StartBtn, PauseBtn
    global AttackBtnX, AttackBtnY, FindMatchBtnX, FindMatchBtnY, AttackStartBtnX, AttackStartBtnY
    global ReturnHomeClickX, ReturnHomeClickY, BattleLoadDelay, ReturnHomeColor, ReturnHomeTolerance
    global EnableLootSearch, MinGold, MinElixir, NextMatchBtnX, NextMatchBtnY
    ; Check for game timeout immediately before doing anything else
    LastTimeoutCheck := A_TickCount
    CheckGameTimeout(true)
    ; Send an ADB tap without activating the emulator window.
    LogMessage("Performing initial ADB focus clicks inside viewport...")
    ClearingClick()
    Loop {
        if !IsRunning
            break
        ; Check for game timeout every 20 minutes (before anything else in the loop)
        if (A_TickCount - LastTimeoutCheck > 1200000) { ; 20 minutes
            LastTimeoutCheck := A_TickCount
            CheckGameTimeout()
            if !IsRunning
                break
        }
        ; 1. Clearing Click to close any open menus
        ClearingClick()
        ; 3. Reset viewport before resource collection
        ResetViewport()
        ; Check if Auto-Stop Timer has elapsed
        if IsTimerUp() {
            LogMessage("Auto-Stop Timer elapsed! Stopping bot after cycle completed.")
            PauseBot()
            break
        }
        ; Collector resource farming (1 in 2 chance for testing)
        CollectResources()

        if !IsRunning
            break
        ; Lab upgrade farming
        if !IsLabBusy() {
            thresholdFrame := CaptureADBFrame(true)
            elixirFilled := IsElixirBarFilled(ElixirBarThreshX, ElixirBarThreshY, thresholdFrame)
            darkFilled := IsDarkElixirBarFilled(DarkElixirBarThreshX, DarkElixirBarThreshY, thresholdFrame)
            LogMessage(Format("Lab Upgrade Threshold Check: Elixir={}, DarkElixir={}", elixirFilled ? "YES" : "NO", darkFilled ? "YES" : "NO"))
            if (elixirFilled && darkFilled) {
                UpgradeLab()
            }
        }
        if !IsRunning
            break

        ; Building upgrades farming (triggered if there is a free builder and all three resources are filled)
        if CanUpgradeBuilding() {
            thresholdFrame := CaptureADBFrame(true)
            goldFilled := IsGoldBarFilled(GoldBarThreshX, GoldBarThreshY, thresholdFrame)
            elixirFilled := IsElixirBarFilled(ElixirBarThreshX, ElixirBarThreshY, thresholdFrame)
            darkFilled := IsDarkElixirBarFilled(DarkElixirBarThreshX, DarkElixirBarThreshY, thresholdFrame)
            LogMessage(Format("Building Upgrade Threshold Check: Gold={}, Elixir={}, DarkElixir={}", goldFilled ? "YES" : "NO", elixirFilled ? "YES" : "NO", darkFilled ? "YES" : "NO"))
            if (goldFilled && elixirFilled && darkFilled) {
                UpgradeBuilding()
            }
        }
        if !IsRunning
            break
        ; Wall upgrades farming
        UpgradeWalls()
        if !IsRunning
            break
        ; Step 1: Click the bottom-left "Attack" button (from Home Village)
        LogMessage("Step 1: Clicking Attack...")
        ADBClickPoint(AttackBtnX, AttackBtnY)
        if !SafeSleep(800)
            break
        ; Step 2: Click the gold "Find a Match" button (from Multiplayer dialog)
        LogMessage("Step 2: Clicking Find a Match...")
        ADBClickPoint(FindMatchBtnX, FindMatchBtnY)
        if !SafeSleep(1000) ; Wait for My Army dialog to open fully
            break
        ; Step 3: Click the green "Attack!" button (from My Army dialog)
        LogMessage("Step 3: Clicking Green Attack...")
        ADBClickPoint(AttackStartBtnX, AttackStartBtnY)
        LogMessage("Waiting 7s for matchmaking transition...")
        if !SafeSleep(7000)
            break
        ; Verify we successfully left the Home Village (menus didn't get stuck)
        if IsAtHomeVillage() {
            LogMessage("WARNING: Failed to enter matchmaking search. Menu click missed. Retrying...")
            continue
        }
    WaitForClouds:
        if AreCloudsPresent() {
            LogMessage("Step 4: Waiting for match / clouds to clear...")
            while AreCloudsPresent() {
                if !SafeSleep(5000)
                    goto LoopExit
                CheckGameTimeout()
            }
        }
        ; Check if we were kicked back to the Home Village (e.g. out of gold or error)
        if IsAtHomeVillage() {
            LogMessage("Farming: Detected back at Home Village during match search. Restarting cycle...")
            continue
        }
        ; Wait for enemy layout to render
        LogMessage("Waiting for map to load...")
        if !SafeSleep(BattleLoadDelay)
            break
        ; (Loot check moved to after ResetViewport so OCR runs on a calibrated view)
        ; Step 5: Choose a random side for the attack sequence
        sideIndex := Random(1, 4)
        side := Sides[sideIndex]
        lineStartX := side.startX
        lineStartY := side.startY
        lineEndX := side.endX
        lineEndY := side.endY
        ; Use the outer start point for single hero/siege deployments to stay far outside the red zone
        midX := lineStartX
        midY := lineStartY
        LogMessage("Step 5: Selected Side " sideIndex " for deployment.")
        ; Reset viewport in battle so that the deployment lines align with calibration
        ResetViewport()
        ; Optional OCR Loot search check (after viewport calibration for cleaner OCR)
        if EnableLootSearch {
            LogMessage("Farming: Scanning base loot amounts (post-viewport)...")
            if !SafeSleep(800) ; Wait for numbers to render fully
                break
            loot := ReadLootFromADBFrame(CaptureADBFrame(true))
            gold := loot.gold.value, elixir := loot.elixir.value
            if !EvaluateLootAttackDecision(loot.gold, loot.elixir, MinGold, MinElixir).attack {
                if IsAtHomeVillage() {
                    LogMessage("Farming: Detected Home Village during search. Restarting cycle...")
                    continue
                }
                LogMessage(Format("Farming: Loot too low (G:{}/E:{}). Skipping base...", gold, elixir))
                ADBClickPoint(NextMatchBtnX, NextMatchBtnY)
                if !SafeSleep(1500) ; Wait for cloud transition to start
                    break
                goto WaitForClouds
            }
            LogMessage(Format("Farming: Loot threshold met (G:{}/E:{}). Launching attack!", gold, elixir))
        }
        for slot, clicks in ConfiguredTroopCounts() {
            if clicks > 0
                DeployTroopLine(String(slot), clicks, Max(20, 2000 // clicks), lineStartX, lineStartY, lineEndX, lineEndY)
            if !IsRunning
                break
        }
        if !IsRunning
            break
        ; 4. Deploy Siege Machine (z)
        LogMessage("Deploying Siege Machine (z)...")
        DeploySinglePoint("z", midX, midY)
        if !IsRunning
            break
        ; 5. Deploy Heroes (q, w, e, r)
        LogMessage("Deploying Heroes (q, w, e, r)...")
        DeploySinglePoint("q", midX, midY)
        DeploySinglePoint("w", midX, midY)
        DeploySinglePoint("e", midX, midY)
        DeploySinglePoint("r", midX, midY)
        if !IsRunning
            break
        ; 6. Deploy Spell (a)
        LogMessage("Deploying Spell (a)...")
        DeployShiftedSpellLine("a", 7, side, MAIN_SPELL_INWARD_OFFSET_PIXELS, 750)
        if !IsRunning
            break
        ; Step 6: Wait for battle to progress, then trigger Hero abilities via ADB
        LogMessage("Step 6: Battle in progress... waiting 30s")
        if !SafeSleep(30000)
            break
        LogMessage("Triggering Hero Abilities via background ADB (q, w, e, r)...")
        SendKey("q")
        SendKey("w")
        SendKey("e")
        SendKey("r")
        LogMessage("Step 6: Periodically checking for Return Home...")
        while !IsAtHomeVillage() {
            if !IsRunning
                goto LoopExit
            ADBClickPoint(ReturnHomeClickX, ReturnHomeClickY)
            if !SafeSleep(2000)
                goto LoopExit
            ; Unconditionally click where the Star Bonus "Okay" button would be.
            ADBClickFraction(0.5, 0.77)
            SafeSleep(400)
            ; Dismiss Star Bonus or other post-battle popup screens
            ClearingClick()
            if IsAtHomeVillage()
                break
            CheckGameTimeout()
            ; Wait the rest of the ~15s cycle before clicking again
            if !SafeSleep(Random(12000, 14000))
                goto LoopExit
        }
        LogMessage("Step 7: Back at Home Village! Reloading...")
        if !SafeSleep(2000)
            break
        LogMessage("Cycle completed successfully. Starting next cycle.")
    }
LoopExit:
    ; Reset UI buttons and status
    IsRunning := false
    StatusText.Text := "STATUS: IDLE"
    StatusText.SetFont("cDefault")
    StartBtn.Enabled := true
    PauseBtn.Enabled := false
    LogMessage("Bot loop stopped.")
}
IsTimerUp() {
    global TimerDurationMs, TimerStartTick
    if (TimerDurationMs <= 0)
        return false
    elapsed := A_TickCount - TimerStartTick
    return elapsed >= TimerDurationMs
}

; ==============================================================================
; HELPER FUNCTIONS
; ==============================================================================
ClearingClick() {
    return FlowClearTap()
}

FlowClearTap() {
    ; Close any open right-side builder drawer first so tapping under Shop
    ; cannot hit an upgrade row, then tap the open gap under Shop twice
    ; (Shop spans ~0.45h-0.56h; clear gap spans ~0.58h-0.76h), and close
    ; the drawer again if dismissing a modal revealed it.
    try {
        framePath := CaptureADBFrame(true)
        if FileExist(framePath) && IsBuildingDrawerOpen(FramePixels(framePath))
            CloseDrawer()
    }
    viewport := GetADBClientViewportRect()
    clearX := viewport.x + viewport.width - viewport.height * .05
    clearY := viewport.y + viewport.height * .65
    ok := RunADBTapAt(clearX, clearY, 80)
    if ok && SafeFlowWait(220)
        ok := RunADBTapAt(clearX, clearY, 80)
    if ok && SafeFlowWait(220) {
        try {
            framePath := CaptureADBFrame(true)
            if FileExist(framePath) && IsBuildingDrawerOpen(FramePixels(framePath))
                CloseDrawer()
        }
    }
    return ok
}

FlowClearTapFallback() {
    ; Fallback clear when village detection still fails: close any open
    ; drawer, then tap two distinct points in the empty gap under Shop
    ; (Shop spans ~0.45h-0.56h; clear gap spans ~0.58h-0.74h; avoids left-side War icon).
    try {
        framePath := CaptureADBFrame(true)
        if FileExist(framePath) && IsBuildingDrawerOpen(FramePixels(framePath))
            CloseDrawer()
    }
    viewport := GetADBClientViewportRect()
    clearX := viewport.x + viewport.width - viewport.height * .05
    ok := RunADBTapAt(clearX, viewport.y + viewport.height * .65, 80)
    if ok && SafeFlowWait(220)
        ok := RunADBTapAt(clearX, viewport.y + viewport.height * .61, 80)
    return ok
}

ClearLiveTreatBoxIfPresent(stageLabel := "", waitForPopupMs := 0) {
    global ReturnHomeClickX, ReturnHomeClickY, IsRunning, IsBBRunning, IsStarting
    clearedAny := false
    justClaimed := false
    afterClaimPolls := 0
    justTappedTreat := false
    settlePolls := 0
    claimAttempts := 0
    treatBurstCount := 0
    continueTapCount := 0
    watchDeadline := waitForPopupMs > 0 ? A_TickCount + waitForPopupMs : 0
    Loop 40 {
        if BotRunGuard.Cancelled || BotRunGuard.ReloadRequested || !(IsRunning || IsBBRunning || IsStarting)
            return clearedAny
        screen := ""
        try screen := BattleScreen.Capture()
        catch
            return clearedAny
        if !IsObject(screen)
            return clearedAny
        prefoundClaim := false
        claimFrame := ""
        treatState := screen.TreatState()
        if (treatState == "" && !screen.InBattle() && screen.Village() == "battle"
            && !screen.Results() && screen.HasCenteredGreenButton()) {
            try {
                claimFrame := CaptureADBFrame(true)
                prefoundClaim := FindStarBonusClaimPointInFrame(claimFrame, false)
                if IsObject(prefoundClaim)
                    treatState := "star_bonus"
            } catch {
                ; Ignore OCR probe failure on ambiguous screens.
            }
        }
        if (treatState == "" && !screen.InBattle() && screen.Village() == "battle" && !screen.Results()) {
            try {
                if (claimFrame == "" || !FileExist(claimFrame))
                    claimFrame := CaptureADBFrame(true)
                if FileExist(claimFrame) {
                    ocrText := OCR.FromFile(claimFrame, {lang: "en-US"}).Text
                    if !RegExMatch(ocrText, "i)\b(loading|downloading content|reload|reconnect|connection lost|try again|attack|battle|shop|surrender|end battle)\b") {
                        if RegExMatch(ocrText, "i)\bclaim\b") {
                            prefoundClaim := FindStarBonusClaimPointInFrame(claimFrame, false)
                            if IsObject(prefoundClaim)
                                treatState := "star_bonus"
                        } else if RegExMatch(ocrText, "i)\bcontinue\b") {
                            treatState := "continue"
                        } else if RegExMatch(ocrText, "i)\b(tap\s+to|chest|treasure|treat|magic\s+snack|common|rare|epic|legendary|collect\s+rewards)\b") {
                            treatState := "treat"
                        }
                    }
                }
            } catch {
                ; Ignore OCR fallback failure on ambiguous screens.
            }
        }
        if (treatState == "") {
            village := screen.Village()
            if (village == "main" || village == "builder")
                justTappedTreat := false
            if (justClaimed && afterClaimPolls < 4) {
                afterClaimPolls += 1
                if !SafeSleep(800)
                    return clearedAny
                continue
            }
            if (justTappedTreat && village == "battle" && settlePolls < 3) {
                settlePolls += 1
                if !SafeSleep(650)
                    return clearedAny
                continue
            }
            if (!clearedAny && watchDeadline > 0 && A_TickCount < watchDeadline) {
                if !SafeSleep(750)
                    return clearedAny
                continue
            }
            return clearedAny
        }
        clearedAny := true
        if (treatState == "star_bonus") {
            if (claimAttempts >= 2)
                return clearedAny
            forceOCR := (claimAttempts > 0)
            claimAttempts += 1
            LogMessage("Star Bonus modal detected (" stageLabel "): tapping Claim.")
            try {
                if !ResolveAndTapStarBonusClaim(screen, forceOCR, prefoundClaim)
                    return clearedAny
            } catch as err {
                LogMessage("Star Bonus Claim failed (" stageLabel "): " err.Message)
                return clearedAny
            }
            justClaimed := true
            afterClaimPolls := 0
            justTappedTreat := false
            if !SafeSleep(1200)
                return clearedAny
            continue
        }
        justClaimed := false
        if (treatState == "continue") {
            if (continueTapCount >= 4)
                return clearedAny
            continueTapCount += 1
            justTappedTreat := true
            settlePolls := 0
            LogMessage("Treat room detected (" stageLabel ", continue): tapping Return Home (" continueTapCount ").")
            BotRunGuard.Check()
            RunADBTapAt(ReturnHomeClickX, ReturnHomeClickY, 200)
            if !SafeSleep(800)
                return clearedAny
            continue
        }
        if (treatBurstCount >= 3)
            return clearedAny
        treatBurstCount += 1
        justTappedTreat := true
        settlePolls := 0
        Loop 8 {
            if BotRunGuard.Cancelled || BotRunGuard.ReloadRequested || !(IsRunning || IsBBRunning || IsStarting)
                return clearedAny
            BotRunGuard.Check()
            LogMessage("Treat room detected (" stageLabel ", " treatState "): unconditional tap " A_Index "/8 (burst " treatBurstCount ").")
            RunADBTapAt(ReturnHomeClickX, ReturnHomeClickY, 200)
            if !SafeSleep(A_Index < 8 ? 550 : 800)
                return clearedAny
        }
    }
    return clearedAny
}

SafeSleep(ms) {
    global IsRunning, IsBBRunning, IsStarting
    deadline := A_TickCount + ms
    while (remaining := deadline - A_TickCount) > 0 {
        if BotRunGuard.Cancelled || BotRunGuard.ReloadRequested || !(IsRunning || IsBBRunning || IsStarting)
            return false
        Sleep Min(25, remaining)
    }
    return !BotRunGuard.Cancelled && !BotRunGuard.ReloadRequested && (IsRunning || IsBBRunning || IsStarting)
}

SafeFlowWait(intendedDelayMs) {
    timing := GetADBActionTiming(intendedDelayMs)
    if !SafeSleep(timing.PreDelay)
        return false
    jitter := Random(timing.JitterMin, timing.JitterMax)
    return jitter == 0 ? true : SafeSleep(jitter)
}

RandomizedDelay(intendedDelayMs) {
    timing := GetADBActionTiming(intendedDelayMs)
    if (timing.PreDelay > 0)
        Sleep(timing.PreDelay)
    jitter := Random(timing.JitterMin, timing.JitterMax)
    if (jitter > 0)
        Sleep(jitter)
}

RandomADBClick(x, y, delta) {
    return RunADBTapAt(Round(x), Round(y), 100)
}
ADBClickPoint(x, y, delta := "") {
    return RandomADBClick(x, y, delta)
}
ADBClickFraction(xRatio, yRatio, delta := "") {
    point := ClientViewportPointFromFraction(xRatio, yRatio)
    return ADBClickPoint(point.x, point.y, delta)
}
ClientClickPoint(x, y, delta := "") {
    return ADBClickPoint(x, y, delta)
}
SelectBattleSlot(keyOrSlot) {
    static slotMap := Map(
        "1", {x: 167, y: 734},
        "2", {x: 252, y: 734},
        "3", {x: 339, y: 734},
        "z", {x: 429, y: 734}, "4", {x: 429, y: 734},
        "q", {x: 526, y: 734}, "5", {x: 526, y: 734},
        "w", {x: 616, y: 734}, "6", {x: 616, y: 734},
        "e", {x: 710, y: 734}, "7", {x: 710, y: 734},
        "r", {x: 800, y: 734}, "8", {x: 800, y: 734},
        "a", {x: 893, y: 734}, "9", {x: 893, y: 734}
    )
    lowerKey := StrLower(keyOrSlot)
    if slotMap.Has(lowerKey) {
        pt := slotMap[lowerKey]
        display := GetADBDisplaySize()
        RunADBDirectTapAt(Round(pt.x * display.width / 1280), Round(pt.y * display.height / 800), 50)
    }
}

SendKey(keyName) {
    try {
        global ADBProvider, GPGDE_PROVIDER
        ; Google Play Games displays native shortcuts. An extra 1280x800
        ; slot tap hits the map on a 1920x1080 display.
        if ADBProvider != GPGDE_PROVIDER
            SelectBattleSlot(keyName)
        interaction := CreateLiveADBClientInteraction()
        keyCode := RegExMatch(keyName, "^\d$") ? "KEYCODE_" keyName : "KEYCODE_" StrUpper(keyName)
        WaitForADBActionPreDelay(50)
        interaction.KeyEvent(keyCode, 50)
        return true
    } catch as err {
        LogMessage("ADB key failed: " err.Message)
        return false
    }
}
DeployTroopLine(hotkeyName, clickCount, delayMs, startX, startY, endX, endY, battle := "") {
    DeployMainLine(hotkeyName, clickCount, startX, startY, endX, endY, delayMs, 0, battle)
}
DeploySinglePoint(hotkeyName, x, y, battle := "") {
    DeployMainLine(hotkeyName, 1, x, y, x, y, 100, 0, battle)
}
DeployShiftedSpellLine(hotkeyName, clickCount, side, adbShiftPixels, clickDelay := 115, battle := "") {
    DeployMainLine(hotkeyName, clickCount, side.startX, side.startY, side.endX, side.endY,
        clickDelay, adbShiftPixels, battle)
}

AreCloudsPresent() {
    framePath := CaptureADBFrame(true)
    if !FileExist(framePath)
        return false
    return AreCloudsPresentInADBFrame(framePath)
}
IsAtHomeVillage() {
    return DetectVillageFromADBFrame(CaptureADBFrame(true)) == "main"
}

IsAtBuilderBase() {
    return DetectVillageFromADBFrame(CaptureADBFrame(true)) == "builder"
}
DeployBBTroops(side, phase) {
    global DeployDelta, BBClickCount, IsBBRunning, ADBProvider, GPGDE_PROVIDER
    keys := (ADBProvider == GPGDE_PROVIDER)
        ? ["q", "1", "2", "3", "4", "5", "6", "7", "8"]
        : ["1", "2", "3", "4", "5", "6", "7", "8", "9"]
    numKeys := keys.Length
    LogMessage(Format("Starting Phase {} troop deployment ({} slots)...", phase, numKeys))
    for keyIndex, key in keys {
        BotRunGuard.Check()
        if !IsBBRunning
            return
        LogMessage(Format("Phase {} Troop Slot {}/{} (Key: '{}')", phase, keyIndex, numKeys, key))
        SendKey(key)
        if !SafeSleep(175)
            return
        slotT := (keyIndex - 1) * 0.1
        clickCount := BBClickCount
        Loop clickCount {
            BotRunGuard.Check()
            if !IsBBRunning
                return
            t := slotT
            if (clickCount > 1) {
                spread := 0.15 / (clickCount - 1)
                t := slotT - 0.075 + (A_Index - 1) * spread
                t := Max(0.0, Min(1.0, t))
            }
            rx := side.startX + t * (side.endX - side.startX)
            ry := side.startY + t * (side.endY - side.startY)
            viewport := GetADBClientViewportRect()
            ry := Min(ry, Round(viewport.y + viewport.height * 0.83))
            RandomADBClick(rx, ry, DeployDelta)
            if !SafeSleep(100)
                return
        }
    }
    LogMessage(Format("Phase {} troop deployment complete.", phase))
}
class LiveBuilderBasePrimitives {
    __New() {
        this.DeploymentPhase := 0
        this.FirstDropTick := 0
        this.LastSpeedTap := 0
    }

    Do(name, args*) {
        BotRunGuard.Check()
        CheckClashAppBeforeFlow(name)
        BotRunGuard.Check()
        InactivityRecovery.Check(name)
        BotRunGuard.Check()
        switch name {
            case "log":
                LogMessage(args[1])
                return true
            case "is_builder_running":
                global IsBBRunning
                return IsBBRunning
            case "tap_builder_attack":
                global IsBBRunning
                this.DeploymentPhase := 0
                this.FirstDropTick := 0
                this.LastSpeedTap := 0
                viewport := GetADBClientViewportRect()
                battleX := viewport.x + viewport.height * 0.098
                battleY := viewport.y + viewport.height * 0.912
                framePath := CaptureADBFrame(true)
                if FileExist(framePath) {
                    screen := BattleScreen(framePath)
                    if screen.BuilderFindNow() {
                        LogMessage("Builder Base: Start Attack dialog already open.")
                        return true
                    }
                    if screen.Village() != "builder" {
                        LogMessage("Builder Base: dismissing stray screen before tapping Battle.")
                        FlowClearTap()
                        if !SafeSleep(400)
                            return false
                    }
                }
                Loop 2 {
                    BotRunGuard.Check()
                    if !IsBBRunning
                        return false
                    LogMessage("Builder Base: tapping Battle button (attempt " A_Index "/2).")
                    if !RunADBTapAt(battleX, battleY, 300)
                        continue
                    Loop 5 {
                        if !SafeSleep(500)
                            return false
                        BotRunGuard.Check()
                        if !IsBBRunning
                            return false
                        pollFrame := CaptureADBFrame(true)
                        if FileExist(pollFrame) && BattleScreen(pollFrame).BuilderFindNow() {
                            LogMessage("Builder Base: Start Attack modal opened.")
                            return true
                        }
                    }
                }
                throw Error("Builder Base Start Attack modal did not open.")
            case "tap_builder_find_match":
                global IsBBRunning
                findBtn := false
                framePath := ""
                Loop 3 {
                    BotRunGuard.Check()
                    if !IsBBRunning
                        return false
                    framePath := CaptureADBFrame(true)
                    if FileExist(framePath) {
                        findBtn := BattleScreen(framePath).BuilderFindNow()
                        if findBtn
                            break
                    }
                    if A_Index < 3 && !SafeSleep(400)
                        return false
                }
                if findBtn {
                    LogMessage("Builder Base: tapping Find Now!")
                    RunADBDirectTapAt(findBtn.x, findBtn.y, 200)
                } else {
                    if FileExist(framePath) && BattleScreen(framePath).Village() == "builder"
                        throw Error("Builder Base Start Attack modal closed before Find Now.")
                    viewport := GetADBClientViewportRect()
                    LogMessage("Builder Base: tapping Find Now! fallback point.")
                    RunADBTapAt(
                        viewport.x + viewport.width / 2 + viewport.height * 0.414,
                        viewport.y + viewport.height * 0.650,
                        300
                    )
                }
                modalClosed := false
                retriedTap := false
                Loop 5 {
                    if !SafeSleep(500)
                        return false
                    BotRunGuard.Check()
                    if !IsBBRunning
                        return false
                    pollFrame := CaptureADBFrame(true)
                    if !FileExist(pollFrame)
                        continue
                    pollScreen := BattleScreen(pollFrame)
                    if !pollScreen.BuilderFindNow() {
                        if pollScreen.Village() == "builder"
                            throw Error("Builder Base returned to home after tapping Find Now.")
                        modalClosed := true
                        break
                    }
                    if !retriedTap && A_Index >= 2 {
                        retriedTap := true
                        retryBtn := pollScreen.BuilderFindNow()
                        if retryBtn {
                            LogMessage("Builder Base: Start Attack still open; retrying Find Now!")
                            RunADBDirectTapAt(retryBtn.x, retryBtn.y, 200)
                        }
                    }
                }
                if !modalClosed
                    throw Error("Builder Base Start Attack modal did not close after Find Now.")
                Loop 30 {
                    BotRunGuard.Check()
                    if !IsBBRunning
                        return false
                    mmFrame := CaptureADBFrame(true)
                    if FileExist(mmFrame) {
                        mmScreen := BattleScreen(mmFrame)
                        if mmScreen.Village() == "builder"
                            throw Error("Builder Base returned to home before battle started.")
                        if !mmScreen.BuilderMatchmaking()
                            break
                    }
                    if !SafeSleep(1000)
                        return false
                }
                return true
            case "wait":
                return SafeSleep(args[1])
            case "prepare_builder_viewport":
                ZoomOutBB()
                return true
            case "random_builder_side":
                global BBSides
                if (BBSides.Length == 0)
                    throw Error("No calibrated Builder Base deployment sides exist.")
                return Random(1, BBSides.Length)
            case "deploy_builder_troops":
                global BBSides
                sideIndex := args[1]
                if (sideIndex < 1 || sideIndex > BBSides.Length)
                    throw Error("Builder Base deployment side is invalid.")
                this.DeploymentPhase := this.DeploymentPhase == 1 ? 2 : 1
                this.FirstDropTick := A_TickCount
                this.LastSpeedTap := 0
                DeployBBTroops(
                    BBSides[sideIndex],
                    this.DeploymentPhase
                )
                return true
            case "capture_builder_frame":
                return CaptureLiveBuilderBaseFrame(args[1])
            case "check_builder_speed":
                now := A_TickCount
                if (!this.FirstDropTick || now - this.FirstDropTick < 120000)
                    return true
                if (this.LastSpeedTap && now - this.LastSpeedTap < 3000)
                    return true
                screen := BattleScreen(args[1].path)
                if (button := screen.OneX()) {
                    this.LastSpeedTap := now
                    if RunADBDirectTapAt(button.x, button.y)
                        LogMessage("Builder Base: tapped 1x -> 4x after two minutes.")
                }
                return true
            case "analyze_builder_three_stars":
                return AnalyzeLiveBuilderBaseThreeStars(args[1])
            case "tap_return_home":
                global ReturnHomeClickX, ReturnHomeClickY
                return RunADBTapAt(
                    ReturnHomeClickX,
                    ReturnHomeClickY,
                    300
                )
            case "detect_builder_home_from_frame":
                return DetectLiveBuilderBaseHome(args[1])
            case "complete_global_cycle":
                return CompleteLiveGlobalCycle(args[1])
        }
        throw Error("Unknown live Builder Base operation: " name)
    }
}

CaptureLiveBuilderBaseFrame(section) {
    if (section == "")
        throw Error("A Builder Base capture section is required.")
    framePath := CaptureADBFrame(true)
    if !IsLiveBuilderBasePNG(framePath) {
        LogMessage(
            "Fresh Builder Base " section
                " frame was invalid; retrying synchronously."
        )
        return false
    }
    return {
        valid: true,
        path: framePath,
        section: section,
        capturedAt: A_TickCount
    }
}

IsLiveBuilderBasePNG(framePath) {
    if (framePath == "" || !FileExist(framePath) || FileGetSize(framePath) < 8)
        return false
    file := FileOpen(framePath, "r")
    if !IsObject(file)
        return false
    expected := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    try {
        Loop 8 {
            if (file.ReadUChar() != expected[A_Index])
                return false
        }
        return true
    } finally {
        file.Close()
    }
}

AnalyzeLiveBuilderBaseThreeStars(frame) {
    global BBStar1X, BBStar1Y, BBStar2X, BBStar2Y, BBStar3X, BBStar3Y
    if !IsObject(frame) || !frame.HasOwnProp("path") || !IsLiveBuilderBasePNG(frame.path)
        return false
    points := [
        ClientToADBPoint(BBStar1X, BBStar1Y),
        ClientToADBPoint(BBStar2X, BBStar2Y),
        ClientToADBPoint(BBStar3X, BBStar3Y)
    ]
    screen := FramePixels(frame.path)
    result := ReadBuilderStars(screen, points)
    for index, point in points {
        LogMessage(Format("Builder Base star {}: #{:06X} at ADB({},{}) {}.",
            index, screen.Pixel(point.x, point.y), point.x, point.y, result.states[index]))
    }
    LogMessage("Builder Base stage one: " result.bronze "/3 bronze.")
    return result.bronze == 3
}

DetectLiveBuilderBaseHome(frame) {
    if !IsObject(frame) || !frame.HasOwnProp("path")
        return false
    if !IsLiveBuilderBasePNG(frame.path)
        return false
    return DetectVillageFromADBFrame(frame.path) == "builder"
}

RunBuilderBaseLoop() {
    global IsRunning, IsBBRunning, StatusText, StartBtn, PauseBtn
    guard := BotRunGuard()
    LogMessage("--- Starting Builder Base Loop ---")
    try {
        flow := BuilderBaseFlow(LiveBuilderBasePrimitives())
        flow.RunLoop()
    } catch ClashAppRecoveredError as err {
        LogMessage(err.Message)
        if !InactivityRecovery.ScheduleRestart(100, "Builder Base app recovered")
            StatusText.Value := "Status: Recovery Failed"
    } catch as err {
        if BotRunGuard.Cancelled
            return
        if BotRunGuard.ReloadRequested || InactivityRecovery.PendingRestart
            return
        if !IsBBRunning
            return
        if err is GameReloadedError {
            InactivityRecovery.Restart()
            return
        }
        try {
            if RecoverHabumiAfterFlowError() {
                LogMessage("Habumi recovered; restarting Builder Base startup.")
                InactivityRecovery.ScheduleRestart(100, "Habumi Builder Base recovery")
                return
            }
        } catch as recoveryError {
            LogMessage("Habumi recovery failed: " recoveryError.Message)
        }
        if InactivityRecovery.HandleFailure("Builder Base", err.Message)
            return
        StatusText.Value := "Status: Error (see activity log)"
        LogMessage(
            "Builder Base loop failed: " err.Message
                " | " err.File ":" err.Line
        )
    } finally {
        LogMessage("--- Builder Base Loop Stopped ---")
        IsBBRunning := false
        if !IsRunning {
            if InactivityRecovery.PendingRestart {
                LogMessage("Builder Base flow paused for automatic recovery.")
            } else {
                if !InStr(StatusText.Value, "Error") && !InStr(StatusText.Value, "Failed")
                    StatusText.Value := "Status: Stopped"
                StartBtn.Enabled := true
                PauseBtn.Enabled := false
            }
        } else {
            LogMessage("Builder Base flow handed control to Main Village.")
        }
    }
}
ResetViewport() {
    global IsRunning, IsCalibrating, IsStarting
    try {
        viewport := GetADBClientViewportRect()
        LogMessage("Viewport: Zooming all the way out...")
        RunADBPinchAt(viewport.x + viewport.width // 2, viewport.y + viewport.height // 2, 300)
        RandomizedDelay(300)
        LogMessage("Viewport: Scrolling to top-left corner...")
        Loop 3 {
            if !IsRunning && !IsCalibrating && !IsStarting
                break
            RunADBSwipeAt(
                Round(viewport.x + viewport.width * 0.25), Round(viewport.y + viewport.height * 0.25),
                Round(viewport.x + viewport.width * 0.75), Round(viewport.y + viewport.height * 0.75),
                200,
                100
            )
            RandomizedDelay(100)
        }
        RandomizedDelay(300)
    } catch as err {
        LogMessage("ResetViewport warning: " err.Message)
    }
}
ZoomOutBB() {
    viewport := GetADBClientViewportRect()
    LogMessage("Viewport: Zooming all the way out for Builder Base...")
    RunADBPinchAt(viewport.x + viewport.width // 2, viewport.y + viewport.height // 2, 300)
    SafeFlowWait(300)
}
ShowToolTip(message) {
    ToolTip message
    SetTimer () => ToolTip(), -3000
}
; ==============================================================================
; HOTKEYS AND CONTEXT SENSITIVITY
; ==============================================================================
#HotIf IsCalibrating
Space:: {
    global CalibStep, IsCalibrating, CollectorCoords, IsWaitingForReset
    global PendingViewportLeft, PendingViewportTop
    global ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom
    global ADBViewportClientWidth, ADBViewportClientHeight, ADBViewportProvider, ADBViewportSerial
    global ADBViewportVersion, ADB_VIEWPORT_VERSION, ADBProvider
    global TargetWindowTitle
    global AttackBtnX, AttackBtnY, FindMatchBtnX, FindMatchBtnY, AttackStartBtnX, AttackStartBtnY
    global ReturnHomeClickX, ReturnHomeClickY, ReturnHomeColor
    global WarLogoX, WarLogoY, WarLogoColor
    global BuilderFaceX, BuilderFaceY, BuilderMenuBottomX, BuilderMenuBottomY, LabFaceX, LabFaceY, UpgradeConfirmX, UpgradeConfirmY
    global DarkElixirBarThreshX, DarkElixirBarThreshY, GoldBarThreshX, GoldBarThreshY, ElixirBarThreshX, ElixirBarThreshY
    global GoldAreaX, GoldAreaY, GoldAreaW, GoldAreaH
    global ElixirAreaX, ElixirAreaY, ElixirAreaW, ElixirAreaH
    global GoldIconX, GoldIconY, ElixirIconX, ElixirIconY
    global NextMatchBtnX, NextMatchBtnY
    global UpgradeMoreBtnX, UpgradeMoreBtnY, AddWall1X, AddWall1Y, RemoveWallX, RemoveWallY, GoldUpgradeX, GoldUpgradeY, ElixirUpgradeX, ElixirUpgradeY
    global Side1StartX, Side1StartY, Side1EndX, Side1EndY
    global Side2StartX, Side2StartY, Side2EndX, Side2EndY
    global Side3StartX, Side3StartY, Side3EndX, Side3EndY
    global Side4StartX, Side4StartY, Side4EndX, Side4EndY
    global Sides
    if IsWaitingForReset {
        if (CalibStep == 21) {
            RunSidesReset()
            return
        } else if (CalibStep == 30) {
            RunCollectorReset()
            return
        }
        return
    }
    CoordMode "Mouse", "Client"
    targetHwnd := FindTargetWindow()
    if !targetHwnd {
        LogMessage("Calibration Error: Target window not found.")
        return
    }
    WinGetClientPos ,, &clientWidth, &clientHeight, targetHwnd
    MouseGetPos &mx, &my
    if (CalibStep == 1) {
        if (mx < 0 || my < 0) {
            LogMessage(Format("Calibration Error: Top-left point ({}, {}) cannot be negative.", mx, my))
            return
        }
        PendingViewportLeft := mx
        PendingViewportTop := my
        LogMessage(Format("Calibrated Android viewport top-left: {}, {}", mx, my))
        CalibStep := 2
        UpdateCalibrationUI()
        return
    }
    if (CalibStep == 2) {
        if (mx <= PendingViewportLeft || my <= PendingViewportTop) {
            LogMessage(Format("Calibration Error: Bottom-right ({}, {}) must be below and to the right of top-left ({}, {}).", mx, my, PendingViewportLeft, PendingViewportTop))
            ShowToolTip(Format("Bottom-right must be below/right of ({}, {}). Select again.", PendingViewportLeft, PendingViewportTop))
            return
        }
        if (clientWidth <= mx)
            clientWidth := mx + 1
        if (clientHeight <= my)
            clientHeight := my + 1

        if !IsADBViewportValid(PendingViewportLeft, PendingViewportTop, mx, my, clientWidth, clientHeight) {
            LogMessage(Format("Calibration Error: Viewport ({}, {})-({}, {}) is invalid in {}x{} client.", PendingViewportLeft, PendingViewportTop, mx, my, clientWidth, clientHeight))
            ShowToolTip("Invalid Android viewport. Select the bottom-right game pixel again.")
            return
        }
        InvalidateADBViewport()
        ADBViewportLeft := PendingViewportLeft
        ADBViewportTop := PendingViewportTop
        ADBViewportRight := mx
        ADBViewportBottom := my
        ADBViewportClientWidth := clientWidth
        ADBViewportClientHeight := clientHeight
        ADBViewportProvider := ADBProvider
        ADBViewportSerial := GetSelectedADBSerial()
        ADBViewportVersion := ADB_VIEWPORT_VERSION
        try {
            display := GetADBDisplaySize()
            ConfigureADBClientMapping(
                ADBViewportLeft,
                ADBViewportTop,
                ADBViewportRight,
                ADBViewportBottom,
                display.width,
                display.height,
                clientWidth,
                clientHeight,
                ADBViewportProvider,
                ADBViewportSerial
            )
        } catch as err {
            InvalidateADBViewport()
            LogMessage("Calibration Error: could not cache client-to-ADB scale: " err.Message)
            ShowToolTip("ADB scale could not be cached. Repeat viewport calibration.")
            CalibStep := 1
            UpdateCalibrationUI()
            return
        }
        LogMessage(Format("Calibrated Android viewport: ({}, {})-({}, {}) within client {}x{}.",
            ADBViewportLeft, ADBViewportTop, ADBViewportRight, ADBViewportBottom, clientWidth, clientHeight))
        CalibStep := 3
        UpdateCalibrationUI()
        return
    }
    ; Store client-relative coordinates only; ADB translation occurs at each read/input boundary.
    switch CalibStep {
        case 3:
            WarLogoX := mx
            WarLogoY := my
            ; Detection checks a dark-color range, never this legacy sample.
            WarLogoColor := 0x2E242F
            LogMessage(Format("Calibrated Village Identifier (Dark Elixir): {}, {}", mx, my))
            CalibStep := 4
            UpdateCalibrationUI()
        case 4:
            DarkElixirBarThreshX := mx
            DarkElixirBarThreshY := my
            LogMessage(Format("Calibrated Dark Elixir Bar Thresh: {}, {}", mx, my))
            CalibStep := 5
            UpdateCalibrationUI()
        case 5:
            ElixirBarThreshX := mx
            ElixirBarThreshY := my
            LogMessage(Format("Calibrated Elixir Bar Thresh: {}, {}", mx, my))
            CalibStep := 6
            UpdateCalibrationUI()
        case 6:
            GoldBarThreshX := mx
            GoldBarThreshY := my
            LogMessage(Format("Calibrated Gold Bar Thresh: {}, {}", mx, my))
            CalibStep := 7
            UpdateCalibrationUI()
        case 7:
            BuilderFaceX := mx
            ; Keep the saved anchor on the fraction for compatibility with
            ; existing badge OCR. The face and count open the same drawer.
            BuilderFaceY := my + Round((ADBViewportBottom - ADBViewportTop) * .030)
            LogMessage(Format("Calibrated Builder Face: {}, {}", mx, my))
            CalibStep := 8
            UpdateCalibrationUI()
        case 8:
            LabFaceX := mx
            LabFaceY := my
            LogMessage(Format("Calibrated Lab Count Badge: {}, {}", mx, my))
            CalibStep := 9
            UpdateCalibrationUI()
        case 9:
            UpgradeMoreBtnX := mx
            UpgradeMoreBtnY := my
            LogMessage(Format("Calibrated Upgrade More Btn: {}, {}", mx, my))
            CalibStep := 10
            UpdateCalibrationUI()
        case 10:
            AddWall1X := mx
            AddWall1Y := my
            LogMessage(Format("Calibrated Add Wall1: {}, {}", mx, my))
            CalibStep := 11
            UpdateCalibrationUI()
        case 11:
            RemoveWallX := mx
            RemoveWallY := my
            LogMessage(Format("Calibrated Remove Wall1: {}, {}", mx, my))
            CalibStep := 12
            UpdateCalibrationUI()
        case 12:
            GoldUpgradeX := mx
            GoldUpgradeY := my
            LogMessage(Format("Calibrated Gold Upgrade: {}, {}", mx, my))
            CalibStep := 13
            UpdateCalibrationUI()
        case 13:
            ElixirUpgradeX := mx
            ElixirUpgradeY := my
            LogMessage(Format("Calibrated Elixir Upgrade: {}, {}", mx, my))
            CalibStep := 14
            UpdateCalibrationUI()
        case 14:
            UpgradeConfirmX := mx
            UpgradeConfirmY := my
            LogMessage(Format("Calibrated Upgrade Confirm: {}, {}", mx, my))
            CalibStep := 15
            UpdateCalibrationUI()
        case 15:
            AttackBtnX := mx
            AttackBtnY := my
            LogMessage(Format("Calibrated Attack Btn: {}, {}", mx, my))
            CalibStep := 16
            UpdateCalibrationUI()
        case 16:
            FindMatchBtnX := mx
            FindMatchBtnY := my
            LogMessage(Format("Calibrated Find Match Btn: {}, {}", mx, my))
            CalibStep := 17
            UpdateCalibrationUI()
        case 17:
            AttackStartBtnX := mx
            AttackStartBtnY := my
            LogMessage(Format("Calibrated Attack Start Btn: {}, {}", mx, my))
            CalibStep := 18
            UpdateCalibrationUI()
        case 18:
            GoldIconX := mx
            GoldIconY := my
            GoldAreaX := mx + LootCropOffsetX
            GoldAreaY := my + LootCropOffsetY
            GoldAreaW := LootCropW
            GoldAreaH := LootCropH
            LogMessage(Format("Calibrated Gold Coin Symbol: {}, {}", mx, my))
            CalibStep := 19
            UpdateCalibrationUI()
        case 19:
            ElixirIconX := mx
            ElixirIconY := my
            ElixirAreaX := mx + LootCropOffsetX
            ElixirAreaY := my + LootCropOffsetY
            ElixirAreaW := LootCropW
            ElixirAreaH := LootCropH
            LogMessage(Format("Calibrated Elixir Drop Symbol: {}, {}", mx, my))
            CalibStep := 20
            UpdateCalibrationUI()
        case 20:
            NextMatchBtnX := mx
            NextMatchBtnY := my
            LogMessage(Format("Calibrated Next Match Btn: {}, {}", mx, my))
            CalibStep := 21
            UpdateCalibrationUI()
        case 21:
            Side1StartX := mx
            Side1StartY := my
            LogMessage(Format("Calibrated Side1 Start: {}, {}", mx, my))
            CalibStep := 22
            UpdateCalibrationUI()
        case 22:
            Side1EndX := mx
            Side1EndY := my
            LogMessage(Format("Calibrated Side1 End: {}, {}", mx, my))
            CalibStep := 23
            UpdateCalibrationUI()
        case 23:
            Side2StartX := mx
            Side2StartY := my
            LogMessage(Format("Calibrated Side2 Start: {}, {}", mx, my))
            CalibStep := 24
            UpdateCalibrationUI()
        case 24:
            Side2EndX := mx
            Side2EndY := my
            LogMessage(Format("Calibrated Side2 End: {}, {}", mx, my))
            CalibStep := 25
            UpdateCalibrationUI()
        case 25:
            Side3StartX := mx
            Side3StartY := my
            LogMessage(Format("Calibrated Side3 Start: {}, {}", mx, my))
            CalibStep := 26
            UpdateCalibrationUI()
        case 26:
            Side3EndX := mx
            Side3EndY := my
            LogMessage(Format("Calibrated Side3 End: {}, {}", mx, my))
            CalibStep := 27
            UpdateCalibrationUI()
        case 27:
            Side4StartX := mx
            Side4StartY := my
            LogMessage(Format("Calibrated Side4 Start: {}, {}", mx, my))
            CalibStep := 28
            UpdateCalibrationUI()
        case 28:
            Side4EndX := mx
            Side4EndY := my
            LogMessage(Format("Calibrated Side4 End: {}, {}", mx, my))
            ; Reconstruct the Sides array
            Sides := [
                {startX: Side1StartX, startY: Side1StartY, endX: Side1EndX, endY: Side1EndY},
                {startX: Side2StartX, startY: Side2StartY, endX: Side2EndX, endY: Side2EndY},
                {startX: Side3StartX, startY: Side3StartY, endX: Side3EndX, endY: Side3EndY},
                {startX: Side4StartX, startY: Side4StartY, endX: Side4EndX, endY: Side4EndY}
            ]
            LogMessage("Reconstructed Sides array with newly calibrated points.")
            CalibStep := 29
            UpdateCalibrationUI()
        case 29:
            ReturnHomeClickX := mx
            ReturnHomeClickY := my
            LogMessage(Format("Calibrated Return Home Click: {}, {}", mx, my))
            ; Auto-calculate cloud points inside the Android viewport, excluding emulator chrome.
            if (ADBViewportRight > ADBViewportLeft && ADBViewportBottom > ADBViewportTop) {
                global CloudPt1X, CloudPt1Y, CloudPt2X, CloudPt2Y, CloudPt3X, CloudPt3Y, CloudPt4X, CloudPt4Y
                viewportWidth := ADBViewportRight - ADBViewportLeft
                viewportHeight := ADBViewportBottom - ADBViewportTop
                CloudPt1X := ADBViewportLeft + viewportWidth // 4
                CloudPt1Y := ADBViewportTop + viewportHeight // 4
                CloudPt2X := ADBViewportLeft + (viewportWidth * 3) // 4
                CloudPt2Y := CloudPt1Y
                CloudPt3X := CloudPt1X
                CloudPt3Y := ADBViewportTop + (viewportHeight * 3) // 4
                CloudPt4X := CloudPt2X
                CloudPt4Y := CloudPt3Y
                LogMessage("Auto-calculated Cloud Detection points.")
            }
            ; Reset dynamic arrays before the final collector step.
            CollectorCoords := []
            CalibStep := 30
            UpdateCalibrationUI()
        case 30:
            CollectorCoords.Push({x: mx, y: my})
            LogMessage(Format("Added Resource Collector #{}: {}, {}", CollectorCoords.Length, mx, my))
            UpdateCalibrationUI()
    }
}
Enter:: {
    if (CalibStep == 30) {
        FinishCalibration()
    }
}
Esc:: {
    CancelCalibration()
}
#HotIf
#HotIf IsBBCalibrating
Space:: {
    global BBCalibStep, IsBBCalibrating
    global BBAttackBtnX, BBAttackBtnY, BBFindMatchBtnX, BBFindMatchBtnY
    global BBStar1X, BBStar1Y, BBStar2X, BBStar2Y, BBStar3X, BBStar3Y
    global BBSide1StartX, BBSide1StartY, BBSide1EndX, BBSide1EndY
    global BBSide2StartX, BBSide2StartY, BBSide2EndX, BBSide2EndY
    global BBSide3StartX, BBSide3StartY, BBSide3EndX, BBSide3EndY
    global BBSide4StartX, BBSide4StartY, BBSide4EndX, BBSide4EndY
    global BBSides
    global TargetWindowTitle
    CoordMode "Mouse", "Client"
    targetHwnd := FindTargetWindow()
    if !targetHwnd {
        LogMessage("Calibration Error: Target window not found.")
        return
    }
    MouseGetPos &mx, &my
    ; Store client-relative coordinates only; ADB translation occurs at each read/input boundary.
    switch BBCalibStep {
        case 1:
            BBAttackBtnX := mx
            BBAttackBtnY := my
            LogMessage(Format("Calibrated BB Attack Button: {}, {}", mx, my))
            BBCalibStep := 2
            UpdateBBCalibrationUI()
        case 2:
            BBFindMatchBtnX := mx
            BBFindMatchBtnY := my
            LogMessage(Format("Calibrated BB Find Match Button: {}, {}", mx, my))
            BBCalibStep := 3
            UpdateBBCalibrationUI()
        case 3:
            BBStar1X := mx
            BBStar1Y := my
            LogMessage(Format("Calibrated Star 1: {}, {}", mx, my))
            BBCalibStep := 4
            UpdateBBCalibrationUI()
        case 4:
            BBStar2X := mx
            BBStar2Y := my
            LogMessage(Format("Calibrated Star 2: {}, {}", mx, my))
            BBCalibStep := 5
            UpdateBBCalibrationUI()
        case 5:
            BBStar3X := mx
            BBStar3Y := my
            LogMessage(Format("Calibrated Star 3: {}, {}", mx, my))
            BBCalibStep := 6
            UpdateBBCalibrationUI()
        case 6:
            BBSide1StartX := mx
            BBSide1StartY := my
            LogMessage(Format("Calibrated BB Side 1 Start: {}, {}", mx, my))
            BBCalibStep := 7
            UpdateBBCalibrationUI()
        case 7:
            BBSide1EndX := mx
            BBSide1EndY := my
            LogMessage(Format("Calibrated BB Side 1 End: {}, {}", mx, my))
            BBCalibStep := 8
            UpdateBBCalibrationUI()
        case 8:
            BBSide2StartX := mx
            BBSide2StartY := my
            LogMessage(Format("Calibrated BB Side 2 Start: {}, {}", mx, my))
            BBCalibStep := 9
            UpdateBBCalibrationUI()
        case 9:
            BBSide2EndX := mx
            BBSide2EndY := my
            LogMessage(Format("Calibrated BB Side 2 End: {}, {}", mx, my))
            BBCalibStep := 10
            UpdateBBCalibrationUI()
        case 10:
            BBSide3StartX := mx
            BBSide3StartY := my
            LogMessage(Format("Calibrated BB Side 3 Start: {}, {}", mx, my))
            BBCalibStep := 11
            UpdateBBCalibrationUI()
        case 11:
            BBSide3EndX := mx
            BBSide3EndY := my
            LogMessage(Format("Calibrated BB Side 3 End: {}, {}", mx, my))
            BBCalibStep := 12
            UpdateBBCalibrationUI()
        case 12:
            BBSide4StartX := mx
            BBSide4StartY := my
            LogMessage(Format("Calibrated BB Side 4 Start: {}, {}", mx, my))
            BBCalibStep := 13
            UpdateBBCalibrationUI()
        case 13:
            BBSide4EndX := mx
            BBSide4EndY := my
            LogMessage(Format("Calibrated BB Side 4 End: {}, {}", mx, my))
            ; Reconstruct the BBSides array
            BBSides := [
                {startX: BBSide1StartX, startY: BBSide1StartY, endX: BBSide1EndX, endY: BBSide1EndY},
                {startX: BBSide2StartX, startY: BBSide2StartY, endX: BBSide2EndX, endY: BBSide2EndY},
                {startX: BBSide3StartX, startY: BBSide3StartY, endX: BBSide3EndX, endY: BBSide3EndY},
                {startX: BBSide4StartX, startY: BBSide4StartY, endX: BBSide4EndX, endY: BBSide4EndY}
            ]
            LogMessage("Reconstructed BBSides array with newly calibrated points.")
            FinishBBCalibration()
    }
}
Enter:: {
    if (BBCalibStep == 13) {
        FinishBBCalibration()
    }
}
Esc:: {
    CancelBBCalibration()
}
#HotIf
#HotIf !IsCalibrating && !IsBBCalibrating
UnifiedStart() {
    global IsRunning, IsBBRunning, IsStarting, TimerDurationMs, TimerStartTick
    global SessionCompletedAttacks
    global DDHours, DDMinutes, StatusText, StartBtn, PauseBtn
    if (IsRunning || IsBBRunning || IsStarting) {
        LogMessage("Start ignored: bot is already running. Use Ctrl+Shift+F2 to stop it.")
        return
    }

    if BotRunGuard.Active
        return
    guard := BotRunGuard()
    resume := InactivityRecovery.Resume
    InactivityRecovery.Resume := false
    if resume && (BotRunGuard.Cancelled || !InactivityRecovery.SessionActive)
        return
    if !resume
        InactivityRecovery.Arm()
    IsStarting := true
    StatusText.Value := "Status: Starting"
    StartBtn.Enabled := false
    PauseBtn.Enabled := true
    try {
        if !resume {
            hours := Integer(DDHours.Text)
            minutes := Integer(DDMinutes.Text)
            TimerDurationMs := (hours * 3600 + minutes * 60) * 1000
            TimerStartTick := A_TickCount
            SessionCompletedAttacks := 0
        } else if IsTimerUp() {
            PauseBot()
            return
        }
        EmulatorSession.Prepare()
        if !IsStarting || BotRunGuard.Cancelled || BotRunGuard.ReloadRequested
            throw Error("Startup cancelled.")
        state := {
            resume: resume,
            timerMs: TimerDurationMs,
            gameReady: false
        }
        operations := CreateADBMainFlowSections(LiveADBFlowPrimitives())
        ADBRefactorFlowAPI.RunStartup(operations, state)
        InactivityRecovery.MarkProgress()
    } catch as err {
        if !IsStarting || BotRunGuard.Cancelled {
            LogMessage("Startup cancelled.")
            return
        }
        if BotRunGuard.ReloadRequested || InactivityRecovery.PendingRestart {
            LogMessage("Startup deferred for scheduled reconnect recovery.")
            return
        }
        if InactivityRecovery.HandleFailure("Startup", err.Message, IsSet(state) && state.gameReady) {
            LogMessage("Startup interrupted (" err.Message "); automatic recovery scheduled.")
            return
        }
        IsRunning := false
        IsBBRunning := false
        StatusText.Value := "Status: Start Failed"
        StartBtn.Enabled := true
        PauseBtn.Enabled := false
        InactivityRecovery.Disarm()
        LogMessage("Startup flow stopped: " err.Message)
    } finally {
        IsStarting := false
    }
}

LegacyUnifiedStart() {
    global IsRunning, IsBBRunning, StatusText, StartBtn, PauseBtn
    global ADBMainCalibrationVersion, ADBBBCalibrationVersion, ADB_COORDINATE_VERSION
    if IsRunning || IsBBRunning {
        PauseBot()
        IsBBRunning := false
        return
    }
    ; If the game window is not open, launch the normal Google Play Games version of Clash of Clans
    if !WinExist(TargetWindowTitle) {
        LogMessage("Game window not found. Launching Clash of Clans (Normal GPG)...")
        try {
            Run('"C:\Program Files\Google\Play Games\Bootstrapper.exe" --running_from_shortcut --launch_game_id=com.supercell.clashofclans')
        } catch {
            Run("googleplaygames://launch/?id=com.supercell.clashofclans")
        }
        ; Wait up to 30 seconds for the window to appear
        Loop 60 {
            if WinExist(TargetWindowTitle)
                break
            Sleep 500
        }
        ; Extra buffer to let the game load
        Sleep 5000
    }
    viewportState := ValidateADBViewportRuntime()
    if !viewportState.Ok {
        LogMessage("ADB viewport: " viewportState.Message)
        StatusText.Value := "Status: Main Calibration Needed"
        return
    }
    ; 1. Check for game timeout immediately during start
    CheckGameTimeout(true)
    ; 2. Clearing Click to close any open menus
    ClearingClick()
    ; 3. Reset viewport so that the village check runs on a calibrated standard view
    ResetViewport()
    ; 4. Check village type and start the appropriate loop
    if IsAtHomeVillage() {
        if (ADBMainCalibrationVersion != ADB_COORDINATE_VERSION) {
            LogMessage("ADB coordinates are stale. Run Main Calib (Ctrl+Shift+Alt+F1) once to rebuild them from client coordinates.")
            StatusText.Value := "Status: Main Calibration Needed"
            return
        }
        if (WarLogoColor == 0x000000) {
            LogMessage("WARNING: War Logo is uncalibrated! Please run Main Calib (Ctrl+Shift+Alt+F1).")
            StatusText.Value := "Status: Calibration Needed"
            return
        }
        StartBot()
    } else if IsAtBuilderBase() {
        if (ADBBBCalibrationVersion != ADB_COORDINATE_VERSION) {
            LogMessage("Builder Base ADB coordinates are stale. Run BB Calib (Ctrl+Shift+Alt+F2) once.")
            StatusText.Value := "Status: BB Calibration Needed"
            return
        }
        IsBBRunning := true
        LogMessage("Builder Base Attack Loop started.")
        StatusText.Value := "Status: Running BB"
        StartBtn.Enabled := false
        PauseBtn.Enabled := true
        SetTimer RunBuilderBaseLoop, -100
    } else {
        LogMessage("Could not determine village type. Re-checking in 15 seconds...")
        StatusText.Value := "Status: Retrying in 15s..."
        SetTimer UnifiedStart, -15000
    }
}
^+F1:: {
    PlayVisualizerStage()
}
^+F3:: {
    GooglePlayWindow.ShowPlayer(true)
}
^+F2:: {
    StopClickVisualizerStage()
}
^!+F1:: {
    HandleManualVisualizerCalibration("calibrate_main")
}
^!+F2:: {
    HandleManualVisualizerCalibration("calibrate_bb")
}

#HotIf

IsBotActive() {
    global MyGui
    if !MyGui || !IsObject(MyGui) || !WinExist("ahk_id " MyGui.Hwnd)
        return false
    return WinActive("ahk_id " MyGui.Hwnd)
}

; Escape exits only while the bot GUI is the foreground window; its size does not matter.
#HotIf !IsCalibrating && !IsBBCalibrating && IsBotActive()
Esc:: {
    ShowToolTip("Exiting Clash of Clans Bot...")
    Sleep 1000
    ExitApp
}
#HotIf
