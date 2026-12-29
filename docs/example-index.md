# Delphi 7 examples on demand

These original snippets live in the five existing installed references. The installation remains 12 Skill files plus five references (17 mapped files); this repository index is not an installed Skill dependency. Open only the section relevant to the task.

All examples are **statically reviewed only**. No example was compiled, executed, connected to a database or loaded as a form. Routine/class fragments state their surrounding prerequisites; they are not standalone programs. Preserve the project's byte format and selected declarations when adapting them.

| Topic | Example and limits |
|---|---|
| [Basic syntax](../stacks/delphi7/skills/delphi7/references/compatibility.md#syntax) | Declaration locals, indexed loop, Result and Exit |
| [Memory and containers](../stacks/delphi7/skills/delphi7/references/compatibility.md#memory) | TStringList, owning TObjectList, borrowing TList, typed record/pointer |
| [Threads](../stacks/delphi7/skills/delphi7/references/compatibility.md#threading) | Suspended construction, Resume, Synchronize, cooperative shutdown, critical section |
| [Database](../stacks/delphi7/skills/delphi7/references/compatibility.md#database) | BDE typed parameters, affected rows, transaction failure boundaries |
| [VCL](../stacks/delphi7/skills/delphi7/references/compatibility.md#vcl) | Owner/Parent, modal and MDI closure, timer, bitmap/canvas, double buffering |
| [Win32 messages](../stacks/delphi7/skills/delphi7/references/compatibility.md#win32) | Value-only message handler and delivery limits |
| [INI files](../stacks/delphi7/skills/delphi7/references/compatibility.md#ini-files) | Bounded read/write and file preservation limits |
| [Debugging](../stacks/delphi7/skills/delphi7/references/compatibility.md#debugging) | Sanitized exception-stage output and bare re-raise |
| [Refactoring](../stacks/delphi7/skills/delphi7/references/compatibility.md#refactoring) | Extract calculation while preserving event binding and behavior |
| [Tests and review](../stacks/delphi7/skills/delphi7/references/compatibility.md#testing) | Explicit checks and exception test; nearby review replacement table |
| [Bytes and CP949](../stacks/delphi7/skills/delphi7-encoding/references/byte-preservation.md#byte-examples) | Raw stream read/write, complete ANSI buffer copy, explicit codec check |
| [PAS and DFM](../stacks/delphi7/skills/delphi7-encoding/references/form-links.md#linked-example) | Matching form Unit, DFM, field and event declarations |
| [DPR and DPK](../stacks/delphi7/skills/delphi7-build/references/build-inputs.md#project-examples) | Console project/Unit, runtime package, VER150 conditional |
| [Build assessment](../stacks/delphi7/skills/delphi7-build/references/build-evidence.md#assessment-example) | Illustrative unperformed-build record and first diagnostic triage |

Each Skill points to its relevant section without embedding all examples. No new example-file discovery or lifecycle engine is required. Compiling or executing an adapted example requires the existing authorized Pascal MCP workflow.
