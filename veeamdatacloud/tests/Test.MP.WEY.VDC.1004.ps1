function Get-WEYVdcAdministratorInstance {
    <#
    .SYNOPSIS
    Instance source of MP.WEY.VDC.1004: one instance, the Veeam Data Cloud organisation with its portal users.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $state = Connect-WEYVdcModule
    $users = @(Invoke-WEYVdcRead -What 'portal users')
    # The signed-in user is always one of them.
    if ($users.Count -eq 0) { throw "Veeam Data Cloud returned no portal users. The portal's internal API may have changed: look for a newer version of this pack." }
    foreach ($u in $users) {
        Assert-WEYVdcField $u 'email', 'type', 'roles'
        if ($u.organizationId -and [string]$u.organizationId -ne $state.OrganizationId) { throw 'Veeam Data Cloud returned users of another organisation. Nothing of it is shown.' }
    }
    $name = ConvertTo-WEYVdcPlainText $state.OrganizationName
    [pscustomobject]@{
        Id     = ConvertTo-WEYVdcInstanceId $state.OrganizationId
        Title  = "Veeam Data Cloud: '$name' has few portal administrators, but more than one"
        Fields = @{ Organization = $name }
        Data   = [pscustomobject]@{ Organization = $name; Users = $users }
    }
}

function Test-WEYVdcAdministrator {
    <#
    .SYNOPSIS
    Checks that the number of Veeam Data Cloud portal administrators is within limits.
    #>
    [MaesterTest(
        Id                 = 'MP.WEY.VDC.1004',
        Title              = 'Veeam Data Cloud: portal administrators are few, but more than one',
        Severity           = 'Medium',
        Product            = 'Veeam Data Cloud',
        Feature            = 'administrators',
        Area               = 'identity',
        ResourceType       = 'Tenant',
        UserImpact         = 'Low',
        ImplementationCost = 'Low',
        Mitre              = 'T1078',
        Service            = 'WEY.VDC.Api',
        InstanceSource     = 'Get-WEYVdcAdministratorInstance'
    )]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # The organisation to check, supplied by the engine.
        $Instance,

        # The fewest administrators, so one lost account does not lock everyone out.
        [ValidateRange(1, 100)]
        [int] $MinimumAdmins = 2,

        # The most administrators.
        [ValidateRange(1, 100)]
        [int] $MaximumAdmins = 4
    )

    if ($MinimumAdmins -gt $MaximumAdmins) { throw "MinimumAdmins ($MinimumAdmins) is higher than MaximumAdmins ($MaximumAdmins)." }

    $admins = @($Instance.Data.Users | Where-Object { @($_.roles | Where-Object { $_ -and ($_.roleName -eq 'OrganizationAdmin' -or $_.roleId -eq 'Builtin:OrganizationAdmin') }).Count -gt 0 })
    $people = @($admins | Where-Object { $_.type -ne 'GROUP' } | ForEach-Object { "$($_.email)".ToLowerInvariant() } | Sort-Object -Unique)
    $groups = @($admins | Where-Object { $_.type -eq 'GROUP' })
    $safeOrganization = Get-MtSafeMarkdown -Text $Instance.Data.Organization

    # The portal does not list a group's members, so with a group the count is a minimum: too many is certain, the rest is not.
    $tooMany = $people.Count -gt $MaximumAdmins
    $investigate = $groups.Count -gt 0 -and -not $tooMany
    $passed = -not $tooMany -and ($investigate -or $people.Count -ge $MinimumAdmins)

    $result = if ($investigate) {
        "$safeOrganization has $($people.Count) named administrator(s) and $($groups.Count) group(s) with the administrator role. Veeam Data Cloud does not list the members of a group here: check that there are $MinimumAdmins to $MaximumAdmins administrators in total."
    } elseif ($passed) {
        "Well done. $safeOrganization has $($people.Count) portal administrator(s), within $MinimumAdmins to $MaximumAdmins."
    } elseif ($tooMany) {
        "$safeOrganization has $($people.Count) portal administrators; at most $MaximumAdmins are expected. Each of them can change or stop the backups."
    } else {
        "$safeOrganization has $($people.Count) portal administrator(s); at least $MinimumAdmins are expected, so that one lost account does not lock everyone out."
    }
    if ($admins.Count -gt 0) {
        $rows = foreach ($a in ($admins | Sort-Object type, email)) {
            $label = if ($a.email) { [string]$a.email } else { [string]$a.id }
            "| $(Get-MtSafeMarkdown -Text $label) | $(Get-MtSafeMarkdown -Text "$($a.type)".ToLowerInvariant()) |"
        }
        $result += "`n`n| Administrator | Type |`n| --- | --- |`n" + ($rows -join "`n")
    }

    Add-MtTestResultDetail -Result $result -Investigate:$investigate
    $passed
}
