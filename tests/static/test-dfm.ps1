param([string]$ToolkitRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..')),[string]$EvidenceDirectory='',[string]$Case='')
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if(!$EvidenceDirectory){
    # Windows TEMP may expose an 8.3 alias, which the checker intentionally rejects.
    $temp=Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)) 'Temp'
    $EvidenceDirectory=Join-Path $temp ('d7-dfm-'+[guid]::NewGuid().ToString('N'))
}
if(Test-Path -LiteralPath $EvidenceDirectory){throw 'FreshEvidenceDirectoryRequired'}
$null=[IO.Directory]::CreateDirectory($EvidenceDirectory)
$checker=Join-Path $ToolkitRoot 'stacks/delphi7/scripts/check-dfm.ps1'
$utf8=[Text.UTF8Encoding]::new($false)
$cases=[Collections.Generic.List[object]]::new()
$pas=@'
unit Sample;
interface
uses Classes, Forms, StdCtrls;
type
  TSample = class(TForm)
    Button1: TButton;
    procedure Button1Click(Sender: TObject);
  end;
implementation
{$R *.dfm}
procedure TSample.Button1Click(Sender: TObject);
begin
end;
end.
'@
function Add-Case($name,$dfm,$unit,$exitCode,$required=@(),$forbidden=@(),$components=-1,$events=-1,$encoding='Auto'){
    $cases.Add(@{name=$name;dfm=$dfm;pas=$unit;exitCode=$exitCode;required=$required;forbidden=$forbidden;components=$components;events=$events;encoding=$encoding})
}
$simple=@'
object Sample: TSample
  object Button1: TButton
    OnClick = Button1Click
  end
end
'@
Add-Case 'simple' $simple $pas 0 @() @() 1 1
$list=@'
object Sample: TSample
  Items.Strings = (
    'end'
    'object Ghost: TButton'
    'OnClick = Fake')
  object MissingButton: TButton
    OnClick = MissingClick
  end
end
'@
Add-Case 'complex-list-continues' $list $pas 1 @('ComponentNotMatched','HandlerNotMatched') @('ComplexDfm') 1 1

$complex=@'
object Sample: TSample
  Columns = <
    item
      Title.Caption = 'end> ) } and ''quoted'' text'
      Nested = <
        item
          Strings = (
            'object NotAComponent: TFake'
            'OnClick = NotAnEvent')
          Picture.Data = {0A0B
            010203}
        end>
    end>
  Panels = <item Text = 'x' end>
  Glyph.Data = {
    000001020304}
  Icon.Data = {010203}
  Bitmap = {040506}
  ImageListData = {070809}
  Caption = 'long caption ' +
    'continued' + #13#10 +
    'tail'
  Hint =
    'one'
    'two'
  object Button1: TButton
    OnClick = Button1Click
  end
end
'@
Add-Case 'nested-opaque-properties' $complex $pas 0 @() @('ComplexDfm','InvalidDfm') 1 1
Add-Case 'opaque-properties-followed-by-errors' ($complex.Replace('Button1: TButton','MissingButton: TButton').Replace('= Button1Click','= MissingClick')) $pas 1 @('ComponentNotMatched','HandlerDeclarationMissing','HandlerImplementationMissing') @('ComplexDfm') 1 1
Add-Case 'lines-and-set' ($simple.Replace('  object Button1',"  Lines.Strings = ('a' 'b')`n  Anchors = [akLeft, akTop]`n  object Button1")) $pas 0 @() @() 1 1
Add-Case 'nested-components' ($simple.Replace('  object Button1',"  object Panel1: TPanel`n  object Button1").Replace("  end`nend","  end`n  end`nend")) ($pas.Replace('Button1: TButton;','Panel1: TPanel; Button1: TButton;')) 0 @() @() 2 1
Add-Case 'datamodule' ($simple.Replace('TButton','TTimer').Replace('OnClick','OnTimer')) ($pas.Replace('class(TForm)','class(TDataModule)').Replace('Button1: TButton','Button1: TTimer')) 0 @() @() 1 1
Add-Case 'root-class-mismatch' ($simple.Replace('Sample: TSample','Sample: TOther')) $pas 1 @('MissingFormClass') @() 1 1
Add-Case 'component-type-mismatch' ($simple.Replace('Button1: TButton','Button1: TEdit')) $pas 1 @('ComponentTypeMismatch') @() 1 1
Add-Case 'handler-declaration-missing' $simple ($pas.Replace('    procedure Button1Click(Sender: TObject);','')) 1 @('HandlerDeclarationMissing') @('HandlerImplementationMissing') 1 1
Add-Case 'handler-implementation-missing' $simple ($pas.Replace("procedure TSample.Button1Click(Sender: TObject);`nbegin`nend;",'')) 1 @('HandlerImplementationMissing') @('HandlerDeclarationMissing') 1 1
Add-Case 'handler-signature-mismatch' $simple ($pas.Replace('TSample.Button1Click(Sender: TObject)','TSample.Button1Click(Sender: TComponent)')) 1 @('HandlerSignatureMismatch') @() 1 1
Add-Case 'duplicate-components' ($simple.Replace("  end`nend","  end`n  object button1: TButton`n  end`nend")) $pas 1 @('DuplicateComponentName') @() 2 1
Add-Case 'private-component' $simple ($pas.Replace('    Button1: TButton;',"  private`n    Button1: TButton;`n  published")) 3 @('VisibilityUnconfirmed') @() 1 1
Add-Case 'inherited-members-uncertain' ($list.Replace('object Sample','inherited Sample')) ($pas.Replace('class(TForm)','class(TAncestor)')) 3 @('AncestorOrFrame','ComponentNotMatched','HandlerNotMatched') @('ComplexDfm') 1 1
$inline=@'
object Sample: TSample
  inline Frame1: TChildFrame
    object Button1: TButton
      OnClick = ChildClick
    end
  end
  inline Frame2: TChildFrame
    object Button1: TButton
      OnClick = ChildClick
    end
  end
  object Button1: TButton
    OnClick = Button1Click
  end
end
'@
Add-Case 'inline-owners-and-following-component' $inline ($pas.Replace('Button1: TButton;','Frame1, Frame2: TChildFrame; Button1: TButton;')) 3 @('InlineMemberScopeUnconfirmed') @('DuplicateComponentName','ComponentNotMatched','HandlerNotMatched') 5 3
Add-Case 'frame-root' $simple ($pas.Replace('class(TForm)','class(TFrame)')) 3 @('AncestorOrFrame') @('ComponentNotMatched','HandlerNotMatched') 1 1
Add-Case 'explicit-resource' $simple ($pas.Replace('{$R *.dfm}',"{`$R '.\Sample.dfm'}")) 0 @() @('ResourceLinkUnconfirmed') 1 1
Add-Case 'missing-resource-link' $simple ($pas.Replace('{$R *.dfm}','{$R *.res}')) 3 @('ResourceLinkUnconfirmed') @() 1 1
Add-Case 'commented-handler' $simple ($pas.Replace('procedure TSample.Button1Click(Sender: TObject);','// procedure TSample.Button1Click(Sender: TObject);')) 1 @('HandlerImplementationMissing') @() 1 1
$close=@'
object Sample: TSample
  OnCloseQuery = CloseQuery
end
'@
$closePas=$pas.Replace('procedure Button1Click(Sender: TObject);','procedure CloseQuery(Sender: TObject; var CanClose: Boolean);').Replace('TSample.Button1Click(Sender: TObject)','TSample.CloseQuery(Sender: TObject; var CanClose: Boolean)')
Add-Case 'close-query-signature' $close $closePas 0 @() @() 0 1
Add-Case 'close-query-missing-var' $close ($closePas.Replace('var CanClose','CanClose')) 1 @('EventSignatureMismatch') @() 0 1
Add-Case 'unterminated-value' "object Sample: TSample`n  Columns = <`n    item`n      Caption = 'x'`n    end`nend" $pas 3 @('ComplexDfm','InvalidDfm') @() 0 0
Add-Case 'mismatched-delimiters' "object Sample: TSample`n  Values = (1 2>`nend" $pas 3 @('ComplexDfm') @() 0 0
Add-Case 'nil-event' ($simple.Replace('OnClick = Button1Click','OnClick = nil')) $pas 0 @() @() 1 0
Add-Case 'binary-dfm-preserved' ([byte[]](0x54,0x50,0x46,0x30,0,1,2,3)) $pas 3 @('BinaryDfm') @()
Add-Case 'cp949-caption-한글' ($simple.Replace('  object Button1',"  Caption = '한글 제목'`n  object Button1")) $pas 0 @() @('EncodingUnconfirmed') 1 1 'CP949'
Add-Case 'local-component-subclass' ($simple.Replace('Button1: TButton','Button1: TSpecialButton')) ($pas.Replace("type`n", "type`n  TSpecialButton = class(TButton) end;`n")) 0 @() @('ComponentTypeMismatch') 1 1
Add-Case 'external-component-type-uncertain' ($simple.Replace('Button1: TButton','Button1: TThirdPartyButton')) $pas 3 @('ComponentTypeMismatch') @() 1 1
Add-Case 'implementation-body-missing' $simple ($pas.Replace("procedure TSample.Button1Click(Sender: TObject);`nbegin`nend;",'procedure TSample.Button1Click(Sender: TObject);')) 1 @('HandlerImplementationMissing') @() 1 1
Add-Case 'forward-implementation-uncertain' $simple ($pas.Replace("procedure TSample.Button1Click(Sender: TObject);`nbegin`nend;",'procedure TSample.Button1Click(Sender: TObject); forward;')) 3 @('HandlerImplementationUnconfirmed') @() 1 1
Add-Case 'empty-value-boundary' ($simple.Replace('  object Button1',"  Caption =`n  object Button1")) $pas 3 @('ComplexDfm') @() 0 0
Add-Case 'unfinished-string-concatenation' ($simple.Replace('  object Button1',"  Caption = 'x' +`n  object Button1")) $pas 3 @('ComplexDfm') @() 0 0
Add-Case 'included-root-uncertain' $simple ($pas.Replace('interface',"interface`n{`$I rootclass.inc}").Replace('TSample = class','TOther = class')) 3 @('ConditionalOrInclude','MissingFormClass') @() 1 1

# Direct declaration-context regressions; these cases do not compile or load forms.
$rootEvent="object Sample: TSample`n  OnCreate = Button1Click`nend"
Add-Case 'qualified-root-event-parameter' $rootEvent ($pas.Replace('Sender: TObject','Sender: System.TObject')) 0 @() @('EventSignatureMismatch','HandlerSignatureMismatch') 0 1
Add-Case 'local-component-type-alias' ($simple.Replace('Button1: TButton','Button1: TEdit')) ($pas.Replace("type`n", "type`n  TButton = StdCtrls.TEdit;`n")) 3 @('ComponentTypeMismatch') @() 1 1
Add-Case 'abbreviated-handler-implementation' $rootEvent ($pas.Replace('TSample.Button1Click(Sender: TObject)','TSample.Button1Click')) 0 @() @('HandlerSignatureMismatch') 0 1
Add-Case 'qualified-event-local-object-shadow' $rootEvent ($pas.Replace("type`n", "type`n  TObject = TComponent;`n").Replace('Sender: TObject','Sender: System.TObject')) 3 @('EventSignatureMismatch') @() 0 1
Add-Case 'abbreviated-handler-overload-uncertain' $rootEvent ($pas.Replace('    procedure Button1Click(Sender: TObject);',"    procedure Button1Click(Sender: TObject); overload;`n    procedure Button1Click(Sender: Integer); overload;").Replace('TSample.Button1Click(Sender: TObject)','TSample.Button1Click')) 3 @('HandlerOverloadUnconfirmed') @('HandlerSignatureMismatch') 0 1
Add-Case 'qualified-event-unresolved-qualifier' $rootEvent ($pas.Replace('Sender: TObject','Sender: Other.TObject')) 3 @('EventSignatureMismatch') @() 0 1
Add-Case 'local-root-type-alias' $rootEvent ($pas.Replace("type`n", "type`n  TForm = Forms.TForm;`n")) 3 @('AncestorOrFrame') @('EventSignatureMismatch') 0 1
Add-Case 'abbreviated-handler-kind-mismatch' $rootEvent ($pas.Replace("procedure TSample.Button1Click(Sender: TObject);`nbegin`nend;", "function TSample.Button1Click: Integer;`nbegin`n  Result := 0;`nend;")) 1 @('HandlerSignatureMismatch') @() 0 1
$results=[Collections.Generic.List[object]]::new();$allUnchanged=$true
foreach($test in $cases){
    if($Case -and $test.name -cne $Case){continue}
    $dir=Join-Path $EvidenceDirectory $test.name;$null=[IO.Directory]::CreateDirectory($dir)
    $dfmPath=Join-Path $dir 'Sample.dfm';$pasPath=Join-Path $dir 'Sample.pas'
    $codec=if($test.encoding -ceq 'CP949'){[Text.Encoding]::GetEncoding(949,[Text.EncoderFallback]::ExceptionFallback,[Text.DecoderFallback]::ExceptionFallback)}else{$utf8}
    if($test.dfm -is [byte[]]){[IO.File]::WriteAllBytes($dfmPath,$test.dfm)}else{[IO.File]::WriteAllText($dfmPath,$test.dfm.Replace("`r`n","`n").Replace("`n","`r`n"),$codec)}
    [IO.File]::WriteAllText($pasPath,$test.pas.Replace("`r`n","`n").Replace("`n","`r`n"),$codec)
    $before=@((Get-FileHash -LiteralPath $dfmPath).Hash,(Get-FileHash -LiteralPath $pasPath).Hash)
    $process=$null;$report=$null;$errorText=$null;$exitCode=$null
    try{
        $start=[Diagnostics.ProcessStartInfo]::new();$start.FileName=Join-Path $PSHOME 'pwsh.exe'
        $start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
        foreach($arg in @('-NoProfile','-File',$checker,'-Root',$dir,'-Path','Sample.dfm','-Json')){$start.ArgumentList.Add($arg)}
        if($test.encoding -cne 'Auto'){$start.ArgumentList.Add('-Encoding');$start.ArgumentList.Add($test.encoding)}
        $process=[Diagnostics.Process]::Start($start);$stdout=$process.StandardOutput.ReadToEndAsync();$stderr=$process.StandardError.ReadToEndAsync()
        if(!$process.WaitForExit(30000)){$process.Kill($true);$process.WaitForExit();throw 'CheckerTimeout'}
        $exitCode=$process.ExitCode;$raw=$stdout.GetAwaiter().GetResult();$errorText=$stderr.GetAwaiter().GetResult()
        [IO.File]::WriteAllText((Join-Path $dir 'stdout.json'),$raw,$utf8)
        if($errorText){throw 'UnexpectedStderr'}
        $report=$raw|ConvertFrom-Json
        if($exitCode -ne $test.exitCode -or $report.exitCode -ne $exitCode){throw 'ExitContractMismatch'}
        $codes=@($report.issues|ForEach-Object {$_.code})
        foreach($code in $test.required){if($code -notin $codes){throw ('MissingIssue-'+$code)}}
        foreach($code in $test.forbidden){if($code -in $codes){throw ('UnexpectedIssue-'+$code)}}
        if($test.components -ge 0 -and $report.data.components -ne $test.components){throw 'ComponentCountMismatch'}
        if($test.events -ge 0 -and $report.data.events -ne $test.events){throw 'EventCountMismatch'}
        $passed=$true
    }catch{$passed=$false;$errorText=$_.Exception.Message}
    finally{if($process){$process.Dispose()}}
    $after=@((Get-FileHash -LiteralPath $dfmPath).Hash,(Get-FileHash -LiteralPath $pasPath).Hash)
    $unchanged=$before[0] -ceq $after[0] -and $before[1] -ceq $after[1]
    $allUnchanged=$allUnchanged -and $unchanged;$passed=$passed -and $unchanged
    $results.Add(@{name=$test.name;passed=$passed;inputUnchanged=$unchanged;childExitCode=$exitCode;error=$errorText;before=$before;after=$after})
}
$failed=@($results|Where-Object {!$_.passed}).Count
if(!$results.Count){$failed++}
$summary=[ordered]@{suite='dfm';passed=@($results|Where-Object passed).Count;failed=$failed;inputUnchanged=$allUnchanged;evidenceDirectory=$EvidenceDirectory;results=$results.ToArray();compileRun=$false}
$json=$summary|ConvertTo-Json -Depth 8 -Compress
[IO.File]::WriteAllText((Join-Path $EvidenceDirectory 'results.json'),$json,$utf8)
$summary.Remove('results')
$summary|ConvertTo-Json -Depth 8 -Compress
if($failed){exit 1};exit 0
