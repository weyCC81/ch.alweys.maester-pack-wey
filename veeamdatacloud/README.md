![Veeam Data Cloud Maester pack by Alweys C//oud](assets/banner.png)

# Veeam Data Cloud Maester pack

**by [Alweys C//oud](https://www.alweys.ch): ensure that your cloud is always oriented the right way.**

> **Preview.** Veeam Data Cloud has no public API. This pack uses the
> [VeeamDataCloud](https://www.powershellgallery.com/packages/VeeamDataCloud) module, which reads the internal API of
> the portal. That API can change without notice, and tests can then stop working until the module is updated.

A [Maester Pack](https://maester.dev/docs/next/packs) that checks the **configuration** of a
[Veeam Data Cloud](https://cloud.veeam.com) organisation. It changes nothing. It does not monitor whether backups
succeed: use the notifications of Veeam Data Cloud for that, which this pack checks are turned on.

Not made by or affiliated with Veeam.

## Try it

```powershell
Install-MtPack weyCC81/ch.alweys.maester-pack-wey/veeamdatacloud
```

Connect with a user of the Veeam Data Cloud portal, then run:

```powershell
# Sign in with a browser window (Edge, Chrome, Brave or Chromium)
Connect-Maester -Service WEY.VDC.Api -ServiceSetting @{ Browser = $true }

# Or pass the auth-token cookie of cloud.veeam.com from a browser that is signed in
Connect-Maester -Service WEY.VDC.Api -ServiceSetting @{ AuthToken = (Read-Host -AsSecureString 'auth-token') }

Invoke-Maester -Pack WEY.VDC -SkipBuiltIn
```

Without a connection the tests are skipped.

## Sign-in

- A sign-in is valid for **30 minutes**. After that the tests are skipped and say so: connect again.
- With `Browser` the password and the one-time code stay in the browser. It uses a temporary profile, which is deleted
  after the sign-in.
- **Not for scheduled runs.** The module can also sign in with a stored password and TOTP secret, but that is
  experimental, and the two together are all an attacker needs. The pack does not offer it.
- Treat the token like a password, and keep it out of `maester-config.json`. Disconnect-Maester makes this computer
  forget it, but it stays valid until its 30 minutes are over.

## Several customers

A sign-in belongs to one Veeam Data Cloud organisation, so one connection never shows another organisation. The tests
cover every Microsoft 365 tenant in it. To check only one, add its workload tenant ID:

```powershell
Connect-Maester -Service WEY.VDC.Api -ServiceSetting @{ Browser = $true; WorkloadTenantId = '<workload tenant ID>' }
```

Results carry the fields **Organization** and **Tenant** to group and filter by. MP.WEY.VDC.1004 always covers the
whole organisation, because portal administrators belong to it and not to a tenant.

## Tests

| ID | What it checks |
| --- | --- |
| MP.WEY.VDC.1001 | One result per backup job: it is enabled and has a next run. A Microsoft 365 tenant without a job fails |
| MP.WEY.VDC.1002 | One result per Microsoft 365 tenant: at least one recipient is emailed when a backup fails |
| MP.WEY.VDC.1003 | One result per repository: encrypted, keeps backups at least one year, in an allowed region (every region by default) |
| MP.WEY.VDC.1004 | One result for the organisation: two to four portal administrators |
| MP.WEY.VDC.1005 | One result per subscription: not expired, and at least 30 days left |

The results list the email addresses of notification recipients (1002) and portal administrators (1004). These are
personal data: share the report accordingly.

Change the settings in your `maester-config.json`, or leave out a result by its ID:

```json
{
  "TestSettings": [
    { "Id": "MP.WEY.VDC.1003", "Parameters": { "MinimumRetentionYears": 3, "AllowedRegions": ["switzerlandnorth"] } },
    { "Id": "MP.WEY.VDC.1004", "Parameters": { "MinimumAdmins": 2, "MaximumAdmins": 6 } },
    { "Id": "MP.WEY.VDC.1005", "Parameters": { "MinimumDaysLeft": 60 } }
  ]
}
```

## What the pack reaches

`Uses` in [maester-pack.json](maester-pack.json) declares it, and Install-MtPack shows it before installing:

- **Service**: `WEY.VDC.Api`, the pack's own connector ([connector/Connect-WeyVdc.ps1](connector/Connect-WeyVdc.ps1)).
- **Module**: VeeamDataCloud 0.2.0-preview from the PowerShell Gallery, saved and pinned by Maester at install. The
  pack uses only its sign-in and reading commands: `Connect-VeeamDataCloud`, `Disconnect-VeeamDataCloud`,
  `Get-VeeamVdcConnection`, `Get-VeeamVdcWorkloadTenant`, `Get-VeeamVdcBackupJob`, `Get-VeeamVdcNotificationSetting`,
  `Get-VeeamVdcRepository`, `Get-VeeamVdcUser` and `Get-VeeamVdcSubscription`.
- **Network**: `cloud.veeam.com`, through the module. `auth.cloud.veeam.com` and `login.veeam.com` are the sign-in
  pages the browser opens.
- **Tenant writes and Graph scopes**: none.

## Leaving preview

When the VeeamDataCloud module leaves preview:

1. Release the module with a **higher number** than 0.2.0, such as 1.0.0. Maester saves `0.2.0-preview` and `0.2.0` in
   the same folder, so a computer that has the preview would keep using it.
2. Set the new version in `Uses.Modules` of `maester-pack.json`.
3. Raise `Version` of the pack, for example to 1.0.0, and write it in `CHANGELOG.md`.
4. Remove the preview notices: `Description` in `maester-pack.json`, `Summary` in `maester-pack.guide.json` and the
   box at the top of this file. Update the module version in the guide and in "What the pack reaches", and delete this
   section.
5. Run `Test-MtPack .` and `Invoke-MtTest -Path .`.

The folder, the ID, the Guid, the code, the service name and the test IDs stay as they are.

## Develop

```powershell
Install-PSResource VeeamDataCloud -Version 0.2.0-preview
Test-MtPack .
Invoke-MtTest -Path .
```

`Invoke-MtTest -Path` loads the module afresh, and a browser sign-in is lost with the old copy. To run the tests
connected from the folder, connect with `AuthToken`; with `Browser`, install the pack from the folder first.

Write what changed under `## Unreleased` in [CHANGELOG.md](CHANGELOG.md) and raise `Version` in
`maester-pack.json`. A test is a Maester native test: see
[Writing native tests](https://maester.dev/docs/next/writing-tests/) and
[Writing a pack](https://maester.dev/docs/next/packs/writing-a-pack).

## Files

| Path | What it is |
| --- | --- |
| `maester-pack.json` | The manifest: ID, code, version, the suite, helpers, the connector and what the pack uses |
| `maester-pack.guide.json` | How to install, connect and run, for the pack's page on packs.maester.cloud |
| `tests/` | The suite: `suite.json`, and one `Test.<ID>.ps1` and `Test.<ID>.md` per test |
| `helpers/` | Reusing the sign-in, reading per tenant, and plain-text names |
| `connector/` | `Connect-`, `Test-` and `Disconnect-WEYVdc` |
| `assets/banner.png` | The image the pack index shows when it features the pack |

Security issues: see the [security policy](../SECURITY.md).

## About

Made by Stefan Wey, trainer and solution engineer at [Alweys C//oud](https://www.alweys.ch), who writes there about
Microsoft 365 mail security, identity and collaboration.
