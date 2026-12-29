# Separate prerequisite candidate; does not adopt parents or alter lifecycle scopes.
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$dependency=Join-Path $PSScriptRoot 'SyntheticSkillSet.psm1'
if((Get-FileHash -LiteralPath $dependency).Hash -cne '66C3B8B1F0A20F9457C089C9ED397A0AC454E25C7A964E8A830D7B47F14F4C21'){throw 'BootstrapDependencyMismatch'}
$script:Core=Import-Module $dependency -Scope Local -PassThru

function New-BootstrapDirectory([string]$Path) {
    # CreateDirectoryW fails for existing paths; NULL security inherits parent ACL.
    # https://learn.microsoft.com/windows/win32/api/fileapi/nf-fileapi-createdirectoryw
    $template=@'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace CodexDevToolkit {
    public static class ParentBootstrapV1 {
        public const string ImplementationSha256="__SOURCE_SHA256__";
        [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CreateDirectoryW(string path,IntPtr security);
        public static void Create(string path) {
            if(!CreateDirectoryW(path,IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error());
        }
    }
}
'@
    $sha=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($template)))
    $type='CodexDevToolkit.ParentBootstrapV1' -as [type]
    if(!$type){Add-Type -TypeDefinition $template.Replace('__SOURCE_SHA256__',$sha);$type='CodexDevToolkit.ParentBootstrapV1' -as [type]}
    $field=$type.GetField('ImplementationSha256',[Reflection.BindingFlags]'Public,Static')
    if(!$field -or !$field.IsLiteral -or $field.FieldType -ne [string] -or $field.GetRawConstantValue() -cne $sha){throw 'BootstrapNativeTypeConflict'}
    [CodexDevToolkit.ParentBootstrapV1]::Create($Path)
}
function Get-BootstrapObservation([string]$Path) {
    & $script:Core {param($p);Get-PortableSkillDirectory $p} $Path
}
function Assert-BootstrapHost($Plan) {
    & $script:Core {param($p)
        Assert-CurrentUserLocations $p.home $p.packageRoot
        Assert-CurrentUserHost $p.home $p.userSid $p.computerName
    } $Plan
}
function Get-ParentBootstrapPlan {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$HomePath,[Parameter(Mandatory)][string]$PackageRoot,
        [Parameter(Mandatory)][string]$UserSid,[Parameter(Mandatory)][string]$ComputerName)
    $plan=[ordered]@{schemaVersion=1;kind='parent-bootstrap';home=$HomePath;packageRoot=$PackageRoot;userSid=$UserSid;computerName=$ComputerName}
    Assert-BootstrapHost $plan
    $paths=@($HomePath,$PackageRoot)
    foreach($p in $paths){
        if(!(Test-Path -LiteralPath $p -PathType Container)){throw 'BootstrapBaseMissingHeld'}
        if([IO.DriveInfo]::new([IO.Path]::GetPathRoot($p)).DriveFormat -cne 'NTFS'){throw 'NtfsRequired'}
    }
    $receipt=Join-Path $PackageRoot 'parent-bootstrap.receipt.jsonl'
    if($receipt.Length -gt 248){throw 'PathLengthUnsupported'}
    & $script:Core {param($p);Assert-LcPath $p} $receipt
    if(Test-Path -LiteralPath $receipt){throw 'BootstrapReceiptExistsHeld'}
    $ancestors=[Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    foreach($base in $paths){
        $p=$base
        while($p.Length -gt 3){$null=$ancestors.Add($p);$p=[IO.Path]::GetDirectoryName($p)}
    }
    $observed=@(foreach($p in $ancestors){Get-BootstrapObservation $p})
    $entries=@(foreach($relative in '.agents','.agents/skills','.codex','.codex/skills'){
        $p=& $script:Core {param($h,$r);Join-LcPath $h $r} $HomePath $relative
        if($p.Length -gt 248){throw 'PathLengthUnsupported'}
        $entry=[ordered]@{path=$p;exists=[bool](Test-Path -LiteralPath $p);observation=$null}
        if($entry.exists){$entry.observation=Get-BootstrapObservation $p}
        $entry
    })
    $plan.ancestors=$observed;$plan.entries=$entries;$plan.receipt=$receipt
    $planId=& $script:Core {param($p);Get-V2Digest $p} $plan
    [ordered]@{plan=$plan;planId=$planId;missing=@($entries|Where-Object {!$_.exists}|ForEach-Object path);manualRequired=$false;applySupported=$true}
}
function Assert-BootstrapProgress($Plan,$Created) {
    Assert-BootstrapHost $Plan
    foreach($before in @($Plan.ancestors)+@($Plan.entries|Where-Object exists|ForEach-Object observation)+@($Created)){
        $now=Get-BootstrapObservation $before.path
        & $script:Core {param($a,$b);Assert-SkillSetEqual $a $b 'BootstrapParentChanged'} $before $now
    }
}
function Write-BootstrapEvent($Stream,$Record) {
    $bytes=[Text.UTF8Encoding]::new($false,$true).GetBytes((ConvertTo-Json -InputObject $Record -Depth 30 -Compress -WarningAction Stop)+"`n")
    $Stream.Write($bytes,0,$bytes.Length);$Stream.Flush($true)
}
function Invoke-ParentBootstrapApply {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$HomePath,[Parameter(Mandatory)][string]$PackageRoot,
        [Parameter(Mandatory)][string]$UserSid,[Parameter(Mandatory)][string]$ComputerName,
        [Parameter(Mandatory)][ValidatePattern('\A[0-9a-f]{64}\z')][string]$PlanId)
    $fresh=Get-ParentBootstrapPlan -HomePath $HomePath -PackageRoot $PackageRoot -UserSid $UserSid -ComputerName $ComputerName
    if($fresh.planId -cne $PlanId){throw 'BootstrapPlanChanged'}
    $plan=$fresh.plan
    if(!$fresh.missing.Count){return [ordered]@{status='noop';manualRequired=$false;created=@();receipt=$null}}
    # One exclusive file is the reservation and append-only receipt; never reopened/adopted.
    $stream=[IO.FileStream]::new($plan.receipt,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    $created=[Collections.Generic.List[object]]::new();$attempted=$null
    try {
        Write-BootstrapEvent $stream ([ordered]@{event='intent';planId=$PlanId;plan=$plan})
        foreach($path in $fresh.missing){
            Assert-BootstrapProgress $plan $created
            & $script:Core {param($p);Assert-LcPath $p} $path
            $attempted=$path
            Write-BootstrapEvent $stream ([ordered]@{event='creating';path=$path})
            New-BootstrapDirectory $path
            $observation=Get-BootstrapObservation $path
            $created.Add($observation)
            Assert-BootstrapProgress $plan $created
            Write-BootstrapEvent $stream ([ordered]@{event='created';observation=$observation})
        }
        Assert-BootstrapProgress $plan $created
        Write-BootstrapEvent $stream ([ordered]@{event='completed';createdCount=$created.Count})
        [ordered]@{status='completed';manualRequired=$false;created=@($created.ToArray());receipt=$plan.receipt;planId=$PlanId;newLifecycleScopeRequired=$true}
    } catch {
        $message=$_.Exception.Message;$recordError=$null
        try{Write-BootstrapEvent $stream ([ordered]@{event='failure';error=$message;attempted=$attempted;manualRequired=$true})}catch{$recordError=$_.Exception.Message}
        [ordered]@{status='partial';manualRequired=$true;created=@($created.ToArray());receipt=$plan.receipt;planId=$PlanId;attempted=$attempted;error=$message;recordError=$recordError;recoveryApplySupported=$false}
    } finally {$stream.Dispose()}
}
Export-ModuleMember -Function Get-ParentBootstrapPlan,Invoke-ParentBootstrapApply
