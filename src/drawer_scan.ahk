#Include "text_frame.ahk"

; Work directly on the ADB bitmap. The drawer width follows game height.
; Timer strips and headings are dark. Upgrade cards have a continuous
; light brown background even between the text and the portrait.
class BuildingDrawer extends TextFrame {
    CardBand(y, width) {
        hits := 0
        for f in [.165, .245, .345, .45, .55, .61, .68, .76, .82, .88] {
            c := this.Pixel(f * width, y)
            r := c >> 16, g := (c >> 8) & 255, b := c & 255
            if r >= 127 && r < 210 && r > g + 20 && g > b + 14 && b >= 53
                hits++
        }
        return hits >= 3
    }

    CardTops(width) {
        tops := [], start := -1, last := -1
        Loop this.h {
            y := A_Index - 1
            if this.CardBand(y, width) {
                if start < 0
                    start := y
                last := y
            }
            if start >= 0 && (y - last > width*.014 || y == this.h - 1) {
                if last - start >= width*.105 && last - start < width*.25
                    tops.Push(start)
                start := -1
            }
        }
        return tops
    }

    ReadCard(top, width) {
        ; OCR only the name line. Two passes, one preserving color and
        ; one isolating bright letters. Either reading can veto a hero.
        first := this.ReadText(.147*width, top, .6*width, .073*width, 900/width)
        second := this.ReadText(.138*width, top, .65*width, .076*width, 1400/width, 195)
        return {name: first != "" ? first : second, alternate: second,
            hero: IsUpgradeHero(first) || IsUpgradeHero(second),
            wall: IsUpgradeWall(first) || IsUpgradeWall(second),
            y: top + width*.060, top: top}
    }

    WhitePrice(row, width) {
        ; Red prices are unaffordable. Only use a readable white cost for
        ; ranking. The stack count next to Wall is the number of segments.
        white := 0, red := 0
        Loop 10 {
            y := row.top + width*(.074 + A_Index*.004)
            Loop 56 {
                x := width*(.55 + A_Index*.0065)
                if this.Color(x, y, "red")
                    red++
                if this.Color(x, y, "white")
                    white++
            }
        }
        return white >= 6 && red < white
    }

    WallCost(row, width) {
        if !this.WhitePrice(row, width)
            return 0
        ; A partially scrolled first card can lose the top of its band
        ; below the fixed heading. Retry higher without crossing the next row.
        for offset in [.062, .043] {
            for threshold in [205, 175, 0] {
                price := this.ReadText(width*.49, row.top + width*offset,
                    width*.436, width*.077, 1200/width, threshold)
                digits := RegExReplace(StrReplace(StrLower(price), "o", "0"), "[\s,.'’]", "")
                if RegExMatch(digits, "^[1-9]\d{2,7}$")
                    return Integer(digits)
            }
        }
        return 0
    }

    ; Match the icon on the same card as the white price. A missing or
    ; ambiguous icon is never permission to use a different resource.
    Currency(x, y, radius) {
        gold := 0, elixir := 0, dark := 0
        for dx in [-.65, -.32, 0, .32, .65] {
            for dy in [-.6, -.3, 0, .3, .6] {
                c := this.Pixel(x + radius*dx, y + radius*dy)
                r := c >> 16, g := (c >> 8) & 255, b := c & 255
                if r > 195 && g > 135 && r > b+85 && g > b+65
                    gold++
                else if b > 145 && r > 120 && b > g+60 && r > g+50
                    elixir++
                else if b < 132 && r < 125 && b > g+8 && r > g+4
                    dark++
            }
        }
        return gold >= 8 ? "gold" : elixir >= 8 ? "elixir" : dark >= 8 ? "darkElixir" : ""
    }

    BuildingConfirm(resource) {
        ; Main upgrade dialog (with or without the Hammer option), then
        ; individual Crafting Station rows. Reject gem buttons and disabled rows.
        h := this.h, center := this.w/2
        for layout in [[.355,.874,.28,.13], [.22,.874,.55,.13],
            [.587,.257,.19,.08], [.587,.428,.19,.08], [.587,.6,.19,.08]] {
            x := center + h*layout[1], y := h*layout[2]
            w := h*layout[3], bh := h*layout[4]
            if !this.Color(x-w*.39, y-bh*.12, "green") || !this.Color(x+w*.39, y-bh*.12, "green")
                continue
            if this.Currency(x+w/2-bh*.29, y+bh*.13, bh*.185) != resource
                continue
            label := this.ReadText(x-w*.49, y-bh*.49, w*.98, bh*.94, 180/bh)
            if RegExMatch(label, "i)\bconfirm\b") && !RegExMatch(label, "i)gems?|hammer")
                return {x:x, y:y}
        }
        return false
    }

    ReadPage(width, kind, skipHeroes, thresholds := false) {
        rows := this.CardTops(width)
        best := false, signature := ""
        Loop rows.Length {
            top := rows[kind == "wall" ? rows.Length + 1 - A_Index : A_Index]
            row := this.ReadCard(top, width)
            signature .= Round(top/width*50) "/" UpgradeRowName(row.name) "|"
            if kind != "wall" && row.hero && skipHeroes {
                LogMessage("Builder drawer: skipping hero " row.name ".")
                continue
            }
            if kind == "wall" {
                if !row.wall
                    continue
                row.cost := this.WallCost(row, width)
                if row.cost && (!best || row.cost < best.cost)
                    best := row
            } else if !row.wall && StrLen(UpgradeRowName(row.name)) >= 3 {
                if thresholds {
                    currency := this.Currency(width*.942, row.top + width*.092, width*.021)
                    if !currency || !thresholds.%currency% || !this.WhitePrice(row, width)
                        continue
                    row.currency := currency
                }
                best := row
                break
            }
        }
        return {best: best, signature: signature, count: rows.Length}
    }
}

; The wizard saves a count estimate below the marked builder face. Locate
; the tight band of white digits near it, ignoring the Build button border.
BuilderBadgeCenterY(image, x, estimateY) {
    h := image.h, radius := Round(h*.046), halfWidth := Round(h*.031)
    start := -1, bestHeight := 0, center := estimateY
    Loop 2*radius+1 {
        y := estimateY - radius + A_Index-1
        white := 0, groups := 0, lastWhite := false
        Loop 2*halfWidth+1 {
            bright := image.Color(x-halfWidth+A_Index-1, y, "white")
            if bright {
                white++
                if !lastWhite
                    groups++
            }
            lastWhite := bright
        }
        if groups >= 2 && white >= h*.012 && white <= h*.046 {
            if start < 0
                start := y
        } else if start >= 0 {
            height := y-start
            if height >= h*.012 && height <= h*.026 && height > bestHeight {
                center := Round((start+y-1)/2)
                bestHeight := height
            }
            start := -1
        }
    }
    return center
}

; At small sizes template matching can mistake 0/6 for 6/6. A zero has
; two white sides surrounding a tall dark hole, unlike the crossbar of 6.
BuilderBadgeHasZero(badge) {
    h := badge.h
    Loop Round(badge.w*.45) {
        x := A_Index
        if !badge.Color(x, h*.47, "white")
            continue
        center := x + h*.18
        for dy in [.41, .47, .53] {
            if !badge.Color(center-h*.12, h*dy, "white")
                || !badge.Color(center+h*.12, h*dy, "white")
                || badge.Color(center, h*dy, "white")
                return false
        }
        top := badge.Color(center, h*.32, "white") || badge.Color(center, h*.36, "white")
        bottom := badge.Color(center, h*.62, "white") || badge.Color(center, h*.66, "white")
        return top && bottom
    }
    return false
}

IsBuildingDrawerOpen(frame) {
    ; Red close button with a white X in the top-right corner.
    h := frame.h, w := frame.w
    for inset in [.026, .030, .034] {
        if frame.Color(w-h*inset, h*.031, "white")
            && (frame.Color(w-h*(inset+.014), h*.035, "red")
            || frame.Color(w-h*(inset-.014), h*.035, "red"))
            return true
    }
    return false
}

; The fixed title and the availability tabs are outside the scrollable
; card list. Both its width and the height of the fixed bars scale with
; game height, so a change of aspect ratio only moves the left edge.
BuilderListRect(viewport) {
    width := Round(viewport.height * .478)
    top := Round(viewport.height * .067)
    bottom := Round(viewport.height * .895)
    return {x:viewport.x + viewport.width - width, y:viewport.y + top,
        width:width, height:bottom - top}
}

ScanBuildingDrawer(kind, selectCandidate, allowScroll, skipHeroes, thresholds := false) {
    list := BuilderListRect(GetADBClientViewportRect())
    x := list.x, y := list.y, width := list.width, h := list.height
    path := A_ScriptDir "\scratch\upgrade_" kind "_rows.png"
    scrolling := selectCandidate || allowScroll
    walls := kind == "wall"
    swipeX := x + width*.45
    if walls && scrolling {
        LogMessage("Wall search: scrolling down four times, then reading from the bottom up.")
        Loop 4 {
            ; An upward finger swipe moves the list toward its bottom.
            if !IsBuildingDrawerOpen(FramePixels(CaptureADBFrame(true)))
                throw Error("Builder drawer is not open. Check the builder face in calibration step 7.")
            if !RunADBSwipeAt(swipeX, y+h*.93, swipeX, y+h*.20, 230)
                || !SafeFlowWait(A_Index == 4 ? 700 : 150)
                throw Error("Stopped while scrolling to the bottom of the builder drawer.")
        }
    }
    previous := ""
    Loop 18 {
        frame := CaptureADBFrame(true)
        if scrolling {
            ; Only a confirmed open panel may be scrolled or selected.
            full := FramePixels(frame)
            if !IsBuildingDrawerOpen(full)
                throw Error("Builder drawer is not open. Check the builder face in calibration step 7.")
            full := ""
        }
        crop := SaveADBFrameRegionToPNG(frame, x, y, width, h, path)
        image := BuildingDrawer(path)
        page := image.ReadPage(crop.width, kind, skipHeroes, thresholds)
        image := ""
        row := page.best
        if row {
            point := ADBFramePointToClient(crop, crop.width*.38, row.y)
            LogMessage("Builder drawer: selecting " row.name " at y=" Round(point.y) ".")
            if selectCandidate && !RunADBTapAt(point.x, point.y, 200)
                throw Error("Could not select the upgrade row.")
            return {name: row.name, currency: row.HasOwnProp("currency") ? row.currency : "", x: point.x, y: point.y, tapped: selectCandidate,
                cost: kind == "wall" ? row.cost : 0}
        }
        if !scrolling || A_Index == 18 || (A_Index > 1 && page.signature != "" && previous == page.signature)
            return ""
        previous := page.signature
        from := y + h*.92, to := y + h*.35
        if !RunADBSwipeAt(swipeX, walls ? to : from, swipeX, walls ? from : to, 700)
            || !SafeFlowWait(550)
            throw Error("Stopped during upgrade drawer scroll.")
    }
    return ""
}
