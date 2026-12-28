; Shared by the controller and click visualizer. Keep one input in flight at
; a time so Pause and battle overlays can interrupt even a long troop line.
DeployMainLine(key, count, x1, y1, x2, y2, delay, shift, battle) {
    global IsRunning
    Loop count {
        if !IsRunning
            throw Error("Deployment cancelled.")
        first := A_Index == 1
        interrupted := false
        if IsObject(battle) {
            interrupted := battle.BeforeDrop(shift && Mod(A_Index, 3) == 1)
            if battle.Ended
                return
        }
        if (first || interrupted) && !SendKey(key)
            throw Error("Could not select battle slot " key ".")
        t := count > 1 ? (A_Index - 1) / (count - 1) : 0.5
        x := x1 + t * (x2 - x1), y := y1 + t * (y2 - y1)
        placed := shift ? RunADBShiftedPlacementAt(x, y, shift, delay) : RunADBTapAt(x, y, delay)
        if !placed
            throw Error("Placement failed for " key ".")
        if IsObject(battle)
            battle.RecordDrop(key, A_TickCount)
    }
}

MainDeploymentMidpoint(side) {
    return {x: (side.startX + side.endX) / 2, y: (side.startY + side.endY) / 2}
}

class MainBattleMonitor {
    FirstDrop := 0
    FirstHero := 0
    AbilitiesSent := false
    LastSpeedTap := 0
    LastProbe := 0
    Ended := false

    RecordDrop(key, now) {
        if !this.FirstDrop
            this.FirstDrop := now
        if !this.FirstHero && InStr("qwer", key)
            this.FirstHero := now
    }

    AbilitiesDue(now) {
        return !this.AbilitiesSent && this.FirstHero && now - this.FirstHero >= 30000
    }

    SpeedDue(now) {
        return this.FirstDrop && now - this.FirstDrop >= 120000
            && (!this.LastSpeedTap || now - this.LastSpeedTap >= 3000)
    }

    BeforeDrop(force) {
        if this.Ended || !this.FirstDrop
            return false
        if !force && A_TickCount - Max(this.FirstDrop, this.LastProbe) < 4000 && !this.AbilitiesDue(A_TickCount)
            return false
        interrupted := false
        Loop 60 {
            state := this.Poll(true)
            if state != "overlay"
                return interrupted || state == "ability"
            interrupted := true
            if !SafeSleep(300)
                throw Error("Deployment cancelled.")
        }
        throw Error("Reward overlay did not clear. Pausing deployment.")
    }

    ReadFrame() => BattleScreen.Capture()

    Poll(deploying := false) {
        screen := this.ReadFrame()
        this.LastProbe := A_TickCount
        ; Event cards expire by themselves, including on the victory screen.
        if screen.RewardCards()
            return "overlay"
        if treat := screen.TreatState() {
            this.Ended := true
            return treat
        }
        if screen.Results() {
            this.Ended := true
            return "results"
        }
        if !this.Ended && this.SpeedDue(A_TickCount) && screen.InBattle() && (button := screen.OneX()) {
            this.LastSpeedTap := A_TickCount
            if RunADBDirectTapAt(button.x, button.y)
                LogMessage("Battle speed: tapped 1x after two minutes.")
            return "waiting"
        }
        if screen.InBattle() {
            if !this.Ended && this.AbilitiesDue(A_TickCount) {
                this.AbilitiesSent := true
                LogMessage("Using hero abilities " Round((A_TickCount - this.FirstHero) / 1000, 1) "s after first hero.")
                for key in ["q", "w", "e", "r"] {
                    if !SendKey(key)
                        throw Error("Hero ability input failed for " key ".")
                }
                return "ability"
            }
        } else if !deploying {
            if screen.Village() == "main" {
                this.Ended := true
                return "home"
            }
        }
        return "waiting"
    }
}

#Include "frame_pixels.ahk"

class BattleScreen extends FramePixels {
    ; Raw screencap avoids PNG compression on the emulator. Android uses
    ; 12- or 16-byte headers and RGBA/RGBX pixels. Fall back for other formats.
    static Capture() {
        static rawSupported := true
        if rawSupported {
            ready := EnsureADBActionReady()
            if !ready.Ok
                throw Error(ready.Message)
            serial := ready.Serial
            path := A_ScriptDir "\scratch\battle.rgba"
            command := A_ComSpec ' /D /S /C ""' ResolveADBPath() '" -s ' QuoteADBArgument(serial) ' exec-out screencap > "' path '" 2>nul"'
            try {
                if RunADBProcess(command, 8) == 0 {
                    data := FileRead(path, "RAW")
                    if data.Size >= 16 {
                        w := NumGet(data, 0, "uint"), h := NumGet(data, 4, "uint")
                        fmt := NumGet(data, 8, "uint")
                        header := data.Size - w * h * 4
                        if w > h && h > 0 && (fmt == 1 || fmt == 2) && (header == 12 || header == 16)
                            return BattleScreen(data, w, h, header)
                    }
                }
            } finally {
                try FileDelete(path)
            }
            rawSupported := false
        }
        frame := LiveADBFlowPrimitives().CaptureFreshFrame("battle")
        return BattleScreen(frame.path)
    }

    Village() {
        ; Home has a yellow Battle button. A battle and the shop can also
        ; display resources, so an icon by itself cannot establish home.
        h := this.h
        if !this.Color(h*.033, h*.922, "gold") || !this.Color(h*.16, h*.922, "gold")
            return "battle"
        third := this.ResourceIcon(.160)
        if third == "gem"
            return "builder"
        if third == "dark" && this.ResourceIcon(.216) == "gem"
            return "main"
        return "battle"
    }

    ResourceIcon(row) {
        ; Sample inside the icon, away from the dark bar and its white text.
        ; In Builder Base the green gem replaces the Dark Elixir drop.
        gem := 0, dark := 0
        for inset in [.030, .037, .044] {
            for dy in [-.006, 0, .006] {
                c := this.Pixel(this.w - this.h*inset, this.h*(row + dy))
                r := c >> 16, g := (c >> 8) & 255, b := c & 255
                if g > 135 && g > r + 5 && g > b + 50
                    gem++
                if r < 105 && g < 85 && b < 115 && b > g + 6 && r > g + 3
                    dark++
            }
        }
        return gem >= 5 ? "gem" : dark >= 4 ? "dark" : ""
    }

    InBattle() {
        ; Red End Battle/Surrender button anchored to lower left.
        for y in [0.78, 0.80, 0.815] {
            if this.Color(this.h * 0.18, this.h * y, "red")
                && (this.Color(this.h * 0.035, this.h * y, "red")
                || this.Color(this.h * 0.255, this.h * y, "red"))
                return true
        }
        return false
    }

    Results() {
        ; Both sides of the centered green Return Home button.
        for y in [0.85, 0.875, 0.89] {
            if this.Color(this.w/2 - this.h*0.09, this.h*y, "green")
                && this.Color(this.w/2 + this.h*0.09, this.h*y, "green")
                && this.Color(this.w/2, this.h*0.94, "black")
                && !this.InBattle()
                return true
        }
        return false
    }

    BuilderFindNow() {
        ; Centered "Start Attack" modal in Builder Base: green "Find Now!" button.
        if this.InBattle() || this.Village() != "battle"
            return false
        h := this.h
        if this.Color(this.w / 2 + h * 0.28, h * 0.61, "green")
            && this.Color(this.w / 2 + h * 0.54, h * 0.61, "green")
            && this.Color(this.w / 2 + h * 0.28, h * 0.69, "green")
            && this.Color(this.w / 2 + h * 0.54, h * 0.69, "green")
            return {x: Round(this.w / 2 + h * 0.414), y: Round(h * 0.650)}
        return false
    }

    BuilderMatchmaking() {
        ; Red "Cancel" button centered near bottom during Builder Base matchmaking.
        if this.Village() != "battle" || this.BuilderFindNow() || this.Results()
            return false
        h := this.h
        for y in [0.83, 0.86, 0.89] {
            if this.Color(this.w / 2 - h * 0.05, h * y, "red")
                && this.Color(this.w / 2 + h * 0.05, h * y, "red")
                return true
        }
        return false
    }

    OneX() {
        ; Locate the lime button and the narrow white 1 with dark outline.
        ; A 4 has a wide white crossbar extending left of the vertical stem.
        h := this.h
        for cy in [0.58, 0.578, 0.582, 0.505, 0.50] {
            for inset in [0.056, 0.134, 0.055, 0.057, 0.054, 0.058, 0.133, 0.135] {
                x := this.w - h * inset, y := h * cy
                if !this.Color(x, y - h*0.032, "green") || !this.Color(x, y + h*0.030, "green")
                    continue
                if this.Color(x - h*0.011, y - h*0.004, "white")
                    && this.Color(x + h*0.009, y - h*0.004, "white")
                    && this.Color(x - h*0.023, y, "green")
                    && this.Color(x - h*0.010, y + h*0.013, "black")
                    && !this.Color(x - h*0.021, y - h*0.002, "white")
                    return {x: x, y: y}
            }
        }
        ; Resolution-independent bounding-box scan on the right battle margin.
        scanLeft := Max(0, Round(this.w - h * 0.22))
        scanRight := Max(scanLeft, Round(this.w - h * 0.015))
        scanTop := Round(h * 0.34)
        scanBottom := Round(h * 0.76)
        step := Max(2, Round(h * 0.006))
        maxSpan := Max(1, Round(h * 0.18))
        maxHeight := Max(1, Round(h * 0.13))
        minSize := Max(1, Round(h * 0.045))
        visited := []
        gy := scanTop
        while gy <= scanBottom {
            gx := scanLeft
            while gx <= scanRight {
                if !this.Color(gx, gy, "green") {
                    gx += step
                    continue
                }
                seen := false
                for box in visited {
                    if gx >= box.x1 && gx <= box.x2 && gy >= box.y1 && gy <= box.y2 {
                        seen := true
                        break
                    }
                }
                if seen {
                    gx += step
                    continue
                }
                x1 := gx
                leftLimit := Max(0, gx - maxSpan)
                while x1 > leftLimit && this.Color(x1 - 1, gy, "green")
                    x1--
                x2 := gx
                rightLimit := Min(this.w - 1, gx + maxSpan)
                while x2 < rightLimit && this.Color(x2 + 1, gy, "green")
                    x2++
                bw := x2 - x1 + 1
                if bw < minSize || bw > Round(h * 0.17) {
                    gx += step
                    continue
                }
                midX := Round((x1 + x2) / 2)
                leftIn := Round(x1 + bw * 0.18)
                rightIn := Round(x2 - bw * 0.18)
                y1 := gy
                topLimit := Max(0, gy - maxHeight)
                while y1 > topLimit
                    && (this.Color(midX, y1 - 1, "green")
                        || (this.Color(leftIn, y1 - 1, "green") && this.Color(rightIn, y1 - 1, "green")))
                    y1--
                y2 := y1
                scanY := y1 + minSize
                botLimit := Min(this.h - 1, y1 + maxHeight)
                misses := 0
                while scanY <= botLimit {
                    barHits := 0
                    Loop 5 {
                        bx := Round(x1 + bw * (0.20 + (A_Index - 1) * 0.15))
                        if this.Color(bx, scanY, "green")
                            barHits++
                    }
                    if barHits >= 4 {
                        y2 := scanY
                        misses := 0
                    } else if y2 > y1 && barHits < 2 {
                        misses++
                        if misses >= 2
                            break
                    }
                    scanY++
                }
                visited.Push({x1: x1, y1: y1, x2: x2, y2: y2})
                bh := y2 - y1 + 1
                if bh < minSize || bh > maxHeight {
                    gx += step
                    continue
                }
                ratio := bw / bh
                if ratio < 0.70 || ratio > 2.25 {
                    gx += step
                    continue
                }
                topBarHits := 0
                topCheckY := Round(y1 + bh * 0.12)
                Loop 5 {
                    bx := Round(x1 + bw * (0.20 + (A_Index - 1) * 0.15))
                    if this.Color(bx, topCheckY, "green")
                        topBarHits++
                }
                edgeCheckY := Round((y1 + y2) / 2)
                edgesGreen := this.Color(x1 + bw * 0.08, edgeCheckY, "green")
                    && this.Color(x2 - bw * 0.08, edgeCheckY, "green")
                if topBarHits < 4 || !edgesGreen {
                    gx += step
                    continue
                }
                tyStart := Round(y1 + bh * 0.22)
                tyEnd := Round(y2 - bh * 0.22)
                txStart := Round(x1 + bw * 0.10)
                txEnd := Round(x2 - bw * 0.10)
                tyStep := Max(1, Round(bh / 20))
                txStep := Max(1, Round(bw / 26))
                whiteCount := 0, blackCount := 0
                leftZoneWhite := 0, stemZoneWhite := 0, rightZoneWhite := 0
                ty := tyStart
                while ty <= tyEnd {
                    tx := txStart
                    while tx <= txEnd {
                        if this.Color(tx, ty, "white") {
                            whiteCount++
                            if tx < x1 + bw * 0.29
                                leftZoneWhite++
                            else if tx <= x1 + bw * 0.52
                                stemZoneWhite++
                            else if tx <= x1 + bw * 0.88
                                rightZoneWhite++
                        } else if this.Color(tx, ty, "black") {
                            blackCount++
                        }
                        tx += txStep
                    }
                    ty += tyStep
                }
                cy := (y1 + y2) / 2
                leftMarginGreen := this.Color(x1 + bw * 0.20, cy, "green") || this.Color(x1 + bw * 0.22, cy, "green")
                if whiteCount >= 6 && blackCount >= 4 && stemZoneWhite >= 2
                    && rightZoneWhite >= 2 && leftZoneWhite <= 1 && leftMarginGreen
                    return {x: Round((x1 + x2) / 2), y: Round((y1 + y2) / 2)}
                gx += step
            }
            gy += step
        }
        return false
    }

    CardEdge(x, y) {
        return this.Color(x, y, "silver") || this.Color(x, y, "gold")
    }

    RewardCards() {
        ; The reference is cropped horizontally. Find the six tall card
        ; edges instead of assuming that the middle card is screen center.
        h := this.h, edges := []
        step := Max(1, Round(h / 450))
        Loop Floor(this.w / step) {
            x := A_Index * step
            if !this.CardEdge(x, h*0.41) || !this.CardEdge(x, h*0.52) || !this.CardEdge(x, h*0.65)
                continue
            if !edges.Length || x - edges[-1] > h*0.03
                edges.Push(x)
        }
        Loop Max(0, edges.Length - 5) {
            i := A_Index, width := edges[i+1] - edges[i]
            gap := edges[i+2] - edges[i+1]
            if width < h*0.24 || width > h*0.39 || gap < h*0.045 || gap > h*0.13
                continue
            if Abs(edges[i+3] - edges[i+2] - width) > h*0.025
                || Abs(edges[i+5] - edges[i+4] - width) > h*0.025
                || Abs(edges[i+4] - edges[i+3] - gap) > h*0.025
                continue
            mid := edges[i+2] + width/2
            for y in [0.065, 0.10, 0.14, 0.16, 0.18, 0.265, 0.28, 0.30] {
                if this.Color(mid - width*0.8, h*y, "red") && this.Color(mid + width*0.8, h*y, "red")
                    return true
            }
        }
        return false
    }

    StarBonusModal() {
        if this.InBattle() || this.Village() != "battle"
            return false
        h := this.h, x := this.w / 2
        woodPanel := this.Color(x - h*0.35, h*0.17, "wood")
            && this.Color(x + h*0.35, h*0.17, "wood")
            && this.Color(x - h*0.45, h*0.48, "wood")
            && this.Color(x + h*0.45, h*0.48, "wood")
        stars := this.Color(x, h*0.32, "white")
            && this.Color(x - h*0.18, h*0.32, "white")
            && this.Color(x + h*0.18, h*0.32, "white")
        claimGreen := this.Color(x + h*0.04, h*0.76, "green")
            && this.Color(x + h*0.04, h*0.835, "green")
            && this.Color(x + h*0.11, h*0.795, "green")
        return woodPanel && stars && claimGreen
    }

    HasCenteredGreenButton() {
        h := this.h, x := this.w / 2
        return this.Color(x + h*0.04, h*0.76, "green")
            || this.Color(x + h*0.04, h*0.835, "green")
            || this.Color(x, h*0.795, "green")
    }

    _IsTreatWood(x, y) {
        if this.Color(x, y, "wood")
            return true
        c := this.Pixel(x, y)
        r := c >> 16, g := (c >> 8) & 255, b := c & 255
        return r >= 55 && r > g * 1.12 && g >= b && r > b + 24
    }

    TreatOuterRoom() {
        w := this.w, h := this.h
        if (w <= 0 || h <= 0)
            return false
        tl := 0, tr := 0, bl := 0, br := 0
        for yr in [0.08, 0.16, 0.24] {
            y := h * yr
            for xr in [0.06, 0.14, 0.22] {
                c := this.Pixel(w * xr, y)
                if Max(c >> 16, (c >> 8) & 255, c & 255) < 150
                    tl++
            }
            for xr in [0.78, 0.86, 0.94] {
                c := this.Pixel(w * xr, y)
                if Max(c >> 16, (c >> 8) & 255, c & 255) < 150
                    tr++
            }
        }
        if (tl < 5 || tr < 5)
            return false
        for yr in [0.58, 0.66, 0.74, 0.82, 0.90] {
            y := h * yr
            for xr in [0.08, 0.14, 0.20, 0.26] {
                if this._IsTreatWood(w * xr, y)
                    bl++
            }
            for xr in [0.74, 0.80, 0.86, 0.92] {
                if this._IsTreatWood(w * xr, y)
                    br++
            }
        }
        return bl >= 9 && br >= 9
    }

    TreatState() {
        ; Detect the treat/snack room solely from its invariant outer bakery wall
        ; and outer wooden table, ignoring the changing center chest/item/rolling pins.
        if this.InBattle() || this.Village() != "battle"
            return ""
        if this.StarBonusModal()
            return "star_bonus"
        if !this.TreatOuterRoom()
            return ""
        h := this.h, x := this.w / 2
        contBtn := this.Color(x - h*.08, h*.835, "green")
            && this.Color(x + h*.08, h*.835, "green")
            && this.Color(x - h*.08, h*.89, "green")
            && this.Color(x + h*.08, h*.89, "green")
        return contBtn ? "continue" : "treat"
    }
}
