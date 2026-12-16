#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include ../src/session_reload.ahk
#Include ../src/reload_ocr_logic.ahk

global IsRunning := true, IsBBRunning := false, Probes := 0, Disconnect := false
class BotRunGuard {
    static Cancelled := false
}
UnifiedStart() {
    throw Error("Unexpected startup in offline test")
}
LogMessage(*) => true
CheckGameTimeout(force) {
    global Probes
    Probes++
    return force && Disconnect
}

try {
    for actionText in ["RELOAD", "RECONNECT", "RELOAD GAME", "RETRY"] {
        if !IsInactivityAction({text:actionText,y:70,h:10},100)
            throw Error("Missed action " actionText)
    }
    if IsInactivityAction({text:"Reconnect",y:30,h:10},100) || IsInactivityAction({text:"disconnected",y:70,h:10},100)
        throw Error("Must ignore dialog body text")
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
    FileAppend("PASS: 15-minute checks, both villages, OCR action labels and pause." Chr(10),"*")
} catch as e {
    FileAppend(e.Message " " e.Line Chr(10),"*")
    ExitApp 1
}
