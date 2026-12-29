# Fixed 12-skill/17-file synthetic layout. No external path parameter.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$core = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../delphi7/v2/candidate/core.ps1'))
$single = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../delphi7/v3/SyntheticLifecycle.psm1'))
if ((Get-FileHash -LiteralPath $core).Hash -cne '2CEE2EDB1DF2B820F7C5155C370CC95B6F43B2961E34D1BEA63B41AC40AC9993' -or
    (Get-FileHash -LiteralPath $single).Hash -cne '75FB5671E1B704989A0A4C7E903503AD2E1C555246E42C0D11002A0AB5BDAADB') {
    throw 'LifecycleDependencyMismatch'
}
. $core
$script:V3 = Import-Module $single -Scope Local -PassThru
$script:FixtureRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../docs/local-only/d93-skill-management'))
$script:Canonical = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../stacks/delphi7/skills'))
$script:Targets = [ordered]@{
    f01='delphi7-build/SKILL.md'; f02='delphi7-build/references/build-evidence.md'; f03='delphi7-build/references/build-inputs.md'
    f04='delphi7-database/SKILL.md'; f05='delphi7-debugging/SKILL.md'; f06='delphi7-encoding/SKILL.md'
    f07='delphi7-encoding/references/byte-preservation.md'; f08='delphi7-encoding/references/form-links.md'
    f09='delphi7-legacy/SKILL.md'; f10='delphi7-memory/SKILL.md'; f11='delphi7-review/SKILL.md'
    f12='delphi7-testing/SKILL.md'; f13='delphi7-threading/SKILL.md'; f14='delphi7-vcl/SKILL.md'
    f15='delphi7-win32/SKILL.md'; f16='delphi7/SKILL.md'; f17='delphi7/references/compatibility.md'
}
$userScopeHelpers = Join-Path $PSScriptRoot 'UserScope.ps1'
if ((Get-FileHash -LiteralPath $userScopeHelpers).Hash -cne '638029146253800A98B3EE3F477EB8792DD3741BB09FD29D87C9454719725DCF') { throw 'UserScopeDependencyMismatch' }
. $userScopeHelpers
$portableScopeHelpers = Join-Path $PSScriptRoot 'PortableScope.ps1'
if ((Get-FileHash -LiteralPath $portableScopeHelpers).Hash -cne '882EDA5C00576ADF14F38CEEE6FA29FD612FD0727966EEA35B88741D15B5D2E3') { throw 'PortableScopeDependencyMismatch' }
. $portableScopeHelpers
$currentUserHelpers=Join-Path $PSScriptRoot 'CurrentUserScope.ps1'
if((Get-FileHash -LiteralPath $currentUserHelpers).Hash -cne 'CD08B88C93AFB12850D21593088749959374029C0BE15404EF3DF9FB3B4CF5F3'){throw 'CurrentUserScopeDependencyMismatch'}
. $currentUserHelpers
$intentAbortHelpers=Join-Path $PSScriptRoot 'IntentAbort.ps1'
if((Get-FileHash -LiteralPath $intentAbortHelpers).Hash -cne '774CD32F6D2C41D5FF920A2829DD8E928A8FE90A0E8ECB659EAAE205C6B52D19'){throw 'IntentAbortDependencyMismatch'}
. $intentAbortHelpers
function New-SkillSetNullMap {
    $result = [ordered]@{}
    foreach ($key in $script:Targets.Keys) { $result[$key] = $null }
    $result
}
function Assert-SkillSetPeer($Paths) {
    foreach ($name in $script:V2Skills) {
        if (Test-Path -LiteralPath (Join-LcPath $Paths.peerSkills $name)) { throw 'PeerSkillCollision' }
    }
}

function Get-SkillSetEvidence($Path) {
    $file = Get-V2Evidence $Path
    if (!$file) { return $null }
    if ($file.metadata.securityStatus -cne 'observed') { throw 'SecurityUnavailable' }
    # Query the same NTFS 128-bit identity afresh without spawning fsutil per file.
    try { $id = Get-PortableNativeFileId -Path $Path }
    catch { if ($_.Exception.Message -ceq 'DirectoryIdUnavailable') { throw 'FileIdUnavailable' }; throw }
    if ($id -isnot [string] -or $id -cnotmatch '\A[0-9a-f]{32}\z') { throw 'FileIdUnavailable' }
    $file.fileId = $id
    $file.fileIdStatus = 'observed'
    foreach ($field in 'creationTimeUtc','lastWriteTimeUtc') { $file.metadata[$field] = 'utc=' + $file.metadata[$field] }
    $file
}
function Read-SkillSetRecord($Path) { & $script:V3 { Read-V3Record $args[0] } $Path }
function Assert-SkillSetEqual($Expected,$Observed,$Reason) {
    & $script:V3 { Assert-V3Equal $args[0] $args[1] $args[2] } $Expected $Observed $Reason
}
function Assert-SkillSetDirectory($Path,[string[]]$Names) {
    & $script:V3 { Assert-V3Directory $args[0] $args[1] } $Path $Names
}
function Assert-SkillSetPublication($Stage,$File,$PreviousCreation) {
    & $script:V3 { Assert-V3Publication $args[0] $args[1] $args[2] } $Stage $File $PreviousCreation
}

function Resolve-SkillSetRun([string]$Run) {
    if ($Run -cnotmatch '\Ar[0-9a-f]{16}\z') { throw 'SyntheticRunRequired' }
    $base = Resolve-LcRoot (Join-Path $script:FixtureRoot $Run)
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($base)).DriveFormat -cne 'NTFS') { throw 'NtfsRequired' }
    $root = Resolve-LcRoot (Join-Path $base 'root')
    $peer = Resolve-LcRoot (Join-Path $base 'peer')
    $state = Join-LcPath $root '.codex-dev-toolkit'
    $files = [ordered]@{}
    foreach ($key in $script:Targets.Keys) {
        $files[$key] = Join-LcPath $root ('.agents/skills/' + $script:Targets[$key])
        if (($files[$key]+'.stage').Length -gt 248) { throw 'PathLengthUnsupported' }
    }
    if (($state+'\0001\f17-original.bin').Length -gt 248) { throw 'PathLengthUnsupported' }
    [ordered]@{base=$base; root=$root; state=$state; files=$files; lock=(Join-LcPath $base 'lifecycle.lock')
        peerSkills=(Join-LcPath $peer '.agents/skills')}
}

# Synthetic paths retain their two fixed layouts. Legacy user paths need the pinned host approval.
function Assert-SkillSetPaths($Paths) {
    if ($Paths.Contains('currentUserScopeHash')) { Assert-CurrentUserSkillPaths $Paths; return }
    if ($Paths.Contains('portableScopeHash')) { Assert-PortableSkillPaths $Paths; return }
    if ($Paths.Contains('userScopeHash')) {
        $scope = Read-SkillSetUserScope $Paths.userScopeHash
        Assert-SkillSetUserPaths $Paths $scope
        return
    }
    $run = [IO.Path]::GetFileName($Paths.base)
    if ($run -cnotmatch '\Ar[0-9a-f]{16}\z') { throw 'SyntheticRunRequired' }
    $dedicated = Resolve-SkillSetRun $run
    $shared = $Paths.Contains('manager')
    $names = @('base','root','state','files','lock','peerSkills')
    if ($shared) { $names += 'manager' }
    Assert-V2Fields $Paths $names
    foreach ($key in 'base','root','files') { Assert-SkillSetEqual $dedicated[$key] $Paths[$key] 'SyntheticLayoutRequired' }
    if ($shared) {
        $manager = Join-LcPath $dedicated.root '.codex-dev-toolkit/codex-skills'
        $expected = [ordered]@{manager=$manager;state=(Join-LcPath $manager 'state')
            lock=(Join-LcPath $manager 'lifecycle.lock');peerSkills=(Join-LcPath $dedicated.root '.codex/skills')}
        if (($expected.state+'\0001\f17-original.bin').Length -gt 248) { throw 'PathLengthUnsupported' }
        foreach ($key in $expected.Keys) { Assert-SkillSetEqual $expected[$key] $Paths[$key] 'SyntheticLayoutRequired' }
    } else {
        foreach ($key in 'state','lock','peerSkills') { Assert-SkillSetEqual $dedicated[$key] $Paths[$key] 'SyntheticLayoutRequired' }
    }
}

function Get-SkillSetNamespace($Paths,[switch]$UnderLock) {
    if (!$Paths.Contains('manager')) { return $null }
    if (!(Test-Path -LiteralPath $Paths.manager)) { throw 'SharedNamespaceUninitialized' }
    $path = Join-LcPath $Paths.manager 'namespace.json'
    if (!(Test-Path -LiteralPath $path)) { throw 'UnownedManagerDirectory' }
    $record = Read-SkillSetRecord $path
    $fields = @('schemaVersion','scope','root','manager','namespaceId')
    if ($Paths.Contains('userScopeHash')) { $fields += 'userScopeHash' }
    if ($Paths.Contains('portableScopeHash')) { $fields += 'portableScopeHash' }
    if ($Paths.Contains('currentUserScopeHash')) { $fields += 'currentUserScopeHash' }
    Assert-V2Fields $record $fields
    if ($record.schemaVersion -ne 1 -or $record.scope -cne (Get-SkillSetEffectiveScopeName $Paths) -or $record.root -cne $Paths.root -or
        $record.manager -cne $Paths.manager -or $record.namespaceId -cnotmatch '\A[0-9a-f]{32}\z') { throw 'NamespaceMismatch' }
    if ($Paths.Contains('userScopeHash')) { Assert-SkillSetEqual $Paths.userScopeHash $record.userScopeHash 'NamespaceScopeMismatch' }
    if ($Paths.Contains('portableScopeHash')) { Assert-SkillSetEqual $Paths.portableScopeHash $record.portableScopeHash 'NamespaceScopeMismatch' }
    if ($Paths.Contains('currentUserScopeHash')) { Assert-SkillSetEqual $Paths.currentUserScopeHash $record.currentUserScopeHash 'NamespaceScopeMismatch' }
    $names = @('namespace.json')
    if (Test-Path -LiteralPath $Paths.state) { $names += 'state' }
    if ($UnderLock) { $names += 'lifecycle.lock' }
    Assert-SkillSetDirectory $Paths.manager $names
    [ordered]@{record=$record;file=(Get-SkillSetEvidence $path)}
}

function Assert-SkillSetMapping($Document) {
    if ($Document.files.Count -ne 17) { throw 'SkillSetRequired' }
    $i = 0
    foreach ($target in $script:Targets.Values) {
        if ($Document.files[$i].source -cne ('stacks/delphi7/skills/'+$target)) { throw 'UnexpectedMapping' }
        $i++
    }
}

function Read-SkillSetPackage($Paths,[string]$Package) {
    if ($Package -cnotmatch '\A[pb][0-9]{1,3}\z') { throw 'SyntheticPackageRequired' }
    $p = if ($Paths.Contains('portableScopeHash') -or $Paths.Contains('currentUserScopeHash')) { Read-ExplicitSkillPackage $Paths $Package }
         else { Read-V2Package (Join-Path $Paths.base $Package) }
    Assert-SkillSetMapping $p.document
    if (!(Test-V2Hash $p.sha256 (Get-V2Digest $p.document))) { throw 'CanonicalPackageRequired' }
    Assert-SkillSetClosure $p.root
    Assert-PortableSkillPackage $Paths $p
    if ($Package.StartsWith('b',[StringComparison]::Ordinal)) {
        $backup = Read-SkillSetRecord (Join-LcPath $p.root 'backup.json')
        Assert-V2Fields $backup @('schemaVersion','root','installId','transaction','receiptSha256','packageSha256')
        if ($backup.schemaVersion -ne 93 -or $backup.root -cne $Paths.root -or $backup.transaction -cnotmatch '\A[0-9]{4}\z') { throw 'BackupScopeMismatch' }
        $dir = Join-LcPath $Paths.state $backup.transaction
        $manifest = Read-SkillSetRecord (Join-LcPath $dir 'manifest.json')
        if ($manifest.status -cne 'installed' -or $manifest.installId -cne $backup.installId) { throw 'BackupOwnershipMismatch' }
        Assert-SkillSetEqual $backup.receiptSha256 (Get-V2Digest (Read-SkillSetRecord (Join-LcPath $dir 'committed.json'))) 'BackupReceiptMismatch'
        Assert-SkillSetEqual $backup.packageSha256 $p.sha256 'BackupPackageMismatch'
        Assert-SkillSetEqual $p.document (Read-SkillSetRecord (Join-LcPath $dir 'intent.json')).package 'BackupPackageMismatch'
        $p.backup = $backup
    }
    $p
}

function Get-SkillSetOrder($Operation) {
    $entries = @($script:Targets.Keys | Where-Object { $script:Targets[$_].EndsWith('/SKILL.md',[StringComparison]::Ordinal) })
    $references = @($script:Targets.Keys | Where-Object { !$script:Targets[$_].EndsWith('/SKILL.md',[StringComparison]::Ordinal) })
    if ($Operation -ceq 'uninstall') { return $entries + $references }
    $references + $entries
}

function Assert-SkillSetCurrent($Paths,$Expected,[switch]$RejectUnowned) {
    foreach ($key in $script:Targets.Keys) {
        Assert-SkillSetEqual $Expected[$key] (Get-SkillSetEvidence $Paths.files[$key]) "TargetChanged-$key"
    }
    foreach ($name in $script:V2Skills) {
        $dir = Join-LcPath $Paths.root ('.agents/skills/'+$name)
        $keys = @($script:Targets.Keys | Where-Object { $script:Targets[$_].StartsWith($name+'/',[StringComparison]::Ordinal) })
        $installed = $null -ne $Expected[$keys[0]]
        if (!(Test-Path -LiteralPath $dir)) { if ($installed) { throw 'SkillDirectoryMissing' }; continue }
        if ($RejectUnowned) { throw 'UnownedSkillDirectory' }
        $names = @()
        if ($installed) { $names += 'SKILL.md' }
        $refKeys = @($keys | Where-Object { $script:Targets[$_].Contains('/references/') })
        if ($refKeys.Count) {
            $refDir = Join-LcPath $dir 'references'
            if ($installed -or (Test-Path -LiteralPath $refDir)) {
                $names += 'references'
                $refNames = @(if ($installed) { $refKeys | ForEach-Object { [IO.Path]::GetFileName($script:Targets[$_]) } })
                Assert-SkillSetDirectory $refDir $refNames
            }
        }
        Assert-SkillSetDirectory $dir $names
    }
}
function New-SkillSetManifest($Intent,$Files) {
    [ordered]@{
        schemaVersion=93; transaction=$Intent.transaction; installId=$Intent.installId; root=$Intent.root
        scope=if ($Intent.Contains('namespace')) {$Intent.namespace.record.scope} else {'synthetic'}
        status=if ($Intent.package) {'installed'} else {'removed'}
        targets=$script:Targets; owned=($null -ne $Intent.package)
        packageSha256=if ($Intent.package) { Get-V2Digest $Intent.package } else { $null }
        packageVersion=if ($Intent.package) { $Intent.package.packageVersion } else { $null }
        files=$Files
    }
}

function New-SkillSetReceipt($Intent,$Prepared,$Done,$Manifest) {
    [ordered]@{
        phase='committed'; transaction=$Intent.transaction; installId=$Intent.installId
        intentSha256=(Get-V2Digest $Intent); preparedSha256=(Get-V2Digest $Prepared)
        doneSha256=(Get-V2Digest $Done)
        manifestSha256=(Get-V2Digest $Manifest)
    }
}

function Assert-SkillSetIntent($Previous,$Intent,$Paths,[string]$Index) {
    $fields = @('schemaVersion','phase','transaction','operation','installId','root','targets','planId','priorReceipt','before','package','parents','stateParent')
    if ($Paths.Contains('manager')) { $fields += 'namespace' }
    if ($Intent.schemaVersion -eq 102) { $fields += 'recoveryContract','beforeDirectories' }
    Assert-V2Fields $Intent $fields
    if ($Paths.Contains('manager')) {
        Assert-SkillSetEqual $Intent.namespace (Get-SkillSetNamespace $Paths -UnderLock:(Test-Path -LiteralPath $Paths.lock)) 'NamespaceChanged'
    }
    if ($Intent.schemaVersion -isnot [long] -or $Intent.schemaVersion -notin 93,102 -or $Intent.phase -cne 'intent' -or
        $Intent.transaction -cne $Index -or $Intent.root -cne $Paths.root -or
        $Intent.installId -cnotmatch '\A[0-9a-f]{32}\z' -or $Intent.planId -cnotmatch '\A[0-9a-f]{64}\z') { throw 'InvalidIntent' }
    if ($Intent.schemaVersion -eq 102) { Assert-SkillSetRecoveryIntent $Paths $Intent }
    Assert-SkillSetEqual $Paths.files $Intent.targets 'TargetMismatch'
    Assert-SkillSetEqual $Previous.receipt $Intent.priorReceipt 'BrokenReceiptChain'
    Assert-SkillSetEqual $Previous.files $Intent.before 'InvalidBeforeImage'
    if ($Previous.status -ceq 'installed') {
        if ($Intent.operation -cnotin 'update','uninstall','restore' -or $Intent.installId -cne $Previous.installId) { throw 'OwnershipMismatch' }
    } elseif ($Intent.operation -cnotin 'install','restore' -or $Intent.installId -ceq $Previous.installId) { throw 'InstallationRequired' }
    if ($Intent.operation -ceq 'uninstall') {
        if ($null -ne $Intent.package) { throw 'UnexpectedPackage' }
    } else {
        $package = ConvertTo-V2Package $Intent.package
        Assert-SkillSetMapping $package
        Assert-SkillSetEqual $package $Intent.package 'UnexpectedPackage'
    }
}

function Assert-SkillSetBackup($Path,$Before) {
    $backup = Get-V2File $Path
    if (!$backup -or !(Test-V2Hash $backup.sha256 $Before.sha256) -or $backup.byteLength -ne $Before.byteLength) { throw 'InvalidBackup' }
}

function Read-SkillSetLedger($Paths,$Report,[switch]$AllowIntentOnly) {
    $creation = New-SkillSetNullMap
    $previous = [ordered]@{status='absent'; installId=$null; files=(New-SkillSetNullMap)
        receipt=$null; index=0; cursor=0; packageSha256=$null; creation=$creation}
    if (!(Test-Path -LiteralPath $Paths.state)) { return $previous }
    $entries = @(Get-ChildItem -LiteralPath $Paths.state -Force | Sort-Object Name)
    if (!$entries.Count -or $entries.Count -gt 9999) { throw 'UnknownTransactionSet' }
    foreach ($entry in $entries) {
        $index = ($previous.cursor+1).ToString('D4')
        $Report.transaction = $entry.Name
        $Report.phase = 'unverified'
        $Report.items = [ordered]@{}
        if (!$entry.PSIsContainer -or $entry.Name -cne $index) { throw 'UnknownTransaction' }
        $dir = $entry.FullName
        Assert-LcPath $dir -Required
        $intent = Read-SkillSetRecord "$dir\intent.json"
        Assert-SkillSetIntent $previous $intent $Paths $index
        $Report.phase = 'intent'
        if ($intent.schemaVersion -eq 102) {
            if (Test-Path -LiteralPath (Join-LcPath $dir 'aborted.json')) {
                Assert-SkillSetAborted $Paths $previous $intent $dir
                $previous.cursor = [int]$index
                $Report.phase = 'aborted'
                continue
            }
            $fence=Join-LcPath $dir 'preparation-started.json'
            if (!(Test-Path -LiteralPath $fence)) {
                if ($entry.Name -cne $entries[-1].Name) { throw 'PendingIntentNotLast' }
                if (!$AllowIntentOnly) { throw 'PendingIntentRequiresRecovery' }
                $Report.pending=[ordered]@{transaction=$index;dir=$dir;intent=$intent}
                return $previous
            }
            if ($AllowIntentOnly -and !(Test-Path -LiteralPath (Join-LcPath $dir 'committed.json'))) { throw 'PreparationAlreadyStarted' }
            Assert-SkillSetPreparationFence $intent $dir
        } elseif ($AllowIntentOnly -and !(Test-Path -LiteralPath (Join-LcPath $dir 'prepared.json'))) { throw 'LegacyIntentRecoveryUnsupported' }
        $prepared = Read-SkillSetRecord "$dir\prepared.json"
        Assert-V2Fields $prepared @('phase','intentSha256','items')
        Assert-V2Fields $prepared.items @($script:Targets.Keys)
        if ($prepared.phase -cne 'prepared' -or !(Test-V2Hash $prepared.intentSha256 (Get-V2Digest $intent))) { throw 'InvalidPreparation' }
        $names = @('intent.json','prepared.json','manifest.json','committed.json') + @($script:Targets.Keys | ForEach-Object { $_ + '-done.json' })
        if ($intent.schemaVersion -eq 102) { $names += 'preparation-started.json' }
        $i = 0
        foreach ($key in $script:Targets.Keys) {
            $before = $intent.before[$key]
            $item = $prepared.items[$key]
            Assert-V2Fields $item @('backupSha256','stage')
            $info = [ordered]@{before=$before; expected=$item.stage; backupVerified=$null; originalVerified=$null; done=$false; lastWrite=$null}
            $Report.items[$key] = $info
            if ($before) {
                $names += "$key-backup.bin","$key-original.bin"
                $info.backupVerified = $false
                Assert-SkillSetBackup "$dir\$key-backup.bin" $before
                Assert-SkillSetEqual $before.sha256 $item.backupSha256 'InvalidBackupHash'
                $info.backupVerified = $true
            } elseif ($null -ne $item.backupSha256) { throw 'UnexpectedBackup' }
            if ($intent.package) {
                $row = $intent.package.files[$i]
                if (!$item.stage -or !(Test-V2Hash $row.sha256 $item.stage.sha256) -or $row.byteLength -ne $item.stage.byteLength) { throw 'InvalidStage' }
            } elseif ($null -ne $item.stage) { throw 'UnexpectedStage' }
            $i++
        }
        $Report.phase = 'prepared'
        $done = [ordered]@{}
        $files = New-SkillSetNullMap
        foreach ($key in (Get-SkillSetOrder $intent.operation)) {
            $info = $Report.items[$key]
            if ($info.before) {
                $original = Get-SkillSetEvidence "$dir\$key-original.bin"
                if (!$original) { throw "OriginalMissing-$key" }
                $info.originalVerified = $false
                Assert-SkillSetEqual $info.before $original 'OriginalChanged'
                $info.originalVerified = $true
            }
            $record = Read-SkillSetRecord "$dir\$key-done.json"
            Assert-V2Fields $record @('phase','transaction','key','lastWrite')
            if ($record.phase -cne 'done' -or $record.transaction -cne $index -or $record.key -cne $key) { throw 'InvalidDone' }
            Assert-SkillSetPublication $info.expected $record.lastWrite $creation[$key]
            $info.done = $true
            $info.lastWrite = $record.lastWrite
            $done[$key] = $record
            $files[$key] = $record.lastWrite
            if ($record.lastWrite) { $creation[$key] = $record.lastWrite.metadata.creationTimeUtc }
            $Report.phase = "$key-done"
        }
        $manifest = Read-SkillSetRecord "$dir\manifest.json"
        Assert-SkillSetEqual (New-SkillSetManifest $intent $files) $manifest 'InvalidManifest'
        $Report.phase = 'manifest'
        $receipt = Read-SkillSetRecord "$dir\committed.json"
        Assert-SkillSetEqual (New-SkillSetReceipt $intent $prepared $done $manifest) $receipt 'InvalidReceipt'
        Assert-SkillSetDirectory $dir $names
        $Report.phase = 'committed'
        $previous = [ordered]@{
            status=$manifest.status; installId=$manifest.installId; files=$files; receipt=(Get-V2Digest $receipt)
            index=[int]$index; cursor=[int]$index; packageSha256=$manifest.packageSha256; creation=$creation
        }
    }
    $previous
}

function Get-D93RecoveryPlan([Parameter(Mandatory)][string]$Run) {
    $report = [ordered]@{status='unknown'; manualRequired=$true; applySupported=$false; actualScopeSupported=$false
        transaction=$null; phase='unknown'; items=@{}; current=[ordered]@{}; stage=[ordered]@{}; reason=$null}
    try {
        $paths = Resolve-SkillSetRun $Run
        if (Test-Path -LiteralPath $paths.lock) { throw 'LockPresent' }
        foreach ($key in $script:Targets.Keys) {
            $report.current[$key] = Get-SkillSetEvidence $paths.files[$key]
            $report.stage[$key] = Get-SkillSetEvidence ($paths.files[$key]+'.stage')
        }
        $state = Read-SkillSetLedger $paths $report
        Assert-SkillSetEqual $state.files $report.current 'CurrentMissingUnownedOrChanged'
        Assert-SkillSetCurrent $paths $state.files -RejectUnowned:($state.status -ceq 'absent')
        if (Test-Path -LiteralPath $paths.lock) { throw 'LockPresent' }
        $report.status = $state.status
        $report.manualRequired = $false
    } catch { $report.reason = $_.Exception.Message }
    $report
}

function New-SkillSetPlan {
    param([Parameter(Mandatory)][string]$Run,
        [Parameter(Mandatory)][ValidateSet('install','update','uninstall','restore',IgnoreCase=$false)][string]$Operation,
        [string]$Package,[switch]$UnderLock)
    New-SkillSetPathPlan -Paths (Resolve-SkillSetRun $Run) -Operation $Operation -Package $Package -UnderLock:$UnderLock
}

function New-SkillSetPathPlan {
    param([Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)][ValidateSet('install','update','uninstall','restore',IgnoreCase=$false)][string]$Operation,
        [string]$Package,[switch]$UnderLock)
    Assert-SkillSetPaths $Paths
    Assert-SkillSetUserOperation $Paths $Operation $Package
    if (!$UnderLock -and (Test-Path -LiteralPath $paths.lock)) { throw 'LockPresent' }
    $namespace = Get-SkillSetNamespace $Paths -UnderLock:$UnderLock
    Assert-SkillSetPeer $paths
    $prior = Read-SkillSetLedger $paths @{}
    Assert-SkillSetCurrent $paths $prior.files -RejectUnowned:($prior.status -ceq 'absent')
    if ($prior.cursor -ge 9999) { throw 'TransactionLimit' }
    $parents = [ordered]@{}
    foreach ($key in $script:Targets.Keys) {
        $parents[$key] = Get-V2ParentSecurity $paths.files[$key]
        if ($parents[$key].status -cne 'observed') { throw 'SecurityUnavailable' }
    }
    $stateParent = Get-V2ParentSecurity (Join-Path $paths.state 'probe')
    if ($stateParent.status -cne 'observed') { throw 'SecurityUnavailable' }
    $p = $null
    $noOp = $false
    if ($Operation -ceq 'uninstall') {
        if ($Package) { throw 'UnexpectedPackage' }
        $noOp = $prior.status -cne 'installed'
    } else {
        $p = Read-SkillSetPackage $paths $Package
        Assert-SkillSetUserPackage $Paths $p
        if ($Operation -ceq 'restore') {
            if (!$p.Contains('backup') -or $p.backup.installId -cne $prior.installId) { throw 'BackupOwnershipMismatch' }
        } elseif ($Package.StartsWith('b',[StringComparison]::Ordinal)) { throw 'UseRestore' }
        if ($prior.status -ceq 'installed') {
            $noOp = Test-V2Hash $p.sha256 $prior.packageSha256
            if (!$noOp -and $Operation -ceq 'install') { throw 'UseUpdate' }
        } elseif ($Operation -ceq 'update') { throw 'InstalledStateRequired' }
    }
    $plan = [ordered]@{operation=$Operation; paths=$paths; prior=$prior; transaction=($prior.cursor+1).ToString('D4')
        package=$p; parents=$parents; stateParent=$stateParent; noOp=$noOp; actualScopeSupported=(Test-SkillSetActualScope $Paths)}
    if ($namespace) { $plan.namespace = $namespace }
    if ($Paths.Contains('currentUserScopeHash')) { $plan.writerVersion=102; $plan.beforeDirectories=Get-SkillSetBeforeDirectories $Paths }
    $plan.planId = Get-V2Digest $plan
    $plan
}

function Get-D93Plan {
    param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$Operation,[string]$Package)
    New-SkillSetPlan @PSBoundParameters
}

function Assert-SkillSetClosure($PackageRoot) {
    $links = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $skillRoot = [IO.Path]::GetFullPath((Join-Path $PackageRoot 'stacks/delphi7/skills'))
    foreach ($target in $script:Targets.Values) {
        $path = Join-LcPath $skillRoot $target
        $body = $script:Utf8.GetString([IO.File]::ReadAllBytes($path))
        if ($target.EndsWith('/SKILL.md',[StringComparison]::Ordinal) -and ![regex]::IsMatch($body,'(?m)^description: [^\r\n]+\r?$')) { throw 'SkillDescriptionMissing' }
        foreach ($match in [regex]::Matches($body,'\]\(([^)]+)\)')) {
            $link = $match.Groups[1].Value
            if ($link.StartsWith('https://',[StringComparison]::Ordinal)) { continue }
            if ($link -cnotmatch '\A(?:(?:\.\./[a-z0-9-]+/)?references/[a-z-]+\.md)?(?:#[a-z0-9-]+)?\z' -or !$link) { throw 'UnsupportedLocalLink' }
            $parts = $link.Split('#')
            $absolute = if ($parts[0]) { [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetDirectoryName($path)) $parts[0])) } else { $path }
            $destination = [IO.Path]::GetRelativePath($skillRoot,$absolute).Replace('\','/')
            if ($destination -cnotin @($script:Targets.Values)) { throw 'UnclosedReference' }
            if ($parts.Count -eq 2) {
                $reference = $script:Utf8.GetString([IO.File]::ReadAllBytes($absolute))
                $headings = [Collections.Generic.List[string]]::new()
                $fenceCharacter = ''; $fenceLength = 0
                foreach($line in ($reference -split '\r\n|\n|\r')) {
                    $fence = [regex]::Match($line,'^ {0,3}(`{3,}|~{3,})(.*)$')
                    if($fenceCharacter) {
                        if($fence.Success -and $fence.Groups[1].Value[0] -ceq $fenceCharacter -and $fence.Groups[1].Length -ge $fenceLength -and !$fence.Groups[2].Value.Trim()) { $fenceCharacter='';$fenceLength=0 }
                        continue
                    }
                    if($fence.Success) { $fenceCharacter=$fence.Groups[1].Value[0];$fenceLength=$fence.Groups[1].Length;continue }
                    $heading=[regex]::Match($line,'^#{1,6} +(.+?)\s*$')
                    if($heading.Success) { $headings.Add((($heading.Groups[1].Value.Trim().ToLowerInvariant() -replace '[^a-z0-9 -]','') -replace ' ','-')) }
                }
                if ($parts[1] -cnotin $headings) { throw 'UnclosedReferenceAnchor' }
            }
            if (!$destination.EndsWith('/SKILL.md',[StringComparison]::Ordinal)) { $null = $links.Add($destination) }
        }
    }
    if ($links.Count -ne 5) { throw 'ReferenceClosureMismatch' }
}

function New-D93Fixture {
    $run = 'r'+[guid]::NewGuid().ToString('N').Substring(0,16)
    $base = Join-LcPath $script:FixtureRoot $run
    if (Test-Path -LiteralPath $base) { throw 'FixtureExists' }
    foreach ($name in 'root','peer') {
        $path = Join-LcPath $base $name
        $null = [IO.Directory]::CreateDirectory($path)
        Assert-LcPath $path -Required
    }
    [ordered]@{run=$run; paths=(Resolve-SkillSetRun $run); actualScopeSupported=$false}
}

function New-D93Package {
    param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$Package,
        [Parameter(Mandatory)][string]$Version)
    if ($Package -cnotmatch '\Ap[0-9]{1,3}\z') { throw 'SyntheticPackageRequired' }
    $paths = Resolve-SkillSetRun $Run
    $packageRoot = Join-LcPath $paths.base $Package
    if (Test-Path -LiteralPath $packageRoot) { throw 'PackageExists' }
    $contents = [ordered]@{}
    $rows = @(foreach ($key in $script:Targets.Keys) {
        $target = $script:Targets[$key]
        $source = Join-LcPath $script:Canonical $target
        $before = Get-V2File $source
        $bytes = [IO.File]::ReadAllBytes($source)
        if (!$before -or !(Test-V2Hash $before.sha256 (Get-V2Hash $bytes))) { throw 'SourceChanged' }
        $contents[$key] = $bytes
        [ordered]@{source=('stacks/delphi7/skills/'+$target); targetRoot='skills'; target=$target
            componentId=$target.Split('/')[0]; byteLength=$bytes.Length; sha256=$before.sha256}
    })
    $document = ConvertTo-V2Package ([ordered]@{schemaVersion=2;contractId='IR-1';packageId='codex-development-toolkit'
        packageVersion=$Version;stack='delphi7';files=$rows})
    Assert-SkillSetMapping $document
    foreach ($key in $script:Targets.Keys) {
        $path = Join-LcPath $packageRoot ('stacks/delphi7/skills/'+$script:Targets[$key])
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
        Write-LcNew $path $contents[$key]
    }
    Write-V2NewJson (Join-LcPath $packageRoot 'package.json') $document
    Read-SkillSetPackage $paths $Package
}

function Get-D93SyncPlan {
    param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$Package)
    $paths = Resolve-SkillSetRun $Run
    if (Test-Path -LiteralPath $paths.lock) { throw 'LockPresent' }
    $state = Read-SkillSetLedger $paths @{}
    $operation = if ($state.status -ceq 'installed') { 'update' } else { 'install' }
    New-SkillSetPlan -Run $Run -Operation $operation -Package $Package
}

function New-D93Backup {
    param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$Backup)
    $paths = Resolve-SkillSetRun $Run
    $plan = New-SkillSetBackupPlan -Paths $paths -Backup $Backup
    Invoke-SkillSetPathBackup -Paths $paths -Backup $Backup -PlanId $plan.planId -ReceiptSha256 $plan.prior.receipt
}

# Fixed bN snapshot of a completed installation. This does not authorize user update/restore.
function New-SkillSetBackupPlan {
    param([Parameter(Mandatory)]$Paths,[Parameter(Mandatory)][string]$Backup,[switch]$UnderLock)
    if ($Backup -cnotmatch '\Ab[0-9]{1,3}\z') { throw 'SyntheticBackupRequired' }
    Assert-SkillSetPaths $Paths
    if (!$UnderLock -and (Test-Path -LiteralPath $Paths.lock)) { throw 'LockPresent' }
    $namespace = Get-SkillSetNamespace $Paths -UnderLock:$UnderLock
    Assert-SkillSetPeer $Paths
    $prior = Read-SkillSetLedger $Paths @{}
    if ($prior.status -cne 'installed') { throw 'InstalledStateRequired' }
    Assert-SkillSetCurrent $Paths $prior.files
    $dir = Join-LcPath $Paths.base $Backup
    if (Test-Path -LiteralPath $dir) { throw 'BackupExists' }
    $index = $prior.index.ToString('D4')
    $intent = Read-SkillSetRecord (Join-LcPath $Paths.state ($index+'/intent.json'))
    if ($Paths.Contains('userScopeHash')) {
        $scope = Read-SkillSetUserScope $Paths.userScopeHash
        $source = Read-SkillSetPackage $Paths $scope.package
        Assert-SkillSetUserPackage $Paths $source
        Assert-SkillSetEqual $scope.packageSha256 $prior.packageSha256 'UserPackageNotApproved'
    }
    $parents = [ordered]@{}
    foreach ($key in $script:Targets.Keys) {
        $parents[$key] = Get-V2ParentSecurity $Paths.files[$key]
        if ($parents[$key].status -cne 'observed') { throw 'SecurityUnavailable' }
    }
    $backupParent = Get-V2ParentSecurity (Join-LcPath $Paths.base 'probe')
    if ($backupParent.status -cne 'observed') { throw 'SecurityUnavailable' }
    $plan = [ordered]@{action='backup';paths=$Paths;backup=$Backup;backupRoot=$dir;prior=$prior
        package=$intent.package;namespace=$namespace;parents=$parents;backupParent=$backupParent
        actualScopeSupported=(Test-SkillSetActualScope $Paths);requiresExplicitApply=$true}
    $plan.planId = Get-V2Digest $plan
    $plan
}

function Invoke-SkillSetPathBackup {
    param([Parameter(Mandatory)]$Paths,[Parameter(Mandatory)][string]$Backup,
        [Parameter(Mandatory)][string]$PlanId,[Parameter(Mandatory)][string]$ReceiptSha256)
    Assert-SkillSetPaths $Paths
    if ($Backup -cnotmatch '\Ab[0-9]{1,3}\z') { throw 'SyntheticBackupRequired' }
    if (Test-Path -LiteralPath $Paths.lock) { throw 'LockPresent' }
    $lock = [IO.FileStream]::new($paths.lock,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
    try {
        $plan = New-SkillSetBackupPlan -Paths $Paths -Backup $Backup -UnderLock
        if (!(Test-V2Hash $PlanId $plan.planId)) { throw 'BackupPlanChanged' }
        if (!(Test-V2Hash $ReceiptSha256 $plan.prior.receipt)) { throw 'BackupReceiptChanged' }
        $prior = $plan.prior
        $dir = $plan.backupRoot
        $index = $prior.index.ToString('D4')
        foreach ($key in $script:Targets.Keys) {
            Assert-SkillSetPaths $Paths
            Assert-SkillSetPeer $Paths
            Assert-SkillSetEqual $plan.namespace (Get-SkillSetNamespace $Paths -UnderLock) 'NamespaceChanged'
            Assert-V2ParentSecurity $plan.parents[$key]
            Assert-V2ParentSecurity $plan.backupParent
            Assert-SkillSetEqual $prior.files[$key] (Get-SkillSetEvidence $paths.files[$key]) 'TargetChangedDuringBackup'
            $destination = Join-LcPath $dir ('stacks/delphi7/skills/'+$script:Targets[$key])
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
            Write-LcNew $destination ([IO.File]::ReadAllBytes($paths.files[$key]))
            Assert-SkillSetBackup $destination $prior.files[$key]
        }
        Write-V2NewJson (Join-LcPath $dir 'package.json') $plan.package
        Assert-SkillSetPaths $Paths
        Assert-SkillSetPeer $Paths
        Assert-SkillSetEqual $plan.namespace (Get-SkillSetNamespace $Paths -UnderLock) 'NamespaceChanged'
        foreach ($parent in $plan.parents.Values) { Assert-V2ParentSecurity $parent }
        Assert-V2ParentSecurity $plan.backupParent
        Assert-SkillSetCurrent $paths $prior.files
        Assert-SkillSetEqual $prior (Read-SkillSetLedger $paths @{}) 'LedgerChangedDuringBackup'
        if ($Paths.Contains('userScopeHash')) {
            $scope = Read-SkillSetUserScope $Paths.userScopeHash
            Assert-SkillSetUserPackage $Paths (Read-SkillSetPackage $Paths $scope.package)
        }
        Write-V2NewJson (Join-LcPath $dir 'backup.json') ([ordered]@{schemaVersion=93;root=$paths.root;installId=$prior.installId
            transaction=$index;receiptSha256=$prior.receipt;packageSha256=$prior.packageSha256})
        # A backup copies the verified prior package; the approval for its read-back is that receipt's digest.
        $verifyPaths = $paths
        if ($paths.Contains('portableScopeHash') -or $paths.Contains('currentUserScopeHash')) {
            $verifyPaths = [ordered]@{}; foreach ($key in $paths.Keys) { $verifyPaths[$key] = $paths[$key] }
            if($paths.Contains('portableScopeHash')){$verifyPaths.portablePackageHash = $prior.packageSha256}
            else{$verifyPaths.currentUserPackageHash = $prior.packageSha256}
        }
        $verified = Read-SkillSetPackage $verifyPaths $Backup
        [ordered]@{status='backedUp';backup=$Backup;backupRoot=$dir;packageVersion=$verified.document.packageVersion
            packageSha256=$verified.sha256;files=17;installId=$prior.installId;receiptSha256=$prior.receipt
            planId=$plan.planId;actualScopeSupported=(Test-SkillSetActualScope $Paths)}
    } finally { $lock.Dispose() }
}

function New-SkillSetPreparation($Plan,$Intent,$Dir) {
    $items = [ordered]@{}
    $i = 0
    foreach ($key in $script:Targets.Keys) {
        $target = $Plan.paths.files[$key]
        $before = $Intent.before[$key]
        $item = [ordered]@{backupSha256=$null; stage=$null}
        if ($before) {
            Assert-SkillSetEqual $before (Get-SkillSetEvidence $target) "TargetChanged-$key"
            Write-LcNew "$Dir\$key-backup.bin" ([IO.File]::ReadAllBytes($target))
            Assert-SkillSetBackup "$Dir\$key-backup.bin" $before
            $item.backupSha256 = $before.sha256
        }
        if ($Plan.package) {
            $row = $Plan.package.document.files[$i]
            $source = Join-LcPath $Plan.package.root $row.source
            $bytes = [IO.File]::ReadAllBytes($source)
            if (!(Test-V2Hash (Get-V2Hash $bytes) $row.sha256)) { throw 'SourceChanged' }
            Assert-V2ParentSecurity $Plan.parents[$key]
            Assert-LcPath $target
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
            Write-LcNew "$target.stage" $bytes
            $item.stage = Get-SkillSetEvidence "$target.stage"
            if (!(Test-V2Hash $item.stage.sha256 $row.sha256)) { throw 'StageMismatch' }
        }
        $items[$key] = $item
        $i++
    }
    [ordered]@{phase='prepared'; intentSha256=(Get-V2Digest $Intent); items=$items}
}

function Assert-SkillSetReady($Plan,$Prepared,$Dir,$Key) {
    $target = $Plan.paths.files[$Key]
    $old = $Plan.prior.files[$Key]
    Assert-SkillSetPeer $Plan.paths
    if ((Test-SkillSetActualScope $Plan.paths) -or $Plan.paths.Contains('portableScopeHash')) { Assert-SkillSetPaths $Plan.paths }
    if ($Plan.paths.Contains('manager')) {
        Assert-SkillSetEqual $Plan.namespace (Get-SkillSetNamespace $Plan.paths -UnderLock) 'NamespaceChanged'
    }
    Assert-V2ParentSecurity $Plan.parents[$Key]
    Assert-V2ParentSecurity $Plan.stateParent
    if ($old) { Assert-SkillSetBackup "$Dir\$Key-backup.bin" $old }
    Assert-SkillSetEqual $Prepared.items[$Key].stage (Get-SkillSetEvidence "$target.stage") 'StageChanged'
    Assert-SkillSetEqual $old (Get-SkillSetEvidence $target) "TargetChanged-$Key"
}

function Invoke-D93Apply {
    param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$Operation,[string]$Package,
        [Parameter(Mandatory)][string]$PlanId,[switch]$InterruptAfterFirst)
    Invoke-SkillSetPathApply -Paths (Resolve-SkillSetRun $Run) -Operation $Operation -Package $Package -PlanId $PlanId -InterruptAfterFirst:$InterruptAfterFirst
}

function Invoke-SkillSetPathApply {
    param([Parameter(Mandatory)]$Paths,[Parameter(Mandatory)][string]$Operation,[string]$Package,
        [Parameter(Mandatory)][string]$PlanId,[switch]$InterruptAfterFirst)
    Assert-SkillSetPaths $Paths
    Assert-SkillSetUserOperation $Paths $Operation $Package
    $null = Get-SkillSetNamespace $Paths
    $lock = [IO.FileStream]::new($paths.lock,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
    $dir = $null
    try {
        $plan = New-SkillSetPathPlan -Paths $Paths -Operation $Operation -Package $Package -UnderLock
        if (!(Test-V2Hash $PlanId $plan.planId)) { throw 'PlanChanged' }
        if ($plan.noOp) { return [ordered]@{status='noOp'; changed=0; actualScopeSupported=(Test-SkillSetActualScope $Paths)} }
        $installId = if ($plan.prior.status -ceq 'installed') { $plan.prior.installId } else { [guid]::NewGuid().ToString('N') }
        $lockBytes = $script:Utf8.GetBytes((Get-V2Json ([ordered]@{pid=$PID; startedUtc=[DateTime]::UtcNow; installId=$installId; transaction=$plan.transaction})))
        $lock.Write($lockBytes,0,$lockBytes.Length)
        $lock.Flush($true)
        $intent = [ordered]@{
            schemaVersion=93; phase='intent'; transaction=$plan.transaction; operation=$Operation; installId=$installId
            root=$paths.root; targets=$paths.files; planId=$plan.planId; priorReceipt=$plan.prior.receipt; before=$plan.prior.files
            package=if ($plan.package) { $plan.package.document } else { $null }
            parents=$plan.parents; stateParent=$plan.stateParent
        }
        if ($paths.Contains('manager')) { $intent.namespace = $plan.namespace }
        if ($paths.Contains('currentUserScopeHash')) {
            $intent.schemaVersion=102; $intent.recoveryContract='intent-only-abort-v1'; $intent.beforeDirectories=$plan.beforeDirectories
        }
        Assert-V2ParentSecurity $plan.stateParent
        $next = Join-LcPath $paths.state $plan.transaction
        if (Test-Path -LiteralPath $next) { throw 'TransactionCollision' }
        $null = [IO.Directory]::CreateDirectory($next)
        Assert-SkillSetDirectory $next @()
        $dir = $next
        Write-V2NewJson "$dir\intent.json" $intent
        if ($intent.schemaVersion -eq 102) { Write-SkillSetPreparationFence $intent $dir }
        $prepared = New-SkillSetPreparation $plan $intent $dir
        Write-V2NewJson "$dir\prepared.json" $prepared
        Assert-SkillSetEqual $intent (Read-SkillSetRecord "$dir\intent.json") 'IntentChanged'
        Assert-SkillSetEqual $prepared (Read-SkillSetRecord "$dir\prepared.json") 'PreparationChanged'
        if ($plan.package) { Assert-SkillSetEqual $plan.package (Read-SkillSetPackage $paths $Package) 'PackageChanged' }
        # Check all 17 files before any publication, then again at their individual boundaries.
        foreach ($key in $script:Targets.Keys) { Assert-SkillSetReady $plan $prepared $dir $key }
        $done = [ordered]@{}
        $files = New-SkillSetNullMap
        foreach ($key in (Get-SkillSetOrder $Operation)) {
            $target = $paths.files[$key]
            $old = $plan.prior.files[$key]
            $stage = $prepared.items[$key].stage
            Assert-SkillSetReady $plan $prepared $dir $key
            if ($old) {
                $archive = Join-LcPath $dir "$key-original.bin"
                [IO.File]::Move($target,$archive,$false)
                Assert-SkillSetEqual $old (Get-SkillSetEvidence $archive) 'OriginalChanged'
            }
            if ($stage) {
                Assert-SkillSetEqual $stage (Get-SkillSetEvidence "$target.stage") 'StageChanged'
                Assert-LcPath $target
                [IO.File]::Move("$target.stage",$target,$false)
            }
            $files[$key] = Get-SkillSetEvidence $target
            Assert-SkillSetPublication $stage $files[$key] $plan.prior.creation[$key]
            $done[$key] = [ordered]@{phase='done'; transaction=$plan.transaction; key=$key; lastWrite=$files[$key]}
            Write-V2NewJson "$dir\$key-done.json" $done[$key]
            if ($InterruptAfterFirst -and $done.Count -eq 1) { throw 'InjectedAfterFirst' }
        }
        $manifest = New-SkillSetManifest $intent $files
        Write-V2NewJson "$dir\manifest.json" $manifest
        Assert-SkillSetCurrent $paths $files
        if ((Test-SkillSetActualScope $paths) -or $paths.Contains('portableScopeHash')) { Assert-SkillSetPaths $paths }
        Write-V2NewJson "$dir\committed.json" (New-SkillSetReceipt $intent $prepared $done $manifest)
        $check = Read-SkillSetLedger $paths @{}
        Assert-SkillSetCurrent $paths $check.files
        [ordered]@{status=$check.status; changed=17; installId=$installId; transaction=$plan.transaction; actualScopeSupported=(Test-SkillSetActualScope $Paths)}
    } catch {
        $failure = $_
        if ($dir) {
            try { Write-V2NewJson "$dir\failure.json" ([ordered]@{phase='manualRequired'; error=$failure.Exception.Message}) } catch {}
        }
        throw $failure
    } finally { $lock.Dispose() }
}

Export-ModuleMember -Function New-D93Fixture,New-D93Package,Get-D93Plan,Get-D93SyncPlan,Invoke-D93Apply,New-D93Backup,Get-D93RecoveryPlan


