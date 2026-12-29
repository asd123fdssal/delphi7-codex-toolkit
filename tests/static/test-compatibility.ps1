param(
    [string]$ToolkitRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..')),
    [string[]]$CaseName = @(),
    [string]$EvidenceDirectory = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('Temp/toolkit-compat-' + [guid]::NewGuid().ToString('N')))
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$EvidenceDirectory = [IO.Path]::GetFullPath($EvidenceDirectory)
if (Test-Path -LiteralPath $EvidenceDirectory) { throw 'FreshEvidenceDirectoryRequired' }
$null = [IO.Directory]::CreateDirectory($EvidenceDirectory)
$fixtureRoot = Join-Path $EvidenceDirectory 'fixtures'
$null = [IO.Directory]::CreateDirectory($fixtureRoot)
$checker = Join-Path $ToolkitRoot 'stacks/delphi7/scripts/check-compatibility.ps1'
$cases = @(
    @{name='nested-exit-unrelated-global'; text='program Sample; procedure Outer; procedure Exit(Value: Integer); begin end; begin Exit(1); end; function F: Integer; begin Exit(1); end; begin end.'; exit=3; codes=@('ExitValue'); confidence='unknown'; count=2},
    @{name='directive-parameter-groups'; text='program Sample; procedure Work(A: Integer; B: Integer); inline; begin end; begin end.'; exit=1; codes=@('ModernDirective'); count=1},
    @{name='directive-balanced-default'; text='program Sample; procedure Work(A: Integer; B: Integer = (1)); stdcall; inline; begin end; begin end.'; exit=1; codes=@('ModernDirective'); count=1},
    @{name='directive-parameter-groups-d7'; text='program Sample; procedure Work(A: Integer; B: Integer); stdcall; begin end; begin end.'; exit=0; codes=@(); count=0},
    @{name='directive-comment-string'; text="program Sample; procedure Work(A: Integer; B: Integer); { inline; } begin S := 'inline;'; end; begin end."; exit=0; codes=@(); count=0},
    @{name='method-exit-global-call'; text='program Sample; type TWorker = class procedure Exit(Value: Integer); end; procedure TWorker.Exit(Value: Integer); begin end; function F: Integer; begin Exit(1); end; begin end.'; exit=3; codes=@('ExitValue'); confidence='unknown'; count=1},
    @{name='method-exit-own-call'; text='program Sample; type TWorker = class procedure Exit(Value: Integer); procedure Run; end; procedure TWorker.Exit(Value: Integer); begin end; procedure TWorker.Run; begin Exit(1); end; begin end.'; exit=3; codes=@('ExitValue'); confidence='unknown'; count=1},
    @{name='method-exit-qualified-call'; text='program Sample; type TWorker = class procedure Exit(Value: Integer); end; procedure TWorker.Exit(Value: Integer); begin end; begin Worker.Exit(1); end.'; exit=0; codes=@(); count=0},
    @{name='ordinary-members'; text='program Sample; begin N := Data.Count; V := Data.Value; System.Move(A,B,1); end.'; exit=0; codes=@()},
    @{name='comparison-not-generic'; text='program Sample; begin if (A < B) and (C > D) then X := 1; if A < B then if C > D then X := 2; end.'; exit=0; codes=@()},
    @{name='masked-content'; text="program Sample; begin S := 'TThread.Queue Exit(1) UnicodeString'; { strict private } (* class helper *) // for X in Y`r`nend."; exit=0; codes=@()},
    @{name='d7-declarations'; text='program Sample; type TRec = packed record Value: Integer; end; TThing = class private F: Integer; public procedure Run; virtual; abstract; end; procedure Work; var I: Integer; const C = 1; begin for I := 1 to 2 do Inc(I); Exit; end; begin end.'; exit=0; codes=@()},
    @{name='record-procedural-fields'; text='program Sample; type TRec = record Callback: procedure; Compute: function: Integer; case Boolean of False: (X: Integer); True: (Y: Byte); end; TMeta = class of TObject; begin end.'; exit=0; codes=@()},
    @{name='exit-value'; text='program Sample; function F: Integer; begin Exit(1); end; begin end.'; exit=1; codes=@('ExitValue')},
    @{name='strict-visibility'; text='program Sample; type TThing = class strict private F: Integer; strict protected procedure Run; end; begin end.'; exit=1; codes=@('StrictVisibility')},
    @{name='helpers'; text='program Sample; type THelp = class helper for TObject end; RHelp = record helper for Integer end; begin end.'; exit=1; codes=@('Helper')},
    @{name='helper-and-sealed-field-names'; text='program Sample; type TThing = class Helper: Integer; end; TOther = class Sealed: Integer; end; begin end.'; exit=0; codes=@()},
    @{name='record-method'; text='program Sample; type TRec = record Value: Integer; procedure Reset; end; begin end.'; exit=1; codes=@('AdvancedRecord')},
    @{name='class-operator'; text='program Sample; type TRec = record class operator Add(A,B: TRec): TRec; end; begin end.'; exit=1; codes=@('ClassOperator')},
    @{name='generic-types'; text='program Sample; type TBox<T> = class end; var A: TList<Integer>; B: TObjectList<TObject>; C: TDictionary<string,Integer>; D: TArray<Integer>; begin end.'; exit=1; codes=@('Generic')},
    @{name='generic-property'; text='program Sample; type TThing = class property Items: TList<TArray<Integer>> read FItems; end; begin end.'; exit=1; codes=@('Generic')},
    @{name='anonymous-reference'; text='program Sample; type TProc = reference to procedure; begin P := procedure begin end; end.'; exit=1; codes=@('AnonymousMethod')},
    @{name='for-in'; text='program Sample; begin for Item in Items do Use(Item); end.'; exit=1; codes=@('ForIn')},
    @{name='inline-declarations'; text='program Sample; begin var I: Integer; const N = 1; for var J := 1 to 2 do Use(J); end.'; exit=1; codes=@('InlineVar','InlineConst')},
    @{name='method-directives'; text='program Sample; procedure Work; inline; begin end; type TThing = class class procedure Run; static; end; begin end.'; exit=1; codes=@('ModernDirective')},
    @{name='attributes'; text='program Sample; type [Example] TThing = class end; begin end.'; exit=1; codes=@('Attribute')},
    @{name='array-not-attribute'; text='program Sample; type TSet = set of Byte; var A: array[0..2] of Integer; begin A[1] := 1; X := [1,2]; end.'; exit=0; codes=@()},
    @{name='namespace-unit'; text='program Sample; uses System.SysUtils, Vcl.Forms, Winapi.Windows, Data.DB, FMX.Types; begin end.'; exit=1; codes=@('ModernUnit')},
    @{name='api-names-unresolved'; text='program Sample; var S: UnicodeString; B: TStringBuilder; E: TEncoding; begin TTask.Run(P); TParallel.For(0,1,P); TThread.Queue(nil,P); TThread.ForceQueue(nil,P); TThread.CreateAnonymousThread(P); TThread.Start; TFile.ReadAllText(P); TPath.Combine(A,B); TDirectory.Exists(P); end.'; exit=3; codes=@('ModernApi'); confidence='suspect'},
    @{name='local-compatibility-types'; text='program Sample; type UnicodeString = WideString; TEncoding = class end; TStringBuilder = class end; TThread = class class procedure Queue; end; begin TThread.Queue; end.'; exit=0; codes=@()},
    @{name='local-names-and-members'; text='program Sample; var TTask, TParallel: Integer; procedure Exit(Value: Integer); begin end; begin Obj.TEncoding; Exit(1); end.'; exit=3; codes=@('ExitValue'); confidence='unknown'; count=1},
    @{name='compatible-synchronize'; text='program Sample; begin TThread.Synchronize(nil, Work); end.'; exit=0; codes=@()},
    @{name='modern-synchronize'; text='program Sample; begin TThread.Synchronize(nil, procedure begin end); end.'; exit=1; codes=@('AnonymousMethod')},
    @{name='conditional-uncertain'; text='program Sample; {$IFDEF MODERN} begin Exit(1); for Item in Items do Use(Item); {$ELSE} begin {$ENDIF} end.'; exit=3; codes=@('ExitValue','ForIn'); confidence='unknown'},
    @{name='rtti-directive'; text='program Sample; {$RTTI EXPLICIT METHODS([])} begin end.'; exit=1; codes=@('ExtendedRtti')},
    @{name='rtti-not-in-strings'; text="program Sample; {`$RTTI EXPLICIT METHODS([])}`r`nbegin S := '{`$RTTI EXPLICIT METHODS([])}'; // {`$RTTI EXPLICIT METHODS([])}`r`nend."; exit=1; codes=@('ExtendedRtti'); count=1},
    @{name='line-column'; text="program Sample;`r`nfunction F: Integer;`r`nbegin`r`n  Exit(1);`r`nend;`r`nbegin end."; exit=1; codes=@('ExitValue'); line=4; column=3},
    @{name='malformed-token'; text="program Sample; begin S := 'unterminated; end."; exit=3; codes=@('MalformedToken')}
)
if ($CaseName.Count) {
    foreach ($name in $CaseName) { if ($name -notin $cases.name) { throw "UnknownCase: $name" } }
    $cases=@($cases | Where-Object name -In $CaseName)
}
$results = [Collections.Generic.List[object]]::new()
foreach ($case in $cases) {
    $path = Join-Path $fixtureRoot ($case.name + '.dpr')
    [IO.File]::WriteAllText($path,$case.text,[Text.UTF8Encoding]::new($false))
    $before = (Get-FileHash -LiteralPath $path).Hash
    $process = [Diagnostics.Process]::new()
    try {
        $start = [Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
        $start.UseShellExecute=$false; $start.CreateNoWindow=$true
        $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
        foreach ($arg in @('-NoProfile','-File',$checker,'-Root',$fixtureRoot,'-Path',([IO.Path]::GetFileName($path)),'-Json')) { $start.ArgumentList.Add($arg) }
        $process.StartInfo=$start
        $null=$process.Start()
        $stdout=$process.StandardOutput.ReadToEndAsync(); $stderr=$process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit(60000)) { $process.Kill($true); $process.WaitForExit(); throw 'CheckerTimeout' }
        $raw=$stdout.GetAwaiter().GetResult(); $errorText=$stderr.GetAwaiter().GetResult()
        $report=$raw | ConvertFrom-Json
        $after=(Get-FileHash -LiteralPath $path).Hash
        $failures=[Collections.Generic.List[string]]::new()
        if ($before -cne $after) { $failures.Add('Input changed') }
        if ($errorText) { $failures.Add('Unexpected stderr: '+$errorText) }
        if ($process.ExitCode -ne $case.exit -or $report.exitCode -ne $case.exit) { $failures.Add("Expected exit $($case.exit), got process $($process.ExitCode)/JSON $($report.exitCode)") }
        $foundCodes=@($report.issues | ForEach-Object code)
        foreach ($code in $case.codes) { if ($code -notin $foundCodes) { $failures.Add('Missing '+$code) } }
        if ($case.ContainsKey('count') -and @($report.issues).Count -ne $case.count) { $failures.Add('Unexpected issue count') }
        if ($case.ContainsKey('line')) {
            $located=@($report.issues | Where-Object code -In $case.codes)
            if ($located.Count -ne 1 -or $located[0].line -ne $case.line -or $located[0].column -ne $case.column) { $failures.Add('Wrong line or column') }
        }
        if ($case.ContainsKey('confidence')) {
            foreach ($issue in $report.issues | Where-Object code -In $case.codes) {
                if (!$issue.PSObject.Properties['confidence'] -or $issue.confidence -cne $case.confidence) { $failures.Add('Wrong confidence '+$issue.code) }
            }
        }
        foreach ($issue in $report.issues | Where-Object code -In $case.codes) {
            if ($issue.code -ne 'MalformedToken' -and (!$issue.PSObject.Properties['column'] -or $issue.column -lt 1 -or !$issue.PSObject.Properties['evidence'] -or !$issue.PSObject.Properties['alternative'])) { $failures.Add('Missing diagnostic details '+$issue.code) }
        }
        $results.Add([ordered]@{name=$case.name;passed=$failures.Count -eq 0;inputUnchanged=$before -ceq $after;errors=@($failures.ToArray());exit=$process.ExitCode;report=$report})
    } catch { $results.Add([ordered]@{name=$case.name;passed=$false;inputUnchanged=$before -ceq (Get-FileHash -LiteralPath $path).Hash;errors=@($_.Exception.Message)}) }
    finally { $process.Dispose() }
}
$summary=[ordered]@{suite='compatibility';passed=@($results | Where-Object passed).Count;failed=@($results | Where-Object {!$_.passed}).Count;inputUnchanged=@($results | Where-Object {!$_.inputUnchanged}).Count -eq 0;cases=@($results.ToArray())}
$json=$summary | ConvertTo-Json -Depth 20
[IO.File]::WriteAllText((Join-Path $EvidenceDirectory 'results.json'),$json,[Text.UTF8Encoding]::new($false))
$json
if ($summary.failed) { exit 1 }
exit 0
