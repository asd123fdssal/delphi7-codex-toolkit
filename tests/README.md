# Public synthetic tests

Use Windows, PowerShell 7.4+ and Python 3.13+. The suites use original synthetic inputs; no Delphi compiler, credentials, business project or installed user Skills are required. Run commands from the extracted Toolkit root.

| Suite | Cases | Scope |
|---|---:|---|
| Static inspection | 106 | Encoding, compatibility and PAS-DFM checks; JSON, process exits and input hashes |
| Project analysis | 43 | Dependency candidates, external registration and CFG/DOF diagnostics; one optional frozen-baseline comparison may be skipped when that baseline is unavailable |
| Skill closure | 16 | Actual protected module and native path checks over separate synthetic copies; fixed mapping, relative links, anchors and rejection cases |
| Package contract | 16 | Existing parser, canonical document, exact mapping and Skill frontmatter over synthetic copies; no installation |
| Release inventory | 19 | Synthetic inventory consistency and rejection cases; test-specific mocks are not runtime/host qualification |

A skipped test is not a pass. Counts describe cases, not supported environments or a quality percentage. These suites do not establish Delphi compilation, example execution, OS isolation, actual compiler dependency selection or automatic Skill application.

## Commands

```powershell
pwsh -NoProfile -File ./tests/run.ps1
python -B -m unittest discover -s tests/project -p 'test_*.py'
pwsh -NoProfile -File ./tests/lifecycle/test-skill-closure.ps1
pwsh -NoProfile -File ./tests/lifecycle/test-package-contract.ps1
python -I -B tools/release/verify-source.py --distribution
python -I -B -m unittest discover -s tests/release -p 'test_*.py'
```

`tests/run.ps1` runs the three static suites, not every suite in the table. It creates a new temporary evidence directory, uses separate PowerShell processes, preserves stdout/stderr and checks source hashes. Its optional `-EvidenceDirectory` must name a new directory outside the source checkout. JSON and exit 0/1 distinguish success/failure.

The closure suite accepts optional `-ToolkitRoot`, `-EvidenceDirectory` and `-CaseFilter`. It imports the real module and invokes only the closure check on newly created synthetic packages. It performs no install, update, restore or removal. A native access refusal is a blocked/failed observation, not a successful check and not permission to weaken the path guard. Full raw results identify the tested module hash and unchanged inputs. `-CaseFilter` supports focused rechecks; a subset result is not a fresh full-suite pass.

Python suites use the standard-library unittest runner and preserve the distinction between failure and skip. The optional project baseline comparison uses `D7_TEST_BASELINE_ROOT` only when a reviewed frozen source is available; an ordinary archive user need not supply it. `verify-source.py --distribution` checks an extracted ZIP; omit `--distribution` in a development checkout that includes the CI file. This stable-tree audit is separate from the synthetic inventory rejection tests and is not an installation authorization or concurrent-path isolation gate.

## Evidence boundaries

The 1.1.1 patch checks the unchanged Skill-closure and package-contract definitions in three local contexts: direct `pwsh -NoProfile -File`, invocation by an outer PowerShell script, and the GitHub-style `pwsh -command ". '{script}'"` wrapper with the documented error preference/exit-code trailer. Each context runs 16+16 cases; repeated contexts are invocation coverage, not new unique definitions. No unrelated 106/43/19 suite replay is required for this test-scope fix. Hosted CI remains a separate execution.

The workflow uses `!cancelled()` and successful checkout/tool outcomes for independent checks. A failed check still fails the job; preparation failures skip dependent checks. There is no continue-on-error. The optional baseline comparison remains skipped when no reviewed baseline is supplied.

The local 1.1.0 work also includes 32 cross-version lifecycle checks using a synthetic Home, covering backup/update/restore/removal. This is separate lifecycle evidence, not an actual-user upgrade or a claim that the public closure suite exercises those operations. No actual-user installation/update or Delphi compilation was performed for this release. The 28 documented Pascal example blocks have declaration/static review only.

The development repository includes `.github/workflows/public-checks.yml`; the distribution ZIP deliberately excludes CI configuration. Public tests remain in both layouts. The v1.1.0 hosted workflow failed in the closure harness and skipped the package step. The v1.1.1 commands were checked in three local invocation contexts; its hosted run is pending publication approval. Full workflow-parser validation was not performed. Preserve first failures and retained evidence rather than turning unexecuted, skipped or blocked work into passes.

Follow-up evidence reuses unaffected earlier passes and executes new and directly affected cases only. Filtered runs are subsets, not a new full-suite pass or compiler/form-loading proof.

The source audit also checks the current-user runtime manifest schema, declared raw file pins, distribution membership and entry binding. It neither imports those modules nor verifies transitive runtime closure (`runtimeClosureVerified: false`). Targeted follow-up execution does not imply a fresh pass of every definition in the table.

The package-contract suite reuses the protected parser over exact package/payload copies. Only its private module fixture root is rebound to the fresh synthetic directory; native path guards remain enabled and the original value is restored. Frontmatter checks cover the reviewed single-line plain name/description profile, not arbitrary YAML. Negative fixtures do not authorize installation. No user scope, account, receipt, backup or namespace is created.
