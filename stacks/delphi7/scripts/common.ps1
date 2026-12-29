Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Add-Issue([string]$Code, [string]$Kind = 'unknown', [string]$File = '', [int]$Line = 0) {
    $issues.Add([ordered]@{kind=$Kind; code=$Code; file=$File; line=$Line})
}

function Invoke-Check([string]$Name, [scriptblock]$Action) {
    $issues = [Collections.Generic.List[object]]::new()
    $data = [ordered]@{}
    try {
        if ($PSVersionTable.PSVersion -lt [version]'7.4' -or !$IsWindows) { throw 'UnsupportedHost' }
        if ($unexpected.Count) { throw 'UnexpectedArgument' }
        $base = Resolve-Scope $Root
        $null = & $Action
    } catch {
        $reason = $_.Exception.GetBaseException().GetType().Name
        if ($_.Exception -is [Management.Automation.RuntimeException] -and
            $_.Exception.Message -cmatch '^[A-Za-z][A-Za-z0-9]{1,47}$') { $reason = $_.Exception.Message }
        Add-Issue $reason failed
    }
    $kinds = @($issues | ForEach-Object { $_.kind })
    $rc = if ('failed' -in $kinds) {2} elseif ('findings' -in $kinds) {1} elseif ($kinds.Count) {3} else {0}
    $report = [ordered]@{
        tool=$Name; status=@('ok','findings','failed','unknown')[$rc]; exitCode=$rc
        issues=$issues; data=$data
    }
    if ($Json) { ConvertTo-Json -InputObject $report -Depth 12 -Compress -EscapeHandling EscapeNonAscii }
    else {
        "$Name - $($report.status) ($rc)"
        foreach ($i in $issues) { "[$($i.kind)] $($i.code) $($i.file) $($i.line)" }
        ConvertTo-Json -InputObject $data -Depth 12
    }
    $script:resultCode = $rc
}

# Validate lexical components before touching any child. Refuse providers, ADS, DOS devices and traversal.
function Get-LocalName([string]$Value) {
    $value = $Value.Replace('/','\')
    if ($value -cnotmatch '^[A-Za-z]:\\.+') { throw 'AbsoluteLocalPathRequired' }
    $value = $value.TrimEnd('\')
    if ($value.Length -lt 4) { throw 'DriveRootDenied' }
    foreach ($part in $value.Substring(3).Split('\')) {
        if ($part -match '~[0-9]') { throw 'PossibleShortName' }
        if (!$part -or $part -match '[. ]$|[<>:"|?*\x00-\x1f]|^(con(in\$|out\$)?|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³]) *(?:\.|$)') {
            throw 'AmbiguousPath'
        }
    }
    return $value
}

function Assert-Entry([string]$Name, [string]$Type) {
    $attr = [IO.File]::GetAttributes($Name)
    if ($attr -band [IO.FileAttributes]::ReparsePoint) { throw 'ReparsePointDenied' }
    $dir = [bool]($attr -band [IO.FileAttributes]::Directory)
    if (($Type -eq 'directory' -and !$dir) -or ($Type -eq 'file' -and $dir)) { throw 'WrongPathType' }
    if (!$dir -and (Get-Item -LiteralPath $Name -Force).LinkType) { throw 'FileLinkDenied' }
}

function Resolve-Scope([string]$Value) {
    $pathName = Get-LocalName $Value
    $node = $pathName.Substring(0,3)
    if ([IO.DriveInfo]::new($node).DriveType -ne 'Fixed') { throw 'FixedDriveRequired' }
    foreach ($part in $pathName.Substring(3).Split('\')) {
        $node = [IO.Path]::Combine($node,$part)
        Assert-Entry $node directory
    }
    return $pathName
}

function Resolve-Child([string]$Value, [string]$Type = 'file', [string]$Scope = $base, [switch]$Optional) {
    if ([string]::IsNullOrWhiteSpace($Value)) { throw 'MissingPath' }
    if ($Type -eq 'file' -and $Value -match '[\\/]$') { throw 'AmbiguousPath' }
    $full = [IO.Path]::Combine($Scope,$Value)
    $full = Get-LocalName ($full -replace '(?<=[\\/])\.[\\/]', '')
    if (!$full.StartsWith("$Scope\",[StringComparison]::Ordinal)) { throw 'OutsideScope' }
    $node = $Scope
    foreach ($part in $full.Substring($Scope.Length+1).Split('\')) {
        $node = [IO.Path]::Combine($node,$part)
        $expected = if ($node -ceq $full) {$Type} else {'directory'}
        try { Assert-Entry $node $expected }
        catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] {
            if ($Optional) { return $null }
            throw
        }
    }
    return $full
}

function Get-Label([string]$Name) { [IO.Path]::GetRelativePath($base,$Name) }
