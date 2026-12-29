# Skill catalog

[User guide](README.md) · [한국어](README.ko.md) · [Installation](installation.md)

Confirm that the task targets Delphi 7. Choose one primary Skill and add another only for a relevant risk; all core guidance need not be loaded for every request. File preservation and compatibility rules still apply regardless of selection.

| Task key | Skill | Intended focus |
|---|---|---|
| language | delphi7 | Delphi 7 syntax, APIs and compiler assumptions. |
| encoding | delphi7-encoding | Raw bytes, BOM/newlines, encoding uncertainty and PAS–DFM preservation. |
| build | delphi7-build | Build inputs, dependency evidence, logs and artifacts; no implicit compilation permission. |
| vcl | delphi7-vcl | Form/Frame/DataModule lifetime, Owner/Parent, events and PAS–DFM links. |
| memory | delphi7-memory | Object/interface/buffer/handle ownership and exception paths. |
| threading | delphi7-threading | TThread shutdown, VCL synchronization, races and deadlocks. |
| debugging | delphi7-debugging | Reproduction and evidence for compiler/form/AV/hang failures. |
| review | delphi7-review | Defects, contract changes, impact and explicit unknowns. |
| legacy | delphi7-legacy | Existing behavior, hidden dependencies and incremental preservation. |
| database | delphi7-database | Dataset/session/transaction lifetime; no DB access or SQL permission. |
| win32 | delphi7-win32 | API declarations, calling convention, callbacks and handle/buffer lifetime. |
| testing | delphi7-testing | Regression cases, expected results and evidence gaps. |

Skill files are under `stacks/delphi7/skills/<skill>/SKILL.md`. The package includes five required local references beside the relevant Skills. A full external knowledge base, Delphi RTL/VCL or Help text is not bundled or required for installation. Do not guess local source aliases or fetch missing material automatically.

## Selection and evidence

A natural-language Delphi task can cause the host to select relevant guidance; explicit Skill naming is optional. Verify discovery, actual body/reference loading and application separately. Task-key mapping, file presence or generated guide text does not prove loading. Earlier actual-user discovery and limited request-specific selection were observed, not a guarantee for every host/request or measurable performance improvement.

Example request:

> Review the authorized Delphi 7 Main.pas read-only. Report the files and guidance actually read and any unresolved compatibility or byte-preservation questions. Do not edit or compile.

