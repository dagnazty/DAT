function Get-SoftwareLicensing {
    Get-CimInstance SoftwareLicensingProduct | Where-Object {
        $_.PartialProductKey -and $_.Name -match '^(Windows|Office)\b'
    } | Select-Object Name, LicenseStatus
}
