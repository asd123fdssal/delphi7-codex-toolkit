[CmdletBinding()]
param([ValidateSet('plan','apply',IgnoreCase=$false)][string]$Action='plan',
    [Parameter(Mandatory)][string]$HomePath,[Parameter(Mandatory)][string]$PackageRoot,
    [Parameter(Mandatory)][string]$UserSid,[Parameter(Mandatory)][string]$ComputerName,[string]$PlanId)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
try {
    Import-Module (Join-Path $PSScriptRoot 'ParentBootstrap.psm1') -Force
    $arguments=@{HomePath=$HomePath;PackageRoot=$PackageRoot;UserSid=$UserSid;ComputerName=$ComputerName}
    if($Action -ceq 'apply'){
        if(!$PlanId){throw 'PlanIdRequired'}
        $result=Invoke-ParentBootstrapApply @arguments -PlanId $PlanId
    }else{
        if($PlanId){throw 'UnexpectedPlanId'}
        $result=Get-ParentBootstrapPlan @arguments
    }
    $result|ConvertTo-Json -Depth 30
    if($result.manualRequired){exit 1};exit 0
}catch{[Console]::Error.WriteLine($_.Exception.Message);exit 2}
