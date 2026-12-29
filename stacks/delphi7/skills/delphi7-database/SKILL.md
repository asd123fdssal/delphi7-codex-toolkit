---
name: delphi7-database
description: Check Delphi 7/7.1 Win32 database connections, transactions, DataSet editing/shutdown and per-worker use, including Zeos TZConnection/TZQuery state transitions and exceptions. Not for server-only administration or general SQL tuning.
---

# Delphi 7 data access

Preserve existing Delphi 7 components and public contracts. These instructions grant no permission to connect, execute SQL, install or compile. Do not collect or log connection strings, credentials or real data. Preserve PAS–DFM links and original byte formats; do not convert binary DFM. Respond in the user's requested language, including Korean.

Hold writes if modification permission, original-byte backup, encoding/BOM/CRLF preservation or editor byte-preservation evidence is missing. An unknown-encoding exception requires separately verifying every condition of the stack's strictly ASCII-only local byte-replacement policy.

## Connections and units of work

- From PAS/DFM classes, uses, defines and actual settings, map connection → query → DataSource → UI/events. Distinguish installed package version, selected source/DCU/BPL, driver and server version. Mark conclusions conditional when selection evidence is absent.
- Establish who opens/closes a connection and which session owns all changes in the operation. Check AutoCommit, isolation level, table transaction support and implicit commits. Do not assume changes on another connection roll back together. Defer affected changes if provider declarations or behavior are unknown.
- Distinguish result-producing queries from update commands. Bind values through existing parameters and verify types, NULL, character conversion and affected-row counts. Restrict identifiers to an allowlist. Track active record editing, Post, cached-update application and server commit as separate stages.

## Failure and lifetime

- Separate successful transaction start from completion responsibility. The caller completes externally owned work, and internal failures must propagate. Commit directly owned work only after every update and result check succeeds. On failure, roll back only changes still cancellable in the same session.
- On disconnection or event exceptions during start/commit/rollback, distinguish the last confirmed client stage from server effects. Preserve the original exception and cleanup errors. Quarantine a connection with an uncertain outcome rather than reusing or returning it to a pool. Do not automatically retry, roll back unconditionally or restore AutoCommit before reconciling the outcome through an independently authorized check.
- Protect each directly owned acquisition with `try...finally`, including partial construction and early returns. Establish retention of pending edits/caches before detaching consumers/events and closing a DataSet. Close only directly owned connections no longer used elsewhere. Do not free borrowed objects or reuse fields/buffers from closed results.
- Verify driver threading and initialization/shutdown constraints. Do not share connections, queries or a UI DataModule without evidence of safety. Even in a worker-owned session, check event/cursor changes for UI access. Deliver copied results on the main thread and prevent late delivery after form destruction or cancellation.

## When using Zeos

Trace the exact installed version and implementation; a product-version label alone does not identify the selected build. The following legacy behaviors must be checked against that implementation and must not be generalized to other providers.

- Follow TZQuery from `ZDataset.pas` through `ZAbstractRODataset.pas`. InternalOpen and ExecSQL can attempt connection through CheckConnected. ExecSQL closes active results and applies parameters. ApplyUpdates in `ZAbstractDataset.pas` can call Post while editing. CommitUpdates alone does not establish a server commit.
- In `ZConnection.pas`, distinguish directly disabling AutoCommit from StartTransaction. In the legacy path, directly disabling it with explicit depth zero causes StartTransaction rejection. At depth two or greater, Commit and Rollback only decrement the counter. Treating an inner rollback as an independent savepoint rollback can allow a later outer commit to include failed work.
- InTransaction checks the connection and reads local state. A failing start event can leave AutoCommit changed without incrementing depth. At the outermost explicit Commit/Rollback, the `finally` path resets the counter and attempts AutoCommit restoration even after a driver exception; later events can also fail.
- **Do not unconditionally call Rollback after Commit fails.** If local AutoCommit is already True, CheckNonAutoCommitMode may reject it and mask the original error. Preserve that error, quarantine the connection and reconcile actual connection state with driver/server records. Without evidence of the server effect of re-enabling AutoCommit, claim neither commit nor rollback.
- Disconnect's CloseAllDataSets may ignore individual Close exceptions; verify cleanup. If SQLHourGlass is enabled, also trace DBScreen access.

## Verification

Trace normal save, failure of the second update, lost commit response and form closure separately. Compare the owning session, expected data/cache state, propagated errors, remaining resources and UI access. Record source paths/symbols and unknown branches. Static analysis is not evidence of actual DB changes, recovery or successful compilation.

## Examples on demand

Load only the relevant section of the [parameterized query and transaction example](../delphi7/references/compatibility.md#database). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
