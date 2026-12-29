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
