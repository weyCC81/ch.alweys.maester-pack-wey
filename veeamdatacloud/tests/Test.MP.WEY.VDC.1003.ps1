function Get-WEYVdcRepositoryInstance {
    <#
    .SYNOPSIS
    Instance source of MP.WEY.VDC.1003: one instance per backup repository of each Microsoft 365 tenant.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    foreach ($tenant in @(Get-WEYVdcTenant -Type M365)) {
        foreach ($repository in @(Get-WEYVdcTenantItem -Tenant $tenant -Kind Repository)) {
            Assert-WEYVdcField $repository 'id', 'name', 'isEncrypted', 'region'
            # The tenant is part of the ID: a repository could be linked to more than one tenant.
            [pscustomobject]@{
                Id     = ConvertTo-WEYVdcInstanceId "$($tenant.Id).$($repository.id)"
                Title  = "Veeam Data Cloud: repository '$(ConvertTo-WEYVdcPlainText $repository.name)' is encrypted and keeps backups long enough ($($tenant.Name))"
                Fields = @{ Organization = $tenant.Organization; Tenant = $tenant.Name }
                Data   = [pscustomobject]@{ Tenant = $tenant; Repository = $repository }
            }
        }
    }
}

function Test-WEYVdcRepository {
    <#
    .SYNOPSIS
    Checks that a backup repository in Veeam Data Cloud is encrypted, keeps backups long enough and is in an allowed region.
    #>
    [MaesterTest(
        Id                 = 'MP.WEY.VDC.1003',
        Title              = 'Veeam Data Cloud: backup repositories are encrypted and keep backups long enough',
        Severity           = 'High',
        Product            = 'Veeam Data Cloud',
        Feature            = 'backup-storage',
        Area               = 'data-protection',
        ResourceType       = 'Repository',
        UserImpact         = 'Low',
        ImplementationCost = 'Medium',
        Mitre              = 'T1490',
        Service            = 'WEY.VDC.Api',
        InstanceSource     = 'Get-WEYVdcRepositoryInstance'
    )]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # The repository to check, supplied by the engine.
        $Instance,

        # The fewest years that backups must be kept.
        [ValidateRange(1, 100)]
        [int] $MinimumRetentionYears = 1,

        # The regions backups may be stored in, such as switzerlandnorth. Empty allows every region.
        [string[]] $AllowedRegions = @()
    )

    $r = $Instance.Data.Repository
    $checks = [System.Collections.Generic.List[pscustomobject]]::new()
    $checks.Add([pscustomobject]@{ Check = 'Encryption'; Value = $(if ($r.isEncrypted -eq $true) { 'on' } else { 'off' }); Expected = 'on'; State = $(if ($r.isEncrypted -eq $true) { 'Pass' } else { 'Fail' }) })

    # Each type has its own field: days and months are a number, years are Year1, Years3 or Keep (never removed).
    # Any other form is shown for a person to judge, not guessed.
    $kept = 0
    $keepsEnough = $null
    $retention = switch ("$($r.retentionPeriodType)") {
        'Daily' {
            if ("$($r.dailyRetentionPeriod)" -match '^\d{1,6}\z') { $kept = [int]"$($r.dailyRetentionPeriod)" }
            if ($kept -gt 0) { $keepsEnough = $kept -ge 365 * $MinimumRetentionYears; "$kept day$(if ($kept -ne 1) { 's' })" }
        }
        'Monthly' {
            if ("$($r.monthlyRetentionPeriod)" -match '^\d{1,5}\z') { $kept = [int]"$($r.monthlyRetentionPeriod)" }
            if ($kept -gt 0) { $keepsEnough = $kept -ge 12 * $MinimumRetentionYears; "$kept month$(if ($kept -ne 1) { 's' })" }
        }
        'Yearly' {
            if ("$($r.yearlyRetentionPeriod)" -eq 'Keep') { $keepsEnough = $true; 'forever' }
            elseif ("$($r.yearlyRetentionPeriod)" -match '^Years?(\d{1,3})\z') { $kept = [int]$Matches[1] }
            if ($kept -gt 0) { $keepsEnough = $kept -ge $MinimumRetentionYears; "$kept year$(if ($kept -ne 1) { 's' })" }
        }
    }
    if ($null -eq $keepsEnough) {
        $reported = @($r.PSObject.Properties | Where-Object { $_.Name -like '*retention*' -and "$($_.Value)" } | ForEach-Object { "$($_.Name): $($_.Value)" })
        $retention = if ($reported.Count -gt 0) { $reported -join ', ' } else { 'not reported' }
    }
    $checks.Add([pscustomobject]@{ Check = 'Retention'; Value = $retention; Expected = "at least $MinimumRetentionYears year$(if ($MinimumRetentionYears -ne 1) { 's' })"; State = $(if ($null -eq $keepsEnough) { 'Unknown' } elseif ($keepsEnough) { 'Pass' } else { 'Fail' }) })

    $region = if ($r.region) { [string]$r.region } else { 'not reported' }
    $allowed = @($AllowedRegions | Where-Object { "$_".Trim() } | ForEach-Object { "$_".Trim() })
    if ($allowed.Count -gt 0) {
        $checks.Add([pscustomobject]@{ Check = 'Region'; Value = $region; Expected = $allowed -join ', '; State = $(if (-not $r.region) { 'Unknown' } elseif ($region -in $allowed) { 'Pass' } else { 'Fail' }) })
    } else {
        $checks.Add([pscustomobject]@{ Check = 'Region'; Value = $region; Expected = 'any'; State = 'Pass' })
    }

    $failing = @($checks | Where-Object State -EQ 'Fail')
    $unknown = @($checks | Where-Object State -EQ 'Unknown')
    $passed = $failing.Count -eq 0
    $investigate = $passed -and $unknown.Count -gt 0
    $safeName = "$(Get-MtSafeMarkdown -Text ([string]$r.name)) of $(Get-MtSafeMarkdown -Text $Instance.Data.Tenant.Name)"

    $summary = if (-not $passed) {
        "The repository $safeName fails $($failing.Count) of $($checks.Count) checks: $(($failing.Check -join ', ').ToLowerInvariant())."
    } elseif ($investigate) {
        "The repository $safeName has a value this test cannot judge: $(($unknown.Check -join ', ').ToLowerInvariant()). Compare it with what you expect."
    } else {
        "Well done. The repository $safeName is set up as expected."
    }
    $rows = foreach ($c in $checks) {
        $mark = switch ($c.State) { 'Pass' { '✅ Pass' } 'Fail' { '❌ Fail' } default { '⚠️ Check it' } }
        "| $($c.Check) | $(Get-MtSafeMarkdown -Text $c.Value) | $(Get-MtSafeMarkdown -Text $c.Expected) | $mark |"
    }

    Add-MtTestResultDetail -Investigate:$investigate -Result ("$summary`n`n| Check | Value | Expected | Result |`n| --- | --- | --- | --- |`n" + ($rows -join "`n"))
    $passed
}
