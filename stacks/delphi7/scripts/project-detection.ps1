# Exact deployment projection of Get-StackDetection; no project content reads.
# Detection uses filenames and relative locations only.
# Compiler version and applicability require explicit review.
function Get-StackDetection([string[]]$Files) {
    $entries = @($Files -match '\.(dpr|dpk)$')
    $delphi = @($Files -match '\.(dpr|dpk|pas|dfm|dof)$')
    $markers = [ordered]@{
        'dotnet' = '\.(csproj|vbproj|fsproj|cs|slnx?|xaml)$'
        'delphi-modern' = '\.(bdsproj|dproj|groupproj|fmx)$'
        'lazarus' = '\.(lpi|lpr|lfm)$'
        'native' = '\.(vcxproj|cpp|cxx)$|(^|[\\/])CMakeLists\.txt$'
        'python' = '\.py$|(^|[\\/])pyproject\.toml$'
        'javascript' = '(^|[\\/])package\.json$|\.(js|ts|jsx|tsx)$'
        'java' = '\.java$|(^|[\\/])(pom\.xml|build\.gradle)$'
        'go' = '(^|[\\/])go\.mod$|\.go$'
        'rust' = '(^|[\\/])Cargo\.toml$|\.rs$'
        'sql' = '\.sql$'
    }
    $other = [ordered]@{}
    foreach ($key in $markers.Keys) {
        $hits = @($Files -match $markers[$key])
        if ($hits.Count) { $other[$key] = $hits }
    }
    $candidates = @(if ($delphi.Count) { 'delphi7' }; $other.Keys)
    $state = if ($candidates.Count -gt 1) { 'mixed' }
             elseif ($other.Count) { 'unsupported' }
             elseif ($entries.Count -eq 1) { 'single' }
             elseif ($delphi.Count) { 'ambiguous' }
             else { 'unknown' }
    [ordered]@{
        state=$state; candidates=$candidates; entries=$entries
        evidence=[ordered]@{
            delphi=$delphi; cfg=@($Files -match '\.cfg$'); other=$other
            versionVerified=$false; scope='Candidate based on filenames and relative locations. CFG alone does not determine the stack. Confirm the version and intended target explicitly.'
        }
    }
}
