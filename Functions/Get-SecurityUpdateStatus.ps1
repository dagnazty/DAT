function Get-DatDefender {
    $status = Get-MpComputerStatus
    if ($null -eq $status) { throw 'Defender did not return a status.' }
    $status | Select-Object AMRunningMode, AMServiceEnabled, AntivirusEnabled, RealTimeProtectionEnabled, IsTamperProtected
}

function Get-DatFirewall {
    $profiles = @(Get-NetFirewallProfile -PolicyStore PersistentStore)
    if (-not $profiles.Count) { throw 'No firewall profiles returned.' }
    $profiles | Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction
}
