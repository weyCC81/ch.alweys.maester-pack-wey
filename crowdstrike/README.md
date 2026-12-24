![CrowdStrike Falcon Maester pack by Alweys C//oud](assets/banner.png)

# CrowdStrike Falcon Maester pack

**by [Alweys C//oud](https://www.alweys.ch): ensure that your cloud is always oriented the right way.**

A [Maester Pack](https://maester.dev/docs/next/packs) that checks the policies of a
[CrowdStrike Falcon](https://www.crowdstrike.com) tenant. It reads the Falcon API with a read-only API client
through the [PSFalcon](https://github.com/CrowdStrike/psfalcon) module and changes nothing.

Not made by or affiliated with CrowdStrike.

## Try it

```powershell
Install-MtPack weyCC81/ch.alweys.maester-pack-wey/crowdstrike
```

In the Falcon console, create an API client under **Support and resources > API clients and keys** with **Read**
on **Prevention policies** and **Sensor update policies**, and for the inventory on **Hosts** and **Host groups**,
and nothing else. Then connect and run, with the cloud
of your CID (`us-1`, `us-2`, `eu-1`, `us-gov-1` or `us-gov-2`):

```powershell
Connect-Maester -Service WEY.FALCON.Api -ServiceSetting @{ ClientId = '<client id>'; ClientSecret = (Read-Host -AsSecureString 'Falcon client secret'); Cloud = 'eu-1' }

# A child CID in Flight Control (multi-CID)
Connect-Maester -Service WEY.FALCON.Api -ServiceSetting @{ ClientId = '<client id>'; ClientSecret = (Read-Host -AsSecureString 'Falcon client secret'); Cloud = 'us-1'; MemberCid = '<child CID>' }

Invoke-Maester -Pack WEY.FALCON -SkipBuiltIn
```

For unattended runs, set `MAESTER_WEY_FALCON_API_CLIENTID`, `MAESTER_WEY_FALCON_API_CLIENTSECRET` and
`MAESTER_WEY_FALCON_API_CLOUD` (and `MAESTER_WEY_FALCON_API_MEMBERCID` for a child CID). Keep the secret out of
`maester-config.json`. Without a connection the tests are skipped; a test whose scope the API client lacks is
skipped and names the scope.

## Tests

| ID | What it checks |
| --- | --- |
| MP.WEY.FALCON.1001 | **Prevention policies block malware, not only detect it.** One result per enabled prevention policy: Cloud-based anti-malware, Cloud anti-malware for Microsoft Office files and Sensor-based anti-malware prevent at Moderate or higher |
| MP.WEY.FALCON.1002 | **Sensor update policies keep the sensor up to date and uninstall-protected.** One result per enabled sensor update policy: sensor version updates are on, at n-2 or newer (automatic or pinned), and uninstall protection is on (Windows and Mac) |
| MP.WEY.FALCON.1003 | **CrowdStrike Falcon inventory** (information). Summarises the host estate and adds the report described below |

### The inventory report

MP.WEY.FALCON.1003 adds **CrowdStrike Falcon inventory** to the Maester report (open it with the button
**CrowdStrike Falcon inventory report** on the 1003 result, or from the CrowdStrike Falcon pack's page in the left menu): totals; hosts by platform, type and OS version; the sensor version spread (current, n-2 or newer, or
outdated); last seen (active up to 7 days, stale up to 30, inactive); containment and reduced functionality mode;
prevention and sensor update policy assignment; host groups and tags; and a host table to search and sort. Click a
bar or a tile to list its hosts. It is one HTML file with nothing loaded from the network
([assets/inventory-report.html](assets/inventory-report.html)), with the same layout as the Defender for Endpoint
inventory, so two estates can be compared side by side. Without **Host groups: Read** it shows group IDs instead
of names.

#### Last signed-in user (optional, off by default)

With the test setting `IncludeUser` the host table also has a **User** column, to search and sort: the user who last
signed in to the host, **not its owner**. The sign-in time is in the cell's tooltip.

```json
{ "TestSettings": [ { "Id": "MP.WEY.FALCON.1003", "Parameters": { "IncludeUser": true } } ] }
```

- It needs no scope beyond **Hosts: Read**. The user comes from the host record, which Falcon updates about once a
  week. For hosts without one, the pack reads the recent interactive logins, with one request per 10 hosts.
- If the users cannot be read, the report is still written and says why and how many hosts have no user.
- **Privacy:** user names are personal data. With the setting on they are in the Maester report, and in every mail,
  message, pipeline artifact or file share copy made from it. Check that you may process them, and who can open the
  report, before you turn it on. With it off, the pack reads no login history and the report has no user fields.

Not checked: **Show Falcon icon**. It is a setting of the separate **System tray policies**
(`/policies/system-tray` in the console), which neither the Falcon API reference nor PSFalcon 2.2.9 offers to read.

Change the settings in your `maester-config.json`, or leave out a policy:

```json
{
  "TestSettings": [
    { "Id": "MP.WEY.FALCON.1001", "Parameters": { "MinimumPreventionLevel": "AGGRESSIVE" } },
    { "Id": "MP.WEY.FALCON.1002", "Parameters": { "MaximumReleasesBehind": 1 } },
    { "Id": "MP.WEY.FALCON.1003", "Parameters": { "ActiveDays": 14, "StaleDays": 60 } }
  ]
}
```

## What the pack reaches

`Uses` in [maester-pack.json](maester-pack.json) declares it, and Install-MtPack shows it before installing:

- **Service**: `WEY.FALCON.Api`, the pack's own connector ([connector/Connect-WeyFalcon.ps1](connector/Connect-WeyFalcon.ps1)).
- **Module**: PSFalcon 2.2.9 from the PowerShell Gallery, saved and pinned by Maester at install. The pack uses
  only its token and reading commands: `Request-FalconToken`, `Test-FalconToken`, `Revoke-FalconToken` (on
  disconnect), `Get-FalconPreventionPolicy`, `Get-FalconSensorUpdatePolicy`, `Get-FalconBuild`, `Get-FalconHost`
  and `Get-FalconHostGroup`
  ([helpers/Invoke-WeyFalconRequest.ps1](helpers/Invoke-WeyFalconRequest.ps1)).
- **Network**: the Falcon API host of your cloud, through the module: `api.crowdstrike.com`,
  `api.us-2.crowdstrike.com`, `api.eu-1.crowdstrike.com`, `api.laggar.gcw.crowdstrike.com` or
  `api.us-gov-2.crowdstrike.mil`.
- **Tenant writes and Graph scopes**: none.

## Develop

```powershell
Test-MtPack .
Invoke-MtTest -Path .
```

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
| `helpers/` | Giving the loaded PSFalcon module a token, reading with a scope check, plain-text names, and the inventory data and report |
| `connector/` | `Connect-`, `Test-` and `Disconnect-WEYFalcon` |
| `assets/banner.png` | The image the pack index shows when it features the pack |
| `assets/inventory-report.html` | The inventory report page, with sample data: open it in a browser to see the layout |

Security issues: see the [security policy](../SECURITY.md).

## About

Made by Stefan Wey, trainer and solution engineer at [Alweys C//oud](https://www.alweys.ch), who writes there about
Microsoft 365 mail security, identity and collaboration.
