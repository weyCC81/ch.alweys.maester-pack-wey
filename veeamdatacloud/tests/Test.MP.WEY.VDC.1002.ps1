function Get-WEYVdcNotificationInstance {
    <#
    .SYNOPSIS
    Instance source of MP.WEY.VDC.1002: one instance per Microsoft 365 tenant, with its notification settings.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    foreach ($tenant in @(Get-WEYVdcTenant -Type M365)) {
        [pscustomobject]@{
            Id     = ConvertTo-WEYVdcInstanceId $tenant.Id
            Title  = "Veeam Data Cloud: backup failures of '$($tenant.Name)' are reported by email"
            Fields = @{ Organization = $tenant.Organization; Tenant = $tenant.Name }
            Data   = [pscustomobject]@{ Tenant = $tenant; Settings = @(Get-WEYVdcTenantItem -Tenant $tenant -Kind NotificationSetting) }
        }
    }
}

function Test-WEYVdcFailureNotification {
    <#
    .SYNOPSIS
    Checks that Veeam Data Cloud emails someone when a backup of the Microsoft 365 tenant fails.
    #>
    [MaesterTest(
        Id                 = 'MP.WEY.VDC.1002',
        Title              = 'Veeam Data Cloud: backup failures are reported by email',
        Severity           = 'Medium',
        Product            = 'Veeam Data Cloud',
        Feature            = 'notifications',
        Area               = 'data-protection',
        ResourceType       = 'Tenant',
        UserImpact         = 'Low',
        ImplementationCost = 'Low',
        Mitre              = 'T1490',
        Service            = 'WEY.VDC.Api',
        InstanceSource     = 'Get-WEYVdcNotificationInstance'
    )]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # The tenant to check, supplied by the engine.
        $Instance,

        # The fewest different recipients that must be told about a failed backup.
        [ValidateRange(1, 50)]
        [int] $MinimumRecipients = 1
    )

    $settings = @($Instance.Data.Settings)
    foreach ($s in $settings) { Assert-WEYVdcField $s 'value', 'backupFailed' }
    $safeTenant = Get-MtSafeMarkdown -Text $Instance.Data.Tenant.Name

    $told = @($settings | Where-Object { $_.backupFailed -eq $true -and "$($_.value)".Trim() } | ForEach-Object { "$($_.value)".Trim().ToLowerInvariant() } | Sort-Object -Unique)
    $passed = $told.Count -ge $MinimumRecipients

    $result = if ($passed) {
        "Well done. Veeam Data Cloud emails $($told.Count) recipient(s) when a backup of $safeTenant fails."
    } elseif ($told.Count -eq 0) {
        "Veeam Data Cloud tells nobody when a backup of $safeTenant fails."
    } else {
        "Veeam Data Cloud emails $($told.Count) recipient(s) when a backup of $safeTenant fails; at least $MinimumRecipients are expected."
    }
    if ($settings.Count -gt 0) {
        $rows = foreach ($s in $settings) {
            $mark = if ($s.backupFailed -eq $true) { '✅ Yes' } else { '❌ No' }
            "| $(Get-MtSafeMarkdown -Text ([string]$s.value)) | $mark |"
        }
        $result += "`n`n| Recipient | Told about failed backups |`n| --- | --- |`n" + ($rows -join "`n")
    }

    Add-MtTestResultDetail -Result $result
    $passed
}
