# Explicit current-host scope. No environment-selected destination or existing namespace adoption.
function Assert-CurrentUserCanonicalPath([string]$Path) {
    if($Path -cnotmatch '\A[A-Z]:\\[^\r\n]+[^\\]\z' -or [IO.Path]::GetFullPath($Path) -cne $Path){throw 'CanonicalCurrentUserPathRequired'}
    Assert-LcPath $Path
}
function Test-CurrentUserPathWithin([string]$Path,[string]$Parent) {
    $Path -ieq $Parent -or $Path.StartsWith($Parent+'\',[StringComparison]::OrdinalIgnoreCase)
}
function Assert-CurrentUserLocations([string]$HomePath,[string]$PackageRoot) {
    Assert-CurrentUserCanonicalPath $HomePath
    Assert-CurrentUserCanonicalPath $PackageRoot
    if(Test-CurrentUserPathWithin $HomePath $PackageRoot){throw 'CurrentUserPathOverlap'}
    $runtime=[IO.Path]::GetDirectoryName($PSScriptRoot)
    if((Test-CurrentUserPathWithin $PackageRoot $runtime) -or (Test-CurrentUserPathWithin $runtime $PackageRoot)){throw 'CurrentUserRuntimeOverlap'}
    foreach($relative in '.agents','.codex','.codex-dev-toolkit'){
        $managed=Join-LcPath $HomePath $relative
        if((Test-CurrentUserPathWithin $PackageRoot $managed) -or (Test-CurrentUserPathWithin $managed $PackageRoot)){throw 'CurrentUserPathOverlap'}
    }
}
function Get-CurrentUserSkillParents([string]$HomePath,[string]$PackageRoot) {
    @(foreach($path in @($PackageRoot)+@(Get-SkillSetUserParentPaths $HomePath)){
        if(!(Test-Path -LiteralPath $path -PathType Container)){throw 'CurrentUserParentMissingHeld'}
        Get-PortableSkillDirectory $path
    })
}
function Assert-CurrentUserHost([string]$HomePath,[string]$UserSid,[string]$ComputerName) {
    $observed=Get-PortableSkillHost
    if($HomePath -cne $observed.profile){throw 'CurrentUserProfileMismatch'}
    if($UserSid -cne $observed.sid -or $ComputerName -cne $observed.computer){throw 'CurrentUserHostMismatch'}
}
function Resolve-CurrentUserSkillPaths($Scope,[string]$ScopeFile,[string]$ScopeSha256,[string]$PackageSha256) {
    $root=$Scope.home
    $manager=Join-LcPath $root '.codex-dev-toolkit/codex-skills'
    $files=[ordered]@{}
    foreach($key in $script:Targets.Keys){
        $files[$key]=Join-LcPath $root ('.agents/skills/'+$script:Targets[$key])
        if(($files[$key]+'.stage').Length -gt 248){throw 'PathLengthUnsupported'}
    }
    $state=Join-LcPath $manager 'state'
    if(($state+'\0001\f17-original.bin').Length -gt 248){throw 'PathLengthUnsupported'}
    if($PackageSha256){$PackageSha256=ConvertTo-V2Hash $PackageSha256}
    [ordered]@{base=$Scope.packageRoot;root=$root;manager=$manager;state=$state;files=$files
        lock=(Join-LcPath $manager 'lifecycle.lock');peerSkills=(Join-LcPath $root '.codex/skills')
        currentUserScopeFile=$ScopeFile;currentUserScopeHash=(ConvertTo-V2Hash $ScopeSha256);currentUserPackageHash=$PackageSha256}
}
function Read-CurrentUserSkillScope([string]$ScopeFile,[string]$ScopeSha256) {
    Assert-CurrentUserCanonicalPath $ScopeFile
    if([IO.Path]::GetFileName($ScopeFile) -cne 'current-user-scope.json'){throw 'CurrentUserScopePathRequired'}
    $before=Get-V2File $ScopeFile
    if(!$before -or $before.byteLength -gt 1MB){throw 'CurrentUserScopeMissingOrTooLarge'}
    if(!(Test-V2Hash $before.sha256 $ScopeSha256)){throw 'ScopeFingerprintMismatch'}
    $scope=Read-SkillSetRecord $ScopeFile
    Assert-V2Fields $scope @('schemaVersion','scope','deploymentId','home','packageRoot','userSid','computerName','parents','initialState')
    foreach($field in 'scope','deploymentId','home','packageRoot','userSid','computerName','initialState'){
        if($scope[$field] -isnot [string]){throw 'CurrentUserScopeFieldType'}
    }
    if($scope.schemaVersion -isnot [long] -or $scope.schemaVersion -ne 1 -or $scope.scope -cne 'current-user' -or
        $scope.initialState -cne 'absent' -or $scope.deploymentId -cnotmatch '\A[0-9a-f]{32}\z' -or
        $scope.userSid -cnotmatch '\AS-1-[0-9-]+\z' -or !$scope.computerName){throw 'CurrentUserScopeInvalid'}
    Assert-CurrentUserLocations $scope.home $scope.packageRoot
    if((Join-LcPath $scope.packageRoot 'current-user-scope.json') -cne $ScopeFile){throw 'CurrentUserScopePathMismatch'}
    if(!(Test-V2Hash (Get-V2Digest $scope) $ScopeSha256)){throw 'NoncanonicalScope'}
    Assert-CurrentUserHost $scope.home $scope.userSid $scope.computerName
    foreach($path in $scope.home,$scope.packageRoot){
        if([IO.DriveInfo]::new([IO.Path]::GetPathRoot($path)).DriveFormat -cne 'NTFS'){throw 'NtfsRequired'}
    }
    Assert-SkillSetEqual $scope.parents (Get-CurrentUserSkillParents $scope.home $scope.packageRoot) 'CurrentUserParentChanged'
    if(!(Test-V2Hash (Get-V2File $ScopeFile).sha256 $ScopeSha256)){throw 'ScopeChangedDuringRead'}
    $scope
}
function Assert-CurrentUserSkillPaths($Paths) {
    $scope=Read-CurrentUserSkillScope $Paths.currentUserScopeFile $Paths.currentUserScopeHash
    $expected=Resolve-CurrentUserSkillPaths $scope $Paths.currentUserScopeFile $Paths.currentUserScopeHash $Paths.currentUserPackageHash
    Assert-SkillSetEqual $expected $Paths 'CurrentUserLayoutMismatch'
}
function Get-ExplicitSkillPaths([string]$Kind,[string]$File,[string]$Hash,[string]$PackageHash) {
    if($Kind -ceq 'portable-synthetic'){
        $scope=Read-PortableSkillScope $File $Hash
        return Resolve-PortableSkillPaths $scope $File $Hash $PackageHash
    }
    if($Kind -ceq 'current-user'){
        $scope=Read-CurrentUserSkillScope $File $Hash
        return Resolve-CurrentUserSkillPaths $scope $File $Hash $PackageHash
    }
    throw 'ExplicitScopeKindRequired'
}
function Get-SkillSetEffectiveScopeName($Paths) {
    if($Paths.Contains('currentUserScopeHash')){return 'current-user'}
    Get-SkillSetScopeName $Paths
}
function Test-SkillSetActualScope($Paths) {
    $Paths.Contains('currentUserScopeHash') -or $Paths.Contains('userScopeHash')
}
