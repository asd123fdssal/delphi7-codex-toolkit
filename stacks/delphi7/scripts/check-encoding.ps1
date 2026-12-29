param([string]$Root, [string]$Path, [switch]$Json)
$unexpected = $args
. "$PSScriptRoot/common.ps1"
. "$PSScriptRoot/source.ps1"

Invoke-Check check-encoding {
    $data.input = (Read-Source (Resolve-Child $Path)).info
}
exit $resultCode
