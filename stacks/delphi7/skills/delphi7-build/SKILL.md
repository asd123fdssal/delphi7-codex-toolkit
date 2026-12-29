---
name: delphi7-build
description: Prepare or perform an authorized Delphi 7 Win32 DCC32 build, inspect CFG/DOF search paths and dependencies, and assess failure logs and newly generated artifacts.
---

# Delphi 7 builds and result assessment

Plan and analyze logs read-only. This skill grants no compilation, execution or installation permission. Do not change existing files, IDE/compiler settings or the environment. Respond in the user's requested language, including Korean.

Use `delphi7` for code compatibility and `delphi7-encoding` for file preservation when available and relevant. Reuse general planning, debugging and review guidance as needed.

## Before compilation

- Establish the target DPR/DPK, Win32 configuration, expected artifacts and authorized work/output scope. Follow [inputs and search paths](references/build-inputs.md), distinguishing options, defines and dependencies from evidence of actual selection.
- Compile only through the provided **Pascal MCP** in an authorized environment. Before calling it, verify that it supports the specified Delphi 7 DCC32, target format, working directory, required option forwarding, confinement of all outputs and result collection.
- A tool listing or version query alone does not establish support. Block execution and report missing evidence when permission, support or protection conditions are unclear. Do not bypass the boundary with direct shell calls, batch files, a different compiler or configuration changes.

## Execution and assessment

Use [build evidence and failure handling](references/build-evidence.md) when preparing a compilation or assessing its result. Perform only the authorized compilation; do not combine it with program execution or package installation.

Compare the actual Delphi 7 DCC32 invocation for the fixed inputs with its exit code, diagnostics and evidence that this run generated the expected artifacts. If an influential dependency's actual selection—or its uniqueness across all controlled effective search paths—cannot be established, defer success assessment even with exit code 0 because configuration equivalence is unverified.

Static checks, a successful MCP response or pre-existing files do not establish build success. Distinguish failure, insufficient evidence and unperformed work; do not retry automatically. Execution, regressions and IDE loading require separate verification.

## Examples on demand

Load only the relevant section of the [DPR, DPK and conditional examples](references/build-inputs.md#project-examples). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
