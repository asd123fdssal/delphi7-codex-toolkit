# Troubleshooting and source protection

[User guide](README.md) · [한국어](troubleshooting.ko.md) · [Known Issues](known-issues.md)

## Preserve source bytes

Keep original hashes, encoding, BOM, newlines and authorized backups for PAS/DPR/DPK/INC/DFM/CFG/DOF/RES. System ACP, console display and a decoding round trip do not uniquely establish encoding. Defer ambiguous conversion/non-ASCII edits. Do not save binary DFM/RES through a text editor or automatically convert forms. Check PAS–DFM class/component/event/resource links together; stop loading/building after partial edits.

Retain CFG/DOF search paths, defines and resources. Do not introduce unsupported Delphi 7 features such as generics, anonymous methods, for-in, inline variables, UnicodeString or modern namespaced units. New APIs require Delphi 7 evidence, not merely absence from a pattern list.

## Common refusals

| Symptom | Action |
|---|---|
| UnsupportedHost / Python missing | Check Windows, PowerShell 7.4+ or an explicit Python 3.13+ executable. Distinguish access denial from absence; do not weaken global policy/ACLs. |
| Missing/invalid JSON | Retain the actual exit code and stderr. Binding/policy failures can precede JSON output. Never count missing output as success. |
| ReparsePointDenied / FileLinkDenied / OutsideScope | Review the authorized root and actual path. Do not alter links/ACLs to force acceptance. |
| mixed / ambiguous / conflict | Review stack and entry candidates; do not force a different target or silently choose a subproject. |
| ExistingGuideNeedsReview / GuideApplyHeld / PlanChanged | Preserve existing instructions. Review changed inputs and obtain a new plan rather than editing PlanId. |
| Encoding unknown / ComplexDfm / VisibilityUnconfirmed | Preserve bytes and review provenance/linkage manually. These are analysis limits, not successful loading or compatibility. |
| Unsupported CFG/DOF | Keep the original setting and diagnostic location. Use bounded inspection; do not delete settings to bypass strict review. |
| ManagerNamespaceExists | A fresh scope cannot adopt that namespace. Changing PackageRoot does not resolve ownership. Review any existing-installation work separately. |
| Host/parent mismatch | Check live profile, SID, machine and existing parents. Do not substitute HOME, copy another scope or re-pin changed identities. |
| unknown / manualRequired / leftover lock | Stop writes. Preserve scope, receipts, journal, partial files and the first error. Do not delete locks or repeat apply to infer recovery. |
| PreparationAlreadyStarted | Limited intent abort is unavailable. The disposition does not validate the payload or authorize rollback. Preserve state for manual assessment. |
| prepared after cancellation | Preparation remains intact and the requested action was not applied. Read the verified state; rerun the same action when ready. Do not delete scope or receipt files. |
| Existing installation without manager receipt | The convenience wrapper cannot adopt it. Retain its original scope/hash and use its reviewed advanced procedure; do not recreate a receipt by hand. |
| Release integrity check failed | Re-extract a separately checksum-verified release. Do not edit the runtime/package fingerprints. |
| PathAliasDenied | Use the actual on-disk spelling and casing. Do not create a link or short-path alias to bypass checks. |

Do not change UAC/ACLs, borrow tokens or disable security controls to manufacture a successful environment. Low integrity alone does not prove OS isolation. Use supported command-specific host authorization when needed and retain the distinction between access denial and a functional failure.

## Questions

- **Does exit zero prove Delphi compatibility?** No; it describes only that command's result contract.
- **Can the archive auto-compile any project?** No. Inspection/build review and a registration proposal are not execution permission. External/untrusted isolation-dependent execution is disabled.
- **Does an installed Skill always load?** No. Discovery, loading and application must be observed for the actual session/task.
- **Can removal delete user changes?** The lifecycle requires ownership/current hashes and preserves conflicts, backups and non-owned files. Do not bypass its refusal.
- **Does restore recover all Windows metadata?** No. Content restoration and complete SACL/file-ID recovery are different; general crash rollback is unsupported.
- **Is a particular model required or a productivity gain guaranteed?** No. The guidance is model-independent; functional evidence does not establish a general speed/cost/quality improvement.

## Reporting a problem

Provide the tool name, sanitized arguments, actual exit/issue codes, a non-sensitive reproduction, expected/observed behavior and the first error. Exclude credentials, private paths/SIDs, complete raw scopes/plans and proprietary sources. Keep original failed/partial evidence locally. See [installation](installation.md) before attempting any further lifecycle operation.
