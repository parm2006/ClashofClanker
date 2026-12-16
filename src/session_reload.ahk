; Run on the flow thread between actions. A timer interrupt could overwrite
; the current ADB frame or resume an old attack after the game reloaded.
class GameReloadedError extends Error {
}

class InactivityRecovery {
    static LastCheck := 0
    static Resume := false

    static Check(name) {
        global IsRunning, IsBBRunning
        if !(IsRunning || IsBBRunning) || A_TickCount - this.LastCheck < 15*60*1000
            return
        if !RegExMatch(name, "^(wait|poll_battle|capture_builder_frame|clear_tap|tap_main_attack|tap_builder_attack)$")
            return
        LogMessage("15-minute inactivity check.")
        if this.Probe()
            throw GameReloadedError("Game reloaded. Discarding the interrupted cycle.")
    }

    static Probe() {
        this.LastCheck := A_TickCount
        return CheckGameTimeout(true)
    }

    static Restart() {
        global IsRunning, IsBBRunning
        if BotRunGuard.Cancelled || !(IsRunning || IsBBRunning)
            return
        LogMessage("Reload complete. Restarting village detection.")
        IsRunning := false
        IsBBRunning := false
        this.Resume := true
        SetTimer(UnifiedStart, -100)
    }
}
