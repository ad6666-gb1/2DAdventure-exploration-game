param([string]$Godot = ".tools/Godot_v4.7.2-stable_win64_console.exe")
$ErrorActionPreference = "Stop"
$project=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
$enginePath = if ([IO.Path]::IsPathRooted($Godot)) { $Godot } else { Join-Path $project $Godot }
$engine=(Resolve-Path -LiteralPath $enginePath).Path
$env:APPDATA=Join-Path $project ".tools/isolated-tests"
[void][IO.Directory]::CreateDirectory($env:APPDATA)
Push-Location -LiteralPath $project
try {
    $import = & $engine --headless --path . --editor --import --quit 2>&1
    if ($LASTEXITCODE -ne 0 -or $import -match "SCRIPT ERROR|^ERROR:") { $import; exit 1 }

    $suite = "foundation","catalog","survival","home","zones","combat","raid","market","playthrough","multisleep","incremental_save","presentation","art_coverage","avatar_persistence","avatar_locomotion","authored_locomotion","npc_drawn_art","hero_actions","hero_tool_rig","islander_gesture_rig","biological_motion","creature_projection","interface","island_life","building_interactions","field_outcomes"
    $suite += "plant_motion","livestock_authored","drawn_creature_poses","painted_terrain","world_motion","construction_layout","frontier_market","avatar_motion_stability"
    $suite += "creature_ecology","voyage_pricing","voyage_campaign"
    $suite += "expanded_world","held_actions","roaming_gear","territory_settlement"
    $suite += "save_slots","building_interiors","profession_shops"
    foreach ($test in $suite) {
        $results = & $engine --headless --path . --script "tests/$test.gd" 2>&1
        $results
        if ($LASTEXITCODE -ne 0 -or $results -match "SCRIPT ERROR|^ERROR:|^FAIL") { exit 1 }
    }

    $mainProfile = $env:APPDATA
    $env:APPDATA = Join-Path $mainProfile ([IO.Path]::GetRandomFileName())
    [void][IO.Directory]::CreateDirectory($env:APPDATA)
    try {
        $results = & $engine --headless --path . --script tests/save_slots.gd -- --legacy-archive 2>&1
        $results
        if ($LASTEXITCODE -ne 0 -or $results -match "SCRIPT ERROR|^ERROR:|^FAIL") { exit 1 }
    }
    finally {
        $env:APPDATA = $mainProfile
    }

    foreach ($mode in @("", "--smoke-play")) {
        if ($mode) { $results = & $engine --headless --path . --quit-after 70 -- $mode 2>&1 }
        else { $results = & $engine --headless --path . --quit-after 10 2>&1 }
        $results
        if ($LASTEXITCODE -ne 0 -or $results -match "SCRIPT ERROR|^ERROR:|^WARNING:") { exit 1 }
    }
    Write-Output "PASS $($suite.Count) validation scripts, legacy archive fallback, and two startup smoke checks"
}
finally {
    Pop-Location
}

