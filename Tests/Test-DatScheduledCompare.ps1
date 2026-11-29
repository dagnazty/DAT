param([switch]$WindowsIntegration)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$helper = Join-Path $root 'Functions/Dat-ScheduledCompare.ps1'
$runner = Join-Path $root 'Run-ScheduledCompare.ps1'
. $helper
. (Join-Path $root 'Functions/New-ScheduledAudit.ps1')
$temp = Join-Path ([IO.Path]::GetTempPath()) ('dat scheduled ' + [guid]::NewGuid().ToString('N'))
$null = New-Item -Path $temp -ItemType Directory
$oldAppData = $env:LOCALAPPDATA
$env:LOCALAPPDATA = $temp
$count = 0
$registeredJob = $null

function Assert($Condition,[string]$Message) {
    if (-not $Condition) { throw $Message }
    $script:count++
}
function Assert-Throws([scriptblock]$Block,[string]$Text) {
    try { & $Block | Out-Null }
    catch { Assert ($_.Exception.Message -like "*$Text*") "Wrong failure: $_"; return }
    throw "Expected failure: $Text"
}
function New-Check($Id,$Rows,[bool]$Fails=$false) {
    [pscustomobject]@{ Id=$Id; Status=if ($Fails) { 'Not checked' } else { 'Collected' }; Rows=@($Rows | Where-Object { $null -ne $_ }); Note='Secret error detail' }
}
function New-Snapshot($Checks,$Account=('a' * 64),$Computer='PRIVATE-HOST') {
    [pscustomobject]@{ SchemaVersion=1; Computer=$Computer; CapturedUtc='2026-11-29T00:00:00Z'; AccountScope=$Account; Checks=$Checks }
}
function Invoke-NativeAction([string]$Executable,[string]$Arguments) {
    $start = [Diagnostics.ProcessStartInfo]::new($Executable,$Arguments)
    $start.UseShellExecute = $false
    # When invoked by pwsh, don't pass its module path to the Windows PowerShell child.
    # Task Scheduler starts a fresh native host rather than nesting it inside pwsh.
    $start.EnvironmentVariables.Remove('PSModulePath')
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(120000)) { $process.Kill(); throw 'Native scheduled process timed out.' }
        [pscustomobject]@{ Code=$process.ExitCode; Output=$stdout.Result; Error=$stderr.Result }
    } finally { $process.Dispose() }
}

try {
    foreach ($file in @($helper,$runner,(Join-Path $root 'Functions/New-ScheduledAudit.ps1'),(Join-Path $root 'Run-ScheduledAudit.ps1'),(Join-Path $root 'Gui/ScheduledCompareTab.ps1'))) {
        $tokens = $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
        Assert (-not $errors) "$file parse error: $errors"
    }
    $sections = @('Firewall','LocalAdministrators','TcpListeners','StartupRegistry','Defender')
    $port = [pscustomobject][ordered]@{ Protocol='TCP';Address='192.0.2.10';Port=123;ProcessName='PrivateProcess';OwningProcess=1 }
    $samePort = $port.PSObject.Copy(); $samePort.OwningProcess = 99
    $base = New-Snapshot @(
        (New-Check Firewall @(@{Name='Public';Enabled=$true})),
        (New-Check LocalAdministrators @()),
        (New-Check TcpListeners @($port)),
        (New-Check StartupRegistry @()),
        (New-Check Defender @())
    )
    $after = New-Snapshot @(
        (New-Check Firewall @(@{Name='Public';Enabled=$false})),
        (New-Check LocalAdministrators @(@{Sid='S-1-5-42';Name='PRIVATE-ADMIN'})),
        (New-Check TcpListeners @($samePort)),
        (New-Check StartupRegistry @()),
        (New-Check Defender @() $true)
    ) ('b' * 64)
    $run = Get-DatCompareRunResult $base $after $sections -LocalAlerts
    Assert ($run.LastRun.Changes -eq 2 -and $run.LastRun.Collected -eq 4) 'Expected two real changes and four collected providers'
    Assert ($run.LastRun.Status -eq 'Partial' -and $run.LastRun.NotCompared -eq 1 -and $run.LastRun.Partial -eq 1) 'Missing provider and other user scope misreported'
    Assert ($run.Alert.Sections.Count -eq 2) 'Only the two fully compared changes should alert'
    $json = ConvertTo-Json -InputObject $run -Depth 12
    Assert ($json -notmatch 'PrivateProcess|PRIVATE-ADMIN|PRIVATE-HOST|192\.0\.2\.10|Secret error detail|S-1-5-42') 'Status or alert contained private data'
    $again = Get-DatCompareRunResult $base $after $sections $run.Fingerprints -LocalAlerts
    Assert (-not $again.Alert -and $again.LastRun.Changes -eq 2) 'Unchanged drift should not alert twice'
    $offline = New-Snapshot @((New-Check Firewall @() $true))
    $gap = Get-DatCompareRunResult $base $offline @('Firewall') $again.Fingerprints -LocalAlerts
    Assert ($gap.LastRun.Status -eq 'Not compared' -and $gap.LastRun.Collected -eq 0 -and $gap.LastRun.Changes -eq 0 -and -not $gap.Alert) 'All unavailable looked healthy or alerted'
    Assert ($gap.Fingerprints.Firewall -eq $again.Fingerprints.Firewall) 'Coverage gap cleared previous observation'
    Assert (-not (Get-DatCompareRunResult $base $after @('Firewall') $gap.Fingerprints -LocalAlerts).Alert) 'Coverage recovery triggered redundant alert'
    $reset = Get-DatCompareRunResult $base $base @('Firewall') $gap.Fingerprints -LocalAlerts
    Assert (-not $reset.Alert -and -not $reset.Fingerprints.Firewall) 'Return to baseline incorrectly alerted or failed to clear'
    Assert ((Get-DatCompareRunResult $base $after @('Firewall') $reset.Fingerprints -LocalAlerts).Alert) 'A genuinely recurring change did not alert'
    Assert (-not (Get-DatCompareRunResult $base $after $sections).Alert) 'Opt-out did not suppress alert'
    Assert-Throws { Assert-DatCompareBaseline $base @('Firewall') 'OTHER-HOST' } 'on this Windows computer'
    Assert-Throws { Assert-DatCompareBaseline $base @('SystemUptime') 'PRIVATE-HOST' } 'Unknown comparison'
    Assert-Throws { Assert-DatCompareBaseline $base @('Firewall','firewall') 'PRIVATE-HOST' } 'unique'
    $statePath = Join-Path $temp 'fixture status.json'
    Write-DatCompareJson $statePath $run
    Write-DatCompareJson $statePath $reset
    Assert ((Read-DatCompareJson $statePath).LastRun.Changes -eq 0) 'Atomic summary replacement did not save'
    Assert (@(Get-ChildItem -LiteralPath $temp -File).Count -eq 1) 'Atomic writes left an extra file'
    $taskPath = Join-Path $root 'Run-ScheduledAudit.ps1'
    $argsLine = Get-DatLegacyTaskArguments $taskPath 'Safe audit' @('SystemUptime','RunningProcesses')
    Assert ($argsLine -match '-EnabledChecksCsv "SystemUptime,RunningProcesses"' -and $argsLine -notmatch '@\(') 'Legacy task still serializes an array expression'
    Assert-Throws { Get-DatLegacyTaskArguments $taskPath 'DAT-Compare-Protected' @('SystemUptime') } 'reserved'
    Assert-Throws { Get-DatLegacyTaskArguments $taskPath 'bad\' @('SystemUptime') } 'reserved'
    Assert-Throws { Get-DatLegacyTaskArguments $taskPath 'normal' @('SystemUptime,RunningProcesses') } 'valid audit check'

    if ($WindowsIntegration) {
        $win = Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
        $native = Invoke-NativeAction $win ($argsLine + (' -OutputDirectory "{0}" -CsvPath auto' -f $temp))
        Assert ($native.Code -eq 0 -and -not $native.Error) "Legacy native process failed: $($native.Error)"
        Assert ($native.Output -match '\[OK\] SystemUptime' -and $native.Output -match '\[OK\] RunningProcesses' -and $native.Output -match 'Collected 2 of 2 requested checks; 0 failed') "Did not execute both selected collectors: $($native.Output)"

        $source = Join-Path $temp 'private baseline with spaces.json'
        $capture = Invoke-DatCompareCollection @('TcpListeners','UdpBindings')
        Assert (@($capture.Checks | Where-Object Status -eq 'Collected').Count -eq 2) 'Could not collect harmless endpoint checks'
        Write-DatCompareJson $source $capture
        $preview = & $runner -Preview -Baseline $source -Section @('TcpListeners','UdpBindings')
        Assert ($preview.Requested -eq 2 -and $preview.Collected -eq 2) 'Live preview did not collect both checks'
        Assert (-not (Test-Path -LiteralPath (Get-DatCompareJobRoot))) 'Preview created job storage'
        $name = 'CI ' + [guid]::NewGuid().ToString('N')
        $testDay = (Get-Date).AddDays(1).DayOfWeek
        $registeredJob = New-DatCompareSchedule -Name $name -Frequency Weekly -Day $testDay -Time '08:30' -BaselinePath $source -Section @('TcpListeners','UdpBindings')
        $task = Get-DatRegisteredCompareTask $registeredJob
        Assert ($task.Triggers[0].DaysOfWeek -eq (1 -shl [int]$testDay)) 'Weekly task not registered for the selected day'
        $saved = @(Get-DatCompareSchedules)
        Assert ($saved.Count -eq 1 -and $saved[0].Day -eq [string]$testDay -and -not $saved[0].LocalAlerts) 'Wrong job or settings in local registry'
        Assert-Throws { New-DatCompareSchedule -Name $name -Frequency Daily -Time '08:30' -BaselinePath $source -Section @('TcpListeners') } 'already in use'
        $dir = Get-DatCompareJobDirectory $registeredJob.Id
        $statePath = Join-Path $dir 'state.json'
        Assert (-not (Test-Path -LiteralPath $statePath)) 'Creating the task ran it immediately'
        $pinned = Join-Path $dir 'baseline.json'
        Assert ((Test-Path -LiteralPath $pinned) -and ($source -ne $pinned)) 'No separate job-owned baseline'
        (Get-Item -LiteralPath $pinned).LastWriteTime = (Get-Date).AddDays(-60)
        $action = $task.Actions[0]
        Set-DatCompareScheduleState -Job $registeredJob -Action Pause
        Assert ((Get-DatRegisteredCompareTask $registeredJob).State -eq 'Disabled') 'Job did not pause'
        Set-DatCompareScheduleState -Job $registeredJob -Action Resume
        Assert ((Get-DatRegisteredCompareTask $registeredJob).State -ne 'Disabled') 'Job did not resume'
        $native = Invoke-NativeAction $action.Execute $action.Arguments
        Assert ($native.Code -eq 0 -and -not $native.Error) "New scheduled action failed: $($native.Error)"
        $persisted = Read-DatCompareJson $statePath
        Assert ($persisted.LastRun.Collected -eq 2 -and $persisted.LastRun.Sections.Count -eq 2 -and -not $persisted.LastAlert) 'The native task action did not collect both selected checks silently'
        Assert ((Get-Item -LiteralPath $pinned).LastWriteTime -lt (Get-Date).AddDays(-30)) 'An old pinned baseline was touched or removed'
        [IO.File]::AppendAllText($pinned,' ')
        $native = Invoke-NativeAction $action.Execute $action.Arguments
        Assert ($native.Code -ne 0 -and $native.Error -match 'pinned baseline changed') 'Changed pinned baseline was accepted'
        Assert ((Read-DatCompareJson $statePath).LastRun.Status -eq 'Failed') 'No failed-run summary recorded'

        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $form = New-Object System.Windows.Forms.Form
        $form.Size = [System.Drawing.Size]::new(1040,700)
        $tabControl = New-Object System.Windows.Forms.TabControl
        $tabControl.Dock = 'Fill'
        $form.Controls.Add($tabControl)
        try {
            . (Join-Path $root 'Gui/CompareTab.ps1')
            . (Join-Path $root 'Gui/ScheduledCompareTab.ps1')
            $form.Show()
            $tabControl.SelectedTab = $datSchedPage
            [System.Windows.Forms.Application]::DoEvents()
            $script:DatCompareBaseline.Text = $pinned
            $useCompare.PerformClick()
            Assert ($script:DatSchedBaseline.Text -eq $pinned) 'Could not copy Compare baseline to scheduler tab'
            for ($i = 0; $i -lt $script:DatSchedChecks.Items.Count; $i++) {
                $script:DatSchedChecks.SetItemChecked($i,($script:DatSchedChecks.Items[$i].Id -in 'TcpListeners','UdpBindings'))
            }
            Assert (-not $script:DatSchedAlerts.Checked) 'Alerts must default off'
            $script:DatSchedPreview.PerformClick()
            Assert ($script:DatSchedStatus.Text -match 'Preview only' -and $script:DatSchedOutput.Text -match '2/2 checks collected') $script:DatSchedStatus.Text
            Assert ((Read-DatCompareJson $statePath).LastRun.Status -eq 'Failed') 'GUI preview overwrote actual scheduled run'
        } finally { $form.Dispose() }
        Set-DatCompareScheduleState -Job $registeredJob -Action Remove
        Assert (Test-Path -LiteralPath $pinned) 'Removing schedule deleted the private baseline'
        $registeredJob = $null
    }
} finally {
    if ($registeredJob) {
        try { Set-DatCompareScheduleState -Job $registeredJob -Action Remove }
        catch { Write-Warning "Could not remove the disposable CI task: $_" }
    }
    $env:LOCALAPPDATA = $oldAppData
    Remove-Item -LiteralPath $temp -Recurse -Force
}
Write-Host "PASS: $count scheduled comparison checks."
