# Public static regression tests

Use Windows with PowerShell 7.4 or newer. No Delphi compiler, credentials, business project or private evidence is required.

```powershell
pwsh -NoProfile -File ./tests/run.ps1
```

The runner creates a new temporary evidence directory, runs each suite in a separate PowerShell process, and returns JSON plus exit code 0 (all checks passed) or 1 (failure). It preserves stdout/stderr and checks source hashes. Each suite creates original synthetic inputs and compares their bytes before/after inspection. Evidence is retained for diagnosis. An optional `-EvidenceDirectory` must name a new directory outside the source checkout.

These tests establish bounded static inspection behavior, not Delphi compilation, runtime correctness, OS isolation or automatic Skill application.
