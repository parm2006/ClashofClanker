; A resumed Android activity can still be displaying a splash screen.
; Inspect raw Android frames only. No calibrated coordinates or taps here.
class ClashStartup {
    static RecognizedText(text) {
        if RegExMatch(text, "i)\b(loading|downloading content)\b")
            return false
        return !!RegExMatch(text, "i)\b(attack|shop|battle|return home|surrender|buildings|ongoing upgrades|reconnect|reload game|connection lost|try again|collect rewards|star bonus|claim|continue|tap to|chest|treasure|treat|magic snack|common|rare|epic|legendary|okay)\b")
    }

    static Ready(screen, path) {
        if screen.w <= screen.h || screen.h < 200
            return false
        if screen.Village() != "battle" || screen.InBattle() || screen.Results()
            || screen.TreatState() != "" || IsBuildingDrawerOpen(screen)
            return true
        ; A dialog can cover the village. Leave its handling to normal recovery.
        return this.RecognizedText(OCR.FromFile(path, {lang:"en-US"}).Text)
    }

    static Wait(flow) {
        global IsStarting, ADBDisplayWidth, ADBDisplayHeight, ADBDisplaySerial
        serial := GetSelectedADBSerial()
        deadline := A_TickCount + 90000
        while IsStarting && A_TickCount < deadline {
            BotRunGuard.Check()
            if !IsClashForeground(serial)
                throw Error("Clash left the foreground while loading.")
            frame := flow.CaptureFreshFrame("startup")
            screen := BattleScreen(frame.path)
            try {
                if this.Ready(screen, frame.path) {
                    BotRunGuard.Check()
                    if !IsStarting || !IsClashForeground(serial)
                        throw Error("Clash startup interrupted.")
                    ; The actual landscape frame takes precedence over cached wm size.
                    ADBDisplayWidth := screen.w, ADBDisplayHeight := screen.h
                    ADBDisplaySerial := serial
                    return true
                }
            } finally {
                screen := 0
            }
            Sleep 1000
        }
        throw Error("Clash did not finish loading. No calibration checks were run.")
    }
}
