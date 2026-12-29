# All targets and packages in this module are confined to tests/runtime.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:CandidateRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$script:FixtureRoot = Join-Path $script:CandidateRoot 'tests\runtime'
$script:Utf8 = [Text.UTF8Encoding]::new($false, $true)

function Get-LcHash([byte[]]$Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))
}
function Get-LcJson($Value) { ConvertTo-Json -InputObject $Value -Depth 60 -Compress -WarningAction Stop }
function Get-LcDigest($Value) { Get-LcHash $script:Utf8.GetBytes((Get-LcJson $Value)) }
function Assert-LcPart([string]$Part) {
    if (!$Part -or $Part -match '~[0-9]|[. ]$|[<>:"|?*\\/\x00-\x1f]|^(con(in\$|out\$)?|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³]) *(?:\.|$)') { throw 'AmbiguousPath' }
}
function Initialize-LcNativePath {
    # Cache only compiled implementation identity. Every path observation remains fresh.
    $template=@'
using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace CodexDevToolkit {
 public static class LifecyclePathV101 {
  public const string ImplementationSha256 = "__SOURCE_SHA256__";
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  private struct FindData {
   public uint Attributes;
   public System.Runtime.InteropServices.ComTypes.FILETIME Creation, Access, Write;
   public uint SizeHigh, SizeLow, Reserved0, Reserved1;
   [MarshalAs(UnmanagedType.ByValTStr,SizeConst=260)] public string Name;
   [MarshalAs(UnmanagedType.ByValTStr,SizeConst=14)] public string Alternate;
  }
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  private struct StreamData {
   public long Size;
   [MarshalAs(UnmanagedType.ByValTStr,SizeConst=296)] public string Name;
  }
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
  private static extern IntPtr FindFirstFileW(string path,out FindData data);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
  private static extern IntPtr FindFirstStreamW(string path,int level,out StreamData data,uint flags);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
  [return:MarshalAs(UnmanagedType.Bool)] private static extern bool FindNextStreamW(IntPtr handle,out StreamData data);
  [DllImport("kernel32.dll",SetLastError=true)]
  [return:MarshalAs(UnmanagedType.Bool)] private static extern bool FindClose(IntPtr handle);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
  private static extern SafeFileHandle CreateFileW(string path,uint access,uint share,IntPtr security,uint disposition,uint flags,IntPtr template);
  [DllImport("kernel32.dll",SetLastError=true)]
  [return:MarshalAs(UnmanagedType.Bool)] private static extern bool GetFileInformationByHandleEx(SafeFileHandle handle,int kind,[Out] byte[] data,uint length);
  private static readonly IntPtr Invalid=new IntPtr(-1);
  private static void Streams(string path) {
   StreamData data;IntPtr handle=FindFirstStreamW(path,0,out data,0);
   if(handle==Invalid){int error=Marshal.GetLastWin32Error();if(error==38)return;throw new Win32Exception(error);}
   try {
    do {if(!String.Equals(data.Name,"::$DATA",StringComparison.Ordinal))throw new InvalidOperationException("AlternateStreamDenied");}
    while(FindNextStreamW(handle,out data));
    int error=Marshal.GetLastWin32Error();if(error!=38)throw new Win32Exception(error);
   } finally {FindClose(handle);}
  }
  public static void Check(string path,string[] parts,bool required) {
   string node=path.Substring(0,3);
   for(int i=0;i<parts.Length;i++) {
    node=Path.Combine(node,parts[i]);FindData data;
    IntPtr search=FindFirstFileW(node,out data);
    if(search==Invalid){int error=Marshal.GetLastWin32Error();if(error==2 || error==3){if(required)throw new InvalidOperationException("PathMissing");continue;}throw new Win32Exception(error);}
    FindClose(search);
    bool directory=(data.Attributes&0x10)!=0;
    if((data.Attributes&0x400)!=0)throw new InvalidOperationException("LinkDenied");
    if(i<parts.Length-1 && !directory)throw new InvalidOperationException("ParentIsFile");
    if(!String.Equals(data.Name,parts[i],StringComparison.Ordinal))throw new InvalidOperationException("PathAliasDenied");
    if(!directory && (data.Attributes&~0xA0u)!=0)throw new InvalidOperationException("UnsupportedAttributes");
    if(!directory) {
     // Read attributes only; OPEN_EXISTING and OPEN_REPARSE_POINT. No privilege adjustment.
     using(SafeFileHandle file=CreateFileW(node,0x80,7,IntPtr.Zero,3,0x00200000,IntPtr.Zero)) {
      if(file.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());
      byte[] tag=new byte[8];if(!GetFileInformationByHandleEx(file,9,tag,8))throw new Win32Exception(Marshal.GetLastWin32Error());
      if((BitConverter.ToUInt32(tag,0)&0x400)!=0)throw new InvalidOperationException("LinkDenied");
      byte[] standard=new byte[24];if(!GetFileInformationByHandleEx(file,1,standard,24))throw new Win32Exception(Marshal.GetLastWin32Error());
      if(BitConverter.ToUInt32(standard,16)>1)throw new InvalidOperationException("LinkDenied");
     }
    }
    Streams(node);
   }
  }
 }
}
'@
    $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($template)))
    $native='CodexDevToolkit.LifecyclePathV101' -as [type]
    if(!$native){Add-Type -TypeDefinition $template.Replace('__SOURCE_SHA256__',$hash) -ErrorAction Stop;$native='CodexDevToolkit.LifecyclePathV101' -as [type]}
    $identity=$native.GetField('ImplementationSha256',[Reflection.BindingFlags]'Public,Static')
    if(!$identity -or !$identity.IsLiteral -or $identity.FieldType -ne [string] -or $identity.GetRawConstantValue() -cne $hash){throw 'NativePathTypeConflict'}
}
Initialize-LcNativePath

function Assert-LcPath([string]$Path,[switch]$Required) {
    if(!$IsWindows -or $PSVersionTable.PSVersion -lt [version]'7.4'){throw 'UnsupportedHost'}
    if($Path -cnotmatch '^[A-Za-z]:\\.+'){throw 'AbsoluteLocalPathRequired'}
    if([IO.DriveInfo]::new($Path.Substring(0,3)).DriveType -ne 'Fixed'){throw 'FixedDriveRequired'}
    $parts=$Path.Substring(3).Split('\')
    foreach($part in $parts){Assert-LcPart $part}
    try {[CodexDevToolkit.LifecyclePathV101]::Check($Path,$parts,[bool]$Required)}
    catch {if($_.Exception.InnerException){throw $_.Exception.InnerException.Message};throw}
}

function Resolve-LcRoot([string]$Path) {
    Assert-LcPath $Path -Required
    if (!$Path.StartsWith($script:FixtureRoot+'\',[StringComparison]::Ordinal) -or !(Get-Item -LiteralPath $Path).PSIsContainer) { throw 'SyntheticRootRequired' }
    return $Path
}
function Join-LcPath([string]$Root,[string]$Relative) {
    if (!$Relative -or $Relative.Contains('\') -or $Relative.StartsWith('/')) { throw 'InvalidRelativePath' }
    foreach ($part in $Relative.Split('/')) { Assert-LcPart $part }
    $path = [IO.Path]::Combine($Root,$Relative.Replace('/','\'))
    Assert-LcPath $path
    return $path
}
function Get-LcFile([string]$Path) {
    Assert-LcPath $Path
    if (!(Test-Path -LiteralPath $Path)) { return $null }
    if ((Get-Item -LiteralPath $Path).PSIsContainer) { throw 'FileRequired' }
    $bytes = [IO.File]::ReadAllBytes($Path)
    [ordered]@{sha256=Get-LcHash $bytes; bytes=$bytes.Length}
}
function Get-LcTree([string]$Root,[string]$Base=$Root) {
    if (!(Test-Path -LiteralPath $Root)) { return }
    Assert-LcPath $Root -Required
    foreach ($entry in @(Get-ChildItem -LiteralPath $Root -Force | Sort-Object Name)) {
        if ($entry.FullName -ceq (Join-Path $Base '.codex-dev-toolkit\lifecycle.lock')) { continue }
        Assert-LcPath $entry.FullName -Required
        $rel = [IO.Path]::GetRelativePath($Base,$entry.FullName).Replace('\','/')
        if ($entry.PSIsContainer) {
            [ordered]@{path=$rel; directory=$true}
            Get-LcTree $entry.FullName $Base
        } else { [ordered]@{path=$rel; file=Get-LcFile $entry.FullName} }
    }
}
function Read-LcJson([string]$Path) {
    Assert-LcPath $Path -Required
    if ((Get-Item -LiteralPath $Path).Length -gt 4MB) { throw 'DocumentTooLarge' }
    ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path,$script:Utf8)) -AsHashtable
}
function Write-LcNew([string]$Path,[byte[]]$Bytes) {
    Assert-LcPath $Path
    $s=[IO.FileStream]::new($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $s.Write($Bytes,0,$Bytes.Length); $s.Flush($true) } finally { $s.Dispose() }
}
function Write-LcJson([string]$Path,$Value) {
    $tmp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    Write-LcNew $tmp $script:Utf8.GetBytes((Get-LcJson $Value))
    Assert-LcPath $Path
    [IO.File]::Move($tmp,$Path,$true)
}
function Assert-LcTarget([string]$Relative,[string]$Stack) {
    if ($Relative -cnotmatch ('^toolkit-'+[regex]::Escape($Stack)+'-[a-z0-9-]+/[^/].*')) { throw 'InvalidSkillTarget' }
}
function Read-LcPackage([string]$Package,[string]$Stack) {
    $packageRoot=Resolve-LcRoot $Package
    $raw=Get-LcFile (Join-LcPath $packageRoot 'package.json')
    $p=Read-LcJson (Join-LcPath $packageRoot 'package.json')
    if ($p.schemaVersion -ne 1 -or $p.stack -cne $Stack -or $p.version -cnotmatch '^\d+\.\d+\.\d+([.-][A-Za-z0-9.-]+)?$' -or $p.files.Count -eq 0) { throw 'InvalidPackage' }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $files=@(foreach ($f in $p.files) {
        Assert-LcTarget $f.target $Stack
        $null=Join-LcPath $packageRoot $f.target
        foreach ($existing in $seen) {
            if ($f.target.StartsWith($existing+'/',[StringComparison]::OrdinalIgnoreCase) -or
                $existing.StartsWith($f.target+'/',[StringComparison]::OrdinalIgnoreCase)) { throw 'FileDirectoryCollision' }
        }
        if (!$seen.Add($f.target)) { throw 'DuplicateTarget' }
        $source=Join-LcPath $packageRoot $f.source
        $info=Get-LcFile $source
        if (!$info -or $f.sha256 -cne $info.sha256) { throw 'SourceHashMismatch' }
        [ordered]@{path=$f.target; source=$f.source; sha256=$info.sha256; bytes=$info.bytes}
    })
    [ordered]@{root=$packageRoot; version=$p.version; sha256=$raw.sha256; files=@($files | Sort-Object path)}
}
function Read-LcState([string]$Root,[string]$Stack,[string]$Scope) {
    $dir=Join-LcPath $Root '.codex-dev-toolkit'
    if (!(Test-Path -LiteralPath $dir)) { return $null }
    $manifest=Join-LcPath $dir 'manifest.json'
    $journals=@(Get-ChildItem -LiteralPath $dir -Filter 'transaction-*.json' -File)
    foreach ($j in $journals) {
        $record=Read-LcJson $j.FullName
        if ($record.status -notin 'committed','rolledBack') { throw 'IncompleteTransaction' }
    }
    if (!(Test-Path -LiteralPath $manifest)) { throw 'StateMissing' }
    $s=Read-LcJson $manifest
    if ($s.schemaVersion -ne 1 -or $s.stack -cne $Stack -or $s.scope -cne $Scope -or $s.root -cne $Root -or $s.status -notin 'installed','removed' -or $s.installId -cnotmatch '^[a-f0-9]{32}$' -or $s.receipt -cnotmatch '^transaction-[a-f0-9]{32}\.json$') { throw 'InvalidState' }
    $receipt=Read-LcJson (Join-LcPath $dir $s.receipt)
    if ($receipt.status -ne 'committed' -or $receipt.afterManifestHash -cne (Get-LcFile $manifest).sha256) { throw 'OwnershipEvidenceMissing' }
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($f in $s.files) {
        Assert-LcTarget $f.path $Stack
        $null=Join-LcPath (Join-LcPath $Root '.agents/skills') $f.path
        if (!$seen.Add($f.path) -or $f.sha256 -cnotmatch '^[A-F0-9]{64}$' -or $f.ownership -notin 'owned','released') { throw 'InvalidOwnership' }
    }
    return $s
}
function New-LcPlan {
    param([ValidateSet('install','update','uninstall')][string]$Operation,[string]$Root,[string]$Stack,[ValidateSet('project','user')][string]$Scope,[string]$Package,[string]$PeerRoot,[string[]]$Release=@())
    if ($Stack -cne 'delphi7') { throw 'UnsupportedStack' }
    $Root=Resolve-LcRoot $Root
    $peer=Resolve-LcRoot $PeerRoot
    if ($peer -eq $Root -or $peer.StartsWith($Root+'\',[StringComparison]::OrdinalIgnoreCase) -or $Root.StartsWith($peer+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'OverlappingRoots' }
    $state=Read-LcState $Root $Stack $Scope
    $pkg=$null
    if ($Operation -ne 'uninstall') {
        $pkg=Read-LcPackage $Package $Stack
        if ($pkg.root -eq $Root -or $pkg.root.StartsWith($Root+'\',[StringComparison]::OrdinalIgnoreCase) -or $Root.StartsWith($pkg.root+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'OverlappingPackage' }
    }
    if ($Operation -eq 'update' -and (!$state -or $state.status -ne 'installed')) { throw 'InstalledStateRequired' }
    if ($Operation -eq 'install' -and $state -and $state.status -eq 'installed' -and $state.packageHash -cne $pkg.sha256) { throw 'UseUpdate' }
    $old=@{}; if ($state -and $state.status -eq 'installed') { foreach ($f in $state.files) {$old[$f.path]=$f} }
    $desired=@{}; if ($pkg) { foreach ($f in $pkg.files) {$desired[$f.path]=$f} }
    $keys=@(@($old.Keys)+@($desired.Keys) | Sort-Object -Unique)
    $ops=@(); $holds=@(); $next=@()
    foreach ($r in $Release) { if (!$old.ContainsKey($r)) { throw 'ReleaseNotOwned' } }
    foreach ($key in $keys) {
        $path=Join-LcPath (Join-LcPath $Root '.agents/skills') $key
        $before=Get-LcFile $path
        $o=$old[$key]; $d=$desired[$key]; $action='keep'; $ownership='owned'
        if ($o -and ($o.ownership -eq 'released' -or $key -cin $Release)) { $action='release'; $ownership='released' }
        elseif ($o -and (!$before -or $before.sha256 -cne $o.sha256)) { $action='conflict'; $holds+='UserChanged:'+ $key }
        elseif (!$o -and $before) { $action='conflict'; $holds+='UnownedCollision:'+ $key }
        elseif (!$d) { $action='delete' }
        elseif (!$o) { $action='add' }
        elseif ($o.sha256 -cne $d.sha256) { $action='replace' }
        if ($d) {
            $skill=$key.Split('/')[0]
            if (Test-Path -LiteralPath (Join-LcPath $peer ('.agents/skills/'+$skill))) { $holds+='PeerSkillCollision:'+ $skill }
        }
        $after=if ($ownership -eq 'released') {$null} elseif ($d) {$d.sha256} else {$null}
        $ops+=,[ordered]@{path=$key; action=$action; before=$before; after=$after; source=if($d){$d.source}else{$null}; ownership=$ownership}
        if ($ownership -eq 'released') { $next+=,[ordered]@{path=$key; sha256=$o.sha256; ownership='released'} }
        elseif ($d) { $next+=,[ordered]@{path=$key; sha256=$d.sha256; ownership='owned'} }
    }
    if ($Operation -eq 'uninstall' -and $state -and $state.status -eq 'removed') { $next=@($state.files) }
    $p=[ordered]@{schemaVersion=1; operation=$Operation; root=$Root; peerRoot=$peer; scope=$Scope; stack=$Stack; package=$pkg; state=$state; release=@($Release); operations=$ops; nextFiles=$next; holds=$holds; tree=@(Get-LcTree $Root); peerTree=@(Get-LcTree $peer); planId=$null}
    $p.planId=Get-LcDigest $p
    return $p
}
function Assert-LcExpected([string]$Path,$Expected) {
    if ((Get-LcDigest (Get-LcFile $Path)) -cne (Get-LcDigest $Expected)) { throw 'TargetChanged' }
}
function Invoke-LcApply {
    param($Plan,[string]$PlanId,[int]$FailAfter=-1,[ValidateSet('none','backup','beforeCommit','rollbackConflict','abandon')][string]$Fault='none')
    if (!$PlanId -or $Plan.planId -cne $PlanId -or $Plan.holds.Count) { throw 'PlanNotApprovedOrConflict' }
    $args=@{Operation=$Plan.operation; Root=$Plan.root; PeerRoot=$Plan.peerRoot; Stack=$Plan.stack; Scope=$Plan.scope; Release=$Plan.release}
    if ($Plan.package) {$args.Package=$Plan.package.root}
    $fresh=New-LcPlan @args
    if ($fresh.planId -cne $PlanId -or $fresh.holds.Count) { throw 'PlanChangedOrConflict' }
    # Use only the recomputed plan, even if the caller changed the in-memory operation list.
    $Plan=$fresh
    $changes=@($Plan.operations | Where-Object action -in 'add','replace','delete')
    $sameState=$Plan.state -and (Get-LcDigest $Plan.state.files) -ceq (Get-LcDigest $Plan.nextFiles)
    $samePackage=(!$Plan.package -or ($Plan.state -and $Plan.package.sha256 -ceq $Plan.state.packageHash))
    if (!$changes.Count -and $sameState -and $samePackage -and (($Plan.operation -eq 'uninstall') -eq ($Plan.state.status -eq 'removed'))) { return [ordered]@{status='noOp'; changed=0} }
    if (!$Plan.state -and $Plan.operation -eq 'uninstall') { return [ordered]@{status='noOp'; changed=0} }
    $dir=Join-LcPath $Plan.root '.codex-dev-toolkit'
    $null=[IO.Directory]::CreateDirectory($dir)
    Assert-LcPath $dir -Required
    $lockPath=Join-LcPath $dir 'lifecycle.lock'
    $lock=[IO.FileStream]::new($lockPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
    $tx=[guid]::NewGuid().ToString('N'); $recordPath=Join-LcPath $dir ('transaction-'+$tx+'.json')
    $manifest=Join-LcPath $dir 'manifest.json'; $completed=[Collections.Generic.List[object]]::new(); $journal=$null
    try {
        $lockBytes=$script:Utf8.GetBytes((Get-LcJson @{transaction=$tx; pid=$PID; startedUtc=[DateTime]::UtcNow.ToString('o')}))
        $lock.Write($lockBytes,0,$lockBytes.Length); $lock.Flush($true)
        # Reject input changes while waiting for the lock; exclude only the newly created empty state directory.
        $treeNow=@(Get-LcTree $Plan.root)
        if (!@($Plan.tree | Where-Object path -ceq '.codex-dev-toolkit').Count) {
            $treeNow=@($treeNow | Where-Object path -cne '.codex-dev-toolkit')
        }
        if ((Get-LcDigest $treeNow) -cne (Get-LcDigest $Plan.tree) -or
            (Get-LcDigest @(Get-LcTree $Plan.peerRoot)) -cne (Get-LcDigest $Plan.peerTree)) { throw 'PlanChangedAfterLock' }
        if ($Plan.package -and (Get-LcDigest (Read-LcPackage $Plan.package.root $Plan.stack)) -cne (Get-LcDigest $Plan.package)) { throw 'SourceChangedAfterLock' }
        foreach ($op in $Plan.operations) { Assert-LcExpected (Join-LcPath (Join-LcPath $Plan.root '.agents/skills') $op.path) $op.before }
        $beforeManifest=Get-LcFile $manifest
        $journal=[ordered]@{schemaVersion=1; transaction=$tx; planId=$PlanId; root=$Plan.root; status='preparing'; beforeManifest=$beforeManifest; operations=@(); afterManifestHash=$null; error=$null}
        Write-LcJson $recordPath $journal
        if ($beforeManifest) { Write-LcNew (Join-LcPath $dir ($tx+'-manifest.backup')) ([IO.File]::ReadAllBytes($manifest)) }
        $index=0
        foreach ($op in $changes) {
            $target=Join-LcPath (Join-LcPath $Plan.root '.agents/skills') $op.path
            $backup=$null; $stage=$null
            if ($Fault -eq 'backup') { throw 'InjectedBackupFailure' }
            if ($op.before) {
                $backup=$tx+'-'+$index+'.backup'
                Write-LcNew (Join-LcPath $dir $backup) ([IO.File]::ReadAllBytes($target))
                Assert-LcExpected (Join-LcPath $dir $backup) $op.before
            }
            if ($op.after) {
                $stage=$tx+'-'+$index+'.stage'
                $source=Join-LcPath $Plan.package.root $op.source
                $bytes=[IO.File]::ReadAllBytes($source)
                if ((Get-LcHash $bytes) -cne $op.after) { throw 'SourceChanged' }
                Write-LcNew (Join-LcPath $dir $stage) $bytes
            }
            $journal.operations+=,[ordered]@{path=$op.path; before=$op.before; after=$op.after; backup=$backup; stage=$stage; status='prepared'}
            $index++
        }
        $journal.status='applying'; Write-LcJson $recordPath $journal
        if ($FailAfter -eq 0) { throw 'InjectedFailure' }
        foreach ($op in $journal.operations) {
            $target=Join-LcPath (Join-LcPath $Plan.root '.agents/skills') $op.path
            Assert-LcExpected $target $op.before
            $op.status='intent'; Write-LcJson $recordPath $journal
            if ($op.after) {
                $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
                Assert-LcPath $target
                $stage=Join-LcPath $dir $op.stage
                if ((Get-LcFile $stage).sha256 -cne $op.after) { throw 'StageChanged' }
                [IO.File]::Move($stage,$target,[bool]$op.before)
            } else { [IO.File]::Delete($target) }
            $completed.Add($op)
            $op.status='done'; Write-LcJson $recordPath $journal
            if ($completed.Count -eq $FailAfter) {
                if ($Fault -eq 'rollbackConflict' -and $op.after) { [IO.File]::WriteAllBytes($target,[byte[]](85,83,69,82)) }
                throw 'InjectedFailure'
            }
        }
        foreach ($op in $Plan.operations) {
            if ($op.action -eq 'release') { continue }
            $actual=Get-LcFile (Join-LcPath (Join-LcPath $Plan.root '.agents/skills') $op.path)
            if (($op.after -and (!$actual -or $actual.sha256 -cne $op.after)) -or (!$op.after -and $actual)) { throw 'PostVerifyFailed' }
        }
        if ($Fault -eq 'beforeCommit') { throw 'InjectedCommitFailure' }
        $new=[ordered]@{schemaVersion=1; installId=if($Plan.state -and $Plan.state.status -eq 'installed'){$Plan.state.installId}else{[guid]::NewGuid().ToString('N')}; root=$Plan.root; scope=$Plan.scope; stack=$Plan.stack; status=if($Plan.operation -eq 'uninstall'){'removed'}else{'installed'}; version=if($Plan.package){$Plan.package.version}else{$Plan.state.version}; packageHash=if($Plan.package){$Plan.package.sha256}else{$Plan.state.packageHash}; files=$Plan.nextFiles; receipt=[IO.Path]::GetFileName($recordPath)}
        Assert-LcExpected $manifest $beforeManifest
        $newBytes=$script:Utf8.GetBytes((Get-LcJson $new))
        $journal.afterManifestHash=Get-LcHash $newBytes
        $journal.status='committing'; Write-LcJson $recordPath $journal
        Write-LcJson $manifest $new
        $journal.status='committed'; Write-LcJson $recordPath $journal
        return [ordered]@{status='committed'; changed=$changes.Count; installId=$new.installId}
    } catch {
        $failure=$_.Exception.Message
        if ($journal) {
            $journal.error=$failure
            if ($Fault -eq 'abandon') { $journal.status='manualRequired'; Write-LcJson $recordPath $journal; throw 'ManualRecoveryRequired' }
            $restored=$true
            for ($i=$completed.Count-1; $i -ge 0; $i--) {
                $op=$completed[$i]
                try {
                    $target=Join-LcPath (Join-LcPath $Plan.root '.agents/skills') $op.path
                    $current=Get-LcFile $target
                    if (($op.after -and (!$current -or $current.sha256 -cne $op.after)) -or (!$op.after -and $current)) { throw 'RollbackUserChanged' }
                    if ($op.before) {
                        $backup=Join-LcPath $dir $op.backup
                        Assert-LcExpected $backup $op.before
                        $temp=Join-LcPath $dir ($tx+'-restore-'+$i+'.stage')
                        Write-LcNew $temp ([IO.File]::ReadAllBytes($backup))
                        [IO.File]::Move($temp,$target,[bool]$current)
                    } else { [IO.File]::Delete($target) }
                    $op.status='restored'
                } catch { $restored=$false; $op.status='manualRequired' }
            }
            # Do not infer recovery after a failure while finalizing the manifest.
            if ((Get-LcDigest (Get-LcFile $manifest)) -cne (Get-LcDigest $journal.beforeManifest)) { $restored=$false }
            $journal.status=if($restored){'rolledBack'}else{'manualRequired'}
            Write-LcJson $recordPath $journal
            throw ('ApplyFailed:'+ $journal.status+':'+$failure)
        }
        throw
    } finally { $lock.Dispose() }
}
