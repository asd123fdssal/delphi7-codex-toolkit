# Explicit-root metadata detection and synthetic preview. No install or loader invocation.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:Toolkit = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$script:Fixtures = Join-Path $script:Toolkit 'docs/local-only/d93-project-activation/fixtures'
$script:Utf8 = [Text.UTF8Encoding]::new($false,$true)
$script:Detector = Join-Path $script:Toolkit 'stacks/delphi7/scripts/project-detection.ps1'
$script:LoadedCodeHash = (Get-FileHash -LiteralPath $PSCommandPath).Hash.ToLowerInvariant()
if ((Get-FileHash -LiteralPath $script:Detector).Hash -cne 'A08FF6437B83EFF20D07BA0C37FFF2AC2A702114FE5F391AF1C1152C3A9DBB1D') {
    throw 'DetectorChanged'
}
. $script:Detector

function Get-ActivationHash([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}
function Get-ActivationDigest($Value) {
    Get-ActivationHash $script:Utf8.GetBytes((ConvertTo-Json -InputObject $Value -Depth 40 -Compress -WarningAction Stop))
}
function Assert-ActivationPath([string]$Path) {
    if (!$IsWindows -or $Path -cnotmatch '\A[A-Za-z]:\\' -or
        [IO.Path]::GetFullPath($Path) -cne $Path) { throw 'CanonicalLocalPathRequired' }
    $node = [IO.Path]::GetPathRoot($Path)
    if ([IO.DriveInfo]::new($node).DriveType -ne 'Fixed') { throw 'FixedDriveRequired' }
    foreach ($part in $Path.Substring($node.Length).Split('\')) {
        if (!$part -or $part -match '~[0-9]|[. ]$|[<>:"|?*\x00-\x1f]' -or [IO.Path]::IsPathRooted($part)) {
            throw 'AmbiguousPath'
        }
        $node = Join-Path $node $part
        if (![IO.File]::Exists($node) -and ![IO.Directory]::Exists($node)) { throw 'MissingPath' }
        $item = Get-Item -LiteralPath $node -Force
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.LinkType) { throw 'LinkDenied' }
    }
}
function Resolve-ActivationRun([string]$Run) {
    if ($Run -cnotmatch '\Ar[0-9a-f]{16}\z') { throw 'SyntheticRunRequired' }
    $root = [IO.Path]::GetFullPath((Join-Path $script:Fixtures $Run))
    Assert-ActivationPath $root
    if (![IO.Directory]::Exists($root)) { throw 'DirectoryRequired' }
    $root
}
function Get-ActivationSnapshot([string]$Root) {
    $result = [Collections.Generic.SortedDictionary[string,object]]::new([StringComparer]::Ordinal)
    $queue = [Collections.Generic.Queue[object]]::new()
    $queue.Enqueue(@($Root,0))
    [long]$total = 0
    while ($queue.Count) {
        $pair = $queue.Dequeue()
        foreach ($path in [IO.Directory]::EnumerateFileSystemEntries($pair[0])) {
            if ($result.Count -ge 512) { throw 'EntryLimit' }
            Assert-ActivationPath $path
            $relative = $path.Substring($Root.Length+1)
            if ([IO.Directory]::Exists($path)) {
                if ($pair[1] -ge 16) { throw 'DepthLimit' }
                $result.Add($relative,[ordered]@{directory=$true})
                $queue.Enqueue(@($path,($pair[1]+1)))
            } else {
                $stream = [IO.File]::Open($path,'Open','Read','Read')
                try {
                    if ($stream.Length -gt 1048576 -or $total+$stream.Length -gt 8388608) { throw 'ByteLimit' }
                    $total += $stream.Length
                    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)).ToLowerInvariant()
                    $result.Add($relative,[ordered]@{directory=$false;bytes=$stream.Length;sha256=$digest})
                } finally { $stream.Dispose() }
            }
        }
    }
    # Keep an empty dictionary as a value, not a missing pipeline result.
    return ,$result
}
function Get-ActivationSuggestions([string]$Task) {
    if ($Task.Length -gt 2048 -or $Task -match '[\x00-\x08\x0b\x0c\x0e-\x1f]') { throw 'InvalidTask' }
    $registryPath = Join-Path $script:Toolkit 'stacks/delphi7/config/tasks.json'
    $registry = [IO.File]::ReadAllText($registryPath,$script:Utf8) | ConvertFrom-Json -AsHashtable
    $skills = @()
    # Reuse exact existing task keys. Natural-language selection belongs to Codex.
    if ($Task -cin $registry.Keys) {
        if ($registry[$Task].Count -ne 3 -or $registry[$Task][0] -cnotmatch '\Adelphi7(?:-[a-z]+)?\z') { throw 'InvalidTaskRegistry' }
        $skills = @($registry[$Task][0])
    }
    [ordered]@{method='explicitTaskKeyOnly'; skills=$skills; modelSelectionObserved=$false; implicitActivationObserved=$false}
}
function Get-ActivationNameInventory([string]$Root) {
    # Project data is never opened. Directory names and FileInfo metadata only.
    Assert-ActivationPath $Root
    if (![IO.Directory]::Exists($Root)) { throw 'DirectoryRequired' }
    $items = [Collections.Generic.SortedDictionary[string,object]]::new([StringComparer]::Ordinal)
    $queue = [Collections.Generic.Queue[object]]::new()
    $queue.Enqueue(@($Root,0))
    while ($queue.Count) {
        $pair = $queue.Dequeue()
        Assert-ActivationPath $pair[0]
        foreach ($path in [IO.Directory]::EnumerateFileSystemEntries($pair[0])) {
            if ($items.Count -ge 512) { throw 'EntryLimit' }
            Assert-ActivationPath $path
            $info = Get-Item -LiteralPath $path -Force
            # Recheck after path validation; never traverse a discovered link.
            if (($info.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $info.LinkType) { throw 'LinkDenied' }
            $relative = $path.Substring($Root.Length+1)
            $directory = [bool]$info.PSIsContainer
            $items.Add($relative,[ordered]@{directory=$directory;attributes=[int]$info.Attributes
                byteLength=if ($directory) { $null } else { $info.Length }
                lastWriteTimeUtc=$info.LastWriteTimeUtc.ToString('o')})
            if ($directory) {
                if ($pair[1] -ge 16) { throw 'DepthLimit' }
                $queue.Enqueue(@($path,($pair[1]+1)))
            }
        }
    }
    return ,$items
}
function Get-ProjectActivationDetection {
    param([Parameter(Mandatory)][string]$Root)
    # Unlike preview/write, only this metadata-only entry accepts an explicit root.
    # Keep canonical-path rejection: do not resolve aliases, relative paths or '..'.
    $inventory = Get-ActivationNameInventory $Root
    $files = @($inventory.Keys | Where-Object { !$inventory[$_].directory })
    $detection = Get-StackDetection -Files $files
    $guides = @(foreach ($name in $inventory.Keys) {
        if ($name -match '(^|\\)AGENTS(?:\.override)?\.md(?:\.candidate)?\z') {
            [ordered]@{path=$name;directory=$inventory[$name].directory;metadata=$inventory[$name]}
        }
    })
    if ((Get-ActivationDigest $inventory) -cne (Get-ActivationDigest (Get-ActivationNameInventory $Root))) {
        throw 'MetadataChanged'
    }
    $holds = @(if ($detection.state -ceq 'single') { 'TargetVersionUnconfirmed' } else { 'StackNotSingleDelphiCandidate' }
        if ($guides.Count) { 'ExistingGuideNeedsReview' }
        'ActualInstructionWriteUnsupported')
    [ordered]@{
        schemaVersion=1;state='detected';mode='readOnlyMetadata';root=$Root;detection=$detection
        existingGuides=$guides;holds=$holds;fileCount=$files.Count;directoryCount=($inventory.Count-$files.Count)
        limits=[ordered]@{maxEntries=512;maxDepth=16};metadataStable=$true;projectContentRead=$false
        compilerVersionVerified=$false;parentGuides='notInspected';effectiveInstructions='unverified'
        approvalGranted=$false;executionEnabled=$false;autoMutation=$false;actualWriteSupported=$false
        implicitActivationObserved=$false
    }
}
function Get-ProjectGuidePreview {
    param([string]$Root,[string]$Target,[string]$Task,[string]$Entry)
    $report = [ordered]@{
        schemaVersion=1;state='held';mode='readOnlyGuidePreview';root=$Root;targetAssertion=$Target
        selectedEntry=$null;explicitAssertion=$false
        observation=$null;suggestions=$null;content=$null;holds=@();sourceHashes=[ordered]@{}
        projectContentRead=$false;compilerVersionVerified=$false;effectiveInstructions='unverified'
        approvalGranted=$false;executionEnabled=$false;autoMutation=$false;actualWriteSupported=$false
        implicitActivationObserved=$false
    }
    if (!$Root) { $report.holds += 'ExplicitRootRequired' }
    if (!$Target) { $report.holds += 'TargetVersionUnconfirmed' }
    elseif ($Target -cne 'delphi7') { $report.holds += 'UnsupportedTarget' }
    if (!$Task) { $report.holds += 'ExplicitTaskRequired' }
    # Missing inputs do not cause project traversal or infer a stack/task.
    if ($report.holds.Count) { return $report }
    foreach ($relative in 'common/project-activation/ProjectActivation.psm1','common/project-activation/guide-template.md',
        'stacks/delphi7/config/tasks.json','stacks/delphi7/scripts/project-detection.ps1') {
        $report.sourceHashes[$relative] = (Get-FileHash -LiteralPath (Join-Path $script:Toolkit $relative)).Hash.ToLowerInvariant()
    }
    if ($report.sourceHashes['common/project-activation/ProjectActivation.psm1'] -cne $script:LoadedCodeHash -or
        $report.sourceHashes['stacks/delphi7/scripts/project-detection.ps1'] -cne 'a08ff6437b83eff20d07ba0c37fff2ac2a702114fe5f391af1c1152c3a9dbb1d') { throw 'LoadedSourceChanged' }
    $report.suggestions = Get-ActivationSuggestions $Task
    if (!$report.suggestions.skills.Count) { $report.holds += 'TaskUnclassified' }
    else {
        $report.observation = Get-ProjectActivationDetection -Root $Root
        $detection = $report.observation.detection
        $delphiOnly = $detection.candidates.Count -eq 1 -and $detection.candidates[0] -ceq 'delphi7' -and
            $detection.state -cin @('single','ambiguous') -and $detection.entries.Count -gt 0
        if (!$delphiOnly) { $report.holds += 'StackNotSingleDelphiCandidate' }
        elseif ($Entry) {
            # Exact observed relative spelling only: no path normalization or new read.
            if ($Entry -cnotin $detection.entries) { $report.holds += 'EntryNotObserved' }
            else { $report.selectedEntry = $Entry; $report.explicitAssertion = $true }
        } elseif ($detection.entries.Count -gt 1) { $report.holds += 'ExplicitEntryRequired' }
        if ($report.observation.existingGuides.Count) { $report.holds += 'ExistingGuideNeedsReview' }
    }
    if (!$report.holds.Count) {
        $template = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'guide-template.md'),$script:Utf8)
        if (!$template.Contains('{{TARGET}}') -or !$template.Contains('{{SKILLS}}')) { throw 'InvalidTemplate' }
        $report.content = $template.Replace('{{TARGET}}','Delphi 7/7.1 (explicit target assertion; compiler version unverified)').
            Replace('{{SKILLS}}',($report.suggestions.skills -join ', '))
        if ($script:Utf8.GetByteCount($report.content) -gt 4096) { throw 'GuideLimit' }
        # A declared target enables a draft, not a verified compiler or active guide.
        $report.holds += 'CompilerVersionUnverified','EffectiveInstructionsUnverified','ActualInstructionWriteUnsupported'
    } else { $report.suggestions.skills = @() }
    foreach ($relative in $report.sourceHashes.Keys) {
        if ((Get-FileHash -LiteralPath (Join-Path $script:Toolkit $relative)).Hash.ToLowerInvariant() -cne $report.sourceHashes[$relative]) { throw 'SourcesChanged' }
    }
    $report
}
function Get-ProjectActivationPreview {
    param([Parameter(Mandatory)][string]$Run,[ValidateSet('','delphi7')][string]$Target,[string]$Task='review')
    $root = Resolve-ActivationRun $Run
    $sources = [ordered]@{}
    foreach ($relative in 'common/AGENTS.md','common/templates/project-guide.md','common/scripts/init-project.ps1',
        'stacks/delphi7/AGENTS.md','stacks/delphi7/config/tasks.json','stacks/delphi7/scripts/project-detection.ps1',
        'common/project-activation/ProjectActivation.psm1','common/project-activation/guide-template.md') {
        $sources[$relative] = (Get-FileHash -LiteralPath (Join-Path $script:Toolkit $relative)).Hash.ToLowerInvariant()
    }
    if ($sources['common/project-activation/ProjectActivation.psm1'] -cne $script:LoadedCodeHash -or
        $sources['stacks/delphi7/scripts/project-detection.ps1'] -cne 'a08ff6437b83eff20d07ba0c37fff2ac2a702114fe5f391af1c1152c3a9dbb1d') { throw 'LoadedSourceChanged' }
    $snapshot = Get-ActivationSnapshot $root
    $files = @($snapshot.Keys | Where-Object { !$snapshot[$_].directory })
    $detection = Get-StackDetection -Files $files
    $holds = [Collections.Generic.List[string]]::new()
    if ($detection.state -cne 'single') { $holds.Add('StackNotSingleDelphiCandidate') }
    if (!$Target) { $holds.Add('TargetVersionUnconfirmed') }
    $guides = @($snapshot.Keys | Where-Object { $_ -match '(^|\\)AGENTS(?:\.override)?\.md(?:\.candidate)?\z' })
    if ($guides.Count) { $holds.Add('ExistingGuidePreserved') }
    $suggestion = Get-ActivationSuggestions $Task
    if (!$suggestion.skills.Count) { $holds.Add('TaskUnclassified') }
    if ($detection.state -cne 'single' -or !$Target) { $suggestion.skills = @() }
    $content = $null
    if ($detection.state -ceq 'single') {
        $template = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'guide-template.md'),$script:Utf8)
        if (!$template.Contains('{{TARGET}}') -or !$template.Contains('{{SKILLS}}')) { throw 'InvalidTemplate' }
        $targetLabel = if ($Target) { 'Delphi 7/7.1 (explicit target assertion; compiler version unverified)' } else { 'Delphi candidate; version unconfirmed. Do not apply Delphi 7 rules yet.' }
        $names = if ($suggestion.skills.Count) { $suggestion.skills -join ', ' } else { 'None selected; review target and task first.' }
        $content = $template.Replace('{{TARGET}}',$targetLabel).Replace('{{SKILLS}}',$names)
        if ($script:Utf8.GetByteCount($content) -gt 4096) { throw 'GuideLimit' }
    }
    $report = [ordered]@{
        schemaVersion=1; state=if ($holds.Count) {'held'} else {'previewReady'}; run=$Run
        detection=$detection; targetAssertion=$Target; compilerVersionVerified=$false
        suggestions=$suggestion; candidate=[ordered]@{path='AGENTS.md.candidate';content=$content;active=$false}
        existingGuides=$guides; holds=$holds.ToArray(); sourceHashes=$sources
        taskSha256=(Get-ActivationHash $script:Utf8.GetBytes($Task)); projectSnapshot=$snapshot
        parentGuides='notInspected'; effectiveInstructions='unverified'; actualScopeSupported=$false
        approvalGranted=$false; executionEnabled=$false; implicitActivationObserved=$false
    }
    if ((Get-ActivationDigest $snapshot) -cne (Get-ActivationDigest (Get-ActivationSnapshot $root))) { throw 'InputsChanged' }
    foreach ($relative in $sources.Keys) {
        if ((Get-FileHash -LiteralPath (Join-Path $script:Toolkit $relative)).Hash.ToLowerInvariant() -cne $sources[$relative]) { throw 'SourcesChanged' }
    }
    $report.planId = Get-ActivationDigest $report
    $report
}
function Write-ProjectActivationCandidate {
    param([Parameter(Mandatory)][string]$Run,[ValidateSet('','delphi7')][string]$Target,[string]$Task='review',
        [Parameter(Mandatory)][string]$PlanId)
    $preview = Get-ProjectActivationPreview -Run $Run -Target $Target -Task $Task
    if ($PlanId -cnotmatch '\A[0-9a-f]{64}\z' -or $preview.planId -cne $PlanId) { throw 'PlanChanged' }
    if ($preview.state -cne 'previewReady') { throw 'ActivationHeld' }
    $root = Resolve-ActivationRun $Run
    $path = Join-Path $root 'AGENTS.md.candidate'
    $bytes = $script:Utf8.GetBytes($preview.candidate.content)
    $stream = [IO.File]::Open($path,'CreateNew','Write','None')
    try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
    $after = Get-ActivationSnapshot $root
    $entry = $after['AGENTS.md.candidate']
    if ($entry.sha256 -cne (Get-ActivationHash $bytes)) { throw 'CandidateChanged' }
    $null = $after.Remove('AGENTS.md.candidate')
    if ((Get-ActivationDigest $preview.projectSnapshot) -cne (Get-ActivationDigest $after)) { throw 'InputsChangedAfterWrite' }
    [ordered]@{state='candidateWritten';path='AGENTS.md.candidate';sha256=$entry.sha256;active=$false
        implicitActivationObserved=$false;actualScopeSupported=$false;approvalGranted=$false;executionEnabled=$false}
}
. "$PSScriptRoot/ProjectGuideApply.ps1"
Export-ModuleMember -Function Get-ProjectActivationDetection,Get-ProjectGuidePreview,Get-ProjectActivationPreview,Write-ProjectActivationCandidate,Get-ProjectGuidePlan,Write-ProjectGuide
