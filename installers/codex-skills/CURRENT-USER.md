# Current-user Skill lifecycle contract

[Installation guide](../../docs/user/installation.md) · [한국어 설치 안내](../../docs/user/installation.ko.md)

The adapter provides explicit scope/plan/apply APIs and `current-user-skills.ps1`. It manages the fixed twelve Skills and five references. It never adopts an existing managed, portable or unowned namespace, and never updates a scope fingerprint automatically.

## Runtime and scope

Use the exact thirteen files in [current-user-runtime.json](current-user-runtime.json), preserving relative directories. Windows/NTFS and PowerShell 7.4+ are required. Explicit canonical HomePath, UserSid, ComputerName and PackageRoot must match the live host. HOME does not authorize a destination. Home and `.agents`, `.agents/skills`, `.codex`, `.codex/skills` must exist; missing parents are held. See [parent preparation](PARENT-BOOTSTRAP.md).

PackageRoot contains pN packages, bN backups and `current-user-scope.json`. It cannot overlap Home/its ancestors, `.agents`, `.codex`, `.codex-dev-toolkit` or runtime installers. Existing link/ADS/ACL/path guards apply. Each operation binds its exact package hash independently of immutable scope approval. A pre-existing management namespace causes `ManagerNamespaceExists`, even with a different PackageRoot.

## CLI sequence

1. `-Action scope -HomePath <canonical-home> -UserSid <current-SID> -ComputerName <current-machine> -PackageRoot <canonical-packages>` returns a proposal without writing. Review host, paths and parent observations. Persist only canonicalJson as a new exact scopeFile, UTF-8 without BOM/added newline, and retain scopeSha256.
2. `-Action plan -ScopeFile <fixed-file> -ScopeSha256 <approved-hash> -Operation initialize -Package p1 -PackageSha256 <approved-package-hash>` returns an initialization plan. Explicit apply with the same arguments and exact PlanId publishes only the namespace.
3. Obtain and review a separate `-Operation install` plan before its explicit apply. No combined automatic approval/initialization/install command exists.
4. Default status is read-only. It reports absent/initialized/installed/removed or unknown/manualRequired and never applies recovery. Exit zero alone does not mean installed. actualScopeSupported=true is a scope classification, not actual-user or lifecycle qualification.

Plan/apply also dispatch update, restore and uninstall. Update/restore require Package and PackageSha256; uninstall rejects them. Restore selects a same-installation bN package, not a Backup argument. Backup-plan/backup use Backup; backup additionally requires PlanId and ReceiptSha256 and refuses existing output. Recheck current ownership, hashes and the fresh plan before any mutation. Preserve user-modified/non-owned files and transaction history.

## Intent-only abort

Only current-user intents with schemaVersion 102 and recoveryContract `intent-only-abort-v1` can qualify. Before target preparation, the writer exclusively creates and flushes preparation-started.json. Once that marker exists, abort is unsupported, even if no target appears changed. Other writer contracts are not retroactively eligible.

`-Action recovery-plan -ScopeFile <fixed-file> -ScopeSha256 <approved-hash>` checks an intent-only pending transaction, optional failure record, prior committed chain, target identities/bytes/observed metadata and directory state. A failure message alone is not eligibility. Stages, backups, publication traces, extra/corrupt records, leftover locks or changed approvals/targets keep the state manualRequired.

PreparationAlreadyStarted returns status=manualRequired, action=none, applySupported=false, phase=preparationOrPublication, stateVerified=false and no PlanId. This does not validate payload state. Other guard/argument failures remain errors.

An eligible action=abortIntentOnly plan supplies a PlanId. Explicit `-Action abort` with the same scope/hash/PlanId rechecks before and under the exclusive lock, then appends only aborted.json. It never deletes/replaces records or payload, removes a leftover lock or infers PID ownership. The allocation cursor advances while the index remains the last committed transaction. Later mutation requires a separate fresh plan.

## Results and limits

CLI actions/operations are case-sensitive lowercase. Successful requests return 0; unknown/manualRequired status or manualRequired recovery-plan returns 1; caught errors return 2 with the first message on stderr. Pre-body PowerShell binding failures may return nonzero without JSON. Normal output is UTF-8 JSON.

Current-PC lifecycle evidence uses synthetic test-process hosts. Earlier first installation/discovery for an actual user does not qualify the latest actual-user mutation. Other PCs/new users remain untested, not mandatory release gates. Post-preparation/publication rollback, general crash recovery and complete SACL/file-ID restoration are unsupported. Preserve partial transactions, failed stages and backups for manual assessment.

APIs are New-CurrentUserSkillScopeDocument, Get-CurrentUserSkillPlan, Invoke-CurrentUserSkillApply, Get-CurrentUserSkillStatus, Get-CurrentUserSkillBackupPlan, Invoke-CurrentUserSkillBackup, Get-CurrentUserSkillRecoveryPlan and Invoke-CurrentUserSkillAbort. There is no public test-host/provider override. A proposal, checksum or test result is not authorization to modify a user's installation.
