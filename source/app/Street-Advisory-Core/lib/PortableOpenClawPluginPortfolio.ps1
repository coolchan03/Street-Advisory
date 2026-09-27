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
    param([Parameter(Mandatory=$true)][string]$PluginId)
    if($PluginId -ceq 'exa' -and -not[string]::IsNullOrWhiteSpace([string]$env:EXA_API_KEY)){return $true}
    if($PluginId -ceq 'brave' -and -not[string]::IsNullOrWhiteSpace([string]$env:BRAVE_API_KEY)){return $true}
    if($PluginId -ceq 'tavily' -and -not[string]::IsNullOrWhiteSpace([string]$env:TAVILY_API_KEY)){return $true}
    if($PluginId -ceq 'firecrawl' -and -not[string]::IsNullOrWhiteSpace([string]$env:FIRECRAWL_API_KEY)){return $true}
    $configPath=[string]$env:OPENCLAW_CONFIG_PATH
    if([string]::IsNullOrWhiteSpace($configPath) -or -not(Test-Path -LiteralPath $configPath -PathType Leaf)){return $false}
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
    return $false
}

function Get-StreetPortableWebProviderPortfolio {
    param([string]$StateRoot='')
    $providers=New-Object 'System.Collections.Generic.List[object]'
    # v25.3: independent no-key discovery providers are always first. Optional
    # credentialed providers are additive. Firecrawl is intentionally last so its
    # keyless quota can never be the primary Street discovery dependency.
    $providers.Add([pscustomobject][ordered]@{Id='parallel-free';Slug='parallel';Source='built-in';RequiresCredential=$false})
    $providers.Add([pscustomobject][ordered]@{Id='duckduckgo';Slug='ddg';Source='built-in';RequiresCredential=$false})
    $status=$null
    if(-not[string]::IsNullOrWhiteSpace($StateRoot)){$status=Read-StreetPortableOpenClawPluginPortfolioStatus -StateRoot $StateRoot}
    if((Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'exa') -and (Test-StreetPortableOpenClawConfiguredCredential -PluginId 'exa')){
        $providers.Add([pscustomobject][ordered]@{Id='exa';Slug='exa';Source='plugin';RequiresCredential=$true})
    }
    if((Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'brave') -and (Test-StreetPortableOpenClawConfiguredCredential -PluginId 'brave')){
        $providers.Add([pscustomobject][ordered]@{Id='brave';Slug='brave';Source='plugin';RequiresCredential=$true})
    }
    if((Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'tavily') -and (Test-StreetPortableOpenClawConfiguredCredential -PluginId 'tavily')){
        $providers.Add([pscustomobject][ordered]@{Id='tavily';Slug='tavily';Source='plugin';RequiresCredential=$true})
    }
    if(Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'firecrawl'){
        if(Test-StreetPortableOpenClawConfiguredCredential -PluginId 'firecrawl'){$providers.Add([pscustomobject][ordered]@{Id='firecrawl';Slug='firecrawl';Source='plugin';RequiresCredential=$true})}
        $providers.Add([pscustomobject][ordered]@{Id='firecrawl-free';Slug='firecrawl-free';Source='plugin';RequiresCredential=$false})
    }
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
