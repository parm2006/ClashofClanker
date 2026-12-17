#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include "../src/OCR.ahk"
#Include "../src/reload_ocr_logic.ahk"
#Include "../src/star_bonus_claim.ahk"

ExitApp(RunStarBonusClaimTests())

RunStarBonusClaimTests() {
    testPid := DllCall("GetCurrentProcessId", "uint")
    tmpIni := A_Temp "\coc_star_bonus_claim_test_" testPid ".ini"
    tmpPng := A_Temp "\coc_star_bonus_claim_btn_" testPid ".png"
    tmpNegPng := A_Temp "\coc_star_bonus_cancel_btn_" testPid ".png"

    try {
        ; 1. Text token matching
        for good in ["Claim", "ClaiM•", "\ClaiM,", "C1aim"] {
            Assert(IsStarBonusClaimText(good, false) == "claim", "Should recognize Claim variant: " good)
            Assert(IsStarBonusClaimText(good, true) == "claim", "Should prioritize Claim when allowOkay=true: " good)
        }
        Assert(IsStarBonusClaimText("Okay", false) == "", "Okay must be ignored when allowOkay=false")
        Assert(IsStarBonusClaimText("Okay", true) == "okay", "Okay must match when allowOkay=true")
        for bad in ["Cancel", "Attack", "1500", "Return"] {
            Assert(IsStarBonusClaimText(bad, true) == "", "Should reject unrelated token: " bad)
        }

        ; 2. config.ini persistence & resolution guard
        try FileDelete(tmpIni)
        SaveStarBonusClaimPoint(640, 572, 1280, 720, tmpIni)
        same := GetSavedStarBonusClaimPoint(1280, 720, tmpIni)
        Assert(IsObject(same) && same.adbX == 640 && same.adbY == 572 && same.frameW == 1280 && same.frameH == 720,
            "Saved Claim coordinate should load for matching display size")
        resized := GetSavedStarBonusClaimPoint(1920, 1080, tmpIni)
        Assert(!IsObject(resized), "Saved Claim coordinate must invalidate when display size changes")

        ; 3. End-to-end OCR localization inside a synthetic 1280x720 Star Bonus button frame
        RenderSyntheticButtonPNG(tmpPng, 1280, 720, "Claim")
        claimPt := FindStarBonusClaimPointInFrame(tmpPng, false)
        Assert(IsObject(claimPt) && claimPt.kind == "claim", "OCR must locate Claim button inside frame")
        Assert(claimPt.frameW == 1280 && claimPt.frameH == 720, "Returned frame dimensions must match source image")
        Assert(claimPt.adbX >= 530 && claimPt.adbX <= 750 && claimPt.adbY >= 540 && claimPt.adbY <= 610,
            "Detected Claim center (" claimPt.adbX "," claimPt.adbY ") must land inside the Claim button")

        ; 4. Negative synthetic frame rejection
        RenderSyntheticButtonPNG(tmpNegPng, 1280, 720, "Cancel")
        notFound := FindStarBonusClaimPointInFrame(tmpNegPng, true)
        Assert(!IsObject(notFound), "OCR must ignore non-Claim button text like Cancel")

        FileAppend("PASS: Star Bonus Claim text normalization, INI resolution caching, and OCR coordinates verified.`n", "*")
        return 0
    } catch as err {
        FileAppend("FAIL: " err.Message " (line " err.Line ")`n", "*")
        return 1
    } finally {
        try FileDelete(tmpIni)
        try FileDelete(tmpPng)
        try FileDelete(tmpNegPng)
    }
}

RenderSyntheticButtonPNG(outPath, w, h, label) {
    _StarBonusEnsureGDIPlus()
    pBmp := 0, pG := 0, pBg := 0, pBtn := 0, pText := 0, pFont := 0, pFam := 0, pFmt := 0
    if DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", w, "int", h, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &pBmp) != 0
        throw Error("Failed to allocate test bitmap.")
    try {
        DllCall("gdiplus\GdipBitmapSetResolution", "ptr", pBmp, "float", 96.0, "float", 96.0)
        DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", pBmp, "ptr*", &pG)
        DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", pG, "int", 4)
        DllCall("gdiplus\GdipCreateSolidFill", "uint", 0xFF282018, "ptr*", &pBg)
        DllCall("gdiplus\GdipFillRectangle", "ptr", pG, "ptr", pBg, "float", 0.0, "float", 0.0, "float", Float(w), "float", Float(h))
        DllCall("gdiplus\GdipCreateSolidFill", "uint", 0xFF7DD03A, "ptr*", &pBtn)
        DllCall("gdiplus\GdipFillRectangle", "ptr", pG, "ptr", pBtn, "float", 530.0, "float", 540.0, "float", 220.0, "float", 70.0)
        DllCall("gdiplus\GdipCreateFontFamilyFromName", "wstr", "Arial", "ptr", 0, "ptr*", &pFam)
        DllCall("gdiplus\GdipCreateFont", "ptr", pFam, "float", 32.0, "int", 1, "int", 2, "ptr*", &pFont)
        DllCall("gdiplus\GdipCreateStringFormat", "int", 0, "int", 0, "ptr*", &pFmt)
        DllCall("gdiplus\GdipSetStringFormatAlign", "ptr", pFmt, "int", 1)
        DllCall("gdiplus\GdipSetStringFormatLineAlign", "ptr", pFmt, "int", 1)
        DllCall("gdiplus\GdipCreateSolidFill", "uint", 0xFFFFFFFF, "ptr*", &pText)
        rect := Buffer(16, 0)
        NumPut("float", 530.0, "float", 540.0, "float", 220.0, "float", 70.0, rect)
        DllCall("gdiplus\GdipDrawString", "ptr", pG, "wstr", label, "int", -1, "ptr", pFont, "ptr", rect, "ptr", pFmt, "ptr", pText)
        clsid := Buffer(16, 0)
        DllCall("ole32\CLSIDFromString", "wstr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "ptr", clsid)
        if DllCall("gdiplus\GdipSaveImageToFile", "ptr", pBmp, "wstr", outPath, "ptr", clsid, "ptr", 0) != 0
            throw Error("Failed to save test button PNG.")
    } finally {
        for fn, ptr in Map(
            "gdiplus\GdipDeleteBrush", [pBg, pBtn, pText],
            "gdiplus\GdipDeleteStringFormat", [pFmt],
            "gdiplus\GdipDeleteFont", [pFont],
            "gdiplus\GdipDeleteFontFamily", [pFam],
            "gdiplus\GdipDeleteGraphics", [pG],
            "gdiplus\GdipDisposeImage", [pBmp]
        ) {
            for item in ptr {
                if item
                    DllCall(fn, "ptr", item)
            }
        }
    }
}

Assert(cond, msg) {
    if !cond
        throw Error(msg)
}

CaptureADBFrame(*) => ""
RunADBDirectTapAt(*) => false
GetADBDisplaySize(*) => {width: 1280, height: 720}
LogMessage(*) => true
class BattleScreen {
    w := 1280
    h := 720
    __New(*) {
    }
    StarBonusModal() => false
}
