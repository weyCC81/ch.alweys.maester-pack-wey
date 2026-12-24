function Get-WEYVdcBackupJobInstance {
    <#
    .SYNOPSIS
    Instance source of MP.WEY.VDC.1001: one instance per backup job, and one for each Microsoft 365 tenant without any.

    .DESCRIPTION
    The instance ID is the job's ID. The fields Organization and Tenant group and filter the report by customer.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    foreach ($tenant in @(Get-WEYVdcTenant -Type M365)) {
        $fields = @{ Organization = $tenant.Organization; Tenant = $tenant.Name }
        $jobs = @(Get-WEYVdcTenantItem -Tenant $tenant -Kind BackupJob)
        if ($jobs.Count -eq 0) {
            [pscustomobject]@{
                Id     = "none.$(ConvertTo-WEYVdcInstanceId $tenant.Id)"
                Title  = "Veeam Data Cloud: '$($tenant.Name)' has a backup job"
                Fields = $fields
                Data   = [pscustomobject]@{ Tenant = $tenant; Job = $null }
            }
        }
        foreach ($job in $jobs) {
            Assert-WEYVdcField $job 'id', 'name', 'isEnabled'
            [pscustomobject]@{
                Id     = ConvertTo-WEYVdcInstanceId $job.id
                Title  = "Veeam Data Cloud: backup job '$(ConvertTo-WEYVdcPlainText $job.name)' is enabled and scheduled ($($tenant.Name))"
                Fields = $fields
                Data   = [pscustomobject]@{ Tenant = $tenant; Job = $job }
            }
        }
    }
}

function Test-WEYVdcBackupJobScheduled {
    <#
    .SYNOPSIS
    Checks that each Microsoft 365 backup job in Veeam Data Cloud is enabled and has a next run, and that every
    tenant has a job.
    #>
    [MaesterTest(
        Id                 = 'MP.WEY.VDC.1001',
        Title              = 'Veeam Data Cloud: every backup job is enabled and scheduled',
        Severity           = 'High',
        Product            = 'Veeam Data Cloud',
        Feature            = 'backup',
        Area               = 'data-protection',
        ResourceType       = 'Policy',
        UserImpact         = 'Low',
        ImplementationCost = 'Low',
        Mitre              = 'T1490',
        Service            = 'WEY.VDC.Api',
        InstanceSource     = 'Get-WEYVdcBackupJobInstance'
    )]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # The backup job to check, supplied by the engine.
        $Instance
    )

    $job = $Instance.Data.Job
    $safeTenant = Get-MtSafeMarkdown -Text $Instance.Data.Tenant.Name
    if (-not $job) {
        Add-MtTestResultDetail -Result "The Microsoft 365 tenant $safeTenant has no backup job in Veeam Data Cloud, so nothing in it is backed up there."
        return $false
    }

    $safeName = Get-MtSafeMarkdown -Text ([string]$job.name)
    $enabled = [bool]$job.isEnabled
    $hasNextRun = [bool]$job.PSObject.Properties['nextRun']
    $nextRun = ConvertTo-WEYVdcUtcDate $job.nextRun
    $passed = $enabled -and $null -ne $nextRun
    # An answer without the field at all says nothing about the schedule: a person has to look.
    $unknown = $enabled -and -not $hasNextRun

    $summary = if ($passed) {
        "Well done. The backup job $safeName of $safeTenant is enabled and scheduled."
    } elseif (-not $enabled) {
        "The backup job $safeName of $safeTenant is disabled: it makes no backups until someone enables it."
    } elseif ($unknown) {
        "The backup job $safeName of $safeTenant is enabled, but Veeam Data Cloud does not say when it runs next. Check its schedule in the portal."
    } else {
        "The backup job $safeName of $safeTenant is enabled but has no next run: it has no schedule."
    }
    $enabledMark = if ($enabled) { '✅ Yes' } else { '❌ No' }
    $nextText = if ($nextRun) { "✅ $($nextRun.ToString('yyyy-MM-dd HH:mm')) UTC" } elseif ($unknown) { '⚠️ Not reported' } else { '❌ None' }
    $result = "$summary`n`n| Setting | Value |`n| --- | --- |`n| Enabled | $enabledMark |`n| Next run | $nextText |"
    if ($job.backupType) { $result += "`n| Backup type | $(Get-MtSafeMarkdown -Text ([string]$job.backupType)) |" }

    Add-MtTestResultDetail -Result $result -Investigate:$unknown
    $passed -or $unknown
}
