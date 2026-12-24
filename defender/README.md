![Microsoft Defender for Endpoint Maester pack by Alweys C//oud](assets/banner.png)

# Microsoft Defender for Endpoint Maester pack

**by [Alweys C//oud](https://www.alweys.ch): ensure that your cloud is always oriented the right way.**

A [Maester Pack](https://maester.dev/docs/next/packs) that adds an **inventory report of your Microsoft Defender
for Endpoint device estate** to the Maester report. It reads the
[Defender for Endpoint API](https://learn.microsoft.com/defender-endpoint/api/apis-intro) with a read-only app and
changes nothing. It works with **Microsoft Defender for Business** and Defender for Endpoint Plan 1 and Plan 2: it
does not need Advanced Hunting.

The pack adds no security check of its own. Maester already checks Defender: the Defender Antivirus policies
(MT.1148 to MT.1171), Exposure Management (MT.1080, MT.1086 to MT.1089) and Defender for Office 365 (ORCA, CIS).
This pack shows what pass and fail cannot: what the estate looks like.

Not made by or affiliated with Microsoft.

## Try it

```powershell
Install-MtPack weyCC81/ch.alweys.maester-pack-wey/defender
```

Create an app registration in Microsoft Entra ID (**App registrations > New registration**). Under **API
permissions > Add a permission > APIs my organization uses**, pick **WindowsDefenderATP**, then **Application
permissions > Machine > Machine.Read.All**, and grant admin consent. Add a client secret or upload a certificate.
Then connect and run the pack:

```powershell
Connect-Maester -Service WEY.MDE.Api -ServiceSetting @{
    TenantId     = '<tenant id>'
    ClientId     = '<client id>'
    ClientSecret = (Read-Host -AsSecureString 'Client secret')
}

Invoke-Maester -Pack WEY.MDE -SkipBuiltIn
```

In the Maester report, open it with the button **Microsoft Defender for Endpoint inventory report** on the result of
MP.WEY.MDE.1001, or from the pack's page in the left menu.

| Setting | Default | What it does |
| --- | --- | --- |
| `TenantId` | (required) | The directory (tenant) ID, or a verified domain of the tenant |
| `ClientId` | (required) | The application (client) ID of the app registration |
| `ClientSecret` | | A client secret of the app, as a SecureString or a string |
| `CertificateThumbprint` | | Or: the thumbprint of a certificate of the app in `Cert:\CurrentUser\My` or `Cert:\LocalMachine\My` |
| `Certificate` | | Or: the certificate itself, an `X509Certificate2` with its private key |
| `UseGitHubOidc` | `false` | In a GitHub Actions workflow: sign in with the workflow's OIDC token instead of a secret or certificate (see below) |
| `Region` | `Global` | The API host: `Global` (api.security.microsoft.com), or a regional host closer to your data for better performance: `US`, `EU`, `UK`, `AU`, `SWA`, `INA`, `AEA` (`<region>.api.security.microsoft.com`) |

For unattended runs, put the values in `MAESTER_WEY_MDE_API_TENANTID`, `MAESTER_WEY_MDE_API_CLIENTID` and
`MAESTER_WEY_MDE_API_CLIENTSECRET` (or `..._CERTIFICATETHUMBPRINT`, and `..._REGION`) instead of `-ServiceSetting`.
Keep the secret out of `maester-config.json`. Without a connection the test is skipped.

### GitHub Actions without a secret (OIDC)

A GitHub Actions workflow can sign in with no client secret or certificate (workload identity federation):

1. In the app registration, under **Certificates & secrets > Federated credentials > Add credential**, pick
   **GitHub Actions deploying Azure resources** (or **Other issuer**) with the issuer
   `https://token.actions.githubusercontent.com`, the subject of your workflow, for example
   `repo:<owner>/<repo>:ref:refs/heads/main` (or `repo:<owner>/<repo>:environment:<name>` for a job with an
   environment), and the audience `api://AzureADTokenExchange`.
2. Give the job `permissions: id-token: write` and set the connection with environment variables:

```yaml
permissions:
  contents: read
  id-token: write
env:
  MAESTER_WEY_MDE_API_TENANTID: <tenant id>
  MAESTER_WEY_MDE_API_CLIENTID: <client id>
  MAESTER_WEY_MDE_API_USEGITHUBOIDC: 'true'
steps:
  - shell: pwsh
    run: |
      Install-MtPack weyCC81/ch.alweys.maester-pack-wey/defender
      Connect-Maester -Service WEY.MDE.Api
      Invoke-Maester -Pack WEY.MDE -SkipBuiltIn
```

Every token request (at connect and when the token is renewed) asks GitHub for a fresh ID token, which lives
only a few minutes. Without `id-token: write` the connection fails and says so.

## Tests

| ID | What it does |
| --- | --- |
| MP.WEY.MDE.1001 | Defender for Endpoint inventory, severity Info: reads the devices, writes a one-paragraph summary as its result and adds the inventory report |

The report shows, in the same layout as the [CrowdStrike Falcon inventory](../crowdstrike/README.md) of this
repository, so two estates can be compared side by side:

- totals: devices, active (seen in the last 7 days), stale (7 to 30 days), inactive (over 30 days or never) and
  devices whose antivirus platform is not up to date;
- devices by platform, device type and OS version;
- the Defender Antivirus platform version spread: up to date or outdated, as Defender reports it;
- last seen;
- sensor health, antivirus mode (active, passive, EDR block) and onboarding status;
- risk score (from active alerts; the exposure level is counted in the result);
- devices by device group and by tag;
- a device table to search and sort, with the tags and, when switched on, the last signed-in user of each device.

The isolation and reduced functionality mode columns of the shared layout stay empty: Defender reports isolation
only through `GET /api/machineactions`, which needs `Machine.ReadWrite.All`, and the pack asks for read permissions
only. A tenant with no recently seen devices (`/api/machines` answers 404) gets a summary of zero devices, not an
error.

Change the buckets, or list the devices Defender only discovered on the network, in your `maester-config.json`:

```json
{
  "TestSettings": [
    { "Id": "MP.WEY.MDE.1001", "Parameters": { "ActiveDays": 7, "StaleDays": 30, "IncludeDiscovered": false } }
  ]
}
```

### Last signed-in user (off by default)

Set `"IncludeUser": true` in the same `Parameters` to add a User column to the device table. It shows the most recently seen
interactive user of each device: the **last signed-in user, not the owner**.

- **Permission**: add the application permission **WindowsDefenderATP > User > User.Read.All** to the app and grant
  admin consent. Without it the report is still made, with a note that says why the users are missing.
- **Time and limits**: Defender has no list of all users, so the pack sends one request per device. Defender allows 100 a
  minute and 1500 an hour; the pack sends at most 95 a minute, so 500 devices take about 6 minutes.
  `UserDeviceLimit` (default 500, up to 1500) caps the number of devices, the most recently seen first. The report
  says how many devices were left out and how many have no user data.
- **Why not Advanced Hunting**: one query could read every user at once, but Defender for Business and Plan 1 do not
  include Advanced Hunting, and Microsoft is retiring its Defender for Endpoint API.

**Privacy**: user names are personal data. They are stored in the Maester report, and so in every mail, workflow artifact or
published page made from it. Switch the setting on only if everyone who gets the report may see them. While it is off,
the pack does not request any user and the report contains none.

## What the pack reaches

`Uses` in [maester-pack.json](maester-pack.json) declares it, and Install-MtPack shows it before installing:

- **Services**: `WEY.MDE.Api`, the pack's own connector ([connector/Connect-WeyMde.ps1](connector/Connect-WeyMde.ps1)).
  No Microsoft Graph connection is needed.
- **Permission**: the application permission `Machine.Read.All` of WindowsDefenderATP, read-only. With
  `IncludeUser` also `User.Read.All`, read-only.
- **Network**: `login.microsoftonline.com` for the token (one POST, which changes nothing); with `UseGitHubOidc`,
  the GitHub Actions ID token host (`*.actions.githubusercontent.com`, one GET); and the Defender for
  Endpoint API host (`api.security.microsoft.com`, or `us.`, `eu.`, `uk.`, `au.`, `swa.`, `ina.` or
  `aea.api.security.microsoft.com`) with `GET` requests only: `/api/machines` and
  `/api/deviceavinfo`, and with `IncludeUser` `/api/machines/{id}/logonusers`. A next page is followed only on the
  same host.
- **Modules**: none.
- **Tenant writes**: none.

The report opens in a sandboxed frame inside the Maester report. It is one HTML file
([assets/inventory-report.html](assets/inventory-report.html)) with no chart library and nothing loaded from the
network; the device data goes in as escaped JSON and is written as text, never as markup.

## Develop

Check the pack and run its test from this folder:

```powershell
Test-MtPack .
Invoke-MtTest -Path .
```

[check-pack.yml](../.github/workflows/check-pack.yml) does the same on every push and pull request. Write what
changed under `## Unreleased` in [CHANGELOG.md](CHANGELOG.md) and raise `Version` in `maester-pack.json`. The report
page is the same file as in the CrowdStrike pack: change both copies the same way.

## Files

| Path | What it is |
| --- | --- |
| `maester-pack.json` | The manifest: ID, code, version, the suite, helpers, the connector and what the pack uses |
| `tests/` | The suite: `suite.json`, and `Test.MP.WEY.MDE.1001.ps1` and `.md` |
| `helpers/` | `Invoke-WEYMdeRequest` sends GET requests to the API page by page; `Get-WEYMdeInventoryData` maps the devices to the report's data, `Get-WEYMdeLastUser` reads the last signed-in users, and `Get-WEYMdeInventoryHtml` puts the data into the report page |
| `connector/` | `Connect-`, `Test-`, `Renew-` and `Disconnect-WEYMde` for the Defender for Endpoint API |
| `assets/inventory-report.html` | The report page, shared with the CrowdStrike pack |
| `assets/banner.png` | The image the pack index shows when it features the pack |

Security issues: see the [security policy](../SECURITY.md).

## About

Made by Stefan Wey, trainer and solution engineer at [Alweys C//oud](https://www.alweys.ch), who writes there about
Microsoft 365 mail security, identity and collaboration.
