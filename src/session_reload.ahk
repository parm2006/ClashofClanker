; Run on the flow thread between actions and on an independent 15-minute
; reconnect timer so a stuck or broken main loop cannot block recovery.
class GameReloadedError extends Error {
}

InactivityRecoveryRestartTimer() {
    InactivityRecovery._ExecuteRestart()
}

InactivityRecoveryReconnectTimer() {
    InactivityRecovery._ReconnectTimerTick()
}

InactivityRecoveryWatchdogTimer() {
    InactivityRecovery._WatchdogTick()
}

InactivityRecoveryHourlyTimer() {
    InactivityRecovery.HourlyTick()
}

class InactivityRecovery {
    static HourlyMs := 60 * 60 * 1000
    static RecyclePending := false
    static LastCheck := 0
    static Resume := false
    static SessionActive := false
    static PendingRestart := false
    static SkipColorGate := false
    static TimerInterruptActive := false
    static TimerBusy := false
    static RetryCount := 0
    static LastProgressTick := 0
    static WatchdogIntervalMs := 15 * 60 * 1000
    static Hooks := 0

    static Configure(hooks) {
        this.Hooks := hooks
    }

    static _HasHook(name) {
        return IsObject(this.Hooks) && this.Hooks.HasOwnProp(name) && IsObject(this.Hooks.%name%)
    }

    static _CallHook(name, defaultValue := false, args*) {
        if !this._HasHook(name)
            return defaultValue
        return this.Hooks.%name%.Call(args*)
    }

    static _GetGuardProp(name, defaultValue := false) {
        return BotRunGuard.HasOwnProp(name) ? BotRunGuard.%name% : defaultValue
    }

    static _SetGuardProp(name, value) {
        if BotRunGuard.HasOwnProp(name)
            BotRunGuard.%name% := value
    }

    static IsNonRecoverableError(message) {
        text := String(message)
        return RegExMatch(text, "i)(calibration is missing or stale|coordinates are missing or stale|viewport bounds are invalid|differs from calibration|No calibrated Builder Base deployment sides|Clash of Clans is not installed)") != 0
    }

    static IsEmulatorOpen() {
        return !!this._CallHook("isEmulatorOpen", true)
    }

    static IsAutoStopDue() {
        return !!this._CallHook("isTimerUp", false)
    }

    static IsCalibrating() {
        return !!this._CallHook("isCalibrating", false)
    }

    static IsFlowBusy() {
        global IsRunning, IsBBRunning
        return (this._GetGuardProp("Active", 0) > 0)
            || IsRunning
            || IsBBRunning
            || !!this._CallHook("isStarting", false)
    }

    static Arm() {
        this.SessionActive := true
        this.PendingRestart := false
        this.SkipColorGate := false
        this.TimerInterruptActive := false
        this.RetryCount := 0
        this.LastCheck := A_TickCount
        this.LastProgressTick := A_TickCount
        this._SetGuardProp("ReloadRequested", false)
        SetTimer(InactivityRecoveryRestartTimer, 0)
        SetTimer(InactivityRecoveryReconnectTimer, this.WatchdogIntervalMs)
        SetTimer(InactivityRecoveryWatchdogTimer, 60000)
        this.RecyclePending := false
        SetTimer(InactivityRecoveryHourlyTimer, this.HourlyMs)
    }

    static Disarm() {
        this.SessionActive := false
        this.PendingRestart := false
        this.Resume := false
        this.SkipColorGate := false
        this.TimerInterruptActive := false
        this.RetryCount := 0
        SetTimer(InactivityRecoveryRestartTimer, 0)
        SetTimer(InactivityRecoveryReconnectTimer, 0)
        SetTimer(InactivityRecoveryWatchdogTimer, 0)
        this.RecyclePending := false
        SetTimer(InactivityRecoveryHourlyTimer, 0)
    }

    static MarkProgress() {
        this.RetryCount := 0
        this.LastProgressTick := A_TickCount
    }

    static Check(name) {
        global IsRunning, IsBBRunning
        if this._GetGuardProp("ReloadRequested", false)
            throw GameReloadedError("Session restart requested. Discarding the interrupted cycle.")
        if !(IsRunning || IsBBRunning) || A_TickCount - this.LastCheck < this.WatchdogIntervalMs
            return
        if !RegExMatch(name, "^(wait|poll_battle|capture_builder_frame|clear_tap|tap_main_attack|tap_builder_attack|check_clouds_from_frame|read_loot_from_frame|detect_village_from_frame)$")
            return
        LogMessage("15-minute inactivity check.")
        if this.Probe(true)
            throw GameReloadedError("Game reloaded. Discarding the interrupted cycle.")
    }

    static Probe(skipColorGate := false, fromTimer := false) {
        this.LastCheck := A_TickCount
        prevSkip := this.SkipColorGate
        prevTimer := this.TimerInterruptActive
        this.SkipColorGate := skipColorGate
        this.TimerInterruptActive := fromTimer
        try {
            return CheckGameTimeout(true)
        } finally {
            this.SkipColorGate := prevSkip
            this.TimerInterruptActive := prevTimer
        }
    }

    static Restart() {
        global IsRunning, IsBBRunning
        if BotRunGuard.Cancelled || !(IsRunning || IsBBRunning)
            return
        this.SessionActive := true
        LogMessage("Reload complete. Restarting village detection.")
        this.ScheduleRestart(100, "reload")
    }

    static ScheduleRestart(delayMs := 100, reason := "") {
        global IsRunning, IsBBRunning
        if BotRunGuard.Cancelled || !this.SessionActive {
            this.PendingRestart := false
            this.Resume := false
            return false
        }
        if this.IsAutoStopDue() {
            this.Disarm()
            this._CallHook("onStop", false, "Status: Idle")
            return false
        }
        IsRunning := false
        IsBBRunning := false
        this.Resume := true
        this.PendingRestart := true
        SetTimer(InactivityRecoveryRestartTimer, -Max(100, Round(delayMs)))
        return true
    }

    static _AbortFlowAndScheduleRestart(delayMs, statusText, reason) {
        global IsRunning, IsBBRunning
        this._SetGuardProp("ReloadRequested", true)
        IsRunning := false
        IsBBRunning := false
        this._CallHook("clearStarting", false)
        this._CallHook("setStatus", false, statusText)
        this._CallHook("setButtons", false, false, true)
        return this.ScheduleRestart(delayMs, reason)
    }

    static RecoverMissing() {
        if this.PendingRestart
            return true
        LogMessage("Emulator closed. Relaunching the selected emulator and resuming this session.")
        return this._AbortFlowAndScheduleRestart(5000, "Status: Relaunching emulator", "missing emulator")
    }

    ; Independent of village progress, reloads and all retry backoffs. Defer
    ; process changes until the interrupted action has released BotRunGuard.
    static HourlyTick() {
        if !this.SessionActive || BotRunGuard.Cancelled || this.RecyclePending
            return
        if this.IsAutoStopDue() {
            this.Disarm()
            this._CallHook("onStop", false, "Status: Idle")
            return
        }
        this.RecyclePending := true
        LogMessage("Hourly emulator restart due. Discarding the interrupted cycle.")
        this._AbortFlowAndScheduleRestart(250, "Status: Restarting emulator", "hourly")
    }

    static _ExecuteRestart() {
        if !this.PendingRestart
            return
        if BotRunGuard.Cancelled || !this.SessionActive {
            this.PendingRestart := false
            this.Resume := false
            return
        }
        if this.IsAutoStopDue() {
            this.Disarm()
            this._CallHook("onStop", false, "Status: Idle")
            return
        }
        if this.IsCalibrating() {
            SetTimer(InactivityRecoveryRestartTimer, -1000)
            return
        }
        if this.IsFlowBusy() || this.TimerBusy {
            SetTimer(InactivityRecoveryRestartTimer, -250)
            return
        }
        this._SetGuardProp("ReloadRequested", false)
        this.PendingRestart := false
        UnifiedStart()
    }

    static RetryDelayMs(attempt) {
        static delays := [15000, 30000, 15000, 60000, 120000, 300000, 900000]
        idx := Max(1, Min(delays.Length, attempt))
        return delays[idx]
    }

    static HandleFailure(context, errMessage, canProbe := true) {
        if BotRunGuard.Cancelled || !this.SessionActive
            return false
        if this.IsAutoStopDue() {
            this.Disarm()
            return false
        }
        if this.IsNonRecoverableError(errMessage) {
            this.Disarm()
            return false
        }
        if !this.IsEmulatorOpen()
            return this.RecoverMissing()
        if this.PendingRestart
            return true
        this.RetryCount += 1
        reloaded := false
        ; The reload probe uses viewport coordinates. It cannot run on a splash screen.
        if canProbe {
            LogMessage(context " interrupted (" errMessage "). Emulator is still open. Checking reload screen (attempt " this.RetryCount ").")
            try reloaded := this.Probe(true)
            catch as probeError
                LogMessage("Reconnect check unavailable: " probeError.Message)
        }
        if reloaded {
            if BotRunGuard.Cancelled || !this.SessionActive
                return false
            LogMessage("Reload detected during " context " recovery. Restarting village detection in 2s.")
            this._CallHook("setStatus", false, "Status: Reloading...")
            this._CallHook("setButtons", false, false, true)
            return this.ScheduleRestart(2000, context " reload")
        }
        if BotRunGuard.Cancelled || !this.SessionActive
            return false
        if Mod(this.RetryCount, 3) == 0 && this._HasHook("forceRestartClash") {
            try {
                this._CallHook("forceRestartClash")
            } catch as restartErr {
                LogMessage("Clash force-restart failed during recovery: " restartErr.Message)
            }
            if BotRunGuard.Cancelled || !this.SessionActive
                return false
            if this.IsAutoStopDue() {
                this.Disarm()
                return false
            }
        }
        delayMs := this.RetryDelayMs(this.RetryCount)
        delaySec := Round(delayMs / 1000)
        LogMessage(context " recovery scheduled in " delaySec "s (attempt " this.RetryCount "). Emulator remains open.")
        this._CallHook("setStatus", false, "Status: Recovering (" delaySec "s)")
        this._CallHook("setButtons", false, false, true)
        return this.ScheduleRestart(delayMs, context " retry")
    }

    static _ReconnectTimerTick() {
        if this.TimerBusy || this.IsCalibrating() || this.RecyclePending
            return
        if BotRunGuard.Cancelled || !this.SessionActive {
            this.Disarm()
            return
        }
        if this.IsAutoStopDue() {
            this.Disarm()
            this._CallHook("onStop", false, "Status: Idle")
            return
        }
        if this.PendingRestart || this._CallHook("isStarting")
            return
        if !this.IsEmulatorOpen()
            return this.RecoverMissing()
        this.TimerBusy := true
        try {
            LogMessage("15-minute independent reconnect timer: checking for reload screen.")
            reloaded := this.Probe(true, true)
            if BotRunGuard.Cancelled || !this.SessionActive
                return
            if reloaded {
                LogMessage("15-minute reconnect timer: reload tapped; aborting interrupted flow and restarting.")
                this._AbortFlowAndScheduleRestart(2000, "Status: Reloading...", "15-minute timer reload")
                return
            }
            if !this.IsFlowBusy() && !this.PendingRestart {
                LogMessage("15-minute reconnect timer: bot is idle while emulator is open; jumpstarting recovery.")
                this._CallHook("setStatus", false, "Status: Jumpstarting...")
                this._CallHook("setButtons", false, false, true)
                this.ScheduleRestart(1000, "15-minute timer jumpstart")
                return
            }
            if this.IsFlowBusy() && this.LastProgressTick && (A_TickCount - this.LastProgressTick >= this.WatchdogIntervalMs) {
                this.RetryCount += 1
                this.LastProgressTick := A_TickCount
                LogMessage("15-minute reconnect timer: no cycle progress for 15 minutes; restarting stuck flow (attempt " this.RetryCount ").")
                if Mod(this.RetryCount, 3) == 0 && this._HasHook("forceRestartClash") {
                    try this._CallHook("forceRestartClash")
                    catch as restartErr
                        LogMessage("15-minute reconnect timer: Clash restart failed: " restartErr.Message)
                }
                if !BotRunGuard.Cancelled && this.SessionActive
                    this._AbortFlowAndScheduleRestart(2000, "Status: Jumpstarting...", "15-minute stall jumpstart")
            }
        } catch as err {
            if this.SessionActive && !BotRunGuard.Cancelled && !this.PendingRestart {
                LogMessage("Reconnect monitor failed: " err.Message)
                this._AbortFlowAndScheduleRestart(5000, "Status: Recovering", "monitor")
            }
        } finally {
            this.TimerBusy := false
        }
    }

    static _WatchdogTick() {
        if this.TimerBusy || this.IsCalibrating() || this.RecyclePending
            return
        if BotRunGuard.Cancelled || !this.SessionActive {
            this.Disarm()
            return
        }
        if this.IsAutoStopDue() {
            this.Disarm()
            this._CallHook("onStop", false, "Status: Idle")
            return
        }
        if this._CallHook("isStarting")
            return
        if !this.IsEmulatorOpen()
            return this.RecoverMissing()
        if !this.IsFlowBusy() && !this.PendingRestart {
            LogMessage("Watchdog: bot became idle while emulator is open; jumpstarting recovery.")
            this._CallHook("setStatus", false, "Status: Jumpstarting...")
            this._CallHook("setButtons", false, false, true)
            this.ScheduleRestart(1000, "watchdog jumpstart")
        }
    }
}
