function Get-EventLogSummary {
    foreach ($name in 'System','Application') {
        try {
            Get-WinEvent -FilterHashtable @{LogName=$name; Level=2,3} -MaxEvents 10 -ErrorAction Stop |
                Select-Object LogName, TimeCreated, Id, ProviderName, LevelDisplayName, Message
        } catch {
            if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound,*') { throw }
        }
    }
}
