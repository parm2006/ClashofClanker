; Google Play Games can keep Android and ADB alive after its player is closed.
; Check the real player, never a browser tab, a helper window or ADB alone.
class GooglePlayWindow {
    static Find() {
        for hwnd in WinGetList("ahk_exe crosvm.exe") {
            try {
                if !DllCall("user32\IsWindowVisible", "ptr", hwnd)
                    continue
                if !InStr(WinGetProcessPath(hwnd), "\Google\Play Games Developer Emulator\")
                    continue
                if RegExMatch(WinGetTitle(hwnd), "i)Google Play Games.*Emulator|Clash of Clans")
                    return hwnd
            }
        }
        return 0
    }

    static State() {
        hwnd := this.Find()
        if !hwnd
            return "hidden"
        try {
            if WinGetMinMax(hwnd) == -1
                return "minimized"
            cloaked := 0
            if DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "uint", 14,
                "uint*", &cloaked, "uint", 4) || cloaked
                return "other desktop"
            if !DllCall("user32\MonitorFromWindow", "ptr", hwnd, "uint", 0, "ptr")
                return "off screen"
            WinGetClientPos(,, &w, &h, hwnd)
            return w >= 300 && h >= 200 ? "visible" : "hidden"
        } catch {
            return "hidden"
        }
    }

    static Restore(reason) {
        if hwnd := this.Find() {
            if reason == "minimized"
                WinRestore(hwnd)
            if reason == "off screen"
                WinMove(40, 40,,, hwnd)
            WinActivate(hwnd)
            return
        }
        ; The launcher reconnects to the existing Android session. Hidden WPF
        ; helper windows do not contain the game.
        shortcut := A_ProgramsCommon "\Google Play Games Developer Emulator\Google Play Games Developer Emulator.lnk"
        if !FileExist(shortcut)
            throw Error("Open Google Play Games Developer Emulator from Start.")
        Run('"' shortcut '"')
    }

    static ShowPlayer(requested) {
        global ADBProvider, GPGDE_PROVIDER, IsStarting
        if ADBProvider != GPGDE_PROVIDER || (!requested && !IsStarting)
            return
        try {
            reason := this.State()
            ; At Start, leave intentional minimization and other desktops alone.
            if requested || reason == "hidden" || reason == "off screen"
                this.Restore(reason)
        } catch as err {
            LogMessage("Could not show the emulator. ADB can continue. " err.Message)
        }
    }
}
