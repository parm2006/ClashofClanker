#Requires AutoHotkey v2
#Warn All, StdOut
#Include ../src/emulator_session.ahk

global GPGDE_PROVIDER := "Google", BLUESTACKS_PROVIDER := "BlueStacks", ADBProvider := "Google"
global HabumiWatchdog := {forceRestart:false}
global ADBConnectionSerial := "cached", ADBHelperSerial := "cached", ADBDisplaySerial := "cached", LastADBFrameTick := 55
class BotRunGuard {
    static Check() => true
}
class InactivityRecovery {
    static SessionActive := true
    static RecyclePending := false
}
class TestSession extends EmulatorSession {
    static opens := 0
    static closes := 0
    static running := true
    static IsOpen() => this.running
    static GoogleTarget() => {exe:A_ScriptFullPath, pids:this.running ? [1] : []}
    static Launch(target) {
        this.opens++
        this.running := true
    }
    static CloseTarget(target, google) {
        this.closes++
        this.running := false
    }
}
LogMessage(*) => true
IsTimerUp() => false
GetSelectedADBSerial() => "127.0.0.1:5555"
StartHabumiWatchdog() => true
TickHabumiWatchdog() => true
WaitForHabumiWatchdog(*) => true
EnsureADBConnection(*) => {Ok:true,Serial:"localhost:6520"}
RunADB(*) => {Ok:true,Output:"1"}
QuoteADBArgument(value) => value
HabumiListProcessIdsByName(*) => []
try {
    TestSession.Prepare()
    if TestSession.opens || TestSession.closes
        throw Error("Normal startup must reuse the running emulator")
    TestSession.running := false
    TestSession.Prepare()
    if TestSession.opens != 1 || TestSession.closes
        throw Error("Missing emulator must launch")
    InactivityRecovery.RecyclePending := true
    TestSession.Prepare()
    TestSession.Prepare()
    if TestSession.opens != 2 || TestSession.closes != 1 || LastADBFrameTick || ADBHelperSerial
        throw Error("One hourly cycle must reboot once and clear stale state")
    if TestSession.GooglePath("C:\unrelated\emulator\crosvm.exe")
        throw Error("Unrelated virtual machine matched")
    if TestSession.BlueInstance("127.0.0.1:5555", 'bst.instance.Pie64.status.adb_port="5555"') != "Pie64"
        throw Error("Incorrect BlueStacks instance")
    ADBProvider := "Habumi"
    InactivityRecovery.RecyclePending := true
    TestSession.Prepare()
    if !HabumiWatchdog.forceRestart
        throw Error("Habumi should use its installation-specific watchdog")
    FileAppend("PASS: emulator startup, hourly restart, target selection and cache invalidation.", "*")
} catch as e {
    FileAppend(e.Message " at " e.Line, "*")
    ExitApp 1
}
