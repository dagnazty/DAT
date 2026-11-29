param([switch]$Live)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$entry = Join-Path $root 'dat_main.ps1'
$previousComputer = $env:COMPUTERNAME
$env:COMPUTERNAME = 'SECRET-COMPUTER'
$previousOS = $env:OS
$dir = Join-Path ([IO.Path]::GetTempPath()) ('dat-tests-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $dir)
$count = 0
function Assert($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
    $script:count++
}
function Assert-Throws([scriptblock]$Action, [string]$Pattern) {
    try { & $Action | Out-Null } catch { Assert ($_.Exception.Message -like $Pattern) ('Unexpected error: ' + $_); return }
    throw "Expected error matching $Pattern"
}
# Parse the entry points and providers of this feature, without gating it on
# the legacy demos and standalone scripts that it neither loads nor changes.
$featureScripts = @($entry, $PSCommandPath,
    (Join-Path $root 'Audit/Invoke-DatAudit.ps1'),
    (Join-Path $root 'Functions/Get-SystemInformation.ps1'),
    (Join-Path $root 'Functions/Get-InstalledSoftware.ps1'))
$featureScripts += @(Get-ChildItem (Join-Path $root 'Functions/SelectiveAudit') -Filter '*.ps1' | Select-Object -ExpandProperty FullName)
$featureScripts | ForEach-Object {
    $tokens = $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_,[ref]$tokens,[ref]$errors)
    Assert (-not $errors) "Parse failure in $_ : $errors"
}
try {
    $env:OS = 'Windows_NT'
    $global:DatTestCimCalls = [Collections.Generic.List[string]]::new()
    function Get-CimInstance($ClassName) {
        $global:DatTestCimCalls.Add($ClassName)
        if ($ClassName -ne 'Win32_Processor') { throw 'Unexpected collector' }
        [pscustomobject]@{Name='Test CPU';NumberOfCores=4;MaxClockSpeed=1234}
    }
    function Get-MpComputerStatus { Write-Error 'SECRET-DEFENDER-ERROR' }
    function Get-NetFirewallProfile([string]$PolicyStore) {
        if ($PolicyStore -ne 'PersistentStore') { throw 'Wrong firewall policy store' }
        [pscustomobject]@{Name='Public';Enabled=$true}
    }
    function Get-NetTCPConnection {
        [pscustomobject]@{ State='Listen';LocalAddress='0.0.0.0';LocalPort=80;OwningProcess=55 }
        [pscustomobject]@{ State='Established';LocalAddress='10.200.30.40';LocalPort=81;OwningProcess=55 }
    }
    function Get-NetUDPEndpoint { [pscustomobject]@{LocalAddress='::';LocalPort=53;OwningProcess=99999} }
    function Get-Process { [pscustomobject]@{Id=55;ProcessName='SECRET-PROCESS'} }

    Push-Location $dir
    try {
        # Enter and leave the new submenu through the unchanged Mayhem entry point.
        $global:DatMenuReads = 0
        function Read-Host {
            $global:DatMenuReads++
            if ($global:DatMenuReads -gt 3) { throw 'Unexpected extra menu prompt' }
            if ($global:DatMenuReads -eq 1) { return '25' }
            return 'Q'
        }
        function Clear-Host {}
        try {
            & $entry *> $null
            Assert ($global:DatMenuReads -eq 3) 'Mayhem menu did not open and return from selective audit'
        } finally {
            Remove-Item Function:Read-Host,Function:Clear-Host
            Remove-Variable DatMenuReads -Scope Global
        }

        $audit = & $entry -Audit -Section CPUInfo
        Assert ($audit.Checks.Count -eq 1 -and $audit.Checks[0].Rows[0].Name -eq 'Test CPU') 'Quick CPU result'
        Assert ($global:DatTestCimCalls.Count -eq 1 -and $global:DatTestCimCalls[0] -eq 'Win32_Processor') 'Quick CPU ran unrelated providers'
        $audit = & $entry -Audit -Section Defender,Firewall,TcpListeners,UdpBindings -SnapshotPath 'baseline.json'
        Assert (($audit.Checks | Where-Object Id -eq Defender).Status -eq 'Not checked') 'Provider error looked successful'
        $firewall = $audit.Checks | Where-Object Id -eq Firewall
        Assert ($firewall.Rows[0].Enabled) 'Local firewall profiles were not collected from PersistentStore'
        Assert ($firewall.Label -match 'PersistentStore') 'Firewall result did not label its policy store'
        $tcp = ($audit.Checks | Where-Object Id -eq TcpListeners).Rows
        Assert ($tcp.Count -eq 1 -and $tcp[0].ProcessName -eq 'SECRET-PROCESS') 'TCP filtering or owner lookup'
        $udp = ($audit.Checks | Where-Object Id -eq UdpBindings).Rows
        Assert ($udp[0].Port -eq 53 -and $null -eq $udp[0].ProcessName) 'UDP or unknown process handling'
        Assert-Throws { & $entry -Audit -Section BadSection } '*Unknown DAT section*'
        Assert-Throws { & $entry -Audit -Section CPUInfo -SnapshotPath 'baseline.json' } '*exist*'

        $after = Get-Content -Raw -LiteralPath baseline.json | ConvertFrom-Json
        ($after.Checks | Where-Object Id -eq Firewall).Rows[0].Enabled = $false
        ($after.Checks | Where-Object Id -eq TcpListeners).Rows[0].ProcessId = 56
        ($after.Checks | Where-Object Id -eq UdpBindings).Rows[0].Port = 123
        $after.Checks += [pscustomobject]@{Id='StartupRegistry';Status='Collected';Rows=@([pscustomobject]@{Name='<script>SECRET-INJECTION</script>'})}
        $after | ConvertTo-Json -Depth 12 | Set-Content -Encoding UTF8 -LiteralPath current.json
        $diff = @(& $entry -Baseline baseline.json -Current current.json -HtmlPath raw.html)
        Assert (@($diff | Where-Object {$_.Check -match 'Firewall' -and $_.Change -eq 'Changed'}).Count -eq 1) 'Firewall change missing'
        Assert (@($diff | Where-Object Check -like '*TCP*').Count -eq 0) 'Volatile PID triggered a diff'
        Assert (@($diff | Where-Object Check -like '*UDP*').Count -eq 2) 'UDP addition/removal missing'
        Assert (@($diff | Where-Object {$_.Check -match 'Defender' -and $_.Change -eq 'Not compared'}).Count -eq 1) 'Provider error compared as a valid result'
        Assert (@($diff | Where-Object {$_.Check -match 'Startup' -and $_.Change -eq 'Not compared'}).Count -eq 1) 'Missing section compared as empty'
        $raw = Get-Content -Raw raw.html
        # Windows PowerShell may JSON-escape angle brackets before HTML encoding.
        $decoded = [System.Net.WebUtility]::HtmlDecode($raw) -replace '\\u003c','<' -replace '\\u003e','>'
        Assert ($raw -notmatch '<script>' -and $decoded -match '<script>SECRET-INJECTION</script>') 'HTML output not encoded'
        $share = & $entry -Baseline baseline.json -Current current.json -HtmlPath share.html -Redacted
        Assert (((Get-Content -Raw share.html) + ($share | Out-String)) -notmatch 'SECRET-|0\.0\.0\.0') 'Redacted report leaked raw values'
        $inventoryBefore = Get-Content -Raw baseline.json | ConvertFrom-Json
        $inventoryAfter = Get-Content -Raw baseline.json | ConvertFrom-Json
        $inventoryBefore.AccountScope = 'a' * 64
        $inventoryAfter.AccountScope = 'a' * 64
        $inventoryBefore.Checks += [pscustomobject]@{Id='InstalledSoftware';Status='Collected';Rows=@(
            [pscustomobject]@{Scope='Machine';View='Native';Entry='app-1';Name='App';Version='1'}
        )}
        $inventoryAfter.Checks += [pscustomobject]@{Id='InstalledSoftware';Status='Collected';Rows=@(
            [pscustomobject]@{Scope='Machine';View='Native';Entry='app-1';Name='App';Version='2'},
            [pscustomobject]@{Scope='Machine';View='32-bit';Entry='app-1';Name='App';Version='1'}
        )}
        $inventoryBefore.Checks += [pscustomobject]@{Id='StartupRegistry';Status='Collected';Rows=@()}
        $inventoryAfter.Checks += [pscustomobject]@{Id='StartupRegistry';Status='Collected';Rows=@(
            [pscustomobject]@{Location='HKCU:\Software';Name='Fixture';Command='example.exe'}
        )}
        $inventoryBefore.Checks += [pscustomobject]@{Id='ScheduledTasks';Status='Collected';Rows=@(
            [pscustomobject]@{Path='root';Name='Fixture';Enabled=$true;Actions=@([pscustomobject]@{Execute='first.exe'})}
        )}
        $inventoryAfter.Checks += [pscustomobject]@{Id='ScheduledTasks';Status='Collected';Rows=@(
            [pscustomobject]@{Path='root';Name='Fixture';Enabled=$true;Actions=@([pscustomobject]@{Execute='second.exe'})}
        )}
        $inventoryBefore | ConvertTo-Json -Depth 12 | Set-Content inventory-before.json
        $inventoryAfter | ConvertTo-Json -Depth 12 | Set-Content inventory-after.json
        $delta = @(& $entry -Baseline inventory-before.json -Current inventory-after.json)
        Assert (@($delta | Where-Object {$_.Check -eq 'Installed software' -and $_.Change -eq 'Changed'}).Count -eq 1) 'Version update not classified as changed'
        Assert (@($delta | Where-Object {$_.Check -eq 'Installed software' -and $_.Change -eq 'Added'}).Count -eq 1) 'Different uninstall view conflated'
        Assert (@($delta | Where-Object {$_.Check -like 'Startup*' -and $_.Change -eq 'Added'}).Count -eq 1) 'Startup addition missing'
        Assert (@($delta | Where-Object {$_.Check -eq 'Scheduled tasks' -and $_.Change -eq 'Changed'}).Count -eq 1) 'Changed task action missing'
        $unicodeApp = 'Caf' + [char]0x00E9
        ($inventoryAfter.Checks | Where-Object Id -eq 'InstalledSoftware').Rows[0].Name = $unicodeApp
        [IO.File]::WriteAllText((Join-Path $dir 'unicode.json'), ($inventoryAfter | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
        $unicodeDelta = & $entry -Baseline inventory-before.json -Current unicode.json
        Assert (@($unicodeDelta | Where-Object {$_.After.Name -ceq $unicodeApp}).Count -eq 1) 'UTF-8 snapshot changed a non-ASCII software name'
        $inventoryAfter.AccountScope = 'b' * 64
        ($inventoryAfter.Checks | Where-Object Id -eq Firewall).Rows[0].Enabled = $false
        ($inventoryAfter.Checks | Where-Object Id -eq 'InstalledSoftware').Rows += [pscustomobject]@{
            Scope='Current user';View='Native';Entry='different-account';Name='SECRET-OTHER-ACCOUNT';Version='1'
        }
        $inventoryAfter | ConvertTo-Json -Depth 12 | Set-Content another-account.json
        $accountDelta = @(& $entry -Baseline inventory-before.json -Current another-account.json)
        Assert (@($accountDelta | Where-Object {$_.Check -like '*(current user)'}).Count -eq 2) 'Incomparable account scopes not identified'
        Assert (@($accountDelta | Where-Object {$_.Check -like 'Startup*' -and $_.Change -eq 'Added'}).Count -eq 0) 'False user startup addition'
        Assert (($accountDelta | ConvertTo-Json -Depth 12) -notmatch 'SECRET-OTHER-ACCOUNT') 'False user software addition'
        Assert (@($accountDelta | Where-Object {$_.Check -eq 'Installed software' -and $_.Change -eq 'Changed'}).Count -eq 1) 'Machine software change lost'
        Assert (@($accountDelta | Where-Object {$_.Check -like '*Firewall*' -and $_.Change -eq 'Changed'}).Count -eq 1) 'Firewall change lost'
        & $entry -Baseline inventory-before.json -Current another-account.json -HtmlPath account-share.html -Redacted | Out-Null
        Assert ((Get-Content -Raw account-share.html) -notmatch ('SECRET-OTHER-ACCOUNT|' + ('a' * 64) + '|' + ('b' * 64))) 'Account data leaked into share output'
        $inventoryAfter.PSObject.Properties.Remove('AccountScope')
        $inventoryAfter | ConvertTo-Json -Depth 12 | Set-Content no-account.json
        $legacyDelta = @(& $entry -Baseline inventory-before.json -Current no-account.json)
        Assert (@($legacyDelta | Where-Object {$_.Check -like '*(current user)'}).Count -eq 2) 'Legacy account scope was not skipped'
        $after.Computer = 'different-host'
        $after | ConvertTo-Json -Depth 12 | Set-Content -Encoding UTF8 -LiteralPath wrong-host.json
        Assert-Throws { & $entry -Baseline baseline.json -Current wrong-host.json } '*same Windows computer*'
        $after.Checks += $after.Checks[0]
        $after | ConvertTo-Json -Depth 12 | Set-Content -Encoding UTF8 -LiteralPath duplicate.json
        Assert-Throws { & $entry -Baseline baseline.json -Current duplicate.json } '*Invalid check*'
    } finally { Pop-Location }
    if ($Live) {
        foreach ($name in 'Get-CimInstance','Get-NetTCPConnection','Get-NetUDPEndpoint','Get-Process','Get-MpComputerStatus','Get-NetFirewallProfile') {
            Remove-Item "Function:$name"
        }
        $audit = & $entry -Audit -Section CPUInfo,InstalledSoftware,TcpListeners,UdpBindings,StartupRegistry,ScheduledTasks
        Assert ($audit.Checks.Count -eq 6) 'Windows collector smoke test returned incomplete reports'
        foreach ($check in $audit.Checks) {
            Assert ($check.Status -eq 'Collected') "Live Windows check $($check.Id) failed: $($check.Note)"
        }
        Assert (($audit.Checks | Where-Object Id -eq CPUInfo).Rows.Count -gt 0) 'No Windows CPU recorded'
        Assert ($audit.AccountScope -cmatch '^[0-9a-f]{64}$') 'Live account fingerprint was unavailable'
    }
} finally {
    $env:OS = $previousOS
    $env:COMPUTERNAME = $previousComputer
    Remove-Variable DatTestCimCalls -Scope Global -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $dir -Recurse -Force
}
Write-Host "$count DAT checks passed."
