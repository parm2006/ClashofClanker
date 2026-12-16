#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include ../src/google_play_window.ahk

global GPGDE_PROVIDER := "Google Play Games Developer Emulator", ADBProvider := GPGDE_PROVIDER
global IsStarting := true, IsRunning := false, IsBBRunning := false, paused := 0
try {
    for state in ["visible", "minimized", "other desktop"] {
        PlayerProbe.current := state
        PlayerProbe.ShowPlayer(false)
    }
    Assert(PlayerProbe.restores == 0, "Respect minimized and background windows")
    PlayerProbe.current := "hidden"
    PlayerProbe.ShowPlayer(false)
    Assert(PlayerProbe.restores == 1, "Restore an inaccessible player at startup")
    IsStarting := false, IsRunning := true
    PlayerProbe.ShowPlayer(false)
    Assert(PlayerProbe.restores == 1, "No automatic mid-run restoration")
    PlayerProbe.ShowPlayer(true)
    Assert(PlayerProbe.restores == 2, "On-demand restoration")
    PlayerProbe.cancel := true
    PlayerProbe.ShowPlayer(true)
    Assert(IsRunning && paused == 0, "Launcher failure cannot stop the bot")
    ADBProvider := "BlueStacks"
    PlayerProbe.ShowPlayer(true)
    Assert(PlayerProbe.restores == 3, "Only Google Play uses its launcher")
    ExitApp 0
} catch as testError {
    FileAppend("FAIL: " testError.Message " line " testError.Line "`n", "*")
    ExitApp 1
}

class PlayerProbe extends GooglePlayWindow {
    static current := "visible"
    static restores := 0
    static cancel := false
    static State() => this.current
    static Restore(reason) {
        this.restores += 1
        if this.cancel
            throw Error("Launcher unavailable")
    }
}
Assert(value, message) {
    if !value
        throw Error(message)
}
LogMessage(*) => true
PauseBot() {
    global paused, IsRunning
    paused += 1
    IsRunning := false
}
