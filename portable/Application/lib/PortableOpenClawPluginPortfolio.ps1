# F49: portable OpenClaw plugin portfolio. Normal startup never mutates plugins;
# provisioning is a separate operator action performed against the Stage 3 local cache.

function Get-StreetPortableOpenClawPluginPortfolio {
    return @(
        [pscustomobject][ordered]@{Id='browser';Package='@openclaw/browser-plugin';Bundled=$true;Provider='';InstallAction='enable'},
        [pscustomobject][ordered]@{Id='web-readability';Package='@openclaw/web-readability-plugin';Bundled=$true;Provider='';InstallAction='enable'},
        [pscustomobject][ordered]@{Id='memory-wiki';Package='@openclaw/memory-wiki-plugin';Bundled=$true;Provider='';InstallAction='enable'},
        [pscustomobject][ordered]@{Id='exa';Package='@openclaw/exa-plugin';Bundled=$false;Provider='exa';InstallAction='install-pinned'},
        [pscustomobject][ordered]@{Id='brave';Package='@openclaw/brave-plugin';Bundled=$false;Provider='brave';InstallAction='install-pinned'},
        [pscustomobject][ordered]@{Id='tavily';Package='@openclaw/tavily-plugin';Bundled=$false;Provider='tavily';InstallAction='install-pinned'},
        [pscustomobject][ordered]@{Id='firecrawl';Package='@openclaw/firecrawl-plugin';Bundled=$false;Provider='firecrawl';InstallAction='install-pinned'}
    )
}

function Get-StreetPortableOpenClawPluginPortfolioStatusPath {
    param([Parameter(Mandatory=$true)][string]$StateRoot)
    $root=[IO.Path]::GetFullPath($StateRoot)
    return (Join-Path $root 'openclaw-plugins\PLUGIN-PORTFOLIO-LATEST.json')
}

function Read-StreetPortableOpenClawPluginPortfolioStatus {
    param([Parameter(Mandatory=$true)][string]$StateRoot)
    $path=Get-StreetPortableOpenClawPluginPortfolioStatusPath -StateRoot $StateRoot
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{
        if(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue){return (Read-StreetJsonBounded -Path $path -MaximumBytes 1048576 -Description 'OpenClaw plugin portfolio status')}
        throw 'OPENCLAW_PLUGIN_STATUS_BOUNDED_READER_UNAVAILABLE'
    }catch{return $null}
}

function Test-StreetPortableOpenClawPluginReady {
    param([Parameter(Mandatory=$false)]$Status,[Parameter(Mandatory=$true)][string]$PluginId)
    if($null -eq $Status -or $null -eq $Status.plugins){return $false}
    foreach($entry in @($Status.plugins)){
        if([string]$entry.id -ceq $PluginId -and [bool]$entry.ready){return $true}
    }
    return $false
}

function Test-StreetPortableOpenClawConfiguredCredential {
    param([Parameter(Mandatory=$true)][string]$PluginId,[Parameter(Mandatory=$false)]$Status=$null)
    if($PluginId -ceq 'exa' -and -not[string]::IsNullOrWhiteSpace([string]$env:EXA_API_KEY)){return $true}
    if($PluginId -ceq 'brave' -and -not[string]::IsNullOrWhiteSpace([string]$env:BRAVE_API_KEY)){return $true}
    if($PluginId -ceq 'tavily' -and -not[string]::IsNullOrWhiteSpace([string]$env:TAVILY_API_KEY)){return $true}
    if($PluginId -ceq 'firecrawl' -and -not[string]::IsNullOrWhiteSpace([string]$env:FIRECRAWL_API_KEY)){return $true}
    $configPath=[string]$env:OPENCLAW_CONFIG_PATH
    if(-not[string]::IsNullOrWhiteSpace($configPath) -and (Test-Path -LiteralPath $configPath -PathType Leaf)){
    try{
        if(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue){$config=Read-StreetJsonBounded -Path $configPath -MaximumBytes 1048576 -Description 'OpenClaw plugin credential config'}
        else{throw 'OPENCLAW_PLUGIN_CONFIG_BOUNDED_READER_UNAVAILABLE'}
        $entries=$config.plugins.entries
        if($null -eq $entries){return $false}
        $entry=$entries.PSObject.Properties[$PluginId]
        if($null -eq $entry -or $null -eq $entry.Value.config){return $false}
        $keyProp=$entry.Value.config.PSObject.Properties['webSearch']
        if($null -ne $keyProp -and $null -ne $keyProp.Value){
            foreach($name in @('apiKey','key','token')){
                $p=$keyProp.Value.PSObject.Properties[$name]
                if($null -ne $p -and $p.Value -is [string] -and -not[string]::IsNullOrWhiteSpace([string]$p.Value)){return $true}
            }
        }
        foreach($name in @('apiKey','key','token')){
            $p=$entry.Value.config.PSObject.Properties[$name]
            if($null -ne $p -and $p.Value -is [string] -and -not[string]::IsNullOrWhiteSpace([string]$p.Value)){return $true}
        }
    }catch{}
    }
    if($null -ne $Status){
        try{
            $updated=[datetime]::Parse([string]$Status.updatedAt).ToUniversalTime()
            if($updated -ge [datetime]::UtcNow.AddDays(-7)){
                foreach($entry in @($Status.plugins)){
                    if([string]$entry.id -ceq $PluginId -and [bool]$entry.ready -and [bool]$entry.runtimeVerified -and ([string]$entry.detail) -match '(?i)(apiKey configured|API credential verified|credential verified|protected key)'){return $true}
                }
            }
        }catch{}
    }
    return $false
}

function Get-StreetPortableWebProviderPortfolio {
    param([string]$StateRoot='')
    $providers=New-Object 'System.Collections.Generic.List[object]'
    # Discovery order is deliberate: exhaust the portable/no-key capacity first,
    # then admit verified plugin providers only when this exact OpenClaw runtime
    # actually exposes them. The recovered 2026.9.2 runtime does not provide
    # Parallel/DuckDuckGo as built-ins, so never issue guaranteed-failing CLI calls.
    $status=$null
    if(-not[string]::IsNullOrWhiteSpace($StateRoot)){$status=Read-StreetPortableOpenClawPluginPortfolioStatus -StateRoot $StateRoot}
    if((Get-Command Test-StreetSearXNGRuntimeAvailable -CommandType Function -ErrorAction SilentlyContinue) -and (Test-StreetSearXNGRuntimeAvailable)){
        $providers.Add([pscustomobject][ordered]@{Id='searxng-local';Slug='searxng';Source='native-local';RequiresCredential=$false})
    }
    # Pinned OpenClaw CLI can hang during plugin initialization on USB. The
    # native key-free transport uses the SAME public Parallel MCP and DuckDuckGo
    # HTML endpoints with bounded timeouts; no credentials or silent bypasses.
    # It is selected only when the actual transport implementation is loaded.
    $nativeKeyFree=[bool](Get-Command Invoke-StreetKeyFreeSearchCapture -CommandType Function -ErrorAction SilentlyContinue)
    if($nativeKeyFree -or (Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'parallel')){
        $providers.Add([pscustomobject][ordered]@{Id='parallel-free';Slug='parallel-free';Source=$(if($nativeKeyFree){'native-keyfree'}else{'plugin'});RequiresCredential=$false})
    }
    if($nativeKeyFree -or (Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'duckduckgo')){
        $providers.Add([pscustomobject][ordered]@{Id='duckduckgo';Slug='duckduckgo';Source=$(if($nativeKeyFree){'native-keyfree'}else{'plugin'});RequiresCredential=$false})
    }
    if((Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'exa') -and (Test-StreetPortableOpenClawConfiguredCredential -PluginId 'exa' -Status $status)){
        $providers.Add([pscustomobject][ordered]@{Id='exa';Slug='exa';Source='plugin';RequiresCredential=$true})
    }
    if((Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'brave') -and (Test-StreetPortableOpenClawConfiguredCredential -PluginId 'brave' -Status $status)){
        $providers.Add([pscustomobject][ordered]@{Id='brave';Slug='brave';Source='plugin';RequiresCredential=$true})
    }
    if((Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'tavily') -and (Test-StreetPortableOpenClawConfiguredCredential -PluginId 'tavily' -Status $status)){
        $providers.Add([pscustomobject][ordered]@{Id='tavily';Slug='tavily';Source='plugin';RequiresCredential=$true})
    }
    # Firecrawl is intentionally excluded from discovery. It remains available in
    # the independent page-fetch fallback path and therefore cannot expand the
    # credentialed search budget beyond Exa + Brave + Tavily.
    return @($providers.ToArray())
}

function Get-StreetPortableWebFetchProviderPortfolio {
    return @(
        [pscustomobject][ordered]@{Id='jina-reader';Source='native-http';RequiresCredential=$false},
        [pscustomobject][ordered]@{Id='direct-http';Source='native-http';RequiresCredential=$false},
        [pscustomobject][ordered]@{Id='openclaw-web-fetch';Source='openclaw';RequiresCredential=$false;Note='OpenClaw provider routing, including Firecrawl when configured, is last-resort only.'}
    )
}

function Write-StreetPortableOpenClawPluginPortfolioStatus {
    param(
        [Parameter(Mandatory=$true)][string]$StateRoot,
        [Parameter(Mandatory=$true)][object[]]$PluginResults,
        [string]$OpenClawVersion=''
    )
    $path=Get-StreetPortableOpenClawPluginPortfolioStatusPath -StateRoot $StateRoot
    $parent=Split-Path -Parent $path
    if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop|Out-Null}
    $clean=@()
    foreach($result in @($PluginResults)){
        $clean+= [pscustomobject][ordered]@{
            id=[string]$result.id
            package=[string]$result.package
            bundled=[bool]$result.bundled
            ready=[bool]$result.ready
            installed=[bool]$result.installed
            enabled=[bool]$result.enabled
            runtimeVerified=[bool]$result.runtimeVerified
            detail=[string]$result.detail
        }
    }
    $overall=if(@($clean|Where-Object{-not[bool]$_.ready}).Count -eq 0){'READY'}else{'DEGRADED'}
    $record=[pscustomobject][ordered]@{schemaVersion=1;updatedAt=(Get-Date).ToString('o');status=$overall;openClawVersion=$OpenClawVersion;plugins=$clean}
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'OPENCLAW_PLUGIN_STATUS_ATOMIC_PERSISTENCE_UNAVAILABLE: refusing to publish plugin readiness non-atomically.'}
    Write-StreetJsonAtomic -Path $path -Object $record -Depth 12 -Durable
    return $path
}

function Get-StreetCredentialedSearchUsagePath {
    param([Parameter(Mandatory=$true)][string]$StateRoot)
    $portableRoot=([string]$env:STREET_ADVISORY_PORTABLE_ROOT).Trim()
    if(-not[string]::IsNullOrWhiteSpace($portableRoot)){
        $dataRoot=Join-Path ([IO.Path]::GetFullPath($portableRoot)) 'StreetAdvisoryData'
    }else{
        $fullState=[IO.Path]::GetFullPath($StateRoot)
        $leaf=[IO.Path]::GetFileName($fullState.TrimEnd([char[]]@('\','/')))
        $dataRoot=if($leaf -ieq 'StreetAdvisoryAI'){Split-Path -Parent $fullState}else{$fullState}
    }
    return (Join-Path $dataRoot 'runtime\web-search\credentialed-search-usage.json')
}

function Invoke-StreetCredentialedSearchQuotaLedger {
    param(
        [Parameter(Mandatory=$true)][ValidateSet('exa','brave','tavily')][string]$ProviderId,
        [Parameter(Mandatory=$true)][string]$StateRoot,
        [ValidateRange(1,10000)][int]$Limit=100,
        [ValidateRange(1,168)][int]$WindowHours=24,
        [datetime]$NowUtc=([datetime]::UtcNow),
        [switch]$Reserve
    )
    $providerKey=$ProviderId.ToLowerInvariant();$now=$NowUtc.ToUniversalTime()
    $path=Get-StreetCredentialedSearchUsagePath -StateRoot $StateRoot
    $parent=Split-Path -Parent $path;New-Item -ItemType Directory -Path $parent -Force|Out-Null
    $lockPath=$path+'.lock';$lockStream=$null
    for($attempt=0;$attempt -lt 100 -and $null -eq $lockStream;$attempt++){
        try{$lockStream=[IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)}
        catch [IO.IOException]{Start-Sleep -Milliseconds 100}
    }
    if($null -eq $lockStream){throw ('CREDENTIAL_SEARCH_QUOTA_LOCK_TIMEOUT: '+$providerKey)}
    try{
        $ledger=[pscustomobject][ordered]@{schemaVersion=1;updatedAtUtc=$now.ToString('o');entries=@()}
        if(Test-Path -LiteralPath $path -PathType Leaf){
            try{$ledger=Read-StreetJsonBounded -Path $path -Depth 12 -MaximumBytes 1048576 -Description 'credentialed search quota ledger'}
            catch{throw ('CREDENTIAL_SEARCH_QUOTA_LEDGER_INVALID: '+$_.Exception.Message)}
        }
        $cutoff=$now.AddHours(-1*$WindowHours)
        $kept=New-Object 'System.Collections.Generic.List[object]'
        foreach($entry in @($ledger.entries)){
            $entryProvider=([string]$entry.provider).Trim().ToLowerInvariant();if($entryProvider -notin @('exa','brave','tavily')){continue}
            $entryTime=$null;try{$entryTime=[datetime]::Parse([string]$entry.atUtc).ToUniversalTime()}catch{continue}
            if($entryTime -ge $cutoff){$kept.Add([pscustomobject][ordered]@{provider=$entryProvider;atUtc=$entryTime.ToString('o');reservationId=[string]$entry.reservationId})}
        }
        $providerEntries=@($kept|Where-Object{[string]$_.provider -ceq $providerKey}|Sort-Object{[datetime]$_.atUtc})
        $used=[int]$providerEntries.Count
        $retryAt=$null;if($used -ge $Limit -and $used -gt 0){$retryAt=([datetime]$providerEntries[0].atUtc).AddHours($WindowHours)}
        $allowed=($used -lt $Limit);$reservationId=''
        if($Reserve -and $allowed){
            $reservationId=[guid]::NewGuid().ToString('N')
            $kept.Add([pscustomobject][ordered]@{provider=$providerKey;atUtc=$now.ToString('o');reservationId=$reservationId})
            $used++
        }
        $remaining=[Math]::Max(0,$Limit-$used)
        $record=[pscustomobject][ordered]@{schemaVersion=1;updatedAtUtc=$now.ToString('o');windowHours=$WindowHours;limitPerProvider=$Limit;entries=@($kept.ToArray())}
        if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'CREDENTIAL_SEARCH_QUOTA_ATOMIC_PERSISTENCE_UNAVAILABLE'}
        Write-StreetJsonAtomic -Path $path -Object $record -Depth 12 -Durable
        return [pscustomobject][ordered]@{
            Provider=$providerKey;Allowed=$allowed;Reserved=([bool]$Reserve -and $allowed);ReservationId=$reservationId
            Used=$used;Remaining=$remaining;Limit=$Limit;WindowHours=$WindowHours
            RetryAtUtc=if($null -ne $retryAt){$retryAt.ToString('o')}else{''};LedgerPath=$path
        }
    }finally{if($null -ne $lockStream){$lockStream.Dispose()}}
}
