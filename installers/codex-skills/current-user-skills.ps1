[CmdletBinding()]
param(
    [ValidateSet('scope','status','plan','apply','backup-plan','backup','recovery-plan','abort',IgnoreCase=$false)][string]$Action='status',
    [string]$HomePath,[string]$UserSid,[string]$ComputerName,[string]$PackageRoot,
    [string]$ScopeFile,[string]$ScopeSha256,
    [ValidateSet('initialize','install','update','restore','uninstall',IgnoreCase=$false)][string]$Operation,
    [string]$Package,[string]$PackageSha256,[string]$PlanId,[string]$Backup,[string]$ReceiptSha256
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
try{
    Import-Module "$PSScriptRoot/CurrentUserSkillSet.psm1" -Force
    if($Action -ceq 'scope'){
        if(!$HomePath -or !$UserSid -or !$ComputerName -or !$PackageRoot){throw 'ExplicitCurrentUserIdentityRequired'}
        if($ScopeFile -or $ScopeSha256 -or $Operation -or $Package -or $PackageSha256 -or $PlanId -or $Backup -or $ReceiptSha256){throw 'UnexpectedScopeArgument'}
        $result=New-CurrentUserSkillScopeDocument -HomePath $HomePath -UserSid $UserSid -ComputerName $ComputerName -PackageRoot $PackageRoot
    }else{
        if($HomePath -or $UserSid -or $ComputerName -or $PackageRoot){throw 'ScopeDocumentRequiredForOperation'}
        if(!$ScopeFile -or !$ScopeSha256){throw 'ExplicitScopeAndFingerprintRequired'}
        $parameters=@{ScopeFile=$ScopeFile;ScopeSha256=$ScopeSha256}
        if($Action -ceq 'status'){
            if($Operation -or $Package -or $PackageSha256 -or $PlanId -or $Backup -or $ReceiptSha256){throw 'UnexpectedStatusArgument'}
            $result=Get-CurrentUserSkillStatus @parameters
        }elseif($Action -cin 'recovery-plan','abort'){
            if($Operation -or $Package -or $PackageSha256 -or $Backup -or $ReceiptSha256){throw 'UnexpectedRecoveryArgument'}
            if($Action -ceq 'recovery-plan'){
                if($PlanId){throw 'UnexpectedPlanId'}
                $result=Get-CurrentUserSkillRecoveryPlan @parameters
            }else{
                if(!$PlanId){throw 'ExplicitPlanIdRequired'}
                $result=Invoke-CurrentUserSkillAbort @parameters -PlanId $PlanId
            }
        }elseif($Action -cin 'plan','apply'){
            if(!$Operation){throw 'ExplicitOperationRequired'}
            if($Backup -or $ReceiptSha256){throw 'UnexpectedBackupArgument'}
            $parameters.Operation=$Operation;$parameters.Package=$Package;$parameters.PackageSha256=$PackageSha256
            if($Action -ceq 'plan'){
                if($PlanId){throw 'UnexpectedPlanId'}
                $result=Get-CurrentUserSkillPlan @parameters
            }else{
                if(!$PlanId){throw 'ExplicitPlanIdRequired'}
                $result=Invoke-CurrentUserSkillApply @parameters -PlanId $PlanId
            }
        }else{
            if($Operation -or $Package -or $PackageSha256){throw 'UnexpectedOperationArgument'}
            if(!$Backup){throw 'ExplicitBackupIdRequired'}
            if($Action -ceq 'backup-plan'){
                if($PlanId -or $ReceiptSha256){throw 'UnexpectedBackupApplyArgument'}
                $result=Get-CurrentUserSkillBackupPlan @parameters -Backup $Backup
            }else{
                if(!$PlanId -or !$ReceiptSha256){throw 'ExplicitBackupPlanAndReceiptRequired'}
                $result=Invoke-CurrentUserSkillBackup @parameters -Backup $Backup -PlanId $PlanId -ReceiptSha256 $ReceiptSha256
            }
        }
    }
    $result|ConvertTo-Json -Depth 60
    if(($Action -ceq 'status' -and ($result.status -ceq 'unknown' -or $result.manualRequired)) -or
        ($Action -ceq 'recovery-plan' -and $result.manualRequired)){exit 1}
    exit 0
}catch{
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}
