#Include "frame_pixels.ahk"

class TextFrame extends FramePixels {
    ReadText(x, y, w, h, scale, threshold := 0) {
        crop := 0
        x := Max(0, Round(x)), y := Max(0, Round(y))
        w := Min(Round(w), this.w - x), h := Min(Round(h), this.h - y)
        if w <= 0 || h <= 0 || DllCall("gdiplus\GdipCloneBitmapAreaI",
            "int", x, "int", y, "int", w, "int", h, "int", 0x26200A, "ptr", this.bitmap, "ptr*", &crop)
            return ""
        try {
            return OCR.FromBitmap(crop, {lang: "en-US", scale: scale, monochrome: threshold}).Text
        } finally {
            DllCall("gdiplus\GdipDisposeImage", "ptr", crop)
        }
    }
}
