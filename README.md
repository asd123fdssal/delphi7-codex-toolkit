# Codex Development Toolkit 1.0.0

[한국어](README.ko.md) · [Release notes](RELEASE-NOTES.md)

## Project

A Delphi 7 Toolkit for Codex: task-specific Skills, byte-preserving inspection, explicit project instructions and scoped Skill installation. It targets Win32 and the existing VCL/RTL, not modern Delphi or other language stacks.

## Features

- Twelve Skills with five required local references.
- Read-only project/configuration inspection and constrained build-review manifests.
- Static encoding, compatibility and PAS–DFM checks.
- Explicit project-guide plan/apply and MCP registration proposals.
- Owned-scope install, status, backup, update, content restore, removal and limited intent abort.

## Supported environment

Windows/NTFS with the built-in Administrator account is the primary environment. Other physical PCs, new users and standard-user/non-elevated sessions are untested. Account identity does not prove elevation or OS isolation. See [environment](docs/user/environment.md).

## Requirements

Use PowerShell 7.4+ for PowerShell tools and Windows/Python 3.13+ for Python tools. Windows PowerShell 5.1 is not supported. Reading source does not require Delphi. Compilation needs a separately licensed, reviewed Delphi installation and an appropriately configured host. Skills need a Codex host that can discover and load them.

## Installation

Verify the archive SHA-256 against its separately supplied checksum, then extract to a new directory. Preserve relative paths and follow the [installation guide](docs/user/installation.md). Keep the exact 13-file installer runtime separate from the package's 17 mapped Skill/reference files. Existing managed namespaces or unowned files are not adopted.

## Quick start

From the extracted archive root, inspect an authorized file without compiling:

```powershell
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-encoding.ps1 -Root '<authorized absolute project root>' -Path 'Main.pas' -Json
```

Read the JSON and actual exit code. Zero means only that the selected check reported no issue. Continue with the [read-only quick start](docs/user/quick-start.md).

## Skills

Describe the Delphi 7 task naturally, or name a Skill when needed. Choose guidance by task and risk; discovery is not proof of loading or application. See the [Skill catalog](docs/user/skills.md). No productivity, cost or quality improvement rate is promised.

## Integration

Start with [project inspection](docs/user/integration.md). Project-guide `plan` is read-only; explicit `apply` creates one new AGENTS.md and refuses existing instructions. MCP preparation produces a proposal with no execution grants; it does not install or restart a server.

## Build and verification

Build review returns `pendingReview`, not permission or a successful build. General project auto-compilation is not supported. Isolation-dependent execution of external/untrusted projects is disabled. Keep source/configuration bytes, logs, numeric exit codes and artifact identities separate from static findings. See [tools](docs/user/tools.md) and [integration](docs/user/integration.md).

To reproduce the distribution archive from this source, use an existing empty output directory:

```powershell
pwsh -NoProfile -File ./tools/release/build.ps1 -OutputDirectory '<new-existing-empty-directory>'
```

This creates one new ZIP using the fixed package inputs. It does not compile Delphi, install Skills or overwrite an existing archive. Archive reproduction does not qualify a host or grant execution permission.

## Update and uninstall

Use a fresh scope-bound plan and exact PlanId. Update/restore require the reviewed package hash; uninstall rejects package arguments. Preserve non-owned or user-modified files, backups and transaction records. Stop on `unknown` or `manualRequired`. Follow [lifecycle commands](docs/user/installation.md#lifecycle-operations).

## Limits

Current-PC lifecycle evidence uses synthetic hosts; earlier first-installation/discovery was observed for an actual user. The latest actual-user lifecycle and other-PC behavior are not qualified. Complete SACL/file-ID restoration and general crash rollback are not supported. See [Known Issues](docs/user/known-issues.md).

## Troubleshooting

Preserve the first error, exit code and partial state. Do not delete locks, edit ownership records, re-pin changed inputs or weaken ACL/UAC controls to bypass a refusal. Use [troubleshooting](docs/user/troubleshooting.md).

## License

Read [LICENSE](LICENSE), [NOTICE](NOTICE.md) and the [file-level license record](licenses/original-files.json) for the applicable scope. Delphi, proprietary RTL/VCL/Help, commercial components and user business sources are not bundled.
