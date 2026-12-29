# Project integration and build review

[한국어](integration.ko.md) · [User guide](README.md) · [Tools](tools.md)

Use explicit, authorized absolute paths on a local fixed drive. Run examples from the extracted archive root. Inspection, a review manifest, guide creation and compilation are separate operations. None automatically grants the next operation.

## Read-only project inspection

Create a UTF-8 JSON request without BOM containing exactly these keys:

```json
{
  "project_root": "<authorized absolute project directory>",
  "entry": "Demo.dpr",
  "codecs": {}
}
```

```powershell
python -I -B -X utf8 ./stacks/delphi7/scripts/prepare-build-review.py --inspect-json '<absolute inspection request JSON>'
$LASTEXITCODE
```

No compiler/work directory is needed. The tool reports bounded CFG/DOF records, literal DPR/DPK and unit-declaration references, internal candidates, same-name PAS/DCU competition, fingerprints and unknowns. It does not follow external search paths/response files or evaluate conditional activity. Unit implementation imports, method bodies and later includes are outside its bounded declaration scan. Reference candidates are not compiler-selected dependencies.

Exit 0/state=inspectionPartial means report generation, not complete dependency closure or a successful build. Exit 2 is blocked input/reading; exit 1 is unavailable/unexpected analysis. Check issues, configurationIssues, truncated and settingsOmitted. approvalGranted/executionEnabled/writeEnabled remain false. Keep local paths/hashes private.

`dependencySummary` groups names and relative references without resolving them. Conditions are lexical contexts, not active branches. `configuredUnitHints` reports only directory-entry names in permitted in-tree recorded search directories; it does not open/verify those leaves or change unresolved status. Name/host hints do not prove installation, selection or compatibility.

Configuration comparisons describe recorded text or supported normalized values, not effective compiler/IDE equivalence. Missing, duplicate, malformed, unsupported and truncated inputs remain notCompared/unavailable. Defaults, macros, search precedence and output directories are not inferred or applied. Empty settings can be valid IDE defaults; issue counts are not defect counts.

ASCII is the default. Non-ASCII codecs such as `{"Demo.dpr":"cp949"}` are explicit per-file reading assumptions requiring separate evidence. codecCandidates and a successful round trip do not identify the original encoding; encodingConfirmed remains false. No re-encoding or writing occurs.

## Strict build review

Use a separately authorized source/compiler/RTL scope and an existing empty work directory. The UTF-8 request without BOM is limited to 1 MiB and requires all nine keys below. Paths are not created by the CLI. null search/defines retains the CFG review proposal; it does not select an IDE default.

```json
{
  "project_root": "<authorized absolute project directory>",
  "entry": "Demo.dpr",
  "compiler_root": "<authorized absolute compiler directory>",
  "dcc32": "DCC32.EXE",
  "work_root": "<existing empty absolute work directory>",
  "timeout_seconds": 30,
  "codecs": {"Demo.dpr": "cp949"},
  "search": null,
  "defines": null
}
```

```powershell
python -I -B -X utf8 ./stacks/delphi7/scripts/prepare-build-review.py --request-json '<absolute review request JSON>'
$LASTEXITCODE
```

Exit 0 means pendingReview, with approvalGranted=false and executionEnabled=false. Exit 2 means blocked input; exit 1 means unavailable review. Duplicate JSON keys, arbitrary approval fields, invalid paths, ambiguous dependencies and unsupported configuration are refused. Review diagnostic.file/line, projectionRequired, unresolvedPackages and hostReviewRequired. A line diagnostic is not a Delphi compiler error. Do not delete/convert original CFG/DOF settings to bypass refusal or assume later inputs were inspected after the first block.

The strict parser preserves a constrained CFG/DOF grammar, not every IDE option. Supported records include exact alignment/compiler directives, H/W switches, constrained stack pairs, selected warning controls, and single-hop unit aliases. DOF-only settings remain unapplied metadata. Unsupported values/sections, duplicates and conflicts stay blocked. The empty Compiler NamespacePrefix record is IDE-only metadata, not namespace support. Recorded APPTYPE/target/image settings do not establish source/CFG/DOF precedence or full IDE equivalence.

For warning controls, only exact `-w[+-]UNSAFE_TYPE`, `-w[+-]UNSAFE_CODE` and `-w[+-]UNSAFE_CAST` names are accepted; unknown names, duplicates, ERROR/DEFAULT forms and extra arguments are refused. A global `-W` must precede named controls. Stack values use the constrained decimal pair with 1024 ≤ min ≤ max ≤ 2147483647; package stack requests are blocked. Unit aliases do not authorize external paths, chains/cycles, protected RTL names or ambiguous imports. Matching records are still only pending review.

## Project instructions

```powershell
pwsh -NoProfile -File ./common/project-activation/project-guide.ps1 -Action plan -Root '<authorized absolute project directory>' -Target delphi7 -Task review
# Only after reviewing content, holds, selectedEntry and planId:
pwsh -NoProfile -File ./common/project-activation/project-guide.ps1 -Action apply -Root '<authorized absolute project directory>' -Target delphi7 -Task review -PlanId '<returned-planId>'
```

The [guide contract](../../common/project-activation/README.md) requires one observed Delphi entry and no conflicting instructions. Exact lowercase plan is read-only; apply writes one new AGENTS.md and never merges/overwrites existing instructions. Stale plans and unsafe paths are refused; partial output is retained. PlanId is not authorization. Creation does not prove compiler version, effective instruction loading or implicit Skill activation.

## MCP registration proposal

An existing MCP host can register the selected backend with `register_project_tools(mcp, profile_path, profile_sha256, approved_plan_hashes=())`. The default grant tuple is empty. A host-specific `d7.reviewed-projects.v1` profile binds explicit project IDs, requests, RTL/SystemRoot and raw pins. Review those local inputs independently; never copy another machine's profile or consumed grant.

```powershell
python -I -B -X utf8 ./stacks/delphi7/scripts/prepare-mcp-registration.py --profile '<reviewed absolute profile.json>' --profile-sha256 '<reviewed raw sha256>' --output '<new private absolute proposal.json>'
```

This checks the profile envelope and exact six-module pins from the included mcp-runtime.json. It writes a new proposal with an empty grant tuple; existing output is refused. Exit 0/state=written means proposal creation only. Referenced request/pin files are not opened, and no host code is imported, patched, installed or restarted. Keep private paths/identities out of public artifacts. Establish host mapping, backup/restore and supported reconnection separately; live read-only inspection is still required to validate project inputs.

## Compilation boundary

General project auto-compilation is not supported. Use only the separately authorized Pascal MCP contract for reviewed trusted inputs, exact compiler/configuration/options and output roots. Inspection or registration does not provide that authorization. Preserve original hashes, raw logs, numeric exit, artifact identity and process-termination evidence. EXE/BPL execution and IDE package installation are separate operations. Isolation-dependent external/untrusted execution stays disabled; do not bypass a refusal through direct shell DCC32 or another compiler.
