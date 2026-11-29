[CmdletBinding(DefaultParameterSetName='Menu')]
param(
    [Parameter(Mandatory,ParameterSetName='Audit')][switch]$Audit,
    [Parameter(ParameterSetName='Audit')][string[]]$Section,
    [Parameter(ParameterSetName='Audit')][string]$SnapshotPath,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Baseline,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Current,
    [Parameter(ParameterSetName='Audit')][Parameter(ParameterSetName='Compare')][string]$HtmlPath,
    [Parameter(ParameterSetName='Audit')][Parameter(ParameterSetName='Compare')][switch]$Redacted
)

$ErrorActionPreference = 'Stop'
$functions = @(
    'Get-SystemInformation','Get-PerformanceMetrics','Get-SystemUptime','Get-RunningProcesses',
    'Get-WindowsUpdateHistory','Get-DriversInformation','Get-HardwareInventory','Get-SoftwareLicensing',
    'Get-SecurityUpdateStatus','Get-EventLogSummary','Get-BackupStatus','Get-OpenPorts',
    'Get-UserGroups','Get-StartupInventory','Get-DiskHealth','Dat-Audit'
)
# Keep snapshot providers separate from Mayhem's GUI/CSV providers.
$functionRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'Functions/SelectiveAudit'
foreach ($name in $functions) { . (Join-Path $functionRoot "$name.ps1") }

if ($Redacted -and -not $HtmlPath) { throw '-Redacted requires -HtmlPath; it does not redact JSON snapshots.' }

if ($PSCmdlet.ParameterSetName -eq 'Compare') {
    $before = Read-DatSnapshot $Baseline
    $after = Read-DatSnapshot $Current
    $changes = @(Compare-DatSnapshots $before $after)
    if ($HtmlPath) { Write-DatReport $after $changes $HtmlPath -Redacted:$Redacted -Comparison }
    if ($Redacted) { $changes | Group-Object Check,Change | Select-Object Name,Count }
    else { $changes }
    return
}

if ($env:OS -ne 'Windows_NT') { throw 'Live collection requires Windows. Saved snapshots can be compared on any platform.' }

if ($PSCmdlet.ParameterSetName -eq 'Audit') {
    $snapshot = Invoke-DatAudit -Section $Section
    if ($SnapshotPath) { Write-DatFile $SnapshotPath (ConvertTo-Json -InputObject $snapshot -Depth 12) }
    if ($HtmlPath) { Write-DatReport $snapshot @() $HtmlPath -Redacted:$Redacted }
    if ($Redacted) { $snapshot.Checks | Select-Object Id,Status,@{Name='Count';Expression={$_.Rows.Count}} }
    else { $snapshot }
    return
}

do {
    Write-Host "`n=== dag's Audit Tool ==="
    foreach ($group in $script:DatChecks | Group-Object Number) {
        Write-Host "$($group.Name): $($group.Group.Label -join ' / ')"
    }
    Write-Host '23: Full audit   24: Save snapshot   25: Compare snapshots   Q: Quit'
    $choice = Read-Host 'Select a check'
    if ($choice -eq 'Q') { break }
    try {
        if ($choice -eq '25') {
            $before = Read-DatSnapshot (Read-Host 'Baseline JSON path')
            $after = Read-DatSnapshot (Read-Host 'Current JSON path')
            $changes = @(Compare-DatSnapshots $before $after)
            if ($changes.Count) { $changes | Group-Object Check,Change | Select-Object Count,Name | Format-Table | Out-Host }
            else { Write-Host 'No changes in the compared checks.' }
            $report = Read-Host 'Redacted HTML report path (optional)'
            if ($report) { Write-DatReport $after $changes $report -Redacted -Comparison }
        } elseif ($choice -eq '24') {
            $path = Read-Host 'New JSON snapshot path (raw data; keep private)'
            if ($path) { Write-DatFile $path (ConvertTo-Json -InputObject (Invoke-DatAudit) -Depth 12) }
        } else {
            $selected = @($script:DatChecks | Where-Object { "$($_.Number)" -eq $choice })
            if ($choice -ne '23' -and -not $selected.Count) { Write-Host 'Invalid selection.'; continue }
            $snapshot = Invoke-DatAudit -Section $selected.Id
            foreach ($check in $snapshot.Checks) {
                Write-Host "`n=== $($check.Label): $($check.Status) ==="
                if ($check.Note) { Write-Host $check.Note }
                $check.Rows | Format-List | Out-Host
            }
        }
    } catch { Write-Warning $_.Exception.Message }
} while ($true)
