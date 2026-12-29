# Environment and archive layout

[User guide](README.md) · [한국어](README.ko.md)

## Requirements

| Component | Requirement |
|---|---|
| Primary host | Windows/NTFS, built-in Administrator account. Account, elevation and sandbox permissions are separate observations. |
| PowerShell tools | PowerShell 7.4+ (`pwsh`); Windows PowerShell 5.1 is not supported. |
| Python tools | Windows/Python 3.13+. An explicit interpreter path works without global PATH changes. |
| Skills | A Codex host that discovers and reads the installed files. No particular model or external optimization tool is required. |
| Source inspection | No Delphi compiler or Skill installation is needed for read-only inspection. |
| Build review | Separately authorized compiler/RTL paths, source/configuration and an existing empty work directory. Review does not execute the compiler. |
| Delphi target | Delphi 7/7.1 Win32 and existing VCL/RTL. Actual 7.1 patch compatibility and all minimum-version combinations are unverified. |

Other physical PCs, new users and standard-user/non-elevated sessions remain untested. These environments are not mandatory v1.0 release gates. Supported-environment integration and lifecycle evidence still matters; another account name does not establish isolation or permission.

## Layout

- `stacks/delphi7/skills/`: twelve Skills and five required references.
- `stacks/delphi7/scripts/`: included inspection/static-check and registration-proposal entry points.
- `stacks/delphi7/backend/` and `config/`: their selected dependencies and configuration.
- `common/project-activation/`: explicit guide runtime and templates.
- `installers/`: current-user lifecycle runtime and parent preparation.
- `docs/user/`: public guides; `LICENSE`, `NOTICE.md` and `licenses/`: applicable licensing records.

Keep relative paths intact. The archive does not include every development-repository tool, fixture or knowledge-base document. No Git checkout or private installation history is required by the documented workflows.

## Safety boundaries

Use narrow, authorized local fixed-drive roots. Links, aliases, UNC paths, drive roots and ambiguous layouts can be refused. Preserve encoding/BOM/newlines and linked PAS–DFM bytes. Do not change ACL/UAC, borrow tokens or bypass security software to force a tool through a refusal.

Isolation-dependent automatic compilation/execution of external or untrusted projects is disabled. Installing Skills or producing a review manifest does not change this. See [Known Issues](known-issues.md) and [installation](installation.md).
