# Current-user intent-only abort. This never restores or deletes payload/state.
function Get-SkillSetBeforeDirectories($Paths) {
    @(foreach($path in (Get-SkillSetBeforeDirectoryPaths $Paths)){
        Assert-LcPath $path
        if(Test-Path -LiteralPath $path){
            $identity=Get-PortableSkillDirectory $path
            $item=Get-Item -LiteralPath $path -Force
            [ordered]@{path=$path;present=$true;identity=$identity;lastWriteTimeUtc=('utc='+$item.LastWriteTimeUtc.ToString('o'))
                entries=@(Get-V2Sorted @(Get-ChildItem -LiteralPath $path -Force|ForEach-Object Name))}
        }else{[ordered]@{path=$path;present=$false;identity=$null;lastWriteTimeUtc=$null;entries=@()}}
    })
}
function Assert-SkillSetRecoveryIntent($Paths,$Intent) {
    if(!$Paths.Contains('currentUserScopeHash') -or $Intent.schemaVersion -ne 102 -or
        $Intent.recoveryContract -cne 'intent-only-abort-v1'){throw 'IntentRecoveryUnsupported'}
    if($Intent.beforeDirectories -isnot [array]){throw 'InvalidBeforeDirectories'}
    $expectedPaths=@(Get-SkillSetBeforeDirectoryPaths $Paths)
    if($Intent.beforeDirectories.Count -ne $expectedPaths.Count){throw 'InvalidBeforeDirectories'}
    for($i=0;$i -lt $expectedPaths.Count;$i++){
        $row=$Intent.beforeDirectories[$i]
        Assert-V2Fields $row @('path','present','identity','lastWriteTimeUtc','entries')
        if($row.path -cne $expectedPaths[$i] -or $row.present -isnot [bool] -or $row.entries -isnot [array]){throw 'InvalidBeforeDirectories'}
        if(!$row.present){if($null -ne $row.identity -or $null -ne $row.lastWriteTimeUtc -or $row.entries.Count){throw 'InvalidBeforeDirectories'}}
        else{
            Assert-V2Fields $row.identity @('path','fileId','ownerSid','dacl','attributes','creationTimeUtc')
            foreach($field in 'path','fileId','ownerSid','dacl','creationTimeUtc'){
                if($row.identity[$field] -isnot [string]){throw 'InvalidBeforeDirectories'}
            }
            if($row.identity.path -cne $row.path -or $row.identity.fileId -cnotmatch '\A[0-9a-f]{32}\z' -or
                $row.identity.ownerSid -cnotmatch '\AS-1-[0-9-]+\z' -or !$row.identity.dacl -or
                $row.identity.attributes -isnot [long] -or $row.identity.creationTimeUtc -cnotmatch '\Autc=' -or
                $row.lastWriteTimeUtc -isnot [string] -or $row.lastWriteTimeUtc -cnotmatch '\Autc='){throw 'InvalidBeforeDirectories'}
            if(@($row.entries|Where-Object{$_ -isnot [string]}).Count){throw 'InvalidBeforeDirectories'}
        }
    }
}
function Get-SkillSetBeforeDirectoryPaths($Paths) {
    $directories=[Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    $null=$directories.Add((Join-LcPath $Paths.root '.agents/skills'))
    foreach($target in $Paths.files.Values){
        $dir=[IO.Path]::GetDirectoryName($target);$null=$directories.Add($dir)
        if([IO.Path]::GetFileName($dir) -ceq 'references'){$null=$directories.Add([IO.Path]::GetDirectoryName($dir))}
    }
    @($directories)
}
function Write-SkillSetPreparationFence($Intent,[string]$Dir) {
    Write-V2NewJson (Join-LcPath $Dir 'preparation-started.json') ([ordered]@{schemaVersion=102;phase='preparationStarted';intentSha256=(Get-V2Digest $Intent)})
}
function Assert-SkillSetPreparationFence($Intent,[string]$Dir) {
    $expected=[ordered]@{schemaVersion=102;phase='preparationStarted';intentSha256=(Get-V2Digest $Intent)}
    Assert-SkillSetEqual $expected (Read-SkillSetRecord (Join-LcPath $Dir 'preparation-started.json')) 'PreparationFenceChanged'
}
function New-SkillSetAbortProof($Paths,$Prior,$Intent,[string]$Dir,[switch]$Aborted,[switch]$UnderLock) {
    Assert-SkillSetRecoveryIntent $Paths $Intent
    $names=@('intent.json');$failure=$null
    $failurePath=Join-LcPath $Dir 'failure.json'
    if(Test-Path -LiteralPath $failurePath){
        $record=Read-SkillSetRecord $failurePath
        Assert-V2Fields $record @('phase','error')
        if($record.phase -cne 'manualRequired' -or $record.error -isnot [string]){throw 'InvalidFailureRecord'}
        $failure=Get-SkillSetEvidence $failurePath;$names+='failure.json'
    }
    if($Aborted){$names+='aborted.json'}
    Assert-SkillSetDirectory $Dir $names
    $normalized=[ordered]@{};foreach($key in $Paths.Keys){$normalized[$key]=$Paths[$key]};$normalized.currentUserPackageHash=''
    $plan=[ordered]@{schemaVersion=102;action='abortIntentOnly';paths=$normalized;transaction=$Intent.transaction;prior=$Prior
        intentEvidence=(Get-SkillSetEvidence (Join-LcPath $Dir 'intent.json'));failureEvidence=$failure
        directory=(Get-PortableSkillDirectory $Dir);namespace=(Get-SkillSetNamespace $Paths -UnderLock:$UnderLock)
        beforeDirectories=$Intent.beforeDirectories;manualRequired=$false;applySupported=$true;payloadChanges=0}
    $plan.planId=Get-V2Digest $plan
    $plan
}
function New-SkillSetAbortRecord($Plan) {
    [ordered]@{schemaVersion=102;phase='aborted';transaction=$Plan.transaction;planId=$Plan.planId
        intentEvidence=$Plan.intentEvidence;failureEvidence=$Plan.failureEvidence
        priorReceipt=$Plan.prior.receipt;priorIndex=$Plan.prior.index;beforeDirectoriesSha256=(Get-V2Digest $Plan.beforeDirectories)}
}
function Assert-SkillSetAborted($Paths,$Prior,$Intent,[string]$Dir) {
    $proof=New-SkillSetAbortProof $Paths $Prior $Intent $Dir -Aborted -UnderLock:(Test-Path -LiteralPath $Paths.lock)
    Assert-SkillSetEqual (New-SkillSetAbortRecord $proof) (Read-SkillSetRecord (Join-LcPath $Dir 'aborted.json')) 'AbortedRecordChanged'
}
function New-SkillSetIntentAbortPlan($Paths,[switch]$UnderLock) {
    if(!$Paths.Contains('currentUserScopeHash')){throw 'IntentRecoveryUnsupported'}
    Assert-SkillSetPaths $Paths
    Assert-PortableSkillNamespaceParent $Paths
    if(!$UnderLock -and (Test-Path -LiteralPath $Paths.lock)){throw 'LockPresent'}
    Assert-SkillSetPeer $Paths
    $report=@{}
    $prior=Read-SkillSetLedger $Paths $report -AllowIntentOnly
    if(!$report.Contains('pending')){throw 'NoRecoverableIntent'}
    $pending=$report.pending
    Assert-SkillSetCurrent $Paths $prior.files -RejectUnowned:($prior.status -ceq 'absent')
    Assert-SkillSetEqual $pending.intent.beforeDirectories (Get-SkillSetBeforeDirectories $Paths) 'BeforeDirectoriesChanged'
    foreach($parent in $pending.intent.parents.Values){Assert-V2ParentSecurity $parent}
    Assert-V2ParentSecurity $pending.intent.stateParent
    $plan=New-SkillSetAbortProof $Paths $prior $pending.intent $pending.dir -UnderLock:$UnderLock
    Assert-SkillSetPaths $Paths
    if(!$UnderLock -and (Test-Path -LiteralPath $Paths.lock)){throw 'LockPresent'}
    $plan
}
function Invoke-SkillSetIntentAbort($Paths,[string]$PlanId) {
    $before=New-SkillSetIntentAbortPlan $Paths
    if(!(Test-V2Hash $PlanId $before.planId)){throw 'AbortPlanChanged'}
    $lock=[IO.FileStream]::new($Paths.lock,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
    try{
        $plan=New-SkillSetIntentAbortPlan $Paths -UnderLock
        if(!(Test-V2Hash $PlanId $plan.planId)){throw 'AbortPlanChanged'}
        # The complete proof was freshly observed again under the exclusive lock.
        Assert-SkillSetEqual $before $plan 'AbortPlanChanged'
        Write-V2NewJson (Join-LcPath $Paths.state ($plan.transaction+'/aborted.json')) (New-SkillSetAbortRecord $plan)
        $state=Read-SkillSetLedger $Paths @{}
        Assert-SkillSetCurrent $Paths $state.files -RejectUnowned:($state.status -ceq 'absent')
        [ordered]@{status='aborted';transaction=$plan.transaction;previousStatus=$state.status;cursor=$state.cursor
            lastCommitted=$state.index;payloadChanges=0;requiresNewPlan=$true;planId=$plan.planId}
    }finally{$lock.Dispose()}
}
