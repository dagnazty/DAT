function Get-DatLegacyTaskArguments {
    param([string]$ScriptPath,[string]$TaskName,[string[]]$EnabledChecks,[switch]$EnableEmailAlerts)
    if ($TaskName -match '[\x00-\x1f<>:"/\\|?*]' -or -not $TaskName.Trim() -or $TaskName -like 'DAT-Compare-*') {
        throw 'Invalid or reserved DAT task name.'
    }
    if ($ScriptPath -match '[\x00-\x1f"]' -or -not $ScriptPath.EndsWith('.ps1',[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Invalid scheduled audit script path.'
    }
    if (-not $EnabledChecks.Count -or @($EnabledChecks | Where-Object { $_ -cnotmatch '^[A-Za-z][A-Za-z0-9]*$' }).Count) {
        throw 'Choose one or more valid audit check IDs.'
    }
    # Windows PowerShell -File binds native arguments as strings, not array expressions.
    $arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -TaskName "{1}" -EnabledChecksCsv "{2}"' -f $ScriptPath,$TaskName,($EnabledChecks -join ',')
    if ($EnableEmailAlerts) { $arguments += ' -EnableEmailAlerts' }
    $arguments
}

function New-ScheduledAudit {
    param (
        [Parameter(Mandatory)]
        [string]$TaskName,

        [Parameter(Mandatory)]
        [ValidateSet("Daily", "Weekly", "Monthly")]
        [string]$Frequency,

        [Parameter(Mandatory)]
        [string]$Time,

        [Parameter(Mandatory)]
        [string[]]$EnabledChecks,

        [switch]$EnableEmailAlerts,

        [switch]$Force
    )

    # Check if running as administrator
    $currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    $isAdmin = $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    
    if (-not $isAdmin) {
        throw "Creating scheduled tasks requires administrator privileges. Please run PowerShell as Administrator and try again."
    }

    # Validate time format
    if ($Time -notmatch "^\d{2}:\d{2}$") {
        throw "Time must be in HH:mm format (e.g., 09:00)"
    }

    $scriptPath = Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath "Run-ScheduledAudit.ps1"
    $arguments = Get-DatLegacyTaskArguments $scriptPath $TaskName $EnabledChecks -EnableEmailAlerts:$EnableEmailAlerts

    # Do not unregister the previous task before a replacement succeeds.
    $existing = Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskPath -eq '\' -and $_.TaskName -eq $TaskName }
    if ($existing -and (-not $Force -or $existing.Description -notlike 'DAT Scheduled Audit:*')) {
        throw "Task '$TaskName' already exists. Only DAT audit tasks can be replaced with -Force."
    }

    # Calculate trigger
    $triggerTime = [DateTime]::ParseExact($Time, "HH:mm", $null)
    $trigger = switch ($Frequency) {
        "Daily" { New-ScheduledTaskTrigger -Daily -At $triggerTime }
        "Weekly" { New-ScheduledTaskTrigger -Weekly -At $triggerTime -DaysOfWeek (Get-Date).DayOfWeek }
        "Monthly" { New-ScheduledTaskTrigger -Monthly -At $triggerTime -DaysOfWeek (Get-Date).DayOfWeek -WeeksOfMonth First }
    }

    $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $arguments

    # Register task
    Register-ScheduledTask -TaskName $TaskName -TaskPath '\' -Action $action -Trigger $trigger -Description "DAT Scheduled Audit: $TaskName" -Force:([bool]$existing) -ErrorAction Stop | Out-Null

    Write-Host "Scheduled task '$TaskName' created successfully."
}

function Get-ScheduledAudits {
    <#
    .SYNOPSIS
    Retrieves all DAT scheduled audit tasks.
    
    .DESCRIPTION
    Filters scheduled tasks to return only those created by the DAT tool.
    Returns TaskName, State, and NextRunTime for each task.
    #>
    
    try {
        # Filter specifically for DAT audit tasks by checking the description
        $tasks = Get-ScheduledTask | Where-Object { 
            $_.Description -like "DAT Scheduled Audit:*" 
        }
        
        if (-not $tasks) {
            return @()
        }
        
        $results = @()
        foreach ($task in $tasks) {
            try {
                $info = $task | Get-ScheduledTaskInfo
                $results += [PSCustomObject]@{
                    TaskName    = $task.TaskName
                    State       = $task.State
                    NextRunTime = $info.NextRunTime
                }
            }
            catch {
                Write-Warning "Could not retrieve info for task: $($task.TaskName)"
            }
        }
        
        return $results
    }
    catch {
        Write-Error "Failed to retrieve scheduled tasks: $_"
        return @()
    }
}

function Remove-ScheduledAudit {
    <#
    .SYNOPSIS
    Removes a DAT scheduled audit task.
    
    .DESCRIPTION
    Deletes a scheduled task created by the DAT tool.
    Requires administrator privileges.
    
    .PARAMETER TaskName
    Name of the scheduled task to remove.
    #>
    
    param (
        [Parameter(Mandatory)]
        [string]$TaskName
    )
    
    # Check if running as administrator
    $currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    $isAdmin = $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    
    if (-not $isAdmin) {
        throw "Removing scheduled tasks requires administrator privileges. Please run PowerShell as Administrator and try again."
    }
    
    # Check if task exists
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $task) {
        throw "Task '$TaskName' not found."
    }
    
    # Remove the task
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    Write-Host "Scheduled task '$TaskName' removed successfully."
}
