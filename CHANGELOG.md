# Changelog

[Project](README.md) · [한국어](README.ko.md) · [Release notes](RELEASE-NOTES.md)

## 1.1.1

- Remove an unnecessary dynamic closure from the immediately invoked Skill-reference mutation loop, preserving the expected rejection and byte-protection checks.
- Allow independent CI checks to run after a prior test failure when their checkout/tool prerequisites succeeded and the run was not cancelled. Failures remain failures; no continue-on-error is used.
- Validate direct, outer-script and GitHub-style PowerShell invocation locally. The v1.1.1 hosted workflow remains pending publication approval.
- No product feature, installer structure, payload/runtime, actual installation, compiler or security-policy change.

## 1.1.0

- Add a public read-only package-contract check using the existing package parser, fixed Skill mapping and canonical serializer. CI also checks names and nonempty single-line descriptions within each reviewed Skill frontmatter; no installer operation is run.

- Preserve entry unit-in declaration references and conditional context across dependency candidates without selecting a branch. Public source verification now checks declared runtime hashes, sizes, distribution membership and entry registration without loading the runtime.

- Follow-up static fixes handle multi-group routine directives and scope-sensitive Exit calls; DFM checks distinguish qualified event types, local type aliases and abbreviated method implementations. Unresolved types or scopes remain unknown; no Delphi execution is inferred.

- Project analysis adds explicit external-file inventories, pin/provenance distinctions, dependency candidate/conflict reporting and expanded CFG/DOF diagnostics. Strict build preparation remains unchanged.
- Twelve Skills and five references keep the seventeen-file installation mapping while adding 28 original Pascal example blocks loaded by section. Examples have declaration/static review only, with no compilation or execution.
- Relative cross-Skill reference links and actual heading fragments are checked against the same fixed mapping; fenced code does not supply a heading.
- Public project, closure and inventory tests plus a CI workflow accompany the existing static tests. The later v1.1.0 hosted run failed in the closure harness and skipped the package step; this historical failure is preserved.
- Thirty-two cross-version lifecycle checks use synthetic Home data. No actual-user installation/update, compiler invocation or security rebaseline was performed.

## 1.0.2

- Context-aware static syntax rules and confidence-labelled API hints reduce ordinary member-name false positives while finding more post-Delphi-7 constructs.
- DFM structural scanning continues beyond bounded complex properties; binary/unknown formats are preserved.
- Explicit CP949, UTF8, UTF8BOM and ASCII modes use strict decoding, BOM checks and byte round trips. Auto ambiguity remains unknown.
- Public synthetic PowerShell regressions check JSON, exit codes and unchanged input bytes without Delphi or private fixtures.
- No compiler permission, actual-user installation or security-boundary change.

## 1.0.1

- A single management entry point previews and applies Skill lifecycle operations without manual scope JSON, package copying or PlanId transcription.
- Runtime/package integrity, ownership, fresh transaction plans and existing-user conflict protection remain enforced.
- Native path metadata queries replace repeated PowerShell provider pipelines without caching mutable observations or reducing publication/commit checks. Exact on-disk casing is enforced consistently.
- The registration-proposal CLI suppresses bytecode cache creation even when invoked without Python's `-B` flag.
- Release archive version follows the reviewed manifest, VERSION and package version; ordinary Git worktree metadata is excluded without traversal.
- English and Korean installation guidance describes the managed workflow and unsupported legacy migration/recovery.

## 1.0.0

- Delphi 7 task guidance: twelve Skills and five required local references.
- Byte-preserving project/configuration inspection and static encoding, compatibility and DFM checks.
- Explicit project-guide planning/application and grant-free MCP registration proposals.
- Scope-bound Skill installation, status, backup, update, content restore, removal and limited intent abort.
- English and Korean user guides, file-level integrity and license records.

See [Known Issues](docs/user/known-issues.md) for unverified environments and unsupported recovery/build behavior. Version 1.0.x is for fixes; 1.x.0 is for added features or qualified support. There is no separate Beta/Preview track.
