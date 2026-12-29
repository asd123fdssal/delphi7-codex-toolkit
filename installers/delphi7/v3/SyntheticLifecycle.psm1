# Single-entry IR-1 fixture. Never accept a caller-supplied filesystem path.
$core = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../v2/candidate/core.ps1'))
if ((Get-FileHash -LiteralPath $core -Algorithm SHA256).Hash -cne '720F9D2B36D01E2A12E6020BE388137CE9D9AD31068B60C15FBC1D73C51F6CF6') {
    throw 'V2CoreFingerprintMismatch'
}
. $core
$script:FixtureRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../docs/local-only/d85-install'))
$script:Entry = 'delphi7/SKILL.md'
$script:Source = 'stacks/delphi7/skills/' + $script:Entry

function Resolve-V3Run([string]$Run) {
    if ($Run -cnotmatch '\Ar[0-9a-f]{16}\z') { throw 'SyntheticRunRequired' }
    $base = Join-Path $script:FixtureRoot $Run
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($base)).DriveFormat -cne 'NTFS') { throw 'NtfsRequired' }
    $null = Resolve-LcRoot $base
    $root = Resolve-LcRoot (Join-Path $base 'root')
    $peer = Resolve-LcRoot (Join-Path $base 'peer')
    $state = Join-LcPath $root '.codex-dev-toolkit'
    $target = Join-LcPath $root ('.agents/skills/' + $script:Entry)
    if (($state + '\0001\committed.json').Length -gt 248 -or ($target + '.stage').Length -gt 248) { throw 'PathLengthUnsupported' }
    [ordered]@{base=$base; root=$root; peer=$peer; state=$state; target=$target; lock=(Join-LcPath $base 'lifecycle.lock')}
}

function Get-V3Evidence([string]$Path) {
    $file = Get-V2Evidence $Path
    if (!$file) { return $null }
    if ($file.metadata.securityStatus -cne 'observed') { throw 'SecurityUnavailable' }
    # Use only the local NTFS identifier. Do not parse translated prose or fall back to time or hash.
    $id = & (Join-Path ([Environment]::SystemDirectory) 'fsutil.exe') file queryfileid $Path
    if ($LASTEXITCODE -ne 0 -or $id -isnot [string] -or $id -cnotmatch '0x([a-fA-F0-9]{32})\s*\z') { throw 'FileIdUnavailable' }
    $file.fileId = $Matches[1].ToLowerInvariant()
    $file.fileIdStatus = 'observed'
    # Keep the full precision of the observed strings through the v2 JSON reader.
    foreach ($field in 'creationTimeUtc','lastWriteTimeUtc') { $file.metadata[$field] = 'utc=' + $file.metadata[$field] }
    $file
}

function Assert-V3Equal($Expected,$Observed,[string]$Reason) {
    if ((Get-V2Digest $Expected) -cne (Get-V2Digest $Observed)) { throw $Reason }
}

function Assert-V3Publication($Stage,$File,$PreviousCreation) {
    # A fresh name can inherit exactly the previous creation time on NTFS.
    # This exception is confined to publishing the new file. The archived object
    # and every subsequent observation must still match all fields exactly.
    if ($Stage -and $File -and $PreviousCreation -and $File.metadata.creationTimeUtc -ceq $PreviousCreation) {
        $expected = [ordered]@{}
        foreach ($key in $Stage.Keys) { $expected[$key] = $Stage[$key] }
        $expected.metadata = [ordered]@{}
        foreach ($key in $Stage.metadata.Keys) { $expected.metadata[$key] = $Stage.metadata[$key] }
        $expected.metadata.creationTimeUtc = $PreviousCreation
        Assert-V3Equal $expected $File 'PublicationMismatch'
    } else { Assert-V3Equal $Stage $File 'PublicationMismatch' }
}

function Assert-V3Directory([string]$Path,[string[]]$Names) {
    Assert-LcPath $Path -Required
    if (![IO.Directory]::Exists($Path)) { throw 'DirectoryExpected' }
    $found = @(Get-ChildItem -LiteralPath $Path -Force | ForEach-Object { $_.Name })
    Assert-V3Equal @(Get-V2Sorted $Names) @(Get-V2Sorted $found) 'UnexpectedOrMissingEntry'
}

function Read-V3Record([string]$Path) {
    $value = Read-V2Json $Path
    if (!(Test-V2Hash (Get-V2Digest $value) (Get-V2File $Path).sha256)) { throw 'NoncanonicalRecord' }
    $value
}

function Read-V3Package($Paths,[string]$Package) {
    if ($Package -cnotmatch '\Ap[0-9]{1,3}\z') { throw 'SyntheticPackageRequired' }
    $packagePath = Join-Path $Paths.base $Package
    $p = Read-V2Package $packagePath
    if ($p.document.files.Count -ne 1 -or $p.document.files[0].source -cne $script:Source) { throw 'UnsupportedSelection' }
    if (!(Test-V2Hash $p.sha256 (Get-V2Digest $p.document))) { throw 'CanonicalPackageRequired' }
    $p
}

function Assert-V3Transition($Previous,$Intent,$Paths,[string]$Index) {
    Assert-V2Fields $Intent @('schemaVersion','phase','transaction','operation','installId','root','target','planId','priorReceipt','before','package','parent','stateParent')
    if ($Intent.schemaVersion -isnot [long] -or $Intent.schemaVersion -ne 3 -or $Intent.phase -cne 'intent' -or
        $Intent.transaction -cne $Index -or $Intent.root -cne $Paths.root -or $Intent.target -cne $Paths.target -or
        $Intent.installId -cnotmatch '\A[0-9a-f]{32}\z' -or $Intent.planId -cnotmatch '\A[0-9a-f]{64}\z') { throw 'InvalidIntent' }
    Assert-V3Equal $Previous.receipt $Intent.priorReceipt 'BrokenReceiptChain'
    Assert-V3Equal $Previous.file $Intent.before 'InvalidBeforeImage'
    if ($Previous.status -ceq 'installed') {
        if ($Intent.operation -cnotin 'update','uninstall' -or $Intent.installId -cne $Previous.installId) { throw 'OwnershipMismatch' }
    } elseif ($Intent.operation -cne 'install' -or $Intent.installId -ceq $Previous.installId) { throw 'InstallationRequired' }
    if ($Intent.operation -ceq 'uninstall') {
        if ($null -ne $Intent.package) { throw 'UnexpectedPackage' }
    } else {
        $package = ConvertTo-V2Package $Intent.package
        if ($package.files.Count -ne 1 -or $package.files[0].source -cne $script:Source) { throw 'UnexpectedMapping' }
        Assert-V3Equal $package $Intent.package 'UnexpectedPackage'
    }
}

function New-V3Manifest($Intent,$File) {
    $status = if ($Intent.operation -ceq 'uninstall') { 'removed' } else { 'installed' }
    [ordered]@{
        schemaVersion=3; transaction=$Intent.transaction; installId=$Intent.installId; root=$Intent.root
        scope='synthetic'; status=$status; target=$script:Entry; owned=($status -ceq 'installed')
        packageSha256=if ($Intent.package) { Get-V2Digest $Intent.package } else { $null }
        packageVersion=if ($Intent.package) { $Intent.package.packageVersion } else { $null }
        file=$File
    }
}

function New-V3Receipt($Intent,$Prepared,$Done,$Manifest) {
    [ordered]@{
        phase='committed'; transaction=$Intent.transaction; installId=$Intent.installId
        intentSha256=(Get-V2Digest $Intent); preparedSha256=(Get-V2Digest $Prepared)
        doneSha256=(Get-V2Digest $Done); manifestSha256=(Get-V2Digest $Manifest)
    }
}

function Read-V3Ledger($Paths,$Report) {
    $previous = [ordered]@{status='absent'; installId=$null; file=$null; receipt=$null; index=0; packageSha256=$null; creation=$null}
    if (!(Test-Path -LiteralPath $Paths.state)) { return $previous }
    $entries = @(Get-ChildItem -LiteralPath $Paths.state -Force | Sort-Object Name)
    if (!$entries.Count -or $entries.Count -gt 9999) { throw 'UnknownTransactionSet' }
    foreach ($entry in $entries) {
        $index = ($previous.index+1).ToString('D4')
        # Never attribute a previous transaction's verified backup or last write
        # to an unexpected entry, including a directory without an intent.
        $report.transaction = $entry.Name
        $report.phase = 'unverified'
        foreach ($field in 'before','expectedAfter','backupVerified','originalVerified','lastWrite') {
            $report[$field] = $null
        }
        if (!$entry.PSIsContainer -or $entry.Name -cne $index) { throw 'UnknownTransaction' }
        $dir = $entry.FullName
        Assert-LcPath $dir -Required
        $intent = Read-V3Record "$dir\intent.json"
        Assert-V3Transition $previous $intent $Paths $index
        $report.phase = 'intent'
        $report.before = $intent.before
        $report.expectedAfter = if ($intent.package) { $intent.package.files[0].sha256 } else { $null }
        $names = @('intent.json','prepared.json','done.json','manifest.json','committed.json')
        if ($intent.before) {
            $names += 'backup.bin','original.bin'
            $report.backupVerified = $false
            $backup = Get-V2File "$dir\backup.bin"
            if (!$backup -or !(Test-V2Hash $backup.sha256 $intent.before.sha256) -or $backup.byteLength -ne $intent.before.byteLength) { throw 'InvalidBackup' }
            $report.backupVerified = $true
            $report.originalVerified = $false
        }
        $prepared = Read-V3Record "$dir\prepared.json"
        Assert-V2Fields $prepared @('phase','intentSha256','backupSha256','stage')
        if ($prepared.phase -cne 'prepared' -or !(Test-V2Hash $prepared.intentSha256 (Get-V2Digest $intent))) { throw 'InvalidPreparation' }
        Assert-V3Equal $(if ($intent.before) { $intent.before.sha256 }) $prepared.backupSha256 'InvalidBackupHash'
        if ($intent.package) {
            $row = $intent.package.files[0]
            if (!$prepared.stage -or !(Test-V2Hash $row.sha256 $prepared.stage.sha256) -or $row.byteLength -ne $prepared.stage.byteLength) { throw 'InvalidStage' }
        } elseif ($null -ne $prepared.stage) { throw 'UnexpectedStage' }
        $report.phase = 'prepared'
        if ($intent.before) {
            Assert-V3Equal $intent.before (Get-V3Evidence "$dir\original.bin") 'OriginalMissingOrChanged'
            $report.originalVerified = $true
        }
        $done = Read-V3Record "$dir\done.json"
        Assert-V2Fields $done @('phase','transaction','lastWrite')
        if ($done.phase -cne 'done' -or $done.transaction -cne $index) { throw 'InvalidDone' }
        Assert-V3Publication $prepared.stage $done.lastWrite $previous.creation
        $report.phase = 'done'
        $report.lastWrite = $done.lastWrite
        $manifest = Read-V3Record "$dir\manifest.json"
        Assert-V3Equal (New-V3Manifest $intent $done.lastWrite) $manifest 'InvalidManifest'
        $report.phase = 'manifest'
        $receipt = Read-V3Record "$dir\committed.json"
        Assert-V3Equal (New-V3Receipt $intent $prepared $done $manifest) $receipt 'InvalidReceipt'
        Assert-V3Directory $dir $names
        $report.phase = 'committed'
        $previous = [ordered]@{
            status=$manifest.status; installId=$manifest.installId; file=$manifest.file
            receipt=(Get-V2Digest $receipt); index=($previous.index+1); packageSha256=$manifest.packageSha256
            creation=if ($manifest.file) { $manifest.file.metadata.creationTimeUtc } else { $previous.creation }
        }
    }
    $previous
}

function Assert-V3SkillDirectory($Paths,$State,$Current) {
    $parentDir = [IO.Path]::GetDirectoryName($paths.target)
    if (Test-Path -LiteralPath $parentDir) {
        if ($state.status -ceq 'absent') { throw 'UnownedSkillDirectory' }
        $names = if ($current) { @('SKILL.md') } else { @() }
        Assert-V3Directory $parentDir @($names)
    }
}

function Get-V3RecoveryPlan([Parameter(Mandatory)][string]$Run) {
    $report = [ordered]@{
        status='unknown'; manualRequired=$true; applySupported=$false; actualScopeSupported=$false
        transaction=$null; phase='unknown'; before=$null; expectedAfter=$null; lastWrite=$null
        backupVerified=$null; originalVerified=$null; current=$null; stage=$null; reason=$null
    }
    try {
        $paths = Resolve-V3Run $Run
        if (Test-Path -LiteralPath $paths.lock) { throw 'LockPresent' }
        $report.current = Get-V3Evidence $paths.target
        $report.stage = Get-V3Evidence ($paths.target + '.stage')
        $state = Read-V3Ledger $paths $report
        Assert-V3Equal $state.file $report.current 'CurrentMissingUnownedOrChanged'
        if ($report.stage) { throw 'OrphanStage' }
        Assert-V3SkillDirectory $paths $state $report.current
        if (Test-Path -LiteralPath $paths.lock) { throw 'LockPresent' }
        $report.status = $state.status
        $report.manualRequired = $false
    } catch { $report.reason = $_.Exception.Message }
    $report
}

function New-V3Plan {
    param(
        [Parameter(Mandatory)][string]$Run,
        [Parameter(Mandatory)][ValidateSet('install','update','uninstall',IgnoreCase=$false)][string]$Operation,
        [string]$Package,
        [switch]$UnderLock
    )
    $paths = Resolve-V3Run $Run
    if (!$UnderLock -and (Test-Path -LiteralPath $paths.lock)) { throw 'LockPresent' }
    if (Test-Path -LiteralPath (Join-LcPath $paths.peer '.agents/skills/delphi7')) { throw 'PeerSkillCollision' }
    $state = Read-V3Ledger $paths @{}
    $current = Get-V3Evidence $paths.target
    Assert-V3Equal $state.file $current 'CurrentMissingUnownedOrChanged'
    Assert-V3SkillDirectory $paths $state $current
    $parent = Get-V2ParentSecurity $paths.target
    $stateParent = Get-V2ParentSecurity (Join-Path $paths.state 'probe')
    if ($parent.status -cne 'observed' -or $stateParent.status -cne 'observed') { throw 'SecurityUnavailable' }
    $p = $null
    $noOp = $false
    if ($Operation -ceq 'uninstall') {
        if ($Package) { throw 'UnexpectedPackage' }
        $noOp = $state.status -cne 'installed'
    } else {
        $p = Read-V3Package $paths $Package
        if ($state.status -ceq 'installed') {
            $noOp = Test-V2Hash $p.sha256 $state.packageSha256
            if (!$noOp -and $Operation -ceq 'install') { throw 'UseUpdate' }
        } elseif ($Operation -ceq 'update') { throw 'InstalledStateRequired' }
    }
    if ($state.index -ge 9999) { throw 'TransactionLimit' }
    $plan = [ordered]@{
        operation=$Operation; paths=$paths; prior=$state; transaction=($state.index+1).ToString('D4')
        package=$p; parent=$parent; stateParent=$stateParent; noOp=$noOp; actualScopeSupported=$false
    }
    $plan.planId = Get-V2Digest $plan
    $plan
}

function Get-V3Plan {
    param([Parameter(Mandatory)][string]$Run,[Parameter(Mandatory)][string]$Operation,[string]$Package)
    New-V3Plan @PSBoundParameters
}

function Invoke-V3Apply {
    param(
        [Parameter(Mandatory)][string]$Run,
        [Parameter(Mandatory)][string]$Operation,
        [string]$Package,
        [Parameter(Mandatory)][string]$PlanId,
        [ValidateSet('none','prepared','archived','done','manifest')][string]$InterruptAt='none'
    )
    $paths = Resolve-V3Run $Run
    $lock = [IO.FileStream]::new($paths.lock,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
    $dir = $null
    try {
        $plan = New-V3Plan -Run $Run -Operation $Operation -Package $Package -UnderLock
        if (!(Test-V2Hash $PlanId $plan.planId)) { throw 'PlanChanged' }
        if ($plan.noOp) { return [ordered]@{status='noOp'; changed=0; actualScopeSupported=$false} }
        $old = $plan.prior.file
        $installId = if ($old) { $plan.prior.installId } else { [guid]::NewGuid().ToString('N') }
        $lockBytes = $script:Utf8.GetBytes((Get-V2Json ([ordered]@{pid=$PID; startedUtc=[DateTime]::UtcNow; installId=$installId; transaction=$plan.transaction})))
        $lock.Write($lockBytes,0,$lockBytes.Length)
        $lock.Flush($true)
        $intent = [ordered]@{
            schemaVersion=3; phase='intent'; transaction=$plan.transaction; operation=$Operation; installId=$installId
            root=$paths.root; target=$paths.target; planId=$plan.planId; priorReceipt=$plan.prior.receipt; before=$old
            package=if ($plan.package) { $plan.package.document } else { $null }
            parent=$plan.parent; stateParent=$plan.stateParent
        }
        Assert-V2ParentSecurity $plan.stateParent
        $next = Join-LcPath $paths.state $plan.transaction
        if (Test-Path -LiteralPath $next) { throw 'TransactionCollision' }
        $null = [IO.Directory]::CreateDirectory($next)
        Assert-V3Directory $next @()
        $dir = $next
        Write-V2NewJson "$dir\intent.json" $intent
        $backupHash = $null
        if ($old) {
            Assert-V3Equal $old (Get-V3Evidence $paths.target) 'TargetChanged'
            Write-LcNew "$dir\backup.bin" ([IO.File]::ReadAllBytes($paths.target))
            $backupHash = (Get-V2File "$dir\backup.bin").sha256
            if (!(Test-V2Hash $backupHash $old.sha256)) { throw 'BackupMismatch' }
        }
        Assert-V2ParentSecurity $plan.parent
        $stage = $paths.target + '.stage'
        $staged = $null
        if ($plan.package) {
            $source = Join-LcPath $plan.package.root $script:Source
            $bytes = [IO.File]::ReadAllBytes($source)
            $hash = $intent.package.files[0].sha256
            if (!(Test-V2Hash (Get-V2Hash $bytes) $hash)) { throw 'SourceChanged' }
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($paths.target))
            Write-LcNew $stage $bytes
            $staged = Get-V3Evidence $stage
            if (!(Test-V2Hash $staged.sha256 $hash)) { throw 'StageMismatch' }
        }
        $prepared = [ordered]@{phase='prepared'; intentSha256=(Get-V2Digest $intent); backupSha256=$backupHash; stage=$staged}
        Write-V2NewJson "$dir\prepared.json" $prepared
        if ($InterruptAt -ceq 'prepared') { throw 'InjectedPrepared' }
        Assert-V3Equal $intent (Read-V3Record "$dir\intent.json") 'IntentChanged'
        Assert-V3Equal $prepared (Read-V3Record "$dir\prepared.json") 'PreparationChanged'
        if ($plan.package) { Assert-V3Equal $plan.package (Read-V3Package $paths $Package) 'PackageChanged' }
        if (Test-Path -LiteralPath (Join-LcPath $paths.peer '.agents/skills/delphi7')) { throw 'PeerSkillCollision' }
        Assert-V2ParentSecurity $plan.parent
        Assert-V2ParentSecurity $plan.stateParent
        if ($old) {
            if (!(Test-V2Hash (Get-V2File "$dir\backup.bin").sha256 $old.sha256)) { throw 'BackupChanged' }
            Assert-LcPath "$dir\original.bin"
            Assert-V3Equal $old (Get-V3Evidence $paths.target) 'TargetChanged'
            [IO.File]::Move($paths.target,"$dir\original.bin",$false)
            Assert-V3Equal $old (Get-V3Evidence "$dir\original.bin") 'OriginalChanged'
        }
        if ($InterruptAt -ceq 'archived') { throw 'InjectedArchived' }
        if ($staged) {
            Assert-V3Equal $staged (Get-V3Evidence $stage) 'StageChanged'
            Assert-LcPath $paths.target
            [IO.File]::Move($stage,$paths.target,$false)
        }
        $current = Get-V3Evidence $paths.target
        Assert-V3Publication $staged $current $plan.prior.creation
        $done = [ordered]@{phase='done'; transaction=$plan.transaction; lastWrite=$current}
        Write-V2NewJson "$dir\done.json" $done
        if ($InterruptAt -ceq 'done') { throw 'InjectedDone' }
        $manifest = New-V3Manifest $intent $current
        Write-V2NewJson "$dir\manifest.json" $manifest
        if ($InterruptAt -ceq 'manifest') { throw 'InjectedManifest' }
        Assert-V3Equal $current (Get-V3Evidence $paths.target) 'TargetChangedBeforeCommit'
        Write-V2NewJson "$dir\committed.json" (New-V3Receipt $intent $prepared $done $manifest)
        $check = Read-V3Ledger $paths @{}
        Assert-V3Equal $check.file (Get-V3Evidence $paths.target) 'PostCommitMismatch'
        [ordered]@{status=$check.status; changed=1; installId=$installId; transaction=$plan.transaction; actualScopeSupported=$false}
    } catch {
        $failure = $_
        if ($dir) {
            try { Write-V2NewJson "$dir\failure.json" ([ordered]@{phase='manualRequired'; error=$failure.Exception.Message}) } catch {}
        }
        throw $failure
    } finally { $lock.Dispose() }
}

Export-ModuleMember -Function Get-V3Plan,Invoke-V3Apply,Get-V3RecoveryPlan
