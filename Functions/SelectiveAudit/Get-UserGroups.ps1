function Get-UserGroupMemberships {
    foreach ($group in Get-LocalGroup) {
        foreach ($member in Get-LocalGroupMember -Group $group) {
            [pscustomobject]@{ Group = $group.Name; Member = $member.Name; Type = $member.ObjectClass }
        }
    }
}
