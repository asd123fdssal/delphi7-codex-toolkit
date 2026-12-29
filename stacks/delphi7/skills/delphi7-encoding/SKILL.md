---
name: delphi7-encoding
description: Identify Delphi 7 file encodings/formats and protect ANSI/CP949, UTF-8, BOM, CRLF and PAS–DFM links when planning or making edits to source, DFM, RES, CFG or DOF files. Not for simply reading code.
---

# Protect Delphi 7 legacy files

Apply to PAS, DPR, DPK, INC, DFM, CFG, DOF and RES files in Delphi 7 projects. A format-inspection request is read-only. Establish evidence for each file; do not propagate an encoding assumption from another file. Respond in the user's requested language, including Korean.

Use available general planning/debugging/review guidance, `delphi7` for compatibility and `delphi7-build` for build assessment only when relevant. This skill assesses file and linkage preservation.

## Before writing

- Read raw bytes only within authorized paths; establish size, SHA-256, leading bytes and format. Do not text-edit, convert or regenerate RES or binary DFM. Stop writes when format is unknown.
- For text, establish the existing encoding, BOM, line endings such as CRLF and final newline. ACP, console settings, display appearance and successful round-trip decoding do not establish encoding by themselves. Follow [byte preservation](references/byte-preservation.md) when identifying encodings or planning writes.
- Read the [form-link checklist](references/form-links.md) when handling DFM or linked PAS/resources. Preserve CFG/DOF search paths and order, aliases, defines, compiler options and external-package settings.

## Change and verify

- Write only with modification permission, a confirmed format, evidence of the editor's byte-preservation behavior, an authorized original-byte backup and a recovery method. With an unknown encoding, only the strictly ASCII-only local-replacement exception may apply, and every condition must hold. Non-ASCII content is excluded from that exception.
- Treat encoding/BOM conversion as distinct from ordinary editing. Require explicit authorization and evidence of Delphi 7 compatibility for the target format before conversion.
- Before the first write in a linked PAS/DFM change, establish format, writability, original hashes, backups, expected bytes and recovery readiness for the entire set. If a partial save or concurrent change occurs, mark the inconsistent state and stop additional writes, form loading and builds.

Change only the authorized region. Compare expected versus actual full bytes after saving, unchanged-file hashes and related links. If differences exceed the expected scope, stop subsequent saves/builds and preserve the backup and current state. Record per-file evidence, hashes, change boundaries and unknowns. Byte preservation, Delphi 7 compilation and form loading are separate verifications.

## Examples on demand

Load only the relevant section of the [byte-safe read and CP949 boundary examples](references/byte-preservation.md#byte-examples). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
