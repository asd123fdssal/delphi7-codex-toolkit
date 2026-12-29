# Direct, read-only closure calls in the real module. No installation operation.
[CmdletBinding()]
param([string]$ToolkitRoot,[string]$EvidenceDirectory,[string]$CaseFilter)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if(!$ToolkitRoot){$ToolkitRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))}
if(!$EvidenceDirectory){$EvidenceDirectory=Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)) 'Temp'}
$ToolkitRoot=[IO.Path]::GetFullPath($ToolkitRoot)
$runRoot=Join-Path ([IO.Path]::GetFullPath($EvidenceDirectory)) ('toolkit-closure-'+[guid]::NewGuid().ToString('N'))
if($runRoot.StartsWith($ToolkitRoot.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'EvidenceMustBeOutsideToolkitRoot'}
$null=[IO.Directory]::CreateDirectory($runRoot)
$modulePath=Join-Path $ToolkitRoot 'installers/codex-skills/SyntheticSkillSet.psm1'
$moduleSha256=(Get-FileHash -LiteralPath $modulePath).Hash
$module=Import-Module $modulePath -PassThru -Force -DisableNameChecking
$targets=& $module { $script:Targets }
$utf8=[Text.UTF8Encoding]::new($false,$true)
if($targets.Count -ne 17 -or @($targets.Values|Where-Object {$_.EndsWith('/SKILL.md')}).Count -ne 12){throw 'ExpectedSeventeenMappedFiles'}
$originals=[ordered]@{}
foreach($target in $targets.Values){$originals[$target]=[IO.File]::ReadAllBytes((Join-Path $ToolkitRoot ('stacks/delphi7/skills/'+$target)))}
$results=[Collections.Generic.List[object]]::new()
$prefixPreserved=$true
function Append-Text([string]$Package,[string]$Target,[string]$Text){
    $path=Join-Path $Package ('stacks/delphi7/skills/'+$Target)
    [IO.File]::WriteAllBytes($path,[byte[]](@([IO.File]::ReadAllBytes($path))+@($utf8.GetBytes($Text))))
}
function Case([string]$Name,[scriptblock]$Mutate={},[string]$Expected=''){
    if($CaseFilter -and $Name -notmatch $CaseFilter){return}
    $package=Join-Path $runRoot ('case-'+($results.Count+1))
    foreach($target in $originals.Keys){
        $path=Join-Path $package ('stacks/delphi7/skills/'+$target)
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
        [IO.File]::WriteAllBytes($path,$originals[$target])
    }
    & $Mutate $package
    $before=[ordered]@{}
    foreach($target in $originals.Keys){
        $path=Join-Path $package ('stacks/delphi7/skills/'+$target)
        if(Test-Path -LiteralPath $path){
            $bytes=[IO.File]::ReadAllBytes($path)
            $before[$target]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
            if($bytes.Length -lt $originals[$target].Length -or [Convert]::ToBase64String($bytes,0,$originals[$target].Length) -cne [Convert]::ToBase64String($originals[$target])){$script:prefixPreserved=$false}
        }
    }
    $actual='';$exceptionType=''
    try{& $module { Assert-SkillSetClosure $args[0] } $package}catch{
        $actual=$_.Exception.Message;$e=$_.Exception
        while($e.InnerException){$e=$e.InnerException};$exceptionType=$e.GetType().Name
    }
    $unchanged=$true
    foreach($target in $originals.Keys){
        $path=Join-Path $package ('stacks/delphi7/skills/'+$target)
        if($before.Contains($target)){
            if(!(Test-Path -LiteralPath $path) -or (Get-FileHash -LiteralPath $path).Hash -cne $before[$target]){$unchanged=$false}
        }elseif(Test-Path -LiteralPath $path){$unchanged=$false}
    }
    $passed=if($Expected -ceq 'FileNotFoundException'){$exceptionType -ceq $Expected}else{$actual -ceq $Expected}
    $results.Add([ordered]@{name=$Name;passed=($passed -and $unchanged);expected=$Expected;actual=$actual;exceptionType=$exceptionType;inputUnchanged=$unchanged})
}
Case 'exact current payload closes without writes'
Case 'cross-skill reference and real heading' {
    param($p)
    Append-Text $p 'delphi7/references/compatibility.md' "`n## Closure target`n"
    Append-Text $p 'delphi7-memory/SKILL.md' "`n[Example](../delphi7/references/compatibility.md#closure-target)`n"
}
Case 'reference self anchor resolves' {
    param($p);Append-Text $p 'delphi7/references/compatibility.md' "`n## Closure self`n[Self](#closure-self)`n"
}
Case 'https hyperlink remains allowed' {
    param($p);Append-Text $p 'delphi7-memory/SKILL.md' "`n[API](https://learn.microsoft.com/en-us/windows/win32/)`n"
}
$badLinks=[ordered]@{
    'unknown mapped file'='references/not-mapped.md'
    'parent traversal'='../../outside.md'
    'absolute path'='C:/outside.md'
    'encoded separator'='..%2fdelphi7/references/compatibility.md'
    'backslash separator'='..\delphi7\references\compatibility.md'
    'unsupported protocol'='file:///C:/outside.md'
    'insecure protocol'='http://example.invalid/'
}
foreach($name in $badLinks.Keys){
    $link=$badLinks[$name]
    $mutation={param($p);Append-Text $p 'delphi7-memory/SKILL.md' ("`n[Denied]("+$link+")`n")}.GetNewClosure()
    $expected=if($name -ceq 'unknown mapped file'){'UnclosedReference'}else{'UnsupportedLocalLink'}
    Case $name $mutation $expected
}
Case 'missing anchor is not silently ignored' {
    param($p);Append-Text $p 'delphi7-memory/SKILL.md' "`n[Absent](../delphi7/references/compatibility.md#closure-absent-heading)`n"
} 'UnclosedReferenceAnchor'
Case 'missing mapped reference is rejected' {
    param($p)
    $path=Join-Path $p 'stacks/delphi7/skills/delphi7/references/compatibility.md'
    if(![IO.Path]::GetFullPath($path).StartsWith($runRoot+'\',[StringComparison]::Ordinal)){throw 'OutsideSyntheticRoot'}
    Remove-Item -LiteralPath $path
} 'FileNotFoundException'
Case 'fenced code is not a real heading' {
    param($p)
    Append-Text $p 'delphi7/references/compatibility.md' ("`n"+'```text'+"`n## Closure code only`n"+'```'+"`n")
    Append-Text $p 'delphi7-memory/SKILL.md' "`n[Absent](../delphi7/references/compatibility.md#closure-code-only)`n"
} 'UnclosedReferenceAnchor'
Case 'tilde fenced code is not a real heading' {
    param($p)
    Append-Text $p 'delphi7/references/compatibility.md' "`n~~~text`n## Closure tilde only`n~~~`n"
    Append-Text $p 'delphi7-memory/SKILL.md' "`n[Absent](../delphi7/references/compatibility.md#closure-tilde-only)`n"
} 'UnclosedReferenceAnchor'
Case 'short closing fence does not end a longer fence' {
    param($p)
    Append-Text $p 'delphi7/references/compatibility.md' ("`n"+'````text'+"`n"+'```'+"`n## Closure still code`n"+'````'+"`n")
    Append-Text $p 'delphi7-memory/SKILL.md' "`n[Absent](../delphi7/references/compatibility.md#closure-still-code)`n"
} 'UnclosedReferenceAnchor'
$sourceUnchanged=$true
foreach($target in $originals.Keys){
    $path=Join-Path $ToolkitRoot ('stacks/delphi7/skills/'+$target)
    if([Convert]::ToBase64String([IO.File]::ReadAllBytes($path)) -cne [Convert]::ToBase64String($originals[$target])){$sourceUnchanged=$false}
}
$passed=@($results|Where-Object passed).Count;$failed=@($results|Where-Object {!$_.passed}).Count
if(!$results.Count){$failed++}
$inputUnchanged=$sourceUnchanged -and @($results|Where-Object {!$_.inputUnchanged}).Count -eq 0
if(!$inputUnchanged -or !$prefixPreserved){$failed++}
$moduleUnchanged=$moduleSha256 -ceq (Get-FileHash -LiteralPath $modulePath).Hash
if(!$moduleUnchanged){$failed++}
$report=[ordered]@{suite='skill-closure';caseFilter=$CaseFilter;actualModuleImported=$true;pathObserverMocked=$false;installationOperations=0;passed=$passed;failed=$failed;inputUnchanged=$inputUnchanged;originalPrefixPreserved=$prefixPreserved;moduleUnchanged=$moduleUnchanged;moduleSha256=$moduleSha256;cases=@($results.ToArray())}
[IO.File]::WriteAllText((Join-Path $runRoot 'results.json'),($report|ConvertTo-Json -Depth 10),$utf8)
[Console]::Error.WriteLine('Skill closure evidence: '+$runRoot)
[ordered]@{suite='skill-closure';passed=$passed;failed=$failed;inputUnchanged=$inputUnchanged}|ConvertTo-Json -Compress
if($failed){exit 1};exit 0
