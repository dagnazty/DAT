[CmdletBinding(DefaultParameterSetName='Compare')]
param(
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Baseline,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Current,
    [Parameter(Mandatory,ParameterSetName='Export')]$Result,
    [Parameter(Mandatory,ParameterSetName='Export')][string]$HtmlPath
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'Functions/SelectiveAudit/Dat-Audit.ps1')

if ($PSCmdlet.ParameterSetName -eq 'Export') {
    # Export the exact in-memory comparison, not files that may have changed.
    Write-DatReport $Result.Snapshot $Result.Changes $HtmlPath -Redacted -Comparison
    return
}
$beforePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Baseline)
$afterPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Current)
if ($beforePath -eq $afterPath) { throw 'Choose two different snapshot files.' }
$before = Read-DatSnapshot $Baseline
$after = Read-DatSnapshot $Current
[pscustomobject]@{
    Snapshot = $after
    Changes = @(Compare-DatSnapshots $before $after)
}
