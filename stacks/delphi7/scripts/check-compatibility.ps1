param([string]$Root, [string]$Path, [switch]$Json)
$unexpected = $args
. "$PSScriptRoot/common.ps1"
. "$PSScriptRoot/source.ps1"

Invoke-Check check-compatibility {
    $data.scope = 'Static patterns only. No match does not establish compatibility. No DCC32 validation.'
    $src = Read-Pascal (Resolve-Child $Path)
    if (!$src) { return }
    $data.input = $src.info
    $patterns = [ordered]@{
        ForIn = '\bfor\s+(?:var\s+)?\w+\s+in\b'
        InlineVar = '\b(?:begin|do|then|else|for)\s+var\s+\w+|;\s*var\s+\w+(?:\s*:\s*[\w.]+)?\s*:='
        AnonymousMethod = '\breference\s+to\s+(?:procedure|function)\b|(?::=|[(,])\s*(?:procedure|function)\b'
        Generic = '\b\w+\s*<\s*\w+(?:\s*,\s*\w+)*\s*>'
        ModernUnit = '\b(?:System|Vcl|Winapi|Data|FMX|Generics)\s*\.\s*\w+'
        ModernApi = '\b(?:UnicodeString|TEncoding|TTask|CompilerVersion|TThread\s*\.\s*Queue)\b'
    }
    foreach ($rule in $patterns.Keys) {
        $kind = if (!$src.state.conditional -and $rule -in 'ForIn','InlineVar','AnonymousMethod') {'findings'} else {'unknown'}
        $hits = [regex]::Matches($src.mask,$patterns[$rule],'IgnoreCase',[timespan]::FromSeconds(2))
        $line = 1; $start = 0
        foreach ($hit in $hits) {
            $line += [regex]::Matches($src.mask.Substring($start,$hit.Index-$start),'\r\n|\r|\n').Count
            Add-Issue $rule $kind $src.info.file $line
            $start = $hit.Index
            if ($issues.Count -ge 500) { Add-Issue ResultsTruncated; return }
        }
    }
    if ($src.state.directives -match '^(RTTI|WEAKLINKRTTI)\b') { Add-Issue ExtendedRtti unknown $src.info.file }
}
exit $resultCode
