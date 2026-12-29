---
name: delphi7-review
description: Review Delphi 7/7.1 Win32 changes or existing code for evidenced compatibility, lifetime, synchronization, PAS–DFM linkage, byte-preservation and public-contract defects. Not for diagnosing an observed failure or implementing a fix alone.
---

# Delphi 7 change review

Compare requirements with a fixed review snapshot read-only. Reuse available general code-review guidance when needed. Follow affected Delphi paths into callers and resources; do not modify originals or settings during review. Respond in the user's requested language, including Korean.

Check the target's selected versions and runtime paths before applying implementation details from `Rtl/Common/Classes.pas` or `Rtl/Sys/System.pas`. Relevant searches include method/class lookup, field binding, thread waiting, ownership cleanup, MethodAddress and FieldAddress.

## Review by execution path

- **Compilation target:** trace DPR/DPK to affected Units, INC files and defines. Use Delphi 7 compiler 15.0/VER150 to distinguish active and unknown branches. Reject generics, anonymous methods, for-in, inline variables, extended RTTI, UnicodeString, TEncoding, TTask and modern Units such as System.SysUtils. New syntax needs target-version evidence; APIs need actual RTL/VCL declarations, visibility and overload checks. Distinguish installed PAS from the DCU/package actually selected.
- **Public contracts:** compare interface/published/exports names, parameter modes/types, calling conventions, record alignment and string-length units with consumers. Find inputs that change exception propagation, side effects or event order as well as returns. Separate pre-existing defects from introduced regressions.
- **Lifetime:** trace cleanup ownership and remaining aliases through successful creation, partial failure, early return and shutdown. Distinguish visual Parent from Owner. `TComponent.Destroy` cleans owned components and removes itself from its Owner's list. Manual destruction of an owned component alone does not prove double-free; identify a path that later reuses a destroyed reference.
- **Synchronization:** compare direct worker VCL access, form-close/callback races, held locks and waited-for resources. Win32 `TThread.WaitFor` can call `CheckSynchronize` on the main thread when signaled. Inspect state/locks during reentrant callbacks. The presence of both `Synchronize` and `WaitFor` proves neither deadlock nor safety.
- **Files and forms:** compare original/result bytes of PAS/DPR/DPK/INC/DFM/CFG/DOF/RES, encoding evidence for ANSI/CP949/UTF-8, BOM/CRLF, options/search order and resources. Do not convert binary DFM/RES to text. Compare PAS resource directives with DFM root, inheritance and components. Withhold preservation conclusions if original bytes or links are unavailable.
- **DFM name lookup:** equal event names/signatures or field names/types are insufficient if explicit/implicit `published` visibility or RTTI changed. Check root MethodAddress and Owner FieldAddress against inherited method/field tables. Distinguish class construction through registration/OnFindComponentClass from field binding. Inspect inheritance, OnFindMethod and custom routes; do not require `published` indiscriminately for every member.

## Verification and reporting

For each finding, report severity, file/line or symbol, triggering conditions, evidence, impact, minimum fix direction and a recheck case. Separate confirmed defects, conditional risks and unverified scope. Explain non-applicable items. Do not demand stylistic rewrites or new dependencies.

Use impact-based severity: irrecoverable data loss may be Critical; essential-function failure or a required public-contract break High; a bounded regression with a workaround Medium. Severity and certainty are separate; do not assign a high rating without conditions and impact evidence.

Compare build evidence with the target configuration's actual DCC32 invocation, numeric exit, diagnostics, newly generated artifacts and dependency selection. Separate static review from form loading, execution and regression results. No findings does not turn unperformed checks into passes. Report unresolved Critical/High findings and missing mandatory verification as completion blockers.

## Examples on demand

Load only the relevant section of the [wrong-pattern replacements and review checks](../delphi7/references/compatibility.md#review). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
