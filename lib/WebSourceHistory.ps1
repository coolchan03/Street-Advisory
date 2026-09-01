function Get-StreetWebSourceHistoryPath {
    param([string]$StateBase='')
    if ([string]::IsNullOrWhiteSpace($StateBase)) {
        $StateBase = if ([string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)) { [System.IO.Path]::GetTempPath() } else { [string]$env:LOCALAPPDATA }
    }
    $activeRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot -BasePath $StateBase}else{Join-Path $StateBase 'StreetAdvisoryAI'}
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

function Read-StreetWebSourceHistory {
    param([string]$Path='')
    if ([string]::IsNullOrWhiteSpace($Path)) { $Path = Get-StreetWebSourceHistoryPath }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return [pscustomobject]@{ schemaVersion=3; updatedAt=''; entries=@() }
    }
    try {
        $value = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $value.PSObject.Properties['entries']) { $value | Add-Member -NotePropertyName entries -NotePropertyValue @() -Force }
        if ($null -eq $value.PSObject.Properties['schemaVersion']) { $value | Add-Member -NotePropertyName schemaVersion -NotePropertyValue 2 -Force }
        elseif ([int]$value.schemaVersion -gt 3) { throw ('Web source history schema '+[string]$value.schemaVersion+' is newer than this release supports (3).') }
        if([int]$value.schemaVersion -lt 1){$value.schemaVersion=2}
        return $value
    } catch {
        throw ('Web source history is corrupt and was left untouched: ' + $Path + ' | ' + $_.Exception.Message)
    }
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

function Test-StreetWebHistoryEntryBlocksReuse {
    param($Entry)
    if ($null -eq $Entry) { return $false }
    $canonical=[string]$Entry.canonicalUrl
    if([string]::IsNullOrWhiteSpace($canonical)){return $false}
    # URL-once remains strict for completed Street research, but a failed/aborted
    # attempt must not burn a useful source forever. v16.6 'selected'-only entries
    # are therefore recoverable; completed reports and imported successful reports
    # remain permanently retired. Missing outcome metadata is blocked conservatively.
    if($null -eq $Entry.PSObject.Properties['lastOutcome']){return $true}
    $outcome=([string]$Entry.lastOutcome).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($outcome)){return $true}
    return ($outcome -in @('report-completed','historical-success-import'))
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
    param([Parameter(Mandatory=$true)]$History,[Parameter(Mandatory=$true)][string]$Url)
    $key = ConvertTo-StreetCanonicalWebUrl -Url $Url
    if ([string]::IsNullOrWhiteSpace($key)) { return $false }
    $map = Get-StreetWebSourceBlockMap -History $History
    return $map.ContainsKey($key)
}

function Register-StreetWebSourceUse {
    param(
        [Parameter(Mandatory=$true)][string]$HistoryPath,
        [Parameter(Mandatory=$true)][AllowEmptyCollection()][object[]]$Sources,
        [Parameter(Mandatory=$true)][string]$ResearchQuestion,
        [Parameter(Mandatory=$true)][string]$RunId,
        [string]$Outcome='selected'
    )
    $fullPath=[System.IO.Path]::GetFullPath($HistoryPath).ToLowerInvariant()
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$digest=$sha.ComputeHash((New-Object System.Text.UTF8Encoding($false)).GetBytes($fullPath))}finally{$sha.Dispose()}
    $mutexName='Local\StreetAdvisoryWebHistory_'+([System.BitConverter]::ToString($digest)).Replace('-','').Substring(0,24)
    $mutex=New-Object System.Threading.Mutex -ArgumentList $false,$mutexName
    $held=$false
    try{
        try{$held=$mutex.WaitOne([TimeSpan]::FromSeconds(15))}catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw 'Timed out waiting to update the shared Street web-source history. No history entry was changed.'}
        $history=Read-StreetWebSourceHistory -Path $HistoryPath
        $map=Get-StreetWebSourceHistoryMap -History $history
        $now=(Get-Date).ToString('o')
        foreach($source in @($Sources)){
            $url=[string]$source.Url
            $canonical=ConvertTo-StreetCanonicalWebUrl -Url $url
            if([string]::IsNullOrWhiteSpace($canonical)){continue}
            try{$sourceHost=([System.Uri]$url).DnsSafeHost.ToLowerInvariant()}catch{$sourceHost=[string]$source.Host}
            if($map.ContainsKey($canonical)){
                $entry=$map[$canonical]
                $sameRun=($null -ne $entry.PSObject.Properties['lastRunId'] -and [string]$entry.lastRunId -eq $RunId)
                if(-not $sameRun -and (Test-StreetWebHistoryEntryBlocksReuse -Entry $entry) -and $Outcome -ne 'historical-success-import'){
                    throw ('Strict URL-once policy rejected a URL already used in completed Street research: '+$canonical+' | first/previous run='+[string]$entry.lastRunId+' | attempted run='+$RunId)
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
                $history.entries=@($history.entries)+@($entry);$map[$canonical]=$entry
            }
        }
        $history.schemaVersion=3;$history.updatedAt=$now
        if(Get-Command Write-StreetUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue){Write-StreetUtf8NoBom -Path $HistoryPath -Text (($history|ConvertTo-Json -Depth 8)+[Environment]::NewLine)}
        else{
            $parent=Split-Path -Parent $HistoryPath
            if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description 'web-source history parent')}
            New-Item -ItemType Directory -Path $parent -Force|Out-Null
            if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -Description 'web-source history parent')}
            if(Test-Path -LiteralPath $HistoryPath){$historyItem=Get-Item -LiteralPath $HistoryPath -Force -ErrorAction Stop;if(($historyItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Refusing to write web-source history through a reparse point: '+$HistoryPath)}}
            [System.IO.File]::WriteAllText($HistoryPath,(($history|ConvertTo-Json -Depth 8)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        }
        return $history
    }finally{
        if($held){try{$mutex.ReleaseMutex()}catch{}}
        $mutex.Dispose()
    }
}

function Get-StreetWebSourceHistoryStatus {
    param([string]$Path='')
    if ([string]::IsNullOrWhiteSpace($Path)) { $Path = Get-StreetWebSourceHistoryPath }
    $history = Read-StreetWebSourceHistory -Path $Path
    $entries = @($history.entries)
    $blocked=@($entries|Where-Object{Test-StreetWebHistoryEntryBlocksReuse -Entry $_})
    $hosts = @($entries | ForEach-Object { [string]$_.host } | Where-Object { $_ } | Select-Object -Unique)
    $blockedHosts=@($blocked|ForEach-Object{[string]$_.host}|Where-Object{$_}|Select-Object -Unique)
    $attemptOnly=@($entries|Where-Object{-not(Test-StreetWebHistoryEntryBlocksReuse -Entry $_)})
    return [pscustomobject]@{
        Path=$Path
        UrlCount=$entries.Count
        HostCount=$hosts.Count
        BlockedUrlCount=$blocked.Count
        BlockedHostCount=$blockedHosts.Count
        AttemptOnlyUrlCount=$attemptOnly.Count
        UpdatedAt=[string]$history.updatedAt
    }
}

function Initialize-StreetWebSourceHistoryFromArtifacts {
    param(
        [Parameter(Mandatory=$true)][string]$HistoryPath,
        [Parameter(Mandatory=$true)][string]$WebResearchRoot
    )
    $historyFileExists=Test-Path -LiteralPath $HistoryPath -PathType Leaf
    $history = Read-StreetWebSourceHistory -Path $HistoryPath
    $needsCompletedOnlyMigration=(-not $historyFileExists -or [int]$history.schemaVersion -lt 3)
    if(-not $needsCompletedOnlyMigration){return [pscustomobject]@{Imported=0;History=$history}}
    if (-not (Test-Path -LiteralPath $WebResearchRoot -PathType Container)) {
        $history=Register-StreetWebSourceUse -HistoryPath $HistoryPath -Sources @() -ResearchQuestion 'Web-source history completed-only migration' -RunId 'history-schema-v3' -Outcome 'history-migration'
        return [pscustomobject]@{Imported=0;History=$history}
    }

    # Reconcile completed historical report bundles once during the schema-v3 upgrade.
    # This upgrades v16.6 selected-only entries correctly: a URL from a successful
    # preserved report becomes blocked, while a failed-attempt-only URL stays reusable.
    $sources = @()
    $seen = @{}
    foreach($key in @((Get-StreetWebSourceBlockMap -History $history).Keys)){$seen[[string]$key]=$true}
    $reportFiles=@(Get-ChildItem -LiteralPath $WebResearchRoot -Filter 'FINAL-STREET-WEB-REPORT.md' -File -Recurse -ErrorAction SilentlyContinue)
    foreach($reportFile in $reportFiles){
        $runRoot=$reportFile.Directory.FullName
        $runReport=Join-Path $runRoot 'REPORT.txt'
        $evidenceFile=Join-Path $runRoot 'REVIEW-EVIDENCE.md'
        if(-not(Test-Path -LiteralPath $evidenceFile -PathType Leaf)){continue}
        if(Test-Path -LiteralPath $runReport -PathType Leaf){
            try{$statusText=[System.IO.File]::ReadAllText($runReport,[System.Text.Encoding]::UTF8)}catch{continue}
            if($statusText -notmatch '(?im)^Overall:\s*PASS(?: WITH WARNINGS)?\s*$'){continue}
        }
        try { $text = [System.IO.File]::ReadAllText($evidenceFile,[System.Text.Encoding]::UTF8) } catch { continue }
        foreach ($m in [regex]::Matches($text,'https?://[^\s\)\]\>"'']+')) {
            $url = ([string]$m.Value).TrimEnd('.',';',',',':')
            $canonical = ConvertTo-StreetCanonicalWebUrl -Url $url
            if ([string]::IsNullOrWhiteSpace($canonical) -or $seen.ContainsKey($canonical)) { continue }
            try { $sourceHost=([System.Uri]$url).DnsSafeHost.ToLowerInvariant() } catch { continue }
            $seen[$canonical]=$true
            $sources += [pscustomobject]@{Url=$url;Host=$sourceHost;Acquisition='historical-success-artifact'}
        }
    }
    if ($sources.Count -eq 0) {
        $history=Register-StreetWebSourceUse -HistoryPath $HistoryPath -Sources @() -ResearchQuestion 'Web-source history completed-only migration' -RunId 'history-schema-v3' -Outcome 'history-migration'
        return [pscustomobject]@{Imported=0;History=$history}
    }
    $history = Register-StreetWebSourceUse -HistoryPath $HistoryPath -Sources $sources -ResearchQuestion 'Imported from preserved successfully completed Street Advisory web reports' -RunId 'historical-success-import' -Outcome 'historical-success-import'
    return [pscustomobject]@{Imported=$sources.Count;History=$history}
}
