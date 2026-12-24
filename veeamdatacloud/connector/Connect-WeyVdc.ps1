function Connect-WEYVdc {
    <#
    .SYNOPSIS
    Connects this pack to the Veeam Data Cloud portal, with a portal sign-in token or by browser, through the
    VeeamDataCloud module.

    .DESCRIPTION
    Connect-Maester -Service WEY.VDC.Api calls it. Its parameters come from -ServiceSetting, from
    Connections.WEY.VDC.Api in maester-config.json, or from MAESTER_WEY_VDC_API_<NAME> environment variables.
    Keep the token out of maester-config.json.

    Pass either Browser or AuthToken. Browser opens Edge, Chrome, Brave or Chromium with a temporary profile that is
    deleted afterwards; the password and the one-time code stay in the browser. AuthToken is the value of the
    auth-token cookie of cloud.veeam.com. Either way the sign-in is valid for 30 minutes.

    A sign-in belongs to one Veeam Data Cloud organisation. The tests cover every Microsoft 365 tenant in it, or only
    the one given with WorkloadTenantId.

    .EXAMPLE
    Connect-Maester -Service WEY.VDC.Api -ServiceSetting @{ Browser = $true }

    .EXAMPLE
    Connect-Maester -Service WEY.VDC.Api -ServiceSetting @{ AuthToken = (Read-Host -AsSecureString 'auth-token') }

    .EXAMPLE
    Connect-Maester -Service WEY.VDC.Api -ServiceSetting @{ Browser = $true; WorkloadTenantId = '<workload tenant ID>' }
    #>
    [CmdletBinding()]
    param(
        # The value of the portal's auth-token cookie, as a SecureString or a string.
        [object] $AuthToken,

        # Sign in with a browser window. $true, or 'true' from an environment variable.
        [object] $Browser = $false,

        # Check only this workload tenant (one Microsoft 365 tenant). By default, every one of the organisation.
        [string] $WorkloadTenantId
    )

    # First forget the last connection: when this one fails, no test may go on with another customer's sign-in.
    Disconnect-WEYVdc

    # Spaces or a line break around a pasted token are removed.
    $plain = if ($AuthToken -is [securestring]) { [System.Net.NetworkCredential]::new('', $AuthToken).Password } else { [string]$AuthToken }
    $plain = $plain.Trim()
    $useBrowser = "$Browser" -in 'true', '1', 'yes'
    if (-not $plain -and -not $useBrowser) {
        throw 'Pass Browser = $true to sign in with a browser, or AuthToken with the auth-token cookie of cloud.veeam.com.'
    }

    $WorkloadTenantId = ([string]$WorkloadTenantId).Trim()
    $secureToken = $null
    $signIn = @{ ShowBanner = $false }
    if ($plain) {
        $secureToken = ConvertTo-SecureString -String $plain -AsPlainText -Force
        $plain = $null
        $signIn['AuthToken'] = $secureToken
    } else {
        $signIn['Browser'] = $true
        # A temporary profile: no portal cookie stays on the disk.
        $signIn['PrivateSession'] = $true
    }

    # Connect-VeeamDataCloud checks the sign-in (GET /api/me) and reads the workload tenants.
    Connect-VeeamDataCloud @signIn
    $connection = Get-VeeamVdcConnection

    if ($WorkloadTenantId) {
        $known = @(Get-VeeamVdcWorkloadTenant | Where-Object { [string]$_.id -eq $WorkloadTenantId })
        if ($known.Count -eq 0) {
            Disconnect-VeeamDataCloud -Confirm:$false
            throw "The workload tenant '$WorkloadTenantId' is not in the organisation this sign-in belongs to."
        }
    }

    $organization = if ($connection.OrganizationName) { [string]$connection.OrganizationName } else { [string]$connection.OrganizationId }
    # The token is kept as a SecureString in this session only; it is never written to a file or a report.
    # A browser sign-in is held by the module alone, which does not hand it out.
    Set-MtConnectionState -Value @{
        AuthToken        = $secureToken
        OrganizationId   = [string]$connection.OrganizationId
        OrganizationName = $organization
        WorkloadTenantId = $WorkloadTenantId
        ConnectedAt      = $connection.ConnectedAt
    } -Tenant $organization -Account ([string]$connection.Email)
}

function Test-WEYVdc {
    <#
    .SYNOPSIS
    Returns $true when Connect-WEYVdc has run in this session. Tests that need WEY.VDC.Api are skipped otherwise.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    [bool](Get-MtConnectionState)
}

function Disconnect-WEYVdc {
    <#
    .SYNOPSIS
    Forgets the Veeam Data Cloud connection of this pack, in Maester and in the VeeamDataCloud module.

    .DESCRIPTION
    A sign-in that the user made themselves with Connect-VeeamDataCloud is left alone. The portal offers no way to
    revoke the token that this pack knows of: it stays valid until its 30 minutes are over.
    #>
    [CmdletBinding()]
    param()

    $state = Get-MtConnectionState
    $connection = Get-VeeamVdcConnection
    if ($state -and $connection -and $connection.ConnectedAt -eq $state.ConnectedAt) {
        Disconnect-VeeamDataCloud -Confirm:$false
    }
    Clear-MtConnectionState
}
