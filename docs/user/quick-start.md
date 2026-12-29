# Read-only quick start

[한국어](quick-start.ko.md) · [User guide](README.md)

To install the Skills first, use the [three-command installation flow](installation.md). The following inspection commands are separate and remain read-only.

## 1. Choose an authorized input

Use Windows/Python 3.13+ and an existing narrow project you are authorized to read. Run from the extracted archive root. No Delphi compiler or Skill installation is required. Replace placeholders with reviewed absolute paths; these commands do not create the sample project.

Create a UTF-8 request JSON without BOM containing exactly these three keys:

```json
{
  "project_root": "<authorized absolute project directory>",
  "entry": "Tiny.dpr",
  "codecs": {}
}
```

Empty codecs is for ASCII input. Non-ASCII per-file codecs are explicit reading assumptions supported by separate evidence, not proof of original encoding.

## 2. Inspect and read the result

```powershell
$python = '<absolute path to Python 3.13+ executable>'
$requestPath = '<absolute path to the reviewed request JSON>'
$raw = & $python -I -B -X utf8 ./stacks/delphi7/scripts/prepare-build-review.py --inspect-json $requestPath
$code = $LASTEXITCODE
$report = $raw | ConvertFrom-Json -ErrorAction Stop
$report
$code
```

Exit 0/state=inspectionPartial means a bounded report was produced. Review issues, unresolved entries and truncation. approvalGranted, executionEnabled and writeEnabled stay false. Missing/invalid JSON or a failed process is not success. Keep private paths/hashes local; sanitize before sharing. See [integration](integration.md).

## 3. Select guidance

Check that Codex discovers and actually loads the required [Skills](skills.md). A natural-language request can select guidance, but another user's installation does not establish your state. Follow [installation](installation.md) if needed.

For project instructions, first inspect a read-only plan:

```powershell
pwsh -NoProfile -File ./common/project-activation/project-guide.ps1 -Action plan -Root '<authorized absolute project directory>' -Target delphi7 -Task review
```

A single observed entry and no conflicting instructions are required. Writing is a [separate explicit apply](../../common/project-activation/README.md), not a consequence of requesting a plan. For the included static checks, see [tools](tools.md).
