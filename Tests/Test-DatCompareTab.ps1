param([switch]$WinForms)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$helper = Join-Path $root 'Audit/Invoke-DatGuiComparison.ps1'
$tab = Join-Path $root 'Gui/CompareTab.ps1'
$temp = Join-Path ([IO.Path]::GetTempPath()) ('dat-compare-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $temp)
$count = 0
function Assert($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
    $script:count++
}
function Assert-Throws([scriptblock]$Action, [string]$Message) {
    try { & $Action | Out-Null } catch { Assert ($_.Exception.Message -like "*$Message*") "Unexpected failure: $_"; return }
    throw "Expected failure: $Message"
}
function Write-Fixture($Path, $Computer, $Enabled, $UdpAddress, $Port) {
    $data = [ordered]@{SchemaVersion=1;Computer=$Computer;CapturedUtc='2026-11-29T00:00:00Z';AccountScope=('a' * 64);Checks=@(
        @{Id='Firewall'; Status='Collected'; Rows=@(@{Name='Public';Enabled=$Enabled})},
        @{Id='UdpBindings'; Status='Collected'; Rows=@(@{Protocol='UDP';Address=$UdpAddress;Port=$Port;ProcessName='SECRET-PROCESS'})},
        @{Id='Defender'; Status='Not checked'; Note='SECRET-PROVIDER'; Rows=@()}
    )}
    $data | ConvertTo-Json -Depth 9 | Set-Content -Encoding UTF8 -LiteralPath $Path
}
try {
    foreach ($path in @($helper,$tab,(Join-Path $root 'DAT_GUI_Advanced.ps1'))) {
        $tokens = $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
        Assert (-not $errors) "Parse error: $errors"
    }
    $baseline = Join-Path $temp 'baseline-private.json'
    $current = Join-Path $temp 'current-private.json'
    $other = Join-Path $temp 'other.json'
    $html = Join-Path $temp 'shared.html'
    Write-Fixture $baseline 'SECRET-COMPUTER' $true '10.200.30.40' 53
    Write-Fixture $current 'SECRET-COMPUTER' $false '10.200.30.41' 5353
    Write-Fixture $other 'other-computer' $false '10.100.30.41' 1234

    $result = & $helper -Baseline $baseline -Current $current
    Assert (@($result.Changes | Where-Object Change -eq 'Changed').Count -eq 1) 'Expected one changed setting'
    Assert (@($result.Changes | Where-Object Change -eq 'Added').Count -eq 1) 'Expected one added endpoint'
    Assert (@($result.Changes | Where-Object Change -eq 'Removed').Count -eq 1) 'Expected one removed endpoint'
    Assert (@($result.Changes | Where-Object Change -eq 'Not compared').Count -ge 1) 'Unavailable checks not surfaced'
    Assert-Throws { & $helper -Baseline $baseline -Current $baseline } 'two different'
    Assert-Throws { & $helper -Baseline $baseline -Current $other } 'same Windows computer'

    # Ensure export uses the displayed result, not files silently replaced after comparison.
    Write-Fixture $current 'different-computer' $true '10.1.1.1' 21
    & $helper -Result $result -HtmlPath $html
    $report = Get-Content -Raw -LiteralPath $html
    Assert ($report -match 'UDP endpoints, Added: 1' -and $report -match 'Not compared') 'Counts not exported'
    Assert ($report -notmatch ('SECRET-|10\.200\.30|baseline-private|current-private|' + ('a' * 64))) 'Redacted report exposed private details'
    Assert-Throws { & $helper -Result $result -HtmlPath $html } 'already exists'
    Write-Fixture $current 'SECRET-COMPUTER' $false '10.200.30.41' 5353

    if ($WinForms) {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $form = New-Object System.Windows.Forms.Form
        $form.Size = [System.Drawing.Size]::new(960,640)
        $tabControl = New-Object System.Windows.Forms.TabControl
        $tabControl.Dock = 'Fill'
        $form.Controls.Add($tabControl)
        try {
            . $tab
            $captureFile = Join-Path $temp 'captured.json'
            $winHtml = Join-Path $temp 'winforms.html'
            function Select-DatComparePath([string]$Mode) {
                if ($Mode -eq 'Json') { $captureFile }
                elseif ($Mode -eq 'Html') { $winHtml }
                else { $baseline }
            }
            $form.Show()
            [System.Windows.Forms.Application]::DoEvents()
            Assert ($tabControl.SelectedTab.Name -eq 'DatCompareTab') 'Compare tab was not shown'
            $script:DatCompareCapture.PerformClick()
            Assert ((Test-Path -LiteralPath $captureFile) -and $script:DatCompareBaseline.Text -eq $captureFile) $script:DatCompareStatus.Text
            $contents = Get-Content -Raw -Encoding UTF8 -LiteralPath $captureFile | ConvertFrom-Json
            Assert ($contents.Checks.Count -eq 7) 'GUI capture did not select exactly the comparable checks'
            $script:DatCompareBaseline.Text = $baseline
            $script:DatCompareCurrent.Text = $current
            $script:DatCompareRun.PerformClick()
            Assert ($script:DatCompareExport.Enabled -and $script:DatCompareGrid.Rows.Count -eq $result.Changes.Count) $script:DatCompareStatus.Text
            $script:DatCompareFilter.SelectedItem = 'Added'
            Assert ($script:DatCompareGrid.Rows.Count -eq 1) 'Added filter expected one row'
            $script:DatCompareGrid.CurrentCell = $script:DatCompareGrid.Rows[0].Cells[0]
            Assert ($script:DatCompareDetail.Text -match 'SECRET-PROCESS') 'Missing private detail for selected change'
            $script:DatCompareExport.PerformClick()
            Assert (Test-Path -LiteralPath $winHtml) $script:DatCompareStatus.Text
            $winReport = Get-Content -Raw -LiteralPath $winHtml
            Assert ($winReport -eq $report) 'GUI export was not the same fully redacted report'
            $script:DatCompareCurrent.Text = $other
            Assert (-not $script:DatCompareExport.Enabled -and $script:DatCompareGrid.Rows.Count -eq 0) 'Stale result survived changing input'
            $script:DatCompareRun.PerformClick()
            Assert (-not $script:DatCompareExport.Enabled -and $script:DatCompareStatus.Text -match 'same Windows computer') 'GUI did not reject another host'
        } finally { $form.Dispose() }
    }
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force
}
Write-Host "$count Compare checks passed."
