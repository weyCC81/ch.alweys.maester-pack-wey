function Get-WEYMdeInventoryData {
    <#
    .SYNOPSIS
    Reads the Defender for Endpoint devices, read-only, and returns them in the shape the inventory report draws
    (alweys-endpoint-inventory/1). Returns $null when the app lacks Machine.Read.All; the test is then skipped.

    .DESCRIPTION
    Reads two lists from the Defender for Endpoint API, both with the application permission Machine.Read.All:

    - GET /api/machines: name, OS, last seen, sensor health, onboarding status, risk score, exposure level,
      device group and tags of every device (the report draws the risk score; the summary counts the exposure level);
    - GET /api/deviceavinfo: the Microsoft Defender Antivirus mode and platform version of each device, and
      whether the platform is up to date. When it cannot be read, the antivirus fields are left empty and the
      report says so.

    Devices that Defender only discovered on the network (not onboarded) are left out unless -IncludeDiscovered
    is set; the report says how many.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        # A device seen within this many days is active.
        [int] $ActiveDays = 7,

        # A device seen within this many days (and not active) is stale; older ones are inactive.
        [int] $StaleDays = 30,

        # Also list the devices Defender discovered on the network but that are not onboarded.
        [switch] $IncludeDiscovered
    )

    try {
        $machines = @(Invoke-WEYMdeRequest -Path '/api/machines' -Query @{ '$top' = 10000 } | Where-Object { $_.id })
    } catch {
        if ($_.Exception.Message -match '^(401|403) ') {
            Add-MtTestResultDetail -SkippedBecause Custom -SkippedCustomReason ('The app may not read the devices of Defender for Endpoint. Give it the application permission WindowsDefenderATP > Machine.Read.All with admin consent, then connect again. ' + (ConvertTo-WEYMdePlainText $_.Exception.Message))
            return $null
        }
        throw
    }
    $notes = [System.Collections.Generic.List[string]]::new()

    # Antivirus health: one row per device and state; the newest row of each device counts.
    $av = @{}
    try {
        $rows = @(Invoke-WEYMdeRequest -Path '/api/deviceavinfo' -Query @{ '$top' = 10000 })
        foreach ($row in $rows) {
            $id = [string]$(if ($row.machineId) { $row.machineId } else { $row.id })
            if (-not $id) { continue }
            $previous = $av[$id]
            if (-not $previous -or [string]$row.dataRefreshTimestamp -gt [string]$previous.dataRefreshTimestamp) { $av[$id] = $row }
        }
    } catch {
        $notes.Add("The antivirus health could not be read from GET /api/deviceavinfo, so the antivirus mode and platform version are empty. $(ConvertTo-WEYMdePlainText $_.Exception.Message)")
    }

    $onboarded = @($machines | Where-Object { [string]$_.onboardingStatus -eq 'Onboarded' })
    $discovered = $machines.Count - $onboarded.Count
    if (-not $IncludeDiscovered) {
        if ($discovered -gt 0) {
            $what = if ($discovered -eq 1) { '1 device that Defender discovered on the network but that is not onboarded is' } else { "$discovered devices that Defender discovered on the network but that are not onboarded are" }
            $notes.Add("$what left out. Set the test setting IncludeDiscovered to list them.")
        }
        $machines = $onboarded
    }

    $items = foreach ($m in $machines) {
        $id = [string]$m.id
        $a = $av[$id]
        $platform = ConvertTo-WEYMdePlatform -OsPlatform $m.osPlatform
        # Windows11 -> Windows 11, WindowsServer2022 -> Windows Server 2022; iOS and macOS stay as they are.
        $prettyOs = [string]$m.osPlatform
        if ($prettyOs -cmatch '^[A-Z]') { $prettyOs = ($prettyOs -creplace '(?<=[a-z])(?=[A-Z0-9])', ' ' -creplace '(?<=\d)(?=[A-Z][a-z])', ' ').Trim() }
        $os = if ($prettyOs -and $m.version -and [string]$m.version -ne 'Other') { "$prettyOs $($m.version)" } elseif ($prettyOs) { $prettyOs } else { $null }
        $type = if ([string]$m.osPlatform -match 'Server') { 'Server' } elseif ($platform -in 'Windows', 'Mac') { 'Workstation' } else { $null }

        # The newest of the two last-seen times: /api/machines gives the last full report, deviceavinfo the last contact.
        $seen = @($m.lastSeen, $(if ($a) { $a.lastSeenTime })) | ForEach-Object { ConvertTo-WEYMdeUtc $_ } | Where-Object { $_ } | Sort-Object -Descending | Select-Object -First 1

        $state = if (-not $a) { 'Unknown' } else {
            switch ([string]$a.avIsPlatformUpToDate) { 'True' { 'Current' } 'False' { 'Outdated' } default { 'Unknown' } }
        }
        $avMode = if ($a) {
            switch ([string]$a.avMode) { '0' { 'Active' } '1' { 'Passive' } '2' { 'Disabled' } '4' { 'EDR block' } '5' { 'Passive audit' } default { 'Other' } }
        } else { $null }

        [ordered]@{
            Name          = $(if ($m.computerDnsName) { [string]$m.computerDnsName } else { $id })
            Platform      = $platform
            Os            = $os
            Type          = $type
            SensorVersion = $(if ($a -and $a.avPlatformVersion) { [string]$a.avPlatformVersion } else { $null })
            SensorState   = $state
            LastSeen      = $seen
            Status        = $null
            Rfm           = $null
            PolicyA       = $avMode
            PolicyB       = (ConvertTo-WEYMdeWords $m.onboardingStatus)
            Groups        = @(if ($m.rbacGroupName) { [string]$m.rbacGroupName })
            Tags          = @($m.machineTags | Where-Object { $_ } | ForEach-Object { [string]$_ })
            Health        = (ConvertTo-WEYMdeWords $m.healthStatus)
            Risk          = $(if ($m.riskScore) { [string]$m.riskScore } else { $null })
            ExposureLevel = $(if ($m.exposureLevel) { [string]$m.exposureLevel } else { $null })
        }
    }

    $state = Get-MtConnectionState -Service WEY.MDE.Api
    @{
        Schema     = 'alweys-endpoint-inventory/1'
        Product    = 'Microsoft Defender for Endpoint'
        Tenant     = "Tenant $($state.TenantId) ($($state.ApiHost))"
        Generated  = [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
        ActiveDays = $ActiveDays
        StaleDays  = $StaleDays
        SensorRule = 'reported up to date by Defender'
        Labels     = [ordered]@{ Sensor = 'Antivirus platform'; Status = 'Isolation'; Rfm = 'Reduced functionality mode'; PolicyA = 'Antivirus mode'; PolicyB = 'Onboarding status'; Group = 'Device group'; Health = 'Sensor health'; Risk = 'Risk score' }
        Notes      = @($notes)
        Hosts      = @($items)
    }
}

function ConvertTo-WEYMdePlatform {
    <#
    .SYNOPSIS
    Maps the osPlatform of a Defender device (Windows11, WindowsServer2022, macOS, Ubuntu, iOS ...) to the report's platform.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [object] $OsPlatform)

    $p = [string]$OsPlatform
    if (-not $p) { return 'Other' }
    if ($p -match '^Windows') { return 'Windows' }
    if ($p -match '^(macOS|Mac|OSX)') { return 'Mac' }
    if ($p -match '^(iOS|iPadOS)') { return 'iOS' }
    if ($p -match '^Android') { return 'Android' }
    if ($p -match '^(Linux|Ubuntu|RedHat|RHEL|CentOS|Debian|SuSE|SLES|OpenSuse|Oracle|AmazonLinux|Fedora|Mariner|AlmaLinux|Rocky)') { return 'Linux' }
    'Other'
}

function ConvertTo-WEYMdeWords {
    <#
    .SYNOPSIS
    Writes an API value such as ImpairedCommunication or CanBeOnboarded as words: Impaired communication, Can be onboarded.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [object] $Value)

    $v = [string]$Value
    if (-not $v) { return $null }
    $words = ($v -creplace '(?<=[a-z])(?=[A-Z])', ' ').ToLowerInvariant()
    $words.Substring(0, 1).ToUpperInvariant() + $words.Substring(1)
}

function ConvertTo-WEYMdeUtc {
    <#
    .SYNOPSIS
    Returns a time from the API as ISO 8601 UTC (yyyy-MM-ddTHH:mm:ssZ), or $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [object] $Value)

    if ($null -eq $Value -or [string]$Value -eq '') { return $null }
    if ($Value -is [datetime]) { $t = $Value.ToUniversalTime() }
    elseif ($Value -is [DateTimeOffset]) { $t = $Value.UtcDateTime }
    else {
        $parsed = [DateTimeOffset]::MinValue
        if (-not [DateTimeOffset]::TryParse([string]$Value, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$parsed)) { return $null }
        $t = $parsed.UtcDateTime
    }
    if ($t.Year -lt 2000) { return $null }
    $t.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [cultureinfo]::InvariantCulture)
}

function Get-WEYMdeInventoryHtml {
    <#
    .SYNOPSIS
    Returns the inventory report as one HTML file: assets/inventory-report.html with the data of this run.

    .DESCRIPTION
    The report opens in a sandboxed frame inside the Maester report, so it is one file with nothing loaded from
    the network. The page draws everything from the JSON in its report-data block and writes text with
    textContent, so a device, group or tag name cannot add markup. The JSON escapes <, > and &, so a value
    cannot end the script block. The page is the same as in the CrowdStrike Falcon pack of Alweys C//oud.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        # The data from Get-WEYMdeInventoryData.
        [Parameter(Mandatory)]
        [hashtable] $Data
    )

    $page = Get-Content -LiteralPath (Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'assets/inventory-report.html') -Raw -Encoding utf8
    $json = $Data | ConvertTo-Json -Depth 8 -Compress
    # Write <, > and & as JSON escapes (backslash, u and four hex digits), so no value can close the script block.
    $json = [regex]::Replace($json, '[<>&]', { param($match) '\' + 'u' + ([int][char]$match.Value).ToString('x4') })

    $open = '<script id="report-data" type="application/json">'
    $start = $page.IndexOf($open)
    $end = if ($start -ge 0) { $page.IndexOf('</script>', $start) }
    if ($start -lt 0 -or $end -lt 0) { throw "assets/inventory-report.html has no $open block." }
    $page.Substring(0, $start) + $open + $json + $page.Substring($end)
}
