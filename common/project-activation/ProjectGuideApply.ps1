# Explicit local instruction creation; does not load a host, compile or install.
$script:LoadedGuideApplyHash=(Get-FileHash -LiteralPath $PSCommandPath).Hash.ToLowerInvariant()
function Get-ProjectGuidePlan {
    param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Target,
        [Parameter(Mandatory)][string]$Task,[string]$Entry)
    $before=Get-ActivationNameInventory $Root
    $preview=Get-ProjectGuidePreview -Root $Root -Target $Target -Task $Task -Entry $Entry
    $report=[ordered]@{schemaVersion=1;state='held';mode='explicitGuidePlan';root=$Root;targetAssertion=$Target;task=$Task
        selectedEntry=$null;observation=$preview.observation;suggestions=$preview.suggestions;content=$null;contentSha256=$null
        projectMetadataSha256=Get-ActivationDigest $before;sourceHashes=$preview.sourceHashes;holds=@();planId=$null
        projectContentRead=$false;compilerVersionVerified=$false;effectiveInstructions='unverified';parentGuides='notInspected'
        approvalGranted=$false;executionEnabled=$false;autoMutation=$false;implicitActivationObserved=$false
        planIdIsAuthorization=$false;osIsolationProvided=$false;writeRequiresExplicitApply=$true}
    foreach($relative in 'common/project-activation/ProjectGuideApply.ps1','common/project-activation/active-guide-template.md',
        'common/project-activation/project-guide.ps1'){
        $report.sourceHashes[$relative]=(Get-FileHash -LiteralPath (Join-Path $script:Toolkit $relative)).Hash.ToLowerInvariant()
    }
    if($report.sourceHashes['common/project-activation/ProjectGuideApply.ps1'] -cne $script:LoadedGuideApplyHash){throw 'LoadedSourceChanged'}
    if(!$preview.content){$report.holds=@($preview.holds)}
    elseif($preview.observation.detection.state -cne 'single' -or $preview.observation.detection.entries.Count -ne 1){$report.holds=@('SingleObservedEntryRequired')}
    if(!$report.holds.Count){
        $report.selectedEntry=$preview.observation.detection.entries[0]
        $template=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'active-guide-template.md'),$script:Utf8)
        if(!$template.Contains('{{SKILLS}}')){throw 'InvalidTemplate'}
        $report.content=$template.Replace('{{SKILLS}}',($preview.suggestions.skills -join ', '))
        if($script:Utf8.GetByteCount($report.content) -gt 4096){throw 'GuideLimit'}
        $report.contentSha256=Get-ActivationHash $script:Utf8.GetBytes($report.content)
        $report.state='planReady'
    }
    if((Get-ActivationDigest (Get-ActivationNameInventory $Root)) -cne $report.projectMetadataSha256){throw 'MetadataChanged'}
    foreach($relative in $report.sourceHashes.Keys){
        if((Get-FileHash -LiteralPath (Join-Path $script:Toolkit $relative)).Hash.ToLowerInvariant() -cne $report.sourceHashes[$relative]){throw 'SourcesChanged'}
    }
    if($report.state -ceq 'planReady'){
        # A deterministic change detector, not a token, access grant or OS boundary.
        $report.planId=Get-ActivationDigest $report
    }
    $report
}
function Write-ProjectGuide {
    param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Target,
        [Parameter(Mandatory)][string]$Task,[string]$Entry,[Parameter(Mandatory)][string]$PlanId)
    if($PlanId -cnotmatch '\A[0-9a-f]{64}\z'){throw 'InvalidPlanId'}
    $plan=Get-ProjectGuidePlan -Root $Root -Target $Target -Task $Task -Entry $Entry
    if($plan.state -cne 'planReady'){throw 'GuideApplyHeld'}
    if($plan.planId -cne $PlanId){throw 'PlanChanged'}
    # Re-evaluate current metadata and sources immediately before exclusive create.
    if((Get-ActivationDigest (Get-ActivationNameInventory $Root)) -cne $plan.projectMetadataSha256){throw 'MetadataChanged'}
    foreach($relative in $plan.sourceHashes.Keys){
        if((Get-FileHash -LiteralPath (Join-Path $script:Toolkit $relative)).Hash.ToLowerInvariant() -cne $plan.sourceHashes[$relative]){throw 'SourcesChanged'}
    }
    Assert-ActivationPath $Root
    $path=Join-Path $Root 'AGENTS.md';$bytes=$script:Utf8.GetBytes($plan.content);$created=$false
    try{
        $stream=[IO.File]::Open($path,'CreateNew','ReadWrite','None')
        $created=$true
        try{
            $stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)
            $stream.Position=0
            if($stream.Length -ne $bytes.Length -or [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)).ToLowerInvariant() -cne $plan.contentSha256){throw 'GuideWriteMismatch'}
        }finally{$stream.Dispose()}
        $after=Get-ActivationNameInventory $Root
        if(!$after.ContainsKey('AGENTS.md') -or $after['AGENTS.md'].directory){throw 'GuideWriteMismatch'}
        [void]$after.Remove('AGENTS.md')
        if((Get-ActivationDigest $after) -cne $plan.projectMetadataSha256){throw 'MetadataChangedAfterWrite'}
        foreach($relative in $plan.sourceHashes.Keys){
            if((Get-FileHash -LiteralPath (Join-Path $script:Toolkit $relative)).Hash.ToLowerInvariant() -cne $plan.sourceHashes[$relative]){throw 'SourcesChangedAfterWrite'}
        }
    }catch{
        # Never delete/restore a newly created or partial file after failure.
        $_.Exception.Data['outputDisposition']=if($created){'createdFileRetainedForReview'}else{'noFileCreatedByThisCall'}
        throw
    }
    [ordered]@{schemaVersion=1;state='guideWritten';mode='explicitGuideApply';root=$Root;path='AGENTS.md'
        selectedEntry=$plan.selectedEntry;planId=$PlanId;sha256=$plan.contentSha256;byteLength=$bytes.Length
        projectMetadataPreserved=$true;projectContentRead=$false;parentGuides='notInspected';effectiveInstructions='unverified'
        compilerVersionVerified=$false;approvalGranted=$false;executionEnabled=$false;autoMutation=$false
        implicitActivationObserved=$false;planIdIsAuthorization=$false;osIsolationProvided=$false}
}
