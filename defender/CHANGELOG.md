# Changelog

Every release of the pack, newest first. Install-MtPack shows the version; Update-MtPack moves to a newer one.

## 1.2.0

- The device table has a **Tags** column, to sort and search like the others.
- The new test setting `IncludeUser`, **off by default**, adds a **User** column with the last signed-in user of each
  device. It needs the application permission `User.Read.All` as well and sends one
  `GET /api/machines/{id}/logonusers` per device, within the limits of the API. `UserDeviceLimit` (default 500) caps
  the number of devices. User names are personal data: see the privacy note in the README.
- A request that Defender throttles waits as long as the API asks, up to two minutes; before, it waited one minute at most.
- The pack is now called **Microsoft Defender for Endpoint** (was Microsoft Defender for Endpoint inventory), like the
  other packs of this repository. The id, the code `WEY.MDE` and the name of the report it adds stay the same.

## 1.1.0

- **GitHub Actions without a secret**: the new connection setting `UseGitHubOidc` (environment variable
  `MAESTER_WEY_MDE_API_USEGITHUBOIDC = 'true'`) signs in with the workflow's OIDC ID token through a federated
  credential of the app (workload identity federation). Each token request asks GitHub for a fresh ID token. The job
  needs `permissions: id-token: write`; without it the connection fails and says so.
- `Uses.Network` adds `*.actions.githubusercontent.com`, the GitHub host that issues the ID token. It is asked only
  with `UseGitHubOidc`, and the request token is sent only to an HTTPS address on that host.
- **Regional API hosts fixed**: `Region` now gives the hosts Microsoft lists, `us.`, `eu.`, `uk.`, `au.api.security.microsoft.com`
  (1.0.0 used `api-us.` and the like, which do not exist), and adds `SWA`, `INA` and `AEA`. `Uses.Network` lists the
  seven hosts.
- A tenant with no recently seen devices, where `GET /api/machines` answers 404, now gets a summary of zero devices
  instead of an error.

## 1.0.0

- The first release: **MP.WEY.MDE.1001 Defender for Endpoint inventory**, an information test that adds the report
  **Microsoft Defender for Endpoint inventory** to the Maester report: totals, devices by platform, the antivirus platform
  version spread, last seen, sensor health, antivirus mode and onboarding status, risk score, device
  groups and tags, and a searchable, sortable device table. It has the same layout as the CrowdStrike Falcon
  inventory of the Alweys C//oud packs.
- The pack's connector, `WEY.MDE.Api`, signs in as an app registration (client secret or certificate) and reads
  the Defender for Endpoint API (`GET /api/machines`, `GET /api/deviceavinfo`) with the application permission
  `Machine.Read.All`. It works with Microsoft Defender for Business and Defender for Endpoint Plan 1 and Plan 2.
- It adds no security check of its own: Maester already checks the Defender Antivirus policies and Exposure
  Management.
