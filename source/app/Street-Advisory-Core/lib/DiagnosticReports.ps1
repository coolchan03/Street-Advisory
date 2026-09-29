# Structured companion diagnostics for local automation and privacy-safe sharing.
# Full local diagnostics retain troubleshooting detail but always redact credentials; shareable exports additionally redact user-profile paths.
function Redact-StreetDiagnosticText {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $redacted=[string]$Text
    $secretKeyPattern='(?:api[_-]?key|access[_-]?token|refresh[_-]?token|token|secret|password)'
    # Redact complete quoted JSON/assignment values, including embedded spaces and
    # escaped characters, before the unquoted fallback can see a partial token.
    # This is intentionally quote-aware for standard JSON/PowerShell diagnostics.
    $quotedPattern='(?i)([\"]?'+$secretKeyPattern+'[\"]?\s*[:=]\s*)\"(?:\\.|[^\"\\])*\"'
    $redacted=[regex]::Replace($redacted,$quotedPattern,'$1"[REDACTED]"')
    $singleQuotedPattern="(?i)([`"']?${secretKeyPattern}[`"']?\s*[:=]\s*)'(?:''|[^'])*'"
    $redacted=[regex]::Replace($redacted,$singleQuotedPattern,'$1''[REDACTED]''')
    $plainPattern='(?i)([\"]?'+$secretKeyPattern+'[\"]?\s*[:=]\s*)(?!\")[^\s,;}\]]+'
    $redacted=[regex]::Replace($redacted,$plainPattern,'$1[REDACTED]')
    $redacted=[regex]::Replace($redacted,'(?i)(Authorization\s*:\s*Bearer\s+)[^\s,;]+','$1[REDACTED]')
    $redacted=[regex]::Replace($redacted,'(?i)(Bearer\s+)[A-Za-z0-9._~+/=-]{12,}','$1[REDACTED]')
    $redacted=[regex]::Replace($redacted,'\bsk-[A-Za-z0-9_-]{12,}\b','[REDACTED-KEY]')
    return $redacted
}

function ConvertTo-StreetShareableDiagnosticText {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrEmpty($Text)){return ''}
    $value=[string]$Text
    if(Get-Command Redact-StreetDiagnosticText -CommandType Function -ErrorAction SilentlyContinue){$value=Redact-StreetDiagnosticText -Text $value}
    # Human-readable Windows paths.
    $value=[regex]::Replace($value,'(?i)([A-Z]:\\Users\\)[^\\\r\n\s"'']+','$1[REDACTED]')
    # JSON-escaped Windows paths (C:\\Users\\Name\\...).
    $value=[regex]::Replace($value,'(?i)([A-Z]:\\\\Users\\\\)[^\\\r\n\s"'']+','$1[REDACTED]')
    return $value
}

function Get-StreetPromptEfficiencySummary {
    param([AllowEmptyString()][string]$Path,[int]$MaximumLines=5000)
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return @()}
    if($MaximumLines -lt 10){$MaximumLines=10}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    try{$rawLines=@(Get-Content -LiteralPath $Path -Tail $MaximumLines -Encoding UTF8 -ErrorAction Stop)}catch{return @()}
    foreach($line in $rawLines){
        if([string]::IsNullOrWhiteSpace([string]$line)){continue}
        try{$o=[string]$line|ConvertFrom-Json -ErrorAction Stop}catch{continue}
        $agent=if($null -ne $o.PSObject.Properties['agent'] -and -not[string]::IsNullOrWhiteSpace([string]$o.agent)){[string]$o.agent}else{'unknown'}
        $rows.Add([pscustomobject]@{
            agent=$agent
            selectedContextTokens=$(if($null -ne $o.PSObject.Properties['selectedContextTokens']){[double]$o.selectedContextTokens}else{0})
            actualContextUtilizationPct=$(if($null -ne $o.PSObject.Properties['actualContextUtilizationPct']){[double]$o.actualContextUtilizationPct}else{0})
            promptTokens=$(if($null -ne $o.PSObject.Properties['promptEvalCount']){[double]$o.promptEvalCount}else{0})
            outputTokens=$(if($null -ne $o.PSObject.Properties['outputTokens']){[double]$o.outputTokens}else{0})
        })
    }
    $summary=New-Object 'System.Collections.Generic.List[object]'
    foreach($name in @($rows|ForEach-Object{$_.agent}|Sort-Object -Unique)){
        $group=@($rows|Where-Object{$_.agent -eq $name});if($group.Count -eq 0){continue}
        $summary.Add([pscustomobject][ordered]@{
            agent=$name;count=$group.Count
            averageSelectedContextTokens=[math]::Round((($group|Measure-Object selectedContextTokens -Average).Average),1)
            averageContextUtilizationPct=[math]::Round((($group|Measure-Object actualContextUtilizationPct -Average).Average),1)
            averagePromptTokens=[math]::Round((($group|Measure-Object promptTokens -Average).Average),1)
            averageOutputTokens=[math]::Round((($group|Measure-Object outputTokens -Average).Average),1)
            maxOutputTokens=[math]::Round((($group|Measure-Object outputTokens -Maximum).Maximum),1)
        })
    }
    return $summary.ToArray()
}

function Get-StreetDiagnosticPreviousSnapshot {
    param([Parameter(Mandatory=$true)][string]$Directory,[AllowEmptyString()][string]$CurrentJsonPath='')
    if(-not(Test-Path -LiteralPath $Directory -PathType Container)){return $null}
    $current=if([string]::IsNullOrWhiteSpace($CurrentJsonPath)){''}else{[System.IO.Path]::GetFullPath($CurrentJsonPath)}
    foreach($file in @(Get-ChildItem -LiteralPath $Directory -File -Filter 'Street-Advisory-Diagnostics-*.json' -ErrorAction SilentlyContinue|Where-Object{$_.Name -notmatch '-SHAREABLE\.json$'}|Sort-Object LastWriteTimeUtc -Descending)){
        if($current -and [System.IO.Path]::GetFullPath($file.FullName) -eq $current){continue}
        try{$obj=[System.IO.File]::ReadAllText($file.FullName,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop;if($null -ne $obj.snapshot){return $obj.snapshot}}catch{continue}
    }
    return $null
}

function Get-StreetDiagnosticSnapshotDelta {
    param($Current,$Previous)
    if($null -eq $Current -or $null -eq $Previous){return [pscustomobject]@{available=$false;detail='No comparable prior structured diagnostic snapshot.'}}
    $delta=[ordered]@{available=$true}
    foreach($name in @('activeOperationCount','loadedContextTokens','promptSampleCount')){
        $cur=0.0;$prev=0.0
        try{$cur=[double]$Current.$name}catch{}
        try{$prev=[double]$Previous.$name}catch{}
        $delta[$name+'Delta']=[math]::Round(($cur-$prev),2)
    }
    return [pscustomobject]$delta
}

function Write-StreetDiagnosticCompanionReports {
    param(
        [Parameter(Mandatory=$true)][string]$TextPath,
        [Parameter(Mandatory=$true)][string]$Text,
        [Parameter(Mandatory=$true)]$Snapshot,
        [AllowEmptyString()][string]$Release=''
    )
    $full=[System.IO.Path]::GetFullPath($TextPath);$dir=Split-Path -Parent $full
    $base=[System.IO.Path]::Combine($dir,[System.IO.Path]::GetFileNameWithoutExtension($full))
    $mdPath=$base+'.md';$jsonPath=$base+'.json';$shareMd=$base+'-SHAREABLE.md';$shareJson=$base+'-SHAREABLE.json'
    $previous=Get-StreetDiagnosticPreviousSnapshot -Directory $dir -CurrentJsonPath $jsonPath
    $delta=Get-StreetDiagnosticSnapshotDelta -Current $Snapshot -Previous $previous
    $obj=[pscustomobject][ordered]@{schemaVersion=1;createdAt=(Get-Date).ToString('o');release=$Release;textPath=$full;snapshot=$Snapshot;previousSnapshotDelta=$delta}
    $enc=New-Object System.Text.UTF8Encoding($false)
    $json=$obj|ConvertTo-Json -Depth 12
    [System.IO.File]::WriteAllText($jsonPath,$json+[Environment]::NewLine,$enc)
    $md="# Street Advisory diagnostics`r`n`r`nStructured snapshot: `"$jsonPath`"`r`n`r`n```text`r`n"+$Text.TrimEnd()+"`r`n``` `r`n"
    [System.IO.File]::WriteAllText($mdPath,$md,$enc)
    $shareText=ConvertTo-StreetShareableDiagnosticText -Text $Text
    $shareObjText=ConvertTo-StreetShareableDiagnosticText -Text $json
    [System.IO.File]::WriteAllText($shareJson,$shareObjText+[Environment]::NewLine,$enc)
    $shareMdText="# Street Advisory diagnostics - SHAREABLE`r`n`r`nUser-profile paths and credentials/tokens are redacted. Keep the full local diagnostic for private troubleshooting.`r`n`r`n```text`r`n"+$shareText.TrimEnd()+"`r`n``` `r`n"
    [System.IO.File]::WriteAllText($shareMd,$shareMdText,$enc)
    return [pscustomobject]@{MarkdownPath=$mdPath;JsonPath=$jsonPath;ShareableMarkdownPath=$shareMd;ShareableJsonPath=$shareJson;previousSnapshotDelta=$delta}
}
