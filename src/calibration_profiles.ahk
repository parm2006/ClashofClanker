; The same Windows user can run the installer, a portable copy or the visualizer.
; Only completed calibration data is shared. Preferences belong to each copy.
class CalibrationProfiles {
    static PathFor(provider, serial) {
        root := EnvGet("LOCALAPPDATA")
        if !root
            throw Error("Windows Local AppData is unavailable.")
        name := RegExReplace(provider "-" serial, "[^a-zA-Z0-9. -]", "_")
        return root "\ClashOfClanker\calibrations\" name ".ini"
    }

    static Complete(file, provider, serial) {
        global ADB_VIEWPORT_VERSION, ADB_COORDINATE_VERSION
        if !FileExist(file)
            return false
        try {
            return IniRead(file, "ADBViewport", "Provider") == provider
                && IniRead(file, "ADBViewport", "Serial") == serial
                && Integer(IniRead(file, "ADBViewport", "Version")) == ADB_VIEWPORT_VERSION
                && Integer(IniRead(file, "ADB", "MainCalibrationVersion")) == ADB_COORDINATE_VERSION
                && IsADBViewportValid(Integer(IniRead(file, "ADBViewport", "Left")),
                    Integer(IniRead(file, "ADBViewport", "Top")), Integer(IniRead(file, "ADBViewport", "Right")),
                    Integer(IniRead(file, "ADBViewport", "Bottom")), Integer(IniRead(file, "ADBViewport", "ClientWidth")),
                    Integer(IniRead(file, "ADBViewport", "ClientHeight")))
                && IniRead(file, "Coordinates", "AttackBtnX") != ""
                && IniRead(file, "Coordinates", "ReturnHomeClickY") != ""
        } catch {
            return false
        }
    }

    static Save(source := "config.ini") {
        global ADBProvider
        serial := GetSelectedADBSerial()
        if !this.Complete(source, ADBProvider, serial)
            return false
        path := this.PathFor(ADBProvider, serial)
        SplitPath(path,, &dir)
        tmp := path "." DllCall("GetCurrentProcessId", "uint") ".tmp"
        try {
            DirCreate(dir)
            if FileExist(tmp)
                FileDelete(tmp)
            for section in ["ADBViewport", "Coordinates"]
                IniWrite(IniRead(source, section), tmp, section)
            for key in ["MainCalibrationVersion", "BBCalibrationVersion"]
                IniWrite(IniRead(source, "ADB", key, 0), tmp, "ADB", key)
            for key in ["LootCropOffsetX", "LootCropOffsetY", "LootCropW", "LootCropH"] {
                value := IniRead(source, "Settings", key, "")
                if value != ""
                    IniWrite(value, tmp, "Settings", key)
            }
            if !this.Complete(tmp, ADBProvider, serial)
                throw Error("Could not verify saved coordinates.")
            FileMove(tmp, path, 1)
            return true
        } catch as err {
            LogMessage("Calibration saved locally. Shared copy failed: " err.Message)
            return false
        } finally {
            try FileDelete(tmp)
        }
    }

    static Activate() {
        global ADBProvider
        serial := GetSelectedADBSerial()
        path := this.PathFor(ADBProvider, serial)
        if this.Complete(path, ADBProvider, serial) {
            InvalidateADBClientMapping()
            LoadConfig(path)
            LogMessage("Using saved calibration for " ADBProvider " (" serial ").")
        } else if this.Save() {
            LogMessage("Saved this installation's calibration for " ADBProvider " (" serial ").")
        }
    }
}
