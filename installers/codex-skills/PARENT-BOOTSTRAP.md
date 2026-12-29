# Loader parent preparation

[Installation](../../docs/user/installation.md) · [한국어 설치](../../docs/user/installation.ko.md) · [Current-user contract](CURRENT-USER.md)

This separate tool prepares only missing `.agents`, `.agents/skills`, `.codex` and `.codex/skills` directories under an explicitly reviewed Windows profile. Home and PackageRoot must already exist on NTFS. Profile, SID and machine must match the live host. Preserve the supplied runtime's relative paths.

```powershell
pwsh -NoProfile -File ./installers/codex-skills/parent-bootstrap.ps1 -Action plan -HomePath '<canonical profile>' -PackageRoot '<separate existing package directory>' -UserSid '<current SID>' -ComputerName '<current machine>'
```

Plan is read-only and binds observed ancestor identities/security, exact missing paths and a PlanId. After review, apply uses the same arguments with `-Action apply -PlanId '<returned plan ID>'`. It rechecks inputs, exclusively reserves parent-bootstrap.receipt.jsonl in PackageRoot and creates only the permitted missing directories. New directories inherit parent security; existing ACLs/content are not edited or adopted.

Each creation records its observed identity. Concurrent creation, changed parents or unsafe paths cause a hold or partial/manualRequired result. Preserve any existing receipt, including a damaged one. There is no automatic retry, receipt reuse, rollback, deletion, cleanup or scope re-pin. Object identity observations do not establish complete race isolation or permission to delete an object later.

Exit 0 means successful plan/completion/no-op; 1 means partial state needing manual assessment; 2 means a caught error. PowerShell binding failures are separate. This tool does not install Skills. Review a separate current-user scope afterward. Synthetic creation and scope checks do not qualify actual-user deployment, process-interruption recovery or complete race isolation.
