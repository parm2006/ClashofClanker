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
    trace.States := ["results", "star_bonus", "treat", "treat", "treat", "treat", "treat", "continue", "home"]
    sections.ReturnMainHome()
    Assert(trace.ClaimTaps == 1 && trace.HomeTaps == 16, "Tap Star Bonus Claim before 5 treat taps and Continue")
    trace.States := ["star_bonus", "star_bonus", "treat", "continue", "home"]
    sections.ReturnMainHome()
    Assert(trace.ClaimTaps == 3 && trace.ClaimForceOCRFlags.Length == 3 && !trace.ClaimForceOCRFlags[1] && !trace.ClaimForceOCRFlags[2] && trace.ClaimForceOCRFlags[3] && trace.HomeTaps == 18, "Second Star Bonus Claim attempt must force fresh OCR")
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

    ; TreatState pixel matrix checks (200x100 virtual frame): Continue, Treat chest/box, and Main Village false-positive guard
    tw := 200, th := 100
    contBuf := MakeTreatBuffer(tw, th, "continue", false)
    Assert(BattleScreen(contBuf, tw, th, 16).TreatState() == "continue", "Must detect Treat Continue screen")
    boxBuf := MakeTreatBuffer(tw, th, "treat_box", false)
    Assert(BattleScreen(boxBuf, tw, th, 16).TreatState() == "treat", "Must detect Red Treat Box screen")
    chestBuf := MakeTreatBuffer(tw, th, "treat_chest", false)
    Assert(BattleScreen(chestBuf, tw, th, 16).TreatState() == "treat", "Must detect Star Bonus Chest screen")
    sbBuf := MakeTreatBuffer(tw, th, "star_bonus", false)
    Assert(BattleScreen(sbBuf, tw, th, 16).TreatState() == "star_bonus", "Must detect Star Bonus modal before Claim")
    sbHomeBuf := MakeTreatBuffer(tw, th, "star_bonus", true)
    Assert(BattleScreen(sbHomeBuf, tw, th, 16).TreatState() == "", "Must never false-trigger Star Bonus modal on Main Village")
    homeBuf := MakeTreatBuffer(tw, th, "continue", true)
    Assert(BattleScreen(homeBuf, tw, th, 16).TreatState() == "", "Must never false-trigger TreatState on Main Village")

    FileAppend("PASS: main deployment, shifted spells, timers, rewards, speed, star bonus claim, treat/continue states and results.`n", "*")
    ExitApp 0
} catch as testError {
    FileAppend("FAIL: " testError.Message " at " testError.Line "`n", "*")
    ExitApp 1
}

SetRawRGBA(buf, w, h, x, y, r, g, b) {
    x := Round(x), y := Round(y)
    if (x < 0 || y < 0 || x >= w || y >= h)
        return
    val := 0xFF000000 | (b << 16) | (g << 8) | r
    NumPut("uint", val, buf, 16 + (y * w + x) * 4)
}

MakeTreatBuffer(w, h, kind, withMainVillageHud := false) {
    buf := Buffer(16 + w * h * 4, 0)
    x := w / 2
    if (kind == "continue" || kind == "treat_box") {
        SetRawRGBA(buf, w, h, x, h * 0.65, 167, 119, 39)
        SetRawRGBA(buf, w, h, x - h * 0.20, h * 0.60, 183, 135, 53)
        SetRawRGBA(buf, w, h, x + h * 0.20, h * 0.60, 182, 133, 49)
    }
    if (kind == "continue") {
        SetRawRGBA(buf, w, h, x, h * 0.70, 63, 38, 1)
        for pt in [[x - h * 0.10, h * 0.82], [x + h * 0.10, h * 0.82], [x - h * 0.10, h * 0.89], [x + h * 0.10, h * 0.89]]
            SetRawRGBA(buf, w, h, pt[1], pt[2], 139, 212, 58)
    } else if (kind == "treat_box") {
        SetRawRGBA(buf, w, h, x - h * 0.11, h * 0.40, 200, 40, 40)
        SetRawRGBA(buf, w, h, x + h * 0.10, h * 0.40, 200, 40, 40)
        SetRawRGBA(buf, w, h, x - h * 0.07, h * 0.65, 220, 180, 50)
        SetRawRGBA(buf, w, h, x, h * 0.65, 220, 180, 50)
        SetRawRGBA(buf, w, h, x - h * 0.10, h * 0.82, 90, 65, 45)
        SetRawRGBA(buf, w, h, x + h * 0.10, h * 0.82, 90, 65, 45)
    } else if (kind == "treat_chest") {
        for pt in [[x - h * 0.30, h * 0.75], [x + h * 0.30, h * 0.75], [x - h * 0.30, h * 0.88], [x + h * 0.30, h * 0.88]]
            SetRawRGBA(buf, w, h, pt[1], pt[2], 165, 110, 40)
        SetRawRGBA(buf, w, h, x - h * 0.10, h * 0.82, 90, 65, 45)
        SetRawRGBA(buf, w, h, x + h * 0.10, h * 0.82, 90, 65, 45)
    } else if (kind == "star_bonus") {
        for pt in [[x - h * 0.35, h * 0.17], [x + h * 0.35, h * 0.17], [x - h * 0.45, h * 0.48], [x + h * 0.45, h * 0.48]]
            SetRawRGBA(buf, w, h, pt[1], pt[2], 111, 76, 59)
        for pt in [[x, h * 0.32], [x - h * 0.18, h * 0.32], [x + h * 0.18, h * 0.32]]
            SetRawRGBA(buf, w, h, pt[1], pt[2], 255, 255, 255)
        for pt in [[x + h * 0.04, h * 0.76], [x + h * 0.04, h * 0.835], [x + h * 0.11, h * 0.795]]
            SetRawRGBA(buf, w, h, pt[1], pt[2], 139, 212, 58)
    }
    if withMainVillageHud {
        SetRawRGBA(buf, w, h, h * 0.033, h * 0.922, 230, 180, 50)
        SetRawRGBA(buf, w, h, h * 0.16, h * 0.922, 230, 180, 50)
        for inset in [0.030, 0.037, 0.044] {
            for dy in [-0.006, 0, 0.006] {
                SetRawRGBA(buf, w, h, w - h * inset, h * (0.160 + dy), 70, 50, 90)
                SetRawRGBA(buf, w, h, w - h * inset, h * (0.216 + dy), 80, 200, 70)
            }
        }
    }
    return buf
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
    ClaimTaps := 0
    ClaimForceOCRFlags := []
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
            case "tap_star_bonus_claim":
                this.ClaimTaps++
                this.ClaimForceOCRFlags.Push(args.Length >= 1 ? args[1] : false)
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
