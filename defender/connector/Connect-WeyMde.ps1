function Connect-WEYMde {
    <#
    .SYNOPSIS
    Connects this pack to the Microsoft Defender for Endpoint API with an app registration (client credentials).

    .DESCRIPTION
    Connect-Maester -Service WEY.MDE.Api calls it. Its parameters come from -ServiceSetting, from
    Connections.WEY.MDE.Api in maester-config.json, or from MAESTER_WEY_MDE_API_<NAME> environment variables.
    Keep the secret out of maester-config.json: pass it with -ServiceSetting or the
    MAESTER_WEY_MDE_API_CLIENTSECRET environment variable, or use a certificate.

    The app registration needs one application permission, read-only: WindowsDefenderATP (APIs my organization
    uses > WindowsDefenderATP) > Machine.Read.All, with admin consent. It works with Microsoft Defender for
    Business and with Defender for Endpoint Plan 1 and Plan 2.

    The token is asked for once here (a wrong tenant, client, secret or certificate fails at once) and renewed
    by Renew-WEYMde before it expires.

    .EXAMPLE
    Connect-Maester -Service WEY.MDE.Api -ServiceSetting @{ TenantId = '<tenant id>'; ClientId = '<client id>'; ClientSecret = (Read-Host -AsSecureString 'Client secret') }

    .EXAMPLE
    Connect-Maester -Service WEY.MDE.Api -ServiceSetting @{ TenantId = '<tenant id>'; ClientId = '<client id>'; CertificateThumbprint = '<thumbprint>'; Region = 'EU' }
    #>
    [CmdletBinding()]
    param(
        # The directory (tenant) ID, or a verified domain of the tenant.
        [Parameter(Mandatory)]
        [string] $TenantId,

        # The application (client) ID of the app registration.
        [Parameter(Mandatory)]
        [string] $ClientId,

        # A client secret of the app, as a SecureString or a string. Or use a certificate.
        [object] $ClientSecret,

        # The thumbprint of a certificate of the app with its private key, in Cert:\CurrentUser\My or Cert:\LocalMachine\My.
        [string] $CertificateThumbprint,

        # A certificate of the app with its private key, as an X509Certificate2.
        [System.Security.Cryptography.X509Certificates.X509Certificate2] $Certificate,

        # The API host: Global (api.security.microsoft.com, the default) or the one of the tenant's data region.
        [ValidateSet('Global', 'US', 'EU', 'UK', 'AU')]
        [string] $Region = 'Global'
    )

    # Spaces or a line break around a pasted value make the token request fail, so they are removed.
    $TenantId = $TenantId.Trim()
    $ClientId = $ClientId.Trim()
    if ($TenantId -notmatch '^([0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}|[A-Za-z0-9][A-Za-z0-9.-]{0,252}\.[A-Za-z]{2,63})$') { throw 'TenantId must be the directory (tenant) ID or a verified domain of the tenant.' }
    if ($ClientId -notmatch '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$') { throw 'ClientId must be the application (client) ID of the app registration, a GUID.' }

    $credential = @{ TenantId = $TenantId; ClientId = $ClientId; Region = $Region }
    if ($Certificate -or $CertificateThumbprint) {
        if (-not $Certificate) {
            $thumbprint = ($CertificateThumbprint -replace '[^0-9a-fA-F]', '').ToUpperInvariant()
            $Certificate = @(Get-ChildItem -Path "Cert:\CurrentUser\My\$thumbprint", "Cert:\LocalMachine\My\$thumbprint" -ErrorAction SilentlyContinue | Where-Object HasPrivateKey) | Select-Object -First 1
            if (-not $Certificate) { throw "No certificate with the thumbprint $thumbprint and its private key was found in Cert:\CurrentUser\My or Cert:\LocalMachine\My." }
        }
        if (-not $Certificate.HasPrivateKey) { throw 'The certificate has no private key, so it cannot sign the token request.' }
        $credential['Certificate'] = $Certificate
    } elseif ($ClientSecret) {
        $plain = if ($ClientSecret -is [securestring]) { [System.Net.NetworkCredential]::new('', $ClientSecret).Password } else { [string]$ClientSecret }
        $plain = $plain.Trim()
        if (-not $plain) { throw 'ClientSecret is empty.' }
        $credential['ClientSecret'] = ConvertTo-SecureString -String $plain -AsPlainText -Force
        $plain = $null
    } else {
        throw 'Pass a ClientSecret, a CertificateThumbprint or a Certificate of the app registration.'
    }

    $token = Get-WEYMdeAccessToken -Credential $credential
    $state = $credential + @{ AccessToken = $token.AccessToken; ExpiresOn = $token.ExpiresOn; ApiHost = (Get-WEYMdeApiHost -Region $Region) }
    if (-not (@($token.Roles) -contains 'Machine.Read.All')) {
        Write-Warning "The token of the app $ClientId has no Machine.Read.All role. Add the application permission WindowsDefenderATP > Machine.Read.All to the app and grant admin consent; until then the inventory test is skipped."
    }
    # Secret, certificate and token are kept in this session only; they are never written to a file or a report.
    Set-MtConnectionState -Value $state -Tenant $TenantId -Account "App $ClientId ($($state.ApiHost))"
}

function Renew-WEYMde {
    <#
    .SYNOPSIS
    Asks for a new access token shortly before the current one expires. Maester calls it from Connect-Maester and before the tests run.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Maester names the connector function Renew.')]
    [CmdletBinding()]
    param()

    $state = Get-MtConnectionState
    if (-not $state) { return }
    $token = Get-WEYMdeAccessToken -Credential $state
    $state['AccessToken'] = $token.AccessToken
    $state['ExpiresOn'] = $token.ExpiresOn
    Set-MtConnectionState -Value $state -Tenant $state.TenantId -Account "App $($state.ClientId) ($($state.ApiHost))"
}

function Test-WEYMde {
    <#
    .SYNOPSIS
    Returns $true when Connect-WEYMde has run in this session. Tests that need WEY.MDE.Api are skipped otherwise.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $state = Get-MtConnectionState
    [bool]($state -and $state.AccessToken)
}

function Disconnect-WEYMde {
    <#
    .SYNOPSIS
    Forgets the Defender for Endpoint connection of this pack: the token, the secret and the certificate.
    #>
    [CmdletBinding()]
    param()

    Clear-MtConnectionState
}

function Get-WEYMdeApiHost {
    <#
    .SYNOPSIS
    Returns the Defender for Endpoint API host of a region.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [ValidateSet('Global', 'US', 'EU', 'UK', 'AU')]
        [string] $Region = 'Global'
    )

    switch ($Region) {
        'US' { 'api-us.security.microsoft.com' }
        'EU' { 'api-eu.security.microsoft.com' }
        'UK' { 'api-uk.security.microsoft.com' }
        'AU' { 'api-au.security.microsoft.com' }
        default { 'api.security.microsoft.com' }
    }
}

function Get-WEYMdeAccessToken {
    <#
    .SYNOPSIS
    Asks Microsoft Entra ID for an app-only token for the Defender for Endpoint API (client credentials).

    .DESCRIPTION
    Sends one POST to login.microsoftonline.com, the token endpoint of the tenant. It changes nothing in the
    tenant. The audience is https://api.securitycenter.microsoft.com, which the WindowsDefenderATP permissions
    are issued for. With a certificate the request carries a client assertion signed with its private key.
    Returns the token, its expiry and the roles (application permissions) in it.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # TenantId, ClientId and either ClientSecret or Certificate.
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Credential
    )

    $tokenUri = 'https://login.microsoftonline.com/' + [uri]::EscapeDataString([string]$Credential.TenantId) + '/oauth2/v2.0/token'
    $body = @{
        client_id  = [string]$Credential.ClientId
        scope      = 'https://api.securitycenter.microsoft.com/.default'
        grant_type = 'client_credentials'
    }
    if ($Credential.Certificate) {
        $body['client_assertion_type'] = 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer'
        $body['client_assertion'] = New-WEYMdeClientAssertion -Certificate $Credential.Certificate -ClientId $Credential.ClientId -Audience $tokenUri
    } else {
        $body['client_secret'] = [System.Net.NetworkCredential]::new('', $Credential.ClientSecret).Password
    }

    try {
        $response = Invoke-RestMethod -Method Post -Uri $tokenUri -Body $body -ContentType 'application/x-www-form-urlencoded' -ErrorAction Stop
    } catch {
        $detail = $_.ErrorDetails.Message
        $why = if ($detail) { try { ($detail | ConvertFrom-Json).error_description -replace '\s*Trace ID:.*$', '' } catch { $null } }
        throw "Microsoft Entra ID did not issue a token for the app $($Credential.ClientId) in the tenant $($Credential.TenantId). Check the tenant, the client ID and the secret or certificate. $why".Trim()
    } finally {
        $body = $null
    }

    # The roles claim lists the application permissions the token carries.
    $roles = @()
    try {
        $payload = $response.access_token.Split('.')[1].Replace('-', '+').Replace('_', '/')
        $payload += '=' * ((4 - $payload.Length % 4) % 4)
        $roles = @(([System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json).roles)
    } catch {
        Write-Verbose "The token could not be read for its roles: $($_.Exception.Message)"
    }

    [pscustomobject]@{
        AccessToken = ConvertTo-SecureString -String $response.access_token -AsPlainText -Force
        ExpiresOn   = [datetime]::UtcNow.AddSeconds([int]$response.expires_in - 60)
        Roles       = $roles
    }
}

function New-WEYMdeClientAssertion {
    <#
    .SYNOPSIS
    Returns a client assertion (a JWT signed with the app's certificate, RS256) for the token request.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2] $Certificate,

        [Parameter(Mandatory)]
        [string] $ClientId,

        # The token endpoint the assertion is for.
        [Parameter(Mandatory)]
        [string] $Audience
    )

    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $header = [ordered]@{ alg = 'RS256'; typ = 'JWT'; x5t = (ConvertTo-WEYMdeBase64Url -Bytes $Certificate.GetCertHash()) } | ConvertTo-Json -Compress
    $claims = [ordered]@{ aud = $Audience; iss = $ClientId; sub = $ClientId; jti = [guid]::NewGuid().ToString(); nbf = $now - 30; exp = $now + 300 } | ConvertTo-Json -Compress
    $unsigned = (ConvertTo-WEYMdeBase64Url -Bytes ([System.Text.Encoding]::UTF8.GetBytes($header))) + '.' + (ConvertTo-WEYMdeBase64Url -Bytes ([System.Text.Encoding]::UTF8.GetBytes($claims)))
    $rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($Certificate)
    if (-not $rsa) { throw 'The certificate has no RSA private key.' }
    $signature = $rsa.SignData([System.Text.Encoding]::UTF8.GetBytes($unsigned), [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $unsigned + '.' + (ConvertTo-WEYMdeBase64Url -Bytes $signature)
}

function ConvertTo-WEYMdeBase64Url {
    <#
    .SYNOPSIS
    Returns bytes as base64url (RFC 4648, without padding), as a JWT needs them.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [byte[]] $Bytes)

    [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}
