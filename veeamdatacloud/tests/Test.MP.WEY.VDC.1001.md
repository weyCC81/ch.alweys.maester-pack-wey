Every Microsoft 365 tenant in Veeam Data Cloud should have a **backup job that is enabled and scheduled**. A job that
someone disabled, for example during a migration, stays disabled without an error: the backups just stop.

The test gives one result per backup job (backup policy) and fails for a job that is disabled or has no next run. A
tenant without any backup job gets one failed result of its own. It checks the configuration only, not whether the
last backup succeeded. Results carry the fields **Organization** and **Tenant**.

#### Remediation action

1. In the [Veeam Data Cloud portal](https://cloud.veeam.com), open the Microsoft 365 tenant and its backup policies.
2. Enable the policy, or give it a schedule.
3. Delete a policy that is no longer needed, or exclude its result in `maester-config.json`.

<!--- Results --->
%TestResult%
