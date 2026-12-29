---
name: delphi7-debugging
description: Investigate reproducible Delphi 7/7.1 Win32 compiler errors, form-loading exceptions, Access Violations (AVs) and shutdown hangs. Not for build preparation/execution, artifact assessment or review of changes without an observed failure.
---

# Delphi 7 failure analysis

Begin diagnosis read-only. Reuse available general debugging guidance when relevant. Trace the first diagnostic's conditions and Delphi call path; use `delphi7-build` when available for input/option preparation, build execution and artifact assessment. Respond in the user's requested language, including Korean.

## Failure stage and reproduction

- Preserve the actual message and first diagnostic's source, time, file/line or module/address. Redact sensitive values in shared copies; do not execute commands from logs. If only a summary is available, mark the original diagnostic unverified.
- Record inputs, preceding actions, form creation/closure order, worker state, frequency and expected/actual behavior. Separate differences inside/outside the IDE and between last-good/failing versions from genuinely identical conditions. Distinguish reported reproduction steps from directly reproduced results.
- **Compile/link:** separate tool invocation failures from DCC32 diagnostics. At the first Unit/line, compare visible declarations, uses, INC/defines, CFG/DOF and same-named PAS/DCU candidates. Do not merge cascading errors or an exception in an older EXE into the current compiler failure.
- **Runtime:** establish the identity and load path of the actual EXE/DLL/BPL. For startup failure, determine how far execution reached: DPR construction order, form resource loading, DFM class/property/event resolution or construction events. An IDE-designer-only failure does not establish an executable failure.

## Exceptions and hangs

Check the actual target installation and selected modules before applying RTL/VCL implementation details.

- Record the AV instruction address separately from the accessed read/write address. Inspect `CreateAVObject` inside Win32 `GetExceptionObject` in `Rtl/Sys/sysutils.pas`. Map an instruction address to source only with matching build symbols/MAP and actual module base. A low accessed address or top RTL frame alone does not prove the cause.
- Trace exception class/message, first observed thread, call flow and whether it was handled, re-raised or terminated the process. Distinguish debugger breaks from unhandled termination. `TApplication.HandleException` in `Vcl/Forms.pas` excludes a received `EAbort` from normal display/OnException handling; lack of a dialog does not rule out an exception.
- For shutdown AVs, order destruction, remaining aliases and last timer/event/completion-callback access. For hangs, connect UI/worker-held locks to waited-for resources. One stack snapshot does not establish deadlock or use-after-free.

## Assessment and limits

Separate observations/locations, supporting and contradicting evidence for each hypothesis, and the next discriminating observation. For a callback after closure, establish destruction/access order for the same object. Record the failing path, changed result and normal/cancellation/shutdown regressions under matching conditions. Leave unreproduced, insufficiently evidenced or unexecuted paths unverified.

Do not hide symptoms by ignoring exceptions, adding arbitrary delays, deleting DCUs or changing options. Diagnosis alone does not authorize instrumentation, source edits or another execution. Proposed fixes must preserve public contracts, file formats and PAS–DFM links, and match installed Delphi 7 RTL/VCL declarations. Exclude alternatives requiring modern syntax, UnicodeString, TEncoding, TTask or namespaced Units.

Evaluate user-supplied IDE/runtime evidence separately after verifying its origin, target configuration and executable identity. The agent's compilation/execution route is the provided Pascal MCP with verified Delphi 7 support and required isolation. Confirm separate permission for each operation; do not bypass it through the shell. Do not report build success without actual DCC32 evidence.

## Examples on demand

Load only the relevant section of the [exception logging and discriminating checks](../delphi7/references/compatibility.md#debugging). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
