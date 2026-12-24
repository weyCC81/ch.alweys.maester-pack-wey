An **inventory of the CrowdStrike Falcon host estate**, for information: the test passes whenever it runs and
adds the report **CrowdStrike Falcon inventory** to the Maester report. Open it with the button
**CrowdStrike Falcon inventory report** on this result, or from the CrowdStrike Falcon pack's page in the left menu.

The report shows:

- the totals: hosts, active (seen in the last 7 days), stale (7 to 30 days), inactive (over 30 days or never),
  outdated sensors, contained hosts and hosts in reduced functionality mode;
- hosts by platform, host type and OS version;
- the sensor version spread: current (n-2 or newer) or outdated, per version;
- when the hosts were last seen;
- containment and reduced functionality mode;
- the prevention and sensor update policy each host has;
- hosts by host group and tag;
- a host table (name, OS, sensor version, last seen, status, health, host group, tags) to search and sort. Click a bar or a
  tile to show its hosts in the table.

It has the same layout as the Microsoft Defender for Endpoint inventory of the Alweys C//oud packs, so two estates
can be compared side by side.

Needs the API client scope **Hosts: Read**; without it the test is skipped. With **Host groups: Read**,
**Prevention policies: Read** and **Sensor update policies: Read** the report also shows group and policy names
and compares each sensor with the released builds; without them it shows IDs or Unknown and says so. Hidden hosts
are left out, as in the Falcon console.

Change the buckets with the test settings `ActiveDays` (default 7) and `StaleDays` (default 30), and what counts
as a current sensor with `MaximumReleasesBehind` (0 to 2, default 2).

#### Last signed-in user (off by default)

Set `IncludeUser` to `true` to add a **User** column: the user who last signed in to the host, with the time in the
cell's tooltip. It is **not the owner** of the host. The user comes from the host record, which Falcon updates
about once a week; for hosts without one, the test reads the recent interactive logins, with one request per 10
hosts. It needs no scope beyond **Hosts: Read**. If the users cannot be read, the report is still written and says
why and how many hosts have no user.

**Privacy:** user names are personal data. With this setting on they are in the Maester report, and in every mail,
message or artifact made from it. With it off, the test reads no login history and puts no user in the report.

<!--- Results --->
%TestResult%
