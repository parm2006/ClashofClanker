; The normal controller switches pages manually. The visualizer uses
; native tabs. Both replace the step list with the same close-up.
class WallStepGuide {
    static picture := 0
    static active := false

    static Bind(window, text, bounds, page := false) {
        try {
            DirCreate(A_ScriptDir "\scratch")
            path := A_ScriptDir "\scratch\wall-step-9.png"
            FileInstall("website\assets\wall-step-9.png", path, 1)
            this.picture := window.Add("Picture", "Hidden " bounds, path)
            this.text := text
            this.page := page
            if page
                this.slot := page.Length
        } catch as err {
            LogMessage("Step 9 example unavailable: " err.Message)
        }
    }

    static Show(active) {
        if !this.picture || this.active == active
            return
        previous := this.active ? this.picture : this.text
        next := active ? this.picture : this.text
        visible := previous.Visible
        previous.Visible := false
        if this.page
            this.page[this.slot] := next
        next.Visible := visible
        this.active := active
    }
}
