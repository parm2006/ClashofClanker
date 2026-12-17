#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include ../src/session_reload.ahk
#Include ../src/reload_ocr_logic.ahk

global IsRunning := true, IsBBRunning := false, IsStarting := false
global Probes := 0, Disconnect := false, UnifiedStarts := 0
global ClashRestarts := 0, EmulatorOpen := true, TimerDone := false
global LastStatus := "", StoppedCount := 0
global LastProbeFromTimer := false, LastProbeSkipColor := false

class BotRunGuard {
    static Active := 0
    static Cancelled := false
    static ReloadRequested := false
}
UnifiedStart() {
    global UnifiedStarts
    UnifiedStarts += 1
}
LogMessage(*) => true
CheckGameTimeout(force) {
    global Probes, Disconnect, LastProbeFromTimer, LastProbeSkipColor
    Probes++
    LastProbeFromTimer := InactivityRecovery.TimerInterruptActive
    LastProbeSkipColor := InactivityRecovery.SkipColorGate
    return force && Disconnect
}
Assert(cond, msg) {
    if !cond
        throw Error(msg)
}

TestIsEmulatorOpen(*) {
    global EmulatorOpen
    return EmulatorOpen
}
TestIsTimerUp(*) {
    global TimerDone
    return TimerDone
}
TestIsStarting(*) {
    global IsStarting
    return IsStarting
}
TestClearStarting(*) {
    global IsStarting
    IsStarting := false
}
TestSetStatus(text) {
    global LastStatus
    LastStatus := text
}
TestForceRestartClash(*) {
    global ClashRestarts
    ClashRestarts += 1
}
TestOnStop(statusText := "") {
    global StoppedCount, LastStatus
    StoppedCount += 1
    LastStatus := statusText
}
Main() {
    global IsRunning, IsBBRunning, IsStarting, Probes, Disconnect, UnifiedStarts
    global ClashRestarts, EmulatorOpen, TimerDone, LastStatus, StoppedCount
    global LastProbeFromTimer, LastProbeSkipColor

    try {
        for actionText in ["RELOAD", "RECONNECT", "RELOAD GAME", "RETRY", "TRY AGAIN"] {
            if !IsInactivityAction({text:actionText,y:70,h:10},100)
                throw Error("Missed action " actionText)
        }
        if IsInactivityAction({text:"Reconnect",y:30,h:10},100) || IsInactivityAction({text:"disconnected",y:70,h:10},100)
            throw Error("Must ignore dialog body text")

        paired := CombineReloadWordPair({text:"TRY",x:100,y:70,w:24,h:14}, {text:"AGAIN",x:130,y:71,w:42,h:14})
        Assert(IsObject(paired) && paired.text == "TRY AGAIN" && paired.x == 100 && paired.w == 72, "Must pair TRY + AGAIN")
        Assert(IsInactivityAction(paired, 120), "Paired TRY AGAIN must match in lower half")
        Assert(!IsObject(CombineReloadWordPair({text:"TRY",x:100,y:20,w:24,h:14}, {text:"AGAIN",x:130,y:70,w:42,h:14})), "Must not pair words on different rows")

        InactivityRecovery.LastCheck := A_TickCount - 890000
        InactivityRecovery.Check("wait")
        if Probes
            throw Error("Checked before 15 minutes")
        InactivityRecovery.LastCheck := A_TickCount - 900000
        InactivityRecovery.Check("poll_battle")
        InactivityRecovery.Check("wait")
        if Probes != 1
            throw Error("Expected exactly one periodic probe")
        IsRunning := false
        InactivityRecovery.LastCheck := A_TickCount - 900000
        InactivityRecovery.Check("wait")
        if Probes != 1
            throw Error("Checked while paused")
        IsBBRunning := true
        Disconnect := true
        interrupted := false
        try InactivityRecovery.Check("capture_builder_frame")
        catch GameReloadedError
            interrupted := true
        if !interrupted || Probes != 2
            throw Error("Did not discard old Builder Base action")
        BotRunGuard.Cancelled := true
        InactivityRecovery.Restart()
        if InactivityRecovery.Resume
            throw Error("Pause must cancel restart")

        ; Supervisor, deferred restart race, and independent 15-minute reconnect timer tests
        InactivityRecovery.Disarm()
        InactivityRecovery.Configure({
            isEmulatorOpen: TestIsEmulatorOpen,
            isTimerUp: TestIsTimerUp,
            isStarting: TestIsStarting,
            clearStarting: TestClearStarting,
            isCalibrating: (*) => false,
            setStatus: TestSetStatus,
            setButtons: (*) => true,
            forceRestartClash: TestForceRestartClash,
            onStop: TestOnStop
        })

        ; 1. Deferred restart must wait for BotRunGuard.Active to reach 0
        BotRunGuard.Cancelled := false
        BotRunGuard.ReloadRequested := false
        BotRunGuard.Active := 1
        IsRunning := false
        IsBBRunning := false
        IsStarting := false
        InactivityRecovery.Arm()
        UnifiedStarts := 0
        Assert(InactivityRecovery.ScheduleRestart(100, "race test"), "ScheduleRestart must succeed")
        InactivityRecovery._ExecuteRestart()
        Assert(UnifiedStarts == 0 && InactivityRecovery.PendingRestart, "Must defer restart while BotRunGuard is active")
        BotRunGuard.Active := 0
        InactivityRecovery._ExecuteRestart()
        Assert(UnifiedStarts == 1 && !InactivityRecovery.PendingRestart && !BotRunGuard.ReloadRequested, "Must run UnifiedStart once guard unwinds")

        ; 2. Independent 15-minute reconnect timer: healthy loop stays running
        Disconnect := false
        IsRunning := true
        BotRunGuard.ReloadRequested := false
        InactivityRecovery.LastProgressTick := A_TickCount
        InactivityRecovery._ReconnectTimerTick()
        Assert(IsRunning && !BotRunGuard.ReloadRequested && LastProbeFromTimer && LastProbeSkipColor, "Timer check without reload must leave healthy loop untouched")

        ; 3. Independent 15-minute reconnect timer: reload screen aborts stuck flow and schedules restart
        Disconnect := true
        IsRunning := true
        InactivityRecovery._ReconnectTimerTick()
        Assert(!IsRunning && BotRunGuard.ReloadRequested && InactivityRecovery.PendingRestart && LastStatus == "Status: Reloading...", "Timer reload must abort flow and schedule restart")
        BotRunGuard.ReloadRequested := false
        InactivityRecovery.PendingRestart := false

        ; 4. Independent 15-minute reconnect timer: 15 min stall without progress jumpstarts even without popup text
        Disconnect := false
        IsRunning := true
        InactivityRecovery.RetryCount := 2
        InactivityRecovery.LastProgressTick := A_TickCount - (15 * 60 * 1000)
        ClashRestarts := 0
        InactivityRecovery._ReconnectTimerTick()
        Assert(!IsRunning && BotRunGuard.ReloadRequested && InactivityRecovery.PendingRestart && ClashRestarts == 1, "15-minute stall must escalate and restart stuck flow")
        BotRunGuard.ReloadRequested := false
        InactivityRecovery.PendingRestart := false

        ; 5. HandleFailure retry backoff and Clash restart every 3rd attempt
        expectedDelays := [15000, 30000, 15000, 60000, 120000, 300000, 900000, 900000]
        for i, expectedDelay in expectedDelays {
            Assert(InactivityRecovery.RetryDelayMs(i) == expectedDelay, "Wrong backoff for attempt " i)
        }
        ClashRestarts := 0
        InactivityRecovery.RetryCount := 0
        Loop 3 {
            InactivityRecovery.PendingRestart := false
            IsRunning := true
            Assert(InactivityRecovery.HandleFailure("Startup", "Village detection did not return main or builder."), "Failure must schedule recovery while emulator is open")
        }
        Assert(ClashRestarts == 1 && InactivityRecovery.RetryCount == 3 && InactivityRecovery.PendingRestart, "3rd failure must force-restart Clash")
        InactivityRecovery.MarkProgress()
        Assert(InactivityRecovery.RetryCount == 0, "MarkProgress must reset RetryCount")

        ; 6. Non-recoverable errors, closed emulator, auto-stop timer, and pause stop cleanly
        InactivityRecovery.PendingRestart := false
        Assert(!InactivityRecovery.HandleFailure("Startup", "Main Village calibration is missing or stale."), "Stale calibration must stop")
        Assert(!InactivityRecovery.SessionActive, "Fatal error must disarm session")

        InactivityRecovery.Arm()
        EmulatorOpen := false
        Assert(InactivityRecovery.HandleFailure("Startup", "ADB timed out"), "Closed emulator must schedule recovery")
        Assert(InactivityRecovery.SessionActive && InactivityRecovery.PendingRestart, "Closed emulator must keep the session")

        EmulatorOpen := true
        InactivityRecovery.Arm()
        TimerDone := true
        Assert(!InactivityRecovery.HandleFailure("Main Village", "timeout"), "Elapsed auto-stop timer must stop recovery")
        TimerDone := false

        InactivityRecovery.Arm()
        StoppedCount := 0
        EmulatorOpen := false
        InactivityRecovery._ReconnectTimerTick()
        Assert(InactivityRecovery.SessionActive && StoppedCount == 0 && InactivityRecovery.PendingRestart, "Recover missing emulator")
        InactivityRecovery._ExecuteRestart()
        Assert(UnifiedStarts == 2, "Startup must run even when the emulator is missing")
        EmulatorOpen := true
        IsRunning := true
        before := Probes
        InactivityRecovery.HourlyTick()
        Assert(!IsRunning && InactivityRecovery.RecyclePending && InactivityRecovery.PendingRestart && Probes == before, "Hourly restart is independent of OCR")
        InactivityRecovery._ReconnectTimerTick()
        Assert(Probes == before, "Do not overlap reconnect and reboot")
        InactivityRecovery.Disarm()
        InactivityRecovery.HourlyTick()
        InactivityRecovery._ExecuteRestart()
        Assert(UnifiedStarts == 2 && !InactivityRecovery.RecyclePending, "Pause must cancel pending reboot")
        InactivityRecovery.Arm()
        TimerDone := true
        InactivityRecovery.HourlyTick()
        Assert(!InactivityRecovery.SessionActive && StoppedCount == 1, "Respect auto-stop")

        InactivityRecovery.Disarm()
        FileAppend("PASS: 15-minute independent reconnect timer, deferred restart race fix, Always-On recovery, OCR action labels and pause." Chr(10),"*")
        ExitApp 0
    } catch as e {
        FileAppend("FAIL: " e.Message " (line " e.Line ")" Chr(10),"*")
        ExitApp 1
    }
}
Main()
