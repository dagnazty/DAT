# Menu order is stable; multiple independent providers can share one menu item.
$script:DatChecks = @(
    @{ Number=1; Id='OSInfo'; Label='Operating system'; Run={ Get-DatSystemInfo OSInfo } }
    @{ Number=2; Id='CPUInfo'; Label='CPU'; Run={ Get-DatSystemInfo CPUInfo } }
    @{ Number=3; Id='MemoryInfo'; Label='Memory'; Run={ Get-DatSystemInfo MemoryInfo } }
    @{ Number=4; Id='DiskInfo'; Label='Disks'; Run={ Get-DatSystemInfo DiskInfo } }
    @{ Number=5; Id='NetworkInfo'; Label='Network configuration'; Run={ Get-DatSystemInfo NetworkInfo } }
    @{ Number=6; Id='UserAccounts'; Label='Local users'; Run={ Get-DatSystemInfo UserAccounts } }
    @{ Number=7; Id='SystemServices'; Label='Running services'; Run={ Get-DatSystemInfo SystemServices } }
    @{ Number=8; Id='InstalledSoftware'; Label='Installed software'; Run={ Get-InstalledSoftware }; Diff=@('Scope','View','Entry') }
    @{ Number=9; Id='HardwareInventory'; Label='Hardware'; Run={ Get-HardwareInventory } }
    @{ Number=10; Id='SoftwareLicensing'; Label='Licensing'; Run={ Get-SoftwareLicensing } }
    @{ Number=11; Id='EventLogSummary'; Label='Event log warnings and errors'; Run={ Get-EventLogSummary } }
    @{ Number=12; Id='Defender'; Label='Microsoft Defender'; Run={ Get-DatDefender }; Diff=@() }
    @{ Number=12; Id='Firewall'; Label='Local Windows Firewall profile settings (PersistentStore)'; Run={ Get-DatFirewall }; Diff=@('Name') }
    @{ Number=13; Id='PerformanceMetrics'; Label='Performance'; Run={ Get-PerformanceMetrics } }
    @{ Number=14; Id='SystemUptime'; Label='Uptime'; Run={ Get-SystemUptime | Select-Object TotalHours } }
    @{ Number=15; Id='RunningProcesses'; Label='Running processes'; Run={ Get-RunningProcesses } }
    @{ Number=16; Id='WindowsUpdateHistory'; Label='Installed Windows hotfixes'; Run={ Get-WindowsUpdateHistory } }
    @{ Number=17; Id='DriversInformation'; Label='Drivers'; Run={ Get-DriversInformation } }
    @{ Number=18; Id='BackupStatus'; Label='Windows Server Backup'; Run={ Get-BackupStatus } }
    @{ Number=19; Id='TcpListeners'; Label='Listening TCP endpoints'; Run={ Get-DatBoundEndpoints TCP }; Diff=@('Address','Port','ProcessName') }
    @{ Number=19; Id='UdpBindings'; Label='Bound UDP endpoints'; Run={ Get-DatBoundEndpoints UDP }; Diff=@('Address','Port','ProcessName') }
    @{ Number=20; Id='UserGroups'; Label='Local group membership'; Run={ Get-UserGroupMemberships } }
    @{ Number=20; Id='LocalAdministrators'; Label='Direct local Administrators members'; Run={ Get-DatLocalAdministrators }; Diff=@('Sid'); OptionalDiff=$true }
    @{ Number=21; Id='StartupRegistry'; Label='Startup registry entries'; Run={ Get-DatStartupRegistry }; Diff=@('Location','Name') }
    @{ Number=21; Id='ScheduledTasks'; Label='Scheduled tasks'; Run={ Get-DatScheduledTasks }; Diff=@('Path','Name') }
    @{ Number=22; Id='DiskHealth'; Label='Disk health'; Run={ Get-DiskHealth } }
)

function Invoke-DatCheck {
    param($Definition)
    $ErrorActionPreference = 'Stop'
    try {
        $rows = @(& $Definition.Run)
        [pscustomobject]@{ Id=$Definition.Id; Label=$Definition.Label; Status='Collected'; Note=$null; Rows=$rows }
    } catch {
        [pscustomobject]@{ Id=$Definition.Id; Label=$Definition.Label; Status='Not checked'; Note=$_.Exception.Message; Rows=@() }
    }
}

function Get-DatAccountScope {
    try {
        $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        try { $sid = $identity.User.Value } finally { $identity.Dispose() }
        if (-not $sid) { return }
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try {
            $inputBytes = [Text.Encoding]::UTF8.GetBytes($env:COMPUTERNAME.ToUpperInvariant() + ':' + $sid)
            [BitConverter]::ToString($sha.ComputeHash($inputBytes)).Replace('-', '').ToLowerInvariant()
        } finally { $sha.Dispose() }
    } catch {
        # A missing account marker is handled conservatively by the comparator.
        return
    }
}

function Invoke-DatAudit {
    param([string[]]$Section)
    foreach ($name in $Section) {
        if ($name -notin $script:DatChecks.Id) { throw "Unknown DAT section: $name" }
    }
    $definitions = $script:DatChecks | Where-Object { -not $Section -or $_.Id -in $Section }
    [pscustomobject]@{
        SchemaVersion=1; Computer=$env:COMPUTERNAME; CapturedUtc=[DateTime]::UtcNow.ToString('o')
        AccountScope=Get-DatAccountScope
        Checks=@($definitions | ForEach-Object { Invoke-DatCheck $_ })
    }
}

function Read-DatSnapshot {
    param([string]$Path)
    $snapshot = Get-Content -Raw -Encoding UTF8 -LiteralPath $Path -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    if ($snapshot.SchemaVersion -ne 1 -or $snapshot.Checks -isnot [array] -or
        [string]::IsNullOrWhiteSpace($snapshot.Computer) -or -not $snapshot.CapturedUtc) {
        throw "Invalid or unsupported DAT snapshot: $Path"
    }
    $seen = @{}
    foreach ($check in $snapshot.Checks) {
        if (-not $check.Id -or $seen.ContainsKey($check.Id) -or $check.Status -notin @('Collected','Not checked') -or
            $check.Rows -isnot [array] -or ($check.Status -eq 'Not checked' -and $check.Rows.Count)) {
            throw "Invalid check in DAT snapshot: $Path"
        }
        $seen[$check.Id] = $true
    }
    $snapshot
}

function Get-DatRowGroups {
    param($Rows, [string[]]$Fields)
    $groups = [System.Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($row in $Rows) {
        $values = @(foreach ($field in $Fields) { $row.$field })
        # Keep null slots: null, missing and empty process identities are not useful names.
        $key = ConvertTo-Json -InputObject $values -Compress -Depth 8
        if (-not $groups.ContainsKey($key)) { $groups[$key] = [System.Collections.Generic.List[object]]::new() }
        $groups[$key].Add($row)
    }
    return ,$groups
}

function Get-DatDiffSignature {
    param($Row, [string]$Id)
    if ($Id -in 'TcpListeners','UdpBindings') {
        # Process IDs are volatile across boots and app restarts.
        $Row = $Row | Select-Object Protocol,Address,Port,ProcessName
    }
    ConvertTo-Json -InputObject $Row -Depth 12 -Compress
}

function Compare-DatSnapshots {
    param($Before, $After, [string[]]$Section)
    if ($Before.Computer -ne $After.Computer) { throw 'Snapshots must be from the same Windows computer.' }
    $sameAccount = $Before.AccountScope -is [string] -and $Before.AccountScope -cmatch '^[0-9a-f]{64}$' -and
        $Before.AccountScope -ceq $After.AccountScope
    foreach ($def in $script:DatChecks | Where-Object { $_.ContainsKey('Diff') }) {
        $old = $Before.Checks | Where-Object Id -eq $def.Id
        $new = $After.Checks | Where-Object Id -eq $def.Id
        if ($Section -and $def.Id -notin $Section) { continue }
        if (-not $Section -and $def.OptionalDiff -and -not $old -and -not $new) { continue }
        if ($old.Status -ne 'Collected' -or $new.Status -ne 'Collected') {
            [pscustomobject]@{ Check=$def.Label; Change='Not compared'; Before=$null; After=$null }
            continue
        }
        $oldRows = $old.Rows
        $newRows = $new.Rows
        if (-not $sameAccount -and $def.Id -in 'InstalledSoftware','StartupRegistry') {
            [pscustomobject]@{ Check="$($def.Label) (current user)"; Change='Not compared'; Before=$null; After=$null }
            if ($def.Id -eq 'InstalledSoftware') {
                $oldRows = @($oldRows | Where-Object Scope -eq 'Machine')
                $newRows = @($newRows | Where-Object Scope -eq 'Machine')
            } else {
                $oldRows = @($oldRows | Where-Object Location -like 'HKLM:*')
                $newRows = @($newRows | Where-Object Location -like 'HKLM:*')
            }
        }
        $left = Get-DatRowGroups $oldRows $def.Diff
        $right = Get-DatRowGroups $newRows $def.Diff
        $keys = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $keys.UnionWith($left.Keys); $keys.UnionWith($right.Keys)
        foreach ($key in ($keys | Sort-Object -CaseSensitive)) {
            $removed = [System.Collections.Generic.List[object]]::new()
            $added = [System.Collections.Generic.List[object]]::new()
            if ($left.ContainsKey($key)) { foreach ($row in $left[$key]) { $removed.Add($row) } }
            if ($right.ContainsKey($key)) { foreach ($row in $right[$key]) { $added.Add($row) } }
            for ($i = $removed.Count - 1; $i -ge 0; $i--) {
                $signature = Get-DatDiffSignature $removed[$i] $def.Id
                for ($k = 0; $k -lt $added.Count; $k++) {
                    if ($signature -ceq (Get-DatDiffSignature $added[$k] $def.Id)) {
                        $removed.RemoveAt($i); $added.RemoveAt($k); break
                    }
                }
            }
            # Only pair when the changed identity is unambiguous.
            if ($removed.Count -eq 1 -and $added.Count -eq 1) {
                [pscustomobject]@{ Check=$def.Label; Change='Changed'; Before=$removed[0]; After=$added[0] }
            } else {
                foreach ($row in $removed) { [pscustomobject]@{ Check=$def.Label; Change='Removed'; Before=$row; After=$null } }
                foreach ($row in $added) { [pscustomobject]@{ Check=$def.Label; Change='Added'; Before=$null; After=$row } }
            }
        }
    }
}

function Write-DatReport {
    param($Snapshot, [object[]]$Changes, [string]$Path, [switch]$Redacted, [switch]$Comparison)
    $sb = [System.Text.StringBuilder]::new()
    function Add-Text([string]$Tag, [string]$Text) {
        [void]$sb.AppendLine("<$Tag>$([System.Net.WebUtility]::HtmlEncode($Text))</$Tag>")
    }
    [void]$sb.AppendLine('<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>DAT audit</title><style>body{font:16px system-ui;max-width:68rem;margin:2rem auto;padding:0 1rem}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#f1f4f8;padding:1rem}</style><main>')
    Add-Text h1 'DAT Windows audit'
    if ($Redacted) { Add-Text p 'Redacted share copy: identifiers, raw findings and error details omitted.' }
    else { Add-Text p "$($Snapshot.Computer) | captured $($Snapshot.CapturedUtc)" }
    if ($Comparison) {
        Add-Text h2 'What changed'
        if (-not $Changes.Count) { Add-Text p 'No changes in the compared checks.' }
        if ($Redacted) {
            foreach ($group in $Changes | Group-Object Check,Change) {
                Add-Text p "$($group.Name): $($group.Count)"
            }
        } else {
            foreach ($change in $Changes) {
                Add-Text h3 "$($change.Check): $($change.Change)"
                if ($change.Before) { Add-Text pre ('Before: ' + (ConvertTo-Json -InputObject $change.Before -Depth 12 -Compress)) }
                if ($change.After) { Add-Text pre ('After: ' + (ConvertTo-Json -InputObject $change.After -Depth 12 -Compress)) }
            }
        }
    }
    Add-Text h2 'Checks'
    # Render only known section labels so imported snapshots cannot inject identifiers into a share copy.
    foreach ($check in $Snapshot.Checks) {
        $def = $script:DatChecks | Where-Object Id -eq $check.Id
        if (-not $def) { continue }
        Add-Text h3 "$($def.Label): $($check.Status)"
        Add-Text p "$(@($check.Rows).Count) records"
        if (-not $Redacted) {
            if ($check.Note) { Add-Text p $check.Note }
            if ($check.Rows.Count) { Add-Text pre (ConvertTo-Json -InputObject $check.Rows -Depth 12) }
        }
    }
    [void]$sb.AppendLine('</main></html>')
    Write-DatFile $Path $sb.ToString()
}

function Write-DatFile {
    param([string]$Path,[string]$Content)
    # Resolve paths relative to PowerShell's current location, not the process working directory.
    $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $stream = [IO.File]::Open($resolved,[IO.FileMode]::CreateNew)
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Content)
        $stream.Write($bytes,0,$bytes.Length)
    } finally { $stream.Dispose() }
}
