function Invoke-WEYMdeRequest {
    <#
    .SYNOPSIS
    Sends a GET request to the Microsoft Defender for Endpoint API and returns every item of every page.

    .DESCRIPTION
    Reads only: the method is always GET. The host is the one Connect-WEYMde chose (api.security.microsoft.com
    or the region's), and a next page is followed only on that host, so the token is never sent elsewhere.
    A token about to expire is renewed first. Too many requests (429) are retried after the time the API asks
    for, up to three times; when it asks for more than two minutes, the request fails instead.

    A refused request throws an error whose message starts with the HTTP status, for example
    "403 Forbidden: ...", so a test can skip on a missing permission.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        # The API path: one of the three lists the pack reads.
        [Parameter(Mandatory)]
        [ValidatePattern('^/api/(machines|deviceavinfo|machines/[A-Za-z0-9]{1,64}/logonusers)\z')]
        [string] $Path,

        # OData query options, such as @{ '$top' = 10000 }.
        [hashtable] $Query = @{},

        # A guard against an endless loop.
        [ValidateRange(1, 1000)]
        [int] $MaximumPages = 100
    )

    $state = Get-MtConnectionState -Service WEY.MDE.Api
    if (-not $state) { throw 'Not connected to Microsoft Defender for Endpoint. Run Connect-Maester -Service WEY.MDE.Api first.' }
    $apiHost = [string]$state.ApiHost
    if ($apiHost -notmatch '^((us|eu|uk|au|swa|ina|aea)\.)?api\.security\.microsoft\.com$') { throw "The connection names an unexpected API host: $apiHost." }

    $pairs = foreach ($k in $Query.Keys) { [uri]::EscapeDataString([string]$k) + '=' + [uri]::EscapeDataString([string]$Query[$k]) }
    $uri = "https://$apiHost$Path" + $(if ($pairs) { '?' + ($pairs -join '&') } else { '' })

    $pages = 0
    while ($uri) {
        if ($state.ExpiresOn -and ([datetime]$state.ExpiresOn).ToUniversalTime() -lt [datetime]::UtcNow.AddMinutes(5)) {
            $token = Get-WEYMdeAccessToken -Credential $state
            $state['AccessToken'] = $token.AccessToken
            $state['ExpiresOn'] = $token.ExpiresOn
            Set-MtConnectionState -Service WEY.MDE.Api -Value $state -Tenant $state.TenantId -Account "App $($state.ClientId) ($apiHost)"
        }

        $attempt = 0
        $response = $null
        do {
            $attempt++
            $status = 0
            $headers = $null
            $response = Invoke-RestMethod -Method Get -Uri $uri -Authentication Bearer -Token $state.AccessToken -SkipHttpErrorCheck -StatusCodeVariable status -ResponseHeadersVariable headers -ErrorAction Stop
            $wait = 5
            if ($status -eq 429 -and $attempt -le 3) {
                if ($headers -and $headers['Retry-After']) { [int]::TryParse([string]@($headers['Retry-After'])[0], [ref]$wait) | Out-Null }
                if ($wait -le 120) { Start-Sleep -Seconds ([Math]::Max($wait, 1)) }
            }
        } while ($status -eq 429 -and $attempt -le 3 -and $wait -le 120)

        if ($status -lt 200 -or $status -ge 300) {
            $message = if ($response.error.message) { [string]$response.error.message } else { '' }
            $reason = switch ($status) { 400 { 'Bad Request' } 401 { 'Unauthorized' } 403 { 'Forbidden' } 404 { 'Not Found' } 429 { 'Too Many Requests' } default { 'Error' } }
            # /api/machines answers 404 when the tenant has no recent devices: an empty list, not an error.
            if ($status -eq 404 -and $Path -eq '/api/machines') { return }
            throw "$status ${reason}: GET $Path failed. $message".Trim()
        }

        if ($null -ne $response.value) { $response.value } else { $response }
        $pages++

        $next = [string]$response.'@odata.nextLink'
        $uri = $null
        if ($next) {
            $parsed = $null
            if (-not ([uri]::TryCreate($next, [System.UriKind]::Absolute, [ref]$parsed) -and $parsed.Scheme -eq 'https' -and $parsed.Host -eq $apiHost)) {
                throw "The API named a next page on another host ($next); it was not followed."
            }
            if ($pages -ge $MaximumPages) { throw "GET $Path returned more than $MaximumPages pages; stopped." }
            $uri = $next
        }
    }
}

function ConvertTo-WEYMdePlainText {
    <#
    .SYNOPSIS
    Returns a value from Defender as plain text for a result: without the characters that make markdown links,
    images, HTML, code or tables ([ ] ( ) < > ` |) and without line breaks.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Position = 0)]
        [AllowNull()]
        [object] $Text
    )

    ([string]$Text -replace '[\[\]()<>`|]', '' -replace '\s+', ' ').Trim()
}
