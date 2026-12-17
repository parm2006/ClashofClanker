; The action bar and confirmation dialog use different layouts. Never
; substitute the generic building Confirm point or an arbitrary green pixel.
class WallScreen extends BuildingDrawer {
    ; Only sample the price digits on the expanded row. The panel moves
    ; the row to the center of the remaining village area.
    ActionColor(resource, drawerOpen) {
        center := (this.w - (drawerOpen ? this.h*.478 : 0))/2
        x := center + this.h*(resource == "gold" ? .146 : .292)
        white := 0, red := 0
        Loop 17 {
            y := this.h*(.752 + A_Index*.0025)
            Loop 40 {
                c := this.Pixel(x + this.h*(-.063 + A_Index*.0025), y)
                r := c >> 16, g := (c >> 8) & 255, b := c & 255
                if Min(r, g, b) > 192 && Max(r,g,b)-Min(r,g,b) < 40
                    white++
                if r > 185 && g < 142 && b < 138
                    red++
            }
        }
        return white >= 17 && white > red*2 ? "ready" : red >= 17 && red > white*2 ? "expensive" : "unknown"
    }

    IsResourcePurchase() {
        ; "You need more ..." uses one centered gem button and a red X.
        ; A resource confirmation has separate Cancel and Okay buttons.
        h := this.h, center := this.w/2
        if !this.Color(center - h*.296, h*.51, "white") || !this.Color(center + h*.296, h*.51, "white")
            return false
        if this.Color(center - h*.11, h*.61, "green")
            && (this.Color(center + h*.28, h*.35, "red") || this.Color(center + h*.327, h*.35, "red"))
            return true
        return RegExMatch(this.ReadText(center-h*.35, h*.41, h*.70, h*.14, 1450/h),
            "i)\b(missing|gems?|buy)\b") != 0
    }

    ConfirmedWallCount(resource, unitPrice, requested) {
        h := this.h, center := this.w/2
        if unitPrice <= 0 || requested < 1 || requested > 4
            return 0
        if !this.Color(center - h*.235, h*.65, "red") || !this.Color(center + h*.235, h*.65, "green")
            return 0
        text := this.ReadText(center-h*.35, h*.41, h*.70, h*.14, 1450/h)
        if RegExMatch(text, "i)\b(gems?|missing|buy|dark)\b")
            || !RegExMatch(text, "i)\bupgrade\b[^\d]*\bwalls?\b[^\d]*?([1-9][\d ,]*)\s*(gold|elixir)\b", &price)
            || StrLower(price[2]) != resource
            return 0
        digits := RegExReplace(price[1], "[ ,]", "")
        if StrLen(digits) > 9 || RegExReplace(text, "\D", "") != digits
            return 0
        amount := Integer(digits)
        if Mod(amount, unitPrice) || amount > unitPrice * requested
            return 0
        return amount // unitPrice
    }
}

; Add Wall (+1) is centered in both expanded layouts. Before expanding,
; Upgrade More is centered there for a row and half a slot left for an
; isolated wall. Aim one quarter-slot left, inside the shared strip.
WallUpgradeMorePoint(height, markedX, markedY, addX) {
    offset := (addX - markedX) / height
    if offset < .025 || offset > .047
        markedX := Round(addX - height*.036)
    return {x:markedX, y:markedY}
}

TapWallUpgradeMore() {
    global UpgradeMoreBtnX, UpgradeMoreBtnY, AddWall1X
    target := WallUpgradeMorePoint(GetADBClientViewportRect().height, UpgradeMoreBtnX, UpgradeMoreBtnY, AddWall1X)
    LogMessage("Wall upgrade: tapping shared Upgrade More area at (" target.x ", " target.y ").")
    ; Random tap jitter can push an edge mark outside the shared strip.
    point := ClientToADBPoint(target.x, target.y)
    return RunADBDirectTapAt(point.x, point.y, 200)
}

WallUpgradeState(builders, thresholds) {
    eligible := builders.valid && builders.free == 1 && !builders.goblin
    return {
        canUpgrade: eligible && (thresholds.gold || thresholds.elixir),
        gold: thresholds.gold, elixir: thresholds.elixir,
        free: builders.free, goblin: builders.goblin, valid: builders.valid
    }
}

ClearWallSelection(drawerOpen) {
    if drawerOpen && IsBuildingDrawerOpen(FramePixels(CaptureADBFrame(true))) && !CloseDrawer()
        return false
    return FlowClearTap()
}

ClearUpgradeSelection() {
    screen := WallScreen(CaptureADBFrame(true))
    if screen.IsResourcePurchase() {
        screen := ""
        return SkipUpgradeDialog(true, "Missing resources. No gems will be spent.")
    }
    if IsBuildingDrawerOpen(screen) && !CloseDrawer()
        return false
    return FlowClearTap()
}

SkipUpgradeDialog(drawerOpen, reason) {
    LogMessage(reason " Clearing and skipping this upgrade.")
    ; The normal right-side clear point hits an upgrade row behind this dialog.
    if !drawerOpen {
        FlowClearTap()
        return false
    }
    viewport := GetADBClientViewportRect()
    if RunADBTapAt(viewport.x + viewport.width*.17, viewport.y + viewport.height*.37, 80)
        && SafeSleep(450) && IsBuildingDrawerOpen(FramePixels(CaptureADBFrame(true)))
        CloseDrawer()
    return false
}

FindAnyWallInDropdown() {
    global EnableWallUpgrade
    return EnableWallUpgrade && IsObject(FindUpgradeRow("wall", true, true))
}

UpgradeWalls(wallState := "", preview := false) {
    global EnableWallUpgrade, NoUpgrades, IsRunning
    global AddWall1X, AddWall1Y, RemoveWallX, RemoveWallY
    global GoldUpgradeX, GoldUpgradeY, ElixirUpgradeX, ElixirUpgradeY
    if !EnableWallUpgrade || NoUpgrades || !IsRunning
        return false
    if !IsObject(wallState) {
        live := LiveADBFlowPrimitives()
        wallState := live.ReadWallState(live.CaptureFreshFrame("walls"))
    }
    if !wallState.valid || wallState.goblin || wallState.free != 1 {
        LogMessage("Walls skipped: exactly one free regular builder is required.")
        return false
    }
    if !wallState.canUpgrade || !(wallState.gold || wallState.elixir) {
        LogMessage("Walls skipped: neither Gold nor Elixir meets its threshold.")
        return false
    }
    resource := wallState.elixir ? "elixir" : "gold"
    LogMessage("Wall thresholds: Gold=" (wallState.gold ? "YES" : "NO")
        ", Elixir=" (wallState.elixir ? "YES" : "NO") ". Using " resource ".")
    OpenUpgradeDrawer("builder")
    row := FindUpgradeRow("wall", true, true)
    if !row {
        LogMessage("No affordable wall row found. Closing the builder drawer.")
        CloseDrawer()
        return false
    }
    if !SafeSleep(1200)
        return false
    ; +1 is the middle button. Its saved position tells us which layout
    ; the user calibrated (drawer open or closed).
    viewport := GetADBClientViewportRect()
    drawerOpen := AddWall1X < viewport.x + viewport.width/2 - viewport.height*.12
    if !drawerOpen && (!CloseDrawer() || !SafeSleep(450))
        return false

    if !TapWallUpgradeMore() || !SafeSleep(650)
        return false
    count := 1
    Loop 3 {
        if !RunADBTapAt(AddWall1X, AddWall1Y, 200) || !SafeSleep(500)
            return false
        count++
        state := WallScreen(CaptureADBFrame(true)).ActionColor(resource, drawerOpen)
        LogMessage("Wall price for " count " wall(s) in " resource ": " state ".")
        if state == "ready"
            continue
        if state == "expensive" {
            LogMessage("Red price. Removing exactly one wall.")
            if !RunADBTapAt(RemoveWallX, RemoveWallY, 200) || !SafeSleep(500)
                return false
            count--
            prices := WallScreen(CaptureADBFrame(true))
            state := prices.ActionColor(resource, drawerOpen)
            ; If even one wall is red for Elixir, allow the enabled Gold option.
            if count == 1 && state == "expensive" && resource == "elixir" && wallState.gold
                && prices.ActionColor("gold", drawerOpen) == "ready" {
                resource := "gold"
                state := "ready"
            }
            prices := ""
            LogMessage("Rechecked " count " wall(s) in " resource ": " state ".")
        }
        if state != "ready" {
            LogMessage("No readable white price for " count " wall(s). Skipping without confirming.")
            ClearWallSelection(drawerOpen)
            return false
        }
        break
    }

    x := resource == "gold" ? GoldUpgradeX : ElixirUpgradeX
    y := resource == "gold" ? GoldUpgradeY : ElixirUpgradeY
    if !RunADBTapAt(x, y, 200) || !SafeSleep(950)
        return false
    dialog := WallScreen(CaptureADBFrame(true))
    if dialog.IsResourcePurchase() {
        dialog := ""
        return SkipUpgradeDialog(drawerOpen, "Missing resources. No gems will be spent.")
    }
    actualCount := dialog.ConfirmedWallCount(resource, row.cost, count)
    if !actualCount {
        dialog := ""
        return SkipUpgradeDialog(drawerOpen, "Could not verify up to " count " walls at " row.cost " " resource " each. No confirmation sent.")
    }
    if actualCount != count
        LogMessage("Requested " count " wall(s). The dialog confirms " actualCount " at " row.cost " each.")
    count := actualCount
    if preview {
        LogMessage("Wall test verified " count " wall(s) for " (row.cost * count) " " resource ". Review the open dialog. No confirmation sent.")
        return true
    }
    LogMessage("Confirming " count " wall(s) for " (row.cost * count) " " resource ".")
    if !RunADBDirectTapAt(dialog.w/2 + dialog.h*.16, dialog.h*.63, 200)
        return false
    dialog := ""
    if !SafeSleep(1400)
        return false
    after := WallScreen(CaptureADBFrame(true))
    if after.IsResourcePurchase() {
        after := ""
        return SkipUpgradeDialog(drawerOpen, "Missing resources after Okay. No gems will be spent.")
    }
    if drawerOpen && IsBuildingDrawerOpen(after) && !CloseDrawer()
        return false
    return FlowClearTap()
}
