#Requires AutoHotkey v2.0

global StarBonusClaimX := 0
global StarBonusClaimY := 0
global StarBonusClaimDisplayW := 0
global StarBonusClaimDisplayH := 0

_StarBonusEnsureGDIPlus() {
    static token := 0
    if (token == 0) {
        if !DllCall("GetModuleHandle", "str", "gdiplus", "ptr")
            DllCall("LoadLibrary", "str", "gdiplus", "ptr")
        pi := Buffer(24, 0)
        NumPut("uint", 1, pi, 0)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", pi, "ptr", 0)
    }
    return token
}

_StarBonusParseInt(value, fallback := 0) {
    clean := Trim(value, " `t`r`n")
    if (clean == "")
        return fallback
    try return Integer(clean)
    catch
        return fallback
}

IsStarBonusClaimText(text, allowOkay := false) {
    clean := StrLower(RegExReplace(text, "[^a-zA-Z1]", ""))
    if (RegExMatch(clean, "^c[il1]a[il1]m$") != 0)
        return "claim"
    if (allowOkay && RegExMatch(StrLower(RegExReplace(text, "[^a-zA-Z]", "")), "^okay$") != 0)
        return "okay"
    return ""
}

CropImageFractionToPNG(framePath, xRatio, yRatio, wRatio, hRatio, outPath) {
    if (framePath == "" || !FileExist(framePath))
        throw Error("ADB frame is unavailable.")
    _StarBonusEnsureGDIPlus()
    pSrc := 0
    if DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", framePath, "ptr*", &pSrc) != 0
        throw Error("ADB frame could not be opened.")
    pCrop := 0
    try {
        frameW := 0, frameH := 0
        DllCall("gdiplus\GdipGetImageWidth", "ptr", pSrc, "uint*", &frameW)
        DllCall("gdiplus\GdipGetImageHeight", "ptr", pSrc, "uint*", &frameH)
        if (frameW <= 0 || frameH <= 0)
            throw Error("Invalid frame dimensions.")
        x := Max(0, Min(frameW - 1, Round(frameW * xRatio)))
        y := Max(0, Min(frameH - 1, Round(frameH * yRatio)))
        w := Max(1, Min(frameW - x, Round(frameW * wRatio)))
        h := Max(1, Min(frameH - y, Round(frameH * hRatio)))
        status := DllCall(
            "gdiplus\GdipCloneBitmapArea",
            "float", Float(x),
            "float", Float(y),
            "float", Float(w),
            "float", Float(h),
            "int", 0x26200A,
            "ptr", pSrc,
            "ptr*", &pCrop
        )
        if (status != 0)
            throw Error("Star Bonus crop failed with GDI+ status " status ".")
        SplitPath(outPath, , &outDir)
        if (outDir != "" && !DirExist(outDir))
            DirCreate(outDir)
        clsid := Buffer(16, 0)
        DllCall("ole32\CLSIDFromString", "wstr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "ptr", clsid)
        saveStatus := DllCall("gdiplus\GdipSaveImageToFile", "ptr", pCrop, "wstr", outPath, "ptr", clsid, "ptr", 0)
        if (saveStatus != 0)
            throw Error("Star Bonus crop could not be saved; GDI+ status " saveStatus ".")
        return {x: x, y: y, w: w, h: h, frameW: frameW, frameH: frameH}
    } finally {
        if (pCrop != 0)
            DllCall("gdiplus\GdipDisposeImage", "ptr", pCrop)
        DllCall("gdiplus\GdipDisposeImage", "ptr", pSrc)
    }
}

FindStarBonusClaimWordInImage(imagePath, allowOkay := false) {
    passes := [
        {scale: 2.0, monochrome: 210},
        {scale: 2.0, monochrome: 180},
        {scale: 1.5, monochrome: 0}
    ]
    okayCandidate := false
    for pass in passes {
        opts := pass.monochrome > 0 ? {scale: pass.scale, monochrome: pass.monochrome} : {scale: pass.scale}
        result := OCR.FromFile(imagePath, opts)
        for word in result.Words {
            norm := NormalizeOCRFromFileWord(word, pass.scale)
            kind := IsStarBonusClaimText(norm.text, allowOkay)
            if (kind == "claim")
                return {text: norm.text, kind: "claim", x: norm.x, y: norm.y, w: norm.w, h: norm.h}
            if (kind == "okay" && !IsObject(okayCandidate))
                okayCandidate := {text: norm.text, kind: "okay", x: norm.x, y: norm.y, w: norm.w, h: norm.h}
        }
    }
    return okayCandidate
}

FindStarBonusClaimPointInFrame(framePath, allowOkay := false) {
    pid := DllCall("GetCurrentProcessId", "uint")
    tmpPath := A_Temp "\coc_star_bonus_claim_" pid "_" A_TickCount ".png"
    try {
        crop := CropImageFractionToPNG(framePath, 0.28, 0.65, 0.44, 0.27, tmpPath)
        word := FindStarBonusClaimWordInImage(tmpPath, allowOkay)
        if !IsObject(word)
            return false
        return {
            text: word.text,
            kind: word.kind,
            adbX: Round(crop.x + word.x + word.w / 2),
            adbY: Round(crop.y + word.y + word.h / 2),
            frameW: crop.frameW,
            frameH: crop.frameH
        }
    } finally {
        try FileDelete(tmpPath)
    }
}

GetSavedStarBonusClaimPoint(frameW, frameH, iniPath := "config.ini") {
    global StarBonusClaimX, StarBonusClaimY, StarBonusClaimDisplayW, StarBonusClaimDisplayH
    if (frameW <= 0 || frameH <= 0)
        return false
    x := 0, y := 0, w := 0, h := 0
    if (iniPath == "config.ini" && StarBonusClaimX > 0 && StarBonusClaimY > 0 && StarBonusClaimDisplayW > 0 && StarBonusClaimDisplayH > 0) {
        x := StarBonusClaimX
        y := StarBonusClaimY
        w := StarBonusClaimDisplayW
        h := StarBonusClaimDisplayH
    } else if FileExist(iniPath) {
        x := _StarBonusParseInt(IniRead(iniPath, "Coordinates", "StarBonusClaimX", ""), 0)
        y := _StarBonusParseInt(IniRead(iniPath, "Coordinates", "StarBonusClaimY", ""), 0)
        w := _StarBonusParseInt(IniRead(iniPath, "Coordinates", "StarBonusClaimDisplayW", ""), 0)
        h := _StarBonusParseInt(IniRead(iniPath, "Coordinates", "StarBonusClaimDisplayH", ""), 0)
    }
    if (x > 0 && y > 0 && x < frameW && y < frameH && w == frameW && h == frameH)
        return {adbX: x, adbY: y, frameW: w, frameH: h}
    return false
}

SaveStarBonusClaimPoint(adbX, adbY, frameW, frameH, iniPath := "config.ini") {
    global StarBonusClaimX, StarBonusClaimY, StarBonusClaimDisplayW, StarBonusClaimDisplayH
    x := Round(adbX), y := Round(adbY), w := Round(frameW), h := Round(frameH)
    if (iniPath == "config.ini") {
        StarBonusClaimX := x
        StarBonusClaimY := y
        StarBonusClaimDisplayW := w
        StarBonusClaimDisplayH := h
    }
    IniWrite(x, iniPath, "Coordinates", "StarBonusClaimX")
    IniWrite(y, iniPath, "Coordinates", "StarBonusClaimY")
    IniWrite(w, iniPath, "Coordinates", "StarBonusClaimDisplayW")
    IniWrite(h, iniPath, "Coordinates", "StarBonusClaimDisplayH")
    return {adbX: x, adbY: y, frameW: w, frameH: h}
}

ResolveAndTapStarBonusClaim(screen := "", forceOCR := false, prefound := false) {
    if IsObject(prefound) {
        tapped := RunADBDirectTapAt(prefound.adbX, prefound.adbY, 200)
        if IsObject(tapped) {
            SaveStarBonusClaimPoint(prefound.adbX, prefound.adbY, prefound.frameW, prefound.frameH)
            LogMessage("Star Bonus Claim: OCR matched '" prefound.text "' -> saved & tapped ADB (" prefound.adbX ", " prefound.adbY ").")
            return true
        }
        return false
    }
    frameW := 0, frameH := 0
    if IsObject(screen) && screen.HasOwnProp("w") && screen.HasOwnProp("h") && screen.w > 0 && screen.h > 0 {
        frameW := screen.w
        frameH := screen.h
    } else {
        disp := GetADBDisplaySize()
        frameW := disp.width
        frameH := disp.height
    }
    if (!forceOCR) {
        saved := GetSavedStarBonusClaimPoint(frameW, frameH)
        if IsObject(saved) {
            tapped := RunADBDirectTapAt(saved.adbX, saved.adbY, 200)
            if IsObject(tapped) {
                LogMessage("Star Bonus Claim: tapping saved ADB (" saved.adbX ", " saved.adbY ").")
                return true
            }
            return false
        }
    }
    framePath := CaptureADBFrame(true)
    isStarBonus := IsObject(screen) ? screen.StarBonusModal() : BattleScreen(framePath).StarBonusModal()
    if (frameW <= 0 || frameH <= 0) {
        tempScreen := IsObject(screen) ? screen : BattleScreen(framePath)
        frameW := tempScreen.w
        frameH := tempScreen.h
    }
    found := FindStarBonusClaimPointInFrame(framePath, isStarBonus)
    if IsObject(found) {
        tapped := RunADBDirectTapAt(found.adbX, found.adbY, 200)
        if IsObject(tapped) {
            SaveStarBonusClaimPoint(found.adbX, found.adbY, found.frameW, found.frameH)
            LogMessage("Star Bonus Claim: OCR found '" found.text "' -> saved & tapped ADB (" found.adbX ", " found.adbY ").")
            return true
        }
        return false
    }
    if isStarBonus && frameW > 0 && frameH > 0 {
        fallbackX := Round(frameW * 0.50)
        fallbackY := Round(frameH * 0.795)
        tapped := RunADBDirectTapAt(fallbackX, fallbackY, 200)
        if IsObject(tapped) {
            LogMessage("Star Bonus Claim: OCR missed button; fallback tap at ADB (" fallbackX ", " fallbackY ").")
            return true
        }
    }
    return false
}
