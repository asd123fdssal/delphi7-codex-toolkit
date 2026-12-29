---
name: delphi7-win32
description: Write or review Delphi 7/7.1 Win32 API and DLL calls for ANSI/Wide selection, record layout, calling conventions and message/callback/handle lifetime. Not for ordinary VCL events or identifying a file's encoding.
---

# Delphi 7 Win32 call boundaries

Trace target Unit uses/active branches, same-named wrappers, the actual DLL and exported symbols. Read declarations together with external mappings in the installed `Source/Rtl/Win/Windows.pas`; preserve existing public contracts. Changing call strings does not authorize converting source, DFM or resources. Declarations alone do not prove target-OS support or execution behavior. Respond in the user's requested language, including Korean.

Hold writes if permission, original-byte backup, encoding/BOM/CRLF preservation or editor preservation evidence is missing. An unknown-encoding exception requires separately verifying every condition of the stack's strictly ASCII-only local byte replacement.

## Arguments and memory

- Match argument order, value/`var`/pointer passing, return type and calling convention to the DLL contract. Check the target Delphi 7 declarations: BOOL is LongBool, THandle aliases System.THandle (LongWord), and WPARAM/LPARAM/LRESULT are Longint in the legacy declarations. Do not hide mismatches with arbitrary Boolean/Integer/pointer casts.
- Unsuffixed CreateFile and FindFirstFile map to A variants in Delphi 7. W calls require PWideChar and WideString or WideChar storage kept alive for the call's full use. Do not reinterpret ANSI addresses as Wide addresses. Establish source code page and possible loss before conversion.
- Provide sufficient writable output storage. Check whether lengths count bytes or characters and include terminators; handle actual returned lengths, truncation and partial results. Distinguish CP949 multibyte boundaries from WideChar element counts.
- FindFirstFile's `var` result TWin32FindData is the A structure; pair FindFirstFileW with TWin32FindDataW, including its filename array. Compare field order, widths, offsets, alignment, total size and required size-field value. TMsg being a packed record does not justify packing every record or changing project alignment.

## Messages and callbacks

- Establish each message's WPARAM/LPARAM value/pointer meaning, recipient process/thread and return contract. For SendMessage, check synchronous waits/reentrancy against recipient locks and UI waits. A successful BOOL from [PostMessageA](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-postmessagea) establishes only queueing.
- Do not leave stack addresses, temporary strings or destructible form references in asynchronous delivery. Check whether the particular message permits pointers; do not pass raw addresses across processes. Prefer values or identifiers where possible. For separately retained same-process data, establish cleanup and duplicate handling for posting failure, cancellation, non-delivery, window destruction and handle reuse.
- [EnumThreadWindows](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-enumthreadwindows) uses TFNWndEnumProc through TFarProc/Pointer in legacy declarations, so compile-time signature checking is insufficient. Verify a stdcall routine taking HWND and Longint and returning BOOL, as with CheckTaskWindow in `Source/Vcl/Forms.pas`. Do not force an ordinary object-method or nested-routine address into it.
- Verify callback stop/continue return rules and exception translation; Delphi exceptions must not cross an external call boundary. For registered callbacks, wait for in-flight invocations after unregistering before freeing context/module state. Do not update VCL directly from worker threads.
- For Delphi callbacks entered from external-DLL or directly created Win32 threads, independently establish that module's RTL/memory-manager initialization and allocation/free ownership. `BeginThread` in `Source/Rtl/Sys/System.pas` sets IsMultiThread and enters through ThreadWrapper. Do not assume external paths do the same or merely change the flag. Hold affected changes without safety evidence.

## Handles and assessment

- Check API-specific failure values and error-query rules. FindFirstFile requires INVALID_HANDLE_VALUE detection. If GetLastError is meaningful for a failure, preserve it before other calls, logging or cleanup. Do not classify every message return of zero as failure.
- Protect directly owned handles immediately after successful acquisition using `try...finally` or the existing equivalent. Use CloseHandle for file handles and Windows.FindClose for FindFirstFile search handles. Do not close borrowed handles, double-close or release them while operations still use them. Preserve cleanup errors alongside the original error.
- For each call, record declaration/mapping evidence, buffer/handle owner and last use, and expected normal/failure/shutdown results. Check Korean-character boundaries, failure values and late callbacks for data loss or double cleanup. Hold affected changes with an unclear contract. Separate static consistency from independently authorized compilation and API execution.

## Examples on demand

Load only the relevant section of the [value-only window message example](../delphi7/references/compatibility.md#win32). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
