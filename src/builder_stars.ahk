#Include "frame_pixels.ahk"

; Stage one only. Check the fill around each calibrated point so a single
; highlight, outline pixel or dark gap cannot decide the entire star.
ReadBuilderStar(screen, x, y, radius) {
    if x < 0 || y < 0 || x >= screen.w || y >= screen.h
        return "UNKNOWN"
    bronze := 0, dark := 0
    for dx in [-1, -.5, 0, .5, 1] {
        for dy in [-1, -.5, 0, .5, 1] {
            color := screen.Pixel(x + radius * dx, y + radius * dy)
            r := color >> 16, g := (color >> 8) & 255, b := color & 255
            if r >= 145 && g >= 55 && r > g + 22 && g > b + 28
                bronze++
            else if Max(r, g, b) < 80
                dark++
        }
    }
    if bronze >= 8
        return "BRONZE"
    return dark >= 16 ? "EMPTY" : "UNKNOWN"
}

ReadBuilderStars(screen, points) {
    ; Use star spacing for the sample radius at different resolutions.
    radius := Max(2, Round(Abs(points[3].x - points[1].x) * .08))
    result := {bronze:0, states:[]}
    for point in points {
        state := ReadBuilderStar(screen, point.x, point.y, radius)
        result.states.Push(state)
        if state == "BRONZE"
            result.bronze++
    }
    return result
}
