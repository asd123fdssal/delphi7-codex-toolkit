# Included tools and exit codes

[User guide](README.md) · [한국어](README.ko.md)

## Entry points

| Entry | Purpose |
|---|---|
| `stacks/delphi7/scripts/prepare-build-review.py --inspect-json <request>` | Bounded read-only project inventory. |
| `stacks/delphi7/scripts/prepare-build-review.py --request-json <request>` | Strict pending build review; no compilation. |
| `stacks/delphi7/scripts/prepare-mcp-registration.py --profile <file> --profile-sha256 <hash> --output <new-file>` | Private registration proposal; no grants or host modification. |
| `common/project-activation/project-guide.ps1` | Explicit read-only plan or new AGENTS.md creation. |
| `installers/codex-skills/current-user-skills.ps1` | Reviewed current-user scope and lifecycle. |
| `installers/codex-skills/parent-bootstrap.ps1` | Separate planning/creation of missing loader parents. |

See [integration](integration.md) and [installation](installation.md) for exact input and mutation contracts. Source-repository environment/build/fixture commands absent from this archive are not required by these workflows.

## Static checks

From the extracted archive root, use PowerShell 7.4+ with an authorized narrow root and relative file path:

```powershell
$sampleRoot = '<authorized absolute project directory>'
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-encoding.ps1 -Root $sampleRoot -Path 'Main.pas' -Json
$LASTEXITCODE
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-compatibility.ps1 -Root $sampleRoot -Path 'Main.pas' -Json
$LASTEXITCODE
pwsh -NoProfile -File ./stacks/delphi7/scripts/check-dfm.ps1 -Root $sampleRoot -Path 'Main.dfm' -Json
$LASTEXITCODE
```

DFM checking also reads the same-name PAS within the authorized root. The included common.ps1/source.ps1 dependencies must remain beside the entry scripts. No Git checkout, Delphi compiler or private fixture is needed.

`-Json` emits tool, status, exitCode, issues and data. Read issue kind/code/file/line together and compare the actual process exit code. Pre-body binding/policy failures may have no JSON.

| Exit | Static status | Meaning |
|---|---|---|
| 0 | ok | No reportable item in the selected check, not full compatibility. |
| 1 | findings | A pattern, missing link or other finding. |
| 2 | failed | Input, scope, access or processing failure. |
| 3 | unknown | Unresolved encoding or analysis. |

Mixed results use precedence 2 → 1 → 3 → 0. Inspection/build-review Python commands instead return 0 for report/pendingReview, 2 for blocked input and 1 for unavailable/unexpected analysis. Guide commands return 0 for planReady/creation, 1 for held plans and 2 for caught failures. Installation has its own [exit contract](installation.md#read-only-status).

## What checks do not prove

Encoding candidates and round trips do not uniquely establish a non-ASCII file's original codec. Unsupported/binary formats retain their uncertainty; nothing is converted. Compatibility uses patterns rather than full parsing/type checking/directive expansion. DFM checks do not verify inherited fields, event types, RTTI, actual streaming or form loading. Zero is not a successful compile or runtime result.

Keep raw source/BOM/newlines and linked PAS–DFM files unchanged. Preserve unknowns and the first failure. Do not bypass a refusal with direct compiler execution or a different tool.
