# Reproduce the reviewed source archive from an exact file allowlist.
# Uses the existing Toolkit path guard and canonical ZIP serialization.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputDirectory)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$control='tools/release/build-inputs.json'
$utf8=[Text.UTF8Encoding]::new($false,$true)
function Need([bool]$value,[string]$code){if(!$value){throw $code}}
function Hash([byte[]]$bytes){[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()}
function InspectNode([string]$path){
    $item=Get-Item -LiteralPath $path -Force -ErrorAction Stop
    Need (!($item.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Encrypted -bor [IO.FileAttributes]::Compressed -bor [IO.FileAttributes]::Offline)) -and !$item.LinkType) 'UNSUPPORTED_FILE_METADATA'
    $streams=@(Get-Item -LiteralPath $path -Stream * -Force -ErrorAction Stop)
    Need (@($streams|Where-Object Stream -cne ':$DATA').Count -eq 0) 'EXTRA_STREAM'
    return $item
}
function ReadBounded([string]$path,[long]$expected,[string]$digest=''){
    Need ($expected -ge 0 -and $expected -le 1MB) 'INPUT_SIZE'
    $node=InspectNode $path
    Need (!$node.PSIsContainer -and $node.Length -eq $expected) 'INPUT_SIZE'
    $stream=[IO.File]::Open($path,'Open','Read','Read')
    try{
        Need ($stream.Length -eq $expected) 'INPUT_SIZE'
        $bytes=[byte[]]::new([int]$expected);$offset=0
        while($offset -lt $bytes.Length){$read=$stream.Read($bytes,$offset,$bytes.Length-$offset);Need ($read -gt 0) 'SHORT_INPUT';$offset+=$read}
        Need ($stream.Length -eq $expected -and $stream.ReadByte() -eq -1) 'INPUT_CHANGED'
        if($digest){Need ((Hash $bytes) -ceq $digest) 'INPUT_CHANGED'}
        return ,$bytes
    }finally{$stream.Dispose()}
}
Need ($IsWindows -and $PSVersionTable.PSVersion -ge [version]'7.4') 'UNSUPPORTED_HOST'
$cursor=$root
while($cursor.Length -gt 3){Need ((InspectNode $cursor).PSIsContainer) 'SOURCE_PARENT';$cursor=Split-Path $cursor -Parent}
$controlPath=Join-Path $root $control
$cursor=Split-Path $controlPath -Parent
while($cursor.Length -gt $root.Length){Need ((InspectNode $cursor).PSIsContainer) 'CONTROL_PARENT';$cursor=Split-Path $cursor -Parent}
Need (!(InspectNode $controlPath).PSIsContainer -and (Get-Item -LiteralPath $controlPath).Length -le 1MB) 'CONTROL_FILE'
$controlBytes=ReadBounded $controlPath (Get-Item -LiteralPath $controlPath).Length
$spec=$utf8.GetString($controlBytes)|ConvertFrom-Json -AsHashtable
Need ($spec.schemaVersion -in 1,2 -and $spec.version -is [string] -and $spec.version -cmatch '\A[0-9]+\.[0-9]+\.[0-9]+\z' -and $spec.files -is [array] -and $spec.files.Count -gt 0 -and $spec.files.Count -le 400) 'CONTROL_SCHEMA'
$development=@()
if($spec.schemaVersion -eq 2){Need ($spec.developmentFiles -is [array] -and $spec.developmentFiles.Count -le 100) 'DEVELOPMENT_SCHEMA';$development=@($spec.developmentFiles)}
$developmentPaths=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach($row in $development){Need ($row.path -is [string] -and ($row.path.StartsWith('.github/',[StringComparison]::Ordinal) -or $row.path.StartsWith('prototypes/',[StringComparison]::Ordinal))) 'DEVELOPMENT_PATH';Need ($developmentPaths.Add($row.path)) 'DUPLICATE_DEVELOPMENT_INPUT'}
$map=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::OrdinalIgnoreCase)
foreach($row in @($spec.files)+$development){
    Need ($row.path -is [string] -and $row.path -cmatch '\A[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*\z' -and $row.path.Length -le 220 -and $row.path -cne $control) 'INPUT_PATH'
    Need (@($row.path.Split('/')|Where-Object {$_ -in @('.','..','.git') -or $_.EndsWith('.') -or $_ -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])($|\.)'}).Count -eq 0) 'INPUT_PATH'
    Need ($row.sha256 -is [string] -and $row.sha256 -cmatch '\A[0-9a-f]{64}\z' -and ($row.byteLength -is [int] -or $row.byteLength -is [long]) -and $row.byteLength -ge 0 -and $row.byteLength -le 1MB) 'INPUT_DIGEST'
    Need (!$map.ContainsKey($row.path)) 'DUPLICATE_INPUT';$map.Add($row.path,$row)
}
$helper='installers/delphi7/candidate/lifecycle.ps1'
Need ($map.ContainsKey($helper)) 'PATH_GUARD_REQUIRED'
$helperPath=Join-Path $root $helper
$cursor=$helperPath
while($cursor.Length -gt $root.Length){[void](InspectNode $cursor);$cursor=Split-Path $cursor -Parent}
$null=ReadBounded $helperPath $map[$helper].byteLength $map[$helper].sha256
. $helperPath
$out=[IO.Path]::GetFullPath($OutputDirectory)
Need ($out -ceq $OutputDirectory -and $out -ine $root -and !$out.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase) -and !$root.StartsWith($out+'\',[StringComparison]::OrdinalIgnoreCase)) 'OUTPUT_ROOT'
Assert-LcPath $out -Required
Need ((Get-Item -LiteralPath $out).PSIsContainer -and @(Get-ChildItem -LiteralPath $out -Force).Count -eq 0) 'EMPTY_OUTPUT_REQUIRED'
function ReadInputs {
    $found=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue($root);$count=0
    while($queue.Count){
        $dir=$queue.Dequeue();[void](InspectNode $dir)
        foreach($path in [IO.Directory]::EnumerateFileSystemEntries($dir)){
            Need (++$count -le 600) 'ENTRY_LIMIT'
            $rel=[IO.Path]::GetRelativePath($root,$path).Replace('\','/')
            # A new local Git database is not release input and is never traversed.
            if($rel -ceq '.git'){[void](InspectNode $path);continue}
            $item=InspectNode $path
            if($item.PSIsContainer){
                Need (@($map.Keys|Where-Object {$_.StartsWith($rel+'/',[StringComparison]::Ordinal)}).Count -gt 0 -or $control.StartsWith($rel+'/',[StringComparison]::Ordinal)) 'UNLISTED_DIRECTORY'
                $queue.Enqueue($path)
            }else{Need ($rel -ceq $control -or ($map.ContainsKey($rel) -and $rel -cin $map.Keys)) 'UNLISTED_FILE';[void]$found.Add($rel)}
        }
    }
    # Development-only files are all present in a checkout or all absent in a ZIP.
    $developmentFound=@($developmentPaths|Where-Object {$found.Contains($_)}).Count
    Need ($developmentFound -eq 0 -or $developmentFound -eq $developmentPaths.Count) 'PARTIAL_DEVELOPMENT_INPUT'
    Need ($found.Count -eq $spec.files.Count+1+$developmentFound) 'MISSING_FILE'
    $files=[ordered]@{};$total=0
    foreach($name in $map.Keys){
        if($developmentPaths.Contains($name) -and !$developmentFound){continue}
        $path=Join-Path $root $name;Assert-LcPath $path -Required
        $total+=$map[$name].byteLength;Need ($total -le 12MB) 'INPUT_LIMIT'
        $bytes=ReadBounded $path $map[$name].byteLength $map[$name].sha256
        if(!$developmentPaths.Contains($name)){$files[$name]=$bytes}
    }
    $null=ReadBounded $controlPath $controlBytes.Length (Hash $controlBytes)
    $files[$control]=$controlBytes
    return ,$files
}
function Get-Ir1Sorted($Names){$a=[string[]]@($Names);[Array]::Sort($a,[StringComparer]::Ordinal);return ,$a}
$script:Stamp=[DateTimeOffset]::new(1980,1,1,0,0,0,[TimeSpan]::Zero)
function New-PortableZipBytes($Files){
    $memory=[IO.MemoryStream]::new()
    try{
        $zip=[IO.Compression.ZipArchive]::new($memory,[IO.Compression.ZipArchiveMode]::Create,$true,[Text.Encoding]::UTF8)
        try{
            foreach($name in (Get-Ir1Sorted @($Files.Keys))){
                $entry=$zip.CreateEntry($name,[IO.Compression.CompressionLevel]::NoCompression)
                $entry.LastWriteTime=$script:Stamp;$entry.ExternalAttributes=0
                $stream=$entry.Open()
                try{$stream.Write($Files[$name],0,$Files[$name].Length)}finally{$stream.Dispose()}
            }
        }finally{$zip.Dispose()}
        return ,$memory.ToArray()
    }finally{$memory.Dispose()}
}
$files=ReadInputs
Need ($files.Contains('VERSION') -and $utf8.GetString($files['VERSION']).Trim() -ceq $spec.version) 'VERSION_MISMATCH'
$packageDocument=$utf8.GetString($files['package.json'])|ConvertFrom-Json -AsHashtable
Need ($packageDocument.packageVersion -ceq $spec.version) 'PACKAGE_VERSION_MISMATCH'
$bytes=New-PortableZipBytes $files
Need ((Hash (New-PortableZipBytes (ReadInputs))) -ceq (Hash $bytes)) 'NONREPRODUCIBLE_INPUT'
$archiveName='codex-delphi7-toolkit-'+$spec.version+'.zip'
$destination=Join-Path $out $archiveName
Write-LcNew $destination $bytes
Need ((Hash ([IO.File]::ReadAllBytes($destination))) -ceq (Hash $bytes)) 'OUTPUT_CHANGED'
[ordered]@{status='written';name=$archiveName;sha256=Hash $bytes;byteLength=$bytes.Length;fileCount=$files.Count;sourceUnchanged=$true}|ConvertTo-Json -Compress
