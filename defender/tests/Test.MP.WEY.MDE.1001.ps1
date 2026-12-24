function Test-WEYMdeInventory {
    <#
    .SYNOPSIS
    Reads the Microsoft Defender for Endpoint device estate, read-only, writes a one-paragraph summary and adds
    the inventory report to the Maester report.

    .DESCRIPTION
    An information test: it always passes when it runs. It adds no security check of its own, because Maester
    already checks the Defender Antivirus policies (MT.1148 to MT.1171) and Exposure Management (MT.1080,
    MT.1086 to MT.1089). The report, Microsoft Defender for Endpoint inventory (a button on the result and on the pack's page in the
    Maester report), shows the totals, devices by platform, the antivirus platform version spread, last seen, sensor
    health, antivirus mode and onboarding status, risk score, device groups and tags, and a
    searchable, sortable device table. It has the same layout as the CrowdStrike Falcon inventory of the
    Alweys C//oud packs, so two estates can be compared side by side.

    Works with Microsoft Defender for Business and Defender for Endpoint Plan 1 and Plan 2: it reads the
    Defender for Endpoint API (GET /api/machines and GET /api/deviceavinfo), not Advanced Hunting.

    With IncludeUser (off by default) the table also has the last signed-in user of each device, read with one
    GET /api/machines/{id}/logonusers per device and the extra application permission User.Read.All. User names are
    personal data and end up in the Maester report.
    #>
    [MaesterTest(
        Id           = 'MP.WEY.MDE.1001',
        Title        = 'Defender for Endpoint inventory',
        Severity     = 'Info',
        Product      = 'defender',
        Feature      = 'endpoint-antivirus',
        Area         = 'devices',
        ResourceType = 'Device',
        Service      = 'WEY.MDE.Api'
    )]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # A device seen within this many days is active.
        [ValidateRange(1, 365)]
        [int] $ActiveDays = 7,

        # A device seen within this many days (and not active) is stale; older ones are inactive.
        [ValidateRange(1, 365)]
        [int] $StaleDays = 30,

        # Also list the devices Defender discovered on the network but that are not onboarded.
        [bool] $IncludeDiscovered = $false,

        # Also read the last signed-in user of each device (personal data). Needs User.Read.All as well.
        [bool] $IncludeUser = $false,

        # With IncludeUser: read the user of at most this many devices, the most recently seen first.
        [ValidateRange(1, 1500)]
        [int] $UserDeviceLimit = 500
    )

    if ($StaleDays -lt $ActiveDays) { $StaleDays = $ActiveDays }
    $data = Get-WEYMdeInventoryData -ActiveDays $ActiveDays -StaleDays $StaleDays -IncludeDiscovered:$IncludeDiscovered -IncludeUser:$IncludeUser -UserDeviceLimit $UserDeviceLimit
    # Without Machine.Read.All the test has been skipped and says which permission to add.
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
    $unhealthy = @($hosts | Where-Object { $_.Health -and $_.Health -ne 'Active' }).Count
    $notActiveAv = @($hosts | Where-Object { $_.PolicyA -and $_.PolicyA -ne 'Active' }).Count
    $highRisk = @($hosts | Where-Object { $_.Risk -eq 'High' }).Count
    $highExposure = @($hosts | Where-Object { $_.ExposureLevel -eq 'High' }).Count
    $platforms = @($hosts | Group-Object { if ($_.Platform) { $_.Platform } else { 'Other' } } | Sort-Object Count -Descending | ForEach-Object { "$($_.Name) $($_.Count)" })

    Add-MtReportAttachment -Name 'Microsoft Defender for Endpoint inventory' -Content (Get-WEYMdeInventoryHtml -Data $data)

    $result = if ($total -eq 0) {
        'Defender for Endpoint lists no onboarded devices for this tenant.'
    } else {
        "Defender for Endpoint lists **$total** onboarded devices ($($platforms -join ', ')). **$active** were seen in the last $ActiveDays days, " +
        "**$stale** in the last $StaleDays days (stale) and **$inactive** not for longer or never (inactive, $('{0:N0}%' -f ($inactive * 100 / $total))). " +
        "**$outdated** run an antivirus platform that Defender reports as not up to date ($('{0:N0}%' -f ($outdated * 100 / $total)))$(if ($unknown) { ", $unknown could not be compared" }); " +
        "**$unhealthy** have a sensor that does not report as active, **$notActiveAv** run Defender Antivirus in another mode than active, " +
        "**$highRisk** have a high risk score from active alerts, and **$highExposure** a high exposure level."
    }
    $result += "`n`nOpen the charts and the device table with the button **Microsoft Defender for Endpoint inventory report** on this result, or from the page of the pack **Microsoft Defender for Endpoint** in the left menu."
    foreach ($note in $data.Notes) { $result += "`n`n$(Get-MtSafeMarkdown -Text $note)" }

    Add-MtTestResultDetail -Result $result
    $true
}