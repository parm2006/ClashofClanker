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

    trace.States := ["results", "treat", "home"]
    sections.ReturnMainHome()
    Assert(trace.HomeTaps == 10 && trace.States.Length == 0, "Results plus 8 unconditional treat taps without polling mid-burst")
    trace.States := ["treat", "waiting", "home"]
    sections.ReturnMainHome()
    Assert(trace.HomeTaps == 18, "Fire all 8 unconditional treat taps even when backdrop changes to waiting afterward")
    trace.States := ["results", "star_bonus", "treat", "home"]
    sections.ReturnMainHome()
    Assert(trace.ClaimTaps == 1 && trace.HomeTaps == 27, "Tap Star Bonus Claim before 8 unconditional treat taps")
    trace.States := ["results", "star_bonus", "treat", "treat", "continue", "home"]
    sections.ReturnMainHome()
    Assert(trace.ClaimTaps == 2 && trace.HomeTaps == 45, "Support consecutive 8-tap treat bursts and standalone Continue")
    trace.States := ["star_bonus", "star_bonus", "treat", "continue", "home"]
    sections.ReturnMainHome()
    Assert(trace.ClaimTaps == 4 && trace.ClaimForceOCRFlags.Length == 4 && !trace.ClaimForceOCRFlags[3] && trace.ClaimForceOCRFlags[4] && trace.HomeTaps == 54, "Second Star Bonus Claim attempt must force fresh OCR")
    trace.States := ["treat", "treat", "treat", "treat", "home"]
    sections.ReturnMainHome()
    Assert(trace.HomeTaps == 78, "Cap consecutive unconditional 8-tap treat bursts at 3")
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
    blankBuf := MakeTreatBuffer(tw, th, "blank_dark", false)
    Assert(BattleScreen(blankBuf, tw, th, 16).TreatState() == "", "Dark frame without outer wooden table must not trigger TreatState")
    glowBuf := Buffer(16 + tw * th * 4, 0)
    for yr in [0.08, 0.16, 0.24] {
        for xr in [0.06, 0.14, 0.22, 0.78, 0.86, 0.94]
            SetRawRGBA(glowBuf, tw, th, tw * xr, th * yr, 135, 115, 100)
    }
    for yr in [0.66, 0.74, 0.82, 0.90] {
        for xr in [0.08, 0.14, 0.20, 0.26, 0.74, 0.80, 0.86, 0.92]
            SetRawRGBA(glowBuf, tw, th, tw * xr, th * yr, 95, 72, 52)
    }
    Assert(BattleScreen(glowBuf, tw, th, 16).TreatState() == "treat", "Must detect glowing Habumi 16:10 treat room with shadowed wood")

    ; 1280x800 Habumi 16:10 BattleScreen.OneX() / BuilderFindNow() / BuilderMatchmaking() checks
    bw := 1280, bh := 800
    btnW := Round(bh * 0.09), btnH := Round(bh * 0.075)
    btnCx := Round(bw - bh * 0.085), btnCy := Round(bh * 0.54)
    oneXBuf := MakeSpeedButtonBuffer(bw, bh, btnCx, btnCy, btnW, btnH, "1x")
    foundOneX := BattleScreen(oneXBuf, bw, bh, 16).OneX()
    Assert(IsObject(foundOneX) && Abs(foundOneX.x - btnCx) <= 2 && Abs(foundOneX.y - btnCy) <= 2,
        "Must detect 1x speed button at Habumi 16:10 offset and return its center")
    fourXBuf := MakeSpeedButtonBuffer(bw, bh, btnCx, btnCy, btnW, btnH, "4x")
    Assert(!BattleScreen(fourXBuf, bw, bh, 16).OneX(),
        "Must reject 4x speed button with wide left crossbar")
    plainGreenBuf := MakeSpeedButtonBuffer(bw, bh, btnCx, btnCy, btnW, btnH, "plain")
    Assert(!BattleScreen(plainGreenBuf, bw, bh, 16).OneX(),
        "Must reject plain green patch without white/black glyph")
    wideGreenBuf := MakeSpeedButtonBuffer(bw, bh, btnCx, btnCy, Round(bh * 0.33), btnH, "1x")
    Assert(!BattleScreen(wideGreenBuf, bw, bh, 16).OneX(),
        "Must reject wide green button such as Find Now!")

    findNowBuf := MakeBuilderModalBuffer(bw, bh, "find_now")
    findNowBtn := BattleScreen(findNowBuf, bw, bh, 16).BuilderFindNow()
    Assert(IsObject(findNowBtn) && findNowBtn.x == Round(bw / 2 + bh * 0.414) && findNowBtn.y == Round(bh * 0.650),
        "Must detect Builder Base Find Now! button on Start Attack modal")
    bbHomeBuf := MakeBuilderModalBuffer(bw, bh, "bb_home")
    Assert(!BattleScreen(bbHomeBuf, bw, bh, 16).BuilderFindNow(),
        "Must not detect Find Now! on Builder Base home")
    mainHomeBuf := MakeBuilderModalBuffer(bw, bh, "main_home")
    Assert(!BattleScreen(mainHomeBuf, bw, bh, 16).BuilderFindNow(),
        "Must not detect Find Now! on Main Village home")

    mmBuf := MakeBuilderModalBuffer(bw, bh, "matchmaking")
    Assert(BattleScreen(mmBuf, bw, bh, 16).BuilderMatchmaking(),
        "Must detect Builder Base matchmaking Cancel button")
    Assert(!BattleScreen(bbHomeBuf, bw, bh, 16).BuilderMatchmaking(),
        "Must not detect matchmaking on Builder Base home")
    Assert(!BattleScreen(findNowBuf, bw, bh, 16).BuilderMatchmaking(),
        "Must not detect matchmaking on Start Attack modal")
    resultsBuf := MakeBuilderModalBuffer(bw, bh, "results")
    Assert(!BattleScreen(resultsBuf, bw, bh, 16).BuilderMatchmaking(),
        "Must not detect matchmaking on results screen")

    FileAppend("PASS: main deployment, shifted spells, timers, rewards, speed, star bonus claim, treat/continue states, results, 1x/4x scan and BB modal detectors.`n", "*")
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
    if (kind == "continue" || kind == "treat_box" || kind == "treat_chest") {
        ; Outer bakery backdrop (top-left & top-right) + outer wooden table (bottom-left & bottom-right).
        for yr in [0.08, 0.16, 0.24] {
            for xr in [0.06, 0.14, 0.22, 0.78, 0.86, 0.94]
                SetRawRGBA(buf, w, h, w * xr, h * yr, 45, 36, 40)
        }
        for yr in [0.58, 0.66, 0.74, 0.82] {
            for xr in [0.08, 0.14, 0.20, 0.26, 0.74, 0.80, 0.86, 0.92]
                SetRawRGBA(buf, w, h, w * xr, h * yr, 155, 108, 52)
        }
    }
    if (kind == "continue") {
        for pt in [[x - h * 0.08, h * 0.835], [x + h * 0.08, h * 0.835], [x - h * 0.08, h * 0.89], [x + h * 0.08, h * 0.89]]
            SetRawRGBA(buf, w, h, pt[1], pt[2], 139, 212, 58)
    } else if (kind == "treat_chest") {
        ; Paint arbitrary bright colors in center/rolling-pin zones to prove center is ignored.
        for pt in [[x, h * 0.50], [x, h * 0.65], [x - h * 0.08, h * 0.835], [x + h * 0.08, h * 0.835]]
            SetRawRGBA(buf, w, h, pt[1], pt[2], 80, 220, 240)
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

FillRawRect(buf, w, h, x1, y1, x2, y2, r, g, b) {
    Loop Max(0, y2 - y1 + 1) {
        y := y1 + A_Index - 1
        Loop Max(0, x2 - x1 + 1)
            SetRawRGBA(buf, w, h, x1 + A_Index - 1, y, r, g, b)
    }
}

MakeSpeedButtonBuffer(w, h, cx, cy, btnW, btnH, mode) {
    buf := Buffer(16 + w * h * 4, 0)
    x1 := Round(cx - btnW / 2), y1 := Round(cy - btnH / 2)
    x2 := x1 + btnW - 1, y2 := y1 + btnH - 1
    FillRawRect(buf, w, h, x1, y1, x2, y2, 139, 212, 58)
    if (mode == "plain")
        return buf
    ; Dark outline around glyph band + crisp white strokes for 1x vs 4x.
    FillRawRect(buf, w, h, Round(x1 + btnW * 0.34), Round(y1 + btnH * 0.28), Round(x1 + btnW * 0.48), Round(y1 + btnH * 0.72), 20, 20, 20)
    FillRawRect(buf, w, h, Round(x1 + btnW * 0.37), Round(y1 + btnH * 0.30), Round(x1 + btnW * 0.44), Round(y1 + btnH * 0.68), 255, 255, 255)
    ; Draw 'x' on the right half
    FillRawRect(buf, w, h, Round(x1 + btnW * 0.58), Round(y1 + btnH * 0.38), Round(x1 + btnW * 0.74), Round(y1 + btnH * 0.64), 255, 255, 255)
    if (mode == "4x") {
        ; Wide horizontal crossbar extending into leftZone (< 0.29 * btnW)
        FillRawRect(buf, w, h, Round(x1 + btnW * 0.16), Round(y1 + btnH * 0.42), Round(x1 + btnW * 0.44), Round(y1 + btnH * 0.54), 255, 255, 255)
    }
    return buf
}

MakeBuilderModalBuffer(w, h, kind) {
    buf := Buffer(16 + w * h * 4, 0)
    if (kind == "find_now") {
        for pt in [[w/2 + h*0.28, h*0.61], [w/2 + h*0.54, h*0.61], [w/2 + h*0.28, h*0.69], [w/2 + h*0.54, h*0.69]]
            SetRawRGBA(buf, w, h, pt[1], pt[2], 139, 212, 58)
    } else if (kind == "bb_home" || kind == "main_home") {
        SetRawRGBA(buf, w, h, h * 0.033, h * 0.922, 230, 180, 50)
        SetRawRGBA(buf, w, h, h * 0.16, h * 0.922, 230, 180, 50)
        for inset in [0.030, 0.037, 0.044] {
            for dy in [-0.006, 0, 0.006] {
                if (kind == "bb_home")
                    SetRawRGBA(buf, w, h, w - h * inset, h * (0.160 + dy), 80, 200, 70)
                else {
                    SetRawRGBA(buf, w, h, w - h * inset, h * (0.160 + dy), 70, 50, 90)
                    SetRawRGBA(buf, w, h, w - h * inset, h * (0.216 + dy), 80, 200, 70)
                }
            }
        }
    } else if (kind == "matchmaking") {
        SetRawRGBA(buf, w, h, w/2 - h*0.05, h*0.86, 210, 45, 45)
        SetRawRGBA(buf, w, h, w/2 + h*0.05, h*0.86, 210, 45, 45)
    } else if (kind == "results") {
        SetRawRGBA(buf, w, h, w/2 - h*0.09, h*0.875, 139, 212, 58)
        SetRawRGBA(buf, w, h, w/2 + h*0.09, h*0.875, 139, 212, 58)
        SetRawRGBA(buf, w, h, w/2, h*0.94, 15, 15, 15)
        ; Also add red at matchmaking coordinates to confirm Results() blocks BuilderMatchmaking()
        SetRawRGBA(buf, w, h, w/2 - h*0.05, h*0.86, 210, 45, 45)
        SetRawRGBA(buf, w, h, w/2 + h*0.05, h*0.86, 210, 45, 45)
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
