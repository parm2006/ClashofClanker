#Requires AutoHotkey v2.0
#Include "..\src\clash_startup.ahk"
global IsStarting := true, ADBDisplayWidth := 0, ADBDisplayHeight := 0, ADBDisplaySerial := ""
global foreground := true
GetSelectedADBSerial() => "test"
IsClashForeground(*) => foreground
IsBuildingDrawerOpen(*) => false
class BotRunGuard {
    static Check() => true
}
class OCR {
    static FromFile(path, options) => {Text:path}
}
class BattleScreen {
    w := 1920
    h := 1080
    __New(path) {
        this.stage := path
    }
    Village() => this.stage == "home" ? "main" : "battle"
    InBattle() => false
    Results() => false
    TreatState() => ""
}
class StartupFrames {
    count := 0
    CaptureFreshFrame(section) {
        this.count++
        return {path:this.count == 1 ? "Loading... Attack tips" : "home"}
    }
}
try {
    flow := StartupFrames()
    if ClashStartup.Ready(BattleScreen(""), "") || !ClashStartup.Ready(BattleScreen(""), "Reload Game")
        throw Error("Blank screens must wait and reconnect dialogs must be handled")
    if !ClashStartup.Ready(BattleScreen(""), "Tap to open Common Chest")
        || !ClashStartup.Ready(BattleScreen(""), "Continue")
        || !ClashStartup.Ready(BattleScreen(""), "Claim")
        throw Error("Treat, chest, continue, and claim screens must pass startup readiness")
    if ClashStartup.Ready(BattleScreen(""), "Loading... Tap to continue")
        throw Error("Loading guard must still block startup readiness")
    if !ClashStartup.Wait(flow) || flow.count != 2 || ADBDisplayWidth != 1920 || ADBDisplayHeight != 1080
        throw Error("A resumed activity still showing loading tips is not ready")
    foreground := false
    stopped := false
    try ClashStartup.Wait(flow)
    catch
        stopped := true
    if !stopped || flow.count != 2
        throw Error("Another app cannot pass the startup check")
    FileAppend("PASS: startup waits for a game screen.", "*")
} catch as e {
    FileAppend("FAIL: " e.Message " at " e.Line, "*")
    ExitApp 1
}
