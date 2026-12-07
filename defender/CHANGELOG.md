# Changelog

Every release of the pack, newest first. Install-MtPack shows the version; Update-MtPack moves to a newer one.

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
