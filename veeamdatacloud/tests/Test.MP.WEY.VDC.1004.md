An administrator of the Veeam Data Cloud portal can change or stop the backups, and restore any data. There should be
**few of them, but more than one**: an attacker who wants a ransom goes for the backups first, and a single
administrator who loses access locks everyone out.

The test gives one result for the organisation, with the field **Organization**. It counts the users with the role
**OrganizationAdmin** and passes for `MinimumAdmins` (default 2) to `MaximumAdmins` (default 4). A group with that role
needs investigation, because Veeam Data Cloud does not list its members here. Custom roles are not counted. When the
connection is limited to one tenant, the test still covers the whole organisation.

#### Remediation action

1. In the [Veeam Data Cloud portal](https://cloud.veeam.com), open the user management of the organisation.
2. Give users who only look or restore a role with fewer rights, and remove users who have left.
3. With one administrator only, add a second one on a separate account.

<!--- Results --->
%TestResult%
