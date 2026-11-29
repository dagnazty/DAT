# Dot-sourced by the advanced GUI before it lays out and themes its tabs.
$script:DatCompareHelper = Join-Path (Split-Path $PSScriptRoot -Parent) 'Audit/Invoke-DatGuiComparison.ps1'
$script:DatCompareEntry = Join-Path (Split-Path $PSScriptRoot -Parent) 'dat_main.ps1'
$script:DatCompareResult = $null

function New-DatCompareButton([string]$Text, [int]$Width) {
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Text
    $button.Size = [System.Drawing.Size]::new($Width, 29)
    return $button
}

function Select-DatComparePath([string]$Mode) {
    if ($Mode -eq 'Open') {
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = 'Choose a DAT snapshot'
        $dialog.Filter = 'DAT snapshot (*.json)|*.json'
        $dialog.CheckFileExists = $true
    } else {
        $dialog = New-Object System.Windows.Forms.SaveFileDialog
        $dialog.CheckPathExists = $true
        if ($Mode -eq 'Html') {
            $dialog.Title = 'Save redacted comparison'
            $dialog.Filter = 'HTML report (*.html)|*.html'
            $dialog.FileName = 'DAT-changes.html'
        } else {
            $dialog.Title = 'Save a private DAT snapshot'
            $dialog.Filter = 'DAT snapshot (*.json)|*.json'
            $dialog.FileName = 'DAT-snapshot-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json'
        }
    }
    $dialog.RestoreDirectory = $true
    try {
        if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) { $dialog.FileName }
    } finally { $dialog.Dispose() }
}

function Show-DatCompareDetails {
    $row = $script:DatCompareGrid.CurrentRow
    if ($null -eq $row -or $null -eq $row.Tag) {
        $script:DatCompareDetail.Clear()
        return
    }
    $change = $row.Tag
    if ($change.Change -eq 'Not compared') {
        $script:DatCompareDetail.Text = 'A required check was missing or unavailable, or the current-user account could not be matched.'
        return
    }
    $before = if ($null -eq $change.Before) { '(none)' } else { ConvertTo-Json -InputObject $change.Before -Depth 12 }
    $after = if ($null -eq $change.After) { '(none)' } else { ConvertTo-Json -InputObject $change.After -Depth 12 }
    $script:DatCompareDetail.Text = "BASELINE`r`n$before`r`n`r`nCURRENT`r`n$after"
}

function Update-DatCompareView {
    $script:DatCompareGrid.Rows.Clear()
    $script:DatCompareDetail.Clear()
    if ($null -eq $script:DatCompareResult) { return }
    $kind = $script:DatCompareFilter.SelectedItem
    $all = $script:DatCompareResult.Changes
    $visible = @($all | Where-Object { $kind -eq 'All' -or $_.Change -eq $kind })
    foreach ($change in $visible) {
        $index = $script:DatCompareGrid.Rows.Add([string]$change.Check, [string]$change.Change)
        $script:DatCompareGrid.Rows[$index].Tag = $change
    }
    $skipped = @($all | Where-Object Change -eq 'Not compared').Count
    if (-not $all.Count) { $script:DatCompareStatus.Text = 'No changes in the compared checks.' }
    else {
        $script:DatCompareStatus.Text = "Showing $($visible.Count) of $($all.Count) findings. $skipped checks or scopes not compared."
    }
    Show-DatCompareDetails
}

$datComparePage = New-Object System.Windows.Forms.TabPage
$datComparePage.Text = 'Compare'
$datComparePage.Name = 'DatCompareTab'
$datComparePage.Padding = [System.Windows.Forms.Padding]::new(12)
$tabControl.TabPages.Add($datComparePage)

$datCompareLayout = New-Object System.Windows.Forms.TableLayoutPanel
$datCompareLayout.Dock = 'Fill'
$datCompareLayout.ColumnCount = 1
$datCompareLayout.RowCount = 7
$null = $datCompareLayout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Percent',100))
foreach ($height in @(30,36,36,36,27)) {
    $null = $datCompareLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Absolute',$height))
}
$null = $datCompareLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Percent',56))
$null = $datCompareLayout.RowStyles.Add([System.Windows.Forms.RowStyle]::new('Percent',44))
$datComparePage.Controls.Add($datCompareLayout)

$datCompareHelp = New-Object System.Windows.Forms.Label
$datCompareHelp.Dock = 'Fill'
$datCompareHelp.Text = 'Compare two snapshots from the same PC. JSON and on-screen details are private. HTML export is counts only.'
$datCompareLayout.Controls.Add($datCompareHelp,0,0)

function Add-DatComparePathRow([string]$Title, [int]$Row) {
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = 'Fill'
    $layout.Margin = [System.Windows.Forms.Padding]::new(0)
    $layout.ColumnCount = 3
    $null = $layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Absolute',77))
    $null = $layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Percent',100))
    $null = $layout.ColumnStyles.Add([System.Windows.Forms.ColumnStyle]::new('Absolute',104))
    $label = New-Object System.Windows.Forms.Label
    $label.Dock = 'Fill'
    $label.TextAlign = 'MiddleLeft'
    $label.Text = "&$Title"
    $path = New-Object System.Windows.Forms.TextBox
    $path.Dock = 'Fill'
    $path.AccessibleName = "$Title snapshot path"
    $browse = New-DatCompareButton 'Browse...' 96
    $browse.AccessibleName = "Browse for $Title snapshot"
    $browse.Tag = $path
    $browse.Add_Click({
        param($sender,$eventArgs)
        $file = Select-DatComparePath Open
        if ($file) { $sender.Tag.Text = $file }
    })
    $layout.Controls.Add($label,0,0)
    $layout.Controls.Add($path,1,0)
    $layout.Controls.Add($browse,2,0)
    $datCompareLayout.Controls.Add($layout,0,$Row)
    return $path
}
$script:DatCompareBaseline = Add-DatComparePathRow 'Baseline' 1
$script:DatCompareCurrent = Add-DatComparePathRow 'Current' 2

$datCompareActions = New-Object System.Windows.Forms.FlowLayoutPanel
$datCompareActions.Dock = 'Fill'
$datCompareActions.WrapContents = $false
$datCompareActions.Margin = [System.Windows.Forms.Padding]::new(0)
$datCompareLayout.Controls.Add($datCompareActions,0,3)
$script:DatCompareCapture = New-DatCompareButton 'Capture snapshot...' 142
$script:DatCompareRun = New-DatCompareButton 'Compare' 93
$script:DatCompareRun.Tag = 'primary'
$script:DatCompareExport = New-DatCompareButton 'Export redacted HTML...' 164
$script:DatCompareFilter = New-Object System.Windows.Forms.ComboBox
$script:DatCompareFilter.DropDownStyle = 'DropDownList'
$script:DatCompareFilter.Width = 125
$script:DatCompareFilter.AccessibleName = 'Filter findings by change'
$script:DatCompareFilter.Items.AddRange([object[]]@('All','Added','Removed','Changed','Not compared'))
$script:DatCompareFilter.SelectedIndex = 0
$datCompareActions.Controls.AddRange([System.Windows.Forms.Control[]]@(
    $script:DatCompareCapture,$script:DatCompareRun,$script:DatCompareFilter,$script:DatCompareExport))
$script:DatCompareExport.Enabled = $false
$script:DatCompareFilter.Enabled = $false
$script:DatCompareStatus = New-Object System.Windows.Forms.Label
$script:DatCompareStatus.Dock = 'Fill'
$script:DatCompareStatus.Text = 'Choose a baseline and a current snapshot.'
$datCompareLayout.Controls.Add($script:DatCompareStatus,0,4)

$script:DatCompareGrid = New-Object System.Windows.Forms.DataGridView
$script:DatCompareGrid.Dock = 'Fill'
$script:DatCompareGrid.ReadOnly = $true
$script:DatCompareGrid.AllowUserToAddRows = $false
$script:DatCompareGrid.AllowUserToDeleteRows = $false
$script:DatCompareGrid.MultiSelect = $false
$script:DatCompareGrid.RowHeadersVisible = $false
$script:DatCompareGrid.SelectionMode = 'FullRowSelect'
$script:DatCompareGrid.AutoSizeColumnsMode = 'Fill'
[void]$script:DatCompareGrid.Columns.Add('Check','Check')
[void]$script:DatCompareGrid.Columns.Add('Change','Change')
$script:DatCompareGrid.Columns['Check'].FillWeight = 72
$script:DatCompareGrid.Columns['Change'].FillWeight = 28
$datCompareLayout.Controls.Add($script:DatCompareGrid,0,5)

$script:DatCompareDetail = New-Object System.Windows.Forms.TextBox
$script:DatCompareDetail.Dock = 'Fill'
$script:DatCompareDetail.Multiline = $true
$script:DatCompareDetail.ReadOnly = $true
$script:DatCompareDetail.ScrollBars = 'Both'
$script:DatCompareDetail.WordWrap = $false
$script:DatCompareDetail.AccessibleName = 'Baseline and current values, private'
$datCompareLayout.Controls.Add($script:DatCompareDetail,0,6)

function Reset-DatCompareResult {
    $script:DatCompareResult = $null
    $script:DatCompareExport.Enabled = $false
    $script:DatCompareFilter.Enabled = $false
    $script:DatCompareFilter.SelectedIndex = 0
    $script:DatCompareStatus.Text = 'Choose both snapshots, then click Compare.'
    Update-DatCompareView
}

$script:DatCompareBaseline.Add_TextChanged({ Reset-DatCompareResult })
$script:DatCompareCurrent.Add_TextChanged({ Reset-DatCompareResult })
$script:DatCompareGrid.Add_SelectionChanged({ Show-DatCompareDetails })
$script:DatCompareFilter.Add_SelectedIndexChanged({ Update-DatCompareView })
$script:DatCompareCapture.Add_Click({
    $path = Select-DatComparePath Json
    if (-not $path) { return }
    $form.UseWaitCursor = $true
    try {
        $snapshot = & $script:DatCompareEntry -Audit -SnapshotPath $path -Section @(
            'InstalledSoftware','Defender','Firewall','TcpListeners','UdpBindings','StartupRegistry','ScheduledTasks','LocalAdministrators')
        if (-not $script:DatCompareBaseline.Text.Trim()) { $script:DatCompareBaseline.Text = $path }
        else { $script:DatCompareCurrent.Text = $path }
        $unavailable = @($snapshot.Checks | Where-Object Status -eq 'Not checked').Count
        $script:DatCompareStatus.Text = "Private snapshot saved. $unavailable checks unavailable."
    } catch {
        $script:DatCompareStatus.Text = "Snapshot not saved: $($_.Exception.Message)"
    } finally { $form.UseWaitCursor = $false }
})
$script:DatCompareRun.Add_Click({
    Reset-DatCompareResult
    $baseline = $script:DatCompareBaseline.Text.Trim()
    $current = $script:DatCompareCurrent.Text.Trim()
    if (-not $baseline -or -not $current) { return }
    try {
        $script:DatCompareResult = & $script:DatCompareHelper -Baseline $baseline -Current $current
        $script:DatCompareFilter.Enabled = $true
        $script:DatCompareExport.Enabled = $true
        Update-DatCompareView
    } catch {
        Reset-DatCompareResult
        $script:DatCompareStatus.Text = "Could not compare: $($_.Exception.Message)"
    }
})
$script:DatCompareExport.Add_Click({
    if ($null -eq $script:DatCompareResult) { return }
    $path = Select-DatComparePath Html
    if (-not $path) { return }
    try {
        & $script:DatCompareHelper -Result $script:DatCompareResult -HtmlPath $path
        $script:DatCompareStatus.Text = 'Redacted HTML saved. It includes all findings, regardless of the current filter.'
    } catch {
        $script:DatCompareStatus.Text = "Report not saved: $($_.Exception.Message)"
    }
})
