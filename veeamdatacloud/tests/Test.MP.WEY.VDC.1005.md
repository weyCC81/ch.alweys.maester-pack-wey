A Veeam Data Cloud **subscription** should not run out unnoticed: backups can stop with it, and the cause then looks
like a technical fault.

The test gives one result per subscription and fails when it has expired or has fewer than `MinimumDaysLeft` days left
(default 30). Veeam Data Cloud does not show here whether a subscription renews by itself. An expired subscription that
no tenant uses is skipped. A subscription without an expiry date, or with a status other than ACTIVE, needs
investigation. Results carry the field **Organization**, and **Tenant** when a tenant uses the subscription.

#### Remediation action

1. Check the subscription in the [Veeam Data Cloud portal](https://cloud.veeam.com).
2. Renew it with Veeam or your partner before the date, or confirm that it renews by itself.
3. Replace a trial with a paid subscription when you want to keep the backups.

<!--- Results --->
%TestResult%
