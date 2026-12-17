; build_release.ps1 generates literal FileInstall calls and expected hashes
; after staging dependencies. Source runs continue to use the project tree.
#Include *i %A_ScriptDir%\build\packaging\runtime_files.ahk

BotRuntimeDir() {
    global ClankerBundle
    static root := ""
    if !A_IsCompiled
        return A_ScriptDir
    if root != ""
        return root
    try {
        if !IsSet(ClankerBundle)
            throw Error("Missing embedded runtime. Build with packaging\build_release.ps1.")
        localApp := EnvGet("LOCALAPPDATA")
        if !localApp
            throw Error("Windows Local AppData is unavailable.")
        folder := localApp "\ClashOfClanker\runtime\" ClankerBundle.Id
        ClankerBundle.Install(folder)
        root := folder
        return root
    } catch as err {
        MsgBox("Could not prepare the bundled tools." Chr(10) err.Message, "Clash of Clanker", "Iconx")
        ExitApp 1
    }
}

; Avoid rewriting a running ADB server. Repair missing or damaged files
; using the original bytes in the controller, even when offline.
RuntimeFileMatches(path, expected) {
    if !FileExist(path)
        return false
    data := FileRead(path, "RAW")
    digest := Buffer(32), size := digest.Size
    if !DllCall("Crypt32\CryptHashCertificate2", "wstr", "SHA256", "uint", 0, "ptr", 0,
        "ptr", data.Ptr, "uint", data.Size, "ptr", digest.Ptr, "uint*", &size)
        throw OSError()
    hex := ""
    Loop size
        hex .= Format("{:02X}", NumGet(digest, A_Index-1, "uchar"))
    return hex == expected
}
