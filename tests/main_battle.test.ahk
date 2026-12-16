#Requires AutoHotkey v2
#Warn All, StdOut
#Include ../src/ADBcocbotrefactor_support.ahk
#Include ../src/main_battle.ahk

global IsRunning := true, BattleLoadDelay := 1500
global Inputs := [], Keys := ""
try {
    trace := BattleTrace()
    sections := CreateADBMainFlowSections(trace)
    sections.AttackMainBase()
    Assert(trace.Sequence == "123zqwera", "Three troop slots, one siege, four heroes, one spell type")
    Assert(trace.Shift == 75, "Spell A uses the shared shift")
    sections.ReturnMainHome()
    Assert(trace.HomeTaps == 1, "Only tap Return Home on results")

    trace.States := ["results", "treat", "treat", "treat", "treat", "treat", "treat", "continue", "continue", "home"]
    sections.ReturnMainHome()
    Assert(trace.HomeTaps == 8, "Results, at most five box taps, then one Continue")
    trace.States := ["treat", "home"]
    sections.ReturnMainHome()
    Assert(trace.HomeTaps == 9, "Stop immediately when home appears")
    middle := MainDeploymentMidpoint({startX: 800, startY: 125, endX: 120, endY: 500})
    Assert(middle.x == 460 && middle.y == 312.5, "Heroes and siege share the line center")
    ConfigureADBClientMapping(0, 0, 960, 540, 1920, 1080)
    for xy in [[110,90,408,255], [820,90,1452,255], [120,460,428,845], [800,460,1412,845]] {
        target := MainSpellTarget(xy[1], xy[2], trace.Shift)
        Assert(target.x == xy[3] && target.y == xy[4], "Wrong diagonal shift in Android pixels")
    }
    target := MainSpellTarget(110, 90, 40)
    Assert(target.x == 320 && target.y == 220, "Horizontal offset must track the vertical setting")
    target := MainSpellTarget(485, 90, trace.Shift)
    Assert(target.x == 960 && target.y == 255, "Capping one axis must preserve the other")
    target := MainSpellTarget(485, 269, trace.Shift)
    Assert(target.x == 960 && target.y == 540, "Spells must stop at center")

    monitor := TestMonitor()
    monitor.RecordDrop("1", 100)
    monitor.RecordDrop("q", 6000)
    monitor.RecordDrop("w", 7500)
    Assert(!monitor.AbilitiesDue(35999) && monitor.AbilitiesDue(36000), "First hero starts 30s timer")
    Assert(!monitor.SpeedDue(120099) && monitor.SpeedDue(120100), "First troop starts 120s timer")

    monitor.FirstHero := A_TickCount - 31000
    monitor.FirstDrop := A_TickCount - 121000
    monitor.Frame.reward := true
    monitor.Poll()
    monitor.Poll()
    Assert(Inputs.Length == 0 && Keys == "", "Repeated reward frame must block abilities without double picking")
    monitor.Frame.reward := false
    monitor.Poll()
    monitor.Poll()
    monitor.Poll()
    Assert(Keys == "qwer", "Each hero ability only once")
    Assert(Inputs.Length == 1 && Inputs[1] == 940, "One speed input")
    Loop 2 {
        monitor.Frame.reward := true
        monitor.Poll()
        monitor.Frame.reward := false
        monitor.Poll()
    }
    Assert(Inputs.Length == 1, "All three rewards auto-select without input")
    monitor.Frame.reward := true
    Assert(monitor.BeforeDrop(true), "An overlay must interrupt the current spell line")
    Assert(Inputs.Length == 1, "No fourth reward tap")
    monitor.Frame.resultsVisible := true
    Assert(monitor.Poll() == "results" && monitor.Ended, "Stop deployment at results")

    pixels := Buffer(16 + 4 * 4 * 2, 0)
    NumPut("uint", 0xFF3311AA, pixels, 16 + 4 * 5)
    raw := BattleScreen(pixels, 4, 2, 16)
    Assert(raw.Pixel(1, 1) == 0xAA1133, "Raw Android RGBA conversion")
    FileAppend("PASS: main deployment, shifted spells, timers, rewards, speed and results.`n", "*")
    ExitApp 0
} catch as testError {
    FileAppend("FAIL: " testError.Message " at " testError.Line "`n", "*")
    ExitApp 1
}

class TestMonitor extends MainBattleMonitor {
    Frame := TestScreen()
    ReadFrame() => this.Frame
}

class TestScreen {
    reward := false
    resultsVisible := false
    RewardCards() => this.reward ? {middle: 500, right: 800, y: 240} : false
    InBattle() => true
    Results() => this.resultsVisible
    TreatState() => ""
    OneX() => {x: 940, y: 290}
}

class BattleTrace {
    Sequence := ""
    HomeTaps := 0
    States := ["waiting", "overlay", "results", "home"]
    Do(name, args*) {
        switch name {
            case "random_side": return 4
            case "deploy_main", "deploy_spell":
                this.Sequence .= args[1]
                if name == "deploy_spell" {
                    Assert(args[3] == 75, "Spell offset")
                    this.Shift := args[3]
                }
            case "poll_battle": return this.States.RemoveAt(1)
            case "tap_return_home": this.HomeTaps++
        }
        return true
    }
}

Assert(value, message) {
    if !value
        throw Error(message)
}
SendKey(key) {
    global Keys
    Keys .= key
    return true
}
SafeSleep(*) {
    global monitor
    monitor.Frame.reward := false
    return true
}
RunADBDirectTapAt(x, y) => (Inputs.Push(x), true)
LogMessage(*) => true
class LiveADBFlowPrimitives {
}
InitGDIPlus(*) => false
EnsureADBActionReady(*) => false
RunADBProcess(*) => false
QuoteADBArgument(*) => false
ResolveADBPath(*) => false
DetectVillageFromADBFrame(*) => false
RunADBTapAt(*) => false
RunADBShiftedPlacementAt(*) => false
