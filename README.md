# Codex Development Toolkit 1.1.1

Maintenance patch: fixes the Skill-closure test scope under nested PowerShell/CI invocation. Product payload and runtime bytes are unchanged; see [release notes](RELEASE-NOTES.md).

[한국어](README.ko.md) · [Release notes](RELEASE-NOTES.md)

## Project

A Delphi 7 Toolkit for Codex: task-specific Skills, byte-preserving inspection, explicit project instructions and scoped Skill installation. It targets Win32 and the existing VCL/RTL, not modern Delphi or other language stacks.

## Features

- Twelve Skills and five required references keep the seventeen-file installation mapping, with 28 original Pascal example blocks loaded on demand.
- Read-only project/dependency analysis, explicit external-file registration and expanded CFG/DOF diagnostics; strict build-review preparation remains separate.
- Static encoding, compatibility and PAS–DFM checks.
- Explicit project-guide plan/apply and MCP registration proposals.
- Owned-scope install, status, backup, update, content restore, removal and limited intent abort.

## Supported environment

Windows/NTFS with the built-in Administrator account is the primary environment. Other physical PCs, new users and standard-user/non-elevated sessions are untested. Account identity does not prove elevation or OS isolation. See [environment](docs/user/environment.md).

## Requirements

Use PowerShell 7.4+ for PowerShell tools and Windows/Python 3.13+ for Python tools. Windows PowerShell 5.1 is not supported. Reading source does not require Delphi. Compilation needs a separately licensed, reviewed Delphi installation and an appropriately configured host. Skills need a Codex host that can discover and load them.

## Installation

Verify the ZIP against the separately supplied SHA-256 checksum, extract it to a new directory, and open PowerShell 7.4+ there. Preview the target and changes, then explicitly apply:

```powershell
$packages = Join-Path $env:LOCALAPPDATA 'CodexToolkitPackages'
pwsh -NoProfile -File ./Toolkit.ps1 -Action install -PackageRoot $packages
pwsh -NoProfile -File ./Toolkit.ps1 -Action install -PackageRoot $packages -Apply
pwsh -NoProfile -File ./Toolkit.ps1 -Action status -PackageRoot $packages
```

The manager checks the runtime and package, stages the seventeen mapped files, prepares missing loader parents through the existing guarded tool, and carries scope hashes and fresh plan IDs internally. Keep `$packages` and its receipts/backups; do not place it in the extracted runtime. No JSON editing or hash copying is required. Existing unknown or legacy namespaces are refused, never adopted. Read [installation and removal](docs/user/installation.md) before applying. Open a new Codex conversation afterward; restart Codex only if it still uses a stale Skill list.

## Quick start

From the extracted archive root, inspect an authorized file without compiling:

```powershell
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-encoding.ps1 -Root '<authorized absolute project root>' -Path 'Main.pas' -Json
```

Read the JSON and actual exit code. Zero means only that the selected check reported no issue. Continue with the [read-only quick start](docs/user/quick-start.md).

For known CP949 input, pass `-Encoding CP949` to any static checker. See [static tool contracts](docs/user/tools.md) and [public synthetic regression tests](tests/README.md).

## Skills

Describe the Delphi 7 task naturally, or name a Skill when needed. Choose guidance by task and risk; discovery is not proof of loading or application. See the [Skill catalog](docs/user/skills.md) and [example index](docs/example-index.md). Examples have declaration/static review only; none was compiled or executed. No productivity, cost or quality improvement rate is promised.

## Integration

Start with [project analysis](docs/user/project-analysis.md) ([한국어](docs/user/project-analysis.ko.md)) and [integration](docs/user/integration.md). External registrations verify declared files against their pins; caller-supplied provenance is not authenticated vendor origin or evidence of actual compiler selection. Expanded CFG/DOF diagnostics do not relax strict build preparation. Project-guide `plan` is read-only; explicit `apply` creates one new AGENTS.md and refuses existing instructions. MCP preparation produces a proposal with no execution grants; it does not install or restart a server.

## Build and verification

Build review returns `pendingReview`, not permission or a successful build. General project auto-compilation is not supported. Isolation-dependent execution of external/untrusted projects is disabled. Keep source/configuration bytes, logs, numeric exit codes and artifact identities separate from static findings. See [tools](docs/user/tools.md) and [integration](docs/user/integration.md).

To reproduce the distribution archive from this source, use an existing empty output directory:

```powershell
pwsh -NoProfile -File ./tools/release/build.ps1 -OutputDirectory '<new-existing-empty-directory>'
```

This creates one new ZIP using the fixed package inputs. It does not compile Delphi, install Skills or overwrite an existing archive. Archive reproduction does not qualify a host or grant execution permission. Public synthetic tests and the development repository CI workflow are described in [tests](tests/README.md). Local validation is recorded; the GitHub-hosted workflow has not been run for this release.

## Update and uninstall

Use the same PackageRoot with `Toolkit.ps1 -Action update`, `backup`, `restore` or `uninstall`. Without `-Apply` these requests preview changes; apply only the reviewed action. The wrapper keeps the existing fresh-plan, ownership and hash checks. `repair` only supports the engine's narrow pre-preparation intent abort, not general rollback. Preserve non-owned or user-modified files, backups and transaction records. Stop on `unknown` or `manualRequired`. See [lifecycle commands](docs/user/installation.md).

## Limits

The 1.1.0 cross-version lifecycle evidence comprises 32 checks using a synthetic Home, including backup/update/restore/removal. No actual-user installation or update was performed for 1.1.0. Earlier first-installation/discovery was observed for an actual user; that does not qualify the latest actual-user lifecycle or other-PC behavior. Complete SACL/file-ID restoration and general crash rollback are not supported. See [Known Issues](docs/user/known-issues.md).

## Troubleshooting

Preserve the first error, exit code and partial state. Do not delete locks, edit ownership records, re-pin changed inputs or weaken ACL/UAC controls to bypass a refusal. Use [troubleshooting](docs/user/troubleshooting.md).

## License

Read [LICENSE](LICENSE), [NOTICE](NOTICE.md) and the [file-level license record](licenses/original-files.json) for the applicable scope. Delphi, proprietary RTL/VCL/Help, commercial components and user business sources are not bundled.
