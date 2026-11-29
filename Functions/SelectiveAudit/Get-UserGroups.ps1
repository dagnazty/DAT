function Get-UserGroupMemberships {
    foreach ($group in Get-LocalGroup) {
        foreach ($member in Get-LocalGroupMember -Group $group) {
            [pscustomobject]@{ Group = $group.Name; Member = $member.Name; Type = $member.ObjectClass }
        }
    }
}

function Get-DatLocalAdministrators {
    # Built-in Administrators SID is locale independent. Direct memberships only.
    foreach ($member in Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop) {
        $sid = [string]$member.SID
        if (-not $sid) { throw 'A direct administrator could not be identified.' }
        [pscustomobject][ordered]@{ Sid=$sid; Name=[string]$member.Name; Type=[string]$member.ObjectClass }
    }
}
