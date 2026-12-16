#Requires AutoHotkey v2
#Warn All, StdOut
#Include ../src/builder_stars.ahk
#Include ../src/builder_base_loop_logic.ahk

InitGDIPlus() {
    static token := 0
    if !token {
        pi := Buffer(24, 0)
        NumPut("uint", 1, pi)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &token, "ptr", pi, "ptr", 0)
    }
}

CheckStars(condition, message) {
    if !condition
        throw Error(message)
}

; Replay the first earned star over the third slot, keeping the user's
; calibrated points slightly off center as they are in the recorded battle.
class ThirdStarReplay extends FramePixels {
    Pixel(x, y) {
        return super.Pixel(x >= 115 && x <= 152 ? x - 87 : x, y)
    }
}

class BuilderStarRun {
    __New(points, frames) {
        this.points := points, this.frames := frames
        this.deploys := 0, this.waited := false, this.returned := false
    }
    Do(name, args*) {
        switch name {
            case "random_builder_side": return 2
            case "wait":
                if args[1] == 15000 {
                    CheckStars(this.deploys == 1 && !this.returned, "Unexpected redeployment delay")
                    this.waited := true
                }
            case "deploy_builder_troops":
                CheckStars(args[1] == 2, "Reuse stage-one side")
                this.deploys++
                if this.deploys > 1
                    CheckStars(this.waited && this.deploys == 2, "Wait before exactly one redeployment")
            case "capture_builder_frame": return {section:args[1]}
            case "analyze_builder_three_stars":
                CheckStars(args[1].section == "stage_one_stars" && this.deploys == 1, "No stage-two star checks")
                return ReadBuilderStars(this.frames.RemoveAt(1), this.points).bronze == 3
            case "tap_return_home": this.returned := true
            case "detect_builder_home_from_frame": return this.returned
        }
        return true
    }
}

TestBuilderStars() {
    root := A_ScriptDir "\fixtures\builder\"
    empty := FramePixels(root "empty.png")
    result := ReadBuilderStars(empty, [{x:43,y:66}, {x:84,y:66}, {x:124,y:66}])
    for state in result.states
        CheckStars(state == "EMPTY", "18% screenshot must have three empty stars")
    points := [{x:51,y:90}, {x:99,y:84}, {x:138,y:91}]
    one := FramePixels(root "one.png"), two := FramePixels(root "two.png")
    three := ThirdStarReplay(root "two.png")
    for i, screen in [one, two, three] {
        result := ReadBuilderStars(screen, points)
        CheckStars(result.bronze == i, "Expected " i " bronze, found " result.bronze)
        for slot, state in result.states
            CheckStars(state == (slot <= i ? "BRONZE" : "EMPTY"), "Unexpected state " state " in slot " slot)
    }
    for success in [false, true] {
        scenario := BuilderStarRun(points, success ? [one,two,three] : [one,one,two,two])
        CheckStars(BuilderBaseFlow(scenario).Attack() == "home", "Must verify Builder Base home")
        CheckStars(scenario.frames.Length == 0 && scenario.returned, "Incorrect monitor progression")
        CheckStars(scenario.waited == success && scenario.deploys == (success ? 2 : 1), "Only 3 bronze may trigger redeployment")
    }
}

try {
    TestBuilderStars()
    FileAppend("PASS: 0/1/2 bronze captures, three-star replay, one delayed redeployment, no stage-two star checks.`n", "*")
    ExitApp 0
} catch as failure {
    FileAppend("FAIL: " failure.Message " " failure.Stack "`n", "*")
    ExitApp 1
}
