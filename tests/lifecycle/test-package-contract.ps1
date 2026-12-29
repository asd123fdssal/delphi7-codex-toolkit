# Read-only validation of raw package/payload copies. No installation operation.
# Current plain single-line name/description headers only; this is not a YAML parser.
[CmdletBinding()]
param([string]$ToolkitRoot,[string]$EvidenceDirectory,[string]$CaseFilter)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if(!$ToolkitRoot){$ToolkitRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))}
if(!$EvidenceDirectory){$EvidenceDirectory=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Temp'}
$ToolkitRoot=[IO.Path]::GetFullPath($ToolkitRoot)
$runRoot=Join-Path ([IO.Path]::GetFullPath($EvidenceDirectory)) ('p-'+[guid]::NewGuid().ToString('N').Substring(0,8))
if($runRoot.StartsWith($ToolkitRoot.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'EvidenceMustBeOutsideToolkitRoot'}
$null=[IO.Directory]::CreateDirectory($runRoot)
$utf8=[Text.UTF8Encoding]::new($false,$true)
$modulePath=Join-Path $ToolkitRoot 'installers/codex-skills/SyntheticSkillSet.psm1'
$protected=@('package.json')+@(Get-ChildItem (Join-Path $ToolkitRoot 'installers') -Recurse -File | ForEach-Object {[IO.Path]::GetRelativePath($ToolkitRoot,$_.FullName)})
function Snapshot([string]$Root,[string[]]$Names){
    $s=[ordered]@{};foreach($name in $Names){$s[$name]=(Get-FileHash -LiteralPath (Join-Path $Root $name)).Hash};return $s
}
$moduleBefore=Snapshot $ToolkitRoot $protected
$module=Import-Module $modulePath -PassThru -Force -DisableNameChecking
$targets=& $module { @($script:Targets.Values) }
if($targets.Count -ne 17 -or @($targets|Where-Object {$_.EndsWith('/SKILL.md')}).Count -ne 12){throw 'ExpectedFixedSkillSet'}
$names=@('package.json')+@($targets|ForEach-Object {'stacks/delphi7/skills/'+$_})
$originals=[ordered]@{};foreach($name in $names){$originals[$name]=[IO.File]::ReadAllBytes((Join-Path $ToolkitRoot $name))}
$sourceBefore=Snapshot $ToolkitRoot $names
$oldFixtureRoot=& $module { $script:FixtureRoot }
# Rebind only this independent test process's module-local synthetic root.
# Native path guards and dependency pins remain unchanged; restore in finally.
& $module { $script:FixtureRoot=$args[0] } $runRoot
$results=[Collections.Generic.List[object]]::new()
$skill='stacks/delphi7/skills/delphi7/SKILL.md'
function Write-Manifest([string]$Root,$Document){
    $json=& $module { Get-V2Json $args[0] } $Document
    [IO.File]::WriteAllText((Join-Path $Root 'package.json'),$json,$utf8)
}
function Edit-Skill([string]$Root,[scriptblock]$Edit){
    $p=Join-Path $Root $skill;$text=$utf8.GetString([IO.File]::ReadAllBytes($p))
    [IO.File]::WriteAllText($p,(& $Edit $text),$utf8)
    $doc=Get-Content (Join-Path $Root 'package.json') -Raw | ConvertFrom-Json -AsHashtable
    $row=@($doc.files|Where-Object source -CEQ $skill)[0]
    $row.byteLength=[IO.File]::ReadAllBytes($p).Length;$row.sha256=(Get-FileHash $p).Hash.ToLowerInvariant()
    Write-Manifest $Root $doc
}
function Assert-PlainHeaders([string]$Root,$Document){
    $count=0
    foreach($row in $Document.files){
        if(!$row.target.EndsWith('/SKILL.md',[StringComparison]::Ordinal)){continue};$count++
        $text=$utf8.GetString([IO.File]::ReadAllBytes((Join-Path $Root $row.source)))
        $front=[regex]::Match($text,'\A---\r?\n(?<header>.*?)\r?\n---(?:\r?\n|\z)','Singleline')
        if(!$front.Success){throw 'SkillFrontmatterMissing'}
        $lines=@($front.Groups['header'].Value -split '\r?\n')
        $nameLines=@($lines|Where-Object {$_ -cmatch '^name:'})
        $descriptionLines=@($lines|Where-Object {$_ -cmatch '^description:'})
        if($nameLines.Count -ne 1 -or $nameLines[0] -cne ('name: '+$row.componentId)){throw 'PlainSkillNameInvalid'}
        if($descriptionLines.Count -ne 1 -or $descriptionLines[0] -cnotmatch '^description: \S.*$'){throw 'PlainSkillDescriptionInvalid'}
        $description=$descriptionLines[0].Substring(13)
        # Require the current prose profile. Reject YAML markers, null/bool/number
        # scalars, quoted/flow/folded forms and comments instead of interpreting them.
        if($description -cnotmatch '^\p{L}[^\r\n]*$' -or $description -match ':\s|\s#' -or $description.Trim() -match '^(null|true|false|yes|no|on|off)$'){throw 'UnsupportedSkillDescription'}
        if($lines.Count -ne 2){throw 'UnsupportedSkillFrontmatter'}
    }
    if($count -ne 12){throw 'ExpectedTwelveSkillHeaders'}
}
function Case([string]$Name,[scriptblock]$Mutate={},[string]$Expected='', [switch]$LegacyProbe){
    if($CaseFilter -and $Name -notmatch $CaseFilter){return}
    $root=Join-Path $runRoot ('c'+$results.Count)
    foreach($n in $names){$p=Join-Path $root $n;$null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p));[IO.File]::WriteAllBytes($p,$originals[$n])}
    $copy=Snapshot $root $names
    if(($copy|ConvertTo-Json -Compress) -cne ($sourceBefore|ConvertTo-Json -Compress)){throw 'RawCopyMismatch'}
    & $Mutate $root
    $before=Snapshot $root $names;$actual='';$legacy='notRun'
    if($LegacyProbe){try{& $module {Assert-SkillSetClosure $args[0]} $root;$legacy='accepted'}catch{$legacy=$_.Exception.Message}}
    try{
        $p=& $module {Read-V2Package $args[0]} $root
        & $module {Assert-SkillSetMapping $args[0]} $p.document
        $digest=& $module {Get-V2Digest $args[0]} $p.document
        if($p.sha256 -cne $digest){throw 'CanonicalPackageRequired'}
        Assert-PlainHeaders $root $p.document
    }catch{$actual=$_.Exception.Message}
    $after=Snapshot $root $names
    $unchanged=($before|ConvertTo-Json -Compress) -ceq ($after|ConvertTo-Json -Compress)
    $results.Add([ordered]@{name=$Name;expected=$Expected;actual=$actual;legacyClosure=$legacy;passed=($actual -ceq $Expected -and $unchanged -and (!$LegacyProbe -or $legacy -ceq 'accepted'));inputUnchanged=$unchanged;rawCopyVerified=$true;before=$before;after=$after})
}
$fatalError=''
try{
    Case 'exact-current-package-and-payload'
    Case 'korean-description' {param($r);Edit-Skill $r {param($s);[regex]::Replace($s,'(?m)^description: [^\r\n]*','description: 델파이 코드를 검사합니다.')}}
    Case 'single-character-description' {param($r);Edit-Skill $r {param($s);[regex]::Replace($s,'(?m)^description: [^\r\n]*','description: X')}}
    Case 'wrong-skill-name' {param($r);Edit-Skill $r {param($s);$s.Replace('name: delphi7','name: wrong')}} 'SkillNameMismatch'
    Case 'body-only-name-and-description' {param($r);Edit-Skill $r {param($s);$s -replace '\A---\r?\n','' -replace '\r?\n---\r?\n',"`n"}} 'SkillFrontmatterMissing'
    Case 'missing-header-description-body-decoy' {param($r);Edit-Skill $r {param($s);([regex]::Replace($s,'(?m)^description: [^\r\n]*\r?\n',''))+"`ndescription: body decoy`n"}} 'PlainSkillDescriptionInvalid' -LegacyProbe
    Case 'empty-header-description-body-decoy' {param($r);Edit-Skill $r {param($s);([regex]::Replace($s,'(?m)^description: [^\r\n]*','description: '))+"`ndescription: body decoy`n"}} 'PlainSkillDescriptionInvalid'
    Case 'duplicate-header-description' {param($r);Edit-Skill $r {param($s);$s.Replace('name: delphi7',"name: delphi7`ndescription: duplicate")}} 'PlainSkillDescriptionInvalid'
    Case 'duplicate-header-name' {param($r);Edit-Skill $r {param($s);$s.Replace('name: delphi7',"name: delphi7`nname: delphi7")}} 'SkillNameMismatch'
    foreach($scalar in @('null','[]','"quoted"')){
        $edit={param($s);[regex]::Replace($s,'(?m)^description: [^\r\n]*',('description: '+$scalar))}
        $mutation={param($r);Edit-Skill $r $edit}
        Case ('unsupported-description-'+$scalar) $mutation 'UnsupportedSkillDescription'
    }
    Case 'fixed-mapping-missing-reference' {param($r);$d=Get-Content (Join-Path $r 'package.json') -Raw|ConvertFrom-Json -AsHashtable;$d.files=@($d.files|Where-Object target -CNE 'delphi7/references/compatibility.md');Write-Manifest $r $d} 'SkillSetRequired'
    Case 'schema-version-mismatch' {param($r);$d=Get-Content (Join-Path $r 'package.json') -Raw|ConvertFrom-Json -AsHashtable;$d.schemaVersion=1;Write-Manifest $r $d} 'CommonSchemaInvalid:SchemaVersionConstant'
    Case 'noncanonical-json' {param($r);[IO.File]::AppendAllText((Join-Path $r 'package.json'),"`n",$utf8)} 'CanonicalPackageRequired'
    Case 'raw-payload-drift' {param($r);[IO.File]::AppendAllText((Join-Path $r $skill),"`n",$utf8)} 'PayloadFingerprintMismatch'
}catch{$fatalError=$_.Exception.Message}finally{& $module {$script:FixtureRoot=$args[0]} $oldFixtureRoot}
$fixtureRestored=(& $module {$script:FixtureRoot}) -ceq $oldFixtureRoot
$sourceAfter=Snapshot $ToolkitRoot $names;$moduleAfter=Snapshot $ToolkitRoot $protected
$sourceUnchanged=($sourceBefore|ConvertTo-Json -Compress) -ceq ($sourceAfter|ConvertTo-Json -Compress)
$moduleUnchanged=($moduleBefore|ConvertTo-Json -Compress) -ceq ($moduleAfter|ConvertTo-Json -Compress)
$failed=@($results|Where-Object {!$_.passed}).Count
if($fatalError -or !$sourceUnchanged -or !$moduleUnchanged -or !$fixtureRestored -or !$results.Count){$failed++}
$report=[ordered]@{suite='package-contract';caseFilter=$CaseFilter;fatalError=$fatalError;passed=@($results|Where-Object passed).Count;failed=$failed;inputUnchanged=$sourceUnchanged;modulesUnchanged=$moduleUnchanged;installationOperations=0;frontmatterFormat='current-plain-single-line-prose-only';fixtureRootRebound=$true;nativePathGuards=$true;fixtureRootRestored=$fixtureRestored;sourceBefore=$sourceBefore;sourceAfter=$sourceAfter;moduleBefore=$moduleBefore;moduleAfter=$moduleAfter;cases=@($results.ToArray())}
[IO.File]::WriteAllText((Join-Path $runRoot 'results.json'),($report|ConvertTo-Json -Depth 12),$utf8)
[Console]::Error.WriteLine('Package contract evidence: '+$runRoot)
[ordered]@{suite='package-contract';passed=$report.passed;failed=$failed;inputUnchanged=$sourceUnchanged;modulesUnchanged=$moduleUnchanged}|ConvertTo-Json -Compress
if($failed){exit 1};exit 0
