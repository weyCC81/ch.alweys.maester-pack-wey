function Get-WEYVdcSubscriptionInstance {
    <#
    .SYNOPSIS
    Instance source of MP.WEY.VDC.1005: one instance per subscription of the organisation, with the tenants that use it.

    .DESCRIPTION
    When the connection is limited to one workload tenant, only the subscription of that tenant is returned.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $state = Connect-WEYVdcModule
    $tenants = @(Get-WEYVdcTenant)
    $linkKnown = @($tenants | Where-Object SubscriptionId).Count -gt 0
    $organization = ConvertTo-WEYVdcPlainText $state.OrganizationName

    foreach ($s in @(Invoke-WEYVdcRead -What 'subscriptions')) {
        Assert-WEYVdcField $s 'id', 'expirationDate'
        $users = @($tenants | Where-Object { $_.SubscriptionId -and $_.SubscriptionId -eq [string]$s.id })
        if ($state.WorkloadTenantId -and $users.Count -eq 0) { continue }
        $product = ConvertTo-WEYVdcPlainText ((@($s.Family, $s.Edition) | Where-Object { $_ }) -join ' ')
        if (-not $product) { $product = 'unknown product' }
        $names = @($users | ForEach-Object Name | Sort-Object -Unique) -join ', '
        $fields = @{ Organization = $organization }
        if ($names) { $fields['Tenant'] = $names }
        [pscustomobject]@{
            Id     = ConvertTo-WEYVdcInstanceId $s.id
            Title  = "Veeam Data Cloud: the $product subscription does not expire soon ($(if ($names) { $names } else { $organization }))"
            Fields = $fields
            Data   = [pscustomobject]@{ Subscription = $s; Product = $product; Tenants = $names; Unused = $linkKnown -and $users.Count -eq 0 }
        }
    }
}

function Test-WEYVdcSubscription {
    <#
    .SYNOPSIS
    Checks that a Veeam Data Cloud subscription has not expired and does not expire soon.
    #>
    [MaesterTest(
        Id                 = 'MP.WEY.VDC.1005',
        Title              = 'Veeam Data Cloud: no subscription expires soon',
        Severity           = 'Medium',
        Product            = 'Veeam Data Cloud',
        Feature            = 'licensing',
        Area               = 'data-protection',
        ResourceType       = 'Subscription',
        UserImpact         = 'Low',
        ImplementationCost = 'Low',
        Mitre              = 'None',
        Service            = 'WEY.VDC.Api',
        InstanceSource     = 'Get-WEYVdcSubscriptionInstance'
    )]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # The subscription to check, supplied by the engine.
        $Instance,

        # The fewest days a subscription must still run.
        [ValidateRange(0, 3650)]
        [int] $MinimumDaysLeft = 30
    )

    $s = $Instance.Data.Subscription
    $safeProduct = Get-MtSafeMarkdown -Text $Instance.Data.Product
    $expires = ConvertTo-WEYVdcUtcDate $s.expirationDate
    $left = if ($expires) { $expires - [datetime]::UtcNow } else { $null }
    $expired = $null -ne $left -and $left -le [timespan]::Zero

    if ($expired -and $Instance.Data.Unused) {
        Add-MtTestResultDetail -SkippedBecause Custom -SkippedCustomReason "The $safeProduct subscription expired on $($expires.ToString('yyyy-MM-dd')), and no workload tenant uses it."
        return $null
    }

    $days = if ($left) { [int][math]::Floor($left.TotalDays) } else { $null }
    $status = [string]$s.status
    $dateFails = $expired -or ($null -ne $days -and $days -lt $MinimumDaysLeft)
    # No date, or a status other than ACTIVE while the date is fine: only a person can tell what it means.
    $investigate = -not $dateFails -and ($null -eq $expires -or ($status -and $status -ne 'ACTIVE'))

    $summary = if ($expired) {
        "The $safeProduct subscription expired on $($expires.ToString('yyyy-MM-dd'))."
    } elseif ($dateFails) {
        "The $safeProduct subscription expires in $days day(s); at least $MinimumDaysLeft are expected. Renew it, or check that it renews by itself."
    } elseif ($investigate) {
        "The $safeProduct subscription needs a look: $(if ($null -eq $expires) { 'Veeam Data Cloud reports no expiry date for it' } else { "its status is $(Get-MtSafeMarkdown -Text $status)" })."
    } else {
        "Well done. The $safeProduct subscription still runs for $days days."
    }
    $dateText = if ($expires) { $expires.ToString('yyyy-MM-dd') } else { 'not reported' }
    $rows = @("| Expires | $dateText |")
    if ($status) { $rows += "| Status | $(Get-MtSafeMarkdown -Text $status) |" }
    if ($s.type) { $rows += "| Type | $(Get-MtSafeMarkdown -Text ([string]$s.type)) |" }
    if ($Instance.Data.Tenants) { $rows += "| Used by | $(Get-MtSafeMarkdown -Text $Instance.Data.Tenants) |" }

    Add-MtTestResultDetail -Investigate:$investigate -Result ("$summary`n`n| Setting | Value |`n| --- | --- |`n" + ($rows -join "`n"))
    -not $dateFails
}
