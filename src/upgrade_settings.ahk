global NoUpgrades := IniRead(A_ScriptDir "\config.ini", "Farming", "NoUpgrades", "0") == "1"
global AllowHeroUpgrades := IniRead(A_ScriptDir "\config.ini", "Farming", "AllowHeroUpgrades", "0") == "1"

AddNoUpgradesToggle(window, options, label := "No upgrades") {
    global NoUpgrades
    control := window.Add("Checkbox", options, label)
    control.Value := NoUpgrades
    control.OnEvent("Click", SaveNoUpgradesToggle)
    return control
}

SaveNoUpgradesToggle(control, *) {
    global NoUpgrades
    NoUpgrades := !!control.Value
    IniWrite(NoUpgrades ? "1" : "0", A_ScriptDir "\config.ini", "Farming", "NoUpgrades")
}

AddAllowHeroUpgradesToggle(window, options, label := "Allow Hero Upgrades (disable hero skip filter)") {
    global AllowHeroUpgrades
    control := window.Add("Checkbox", options, label)
    control.Value := AllowHeroUpgrades
    control.OnEvent("Click", SaveAllowHeroUpgradesToggle)
    return control
}

SaveAllowHeroUpgradesToggle(control, *) {
    global AllowHeroUpgrades
    AllowHeroUpgrades := !!control.Value
    IniWrite(AllowHeroUpgrades ? "1" : "0", A_ScriptDir "\config.ini", "Farming", "AllowHeroUpgrades")
}
