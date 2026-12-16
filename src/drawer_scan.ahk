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
        second := this.ReadText(.147*width, top, .6*width, .073*width, 1400/width, 195)
        return {name: first != "" ? first : second, alternate: second,
            hero: IsUpgradeHero(first) || IsUpgradeHero(second),
            wall: IsUpgradeWall(first) || IsUpgradeWall(second),
            y: top + width*.055, top: top}
    }

    WallCost(row, width) {
        ; Red prices are unaffordable. Only use a readable white cost for
        ; ranking. The stack count next to Wall is the number of segments.
        white := 0, red := 0
        Loop 10 {
            y := row.top + width*(.078 + A_Index*.003)
            Loop 56 {
                x := width*(.56 + A_Index*.006)
                if this.Color(x, y, "red")
                    red++
                if this.Color(x, y, "white")
                    white++
            }
        }
        if white < 6 || red > white
            return 0
        for threshold in [205, 175, 0] {
            price := this.ReadText(width*.525, row.top + width*.065, width*.41, width*.07, 1200/width, threshold)
            digits := RegExReplace(StrReplace(StrLower(price), "o", "0"), "[\s,.'’]", "")
            if RegExMatch(digits, "^[1-9]\d{2,7}$")
                return Integer(digits)
        }
        return 0
    }

    ReadPage(width, kind, skipHeroes) {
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

ScanBuildingDrawer(kind, selectCandidate, allowScroll, skipHeroes) {
    viewport := GetADBClientViewportRect()
    width := viewport.height * .478
    x := viewport.x + viewport.width - width
    y := viewport.y + viewport.height * .07
    h := viewport.height * .82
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
        drawerWidth := crop.width
        page := image.ReadPage(drawerWidth, kind, skipHeroes)
        image := ""
        row := page.best
        if row {
            point := ADBFramePointToClient(crop, drawerWidth*.38, row.y)
            LogMessage("Builder drawer: selecting " row.name " at y=" Round(point.y) ".")
            if selectCandidate && !RunADBTapAt(point.x, point.y, 200)
                throw Error("Could not select the upgrade row.")
            return {name: row.name, x: point.x, y: point.y, tapped: selectCandidate,
                cost: kind == "wall" ? row.cost : 0}
        }
        if !scrolling || A_Index == 18 || (A_Index > 1 && previous == page.signature)
            return ""
        previous := page.signature
        from := y + h*.93, to := y + h*.62
        if !RunADBSwipeAt(swipeX, walls ? to : from, swipeX, walls ? from : to, 500)
            || !SafeFlowWait(550)
            throw Error("Stopped during upgrade drawer scroll.")
    }
    return ""
}
