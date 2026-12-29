---
name: delphi7-vcl
description: Analyze or modify Delphi 7/7.1 Win32 Form, Frame and DataModule creation/shutdown, dynamic-control Owner/Parent relationships, PAS–DFM event links and reopening failures. Not for DataModule queries/transactions alone.
---

# VCL construction, events and shutdown

Verify target Delphi 7 Win32 declarations/implementations, patch level and selected Units rather than assuming another installation's behavior. Respond in the user's requested language, including Korean.

Trace when a component is ready and whose destruction removes it. Use `delphi7-encoding` for byte preservation and `delphi7-threading` for worker waits only when available and relevant.

## Construction order and links

- Find both DPR `Application.CreateForm` order and manual construction/reuse sites. `TApplication.CreateForm` assigns the reference before invoking the constructor and clears it on constructor failure. A non-nil global does not prove completed initialization. Check first-main-form selection and the first reference to a DataModule.
- In Forms.pas `TCustomForm`/`TCustomFrame` and Classes.pas `TDataModule`, inspect actual constructors and `InitInheritedComponent` paths. Compare how `OldCreateOrder` and overrides place Form/DataModule `DoCreate` in the constructor or `AfterConstruction`, and `DoDestroy` in the destructor or `BeforeDestruction`. For Frames, also trace host insertion/removal and inherited definitions.
- Connect PAS classes/fields and resource directives with DFM root/nested names, inheritance and inline definitions. For events, verify the actual property type, root-method name lookup during loading, inherited implementation and runtime reassignment. Matching names alone is insufficient: distinguish `OnCloseQuery`'s variable Boolean parameter from `OnClose`'s variable TCloseAction.
- Preserve existing explicit/implicit `published` visibility and inherited RTTI used by DFM lookup. Before visibility changes or field moves/deletions, independently inspect method lookup (`MethodAddress`/`OnFindMethod`), class lookup (field class tables, registration, custom hooks) and Owner field binding (`FieldAddress`). Do not impose the same visibility on every field/handler.

## Ownership and closure

- For each instance, record constructor arguments, current Owner, visual Parent and other references. `SetParent` does not establish ownership transfer. `TComponent.DestroyComponents` cleans its owned list; `TWinControl.Destroy` also destroys remaining child controls. Determine which disappears first, whether list entries are removed and whether caches/event targets survive.
- For cross-references, inspect `FreeNotification` registration, `Notification(opRemove)`, replacement/removal and inherited calls. Do not assume every alias is cleared automatically. Before destruction, prevent timers, external events and workers from using the target. VCL access stays on the main thread.
- For `Close`, trace ModalResult/`CloseModal` when modal; otherwise trace rejection, main-form termination, hiding, minimizing and freeing. `Release` posts CM_RELEASE and is handled later. Do not immediately destroy the receiver from its current event or schedule both deferred and caller-owned destruction. Distinguish reopening hidden forms from recreating destroyed forms.

## Hold points and verification

Check target declarations, conditional branches and project overrides. Hold affected changes if links or cleanup ownership are unclear. Within authorized scope preserve public contracts, PAS–DFM links, encoding/BOM/CRLF and CFG/DOF/RES. Do not text-edit or automatically convert binary DFM/RES. Establish formats, backups and byte preservation for all linked files before writing.

For initial construction, partial failure, rejected closure, reopening and earlier host destruction, compare expected event order and last valid references. Record evidence files/symbols and unknown paths. Static consistency is not proof of form loading, execution or an actual DCC32 build.

## Examples on demand

Load only the relevant section of the [forms, controls, timers and drawing examples](../delphi7/references/compatibility.md#vcl). These are original, statically reviewed examples; compilation and execution are not verified. Keep the project's existing structure and inspect its selected declarations before adapting them.
