#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include "..\src\OCR.ahk"
#Include "..\src\upgrade_rows.ahk"
class WallScreen extends BuildingDrawer {
}
RunADBDirectTapAt(*) => false

; Saved-capture integration test: no ADB connection or input is used.
global BuilderFaceX := 0, BuilderFaceY := 0
global CapturePath := A_Args.Length ? A_Args[1] : A_ScriptDir "\fixtures\upgrades\builders_hut_drawer.png"
class RankedDrawer extends BuildingDrawer {
    __New() {
        this.bitmap := 0
    }
    CardTops(width) => [1, 2, 3, 4]
    ReadCard(top, width) => {top: top, name: "Wall", hero: false, wall: true}
    WallCost(row, width) => [3000000, 3000000, 8000000, 0][row.top]
}

CheckDrawerFixtures() {
    choice := RankedDrawer().ReadPage(330, "wall", true).best
    if choice.top != 2 || choice.cost != 3000000
        throw Error("Expected the bottommost cheapest affordable wall")
    ; Only the HUD strip is stored. Restore the full frame scale for the search.
    strip := FramePixels(A_ScriptDir "\fixtures\availability\builder_strip_1_of_6.png")
    strip.h := 1080
    for estimate in [47, 72, 100] {
        if Abs(BuilderBadgeCenterY(strip, 83, estimate) - 72) > 2
            throw Error("Missed builder count near y=" estimate)
    }
    for free in [0, 3] {
        badge := FramePixels(A_ScriptDir "\fixtures\availability\builders_" free "_of_6.png")
        if BuilderBadgeHasZero(badge) != (free == 0)
            throw Error("Wrong zero-builder reading")
    }
    ; Match the annotated list and verify that switching from 16:9 to
    ; 16:10 leaves both the top and the footer outside the OCR crop.
    rect := BuilderListRect({x:0,y:40,width:375,height:694})
    if rect.x != 43 || rect.y != 86 || rect.width != 332 || rect.height != 575
        throw Error("Scan does not match the marked list")
    for gameWidth in [1920,1728] {
        rect := BuilderListRect({x:8,y:30,width:gameWidth,height:1080})
        if rect.x + rect.width != gameWidth + 8 || rect.width != 516 || rect.y != 102 || rect.height != 895
            throw Error("Wrong list bounds for " gameWidth "x1080")
    }
    sample := BuildingDrawer(A_ScriptDir "\fixtures\upgrades\drawer_blue_list.png")
    cards := sample.CardTops(sample.w)
    if cards.Length != 10 || cards[1] > 30 || cards[-1] < 510
        throw Error("Expected ten full cards from Air Bomb to Crafting Station, found " cards.Length)
    found := sample.ReadPage(sample.w, "wall", true).best
    if !found || found.cost != 8000000 || Abs(found.y-100) > 10
        throw Error("Missed the 8M wall on the marked list")
    found := sample.ReadPage(sample.w, "builder", true, {gold:true,elixir:false,darkElixir:false}).best
    if !found || found.currency != "gold" || Abs(found.y-44) > 10
        throw Error("First affordable building should be the top Air Bomb")
    for scenario in [["mixed", "gold", 206], ["mixed", "elixir", 118], ["dark", "darkElixir", 340]] {
        sample := BuildingDrawer(A_ScriptDir "\fixtures\upgrades\drawer_" scenario[1] ".png")
        bars := {gold:false, elixir:false, darkElixir:false}
        currency := scenario[2]
        bars.%currency% := true
        found := sample.ReadPage(516, "builder", true, bars).best
        if !found || found.currency != currency || Abs(found.y-scenario[3]) > 22
            throw Error("Wrong resource row for " currency ": " (found ? found.name : "none"))
    }
    sample := BuildingDrawer(A_ScriptDir "\fixtures\upgrades\drawer_mixed.png")
    found := sample.ReadPage(516, "wall", true).best
    if !found || found.cost != 8000000 || found.y > 62
        throw Error("Missed 8M wall at the top of the list")
    for buttonCase in [["gold","gold"],["crafting","darkElixir"],["gems",""]] {
        sample := BuildingDrawer(A_ScriptDir "\fixtures\upgrades\building_" buttonCase[1] ".png")
        for currency in ["gold","elixir","darkElixir"] {
            if !!sample.BuildingConfirm(currency) != (currency == buttonCase[2])
                throw Error("Wrong confirm for " buttonCase[1] " using " currency)
        }
    }
    folder := A_ScriptDir "\fixtures\upgrades\drawer_"
    for size in ["small", "medium", "large"] {
        drawer := BuildingDrawer(folder size ".png")
        tops := drawer.CardTops(drawer.w)
        if tops.Length != 4
            throw Error("Expected four hero cards at " size ", got " tops.Length)
        for top in tops {
            if !drawer.ReadCard(top, drawer.w).hero
                throw Error("Missed hero at " size " y=" top)
        }
    }
    drawer := BuildingDrawer(folder "prince.png")
    if !IsUpgradeHero(drawer.ReadText(4, 16, 210, 40, 900/drawer.w))
        throw Error("Missed Minion Prince")
    drawer := BuildingDrawer(folder "top.png")
    first := drawer.ReadPage(330, "builder", true).best
    if !first || Abs(first.top - 253) > 3
        throw Error("Did not select Crafting Station after active timers")
    drawer := BuildingDrawer(folder "scrolled.png")
    if !drawer.ReadCard(365, 330).hero || drawer.ReadCard(231, 330).hero
        throw Error("Grand Warden and Blacksmith must be classified separately")
    drawer := BuildingDrawer(folder "wall.png")
    wall := drawer.ReadPage(330, "wall", true).best
    if !wall || wall.cost != 8000000 || drawer.ReadPage(330, "builder", true).best
        throw Error("Wall price or exclusion failed")
    FileAppend("PASS: three sizes, Prince, Warden, timer exclusion, first building and wall price." Chr(10), "*")
}
try {
    CheckDrawerFixtures()
    picked := FindUpgradeRow("builder")
    if !IsObject(picked) || !InStr(UpgradeRowName(picked.name), "buildershut")
        throw Error("Expected the visible Hut, got " (IsObject(picked) ? picked.name : picked))
    if Abs(picked.y - 177) > 8
        throw Error("Wrong normalized row coordinate: " picked.y)
    FileAppend("PASS: whole-region OCR selects Hut at y=" picked.y ", tapped=" picked.tapped "`n", "*")
    ExitApp(0)
} catch as err {
    FileAppend("FAIL: " err.Message "`n", "*")
    ExitApp(1)
}

GetADBClientViewportRect() => {x: 0, y: 0, width: 1280, height: 800}
CaptureADBFrame(fresh) => CapturePath
SaveADBFrameRegionToPNG(frame, x, y, w, h, path) {
    SplitPath(path, , &directory)
    DirCreate(directory)
    FileCopy(frame, path, true)
    ; This fixture contains the left 80% of the Buildings drawer.
    return {x: 0, y: 0, width: 410}
}
RunWaitPythonScript(arguments) {
    command := '"' A_ScriptDir '\..\.venv\Scripts\python.exe" "' A_ScriptDir '\..\src\vision_hook.py" ' arguments
    if RunWait(command, , "Hide") != 0
        throw Error("Preprocessing failed")
    return "SUCCESS:"
}
ADBFramePointToClient(crop, x, y) => {x: x, y: y}
LogMessage(message) => FileAppend(message "`n", "*")
RunADBTapAt(*) {
    throw Error("Unexpected tap")
}
RunADBSwipeAt(*) {
    throw Error("Unexpected swipe")
}
SafeFlowWait(*) {
    throw Error("Unexpected wait")
}

InitGDIPlus() {
    static token := 0
    if !token {
        pi := Buffer(24, 0)
        NumPut("uint", 1, pi)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", pi, "ptr", 0)
    }
}
