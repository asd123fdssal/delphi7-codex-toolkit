[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('plan','apply',IgnoreCase=$false)][string]$Action,
    [Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Target,
    [Parameter(Mandatory)][string]$Task,[string]$Entry,[string]$PlanId)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try{
    Import-Module "$PSScriptRoot/ProjectActivation.psm1" -Force
    if($Action -ceq 'plan'){
        if($PlanId){throw 'PlanIdNotUsedForPlan'}
        $result=Get-ProjectGuidePlan -Root $Root -Target $Target -Task $Task -Entry $Entry
        $code=if($result.state -ceq 'planReady'){0}else{1}
    }else{
        if(!$PlanId){throw 'ExplicitPlanIdRequired'}
        $result=Write-ProjectGuide -Root $Root -Target $Target -Task $Task -Entry $Entry -PlanId $PlanId
        $code=0
    }
}catch{
    $reason=$_.Exception.Message
    if($reason -cnotmatch '\A[A-Za-z][A-Za-z0-9]{1,63}\z'){$reason='GuideOperationFailed'}
    $result=[ordered]@{state='blocked';mode='explicitGuideOperation';reason=$reason
        diagnostic=[ordered]@{type=$_.Exception.GetType().FullName;message=$_.Exception.Message}
        outputDisposition=if($_.Exception.Data.Contains('outputDisposition')){$_.Exception.Data['outputDisposition']}else{'noFileCreatedByThisCall'}
        projectContentRead=$false;compilerVersionVerified=$false;effectiveInstructions='unverified'
        approvalGranted=$false;executionEnabled=$false;autoMutation=$false;implicitActivationObserved=$false
        planIdIsAuthorization=$false;osIsolationProvided=$false}
    $code=2
}
$result.exitCode=$code
ConvertTo-Json -InputObject $result -Depth 35 -Compress -EscapeHandling EscapeNonAscii
exit $code
