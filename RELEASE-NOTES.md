# Release notes — 1.1.1 candidate

[English project guide](README.md) · [한국어 프로젝트 안내](README.ko.md)

## Changes in 1.1.1

This patch fixes the v1.1.0 hosted Skill-closure test failure (`Append-Text` was unavailable inside `GetNewClosure()` under nested script invocation). The mutation is invoked immediately, so removing the dynamic closure preserves the current loop value and script-local helper visibility. Expected errors, input hashes and native path checks are unchanged.

Independent CI checks now continue after earlier test failures when their own prerequisites succeeded and the workflow is not cancelled. They do not use continue-on-error. Optional frozen-baseline absence remains a reported skip, not a pass.

Product payload and runtime bytes are identical to v1.1.0; only package version metadata changes. No actual-user installation, additional Delphi compilation, security rebaseline or external publication is performed by this patch preparation. Local invocation checks are distinct from a future hosted CI run. The historical v1.1.0 hosted failure and release remain preserved.

## Retained 1.1.0 scope

This release provides Delphi 7 guidance, protected inspection, explicit project instructions and scoped Skill lifecycle tools. It includes no Delphi compiler, proprietary component or user project.

## Changes in 1.1.0

- Add a public read-only package-contract check using the existing package parser, fixed Skill mapping and canonical serializer. CI also checks names and nonempty single-line descriptions within each reviewed Skill frontmatter; no installer operation is run.

- Preserve entry unit-in declaration references and conditional context across dependency candidates without selecting a branch. Public source verification now checks declared runtime hashes, sizes, distribution membership and entry registration without loading the runtime.

- Follow-up static fixes handle multi-group routine directives and scope-sensitive Exit calls; DFM checks distinguish qualified event types, local type aliases and abbreviated method implementations. Unresolved types or scopes remain unknown; no Delphi execution is inferred.

- Project inspection distinguishes local, registered RTL/VCL, declared external/third-party, unresolved, ambiguous and conflicting candidates. Explicit registrations pin only the listed files; provenance fields remain caller assertions, not authenticated vendor origin or actual compiler-selection evidence. See [project analysis](docs/user/project-analysis.md) ([한국어](docs/user/project-analysis.ko.md)).
- CFG/DOF diagnostics retain more IDE, runtime/debug and compiler-affecting settings. Strict build preparation and its refusal conditions are unchanged; inspection does not authorize compilation.
- Twelve Skills and five references retain the seventeen-file installation mapping. The references add 28 original Pascal example blocks with on-demand links and bounded anchor validation. The [example index](docs/example-index.md) identifies prerequisites and limits; all examples remain declaration/static review only, with no compilation or execution.
- Public project-analysis, Skill-closure and inventory tests join the existing static tests. The development repository includes CI (excluded from the ZIP); the v1.1.0 hosted run later failed in the closure harness and skipped the package step. The v1.1.1 hosted run is pending publication approval; local invocation validation is separate. See [test suites and counts](tests/README.md).

## Retained 1.0.2 improvements

- Static compatibility checks distinguish syntax contexts from ordinary dotted members and mark unresolved API hints/conditional contexts as uncertain.
- Structural DFM checks retain later component and event checks after bounded complex properties.
- All static tools accept explicit CP949/UTF8/UTF8BOM/ASCII with strict decode and round-trip validation. Auto uncertainty is preserved.
- Public synthetic regressions reproduce normal, finding and unknown outcomes while checking JSON, process exits and input hashes. See [tests](tests/README.md).

The Skill/reference payload and closure-related runtime bytes change in 1.1.0 and have their own manifest pins; the unchanged-payload statement for 1.0.2 does not apply here. No compiler invocation, actual-user installation/update or security rebaseline was performed for this candidate. Static pass results do not establish successful Delphi compilation or runtime behavior.

## Before use

1. Verify the archive against its separately supplied checksum and extract to a new directory.
2. Read the [environment requirements](docs/user/environment.md) and [Known Issues](docs/user/known-issues.md).
3. Follow the [English installation guide](docs/user/installation.md) or [한국어 설치 안내](docs/user/installation.ko.md). Existing namespaces and unowned files are not adopted.
4. Start with the [read-only quick start](docs/user/quick-start.md) or [한국어 빠른 시작](docs/user/quick-start.ko.md).

## Qualification and limits

Current-PC cross-version lifecycle evidence consists of 32 checks using a synthetic Home for backup, update, restore and removal. These checks are not an actual-user upgrade. Earlier initial installation and discovery were observed for an actual user; this does not qualify the latest actual-user update/removal/recovery. Other PCs, new users and standard-user/non-elevated sessions remain untested. General project auto-compilation and isolation-dependent external/untrusted execution are not enabled. Content restore does not promise complete Windows metadata recovery.

The package's integrity record describes bytes, not host authorization or complete environment qualification. Preserve unknown state and partial records. See [support status](docs/user/STATUS.md), [lifecycle](docs/user/installation.md) and [license notices](NOTICE.md).

## Version policy

1.0.0 is the first formal release. 1.0.x contains fixes; 1.x.0 adds features or supported environments. No Beta/Preview track is used.
