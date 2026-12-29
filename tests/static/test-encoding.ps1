# Public synthetic encoding regression suite. No Delphi installation is required.
[CmdletBinding()]
param([string]$ToolkitRoot,[string]$EvidenceDirectory)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if(!$ToolkitRoot){$ToolkitRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))}
if(!$EvidenceDirectory){
    # GetTempPath may use an 8.3 profile alias, which the source guard rightly rejects.
    $EvidenceDirectory=Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)) 'Temp'
}
$runRoot=Join-Path ([IO.Path]::GetFullPath($EvidenceDirectory)) ('toolkit-encoding-'+[guid]::NewGuid().ToString('N'))
$fixtureRoot=Join-Path $runRoot '한글 경로'
$null=[IO.Directory]::CreateDirectory($fixtureRoot)
$tool=Join-Path $ToolkitRoot 'stacks/delphi7/scripts/check-encoding.ps1'
$pwsh=Join-Path $PSHOME 'pwsh.exe'
$utf8=[Text.UTF8Encoding]::new($false,$true)
$cp949=[Text.Encoding]::GetEncoding(949,[Text.EncoderFallback]::ExceptionFallback,[Text.DecoderFallback]::ExceptionFallback)
$ascii=[Text.Encoding]::GetEncoding(20127,[Text.EncoderFallback]::ExceptionFallback,[Text.DecoderFallback]::ExceptionFallback)
$inputs=[ordered]@{}
$results=[Collections.Generic.List[object]]::new()
function New-Fixture([string]$Name,[byte[]]$Bytes){
    $path=Join-Path $fixtureRoot $Name
    [IO.File]::WriteAllBytes($path,$Bytes)
    $inputs[$Name]=[ordered]@{path=$path;sha256=(Get-FileHash -LiteralPath $path).Hash;length=$Bytes.Length}
}
function Assert($Condition,[string]$Message){if(!$Condition){throw $Message}}
function Case([string]$Name,[string]$File,[string]$Encoding,[int]$ExpectedExit,[string]$ExpectedIssue='',
    [scriptblock]$Inspect={},[switch]$DefaultEncoding){
    $arguments=@('-NoLogo','-NoProfile','-File',$tool,'-Root',$fixtureRoot,'-Path',$File,'-Json')
    if(!$DefaultEncoding){$arguments+=@('-Encoding',$Encoding)}
    $raw=@(& $pwsh @arguments 2>&1)
    $exit=$LASTEXITCODE
    try{
        $report=($raw -join "`n") | ConvertFrom-Json -AsHashtable
        Assert ($exit -eq $ExpectedExit) ('Unexpected process exit: '+$exit)
        Assert ($report.exitCode -eq $exit) 'JSON and process exits differ'
        Assert ($report.tool -ceq 'check-encoding') 'Wrong tool identity'
        Assert ($report.status -ceq @('ok','findings','failed','unknown')[$ExpectedExit]) 'Unexpected JSON status'
        Assert ($report.data.input.sha256 -ceq $inputs[$File].sha256) 'Reported hash differs from raw input'
        if($ExpectedIssue){Assert ($report.issues.code -contains $ExpectedIssue) ('Missing issue '+$ExpectedIssue)}
        Assert ($report.data.input.compileCompatibility -ceq 'notVerified') 'Decode result claimed compiler compatibility'
        & $Inspect $report
        $results.Add([ordered]@{name=$Name;passed=$true;exitCode=$exit;report=$report})
    }catch{
        $results.Add([ordered]@{name=$Name;passed=$false;exitCode=$exit;error=$_.Exception.Message;raw=($raw -join "`n")})
    }
}
$pas="unit EncodingFixture;`r`ninterface`r`nimplementation`r`n// 한글 주석: 문자열 보존`r`nconst CaptionText = '한글 문자열';`r`nend.`r`n"
$plain="unit EncodingFixture;`r`ninterface`r`nimplementation`r`nend.`r`n"
New-Fixture '한글.pas' ($cp949.GetBytes($pas))
New-Fixture '한글.dfm' ($cp949.GetBytes("object EncodingForm: TForm`r`n  Caption = '한글 제목'`r`nend`r`n"))
New-Fixture 'ascii.pas' ($ascii.GetBytes($plain))
New-Fixture 'utf8.pas' ($utf8.GetBytes($pas))
New-Fixture 'utf8bom.pas' ([byte[]](@(0xEF,0xBB,0xBF)+@($utf8.GetBytes($pas))))
New-Fixture 'ambiguous.pas' ([byte[]](@($ascii.GetBytes("unit EncodingFixture;`r`ninterface`r`nimplementation`r`n// "))+@(0xC2,0xA1)+@($ascii.GetBytes("`r`nend.`r`n"))))
New-Fixture 'broken949.pas' ([byte[]](@($ascii.GetBytes('// '))+@(0x81)))
New-Fixture 'brokenutf8.pas' ([byte[]](@($ascii.GetBytes('// '))+@(0xC3,0x28)))
New-Fixture 'utf16.pas' ([byte[]]@(0xFF,0xFE,0x75,0,0x6E,0))
New-Fixture 'control.pas' ([byte[]](@($ascii.GetBytes($plain))+@(0)))
New-Fixture 'mixed.pas' ($ascii.GetBytes("unit EncodingFixture;`r`ninterface`nimplementation`r`nend.`r`n"))
New-Fixture 'no-final.pas' ($cp949.GetBytes($pas.TrimEnd("`r","`n")))
New-Fixture 'opaque.res' ([byte[]]@(0,1,0xFF,0x80,0x0D,0x0A))
New-Fixture 'binary.dfm' ([byte[]]@(0x54,0x50,0x46,0x30,0,0xFF))

Case 'default Auto remains conservative for Korean CP949' '한글.pas' Auto 3 EncodingUnconfirmed {
    param($r);Assert ($r.data.input.decodingStatus -ceq 'candidateOnly') 'Auto unexpectedly confirmed encoding'
} -DefaultEncoding
Case 'explicit CP949 comments and strings pass on Korean paths' '한글.pas' CP949 0 '' {
    param($r)
    Assert ($r.data.input.codePage -eq 949 -and $r.data.input.roundTripVerified -and $r.data.input.decodingStatus -ceq 'validatedExplicit') 'CP949 was not strictly validated'
    Assert ($r.data.input.crlf -eq 6 -and $r.data.input.lf -eq 0 -and $r.data.input.cr -eq 0 -and $r.data.input.finalNewline) 'CRLF evidence differs'
}
Case 'explicit CP949 DFM Caption is decoded without conversion' '한글.dfm' CP949 0 '' {
    param($r);Assert ($r.data.input.codePage -eq 949 -and !$r.data.input.asciiBody) 'Korean DFM not decoded'
}
Case 'ASCII remains compatible in Auto' 'ascii.pas' Auto 0 '' {param($r);Assert ($r.data.input.decodingStatus -ceq 'asciiCompatible') 'ASCII Auto changed'}
Case 'explicit ASCII is strict and round trips' 'ascii.pas' ASCII 0 '' {param($r);Assert ($r.data.input.codePage -eq 20127 -and $r.data.input.roundTripVerified) 'ASCII not validated'}
Case 'explicit UTF8 decodes but does not prove D7 compilation' 'utf8.pas' UTF8 0 '' {param($r);Assert ($r.data.input.codePage -eq 65001 -and $r.data.input.bom -ceq 'none') 'Wrong UTF8 contract'}
Case 'explicit UTF8BOM requires and records its BOM' 'utf8bom.pas' UTF8BOM 0 '' {param($r);Assert ($r.data.input.codePage -eq 65001 -and $r.data.input.bom -ceq 'UTF-8') 'Wrong UTF8BOM contract'}
Case 'Auto UTF8BOM retains prior compatibility uncertainty' 'utf8bom.pas' Auto 3 Utf8BomCompatibility
Case 'Auto preserves CP949 and UTF8 ambiguity' 'ambiguous.pas' Auto 3 EncodingUnconfirmed {
    param($r);Assert ($r.data.input.candidates.Count -eq 2 -and $r.data.input.decodingStatus -ceq 'ambiguous' -and $null -eq $r.data.input.codePage) 'Ambiguity silently resolved'
}
Case 'explicit CP949 resolves only the declared interpretation' 'ambiguous.pas' CP949 0
Case 'explicit UTF8 resolves only the declared interpretation' 'ambiguous.pas' UTF8 0
Case 'wrong UTF8 declaration on CP949 is held' '한글.pas' UTF8 3 InvalidEncodingBytes
Case 'ASCII declaration rejects non-ASCII input' '한글.pas' ASCII 3 InvalidEncodingBytes
Case 'truncated CP949 lead byte is held' 'broken949.pas' CP949 3 InvalidEncodingBytes
Case 'invalid UTF8 continuation is held' 'brokenutf8.pas' UTF8 3 InvalidEncodingBytes
Case 'UTF8 without BOM declaration rejects BOM' 'utf8bom.pas' UTF8 3 EncodingBomMismatch
Case 'UTF8BOM declaration rejects missing BOM' 'utf8.pas' UTF8BOM 3 EncodingBomMismatch
Case 'CP949 declaration rejects UTF8 BOM' 'utf8bom.pas' CP949 3 EncodingBomMismatch
Case 'ASCII declaration rejects UTF8 BOM' 'utf8bom.pas' ASCII 3 EncodingBomMismatch
Case 'Auto retains unsupported UTF16 BOM hold' 'utf16.pas' Auto 3 UnsupportedBom
Case 'explicit encoding refuses foreign BOM' 'utf16.pas' CP949 3 EncodingBomMismatch
Case 'embedded NUL remains invalid source text' 'control.pas' ASCII 3 InvalidTextOrBinary
Case 'mixed newlines are reported without normalization' 'mixed.pas' ASCII 1 MixedNewlines {param($r);Assert ($r.data.input.crlf -eq 3 -and $r.data.input.lf -eq 1) 'Mixed newline evidence lost'}
Case 'missing final newline is preserved' 'no-final.pas' CP949 0 '' {param($r);Assert (!$r.data.input.finalNewline -and $r.data.input.crlf -eq 5) 'Final newline changed'}
Case 'binary resource does not enter text decoder' 'opaque.res' CP949 0 '' {param($r);Assert ($r.data.input.format -ceq 'binaryByExtension' -and $r.data.input.decodingStatus -ceq 'notAttempted') 'Binary resource decoded'}
Case 'binary DFM remains held without conversion' 'binary.dfm' CP949 3 BinaryDfm

$inputUnchanged=$true
foreach($name in $inputs.Keys){
    $before=$inputs[$name]
    if((Get-FileHash -LiteralPath $before.path).Hash -cne $before.sha256 -or (Get-Item -LiteralPath $before.path).Length -ne $before.length){$inputUnchanged=$false}
}
$passed=@($results|Where-Object passed).Count
$failed=@($results|Where-Object {!$_.passed}).Count
if(!$inputUnchanged){$failed++}
$evidence=[ordered]@{suite='encoding';passed=$passed;failed=$failed;inputUnchanged=$inputUnchanged;cases=@($results.ToArray())}
[IO.File]::WriteAllText((Join-Path $runRoot 'results.json'),($evidence|ConvertTo-Json -Depth 20)+"`n",$utf8)
if($failed){[Console]::Error.WriteLine('Encoding evidence: '+$runRoot)}
[ordered]@{suite='encoding';passed=$passed;failed=$failed;inputUnchanged=$inputUnchanged}|ConvertTo-Json -Compress
if($failed){exit 1};exit 0
