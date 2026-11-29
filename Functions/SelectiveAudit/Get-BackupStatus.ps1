function Get-BackupStatus {
    if (-not (Get-Command Get-WBBackupSet -ErrorAction SilentlyContinue)) {
        throw 'Windows Server Backup cmdlets are not available; third-party backups are not checked.'
    }
    Get-WBBackupSet | Select-Object VersionId, BackupTime, BackupTarget
}
