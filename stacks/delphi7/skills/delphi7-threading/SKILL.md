---
name: delphi7-threading
description: Review or modify Delphi 7/7.1 Win32 TThread startup, cancellation and shutdown, VCL main-thread delivery, Synchronize/WaitFor use, races and deadlocks. Not for ordinary single-thread exception handling.
---

# Worker and main-thread synchronization

Check target Delphi 7 Win32 declarations/implementations, overrides and selected Unit versions before applying these rules. Respond in the user's requested language, including Korean.

Order the objects and wait targets accessed by constructor, worker, UI and destructor. Use `delphi7-vcl` or `delphi7-memory` separately only when available and needed for form-close policy or ownership.

For external-thread or direct Win32 entry, inspect System.pas `BeginThread`/`ThreadWrapper` and who sets `IsMultiThread`. Do not assume equivalent RTL initialization or change the global flag arbitrarily.

## Startup and UI delivery

- Compare Classes.pas Win32 behavior with actual subclass overrides. Default `TThread.Create(False)` resumes in `AfterConstruction`, so field/event assignments after construction can race with `Execute`. Establish ownership, notifications and inputs before starting. With `Create(True)`, identify who calls `Resume` after setup and how pre-start failure is handled.
- Read/write VCL controls only on the main thread. A worker must secure delivered values/lifetime and release locks before delivery. `TThreadMethod` is a parameterless object method. Distinguish protected instance `Synchronize(Method)` from public class `Synchronize(AThread, AMethod)`. Do not substitute anonymous methods or newer thread APIs.
- `Synchronize` invokes directly on the main thread but waits for main-thread handling/signaling from a worker. Verify a route to `CheckSynchronize`, such as `TApplication.Idle`; do not assume a custom loop or shutdown continues servicing it. Trace propagation of callback exceptions back to the worker.

## Races and deadlocks

- Check reads, writes, check-then-use and destruction of each shared field under the same protection rule. After successful `TCriticalSection` acquisition, pair Enter/Leave or Acquire/Release with `try...finally`. Use consistent ordering for multiple locks.
- Find circular waits such as worker → synchronous UI call → worker-held lock. Do not hold locks while waiting for external callbacks, UI delivery or another participant's termination. Main-thread Win32 `TThread.WaitFor` can call `CheckSynchronize` on a synchronization signal. Inspect reentrancy/nested shutdown; do not assume every ordinary message is pumped.

## Shutdown and verification

1. Stop new requests and keep callback targets alive until already delivered callbacks finish. `Terminate` only sets a flag. Locate `Terminated` checks and the mechanism that wakes blocked waits/I/O. With `TEvent`, check initial/reset mode, SetEvent/ResetEvent order and lost signals. Do not interpret timeout/error TWaitResult from `TEvent.WaitFor(Timeout)` as completion.
2. If an external owner must wait/free, set `FreeOnTerminate` False before startup. `TThread.WaitFor` takes no arguments and returns a LongWord exit code. That code alone does not prove success; inspect `FatalException` and work results while the object remains alive. The owner cleans the worker/shared resources after their last use.
3. For automatic destruction, do not use external references to cancel/wait/free after startup. Default ThreadProc captures the auto-free policy, calls `DoTerminate`, marks completion and frees itself when applicable. Default `OnTerminate` is synchronized. Do not change the auto-free policy, wait for or free the same worker from that handler.
4. Relying only on the wait in `inherited Destroy` can free subclass fields before `Execute` stops accessing them. Establish the end of worker/callback access before freeing fields. Do not replace cooperative shutdown with forced termination.

For immediate shutdown, cancellation while blocked, form closure during a callback and worker exceptions, show wait-release order and last access. Hold changes without API, wake-up or lifetime evidence. Confirm permission, backups and encoding/BOM/CRLF preservation; protect public contracts, PAS–DFM links, binary DFM, CFG/DOF and RES. Do not report a build without actual DCC32 evidence. Static-only analysis leaves deadlock reproduction and post-fix execution unverified.

## Examples on demand

Load only the relevant section of the [thread startup, UI delivery and shutdown examples](../delphi7/references/compatibility.md#threading). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
