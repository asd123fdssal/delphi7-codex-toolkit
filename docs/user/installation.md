# Installation, update and removal

[한국어](installation.ko.md) · [User guide](README.md) · [Known Issues](known-issues.md)

## Recommended: one management command

Verify the release ZIP checksum, extract into a new folder, and open PowerShell 7.4+ there. Choose a durable package directory whose parent exists, outside the extracted runtime and the managed Skill/configuration directories:

```powershell
$packages = Join-Path $env:LOCALAPPDATA 'CodexToolkitPackages'
pwsh -NoProfile -File ./Toolkit.ps1 -Action install -PackageRoot $packages
pwsh -NoProfile -File ./Toolkit.ps1 -Action install -PackageRoot $packages -Apply
pwsh -NoProfile -File ./Toolkit.ps1 -Action status -PackageRoot $packages
```

The first command previews user, targets and changes. `-Apply` authorizes the displayed action and its confirmation prompts; `-WhatIf` always previews. The wrapper verifies runtime13 and package17, stages immutable package copies, prepares missing loader parents through the existing guarded tool, and carries canonical scope hashes and fresh PlanIds internally. Manual JSON editing, package copying and hash transcription are unnecessary. Keep PackageRoot, its scope/management receipt, packages, transaction history and backups.

Use the same PackageRoot for `-Action backup`, `update`, `restore`, `uninstall` or `repair`; preview first and then add `-Apply`. Backup selects a free `bN` when omitted; record the returned identifier. Restore requires `-Backup bN`. Update uses the new release's verified runtime. Removal checks managed-file absence and preserves non-owned files, packages, backups and history. `repair` only offers the existing eligible intent-only abort before preparation, not general crash rollback. `-Confirm:$false` suppresses prompts only; it does not disable protection checks.

The convenience wrapper requires its own intact management receipt. It refuses older/unknown installations without that receipt instead of adopting them. An existing v1.0.0 **current-user** installation can still use the advanced engine contract below with its original approved scope/hash; do not regenerate those records. Early-development/legacy namespace migration remains unsupported.

After installation, open a new Codex conversation and check the twelve enabled `delphi7*` Skills and actual guidance use. Restart Codex normally only if it retains a stale list. Discovery is not proof of loading or correct application. No Codex configuration, existing AGENTS.md, Delphi or MCP setting is changed.

The following sections describe the **advanced manual API**; they are not additional steps required by the management command.

## Scope and prerequisites

Use Windows/NTFS and PowerShell 7.4+. The built-in Administrator account is the primary environment. Other PCs, new users and standard-user/non-elevated sessions are untested. Current-PC lifecycle checks use synthetic hosts; earlier first installation/discovery for an actual user does not qualify the latest actual-user lifecycle.

The CLI manages ordinary copies of twelve Skills and five references. It does not merge AGENTS/config, change Delphi/MCP/system configuration or adopt an existing managed namespace. If the management namespace already exists, a fresh scope is refused with `ManagerNamespaceExists`. Changing PackageRoot does not bypass this. Handling an existing installation requires its own reviewed ownership, current fingerprints, backup and restoration scope.

## Separate runtime and package data

After verifying the archive checksum, extract to a new directory and preserve relative paths. The installer runtime is the exact thirteen files in [current-user-runtime.json](../../installers/codex-skills/current-user-runtime.json). Keep their relative directory layout. Place the archive's unchanged package.json and its seventeen mapped Skill/reference files in a separate `p1` directory; preserve included notices. Do not run the runtime from PackageRoot.

```text
<runtime-root>/installers/codex-skills/current-user-skills.ps1
<package-root>/p1/package.json
<package-root>/p1/stacks/delphi7/skills/...
<package-root>/current-user-scope.json
```

Home, SID and computer must match the live Windows host. PackageRoot must not overlap Home/its ancestors, `.agents`, `.codex`, `.codex-dev-toolkit` or the runtime installers directory. HOME alone authorizes no destination. Do not reserialize package bytes or re-pin changed scope/ownership records. Identical existing bytes do not transfer ownership.

Home and the `.agents`, `.agents/skills`, `.codex`, `.codex/skills` parents must exist. Missing parents cause a hold. The separately invoked [parent preparation tool](../../installers/codex-skills/PARENT-BOOTSTRAP.md) can plan and explicitly create only the four permitted missing loader directories; it does not install Skills or replace the scope review.

## Propose and review a scope

Replace placeholders with reviewed absolute paths. This command only observes identity and proposes a scope; it does not write files or authorize installation.

```powershell
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$identity.User.Value
$env:COMPUTERNAME
$env:USERPROFILE
$PSVersionTable.PSVersion
$runtime = '<runtime-root>'
$packages = '<package-root>'
$cli = Join-Path $runtime 'installers/codex-skills/current-user-skills.ps1'
& $cli -Action scope -HomePath $env:USERPROFILE -UserSid $identity.User.Value -ComputerName $env:COMPUTERNAME -PackageRoot $packages
$LASTEXITCODE
```

Stop for host/parent/name/ownership conflicts. After review, save only the returned `canonicalJson`, not the entire response, to its designated new `scopeFile`. Use CreateNew, UTF-8 without BOM and no added newline. Confirm its raw SHA-256 equals `scopeSha256`. Preserve that exact file/hash; never copy another installation's scope or receipt.

## Read-only status

```powershell
$scope = @{ ScopeFile = '<reviewed-package-root>/current-user-scope.json'; ScopeSha256 = '<approved-raw-sha256>' }
& $cli @scope -Action status
$LASTEXITCODE
```

Default `status` is read-only. Do not pass Operation/Package/PlanId or other mutation arguments. Read `status`, `manualRequired`, `transaction`, `phase`, `items` and `reason` together. `actualScopeSupported=true` classifies a scope; it does not prove installation, host qualification, Skill loading or compilation. `applySupported=false` identifies the read-only response.

| Exit | Meaning |
|---|---|
| 0 | Successful request. Status can be absent, initialized, installed or removed; zero alone does not mean installed. |
| 1 | Unknown/manualRequired status or a non-actionable recovery-plan. Stop writes and preserve records. |
| 2 | Caught argument/import/operation failure; the first error is on stderr. |
| Other nonzero | Pre-body PowerShell binding/policy failures may produce no JSON. |

Normal output is UTF-8 JSON on stdout. Keep private paths, SID, scope and raw logs local. Missing/invalid output is not success.

## Lifecycle operations

Actions and operations are case-sensitive lowercase. Review each fresh read-only plan, then explicitly apply the same arguments and exact PlanId. A plan ID detects changed inputs; it is not access authorization. Initialization creates only the management namespace; installation is separate.

```powershell
& $cli @scope -Action plan -Operation initialize -Package p1 -PackageSha256 '<approved-p1-package-sha256>'
# After reviewing the initialization plan:
& $cli @scope -Action apply -Operation initialize -Package p1 -PackageSha256 '<approved-p1-package-sha256>' -PlanId '<reviewed-initialize-planId>'
& $cli @scope -Action plan -Operation install -Package p1 -PackageSha256 '<approved-p1-package-sha256>'
# After reviewing the separate installation plan:
& $cli @scope -Action apply -Operation install -Package p1 -PackageSha256 '<approved-p1-package-sha256>' -PlanId '<reviewed-install-planId>'
```

| Operation | Plan and explicit mutation |
|---|---|
| Backup | `-Action backup-plan -Backup bN`, then `-Action backup -Backup bN -PlanId <plan> -ReceiptSha256 <receipt>`. Never overwrite an existing backup. |
| Update | `-Action plan -Operation update -Package pN -PackageSha256 <raw-package-hash>`, then the same arguments with `-Action apply -PlanId <new-plan>`. Ownership and previous installed hashes must match. |
| Restore | `-Operation restore -Package bN -PackageSha256 <backup-package-hash>` with a fresh plan/apply. Use a reviewed backup of the same installation. `-Backup` is not a restore argument. |
| Uninstall | `-Operation uninstall` with a fresh plan/apply. Do not supply Package or PackageSha256. Preserve non-owned/modified files, backups and transaction/error records. |

In the table, plan/apply means two separate actions, not a literal argument. Reinstall/downgrade also requires an accepted fresh plan. Do not overwrite user edits/deletions, edit state, delete locks, re-pin scope or recursively delete parent directories to bypass a refusal. Installation status is separate from actual Codex discovery/loading/application; do not assume existing sessions immediately reload changed Skills.

## Failure and limited recovery

Stop subsequent writes on failure, unknown or manualRequired. Preserve the first error, partial files, receipts and backups. `-Action recovery-plan` can qualify only a current-user schema102 intent with `intent-only-abort-v1` before target preparation. Only a reviewed `action=abortIntentOnly` plan permits `-Action abort -PlanId <reviewed-planId>` with the same scope arguments. Abort appends `aborted.json`; it does not rewrite/delete existing payload or records. Later mutation needs a separate new plan.

Once `preparation-started.json` exists, abort is unsupported even if no target appears changed. `PreparationAlreadyStarted` returns manualRequired, action=none, applySupported=false, stateVerified=false and no PlanId. Corruption, concurrent changes, leftover locks and legacy transactions require manual assessment. Post-preparation/publication rollback, general crash recovery and complete SACL/file-ID preservation/restoration are not supported.

For exact API details see the [current-user contract](../../installers/codex-skills/CURRENT-USER.md). OS-isolation-dependent external/untrusted execution remains disabled regardless of installation results.
