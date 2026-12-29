---
name: delphi7-legacy
description: Understand hidden dependencies and behavior in an existing Delphi 7/7.1 Win32 project, or refactor it incrementally while preserving behavior. Not for new-code development, file-format identification or failure diagnosis alone.
---

# Preserve legacy Delphi 7 behavior

Treat analysis requests as read-only. Reuse available incremental implementation guidance when needed. Identify Delphi initialization order, form links and external contracts that make a seemingly independent extraction change behavior. Respond in the user's requested language, including Korean.

Check the target installation and selected Unit versions before relying on implementation details in `Vcl/Forms.pas`, `Rtl/Common/Classes.pas` and `Rtl/Sys/System.pas`. Static source inspection does not establish runtime order.

## Trace behavior before changes

1. Follow one input through the target feature to returns/exceptions, file/DB effects and UI events. Identify whether each observation comes from code or execution. Do not silently fix even suspicious existing behavior during a preservation refactor without confirming the requirement.
2. Compare DPR construction order; Unit uses/initialization/finalization; INC branches; first form/data-module references; and destruction order. `TApplication.CreateForm` assigns the reference before invoking the constructor. A non-nil reference is not completed initialization. Check when the main form is selected and how `OldCreateOrder` affects `TCustomForm.DoCreate`/`DoDestroy`.
3. Even without PAS callers, inspect DFM inheritance/event names, runtime registration, DLL exports and external callers. `TReader.ReadPropValue` in `Rtl/Common/Classes.pas` reads a nonempty method property's name and resolves it through `FindMethod`. A text-name search is insufficient to declare a member unused or delete it.
4. Connect CFG/DOF paths/defines, DPK requires/contains and external component/DLL/BPL roles. Separate source references, IDE registration, installed version, actual build selection and runtime loading. Hold changes dependent on unknown external contracts; do not compensate by installing components or reordering paths.

When moving event handlers or component fields, preserve existing names, signatures and field types together with explicit/implicit `published` visibility and inherited RTTI. Trace root method lookup, component-class lookup through field class tables/registration/custom hooks, and Owner field binding separately. Check OnFindMethod, OnFindComponentClass and other existing routes. Do not move every member to `published`; registered classes do not guarantee automatic field binding.

## Minimal changes and regressions

- Within authorized scope, preserve naming, structure, public signatures, calling conventions, string byte units, ownership and VCL main-thread access. When extracting a handler's calculation, retain handler name/signature, call order and exception boundaries. Check whether an extracted `Exit` originally needed to exit the caller as well.
- Use syntax verified for Delphi 7 and declarations from the installed RTL/VCL. Do not replace them with generics, anonymous methods, inline variables, for-in, extended RTTI, UnicodeString, TEncoding, TTask or modern namespaced Units. Treat public-contract/architecture changes and new dependencies as separate decisions.
- Preserve PAS/DPR/DPK/INC/DFM/CFG/DOF/RES formats, encoding, BOM, CRLF, options/resources and PAS–DFM links. Do not text-edit or convert binary DFM/RES. Defer writes for uncertain formats/links. With unknown encoding, only a separately established strictly ASCII-only local byte replacement may qualify.
- Before the first linked-file write, establish permission, writability, original hashes/backups, editor preservation, expected bytes and recovery conditions for the entire set. Check concurrent changes immediately before each write; compare all bytes/links afterward. Stop additional saves, form loads and builds on partial failure/mismatch. Recover from an authorized backup only for a confirmed state produced by this write, never overwriting external changes.
- At each step, compare normal, boundary, failure, cancellation and shutdown behavior for the same inputs/configuration. Include exception and side-effect ordering. Do not broaden changes while differences are unexplained. Evaluate supplied IDE/runtime evidence separately with source/configuration checks. Static-only comparison leaves build/runtime equivalence and external paths unverified.
- The agent's compilation/execution route is the provided Pascal MCP with verified Delphi 7 support and required isolation. Confirm each operation's permission; do not bypass it through the shell. Actual DCC32 evidence is required for build-success claims.

## Examples on demand

Load only the relevant section of the [minimal extraction example](../delphi7/references/compatibility.md#refactoring). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
