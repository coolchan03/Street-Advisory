function Get-StreetAdvisoryLearnerMigrationRoot {
    param([AllowEmptyString()][string]$StateBase='')
    $release=Get-StreetAdvisoryReleaseProfile
    $base=([string]$StateBase).Trim()
    if([string]::IsNullOrWhiteSpace($base)){return [System.IO.Path]::GetFullPath((Join-Path (Get-StreetAdvisoryHome) 'learner-migrations'))}
    return [System.IO.Path]::GetFullPath((Join-Path ([System.IO.Path]::GetFullPath($base)) ([string]$release.LearnerMigrationRelativeRoot)))
}

function Get-StreetAdvisoryLearnerWorkspaceRoot {
    param([AllowEmptyString()][string]$StateBase='')
    $release=Get-StreetAdvisoryReleaseProfile
    $base=([string]$StateBase).Trim()
    if([string]::IsNullOrWhiteSpace($base)){return [System.IO.Path]::GetFullPath((Join-Path (Get-StreetAdvisoryHome) 'learner-workspaces'))}
    return [System.IO.Path]::GetFullPath((Join-Path ([System.IO.Path]::GetFullPath($base)) ([string]$release.LearnerWorkspaceRelativeRoot)))
}

function Get-StreetAdvisoryLearnerMigrationLatestPointerPath {
    param([AllowEmptyString()][string]$StateBase='')
    return (Join-Path (Get-StreetAdvisoryLearnerMigrationRoot -StateBase $StateBase) 'LATEST.json')
}

function Get-StreetAdvisoryFileSha256 {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-StreetAdvisoryUtf8TextSha256 {
    param([AllowEmptyString()][string]$Text='')
    $bytes=[System.Text.Encoding]::UTF8.GetBytes([string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$digest=$sha.ComputeHash($bytes)}finally{$sha.Dispose()}
    return ([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant()
}

function Test-StreetAdvisoryPathWithinRoot {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Root,[switch]$AllowRoot)
    $full=[System.IO.Path]::GetFullPath($Path).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $rootFull=[System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    if($full.Equals($rootFull,[System.StringComparison]::OrdinalIgnoreCase)){return [bool]$AllowRoot}
    return $full.StartsWith($rootFull+[System.IO.Path]::DirectorySeparatorChar,[System.StringComparison]::OrdinalIgnoreCase)
}

function Assert-StreetAdvisoryLearnerMigrationRecordPaths {
    param([Parameter(Mandatory=$true)]$Record,[Parameter(Mandatory=$true)][string]$RecordPath,[AllowEmptyString()][string]$StateBase='')
    $migrationRoot=Get-StreetAdvisoryLearnerMigrationRoot -StateBase $StateBase
    if(-not(Test-StreetAdvisoryPathWithinRoot -Path $RecordPath -Root $migrationRoot)){throw 'Learner migration record pointer resolves outside the migration root.'}
    $transactionRoot=Split-Path -Parent ([System.IO.Path]::GetFullPath($RecordPath))
    if([string]::IsNullOrWhiteSpace($transactionRoot)){throw 'Learner migration record has no transaction parent.'}
    $expectedConfigBackup=Join-Path $transactionRoot 'openclaw.before.json'
    $expectedProfileBackup=Join-Path $transactionRoot 'learner-profile.before.json'
    if([System.IO.Path]::GetFullPath([string]$Record.configBackupPath) -ne [System.IO.Path]::GetFullPath($expectedConfigBackup)){throw 'Learner migration config backup path does not match its transaction directory.'}
    if([System.IO.Path]::GetFullPath([string]$Record.learnerProfileBackupPath) -ne [System.IO.Path]::GetFullPath($expectedProfileBackup)){throw 'Learner migration profile backup path does not match its transaction directory.'}
    $activeProfile=[System.IO.Path]::GetFullPath((Get-StreetAdvisoryLearnerConfigPath -BasePath $StateBase))
    if([System.IO.Path]::GetFullPath([string]$Record.learnerProfilePath) -ne $activeProfile){throw 'Learner migration record points to a learner profile other than the active Street Advisory learner profile.'}
    if(Get-Command Get-StreetOpenClawConfigFilePath -CommandType Function -ErrorAction SilentlyContinue){
        $activeConfig=[string](Get-StreetOpenClawConfigFilePath)
        if(-not[string]::IsNullOrWhiteSpace($activeConfig) -and [System.IO.Path]::GetFullPath([string]$Record.configPath) -ne [System.IO.Path]::GetFullPath($activeConfig)){throw 'Learner migration record points to an OpenClaw config other than the active config.'}
    }
    return $true
}

function ConvertTo-StreetAdvisoryLearnerAgentId {
    param([Parameter(Mandatory=$true)][string]$DisplayName,[string[]]$ExistingAgentIds=@())
    $name=([string]$DisplayName).Trim()
    if([string]::IsNullOrWhiteSpace($name)){throw 'Learner display name is required before an agent id can be generated.'}
    $hashProvider=[System.Security.Cryptography.SHA256]::Create()
    try{$digest=$hashProvider.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($name.ToLowerInvariant()))}finally{$hashProvider.Dispose()}
    $suffix=([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant().Substring(0,8)
    $id=(($name.ToLowerInvariant() -replace '[^a-z0-9]+','-').Trim('-'))
    if([string]::IsNullOrWhiteSpace($id)){$id='learner-'+$suffix}
    if($id.Length -gt 48){$id=$id.Substring(0,48).TrimEnd('-')}
    $reserved=@('main','louis','caine')+@($ExistingAgentIds|ForEach-Object{([string]$_).Trim().ToLowerInvariant()}|Where-Object{$_})
    if($id -in $reserved){
        $base=$id;if($base.Length -gt 39){$base=$base.Substring(0,39).TrimEnd('-')}
        $id=$base+'-'+$suffix
    }
    if($id -notmatch '^[a-z0-9][a-z0-9_-]{0,47}$'){throw ('Could not generate a safe learner agent id from display name: '+$name)}
    return $id
}

function New-StreetAdvisoryLearnerMigrationCandidateProfile {
    param(
        [Parameter(Mandatory=$true)][string]$AgentId,
        [Parameter(Mandatory=$true)][string]$DisplayName,
        [AllowEmptyString()][string]$ObjectiveId='',
        [AllowEmptyString()][string]$ChatPersonality='',
        $CurrentProfile=$null
    )
    $current=if($null -ne $CurrentProfile){$CurrentProfile}else{Get-StreetAdvisoryLearnerProfile}
    $id=([string]$AgentId).Trim().ToLowerInvariant()
    if($id -eq ([string]$current.AgentId).Trim().ToLowerInvariant()){throw 'Replacement learner agentId must differ from the current learner.'}
    if($id -eq 'main'){throw 'Replacement learner agentId main is reserved by Street Advisory because historical OpenClaw main/default semantics are ambiguous. Choose a distinct named learner id.'}
    $objectiveId=([string]$ObjectiveId).Trim().ToLowerInvariant();if([string]::IsNullOrWhiteSpace($objectiveId)){$objectiveId=[string]$current.ObjectiveId}
    $objectivePack=Get-StreetAdvisoryObjectivePack -ObjectiveId $objectiveId
    if([string]$objectivePack.CompatibilityRoleKey -ne [string]$current.CompatibilityRoleKey){throw ('Replacement objective is not compatible with the current learner framework: '+$objectiveId)}
    $candidate=[pscustomobject][ordered]@{
        schemaVersion=[int]$current.SchemaVersion
        agentId=$id
        displayName=([string]$DisplayName).Trim()
        objectiveId=$objectiveId
        compatibilityRoleKey=[string]$current.CompatibilityRoleKey
        chatPersonality=([string]$ChatPersonality).Trim()
    }
    return (ConvertTo-StreetAdvisoryLearnerProfile -Config $candidate -Source 'candidate')
}

function Get-StreetAdvisoryLearnerCandidateWorkspace {
    param(
        [Parameter(Mandatory=$true)]$LearnerProfile,
        [AllowEmptyString()][string]$TransactionId='',
        [AllowEmptyString()][string]$StateBase=''
    )
    $scope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $LearnerProfile
    $suffix=([string]$TransactionId).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($suffix)){$suffix=[Guid]::NewGuid().ToString('N').Substring(0,12)}
    if($suffix -notmatch '^[a-z0-9-]{6,64}$'){throw 'Learner migration transaction id is invalid.'}
    $root=Get-StreetAdvisoryLearnerWorkspaceRoot -StateBase $StateBase
    return [System.IO.Path]::GetFullPath((Join-Path (Join-Path $root $scope) $suffix))
}

function Get-StreetAdvisoryExactStringReferences {
    param(
        [Parameter(Mandatory=$true)]$Value,
        [Parameter(Mandatory=$true)][string]$Needle,
        [string]$Path='$'
    )
    $hits=@()
    if($null -eq $Value){return $hits}
    if($Value -is [string]){if(([string]$Value) -ieq $Needle){$hits+=@($Path)};return $hits}
    if($Value -is [System.Collections.IDictionary]){
        foreach($key in @($Value.Keys)){
            if(([string]$key) -ieq $Needle){$hits+=@($Path+'.<key:'+[string]$key+'>')}
            $hits+=@(Get-StreetAdvisoryExactStringReferences -Value $Value[$key] -Needle $Needle -Path ($Path+'.'+[string]$key))
        }
        return $hits
    }
    if($Value -is [System.Array]){
        for($i=0;$i -lt $Value.Count;$i++){$hits+=@(Get-StreetAdvisoryExactStringReferences -Value $Value[$i] -Needle $Needle -Path ($Path+'['+[string]$i+']'))}
        return $hits
    }
    if($null -ne $Value.PSObject){
        foreach($property in @($Value.PSObject.Properties)){
            if(([string]$property.Name) -ieq $Needle){$hits+=@($Path+'.<property:'+[string]$property.Name+'>')}
            $hits+=@(Get-StreetAdvisoryExactStringReferences -Value $property.Value -Needle $Needle -Path ($Path+'.'+[string]$property.Name))
        }
    }
    return $hits
}

function Set-StreetAdvisoryLearnerAgentRecordInConfig {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$CurrentAgentId,
        [Parameter(Mandatory=$true)]$CandidateProfile,
        [Parameter(Mandatory=$true)][string]$CandidateWorkspace
    )
    $currentId=([string]$CurrentAgentId).Trim().ToLowerInvariant()
    $candidateId=([string]$CandidateProfile.AgentId).Trim().ToLowerInvariant()
    if($candidateId -eq $currentId){throw 'Candidate learner id equals the current learner id.'}
    $agents=Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
    $collection=Get-StreetOpenClawAgentCollection -Agents $agents
    [void](Assert-StreetOpenClawConfiguredAgentSet -Collection $collection -ExpectedAgentIds @($currentId,'louis','caine'))
    if($null -ne (Get-StreetOpenClawAgentById -Collection $collection -AgentId $candidateId)){throw ('Candidate learner agent id already exists in OpenClaw: '+$candidateId)}
    $current=Get-StreetOpenClawAgentById -Collection $collection -AgentId $currentId
    if($null -eq $current){throw ('Current learner agent record is missing: '+$currentId)}
    $replacement=Copy-StreetJsonValue -Value $current
    $hasId=Test-StreetObjectProperty -Object $replacement -Name 'id'
    $hasAgentId=Test-StreetObjectProperty -Object $replacement -Name 'agentId'
    if(-not $hasId -and -not $hasAgentId -and [string]$collection.Kind -eq 'list'){throw 'Current learner list record has neither id nor agentId.'}
    if($hasId){Set-StreetObjectProperty -Object $replacement -Name 'id' -Value $candidateId}
    if($hasAgentId){Set-StreetObjectProperty -Object $replacement -Name 'agentId' -Value $candidateId}
    Set-StreetObjectProperty -Object $replacement -Name 'workspace' -Value ([System.IO.Path]::GetFullPath($CandidateWorkspace))
    foreach($displayField in @('displayName','name')){if(Test-StreetObjectProperty -Object $replacement -Name $displayField){Set-StreetObjectProperty -Object $replacement -Name $displayField -Value ([string]$CandidateProfile.DisplayName)}}
    if([string]$collection.Kind -eq 'list'){
        $rows=@();$replaced=0
        foreach($row in @($collection.Value)){
            $rowId=(Get-StreetOpenClawConfiguredAgentRecordId -Agent $row).Trim().ToLowerInvariant()
            if($rowId -eq $currentId){$rows+=@($replacement);$replaced++}else{$rows+=@($row)}
        }
        if($replaced -ne 1){throw ('Expected exactly one current learner row to replace; found '+[string]$replaced+'.')}
        Set-StreetObjectProperty -Object $agents -Name 'list' -Value @($rows)
    }elseif([string]$collection.Kind -eq 'entries'){
        Remove-StreetObjectProperty -Object $collection.Value -Name $currentId
        Set-StreetObjectProperty -Object $collection.Value -Name $candidateId -Value $replacement
    }else{throw ('Unsupported OpenClaw agent collection kind: '+[string]$collection.Kind)}
    # The learner is also the explicit ambient/system owner for provider-backed OpenClaw work.
    $defaults=Get-StreetOrCreateObjectProperty -Object $agents -Name 'defaults' -Context 'agents'
    $systemAgent=Get-StreetOrCreateObjectProperty -Object $defaults -Name 'systemAgent' -Context 'agents.defaults'
    Set-StreetObjectProperty -Object $systemAgent -Name 'agentId' -Value $candidateId
    $updated=Get-StreetOpenClawAgentCollection -Agents $agents
    [void](Assert-StreetOpenClawConfiguredAgentSet -Collection $updated -ExpectedAgentIds @($candidateId,'louis','caine'))
    return [pscustomobject]@{Config=$Config;Collection=[string]$updated.Kind;Replacement=$replacement}
}

function New-StreetAdvisoryLearnerMigrationConfigCandidate {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)]$CurrentProfile,
        [Parameter(Mandatory=$true)]$CandidateProfile,
        [Parameter(Mandatory=$true)][string]$CandidateWorkspace
    )
    $release=Get-StreetAdvisoryReleaseProfile
    $copy=Copy-StreetJsonValue -Value $Config
    $currentIds=@(Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $CurrentProfile)
    $currentRoute=Test-StreetConfigModelRoute -Config $copy -ExpectedProviderModel ([string]$release.CertificationProviderModel) -AgentIds $currentIds -ExpectedContextTokens ([int]$release.PreferredContextTokens) -ExpectedThinkingDefault 'off'
    if(-not $currentRoute.Success){throw ('Current OpenClaw model route is not clean enough for a learner migration. Run dashboard F/startup policy repair first; migration will not rewrite unrelated agents. '+(@($currentRoute.Errors)-join '; '))}
    $currentEfficiency=Test-StreetConfigAgentEfficiencyPolicy -Config $copy -AgentIds $currentIds -LearnerProfile $CurrentProfile
    if(-not $currentEfficiency.Success){throw ('Current OpenClaw learner/Louis/Caine efficiency policy is not clean enough for a learner migration. Run dashboard F/startup policy repair first; migration will not rewrite Louis/Caine. '+(@($currentEfficiency.Errors)-join '; '))}
    $beforeCollection=Get-StreetOpenClawAgentCollection -Agents (Get-StreetRequiredObjectProperty -Object $copy -Name 'agents' -Context 'config')
    $beforeLouisJson=((Get-StreetOpenClawAgentById -Collection $beforeCollection -AgentId 'louis')|ConvertTo-Json -Depth 100 -Compress)
    $beforeCaineJson=((Get-StreetOpenClawAgentById -Collection $beforeCollection -AgentId 'caine')|ConvertTo-Json -Depth 100 -Compress)

    [void](Set-StreetAdvisoryLearnerAgentRecordInConfig -Config $copy -CurrentAgentId ([string]$CurrentProfile.AgentId) -CandidateProfile $CandidateProfile -CandidateWorkspace $CandidateWorkspace)
    $ids=@(Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $CandidateProfile)
    # Do not reapply policy across Louis/Caine here. The current config must already
    # be release-compliant, and the candidate is a clone of the compliant learner
    # row. Migration is therefore limited to learner identity/display/workspace.
    $routeCheck=Test-StreetConfigModelRoute -Config $copy -ExpectedProviderModel ([string]$release.CertificationProviderModel) -AgentIds $ids -ExpectedContextTokens ([int]$release.PreferredContextTokens) -ExpectedThinkingDefault 'off'
    if(-not $routeCheck.Success){throw ('Candidate OpenClaw model route failed verification: '+(@($routeCheck.Errors)-join '; '))}
    $efficiencyCheck=Test-StreetConfigAgentEfficiencyPolicy -Config $copy -AgentIds $ids -LearnerProfile $CandidateProfile
    if(-not $efficiencyCheck.Success){throw ('Candidate learner efficiency policy failed verification: '+(@($efficiencyCheck.Errors)-join '; '))}
    $afterCollection=Get-StreetOpenClawAgentCollection -Agents (Get-StreetRequiredObjectProperty -Object $copy -Name 'agents' -Context 'config')
    $afterLouisJson=((Get-StreetOpenClawAgentById -Collection $afterCollection -AgentId 'louis')|ConvertTo-Json -Depth 100 -Compress)
    $afterCaineJson=((Get-StreetOpenClawAgentById -Collection $afterCollection -AgentId 'caine')|ConvertTo-Json -Depth 100 -Compress)
    if($beforeLouisJson -cne $afterLouisJson -or $beforeCaineJson -cne $afterCaineJson){throw 'Learner migration candidate unexpectedly changed the Louis or Caine agent record. Refusing the migration.'}
    $leftovers=@(Get-StreetAdvisoryExactStringReferences -Value $copy -Needle ([string]$CurrentProfile.AgentId))
    if($leftovers.Count -gt 0){throw ('OpenClaw config still contains exact references to the old learner id outside the replaced record. v18.9 refuses to guess whether these are routing/binding references: '+($leftovers -join ', '))}
    return $copy
}

function New-StreetAdvisoryLearnerMigrationPlan {
    param(
        [Parameter(Mandatory=$true)][string]$CandidateAgentId,
        [Parameter(Mandatory=$true)][string]$CandidateDisplayName,
        [AllowEmptyString()][string]$CandidateObjectiveId='',
        [AllowEmptyString()][string]$CandidateChatPersonality='',
        [AllowEmptyString()][string]$StateBase='',
        [AllowEmptyString()][string]$ConfigPath='',
        [AllowEmptyString()][string]$LearnerProfilePath='',
        [AllowEmptyString()][string]$TransactionId=''
    )
    $current=Get-StreetAdvisoryLearnerProfile -ConfigPath $LearnerProfilePath
    $candidate=New-StreetAdvisoryLearnerMigrationCandidateProfile -AgentId $CandidateAgentId -DisplayName $CandidateDisplayName -ObjectiveId $CandidateObjectiveId -ChatPersonality $CandidateChatPersonality -CurrentProfile $current
    if([string]::IsNullOrWhiteSpace($ConfigPath)){
        if(Get-Command Get-StreetOpenClawConfigFilePath -CommandType Function -ErrorAction SilentlyContinue){$ConfigPath=Get-StreetOpenClawConfigFilePath}
        elseif(Get-Command Get-StreetOpenClawConfigPathForRead -CommandType Function -ErrorAction SilentlyContinue){$ConfigPath=Get-StreetOpenClawConfigPathForRead}
    }
    if([string]::IsNullOrWhiteSpace($ConfigPath)){throw 'Could not resolve the active OpenClaw config path.'}
    $config=[System.IO.Path]::GetFullPath($ConfigPath)
    $configObject=Read-StreetOpenClawConfigObject -Path $config
    if([string]::IsNullOrWhiteSpace($TransactionId)){$TransactionId=((Get-Date -Format 'yyyyMMdd-HHmmssfff')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,12)).ToLowerInvariant()}
    $workspace=Get-StreetAdvisoryLearnerCandidateWorkspace -LearnerProfile $candidate -TransactionId $TransactionId -StateBase $StateBase
    $stateRoot=Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $candidate -BasePath $StateBase
    $candidateConfig=New-StreetAdvisoryLearnerMigrationConfigCandidate -Config $configObject -CurrentProfile $current -CandidateProfile $candidate -CandidateWorkspace $workspace
    $candidateJson=ConvertTo-StreetOpenClawConfigJson -Config $candidateConfig
    $profilePath=if([string]::IsNullOrWhiteSpace($LearnerProfilePath)){Get-StreetAdvisoryLearnerConfigPath -BasePath $StateBase}else{[System.IO.Path]::GetFullPath($LearnerProfilePath)}
    $candidateProfileJson=([pscustomobject][ordered]@{schemaVersion=[int]$candidate.SchemaVersion;agentId=[string]$candidate.AgentId;displayName=[string]$candidate.DisplayName;objectiveId=[string]$candidate.ObjectiveId;compatibilityRoleKey=[string]$candidate.CompatibilityRoleKey;chatPersonality=[string]$candidate.ChatPersonality}|ConvertTo-Json -Depth 6)+[Environment]::NewLine
    $existingStateItems=@();if(Test-Path -LiteralPath $stateRoot -PathType Container){$existingStateItems=@(Get-ChildItem -LiteralPath $stateRoot -Force -ErrorAction SilentlyContinue)}
    $freshState=($existingStateItems.Count -eq 0)
    $managerWorkspace='';try{$managerWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId 'caine'}catch{}
    if([string]::IsNullOrWhiteSpace($managerWorkspace)){throw 'Could not resolve Caine workspace needed to isolate the replacement learner PDF input queue.'}
    $candidateDropPath=Get-StreetAdvisoryLearnerDocumentDropPath -ManagerWorkspace $managerWorkspace -LearnerProfile $candidate
    $existingDropItems=@();if(Test-Path -LiteralPath $candidateDropPath -PathType Container){$existingDropItems=@(Get-ChildItem -LiteralPath $candidateDropPath -Force -ErrorAction SilentlyContinue)}
    $freshDrop=($existingDropItems.Count -eq 0)
    return [pscustomobject]@{
        TransactionId=$TransactionId;Current=$current;Candidate=$candidate;ConfigPath=$config;LearnerProfilePath=$profilePath;CandidateWorkspace=$workspace;CandidateStateRoot=$stateRoot;CandidateDropPath=$candidateDropPath;CandidateConfig=$candidateConfig;CandidateConfigJson=$candidateJson;CandidateProfileJson=$candidateProfileJson;KnowledgePolicy='FRESH';FreshState=$freshState;ExistingStateItemCount=$existingStateItems.Count;FreshDrop=$freshDrop;ExistingDropItemCount=$existingDropItems.Count;ObjectiveChanged=([string]$candidate.ObjectiveId -ne [string]$current.ObjectiveId)
    }
}

function Assert-StreetAdvisoryLearnerMigrationIdle {
    $owner=$null
    if(Get-Command Get-StreetWorkflowLockOwner -CommandType Function -ErrorAction SilentlyContinue){$owner=Get-StreetWorkflowLockOwner}
    if($null -ne $owner){throw ('Learner replacement requires the workflow to be idle. Active mode='+[string]$owner.mode+'; PID='+[string]$owner.pid+'.')}
    if(Get-Command Get-StreetInferenceSystemStatus -CommandType Function -ErrorAction SilentlyContinue){
        $inference=Get-StreetInferenceSystemStatus
        if([bool]$inference.SlotActive -or @($inference.DetachedAgentProcesses).Count -gt 0 -or @($inference.Orphans).Count -gt 0){throw 'Learner replacement requires no active/owned Street Advisory model or OpenClaw request. Stop the current turn first.'}
    }
    return $true
}

function Write-StreetAdvisoryLearnerMigrationRecord {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Record)
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'LEARNER_MIGRATION_ATOMIC_PERSISTENCE_UNAVAILABLE: migration journal requires AtomicFiles.ps1.'}
    Write-StreetJsonAtomic -Path $Path -Object $Record -Depth 12 -BackupPath ($Path+'.bak') -Durable
}

function Read-StreetAdvisoryLearnerMigrationRecord {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Learner migration record does not exist: '+$Path)}
    try{return (Read-StreetJsonBounded -Path $Path -MaximumBytes 262144 -Description 'learner migration record')}catch{throw ('Learner migration record is unreadable: '+$_.Exception.Message)}
}

function Get-StreetAdvisoryLearnerMigrationStatus {
    param([AllowEmptyString()][string]$StateBase='')
    $pointer=Get-StreetAdvisoryLearnerMigrationLatestPointerPath -StateBase $StateBase
    if(-not(Test-Path -LiteralPath $pointer -PathType Leaf)){return [pscustomobject]@{Available=$false;Status='none';Detail='No learner replacement transaction has been committed yet.';RecordPath='';RollbackAvailable=$false}}
    try{
        $p=Read-StreetJsonBounded -Path $pointer -MaximumBytes 65536 -Description 'learner migration latest pointer'
        $recordPath=[string]$p.recordPath
        if([string]::IsNullOrWhiteSpace($recordPath) -or -not(Test-StreetAdvisoryPathWithinRoot -Path $recordPath -Root (Get-StreetAdvisoryLearnerMigrationRoot -StateBase $StateBase))){throw 'LATEST learner migration pointer resolves outside the migration root.'}
        $record=Read-StreetAdvisoryLearnerMigrationRecord -Path $recordPath
        [void](Assert-StreetAdvisoryLearnerMigrationRecordPaths -Record $record -RecordPath $recordPath -StateBase $StateBase)
        $rollback=($null -ne $record.PSObject.Properties['rollbackAvailable'] -and [bool]$record.rollbackAvailable -and [string]$record.status -eq 'COMMITTED')
        return [pscustomobject]@{Available=$true;Status=[string]$record.status;Detail=([string]$record.currentLearner.agentId+' -> '+[string]$record.candidateLearner.agentId+' | '+[string]$record.createdAt);RecordPath=$recordPath;RollbackAvailable=$rollback;Record=$record}
    }catch{return [pscustomobject]@{Available=$false;Status='unreadable';Detail=$_.Exception.Message;RecordPath='';RollbackAvailable=$false}}
}

function Test-StreetAdvisoryLearnerMigrationRollbackSafe {
    param([Parameter(Mandatory=$true)]$Record,[Parameter(Mandatory=$true)][string]$ConfigPath,[Parameter(Mandatory=$true)][string]$LearnerProfilePath)
    if([string]$Record.status -ne 'COMMITTED' -or -not [bool]$Record.rollbackAvailable){return [pscustomobject]@{Safe=$false;Detail='Latest learner migration is not an unrolled-back committed transaction.'}}
    $configHash=Get-StreetAdvisoryFileSha256 -Path $ConfigPath;$profileHash=Get-StreetAdvisoryFileSha256 -Path $LearnerProfilePath
    if($configHash -ne [string]$Record.committedConfigSha256){return [pscustomobject]@{Safe=$false;Detail='OpenClaw config changed after learner replacement; refusing to overwrite later changes.'}}
    if($profileHash -ne [string]$Record.committedProfileSha256){return [pscustomobject]@{Safe=$false;Detail='Learner profile changed after learner replacement; refusing to overwrite later changes.'}}
    return [pscustomobject]@{Safe=$true;Detail='Current config/profile hashes match the committed migration exactly.'}
}

function Restore-StreetAdvisoryLearnerMigrationFile {
    param(
        [Parameter(Mandatory=$true)][string]$BackupPath,
        [Parameter(Mandatory=$true)][string]$DestinationPath
    )
    if(-not(Test-Path -LiteralPath $BackupPath -PathType Leaf)){throw ('Learner migration backup is missing: '+$BackupPath)}
    $parent=Split-Path -Parent $DestinationPath
    if([string]::IsNullOrWhiteSpace($parent)){throw ('Learner migration restore destination has no parent: '+$DestinationPath)}
    [void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description 'learner migration restore parent')
    New-Item -ItemType Directory -Path $parent -Force|Out-Null
    [void](Assert-StreetNoReparsePointAncestors -Path $parent -Description 'learner migration restore parent')
    $temp=Join-Path $parent ('.learner-restore-'+[Guid]::NewGuid().ToString('N')+'.tmp')
    try{
        Copy-Item -LiteralPath $BackupPath -Destination $temp -Force -ErrorAction Stop
        Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $DestinationPath
    }finally{if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
}

function Assert-StreetAdvisoryLearnerMigrationInferenceIdle {
    if(-not(Get-Command Get-StreetInferenceSystemStatus -CommandType Function -ErrorAction SilentlyContinue)){throw 'LEARNER_MIGRATION_INFERENCE_STATUS_UNAVAILABLE: cannot prove inference is idle.'}
    if(Get-Command Get-StreetInferenceSystemStatus -CommandType Function -ErrorAction SilentlyContinue){
        $inference=Get-StreetInferenceSystemStatus
        if([bool]$inference.SlotActive -or @($inference.DetachedAgentProcesses).Count -gt 0 -or @($inference.Orphans).Count -gt 0){throw 'Learner replacement requires no active/owned Street Advisory model or OpenClaw request. Stop the current turn first.'}
    }
    return $true
}

function Repair-StreetAdvisoryInterruptedLearnerMigration {
    param([AllowEmptyString()][string]$StateBase='')
    $configValidationTimeout=[Math]::Max(30,[int](Get-StreetAdvisoryBaseReleaseProfile).OpenClawConfigValidationTimeoutSeconds)
    $workflowLock=$null;$status=$null;$record=$null;$changed=$false
    try{
        $status=Get-StreetAdvisoryLearnerMigrationStatus -StateBase $StateBase
        if(-not $status.Available -or [string]$status.Status -ne 'PREPARED'){return [pscustomobject]@{Success=$true;Changed=$false;Detail='No interrupted PREPARED learner migration requires recovery.';RecordPath=$(if($null -ne $status){[string]$status.RecordPath}else{''})}}
        $workflowLock=Enter-StreetWorkflowLock -Mode 'LearnerMigrationRecovery' -ControllerName 'Street Advisory interrupted learner replacement recovery'
        [void](Assert-StreetAdvisoryLearnerMigrationInferenceIdle)
        if(Get-Command New-StreetAdvisoryRestorePoint -CommandType Function -ErrorAction SilentlyContinue){[void](New-StreetAdvisoryRestorePoint -Reason 'learner replacement transaction' -HomeRoot $StateBase)}
        # Re-read after acquiring the lock so a live commit cannot be mistaken for an interrupted one.
        $status=Get-StreetAdvisoryLearnerMigrationStatus -StateBase $StateBase
        if(-not $status.Available -or [string]$status.Status -ne 'PREPARED'){return [pscustomobject]@{Success=$true;Changed=$false;Detail='Learner migration state changed before recovery; no interrupted PREPARED transaction remains.';RecordPath=$(if($null -ne $status){[string]$status.RecordPath}else{''})}}
        $record=$status.Record;[void](Assert-StreetAdvisoryLearnerMigrationRecordPaths -Record $record -RecordPath ([string]$status.RecordPath) -StateBase $StateBase)
        foreach($field in @('originalConfigSha256','originalProfileSha256','candidateConfigSha256','candidateProfileSha256')){if($null -eq $record.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace([string]$record.$field)){throw ('Interrupted learner migration record lacks required recovery hash: '+$field)}}
        $configHash=Get-StreetAdvisoryFileSha256 -Path ([string]$record.configPath);$profileHash=Get-StreetAdvisoryFileSha256 -Path ([string]$record.learnerProfilePath)
        $knownConfig=($configHash -in @([string]$record.originalConfigSha256,[string]$record.candidateConfigSha256));$knownProfile=($profileHash -in @([string]$record.originalProfileSha256,[string]$record.candidateProfileSha256))
        if(-not $knownConfig -or -not $knownProfile){
            $record.status='INTERRUPTED_RECOVERY_BLOCKED_DIVERGENCE';$record.rollbackAvailable=$false;$record.failure=('Interrupted transaction found, but a current file no longer matches its recorded original/candidate hash. configKnown='+[string]$knownConfig+'; profileKnown='+[string]$knownProfile+'.')
            Write-StreetAdvisoryLearnerMigrationRecord -Path ([string]$status.RecordPath) -Record $record
            return [pscustomobject]@{Success=$false;Changed=$false;Detail='Interrupted learner replacement was detected, but current config/profile diverged from both known transaction states. Nothing was overwritten. STOP and inspect the migration record.';RecordPath=[string]$status.RecordPath}
        }
        if($configHash -ne [string]$record.originalConfigSha256){Restore-StreetAdvisoryLearnerMigrationFile -BackupPath ([string]$record.configBackupPath) -DestinationPath ([string]$record.configPath);$changed=$true}
        if($profileHash -ne [string]$record.originalProfileSha256){Restore-StreetAdvisoryLearnerMigrationFile -BackupPath ([string]$record.learnerProfileBackupPath) -DestinationPath ([string]$record.learnerProfilePath);$changed=$true}
        if((Get-StreetAdvisoryFileSha256 -Path ([string]$record.configPath)) -ne [string]$record.originalConfigSha256 -or (Get-StreetAdvisoryFileSha256 -Path ([string]$record.learnerProfilePath)) -ne [string]$record.originalProfileSha256){throw 'Interrupted learner migration recovery did not reproduce the original config/profile hashes exactly.'}
        if($changed){
            $validate=Invoke-StreetOpenClawCapture -Arguments @('config','validate') -TimeoutSeconds $configValidationTimeout -Activity 'Validating OpenClaw after interrupted learner migration recovery';if(-not $validate.Success){throw ('Recovered OpenClaw config failed validation: '+[string]$validate.Output)}
            $restart=Invoke-StreetOpenClawGatewayReload -TimeoutSeconds 120 -Activity 'Restarting OpenClaw Gateway after interrupted learner migration recovery';if(-not $restart.Success){throw ('Gateway restart failed after interrupted learner migration recovery: '+[string]$restart.Output)}
        }
        $record.status='INTERRUPTED_ROLLED_BACK';$record.rollbackAvailable=$false;$record|Add-Member -NotePropertyName recoveredAt -NotePropertyValue ((Get-Date).ToString('o')) -Force;$record.failure='Interrupted PREPARED transaction recovered to exact original config/profile hashes.'
        Write-StreetAdvisoryLearnerMigrationRecord -Path ([string]$status.RecordPath) -Record $record
        return [pscustomobject]@{Success=$true;Changed=$changed;Detail='Recovered an interrupted learner replacement to the exact recorded pre-migration config/profile. Candidate workspace/state/input were preserved.';RecordPath=[string]$status.RecordPath}
    }catch{
        $failure=$_.Exception.Message
        if($null -ne $record){$record.status='INTERRUPTED_RECOVERY_INCOMPLETE';$record.rollbackAvailable=$false;$record.failure=$failure;try{Write-StreetAdvisoryLearnerMigrationRecord -Path ([string]$status.RecordPath) -Record $record}catch{throw ('LEARNER_MIGRATION_FAILURE_EVIDENCE_PERSIST_FAILED: original='+$failure+' | persist='+$_.Exception.Message)}}
        return [pscustomobject]@{Success=$false;Changed=$changed;Detail=('Interrupted learner migration recovery failed. STOP and inspect the migration record before further Street Advisory work. '+$failure);RecordPath=$(if($null -ne $status){[string]$status.RecordPath}else{''})}
    }finally{if($null -ne $workflowLock){Exit-StreetWorkflowLock -WorkflowLock $workflowLock}}
}

function Invoke-StreetAdvisoryLearnerMigrationCommit {
    param(
        [Parameter(Mandatory=$true)][string]$CandidateAgentId,
        [Parameter(Mandatory=$true)][string]$CandidateDisplayName,
        [AllowEmptyString()][string]$CandidateObjectiveId='',
        [AllowEmptyString()][string]$CandidateChatPersonality='',
        [AllowEmptyString()][string]$StateBase=''
    )
    $configValidationTimeout=[Math]::Max(30,[int](Get-StreetAdvisoryBaseReleaseProfile).OpenClawConfigValidationTimeoutSeconds)
    $workflowLock=$null;$record=$null;$recordPath='';$configWritten=$false;$profileWritten=$false
    try{
        $workflowLock=Enter-StreetWorkflowLock -Mode 'LearnerMigration' -ControllerName 'Street Advisory learner replacement transaction'
        [void](Assert-StreetAdvisoryLearnerMigrationInferenceIdle)
        $priorMigration=Get-StreetAdvisoryLearnerMigrationStatus -StateBase $StateBase
        if($priorMigration.Available -and $priorMigration.RollbackAvailable){throw 'v18.9 permits only one active learner replacement at a time so the prior learner remains exactly rollback-able. Roll back the current replacement before committing another learner.'}
        if($priorMigration.Available -and [string]$priorMigration.Status -in @('PREPARED','INTERRUPTED_RECOVERY_INCOMPLETE','INTERRUPTED_RECOVERY_BLOCKED_DIVERGENCE','FAILED_RESTORE_INCOMPLETE','ROLLBACK_RECOVERY_INCOMPLETE')){throw ('A prior learner migration requires recovery/inspection before another replacement: '+[string]$priorMigration.Status+' | '+[string]$priorMigration.Detail)}
        $plan=New-StreetAdvisoryLearnerMigrationPlan -CandidateAgentId $CandidateAgentId -CandidateDisplayName $CandidateDisplayName -CandidateObjectiveId $CandidateObjectiveId -CandidateChatPersonality $CandidateChatPersonality -StateBase $StateBase
        if(-not [bool]$plan.FreshState){throw ('FRESH replacement refused because the candidate learner state namespace already contains '+[string]$plan.ExistingStateItemCount+' item(s): '+[string]$plan.CandidateStateRoot+'. v18.9 never silently reuses or deletes prior candidate state.')}
        if(-not [bool]$plan.FreshDrop){throw ('FRESH replacement refused because the candidate learner PDF input queue already contains '+[string]$plan.ExistingDropItemCount+' item(s): '+[string]$plan.CandidateDropPath+'. Move those files deliberately before replacement; v18.9 will not silently inherit Street-era or abandoned input.')}
        [void](Assert-StreetNoReparsePointAncestors -Path ([string]$plan.ConfigPath) -Description 'OpenClaw config for learner replacement')
        $profileParent=Split-Path -Parent ([string]$plan.LearnerProfilePath);[void](Assert-StreetNoReparsePointAncestors -Path $profileParent -AllowMissingLeaf -Description 'learner profile parent for replacement')
        if(Test-Path -LiteralPath ([string]$plan.CandidateWorkspace)){throw ('FRESH replacement refused because the candidate workspace already exists: '+[string]$plan.CandidateWorkspace)}
        [void](Assert-StreetNoReparsePointAncestors -Path ([string]$plan.CandidateWorkspace) -AllowMissingLeaf -Description 'candidate learner workspace')
        [void](Assert-StreetNoReparsePointAncestors -Path ([string]$plan.CandidateStateRoot) -AllowMissingLeaf -Description 'candidate learner state root')
        [void](Assert-StreetNoReparsePointAncestors -Path ([string]$plan.CandidateDropPath) -AllowMissingLeaf -Description 'candidate learner PDF input queue')
        $migrationRoot=Get-StreetAdvisoryLearnerMigrationRoot -StateBase $StateBase;[void](Assert-StreetNoReparsePointAncestors -Path $migrationRoot -AllowMissingLeaf -Description 'learner migration root');New-Item -ItemType Directory -Path $migrationRoot -Force|Out-Null
        $transactionRoot=Join-Path $migrationRoot ([string]$plan.TransactionId);[void](Assert-StreetNoReparsePointAncestors -Path $transactionRoot -AllowMissingLeaf -Description 'learner migration transaction root');New-Item -ItemType Directory -Path $transactionRoot -Force|Out-Null
        $configBackup=Join-Path $transactionRoot 'openclaw.before.json';$profileBackup=Join-Path $transactionRoot 'learner-profile.before.json';$recordPath=Join-Path $transactionRoot 'transaction.json'
        if(-not(Test-Path -LiteralPath ([string]$plan.ConfigPath) -PathType Leaf)){throw 'OpenClaw config disappeared before learner replacement.'}
        if(-not(Test-Path -LiteralPath ([string]$plan.LearnerProfilePath) -PathType Leaf)){[void](Initialize-StreetAdvisoryLearnerConfig -ConfigPath ([string]$plan.LearnerProfilePath))}
        $sourceConfigSha=Get-StreetAdvisoryFileSha256 -Path ([string]$plan.ConfigPath)
        $sourceProfileSha=Get-StreetAdvisoryFileSha256 -Path ([string]$plan.LearnerProfilePath)
        Copy-Item -LiteralPath ([string]$plan.ConfigPath) -Destination $configBackup -Force -ErrorAction Stop
        Copy-Item -LiteralPath ([string]$plan.LearnerProfilePath) -Destination $profileBackup -Force -ErrorAction Stop
        if((Get-StreetAdvisoryFileSha256 -Path $configBackup) -cne $sourceConfigSha -or (Get-StreetAdvisoryFileSha256 -Path $profileBackup) -cne $sourceProfileSha){throw 'LEARNER_MIGRATION_BACKUP_VERIFY_FAILED: no live migration write was attempted.'}
        $record=[pscustomobject][ordered]@{
            schemaVersion=1;transactionId=[string]$plan.TransactionId;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;createdAt=(Get-Date).ToString('o');status='PREPARED';knowledgePolicy='FRESH';rollbackAvailable=$false
            currentLearner=[pscustomobject]@{agentId=[string]$plan.Current.AgentId;displayName=[string]$plan.Current.DisplayName;objectiveId=[string]$plan.Current.ObjectiveId;stateScopeKey=[string]$plan.Current.StateScopeKey}
            candidateLearner=[pscustomobject]@{agentId=[string]$plan.Candidate.AgentId;displayName=[string]$plan.Candidate.DisplayName;objectiveId=[string]$plan.Candidate.ObjectiveId;stateScopeKey=[string]$plan.Candidate.StateScopeKey}
            configPath=[string]$plan.ConfigPath;learnerProfilePath=[string]$plan.LearnerProfilePath;candidateWorkspace=[string]$plan.CandidateWorkspace;candidateStateRoot=[string]$plan.CandidateStateRoot;candidateDropPath=[string]$plan.CandidateDropPath
            configBackupPath=$configBackup;learnerProfileBackupPath=$profileBackup;originalConfigSha256=$sourceConfigSha;originalProfileSha256=$sourceProfileSha;candidateConfigSha256=(Get-StreetAdvisoryUtf8TextSha256 -Text ([string]$plan.CandidateConfigJson));candidateProfileSha256=(Get-StreetAdvisoryUtf8TextSha256 -Text ([string]$plan.CandidateProfileJson));committedConfigSha256='';committedProfileSha256='';failure=''
        }
        Write-StreetAdvisoryLearnerMigrationRecord -Path $recordPath -Record $record
        # Publish PREPARED before the first live-file write. If PowerShell/Windows dies
        # mid-transaction, the next dashboard can identify the exact backups and
        # recover only when current hashes are still original-or-candidate known values.
        $preparedPointer=[pscustomobject]@{schemaVersion=1;transactionId=[string]$record.transactionId;recordPath=$recordPath;updatedAt=(Get-Date).ToString('o')};Write-StreetJsonAtomic -Path (Get-StreetAdvisoryLearnerMigrationLatestPointerPath -StateBase $StateBase) -Object $preparedPointer -Depth 6
        New-Item -ItemType Directory -Path ([string]$plan.CandidateWorkspace) -Force -ErrorAction Stop|Out-Null
        Write-StreetUtf8NoBom -Path ([string]$plan.ConfigPath) -Text ([string]$plan.CandidateConfigJson);$configWritten=$true
        $validate=Invoke-StreetOpenClawCapture -Arguments @('config','validate') -TimeoutSeconds $configValidationTimeout -Activity 'Validating candidate learner OpenClaw config'
        if(-not $validate.Success){throw ('OpenClaw rejected the candidate learner config: '+[string]$validate.Output)}
        Write-StreetUtf8NoBom -Path ([string]$plan.LearnerProfilePath) -Text ([string]$plan.CandidateProfileJson);$profileWritten=$true
        $verifiedLearner=Get-StreetAdvisoryLearnerProfile -ConfigPath ([string]$plan.LearnerProfilePath)
        if([string]$verifiedLearner.AgentId -ne [string]$plan.Candidate.AgentId -or [string]$verifiedLearner.ObjectiveId -ne [string]$plan.Candidate.ObjectiveId -or [string]$verifiedLearner.ChatPersonality -ne [string]$plan.Candidate.ChatPersonality){throw 'Learner profile did not verify after migration write.'}
        $restart=Invoke-StreetOpenClawGatewayReload -TimeoutSeconds 300 -Activity 'Restarting OpenClaw Gateway after learner replacement'
        if(-not $restart.Success){throw ('OpenClaw Gateway reload failed after learner replacement: '+[string]$restart.Output)}
        $freshAgents=@(Get-StreetOpenClawAgents);$candidateIds=@(Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $verifiedLearner);$topology=Get-StreetOpenClawAgentTopology -Agents $freshAgents -ExpectedAgentIds $candidateIds
        if(-not [bool]$topology.Exact){throw ('Candidate learner topology did not verify after Gateway restart: '+[string]$topology.Detail)}
        $sync=Sync-StreetAdvisoryAgentContextProfile -PackRoot (Split-Path -Parent $PSScriptRoot) -StreetAgentId ([string]$plan.Candidate.AgentId) -LouisAgentId 'louis' -ManagerAgentId 'caine' -RegisteredAgents $freshAgents
        if($null -eq $sync -or -not [bool]$sync.Success){throw 'Candidate learner managed workspace/context synchronization did not report success.'}
        $record.status='COMMITTED';$record.rollbackAvailable=$true;$record.committedConfigSha256=Get-StreetAdvisoryFileSha256 -Path ([string]$plan.ConfigPath);$record.committedProfileSha256=Get-StreetAdvisoryFileSha256 -Path ([string]$plan.LearnerProfilePath)
        Write-StreetAdvisoryLearnerMigrationRecord -Path $recordPath -Record $record
        $pointer=[pscustomobject]@{schemaVersion=1;transactionId=[string]$record.transactionId;recordPath=$recordPath;updatedAt=(Get-Date).ToString('o')};Write-StreetJsonAtomic -Path (Get-StreetAdvisoryLearnerMigrationLatestPointerPath -StateBase $StateBase) -Object $pointer -Depth 6
        return [pscustomobject]@{Success=$true;Changed=$true;Detail=('Replaced learner '+[string]$plan.Current.DisplayName+' ('+[string]$plan.Current.AgentId+') with '+[string]$plan.Candidate.DisplayName+' ('+[string]$plan.Candidate.AgentId+'), objective '+[string]$plan.Candidate.ObjectiveId+'. Fresh state selected; Louis/Caine unchanged. Restart Street Advisory before further work.');RecordPath=$recordPath;Plan=$plan}
    }catch{
        $failure=$_.Exception.Message
        $restoreErrors=New-Object 'System.Collections.Generic.List[string]'
        if($null -ne $record){$record.rollbackAvailable=$false;$record.failure=$failure}
        if($configWritten -and $null -ne $record){try{Restore-StreetAdvisoryLearnerMigrationFile -BackupPath ([string]$record.configBackupPath) -DestinationPath ([string]$record.configPath)}catch{$restoreErrors.Add('config restore: '+[string]$_.Exception.Message)}}
        if($profileWritten -and $null -ne $record){try{Restore-StreetAdvisoryLearnerMigrationFile -BackupPath ([string]$record.learnerProfileBackupPath) -DestinationPath ([string]$record.learnerProfilePath)}catch{$restoreErrors.Add('profile restore: '+[string]$_.Exception.Message)}}
        if($configWritten -and $null -ne $record -and (Get-StreetAdvisoryFileSha256 -Path ([string]$record.configPath)) -ne [string]$record.originalConfigSha256){$restoreErrors.Add('restored config hash does not match the recorded original')}
        if($profileWritten -and $null -ne $record -and (Get-StreetAdvisoryFileSha256 -Path ([string]$record.learnerProfilePath)) -ne [string]$record.originalProfileSha256){$restoreErrors.Add('restored learner-profile hash does not match the recorded original')}
        if($configWritten -and $restoreErrors.Count -eq 0){
            try{$restoredValidate=Invoke-StreetOpenClawCapture -Arguments @('config','validate') -TimeoutSeconds $configValidationTimeout -Activity 'Validating restored OpenClaw config after rejected learner replacement';if(-not $restoredValidate.Success){$restoreErrors.Add('restored config validation: '+[string]$restoredValidate.Output)}}catch{$restoreErrors.Add('restored config validation: '+[string]$_.Exception.Message)}
            try{$restoredRestart=Invoke-StreetOpenClawGatewayReload -TimeoutSeconds 120 -Activity 'Restoring OpenClaw Gateway after rejected learner replacement';if(-not $restoredRestart.Success){$restoreErrors.Add('restored Gateway restart: '+[string]$restoredRestart.Output)}}catch{$restoreErrors.Add('restored Gateway restart: '+[string]$_.Exception.Message)}
        }
        if($null -ne $record){
            if($restoreErrors.Count -gt 0){$record.status='FAILED_RESTORE_INCOMPLETE';$record.failure=$failure+' | restoreErrors='+($restoreErrors -join '; ')}
            else{$record.status='FAILED_ROLLED_BACK';$record.failure=$failure}
        }
        if($null -ne $record -and -not[string]::IsNullOrWhiteSpace($recordPath)){try{Write-StreetAdvisoryLearnerMigrationRecord -Path $recordPath -Record $record}catch{throw ('LEARNER_MIGRATION_FAILURE_EVIDENCE_PERSIST_FAILED: original='+$failure+' | persist='+$_.Exception.Message)}}
        $detail=if($restoreErrors.Count -eq 0){'Learner replacement was not committed. Config/profile were rolled back exactly when writes had begun. '+$failure}else{'Learner replacement failed and automatic restore was incomplete. STOP and inspect the migration record before further Street Advisory work. '+$failure+' | '+($restoreErrors -join '; ')}
        return [pscustomobject]@{Success=$false;Changed=($restoreErrors.Count -gt 0);Detail=$detail;RecordPath=$recordPath}
    }finally{if($null -ne $workflowLock){Exit-StreetWorkflowLock -WorkflowLock $workflowLock}}
}

function Invoke-StreetAdvisoryLearnerMigrationRollback {
    param([AllowEmptyString()][string]$StateBase='')
    $configValidationTimeout=[Math]::Max(30,[int](Get-StreetAdvisoryBaseReleaseProfile).OpenClawConfigValidationTimeoutSeconds)
    $workflowLock=$null;$record=$null;$status=$null;$rollbackStarted=$false;$committedConfigSnapshot='';$committedProfileSnapshot=''
    try{
        $workflowLock=Enter-StreetWorkflowLock -Mode 'LearnerMigrationRollback' -ControllerName 'Street Advisory learner replacement rollback'
        [void](Assert-StreetAdvisoryLearnerMigrationInferenceIdle)
        $status=Get-StreetAdvisoryLearnerMigrationStatus -StateBase $StateBase
        if(-not $status.Available -or -not $status.RollbackAvailable){throw ('No rollback-eligible learner migration is available. '+[string]$status.Detail)}
        $record=$status.Record;$safe=Test-StreetAdvisoryLearnerMigrationRollbackSafe -Record $record -ConfigPath ([string]$record.configPath) -LearnerProfilePath ([string]$record.learnerProfilePath)
        if(-not $safe.Safe){throw ([string]$safe.Detail)}
        if(-not(Test-Path -LiteralPath ([string]$record.configBackupPath) -PathType Leaf) -or -not(Test-Path -LiteralPath ([string]$record.learnerProfileBackupPath) -PathType Leaf)){throw 'Rollback backups are incomplete; refusing to modify current files.'}
        if((Get-StreetAdvisoryFileSha256 -Path ([string]$record.configBackupPath)) -ne [string]$record.originalConfigSha256 -or (Get-StreetAdvisoryFileSha256 -Path ([string]$record.learnerProfileBackupPath)) -ne [string]$record.originalProfileSha256){throw 'Rollback backup hash mismatch; refusing to restore corrupted or replaced backups.'}
        $transactionRoot=Split-Path -Parent ([string]$status.RecordPath)
        $committedConfigSnapshot=Join-Path $transactionRoot 'openclaw.committed-before-rollback.json'
        $committedProfileSnapshot=Join-Path $transactionRoot 'learner-profile.committed-before-rollback.json'
        Copy-Item -LiteralPath ([string]$record.configPath) -Destination $committedConfigSnapshot -Force -ErrorAction Stop
        Copy-Item -LiteralPath ([string]$record.learnerProfilePath) -Destination $committedProfileSnapshot -Force -ErrorAction Stop
        if((Get-StreetAdvisoryFileSha256 -Path $committedConfigSnapshot) -ne [string]$record.committedConfigSha256 -or (Get-StreetAdvisoryFileSha256 -Path $committedProfileSnapshot) -ne [string]$record.committedProfileSha256){throw 'Pre-rollback committed-state snapshot did not reproduce the recorded committed hashes.'}
        $rollbackStarted=$true
        Restore-StreetAdvisoryLearnerMigrationFile -BackupPath ([string]$record.configBackupPath) -DestinationPath ([string]$record.configPath)
        Restore-StreetAdvisoryLearnerMigrationFile -BackupPath ([string]$record.learnerProfileBackupPath) -DestinationPath ([string]$record.learnerProfilePath)
        if((Get-StreetAdvisoryFileSha256 -Path ([string]$record.configPath)) -ne [string]$record.originalConfigSha256 -or (Get-StreetAdvisoryFileSha256 -Path ([string]$record.learnerProfilePath)) -ne [string]$record.originalProfileSha256){throw 'Rollback files did not reproduce the recorded original hashes exactly.'}
        $validate=Invoke-StreetOpenClawCapture -Arguments @('config','validate') -TimeoutSeconds $configValidationTimeout -Activity 'Validating OpenClaw config after learner rollback';if(-not $validate.Success){throw ('Restored OpenClaw config failed validation: '+[string]$validate.Output)}
        $restart=Invoke-StreetOpenClawGatewayReload -TimeoutSeconds 300 -Activity 'Restarting OpenClaw Gateway after learner rollback';if(-not $restart.Success){throw ('OpenClaw Gateway reload failed after learner rollback: '+[string]$restart.Output)}
        $restoredProfile=Get-StreetAdvisoryLearnerProfile -ConfigPath ([string]$record.learnerProfilePath)
        if([string]$restoredProfile.AgentId -ne [string]$record.currentLearner.agentId){throw 'Rollback restored files but learner profile identity did not match the recorded prior learner.'}
        $restoredAgents=@(Get-StreetOpenClawAgents);$restoredIds=@(Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $restoredProfile);$restoredTopology=Get-StreetOpenClawAgentTopology -Agents $restoredAgents -ExpectedAgentIds $restoredIds
        if(-not [bool]$restoredTopology.Exact){throw ('Rollback restored files but OpenClaw topology did not verify: '+[string]$restoredTopology.Detail)}
        $record.status='ROLLED_BACK';$record.rollbackAvailable=$false;$record|Add-Member -NotePropertyName rolledBackAt -NotePropertyValue ((Get-Date).ToString('o')) -Force
        Write-StreetAdvisoryLearnerMigrationRecord -Path ([string]$status.RecordPath) -Record $record
        return [pscustomobject]@{Success=$true;Changed=$true;Detail=('Rolled learner replacement back to '+[string]$record.currentLearner.displayName+' ('+[string]$record.currentLearner.agentId+'). Candidate workspace/state/input queue were preserved, not deleted. Restart Street Advisory before further work.');RecordPath=[string]$status.RecordPath}
    }catch{
        $failure=$_.Exception.Message
        if($rollbackStarted -and $null -ne $record){
            $recoveryErrors=New-Object 'System.Collections.Generic.List[string]'
            try{Restore-StreetAdvisoryLearnerMigrationFile -BackupPath $committedConfigSnapshot -DestinationPath ([string]$record.configPath)}catch{$recoveryErrors.Add('committed config recovery: '+[string]$_.Exception.Message)}
            try{Restore-StreetAdvisoryLearnerMigrationFile -BackupPath $committedProfileSnapshot -DestinationPath ([string]$record.learnerProfilePath)}catch{$recoveryErrors.Add('committed profile recovery: '+[string]$_.Exception.Message)}
            if($recoveryErrors.Count -eq 0){
                if((Get-StreetAdvisoryFileSha256 -Path ([string]$record.configPath)) -ne [string]$record.committedConfigSha256 -or (Get-StreetAdvisoryFileSha256 -Path ([string]$record.learnerProfilePath)) -ne [string]$record.committedProfileSha256){$recoveryErrors.Add('committed-state recovery hash mismatch')}
            }
            if($recoveryErrors.Count -eq 0){
                try{$recoveryValidate=Invoke-StreetOpenClawCapture -Arguments @('config','validate') -TimeoutSeconds $configValidationTimeout -Activity 'Restoring committed learner config after rejected rollback';if(-not $recoveryValidate.Success){$recoveryErrors.Add('committed config validation: '+[string]$recoveryValidate.Output)}}catch{$recoveryErrors.Add('committed config validation: '+[string]$_.Exception.Message)}
                try{$recoveryRestart=Invoke-StreetOpenClawGatewayReload -TimeoutSeconds 120 -Activity 'Restoring committed learner Gateway after rejected rollback';if(-not $recoveryRestart.Success){$recoveryErrors.Add('committed Gateway restart: '+[string]$recoveryRestart.Output)}}catch{$recoveryErrors.Add('committed Gateway restart: '+[string]$_.Exception.Message)}
            }
            if($recoveryErrors.Count -eq 0){
                $record.status='COMMITTED';$record.rollbackAvailable=$true;$record|Add-Member -NotePropertyName lastRollbackFailure -NotePropertyValue ($failure+' | committed state restored') -Force
                try{Write-StreetAdvisoryLearnerMigrationRecord -Path ([string]$status.RecordPath) -Record $record}catch{throw ('LEARNER_MIGRATION_FAILURE_EVIDENCE_PERSIST_FAILED: original='+$failure+' | persist='+$_.Exception.Message)}
                return [pscustomobject]@{Success=$false;Changed=$false;Detail=('Rollback was rejected after it started, but the committed replacement config/profile were restored exactly. No learner switch occurred. '+$failure);RecordPath=[string]$status.RecordPath}
            }
            $record.status='ROLLBACK_RECOVERY_INCOMPLETE';$record.rollbackAvailable=$false;$record|Add-Member -NotePropertyName lastRollbackFailure -NotePropertyValue ($failure+' | recoveryErrors='+($recoveryErrors -join '; ')) -Force
            try{Write-StreetAdvisoryLearnerMigrationRecord -Path ([string]$status.RecordPath) -Record $record}catch{throw ('LEARNER_MIGRATION_FAILURE_EVIDENCE_PERSIST_FAILED: original='+$failure+' | persist='+$_.Exception.Message)}
            return [pscustomobject]@{Success=$false;Changed=$true;Detail=('Rollback failed and the pre-rollback committed state could not be fully recovered. STOP and inspect the migration record before further Street Advisory work. '+$failure+' | '+($recoveryErrors -join '; '));RecordPath=[string]$status.RecordPath}
        }
        return [pscustomobject]@{Success=$false;Changed=$false;Detail=$failure;RecordPath=$(if($null -ne $status){[string]$status.RecordPath}else{''})}
    }finally{if($null -ne $workflowLock){Exit-StreetWorkflowLock -WorkflowLock $workflowLock}}
}

function Test-StreetAdvisoryLegacyHistoryAllowedForCurrentLearner {
    $learner=Get-StreetAdvisoryLearnerProfile
    return [bool](Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner)
}
