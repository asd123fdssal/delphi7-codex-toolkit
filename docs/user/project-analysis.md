# Project analysis in 1.1.0

[한국어](project-analysis.ko.md) · [Integration](integration.md)

Use `prepare-build-review.py --inspect-json <absolute request file>` for analysis. The original request fields remain `project_root`, `entry` and `codecs`. Missing SysUtils/Forms or an unfamiliar DOF setting does not authorize dropping that input: the inspector retains local findings and unresolved/configuration diagnostics. Strict `--request-json` build preparation is a separate, unchanged contract and may still refuse the project.

The report distinguishes project candidates, registered RTL/VCL bytes, declared external/third-party candidates, unresolved references, ambiguity and conflicts. Familiar names alone stay unresolved. Local shadowing, configured search folders, duplicate candidates and PAS/DCU coexistence are reported; no compiler precedence or complete closure is inferred. Conditional references retain context/uncertainty rather than becoming unconditional dependencies.

## Explicit external registration

An inspection request may add `external_inventory`. It has `schemaVersion: 1` and a non-empty `libraries` array. Each library supplies `id`, exact absolute `root`, `family` (`rtl`, `vcl`, `declaredExternal` or `thirdParty`) and `files`. Each file supplies relative `path`, `unit`, nonnegative integer `length`, and lowercase raw SHA-256 `sha256`. Only the listed PAS/DCU/DCP/BPL files are hashed, with protected path/handle checks and a final recheck; directories are not enumerated and source bodies are not parsed. The external root must be separate from the project tree. Do not register a root/file without permission to read it.

`rtl`/`vcl` additionally require `provenance` with `product: "Delphi"`, `version: "7"`, `"7.0"` or `"7.1"`, and an identifier `reviewId`. These are **caller assertions**, not authenticated vendor origin. `verifiedRTL`/`verifiedVCL` means the declared registration's bytes matched: read `verificationBasis`, `provenanceAuthenticated: false` and `compilerSelectionVerified: false` together. A review ID grants no execution authority. Bad registrations/pins retain diagnostics and cannot supply verified candidates.

## Configuration and project structures

CFG/DOF diagnostics distinguish compiler-affecting, IDE metadata, runtime/debug, environment-dependent, unsupported and risky entries. Search/include/resource/output paths, aliases and defines retain order, empty entries, duplicates and conflicts. Empty runtime RunParams differs from an empty compiler path. Parameters, version metadata and packages remain visible even when strict build acceptance does not support them. Macro/response paths are not silently expanded or opened.

Synthetic coverage includes DPR/DPK, console/library shapes, multiple units, subfolders, shared declared libraries, INC/RES, conditional references, same-name candidates, Korean CP949 input and bounded larger reference sets. This is static analysis coverage, not a claim that all such projects compile. Reports contain local paths and must be treated as private evidence.

No input rewriting, encoding conversion, compiler invocation, automatic manifest approval or existing-user installation is performed. Other PCs, standard users, real IDE equivalence and complete external dependency selection remain unverified.

Candidate evidence includes `declarationReferences`: 1-based `referenceIndex` values addressing the original dependency records. Those records retain the declaration owner and lexical conditions. Multiple declarations of the same candidate remain distinguishable. These IDs are local to one report, are not source line numbers and do not prove which branch or file the compiler selects. No new lexer or conditional evaluator is used.
