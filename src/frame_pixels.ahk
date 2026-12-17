class FramePixels {
    __New(source, w := 0, h := 0, header := 0) {
        this.bitmap := 0
        if IsObject(source) {
            this.data := source, this.header := header
        } else {
            InitGDIPlus()
            bitmap := 0
            if DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", source, "ptr*", &bitmap)
                throw Error("Could not decode battle frame.")
            this.bitmap := bitmap
            DllCall("gdiplus\GdipGetImageWidth", "ptr", bitmap, "uint*", &w)
            DllCall("gdiplus\GdipGetImageHeight", "ptr", bitmap, "uint*", &h)
        }
        this.w := w, this.h := h
    }

    __Delete() {
        if this.bitmap
            DllCall("gdiplus\GdipDisposeImage", "ptr", this.bitmap)
    }

    Pixel(x, y) {
        x := Round(x), y := Round(y)
        if x < 0 || y < 0 || x >= this.w || y >= this.h
            return 0
        if this.bitmap {
            argb := 0
            DllCall("gdiplus\GdipBitmapGetPixel", "ptr", this.bitmap, "int", x, "int", y, "uint*", &argb)
            return argb & 0xffffff
        }
        rgba := NumGet(this.data, this.header + (y * this.w + x) * 4, "uint")
        return ((rgba & 255) << 16) | (rgba & 0xff00) | ((rgba >> 16) & 255)
    }

    Color(x, y, kind) {
        c := this.Pixel(x, y)
        r := c >> 16, g := (c >> 8) & 255, b := c & 255
        switch kind {
            case "green": return g > 145 && g > r + 12 && g > b + 38
            case "red": return r > 104 && r > g * 1.65 && r > b * 1.4
            case "gold": return r > 175 && g > 125 && r > b + 65 && g > b + 35
            case "silver": return r > 135 && g > 140 && b > 160 && b >= r && b - r < 70
            case "white": return Min(r, g, b) > 185
            case "black": return Max(r, g, b) < 100
            case "pinStrip": return r < 120 && g < 90 && b < 65 && r > g && g > b
            case "wood": return r > 75 && r > g * 1.25 && g > b && r > b + 45
        }
    }

}
