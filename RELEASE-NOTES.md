# Release notes — 1.0.1

[English project guide](README.md) · [한국어 프로젝트 안내](README.ko.md)

This release provides Delphi 7 guidance, protected inspection, explicit project instructions and scoped Skill lifecycle tools. It includes no Delphi compiler, proprietary component or user project.

## Maintenance changes

- `Toolkit.ps1` previews and applies lifecycle operations through the existing engine, carrying scope hashes and fresh plan IDs internally. It does not adopt unknown or legacy installations.
- Fresh native path queries reduce provider overhead while retaining ADS, links, attributes and exact-path checks at existing verification boundaries. No mutable filesystem/security evidence is cached between boundaries. Use exact on-disk path casing.
- The registration-proposal CLI no longer leaves bytecode caches when `-B` is omitted. Archive generation checks consistent version metadata and excludes ordinary Git worktree metadata.
- English/Korean guides explain preview/apply, retained preparation after cancellation and the advanced v1.0.0 engine update route.

The twelve Skills and five references retain their v1.0.0 bytes. Delphi guidance and compile permissions are unchanged. Timing observations concern the measured current-PC synthetic setup, not a universal speed guarantee.

## Before use

1. Verify the archive against its separately supplied checksum and extract to a new directory.
2. Read the [environment requirements](docs/user/environment.md) and [Known Issues](docs/user/known-issues.md).
3. Follow the [English installation guide](docs/user/installation.md) or [한국어 설치 안내](docs/user/installation.ko.md). Existing namespaces and unowned files are not adopted.
4. Start with the [read-only quick start](docs/user/quick-start.md) or [한국어 빠른 시작](docs/user/quick-start.ko.md).

## Qualification and limits

Current-PC lifecycle checks used synthetic hosts. Earlier initial installation and discovery were observed for an actual user; this does not qualify the latest actual-user update/removal/recovery. Other PCs, new users and standard-user/non-elevated sessions remain untested. General project auto-compilation and isolation-dependent external/untrusted execution are not enabled. Content restore does not promise complete Windows metadata recovery.

The package's integrity record describes bytes, not host authorization or complete environment qualification. Preserve unknown state and partial records. See [support status](docs/user/STATUS.md), [lifecycle](docs/user/installation.md) and [license notices](NOTICE.md).

## Version policy

1.0.0 is the first formal release. 1.0.x contains fixes; 1.x.0 adds features or supported environments. No Beta/Preview track is used.
