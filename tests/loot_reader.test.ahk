#Requires AutoHotkey v2
#Warn All, StdOut
#Include ../src/OCR.ahk
#Include ../src/loot_reader.ahk

InitGDIPlus() {
    static token := 0
    if !token {
        pi := Buffer(24, 0)
        NumPut("uint", 1, pi)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", pi, "ptr", 0)
    }
}

RunLootTests() {
    for raw in ["093", "067 378", "1 234`n567", "500 000 2x", "53 12", "99999999999", "Gold", ""] {
        if IsInteger(ParseLootAmount(raw))
            throw Error("Accepted malformed loot '" raw "'")
    }
    if ParseLootAmount("545 49B") != 545498 || ParseLootAmount("541 530__") != 541530
        throw Error("OCR cleanup lost digits")
    if SelectLootConsensus([100000,900000]).valid || SelectLootConsensus([500000]).valid
        throw Error("Require agreement between passes")
    low := SelectLootConsensus([499999,499999])
    high := SelectLootConsensus([500000,500000])
    missing := SelectLootConsensus([])
    if !low.valid || low.value != 499999 || EvaluateLootAttackDecision(low, low, 500000, 500000).attack
        throw Error("Never round a value up to the threshold")
    if !EvaluateLootAttackDecision(low, high, 500000, 500000).attack
        || !EvaluateLootAttackDecision(high, low, 500000, 500000).attack
        || !EvaluateLootAttackDecision(missing, missing, 500000, 500000).attack
        || EvaluateLootAttackDecision(missing, low, 500000, 500000).attack
        throw Error("Gold, elixir or unreadable-loot fallback mismatch")

    checks := 0
    ; Image, gold icon x/y, row spacing, expected amounts, optional elixir x.
    for sample in [
        ["resized",36,35,46,574450,541530,38],
        ["small",32,18,32,46386,25584],
        ["bonus",35,30,49,163284,275446],
        ["dim",19,20,32,1067378,841715],
        ["base1",32,30,46,510553,531335],
        ["base2",32,30,46,574450,541530],
        ["base3",32,30,46,790819,781489],
        ["base4",32,30,46,355821,777954],
        ["base5",32,30,46,247051,121253]
    ] {
        frame := LootFrame(A_ScriptDir "\fixtures\loot\" sample[1] ".png")
        for i, expected in [sample[5],sample[6]] {
            x := i == 2 && sample.Length == 7 ? sample[7] : sample[2]
            result := frame.ReadAmount({x:x, y:sample[3]+(i-1)*sample[4]},sample[4])
            if !result.valid || result.value != expected
                throw Error(sample[1] " expected " expected " got " result.value result.detail)
            checks++
        }
    }
    FileAppend("PASS: " checks " loot amounts, fragment rejection, exact thresholds and fallback.`n", "*")
    ExitApp(0)
}
try RunLootTests()
catch as failure {
    FileAppend("FAIL: " failure.Message " " failure.Stack "`n", "*")
    ExitApp(1)
}
