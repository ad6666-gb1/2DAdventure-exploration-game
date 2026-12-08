param(
    [string]$Godot = ".tools/Godot_v4.7.2-stable_win64_console.exe",
    [string]$Shots = "logs/art-1.15-release",
    [switch]$Small,
    [switch]$Motion
)
$ErrorActionPreference = "Stop"
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
$enginePath = if ([IO.Path]::IsPathRooted($Godot)) { $Godot } else { Join-Path $project $Godot }
$engine = (Resolve-Path -LiteralPath $enginePath).Path
$destination = if ([IO.Path]::IsPathRooted($Shots)) { $Shots } else { Join-Path $project $Shots }
$env:APPDATA = Join-Path $project (".tools/render-tour/" + (Split-Path -Path $destination -Leaf))
[void][IO.Directory]::CreateDirectory($env:APPDATA)
[void][IO.Directory]::CreateDirectory($destination)
$extras = @()
if ($Small) { $extras += "--small" }
Push-Location -LiteralPath $project
try {
    $messages = & $engine --path . --quit-after 5400 --script tests/render_tour.gd -- $destination @extras 2>&1
    $messages
    if ($LASTEXITCODE -ne 0 -or $messages -match "SCRIPT ERROR|^ERROR:|^WARNING:|^FAIL") { exit 1 }
    $shotsCount = @(Get-ChildItem -LiteralPath $destination -File -Filter "*.png").Count
    if ($shotsCount -ne 34 -or -not ($messages -match "PASS rendered title")) { Write-Error "The render tour did not capture all 34 screens." }
    if ($Motion) {
        $motionResult = & $engine --path . --quit-after 1800 --script tests/render_tour.gd -- $destination --motion-only --small 2>&1
        $motionResult
        if ($LASTEXITCODE -ne 0 -or $motionResult -match "SCRIPT ERROR|^ERROR:|^WARNING:|^FAIL" -or -not ($motionResult -match "PASS 126 captured")) { exit 1 }
        $frames = @(Get-ChildItem -LiteralPath (Join-Path $destination "motion") -File -Filter "*.png").Count
        if ($frames -ne 126) { Write-Error "The locomotion recording must contain 126 frames." }
        $lifeResult = & $engine --path . --quit-after 1800 --script tests/render_tour.gd -- $destination --life-only --small 2>&1
        $lifeResult
        if ($LASTEXITCODE -ne 0 -or $lifeResult -match "SCRIPT ERROR|^ERROR:|^WARNING:|^FAIL" -or -not ($lifeResult -match "PASS captured 56")) { exit 1 }
        $lifeFrames = @(Get-ChildItem -LiteralPath (Join-Path $destination "life-motion") -File -Filter "*.png").Count
        if ($lifeFrames -ne 56) { Write-Error "The island life recording must contain 56 frames." }
    }
    Write-Output "PASS $shotsCount real window captures"
}
finally {
    Pop-Location
}

