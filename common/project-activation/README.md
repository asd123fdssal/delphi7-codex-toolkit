# Explicit project instructions

[English integration guide](../../docs/user/integration.md) · [한국어 연동 안내](../../docs/user/integration.ko.md)

`project-guide.ps1` provides a read-only plan and explicit creation of one new AGENTS.md. Run it from the extracted archive root only for a project you are authorized to read and, for apply, modify.

```powershell
pwsh -NoProfile -File ./common/project-activation/project-guide.ps1 -Action plan -Root '<authorized absolute project directory>' -Target delphi7 -Task memory
# Review content, holds, selectedEntry and planId before this separate action:
pwsh -NoProfile -File ./common/project-activation/project-guide.ps1 -Action apply -Root '<authorized absolute project directory>' -Target delphi7 -Task memory -PlanId '<returned-planId>'
```

Actions are exact lowercase plan/apply. Task must be a registered key in the [Skill catalog](../../docs/user/skills.md). The write path requires one observed Delphi entry. Optional Entry must exactly match that observed name; it does not override multiple-entry ambiguity. Mixed/modern/other-language/unknown projects, existing or nested instructions/overrides/candidates, links and unsafe paths remain held or blocked. Parent instructions are not read or modified.

Plan reads bounded filenames and metadata, not project bodies, keys or logs. It returns content, metadata/tool/template fingerprints and planId without writing. Apply recalculates the plan and refuses changed metadata or runtime/templates. This does not detect adversarial content changes that preserve the observed metadata. A PlanId is neither an authorization token nor compiler/OS permission.

Apply creates one AGENTS.md of at most 4 KiB using CreateNew, UTF-8 without BOM and exclusive sharing; it checks bytes through the same handle. Existing files are not overwritten or merged. Subsequent failures retain createdFileRetainedForReview rather than automatically deleting/retrying. OS-level isolation against hostile concurrent path replacement is not provided.

Exit 0 means planReady or file creation; 1 means a held plan; 2 means a blocked/caught failure with JSON. Pre-body PowerShell binding failures may lack JSON. File creation leaves effectiveInstructions=unverified, compilerVersionVerified=false and implicitActivationObserved=false. Verify host loading separately.

The archive includes the required templates, detector, task map and modules. Other source-repository preview, detection and synthetic-fixture commands are not part of this public workflow and are not required.
