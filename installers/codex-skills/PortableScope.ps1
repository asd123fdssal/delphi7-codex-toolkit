# Portable synthetic HOME boundary. No repository fixture or automatic HOME destination.
$nativeIdentityPath=Join-Path $PSScriptRoot 'NativeFileId.ps1'
if((Get-FileHash -LiteralPath $nativeIdentityPath).Hash -cne '095900CAA8DD8B598180DF7E27C54DD9AF22EF17A05308789D2503DAB6CE84D8'){throw 'PortableIdentityDependencyMismatch'}
. $nativeIdentityPath
function Get-PortableSkillHost {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    try { [ordered]@{sid=$identity.User.Value;computer=[Environment]::MachineName;profile=[Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)} }
    finally { $identity.Dispose() }
}
function Get-PortableSkillDirectory([string]$Path) {
    Assert-LcPath $Path -Required
    $item=Get-Item -LiteralPath $Path -Force
    if(!$item.PSIsContainer){throw 'PortableDirectoryRequired'}
    $security=Get-V2ParentSecurity (Join-LcPath $Path 'probe')
    if($security.status -cne 'observed'){throw 'SecurityUnavailable'}
    $id=Get-PortableNativeFileId -Path $Path -Directory
    if($id -isnot [string] -or $id -cnotmatch '\A[0-9a-f]{32}\z'){throw 'DirectoryIdUnavailable'}
    [ordered]@{path=$Path;fileId=$id;ownerSid=$security.ownerSid;dacl=$security.dacl
        attributes=[int]$item.Attributes;creationTimeUtc=('utc='+$item.CreationTimeUtc.ToString('o'))}
}
function Get-PortableSkillParents([string]$Root) {
    $paths=@($Root,(Join-LcPath $Root 'packages')) + @(Get-SkillSetUserParentPaths (Join-LcPath $Root 'home'))
    @(foreach($path in $paths){Get-PortableSkillDirectory $path})
}
function Resolve-PortableSkillPaths($Scope,[string]$ScopeFile,[string]$ScopeSha256,[string]$PackageSha256) {
    $root=Join-LcPath $Scope.root 'home'
    $manager=Join-LcPath $root '.codex-dev-toolkit/codex-skills'
    $files=[ordered]@{}
    foreach($key in $script:Targets.Keys){
        $files[$key]=Join-LcPath $root ('.agents/skills/'+$script:Targets[$key])
        if(($files[$key]+'.stage').Length -gt 248){throw 'PathLengthUnsupported'}
    }
    $state=Join-LcPath $manager 'state'
    if(($state+'\0001\f17-original.bin').Length -gt 248){throw 'PathLengthUnsupported'}
    if($PackageSha256){$PackageSha256=ConvertTo-V2Hash $PackageSha256}
    [ordered]@{base=(Join-LcPath $Scope.root 'packages');root=$root;manager=$manager;state=$state;files=$files
        lock=(Join-LcPath $manager 'lifecycle.lock');peerSkills=(Join-LcPath $root '.codex/skills')
        portableScopeFile=$ScopeFile;portableScopeHash=(ConvertTo-V2Hash $ScopeSha256);portablePackageHash=$PackageSha256}
}
function Read-PortableSkillScope([string]$ScopeFile,[string]$ScopeSha256) {
    if([IO.Path]::GetFullPath($ScopeFile) -cne $ScopeFile -or [IO.Path]::GetFileName($ScopeFile) -cne 'portable-scope.json'){throw 'PortableScopePathRequired'}
    $file=Get-V2File $ScopeFile
    if(!$file -or $file.byteLength -gt 1MB){throw 'PortableScopeMissingOrTooLarge'}
    if(!(Test-V2Hash $file.sha256 $ScopeSha256)){throw 'ScopeFingerprintMismatch'}
    $scope=Read-SkillSetRecord $ScopeFile
    Assert-V2Fields $scope @('schemaVersion','scope','deploymentId','root','hostSid','computerName','parents','initialState')
    foreach($field in 'scope','deploymentId','hostSid','computerName','initialState'){
        if($scope[$field] -isnot [string]){throw 'PortableScopeFieldType'}
    }
    if($scope.schemaVersion -isnot [long] -or $scope.schemaVersion -ne 1 -or $scope.scope -cne 'portable-synthetic' -or $scope.initialState -cne 'absent' -or
        $scope.deploymentId -cnotmatch '\A[0-9a-f]{32}\z'){throw 'PortableScopeInvalid'}
    if($scope.root -isnot [string] -or $scope.root -cnotmatch '\A[A-Z]:\\[^\r\n]+[^\\]\z' -or
        [IO.Path]::GetFullPath($scope.root) -cne $scope.root -or (Join-LcPath $scope.root 'portable-scope.json') -cne $ScopeFile){throw 'PortableRootMismatch'}
    if(!(Test-V2Hash (Get-V2Digest $scope) $ScopeSha256)){throw 'NoncanonicalScope'}
    $hostInfo=Get-PortableSkillHost
    if($scope.hostSid -cne $hostInfo.sid -or $scope.computerName -cne $hostInfo.computer){throw 'PortableHostMismatch'}
    if((Join-LcPath $scope.root 'home') -ieq $hostInfo.profile){throw 'ActualUserHomeUnsupported'}
    if([IO.DriveInfo]::new([IO.Path]::GetPathRoot($scope.root)).DriveFormat -cne 'NTFS'){throw 'NtfsRequired'}
    Assert-SkillSetEqual $scope.parents (Get-PortableSkillParents $scope.root) 'PortableParentChanged'
    if(!(Test-V2Hash (Get-V2File $ScopeFile).sha256 $ScopeSha256)){throw 'ScopeChangedDuringRead'}
    $scope
}
function Assert-PortableSkillPaths($Paths) {
    $scope=Read-PortableSkillScope $Paths.portableScopeFile $Paths.portableScopeHash
    $expected=Resolve-PortableSkillPaths $scope $Paths.portableScopeFile $Paths.portableScopeHash $Paths.portablePackageHash
    Assert-SkillSetEqual $expected $Paths 'PortableLayoutMismatch'
}
function Assert-PortableSkillNamespaceParent($Paths) {
    $parent=[IO.Path]::GetDirectoryName($Paths.manager)
    if(!(Test-Path -LiteralPath $parent)){return}
    $entries=@(Get-ChildItem -LiteralPath $parent -Force)
    if(@($entries|Where-Object {$_.Name -cne 'codex-skills'}).Count){throw 'PortableNamespaceResidue'}
    Assert-SkillSetDirectory $parent @($entries|ForEach-Object {$_.Name})
}
function Assert-PortableSkillPackage($Paths,$Package) {
    if($Paths.Contains('currentUserScopeHash')){$hash=$Paths.currentUserPackageHash}
    elseif($Paths.Contains('portableScopeHash')){$hash=$Paths.portablePackageHash}
    else{return}
    if(!$hash){throw 'ExplicitPackageFingerprintRequired'}
    if(!(Test-V2Hash $hash $Package.sha256)){throw 'PortablePackageNotApproved'}
}

# Read-V2Package's entry guard is fixture-only. Keep it unchanged and reuse its lower-level
# validators here after the explicit portable boundary, with the fixed 17 mapping checked first.
function Read-ExplicitSkillPackage($Paths,[string]$Package) {
    Assert-SkillSetPaths $Paths
    $root=Join-LcPath $Paths.base $Package
    $null=Get-PortableSkillDirectory $root
    $path=Join-LcPath $root 'package.json'
    $before=Get-V2File $path
    if(!$before -or $before.byteLength -gt 4MB){throw 'JsonMissingOrTooLarge'}
    $raw=[IO.File]::ReadAllBytes($path);$hash=Get-V2Hash $raw
    if(!(Test-V2Hash $before.sha256 $hash)){throw 'PackageChangedDuringRead'}
    $document=ConvertFrom-V2PackageJson ($script:Utf8.GetString($raw))
    Assert-SkillSetMapping $document
    foreach($row in $document.files){
        $source=Join-LcPath $root $row.source;$observed=Get-V2File $source
        if(!$observed -or $observed.byteLength -ne $row.byteLength -or !(Test-V2Hash $observed.sha256 $row.sha256)){throw 'PayloadFingerprintMismatch'}
        if($row.target.EndsWith('/SKILL.md',[StringComparison]::Ordinal)){
            $body=$script:Utf8.GetString([IO.File]::ReadAllBytes($source))
            $front=[regex]::Match($body,'\A---\r?\n(?<front>.*?)\r?\n---(?:\r?\n|\z)',[Text.RegularExpressions.RegexOptions]::Singleline)
            if(!$front.Success){throw 'SkillFrontmatterMissing'}
            $names=[regex]::Matches($front.Groups['front'].Value,'(?m)^name: ([a-z0-9-]+)\r?$')
            if($names.Count -ne 1 -or $names[0].Groups[1].Value -cne $row.componentId){throw 'SkillNameMismatch'}
        }
    }
    if(!(Test-V2Hash (Get-V2File $path).sha256 $hash)){throw 'PackageChangedDuringRead'}
    [ordered]@{root=$root;sha256=$hash;document=$document}
}
