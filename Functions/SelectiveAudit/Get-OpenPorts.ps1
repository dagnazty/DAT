function Get-DatBoundEndpoints {
    param([ValidateSet('TCP','UDP')][string]$Protocol)
    $endpoints = @(
        if ($Protocol -eq 'TCP') {
            # Enumerate then filter so an empty listener set is not a provider error.
            Get-NetTCPConnection | Where-Object State -eq Listen
        } else { Get-NetUDPEndpoint }
    )
    $names = @{}
    Get-Process | ForEach-Object { $names[[int]$_.Id] = $_.ProcessName }
    foreach ($endpoint in $endpoints) {
        $owner = [int]$endpoint.OwningProcess
        [pscustomobject]@{
            Protocol = $Protocol; Address = $endpoint.LocalAddress; Port = [int]$endpoint.LocalPort
            ProcessName = $names[$owner]; ProcessId = $owner
        }
    }
}
