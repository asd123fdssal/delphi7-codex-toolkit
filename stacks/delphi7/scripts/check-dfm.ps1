param([string]$Root,[string]$Path,[switch]$Json,
    [ValidateSet('Auto','CP949','UTF8','UTF8BOM','ASCII',IgnoreCase=$false)][string]$Encoding='Auto')
$unexpected=$args
. "$PSScriptRoot/common.ps1"
. "$PSScriptRoot/source.ps1"

# Locate opaque values without interpreting collection entries or image payloads.
function Read-DfmValue([string[]]$Lines,[int]$Index,[string]$Value) {
    $delimiters=[Collections.Generic.List[char]]::new()
    $pairs=@{')'='(';'}'='{';'>'='<';']'='['}
    $opaque=$false;$text=$Value;$sawValue=$false
    while($true){
        $quoted=$false
        for($p=0;$p -lt $text.Length;$p++){
            $c=$text[$p]
            if($quoted){
                if($c -eq "'"){
                    if($p+1 -lt $text.Length -and $text[$p+1] -eq "'"){$p++}else{$quoted=$false}
                }
                continue
            }
            if(![char]::IsWhiteSpace($c)){$sawValue=$true}
            if($c -eq "'"){$quoted=$true;continue}
            if($c -in [char[]]'(<{['){$delimiters.Add($c);$opaque=$true;continue}
            if($pairs.ContainsKey([string]$c)){
                if(!$delimiters.Count -or $delimiters[$delimiters.Count-1] -cne $pairs[[string]$c]){
                    return @{valid=$false;last=$Index;opaque=$opaque}
                }
                $delimiters.RemoveAt($delimiters.Count-1)
            }
        }
        if($quoted){return @{valid=$false;last=$Index;opaque=$opaque}}
        $needsNext=$delimiters.Count -gt 0 -or !$sawValue -or $text.TrimEnd().EndsWith('+')
        if(!$needsNext -and $Index+1 -lt $Lines.Count){
            $needsNext=$Lines[$Index+1].TrimStart() -match "^(?:\+\s*)?(?:'|#[0-9$])"
        }
        if(!$needsNext){return @{valid=$true;last=$Index;opaque=$opaque}}
        if(!$delimiters.Count -and $Index+1 -lt $Lines.Count){
            $next=$Lines[$Index+1].TrimStart()
            if((!$sawValue -and $next -match '^(?:(?:object|inherited|inline)\s+|end\b|[\w.]+\s*=)') -or
                ($text.TrimEnd().EndsWith('+') -and $next -notmatch "^(?:'|#[0-9$])")){
                return @{valid=$false;last=$Index;opaque=$opaque}
            }
        }
        $Index++
        if($Index -ge $Lines.Count){return @{valid=$false;last=$Lines.Count-1;opaque=$opaque}}
        $text=$Lines[$Index]
    }
}
function Get-DfmVisibility([string]$Body,[int]$Index) {
    $sections=[regex]::Matches($Body.Substring(0,$Index),'(?i)\b(private|protected|public|published|automated)\b')
    if($sections.Count){return $sections[$sections.Count-1].Value.ToLowerInvariant()}
    return 'published'
}
function Get-DfmSignature([string]$Parameters,[bool]$NormalizeSystemObject=$false) {
    $result=[Collections.Generic.List[string]]::new()
    $body=$Parameters.Trim().TrimStart('(').TrimEnd(')')
    if(!$body){return ''}
    foreach($part in $body.Split(';')){
        if($part -notmatch '^\s*(?:(var|const|out)\s+)?([\w,\s]+)\s*:\s*([\w.]+)\s*$'){return '?'}
        $modifier=[string]$Matches[1];$names=$Matches[2];$type=$Matches[3].ToLowerInvariant()
        # System is a unit qualifier in D7, not a later dotted unit namespace.
        # Do not erase arbitrary qualifiers or a locally shadowed TObject name.
        if($NormalizeSystemObject -and $type -ceq 'system.tobject'){$type='tobject'}
        foreach($name in $names.Split(',')){$result.Add(($modifier.ToLowerInvariant()+':'+$type))}
    }
    return $result -join ';'
}

Invoke-Check check-dfm {
    $data.scope='Static DFM structure and local PAS declarations only. Opaque payloads, RTTI, external ancestors, third-party event types and actual form loading are unverified.'
    $dfm=Resolve-Child $Path
    if($dfm -notmatch '\.dfm$'){throw 'ExpectedDfm'}
    $src=Read-Source $dfm -Encoding $Encoding
    $data.input=$src.info
    if(!$src.text){return}
    $lines=$src.text -split '\r\n|\n|\r'
    $stack=[Collections.Generic.List[int]]::new()
    $objects=[Collections.Generic.List[object]]::new()
    $events=[Collections.Generic.List[object]]::new()
    $skipped=[Collections.Generic.List[object]]::new()
    $names=@{};$partial=$false
    for($i=0;$i -lt $lines.Count;$i++){
        $s=$lines[$i];$line=$i+1
        if(!$s.Trim()){continue}
        if($s -match '^\s*(object|inherited|inline)\s+([A-Za-z_]\w*)\s*:\s*([A-Za-z_][\w.]*)(?:\s*\[\d+\])?\s*$'){
            $kind=$Matches[1].ToLowerInvariant();$name=$Matches[2];$type=$Matches[3]
            if(!$stack.Count -and $objects.Count){Add-Issue MultipleRoots unknown $src.info.file $line;$partial=$true;break}
            $parent=if($stack.Count){$stack[$stack.Count-1]}else{-1}
            $owner=if($parent -lt 0){-1}elseif($objects[$parent].kind -ceq 'inline'){$parent}else{[Math]::Max(0,$objects[$parent].owner)}
            $key=[string]$owner+'|'+$name
            if($names.ContainsKey($key)){Add-Issue DuplicateComponentName findings $src.info.file $line}else{$names[$key]=$true}
            $objects.Add(@{name=$name;class=$type;kind=$kind;line=$line;owner=$owner;parent=$parent})
            $stack.Add($objects.Count-1)
            if($kind -ne 'object'){Add-Issue InheritanceOrFrame unknown $src.info.file $line}
        }elseif(!$stack.Count){Add-Issue InvalidDfm unknown $src.info.file $line;$partial=$true;break}
        elseif($s -match '^\s*end\s*$'){$stack.RemoveAt($stack.Count-1)}
        elseif($s -match '^\s*([A-Za-z_][\w.]*)\s*=\s*(.*?)\s*$'){
            $property=$Matches[1];$value=$Matches[2];$component=$stack[$stack.Count-1]
            $boundary=Read-DfmValue $lines $i $value
            if(!$boundary.valid){Add-Issue ComplexDfm unknown $src.info.file $line;$partial=$true;break}
            if($boundary.opaque -or $boundary.last -gt $i){$skipped.Add(@{property=$property;line=$line;lastLine=$boundary.last+1})}
            if($property -match '^On\w+$'){
                if($value -match '^[A-Za-z_]\w*$' -and $boundary.last -eq $i){
                    if($value -ine 'nil'){$events.Add(@{name=$value;property=$property;line=$line;component=$component})}
                }else{Add-Issue EventValueUnconfirmed unknown $src.info.file $line}
            }
            $i=$boundary.last
        }else{Add-Issue ComplexDfm unknown $src.info.file $line;$partial=$true;break}
    }
    if($stack.Count -or !$objects.Count){Add-Issue InvalidDfm unknown $src.info.file;$partial=$true}
    $data.components=[Math]::Max(0,$objects.Count-1);$data.events=$events.Count
    $data.analysis=if($partial){'partial'}else{'complete'};$data.skippedProperties=$skipped.ToArray()
    if(!$objects.Count){return}
    $unit=Resolve-Child ([IO.Path]::ChangeExtension($dfm,'pas')) -Optional
    if(!$unit){Add-Issue MissingPas findings $src.info.file;return}
    $pas=Read-Pascal $unit -Encoding $Encoding
    if(!$pas){return}
    $data.unit=$pas.info
    $resourceMatched=$false
    foreach($directive in $pas.state.directives){
        if($directive -match "^R\s+(?:'([^']+)'|(\S+))\s*$"){
            $resource=if($Matches[1]){$Matches[1]}else{$Matches[2]}
            if($resource -ieq '*.dfm'){$resourceMatched=$true;break}
            if($resource -notmatch '[*?]'){
                $resourcePath=[IO.Path]::GetFullPath([IO.Path]::Combine([IO.Path]::GetDirectoryName($unit),$resource))
                if($resourcePath -ieq $dfm){$resourceMatched=$true;break}
            }
        }
    }
    if(!$resourceMatched){Add-Issue ResourceLinkUnconfirmed unknown $pas.info.file}
    $class=$objects[0].class;$escaped=[regex]::Escape($class)
    $decl=[regex]::Match($pas.mask,"(?is)\b$escaped\s*=\s*class\s*\(\s*([\w.]+)(?:\s*,\s*[\w.]+)*\s*\)(.*?)\bend\s*;")
    if(!$decl.Success){
        $classKind=if($pas.state.conditional){'unknown'}else{'findings'}
        Add-Issue MissingFormClass $classKind $pas.info.file;return
    }
    $ancestor=$decl.Groups[1].Value;$body=$decl.Groups[2].Value
    # Aliases also redefine familiar VCL names. A declaration-name inventory is
    # conservative: it does not resolve aliases or authenticate imported units.
    $localDeclarations=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach($local in [regex]::Matches($pas.mask,'(?i)\b([A-Za-z_]\w*)\s*=(?!=)')){$null=$localDeclarations.Add($local.Groups[1].Value)}
    $ancestors=@{}
    foreach($typeDecl in [regex]::Matches($pas.mask,'(?i)\b(\w+)\s*=\s*class\s*\(\s*([\w.]+)')){$ancestors[$typeDecl.Groups[1].Value]=$typeDecl.Groups[2].Value.Split('.')[-1]}
    $inherited=$objects[0].kind -ne 'object' -or $ancestor -notin 'TForm','TDataModule' -or $localDeclarations.Contains($ancestor)
    if($inherited){Add-Issue AncestorOrFrame unknown $pas.info.file}
    if($body -match '(?i)\b(record|object|class|interface)\b'){
        Add-Issue PascalClassStructureUnconfirmed unknown $pas.info.file;return
    }
    $uncertain=$inherited -or $pas.state.conditional
    $methods=@{};$fields=@{}
    $methodPattern='(?is)\b(procedure|function)\s+(\w+)\s*(\([^)]*\))?\s*(?::\s*[\w.]+)?\s*;'
    $methodMatches=[regex]::Matches($body,$methodPattern)
    foreach($method in $methodMatches){
        $name=$method.Groups[2].Value
        if(!$methods.ContainsKey($name)){$methods[$name]=[Collections.Generic.List[object]]::new()}
        $methods[$name].Add(@{kind=$method.Groups[1].Value;parameters=$method.Groups[3].Value;visibility=Get-DfmVisibility $body $method.Index})
    }
    $fieldBody=[regex]::Replace($body,$methodPattern,{param($m);$m.Value -replace '[^\r\n]',' '})
    foreach($field in [regex]::Matches($fieldBody,'(?i)\b([A-Za-z_]\w*(?:\s*,\s*[A-Za-z_]\w*)*)\s*:\s*([\w.]+)\s*;')){
        foreach($name in $field.Groups[1].Value.Split(',')){$fields[$name.Trim()]=@{type=$field.Groups[2].Value;visibility=Get-DfmVisibility $body $field.Index}}
    }
    for($i=1;$i -lt $objects.Count;$i++){
        $o=$objects[$i]
        if($o.owner -gt 0){Add-Issue InlineMemberScopeUnconfirmed unknown $src.info.file $o.line;continue}
        $findingKind=if($uncertain -or $o.kind -eq 'inherited'){'unknown'}else{'findings'}
        if(!$fields.ContainsKey($o.name)){Add-Issue ComponentNotMatched $findingKind $src.info.file $o.line;continue}
        $field=$fields[$o.name]
        $fieldType=$field.type.Split('.')[-1];$actualType=$o.class.Split('.')[-1]
        $compatible=$fieldType -ieq $actualType
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase);$cursor=$actualType
        while(!$compatible -and $ancestors.ContainsKey($cursor) -and $seen.Add($cursor)){
            $cursor=$ancestors[$cursor];$compatible=$cursor -ieq $fieldType
        }
        if(!$compatible){
            # Unresolved aliases/subclasses are not definite type errors. Common VCL leaves
            # can be distinguished only when neither name is locally redefined.
            $leaves=@('TButton','TEdit','TLabel','TMemo','TPanel','TTimer','TCheckBox','TRadioButton','TListBox','TComboBox','TImage')
            $typeKind=if($fieldType -in $leaves -and $actualType -in $leaves -and !$localDeclarations.Contains($fieldType) -and !$localDeclarations.Contains($actualType)){$findingKind}else{'unknown'}
            Add-Issue ComponentNotMatched $typeKind $src.info.file $o.line
            Add-Issue ComponentTypeMismatch $typeKind $src.info.file $o.line
        }elseif($field.visibility -ne 'published'){Add-Issue VisibilityUnconfirmed unknown $src.info.file $o.line}
    }
    $implementation=[regex]::Match($pas.mask,'(?is)\bimplementation\b(.*)').Groups[1].Value
    foreach($event in $events){
        $o=$objects[$event.component]
        if($o.owner -gt 0){Add-Issue InlineMemberScopeUnconfirmed unknown $src.info.file $event.line;continue}
        $findingKind=if($uncertain -or $o.kind -eq 'inherited'){'unknown'}else{'findings'}
        $name=$event.name;$methodName=[regex]::Escape($name)
        $impl=[regex]::Matches($implementation,"(?is)\b(procedure|function)\s+$escaped\s*\.\s*$methodName\s*(\([^)]*\))?\s*(?::\s*[\w.]+)?\s*;")
        $hasDeclaration=$methods.ContainsKey($name)
        if(!$hasDeclaration -or !$impl.Count){
            Add-Issue HandlerNotMatched $findingKind $src.info.file $event.line
            if(!$hasDeclaration){Add-Issue HandlerDeclarationMissing $findingKind $src.info.file $event.line}
            if(!$impl.Count){Add-Issue HandlerImplementationMissing $findingKind $src.info.file $event.line}
            continue
        }
        if($methods[$name].Count -ne 1 -or $impl.Count -ne 1){Add-Issue HandlerOverloadUnconfirmed unknown $src.info.file $event.line;continue}
        $method=$methods[$name][0]
        $tail=$implementation.Substring($impl[0].Index+$impl[0].Length)
        $nextMethod=[regex]::Match($tail,'(?is)\b(?:procedure|function|constructor|destructor)\s+\w+\s*\.\s*\w+\b')
        if($nextMethod.Success){$tail=$tail.Substring(0,$nextMethod.Index)}
        if($tail -match '^\s*(?:forward|external)\b'){
            Add-Issue HandlerImplementationUnconfirmed unknown $src.info.file $event.line
        }elseif($tail -notmatch '(?i)\b(begin|asm)\b'){
            Add-Issue HandlerNotMatched $findingKind $src.info.file $event.line
            Add-Issue HandlerImplementationMissing $findingKind $src.info.file $event.line
        }
        if($method.visibility -ne 'published'){Add-Issue VisibilityUnconfirmed unknown $src.info.file $event.line}
        $normalizeSystemObject=!$localDeclarations.Contains('TObject')
        $signature=Get-DfmSignature $method.parameters $normalizeSystemObject
        # An absent implementation list inherits the class declaration. An
        # explicitly supplied list must still be compared, including modifiers.
        $implementedSignature=if($impl[0].Groups[2].Success){Get-DfmSignature $impl[0].Groups[2].Value $normalizeSystemObject}else{$signature}
        $signatureKind=if((!$normalizeSystemObject -and ($signature+';'+$implementedSignature) -match ':(?:system\.)?tobject(?:;|$)') -or ($signature+';'+$implementedSignature) -match ':\w+(?:\.\w+)+(?:;|$)'){'unknown'}else{$findingKind}
        if($method.kind -ine $impl[0].Groups[1].Value -or ($signature -ne '?' -and $implementedSignature -ne '?' -and $signature -ine $implementedSignature)){Add-Issue HandlerSignatureMismatch $signatureKind $src.info.file $event.line}
        # Restrict known VCL signatures to events on a directly derived TForm root.
        if($event.component -eq 0 -and $ancestor -ieq 'TForm' -and !$localDeclarations.Contains('TForm')){
            $expected=switch($event.property.ToLowerInvariant()){
                'onclosequery' {':tobject;var:boolean'}
                'onclose' {':tobject;var:tcloseaction'}
                {$_ -in 'oncreate','ondestroy','onshow','onhide','onactivate','ondeactivate','onresize','onclick','ondblclick'} {':tobject'}
                default {$null}
            }
            if($expected -and $signature -ne '?' -and ($signature -ine $expected -or $method.kind -ine 'procedure')){Add-Issue EventSignatureMismatch $signatureKind $src.info.file $event.line}
        }
    }
}
exit $resultCode
