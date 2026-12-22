#Requires AutoHotkey v2.0
#Warn All, StdOut
#Include "..\src\reload_ocr_logic.ahk"
#Include "..\src\loot_ocr_logic.ahk"
#Include "..\src\ADBcocbotrefactor_support.ahk"

global BattleLoadDelay := 1500
try {
    for size in [[1920,1080],[1280,720]] {
        ConfigureADBClientMapping(3, 39, 1225, 722, size[1], size[2])
        mappedCenter := TranslateClientPointToADB(614, 380.5)
        Assert(mappedCenter.x == size[1]/2 && mappedCenter.y == size[2]/2, "Offset viewport must scale to the current frame")
    }
    CheckBuilderPriority()
    state := {collectorCount: 3, wallUpgradesEnabled: false, minGold: 500000, minElixir: 500000}
    manual := TraceOperations()
    ADBRefactorFlowAPI.RunMainCycle(manual, state)
    bot := TraceOperations()
    ADBRefactorFlowAPI.RunMainLoop(bot, state)
    Assert(bot.Calls.Pop() == "finish_main_cycle", "Only the bot adds cycle completion")
    Assert(Join(manual.Calls) == Join(bot.Calls), "Manual and automatic gameplay operation order must match exactly")
    expected := ["verify_emulator", "verify_calibration", "verify_main_calibration", "clear_tap",
        "reset_main_viewport", "detect_village", "collect_resources",
        "check_resource_thresholds", "run_builder_upgrade", "check_resource_thresholds", "run_lab_upgrade", "run_wall_upgrades",
        "tap_main_attack", "tap_find_match",
        "tap_attack_start", "find_eligible_base", "attack_main_base", "return_main_home"]
    Assert(Join(manual.Calls) == Join(expected), "Shared cycle must preserve the working visualizer sequence")
    stopped := TraceOperations("tap_find_match")
    threw := false
    try ADBRefactorFlowAPI.RunMainCycle(stopped, state)
    catch
        threw := true
    Assert(threw && !InStr(Join(stopped.Calls), "tap_attack_start"), "A stopped Home stage cannot continue into Attack")
    loading := TraceOperations("wait_for_clash")
    try ADBRefactorFlowAPI.RunStartup(loading, {timerMs: 0})
    Assert(Join(loading.Calls) == "verify_emulator|wait_for_clash|", "Loading must block calibration and taps")
    startup := TraceOperations()
    ADBRefactorFlowAPI.RunStartup(startup, {timerMs: 0})
    Assert(Join(startup.Calls) == "verify_emulator|wait_for_clash|verify_calibration|clear_tap|reset_main_viewport|detect_village|start_main_loop|",
        "Startup must clear menus and reset the viewport before detecting and routing the village")
    retry := TraceOperations()
    retry.Villages := ["battle", "main"]
    ADBRefactorFlowAPI.RunStartup(retry, {timerMs: 0})
    Assert(InStr(Join(retry.Calls), "detect_village|clear_tap_fallback|wait|detect_village|start_main_loop"), "Startup must run fallback clear and retry a transient village mismatch")
    retry := TraceOperations()
    retry.Villages := ["battle", "battle"]
    failed := false
    try ADBRefactorFlowAPI.RunStartup(retry, {timerMs: 0})
    catch
        failed := true
    Assert(failed && retry.Villages.Length == 0, "Startup must stop after two unsuccessful detections")
    FileAppend("PASS: automatic/manual operation traces match; cancellation prevents continuation.`n", "*")
    ExitApp(0)
} catch as testFailure {
    FileAppend("FAIL: " testFailure.Message "`n", "*")
    ExitApp(1)
}

class TraceOperations {
    __New(stopAt := "") {
        this.Calls := [], this.StopAt := stopAt, this.Villages := []
    }
    Do(name, args*) {
        if (name == "log")
            return true
        this.Calls.Push(name)
        if (name == this.StopAt)
            throw Error("Stopped")
        if (name == "detect_village")
            return this.Villages.Length ? this.Villages.RemoveAt(1) : "main"
        if (name == "check_resource_thresholds")
            return {gold: true, elixir: true, darkElixir: true}
        return true
    }
}
Join(items) {
    output := ""
    for item in items
        output .= item "|"
    return output
}
Assert(condition, message) {
    if !condition
        throw Error(message)
}
InitGDIPlus() {
    throw Error("Cycle test must not touch live graphics")
}

class BuilderSequence {
    __New(counts) {
        this.counts := counts
        this.attempts := 0
        this.refreshes := 0
        this.confirmations := 0
    }
    Do(name, args*) {
        switch name {
            case "capture_fresh_frame": return {section:args[1]}
            case "read_builders_from_frame":
                return {valid:true,free:this.counts.RemoveAt(1),total:5,goblin:false}
            case "read_resource_thresholds_from_frame":
                this.refreshes++
                return {gold:true,elixir:true,darkElixir:true}
            case "open_builder_menu": this.attempts++
            case "ocr_builder_suggestion": return {name:"Cannon"}
            case "confirm_building": this.confirmations++
        }
        return true
    }
}

CheckBuilderPriority() {
    fullBars := {gold:true,elixir:true,darkElixir:true}
    for scenario in [{counts:[4,3,2,1],jobs:3},{counts:[2,2,2],jobs:1},{counts:[1],jobs:0},{counts:[0],jobs:0}] {
        sequence := BuilderSequence(scenario.counts)
        ADBMainFlowSections(sequence).RunBuilderUpgrade(fullBars,true)
        Assert(sequence.attempts == scenario.jobs, "Incorrect number of regular upgrades")
        Assert(sequence.refreshes == scenario.jobs, "Recheck resources after every attempt")
    }
    sequence := BuilderSequence([4,3,2,1])
    ADBMainFlowSections(sequence).RunBuilderUpgrade({gold:true,elixir:false,darkElixir:false},true)
    Assert(sequence.attempts == 3 && sequence.confirmations == 3, "Partial bars must not strand available builders")
    sequence := BuilderSequence([3])
    ADBMainFlowSections(sequence).RunBuilderUpgrade(fullBars,false)
    Assert(sequence.attempts == 1 && !sequence.refreshes, "Keep previous behavior when walls are off")
}
