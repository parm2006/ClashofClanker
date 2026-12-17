#Requires AutoHotkey v2
#Warn All, StdOut
#Include ../src/OCR.ahk
#Include ../src/upgrade_row_logic.ahk
#Include ../src/drawer_scan.ahk

InitGDIPlus() {
    static token := 0
    if !token {
        pi := Buffer(24, 0)
        NumPut("uint", 1, pi)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", pi, "ptr", 0)
    }
}
global IsRunning := true
class LiveADBFlowPrimitives {
}
SafeSleep(*) => true
global OkayTaps := 0, Clears := 0
ClientToADBPoint(x,y) => {x:x, y:y}
RunADBDirectTapAt(x,y,*) {
    global OkayTaps
    if y == UpgradeMoreBtnY {
        Taps.Push(x "," y)
        return true
    }
    if Abs(x - 1133) > 4 || Abs(y - 680) > 4
        throw Error("Tap outside the 1080p Okay button")
    OkayTaps++
    return true
}
global Frames := [], Taps := []
CaptureADBFrame(*) => A_ScriptDir "\fixtures\upgrades\wall_" Frames.RemoveAt(1) ".png"
LogMessage(msg) => FileAppend(msg Chr(10),"*")
RunADBTapAt(x,y,*) {
    Taps.Push(x "," y)
    return true
}

GetADBClientViewportRect(*) => {x:5, y:42, width:1758, height:983}
global Swipes := 0
SaveADBFrameRegionToPNG(frame, x, y, w, h, path) {
    if Swipes < 4
        throw Error("OCR started before the initial four swipes")
    fixture := Swipes == 4 ? "scrolled" : "wall"
    FileCopy(A_ScriptDir "\fixtures\upgrades\drawer_" fixture ".png", path, true)
    return {width:330}
}
ADBFramePointToClient(crop,x,y) => {x:x, y:y}
RunADBSwipeAt(x,y,x2,y2,ms) {
    global Swipes
    Swipes++
    if (Swipes <= 4) != (y2 < y)
        throw Error("Wrong swipe direction")
    return true
}
SafeFlowWait(*) => true

#Include ../src/wall_upgrades.ahk
global EnableWallUpgrade := true, NoUpgrades := false
global UpgradeMoreBtnX := 579, UpgradeMoreBtnY := 846, AddWall1X := 602, AddWall1Y := 843
global RemoveWallX := 404, RemoveWallY := 842, GoldUpgradeX := 735, GoldUpgradeY := 837
global ElixirUpgradeX := 881, ElixirUpgradeY := 834, Closed := 0
CloseDrawer(*) {
    global Closed
    Closed++
    return true
}
FlowClearTap(*) {
    global Clears
    Clears++
    return true
}
OpenUpgradeDrawer(*) => false
FindUpgradeRow(*) => {cost: 8000000}

try {
    DirCreate(A_ScriptDir "\scratch")
    Loop 6
        Frames.Push("panel")
    selected := ScanBuildingDrawer("wall",true,true,true)
    if !selected || selected.cost != 8000000 || Taps.Length != 1 || Swipes != 5
        throw Error("Expected four swipes down, one back and one selection")
    ; Screenshot 5: connected button x=425..505. The isolated layout
    ; is 50px left on the same viewport. Neither center is shared.
    for saved in [466, 416, 438] {
        target := WallUpgradeMorePoint(693, saved, 605, 466)
        if target.x < 431 || target.x > 449 || target.y != 605 || (saved == 438 && target.x != saved)
            throw Error("Upgrade More missed the overlap for mark " saved)
    }
    for layout in [["four",true],["three",true],["isolated",false],["connected",false]] {
        sample := WallScreen(A_ScriptDir "\fixtures\upgrades\wall_" layout[1] ".png")
        middle := (sample.w - (layout[2] ? sample.h*.478 : 0))/2
        target := WallUpgradeMorePoint(sample.h, middle, sample.h*.813, middle)
        if Abs(target.x - middle + sample.h*.036) > 1
            throw Error("Incorrect shared point on " layout[1])
    }
    if WallScreen(A_ScriptDir "\fixtures\upgrades\wall_gold24.png").ConfirmedWallCount("gold",8000000,4) != 3
        throw Error("Failed the actual 24M Gold confirmation")
    ; No screenshot should be required before Upgrade More and the first Add.
    oneFree := {valid:true,free:1,goblin:false}
    for badgeCase in [{valid:true,free:0,goblin:false},{valid:true,free:2,goblin:false},
        {valid:false,free:1,goblin:false},{valid:true,free:1,goblin:true}] {
        if UpgradeWalls(WallUpgradeState(badgeCase,{gold:true,elixir:true}),true)
            throw Error("Walls require one confirmed normal builder")
    }
    if UpgradeWalls(WallUpgradeState(oneFree,{gold:false,elixir:false}),true) || Taps.Length != 1
        throw Error("Neither threshold met should skip walls before opening the menu")
    goldOnly := WallUpgradeState(oneFree,{gold:true,elixir:false,darkElixir:false})
    both := WallUpgradeState(oneFree,{gold:true,elixir:true,darkElixir:false})
    Frames := ["price_red","price_white","confirmation"]
    Taps := []
    if !UpgradeWalls(goldOnly, true) || Frames.Length || Closed || Taps.Length != 4
        throw Error("Expected a single-wall preview with the drawer left open")
    for tapIndex, expectedPoint in ["567,846","602,843","404,842","735,837"] {
        if Taps[tapIndex] != expectedPoint
            throw Error("Wrong calibrated tap " tapIndex ": " Taps[tapIndex])
    }
    ; Both enabled. The old preference for Elixir must not block affordable Gold.
    Frames := ["price_elixir_red","price_elixir_red","confirmation"]
    Taps := []
    if !UpgradeWalls(both,true) || Taps.Length != 4 || Taps[4] != "735,837"
        throw Error("Expected Gold fallback when a single Elixir upgrade is red")
    ; Four requested, one removal, three allowed. The game actually selected one.
    Frames := ["price_white","price_white","price_red","price_white","confirmation"]
    Taps := []
    if !UpgradeWalls(goldOnly, true) || Frames.Length || Taps.Length != 6 || Taps[5] != "404,842" || OkayTaps
        throw Error("Expected three adds, one removal and a smaller verified preview")
    Frames := ["price_red","price_red","panel"]
    Taps := []
    if UpgradeWalls(goldOnly, true) || Taps.Length != 3 || Closed != 1
        throw Error("Second red price must skip the upgrade")

    ; Older calibration with drawer closed. Four affordable walls is the cap.
    AddWall1X := 884
    elixirOnly := WallUpgradeState(oneFree,{gold:false,elixir:true,darkElixir:false})
    Frames := ["expanded","expanded","expanded","elixir24"]
    Taps := []
    if !UpgradeWalls(elixirOnly, true) || Taps[5] != "881,834" || OkayTaps
        throw Error("Elixir must work independently of Gold and Dark Elixir")
    Frames := ["expanded","expanded","expanded","confirmation"]
    Taps := []
    if UpgradeWalls(both) || Frames.Length || Taps.Length != 5 || Taps[5] != "881,834"
        || Closed != 3 || OkayTaps || Clears != 2
        throw Error("Wrong currency must clear without Okay")
    Frames := ["panel"]
    Taps := []
    if UpgradeWalls(goldOnly, true) || Taps.Length != 2
        throw Error("An unreadable price should stop before purchase")
    dialogFrame := WallScreen(A_ScriptDir "\fixtures\upgrades\wall_elixir24.png")
    if dialogFrame.IsResourcePurchase() || dialogFrame.ConfirmedWallCount("elixir",8000000,4) != 3
        || dialogFrame.ConfirmedWallCount("elixir",8000000,2)
        || dialogFrame.ConfirmedWallCount("elixir",7000000,4)
        || dialogFrame.ConfirmedWallCount("gold",8000000,4)
        throw Error("Wrong currency, excessive count or invalid multiple accepted")
    if !WallScreen(A_ScriptDir "\fixtures\upgrades\wall_gem.png").IsResourcePurchase()
        throw Error("Missing resource purchase was not recognized")
    Clears := 0
    Frames := ["expanded","expanded","expanded","elixir24","panel"]
    if !UpgradeWalls(both) || OkayTaps != 1 || Clears != 1 || Frames.Length
        throw Error("Expected one Okay for three actual walls")
    Frames := ["expanded","expanded","expanded","gem"]
    if UpgradeWalls(both) || OkayTaps != 1 || Clears != 2 || Frames.Length
        throw Error("Gem offer should clear without tapping Okay")
    Frames := ["expanded","expanded","expanded","elixir24","gem"]
    if UpgradeWalls(both) || OkayTaps != 2 || Clears != 3 || Frames.Length
        throw Error("Gem offer after Okay should clear without a second tap")
    AddWall1X := 602
    Taps := []
    Frames := ["price_white","price_white","price_white","gem","panel"]
    if UpgradeWalls(goldOnly) || Taps.Length != 6 || Float(StrSplit(Taps[6],",")[1]) >= 500
        throw Error("Dismissal must stay clear of the open drawer")
    FileAppend("PASS: builder reservation, independent thresholds, calibration, backoff, three-of-four confirmation, preview, currency, cap and gem skips." Chr(10),"*")
} catch as e {
    FileAppend(e.Message " " e.Line Chr(10),"*")
    ExitApp 1
}
