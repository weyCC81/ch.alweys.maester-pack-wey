function Connect-WEYVdcModule {
    <#
    .SYNOPSIS
    Makes sure the VeeamDataCloud module that is loaded now holds the sign-in of Connect-WEYVdc, and returns the
    connection settings.

    .DESCRIPTION
    The module keeps its session inside the module. When the loaded copy still holds it, nothing is sent. Otherwise
    the token that Maester keeps is handed to the module again, without a new sign-in. A browser sign-in cannot be
    handed over again, and an expired sign-in cannot be renewed: the running test is then skipped and says so.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $state = Get-MtConnectionState -Service WEY.VDC.Api
    if (-not $state) { throw 'Not connected to Veeam Data Cloud. Run Connect-Maester -Service WEY.VDC.Api first.' }

    $connection = Get-VeeamVdcConnection
    if (-not $connection -or $connection.ConnectedAt -ne $state.ConnectedAt) {
        if (-not $state.AuthToken) {
            Add-MtTestResultDetail -SkippedBecause Custom -SkippedCustomReason 'The Veeam Data Cloud browser sign-in is no longer loaded. Run Connect-Maester -Service WEY.VDC.Api again. A run from the folder of the pack (Invoke-MtTest -Path) needs AuthToken instead of Browser.'
            return
        }
        Connect-VeeamDataCloud -AuthToken $state.AuthToken -SkipValidation -ShowBanner $false -WarningAction SilentlyContinue
        $connection = Get-VeeamVdcConnection
        $state.ConnectedAt = $connection.ConnectedAt
    }
    if ([string]$connection.OrganizationId -ne $state.OrganizationId) {
        throw 'The VeeamDataCloud module is signed in to another organisation than Connect-Maester was. Connect again.'
    }
    $state
}

function Invoke-WEYVdcRead {
    <#
    .SYNOPSIS
    Reads one kind of object through the VeeamDataCloud module. A sign-in that has expired, or a portal role that may
    not read this, skips the running test with the reason; any other error is thrown.
    #>
    [CmdletBinding()]
    param(
        # What to read. The first three belong to one workload tenant, the others to the organisation.
        [Parameter(Mandatory)]
        [ValidateSet('backup jobs', 'notification settings', 'backup repositories', 'workload tenants', 'portal users', 'subscriptions')]
        [string] $What,

        # The workload tenant to read from.
        [string] $WorkloadTenantId
    )

    $reason = $null
    try {
        switch ($What) {
            'backup jobs' { Get-VeeamVdcBackupJob -WorkloadTenantId $WorkloadTenantId -ErrorAction Stop }
            'notification settings' { Get-VeeamVdcNotificationSetting -WorkloadTenantId $WorkloadTenantId -ErrorAction Stop }
            'backup repositories' { Get-VeeamVdcRepository -WorkloadTenantId $WorkloadTenantId -ErrorAction Stop }
            'workload tenants' { Get-VeeamVdcWorkloadTenant -ErrorAction Stop }
            'portal users' { Get-VeeamVdcUser -ErrorAction Stop }
            'subscriptions' { Get-VeeamVdcSubscription -ErrorAction Stop }
        }
    } catch {
        $message = [string]$_.Exception.Message
        # The module gives no error codes; these are its own texts.
        if ($message -match '\(HTTP 401\)|session expired at|session is not authenticated') {
            $reason = 'The Veeam Data Cloud sign-in has expired: it is valid for 30 minutes. Run Connect-Maester -Service WEY.VDC.Api again, then this test.'
        } elseif ($message -match '\(HTTP 403\)') {
            $reason = "The signed-in user may not read the $What in Veeam Data Cloud. Sign in with a user whose portal role may."
        } else { throw }
    }
    if ($reason) { Add-MtTestResultDetail -SkippedBecause Custom -SkippedCustomReason $reason }
}

function Get-WEYVdcTenant {
    <#
    .SYNOPSIS
    Returns the workload tenants in scope of the connection: all of the organisation, or the one it is limited to.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # Only workload tenants of this type, such as M365.
        [string] $Type
    )

    $state = Connect-WEYVdcModule
    $tenants = @(Invoke-WEYVdcRead -What 'workload tenants')
    foreach ($t in ($tenants | Sort-Object displayName, id)) {
        if ($state.WorkloadTenantId -and [string]$t.id -ne $state.WorkloadTenantId) { continue }
        if ($Type -and [string]$t.type -ne $Type) { continue }
        $name = @($t.displayName, $t.M365Name, $t.id) | Where-Object { $_ } | Select-Object -First 1
        [pscustomobject]@{
            Id                 = [string]$t.id
            Name               = ConvertTo-WEYVdcPlainText $name
            Type               = [string]$t.type
            M365OrganizationId = [string]$t.M365OrganizationId
            SubscriptionId     = [string]$t.subscriptionId
            Organization       = ConvertTo-WEYVdcPlainText $state.OrganizationName
        }
    }
}

function Get-WEYVdcTenantItem {
    <#
    .SYNOPSIS
    Reads one kind of object for one Microsoft 365 tenant, and refuses an object that names another tenant.

    .DESCRIPTION
    The tenant is always named in the call; the module's default tenant is never used.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Tenant,

        [Parameter(Mandatory)]
        [ValidateSet('BackupJob', 'NotificationSetting', 'Repository')]
        [string] $Kind
    )

    $id = $Tenant.Id
    # An empty ID would make the module fall back to its default tenant.
    if (-not $id) { throw 'Veeam Data Cloud returned a workload tenant without an ID.' }
    $what = switch ($Kind) { 'BackupJob' { 'backup jobs' } 'NotificationSetting' { 'notification settings' } 'Repository' { 'backup repositories' } }
    $items = @(Invoke-WEYVdcRead -What $what -WorkloadTenantId $id)
    foreach ($item in $items) {
        if ($null -eq $item) { continue }
        $foreign = [string]$item.WorkloadTenantId -ne $id
        # A notification setting also carries Veeam's own ID of the Microsoft 365 organisation.
        if ($Kind -eq 'NotificationSetting' -and $item.tenantId -and $Tenant.M365OrganizationId -and [string]$item.tenantId -ne $Tenant.M365OrganizationId) { $foreign = $true }
        if ($foreign) { throw "Veeam Data Cloud returned data of another tenant for the workload tenant $id. Nothing of it is shown." }
        $item
    }
}

function Assert-WEYVdcField {
    <#
    .SYNOPSIS
    Throws when an object from the portal lacks a field the test needs, so a change of the portal's internal API gives
    an error and never a wrong Passed or Failed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object] $InputObject,

        [Parameter(Mandatory)]
        [string[]] $Name
    )

    foreach ($n in $Name) {
        if ($null -eq $InputObject -or -not $InputObject.PSObject.Properties[$n]) {
            throw "Veeam Data Cloud no longer returns the field '$n' that this test reads. The portal's internal API may have changed: look for a newer version of this pack."
        }
    }
}

function ConvertTo-WEYVdcUtcDate {
    <#
    .SYNOPSIS
    Turns a date from the portal into a UTC date, or $null when there is none.
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter(Position = 0)]
        [AllowNull()]
        [object] $Value
    )

    if ($null -eq $Value -or "$Value" -eq '') { return $null }
    if ($Value -is [datetime]) {
        if ($Value.Kind -eq [DateTimeKind]::Unspecified) { return [datetime]::SpecifyKind($Value, [DateTimeKind]::Utc) }
        return $Value.ToUniversalTime()
    }
    [DateTimeOffset]::Parse([string]$Value, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime
}

function ConvertTo-WEYVdcInstanceId {
    <#
    .SYNOPSIS
    Returns an ID from the portal as an instance ID that the engine accepts and that stays the same from run to run.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string] $Id
    )

    if ($Id -match '^[A-Za-z0-9][A-Za-z0-9._-]{0,99}\z') { return $Id.ToLowerInvariant() }
    # Any other ID is hashed, so two IDs never become the same one.
    $hash = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Id))
    'id-' + [System.Convert]::ToHexString($hash).Substring(0, 32).ToLowerInvariant()
}

function ConvertTo-WEYVdcPlainText {
    <#
    .SYNOPSIS
    Returns a name from Veeam Data Cloud as plain text for a result title or field: without the characters that make
    markdown links, images, HTML, code or tables ([ ] ( ) < > ` |) and without line breaks.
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
