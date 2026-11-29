[CmdletBinding(DefaultParameterSetName='Scheduled')]
param(
    [Parameter(Mandatory,ParameterSetName='Scheduled')][ValidatePattern('^[a-f0-9]{32}$')][string]$JobId,
    [Parameter(Mandatory,ParameterSetName='Preview')][switch]$Preview,
    [Parameter(Mandatory,ParameterSetName='Preview')][string]$Baseline,
    [Parameter(Mandatory,ParameterSetName='Preview')][string[]]$Section
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Functions/Dat-ScheduledCompare.ps1')

if ($Preview) {
    $before = Read-DatSnapshot $Baseline
    Assert-DatCompareBaseline $before $Section $env:COMPUTERNAME
    $current = Invoke-DatCompareCollection $Section
    (Get-DatCompareRunResult -Before $before -Current $current -Section $Section).LastRun
    return
}

$dir = Get-DatCompareJobDirectory $JobId
$statePath = Join-Path $dir 'state.json'
$lock = [IO.File]::Open((Join-Path $dir 'run.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
try {
    $state = $null
    try {
        if (Test-Path -LiteralPath $statePath) { $state = Read-DatCompareJson $statePath }
        $job = Read-DatCompareJson (Join-Path $dir 'job.json')
        $pinned = Join-Path $dir 'baseline.json'
        if ($job.Version -ne 1 -or $job.LocalAlerts -isnot [bool] -or $job.Sections -isnot [array] -or $job.Sections -contains 'ScheduledTasks') {
            throw 'The schedule configuration is invalid.'
        }
        if ((Get-FileHash -LiteralPath $pinned).Hash -cne $job.BaselineHash) {
            throw 'The pinned baseline changed. Re-create the schedule with the intended baseline.'
        }
        $before = Read-DatSnapshot $pinned
        Assert-DatCompareBaseline $before $job.Sections $env:COMPUTERNAME
        $current = Invoke-DatCompareCollection $job.Sections
        $run = Get-DatCompareRunResult -Before $before -Current $current -Section $job.Sections -PreviousFingerprints $state.Fingerprints -LocalAlerts:$job.LocalAlerts
        $alert = if ($run.Alert) { $run.Alert } else { $state.LastAlert }
        Write-DatCompareJson $statePath ([ordered]@{ LastRun=$run.LastRun; Fingerprints=$run.Fingerprints; LastAlert=$alert })
        $run.LastRun
    } catch {
        # Only a generic failure is persisted; similar to normal status, no raw audit data.
        $failed = [ordered]@{
            LastRun=[ordered]@{ Utc=[DateTime]::UtcNow.ToString('o'); Status='Failed'; Reason='Job configuration, pinned baseline, collection or storage could not be read or validated.' }
            Fingerprints=$state.Fingerprints; LastAlert=$state.LastAlert
        }
        try { Write-DatCompareJson $statePath $failed } catch { Write-Warning 'Could not save the failed status.' }
        throw
    }
} finally { $lock.Dispose() }
