#Requires AutoHotkey v2.0

NormalizeOCRFromFileWord(word, scale) {
    if !IsObject(word)
        throw TypeError("OCR word must be an object.")
    if (scale <= 0)
        throw ValueError("OCR scale must be positive.")
    return {
        text: word.Text,
        x: word.x / scale,
        y: word.y / scale,
        w: word.w / scale,
        h: word.h / scale
    }
}

IsInactivityAction(word, cropHeight) {
    label := StrLower(RegExReplace(word.text, "[^a-zA-Z]", ""))
    return word.y + word.h/2 > cropHeight*.5
        && RegExMatch(label, "^(reload(game)?|reconnect|retry|tryagain)$") != 0
}

CombineReloadWordPair(firstWord, secondWord) {
    if !IsObject(firstWord) || !IsObject(secondWord)
        return false
    firstCenterY := firstWord.y + firstWord.h / 2
    secondCenterY := secondWord.y + secondWord.h / 2
    lineHeight := Max(firstWord.h, secondWord.h)
    if (lineHeight <= 0 || Abs(firstCenterY - secondCenterY) > lineHeight * 0.6)
        return false
    gap := secondWord.x - (firstWord.x + firstWord.w)
    if (gap < -4 || gap > lineHeight * 2.5)
        return false
    left := Min(firstWord.x, secondWord.x)
    top := Min(firstWord.y, secondWord.y)
    right := Max(firstWord.x + firstWord.w, secondWord.x + secondWord.w)
    bottom := Max(firstWord.y + firstWord.h, secondWord.y + secondWord.h)
    return {
        text: firstWord.text " " secondWord.text,
        x: left,
        y: top,
        w: right - left,
        h: bottom - top
    }
}
