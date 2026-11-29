function Get-InstalledSoftware {
    # The uninstall registry is read-only here and does not invoke Windows Installer.
    $roots = @(
        @{ Path = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall'; Scope = 'Machine'; View = 'Native' }
        @{ Path = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'; Scope = 'Machine'; View = '32-bit' }
        @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall'; Scope = 'Current user'; View = 'Native' }
    )
    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root.Path)) { continue }
        foreach ($key in Get-ChildItem -LiteralPath $root.Path) {
            $app = Get-ItemProperty -LiteralPath $key.PSPath
            if ($app.DisplayName) {
                [pscustomobject]@{
                    Scope = $root.Scope; View = $root.View; Entry = $key.PSChildName
                    Name = $app.DisplayName; Version = $app.DisplayVersion; Publisher = $app.Publisher
                }
            }
        }
    }
}

function Get-DatSystemInfo {
    param([string]$Section)
    switch ($Section) {
        OSInfo { Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture, InstallDate }
        CPUInfo { Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, MaxClockSpeed }
        MemoryInfo { [pscustomobject]@{ TotalBytes = (Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum).Sum } }
        DiskInfo { Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Select-Object DeviceID, VolumeName, Size, FreeSpace }
        NetworkInfo { Get-CimInstance Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=True' | Select-Object Description, IPAddress, IPSubnet, DefaultIPGateway }
        UserAccounts { Get-CimInstance Win32_UserAccount -Filter 'LocalAccount=True' | Select-Object Name, Domain, Disabled, PasswordRequired }
        SystemServices { Get-Service | Where-Object Status -eq Running | Select-Object Name, DisplayName, Status }
        InstalledSoftware { Get-InstalledSoftware }
        default { throw "Unknown system section: $Section" }
    }
}
