; ==============================================================================
; Clash of Clanker — Modular Frameless Village-Themed GUI Library
; 100% original procedural GDI+ assets (zero external DLLs, copyright-safe)
; ==============================================================================

global THEMED_CLR_BG := "F4ECD9"
global THEMED_CLR_CARD := "EAE0CA"
global THEMED_CLR_CARD_BORDER := 0xFFC5B088
global THEMED_CLR_CARD_FILL := 0xFFEAE0CA
global THEMED_CLR_INPUT_BG := "FFFDF7"
global THEMED_CLR_LOG_BG := "211B16"
global THEMED_CLR_LOG_FG := "EFE6D4"
global THEMED_CLR_INK := "2A2018"
global THEMED_CLR_MUTED := "62503D"

global THEMED_FONT_DISPLAY := ""
global THEMED_FONT_BODY := ""
global THEMED_FONT_MONO := ""

global ThemedGuiRef := ""
global ThemedHeaderPic := ""
global ThemedHeaderW := 464
global ThemedHeaderH := 78
global ThemedActiveTab := 1
global ThemedTabPages := Map(1, [], 2, [], 3, [], 4, [], 5, [], 6, [])
global ThemedTabButtons := []
global ThemedCustomButtons := Map() ; hwnd -> control descriptor
global ThemedHoveredHwnd := 0
global ThemedAlwaysOnTop := false
global ThemedPinOrbObj := ""

class ThemedStatusProxy {
    _value := "STATUS: IDLE"

    __New(initialValue := "STATUS: IDLE") {
        this._value := initialValue
    }

    Value {
        get => this._value
        set {
            this._value := String(value)
            ThemedUpdateHeaderStatus(this._value)
        }
    }

    Text {
        get => this._value
        set {
            this._value := String(value)
            ThemedUpdateHeaderStatus(this._value)
        }
    }

    SetFont(*) {
        ; Kept for compatibility with legacy StatusText.SetFont(...) calls.
    }
}

class ThemedActionButton {
    hwnd := 0
    ctrl := ""
    kind := "action"
    label := ""
    sublabel := ""
    styleName := "green"
    w := 0
    h := 0
    _enabled := true
    bgARGB := 0xFFF4ECD9
    onClick := ""

    Enabled {
        get => this._enabled
        set {
            this._enabled := !!value
            ThemedRedrawButton(this, false)
        }
    }

    OnEvent(eventName, callback) {
        if (StrLower(eventName) == "click")
            this.onClick := callback
    }

    SetState(label, sublabel := "", styleName := "") {
        this.label := label
        this.sublabel := sublabel
        if (styleName != "")
            this.styleName := styleName
        ThemedRedrawButton(this, false)
    }
}

ThemedInitResources() {
    global THEMED_FONT_DISPLAY, THEMED_FONT_BODY, THEMED_FONT_MONO
    DllCall("LoadLibrary", "Str", "gdiplus")
    InitGDIPlus()
    THEMED_FONT_DISPLAY := ThemedPickFont(["Fredoka", "Berlin Sans FB Demi", "Arial Rounded MT Bold", "Candara"])
    THEMED_FONT_BODY := ThemedPickFont(["Candara", "Calibri", "Segoe UI Variable Text", "Segoe UI"])
    THEMED_FONT_MONO := ThemedPickFont(["Cascadia Mono", "Consolas"])
}

ThemedPickFont(candidates) {
    for name in candidates {
        local fam := 0
        if DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", name, "Ptr", 0, "Ptr*", &fam) == 0 && fam {
            DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fam)
            return name
        }
    }
    return "Segoe UI"
}

ThemedInitWindow(title, winW := 464, winH := 634, tabNames := "") {
    global ThemedGuiRef, ThemedHeaderPic, ThemedHeaderW, ThemedHeaderH
    global ThemedTabPages, ThemedTabButtons, ThemedCustomButtons, ThemedHoveredHwnd
    global ThemedAlwaysOnTop, ThemedPinOrbObj
    global THEMED_CLR_BG, THEMED_CLR_INK, THEMED_FONT_BODY

    if !IsObject(tabNames)
        tabNames := ["Control", "Calib", "Farming", "Settings", "ADB", "Update"]

    ThemedInitResources()
    ThemedHeaderW := winW
    ThemedHeaderH := 78
    ThemedTabPages := Map()
    Loop tabNames.Length
        ThemedTabPages[A_Index] := []
    ThemedTabButtons := []
    ThemedCustomButtons := Map()
    ThemedHoveredHwnd := 0
    ThemedAlwaysOnTop := false

    local g := Gui("-Caption", title)
    g.BackColor := THEMED_CLR_BG
    g.MarginX := 0
    g.MarginY := 0
    g.SetFont("s9.5 c" THEMED_CLR_INK, THEMED_FONT_BODY)
    ThemedGuiRef := g

    ; Draggable timber header banner (replaces native Windows title bar)
    ThemedHeaderPic := g.Add("Pic", "x0 y0 w" winW " h" ThemedHeaderH " +0xE +0x4000000")
    ThemedSetPicBitmap(ThemedHeaderPic, ThemedRenderFullHeader(winW, ThemedHeaderH, "IDLE", 0xFF6F675E, 0xFF4A443D))
    ThemedHeaderPic.OnEvent("Click", ThemedStartWindowDrag)

    ; Natro-style circular orb window controls (Pin / Minimize / Close)
    ThemedPinOrbObj := ThemedAddOrbButton(g, winW - 88, 10, 22, 22, "pin", ThemedToggleAlwaysOnTop)
    ThemedAddOrbButton(g, winW - 60, 10, 22, 22, "min", (*) => g.Minimize())
    ThemedAddOrbButton(g, winW - 32, 10, 22, 22, "close", (*) => ExitApp())

    ; Seamless timber tab strip sized cleanly across all tabs
    local tabW := (tabNames.Length >= 6) ? 74 : 90
    local sidePad := Max(4, Floor((winW - tabNames.Length * tabW) / 2))
    local leftCap := g.Add("Pic", "x0 y" ThemedHeaderH " w" sidePad " h42 +0xE +0x4000000")
    ThemedSetPicBitmap(leftCap, ThemedRenderTimberCap(sidePad, 42))
    local rightCapX := sidePad + tabNames.Length * tabW
    local rightCapW := Max(1, winW - rightCapX)
    local rightCap := g.Add("Pic", "x" rightCapX " y" ThemedHeaderH " w" rightCapW " h42 +0xE +0x4000000")
    ThemedSetPicBitmap(rightCap, ThemedRenderTimberCap(rightCapW, 42))

    Loop tabNames.Length {
        local idx := A_Index
        local tx := sidePad + (idx - 1) * tabW
        local pic := g.Add("Pic", "x" tx " y" ThemedHeaderH " w" tabW " h42 +0xE +0x4000000")
        local btn := {
            hwnd: pic.Hwnd,
            ctrl: pic,
            kind: "tab",
            tabIndex: idx,
            label: tabNames[idx],
            w: tabW,
            h: 42,
            Enabled: true,
            onClick: ThemedSwitchTab.Bind(idx)
        }
        pic.OnEvent("Click", ThemedHandleButtonClick.Bind(btn))
        ThemedCustomButtons[pic.Hwnd] := btn
        ThemedTabButtons.Push(btn)
    }

    OnMessage(0x0200, ThemedOnMouseMove)
    OnMessage(0x02A3, ThemedOnMouseLeave)
    return g
}

ThemedApplyRoundedChrome(hwnd) {
    local cornerPref := 2 ; DWMWCP_ROUND
    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 33, "Int*", cornerPref, "UInt", 4)
    local borderColor := 0x002A4B6E ; warm timber/gold border (COLORREF BGR)
    try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hwnd, "UInt", 34, "Int*", borderColor, "UInt", 4)
    local margins := Buffer(16, 0)
    NumPut("Int", 1, "Int", 1, "Int", 1, "Int", 1, margins)
    try DllCall("dwmapi\DwmExtendFrameIntoClientArea", "Ptr", hwnd, "Ptr", margins)
}

ThemedStartWindowDrag(*) {
    global ThemedGuiRef
    if ThemedGuiRef
        PostMessage(0x00A1, 2, 0, ThemedGuiRef.Hwnd) ; WM_NCLBUTTONDOWN, HTCAPTION
}

ThemedToggleAlwaysOnTop(*) {
    global ThemedGuiRef, ThemedAlwaysOnTop, ThemedPinOrbObj
    if !ThemedGuiRef
        return
    ThemedAlwaysOnTop := !ThemedAlwaysOnTop
    WinSetAlwaysOnTop(ThemedAlwaysOnTop ? 1 : 0, "ahk_id " ThemedGuiRef.Hwnd)
    ThemedRedrawButton(ThemedPinOrbObj, false)
}

ThemedAddTabCtrl(tabIdx, ctrl) {
    global ThemedTabPages
    ThemedTabPages[tabIdx].Push(ctrl)
    return ctrl
}

ThemedAddTabText(g, tabIdx, x, y, w, h, text, ctrlOpts, fontOpts := "") {
    global THEMED_FONT_BODY
    local ctrl := g.Add("Text", "x" x " y" y " w" w " h" h " " ctrlOpts, text)
    if fontOpts != ""
        ctrl.SetFont(fontOpts, THEMED_FONT_BODY)
    return ThemedAddTabCtrl(tabIdx, ctrl)
}

ThemedAddCard(g, tabIdx, x, y, w, h, title) {
    local pic := g.Add("Pic", "x" x " y" y " w" w " h" h " +0xE +0x4000000")
    ThemedSetPicBitmap(pic, ThemedRenderCardPanel(w, h, title))
    DllCall("user32\SetWindowPos", "Ptr", pic.Hwnd, "Ptr", 1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
    return ThemedAddTabCtrl(tabIdx, pic)
}

ThemedAddBadgeIcon(g, tabIdx, x, y, w, h, iconKind) {
    local pic := g.Add("Pic", "x" x " y" y " w" w " h" h " +0xE +0x4000000")
    ThemedSetPicBitmap(pic, ThemedRenderResourceBadge(w, h, iconKind))
    DllCall("user32\SetWindowPos", "Ptr", pic.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
    return ThemedAddTabCtrl(tabIdx, pic)
}

ThemedAddOrbButton(g, x, y, w, h, orbKind, callback) {
    global ThemedCustomButtons
    local pic := g.Add("Pic", "x" x " y" y " w" w " h" h " +0xE +0x4000000")
    DllCall("user32\SetWindowPos", "Ptr", pic.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
    local btn := {
        hwnd: pic.Hwnd,
        ctrl: pic,
        kind: "orb",
        orbKind: orbKind,
        w: w,
        h: h,
        Enabled: true,
        onClick: callback
    }
    pic.OnEvent("Click", ThemedHandleButtonClick.Bind(btn))
    ThemedCustomButtons[pic.Hwnd] := btn
    ThemedRedrawButton(btn, false)
    return btn
}

ThemedAddActionButton(g, tabIdx, x, y, w, h, label, sublabel, styleName, enabled, callback, bgARGB := 0xFFF4ECD9) {
    global ThemedCustomButtons
    local pic := g.Add("Pic", "x" x " y" y " w" w " h" h " +0xE +0x4000000")
    DllCall("user32\SetWindowPos", "Ptr", pic.Hwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
    local btn := ThemedActionButton()
    btn.hwnd := pic.Hwnd
    btn.ctrl := pic
    btn.label := label
    btn.sublabel := sublabel
    btn.styleName := styleName
    btn.w := w
    btn.h := h
    btn._enabled := !!enabled
    btn.bgARGB := bgARGB
    btn.onClick := callback
    pic.OnEvent("Click", ThemedHandleButtonClick.Bind(btn))
    ThemedCustomButtons[pic.Hwnd] := btn
    ThemedRedrawButton(btn, false)
    ThemedAddTabCtrl(tabIdx, pic)
    return btn
}

ThemedSwitchTab(index) {
    global ThemedActiveTab, ThemedTabPages, ThemedTabButtons
    ThemedActiveTab := index
    for pageIdx, ctrls in ThemedTabPages {
        local vis := (pageIdx == index)
        for ctrl in ctrls
            ctrl.Visible := vis
    }
    for btn in ThemedTabButtons
        ThemedRedrawButton(btn, false)
}

ThemedHandleButtonClick(btnObj, *) {
    if !btnObj.Enabled
        return
    if IsObject(btnObj.onClick)
        btnObj.onClick.Call()
}

ThemedOnMouseMove(wParam, lParam, msg, hwnd) {
    global ThemedCustomButtons, ThemedHoveredHwnd, ThemedGuiRef
    if !ThemedGuiRef
        return
    local target := ThemedCustomButtons.Has(hwnd) ? hwnd : 0
    if (target == ThemedHoveredHwnd)
        return
    local prev := ThemedHoveredHwnd
    ThemedHoveredHwnd := target
    if prev && ThemedCustomButtons.Has(prev)
        ThemedRedrawButton(ThemedCustomButtons[prev], false)
    if target && ThemedCustomButtons.Has(target) {
        ThemedRedrawButton(ThemedCustomButtons[target], true)
        local tme := Buffer(24, 0)
        NumPut("UInt", 24, "UInt", 2, "Ptr", target, "UInt", 0, tme)
        DllCall("user32\TrackMouseEvent", "Ptr", tme)
    }
}

ThemedOnMouseLeave(wParam, lParam, msg, hwnd) {
    global ThemedCustomButtons, ThemedHoveredHwnd
    if (hwnd == ThemedHoveredHwnd) {
        ThemedHoveredHwnd := 0
        if ThemedCustomButtons.Has(hwnd)
            ThemedRedrawButton(ThemedCustomButtons[hwnd], false)
    }
}

ThemedRedrawButton(btnObj, isHover) {
    global ThemedActiveTab, ThemedAlwaysOnTop
    if btnObj.kind == "tab" {
        local isActive := (btnObj.tabIndex == ThemedActiveTab)
        ThemedSetPicBitmap(btnObj.ctrl, ThemedRenderTabButton(btnObj.w, btnObj.h, btnObj.label, isActive, isHover))
        return
    }
    if btnObj.kind == "orb" {
        ThemedSetPicBitmap(btnObj.ctrl, ThemedRenderOrbButton(btnObj.w, btnObj.h, btnObj.orbKind, isHover, ThemedAlwaysOnTop))
        return
    }
    ThemedSetPicBitmap(btnObj.ctrl, ThemedRenderGlossyButton(btnObj.w, btnObj.h, btnObj.label, btnObj.sublabel, btnObj.styleName, btnObj.Enabled, isHover, btnObj.bgARGB))
}

ThemedUpdateHeaderStatus(rawStatus) {
    global ThemedHeaderPic, ThemedHeaderW, ThemedHeaderH
    if !ThemedHeaderPic
        return
    local lower := StrLower(rawStatus)
    local pill := "IDLE", topC := 0xFF6F675E, botC := 0xFF4A443D
    if InStr(lower, "error") || InStr(lower, "fail") {
        pill := "ERROR", topC := 0xFFE55347, botC := 0xFFA6261B
    } else if InStr(lower, "calib") {
        pill := "CALIB", topC := 0xFFB855E8, botC := 0xFF7B24AE
    } else if InStr(lower, "running bb") || InStr(lower, "builder") {
        pill := "BB RUN", topC := 0xFF4C9CE6, botC := 0xFF2766A8
    } else if InStr(lower, "running") {
        pill := "FARMING", topC := 0xFF56B838, botC := 0xFF2D7D1A
    } else if InStr(lower, "start") {
        pill := "STARTING", topC := 0xFFF0B432, botC := 0xFFC27A0E
    } else if InStr(lower, "retry") {
        pill := "RETRYING", topC := 0xFFF0B432, botC := 0xFFC27A0E
    } else if InStr(lower, "pause") {
        pill := "PAUSED", topC := 0xFFF0B432, botC := 0xFFC27A0E
    } else if InStr(lower, "stop") {
        pill := "STOPPED", topC := 0xFF6F675E, botC := 0xFF4A443D
    }
    ThemedSetPicBitmap(ThemedHeaderPic, ThemedRenderFullHeader(ThemedHeaderW, ThemedHeaderH, pill, topC, botC))
}

; ==============================================================================
; GDI+ RENDERING PRIMITIVES
; ==============================================================================
ThemedSetPicBitmap(picCtrl, hBitmap) {
    picCtrl.Value := "HBITMAP:" hBitmap
}

ThemedCreateCanvas(w, h) {
    local scale := A_ScreenDPI / 96.0
    local pw := Max(1, Round(w * scale))
    local ph := Max(1, Round(h * scale))
    local pBitmap := 0
    local pGraphics := 0
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", pw, "Int", ph, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &pBitmap)
    DllCall("gdiplus\GdipBitmapSetResolution", "Ptr", pBitmap, "Float", 96.0, "Float", 96.0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", pBitmap, "Ptr*", &pGraphics)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", pGraphics, "Int", 4)
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", pGraphics, "Int", 5)
    if (scale != 1.0)
        DllCall("gdiplus\GdipScaleWorldTransform", "Ptr", pGraphics, "Float", scale, "Float", scale, "Int", 0)
    return {bmp: pBitmap, g: pGraphics}
}

ThemedFinishCanvas(canvas) {
    local hBitmap := 0
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", canvas.bmp, "Ptr*", &hBitmap, "UInt", 0xFF000000)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", canvas.g)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", canvas.bmp)
    return hBitmap
}

ThemedRoundedPath(x, y, w, h, r) {
    local path := 0
    local d := r * 2
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &path)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y, "Float", d, "Float", d, "Float", 180, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y, "Float", d, "Float", d, "Float", 270, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x + w - d, "Float", y + h - d, "Float", d, "Float", d, "Float", 0, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", path, "Float", x, "Float", y + h - d, "Float", d, "Float", d, "Float", 90, "Float", 90)
    DllCall("gdiplus\GdipClosePathFigure", "Ptr", path)
    return path
}

ThemedFillRoundedGrad(g, x, y, w, h, r, topColor, botColor) {
    local path := ThemedRoundedPath(x, y, w, h, r)
    local rect := Buffer(16, 0)
    NumPut("Float", x, "Float", y, "Float", w, "Float", h, rect)
    local brush := 0
    DllCall("gdiplus\GdipCreateLineBrushFromRect", "Ptr", rect, "UInt", topColor, "UInt", botColor, "Int", 1, "Int", 0, "Ptr*", &brush)
    DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", brush, "Ptr", path)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

ThemedFillRoundedSolid(g, x, y, w, h, r, color) {
    local path := ThemedRoundedPath(x, y, w, h, r)
    local brush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", color, "Ptr*", &brush)
    DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", brush, "Ptr", path)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

ThemedStrokeRounded(g, x, y, w, h, r, color, width := 1.5) {
    local path := ThemedRoundedPath(x, y, w, h, r)
    local pen := 0
    DllCall("gdiplus\GdipCreatePen1", "UInt", color, "Float", width, "Int", 2, "Ptr*", &pen)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", path)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", path)
}

ThemedDrawText(g, text, x, y, w, h, fontName, fontSize, styleFlags, argbColor, align := 1, shadowColor := 0) {
    local fam := 0, font := 0, fmt := 0, brush := 0
    DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", fontName, "Ptr", 0, "Ptr*", &fam)
    DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", fontSize * (96.0 / 72.0), "Int", styleFlags, "Int", 2, "Ptr*", &font)
    DllCall("gdiplus\GdipCreateStringFormat", "Int", 0x1000, "Int", 0, "Ptr*", &fmt)
    DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", fmt, "Int", align)
    DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", fmt, "Int", 1)

    local rect := Buffer(16, 0)
    if shadowColor {
        NumPut("Float", x, "Float", y + 1.6, "Float", w, "Float", h, rect)
        DllCall("gdiplus\GdipCreateSolidFill", "UInt", shadowColor, "Ptr*", &brush)
        DllCall("gdiplus\GdipDrawString", "Ptr", g, "WStr", text, "Int", -1, "Ptr", font, "Ptr", rect, "Ptr", fmt, "Ptr", brush)
        DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
    }

    NumPut("Float", x, "Float", y, "Float", w, "Float", h, rect)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argbColor, "Ptr*", &brush)
    DllCall("gdiplus\GdipDrawString", "Ptr", g, "WStr", text, "Int", -1, "Ptr", font, "Ptr", rect, "Ptr", fmt, "Ptr", brush)

    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)
    DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", fmt)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", font)
    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fam)
}

ThemedRenderFullHeader(w, h, statusLabel, topARGB, botARGB) {
    global THEMED_FONT_DISPLAY, THEMED_FONT_BODY
    local c := ThemedCreateCanvas(w, h)
    local rect := Buffer(16, 0)
    NumPut("Float", 0, "Float", 0, "Float", w, "Float", h, rect)
    local brush := 0
    DllCall("gdiplus\GdipCreateLineBrushFromRect", "Ptr", rect, "UInt", 0xFF423123, "UInt", 0xFF261C14, "Int", 1, "Int", 0, "Ptr*", &brush)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", brush, "Float", 0, "Float", 0, "Float", w, "Float", h)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", brush)

    local sheenBrush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0x16FFF5DC, "Ptr*", &sheenBrush)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", sheenBrush, "Float", 0, "Float", 0, "Float", w, "Float", 2)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", sheenBrush)

    local goldBrush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xFFD9A441, "Ptr*", &goldBrush)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", goldBrush, "Float", 0, "Float", h - 3, "Float", w, "Float", 3)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", goldBrush)

    ; Original geometric fortress crest
    ThemedFillRoundedGrad(c.g, 16, 16, 44, 44, 11, 0xFFF0C65E, 0xFFB07619)
    ThemedStrokeRounded(c.g, 16, 16, 44, 44, 11, 0xFF5A3706, 2)
    ThemedFillRoundedSolid(c.g, 22, 22, 32, 32, 8, 0xFF2B4D38)
    local battBrush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xFFF8E9BE, "Ptr*", &battBrush)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", battBrush, "Float", 27.5, "Float", 28, "Float", 5.2, "Float", 6.5)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", battBrush, "Float", 35.4, "Float", 28, "Float", 5.2, "Float", 6.5)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", battBrush, "Float", 43.3, "Float", 28, "Float", 5.2, "Float", 6.5)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", battBrush, "Float", 27.5, "Float", 33.5, "Float", 21, "Float", 13.5)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", battBrush)
    ThemedFillRoundedSolid(c.g, 34.5, 38.5, 7, 8.5, 3, 0xFF2B4D38)

    ThemedDrawText(c.g, "CLASH OF CLANKER", 70, 14, 265, 28, THEMED_FONT_DISPLAY, 15.5, 0, 0xFFFFF5D8, 0, 0xCC000000)
    ThemedDrawText(c.g, "ADB Village Controller  •  Background Mode", 71, 44, 275, 18, THEMED_FONT_BODY, 9, 0, 0xFFD9C6A0, 0, 0x99000000)

    local pw := 106, ph := 28
    local px := w - pw - 14, py := 40
    ThemedFillRoundedSolid(c.g, px, py + 2, pw, ph, 13, 0x77000000)
    ThemedFillRoundedGrad(c.g, px, py, pw, ph, 13, topARGB, botARGB)
    ThemedFillRoundedSolid(c.g, px + 4, py + 2, pw - 8, (ph - 4) / 2, 9, 0x3CFFFFFF)
    ThemedStrokeRounded(c.g, px, py, pw, ph, 13, 0xAA17100B, 1.4)
    ThemedDrawText(c.g, statusLabel, px, py, pw, ph, THEMED_FONT_DISPLAY, 9, 0, 0xFFFFFFFF, 1, 0xB8000000)

    return ThemedFinishCanvas(c)
}

ThemedRenderOrbButton(w, h, orbKind, isHover, isPinned) {
    global THEMED_FONT_DISPLAY
    local c := ThemedCreateCanvas(w, h)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", c.g, "UInt", 0xFF3E2E21)

    local topC := 0xFF8C775E, botC := 0xFF5A4938, borderC := 0xFF221811, glyph := "–"
    if orbKind == "close" {
        topC := isHover ? 0xFFF26659 : 0xFFD94A3D
        botC := isHover ? 0xFFBD2E22 : 0xFF9E261B
        borderC := 0xFF54110B
        glyph := "×"
    } else if orbKind == "min" {
        topC := isHover ? 0xFFF7C957 : 0xFFE3AC32
        botC := isHover ? 0xFFCA8918 : 0xFFB0720E
        borderC := 0xFF5C3A05
        glyph := "–"
    } else {
        if isPinned {
            topC := isHover ? 0xFF70D450 : 0xFF56B838
            botC := isHover ? 0xFF3B9924 : 0xFF2E7E1B
            borderC := 0xFF17450C
        } else {
            topC := isHover ? 0xFF8F7962 : 0xFF6B5846
            botC := isHover ? 0xFF5E4D3C : 0xFF47392C
            borderC := 0xFF261D15
        }
        glyph := "●"
    }

    ThemedFillRoundedGrad(c.g, 1, 1, w - 2, h - 2, (w - 2) / 2, topC, botC)
    ThemedFillRoundedSolid(c.g, 4, 2.5, w - 8, (h - 5) * 0.45, 6, 0x48FFFFFF)
    ThemedStrokeRounded(c.g, 1, 1, w - 2, h - 2, (w - 2) / 2, borderC, 1.3)

    local gSize := (orbKind == "pin") ? 7.5 : 11
    local gY := (orbKind == "pin") ? 0.8 : (orbKind == "min") ? -1.0 : -0.5
    ThemedDrawText(c.g, glyph, 0, gY, w, h, THEMED_FONT_DISPLAY, gSize, 0, 0xFFFFF8E8, 1, 0x99000000)
    return ThemedFinishCanvas(c)
}

ThemedRenderTimberCap(w, h) {
    local c := ThemedCreateCanvas(w, h)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", c.g, "UInt", 0xFF2B2017)
    local edgeBrush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xFFF4ECD9, "Ptr*", &edgeBrush)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", edgeBrush, "Float", 0, "Float", h - 2, "Float", w, "Float", 2)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", edgeBrush)
    return ThemedFinishCanvas(c)
}

ThemedRenderTabButton(w, h, label, isActive, isHover) {
    global THEMED_FONT_DISPLAY
    local c := ThemedCreateCanvas(w, h)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", c.g, "UInt", 0xFF2B2017)

    local edgeBrush := 0
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", 0xFFF4ECD9, "Ptr*", &edgeBrush)
    DllCall("gdiplus\GdipFillRectangle", "Ptr", c.g, "Ptr", edgeBrush, "Float", 0, "Float", h - 2, "Float", w, "Float", 2)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", edgeBrush)

    local pad := 3
    if isActive {
        ThemedFillRoundedGrad(c.g, pad, 4, w - pad * 2, h + 4, 9, 0xFFFDF8EC, 0xFFF4ECD9)
        ThemedStrokeRounded(c.g, pad, 4, w - pad * 2, h + 4, 9, 0xFFD9A441, 1.8)
        ThemedFillRoundedSolid(c.g, 12, 6, w - 24, 3, 1.5, 0xFFD9A441)
        ThemedDrawText(c.g, label, 0, 7, w, h - 7, THEMED_FONT_DISPLAY, 9.5, 0, 0xFF2A2018, 1, 0)
    } else {
        local topC := isHover ? 0xFF5E4A3A : 0xFF47372A
        local botC := isHover ? 0xFF423327 : 0xFF33261D
        ThemedFillRoundedGrad(c.g, pad, 8, w - pad * 2, h - 6, 8, topC, botC)
        ThemedStrokeRounded(c.g, pad, 8, w - pad * 2, h - 6, 8, 0xFF1D140E, 1.2)
        ThemedDrawText(c.g, label, 0, 8, w, h - 10, THEMED_FONT_DISPLAY, 9.0, 0, 0xFFEDE0C8, 1, 0x99000000)
    }
    return ThemedFinishCanvas(c)
}

ThemedRenderCardPanel(w, h, title) {
    global THEMED_CLR_CARD_FILL, THEMED_CLR_CARD_BORDER, THEMED_FONT_DISPLAY
    local c := ThemedCreateCanvas(w, h)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", c.g, "UInt", 0xFFF4ECD9)

    ThemedFillRoundedSolid(c.g, 2, 3, w - 4, h - 4, 11, 0x22403018)
    ThemedFillRoundedSolid(c.g, 1, 1, w - 3, h - 4, 11, THEMED_CLR_CARD_FILL)
    ThemedStrokeRounded(c.g, 1, 1, w - 3, h - 4, 11, THEMED_CLR_CARD_BORDER, 1.5)

    ThemedFillRoundedSolid(c.g, 10, 8, w - 22, 19, 6, 0x203E2F1C)
    ThemedDrawText(c.g, title, 16, 8, w - 32, 19, THEMED_FONT_DISPLAY, 8.5, 0, 0xFF6B5335, 0, 0)
    return ThemedFinishCanvas(c)
}

ThemedRenderGlossyButton(w, h, label, sublabel, styleName, enabled, isHover, bgARGB := 0xFFF4ECD9) {
    global THEMED_FONT_DISPLAY, THEMED_FONT_BODY
    local c := ThemedCreateCanvas(w, h)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", c.g, "UInt", bgARGB)

    local topC := 0xFF56B838, botC := 0xFF2D7D1A, lipC := 0xFF1A4F0D, borderC := 0xFF163D0B
    if !enabled {
        topC := 0xFFC0B6A4, botC := 0xFF9F9583, lipC := 0xFF7B7263, borderC := 0xFF6A6154
    } else if styleName == "amber" {
        topC := isHover ? 0xFFF9C852 : 0xFFF0B432
        botC := isHover ? 0xFFD68C1C : 0xFFC27A0E
        lipC := 0xFF844F05, borderC := 0xFF5E3703
    } else if styleName == "purple" {
        topC := isHover ? 0xFFC76BF2 : 0xFFB855E8
        botC := isHover ? 0xFF8C31C2 : 0xFF7B24AE
        lipC := 0xFF4F1375, borderC := 0xFF390B57
    } else if styleName == "blue" {
        topC := isHover ? 0xFF5FAEF0 : 0xFF4C9CE6
        botC := isHover ? 0xFF3276BD : 0xFF2766A8
        lipC := 0xFF16406E, borderC := 0xFF0E2C4D
    } else {
        topC := isHover ? 0xFF67C948 : 0xFF56B838
        botC := isHover ? 0xFF399223 : 0xFF2D7D1A
        lipC := 0xFF1A4F0D, borderC := 0xFF163D0B
    }

    ThemedFillRoundedSolid(c.g, 1, 5, w - 2, h - 6, 11, lipC)
    ThemedFillRoundedGrad(c.g, 1, 1, w - 2, h - 7, 11, topC, botC)
    ThemedFillRoundedSolid(c.g, 5, 3, w - 10, (h - 10) * 0.46, 8, enabled ? 0x42FFFFFF : 0x22FFFFFF)
    ThemedStrokeRounded(c.g, 1, 1, w - 2, h - 3, 11, borderC, 1.8)

    local fgMain := enabled ? 0xFFFFFFFF : 0xFFEAE3D5
    local fgSub := enabled ? 0xE6FFF9E6 : 0xCCE2DACB
    local shMain := enabled ? 0xC0000000 : 0x66000000

    if sublabel != "" {
        ThemedDrawText(c.g, label, 0, 5, w, 21, THEMED_FONT_DISPLAY, 11.5, 0, fgMain, 1, shMain)
        ThemedDrawText(c.g, sublabel, 0, 25, w, 15, THEMED_FONT_BODY, 8.2, 0, fgSub, 1, 0x80000000)
    } else {
        ThemedDrawText(c.g, label, 0, 0, w, h - 5, THEMED_FONT_DISPLAY, 11.5, 0, fgMain, 1, shMain)
    }
    return ThemedFinishCanvas(c)
}

ThemedRenderResourceBadge(w, h, iconKind) {
    global THEMED_FONT_DISPLAY, THEMED_CLR_CARD_FILL
    local c := ThemedCreateCanvas(w, h)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", c.g, "UInt", THEMED_CLR_CARD_FILL)
    if iconKind == "gold" {
        ThemedFillRoundedGrad(c.g, 2, 2, w - 4, h - 4, 9, 0xFFFFDF59, 0xFFC98A12)
        ThemedStrokeRounded(c.g, 2, 2, w - 4, h - 4, 9, 0xFF754A04, 1.4)
        ThemedDrawText(c.g, "G", 0, 0, w, h, THEMED_FONT_DISPLAY, 9, 0, 0xFF5A3703, 1, 0)
    } else {
        ThemedFillRoundedGrad(c.g, 2, 2, w - 4, h - 4, 9, 0xFFE07BF7, 0xFF9124B8)
        ThemedStrokeRounded(c.g, 2, 2, w - 4, h - 4, 9, 0xFF4D0D66, 1.4)
        ThemedDrawText(c.g, "E", 0, 0, w, h, THEMED_FONT_DISPLAY, 9, 0, 0xFFFFFFFF, 1, 0x88000000)
    }
    return ThemedFinishCanvas(c)
}
