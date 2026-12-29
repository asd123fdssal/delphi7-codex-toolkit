---
name: delphi7
description: Write, modify or review Object Pascal code for Delphi 7/7.1 Win32, checking language syntax, existing RTL/VCL APIs, object lifetime and UI-thread compatibility. Not for file-format inspection or build-log analysis alone.
---

# Delphi 7 code compatibility

Apply after confirming Delphi 7 in the project instructions and target paths. Do not apply to another Pascal dialect or unrelated stacks in a mixed repository. If the target or modification permission is unclear, investigate read-only. Respond in the user's requested language, including Korean; these English instructions do not require an English response.

Reuse available general planning, incremental implementation, debugging or review guidance when needed. This skill adds Delphi 7 constraints.

## Before changing code

- Follow the DPR/DPK to the affected Unit, interface and implementation uses, INC files, conditional branches, callers and DFM links. Preserve existing names, public signatures, operation order and exception behavior.
- Review against compiler 15.0 and `VER150`. A banner or source constant alone does not establish the 7.1 patch level, active defines or availability of the `CompilerVersion` identifier. Do not introduce that identifier into a new branch before verifying it.
- Before writing, establish the original encoding, BOM, line endings and the editor's byte-preservation behavior. Protect associated DFM, settings and resources. With an unknown encoding, defer writes unless every condition of the strictly ASCII-only local byte-replacement exception is met. Use `delphi7-encoding` when available for file-protection work.

## Implementation and verification

- Do not use generics, anonymous methods, for-in, inline variable declarations, extended RTTI, UnicodeString, TEncoding, TTask or namespaced Units such as System.SysUtils. Match existing conventions without adding dependencies or undertaking a wholesale refactor.
- Syntax outside that list also needs Delphi 7-era evidence or an authorized Delphi 7 compilation of the relevant branch. Consult the applicable items in the [compatibility checklist](references/compatibility.md) for syntax, APIs, objects, events and threads. Check APIs against the actual installed Delphi 7 sources; defer the affected change if their declarations cannot be verified.
- Compare public contracts and affected callers before and after the change. Check cleanup responsibility on normal, exceptional and shutdown paths, VCL main-thread access, synchronization and PAS–DFM links. Record inspected files/symbols, unverified branches and needed regression cases.
- Distinguish static review from actual compilation and execution. Run only separately authorized builds through the provided Pascal MCP; do not bypass it through the shell. Use `delphi7-build` if available. Do not report build success without actual DCC32 evidence.

## Examples on demand

Load only the relevant section of the [syntax and API replacements](references/compatibility.md#syntax). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
