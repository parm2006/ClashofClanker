#Requires AutoHotkey v2.0

global LootOCRLogicLoaded := true

ParseLootAmount(raw) {
    ; Only repair digit-like glyphs inside a single numeric line. Never
    ; concatenate a heading, event multiplier or a second resource row.
    raw := Trim(raw, " .,_")
    if !RegExMatch(raw, "[0-9]") || RegExMatch(raw, "\R")
        return ""
    digits := RegExReplace(raw, "[\h,.]+", " ")
    digits := RegExReplace(digits, "[iIl|!]", "1")
    digits := RegExReplace(digits, "[oO]", "0")
    digits := RegExReplace(digits, "[sS]", "5")
    digits := StrReplace(digits, "B", "8", true)
    digits := StrReplace(digits, "b", "6", true)
    digits := RegExReplace(digits, "[gq]", "9")
    digits := RegExReplace(digits, "[zZ]", "2")
    if !RegExMatch(digits, "^(?:[0-9]{1,8}|[0-9]{1,3}(?: [0-9]{3}){1,2})$")
        return ""
    digits := StrReplace(digits, " ", "")
    if StrLen(digits) > 8 || (StrLen(digits) > 1 && SubStr(digits, 1, 1) == "0")
        return ""
    return Integer(digits)
}

SelectLootConsensus(readings) {
    votes := Map(), winner := 0, best := 0, tied := false
    for value in readings {
        if !IsInteger(value) || value < 0
            continue
        count := votes.Has(value) ? votes[value] + 1 : 1
        votes[value] := count
        if count > best {
            winner := value, best := count, tied := false
        } else if count == best {
            tied := true
        }
    }
    ; Preserve the exact amount for the threshold comparison.
    valid := best >= 2 && !tied
    return {valid: valid, value: valid ? winner : 0,
        reason: valid ? "agreement" : (best ? "no_consensus" : "no_integer"),
        agreement: best, readingCount: readings.Length}
}

EvaluateLootAttackDecision(goldResult, elixirResult, minGold, minElixir) {
    if (!goldResult.valid && !elixirResult.valid) {
        return {
            attack: true,
            reason: "both_invalid"
        }
    }
    goldMet := goldResult.valid && goldResult.value >= minGold
    elixirMet := elixirResult.valid && elixirResult.value >= minElixir
    if (goldMet || elixirMet) {
        return {
            attack: true,
            reason: "threshold_met"
        }
    }
    return {
        attack: false,
        reason: "below_threshold"
    }
}
