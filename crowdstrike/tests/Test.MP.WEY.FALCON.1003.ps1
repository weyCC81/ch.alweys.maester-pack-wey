function Test-WEYFalconInventory {
    <#
    .SYNOPSIS
    Reads the CrowdStrike Falcon host estate, read-only, writes a one-paragraph summary and adds the inventory
    report to the Maester report.

    .DESCRIPTION
    An information test: it always passes when it runs. The report, CrowdStrike Falcon inventory (a button on the result, and on
    the pack's page in the left menu of the Maester report), shows the totals, hosts by platform, the sensor version spread, last
    seen, containment and reduced functionality mode, policy assignment, host groups and tags, and a searchable,
    sortable host table. It has the same layout as the Defender for Endpoint inventory of the Alweys C//oud
    packs, so two estates can be compared side by side.
    #>
    [MaesterTest(
        Id           = 'MP.WEY.FALCON.1003',
        Title        = 'CrowdStrike Falcon inventory',
        Severity     = 'Info',
        Product      = 'crowdstrike',
        Feature      = 'inventory',
        Area         = 'endpoint-protection',
        ResourceType = 'Tenant',
        Service      = 'WEY.FALCON.Api'
    )]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # A host seen within this many days is active.
        [ValidateRange(1, 365)]
        [int] $ActiveDays = 7,

        # A host seen within this many days (and not active) is stale; older ones are inactive.
        [ValidateRange(1, 365)]
        [int] $StaleDays = 30,

        # How many releases a sensor may be behind the latest (n) and still count as current.
        [ValidateRange(0, 2)]
        [int] $MaximumReleasesBehind = 2,

        # Show the last signed-in user of each host in the report. Off by default: user names are personal data.
        [bool] $IncludeUser = $false
    )

    if ($StaleDays -lt $ActiveDays) { $StaleDays = $ActiveDays }
    Connect-WEYFalconModule
    $data = Get-WEYFalconInventoryData -MaximumReleasesBehind $MaximumReleasesBehind -ActiveDays $ActiveDays -StaleDays $StaleDays -IncludeUser $IncludeUser
    # Without Hosts: Read the test has been skipped and says which scope to add.
    if (-not $data) { return }

    $hosts = @($data.Hosts)
    $total = $hosts.Count
    $now = [datetime]::UtcNow
    $active = 0; $stale = 0; $inactive = 0
    foreach ($h in $hosts) {
        $seen = [datetime]::MinValue
        $days = if ($h.LastSeen -and [datetime]::TryParse([string]$h.LastSeen, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]'AdjustToUniversal, AssumeUniversal', [ref]$seen)) { ($now - $seen).TotalDays } else { $null }
        if ($null -eq $days -or $days -gt $StaleDays) { $inactive++ } elseif ($days -gt $ActiveDays) { $stale++ } else { $active++ }
    }
    $outdated = @($hosts | Where-Object { $_.SensorState -eq 'Outdated' }).Count
    $unknown = @($hosts | Where-Object { $_.SensorState -eq 'Unknown' }).Count
    $contained = @($hosts | Where-Object { $_.Status -and $_.Status -ne 'Normal' -and $_.Status -match 'contain' }).Count
    $rfm = @($hosts | Where-Object { $_.Rfm -eq $true }).Count
    $platforms = @($hosts | Group-Object { if ($_.Platform) { $_.Platform } else { 'Unknown' } } | Sort-Object Count -Descending | ForEach-Object { "$($_.Name) $($_.Count)" })

    Add-MtReportAttachment -Name 'CrowdStrike Falcon inventory' -Content (Get-WEYFalconInventoryHtml -Data $data)

    $result = if ($total -eq 0) {
        'Falcon lists no hosts for this API client.'
    } else {
        "Falcon lists **$total** hosts ($($platforms -join ', ')). **$active** were seen in the last $ActiveDays days, " +
        "**$stale** in the last $StaleDays days (stale) and **$inactive** not for longer or never (inactive, $('{0:N0}%' -f ($inactive * 100 / $total))). " +
        "**$outdated** run an outdated sensor ($('{0:N0}%' -f ($outdated * 100 / $total)); current is $($data.SensorRule))$(if ($unknown) { ", $unknown could not be compared" }); " +
        "**$contained** are network-contained or pending, and **$rfm** run in reduced functionality mode."
    }
    $result += "`n`nOpen the charts and the host table with the button **CrowdStrike Falcon inventory report** on this result, or from the page of the pack CrowdStrike Falcon in the left menu."
    if ($IncludeUser) { $result += "`n`nThe host table shows the last signed-in user of each host (not necessarily its owner). User names are personal data: take care where you send this report." }
    foreach ($note in $data.Notes) { $result += "`n`n$note" }

    Add-MtTestResultDetail -Result $result
    $true
}
