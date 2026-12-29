param([string]$Root, [string]$Path, [switch]$Json)
$unexpected = $args
. "$PSScriptRoot/common.ps1"
. "$PSScriptRoot/source.ps1"

Invoke-Check check-dfm {
    $data.scope = 'Static names only. Visibility, RTTI, event types, inherited fields, DPR creation and form load unverified.'
    $dfm = Resolve-Child $Path
    if ($dfm -notmatch '\.dfm$') { throw 'ExpectedDfm' }
    $src = Read-Source $dfm
    $data.input = $src.info
    if (!$src.text) { return }
    $depth = 0; $line = 0
    $objects = [Collections.Generic.List[object]]::new()
    $events = [Collections.Generic.List[object]]::new()
    foreach ($s in ($src.text -split '\r\n|\n|\r')) {
        $line++
        if (!$s.Trim()) { continue }
        if ($s -match '^\s*(object|inherited|inline)\s+(\w+)\s*:\s*(\w+)(?:\s*\[\d+\])?\s*$') {
            if (!$depth -and $objects.Count) { Add-Issue MultipleRoots unknown $src.info.file $line; return }
            $objects.Add(@{name=$Matches[2]; class=$Matches[3]; line=$line})
            $depth++
            if ($Matches[1] -ne 'object' -or $Matches[3] -eq 'TFrame') { Add-Issue InheritanceOrFrame unknown $src.info.file $line }
        } elseif (!$depth) { Add-Issue InvalidDfm unknown $src.info.file $line; return }
        elseif ($s -match '^\s*end\s*$') { $depth-- }
        elseif ($s -match '^\s*On\w+\s*=\s*(\w+)\s*$') {
            if ($Matches[1] -ne 'nil') { $events.Add(@{name=$Matches[1]; line=$line}) }
        } elseif ($s -notmatch '^\s*[\w.]+\s*=\s*\S' -or $s -match '^\s*On\w+\s*=|=\s*[<{(]') {
            Add-Issue ComplexDfm unknown $src.info.file $line
            return
        }
    }
    if ($depth -or !$objects.Count) { Add-Issue InvalidDfm unknown $src.info.file; return }
    $data.components = $objects.Count - 1
    $data.events = $events.Count
    $unit = Resolve-Child ([IO.Path]::ChangeExtension($dfm,'pas')) -Optional
    if (!$unit) { Add-Issue MissingPas findings $src.info.file; return }
    $pas = Read-Pascal $unit
    if (!$pas) { return }
    $data.unit = $pas.info
    $resource = [regex]::Escape([IO.Path]::GetFileName($dfm))
    if (!($pas.state.directives -match "^R\s+'?(?:\*\.dfm|$resource)'?$")) { Add-Issue ResourceLinkUnconfirmed }
    $class = $objects[0].class
    $decl = [regex]::Match($pas.mask,"(?is)\b$class\s*=\s*class\s*\(\s*(\w+)(?:\s*,\s*[\w.]+)*\s*\)(.*?)\bend\s*;")
    if (!$decl.Success) { Add-Issue MissingFormClass findings $pas.info.file; return }
    if ($decl.Groups[1].Value -notin 'TForm','TDataModule') { Add-Issue AncestorOrFrame }
    $fields = $decl.Groups[2].Value
    $defaultOrPublished = $fields -replace '(?s)\b(?:private|protected|public|automated)\b.*?(?=\bpublished\b|\z)', ' '
    $kind = if ($issues.Count) {'unknown'} else {'findings'}
    for ($i=1; $i -lt $objects.Count; $i++) {
        $o = $objects[$i]
        $pattern = "\b$($o.name)\s*:\s*$($o.class)\s*;"
        if ($fields -notmatch $pattern) { Add-Issue ComponentNotMatched $kind $src.info.file $o.line }
        elseif ($defaultOrPublished -notmatch $pattern) { Add-Issue VisibilityUnconfirmed unknown $src.info.file $o.line }
    }
    foreach ($event in $events) {
        $n = $event.name
        if ($fields -notmatch "\bprocedure\s+$n\b" -or $pas.mask -notmatch "\bprocedure\s+$class\s*\.\s*$n\b") {
            Add-Issue HandlerNotMatched $kind $src.info.file $event.line
        } elseif ($defaultOrPublished -notmatch "\bprocedure\s+$n\b") {
            Add-Issue VisibilityUnconfirmed unknown $src.info.file $event.line
        }
    }
}
exit $resultCode
