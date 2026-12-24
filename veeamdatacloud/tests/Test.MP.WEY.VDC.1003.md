A backup **repository** in Veeam Data Cloud decides how well and how long the backups are kept:

- **Encryption** is on.
- **Retention** is at least `MinimumRetentionYears` (default 1). An item that was deleted longer ago than that cannot
  be restored.
- **Region** is one of `AllowedRegions`, when you list any, for organisations whose data must stay in one country. By
  default every region passes and the result only shows it.

The test gives one result per repository, with the fields **Organization** and **Tenant**. Retention can be set in days,
months or years, or to keep backups forever; 365 days or 12 months count as one year. Any other value needs
investigation: the result shows it as Veeam Data Cloud reports it.

#### Remediation action

1. In the [Veeam Data Cloud portal](https://cloud.veeam.com), open the Microsoft 365 tenant and its repositories.
2. Compare the retention with what your organisation, or the law, requires. A longer retention can cost more.
3. When a setting cannot be changed in the portal, such as the region, ask Veeam support.

<!--- Results --->
%TestResult%
