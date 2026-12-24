Veeam Data Cloud should **email someone when a backup fails**. Without a recipient, a failure is only visible to a
person who opens the portal, and often it is found on the day a restore is needed.

The test gives one result per Microsoft 365 tenant. It passes when at least `MinimumRecipients` (default 1) different
recipients have the notification for failed backups turned on. It does not check that the address exists. Results
carry the fields **Organization** and **Tenant**, and list the recipients.

#### Remediation action

1. In the [Veeam Data Cloud portal](https://cloud.veeam.com), open the Microsoft 365 tenant and its notification
   settings.
2. Add a recipient and turn on the notification for failed backups.
3. Prefer a shared mailbox or a ticket system over one person.

<!--- Results --->
%TestResult%
