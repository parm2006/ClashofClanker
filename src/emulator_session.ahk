; Only a supervised startup may change the emulator process. Keep manual
; connection tests, calibration and the visualizer's single actions passive.
class EmulatorSession {
    static GoogleRoot := A_ProgramFiles "\Google\Play Games Developer Emulator"
    static BlueRoot := A_ProgramFiles "\BlueStacks_nxt"

    static GooglePids() {
        pids := []
        for pid in HabumiListProcessIdsByName("crosvm.exe") {
            try {
                if this.GooglePath(ProcessGetPath(pid))
                    pids.Push(pid)
            }
        }
        return pids
    }

    static GooglePath(path) {
        return InStr(path, this.GoogleRoot "\") == 1 && RegExMatch(path, "i)\\emulator\\crosvm\.exe$")
    }

    static IsOpen() {
        global ADBProvider, GPGDE_PROVIDER, BLUESTACKS_PROVIDER, HabumiWatchdog
        if ADBProvider == GPGDE_PROVIDER
            return this.GooglePids().Length > 0
        if ADBProvider == BLUESTACKS_PROVIDER
            return !!ProcessExist("HD-Player.exe")
        ; The Habumi monitor handles missing processes and its own boot grace.
        return HabumiWatchdog.enabled || !!ProcessExist("Habumi.exe") || !!ProcessExist("qemu-nostro.exe")
    }

    static BlueInstance(serial, config) {
        port := StrSplit(serial, ":")[-1]
        for line in StrSplit(config, "`n", "`r") {
            if RegExMatch(line, '^bst\.instance\.([\w-]+)\.(?:status\.)?adb_port="(\d+)"$', &setting)
                && setting[2] == port
                return setting[1]
        }
        return ""
    }

    static BlueTarget() {
        config := A_AppDataCommon "\BlueStacks_nxt\bluestacks.conf"
        exe := this.BlueRoot "\HD-Player.exe"
        instance := this.BlueInstance(GetSelectedADBSerial(), FileRead(config))
        if !instance || !FileExist(exe)
            throw Error("Cannot identify the configured BlueStacks instance.")
        pids := []
        ; Multiple BlueStacks players can share the same executable.
        if ProcessExist("HD-Player.exe") {
            for player in ComObjGet("winmgmts:").ExecQuery("SELECT ProcessId,CommandLine FROM Win32_Process WHERE Name='HD-Player.exe'") {
                if RegExMatch(player.CommandLine, 'i)--instance[ =]+"?([\w-]+)', &arg) && arg[1] == instance
                    && ProcessGetPath(player.ProcessId) = exe
                    pids.Push(player.ProcessId)
            }
        }
        return {exe:exe, args:' --instance "' instance '"', pids:pids}
    }

    static CheckActive() {
        BotRunGuard.Check()
        if !InactivityRecovery.SessionActive || IsTimerUp()
            throw Error("Emulator startup cancelled or auto-stop reached.")
    }

    static GoogleTarget() {
        return {exe:this.GoogleRoot "\Bootstrapper.exe", args:"", pids:this.GooglePids()}
    }

    static CloseTarget(target, google) {
        for pid in target.pids {
            this.CheckActive()
            if !ProcessExist(pid)
                continue
            path := ProcessGetPath(pid)
            if (google ? this.GooglePath(path) : path = target.exe)
                ProcessClose(pid)
        }
        for pid in target.pids {
            this.CheckActive()
            if ProcessWaitClose(pid, 5)
                throw Error("Emulator process did not exit.")
        }
    }

    static Launch(target) {
        SplitPath(target.exe,, &dir)
        Run('"' target.exe '"' target.args, dir)
    }

    static Prepare() {
        global ADBProvider, GPGDE_PROVIDER, BLUESTACKS_PROVIDER, HabumiWatchdog
        global ADBConnectionSerial, ADBHelperSerial, ADBDisplaySerial, LastADBFrameTick
        this.CheckActive()
        recycle := InactivityRecovery.RecyclePending
        InactivityRecovery.RecyclePending := false
        ADBConnectionSerial := "", ADBHelperSerial := "", ADBDisplaySerial := "", LastADBFrameTick := 0
        if ADBProvider != GPGDE_PROVIDER && ADBProvider != BLUESTACKS_PROVIDER {
            StartHabumiWatchdog()
            if recycle {
                HabumiWatchdog.forceRestart := true
                TickHabumiWatchdog()
            }
            WaitForHabumiWatchdog(false)
            return
        }
        google := ADBProvider == GPGDE_PROVIDER
        if google {
            target := this.GoogleTarget()
        } else {
            if !recycle && this.IsOpen() && EnsureADBConnection(true).Ok
                return
            target := this.BlueTarget()
        }
        if recycle || !target.pids.Length {
            if !FileExist(target.exe)
                throw Error("Launcher unavailable: " target.exe)
            if recycle {
                LogMessage("Hourly restart: closing the selected " ADBProvider " emulator.")
                this.CloseTarget(target, google)
            }
            this.CheckActive()
            LogMessage("Launching " ADBProvider " and waiting for Android.")
            this.Launch(target)
        }
        deadline := A_TickCount + 240000
        loop {
            this.CheckActive()
            if this.IsOpen() {
                ready := EnsureADBConnection(true)
                if ready.Ok {
                    boot := RunADB('-s ' QuoteADBArgument(ready.Serial) ' shell getprop sys.boot_completed', true)
                    if boot.Ok && Trim(boot.Output) == "1"
                        return
                }
            }
            if A_TickCount >= deadline
                throw Error("Android boot timed out. Retrying startup.")
            Sleep 1500
        }
    }
}
