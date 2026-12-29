param([string]$Root, [string]$Path, [switch]$Json,
    [ValidateSet('Auto','CP949','UTF8','UTF8BOM','ASCII',IgnoreCase=$false)][string]$Encoding='Auto')
$unexpected = $args
. "$PSScriptRoot/common.ps1"
. "$PSScriptRoot/source.ps1"

Invoke-Check check-compatibility {
    $data.scope = 'Bounded static syntax and API hints, not a compiler or symbol resolver. No match does not establish compatibility. Conditional/include files remain unknown. No DCC32 validation.'
    $src = Read-Pascal (Resolve-Child $Path) -Encoding $Encoding
    if (!$src) { return }
    $data.input = $src.info
    # Rules refer to language constructs, not arbitrary occurrences of names. Keep the
    # shared comment/string mask and its offsets; do not resolve symbols or evaluate IFs.
    $data.references = [ordered]@{
        D7='skills/delphi7/references/compatibility.md'
        Language='https://www.embarcadero.com/images/dm/technical-papers/using-new-delphi-coding-styles-and-architectures-marco-cantu-2.pdf'
        Inline='https://docwiki.embarcadero.com/RADStudio/Sydney/en/Inline_Variable_Declaration'
        Thread='skills/delphi7-threading/SKILL.md'
    }
    $rules = @{
        ForIn=@('syntax','Delphi 7 has numeric for-to/downto loops, not for-in enumeration.','Declare an index before begin and use a bounded numeric loop.')
        InlineVar=@('syntax','Delphi 7 variable declarations precede the executable block; block-local declarations are later syntax.','Move the variable declaration to the routine var section.')
        InlineConst=@('syntax','Executable-block constant declarations are later syntax.','Move the constant declaration before the routine begin.')
        AnonymousMethod=@('syntax','Reference-to and unnamed routine expressions are later Delphi syntax.','Use a named routine or object method with an explicit lifetime.')
        ExitValue=@('syntax','Exit with a result expression was added in Delphi 2009.','Assign Result, then call parameterless Exit.')
        StrictVisibility=@('syntax','The strict private/protected visibility form is not Delphi 7 syntax.','Use private/protected and review the unit-level visibility difference.')
        Helper=@('syntax','Class/record helpers are later Delphi language constructs.','Use an ordinary wrapper or standalone routine.')
        AdvancedRecord=@('syntax','Methods, properties and visibility sections in records require later advanced-record syntax.','Use a plain record with standalone routines, or a class.')
        ClassOperator=@('syntax','Class operators and overloaded record operators are not Delphi 7 syntax.','Use a named routine with explicit operands and result.')
        Generic=@('syntax','Type parameters and constructed generic types are not supported by Delphi 7.','Use a concrete type or a reviewed non-generic container.')
        ModernDirective=@('syntax','This routine/class directive was introduced after Delphi 7.','Use a Delphi 7 declaration and review the semantic difference.')
        Attribute=@('syntax','Custom attribute annotations require later Delphi RTTI syntax.','Remove the annotation and supply explicit registration/metadata if needed.')
        ModernUnit=@('syntax','Dotted unit namespaces are not Delphi 7 unit identifiers.','Select the actual Delphi 7 unit (for example SysUtils) and verify its declarations.')
        ModernApi=@('api','This name matches a later RTL/VCL API; imported or user-defined declarations have not been resolved.','Inspect the selected unit/type declaration and use a verified Delphi 7 alternative or compatibility implementation.')
        ExtendedRtti=@('directive','Extended RTTI control directives are not Delphi 7 RTTI syntax.','Use supported published RTTI and explicit metadata where necessary.')
    }
    $lineStarts=[Collections.Generic.List[int]]::new(); $lineStarts.Add(0)
    foreach ($m in [regex]::Matches($src.mask,'\r\n|\r|\n')) { $lineStarts.Add($m.Index+$m.Length) }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    function Add-CompatibilityIssue([string]$Rule,[int]$Offset,[string]$Confidence='confirmed') {
        if ($issues.Count -ge 500 -or !$seen.Add("${Rule}:$Offset")) { return }
        if ($src.state.conditional) { $Confidence='unknown' }
        $low=0; $high=$lineStarts.Count-1
        while ($low -lt $high) { $mid=[int][Math]::Ceiling(($low+$high)/2.0); if ($lineStarts[$mid] -le $Offset) {$low=$mid} else {$high=$mid-1} }
        $kind=if ($Confidence -ceq 'confirmed') {'findings'} else {'unknown'}
        $issues.Add([ordered]@{kind=$kind;code=$Rule;file=$src.info.file;line=$low+1;column=$Offset-$lineStarts[$low]+1;
            severity=$(if ($kind -ceq 'findings') {'error'} else {'warning'});confidence=$Confidence;
            category=$rules[$Rule][0];evidence=$rules[$Rule][1];alternative=$rules[$Rule][2]})
    }
    function Find-CompatibilityPattern([string]$Pattern,[string]$Rule) {
        foreach ($m in [regex]::Matches($src.mask,$Pattern,'IgnoreCase',[timespan]::FromSeconds(2))) {
            $hit=if ($m.Groups['hit'].Success) {$m.Groups['hit']} else {$m}
            Add-CompatibilityIssue $Rule $hit.Index
        }
    }
    Find-CompatibilityPattern '\bfor\s+(?:var\s+)?\w+\s+in\b' ForIn
    Find-CompatibilityPattern '\breference\s+to\s+(?:procedure|function)\b|(?::=|[(,])\s*(?<hit>(?:procedure|function))\s*(?=\(|:|begin\b)' AnonymousMethod
    Find-CompatibilityPattern '=\s*(?<hit>(?:class|record)\s+helper)\b(?:\s*\(\s*[\w.]+\s*\))?\s+for\b' Helper
    Find-CompatibilityPattern '\bclass\s+operator\b' ClassOperator
    Find-CompatibilityPattern '\b(?:procedure|function|constructor|destructor)\s+[\w.]+(?:[^();]|\((?<params>)|\)(?<-params>)|;(?(params)|(?!)))*(?(params)(?!));\s*(?:(?:overload|override|virtual|reintroduce|cdecl|stdcall|register|safecall|pascal|abstract)\s*;\s*)*(?<hit>inline|static|final|unsafe)\s*;' ModernDirective
    Find-CompatibilityPattern '=\s*class\s+(?<hit>sealed|abstract)\b(?!\s*:)' ModernDirective
    Find-CompatibilityPattern '\btype\s*(?<hit>\[\s*\w+[^\]\r\n]*\])\s*\w+\s*=|[;(]\s*(?<hit>\[\s*\w+[^\]\r\n]*\])\s*\w+\s*[:=]' Attribute

    # A broad A<B>C expression is ambiguous. Limit generic recognition to declaration
    # type slots, type-parameter declarations, and generic constructor/member access.
    $generic='\w+(?:\s*\.\s*\w+)*\s*<\s*\w+(?:\s*[.,<>:]\s*\w+)*\s*>+'
    Find-CompatibilityPattern (':\s*(?<hit>'+$generic+')|=\s*(?<hit>'+$generic+')(?=\s*;)|\b(?<hit>'+$generic+')\s*(?==\s*(?:class|record|interface)\b|\.\s*\w+\s*\()') Generic

    # Only unit declaration/uses/requires/contains slots are namespace contexts.
    foreach ($section in [regex]::Matches($src.mask,'\b(?:uses|requires|contains)\s+([^;]+);','IgnoreCase',[timespan]::FromSeconds(2))) {
        foreach ($m in [regex]::Matches($section.Groups[1].Value,'(?:^|,)\s*(?<hit>\w+\s*\.\s*\w+)')) {
            Add-CompatibilityIssue ModernUnit ($section.Groups[1].Index+$m.Groups['hit'].Index)
        }
    }
    Find-CompatibilityPattern '^\s*(?:unit|program|library|package)\s+(?<hit>\w+\s*\.\s*\w+)' ModernUnit

    $tokens=@([regex]::Matches($src.mask,'[A-Za-z_]\w*|:=|<>|<=|>=|\S'))
    if ($tokens.Count -gt 250000) { Add-Issue TokenLimit unknown $src.info.file; return }
    $declared=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($m in [regex]::Matches($src.mask,'\b(?<ids>[A-Za-z_]\w*(?:\s*,\s*[A-Za-z_]\w*)*)\s*(?:=(?!=)|:(?!=))|\b(?:procedure|function)\s+(?:\w+\.)*(?<ids>[A-Za-z_]\w*)','IgnoreCase',[timespan]::FromSeconds(2))) {
        foreach ($name in $m.Groups['ids'].Value.Split(',')) { $null=$declared.Add($name.Trim()) }
    }
    $blocks=[Collections.Generic.List[string]]::new()
    # Preserve uncertainty for member/variable names instead of treating every
    # declaration as a file-wide shadow of the intrinsic Exit. Qualified calls
    # and declaration headers are not intrinsic calls.
    $exitCalls=[Collections.Generic.List[int]]::new()
    $bodyDepth=0
    for ($i=0;$i -lt $tokens.Count;$i++) {
        $t=$tokens[$i]; $word=$t.Value.ToLowerInvariant()
        $prev=if ($i) {$tokens[$i-1].Value.ToLowerInvariant()} else {''}
        $next=if ($i+1 -lt $tokens.Count) {$tokens[$i+1].Value.ToLowerInvariant()} else {''}
        $top=if ($blocks.Count) {$blocks[$blocks.Count-1]} else {''}
        if ($word -eq 'strict' -and $next -in 'private','protected' -and $top -in 'class','record') { Add-CompatibilityIssue StrictVisibility $t.Index }
        # A procedural field type (Callback: procedure) is valid in a D7 record.
        if ($top -eq 'record' -and $prev -notin ':','of','to' -and $word -in 'procedure','function','constructor','destructor','property','private','protected','public','published') { Add-CompatibilityIssue AdvancedRecord $t.Index }
        if ($word -in 'var','const' -and $next -match '^[a-z_]\w*$' -and (($bodyDepth -gt 0 -and $prev -in 'begin',';','then','else','do','repeat','try') -or ($word -eq 'var' -and $prev -eq 'for'))) {
            Add-CompatibilityIssue $(if ($word -eq 'var') {'InlineVar'} else {'InlineConst'}) $t.Index
        }
        if ($word -eq 'exit' -and $next -eq '(' -and $prev -notin '.','procedure','function','constructor','destructor' -and $bodyDepth -gt 0 -and $i+2 -lt $tokens.Count -and $tokens[$i+2].Value -ne ')') { $exitCalls.Add($t.Index) }
        if ($word -eq 'record' -or ($word -eq 'class' -and $prev -eq '=' -and $next -notin 'of',';')) { $blocks.Add($word) }
        elseif ($word -in 'begin','try','repeat','asm' -or ($word -eq 'case' -and $top -ne 'record')) { $blocks.Add($word); $bodyDepth++ }
        elseif ($word -eq 'end' -and $blocks.Count) { if ($top -notin 'record','class') {$bodyDepth--}; $blocks.RemoveAt($blocks.Count-1) }
        elseif ($word -eq 'until' -and $top -eq 'repeat') { $bodyDepth--; $blocks.RemoveAt($blocks.Count-1) }

        # External declarations may shadow standard names. Local declarations suppress
        # API-name hints; unresolved imports remain suspect, never confirmed failures.
        if ($prev -eq '.' -or $declared.Contains($word)) { continue }
        if ($word -in 'unicodestring','tstringbuilder','tencoding','ttask','tparallel','compilerversion') { Add-CompatibilityIssue ModernApi $t.Index suspect }
        elseif ($word -in 'tthread','tfile','tpath','tdirectory' -and $next -eq '.' -and $i+2 -lt $tokens.Count) {
            $member=$tokens[$i+2].Value.ToLowerInvariant()
            if ($word -ne 'tthread' -or $member -in 'queue','forcequeue','createanonymousthread','start') { Add-CompatibilityIssue ModernApi $t.Index suspect }
        }
    }
    # A declaration anywhere is not proof that it binds this call (nested routines
    # and class members have narrower scope). Keep custom Exit calls uncertain.
    foreach ($offset in $exitCalls) {
        Add-CompatibilityIssue ExitValue $offset $(if ($declared.Contains('Exit')) {'unknown'} else {'confirmed'})
    }
    # Directives are absent from the executable mask. Locate only a directive that the
    # lexer actually recorded, not an RTTI-looking string or ordinary comment.
    if (@($src.state.directives | Where-Object {$_ -match '^(RTTI|WEAKLINKRTTI)\b'}).Count) {
        $sourceTokens=[regex]::Matches($src.text,"(?s)'(?:''|[^'\r\n])*'|//[^\r\n]*|\{.*?\}|\(\*.*?\*\)")
        foreach ($m in $sourceTokens) {
            if ($m.Value -match '^(?:\{|\(\*)\$\s*(RTTI|WEAKLINKRTTI)\b') { Add-CompatibilityIssue ExtendedRtti $m.Index }
        }
    }
    if ($issues.Count -ge 500) { Add-Issue ResultsTruncated unknown $src.info.file }
}
exit $resultCode
