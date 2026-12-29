# Legacy host approval reader; only the fixed manifest authorizes user paths.
$script:UserScopeFile = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../docs/local-only/d95-user-host/approved-user-scope.json'))

function Get-SkillSetUserParentPaths([string]$HomePath) {
    @($HomePath,(Join-Path $HomePath '.agents'),(Join-Path $HomePath '.agents/skills'),
        (Join-Path $HomePath '.codex'),(Join-Path $HomePath '.codex/skills'))
}

function Get-SkillSetUserParentObservations([string]$HomePath) {
    @(foreach ($path in (Get-SkillSetUserParentPaths $HomePath)) {
        Assert-LcPath $path -Required
        $item = Get-Item -LiteralPath $path -Force
        if (!$item.PSIsContainer) { throw 'UserParentDirectoryRequired' }
        $security = Get-V2ParentSecurity (Join-Path $path 'probe')
        if ($security.status -cne 'observed' -or $security.path -cne $path) { throw 'SecurityUnavailable' }
        $id = & (Join-Path ([Environment]::SystemDirectory) 'fsutil.exe') file queryfileid $path
        if ($LASTEXITCODE -ne 0 -or $id -isnot [string] -or $id -cnotmatch '0x([a-fA-F0-9]{32})\s*\z') { throw 'DirectoryIdUnavailable' }
        [ordered]@{path=$path;fileId=$Matches[1].ToLowerInvariant();ownerSid=$security.ownerSid;dacl=$security.dacl
            attributes=[int]$item.Attributes;creationTimeUtc=('utc='+$item.CreationTimeUtc.ToString('o'))}
    })
}

function Assert-SkillSetUserDocument($Document,$ObservedHost) {
    Assert-V2Fields $Document @('schemaVersion','scope','home','userSid','run','package','packageRoot','packageSha256','packageDocument','parents','initialState')
    if ($Document.schemaVersion -isnot [long] -or $Document.schemaVersion -ne 1 -or
        $Document.scope -isnot [string] -or $Document.scope -cne 'user' -or
        $Document.initialState -isnot [string] -or $Document.initialState -cne 'absent') { throw 'UserScopeInvalid' }
    foreach ($field in 'home','userSid','run','package','packageRoot','packageSha256') {
        if ($Document[$field] -isnot [string]) { throw 'UserScopeFieldType' }
    }
    if ($Document.home -cnotmatch '\A[A-Z]:\\[^\r\n]+[^\\]\z' -or
        [IO.Path]::GetFullPath($Document.home) -cne $Document.home) { throw 'CanonicalUserHomeRequired' }
    if ($Document.userSid -cnotmatch '\AS-1-[0-9-]+\z' -or $Document.run -cnotmatch '\Ar[0-9a-f]{16}\z' -or
        $Document.package -cnotmatch '\Ap[0-9]{1,3}\z') { throw 'UserScopeIdentityInvalid' }
    if ($ObservedHost.userProfile -cne $Document.home) { throw 'HostProfileMismatch' }
    if ($ObservedHost.userSid -cne $Document.userSid) { throw 'HostIdentityMismatch' }
    $package = ConvertTo-V2Package $Document.packageDocument
    Assert-SkillSetMapping $package
    Assert-SkillSetEqual $package $Document.packageDocument 'ScopePackageInvalid'
    if (!(Test-V2Hash (Get-V2Digest $package) $Document.packageSha256)) { throw 'ScopePackageFingerprintMismatch' }
    $parentPaths = Get-SkillSetUserParentPaths $Document.home
    if ($Document.parents -isnot [array] -or $Document.parents.Count -ne $parentPaths.Count) { throw 'UserParentSetInvalid' }
    for ($i=0; $i -lt $parentPaths.Count; $i++) {
        $parent = $Document.parents[$i]
        Assert-V2Fields $parent @('path','fileId','ownerSid','dacl','attributes','creationTimeUtc')
        foreach ($field in 'path','fileId','ownerSid','dacl','creationTimeUtc') {
            if ($parent[$field] -isnot [string]) { throw 'UserParentFieldType' }
        }
        if ($parent.path -cne $parentPaths[$i] -or $parent.fileId -cnotmatch '\A[0-9a-f]{32}\z' -or
            $parent.ownerSid -cnotmatch '\AS-1-[0-9-]+\z' -or !$parent.dacl -or $parent.creationTimeUtc -cnotmatch '\Autc=') { throw 'UserParentObservationInvalid' }
    }
}

function ConvertFrom-SkillSetUserScope([byte[]]$Bytes,[string]$ScopeSha256,$ObservedHost) {
    if (!(Test-V2Hash (Get-V2Hash $Bytes) $ScopeSha256)) { throw 'ScopeFingerprintMismatch' }
    $body = $script:Utf8.GetString($Bytes)
    $json = [Text.Json.JsonDocument]::Parse($body)
    try { Assert-V2JsonKeys $json.RootElement } finally { $json.Dispose() }
    $document = ConvertFrom-Json -InputObject $body -AsHashtable
    if (!(Test-V2Hash (Get-V2Digest $document) $ScopeSha256)) { throw 'NoncanonicalScope' }
    Assert-SkillSetUserDocument $document $ObservedHost
    $document
}

function Read-SkillSetUserScope([string]$ScopeSha256) {
    $file = Get-V2File $script:UserScopeFile
    if (!$file -or $file.byteLength -gt 4MB) { throw 'UserScopeMissingOrTooLarge' }
    # Reject an unapproved file before consulting the actual host or home.
    if (!(Test-V2Hash $file.sha256 $ScopeSha256)) { throw 'ScopeFingerprintMismatch' }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        $observed = [ordered]@{userProfile=[Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile);userSid=$identity.User.Value}
    } finally { $identity.Dispose() }
    $bytes = [IO.File]::ReadAllBytes($script:UserScopeFile)
    $document = ConvertFrom-SkillSetUserScope $bytes $ScopeSha256 $observed
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($document.home)).DriveFormat -cne 'NTFS') { throw 'NtfsRequired' }
    Assert-SkillSetEqual $document.parents (Get-SkillSetUserParentObservations $document.home) 'UserParentChanged'
    if (!(Test-V2Hash (Get-V2File $script:UserScopeFile).sha256 $ScopeSha256)) { throw 'ScopeChangedDuringRead' }
    $document
}

function Resolve-SkillSetUserPaths($Document,[string]$ScopeSha256) {
    $base = Resolve-LcRoot (Join-Path $script:FixtureRoot $Document.run)
    if ((Join-Path $base $Document.package) -cne $Document.packageRoot) { throw 'ScopeWorkspaceMismatch' }
    $root = $Document.home
    Assert-LcPath $root -Required
    $manager = Join-LcPath $root '.codex-dev-toolkit/codex-skills'
    $files = [ordered]@{}
    foreach ($key in $script:Targets.Keys) {
        $files[$key] = Join-LcPath $root ('.agents/skills/'+$script:Targets[$key])
        if (($files[$key]+'.stage').Length -gt 248) { throw 'PathLengthUnsupported' }
    }
    $state = Join-LcPath $manager 'state'
    if (($state+'\0001\f17-original.bin').Length -gt 248) { throw 'PathLengthUnsupported' }
    [ordered]@{base=$base;root=$root;manager=$manager;state=$state;files=$files
        lock=(Join-LcPath $manager 'lifecycle.lock');peerSkills=(Join-LcPath $root '.codex/skills');userScopeHash=(ConvertTo-V2Hash $ScopeSha256)}
}

function Assert-SkillSetUserPaths($Paths,$Document) {
    $expected = Resolve-SkillSetUserPaths $Document $Paths.userScopeHash
    Assert-SkillSetEqual $expected $Paths 'UserLayoutMismatch'
}

function Assert-SkillSetUserOperation($Paths,[string]$Operation,[string]$Package) {
    if (!$Paths.Contains('userScopeHash')) { return }
    if ($Operation -cne 'install') { throw 'UserOperationUnsupported' }
    $scope = Read-SkillSetUserScope $Paths.userScopeHash
    if ($Package -cne $scope.package) { throw 'UserPackageNotApproved' }
}

function Assert-SkillSetUserPackage($Paths,$Package) {
    if (!$Paths.Contains('userScopeHash')) { return }
    $scope = Read-SkillSetUserScope $Paths.userScopeHash
    Assert-SkillSetEqual $scope.packageDocument $Package.document 'UserPackageNotApproved'
    if (!(Test-V2Hash $scope.packageSha256 $Package.sha256)) { throw 'UserPackageNotApproved' }
}

function Get-SkillSetScopeName($Paths) {
    if ($Paths.Contains('userScopeHash')) { return 'user' }
    'synthetic'
}
