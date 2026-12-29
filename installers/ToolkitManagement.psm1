# Presentation, immutable scope receipt and package staging; lifecycle remains in the current-user adapter.
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$script:Utf8=[Text.UTF8Encoding]::new($false,$true)

function Assert-ToolkitInputPath([string]$Path) {
    # This small pre-import guard protects the files needed to load the engine guards.
    if(!$IsWindows -or $PSVersionTable.PSVersion -lt [version]'7.4'){throw 'Windows and PowerShell 7.4 or later are required.'}
    if($Path -cnotmatch '\A[A-Z]:\\.+[^\\]\z' -or [IO.Path]::GetFullPath($Path) -cne $Path){throw 'Use an absolute canonical local path, with its exact directory spelling.'}
    $node=$Path.Substring(0,3)
    if([IO.DriveInfo]::new($node).DriveFormat -cne 'NTFS'){throw 'NTFS is required.'}
    foreach($part in $Path.Substring(3).Split('\')){
        if(!$part -or $part -match '~[0-9]|[. ]$|[<>:"|?*\\/\x00-\x1f]|^(con(in\$|out\$)?|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³]) *(?:\.|$)'){throw 'Ambiguous or unsupported path.'}
        $node=[IO.Path]::Combine($node,$part)
        try{$item=Get-Item -LiteralPath $node -Force -ErrorAction Stop}
        catch{
            if($_.Exception -is [Management.Automation.ItemNotFoundException]){continue}
            throw
        }
        if($item.Name -cne $part -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Linked or aliased paths are not supported.'}
        if(@(Get-Item -LiteralPath $node -Stream * -Force | Where-Object Stream -ne ':$DATA').Count){throw 'Alternate data streams are not supported; the manager does not remove them.'}
    }
}
function Read-ToolkitBytes([string]$Path,[long]$Limit=4MB) {
    Assert-ToolkitInputPath $Path
    $item=Get-Item -LiteralPath $Path -Force
    if($item.PSIsContainer -or $item.Length -gt $Limit){throw "Missing, oversized or invalid input: $Path"}
    $bytes=[IO.File]::ReadAllBytes($Path)
    if($bytes.Length -gt $Limit){throw "Input grew while reading: $Path"}
    return ,$bytes
}
function Get-ToolkitHash([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}
function Read-ToolkitJson([string]$Path) {
    $bytes=Read-ToolkitBytes $Path
    $text=$script:Utf8.GetString($bytes)
    $json=[Text.Json.JsonDocument]::Parse($text)
    try { Assert-ToolkitJsonKeys $json.RootElement } finally {$json.Dispose()}
    ConvertFrom-Json -InputObject $text -AsHashtable
}
function Assert-ToolkitJsonKeys($Element) {
    if($Element.ValueKind -eq [Text.Json.JsonValueKind]::Object){
        $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach($property in $Element.EnumerateObject()){
            if(!$keys.Add($property.Name)){throw 'Duplicate JSON property.'}
            Assert-ToolkitJsonKeys $property.Value
        }
    }elseif($Element.ValueKind -eq [Text.Json.JsonValueKind]::Array){foreach($value in $Element.EnumerateArray()){Assert-ToolkitJsonKeys $value}}
}
function Assert-ToolkitRow([string]$Root,$Row) {
    if($Row.path -cnotmatch '\A[a-zA-Z0-9._/-]+\z' -or $Row.path.Split('/') -contains '..' -or $Row.path.StartsWith('/')){throw 'Invalid integrity manifest path.'}
    if($Row.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $Row.byteLength -isnot [long] -or $Row.byteLength -lt 0){throw 'Invalid integrity manifest fingerprint.'}
    $bytes=Read-ToolkitBytes (Join-Path $Root $Row.path)
    if($bytes.Length -ne $Row.byteLength -or (Get-ToolkitHash $bytes) -cne $Row.sha256){throw "Release integrity check failed: $($Row.path). Extract a verified release again; do not edit fingerprints."}
}
function Import-ToolkitRuntime([string]$Root) {
    $ConfirmPreference='None'
    $expected=@(
        'installers/codex-skills/SyntheticSkillSet.psm1','installers/codex-skills/UserScope.ps1',
        'installers/codex-skills/PortableScope.ps1','installers/codex-skills/SharedHomeLayout.psm1',
        'installers/delphi7/v3/SyntheticLifecycle.psm1','installers/delphi7/v2/candidate/core.ps1',
        'installers/delphi7/candidate/lifecycle.ps1','installers/codex-skills/NativeFileId.ps1',
        'installers/codex-skills/CurrentUserScope.ps1','installers/codex-skills/ExplicitSkillSet.ps1',
        'installers/codex-skills/CurrentUserSkillSet.psm1','installers/codex-skills/current-user-skills.ps1',
        'installers/codex-skills/IntentAbort.ps1')
    $inputs=Read-ToolkitJson (Join-Path $Root 'tools/release/build-inputs.json')
    foreach($path in @('Toolkit.ps1','installers/ToolkitManagement.psm1','installers/codex-skills/ParentBootstrap.psm1',
        'installers/codex-skills/current-user-runtime.json','package.json','LICENSE','NOTICE.md')){
        $rows=@($inputs.files | Where-Object path -CEQ $path)
        if($rows.Count -ne 1){throw "Release integrity manifest has no unique entry for $path."}
        Assert-ToolkitRow $Root $rows[0]
    }
    $manifest=Read-ToolkitJson (Join-Path $Root 'installers/codex-skills/current-user-runtime.json')
    if($manifest.schemaVersion -ne 1 -or $manifest.scope -cne 'current-user' -or
        $manifest.entry -cne 'installers/codex-skills/current-user-skills.ps1' -or $manifest.files.Count -ne 13){throw 'The exact current-user runtime manifest is required.'}
    foreach($path in $expected){
        $rows=@($manifest.files | Where-Object path -CEQ $path)
        if($rows.Count -ne 1){throw "The runtime manifest must contain exactly one $path."}
        Assert-ToolkitRow $Root $rows[0]
    }
    $script:Lifecycle=Import-Module (Join-Path $Root 'installers/codex-skills/CurrentUserSkillSet.psm1') -Scope Local -PassThru
    $script:Core=& $script:Lifecycle {$script:Core}
    $script:Bootstrap=Import-Module (Join-Path $Root 'installers/codex-skills/ParentBootstrap.psm1') -Scope Local -PassThru
}
function Read-ToolkitPackage([string]$Root) {
    $ConfirmPreference='None'
    & $script:Core {
        param($root)
        $path=Join-LcPath $root 'package.json';$before=Get-V2File $path
        if(!$before -or $before.byteLength -gt 4MB){throw 'PackageMissingOrTooLarge'}
        $raw=[IO.File]::ReadAllBytes($path)
        if(!(Test-V2Hash $before.sha256 (Get-V2Hash $raw))){throw 'PackageChangedDuringRead'}
        $document=ConvertFrom-V2PackageJson ($script:Utf8.GetString($raw))
        Assert-SkillSetMapping $document
        if(!(Test-V2Hash $before.sha256 (Get-V2Digest $document))){throw 'CanonicalPackageRequired'}
        foreach($row in $document.files){
            $actual=Get-V2File (Join-LcPath $root $row.source)
            if(!$actual -or $actual.byteLength -ne $row.byteLength -or !(Test-V2Hash $actual.sha256 $row.sha256)){throw 'PayloadFingerprintMismatch'}
        }
        Assert-SkillSetClosure $root
        [ordered]@{root=$root;sha256=$before.sha256;document=$document}
    } $Root
}
function Invoke-ToolkitLifecycle([string]$Command,[hashtable]$Arguments) {
    $ConfirmPreference='None'
    & $script:Lifecycle {param($name,$parameters); & $name @parameters} $Command $Arguments
}
function New-ToolkitDirectory([string]$Path) {
    $ConfirmPreference='None'
    & $script:Core {param($p);Assert-LcPath $p;$null=Get-PortableSkillDirectory ([IO.Path]::GetDirectoryName($p))} $Path
    & $script:Bootstrap {param($p);New-BootstrapDirectory $p} $Path
    & $script:Core {param($p);$null=Get-PortableSkillDirectory $p} $Path
}
function Write-ToolkitNew([string]$Path,[byte[]]$Bytes) {
    $ConfirmPreference='None'
    & $script:Core {param($p,$b);Write-LcNew $p $b} $Path $Bytes
}
function Get-ToolkitSlot([string]$Root,[string]$Prefix) {
    for($i=1;$i -le 999;$i++){
        $name=$Prefix+$i
        if(!(Test-Path -LiteralPath (Join-Path $Root $name))){return $name}
    }
    throw 'No free package or backup identifier remains. Preserve existing records.'
}
function Get-ToolkitPackageSlot([string]$Root,$Package) {
    $ConfirmPreference='None'
    foreach($entry in @(Get-ChildItem -LiteralPath $Root -Force -ErrorAction Stop)){
        if($entry.Name -cmatch '\Ap[0-9]{1,3}\z' -and $entry.PSIsContainer){
            $path=Join-Path $entry.FullName 'package.json'
            if(Test-Path -LiteralPath $path){
                $hash=Get-ToolkitHash (Read-ToolkitBytes $path)
                if($hash -ceq $Package.sha256){$null=Read-ToolkitPackage $entry.FullName;return $entry.Name}
            }
        }
    }
    Get-ToolkitSlot $Root 'p'
}
function Copy-ToolkitPackage([string]$RuntimeRoot,[string]$PackageRoot,[string]$Slot,$Package) {
    $ConfirmPreference='None'
    $destination=Join-Path $PackageRoot $Slot
    if(Test-Path -LiteralPath $destination){
        $existing=Read-ToolkitPackage $destination
        if($existing.sha256 -cne $Package.sha256){throw 'Existing staged package differs; no file was overwritten.'}
        return
    }
    New-ToolkitDirectory $destination
    foreach($relative in @('package.json','LICENSE','NOTICE.md')+@($Package.document.files | ForEach-Object source)){
        $path=Join-Path $destination $relative
        $parent=[IO.Path]::GetDirectoryName($path)
        $missing=[Collections.Generic.Stack[string]]::new()
        while(!(Test-Path -LiteralPath $parent)){$missing.Push($parent);$parent=[IO.Path]::GetDirectoryName($parent)}
        while($missing.Count){New-ToolkitDirectory $missing.Pop()}
        $bytes=Read-ToolkitBytes (Join-Path $RuntimeRoot $relative)
        Write-ToolkitNew $path $bytes
    }
    $copy=Read-ToolkitPackage $destination
    if($copy.sha256 -cne $Package.sha256){throw 'Staged package changed; preserve it for inspection.'}
}
function Read-ToolkitReceipt([string]$PackageRoot,$HostInfo) {
    $ConfirmPreference='None'
    $path=Join-Path $PackageRoot 'toolkit-manager.json'
    $record=Read-ToolkitJson $path
    & $script:Core {param($r);Assert-V2Fields $r @('schemaVersion','manager','home','userSid','computerName','packageRoot','scopeFile','scopeSha256')} $record
    if($record.schemaVersion -ne 1 -or $record.manager -cne 'codex-toolkit-manager' -or
        $record.home -cne $HostInfo.profile -or $record.userSid -cne $HostInfo.sid -or $record.computerName -cne $HostInfo.computer -or
        $record.packageRoot -cne $PackageRoot -or $record.scopeFile -cne (Join-Path $PackageRoot 'current-user-scope.json') -or
        $record.scopeSha256 -cnotmatch '\A[0-9a-f]{64}\z'){throw 'Management receipt does not match this host and package directory. Existing installations cannot be adopted.'}
    $hash=Get-ToolkitHash (Read-ToolkitBytes $path)
    & $script:Core {param($r,$h);if(!(Test-V2Hash (Get-V2Digest $r) $h)){throw 'NoncanonicalManagerReceipt'}} $record $hash
    @{ScopeFile=$record.scopeFile;ScopeSha256=$record.scopeSha256}
}
function Show-ToolkitPlan([string]$Label,$Plan) {
    $ConfirmPreference='None'
    # Keep the review readable; the exact full plan is still passed to the existing engine.
    if($Plan.Contains('plan') -and $Plan.plan.Contains('kind') -and $Plan.plan.kind -ceq 'parent-bootstrap'){
        $Plan=[ordered]@{planId=$Plan.planId;missing=$Plan.missing;receipt=$Plan.plan.receipt;applySupported=$Plan.applySupported}
    }elseif($Plan.Contains('paths') -and $Plan.Contains('planId')){
        $summary=[ordered]@{planId=$Plan.planId;home=$Plan.paths.root;packageRoot=$Plan.paths.base}
        foreach($field in 'operation','action','noOp','backup','backupRoot'){if($Plan.Contains($field)){$summary[$field]=$Plan[$field]}}
        if($Plan.Contains('package') -and $Plan.package){
            if($Plan.package.Contains('document')){
                $summary.packageVersion=$Plan.package.document.packageVersion;$summary.packageSha256=$Plan.package.sha256
            }else{$summary.packageVersion=$Plan.package.packageVersion}
        }
        if($Plan.Contains('prior')){$summary.priorReceipt=$Plan.prior.receipt}
        $Plan=$summary
    }elseif($Plan.Contains('deploymentId') -and $Plan.Contains('parents')){
        $summary=[ordered]@{}
        foreach($field in 'scope','deploymentId','home','packageRoot','userSid','computerName','initialState'){$summary[$field]=$Plan[$field]}
        $summary.observedParents=@($Plan.parents | ForEach-Object path)
        $Plan=$summary
    }
    Write-Host ("`n$Label")
    Write-Host (ConvertTo-Json -InputObject $Plan -Depth 60)
}
function Get-ToolkitPreparedResult([hashtable]$Scope,[string]$Action) {
    $ConfirmPreference='None'
    $state=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillStatus' $Scope
    [ordered]@{status='prepared';manualRequired=$state.manualRequired;requestedAction=$Action;requestedActionApplied=$false;
        resumeAction=$Action;message='Preparation was retained. Review the verified state and rerun the same action to continue.';verification=$state}
}
function Invoke-ToolkitManagement {
    [CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
    param([Parameter(Mandatory)][string]$RuntimeRoot,
        [ValidateSet('status','install','update','backup','restore','uninstall','repair',IgnoreCase=$false)][string]$Action='status',
        [Parameter(Mandatory)][string]$PackageRoot,[ValidatePattern('\Ab[0-9]{1,3}\z')][string]$Backup,[switch]$Apply)
    if($Action -ceq 'status' -and $Apply){throw 'Status is read-only; omit -Apply.'}
    if($Backup -and $Action -cnotin 'backup','restore'){throw '-Backup is valid only for backup and restore.'}
    if($Action -ceq 'restore' -and !$Backup){throw 'Restore requires -Backup bN from this installation.'}
    Write-Progress -Activity 'Toolkit management' -Status 'Verifying runtime and package integrity' -PercentComplete 5
    try {
        Import-ToolkitRuntime $RuntimeRoot
        $package=Read-ToolkitPackage $RuntimeRoot
        $hostInfo=& $script:Core {$ConfirmPreference='None';Get-PortableSkillHost}
        & $script:Core {param($h,$p);$ConfirmPreference='None';Assert-CurrentUserLocations $h.profile $p;Assert-CurrentUserHost $h.profile $h.sid $h.computer;Assert-LcPath $p} $hostInfo $PackageRoot
        if($PackageRoot -ieq $RuntimeRoot -or $PackageRoot.StartsWith($RuntimeRoot+'\',[StringComparison]::OrdinalIgnoreCase) -or
            $RuntimeRoot.StartsWith($PackageRoot+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'PackageRoot must be separate from the extracted runtime directory.'}
        $receiptFile=Join-Path $PackageRoot 'toolkit-manager.json'
        $scopeFile=Join-Path $PackageRoot 'current-user-scope.json'
        $namespace=Join-Path $hostInfo.profile '.codex-dev-toolkit/codex-skills'
        $owned=Test-Path -LiteralPath $receiptFile
        $scope=$null;$status=$null
        if($owned){
            $scope=Read-ToolkitReceipt $PackageRoot $hostInfo
            $status=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillStatus' $scope
            if($Action -ceq 'status'){return $status}
            if($status.manualRequired -and $Action -cne 'repair'){throw "Installation requires manual assessment: $($status.reason). No update or cleanup was attempted."}
        }else{
            if((Test-Path -LiteralPath $namespace) -or (Test-Path -LiteralPath $scopeFile)){
                throw 'An existing installation or scope was found without this manager receipt. It cannot be adopted. Preserve its original records and use its reviewed management procedure.'
            }
            & $script:Core {param($n);$ConfirmPreference='None';Assert-PortableSkillNamespaceParent @{manager=$n}} $namespace
            # Unknown Skill trees are not an absent managed installation, even for status.
            foreach($component in @($package.document.files.componentId | Select-Object -Unique)){
                foreach($loader in '.agents/skills','.codex/skills'){
                    if(Test-Path -LiteralPath (Join-Path $hostInfo.profile ($loader+'/'+$component))){throw "Existing unowned Skill namespace: $component. No adoption or overwrite is supported."}
                }
            }
            if($Action -ceq 'status'){return [ordered]@{status='absent';manualRequired=$false;applySupported=$false;packageRoot=$PackageRoot;home=$hostInfo.profile}}
            if($Action -cne 'install'){throw 'No installation created by this manager was found. Begin with install.'}
            if(Test-Path -LiteralPath $PackageRoot){
                $null=& $script:Core {param($p);$ConfirmPreference='None';Get-PortableSkillDirectory $p} $PackageRoot
                if(@(Get-ChildItem -LiteralPath $PackageRoot -Force).Count){throw 'A first installation requires a new or empty PackageRoot. Existing files will not be adopted.'}
            }else{
                $null=& $script:Core {param($p);$ConfirmPreference='None';Get-PortableSkillDirectory ([IO.Path]::GetDirectoryName($p))} $PackageRoot
            }
        }
        if($Action -ceq 'repair'){
            try{$repairPlan=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillRecoveryPlan' $scope}
            catch{
                if($_.Exception.Message -ceq 'NoRecoverableIntent'){throw 'No eligible intent-only transaction was found. Repair does not perform rollback or general recovery.'}
                throw
            }
            Show-ToolkitPlan 'Intent-only repair eligibility' $repairPlan
            if($repairPlan.manualRequired -or $repairPlan.action -cne 'abortIntentOnly' -or !$repairPlan.applySupported){return $repairPlan}
            if(!$Apply -or $WhatIfPreference){
                if($WhatIfPreference){$null=$PSCmdlet.ShouldProcess($hostInfo.profile,'Append the eligible intent-only abort record')}
                return $repairPlan
            }
        }
        $targets=@(foreach($row in $package.document.files){Join-Path $hostInfo.profile ('.agents/skills/'+$row.target)})
        $missingParents=@(foreach($relative in '.agents','.agents/skills','.codex','.codex/skills'){
            $path=Join-Path $hostInfo.profile $relative
            if(!(Test-Path -LiteralPath $path)){$path}
        })
        $preview=[ordered]@{status='preview';manualRequired=$false;action=$Action;home=$hostInfo.profile;userSid=$hostInfo.sid;computerName=$hostInfo.computer;
            runtimeRoot=$RuntimeRoot;packageRoot=$PackageRoot;packageVersion=$package.document.packageVersion;packageSha256=$package.sha256;
            managedTargets=$targets;missingLoaderParents=$missingParents;newScope=(!$owned);backup=$Backup;
            changes=if(!$owned){@('Create durable package directory if missing','Copy verified package and notices','Prepare missing loader parents','Save immutable scope and manager receipt','Initialize namespace','Install and verify 17 files')}else{@($Action,'Verify resulting state')}}
        Show-ToolkitPlan 'Review proposed targets and changes' $preview
        if(!$Apply -or $WhatIfPreference){
            if($WhatIfPreference){$null=$PSCmdlet.ShouldProcess($PackageRoot,('Prepare and '+$Action+' Toolkit Skills'))}
            return $preview
        }
        if(!$PSCmdlet.ShouldProcess($PackageRoot,('Prepare and '+$Action+' Toolkit Skills for '+$hostInfo.profile))){return $preview}
        if(!$owned){
            if(!(Test-Path -LiteralPath $PackageRoot)){New-ToolkitDirectory $PackageRoot}
            if($missingParents.Count){
                $bootstrapArguments=@{HomePath=$hostInfo.profile;UserSid=$hostInfo.sid;ComputerName=$hostInfo.computer;PackageRoot=$PackageRoot}
                $parentPlan=& $script:Bootstrap {param($a);$ConfirmPreference='None';Get-ParentBootstrapPlan @a} $bootstrapArguments
                Show-ToolkitPlan 'Loader parent preparation' $parentPlan
                $parents=& $script:Bootstrap {param($a,$id);$ConfirmPreference='None';Invoke-ParentBootstrapApply @a -PlanId $id} $bootstrapArguments $parentPlan.planId
                if($parents.manualRequired){throw "Parent preparation was incomplete. Preserve $($parents.receipt)."}
            }
            $proposal=Invoke-ToolkitLifecycle 'New-CurrentUserSkillScopeDocument' @{HomePath=$hostInfo.profile;UserSid=$hostInfo.sid;ComputerName=$hostInfo.computer;PackageRoot=$PackageRoot}
            Show-ToolkitPlan 'New immutable scope' $proposal.document
            # The initial preparation confirmation covers these records and loader parents together.
            # There is no cancellation point between parent preparation and the resumable receipt.
            Write-ToolkitNew $proposal.scopeFile $script:Utf8.GetBytes($proposal.canonicalJson)
            $record=[ordered]@{schemaVersion=1;manager='codex-toolkit-manager';home=$hostInfo.profile;userSid=$hostInfo.sid;computerName=$hostInfo.computer;
                packageRoot=$PackageRoot;scopeFile=$proposal.scopeFile;scopeSha256=$proposal.scopeSha256}
            & $script:Core {param($p,$r);$ConfirmPreference='None';Write-V2NewJson $p $r} $receiptFile $record
            $scope=Read-ToolkitReceipt $PackageRoot $hostInfo
            $status=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillStatus' $scope
            if($status.manualRequired){throw "New scope verification failed: $($status.reason)."}
        }
        Write-Progress -Activity 'Toolkit management' -Status ('Planning '+$Action) -PercentComplete 35
        $result=$null
        if($Action -ceq 'repair'){
            $plan=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillRecoveryPlan' $scope
            Show-ToolkitPlan 'Intent-only repair eligibility' $plan
            if($plan.manualRequired -or $plan.action -cne 'abortIntentOnly' -or !$plan.applySupported){return $plan}
            if(!$PSCmdlet.ShouldProcess($hostInfo.profile,'Append the eligible intent-only abort record')){return $preview}
            $result=Invoke-ToolkitLifecycle 'Invoke-CurrentUserSkillAbort' ($scope+@{PlanId=$plan.planId})
        }elseif($Action -ceq 'backup'){
            if(!$Backup){$Backup=Get-ToolkitSlot $PackageRoot 'b'}
            $plan=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillBackupPlan' ($scope+@{Backup=$Backup})
            Show-ToolkitPlan 'Fresh backup plan' $plan
            if(!$PSCmdlet.ShouldProcess($plan.backupRoot,'Create the verified backup')){return $preview}
            $result=Invoke-ToolkitLifecycle 'Invoke-CurrentUserSkillBackup' ($scope+@{Backup=$Backup;PlanId=$plan.planId;ReceiptSha256=$plan.prior.receipt})
        }else{
            $parameters=@{}+$scope
            if($Action -cin 'install','update'){
                $slot=Get-ToolkitPackageSlot $PackageRoot $package
                Copy-ToolkitPackage $RuntimeRoot $PackageRoot $slot $package
                $parameters.Package=$slot;$parameters.PackageSha256=$package.sha256
            }elseif($Action -ceq 'restore'){
                $parameters.Package=$Backup
                $parameters.PackageSha256=Get-ToolkitHash (Read-ToolkitBytes (Join-Path $PackageRoot ($Backup+'/package.json')))
            }
            if($Action -ceq 'install' -and $status.status -ceq 'absent'){
                $plan=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillPlan' ($parameters+@{Operation='initialize'})
                Show-ToolkitPlan 'Fresh initialization plan' $plan
                if(!$PSCmdlet.ShouldProcess($namespace,'Initialize the new management namespace')){return Get-ToolkitPreparedResult $scope $Action}
                $null=Invoke-ToolkitLifecycle 'Invoke-CurrentUserSkillApply' ($parameters+@{Operation='initialize';PlanId=$plan.planId})
            }
            $plan=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillPlan' ($parameters+@{Operation=$Action})
            Show-ToolkitPlan ('Fresh '+$Action+' plan') $plan
            if(!$PSCmdlet.ShouldProcess($hostInfo.profile,($Action+' the displayed managed Skills'))){return Get-ToolkitPreparedResult $scope $Action}
            Write-Progress -Activity 'Toolkit management' -Status ('Applying '+$Action+' with ownership checks') -PercentComplete 65
            $result=Invoke-ToolkitLifecycle 'Invoke-CurrentUserSkillApply' ($parameters+@{Operation=$Action;PlanId=$plan.planId})
        }
        Write-Progress -Activity 'Toolkit management' -Status 'Verifying resulting state' -PercentComplete 95
        $verified=Invoke-ToolkitLifecycle 'Get-CurrentUserSkillStatus' $scope
        if($verified.manualRequired){throw "Post-operation verification requires manual assessment: $($verified.reason)."}
        [ordered]@{status=$verified.status;manualRequired=$false;action=$Action;result=$result;verification=$verified;packageRoot=$PackageRoot}
    }finally{Write-Progress -Activity 'Toolkit management' -Completed}
}
Export-ModuleMember -Function Invoke-ToolkitManagement
