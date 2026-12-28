$ErrorActionPreference = 'Stop'
$main = Get-Content -Raw (Join-Path $PSScriptRoot '..\ADBcoc_bot.ahk')
$visualizer = Get-Content -Raw (Join-Path $PSScriptRoot '..\ADBcoc_bot_click_visualizer.ahk')

function Get-RuntimeBlock([string]$source, [string]$name) {
    $start = [regex]::Match($source, "(?m)^(?:class )?$name(?:\([^\r\n]*\)|[^\r\n]*)\s*\{")
    if (!$start.Success) { throw "Missing runtime function/class: $name" }
    $tail = $source.Substring($start.Index)
    $end = [regex]::Match($tail, '(?m)^\}')
    if (!$end.Success) { throw "Missing closing brace: $name" }
    return (($tail.Substring(0, $end.Index + 1) -split '\r?\n') | ForEach-Object { $_.Trim() }) -join "`n"
}

$sharedBehavior = @(
    'LoadConfig', 'SaveConfig', 'ApplyAndSaveSettings', 'TestADBConnection', 'ResolveADBSerial', 'ValidateBlueStacksSerial',
    'GetSelectedADBSerial', 'EnsureADBConnection', 'GetADBDisplaySize', 'IsClashForeground',
    'GetBuilderCount', 'IsLabBusy', 'GetBuilderCropRegion', 'GetLabCropRegion',
    'ReadBuilderAvailabilityFromADBFrame', 'ReadLabAvailabilityFromADBFrame',
    'FindFlowSuggestedUpgrade', 'ReadResourceThresholdsFromADBFrame', 'IsDarkElixirBarFilled', 'ReadLootValueFromADBFrame', 'ReadLootFromADBFrame',
    'FindTemplateUpgradeButton', 'DeployTroopLine', 'DeploySinglePoint', 'DeployBBTroops', 'ZoomOutBB',
    'ConfiguredTroopCounts', 'RunADBInteractionCommand', 'DeployShiftedSpellLine', 'SelectBattleSlot', 'SendKey', 'CloseDrawer', 'FlowClearTap', 'FlowClearTapFallback', 'ClearLiveTreatBoxIfPresent', 'DetectVillageFromADBFrame',
    'LiveADBFlowPrimitives', 'LiveBuilderBasePrimitives', 'AnalyzeLiveBuilderBaseThreeStars', 'StartBotLoop', 'RunBuilderBaseLoop'
)
foreach ($name in $sharedBehavior) {
    if ((Get-RuntimeBlock $main $name) -cne (Get-RuntimeBlock $visualizer $name)) {
        throw "Bot/visualizer gameplay differs: $name"
    }
}
$clear = Get-RuntimeBlock $main 'FlowClearTap'
if (!$clear.Contains('viewport.height * .65') -or !$clear.Contains('viewport.width - viewport.height * .05') -or !$clear.Contains('IsBuildingDrawerOpen') -or
    $clear.Contains('WarLogo') -or $clear.Contains('viewport.height * .045') -or $clear.Contains('viewport.height * .67') -or
    ([regex]::Matches($clear, 'RunADBTapAt\(')).Count -ne 2) {
    throw 'FlowClearTap must tap under Shop twice, avoid the left-side War icon, and close any open builder drawer.'
}
$clearFallback = Get-RuntimeBlock $main 'FlowClearTapFallback'
if (!$clearFallback.Contains('viewport.height * .65') -or !$clearFallback.Contains('viewport.height * .61') -or
    $clearFallback.Contains('viewport.height * .41') -or $clearFallback.Contains('viewport.height * .045') -or
    $clearFallback.Contains('viewport.height * .67') -or !$clearFallback.Contains('IsBuildingDrawerOpen')) {
    throw 'FlowClearTapFallback must close any open drawer and tap safely under Shop without hitting the left-side War icon.'
}
$livePrimitives = Get-RuntimeBlock $main 'LiveADBFlowPrimitives'
if ($livePrimitives -notmatch '(?s)case "begin_battle":.*?BattleScreen\.Capture\(\).*?village == "main" \|\| village == "builder".*?aborting deployment') {
    throw 'LiveADBFlowPrimitives must abort begin_battle if still on the Main or Builder home village.'
}
$support = Get-Content -Raw (Join-Path $PSScriptRoot '..\src\ADBcocbotrefactor_support.ahk')
$manual = Get-Content -Raw (Join-Path $PSScriptRoot '..\src\visualizer_manual_actions.ahk')
if ($support -notmatch '(?s)RunMainLoop\(operations, state\)\s*\{\s*return this.RunMainCycle\(operations, state, true\)' -or
    $manual -notmatch 'ADBRefactorFlowAPI.RunMainCycle\(' -or
    $visualizer -notmatch 'ADBRefactorFlowAPI.RunHomeStage\(' -or
    $visualizer -notmatch 'ADBRefactorFlowAPI.RunAttackStage\(') {
    throw 'The actual bot and visualizer cycle entry points must delegate to the same shared stages.'
}
foreach ($source in @($main, $visualizer)) {
    if ($source -match 'GetTroopCountsBattle|coc_refactor_troop_counts' -or
        $source -notmatch 'this\.TroopCounts := ConfiguredTroopCounts\(\)' -or
        $source -notmatch 'DeployShiftedSpellLine\(key, 7, Sides\[sideIndex\]' -or
        $source -notmatch '#include "src/loot_reader.ahk"') {
        throw 'Deployment must use configured troop taps, seven spell taps and the shared loot reader.'
    }
    if ($source -notmatch '#include "src/bot_runtime.ahk"' -or
        $source -notmatch 'exitCode := RunADBProcess\(' -or
        $source -notmatch 'state := GetLiveMainCycleState\(\)') {
        throw 'Both frontends must use the same cycle state and bounded ADB execution.'
    }
}
if ($support -match 'operations.Do\("(?:check_pet_house|run_pet_upgrade)"') {
    throw 'Unimplemented pet/workshop placeholders must not run in the automatic farming cycle.'
}
Write-Host "PASS: shared cycle entry points, bounded ADB runtime, and $($sharedBehavior.Count) gameplay/config blocks match."
