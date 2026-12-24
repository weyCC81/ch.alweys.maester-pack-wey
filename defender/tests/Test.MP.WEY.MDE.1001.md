An **inventory of the Microsoft Defender for Endpoint device estate**, for information: the test passes whenever
it runs and adds the report **Microsoft Defender for Endpoint inventory** to the Maester report: open it with the button on the result, or from the pack's page in the left menu. It checks nothing of its own: Maester already checks the Defender Antivirus policies (MT.1148 to MT.1171)
and Exposure Management (MT.1080, MT.1086 to MT.1089).

The report shows:

- the totals: devices, active (seen in the last 7 days), stale (7 to 30 days), inactive (over 30 days or never)
  and devices whose antivirus platform is not up to date;
- devices by platform, device type and OS version;
- the Defender Antivirus platform version spread: up to date or outdated, as Defender reports it;
- when the devices were last seen;
- the sensor health, the antivirus mode (active, passive, EDR block) and the onboarding status;
- the risk score (from active alerts; the exposure level is counted in the result);
- devices by device group and tag;
- a device table (name, OS, antivirus platform version, last seen, status, health, device group, tags, and the
  last signed-in user when switched on) to search and sort.

It has the same layout as the CrowdStrike Falcon inventory of the Alweys C//oud packs, so two estates can be
compared side by side.

It reads the Defender for Endpoint API (`GET /api/machines` and `GET /api/deviceavinfo`) with the application
permission **WindowsDefenderATP > Machine.Read.All**, so it works with **Microsoft Defender for Business** and
Defender for Endpoint Plan 1 and Plan 2 (none of them needs Advanced Hunting). Without the permission the test is
skipped. Devices that Defender only discovered on the network are left out unless the test setting
`IncludeDiscovered` is true.

**Last signed-in user, off by default.** Set the test setting `IncludeUser` to true to add a User column: the most
recently seen interactive user of each device, which is not necessarily its owner. It needs the application
permission **WindowsDefenderATP > User.Read.All** as well, and sends one `GET /api/machines/{id}/logonusers` per
device: at most 95 a minute, for at most `UserDeviceLimit` devices (default 500, up to 1500). If the users cannot
be read, the report is still made and says why and how many devices have no user data.

**Privacy:** user names are personal data. They are stored in the Maester report and in every copy of it, such as a mail
or a workflow artifact. Switch this on only if everyone who gets the report may see them.

Change the buckets with the test settings `ActiveDays` (default 7) and `StaleDays` (default 30).

<!--- Results --->
%TestResult%