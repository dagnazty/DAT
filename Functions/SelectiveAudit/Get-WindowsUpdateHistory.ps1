function Get-WindowsUpdateHistory {
    Get-HotFix | Select-Object Description, HotFixID, InstalledOn
}
