function ConvertTo-WEYFalconUtcText {
    <#
    .SYNOPSIS
    Returns a time from Falcon as ISO 8601 UTC text, or $null when it is empty, unreadable or a zero date.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        # The time, as text or already converted to a DateTime.
        [Parameter(Position = 0)]
        [AllowNull()]
        [object] $Time
    )

    $utc = [datetime]::MinValue
    if ($Time -is [datetime]) {
        $utc = if ($Time.Kind -eq [System.DateTimeKind]::Unspecified) { [datetime]::SpecifyKind($Time, [System.DateTimeKind]::Utc) } else { $Time.ToUniversalTime() }
    } elseif (-not [datetime]::TryParse([string]$Time, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]'AdjustToUniversal, AssumeUniversal', [ref]$utc)) {
        return $null
    }
    if ($utc.Year -lt 1971) { return $null }
    $utc.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [cultureinfo]::InvariantCulture)
}

function Get-WEYFalconLastUser {
    <#
    .SYNOPSIS
    Returns { Users; Failure }: the last signed-in user per host ID, and why some could not be read (or $null).

    .DESCRIPTION
    The host record has the last user (last_login_user, last_login_timestamp), so most hosts need no extra call.
    For desktop and server hosts whose record has none, it reads the recent interactive logins
    (Get-FalconHost -Login, Hosts: Read), which Falcon answers for 10 hosts per request, and takes the latest.

    The user is who signed in last, not the owner of the host. The name is kept as Falcon gives it: with the
    domain (DOMAIN\name) when Falcon has it there. A field Falcon leaves out gives no user, not an error.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # The host records from Get-FalconHost -Detailed.
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $HostRecord
    )

    $users = @{}
    $missing = [System.Collections.Generic.List[string]]::new()
    foreach ($h in $HostRecord) {
        $id = [string]$h.device_id
        $name = ([string]$h.last_login_user).Trim()
        if ($name) {
            $users[$id] = [pscustomobject]@{ User = $name; Seen = ConvertTo-WEYFalconUtcText $h.last_login_timestamp }
        } elseif ($id -match '^[a-fA-F0-9]{32}$' -and [string]$h.platform_name -in 'Windows', 'Mac', 'Linux') {
            $missing.Add($id)
        }
    }

    $failure = $null
    if ($missing.Count) {
        try {
            $read = Get-WEYFalconData -Command Get-FalconHost -Scope 'Hosts: Read' -Parameter @{ Id = $missing.ToArray(); Login = $true } -AllowPartial
            $failure = $read.Failure
            foreach ($item in $read.Items) {
                $id = [string]$item.device_id
                # The ISO text sorts by time; a login without a time comes last.
                $latest = @($item.recent_logins | Where-Object { ([string]$_.user_name).Trim() } |
                        ForEach-Object { [pscustomobject]@{ User = ([string]$_.user_name).Trim(); Seen = ConvertTo-WEYFalconUtcText $_.login_time } } |
                        Sort-Object { [string]$_.Seen } -Descending)
                if ($id -and $latest.Count) { $users[$id] = $latest[0] }
            }
        } catch {
            $failure = [string]$_.Exception.Message
        }
    }
    if ($failure) {
        $failure = if ($failure -match '\b403\b|access denied|authorization failed') { 'the API client may not read the login history (it needs the API scope Hosts: Read)' }
        elseif ($failure -match '\b429\b|rate limit|too many requests') { 'Falcon limited the number of requests; run the test again later' }
        else { "Falcon answered with an error: $(ConvertTo-WEYFalconPlainText $(if ($failure -match '"message":\s*"([^"]+)"') { $Matches[1] } else { $failure }))" }
    }
    [pscustomobject]@{ Users = $users; Failure = $failure }
}

function Get-WEYFalconInventoryData {
    <#
    .SYNOPSIS
    Reads the Falcon hosts, read-only, and returns them in the shape the inventory report draws
    (alweys-endpoint-inventory/1). Returns $null when the API client lacks Hosts: Read; the test is then skipped.

    .DESCRIPTION
    Reads the hosts with Get-FalconHost -Detailed -All (Hosts: Read). For names and sensor versions it also reads,
    when the API client may:

    - host groups (Host groups: Read), for group names;
    - prevention and sensor update policies (Prevention policies: Read, Sensor update policies: Read), for policy names;
    - the released sensor builds (Sensor update policies: Read), to tell a current sensor from an outdated one.

    A missing optional scope does not skip the test: the report shows IDs instead of names, or Unknown, and says
    which scope to add. Hidden hosts are left out, as in the Falcon console.

    With -IncludeUser each host also gets User and UserSeen, the last signed-in user. Without it no user is read
    or put in the data.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        # How many releases a sensor may be behind the latest (n) and still count as current.
        [ValidateRange(0, 2)]
        [int] $MaximumReleasesBehind = 2,

        # A host seen within this many days is active.
        [int] $ActiveDays = 7,

        # A host seen within this many days (and not active) is stale; older ones are inactive.
        [int] $StaleDays = 30,

        # Add the last signed-in user of each host. User names are personal data.
        [bool] $IncludeUser = $false
    )

    $read = Get-WEYFalconData -Command Get-FalconHost -Scope 'Hosts: Read' -Parameter @{ Detailed = $true; All = $true }
    if ($read.Skipped) { return $null }
    $hosts = @($read.Items | Where-Object { $_.device_id })
    $notes = [System.Collections.Generic.List[string]]::new()

    # Names of host groups and policies; without the scope the report shows a short ID.
    $groupNames = @{}
    $groups = Get-WEYFalconData -Command Get-FalconHostGroup -Scope 'Host groups: Read' -Parameter @{ Detailed = $true; All = $true } -Optional
    if ($groups.Skipped) { $notes.Add('Host group names need the API scope Host groups: Read; the report shows group IDs instead.') }
    foreach ($g in $groups.Items) { if ($g.id) { $groupNames[[string]$g.id] = [string]$g.name } }

    $policyNames = @{}
    $prevention = Get-WEYFalconData -Command Get-FalconPreventionPolicy -Scope 'Prevention policies: Read' -Parameter @{ Detailed = $true; All = $true } -Optional
    if ($prevention.Skipped) { $notes.Add('Prevention policy names need the API scope Prevention policies: Read; the report shows policy IDs instead.') }
    $sensorUpdate = Get-WEYFalconData -Command Get-FalconSensorUpdatePolicy -Scope 'Sensor update policies: Read' -Parameter @{ Detailed = $true; All = $true } -Optional
    if ($sensorUpdate.Skipped) { $notes.Add('Sensor update policy names and sensor versions need the API scope Sensor update policies: Read; the report shows policy IDs and every sensor as Unknown.') }
    # Each platform has its own default policy, all named platform_default.
    foreach ($p in @($prevention.Items) + @($sensorUpdate.Items)) {
        if ($p.id) { $policyNames[[string]$p.id] = if ([string]$p.name -eq 'platform_default') { "Default ($([string]$p.platform_name))" } else { [string]$p.name } }
    }

    # The oldest build that counts as current, per platform: the build tagged n-<MaximumReleasesBehind>.
    $oldestCurrent = @{}
    if (-not $sensorUpdate.Skipped) {
        $platforms = @($hosts | ForEach-Object { ([string]$_.platform_name).ToLowerInvariant() } | Where-Object { $_ -in 'windows', 'mac', 'linux' } | Sort-Object -Unique)
        foreach ($platform in $platforms) {
            $b = Get-WEYFalconData -Command Get-FalconBuild -Scope 'Sensor update policies: Read' -Parameter @{ Platform = $platform; Stage = 'prod' } -Optional
            $tagged = @{}
            foreach ($item in $b.Items) {
                if ([string]$item.build -match '^(\d+)\|n(?:-(\d))?\|') {
                    $k = [int]$(if ($Matches[2]) { $Matches[2] } else { 0 })
                    $n = [long]$Matches[1]
                    # A platform can have builds per architecture; the lowest counts.
                    if (-not $tagged.ContainsKey($k) -or $n -lt $tagged[$k]) { $tagged[$k] = $n }
                }
            }
            $limit = $tagged[$MaximumReleasesBehind]
            if (-not $limit -and $tagged.Count) { $limit = ($tagged.Values | Measure-Object -Minimum).Minimum }
            if ($limit) { $oldestCurrent[$platform] = [long]$limit }
        }
    }

    $lastUser = if ($IncludeUser) { Get-WEYFalconLastUser -HostRecord $hosts }
    if ($IncludeUser) {
        $without = @($hosts | Where-Object { -not $lastUser.Users.ContainsKey([string]$_.device_id) }).Count
        if ($lastUser.Failure) {
            $notes.Add("Last signed-in users could not be read completely: $($lastUser.Failure). $without of $($hosts.Count) hosts have no user data.")
        } elseif ($without) {
            $notes.Add("Falcon gave no last signed-in user for $without of $($hosts.Count) hosts.")
        }
    }

    $items = foreach ($h in $hosts) {
        $platform = [string]$h.platform_name
        $version = [string]$h.agent_version
        $state = 'Unknown'
        $limit = $oldestCurrent[$platform.ToLowerInvariant()]
        if ($limit -and $version -match '^\d+\.\d+\.(\d+)') { $state = if ([long]$Matches[1] -ge $limit) { 'Current' } else { 'Outdated' } }

        $seen = $h.last_seen
        $lastSeen = if ($seen -is [datetime]) { $seen.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") } elseif ($seen) { [string]$seen } else { $null }

        $status = switch ([string]$h.status) {
            'normal' { 'Normal' }
            'contained' { 'Contained' }
            'containment_pending' { 'Containment pending' }
            'lift_containment_pending' { 'Lift containment pending' }
            '' { $null }
            default { (Get-Culture).TextInfo.ToTitleCase(([string]$h.status -replace '_', ' ')) }
        }
        $rfm = switch ([string]$h.reduced_functionality_mode) { 'yes' { $true } 'no' { $false } default { $null } }

        $preventionId = [string]$h.device_policies.prevention.policy_id
        $sensorId = [string]$h.device_policies.sensor_update.policy_id
        $os = if ($h.os_version) { [string]$h.os_version } elseif ($h.os_product_name) { [string]$h.os_product_name } else { $null }
        $tags = @($h.tags | Where-Object { $_ } | ForEach-Object { [string]$_ -replace '^FalconGroupingTags/', 'Falcon: ' -replace '^SensorGroupingTags/', 'Sensor: ' })

        $item = [ordered]@{
            Name          = $(if ($h.hostname) { [string]$h.hostname } else { [string]$h.device_id })
            Platform      = $(if ($platform) { $platform } else { $null })
            Os            = $os
            Type          = $(if ($h.product_type_desc) { [string]$h.product_type_desc } else { $null })
            SensorVersion = $version
            SensorState   = $state
            LastSeen      = $lastSeen
            Status        = $status
            Rfm           = $rfm
            PolicyA       = $(if ($preventionId) { if ($policyNames[$preventionId]) { $policyNames[$preventionId] } else { 'ID ' + $preventionId.Substring(0, [Math]::Min(8, $preventionId.Length)) } } else { $null })
            PolicyB       = $(if ($sensorId) { if ($policyNames[$sensorId]) { $policyNames[$sensorId] } else { 'ID ' + $sensorId.Substring(0, [Math]::Min(8, $sensorId.Length)) } } else { $null })
            Groups        = @($h.groups | Where-Object { $_ } | ForEach-Object { $id = [string]$_; if ($groupNames[$id]) { $groupNames[$id] } else { 'ID ' + $id.Substring(0, [Math]::Min(8, $id.Length)) } })
            Tags          = $tags
            # Falcon has no simple sensor health or exposure level in the host record.
            Health        = $null
            Risk          = $null
        }
        # Only when asked for: otherwise the report's data has no user fields at all.
        if ($IncludeUser) {
            $user = $lastUser.Users[[string]$h.device_id]
            $item['User'] = $(if ($user) { $user.User } else { $null })
            $item['UserSeen'] = $(if ($user) { $user.Seen } else { $null })
        }
        $item
    }

    $state = Get-MtConnectionState -Service WEY.FALCON.Api
    $tenant = "Falcon $($state.Cloud) ($(([uri][string]$state.Hostname).Host))"
    if ($state.MemberCid) { $tenant += ", member CID $($state.MemberCid)" }

    @{
        Schema        = 'alweys-endpoint-inventory/1'
        Product       = 'CrowdStrike Falcon'
        Tenant        = $tenant
        Generated     = [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
        ActiveDays    = $ActiveDays
        StaleDays     = $StaleDays
        UsersIncluded = $IncludeUser
        SensorRule    = $(if ($MaximumReleasesBehind -eq 0) { 'the latest release (n)' } else { "n-$MaximumReleasesBehind or newer" })
        Labels        = [ordered]@{ Sensor = 'Sensor'; Status = 'Containment'; Rfm = 'Reduced functionality mode'; PolicyA = 'Prevention policy'; PolicyB = 'Sensor update policy'; Group = 'Host group'; Health = 'Sensor health'; Risk = 'Exposure risk' }
        Notes         = @($notes)
        Hosts         = @($items)
    }
}

function Get-WEYFalconInventoryHtml {
    <#
    .SYNOPSIS
    Returns the inventory report as one HTML file: assets/inventory-report.html with the data of this run.

    .DESCRIPTION
    The report opens in a sandboxed frame inside the Maester report, so it is one file with nothing loaded from
    the network. The page draws everything from the JSON in its report-data block and writes text with
    textContent, so a host or group name cannot add markup. The JSON escapes <, > and &, so a value cannot end
    the script block.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        # The data from Get-WEYFalconInventoryData.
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
