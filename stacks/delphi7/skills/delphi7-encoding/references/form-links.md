# DFM and linked-file checklist

Verify the target installation's declarations, version and fingerprints separately from the project's actual PAS–DFM links. Static declarations do not establish form loading or format-conversion behavior.

- **Format.** Inspect `TestStreamFormat` in the target Delphi 7 `Source/Rtl/Common/Classes.pas`. Binary indicators include a first byte `$FF` or leading `TPF0` (`FilerSignature`). These do not guarantee a valid DFM; absence of both does not prove text. After byte identification, compare text candidates' `object`, `inherited`, `inline` declarations and nesting. Preserve unknown and binary formats byte-for-byte.
- **Forms and resources.** Compare PAS form/frame/data-module classes, DFM root class/instance, DPR construction and resource directives such as `{$R *.dfm}`. A rename also affects filenames, Unit paths, inheritance and related RES references.
- **Components and events.** Compare DFM names/classes with PAS fields and inherited definitions. For `OnClick = SaveClick`, find the declaration/implementation or inherited method matching the actual event type. Do not rename only the PAS side. Defer affected changes if external component declarations or inherited definitions cannot be verified.
- **Preservation.** Retain binary property blocks such as images within text DFM, character-code notation, object order and unrelated properties. If links inside a binary DFM cannot be verified, also hold PAS changes that could affect them.

## Linked saves

1. Before writing any file, establish format, writability, original hashes, backup integrity, expected bytes and recovery conditions for the entire affected set. Any unresolved prerequisite blocks the first write.
2. Do not assume multiple saves succeed atomically. Recheck boundaries and the whole set immediately before each write: previously saved files must match expected hashes, remaining files their original hashes. After saving, compare full bytes and links, plus unchanged binary DFM/RES hashes.
3. On partial failure, concurrent modification or verification mismatch, stop subsequent saves, form loading and builds. Record each file's state. Within the authorized recovery scope, restore in reverse order only where boundaries/backups are valid and current hashes still match this operation's confirmed writes. Do not overwrite external or uncertain changes. Resume only after restoring set-wide consistency.


## Linked-example

This original pair is a static illustration, not a compiled or loaded form. Save only as new synthetic material in an authorized location, with separately chosen byte format. It shows one complete Unit and matching text DFM; it does not authorize rewriting an existing form.

`ExampleForm.pas`:

```pascal
unit ExampleForm;

interface

uses
  Classes, Forms, StdCtrls;

type
  TExampleForm = class(TForm)
    RefreshButton: TButton;
    procedure RefreshButtonClick(Sender: TObject);
  end;

implementation

{$R *.dfm}

procedure TExampleForm.RefreshButtonClick(Sender: TObject);
begin
  Caption := 'Updated';
end;

end.
```

`ExampleForm.dfm`:

```dfm
object ExampleWindow: TExampleForm
  Left = 0
  Top = 0
  Width = 320
  Height = 200
  Caption = 'Example'
  object RefreshButton: TButton
    Left = 16
    Top = 16
    Width = 100
    Height = 25
    Caption = 'Refresh'
    OnClick = RefreshButtonClick
  end
end
```

Check filename/resource pairing, root class `TExampleForm`, component name/type `RefreshButton:TButton`, and the handler's declaration, implementation and TNotifyEvent-compatible signature. The root instance name need not equal the Unit or class name. The handler updates only the UI thread's form. Renaming the handler requires both PAS and DFM changes in one protected change set. The class's form-derived default published section is intentional; do not move members to private during a refactor without inspecting method/field binding.

For collection, string-list or image-data properties, preserve the original property payload while analyzing boundaries. A static checker skipping a structurally bounded block does not validate its component-specific semantics. An inherited/inline root requires its ancestor/frame declarations and resource chain; do not replace it with this non-inherited example. Binary DFM remains byte-preserved and is not converted by this example.
