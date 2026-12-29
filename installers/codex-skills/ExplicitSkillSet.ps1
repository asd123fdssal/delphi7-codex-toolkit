# Shared explicit-scope adapter body; runtime kind is fixed by the importing module.
function Get-ExplicitSkillPlan {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,
        [Parameter(Mandatory)][ValidateSet('initialize','install','update','restore','uninstall',IgnoreCase=$false)][string]$Operation,
        [string]$Package,[string]$PackageSha256)
    & $script:Core {
        param($scopeFile,$scopeHash,$operation,$package,$packageHash,$kind)
        $paths=Get-ExplicitSkillPaths $kind $scopeFile $scopeHash $packageHash
        Assert-PortableSkillNamespaceParent $paths
        if($operation -ceq 'uninstall'){
            if($package -or $packageHash){throw 'UnexpectedPackage'}
        } elseif(!$package -or !$packageHash){throw 'ExplicitPackageFingerprintRequired'}
        if($operation -cne 'initialize'){
            return New-SkillSetPathPlan -Paths $paths -Operation $operation -Package $package
        }
        Assert-SkillSetPaths $paths
        if(Test-Path -LiteralPath $paths.manager){throw 'ManagerNamespaceExists'}
        Assert-SkillSetPeer $paths
        Assert-SkillSetCurrent $paths (New-SkillSetNullMap) -RejectUnowned
        $p=Read-SkillSetPackage $paths $package
        if($package -cnotmatch '\Ap[0-9]{1,3}\z'){throw 'InitialPackageRequired'}
        $parent=Get-V2ParentSecurity (Join-LcPath $paths.manager 'namespace.json')
        if($parent.status -cne 'observed'){throw 'SecurityUnavailable'}
        $plan=[ordered]@{operation='initialize';paths=$paths;package=$p;parent=$parent;actualScopeSupported=($kind -ceq 'current-user')}
        $plan.planId=Get-V2Digest $plan
        $plan
    } $ScopeFile $ScopeSha256 $Operation $Package $PackageSha256 $script:ExplicitScopeKind
}

function Invoke-ExplicitSkillApply {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,
        [Parameter(Mandatory)][ValidateSet('initialize','install','update','restore','uninstall',IgnoreCase=$false)][string]$Operation,
        [string]$Package,[string]$PackageSha256,[Parameter(Mandatory)][string]$PlanId)
    $plan=Get-ExplicitSkillPlan -ScopeFile $ScopeFile -ScopeSha256 $ScopeSha256 -Operation $Operation -Package $Package -PackageSha256 $PackageSha256
    & $script:Core {param($expected,$observed);if(!(Test-V2Hash $expected $observed)){throw 'PortablePlanChanged'}} $PlanId $plan.planId
    if($Operation -ceq 'initialize'){
        return & $script:Shared {param($paths);Initialize-SkillSetNamespace $paths} $plan.paths
    }
    & $script:Core {param($plan,$operation,$package);Invoke-SkillSetPathApply -Paths $plan.paths -Operation $operation -Package $package -PlanId $plan.planId} $plan $Operation $Package
}

function Get-ExplicitSkillBackupPlan {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,[Parameter(Mandatory)][string]$Backup)
    & $script:Core {
        param($file,$hash,$backup,$kind)
        $paths=Get-ExplicitSkillPaths $kind $file $hash ''
        Assert-PortableSkillNamespaceParent $paths
        New-SkillSetBackupPlan -Paths $paths -Backup $backup
    } $ScopeFile $ScopeSha256 $Backup $script:ExplicitScopeKind
}

function Invoke-ExplicitSkillBackup {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256,[Parameter(Mandatory)][string]$Backup,
        [Parameter(Mandatory)][string]$PlanId,[Parameter(Mandatory)][string]$ReceiptSha256)
    & $script:Core {
        param($file,$hash,$backup,$planId,$receipt,$kind)
        $paths=Get-ExplicitSkillPaths $kind $file $hash ''
        Assert-PortableSkillNamespaceParent $paths
        Invoke-SkillSetPathBackup -Paths $paths -Backup $backup -PlanId $planId -ReceiptSha256 $receipt
    } $ScopeFile $ScopeSha256 $Backup $PlanId $ReceiptSha256 $script:ExplicitScopeKind
}

function Get-ExplicitSkillStatus {
    param([Parameter(Mandatory)][string]$ScopeFile,[Parameter(Mandatory)][string]$ScopeSha256)
    & $script:Core {
        param($file,$hash,$kind)
        $report=[ordered]@{status='unknown';manualRequired=$true;applySupported=$false;actualScopeSupported=$false
            transaction=$null;phase='unknown';items=[ordered]@{};paths=$null;reason=$null}
        try{
            $paths=Get-ExplicitSkillPaths $kind $file $hash ''
            Assert-PortableSkillNamespaceParent $paths
            $report.paths=$paths; $report.actualScopeSupported=Test-SkillSetActualScope $paths
            if(Test-Path -LiteralPath $paths.lock){throw 'LockPresent'}
            Assert-SkillSetPeer $paths
            if(Test-Path -LiteralPath $paths.manager){$null=Get-SkillSetNamespace $paths}
            $state=Read-SkillSetLedger $paths $report
            Assert-SkillSetCurrent $paths $state.files -RejectUnowned:($state.status -ceq 'absent')
            if(Test-Path -LiteralPath $paths.lock){throw 'LockPresent'}
            Assert-SkillSetPaths $paths
            $report.status=if($kind -ceq 'current-user' -and $state.status -ceq 'absent' -and (Test-Path -LiteralPath $paths.manager)){'initialized'}else{$state.status};$report.manualRequired=$false
        }catch{$report.reason=$_.Exception.Message}
        $report
    } $ScopeFile $ScopeSha256 $script:ExplicitScopeKind
}
