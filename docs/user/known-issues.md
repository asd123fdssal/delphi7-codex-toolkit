# Known Issues

[English guide](README.md) · [한국어](known-issues.ko.md) · [Troubleshooting](troubleshooting.md)

## Environments

Windows/NTFS with the built-in Administrator account is primary. Other physical PCs, new users and standard-user/non-elevated sessions remain untested; they are not mandatory v1.0 release gates. Account identity, elevation and sandbox permissions are distinct. Do not manufacture another environment through account/token/ACL/UAC changes.

OS isolation is not qualified for automatic external/untrusted project execution. Those operations remain disabled. Static inspection or installation success does not enable them.

## Installation and recovery

- Existing managed, portable or unowned namespaces cannot be automatically adopted. A fresh scope refuses an existing management namespace with `ManagerNamespaceExists`.
- The current-PC lifecycle evidence uses synthetic hosts. Earlier actual-user initial installation/discovery does not qualify the latest actual-user update/removal/recovery.
- User-modified/non-owned files, unknown transactions and partial state are preserved. Do not edit ownership records, delete locks or repeat apply to force recovery.
- Content restore is not complete Windows metadata restoration. Full SACL/file-ID restoration and general crash rollback are unsupported.
- Limited intent abort is available only before preparation; it is not rollback after staging/publication.
- The convenience manager requires its own intact receipt. Existing v1.0.0 current-user installations without that receipt use their original scope/hash with the advanced API; private legacy installations are not migrated automatically.
- Use exact on-disk path casing. Native queries consistently reject case aliases that the earlier provider could resolve permissively.

## Inspection, build and activation

- Inspection is not a full Pascal compiler. Conditional branches, search precedence, external libraries and same-name candidates can remain unresolved.
- Matching CFG/DOF records do not establish effective settings or complete IDE equivalence. Unsupported strict-review input is refused rather than silently removed.
- General project auto-compilation is unsupported. Compiler invocation, EXE/BPL execution and IDE package installation require their separate reviewed contracts; none is granted by the archive.
- Skill discovery, actual loading and application are distinct. Automatic selection for every request and productivity/cost/quality improvements are not guaranteed.
- Guide creation does not establish instruction precedence, effective host activation or OS-level race isolation.

## Follow-up

Version 1.0.x addresses defects and compatibility fixes; 1.x.0 adds features or qualified environments. Unverified environments remain labeled until actual evidence exists. Report reproducible data-loss, security, installation or essential-function defects using the [issue guidance](troubleshooting.md#reporting-a-problem).
