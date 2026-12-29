---
name: delphi7-testing
description: Design Delphi 7/7.1 Win32 unit tests and regression cases or assess existing execution results, covering synthetic inputs, exceptions, isolation and build differences. Not for compiler-error diagnosis alone or testing another stack.
---

# Delphi 7 unit tests and regressions

Distinguish permissions for test design, test-source changes, compilation and program execution. Inspect existing entry points and comparison mechanisms first; do not assume a new framework or project must be installed/created. If no execution route is available, define cases and expected results while leaving execution unverified. Respond in the user's requested language, including Korean.

Hold writes when permission, original-byte backups, encoding/BOM/CRLF preservation or editor preservation evidence is missing. An unknown-encoding exception requires separately verifying every condition of the stack's strictly ASCII-only local byte replacement.

## Observable contracts

- Trace changed Units/routines into actual callers. Separate intended changes from preserved behavior. Compare a defect-reproducing input and adjacent normal inputs before/after against the same criteria.
- For preservation refactors, record existing inputs/configuration/observations as characterization baselines. Judge before/after equality separately from satisfaction of the required contract; existing behavior alone does not make a defect correct.
- For each case, specify ID, initial state/input, call order, expected return/output parameters/exception class/side effects, and resources/state after termination. Derive expectations from public contracts or verified reference evidence. Hold judgment if sources conflict.
- Extend the existing runner using declarations and active branches verified in the target Delphi 7 installation. Use declaration-section local variables and explicit comparisons in ordinary procedures or existing test methods. Wrap only the target call when expecting an exception. Missing/different exceptions or setup/cleanup failures must not pass. Do not rely solely on Assert, which compiler checking options can omit.

## Synthetic case examples

Verify the target `Source/Rtl/Sys/sysutils.pas` declarations and behavior before using these expectations. TryStrToInt exposes a Boolean result and out parameter; StrToInt's failed conversion raises through ConvertErrorFmt.

| Target/input | Expected observation |
|---|---|
| TryStrToInt with `42` | Compare True and integer 42 separately |
| TryStrToInt with `4x` | Expect False; neither use the failed out value nor require preservation of its prior value |
| StrToInt with `4x` | Expect EConvertError; do not make the full localized message a fixed contract |

## Isolation and regressions

- Inspect DPR/Unit initialization/finalization, auto-created forms, DFM loading and events for real connections, writes or device actions outside the test body. Use authorized isolated locations and synthetic material. Block execution that could affect originals or production resources.
- Clean up resources and restore modified global state on exceptional paths with `try...finally` or the existing equivalent. Residual case state invalidates subsequent results. Observe worker termination and completion of main-thread delivery; elapsed delay alone is not completion evidence.
- Select relevant empty/max-length, Korean-byte-boundary, intermediate-failure, cancellation and reentrancy cases. For CP949 buffer copying, place a two-byte Korean character where only one byte remains besides terminator space. If the contract rejects overflow while preserving the original buffer, check both error and unchanged bytes. If truncation is allowed, check broken characters and missing terminators.
- Separate RTL unit-function outcomes from actual VCL form loading/event order/DB effects. Exclude portions replaced by synthetic substitutes from integration-success claims.

## Execution and assessment

Use the provided Pascal MCP for agent-run Delphi compilation and execution, each within its own permission scope. If target DCC32, option forwarding, work/output boundaries or execution support is unknown, do not bypass through the shell or another compiler. Preserve global settings, CFG/DOF, PAS–DFM links and binary resources.

Evaluate supplied historical execution evidence separately after checking origin/configuration and correspondence between target files and logs. Distinguish it from agent-executed results; withhold assessment when source/configuration is unknown.

Link input/executable paths and hashes to the relevant build evidence. Record version, dependency selection, defines, checking options, code-page differences, tool/arguments, times, numeric exits, sanitized logs and planned/executed/missing cases with actual values. Hold configuration-specific regression judgment if the executable/configuration link is unclear.

Pass only cases whose observed criteria match and whose cleanup is confirmed in the assessed execution. Separate mismatch, timeout/interruption, skipped and blocked execution. Exit 0 or an old log alone is not success. Preserve failures without automatic retries. Keep static-review, actual DCC32-build and test-execution judgments separate.

## Examples on demand

Load only the relevant section of the [explicit assertion and exception tests](../delphi7/references/compatibility.md#testing). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
