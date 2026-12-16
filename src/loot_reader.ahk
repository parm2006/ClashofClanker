#Include "text_frame.ahk"
#Include "loot_ocr_logic.ahk"

class LootFrame extends TextFrame {
    ReadAmount(icon, pitch) {
        ; A full-size digit is about 0.4 rows high. Start just beyond
        ; the icon and leave room for the millions group and separators.
        x := Round(icon.x + .415 * pitch)
        ; Try two crop heights, with the same color and bright-text
        ; preprocessing as the builder drawer. Stop on an exact repeat.
        readings := [], detail := ""
        for crop in [
            {top:.47, height:.69, passes:[[64,0], [80,150], [48,185], [100,0], [64,185]]},
            {top:.44, height:.77, passes:[[48,0], [64,0], [48,215], [64,230]]}
        ] {
            y := Round(icon.y - crop.top * pitch)
            h := crop.height * pitch
            for pass in crop.passes {
                targetHeight := pass[1], cutoff := pass[2]
                try {
                    raw := this.ReadText(x, y, 2.8 * pitch, h, targetHeight / h, cutoff)
                } catch as err {
                    detail .= " [error " err.Message "]"
                    continue
                }
                detail .= " [" cutoff ":" RegExReplace(raw, "\s+", " ") "]"
                amount := ParseLootAmount(raw)
                if !IsInteger(amount)
                    continue
                ; A lone three-digit group is often half a six-digit value.
                if amount < 1000 && this.HasTrailingDigits(x, icon.y, pitch)
                    continue
                readings.Push(amount)
                if SelectLootConsensus(readings).valid
                    break 2
            }
        }
        result := SelectLootConsensus(readings)
        result.detail := detail
        return result
    }

    HasTrailingDigits(x, y, pitch) {
        hits := 0
        Loop 24 {
            px := x + pitch * (1.25 + A_Index * .035)
            for dy in [-.24, -.17, -.10, -.03] {
                color := this.Pixel(px, y + pitch * dy)
                if Min(color >> 16, (color >> 8) & 255) >= 175 && ++hits >= 5
                    return true
            }
        }
        return false
    }
}
