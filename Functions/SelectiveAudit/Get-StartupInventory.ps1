function Get-DatStartupRegistry {
    foreach ($hive in 'HKLM','HKCU') {
        foreach ($software in 'Software','Software\WOW6432Node') {
            foreach ($name in 'Run','RunOnce') {
                $path = "${hive}:\$software\Microsoft\Windows\CurrentVersion\$name"
                if (-not (Test-Path -LiteralPath $path)) { continue }
                $key = Get-Item -LiteralPath $path
                foreach ($entry in $key.GetValueNames()) {
                    [pscustomobject]@{
                        Location = $path; Name = $entry
                        Command = $key.GetValue($entry, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                    }
                }
            }
        }
    }
}

function Get-DatScheduledTasks {
    Get-ScheduledTask | ForEach-Object {
        [pscustomobject]@{
            Path = $_.TaskPath; Name = $_.TaskName; Enabled = $_.State -ne 'Disabled'
            Actions = @($_.Actions | ForEach-Object {
                [pscustomobject]@{ Execute = $_.Execute; Arguments = $_.Arguments; WorkingDirectory = $_.WorkingDirectory; ClassId = $_.ClassId }
            })
        }
    }
}
