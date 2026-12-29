
function Read-Pascal([string]$Name,
    [ValidateSet('Auto','CP949','UTF8','UTF8BOM','ASCII',IgnoreCase=$false)][string]$Encoding='Auto') {
    if ($Name -notmatch '\.(pas|dpr|dpk|inc)$') { throw 'ExpectedPascal' }
    $src = Read-Source $Name -Encoding $Encoding
    if (!$src.text) { return }
    $tokens = [regex]::new("(?s)'(?:''|[^'\r\n])*'|//[^\r\n]*|\{.*?\}|\(\*.*?\*\)|'|\{|\(\*")
    $state = @{conditional=$false; invalid=$false; directives=[Collections.Generic.List[string]]::new()}
    $mask = $tokens.Replace($src.text, [Text.RegularExpressions.MatchEvaluator]{
        param($token)
        $value = $token.Value
        if ($value -in "'",'{','(*') { $state.invalid=$true }
        if ($value -match '(?s)^(?:\{|\(\*)\$(.*?)(?:\}|\*\))$') {
            $directive = $Matches[1].Trim()
            $state.directives.Add($directive)
            if ($directive -match '^(IF|ELSE|ENDIF|IFEND|I\s|INCLUDE\s)') { $state.conditional=$true }
        }
        $blank = $value -replace '[^\r\n]', ' '
        if ($value.StartsWith("'")) { return '#' + $blank.Substring(1) }
        return $blank
    })
    if ($state.conditional) { Add-Issue ConditionalOrInclude unknown $src.info.file }
    if ($state.invalid) { Add-Issue MalformedToken unknown $src.info.file; return }
    if ($Name -notmatch '\.inc$') {
        $header = switch ([IO.Path]::GetExtension($Name)) {
            '.pas' {'unit'} '.dpr' {'(?:program|library)'} '.dpk' {'package'}
        }
        if ($mask -notmatch "^\s*$header\s+[\w.]+\s*;" -or $mask -notmatch '\bend\s*\.\s*$') {
            Add-Issue IncompleteSource unknown $src.info.file
            $state.conditional = $true
        }
    }
    $src.mask = $mask
    $src.state = $state
    return $src
}
function Get-FileEvidence([string]$Name, [string]$Label) {
    $f = [IO.FileInfo]::new($Name)
    $stream = $f.OpenRead()
    try { $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
    finally { $stream.Dispose() }
    [ordered]@{file=$Label; length=$f.Length; modifiedUtc=$f.LastWriteTimeUtc; sha256=$hash}
}

function Read-Source([string]$Name,
    [ValidateSet('Auto','CP949','UTF8','UTF8BOM','ASCII',IgnoreCase=$false)][string]$Encoding='Auto') {
    $file = Get-Label $Name
    if ([IO.Path]::GetExtension($Name) -notin '.dpr','.dpk','.pas','.inc','.dfm','.cfg','.dof','.res','.dcu','.dcp','.bpl','.dll','.exe','.obj') {
        throw 'UnsupportedExtension'
    }
    $meta = Get-FileEvidence $Name $file
    $meta.format = 'unknown'
    $meta.bom = 'none'
    $meta.candidates = @()
    $meta.requestedEncoding = $Encoding
    $meta.decodingStatus = 'notAttempted'
    $meta.codePage = $null
    $meta.roundTripVerified = $false
    $meta.compileCompatibility = 'notVerified'
    $source = @{info=$meta; text=$null}
    if ([IO.Path]::GetExtension($Name) -in '.res','.dcu','.dcp','.bpl','.dll','.exe','.obj') {
        $meta.format = 'binaryByExtension'
        if (!$meta.length) { Add-Issue EmptyBinary unknown $file }
        return $source
    }
    if (!$meta.length -or $meta.length -gt 8MB) { Add-Issue EmptyOrTooLarge unknown $file; return $source }
    $bytes = [IO.File]::ReadAllBytes($Name)
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -ne $meta.sha256) { throw 'InputChanged' }
    $prefix = [Convert]::ToHexString($bytes,0,[Math]::Min($bytes.Length,4))
    if ($Name -match '\.dfm$' -and $prefix -match '^(54504630|FF)') {
        $meta.format = 'binaryDfmCandidate'
        Add-Issue BinaryDfm unknown $file
        return $source
    }
    $offset = 0
    if ($prefix.StartsWith('EFBBBF')) {
        $offset = 3; $meta.bom = 'UTF-8'
    } elseif ($prefix -match '^(FFFE0000|0000FEFF|FFFE|FEFF)') {
        $meta.bom = $Matches[1]
        $meta.decodingStatus = 'bomMismatch'
        $code = if ($Encoding -ceq 'Auto') {'UnsupportedBom'} else {'EncodingBomMismatch'}
        Add-Issue $code unknown $file
        return $source
    }
    if ($Encoding -cne 'Auto' -and (($Encoding -ceq 'UTF8BOM') -ne ($offset -eq 3))) {
        $meta.decodingStatus = 'bomMismatch'
        Add-Issue EncodingBomMismatch unknown $file
        return $source
    }
    $encodings = switch -CaseSensitive ($Encoding) {
        'Auto' { if ($offset) { @(65001) } else { @(65001,949) } }
        'CP949' { @(949) }
        'ASCII' { @(20127) }
        default { @(65001) }
    }
    $body = [Convert]::ToBase64String($bytes,$offset,$bytes.Length-$offset)
    $roundTripFailed = $false
    $invalidText = $false
    foreach ($cp in $encodings) {
        $codec = [Text.Encoding]::GetEncoding($cp,[Text.EncoderFallback]::ExceptionFallback,[Text.DecoderFallback]::ExceptionFallback)
        try {
            $decoded = $codec.GetString($bytes,$offset,$bytes.Length-$offset)
            if (!$decoded -or $decoded -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]') { $invalidText = $true; continue }
            if ([Convert]::ToBase64String($codec.GetBytes($decoded)) -cne $body) { $roundTripFailed = $true; continue }
        } catch [Text.DecoderFallbackException], [Text.EncoderFallbackException] { continue }
        $meta.candidates += $cp
        $source.text = $decoded
    }
    if (!$meta.candidates.Count) {
        $meta.decodingStatus = 'invalid'
        $code = if ($Encoding -ceq 'Auto' -or $invalidText) {'InvalidTextOrBinary'}
            elseif ($roundTripFailed) {'EncodingRoundTripFailed'} else {'InvalidEncodingBytes'}
        Add-Issue $code unknown $file
        return $source
    }
    $meta.roundTripVerified = $true
    if ($meta.candidates.Count -eq 1) { $meta.codePage = $meta.candidates[0] }
    $meta.format = 'textCandidate'
    $meta.asciiBody = $source.text -cnotmatch '[^\x00-\x7F]'
    $meta.crlf = [regex]::Matches($source.text,"\r\n").Count
    $meta.lf = [regex]::Matches($source.text,"(?<!\r)\n").Count
    $meta.cr = [regex]::Matches($source.text,"\r(?!\n)").Count
    $meta.finalNewline = $source.text -match '[\r\n]\z'
    if (@($meta.crlf,$meta.cr,$meta.lf).Where({$_ -gt 0}).Count -gt 1) { Add-Issue MixedNewlines findings $file }
    if ($Encoding -cne 'Auto') {
        $meta.decodingStatus = 'validatedExplicit'
    } elseif ($offset) {
        $meta.decodingStatus = 'validatedBom'
        Add-Issue Utf8BomCompatibility unknown $file
    } elseif (!$meta.asciiBody) {
        $meta.decodingStatus = if ($meta.candidates.Count -gt 1) {'ambiguous'} else {'candidateOnly'}
        Add-Issue EncodingUnconfirmed unknown $file
        if ($meta.candidates.Count -gt 1) { $source.text = $null }
    } else {
        $meta.decodingStatus = 'asciiCompatible'
    }
    return $source
}
