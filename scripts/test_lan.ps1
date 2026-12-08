param([string]$Godot = ".tools/Godot_v4.7.2-stable_win64_console.exe", [int]$Port = 42735, [switch]$ExpandedRoute, [switch]$VoyageRoute, [switch]$WideVoyageRoute)
$ErrorActionPreference = "Stop"
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
$enginePath = if ([IO.Path]::IsPathRooted($Godot)) { $Godot } else { Join-Path $project $Godot }
$engine = (Resolve-Path -LiteralPath $enginePath).Path
$logs = Join-Path $project "logs/lan-$Port"
[void][IO.Directory]::CreateDirectory($logs)
$env:APPDATA = Join-Path $project ".tools/lan-saves-$Port"
[void][IO.Directory]::CreateDirectory($env:APPDATA)
$jobs = @{}
$extra = if ($WideVoyageRoute) { ' --voyage-route --wide-route' } elseif ($VoyageRoute) { ' --voyage-route' } elseif ($ExpandedRoute) { ' --expanded-route' } else { '' }
function Start-Peer([string]$role) {
    $params = @{
        FilePath = $engine
        WorkingDirectory = $project
        ArgumentList = "--headless --max-fps 60 --quit-after 1800 --script tests/lan_peer.gd -- $role $Port$extra"
        WindowStyle = "Hidden"
        PassThru = $true
        RedirectStandardOutput = (Join-Path $logs "lan-$role.out")
        RedirectStandardError = (Join-Path $logs "lan-$role.err")
    }
    $process = Start-Process @params
    # Keep a handle so Windows can report ExitCode even for peers that finish early.
    $null = $process.Handle
    $jobs[$role] = $process
}

try {
    Start-Peer "host"
    $waitUntil = [DateTime]::UtcNow.AddSeconds(8)
    while (-not (Select-String -LiteralPath (Join-Path $logs "lan-host.out") -Pattern "HOST READY" -Quiet)) {
        if ($jobs.host.HasExited -or [DateTime]::UtcNow -gt $waitUntil) { break }
        Start-Sleep -Milliseconds 125
    }
    if (-not $jobs.host.HasExited) {
        foreach ($index in 1..7) { Start-Peer "$index" }
    }
    $failure = $false
    foreach ($id in $jobs.Keys | Sort-Object) {
        $process = $jobs[$id]
        if (-not $process.WaitForExit(32000)) { $process.Kill(); $failure = $true }
        if ($process.ExitCode -ne 0) { Write-Output "FAIL peer $id returned $($process.ExitCode)"; $failure = $true }
        Get-Content -LiteralPath (Join-Path $logs "lan-$id.out"), (Join-Path $logs "lan-$id.err") -Encoding UTF8 -Tail 15
        if (Select-String -LiteralPath (Join-Path $logs "lan-$id.err") -Pattern 'SCRIPT ERROR|^ERROR:' -Quiet) { $failure = $true }
    }
    if ($failure -or $jobs.Count -ne 8) { exit 1 }
    Write-Output "PASS all eight LAN processes exited successfully"
}
finally {
    foreach ($process in $jobs.Values) {
        if (-not $process.HasExited) { $process.Kill() }
    }
}

