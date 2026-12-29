# IR-1 v2 helpers. Verify the read-only v1 file fingerprint before reusing its helper functions.
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$v1Path=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../candidate/lifecycle.ps1'))
if ((Get-FileHash -LiteralPath $v1Path -Algorithm SHA256).Hash -cne 'B3986FE0983E6D0A2135E2A80ADEF3F4718FF296FB64FBA637B9B74DFEC91579') { throw 'V1HelperFingerprintMismatch' }
. $v1Path
$script:V2Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$script:FixtureRoot=Join-Path $script:V2Root 'tests\runtime'
$script:V2Skills=@('delphi7','delphi7-encoding','delphi7-build','delphi7-legacy','delphi7-vcl','delphi7-win32','delphi7-memory','delphi7-database','delphi7-threading','delphi7-debugging','delphi7-testing','delphi7-review')
$script:V2Support=@('support:static-checks','support:references','support:common','support:config')
function Get-V2Hash([byte[]]$Bytes) { (Get-LcHash $Bytes).ToLowerInvariant() }
function ConvertTo-V2Hash([string]$Hash) {
    if ($Hash -cnotmatch '\A[0-9a-fA-F]{64}\z') { throw 'InvalidSha256' }
    [Convert]::ToHexString([Convert]::FromHexString($Hash)).ToLowerInvariant()
}
function Test-V2Hash([string]$Left,[string]$Right) {
    $a=[Convert]::FromHexString((ConvertTo-V2Hash $Left)); $b=[Convert]::FromHexString((ConvertTo-V2Hash $Right))
    for($i=0;$i -lt 32;$i++){if($a[$i] -ne $b[$i]){return $false}}; return $true
}
function Get-V2Json($Value) {
    (ConvertTo-Json -InputObject $Value -Depth 60 -WarningAction Stop).Replace("`r`n","`n").TrimEnd("`r","`n")+"`n"
}
function Get-V2Digest($Value) { Get-V2Hash $script:Utf8.GetBytes((Get-V2Json $Value)) }
function Get-V2File([string]$Path) {
    if($Path.Length -gt 248){throw 'PathLengthUnsupported'}
    $value=Get-LcFile $Path
    if($value){[ordered]@{sha256=ConvertTo-V2Hash $value.sha256;byteLength=$value.bytes}}
}
function Assert-V2JsonKeys($Element) {
    if($Element.ValueKind -eq [Text.Json.JsonValueKind]::Object){
        $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach($p in $Element.EnumerateObject()){if(!$keys.Add($p.Name)){throw 'DuplicateJsonProperty'}; Assert-V2JsonKeys $p.Value}
    } elseif($Element.ValueKind -eq [Text.Json.JsonValueKind]::Array){foreach($v in $Element.EnumerateArray()){Assert-V2JsonKeys $v}}
}
function Read-V2Json([string]$Path) {
    $file=Get-V2File $Path
    if(!$file -or $file.byteLength -gt 4MB){throw 'JsonMissingOrTooLarge'}
    $raw=[IO.File]::ReadAllBytes($Path)
    $text=$script:Utf8.GetString($raw)
    $document=[Text.Json.JsonDocument]::Parse($text)
    try {Assert-V2JsonKeys $document.RootElement} finally {$document.Dispose()}
    ConvertFrom-Json -InputObject $text -AsHashtable
}
function Assert-V2Fields($Value,[string[]]$Names) {
    if($Value -isnot [Collections.IDictionary] -or $Value.Count -ne $Names.Count){throw 'SchemaFieldsMismatch'}
    foreach($name in $Names){if($name -cnotin @($Value.Keys)){throw 'SchemaFieldsMismatch'}}
}
function Write-V2NewJson([string]$Path,$Value) { Write-LcNew $Path $script:Utf8.GetBytes((Get-V2Json $Value)) }
function Get-V2Sorted([string[]]$Names) { [Array]::Sort($Names,[StringComparer]::Ordinal); return $Names }
function Assert-V2DistinctPaths([string[]]$Paths) {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach($path in $Paths){
        foreach($previous in $seen){if($path.StartsWith($previous+'/',[StringComparison]::OrdinalIgnoreCase) -or $previous.StartsWith($path+'/',[StringComparison]::OrdinalIgnoreCase)){throw 'FileDirectoryCollision'}}
        if(!$seen.Add($path)){throw 'DuplicateOrCaseCollision'}
    }
}
function Assert-V2Relative([string]$Path) {
    if(!$Path -or $Path.Contains('\') -or $Path.StartsWith('/')){throw 'InvalidRelativePath'}
    foreach($part in $Path.Split('/')){Assert-LcPart $part}
}
function Assert-V2Mapping($Row) {
    Assert-V2Relative $Row.source; Assert-V2Relative $Row.target
    if($Row.targetRoot -ceq 'skills'){
        if($Row.componentId -cnotin $script:V2Skills -or $Row.source -cne ('stacks/delphi7/skills/'+$Row.target) -or !$Row.target.StartsWith($Row.componentId+'/',[StringComparison]::Ordinal)){throw 'SkillMappingMismatch'}
        $tail=$Row.target.Substring($Row.componentId.Length+1)
        if($tail -cne 'SKILL.md' -and !$tail.StartsWith('references/',[StringComparison]::Ordinal)){throw 'SkillPayloadDenied'}
    } elseif($Row.targetRoot -ceq 'support'){
        if($Row.componentId -cnotin $script:V2Support -or $Row.target -cne $Row.source){throw 'SupportMappingMismatch'}
        $pattern=switch -CaseSensitive ($Row.componentId){
            'support:static-checks' {'\Astacks/delphi7/scripts/[a-z-]+\.ps1\z'}
            'support:references' {'\Astacks/delphi7/references/[^/]+\.md\z'}
            'support:common' {'\Acommon/(scripts|templates)/[^/]+\.(ps1|md|json)\z'}
            'support:config' {'\Astacks/delphi7/config/[^/]+\.(md|json)\z'}
        }
        if($Row.source -cnotmatch $pattern){throw 'SupportSourceDenied'}
    } else {throw 'InvalidTargetRoot'}
}
# Interpret raw number tokens as decimal digits, never through Double.
function ConvertFrom-V2JsonInteger($Element,[string]$Field) {
    if($Element.ValueKind -ne [Text.Json.JsonValueKind]::Number){throw ('CommonSchemaInvalid:IntegerType:'+$Field)}
    $token=$Element.GetRawText()
    if($token.Length -gt 128){throw ('ToolUnsupported:NumericTokenLength:'+$Field)}
    $match=[regex]::Match($token,'\A(?<negative>-?)(?<whole>0|[1-9][0-9]*)(?:\.(?<fraction>[0-9]+))?(?:[eE](?<exponent>[+-]?[0-9]+))?\z')
    if(!$match.Success){throw ('CommonSchemaInvalid:JsonNumber:'+$Field)}
    $exponent=0
    if($match.Groups['exponent'].Success -and (![int]::TryParse($match.Groups['exponent'].Value,[ref]$exponent) -or $exponent -lt -4096 -or $exponent -gt 4096)){throw ('ToolUnsupported:NumericExponent:'+$Field)}
    $digits=($match.Groups['whole'].Value+$match.Groups['fraction'].Value).TrimStart('0')
    if(!$digits){$digits='0'}
    $scale=$exponent-$match.Groups['fraction'].Length
    if($digits -cne '0'){
        if($scale -lt 0){
            $cut=-$scale
            if($cut -ge $digits.Length -or $digits.Substring($digits.Length-$cut) -match '[1-9]'){throw ('CommonSchemaInvalid:IntegerRequired:'+$Field)}
            $digits=$digits.Substring(0,$digits.Length-$cut)
        }
        if($match.Groups['negative'].Value -ceq '-'){throw ('CommonSchemaInvalid:NonNegativeRequired:'+$Field)}
        if($Field -ceq 'schemaVersion' -and ($scale -gt 0 -or $digits -cne '2')){throw 'CommonSchemaInvalid:SchemaVersionConstant'}
        if($scale -gt 0){
            if($digits.Length+$scale -gt 19){throw ('ToolUnsupported:IntegerRange:'+$Field)}
            $digits+='0'*$scale
        }
    }
    if($Field -ceq 'schemaVersion' -and $digits -cne '2'){throw 'CommonSchemaInvalid:SchemaVersionConstant'}
    if($digits.Length -gt 19 -or ($digits.Length -eq 19 -and [StringComparer]::Ordinal.Compare($digits,'9223372036854775807') -gt 0)){throw ('ToolUnsupported:IntegerRange:'+$Field)}
    [long]::Parse($digits,[Globalization.CultureInfo]::InvariantCulture)
}
function ConvertTo-V2Integer($Value,[string]$Field) {
    if($Value -is [double] -or $Value -is [single] -or $Value -is [decimal]){throw ('ToolUnsupported:RawJsonNumberRequired:'+$Field)}
    if($Value -isnot [int] -and $Value -isnot [long]){throw ('CommonSchemaInvalid:IntegerType:'+$Field)}
    if($Value -lt 0){throw ('CommonSchemaInvalid:NonNegativeRequired:'+$Field)}
    [long]$Value
}
function ConvertFrom-V2PackageJson([string]$Text) {
    $document=[Text.Json.JsonDocument]::Parse($Text)
    try {
        $root=$document.RootElement;Assert-V2JsonKeys $root
        if($root.ValueKind -ne [Text.Json.JsonValueKind]::Object){throw 'SchemaFieldsMismatch'}
        foreach($name in @('contractId','packageId','packageVersion','stack')){
            if($root.GetProperty($name).ValueKind -ne [Text.Json.JsonValueKind]::String){throw ('CommonSchemaInvalid:PackageStringType:'+$name)}
        }
        $version=ConvertFrom-V2JsonInteger ($root.GetProperty('schemaVersion')) 'schemaVersion'
        $rows=$root.GetProperty('files')
        if($rows.ValueKind -ne [Text.Json.JsonValueKind]::Array){throw 'PackageFilesInvalid'}
        $lengths=@(foreach($row in $rows.EnumerateArray()){ConvertFrom-V2JsonInteger ($row.GetProperty('byteLength')) 'byteLength'})
        $value=ConvertFrom-Json -InputObject $Text -AsHashtable
        $value.schemaVersion=$version
        for($i=0;$i -lt $lengths.Count;$i++){$value.files[$i].byteLength=$lengths[$i]}
        ConvertTo-V2Package $value
    } finally {$document.Dispose()}
}
function ConvertTo-V2Package($Value) {
    Assert-V2Fields $Value @('schemaVersion','contractId','packageId','packageVersion','stack','files')
    foreach($name in @('contractId','packageId','packageVersion','stack')){if($Value[$name] -isnot [string]){throw ('CommonSchemaInvalid:PackageStringType:'+$name)}}
    $schemaVersion=ConvertTo-V2Integer $Value.schemaVersion 'schemaVersion'
    if($schemaVersion -ne 2){throw 'LegacyOrUnsupportedPackage'}
    if($Value.contractId -cne 'IR-1' -or $Value.packageId -cne 'codex-development-toolkit' -or $Value.stack -cne 'delphi7' -or $Value.packageVersion -cnotmatch '\A(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?\z'){throw 'PackageIdentityMismatch'}
    if($Value.files -isnot [array] -or !$Value.files.Count -or $Value.files.Count -gt 4096){throw 'PackageFilesInvalid'}
    $map=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach($row in $Value.files){
        Assert-V2Fields $row @('source','targetRoot','target','componentId','byteLength','sha256')
        foreach($name in 'source','targetRoot','target','componentId','sha256'){if($row[$name] -isnot [string]){throw 'PackageFieldType'}}
        $byteLength=ConvertTo-V2Integer $row.byteLength 'byteLength'
        Assert-V2Mapping $row
        if($map.ContainsKey($row.source)){throw 'DuplicateSource'}
        $map.Add($row.source,[ordered]@{source=$row.source;targetRoot=$row.targetRoot;target=$row.target;componentId=$row.componentId;byteLength=$byteLength;sha256=ConvertTo-V2Hash $row.sha256})
    }
    Assert-V2DistinctPaths @($map.Keys)
    Assert-V2DistinctPaths @($map.Values | ForEach-Object {$_.targetRoot+'/'+$_.target})
    foreach($skill in $script:V2Skills){
        $rows=@($map.Values | Where-Object componentId -CEQ $skill)
        if($rows.Count -and @($rows | Where-Object target -CEQ ($skill+'/SKILL.md')).Count -ne 1){throw 'SkillEntryMissing'}
    }
    [ordered]@{schemaVersion=2;contractId='IR-1';packageId='codex-development-toolkit';packageVersion=$Value.packageVersion;stack='delphi7';files=@(foreach($key in (Get-V2Sorted @($map.Keys))){$map[$key]})}
}
function Get-V2ModuleRegistry {
    $path=[IO.Path]::GetFullPath((Join-Path $script:V2Root '../v2/module-dependencies.json'))
    if (!(Test-V2Hash (Get-V2File $path).sha256 '4a95a525f79f1284bb3906ffbdb9722ce86062d8ecc840f49c230723557217b1')) { throw 'RegistryFingerprintMismatch' }
    Read-V2Json $path
}
function Read-V2Package([string]$PackageRoot) {
    $PackageRoot=Resolve-LcRoot $PackageRoot
    $path=Join-LcPath $PackageRoot 'package.json';$before=Get-V2File $path
    if(!$before -or $before.byteLength -gt 4MB){throw 'JsonMissingOrTooLarge'}
    $rawBytes=[IO.File]::ReadAllBytes($path);$rawHash=Get-V2Hash $rawBytes
    if(!(Test-V2Hash $before.sha256 $rawHash)){throw 'PackageChangedDuringRead'}
    $p=ConvertFrom-V2PackageJson ($script:Utf8.GetString($rawBytes))
    foreach($row in $p.files){
        $source=Join-LcPath $PackageRoot $row.source; $actual=Get-V2File $source
        if(!$actual -or $actual.byteLength -ne $row.byteLength -or !(Test-V2Hash $actual.sha256 $row.sha256)){throw 'PayloadFingerprintMismatch'}
        if($row.targetRoot -ceq 'skills' -and $row.target.EndsWith('/SKILL.md',[StringComparison]::Ordinal)){
            $body=$script:Utf8.GetString([IO.File]::ReadAllBytes($source))
            $front=[regex]::Match($body,'\A---\r?\n(?<front>.*?)\r?\n---(?:\r?\n|\z)',[Text.RegularExpressions.RegexOptions]::Singleline)
            if(!$front.Success){throw 'SkillFrontmatterMissing'}
            $names=[regex]::Matches($front.Groups['front'].Value,'(?m)^name: ([a-z0-9-]+)\r?$')
            if($names.Count -ne 1 -or $names[0].Groups[1].Value -cne $row.componentId){throw 'SkillNameMismatch'}
        }
    }
    $static=@($p.files | Where-Object componentId -CEQ 'support:static-checks')
    if($static.Count){
        $registry=Get-V2ModuleRegistry
        if($static.Count -ne $registry.files.Count){throw 'StaticDependencyClosureMismatch'}
        foreach($required in $registry.files){
            $match=@($static | Where-Object source -CEQ $required.source)
            if($match.Count -ne 1 -or !(Test-V2Hash $match[0].sha256 $required.sha256)){throw 'StaticDependencyFingerprintMismatch'}
        }
    }
    if(!(Test-V2Hash (Get-V2File $path).sha256 $rawHash)){throw 'PackageChangedDuringRead'}
    [ordered]@{root=$PackageRoot;sha256=$rawHash;document=$p}
}
function Get-V2Target([string]$Root,[string]$Version,$Row) {
    Assert-V2Mapping $Row
    $base=if($Row.targetRoot -ceq 'skills'){Join-LcPath $Root '.agents/skills'}else{Join-LcPath $Root ('.codex-dev-toolkit/payload/codex-development-toolkit/'+$Version)}
    $target=Join-LcPath $base $Row.target
    if($target.Length -gt 248 -or ([IO.Path]::GetDirectoryName($target).Length+15) -gt 248){throw 'PathLengthUnsupported'}
    return $target
}
function Get-V2Evidence([string]$Path) {
    $file=Get-V2File $Path
    if(!$file){return $null}
    $item=Get-Item -LiteralPath $Path -Force
    $owner=$null; $dacl=$null; $security='unavailable'
    try {
        $acl=Get-Acl -LiteralPath $Path
        $owner=$acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
        $dacl=$acl.GetSecurityDescriptorSddlForm([Security.AccessControl.AccessControlSections]::Access)
        $security='observed'
    } catch { $security='unavailable' }
    [ordered]@{sha256=$file.sha256;byteLength=$file.byteLength;fileId=$null;fileIdStatus='unavailable';metadata=[ordered]@{attributes=[int]$item.Attributes;creationTimeUtc=$item.CreationTimeUtc.ToString('o');lastWriteTimeUtc=$item.LastWriteTimeUtc.ToString('o');ownerSid=$owner;dacl=$dacl;securityStatus=$security;saclStatus='notInspected';preservation='unproven'}}
}
function Test-V2Evidence($Expected,$Actual) {
    if(!$Expected -or !$Actual){return (!$Expected -and !$Actual)}
    (Test-V2Hash $Expected.sha256 $Actual.sha256) -and $Expected.byteLength -eq $Actual.byteLength -and (Get-V2Digest $Expected.metadata) -ceq (Get-V2Digest $Actual.metadata)
}
function Get-V2ParentSecurity([string]$Target) {
    $parent=[IO.Path]::GetDirectoryName($Target)
    while(!(Test-Path -LiteralPath $parent)){$parent=[IO.Path]::GetDirectoryName($parent)}
    Assert-LcPath $parent -Required
    try {
        $acl=Get-Acl -LiteralPath $parent
        [ordered]@{path=$parent;status='observed';ownerSid=$acl.GetOwner([Security.Principal.SecurityIdentifier]).Value;dacl=$acl.GetSecurityDescriptorSddlForm([Security.AccessControl.AccessControlSections]::Access);newFilePolicy='defaultParentInheritance'}
    } catch {[ordered]@{path=$parent;status='unavailable';ownerSid=$null;dacl=$null;newFilePolicy='blocked'}}
}
function Assert-V2ParentSecurity($Expected) {
    Assert-LcPath $Expected.path -Required
    $probe=Join-LcPath $Expected.path 'permission-probe-not-created'
    $actual=Get-V2ParentSecurity $probe
    if($Expected.status -cne 'observed' -or (Get-V2Digest $Expected) -cne (Get-V2Digest $actual)){throw 'ParentSecurityChangedOrUnavailable'}
}
