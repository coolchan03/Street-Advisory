function Get-StreetStorageDomains {
    param([string]$StateBase='')

    $explicitBase=-not [string]::IsNullOrWhiteSpace($StateBase)
    $stateHome=if($explicitBase){
        [System.IO.Path]::GetFullPath($StateBase)
    }elseif(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){
        [System.IO.Path]::GetFullPath((Get-StreetAdvisoryHome))
    }else{
        [System.IO.Path]::GetFullPath((Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'))
    }

    $learner=$stateHome
    if(-not $explicitBase -and (Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue)){
        try{$learner=[System.IO.Path]::GetFullPath((Get-StreetAdvisoryLearnerScopedStateRoot))}
        catch{Write-Verbose ('Learner-scoped state root unavailable; using Street Advisory home: '+$_.Exception.Message)}
    }

    $learning=Join-Path $learner 'learning'
    $dashboard=Join-Path $stateHome 'dashboard'
    return [pscustomobject][ordered]@{
        Home=$stateHome
        DurableRoot=$learning
        LearningRoot=$learning
        KnowledgeRoot=(Join-Path $learning 'knowledge')
        AcceptedWorkRoot=(Join-Path $learning 'accepted-work')
        MachineStateRoot=(Join-Path $stateHome 'machine-state')
        RuntimeRoot=(Join-Path $stateHome 'runtime')
        CacheRoot=(Join-Path $stateHome 'cache')
        LogsRoot=(Join-Path $stateHome 'logs')
        DiagnosticsRoot=(Join-Path $dashboard 'diagnostics')
        TelemetryRoot=(Join-Path $dashboard 'telemetry')
    }
}

function Get-StreetPortableBackupRoots {
    param([string]$StateBase='')
    $domains=Get-StreetStorageDomains -StateBase $StateBase
    # Portable backup roots contain durable learning data only. Runtime locks,
    # machine-local health, process IDs, logs, diagnostics, and cache are excluded.
    return @($domains.DurableRoot)
}
