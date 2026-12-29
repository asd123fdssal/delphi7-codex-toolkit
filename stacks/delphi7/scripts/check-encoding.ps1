param([string]$Root, [string]$Path, [switch]$Json,
    [ValidateSet('Auto','CP949','UTF8','UTF8BOM','ASCII',IgnoreCase=$false)][string]$Encoding='Auto')
$unexpected = $args
. "$PSScriptRoot/common.ps1"
. "$PSScriptRoot/source.ps1"

Invoke-Check check-encoding {
    $data.input = (Read-Source (Resolve-Child $Path) -Encoding $Encoding).info
}
exit $resultCode
