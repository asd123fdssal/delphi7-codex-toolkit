[CmdletBinding()]
param([string]$EvidenceDirectory)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or $PSVersionTable.PSVersion -lt [version]'7.4') { throw 'WindowsPowerShell74Required' }
$toolkit = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (!$EvidenceDirectory) { $EvidenceDirectory = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ('Temp/toolkit-static-' + [guid]::NewGuid().ToString('N')) }
$EvidenceDirectory = [IO.Path]::GetFullPath($EvidenceDirectory)
if ($EvidenceDirectory.StartsWith($toolkit + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or $EvidenceDirectory -ieq $toolkit) { throw 'EvidenceMustBeOutsideSource' }
if (Test-Path -LiteralPath $EvidenceDirectory) { throw 'NewEvidenceDirectoryRequired' }
[void][IO.Directory]::CreateDirectory($EvidenceDirectory)
$hashes = @{}
foreach ($relative in @('stacks/delphi7/scripts','tests')) {
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $toolkit $relative) -Recurse -File -Force) {
        $hashes[$file.FullName] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
    }
}
$results = @()
foreach ($name in @('compatibility','dfm','encoding')) {
    $suite = Join-Path $PSScriptRoot ('static/test-' + $name + '.ps1')
    $output = Join-Path $EvidenceDirectory ($name + '.stdout.json')
    $errors = Join-Path $EvidenceDirectory ($name + '.stderr.txt')
    $caseRoot = Join-Path $EvidenceDirectory $name
    & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -NonInteractive -File $suite -ToolkitRoot $toolkit -EvidenceDirectory $caseRoot 1> $output 2> $errors
    $code = $LASTEXITCODE
    $parsed = $null
    try { $parsed = Get-Content -LiteralPath $output -Raw | ConvertFrom-Json -AsHashtable } catch { }
    $results += [ordered]@{suite=$name;exitCode=$code;report=$parsed;stdout=[IO.Path]::GetFileName($output);stderr=[IO.Path]::GetFileName($errors)}
}
$changed = @($hashes.Keys | Where-Object { !(Test-Path -LiteralPath $_) -or (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash -cne $hashes[$_] })
$afterFiles = @(foreach ($relative in @('stacks/delphi7/scripts','tests')) { Get-ChildItem -LiteralPath (Join-Path $toolkit $relative) -Recurse -File -Force | ForEach-Object FullName })
$changed += @($afterFiles | Where-Object { !$hashes.ContainsKey($_) })
$failed = @($results | Where-Object { $_.exitCode -ne 0 -or $null -eq $_.report -or $_.report.failed -ne 0 }).Count
$result = [ordered]@{schemaVersion=1;suites=$results;failedSuites=$failed;sourceFilesChecked=$hashes.Count;sourceUnchanged=($changed.Count -eq 0);compilationPerformed=$false;evidenceDirectory=$EvidenceDirectory}
$json = $result | ConvertTo-Json -Depth 20
[IO.File]::WriteAllText((Join-Path $EvidenceDirectory 'results.json'), $json, [Text.UTF8Encoding]::new($false))
$json
if ($failed -or $changed.Count) { exit 1 }
exit 0
