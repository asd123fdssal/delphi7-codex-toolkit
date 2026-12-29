---
name: delphi7-memory
description: Trace and fix Delphi 7/7.1 Win32 object, interface, buffer and Windows-resource ownership, exception-path leaks, double frees, use-after-free or growing handle counts. Not for Win32 calling conventions or buffer formats alone.
---

# Object, interface and resource lifetime

Verify the target Delphi 7 Win32 declarations/implementations and selected Units; do not assume another installation's patch level or build selection. Respond in the user's requested language, including Korean.

For each resource, map acquisition → success condition → owner/borrowers → transfer → last use → cleanup. Include form closure and worker shutdown when they affect lifetime. Use `delphi7-vcl` or `delphi7-threading` only when available and relevant.

## Determine cleanup ownership

- **Direct ownership:** protect immediately after successful acquisition with `try...finally`. Nest protection, or prove valid initial states/cleanup conditions, so a failed second acquisition does not leak the first. For constructor exceptions, inspect destruction of partially initialized fields and inherited calls. Check cleanup exceptions that leave other resources behind.
- **Transfer and borrowing:** inspect container add/delete/replace/clear implementations and ownership settings, component Owner and parent-control destruction. Assign cleanup separately for successful and failed transfer. Do not free borrowed objects. The nil check in `TObject.Free` and resetting one variable with `FreeAndNil` do not validate aliases or callbacks.
- **Interfaces:** inspect actual `_AddRef`/`_Release` implementations, delegation and overrides. System.pas `TInterfacedObject` destroys itself on the release path reaching count zero. In Classes.pas, `TComponent` returns -1 from these methods when FVCLComObject is nil and does not manage a reference count. Do not assume an interface keeps an object alive before checking its implementation.
- For reference-counted objects, find object variables left behind when the last interface disappears through arguments, temporary results, field assignment or scope exit; inspect cycles. Do not mix manual `Free` with reference-counted lifetime. For non-counted implementations, finish interface use/cleanup before the actual owner disappears.

## Buffers and Windows handles

- Match allocator/deallocator, module boundaries, failure returns, valid ranges and completion of asynchronous use. Pointer casts do not transfer ownership. Do not apply one invalid value or closing function to every handle type.
- In Classes.pas, `THandleStream` stores a supplied handle without closing it; `TFileStream` opens its file and uses `FileClose` for a valid handle during destruction. Separate wrapper and raw-handle cleanup. SysUtils file search requires `FindClose` after successful `FindFirst`, using `Windows.FindClose` in the Win32 branch.
- Verify new API/cleanup pairs in target Delphi 7 declarations, call sites and the resource contract where needed. Hold changes with unknown ownership/call boundaries. Preserve public contracts, exception propagation, VCL main-thread constraints and PAS–DFM links. Do not write without permission, backups and encoding/BOM/CRLF preservation evidence. Do not arbitrarily change binary DFM/RES or CFG/DOF.

## Verification

For normal, intermediate-failure, early-return and shutdown paths, establish exactly one final cleanup owner for each successful acquisition and cleanup after last use. For suspected leaks, compare counts by resource type before/after repeated equivalent work and after normal shutdown; distinguish intentional caches from unrecovered resources. Without measurement permission/evidence, provide a measurement plan and static findings only. Source analysis alone does not prove leak resolution, runtime safety or actual DCC32 build success.

## Examples on demand

Load only the relevant section of the [ownership, containers and pointer examples](../delphi7/references/compatibility.md#memory). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
