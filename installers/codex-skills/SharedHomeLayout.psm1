# Shared-home layout candidate confined to synthetic Runs. Never accepts an actual home path.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot 'SyntheticSkillSet.psm1'
if ((Get-FileHash -LiteralPath $path).Hash -cne '8816C35CB753296BD54AF7AE954C76200F5205CF34842EA563CADAF837D324C3') { throw 'SkillSetDependencyMismatch' }
$script:SkillSet = Import-Module $path -Scope Local -PassThru

function Get-D93SharedLayout {
    param([Parameter(Mandatory)][string]$Run)
    & $script:SkillSet {
        param($run)
        if ($run -cnotmatch '\Ar[0-9a-f]{16}\z') { throw 'SyntheticRunRequired' }
        $base = Resolve-LcRoot (Join-LcPath $script:FixtureRoot $run)
        if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($base)).DriveFormat -cne 'NTFS') { throw 'NtfsRequired' }
        $root = Resolve-LcRoot (Join-LcPath $base 'root')
        $manager = Join-LcPath $root '.codex-dev-toolkit/codex-skills'
        $state = Join-LcPath $manager 'state'
        $files = [ordered]@{}
        foreach ($key in $script:Targets.Keys) {
            $files[$key] = Join-LcPath $root ('.agents/skills/'+$script:Targets[$key])
            if (($files[$key]+'.stage').Length -gt 248) { throw 'PathLengthUnsupported' }
        }
        if (($state+'\0001\f17-original.bin').Length -gt 248) { throw 'PathLengthUnsupported' }
        $paths = [ordered]@{base=$base;root=$root;manager=$manager;state=$state;files=$files
            lock=(Join-LcPath $manager 'lifecycle.lock');peerSkills=(Join-LcPath $root '.codex/skills')}
        Assert-SkillSetPaths $paths
        $paths
    } $Run
}

function Get-D93SharedPreflight {
    param([Parameter(Mandatory)][string]$Run)
    $report = [ordered]@{status='unknown';manualRequired=$true;mutationSupported=$false;actualScopeSupported=$false
        sharedParent=$true;reason=$null;paths=$null;parents=$null}
    try {
        $paths = Get-D93SharedLayout -Run $Run
        $report.paths = $paths
        $result = & $script:SkillSet {
            param($paths)
            if (Test-Path -LiteralPath $paths.lock) { throw 'LockPresent' }
            Assert-SkillSetPeer $paths
            if (Test-Path -LiteralPath (Join-LcPath $paths.manager 'namespace.json')) {
                $null = Get-SkillSetNamespace $paths
            } elseif ((Test-Path -LiteralPath $paths.manager) -and !(Test-Path -LiteralPath $paths.state)) { throw 'UnownedManagerDirectory' }
            elseif (Test-Path -LiteralPath $paths.manager) { Assert-SkillSetDirectory $paths.manager @('state') }
            $state = Read-SkillSetLedger $paths @{}
            Assert-SkillSetCurrent $paths $state.files -RejectUnowned:($state.status -ceq 'absent')
            $parents = [ordered]@{}
            foreach ($key in $script:Targets.Keys) {
                $parents[$key] = Get-V2ParentSecurity $paths.files[$key]
                if ($parents[$key].status -cne 'observed') { throw 'SecurityUnavailable' }
            }
            $parents.state = Get-V2ParentSecurity (Join-LcPath $paths.state 'probe')
            if ($parents.state.status -cne 'observed') { throw 'SecurityUnavailable' }
            if (Test-Path -LiteralPath $paths.lock) { throw 'LockPresent' }
            [ordered]@{status=$state.status;parents=$parents}
        } $paths
        $report.status = $result.status
        $report.parents = $result.parents
        $report.manualRequired = $false
    } catch { $report.reason = $_.Exception.Message }
    $report
}

function Initialize-D94SharedNamespace {
    param([Parameter(Mandatory)][string]$Run)
    Initialize-SkillSetNamespace -Paths (Get-D93SharedLayout $Run)
}

function Initialize-SkillSetNamespace {
    param([Parameter(Mandatory)]$Paths)
    $prepared = & $script:SkillSet {
        param($paths)
        Assert-SkillSetPaths $paths
        Assert-SkillSetPeer $paths
        Assert-SkillSetCurrent $paths (New-SkillSetNullMap) -RejectUnowned
        if (Test-Path -LiteralPath $paths.manager) { throw 'ManagerNamespaceExists' }
        $parentSecurity = Get-V2ParentSecurity (Join-LcPath $paths.manager 'namespace.json')
        if ($parentSecurity.status -cne 'observed') { throw 'SecurityUnavailable' }
        $parent = [IO.Path]::GetDirectoryName($paths.manager)
        Assert-V2ParentSecurity $parentSecurity
        $null = [IO.Directory]::CreateDirectory($parent)
        Assert-LcPath $parent -Required
        $stage = Join-LcPath $parent ('codex-skills.stage-'+[guid]::NewGuid().ToString('N'))
        if (Test-Path -LiteralPath $stage) { throw 'NamespaceStageExists' }
        $null = [IO.Directory]::CreateDirectory($stage)
        Assert-SkillSetDirectory $stage @()
        $record = [ordered]@{schemaVersion=1;scope=(Get-SkillSetEffectiveScopeName $paths);root=$paths.root;manager=$paths.manager;namespaceId=[guid]::NewGuid().ToString('N')}
        if ($paths.Contains('userScopeHash')) { $record.userScopeHash = $paths.userScopeHash }
        if ($paths.Contains('portableScopeHash')) { $record.portableScopeHash = $paths.portableScopeHash }
        if ($paths.Contains('currentUserScopeHash')) { $record.currentUserScopeHash = $paths.currentUserScopeHash }
        Write-V2NewJson (Join-LcPath $stage 'namespace.json') $record
        $stagedFile = Get-SkillSetEvidence (Join-LcPath $stage 'namespace.json')
        Assert-SkillSetEqual $record (Read-SkillSetRecord (Join-LcPath $stage 'namespace.json')) 'NamespaceStageChanged'
        Assert-V2ParentSecurity $parentSecurity
        Assert-SkillSetPeer $paths
        Assert-SkillSetCurrent $paths (New-SkillSetNullMap) -RejectUnowned
        [ordered]@{stage=$stage;record=$record;file=$stagedFile;parentSecurity=$parentSecurity}
    } $paths
    $namespace = Publish-D94SharedNamespace $paths $prepared
    [ordered]@{status='initialized';namespace=$namespace;actualScopeSupported=(& $script:SkillSet {param($p);Test-SkillSetActualScope $p} $Paths)}
}

function Publish-D94SharedNamespace($Paths,$Prepared) {
    & $script:SkillSet {
        param($paths,$prepared)
        Assert-SkillSetPaths $paths
        if ([IO.Path]::GetDirectoryName($prepared.stage) -cne [IO.Path]::GetDirectoryName($paths.manager) -or
            [IO.Path]::GetFileName($prepared.stage) -cnotmatch '\Acodex-skills\.stage-[0-9a-f]{32}\z') { throw 'SyntheticNamespaceStageRequired' }
        Assert-V2ParentSecurity $prepared.parentSecurity
        Assert-SkillSetPeer $paths
        Assert-SkillSetCurrent $paths (New-SkillSetNullMap) -RejectUnowned
        Assert-SkillSetDirectory $prepared.stage @('namespace.json')
        $marker = Join-LcPath $prepared.stage 'namespace.json'
        Assert-SkillSetEqual $prepared.record (Read-SkillSetRecord $marker) 'NamespaceStageChanged'
        Assert-SkillSetEqual $prepared.file (Get-SkillSetEvidence $marker) 'NamespaceStageIdentityChanged'
        Assert-LcPath $paths.manager
        # Move refuses an existing destination; failure leaves the stage as evidence.
        [IO.Directory]::Move($prepared.stage,$paths.manager)
        $namespace = Get-SkillSetNamespace $paths
        Assert-SkillSetEqual $prepared.record $namespace.record 'NamespacePublicationMismatch'
        Assert-SkillSetEqual $prepared.file $namespace.file 'NamespacePublicationIdentityMismatch'
        $namespace
    } $Paths $Prepared
}

function Get-D94SharedPlan {
    param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$Operation,[string]$Package)
    $paths = Get-D93SharedLayout $Run
    & $script:SkillSet {
        param($paths,$operation,$package)
        New-SkillSetPathPlan -Paths $paths -Operation $operation -Package $package
    } $paths $Operation $Package
}

function Invoke-D94SharedApply {
    param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$Operation,[string]$Package,
        [Parameter(Mandatory)][string]$PlanId)
    $paths = Get-D93SharedLayout $Run
    & $script:SkillSet {
        param($paths,$operation,$package,$planId)
        Invoke-SkillSetPathApply -Paths $paths -Operation $operation -Package $package -PlanId $planId
    } $paths $Operation $Package $PlanId
}

Export-ModuleMember -Function Get-D93SharedLayout,Get-D93SharedPreflight,Initialize-D94SharedNamespace,Get-D94SharedPlan,Invoke-D94SharedApply
