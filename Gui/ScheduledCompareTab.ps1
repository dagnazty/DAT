$script:DatScheduledRunner = Join-Path (Split-Path $PSScriptRoot -Parent) 'Run-ScheduledCompare.ps1'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'Functions/Dat-ScheduledCompare.ps1')

$datSchedPage = New-Object System.Windows.Forms.TabPage
$datSchedPage.Text = 'Scheduled Compare'
$datSchedPage.Name = 'DatScheduledCompareTab'
$datSchedPage.Padding = [System.Windows.Forms.Padding]::new(12)
$tabControl.TabPages.Add($datSchedPage)

$datSchedLayout = New-Object System.Windows.Forms.TableLayoutPanel
$datSchedLayout.Dock = 'Fill'
$datSchedLayout.ColumnCount = 1
$datSchedLayout.RowCount = 10
foreach ($height in @(32,36,36,34,112,36,36,30,38)) {
    $null = $datSchedLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Absolute',$height))
}
$null = $datSchedLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Percent',100))
$datSchedPage.Controls.Add($datSchedLayout)

function Add-DatScheduleRow([int]$Row) {
    $line = New-Object System.Windows.Forms.FlowLayoutPanel
    $line.Dock = 'Fill'
    $line.WrapContents = $false
    $datSchedLayout.Controls.Add($line,0,$Row)
    $line
}
function Add-DatScheduleLabel($Container,[string]$Text,[int]$Width) {
    $item = New-Object System.Windows.Forms.Label
    $item.Text = $Text
    $item.Size = [System.Drawing.Size]::new($Width,28)
    $item.TextAlign = 'MiddleLeft'
    $Container.Controls.Add($item)
}
function Add-DatScheduleInput($Container,[string]$Name,[int]$Width,[string]$Value) {
    $item = New-Object System.Windows.Forms.TextBox
    $item.Text = $Value
    $item.Width = $Width
    $item.AccessibleName = $Name
    $Container.Controls.Add($item)
    $item
}
function Add-DatScheduleChoice($Container,[string]$Name,[int]$Width,[object[]]$Choices) {
    $item = New-Object System.Windows.Forms.ComboBox
    $item.DropDownStyle = 'DropDownList'
    $item.Width = $Width
    $item.AccessibleName = $Name
    if ($Choices.Count) {
        $item.Items.AddRange($Choices)
        $item.SelectedIndex = 0
    }
    $Container.Controls.Add($item)
    $item
}

$intro = Add-DatScheduleRow 0
Add-DatScheduleLabel $intro 'Pin a known-good snapshot. Scheduled checks run as your Windows account while you are signed in.' 850
$sourceRow = Add-DatScheduleRow 1
Add-DatScheduleLabel $sourceRow 'Baseline' 81
$script:DatSchedBaseline = Add-DatScheduleInput $sourceRow 'Baseline snapshot path' 425 ''
$browse = New-DatCompareButton 'Browse...' 92
$useCompare = New-DatCompareButton 'Use Compare baseline' 154
$sourceRow.Controls.AddRange([System.Windows.Forms.Control[]]@($browse,$useCompare))
$browse.Add_Click({ $path = Select-DatComparePath Open; if ($path) { $script:DatSchedBaseline.Text = $path } })
$useCompare.Add_Click({ $script:DatSchedBaseline.Text = $script:DatCompareBaseline.Text })

$setup = Add-DatScheduleRow 2
Add-DatScheduleLabel $setup 'Job name' 81
$script:DatSchedName = Add-DatScheduleInput $setup 'Schedule name' 182 'Baseline'
$script:DatSchedFrequency = Add-DatScheduleChoice $setup 'Schedule frequency' 102 @('Daily','Weekly')
$script:DatSchedDay = Add-DatScheduleChoice $setup 'Day of week' 112 @('Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday')
$script:DatSchedDay.Enabled = $false
$script:DatSchedFrequency.Add_SelectedIndexChanged({ $script:DatSchedDay.Enabled = $script:DatSchedFrequency.SelectedItem -eq 'Weekly' })
Add-DatScheduleLabel $setup 'Local time' 80
$script:DatSchedTime = Add-DatScheduleInput $setup '24-hour local time' 80 '09:00'

$coverageRow = Add-DatScheduleRow 3
Add-DatScheduleLabel $coverageRow 'Checks to compare (scheduled tasks remain manual to avoid alerts on DAT itself)' 850
$script:DatSchedChecks = New-Object System.Windows.Forms.CheckedListBox
$script:DatSchedChecks.Dock = 'Fill'
$script:DatSchedChecks.CheckOnClick = $true
$script:DatSchedChecks.DisplayMember = 'Label'
$script:DatSchedChecks.AccessibleName = 'Checks to compare'
foreach ($def in @(Get-DatCompareChecks | Where-Object Id -ne 'ScheduledTasks')) {
    $item = [pscustomobject]@{ Id=$def.Id; Label=$def.Label }
    [void]$script:DatSchedChecks.Items.Add($item,($item.Id -in 'Defender','Firewall','LocalAdministrators','StartupRegistry'))
}
$datSchedLayout.Controls.Add($script:DatSchedChecks,0,4)

$actions = Add-DatScheduleRow 5
$script:DatSchedPreview = New-DatCompareButton 'Run now (preview)' 147
$script:DatSchedSave = New-DatCompareButton 'Create schedule' 132
$script:DatSchedAlerts = New-Object System.Windows.Forms.CheckBox
$script:DatSchedAlerts.Text = 'Record local change alerts (no email)'
$script:DatSchedAlerts.AutoSize = $true
$script:DatSchedAlerts.Padding = [System.Windows.Forms.Padding]::new(10,6,0,0)
$actions.Controls.AddRange([System.Windows.Forms.Control[]]@($script:DatSchedPreview,$script:DatSchedSave,$script:DatSchedAlerts))

$history = Add-DatScheduleRow 6
Add-DatScheduleLabel $history 'Saved jobs' 81
$script:DatSchedJobs = Add-DatScheduleChoice $history 'Saved comparison jobs' 315 @()
$script:DatSchedJobs.DisplayMember = 'TaskName'
$script:DatSchedRefresh = New-DatCompareButton 'Refresh last run' 130
$script:DatSchedToggle = New-DatCompareButton 'Pause' 90
$script:DatSchedRemove = New-DatCompareButton 'Remove schedule...' 143
$history.Controls.AddRange([System.Windows.Forms.Control[]]@($script:DatSchedRefresh,$script:DatSchedToggle,$script:DatSchedRemove))
$infoRow = Add-DatScheduleRow 7
$script:DatSchedStatus = New-Object System.Windows.Forms.Label
$script:DatSchedStatus.Size = [System.Drawing.Size]::new(950,25)
$script:DatSchedStatus.Text = 'Preview does not create a schedule, save state, or send alerts.'
$infoRow.Controls.Add($script:DatSchedStatus)
$alertRow = Add-DatScheduleRow 8
$script:DatSchedAlert = New-Object System.Windows.Forms.Label
$script:DatSchedAlert.Size = [System.Drawing.Size]::new(950,35)
$alertRow.Controls.Add($script:DatSchedAlert)
$script:DatSchedOutput = New-Object System.Windows.Forms.TextBox
$script:DatSchedOutput.Dock = 'Fill'
$script:DatSchedOutput.ReadOnly = $true
$script:DatSchedOutput.Multiline = $true
$script:DatSchedOutput.ScrollBars = 'Vertical'
$script:DatSchedOutput.AccessibleName = 'Comparison coverage and counts'
$datSchedLayout.Controls.Add($script:DatSchedOutput,0,9)

function Update-DatScheduleSummary {
    $script:DatSchedOutput.Clear()
    $script:DatSchedAlert.Text = ''
    $script:DatSchedToggle.Enabled = $false
    $script:DatSchedRemove.Enabled = $false
    $job = $script:DatSchedJobs.SelectedItem
    if (-not $job) { return }
    try {
        try {
            $task = Get-DatRegisteredCompareTask $job
            $taskInfo = "Task status: $($task.State)."
            $script:DatSchedToggle.Text = if ($task.State -eq 'Disabled') { 'Resume' } else { 'Pause' }
            $script:DatSchedToggle.Enabled = $true
            $script:DatSchedRemove.Enabled = $true
            $timing = $task | Get-ScheduledTaskInfo -ErrorAction SilentlyContinue
            if ($timing.NextRunTime.Year -gt 2000 -and $task.State -ne 'Disabled') {
                $taskInfo += " Next run: $($timing.NextRunTime.ToString('g'))."
            }
        } catch { $taskInfo = 'No matching Windows task. It may have been removed.' }
        $path = Join-Path (Get-DatCompareJobDirectory $job.Id) 'state.json'
        $state = if (Test-Path -LiteralPath $path) { Read-DatCompareJson $path }
        $day = if ($job.Frequency -eq 'Weekly') { ", $($job.Day)" }
        $script:DatSchedStatus.Text = "$($job.Frequency)$day at $($job.Time) local time. $taskInfo"
        $timestamp = if ($state.LastRun.Utc) { "Last run (UTC): $($state.LastRun.Utc)" + [Environment]::NewLine }
        $script:DatSchedOutput.Text = $timestamp + (Format-DatCompareRun $state.LastRun)
        if ($state.LastAlert) {
            $message = @($state.LastAlert.Sections | ForEach-Object { "$($_.Label): $($_.Changes)" }) -join '; '
            $script:DatSchedAlert.Text = "Last local change alert ($($state.LastAlert.Utc) UTC): $message"
        } elseif ($job.LocalAlerts) { $script:DatSchedAlert.Text = 'No local change alerts recorded yet.' }
        else { $script:DatSchedAlert.Text = 'Local alerts are off for this job.' }
    } catch {
        $script:DatSchedStatus.Text = 'Could not read the last run.'
    }
}

function Update-DatScheduleJobs {
    param([string]$SelectId)
    try {
        if (-not $SelectId -and $script:DatSchedJobs.SelectedItem) { $SelectId = $script:DatSchedJobs.SelectedItem.Id }
        $script:DatSchedJobs.Items.Clear()
        foreach ($job in @(Get-DatCompareSchedules | Sort-Object TaskName)) {
            $index = $script:DatSchedJobs.Items.Add($job)
            if ($job.Id -eq $SelectId) { $script:DatSchedJobs.SelectedIndex = $index }
        }
        if ($script:DatSchedJobs.SelectedIndex -lt 0 -and $script:DatSchedJobs.Items.Count) {
            $script:DatSchedJobs.SelectedIndex = 0
        }
        Update-DatScheduleSummary
    } catch { $script:DatSchedStatus.Text = 'Could not load saved jobs.' }
}

$script:DatSchedJobs.Add_SelectedIndexChanged({ Update-DatScheduleSummary })
$script:DatSchedRefresh.Add_Click({ Update-DatScheduleJobs })
$script:DatSchedToggle.Add_Click({
    try {
        Set-DatCompareScheduleState -Job $script:DatSchedJobs.SelectedItem -Action $script:DatSchedToggle.Text
        Update-DatScheduleSummary
    } catch { $script:DatSchedStatus.Text = "Schedule not changed: $($_.Exception.Message)" }
})
$script:DatSchedRemove.Add_Click({
    $job = $script:DatSchedJobs.SelectedItem
    if (-not $job) { return }
    $answer = [System.Windows.Forms.MessageBox]::Show($form,
        "Remove the Windows task for $($job.TaskName)? Its baseline and last-run record will be kept.",
        'Remove schedule', 'YesNo', 'Warning')
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    try {
        Set-DatCompareScheduleState -Job $job -Action Remove
        Update-DatScheduleSummary
    } catch { $script:DatSchedStatus.Text = "Schedule not removed: $($_.Exception.Message)" }
})
$datSchedPage.Add_Enter({ Update-DatScheduleJobs })
$script:DatSchedPreview.Add_Click({
    $form.UseWaitCursor = $true
    $script:DatSchedOutput.Clear()
    $script:DatSchedAlert.Text = ''
    try {
        $sections = @($script:DatSchedChecks.CheckedItems | ForEach-Object { $_.Id })
        $run = & $script:DatScheduledRunner -Preview -Baseline $script:DatSchedBaseline.Text.Trim() -Section $sections
        $script:DatSchedOutput.Text = Format-DatCompareRun $run
        $script:DatSchedStatus.Text = 'Preview only. No schedule, history, or alerts were written.'
    } catch { $script:DatSchedStatus.Text = "Preview failed: $($_.Exception.Message)" }
    finally { $form.UseWaitCursor = $false }
})
$script:DatSchedSave.Add_Click({
    $form.UseWaitCursor = $true
    try {
        $sections = @($script:DatSchedChecks.CheckedItems | ForEach-Object { $_.Id })
        $job = New-DatCompareSchedule -Name $script:DatSchedName.Text.Trim() -Frequency $script:DatSchedFrequency.SelectedItem `
            -Time $script:DatSchedTime.Text.Trim() -Day $script:DatSchedDay.SelectedItem -BaselinePath $script:DatSchedBaseline.Text.Trim() `
            -Section $sections -LocalAlerts:$script:DatSchedAlerts.Checked
        Update-DatScheduleJobs -SelectId $job.Id
        $script:DatSchedStatus.Text = "Created $($job.TaskName). It has not run yet."
    } catch { $script:DatSchedStatus.Text = "Schedule not created: $($_.Exception.Message)" }
    finally { $form.UseWaitCursor = $false }
})
