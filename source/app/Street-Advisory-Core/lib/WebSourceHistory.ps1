if(-not(Get-Command Read-StreetRecoverableJson -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'ReliabilityGuard.ps1')}
function Get-StreetWebSourceHistoryPath {
    param([string]$StateBase='')
    if([string]::IsNullOrWhiteSpace($StateBase)){
        $homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
        $activeRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot}else{$homeRoot}
    }else{
        $base=[System.IO.Path]::GetFullPath($StateBase)
        $activeRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot -BasePath $base}else{Join-Path $base 'StreetAdvisoryAI'}
    }
    return (Join-Path $activeRoot 'learning\web-source-history.json')
}

function ConvertTo-StreetCanonicalWebUrl {
    param([AllowEmptyString()][string]$Url)
    if ([string]::IsNullOrWhiteSpace($Url)) { return '' }
    try { $uri = [System.Uri]$Url } catch { return '' }
    if (-not $uri.IsAbsoluteUri -or $uri.Scheme -notin @('http','https')) { return '' }

    $builder = New-Object System.UriBuilder($uri)
    $builder.Host = $builder.Host.ToLowerInvariant()
    $builder.Fragment = ''
    if (($builder.Scheme -eq 'https' -and $builder.Port -eq 443) -or ($builder.Scheme -eq 'http' -and $builder.Port -eq 80)) { $builder.Port = -1 }

    $path = [string]$builder.Path
    if ($path.Length -gt 1) { $builder.Path = $path.TrimEnd('/') }

    # Remove common tracking-only parameters while preserving substantive query parameters.
    if (-not [string]::IsNullOrWhiteSpace([string]$builder.Query)) {
        $pairs = New-Object 'System.Collections.Generic.List[string]'
        $query = $builder.Query.TrimStart('?')
        foreach ($pair in @($query -split '&')) {
            if ([string]::IsNullOrWhiteSpace($pair)) { continue }
            $name = (($pair -split '=',2)[0]).Trim().ToLowerInvariant()
            if ($name -match '^(utm_|fbclid$|gclid$|mc_cid$|mc_eid$)') { continue }
            $pairs.Add($pair)
        }
        $builder.Query = (@($pairs | Sort-Object) -join '&')
    }
    return $builder.Uri.AbsoluteUri.TrimEnd('/')
}

function Test-StreetWebEvidenceUrlEligible {
    param([AllowEmptyString()][string]$Url)
    $canonical=ConvertTo-StreetCanonicalWebUrl -Url $Url
    if([string]::IsNullOrWhiteSpace($canonical)){return $false}
    try{$uri=[System.Uri]$canonical}catch{return $false}
    $path=([string]$uri.AbsolutePath).ToLowerInvariant()
    $query=([string]$uri.Query).ToLowerInvariant()
    $uriHost=([string]$uri.DnsSafeHost).ToLowerInvariant()

    # Code-QA/community hosts are not evidence sources for this objective and were
    # observed in the legacy contaminated ledger after broad URL scraping.
    if($uriHost -match '(?i)(?:^|\.)(?:stackoverflow\.com|stackexchange\.com)$'){return $false}

    # Permanent evidence history is for actual readable research documents/pages,
    # not assets, navigation endpoints, account pages, carts, or site plumbing.
    if($path -match '(?i)\.(?:png|jpe?g|gif|webp|svg|ico|css|js|mjs|map|woff2?|ttf|eot|zip|7z|rar|exe|msi|dmg)(?:$|/)'){return $false}
    $segments=@($path.Trim('/') -split '/' | Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
    $blockedSegments=@('cart','checkout','login','log-in','signin','sign-in','register','privacy','privacy-policy','terms','terms-of-service','contact','contact-us','search')
    foreach($segment in $segments){if($segment -in $blockedSegments){return $false}}
    if($query -match '(?i)(?:^|[?&])(?:author|tag|category)=' -and $path -match '(?i)/(?:blog|resources?)/?$'){return $false}
    return $true
}

function Get-StreetWebRetirementLedgerPath {
    param([string]$HistoryPath='')
    if([string]::IsNullOrWhiteSpace($HistoryPath)){$HistoryPath=Get-StreetWebSourceHistoryPath}
    return (Join-Path (Split-Path -Parent $HistoryPath) 'web-source-retirement-ledger.jsonl')
}

function Get-StreetWebRetirementLedgerHeadPath {
    param([string]$HistoryPath='')
    $ledger=Get-StreetWebRetirementLedgerPath -HistoryPath $HistoryPath
    return (Join-Path (Split-Path -Parent $ledger) 'web-source-retirement-ledger.head.json')
}

function Get-StreetWebRetirementIndexRoot {
    param([string]$HistoryPath='')
    $ledger=Get-StreetWebRetirementLedgerPath -HistoryPath $HistoryPath
    return (Join-Path (Split-Path -Parent $ledger) 'web-source-retirement-index')
}

function Get-StreetWebRetirementIndexMetaPath {
    param([string]$HistoryPath='')
    return (Join-Path (Get-StreetWebRetirementIndexRoot -HistoryPath $HistoryPath) '_head.json')
}

function Get-StreetWebRetirementMarkerPath {
    param([Parameter(Mandatory=$true)][string]$HistoryPath,[Parameter(Mandatory=$true)][string]$CanonicalUrl)
    $key=Get-StreetSha256Text -Text $CanonicalUrl
    $root=Get-StreetWebRetirementIndexRoot -HistoryPath $HistoryPath
    $first=Join-Path $root $key.Substring(0,2)
    $second=Join-Path $first $key.Substring(2,2)
    return (Join-Path $second ($key+'.json'))
}

function Read-StreetWebRetirementLedgerHead {
    param([string]$HistoryPath='')
    $path=Get-StreetWebRetirementLedgerHeadPath -HistoryPath $HistoryPath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{
        $head=Read-StreetReliabilityJsonBounded -Path $path -MaximumBytes 1048576 -Description 'web retirement-ledger head'
    }catch{
        throw ('STATE_UNRECOVERABLE: retirement-ledger head is unreadable. '+$_.Exception.Message)
    }
    foreach($property in @('sequence','lastHash','byteOffset')){
        if($null -eq $head.PSObject.Properties[$property]){throw ('STATE_UNRECOVERABLE: retirement-ledger head is missing '+$property+'.')}
    }
    return $head
}

function Write-StreetWebRetirementLedgerHead {
    param([Parameter(Mandatory=$true)][string]$HistoryPath,[Parameter(Mandatory=$true)]$Head)
    $path=Get-StreetWebRetirementLedgerHeadPath -HistoryPath $HistoryPath
    Write-StreetJsonAtomic -Path $path -Object $Head -Depth 8 -BackupPath ($path+'.bak') -Durable
}

function Write-StreetWebRetirementIndexMeta {
    param([Parameter(Mandatory=$true)][string]$HistoryPath,[Parameter(Mandatory=$true)]$Head)
    $path=Get-StreetWebRetirementIndexMetaPath -HistoryPath $HistoryPath
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force|Out-Null
    Write-StreetJsonAtomic -Path $path -Object ([pscustomobject]@{schemaVersion=1;sequence=[int]$Head.sequence;lastHash=[string]$Head.lastHash;updatedAt=[datetime]::UtcNow.ToString('o')}) -Depth 8 -BackupPath ($path+'.bak') -Durable
}

function Write-StreetWebRetirementMarker {
    param([Parameter(Mandatory=$true)][string]$HistoryPath,[Parameter(Mandatory=$true)]$Record)
    $path=Get-StreetWebRetirementMarkerPath -HistoryPath $HistoryPath -CanonicalUrl ([string]$Record.canonicalUrl)
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force|Out-Null
    $marker=[pscustomobject]@{schemaVersion=1;canonicalUrl=[string]$Record.canonicalUrl;sequence=[int]$Record.sequence;recordHash=[string]$Record.recordHash;record=$Record}
    Write-StreetJsonAtomic -Path $path -Object $marker -Depth 12 -Durable
    return $path
}

function Test-StreetWebRetirementIndexed {
    param([Parameter(Mandatory=$true)][string]$HistoryPath,[Parameter(Mandatory=$true)][string]$CanonicalUrl,$Head=$null)
    $path=Get-StreetWebRetirementMarkerPath -HistoryPath $HistoryPath -CanonicalUrl $CanonicalUrl
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{$marker=Read-StreetReliabilityJsonBounded -Path $path -MaximumBytes 1048576 -Description 'web retirement index marker'}catch{throw ('STATE_UNRECOVERABLE: retirement index marker is unreadable. '+$_.Exception.Message)}
    if([string]$marker.canonicalUrl -cne $CanonicalUrl){throw 'STATE_UNRECOVERABLE: retirement index marker hash collision or corruption.'}
    if($null -ne $Head -and [int]$marker.sequence -gt [int]$Head.sequence){return $null}
    return $marker
}

function Get-StreetWebSourceHotHistoryLimit {
    $limit=512
    if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){
        $releaseProfileLocal=Get-StreetAdvisoryReleaseProfile
        if($null -ne $releaseProfileLocal.PSObject.Properties['WebSourceHotHistoryLimit']){$limit=[int]$releaseProfileLocal.WebSourceHotHistoryLimit}
    }
    $override=0
    if([int]::TryParse([string]$env:STREET_ADVISORY_WEB_HISTORY_HOT_LIMIT,[ref]$override)){$limit=$override}
    return [Math]::Max(64,[Math]::Min(4096,$limit))
}

function Limit-StreetWebSourceHotHistory {
    param([Parameter(Mandatory=$true)]$History,[int]$Limit=0)
    if($Limit -le 0){$Limit=Get-StreetWebSourceHotHistoryLimit}

    $entries=New-Object 'System.Collections.Generic.List[object]'
    foreach($entry in [object[]]$History.entries){if($null -ne $entry){$entries.Add($entry)}}
    if($entries.Count -le $Limit){
        [object[]]$unchanged=$entries.ToArray()
        $History.entries=$unchanged
        return $false
    }

    $bounded=New-Object 'System.Collections.Generic.List[object]'
    $start=[Math]::Max(0,$entries.Count-$Limit)
    for($index=$start;$index -lt $entries.Count;$index++){$bounded.Add($entries[$index])}
    [object[]]$boundedArray=$bounded.ToArray()
    $History.entries=$boundedArray
    return $true
}

function Read-StreetWebRetirementIndexMeta {
    param([string]$HistoryPath='')
    $path=Get-StreetWebRetirementIndexMetaPath -HistoryPath $HistoryPath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{
        $meta=Read-StreetReliabilityJsonBounded -Path $path -MaximumBytes 1048576 -Description 'web retirement-index metadata'
    }catch{throw ('STATE_UNRECOVERABLE: retirement-index metadata is unreadable. '+$_.Exception.Message)}
    foreach($property in @('sequence','lastHash')){if($null -eq $meta.PSObject.Properties[$property]){throw ('STATE_UNRECOVERABLE: retirement-index metadata is missing '+$property+'.')}}
    return $meta
}

function Get-StreetWebRetirementMarkerRecords {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$HistoryPath,[ValidateRange(1,1000000)][int]$MaximumMarkers=250000)
    $root=Get-StreetWebRetirementIndexRoot -HistoryPath $HistoryPath
    if(-not(Test-Path -LiteralPath $root -PathType Container)){return [object[]]@()}
    [array]$files=Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction Stop|Where-Object{$_.Name -match '^[0-9a-fA-F]{64}\.json$'}|Sort-Object FullName
    if($files.Count -gt $MaximumMarkers){throw ('STATE_UNRECOVERABLE: retirement marker count '+[string]$files.Count+' exceeds bounded recovery limit '+[string]$MaximumMarkers+'.')}
    $records=New-Object 'System.Collections.Generic.List[object]'
    $sequenceSeen=@{};$canonicalSeen=@{}
    foreach($file in $files){
        try{$marker=Read-StreetReliabilityJsonBounded -Path $file.FullName -MaximumBytes 1048576 -Description 'web retirement index recovery marker'}catch{throw ('STATE_UNRECOVERABLE: retirement index marker is unreadable during recovery: '+$file.FullName+' | '+$_.Exception.Message)}
        if($null -eq $marker.PSObject.Properties['record'] -or $null -eq $marker.record){throw ('STATE_UNRECOVERABLE: retirement index marker is missing its durable record: '+$file.FullName)}
        $record=$marker.record;$canonical=[string]$record.canonicalUrl;$sequence=[int]$record.sequence
        if([string]::IsNullOrWhiteSpace($canonical) -or $sequence -le 0){throw ('STATE_UNRECOVERABLE: retirement index marker has invalid canonical URL/sequence: '+$file.FullName)}
        $expectedPath=[System.IO.Path]::GetFullPath((Get-StreetWebRetirementMarkerPath -HistoryPath $HistoryPath -CanonicalUrl $canonical))
        if([System.IO.Path]::GetFullPath($file.FullName) -cne $expectedPath){throw ('STATE_UNRECOVERABLE: retirement index marker path does not match its canonical URL hash: '+$file.FullName)}
        $calculated=Get-StreetWebRetirementLedgerRecordHash -Record $record
        if([string]$record.recordHash -cne $calculated -or [string]$marker.recordHash -cne $calculated){throw ('STATE_UNRECOVERABLE: retirement index marker record hash is invalid: '+$file.FullName)}
        if([string]$marker.canonicalUrl -cne $canonical){throw ('STATE_UNRECOVERABLE: retirement index marker canonical URL disagrees with its embedded record: '+$file.FullName)}
        if($sequenceSeen.ContainsKey($sequence)){throw ('STATE_UNRECOVERABLE: retirement index contains duplicate sequence '+[string]$sequence+'.')}
        if($canonicalSeen.ContainsKey($canonical)){throw ('STATE_UNRECOVERABLE: retirement index contains duplicate canonical URL '+$canonical+'.')}
        $sequenceSeen[$sequence]=$true;$canonicalSeen[$canonical]=$true;$records.Add($record)
    }
    [object[]]$recordArray=$records.ToArray()
    [object[]]$sorted=@($recordArray|Sort-Object {[int]$_.sequence})
    return $sorted
}

function Restore-StreetWebRetirementLedgerFromMarkers {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$HistoryPath)
    [object[]]$records=Get-StreetWebRetirementMarkerRecords -HistoryPath $HistoryPath
    if($records.Count -eq 0){throw 'RETIREMENT_LEDGER_LOSS: durable retirement evidence exists but no complete marker chain is available for recovery.'}
    $verified=Verify-StreetWebRetirementLedger -Records $records
    if([int]$verified.LastSequence -ne $records.Count){throw 'RETIREMENT_LEDGER_LOSS: retirement markers do not form a complete marker chain from sequence 1 through N.'}
    $ledgerPath=Get-StreetWebRetirementLedgerPath -HistoryPath $HistoryPath
    $parent=Split-Path -Parent $ledgerPath
    if(-not[string]::IsNullOrWhiteSpace($parent)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    $temp=$ledgerPath+'.rebuild-'+[Guid]::NewGuid().ToString('N')
    $quarantine='';$stream=$null
    try{
        $stream=New-Object System.IO.FileStream($temp,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::None,65536,[System.IO.FileOptions]::WriteThrough)
        $utf8=New-Object System.Text.UTF8Encoding($false)
        foreach($record in [object[]]$records){
            $line=($record|ConvertTo-Json -Depth 8 -Compress)+[Environment]::NewLine
            $bytes=$utf8.GetBytes($line);$stream.Write($bytes,0,$bytes.Length)
        }
        $stream.Flush($true);$stream.Dispose();$stream=$null
        if(Test-Path -LiteralPath $ledgerPath -PathType Leaf){
            $quarantine=$ledgerPath+'.loss-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            [System.IO.File]::Move($ledgerPath,$quarantine)
        }
        try{[System.IO.File]::Move($temp,$ledgerPath)}catch{
            if(-not[string]::IsNullOrWhiteSpace($quarantine) -and (Test-Path -LiteralPath $quarantine -PathType Leaf) -and -not(Test-Path -LiteralPath $ledgerPath -PathType Leaf)){[System.IO.File]::Move($quarantine,$ledgerPath)}
            throw
        }
        return [pscustomobject]@{Recovered=$true;Count=$records.Count;LastSequence=[int]$verified.LastSequence;LastHash=[string]$verified.LastHash;QuarantinePath=$quarantine;LedgerPath=$ledgerPath}
    }finally{
        if($null -ne $stream){$stream.Dispose()}
        if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
    }
}

function Get-StreetWebRetirementStatusSnapshot {
    [CmdletBinding()]
    param([string]$HistoryPath='')
    $ledgerPath=Get-StreetWebRetirementLedgerPath -HistoryPath $HistoryPath
    $head=$null;$meta=$null;$headError='';$metaError=''
    try{$head=Read-StreetWebRetirementLedgerHead -HistoryPath $HistoryPath}catch{$headError=[string]$_.Exception.Message}
    try{$meta=Read-StreetWebRetirementIndexMeta -HistoryPath $HistoryPath}catch{$metaError=[string]$_.Exception.Message}
    $length=if(Test-Path -LiteralPath $ledgerPath -PathType Leaf){[int64](Get-Item -LiteralPath $ledgerPath -Force).Length}else{[int64]0}
    $headSequence=if($null -ne $head){[int]$head.sequence}else{0};$metaSequence=if($null -ne $meta){[int]$meta.sequence}else{0}
    $sequence=[Math]::Max($headSequence,$metaSequence)
    $state='CONSISTENT'
    if(-not[string]::IsNullOrWhiteSpace($headError) -or -not[string]::IsNullOrWhiteSpace($metaError)){$state='INCONSISTENT'}
    elseif($headSequence -ne $metaSequence){$state='INCONSISTENT'}
    elseif($null -ne $head -and [int64]$head.byteOffset -ne $length){$state='INCONSISTENT'}
    elseif($sequence -gt 0 -and $length -le 0){$state='LEDGER_MISSING'}
    return [pscustomobject]@{State=$state;Sequence=$sequence;Head=$head;Meta=$meta;LedgerPath=$ledgerPath;LedgerBytes=$length;HeadError=$headError;MetaError=$metaError}
}

function Initialize-StreetWebRetirementIndex {
    param([Parameter(Mandatory=$true)][string]$HistoryPath)
    $mutex=$null;$held=$false
    $mutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetWebSourceHistoryMutexName -HistoryPath $HistoryPath)
    try{
        try{$held=$mutex.WaitOne([TimeSpan]::FromSeconds(30))}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw 'Timed out waiting to reconcile the permanent web-retirement store.'}

        $ledgerPath=Get-StreetWebRetirementLedgerPath -HistoryPath $HistoryPath
        if(Test-Path -LiteralPath $ledgerPath -PathType Leaf){[void](Repair-StreetWebRetirementLedgerPartialTail -Path $ledgerPath)}
        $length=if(Test-Path -LiteralPath $ledgerPath -PathType Leaf){[int64](Get-Item -LiteralPath $ledgerPath -Force).Length}else{[int64]0}
        $head=$null;$meta=$null;$headReadFailed=$false;$metaReadFailed=$false
        try{$head=Read-StreetWebRetirementLedgerHead -HistoryPath $HistoryPath}catch{$headReadFailed=$true}
        try{$meta=Read-StreetWebRetirementIndexMeta -HistoryPath $HistoryPath}catch{$metaReadFailed=$true}
        $headPath=Get-StreetWebRetirementLedgerHeadPath -HistoryPath $HistoryPath;$metaPath=Get-StreetWebRetirementIndexMetaPath -HistoryPath $HistoryPath
        $indexRoot=Get-StreetWebRetirementIndexRoot -HistoryPath $HistoryPath
        $markerEvidence=$false
        if(Test-Path -LiteralPath $indexRoot -PathType Container){$markerEvidence=($null -ne (Get-ChildItem -LiteralPath $indexRoot -File -Recurse -Force -ErrorAction SilentlyContinue|Where-Object{$_.Name -match '^[0-9a-fA-F]{64}\.json$'}|Select-Object -First 1))}
        $claimedSequence=0
        if($null -ne $head){$claimedSequence=[Math]::Max($claimedSequence,[int]$head.sequence)}
        if($null -ne $meta){$claimedSequence=[Math]::Max($claimedSequence,[int]$meta.sequence)}
        $durableEvidenceExists=($claimedSequence -gt 0 -or $markerEvidence -or $headReadFailed -or $metaReadFailed)

        if($length -le 0 -and $durableEvidenceExists){
            [void](Restore-StreetWebRetirementLedgerFromMarkers -HistoryPath $HistoryPath)
            $length=[int64](Get-Item -LiteralPath $ledgerPath -Force).Length
        }

        if($null -ne $head -and [int64]$head.byteOffset -eq $length -and $null -ne $meta -and [int]$meta.sequence -eq [int]$head.sequence -and [string]$meta.lastHash -ceq [string]$head.lastHash){return $head}

        $rebuildIndex={param($record) [void](Write-StreetWebRetirementMarker -HistoryPath $HistoryPath -Record $record)}
        $verified=$null
        try{$verified=Invoke-StreetWebRetirementLedgerScan -HistoryPath $HistoryPath -OnRecord $rebuildIndex}catch{
            if(-not $markerEvidence){throw}
            [void](Restore-StreetWebRetirementLedgerFromMarkers -HistoryPath $HistoryPath)
            $verified=Invoke-StreetWebRetirementLedgerScan -HistoryPath $HistoryPath -OnRecord $rebuildIndex
        }

        if([int]$verified.LastSequence -lt $claimedSequence){
            if(-not $markerEvidence){throw ('RETIREMENT_LEDGER_LOSS: verified retirement ledger sequence '+[string]$verified.LastSequence+' is behind durable claimed sequence '+[string]$claimedSequence+' and no complete marker chain is available.')}
            [void](Restore-StreetWebRetirementLedgerFromMarkers -HistoryPath $HistoryPath)
            $verified=Invoke-StreetWebRetirementLedgerScan -HistoryPath $HistoryPath -OnRecord $rebuildIndex
            if([int]$verified.LastSequence -lt $claimedSequence){throw ('RETIREMENT_LEDGER_LOSS: marker recovery did not restore durable claimed retirement sequence '+[string]$claimedSequence+'.')}
        }

        if($null -eq $head -and $null -eq $meta -and $markerEvidence){
            [object[]]$markerRecords=Get-StreetWebRetirementMarkerRecords -HistoryPath $HistoryPath
            if($markerRecords.Count -gt [int]$verified.LastSequence){
                [void](Restore-StreetWebRetirementLedgerFromMarkers -HistoryPath $HistoryPath)
                $verified=Invoke-StreetWebRetirementLedgerScan -HistoryPath $HistoryPath -OnRecord $rebuildIndex
            }
        }

        $length=if(Test-Path -LiteralPath $ledgerPath -PathType Leaf){[int64](Get-Item -LiteralPath $ledgerPath -Force).Length}else{[int64]0}
        $nextHead=[pscustomobject]@{schemaVersion=1;sequence=[int]$verified.LastSequence;lastHash=[string]$verified.LastHash;byteOffset=$length;verifiedAt=[datetime]::UtcNow.ToString('o')}
        Write-StreetWebRetirementIndexMeta -HistoryPath $HistoryPath -Head $nextHead
        Write-StreetWebRetirementLedgerHead -HistoryPath $HistoryPath -Head $nextHead
        return $nextHead
    }finally{
        if($null -ne $mutex){if($held){try{$mutex.ReleaseMutex()}catch{Write-Warning ('Failed to release retirement reconciliation mutex: '+$_.Exception.Message)}};$mutex.Dispose()}
    }
}

function Get-StreetWebRetirementLedgerRecordHash {
    param($Record)
    $canonical=@([string]$Record.sequence,[string]$Record.previousHash,[string]$Record.canonicalUrl,[string]$Record.sourceUrl,[string]$Record.host,[string]$Record.runId,[string]$Record.outcome,[string]$Record.questionHash,[string]$Record.timestampUtc) -join '|'
    return Get-StreetSha256Text -Text $canonical
}

function Verify-StreetWebRetirementLedger {
    param([AllowEmptyCollection()][object[]]$Records=@())
    $expected=1;$previous=''
    foreach($record in @($Records)){
        if([int]$record.sequence -ne $expected){throw ('STATE_UNRECOVERABLE: retirement-ledger sequence mismatch at '+[string]$expected+'.')}
        if([string]$record.previousHash -cne $previous){throw ('STATE_UNRECOVERABLE: retirement-ledger previousHash mismatch at '+[string]$expected+'.')}
        $calculated=Get-StreetWebRetirementLedgerRecordHash -Record $record
        if([string]$record.recordHash -cne $calculated){throw ('STATE_UNRECOVERABLE: retirement-ledger recordHash mismatch at '+[string]$expected+'.')}
        $previous=$calculated;$expected++
    }
    return [pscustomobject]@{Valid=$true;Count=@($Records).Count;LastHash=$previous;LastSequence=($expected-1)}
}

function Repair-StreetWebRetirementLedgerPartialTail {
    param([Parameter(Mandatory=$true)][string]$Path,[int]$MaximumTailBytes=1048576)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return [pscustomobject]@{Changed=$false;QuarantinePath=''}}
    $stream=$null
    try{
        $stream=New-Object System.IO.FileStream($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::ReadWrite,[System.IO.FileShare]::Read,4096,[System.IO.FileOptions]::WriteThrough)
        if($stream.Length -eq 0){return [pscustomobject]@{Changed=$false;QuarantinePath=''}}
        [void]$stream.Seek(-1,[System.IO.SeekOrigin]::End)
        if($stream.ReadByte() -eq 10){return [pscustomobject]@{Changed=$false;QuarantinePath=''}}
        $readLength=[int][Math]::Min([int64]$MaximumTailBytes,$stream.Length)
        $startOffset=$stream.Length-$readLength
        [void]$stream.Seek($startOffset,[System.IO.SeekOrigin]::Begin)
        $bytes=New-Object byte[] $readLength
        $actual=0
        while($actual -lt $readLength){$chunk=$stream.Read($bytes,$actual,$readLength-$actual);if($chunk -le 0){break};$actual+=$chunk}
        $lastLf=-1
        for($i=$actual-1;$i -ge 0;$i--){if($bytes[$i] -eq 10){$lastLf=$i;break}}
        if($lastLf -lt 0 -and $startOffset -gt 0){throw ('STATE_UNRECOVERABLE: retirement-ledger partial final record exceeds '+[string]$MaximumTailBytes+' bytes; refusing unbounded recovery read.')}
        $tailIndex=$lastLf+1;$tailLength=$actual-$tailIndex
        if($tailLength -le 0){return [pscustomobject]@{Changed=$false;QuarantinePath=''}}
        $tail=[System.Text.Encoding]::UTF8.GetString($bytes,$tailIndex,$tailLength)
        try{
            $parsed=$tail|ConvertFrom-Json -ErrorAction Stop
            if($null -ne $parsed){throw 'STATE_UNRECOVERABLE: retirement-ledger final record is parseable but lacks a newline terminator; refusing to discard a potentially complete/tampered record.'}
        }catch{
            if([string]$_.Exception.Message -match '^STATE_UNRECOVERABLE:'){throw}
        }
        $quarantine=$Path+'.PARTIAL_FINAL_RECORD-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,8)
        [System.IO.File]::WriteAllBytes($quarantine,[System.Text.Encoding]::UTF8.GetBytes($tail))
        $truncateAt=$startOffset+$tailIndex
        $stream.SetLength($truncateAt);$stream.Flush($true)
        return [pscustomobject]@{Changed=$true;QuarantinePath=$quarantine}
    }finally{
        if($null -ne $stream){$stream.Dispose()}
    }
}

function Invoke-StreetWebRetirementLedgerScan {
    [CmdletBinding()]
    param(
        [string]$HistoryPath='',
        [scriptblock]$OnRecord=$null,
        [ValidateRange(4096,16777216)][int]$MaximumRecordCharacters=1048576
    )

    $path=Get-StreetWebRetirementLedgerPath -HistoryPath $HistoryPath
    [void](Repair-StreetWebRetirementLedgerPartialTail -Path $path)
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){
        return [pscustomobject]@{Valid=$true;Count=0;LastHash='';LastSequence=0;ByteLength=[int64]0}
    }

    $stream=$null;$reader=$null
    $expectedSequence=1;$previousHash='';$recordCount=0;$lineNumber=0
    try{
        $stream=New-Object System.IO.FileStream($path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,[System.IO.FileShare]::ReadWrite,65536,[System.IO.FileOptions]::SequentialScan)
        $reader=New-Object System.IO.StreamReader($stream,[System.Text.Encoding]::UTF8,$true,65536,$false)
        while($null -ne ($line=$reader.ReadLine())){
            $lineNumber++
            if([string]::IsNullOrWhiteSpace($line)){continue}
            if($line.Length -gt $MaximumRecordCharacters){throw ('STATE_UNRECOVERABLE: retirement-ledger record at line '+[string]$lineNumber+' exceeds the bounded record limit.')}
            try{$record=$line|ConvertFrom-Json -ErrorAction Stop}catch{throw ('STATE_UNRECOVERABLE: retirement-ledger JSON is invalid at line '+[string]$lineNumber+'. '+$_.Exception.Message)}
            if([int]$record.sequence -ne $expectedSequence){throw ('STATE_UNRECOVERABLE: retirement-ledger sequence mismatch at '+[string]$expectedSequence+'.')}
            if([string]$record.previousHash -cne $previousHash){throw ('STATE_UNRECOVERABLE: retirement-ledger previousHash mismatch at '+[string]$expectedSequence+'.')}
            $calculated=Get-StreetWebRetirementLedgerRecordHash -Record $record
            if([string]$record.recordHash -cne $calculated){throw ('STATE_UNRECOVERABLE: retirement-ledger recordHash mismatch at '+[string]$expectedSequence+'.')}
            if($null -ne $OnRecord){[void](& $OnRecord $record)}
            $previousHash=$calculated;$expectedSequence++;$recordCount++
        }
        return [pscustomobject]@{Valid=$true;Count=$recordCount;LastHash=$previousHash;LastSequence=($expectedSequence-1);ByteLength=[int64]$stream.Length}
    }finally{
        if($null -ne $reader){$reader.Dispose();$reader=$null;$stream=$null}
        if($null -ne $stream){$stream.Dispose()}
    }
}

function Read-StreetWebRetirementLedger {
    param([string]$HistoryPath='')
    $records=New-Object 'System.Collections.Generic.List[object]'
    $capture={param($record) $records.Add($record)}
    [void](Invoke-StreetWebRetirementLedgerScan -HistoryPath $HistoryPath -OnRecord $capture)
    [object[]]$recordArray=$records.ToArray()
    return $recordArray
}

function Add-StreetWebRetirementLedgerDurableLine {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Line)
    $parent=Split-Path -Parent $Path
    if(-not [string]::IsNullOrWhiteSpace($parent)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    [void](Repair-StreetWebRetirementLedgerPartialTail -Path $Path)
    $utf8=New-Object System.Text.UTF8Encoding($false)
    $bytes=$utf8.GetBytes($Line.TrimEnd("`r","`n")+[Environment]::NewLine)
    $stream=New-Object System.IO.FileStream($Path,[System.IO.FileMode]::Append,[System.IO.FileAccess]::Write,[System.IO.FileShare]::Read,4096,[System.IO.FileOptions]::WriteThrough)
    try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
}

function Append-StreetWebRetirementLedgerRecord {
    param([Parameter(Mandatory=$true)][string]$HistoryPath,[Parameter(Mandatory=$true)][string]$CanonicalUrl,[string]$SourceUrl='',[string]$HostName='',[string]$RunId='',[string]$Outcome='report-completed',[string]$ResearchQuestion='')
    $ledgerPath=Get-StreetWebRetirementLedgerPath -HistoryPath $HistoryPath
    $head=Initialize-StreetWebRetirementIndex -HistoryPath $HistoryPath
    $head=Read-StreetWebRetirementLedgerHead -HistoryPath $HistoryPath
    $existing=Test-StreetWebRetirementIndexed -HistoryPath $HistoryPath -CanonicalUrl $CanonicalUrl -Head $head
    if($null -ne $existing){
        $existingRecord=$existing.record
        if([string]$existingRecord.runId -ceq $RunId -and [string]$existingRecord.outcome -ceq $Outcome){return $existingRecord}
        throw ('Strict URL-once retirement index rejected an already-retired URL: '+$CanonicalUrl+' | prior run='+[string]$existingRecord.runId+' | attempted run='+$RunId)
    }
    $sequence=[int]$head.sequence+1
    $previous=[string]$head.lastHash
    $record=[pscustomobject]@{schemaVersion=1;sequence=$sequence;previousHash=$previous;canonicalUrl=$CanonicalUrl;sourceUrl=$SourceUrl;host=$HostName;runId=$RunId;outcome=$Outcome;questionHash=(Get-StreetSha256Text -Text $ResearchQuestion);timestampUtc=[datetime]::UtcNow.ToString('o');recordHash=''}
    $record.recordHash=Get-StreetWebRetirementLedgerRecordHash -Record $record
    if([string]$record.previousHash -cne [string]$head.lastHash){throw 'STATE_UNRECOVERABLE: retirement-ledger head changed during append.'}
    Add-StreetWebRetirementLedgerDurableLine -Path $ledgerPath -Line ($record|ConvertTo-Json -Depth 8 -Compress)
    $length=[int64](Get-Item -LiteralPath $ledgerPath -Force).Length
    $nextHead=[pscustomobject]@{schemaVersion=1;sequence=$sequence;lastHash=[string]$record.recordHash;byteOffset=$length;verifiedAt=[datetime]::UtcNow.ToString('o')}
    # Ordering is deliberate: any crash before the head commit leaves byteOffset
    # stale, forcing a complete verified rebuild on the next operation.
    [void](Write-StreetWebRetirementMarker -HistoryPath $HistoryPath -Record $record)
    Write-StreetWebRetirementIndexMeta -HistoryPath $HistoryPath -Head $nextHead
    Write-StreetWebRetirementLedgerHead -HistoryPath $HistoryPath -Head $nextHead
    $readBack=Read-StreetWebRetirementLedgerHead -HistoryPath $HistoryPath
    if([int]$readBack.sequence -ne $sequence -or [string]$readBack.lastHash -cne [string]$record.recordHash -or [int64]$readBack.byteOffset -ne $length){throw 'STATE_UNRECOVERABLE: retirement-ledger head commit did not verify.'}
    return $record
}

function Reconcile-StreetWebHistoryFromRetirementLedger {
    param([Parameter(Mandatory=$true)]$History,[AllowEmptyCollection()][object[]]$LedgerRecords=@())
    if($null -eq $History.PSObject.Properties['generation']){$History|Add-Member -NotePropertyName generation -NotePropertyValue 0 -Force}
    if($null -eq $History.PSObject.Properties['ledgerSequence']){$History|Add-Member -NotePropertyName ledgerSequence -NotePropertyValue 0 -Force}
    if($null -eq $History.PSObject.Properties['entries']){$History|Add-Member -NotePropertyName entries -NotePropertyValue @() -Force}
    $map=Get-StreetWebSourceHistoryMap -History $History;$changed=$false
    foreach($record in @($LedgerRecords)){
        if([int]$record.sequence -le [int]$History.ledgerSequence){continue}
        $canonical=[string]$record.canonicalUrl
        if($map.ContainsKey($canonical)){
            $entry=$map[$canonical]
            $entry.lastUrl=[string]$record.sourceUrl;$entry.host=[string]$record.host;$entry.lastSeenAt=[string]$record.timestampUtc;$entry.lastRunId=[string]$record.runId;$entry.lastOutcome=[string]$record.outcome
        }else{
            $entry=[pscustomobject]@{canonicalUrl=$canonical;lastUrl=[string]$record.sourceUrl;host=[string]$record.host;firstSeenAt=[string]$record.timestampUtc;lastSeenAt=[string]$record.timestampUtc;useCount=1;lastQuestion='';lastRunId=[string]$record.runId;lastOutcome=[string]$record.outcome;lastAcquisition='retirement-ledger-replay'}
            $History.entries=@($History.entries)+@($entry);$map[$canonical]=$entry
        }
        $History.ledgerSequence=[int]$record.sequence;$changed=$true
    }
    if($changed){$History.generation=[int]$History.generation+1;$History.updatedAt=[datetime]::UtcNow.ToString('o')}
    return [pscustomobject]@{History=$History;Changed=$changed;ledgerSequence=[int]$History.ledgerSequence}
}

function Read-StreetWebSourceHistory {
    param([string]$Path='')
    if([string]::IsNullOrWhiteSpace($Path)){$Path=Get-StreetWebSourceHistoryPath}
    $backup=$Path+'.bak';$changed=$false

    if(-not(Test-Path -LiteralPath $Path -PathType Leaf) -and -not(Test-Path -LiteralPath $backup -PathType Leaf)){
        $value=[pscustomobject]@{schemaVersion=5;generation=0;ledgerSequence=0;updatedAt='';entries=@()}
        $changed=$true
    }else{
        $validator={
            param($candidate)
            if($null -eq $candidate){return $false}
            if($null -ne $candidate.PSObject.Properties['schemaVersion'] -and [int]$candidate.schemaVersion -gt 5){throw ('STATE_UNSUPPORTED_SCHEMA: Web source history schema '+[string]$candidate.schemaVersion+' is newer than this release supports (5).')}
            return $true
        }
        $recovered=Read-StreetRecoverableJson -Path $Path -BackupPath $backup -Validator $validator -Description 'Web source history'
        $value=$recovered.Value
    }

    if($null -eq $value.PSObject.Properties['entries']){$value|Add-Member -NotePropertyName entries -NotePropertyValue @() -Force;$changed=$true}
    if($null -eq $value.PSObject.Properties['generation']){$value|Add-Member -NotePropertyName generation -NotePropertyValue 0 -Force;$changed=$true}
    if($null -eq $value.PSObject.Properties['ledgerSequence']){$value|Add-Member -NotePropertyName ledgerSequence -NotePropertyValue 0 -Force;$changed=$true}

    $head=Initialize-StreetWebRetirementIndex -HistoryPath $Path
    if([int]$value.ledgerSequence -gt [int]$head.sequence){throw 'STATE_UNRECOVERABLE: web history references a retirement-ledger sequence newer than the verified ledger head.'}
    if([int]$value.ledgerSequence -ne [int]$head.sequence){$value.ledgerSequence=[int]$head.sequence;$changed=$true}
    if(Limit-StreetWebSourceHotHistory -History $value){$changed=$true}
    if([int]$value.schemaVersion -ne 5){$value.schemaVersion=5;$changed=$true}

    if($changed){
        $value.generation=[int]$value.generation+1
        $value.updatedAt=[datetime]::UtcNow.ToString('o')
        Write-StreetJsonAtomic -Path $Path -Object $value -Depth 12 -BackupPath $backup -Durable
    }
    return $value
}

function Get-StreetWebSourceHistoryMap {
    param($History)
    $map = @{}
    if ($null -eq $History) { return $map }
    foreach ($entry in @($History.entries)) {
        $key = [string]$entry.canonicalUrl
        if (-not [string]::IsNullOrWhiteSpace($key)) { $map[$key] = $entry }
    }
    return $map
}

function Get-StreetWebCompletedUrlReuseCooldownDays {
    $days=30
    if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){
        $rp=Get-StreetAdvisoryReleaseProfile
        if($null -ne $rp.PSObject.Properties['WebCompletedUrlReuseCooldownDays']){$days=[int]$rp.WebCompletedUrlReuseCooldownDays}
    }
    return [Math]::Max(1,[Math]::Min(3650,$days))
}

function Test-StreetWebHistoryEntryCompleted {
    param($Entry)
    if($null -eq $Entry){return $false}
    if($null -eq $Entry.PSObject.Properties['lastOutcome']){return $true}
    $outcome=([string]$Entry.lastOutcome).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($outcome)){return $true}
    return ($outcome -in @('report-completed','historical-success-import'))
}

function Test-StreetWebTimestampWithinReuseCooldown {
    param([AllowEmptyString()][string]$TimestampUtc)
    if([string]::IsNullOrWhiteSpace($TimestampUtc)){return $true}
    $stamp=[datetime]::MinValue
    try{$stamp=[datetime]::Parse($TimestampUtc).ToUniversalTime()}catch{return $true}
    $age=[datetime]::UtcNow-$stamp
    if($age.TotalSeconds -lt 0){return $true}
    return ($age.TotalDays -lt (Get-StreetWebCompletedUrlReuseCooldownDays))
}

function Test-StreetWebRetirementMarkerBlocksReuse {
    param($Marker)
    if($null -eq $Marker){return $false}
    if($null -eq $Marker.PSObject.Properties['record'] -or $null -eq $Marker.record){return $true}
    $record=$Marker.record
    $outcome=if($null -ne $record.PSObject.Properties['outcome']){([string]$record.outcome).Trim().ToLowerInvariant()}else{''}
    if($outcome -notin @('report-completed','historical-success-import')){return $true}
    $stamp=if($null -ne $record.PSObject.Properties['timestampUtc']){[string]$record.timestampUtc}else{''}
    return (Test-StreetWebTimestampWithinReuseCooldown -TimestampUtc $stamp)
}

function Test-StreetWebHistoryEntryBlocksReuse {
    param($Entry)
    if(-not(Test-StreetWebHistoryEntryCompleted -Entry $Entry)){return $false}
    $canonical=[string]$Entry.canonicalUrl
    if([string]::IsNullOrWhiteSpace($canonical)){return $false}
    $stamp=if($null -ne $Entry.PSObject.Properties['lastSeenAt']){[string]$Entry.lastSeenAt}else{''}
    return (Test-StreetWebTimestampWithinReuseCooldown -TimestampUtc $stamp)
}

function Get-StreetWebSourceBlockMap {
    param($History)
    $map=@{}
    if ($null -eq $History) { return $map }
    foreach($entry in @($History.entries)){
        if(-not (Test-StreetWebHistoryEntryBlocksReuse -Entry $entry)){continue}
        $key=[string]$entry.canonicalUrl
        if(-not [string]::IsNullOrWhiteSpace($key)){$map[$key]=$entry}
    }
    return $map
}

function Test-StreetWebSourcePreviouslyUsed {
    param(
        [Parameter(Mandatory=$true)]$History,
        [Parameter(Mandatory=$true)][string]$Url,
        [string]$HistoryPath=''
    )
    $key=ConvertTo-StreetCanonicalWebUrl -Url $Url
    if([string]::IsNullOrWhiteSpace($key)){return $false}
    $map=Get-StreetWebSourceBlockMap -History $History
    if($map.ContainsKey($key)){return $true}
    if([string]::IsNullOrWhiteSpace($HistoryPath)){return $false}
    $head=Initialize-StreetWebRetirementIndex -HistoryPath $HistoryPath
    $marker=Test-StreetWebRetirementIndexed -HistoryPath $HistoryPath -CanonicalUrl $key -Head $head
    return (Test-StreetWebRetirementMarkerBlocksReuse -Marker $marker)
}

function Get-StreetWebSourceHistoryMutexName {
    param([Parameter(Mandatory=$true)][string]$HistoryPath)
    $fullPath=[System.IO.Path]::GetFullPath($HistoryPath).ToLowerInvariant()
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$digest=$sha.ComputeHash((New-Object System.Text.UTF8Encoding($false)).GetBytes($fullPath))}finally{$sha.Dispose()}
    $prefix=if($env:OS -eq 'Windows_NT'){'Local\StreetAdvisoryWebHistory_'}else{'StreetAdvisoryWebHistory_'}
    return ($prefix+([System.BitConverter]::ToString($digest)).Replace('-','').Substring(0,24))
}

function Sync-StreetWebRetirementLedgerFromHotHistory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$HistoryPath,
        $History=$null,
        [switch]$SkipMutex
    )

    if($null -eq $History){$History=Read-StreetWebSourceHistory -Path $HistoryPath}
    $mutex=$null;$held=$false
    if(-not $SkipMutex){
        $mutex=New-Object System.Threading.Mutex -ArgumentList $false,(Get-StreetWebSourceHistoryMutexName -HistoryPath $HistoryPath)
        try{$held=$mutex.WaitOne([TimeSpan]::FromSeconds(15))}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){$mutex.Dispose();throw 'Timed out waiting to reconcile legacy completed web-source history into the retirement ledger.'}
    }

    try{
        $head=Initialize-StreetWebRetirementIndex -HistoryPath $HistoryPath
        $migrated=0
        foreach($entry in [object[]]$History.entries){
            if(-not(Test-StreetWebHistoryEntryCompleted -Entry $entry)){continue}
            $canonical=ConvertTo-StreetCanonicalWebUrl -Url ([string]$entry.canonicalUrl)
            if([string]::IsNullOrWhiteSpace($canonical)){continue}
            $existing=Test-StreetWebRetirementIndexed -HistoryPath $HistoryPath -CanonicalUrl $canonical -Head $head
            if($null -ne $existing){continue}

            $sourceUrl=if($null -ne $entry.PSObject.Properties['lastUrl'] -and -not[string]::IsNullOrWhiteSpace([string]$entry.lastUrl)){[string]$entry.lastUrl}else{$canonical}
            $hostName=''
            if($null -ne $entry.PSObject.Properties['host']){$hostName=[string]$entry.host}
            if([string]::IsNullOrWhiteSpace($hostName)){try{$hostName=([System.Uri]$sourceUrl).DnsSafeHost.ToLowerInvariant()}catch{$hostName=''}}
            $runId=if($null -ne $entry.PSObject.Properties['lastRunId'] -and -not[string]::IsNullOrWhiteSpace([string]$entry.lastRunId)){[string]$entry.lastRunId}else{'legacy-hot-history-v24.8-r3'}
            $outcome=if($null -ne $entry.PSObject.Properties['lastOutcome']){([string]$entry.lastOutcome).Trim().ToLowerInvariant()}else{''}
            if($outcome -notin @('report-completed','historical-success-import')){$outcome='historical-success-import'}
            $question=if($null -ne $entry.PSObject.Properties['lastQuestion']){[string]$entry.lastQuestion}else{'Legacy completed web-source history migration'}

            [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $HistoryPath -CanonicalUrl $canonical -SourceUrl $sourceUrl -HostName $hostName -RunId $runId -Outcome $outcome -ResearchQuestion $question)
            $head=Read-StreetWebRetirementLedgerHead -HistoryPath $HistoryPath
            if($null -eq $head){throw 'STATE_UNRECOVERABLE: retirement-ledger head disappeared during legacy hot-history reconciliation.'}
            $migrated++
        }

        $targetSequence=[int]$head.sequence
        $needsWrite=($migrated -gt 0 -or $null -eq $History.PSObject.Properties['ledgerSequence'] -or [int]$History.ledgerSequence -ne $targetSequence)
        if($needsWrite){
            if($null -eq $History.PSObject.Properties['generation']){$History|Add-Member -NotePropertyName generation -NotePropertyValue 0 -Force}
            if($null -eq $History.PSObject.Properties['ledgerSequence']){$History|Add-Member -NotePropertyName ledgerSequence -NotePropertyValue 0 -Force}
            $History.ledgerSequence=$targetSequence
            [void](Limit-StreetWebSourceHotHistory -History $History)
            $History.schemaVersion=5
            $History.generation=[int]$History.generation+1
            $History.updatedAt=[datetime]::UtcNow.ToString('o')
            Write-StreetJsonAtomic -Path $HistoryPath -Object $History -Depth 12 -BackupPath ($HistoryPath+'.bak') -Durable
        }

        return [pscustomobject]@{History=$History;Migrated=$migrated;LedgerSequence=$targetSequence}
    }finally{
        if(-not $SkipMutex -and $null -ne $mutex){
            if($held){try{$mutex.ReleaseMutex()}catch{Write-Warning ('Failed to release web-history reconciliation mutex cleanly: '+$_.Exception.Message)}}
            $mutex.Dispose()
        }
    }
}

function Register-StreetWebSourceUse {
    param(
        [Parameter(Mandatory=$true)][string]$HistoryPath,
        [Parameter(Mandatory=$true)][AllowEmptyCollection()][object[]]$Sources,
        [Parameter(Mandatory=$true)][string]$ResearchQuestion,
        [Parameter(Mandatory=$true)][string]$RunId,
        [string]$Outcome='selected'
    )

    $mutexName=Get-StreetWebSourceHistoryMutexName -HistoryPath $HistoryPath
    $mutex=New-Object System.Threading.Mutex -ArgumentList $false,$mutexName
    $held=$false

    try{
        try{$held=$mutex.WaitOne([TimeSpan]::FromSeconds(15))}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw 'Timed out waiting to update shared Street web-source history. No history entry was changed.'}

        $history=Read-StreetWebSourceHistory -Path $HistoryPath
        $sync=Sync-StreetWebRetirementLedgerFromHotHistory -HistoryPath $HistoryPath -History $history -SkipMutex
        $history=$sync.History
        $map=Get-StreetWebSourceHistoryMap -History $history
        $head=Initialize-StreetWebRetirementIndex -HistoryPath $HistoryPath
        $now=[datetime]::UtcNow.ToString('o')

        foreach($source in [object[]]$Sources){
            $url=[string]$source.Url
            if(-not(Test-StreetWebEvidenceUrlEligible -Url $url)){continue}
            $canonical=ConvertTo-StreetCanonicalWebUrl -Url $url
            if([string]::IsNullOrWhiteSpace($canonical)){continue}

            $retired=Test-StreetWebRetirementIndexed -HistoryPath $HistoryPath -CanonicalUrl $canonical -Head $head
            if($null -ne $retired -and (Test-StreetWebRetirementMarkerBlocksReuse -Marker $retired)){
                $prior=$retired.record
                $idempotent=([string]$prior.runId -ceq $RunId -and [string]$prior.outcome -ceq $Outcome)
                if($Outcome -eq 'historical-success-import' -or $idempotent){continue}
                throw ('Completed URL is still inside its reuse cooldown: '+$canonical+' | prior run='+[string]$prior.runId+' | attempted run='+$RunId)
            }

            try{$sourceHost=([System.Uri]$url).DnsSafeHost.ToLowerInvariant()}catch{$sourceHost=[string]$source.Host}
            if($map.ContainsKey($canonical)){
                $entry=$map[$canonical]
                $sameRun=($null -ne $entry.PSObject.Properties['lastRunId'] -and [string]$entry.lastRunId -eq $RunId)
                if(-not $sameRun -and (Test-StreetWebHistoryEntryBlocksReuse -Entry $entry) -and $Outcome -ne 'historical-success-import'){
                    throw ('Completed URL is still inside its reuse cooldown: '+$canonical+' | previous run='+[string]$entry.lastRunId+' | attempted run='+$RunId)
                }
                if(-not $sameRun){$entry.useCount=[int]$entry.useCount+1}
                $entry.lastSeenAt=$now;$entry.lastQuestion=$ResearchQuestion;$entry.lastRunId=$RunId;$entry.lastOutcome=$Outcome
                if($null -ne $source.PSObject.Properties['Acquisition']){$entry.lastAcquisition=[string]$source.Acquisition}
                if(-not [string]::IsNullOrWhiteSpace($url)){$entry.lastUrl=$url}
            }else{
                $entry=[pscustomobject]@{
                    canonicalUrl=$canonical;lastUrl=$url;host=$sourceHost;firstSeenAt=$now;lastSeenAt=$now;useCount=1
                    lastQuestion=$ResearchQuestion;lastRunId=$RunId;lastOutcome=$Outcome
                    lastAcquisition=$(if($null -ne $source.PSObject.Properties['Acquisition']){[string]$source.Acquisition}else{''})
                }
                $newEntries=New-Object 'System.Collections.Generic.List[object]'
                foreach($existingEntry in [object[]]$history.entries){$newEntries.Add($existingEntry)}
                $newEntries.Add($entry)
                [object[]]$newEntryArray=$newEntries.ToArray()
                $history.entries=$newEntryArray
                $map[$canonical]=$entry
            }
        }

        if($null -eq $history.PSObject.Properties['generation']){$history|Add-Member -NotePropertyName generation -NotePropertyValue 0 -Force}
        if($null -eq $history.PSObject.Properties['ledgerSequence']){$history|Add-Member -NotePropertyName ledgerSequence -NotePropertyValue 0 -Force}

        if($Outcome -in @('report-completed','historical-success-import')){
            foreach($source in [object[]]$Sources){
                $url=[string]$source.Url
                if(-not(Test-StreetWebEvidenceUrlEligible -Url $url)){continue}
                $canonical=ConvertTo-StreetCanonicalWebUrl -Url $url
                if([string]::IsNullOrWhiteSpace($canonical)){continue}
                try{$sourceHost=([System.Uri]$url).DnsSafeHost.ToLowerInvariant()}catch{$sourceHost=[string]$source.Host}
                $existingRetirement=Test-StreetWebRetirementIndexed -HistoryPath $HistoryPath -CanonicalUrl $canonical -Head $head
                if($null -eq $existingRetirement){
                    [void](Append-StreetWebRetirementLedgerRecord -HistoryPath $HistoryPath -CanonicalUrl $canonical -SourceUrl $url -HostName $sourceHost -RunId $RunId -Outcome $Outcome -ResearchQuestion $ResearchQuestion)
                    $head=Read-StreetWebRetirementLedgerHead -HistoryPath $HistoryPath
                    if($null -eq $head){throw 'STATE_UNRECOVERABLE: retirement-ledger head is missing after a completed source retirement.'}
                }
            }
        }

        $history.ledgerSequence=[int]$head.sequence
        [void](Limit-StreetWebSourceHotHistory -History $history)
        $history.schemaVersion=5
        $history.generation=[int]$history.generation+1
        $history.updatedAt=$now
        Write-StreetJsonAtomic -Path $HistoryPath -Object $history -Depth 12 -BackupPath ($HistoryPath+'.bak') -Durable
        return $history
    }finally{
        if($held){try{$mutex.ReleaseMutex()}catch{Write-Warning ('Failed to release web-history mutex cleanly: '+$_.Exception.Message)}}
        $mutex.Dispose()
    }
}

function Get-StreetWebSourceHistoryStatus {
    param([string]$Path='')
    if([string]::IsNullOrWhiteSpace($Path)){$Path=Get-StreetWebSourceHistoryPath}
    $history=$null;$historyError=''
    foreach($candidate in @($Path,($Path+'.bak'))){
        if(-not(Test-Path -LiteralPath $candidate -PathType Leaf)){continue}
        try{$history=Read-StreetReliabilityJsonBounded -Path $candidate -MaximumBytes 33554432 -Description 'web source history status';break}catch{$historyError=[string]$_.Exception.Message}
    }
    if($null -eq $history){$history=[pscustomobject]@{entries=@();updatedAt=''}}
    $entries=if($null -ne $history.PSObject.Properties['entries']){[object[]]$history.entries}else{[object[]]@()}
    $attemptOnly=@($entries|Where-Object{-not(Test-StreetWebHistoryEntryCompleted -Entry $_)})
    $reusableCompleted=@($entries|Where-Object{(Test-StreetWebHistoryEntryCompleted -Entry $_) -and -not(Test-StreetWebHistoryEntryBlocksReuse -Entry $_)})
    $hosts=@($entries|ForEach-Object{[string]$_.host}|Where-Object{$_}|Select-Object -Unique)
    $hotBlocked=@($entries|Where-Object{Test-StreetWebHistoryEntryBlocksReuse -Entry $_})
    $blockedHosts=@($hotBlocked|ForEach-Object{[string]$_.host}|Where-Object{$_}|Select-Object -Unique)
    $retirement=Get-StreetWebRetirementStatusSnapshot -HistoryPath $Path
    $headForLookup=[pscustomobject]@{sequence=[int]$retirement.Sequence}
    $unindexedHotBlocked=New-Object 'System.Collections.Generic.List[object]'
    foreach($entry in [object[]]$hotBlocked){
        $canonical=ConvertTo-StreetCanonicalWebUrl -Url ([string]$entry.canonicalUrl)
        if([string]::IsNullOrWhiteSpace($canonical)){continue}
        if($null -eq (Test-StreetWebRetirementIndexed -HistoryPath $Path -CanonicalUrl $canonical -Head $headForLookup)){$unindexedHotBlocked.Add($entry)}
    }
    $unindexedHotBlockedCount=[int]$unindexedHotBlocked.Count
    $blockedUrlCount=[int]$retirement.Sequence+$unindexedHotBlockedCount
    return [pscustomobject]@{
        Path=$Path
        UrlCount=($blockedUrlCount+$attemptOnly.Count)
        HotUrlCount=$entries.Count
        HotBlockedUrlCount=$hotBlocked.Count
        UnindexedHotBlockedCount=$unindexedHotBlockedCount
        HostCount=$hosts.Count
        BlockedUrlCount=$blockedUrlCount
        LedgerBlockedUrlCount=[int]$retirement.Sequence
        BlockedHostCount=$blockedHosts.Count
        AttemptOnlyUrlCount=$attemptOnly.Count
        ReusableCompletedUrlCount=$reusableCompleted.Count
        UpdatedAt=if($null -ne $history.PSObject.Properties['updatedAt']){[string]$history.updatedAt}else{''}
        RetirementState=[string]$retirement.State
        HistoryReadError=$historyError
    }
}

function Repair-StreetWebSourceHistoryQuality {
    param([Parameter(Mandatory=$true)][string]$HistoryPath)
    $history=Read-StreetWebSourceHistory -Path $HistoryPath
    $before=([object[]]$history.entries).Count
    $kept=New-Object 'System.Collections.Generic.List[object]'
    foreach($entry in [object[]]$history.entries){
        $url=if($null -ne $entry.PSObject.Properties['lastUrl'] -and -not[string]::IsNullOrWhiteSpace([string]$entry.lastUrl)){[string]$entry.lastUrl}else{[string]$entry.canonicalUrl}
        if(Test-StreetWebEvidenceUrlEligible -Url $url){$kept.Add($entry)}
    }
    [object[]]$keptArray=$kept.ToArray()
    $history.entries=$keptArray
    [void](Limit-StreetWebSourceHotHistory -History $history)
    $history.schemaVersion=5;$history.updatedAt=[datetime]::UtcNow.ToString('o')
    $after=([object[]]$history.entries).Count
    if($before -ne $after -or -not(Test-Path -LiteralPath $HistoryPath -PathType Leaf)){
        Write-StreetJsonAtomic -Path $HistoryPath -Object $history -Depth 12 -BackupPath ($HistoryPath+'.bak') -Durable
    }
    return [pscustomobject]@{Removed=($before-$after);History=$history}
}

function Initialize-StreetWebSourceHistoryFromArtifacts {
    param(
        [Parameter(Mandatory=$true)][string]$HistoryPath,
        [Parameter(Mandatory=$true)][string]$WebResearchRoot
    )
    $historyFileExists=Test-Path -LiteralPath $HistoryPath -PathType Leaf
    $history = Read-StreetWebSourceHistory -Path $HistoryPath
    $priorSchema=[int]$history.schemaVersion
    $legacyRebuildDiscarded=0
    if($priorSchema -lt 4){
        # v3 and earlier could contain arbitrary URLs scraped from fetched page bodies.
        # Rebuild from controller-authored evidence lines in successful preserved runs
        # instead of carrying technically-valid but unrelated legacy URLs forward.
        $legacyRebuildDiscarded=@($history.entries).Count
        $history=[pscustomobject]@{schemaVersion=5;updatedAt=(Get-Date).ToString('o');entries=@()}
        $history|Add-Member -NotePropertyName generation -NotePropertyValue 0 -Force;$history|Add-Member -NotePropertyName ledgerSequence -NotePropertyValue 0 -Force
        Write-StreetJsonAtomic -Path $HistoryPath -Object $history -Depth 12 -BackupPath ($HistoryPath+'.bak') -Durable
    }
    $quality=Repair-StreetWebSourceHistoryQuality -HistoryPath $HistoryPath
    $history=$quality.History
    $needsCompletedOnlyMigration=(-not $historyFileExists -or $priorSchema -lt 4)
    if(-not $needsCompletedOnlyMigration){
        $hotSync=Sync-StreetWebRetirementLedgerFromHotHistory -HistoryPath $HistoryPath -History $history
        $history=$hotSync.History
        return [pscustomobject]@{Imported=0;Removed=[int]$quality.Removed;RebuiltLegacyCount=0;MigratedHotRetirements=[int]$hotSync.Migrated;History=$history}
    }
    if (-not (Test-Path -LiteralPath $WebResearchRoot -PathType Container)) {
        $history=Register-StreetWebSourceUse -HistoryPath $HistoryPath -Sources @() -ResearchQuestion 'Web-source history evidence-quality migration' -RunId 'history-schema-v5' -Outcome 'history-migration'
        return [pscustomobject]@{Imported=0;Removed=[int]$quality.Removed;RebuiltLegacyCount=[int]$legacyRebuildDiscarded;MigratedHotRetirements=0;History=$history}
    }

    # v4 intentionally imports ONLY the controller-authored `URL:` lines from each
    # preserved REVIEW-EVIDENCE.md section. The old all-URL regex could capture links,
    # images, carts, contact pages, and unrelated URLs embedded inside fetched pages.
    $sources = @();$seen = @{}
    foreach($key in @((Get-StreetWebSourceBlockMap -History $history).Keys)){$seen[[string]$key]=$true}
    $reportFiles=@(Get-ChildItem -LiteralPath $WebResearchRoot -Filter 'FINAL-STREET-WEB-REPORT.md' -File -Recurse -ErrorAction SilentlyContinue)
    foreach($reportFile in $reportFiles){
        $runRoot=$reportFile.Directory.FullName;$runReport=Join-Path $runRoot 'REPORT.txt';$evidenceFile=Join-Path $runRoot 'REVIEW-EVIDENCE.md'
        if(-not(Test-Path -LiteralPath $evidenceFile -PathType Leaf)){continue}
        if(Test-Path -LiteralPath $runReport -PathType Leaf){try{$statusText=Read-StreetReliabilityTextBounded -Path $runReport -MaximumBytes 1048576 -Description 'historical web run report'}catch{continue};if($statusText -notmatch '(?im)^Overall:\s*PASS(?: WITH WARNINGS)?\s*$'){continue}}
        try{$text=Read-StreetReliabilityTextBounded -Path $evidenceFile -MaximumBytes 16777216 -Description 'historical web review evidence'}catch{continue}
        foreach($m in [regex]::Matches($text,'(?im)^\s*URL:\s*(?<url>https?://\S+)\s*$')){
            $url=([string]$m.Groups['url'].Value).Trim().TrimEnd('.',';',',',':')
            if(-not(Test-StreetWebEvidenceUrlEligible -Url $url)){continue}
            $canonical=ConvertTo-StreetCanonicalWebUrl -Url $url
            if([string]::IsNullOrWhiteSpace($canonical) -or $seen.ContainsKey($canonical)){continue}
            try{$sourceHost=([System.Uri]$url).DnsSafeHost.ToLowerInvariant()}catch{continue}
            $seen[$canonical]=$true;$sources += [pscustomobject]@{Url=$url;Host=$sourceHost;Acquisition='historical-success-artifact'}
        }
    }
    if($sources.Count -gt 0){$history=Register-StreetWebSourceUse -HistoryPath $HistoryPath -Sources $sources -ResearchQuestion 'Imported explicit evidence URLs from preserved successful Street Advisory web reports' -RunId 'historical-success-import-v5' -Outcome 'historical-success-import'}
    else{$history=Register-StreetWebSourceUse -HistoryPath $HistoryPath -Sources @() -ResearchQuestion 'Web-source history evidence-quality migration' -RunId 'history-schema-v5' -Outcome 'history-migration'}
    return [pscustomobject]@{Imported=$sources.Count;Removed=[int]$quality.Removed;RebuiltLegacyCount=[int]$legacyRebuildDiscarded;MigratedHotRetirements=0;History=$history}
}
