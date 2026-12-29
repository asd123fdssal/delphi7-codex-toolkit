#requires -Version 7.4
<#
.SYNOPSIS
Reviews and manages the current user's Toolkit Skills.
.DESCRIPTION
Extract a verified release, then run this script with a separate, durable PackageRoot.
Status is read-only. Other actions display their targets and require -Apply before
writing; -WhatIf always previews. Confirmations cover preparation and fresh engine
plans. Keep PackageRoot, its receipt, scope, packages and backups after installation.
Only installations created by this manager can be resumed. Existing or unknown
installations are never adopted. Repair supports only an eligible intent-only abort.
.PARAMETER PackageRoot
An absolute, canonical directory for durable packages and management records, outside
the extracted runtime. Its parent directory must already exist.
.PARAMETER Backup
A b1..b999 backup identifier. Backup allocates the next free identifier if omitted.
Restore requires an explicit identifier from this installation.
.PARAMETER Apply
Authorizes mutations after displaying the proposed changes. Without this switch,
all actions are read-only. Use -Confirm:$false only after reviewing the preview.
.EXAMPLE
.\Toolkit.ps1 -Action install -PackageRoot "$env:LOCALAPPDATA\CodexToolkitPackages" -Apply
.EXAMPLE
.\Toolkit.ps1 -PackageRoot "$env:LOCALAPPDATA\CodexToolkitPackages"
.EXAMPLE
.\Toolkit.ps1 -Action update -PackageRoot "$env:LOCALAPPDATA\CodexToolkitPackages" -WhatIf
.EXAMPLE
.\Toolkit.ps1 -Action backup -PackageRoot "$env:LOCALAPPDATA\CodexToolkitPackages" -Apply
.EXAMPLE
.\Toolkit.ps1 -Action restore -PackageRoot "$env:LOCALAPPDATA\CodexToolkitPackages" -Backup b1 -Apply
.NOTES
Windows/NTFS and PowerShell 7.4+ are required. This command does not configure MCP,
install Delphi, change system settings or provide general crash recovery.
Exit 0: successful request or preview; 1: unknown/manual state; 2: caught failure.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact='High')]
param(
    [ValidateSet('status','install','update','backup','restore','uninstall','repair', IgnoreCase=$false)]
    [string]$Action='status',
    [Parameter(Mandatory)][string]$PackageRoot,
    [ValidatePattern('\Ab[0-9]{1,3}\z')][string]$Backup,
    [switch]$Apply
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
try {
    Import-Module (Join-Path $PSScriptRoot 'installers/ToolkitManagement.psm1') -Force
    $arguments=@{RuntimeRoot=$PSScriptRoot;Action=$Action;PackageRoot=$PackageRoot;Apply=$Apply}
    if($Backup){$arguments.Backup=$Backup}
    foreach($name in 'WhatIf','Confirm'){if($PSBoundParameters.ContainsKey($name)){$arguments[$name]=$PSBoundParameters[$name]}}
    $result=Invoke-ToolkitManagement @arguments
    $result | ConvertTo-Json -Depth 60
    if($result.manualRequired){exit 1}
    exit 0
} catch {
    [Console]::Error.WriteLine(('Toolkit: '+$_.Exception.Message))
    [Console]::Error.WriteLine('No automatic cleanup or recovery was attempted. Preserve the package directory and any transaction records.')
    exit 2
}
