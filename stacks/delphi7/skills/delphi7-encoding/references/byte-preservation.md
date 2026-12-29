# Text identification and byte preservation

Establish the raw input, backup, editor and authorized change scope first. Successful round trips can be ambiguous: the synthetic bytes `C2 A1` decode to U+C9D5 in CP949 and U+00A1 in UTF-8, and both encodings round-trip them. Actual Delphi files and editor preservation require their own evidence.

## Strictly ASCII-only local replacement

This exception applies only when the **entire original file and replacement bytes** consist of hexadecimal `20–7E`, TAB, CR or LF, and text format/syntax are confirmed. Exclude NUL, other controls, BOM, non-ASCII and any encoding/BOM-conversion request.

An unknown encoding may then remain unknown while a local byte range is replaced without decoding/re-encoding. Preserve the absence of a BOM and every existing newline. Apply every common safeguard below. Defer writes for anomalous bytes or uncertain format.

## Identify an encoding

- Identify any leading BOM in raw bytes and record its type/length. For example, `EF BB BF` suggests a UTF-8 BOM. Stop if the body contradicts it. Absence of a BOM does not establish ANSI.
- Compare file-specific records, writer settings or author confirmation. The label “ANSI” does not identify a code page; Windows ACP 949 or console code page 65001 is insufficient file evidence.
- For each evidence-based candidate, strictly decode the entire body excluding its BOM. Do not accept invalid bytes, replacement characters or best-fit substitutions. Strictly re-encode in the same encoding and compare body bytes. Reject candidates that fail.
- Multiple successful round trips require independent disambiguating evidence. A single passing candidate does not prove the candidate set was exhaustive. Suspected mixed encoding, conflicting evidence or remaining uncertainty blocks writes except for the ASCII-only case above.
- For a local edit involving non-ASCII original content or input, strictly encode the replacement in the confirmed original encoding and decode it back to verify character equality. Stop on unrepresentable characters; do not substitute `?` or switch to UTF-8.

## Explicit encoding/BOM conversion

- Ordinary edit permission does not authorize conversion. Reuse an existing valid authorization; seek only the missing permission for a newly affected scope.
- Delphi 7 handling of the proposed UTF-8/BOM format is not presumed verified. Establish the original encoding, target format and actual compiler/IDE/related-tool compatibility, including string literals, DFM links and display effects. Hold writes when these remain unknown, even if conversion was requested.
- For an authorized conversion, strictly encode and verify decoded character equality, unchanged newline sequences, the specified BOM and all expected bytes. If an ASCII-only file requested as BOM-less UTF-8 yields identical bytes, record no byte change; this does not certify encoding identity or tool UTF-8 support.

## Safeguards for every write

1. Record CRLF, lone LF and lone CR positions, mixtures and final-newline presence. Use the established existing convention for new lines; defer line additions when it is unclear. Do not normalize existing mixed endings.
2. Establish unchanged-save byte equality and localized-edit preservation using authorized test material of the same format with the same tool/version/options. Non-ASCII requires evidence covering the relevant characters/code page. Do not test on originals. Avoid default-charset saves, automatic formatting, BOM insertion and newline conversion.
3. Obtain an original-byte backup in an authorized location; verify its hash and recovery procedure. Prepare the entire set before linked-file changes.
4. Choose local replacement boundaries that do not split multibyte characters or CRLF pairs. Construct expected bytes from unchanged original regions and replacement bytes; for a conversion use the authorized full expected result. Recheck path boundaries and original hashes immediately before writing. Do not overwrite a changed input.
5. Reread immediately after saving and compare all bytes to the expected result: BOM, newlines, final newline, characters and bytes outside the change. Record SHA-256. Do not automatically overwrite or retry after a mismatch. Recover only within authorization, with an intact backup and proof that the current file has not changed since this write; compare the restored result with the original hash.


## Byte-examples

These original examples were checked against Delphi 7 declarations only; no compilation or file operation was performed. They illustrate raw bytes, not encoding conversion. Include `Classes, SysUtils` for the first example.

### Read bytes without newline or encoding conversion

```pascal
function ReadSmallFileBytes(const FileName: string): AnsiString;
var
  Input: TFileStream;
  Count: Integer;
begin
  Input := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    if Input.Size > 16 * 1024 * 1024 then
      raise Exception.Create('Input exceeds this example limit');
    Count := Integer(Input.Size);
    SetLength(Result, Count);
    if Count > 0 then Input.ReadBuffer(Result[1], Count);
  finally
    Input.Free;
  end;
end;
```

The returned AnsiString is a byte container; it can contain NUL and is not a C string. No BOM or CRLF is removed, and no Unicode decoding is implied. The caller separately establishes path authorization, file identity, unchanged hashes and confirmed format. This fragment is not a reparse/hardlink/path-protection implementation. It uses Delphi 7's ANSI filename API; Korean paths require representability in the process ACP or an independently checked Wide API implementation.

### Write exact bytes to an already owned output

With `Classes`, this fragment writes to an already authorized caller-owned stream at its current position. It neither opens nor truncates an existing user file, and does not close the borrowed stream.

```pascal
procedure WriteExactBytes(Output: TStream; const Bytes: AnsiString);
begin
  if Length(Bytes) > 0 then
    Output.WriteBuffer(Bytes[1], Length(Bytes));
end;
```

The caller must create a dedicated approved output, arrange `try...finally` cleanup, validate the final full bytes/hash and handle partial write failure. Writing is not atomic. Do not substitute `TStringList.LoadFromFile/SaveToFile` when byte preservation matters. Do not use `fmCreate` on an original file just to try this example.

### ANSI buffer capacity without splitting a Korean character

For already strictly validated CP949 text, reject an oversized whole value rather than truncating at an arbitrary byte. This routine is independent of the current ACP; it copies bytes and performs no codec detection. An embedded NUL is rejected because the destination contract is NUL-terminated.

```pascal
function TryCopyAnsiZ(const Source: AnsiString;
  var Destination: array of AnsiChar): Boolean;
var
  Count: Integer;
begin
  Result := False;
  Count := Length(Source);
  if Count >= Length(Destination) then Exit;
  if Pos(#0, Source) <> 0 then Exit;
  if Count > 0 then Move(Source[1], Destination[0], Count);
  Destination[Count] := #0;
  Result := True;
end;
```

Synthetic CP949 bytes for `한글` are `C7 D1 B1 DB`; four data bytes require at least five destination bytes including the terminator. A four-byte destination must return False without changing any byte; five bytes must preserve all four source bytes and append NUL. This describes expected cases, not executed Delphi results. `Length(AnsiString)` counts bytes, and `Copy(S, 1, N)` can split a multibyte character. `SysUtils.ByteType` depends on the runtime locale setup and does not independently validate an arbitrary file's CP949 encoding.

### Explicit read-only static check

From the extracted Toolkit root, with PowerShell 7 and a known CP949 synthetic file:

```powershell
./stacks/delphi7/scripts/check-encoding.ps1 -Root (Resolve-Path -LiteralPath './sample').Path -Path '한글.pas' -Encoding CP949 -Json
```

The declared codec must pass strict decoding and exact byte roundtrip. A matching BOM policy and no other findings permit exit 0. `Auto` retains uncertainty, including ambiguous bytes. `UTF8` and `UTF8BOM` describe different BOM contracts; decoding success does not establish Delphi 7 compiler/IDE compatibility. The check never grants edit or conversion permission.
