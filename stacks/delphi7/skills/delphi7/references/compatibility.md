# Delphi 7/7.1 Win32 compatibility checklist

Verify the target installation's version, fingerprints, declarations and active branches. The source locations below are search starting points, not proof of a particular patch level, branch compilation or runtime behavior.

## Syntax and strings

- Establish syntax support from Delphi 7 language documentation or a compilation record for the relevant branch. When using RTL/VCL or existing-code examples, compare target version, defines, active branch and context. Occurrence in a comment or inactive branch is not support evidence.
- Declare local variables in the routine's declaration section. Check index bounds and empty collections. If iteration deletes elements, establish element movement and cleanup ownership first. Do not automatically replace typed collections with pointer lists.
- Check `{$H+}`/`{$H-}` at the use site, explicit AnsiString/ShortString/WideString types and calling boundaries. Distinguish character counts from byte counts in CP949 AnsiString. For fixed fields, buffers and substrings, check splits inside Korean characters, terminator capacity and data loss.
- Match Win32 calling conventions, argument sizes, record alignment, character representation and buffer lifetime. Do not conceal a declaration mismatch with a cast.

## API declarations

Under the target installation's `Source` directory, locate the Unit and class declarations. Compare visibility, overloads, parameter modes, return types and conditional branches with the call site. Do not assume another installation or package supplies the same declaration.

| Relative source path | Symbols to inspect | What to establish |
|---|---|---|
| `Rtl/Sys/System.pas` | TObject.Free, Destroy | Caller cleanup responsibility and destructor overrides |
| `Rtl/Common/Classes.pas` | TComponent.Create, Owner, TNotifyEvent | Construction ownership, event types and method signatures |
| `Vcl/Controls.pas` | TControl.Parent, OnClick | Visual hierarchy versus ownership; event types |
| `Rtl/Common/Classes.pas` | TThread.Synchronize, TThreadMethod, WaitFor, FreeOnTerminate | Available overloads, waiting order and shutdown lifetime |

Record declaration location and installation version separately from evidence of which PAS/DCU the build selected. For external components, compare authorized local sources/documentation with the version actually used. IDE registration alone does not prove use. Do not copy or transmit proprietary source files.

## Objects, forms and threads

- Connect creation, transfer and destruction sites. Protect directly owned resources with `try...finally` immediately after successful acquisition; consider partial construction and early returns. Do not free borrowed references. Distinguish Owner from visual Parent, and inspect surviving references and possible double frees after manual destruction.
- Find each DFM event property's actual type. For example, when OnClick is TNotifyEvent, check the object method and Sender parameter. Do not apply the same signature to every event type.
- Workers must not update VCL directly. Inspect the established main-thread delivery mechanism; use an object method matching the actual Synchronize parameter type. If a worker holds a lock while waiting for the UI, determine whether the UI waits for that lock or worker termination.
- Check form closure and cancellation before work completes: callbacks after destruction, FreeOnTerminate races with external waits/frees, and shutdown lock ordering. Leave unexecuted paths unverified.


## Example scope

These original snippets illustrate Delphi 7 Win32 declarations, not a ready-made application. Each section lists its required Units or surrounding class. Source declarations were inspected; **compilation, form loading, database activity and execution were not performed**. Do not infer runtime safety from static review. Load only a section needed for the current task. Preserve project conventions, source encoding and linked resources when adapting it.

## Syntax

Use declaration-section locals and `Result` followed by parameterless `Exit`; do not generate `Exit(Value)`, inline locals or `for-in`. With `Classes` in uses:

```pascal
function FindExact(const Items: TStrings; const Wanted: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to Items.Count - 1 do
    if Items[I] = Wanted then
    begin
      Result := I;
      Exit;
    end;
end;
```

`Items` is a borrowed, non-nil list stable for this call; this compares exact string bytes, not locale-aware case folding. Empty input returns -1. A collection modified by another thread needs synchronization beyond this example.

## Memory

### TStringList and immediate cleanup

With `Classes`, a temporary list has one owner. A caller-supplied list stays borrowed. `Assign` can partially change the destination if allocation fails; this is not an atomic replacement.

```pascal
procedure SetExampleLines(const Destination: TStrings);
var
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  try
    Lines.Add('first');
    Lines.Add('second');
    Destination.Assign(Lines);
  finally
    Lines.Free;
  end;
end;
```

### TObjectList transfer and TList borrowing

With `Classes, Contnrs`, `TObjectList.Create(True)` owns objects successfully added. The local variable owns a newly created object until transfer. An allocation failure while adding must not leak that object.

```pascal
procedure AddOwnedLines(const Owned: TObjectList);
var
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  try
    Lines.Add('owned item');
    Owned.Add(Lines);
    Lines := nil;  { ownership transferred after Add returned }
  finally
    Lines.Free;
  end;
end;
```

Precondition: `Owned.OwnsObjects=True`, no duplicate object entries, no custom `Notify` override that throws after insertion, and caller eventually frees `Owned`. A plain `TList` only stores pointers; freeing it does not free pointed-to objects:

```pascal
procedure ObserveBorrowed(const Item: TObject);
var
  View: TList;
begin
  View := TList.Create;
  try
    View.Add(Item);
    { Inspect View[0] only while the external owner keeps Item alive. }
  finally
    View.Free;
  end;
end;
```

Do not call `Free` on both an owned-list element and the list. `Extract` changes ownership; if needed, inspect that path and assign a new cleanup owner explicitly.

### Typed record pointer

Use a typed pointer and matching `New`/`Dispose`; do not cast an unrelated address or erase a record containing managed fields with `FillChar`.

```pascal
type
  PRowInfo = ^TRowInfo;
  TRowInfo = record
    Number: Integer;
    Caption: AnsiString;
  end;

procedure UseRowInfo;
var
  Row: PRowInfo;
begin
  New(Row);
  try
    Row^.Number := 7;
    Row^.Caption := 'sample';
    { No pointer escapes this routine. }
  finally
    Dispose(Row);
  end;
end;
```

`Dispose` finalizes the managed string field. This is an internal record, not a DLL or file-layout declaration. Check alignment and external ownership separately at those boundaries.

## Threading

### Suspended construction and Synchronize

With `Classes, SysUtils, StdCtrls`, this bounded worker borrows a label kept alive by its UI owner. It uses only the instance `Synchronize(TThreadMethod)` overload. No locks are held during delivery. The callback changes a caption only; it must not wait for or destroy this worker, close the form, or start nested shutdown.

```pascal
type
  TCountWorker = class(TThread)
  private
    FLabel: TLabel;
    FCount: Integer;
    procedure Deliver;
  protected
    procedure Execute; override;
  public
    constructor Create(ALabel: TLabel);
  end;

constructor TCountWorker.Create(ALabel: TLabel);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FLabel := ALabel;
end;

procedure TCountWorker.Execute;
var
  I: Integer;
begin
  for I := 1 to 10000 do
  begin
    if Terminated then Exit;
    Inc(FCount);
  end;
  if not Terminated then Synchronize(Deliver);
end;

procedure TCountWorker.Deliver;
begin
  FLabel.Caption := IntToStr(FCount);
end;
```

On the main thread, create the object, store it in the owning form's `FWorker` field, then call `FWorker.Resume` exactly once after all setup. The owner starts with `FWorker=nil`; calling this twice is rejected rather than replacing a live worker:

```pascal
procedure TExampleForm.StartCount;
begin
  if FWorker <> nil then
    raise Exception.Create('Worker already owned');
  FWorker := TCountWorker.Create(StatusLabel);
  FWorker.Resume;
end;
```

If Resume raises after assignment, startup is unconfirmed: retain the reference and callback targets, report the failure, and inspect the actual thread state before any wait or cleanup. Do not call the started-worker StopWorker routine below on that unconfirmed state, retry Resume blindly, or start a second worker. `StatusLabel` and `FWorker` are existing fields of the surrounding form. Do not replace `Resume` with modern `Start` or use `Create(False)` followed by essential field assignments. A setup exception before starting still requires freeing the suspended object; inspect the target `TThread.Destroy` behavior rather than suspending an already running thread.

### Cooperative shutdown

With the preceding class, call this only on the main thread after disabling new requests. The worker must have been started, be owned by this caller, and use `FreeOnTerminate=False`. Keep the label/form alive through `WaitFor`. Never call it from `Deliver`, `OnTerminate` or the worker itself.

```pascal
procedure StopWorker(var Worker: TCountWorker);
var
  Failed: Boolean;
begin
  if Worker = nil then Exit;
  Worker.Terminate;
  Worker.WaitFor;
  Failed := Worker.FatalException <> nil;
  Worker.Free;
  Worker := nil;
  if Failed then
    raise Exception.Create('Worker failed; inspect captured diagnostics');
end;
```

The example reports failure without retaining the worker-owned `FatalException` object after destruction. Capture needed sanitized details before `Free`. If `WaitFor` raises, this routine deliberately leaves the reference alive; termination is unconfirmed and dependent UI/resources must not be destroyed. Main-thread `WaitFor` can run synchronized callbacks; a form shutdown needs a reentrancy guard and must hold no lock needed by the worker. `Terminate` is only a request. Blocking I/O needs its own bounded wake/cancel path; this bounded CPU example proves no I/O shutdown behavior.

### Critical section

With `SyncObjs`, all readers and writers of `SharedCount` use the same initialized `TCriticalSection`. Its owner frees it only after every participant has stopped. Do not call UI delivery or wait for a worker while holding it.

```pascal
procedure IncrementCount(Lock: TCriticalSection; var SharedCount: Integer);
begin
  Lock.Enter;
  try
    Inc(SharedCount);
  finally
    Lock.Leave;
  end;
end;
```

The caller ensures the integer cannot overflow. `try` starts after successful `Enter`; a failed acquisition is not paired with `Leave`.

## Database

### Parameters and a directly owned transaction

This is a **BDE-specific** `DBTables.TDatabase/TQuery` fragment with `DB, DBTables, SysUtils` in uses. It is not a Zeos recipe. Inspect the installed provider and driver before adapting it. No server connection or query has been executed for this example.

Preconditions: a connected, dedicated `Database`, its exact `SessionName`/`DatabaseName` resolve uniquely to that same object, transaction-capable tables, no active caller transaction, and no concurrent use or event-driven connection changes. The synthetic schema is `ExampleRows(RowId INTEGER, RowCount INTEGER)` with unique RowId. SQL identifiers are fixed; only values are parameters. Unknown affected-row count is an error, not an assumed success.

```pascal
procedure SetRowCount(Database: TDatabase; RowId, NewCount: Integer;
  var OutcomeUnknown: Boolean; var CleanupError: string);
var
  Query: TQuery;
begin
  OutcomeUnknown := False;
  CleanupError := '';
  if not Database.Connected then
    raise Exception.Create('Connection must already be open');
  if Database.InTransaction then
    raise Exception.Create('Caller transaction is not owned here');
  Query := TQuery.Create(nil);
  try
    Query.SessionName := Database.SessionName;
    Query.DatabaseName := Database.DatabaseName;
    Query.SQL.Text :=
      'update ExampleRows set RowCount = :n where RowId = :id';
    Query.ParamByName('n').AsInteger := NewCount;
    Query.ParamByName('id').AsInteger := RowId;
    OutcomeUnknown := True;
    Database.StartTransaction;
    try
      Query.ExecSQL;
      if Query.RowsAffected <> 1 then
        raise Exception.Create('Expected exactly one affected row');
    except
      try
        if Database.InTransaction then
        begin
          Database.Rollback;
          OutcomeUnknown := False;
        end;
      except
        on E: Exception do
          CleanupError := E.ClassName;  { preserve secondary error }
      end;
      raise;  { preserve the original operation exception }
    end;
    Database.Commit;  { intentionally outside the rollback handler }
    OutcomeUnknown := False;
  finally
    Query.Free;
  end;
end;
```

If starting, committing, checking transaction state or rolling back fails, treat `OutcomeUnknown=True` as requiring isolation of that connection and independently authorized reconciliation. Do not retry or unconditionally roll back after a failed commit. `CleanupError` preserves a secondary exception class without replacing the original error; collect detailed sanitized diagnostics through the application's established logger. Query destruction is assumed not to raise; a provider with throwing cleanup requires explicit dual-error handling. For result-producing SQL use `Open` and protect `Close`; do not substitute `ExecSQL`. NULL typing, string conversion, cached updates and server behavior need their own cases.

## VCL

### Dynamic component Owner and visual Parent

In an existing `TForm` method, with `StdCtrls`, create a button on the main thread. `Self` owns the successful component; `Parent` supplies the visual hierarchy. The exception path frees only the newly created button and re-raises.

```pascal
procedure TExampleForm.AddButton;
var
  Button: TButton;
begin
  Button := TButton.Create(Self);
  try
    Button.Parent := Self;
    Button.SetBounds(12, 12, 100, 25);
    Button.Caption := 'Refresh';
    Button.OnClick := RefreshClick;
  except
    Button.Free;
    raise;
  end;
end;
```

`RefreshClick(Sender: TObject)` must be an existing object method declared in the class. No extra manual final cleanup is needed while ownership remains with the form. Any external alias still needs invalidation before the button is destroyed.

### Modal and MDI form closure

Given an existing `TDetailsForm` with its matching DFM, the caller owns a modal instance:

```pascal
procedure ShowDetails;
var
  Dialog: TDetailsForm;
begin
  Dialog := TDetailsForm.Create(nil);
  try
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;
```

Its handlers must not call `Free`, `Release` or schedule `caFree`; close the modal operation using its existing ModalResult policy. For a separately owned MDI child whose DFM has `FormStyle=fsMDIChild` and whose main form is already `fsMDIForm`, the existing close handler may use deferred destruction:

```pascal
procedure TChildForm.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  Action := caFree;
end;
```

Bind this handler through the matching PAS/DFM signature and stop timers/workers beforehand. Use one destruction policy, not both modal caller cleanup and deferred release. Clear aliases through the established destruction notification; do not reuse a pointer after closure. Respect `OnCloseQuery` rejection.

### Timer, paint and GDI-backed objects

With `ExtCtrls, Graphics`, an existing form's `RefreshTimer` and `PaintBox` are owned components. Enable the timer only when the form is ready; disable it before shutdown. `FTicks` starts at zero. A VCL timer callback runs on the UI thread and does no blocking work:

```pascal
procedure TExampleForm.RefreshTimerTimer(Sender: TObject);
begin
  if FTicks = 9999 then FTicks := 0 else Inc(FTicks);
  PaintBox.Invalidate;
end;

procedure TExampleForm.PaintBoxPaint(Sender: TObject);
var
  Image: TBitmap;
begin
  Image := TBitmap.Create;
  try
    Image.Width := 120;
    Image.Height := 24;
    Image.Canvas.Brush.Color := clWhite;
    Image.Canvas.FillRect(Rect(0, 0, 120, 24));
    Image.Canvas.TextOut(2, 2, IntToStr(FTicks));
    PaintBox.Canvas.Draw(0, 0, Image);
  finally
    Image.Free;
  end;
end;
```

Include `SysUtils, Types` for `IntToStr` and `Rect`. The borrowed `PaintBox.Canvas` is never freed; `TBitmap` owns its canvas and bitmap handle. In the form's own class, `DoubleBuffered := True` can reduce flicker; it does not make VCL thread-safe or guarantee every child control's painting. Raw GDI handles require separate ownership: restore the old selected object before deleting an owned object, and never delete a stock/borrowed object. See Microsoft's [SelectObject](https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-selectobject) and [DeleteObject](https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-deleteobject) contracts. Never replace a live canvas handle arbitrarily.

## Win32

### Value-only messages

With `Windows, Messages`, place this method declaration in an existing form's class. A fixed small integer avoids asynchronous pointer lifetime and cross-process memory mistakes.

```pascal
const
  WM_EXAMPLE_COUNT = WM_APP + 17;

{ In the form class: }
procedure WMExampleCount(var Msg: TMessage); message WM_EXAMPLE_COUNT;

{ In implementation: }
procedure TExampleForm.WMExampleCount(var Msg: TMessage);
begin
  if (Msg.WParam >= 0) and (Msg.WParam <= 9999) then
    Caption := IntToStr(Msg.WParam);
  Msg.Result := 0;
end;
```

`SysUtils` supplies `IntToStr`. A sender with a verified live, same-process recipient can call `PostMessage(TargetWindow, WM_EXAMPLE_COUNT, 42, 0)` and must handle False. Queueing success is not delivery evidence. Establish window/thread lifetime and handle-reuse protection before adapting this to workers; do not obtain a VCL `Handle` from a worker or post a form/string/stack pointer. The snippet supplies no automatic cross-thread window-lifetime protocol.

## Ini-files

With `IniFiles`, read an already authorized absolute path. The caller provides and bounds defaults rather than trusting arbitrary stored values.

```pascal
function ReadRefreshInterval(const FileName: string): Integer;
var
  Settings: TIniFile;
begin
  Settings := TIniFile.Create(FileName);
  try
    Result := Settings.ReadInteger('View', 'RefreshMs', 1000);
    if (Result < 100) or (Result > 60000) then Result := 1000;
  finally
    Settings.Free;
  end;
end;
```

For an independently authorized synthetic settings file, the corresponding bounded write uses `IniFiles, SysUtils`:

```pascal
procedure WriteRefreshInterval(const FileName: string; Value: Integer);
var
  Settings: TIniFile;
begin
  if (Value < 100) or (Value > 60000) then
    raise Exception.Create('Refresh interval outside allowed range');
  Settings := TIniFile.Create(FileName);
  try
    Settings.WriteInteger('View', 'RefreshMs', Value);
  finally
    Settings.Free;
  end;
end;
```
 A write is not a byte-preserving edit or a multi-key atomic transaction. Do not use it to rewrite existing CFG/DOF or unknown-encoding INI files. Existing file writes need their own backup, expected bytes and recovery contract.

## Debugging

With `SysUtils, Windows`, keep exception handling around the failing operation, log only a sanitized stage and class, then use bare `raise`. Do not replace the original exception with a new message-only exception or assume an absent dialog means success.

```pascal
function ParseCount(const Text: string): Integer;
var
  Note: AnsiString;
begin
  try
    Result := StrToInt(Text);
  except
    on E: Exception do
    begin
      Note := 'ParseCount: ' + E.ClassName;
      OutputDebugStringA(PAnsiChar(Note));
      raise;
    end;
  end;
end;
```

This uses synchronous debug output and does not persist logs. A debugger/listener must be present to observe it. It does not log the input. Diagnose an AV using actual module/build identity and access/instruction addresses; this pattern alone identifies neither an AV cause nor a fixed defect. Logging/allocation failure can itself replace an exception, so use the application's already verified non-throwing logger where failure preservation must cover low-memory conditions.

## Refactoring

Extract one pure calculation without renaming the existing handler or changing its DFM binding. With `SysUtils`, preserve `StrToInt`'s exception behavior and compare old/new boundary values; changing to `TryStrToInt` would be a separate behavior decision.

```pascal
function ReadNonNegativeCount(const Text: string): Integer;
begin
  Result := StrToInt(Text);
  if Result < 0 then Result := 0;
end;

procedure TExampleForm.ApplyClick(Sender: TObject);
begin
  FCount := ReadNonNegativeCount(CountEdit.Text);
  UpdateDisplay;
end;
```

Surrounding class prerequisites: existing `CountEdit`, `FCount`, `UpdateDisplay` and `ApplyClick` declaration. This extraction assumes the original handler did precisely this parse/clamp/assign/display sequence. Preserve any existing try/except and side-effect ordering. Keep original `ApplyClick` visibility/signature and the DFM `OnClick=ApplyClick`. Do not extract an early `Exit` without considering whether it originally exited the whole handler.

## Testing

With `SysUtils`, explicitly fail assertions instead of relying only on compiler-controlled `Assert`. Wrap only the operation expected to raise, leaving setup failures outside that region.

```pascal
procedure CheckIntegerParsing;
var
  Value: Integer;
  RaisedExpected: Boolean;
begin
  if not TryStrToInt('42', Value) then
    raise Exception.Create('Expected parse success');
  if Value <> 42 then raise Exception.Create('Wrong parsed value');
  if TryStrToInt('4x', Value) then
    raise Exception.Create('Invalid input accepted');
  RaisedExpected := False;
  try
    Value := StrToInt('4x');
  except
    on E: EConvertError do RaisedExpected := True;
  end;
  if not RaisedExpected then
    raise Exception.Create('Expected EConvertError');
end;
```

Do not inspect Value after a failed TryStrToInt or require preservation of its previous value. A different exception propagates. This test source was statically reviewed only; it is not an executed result and needs separately authorized compilation and execution.

## Review

| Generated mistake | Delphi 7 alternative and remaining check |
|---|---|
| `Exit(Value)`, inline locals, `for-in` | Declaration-section locals, `Result := Value; Exit`, indexed loop; inspect empty/deletion cases |
| `TList<T>` or `TObjectList<T>` | Existing typed facade or `TList`/`Contnrs.TObjectList`; state ownership, casts and duplicate rules |
| `TThread.Start`, anonymous callback, direct worker VCL access | Suspended construction, `Resume`, parameterless object-method `Synchronize`; keep recipient alive |
| `FreeOnTerminate=True` plus owner WaitFor/Free | Explicit owner with False set before startup; prove shutdown and callback completion |
| SQL value concatenation | Existing provider's typed parameters; separately allowlist identifiers and check transaction session |
| Owner confused with Parent | Record constructor Owner and visual Parent separately, then trace last aliases |
| One-file form rename or event deletion | Review PAS/DFM/resource/caller set and inherited RTTI before any linked write |
| `TEncoding`/UnicodeString used as a conversion shortcut | Confirm byte format and existing API declarations; no implicit conversion or modern namespaced Units |

Review each example adaptation against the selected declarations, original bytes and normal/failure/shutdown cases. Evidence from source inspection, static tools, actual compilation and execution must remain separately labeled.
