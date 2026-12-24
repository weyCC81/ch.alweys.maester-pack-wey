# Changelog

Every release of the pack, newest first. Install-MtPack shows the version; Update-MtPack moves to a newer one.

## 0.1.1

- Result titles no longer start with `Veeam Data Cloud: `, like Maester's own tests; the product is part of the sentence where it is
  needed. Test IDs, settings and results stay the same.

## 0.1.0

- The first release, a **preview**: Veeam Data Cloud has no public API. The pack uses the VeeamDataCloud module
  0.2.0-preview, which reads the portal's internal API, and that can change without notice.
- Five checks of the configuration of a Veeam Data Cloud organisation:
  - MP.WEY.VDC.1001: every backup job is enabled and scheduled, and every Microsoft 365 tenant has one.
  - MP.WEY.VDC.1002: backup failures are reported by email.
  - MP.WEY.VDC.1003: repositories are encrypted, keep backups at least one year, and are in an allowed region.
  - MP.WEY.VDC.1004: there are two to four portal administrators.
  - MP.WEY.VDC.1005: no subscription expires within 30 days.
- The connector, `WEY.VDC.Api`, signs in with a browser or with a portal token, for 30 minutes. It covers every
  Microsoft 365 tenant of the organisation, or one.
