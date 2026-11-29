. (Join-Path $PSScriptRoot 'SelectiveAudit/Dat-Audit.ps1')

function Get-DatCompareChecks {
    $script:DatChecks | Where-Object { $_.ContainsKey('Diff') }
}

function Get-DatCompareJobRoot {
    if (-not [IO.Path]::IsPathRooted([string]$env:LOCALAPPDATA)) { throw 'Local AppData is unavailable.' }
    Join-Path $env:LOCALAPPDATA 'DAT/ScheduledCompare'
}

function Get-DatCompareJobDirectory {
    param([Parameter(Mandatory)][ValidatePattern('^[a-f0-9]{32}$')][string]$JobId)
    Join-Path (Get-DatCompareJobRoot) $JobId
}

function Read-DatCompareJson([string]$Path) {
    $stream = [IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]'ReadWrite, Delete')
    try {
        $reader = [IO.StreamReader]::new($stream,[Text.Encoding]::UTF8)
        try { $reader.ReadToEnd() | ConvertFrom-Json -ErrorAction Stop }
        finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
}

function Write-DatCompareJson([string]$Path, $Value) {
    $temp = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        Write-DatFile $temp (ConvertTo-Json -InputObject $Value -Depth 16)
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temp,$Path,[System.Management.Automation.Language.NullString]::Value) }
        else { [IO.File]::Move($temp,$Path) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Get-DatCompareFingerprint([string]$Text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Get-DatCompareFileHash([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $stream = [IO.File]::OpenRead($Path)
        try { [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
        finally { $stream.Dispose() }
    } finally { $sha.Dispose() }
}

function Assert-DatCompareSection([string[]]$Section) {
    $ids = @(Get-DatCompareChecks | ForEach-Object { $_.Id })
    if (-not $Section.Count -or @($Section | Sort-Object -Unique).Count -ne $Section.Count) {
        throw 'Select at least one unique comparison check.'
    }
    foreach ($id in $Section) { if ($id -notin $ids) { throw "Unknown comparison check: $id" } }
}

function Assert-DatCompareBaseline($Baseline, [string[]]$Section, [string]$Computer) {
    Assert-DatCompareSection $Section
    if ($Baseline.Computer -ne $Computer) { throw 'Choose a baseline captured on this Windows computer.' }
    if (-not @($Baseline.Checks | Where-Object { $_.Id -in $Section -and $_.Status -eq 'Collected' }).Count) {
        throw 'The baseline has no successful results for the selected checks.'
    }
}

function Get-DatCompareRunResult {
    param($Before, $Current, [string[]]$Section, $PreviousFingerprints, [switch]$LocalAlerts)
    Assert-DatCompareBaseline $Before $Section $Current.Computer
    $seen = [ordered]@{}
    $sections = @(foreach ($def in @(Get-DatCompareChecks | Where-Object { $_.Id -in $Section })) {
        $id = $def.Id
        $prior = if ($null -ne $PreviousFingerprints -and $PreviousFingerprints.PSObject.Properties[$id]) {
            $PreviousFingerprints.$id
        }
        $changes = @(Compare-DatSnapshots $Before $Current -Section $id)
        $currentCheck = $Current.Checks | Where-Object Id -eq $id
        $baselineCheck = $Before.Checks | Where-Object Id -eq $id
        $skipped = @($changes | Where-Object Change -eq 'Not compared').Count
        $findings = @($changes | Where-Object Change -ne 'Not compared')
        $reason = if ($baselineCheck.Status -ne 'Collected') { 'Baseline missing or unavailable' }
            elseif ($currentCheck.Status -ne 'Collected') { 'Current check unavailable' }
            elseif ($skipped) { 'Current-user scope could not be matched' }
        $coverage = if (-not $skipped) { 'Compared' } elseif ($reason -eq 'Current-user scope could not be matched') { 'Partially compared' } else { 'Not compared' }

        # Only fully compared checks advance alert state. A partial or failed run
        # cannot turn a previously observed change into a fresh alert.
        $isNew = $false
        if ($LocalAlerts -and -not $skipped) {
            $signature = if ($findings.Count) {
                $pieces = @(foreach ($record in $findings) {
                    # Endpoints can get a new PID without representing a new change.
                    [string]$record.Change + ':' +
                        (Get-DatDiffSignature $record.Before $id) + ':' +
                        (Get-DatDiffSignature $record.After $id)
                })
                Get-DatCompareFingerprint (($pieces | Sort-Object -CaseSensitive) -join "`n")
            }
            $isNew = [bool]($signature -and $signature -cne $prior)
            $prior = $signature
        }
        if ($prior) { $seen[$id] = $prior }
        [pscustomobject]@{
            Id=$id; Label=$def.Label; Coverage=$coverage; Reason=$reason
            Collected=($currentCheck.Status -eq 'Collected'); Changes=$findings.Count; NewAlert=$isNew
        }
    })
    $total = 0
    foreach ($sectionResult in $sections) { $total += $sectionResult.Changes }
    $notCompared = @($sections | Where-Object Coverage -eq 'Not compared').Count
    $partial = @($sections | Where-Object Coverage -eq 'Partially compared').Count
    $status = if ($notCompared -eq $sections.Count) { 'Not compared' } elseif ($notCompared -or $partial) { 'Partial' } else { 'Compared' }
    $stamp = [DateTime]::UtcNow.ToString('o')
    $new = @($sections | Where-Object NewAlert | Select-Object Label,Changes)
    [pscustomobject]@{
        LastRun=[pscustomobject]@{
            Utc=$stamp; Status=$status; Changes=$total; Requested=$sections.Count
            Collected=@($sections | Where-Object Collected).Count; NotCompared=$notCompared; Partial=$partial; Sections=$sections
        }
        Fingerprints=[pscustomobject]$seen
        Alert=if ($new.Count) { [pscustomobject]@{ Utc=$stamp; Sections=$new } }
    }
}

function Format-DatCompareRun($Run) {
    if (-not $Run) { return 'No scheduled run recorded yet.' }
    if ($Run.Status -eq 'Failed') { return "Failed: $($Run.Reason)" }
    $lines = @("$($Run.Status) | $($Run.Changes) changes | $($Run.Collected)/$($Run.Requested) checks collected | $($Run.NotCompared) not compared | $($Run.Partial) partial")
    $lines += @($Run.Sections | ForEach-Object {
        $detail = if ($_.Reason) { " ($($_.Reason))" }
        "$($_.Label): $($_.Coverage), $($_.Changes) changes$detail"
    })
    $lines -join [Environment]::NewLine
}

function Invoke-DatCompareCollection {
    param([string[]]$Section)
    & (Join-Path (Split-Path $PSScriptRoot -Parent) 'Audit/Invoke-DatAudit.ps1') -Audit -Section $Section
}

function New-DatCompareScheduleAction([string]$JobId) {
    $null = Get-DatCompareJobDirectory $JobId
    $runner = Join-Path (Split-Path $PSScriptRoot -Parent) 'Run-ScheduledCompare.ps1'
    $exe = Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
    New-ScheduledTaskAction -Execute $exe -Argument ('-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "{0}" -JobId {1}' -f $runner,$JobId)
}

function New-DatCompareSchedule {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9 _-]{0,39}$')][string]$Name,
        [Parameter(Mandatory)][ValidateSet('Daily','Weekly')][string]$Frequency,
        [Parameter(Mandatory)][string]$Time,
        [ValidateSet('Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday')][string]$Day='Monday',
        [Parameter(Mandatory)][string]$BaselinePath,
        [Parameter(Mandatory)][string[]]$Section,
        [switch]$LocalAlerts
    )
    $ErrorActionPreference = 'Stop'
    if ($Time -notmatch '^(?:[01][0-9]|2[0-3]):[0-5][0-9]$') { throw 'Use a 24-hour time like 09:00.' }
    $baseline = Read-DatSnapshot $BaselinePath
    Assert-DatCompareBaseline $baseline $Section $env:COMPUTERNAME
    if ($Section -contains 'ScheduledTasks') { throw 'Use manual Compare for scheduled-task changes to avoid alerting on DAT itself.' }
    $taskName = "DAT-Compare-$Name"
    $existing = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskPath -eq '\' -and $_.TaskName -eq $taskName })
    if ($existing.Count) { throw 'That schedule name is already in use. Choose a different name or remove the old task first.' }

    $id = [guid]::NewGuid().ToString('N')
    $dir = Get-DatCompareJobDirectory $id
    $triggerTime = [datetime]::Today.Add([timespan]::ParseExact($Time,'hh\:mm',[Globalization.CultureInfo]::InvariantCulture))
    $trigger = if ($Frequency -eq 'Daily') { New-ScheduledTaskTrigger -Daily -At $triggerTime }
        else { New-ScheduledTaskTrigger -Weekly -WeeksInterval 1 -DaysOfWeek $Day -At $triggerTime }
    $action = New-DatCompareScheduleAction $id
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try { $principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Limited }
    finally { $identity.Dispose() }
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
    $null = New-Item -ItemType Directory -Path (Get-DatCompareJobRoot) -Force
    $null = New-Item -ItemType Directory -Path $dir
    try {
        $pinned = Join-Path $dir 'baseline.json'
        Write-DatCompareJson $pinned $baseline
        $job = [pscustomobject]@{
            Version=1; TaskName=$taskName; Frequency=$Frequency; Time=$Time; Day=$Day
            Sections=$Section; LocalAlerts=[bool]$LocalAlerts; BaselineHash=(Get-DatCompareFileHash $pinned)
        }
        Write-DatCompareJson (Join-Path $dir 'job.json') $job
        # No -Force, no credential storage, and no immediate run.
        $null = Register-ScheduledTask -TaskName $taskName -TaskPath '\' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'DAT Scheduled Compare: baseline comparison'
    } catch {
        Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
        throw
    }
    [pscustomobject]@{ Id=$id; TaskName=$taskName }
}

function Get-DatCompareSchedules {
    $root = Get-DatCompareJobRoot
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { return }
    foreach ($dir in Get-ChildItem -LiteralPath $root -Directory | Where-Object Name -match '^[a-f0-9]{32}$') {
        try {
            $job = Read-DatCompareJson (Join-Path $dir.FullName 'job.json')
            if ($job.Version -eq 1 -and $job.TaskName -like 'DAT-Compare-*') {
                [pscustomobject]@{ Id=$dir.Name; TaskName=$job.TaskName; Frequency=$job.Frequency; Time=$job.Time; Day=$job.Day; LocalAlerts=$job.LocalAlerts }
            }
        } catch { Write-Warning 'A scheduled comparison configuration could not be read.' }
    }
}

function Get-DatRegisteredCompareTask {
    param($Job)
    $task = Get-ScheduledTask -TaskName $Job.TaskName -TaskPath '\' -ErrorAction Stop
    $expected = New-DatCompareScheduleAction $Job.Id
    if ($task.Description -ne 'DAT Scheduled Compare: baseline comparison' -or
        @($task.Actions).Count -ne 1 -or [IO.Path]::GetFullPath($task.Actions[0].Execute) -ne [IO.Path]::GetFullPath($expected.Execute) -or
        $task.Actions[0].Arguments -cne $expected.Arguments) {
        throw 'The Windows task action does not match this saved comparison.'
    }
    $task
}

function Set-DatCompareScheduleState {
    param($Job, [ValidateSet('Pause','Resume','Remove')][string]$Action)
    $task = Get-DatRegisteredCompareTask $Job
    switch ($Action) {
        'Pause'  { $null = Disable-ScheduledTask -InputObject $task -ErrorAction Stop }
        'Resume' { $null = Enable-ScheduledTask -InputObject $task -ErrorAction Stop }
        'Remove' { Unregister-ScheduledTask -InputObject $task -Confirm:$false -ErrorAction Stop }
    }
}
