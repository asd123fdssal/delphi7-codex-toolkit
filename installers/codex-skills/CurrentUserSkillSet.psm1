# Explicit current-user adapter. Host identity and HOME require reviewed scope approval.
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$sharedPath=Join-Path $PSScriptRoot 'SharedHomeLayout.psm1'
if((Get-FileHash -LiteralPath $sharedPath).Hash -cne '3B2B5966DE78503465B63A511FD70A358ABC9C42B52603963A339F9D878B7473'){throw 'CurrentUserAdapterDependencyMismatch'}
$script:Shared=Import-Module $sharedPath -Scope Local -PassThru
$script:Core=& $script:Shared {$script:SkillSet}

$script:ExplicitScopeKind='current-user'
$explicitPath=Join-Path $PSScriptRoot 'ExplicitSkillSet.ps1'
if((Get-FileHash -LiteralPath $explicitPath).Hash -cne 'C644B9F5A79D9A487F85F69216CDF0C53F6CC2DC8660D21BAB54DB924B5301A9'){throw 'ExplicitAdapterDependencyMismatch'}
. $explicitPath
function New-CurrentUserSkillScopeDocument {
    param([Parameter(Mandatory)][string]$HomePath,[Parameter(Mandatory)][string]$UserSid,
        [Parameter(Mandatory)][string]$ComputerName,[Parameter(Mandatory)][string]$PackageRoot)
    & $script:Core {
        param($homePath,$sid,$computer,$packageRoot)
        Assert-CurrentUserLocations $homePath $packageRoot
        Assert-CurrentUserHost $homePath $sid $computer
        $parents=Get-CurrentUserSkillParents $homePath $packageRoot
        $scopeFile=Join-LcPath $packageRoot 'current-user-scope.json'
        if(Test-Path -LiteralPath $scopeFile){throw 'CurrentUserScopeExists'}
        $document=[ordered]@{schemaVersion=1;scope='current-user';deploymentId=[guid]::NewGuid().ToString('N')
            home=$homePath;packageRoot=$packageRoot;userSid=$sid;computerName=$computer;parents=$parents;initialState='absent'}
        $paths=Resolve-CurrentUserSkillPaths $document $scopeFile ('0'*64) ''
        if(Test-Path -LiteralPath $paths.manager){throw 'ManagerNamespaceExists'}
        Assert-PortableSkillNamespaceParent $paths
        Assert-SkillSetPeer $paths
        Assert-SkillSetCurrent $paths (New-SkillSetNullMap) -RejectUnowned
        [ordered]@{document=$document;canonicalJson=(Get-V2Json $document);scopeSha256=(Get-V2Digest $document)
            scopeFile=$scopeFile;requiresReview=$true;actualScopeSupported=$true;mutation=$false}
    } $HomePath $UserSid $ComputerName $PackageRoot
}
function Get-CurrentUserSkillPlan {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,
        [Parameter(Mandatory)][ValidateSet('initialize','install','update','restore','uninstall',IgnoreCase=$false)][string]$Operation,
        [string]$Package,[string]$PackageSha256)
    Get-ExplicitSkillPlan @PSBoundParameters
}
function Invoke-CurrentUserSkillApply {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,
        [Parameter(Mandatory)][ValidateSet('initialize','install','update','restore','uninstall',IgnoreCase=$false)][string]$Operation,
        [string]$Package,[string]$PackageSha256,[Parameter(Mandatory)][string]$PlanId)
    Invoke-ExplicitSkillApply @PSBoundParameters
}
function Get-CurrentUserSkillBackupPlan {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,[Parameter(Mandatory)][string]$Backup)
    Get-ExplicitSkillBackupPlan @PSBoundParameters
}
function Invoke-CurrentUserSkillBackup {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,[Parameter(Mandatory)][string]$Backup,
        [Parameter(Mandatory)][string]$PlanId,[Parameter(Mandatory)][string]$ReceiptSha256)
    Invoke-ExplicitSkillBackup @PSBoundParameters
}
function Get-CurrentUserSkillStatus {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256)
    Get-ExplicitSkillStatus @PSBoundParameters
}
function Get-CurrentUserSkillRecoveryPlan {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256)
    & $script:Core {
        param($file,$hash)
        $paths=Get-ExplicitSkillPaths 'current-user' $file $hash ''
        try { New-SkillSetIntentAbortPlan $paths }
        catch {
            if($_.Exception.Message -cne 'PreparationAlreadyStarted'){throw}
            # This guard observes a fence boundary, not a verified payload/publication state.
            [ordered]@{status='manualRequired';action='none';manualRequired=$true;applySupported=$false
                reason='PreparationAlreadyStarted';phase='preparationOrPublication';stateVerified=$false}
        }
    } $ScopeFile $ScopeSha256
}
function Invoke-CurrentUserSkillAbort {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,[Parameter(Mandatory)][string]$PlanId)
    & $script:Core {
        param($file,$hash,$planId)
        $paths=Get-ExplicitSkillPaths 'current-user' $file $hash ''
        Invoke-SkillSetIntentAbort $paths $planId
    } $ScopeFile $ScopeSha256 $PlanId
}
Export-ModuleMember -Function New-CurrentUserSkillScopeDocument,Get-CurrentUserSkillPlan,Invoke-CurrentUserSkillApply,Get-CurrentUserSkillBackupPlan,Invoke-CurrentUserSkillBackup,Get-CurrentUserSkillStatus,Get-CurrentUserSkillRecoveryPlan,Invoke-CurrentUserSkillAbort
