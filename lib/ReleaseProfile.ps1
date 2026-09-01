$script:StreetAdvisoryReleaseVersion = '18.9'
$script:StreetAdvisoryReleaseProfileRoot = $PSScriptRoot


function Get-StreetOllamaBaseUri {
    param([AllowEmptyString()][string]$HostValue='')
    $raw=if(-not [string]::IsNullOrWhiteSpace($HostValue)){$HostValue}else{[string]$env:OLLAMA_HOST}
    if([string]::IsNullOrWhiteSpace($raw)){return 'http://127.0.0.1:11434'}
    $candidate=([string]$raw).Trim().TrimEnd('/')
    if($candidate.StartsWith(':')){$candidate='127.0.0.1'+$candidate}
    if($candidate -notmatch '^[A-Za-z][A-Za-z0-9+.-]*://'){$candidate='http://'+$candidate}
    $uri=$null
    try{$uri=[System.Uri]$candidate}catch{throw ('OLLAMA_HOST is not a valid HTTP endpoint: '+$raw)}
    if($uri.Scheme -notin @('http','https')){throw ('OLLAMA_HOST must use http or https: '+$raw)}
    $builder=New-Object System.UriBuilder($uri)
    if($builder.Host -in @('0.0.0.0','::','[::]')){$builder.Host='127.0.0.1'}
    $builder.Path='';$builder.Query='';$builder.Fragment=''
    return $builder.Uri.AbsoluteUri.TrimEnd('/')
}

function Get-StreetAdvisoryReleaseProfile {
    return [pscustomobject]@{
        Version = $script:StreetAdvisoryReleaseVersion
        # OpenClaw addresses the model through alias deepseek / ollama/deepseek.
        # Ollama itself runs the locally retagged model as deepseek:latest.
        CertificationModel = 'deepseek'
        OllamaRuntimeTag = 'deepseek:latest'
        DeepSeekSourceModel = 'huihui_ai/deepseek-r1-abliterated:8b-llama-distill'
        CertificationProviderModel = 'ollama/deepseek'
        PreferredContextTokens = 50000
        QuickChatContextTokens = 50000
        QuickChatMaxOutputTokens = 512
        QuickChatTimeoutSeconds = 480
        # Keep the proven 50K context. Recovery reacts to a stalled runner rather than
        # silently reducing context. A no-first-chunk stall is detected early enough
        # to unload/reload the same 50K model and use the one allowed retry.
        QuickChatNoFirstChunkSeconds = 180
        QuickChatChunkStallSeconds = 120
        # Automated/controller role work bypasses OpenClaw's persistent workspace
        # bootstrap and streams the one current task directly through Ollama. This
        # prevents stale role/workspace context from dominating the current packet
        # and gives the controller real first-chunk/chunk-stall observability.
        ControllerWorkTransport = 'direct-ollama'
        # Phase-2 replaceable learner slot. Learner identity now comes from a small,
        # validated external profile initialized from the packaged default template.
        # Historical state/artifact schemas still use the compatibility key `street`.
        LearnerConfigSchemaVersion = 1
        LearnerObjectivePackSchemaVersion = 1
        LearnerObjectivePackRelativeRoot = 'data\objectives'
        LearnerDefaultProfileRelativePath = 'data\learner-profile.default.json'
        LearnerExternalProfileRelativePath = 'StreetAdvisoryAI\config\learner-profile.json'
        # v18.7 began learner-specific state isolation without moving legacy Street data; v18.8 adds packaged objective packs.
        # The default Street learner keeps the exact historic app root; alternate learners
        # receive a separate state namespace keyed by agent + objective.
        LearnerStateScopeSchemaVersion = 1
        LearnerScopedStateRelativeRoot = 'StreetAdvisoryAI\learner-scopes'
        LearnerMigrationSchemaVersion = 1
        LearnerMigrationRelativeRoot = 'StreetAdvisoryAI\learner-migrations'
        LearnerWorkspaceRelativeRoot = 'StreetAdvisoryAI\learner-workspaces'
        LearnerReplacementKnowledgePolicy = 'FRESH'
        ControllerDirectNoFirstChunkSeconds = 300
        ControllerDirectChunkStallSeconds = 180
        OllamaModelResetWaitSeconds = 20
        ModelThinkingDefault = 'off'
        ModelKeepAlive = '15m'
        AgentTimeoutSeconds = 0
        WebTimeoutSeconds = 0
        WebEvidenceSourceTarget = 3
        WebFetchCapabilityCacheMinutes = 30
        WebSourceExhaustionTopicSkips = 2
        MaxStudySectionPages = 18
        MaxStudySourceChars = 60000
        LearningManagerReviewEvery = 3
        RegularStreetReportsPerLouis = 3
        RegularLouisBatchesPerCaine = 3
        LearningIdleSeconds = 20
        LearningMaxConsecutiveFailures = 3
        RuntimeHeartbeatSeconds = 10
        OllamaWatchdogProbeSeconds = 10
        OllamaApiTimeoutSeconds = 8
        OllamaWatchdogFailureThreshold = 3
        OllamaWatchdogModelAbsenceThreshold = 12
        OllamaWatchdogRecoveryWaitSeconds = 30
        OllamaWatchdogPostRecoveryGraceSeconds = 15
        OllamaWatchdogTurnRetryCount = 1
        TransportTurnRetryCount = 1
        SilentReplyRetryCount = 1
        OllamaAutoRecovery = $true
        InferenceSlotPollSeconds = 2
        OpenClawTeardownGraceSeconds = 45
        # OpenClaw has independent provider, agent-run, and global stuck-session
        # ceilings. Street Advisory owns the task-specific watchdog, so these
        # framework ceilings are deliberately higher than the controller's 30-minute
        # maximum. This prevents a slow but healthy local Ollama turn from being
        # killed underneath the controller (including OpenClaw 2026.7.1-2's known
        # stuckSessionAbortMs/provider-timeout interaction).
        OpenClawProviderTimeoutSeconds = 2400
        OpenClawDefaultAgentTimeoutSeconds = 3600
        OpenClawStuckSessionWarnMs = 600000
        OpenClawStuckSessionAbortMs = 2400000
        OpenClawGatewayAbortTimeoutMs = 15000
        OpenClawGatewayAbortGraceSeconds = 8
        # Model loading/runner startup has its own bounded clock. If DeepSeek is
        # already resident, the substantive timer starts at request launch. If it is
        # cold, /api/ps starts the substantive timer when DeepSeek is positively seen.
        # No auxiliary sessions-list polling runs beside an active model turn.
        OpenClawModelStartupTimeoutSeconds = 300
        # Gateway --json reserves stdout for the final JSON response. It is therefore
        # invalid to treat a silent stdout file as token-by-token progress. The old
        # byte-growth watchdog is intentionally disabled; the model-startup, Ollama
        # health, and task-specific hard-turn watchdogs remain authoritative.
        OpenClawJsonOutputGrowthWatchdogEnabled = $false
        OpenClawHardTurnFloorSeconds = 600
        OpenClawHardTurnMultiplier = 2.0
        OpenClawHardTurnCeilingSeconds = 1800
        # Live T certification uses tiny synthetic prompts. Do not let one stuck
        # certification consume a production-scale 20-30 minute allowance. The
        # OpenClaw turn deadline aborts first; this outer watchdog is a backstop.
        SelfTestAgentTimeoutSeconds = 420
        SelfTestHardTurnFloorSeconds = 300
        SelfTestHardTurnCeilingSeconds = 480
        # Tiny decision/gate/missing-only/routing helpers should never inherit the
        # generic 10-30 minute substantive-turn watchdog. Five minutes is already
        # conservative for one bounded normalization/routing decision on the 8B model.
        QuickRoutingHardFloorSeconds = 300
        QuickRoutingHardCeilingSeconds = 300
        RoutineReviewerHardFloorSeconds = 300
        RoutineReviewerHardCeilingSeconds = 900
        RoutineManagerHardFloorSeconds = 300
        RoutineManagerHardCeilingSeconds = 900
        DeepAuditHardFloorSeconds = 900
        DeepAuditHardCeilingSeconds = 1800
        LouisDeepAuditEveryHours = 24
        CaineDeepAuditEveryHours = 168
        DeepAuditCandidateLimit = 100
        DeepAuditEvidenceMaxChars = 60000
        EvidenceLedgerMaxChars = 3000
        WebSynthesisEvidenceCharsPerSource = 4500
        WebSynthesisTargetWords = 900
        RoutineReviewEvidenceMaxChars = 10000
        AcceptedKnowledgeContextMaxChars = 6000
        AcceptedKnowledgeContextMaxItems = 5
        RoutineReviewCompactEvidenceChars = 2200
        RoutineReviewCompactReportChars = 2800
        RoutineReviewElevatedEvidenceChars = 4500
        RoutineReviewElevatedReportChars = 4500
        LegacyStandardBatchSize = 3
        # Model-facing archive excerpts are deliberately small; the controller keeps
        # a larger independent validation excerpt so speed does not weaken the hard
        # active-objective mission gate.
        LegacyStandardRecordMaxChars = 3200
        LegacyEasyBatchSize = 9
        LegacyEasyRecordMaxChars = 1100
        LegacyEasyLouisReviewMaxChars = 700
        LegacyValidationRecordMaxChars = 10000
        LegacyManagerRecordMaxChars = 3200
        LegacyManagerLouisReviewMaxChars = 700
        LegacyLouisHardFloorSeconds = 300
        LegacyLouisHardCeilingSeconds = 600
        LegacyCaineHardFloorSeconds = 300
        LegacyCaineHardCeilingSeconds = 600
        PdfTextCacheEnabled = $true
        CaineCommandBridgeEnabled = $true
        # R stops the owned turn first, then waits for a FRESH operator choice.
        # Drain key-repeat events before the post-stop R/Z/Q prompt so one physical
        # R press cannot accidentally cancel the newly retried turn.
        RestartDiagnosticDisplaySeconds = 0
        PostStopInputQuietMilliseconds = 1500
        PostStopInputDrainMaxMilliseconds = 5000
        OpenClawUtilityTimeoutSeconds = 45
        OpenClawWebCommandTimeoutSeconds = 120
        OpenClawUtilityStopGraceSeconds = 10
        OpenClawCpuProgressEpsilonSeconds = 0.05
        StopActiveTurnGraceSeconds = 20
        # Reject impossible future-dated global control markers and ignore any global
        # stop request that already existed before a new owned operation began.
        ControlRequestFutureSkewSeconds = 5
        OrphanAutoCleanup = $true
        OllamaSingleServerPolicy = $true
        OllamaSingleModelRunnerPolicy = $true
        OllamaNumParallel = 1
        OllamaMaxLoadedModels = 1
        OllamaForceVulkan = $true
        OllamaEnableIntegratedGpu = $true
        OllamaFlashAttention = $true
        OllamaKvCacheType = 'q4_0'
        OllamaNoCloud = $true
        OllamaRecoveryStopWaitSeconds = 12
        LocalModelLeanPreferred = $true
        ManagedBootstrapWarnChars = 12000
        ArchiveUnmanagedRoleBootstrap = $true
        ManagerRecentStreetMaxChars = 1200
        ManagerRecentLouisMaxChars = 1400
        ManagerRoutinePacketMaxChars = 7000
        ActiveCoachingMaxCharsPerAgent = 700
        ActiveCoachingMaxItemsPerAgent = 2
        # The learner's local 8B model is intentionally capped below the provider's 8K
        # ceiling. Automated learner work is a working brief, and a bounded generation
        # prevents a verbose/reasoning runaway from occupying the single inference
        # slot for an entire watchdog window. The 50K input context is unchanged.
        LearnerMaxOutputTokens = 3072
        # Backward-compatible alias for older state/tests and still-named workflow
        # parameters. New controller policy should prefer LearnerMaxOutputTokens.
        StreetMaxOutputTokens = 3072
        # Louis is primarily a reviewer/classifier. 3K output tokens is ample for
        # routine reviews and still leaves room for the rare deep audit, while
        # preventing a verbose local-model runaway from occupying the only slot.
        LouisMaxOutputTokens = 3072
        # Caine previously inherited the provider catalog's full 8K allowance.
        # Routine manager gates are short and that ceiling let a verbose local-model
        # runaway occupy the only inference lane for too long. 4K remains larger
        # than Street/Louis and is ample for consequential manager/deep-audit turns.
        CaineMaxOutputTokens = 4096
        TruncationRetryCount = 1
        PortablePathMaxChars = 248
    }
}



function Get-StreetAdvisoryObjectivePackRoot {
    $release=Get-StreetAdvisoryReleaseProfile
    $packRoot=Split-Path -Parent $script:StreetAdvisoryReleaseProfileRoot
    return [System.IO.Path]::GetFullPath((Join-Path $packRoot ([string]$release.LearnerObjectivePackRelativeRoot)))
}

function Get-StreetAdvisoryObjectivePackPath {
    param([Parameter(Mandatory=$true)][string]$ObjectiveId)
    $id=([string]$ObjectiveId).Trim().ToLowerInvariant()
    if($id -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Objective id is blank or invalid.'}
    $root=Get-StreetAdvisoryObjectivePackRoot
    $candidate=[System.IO.Path]::GetFullPath((Join-Path (Join-Path $root $id) 'objective.json'))
    $prefix=$root.TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))+[System.IO.Path]::DirectorySeparatorChar
    if(-not $candidate.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Objective-pack path escaped the packaged objective root: '+$candidate)}
    return $candidate
}

function New-StreetAdvisoryBoundedObjectiveRegex {
    param([Parameter(Mandatory=$true)][string]$Pattern,[Parameter(Mandatory=$true)][string]$Name)
    if([string]::IsNullOrWhiteSpace($Pattern) -or $Pattern.Length -gt 3000){throw ('Objective pack '+$Name+' is blank or too large.')}
    try{return (New-Object System.Text.RegularExpressions.Regex($Pattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase,[TimeSpan]::FromSeconds(1)))}
    catch{throw ('Objective pack '+$Name+' is not a valid bounded regex: '+$_.Exception.Message)}
}

function Test-StreetAdvisoryObjectiveRegex {
    param([Parameter(Mandatory=$true)][string]$Pattern,[Parameter(Mandatory=$true)][string]$Name)
    $rx=New-StreetAdvisoryBoundedObjectiveRegex -Pattern $Pattern -Name $Name
    try{[void]$rx.IsMatch('validation probe')}
    catch [System.Text.RegularExpressions.RegexMatchTimeoutException]{throw ('Objective pack '+$Name+' exceeded the one-second regex safety limit during validation.')}
    return $true
}

function ConvertTo-StreetAdvisoryObjectivePack {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [AllowEmptyString()][string]$ConfigPath='',
        [ValidateSet('package','candidate')][string]$Source='candidate'
    )
    if($null -eq $Config){throw 'Objective pack is empty.'}
    $allowed=@('schemaVersion','objectiveId','displayName','compatibilityRoleKey','missionLabel','missionSummary','directChatFocus','learnerMissionInstruction','reviewerMissionInstruction','managerMissionInstruction','domainRegex','leverRegex','missionTermsRegex','researchQuestionBank','alignmentStopWords','defaultSearchAnchor','sourceClassSuffixes','searchRules','schoolDataRelativePath')
    $unknown=@($Config.PSObject.Properties.Name|Where-Object{$_ -notin $allowed})
    if($unknown.Count -gt 0){throw ('Objective pack contains unsupported field(s): '+($unknown -join ', '))}
    foreach($required in $allowed){if($null -eq $Config.PSObject.Properties[$required]){throw ('Objective pack is missing required field: '+$required)}}
    $release=Get-StreetAdvisoryReleaseProfile
    $schema=0;try{$schema=[int]$Config.schemaVersion}catch{throw 'Objective pack schemaVersion must be an integer.'}
    if($schema -ne [int]$release.LearnerObjectivePackSchemaVersion){throw ('Unsupported objective-pack schemaVersion '+[string]$schema+'; expected '+[string]$release.LearnerObjectivePackSchemaVersion+'.')}
    $id=([string]$Config.objectiveId).Trim().ToLowerInvariant()
    if($id -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Objective pack objectiveId is blank or invalid.'}
    $display=([string]$Config.displayName).Trim();if([string]::IsNullOrWhiteSpace($display) -or $display.Length -gt 100 -or $display -match '[\r\n\t]'){throw 'Objective pack displayName must be 1-100 printable characters on one line.'}
    $compat=([string]$Config.compatibilityRoleKey).Trim().ToLowerInvariant();if($compat -ne 'street'){throw 'Current objective packs must retain compatibilityRoleKey=street while historical state/artifacts are still Street-compatible.'}
    foreach($name in @('missionLabel','missionSummary','directChatFocus','learnerMissionInstruction','reviewerMissionInstruction','managerMissionInstruction','defaultSearchAnchor','schoolDataRelativePath')){
        $value=([string]$Config.$name).Trim();if([string]::IsNullOrWhiteSpace($value)){throw ('Objective pack '+$name+' is blank.')};if($value.Length -gt 1800){throw ('Objective pack '+$name+' is unexpectedly large.')};if($name -notin @('missionSummary','learnerMissionInstruction','reviewerMissionInstruction','managerMissionInstruction') -and $value -match '[\r\n\t]'){throw ('Objective pack '+$name+' must be one line.')}
    }
    foreach($regexName in @('domainRegex','leverRegex','missionTermsRegex')){[void](Test-StreetAdvisoryObjectiveRegex -Pattern ([string]$Config.$regexName) -Name $regexName)}
    $questions=@($Config.researchQuestionBank|ForEach-Object{([string]$_).Trim()})
    if($questions.Count -lt 6 -or $questions.Count -gt 100 -or @($questions|Where-Object{[string]::IsNullOrWhiteSpace($_) -or $_.Length -lt 12 -or $_.Length -gt 600}).Count -gt 0 -or @($questions|Group-Object|Where-Object{$_.Count -gt 1}).Count -gt 0){throw 'Objective pack researchQuestionBank must contain 6-100 unique bounded questions.'}
    $stopWords=@($Config.alignmentStopWords|ForEach-Object{([string]$_).Trim().ToLowerInvariant()}|Where-Object{$_})
    if($stopWords.Count -lt 10 -or $stopWords.Count -gt 200 -or @($stopWords|Where-Object{$_ -notmatch '^[a-z0-9-]{1,40}$'}).Count -gt 0){throw 'Objective pack alignmentStopWords is invalid or unbounded.'}
    $sourceSuffixes=@($Config.sourceClassSuffixes|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})
    if($sourceSuffixes.Count -lt 1 -or $sourceSuffixes.Count -gt 8 -or @($sourceSuffixes|Where-Object{$_.Length -gt 120 -or $_ -match '[\r\n\t]'}).Count -gt 0){throw 'Objective pack sourceClassSuffixes is invalid or unbounded.'}
    $rules=New-Object 'System.Collections.Generic.List[object]'
    foreach($rule in @($Config.searchRules)){
        if($null -eq $rule){throw 'Objective pack contains an empty search rule.'}
        $ruleAllowed=@('triggerRegex','primary','secondary','anchor');$ruleUnknown=@($rule.PSObject.Properties.Name|Where-Object{$_ -notin $ruleAllowed});if($ruleUnknown.Count -gt 0){throw ('Objective search rule contains unsupported field(s): '+($ruleUnknown -join ', '))};foreach($field in $ruleAllowed){if($null -eq $rule.PSObject.Properties[$field]){throw ('Objective search rule is missing '+$field+'.')}}
        [void](Test-StreetAdvisoryObjectiveRegex -Pattern ([string]$rule.triggerRegex) -Name 'searchRules.triggerRegex')
        $primary=@($rule.primary|ForEach-Object{([string]$_).Trim()}|Where-Object{$_});$secondary=@($rule.secondary|ForEach-Object{([string]$_).Trim()}|Where-Object{$_});$anchor=([string]$rule.anchor).Trim()
        if([string]::IsNullOrWhiteSpace($anchor) -or $anchor.Length -gt 160 -or @($primary+$secondary|Where-Object{$_.Length -lt 8 -or $_.Length -gt 220 -or $_ -match '[\r\n\t]'}).Count -gt 0){throw 'Objective search rule contains an invalid anchor/query.'}
        $rules.Add([pscustomobject]@{TriggerRegex=[string]$rule.triggerRegex;Primary=@($primary);Secondary=@($secondary);Anchor=$anchor})
    }
    if($rules.Count -lt 1 -or $rules.Count -gt 40){throw 'Objective pack searchRules must contain 1-40 rules.'}
    $schoolRel=([string]$Config.schoolDataRelativePath).Trim()
    if([System.IO.Path]::IsPathRooted($schoolRel) -or $schoolRel -match '(^|[\\/])\.\.([\\/]|$)'){throw 'Objective pack schoolDataRelativePath must remain inside the package.'}
    return [pscustomobject]@{
        SchemaVersion=$schema;ObjectiveId=$id;DisplayName=$display;CompatibilityRoleKey=$compat;MissionLabel=([string]$Config.missionLabel).Trim();MissionSummary=([string]$Config.missionSummary).Trim();DirectChatFocus=([string]$Config.directChatFocus).Trim();LearnerMissionInstruction=([string]$Config.learnerMissionInstruction).Trim();ReviewerMissionInstruction=([string]$Config.reviewerMissionInstruction).Trim();ManagerMissionInstruction=([string]$Config.managerMissionInstruction).Trim();DomainRegex=[string]$Config.domainRegex;LeverRegex=[string]$Config.leverRegex;MissionTermsRegex=[string]$Config.missionTermsRegex;ResearchQuestionBank=@($questions);AlignmentStopWords=@($stopWords);DefaultSearchAnchor=([string]$Config.defaultSearchAnchor).Trim();SourceClassSuffixes=@($sourceSuffixes);SearchRules=@($rules|ForEach-Object{$_});SchoolDataRelativePath=$schoolRel;ConfigPath=[string]$ConfigPath;Source=$Source
    }
}

function Get-StreetAdvisoryObjectivePack {
    param([AllowEmptyString()][string]$ObjectiveId='')
    $id=([string]$ObjectiveId).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($id)){$learner=Get-StreetAdvisoryLearnerProfile;$id=[string]$learner.ObjectiveId}
    $path=Get-StreetAdvisoryObjectivePackPath -ObjectiveId $id
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Configured learner objective pack is not installed: '+$id+' | expected '+$path)}
    $raw=[System.IO.File]::ReadAllText($path,[System.Text.Encoding]::UTF8);if([string]::IsNullOrWhiteSpace($raw)){throw ('Objective pack is empty: '+$path)}
    try{$obj=$raw|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Objective pack is invalid JSON at '+$path+': '+$_.Exception.Message)}
    $resolved=ConvertTo-StreetAdvisoryObjectivePack -Config $obj -ConfigPath $path -Source 'package'
    if([string]$resolved.ObjectiveId -ne $id){throw ('Objective pack identity mismatch: directory requested '+$id+' but file declares '+[string]$resolved.ObjectiveId+'.')}
    return $resolved
}

function Resolve-StreetAdvisoryObjectivePackFile {
    param([Parameter(Mandatory=$true)][string]$RelativePath)
    $packRoot=Split-Path -Parent $script:StreetAdvisoryReleaseProfileRoot
    $rel=([string]$RelativePath).Trim();if([string]::IsNullOrWhiteSpace($rel) -or [System.IO.Path]::IsPathRooted($rel) -or $rel -match '(^|[\\/])\.\.([\\/]|$)'){throw 'Objective-pack referenced file must be a safe package-relative path.'}
    $root=[System.IO.Path]::GetFullPath($packRoot);$full=[System.IO.Path]::GetFullPath((Join-Path $root $rel));$prefix=$root.TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))+[System.IO.Path]::DirectorySeparatorChar
    if(-not $full.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Objective-pack referenced file escaped package root: '+$full)}
    return $full
}

function Get-StreetAdvisoryObjectiveMissionInstruction {
    param([ValidateSet('learner','reviewer','manager')][string]$Audience='learner',$ObjectivePack=$null)
    $objective=if($null -ne $ObjectivePack){$ObjectivePack}else{Get-StreetAdvisoryObjectivePack}
    switch($Audience){'learner'{return [string]$objective.LearnerMissionInstruction};'reviewer'{return [string]$objective.ReviewerMissionInstruction};'manager'{return [string]$objective.ManagerMissionInstruction}}
}

function Get-StreetAdvisoryLearnerDefaultProfilePath {
    $release=Get-StreetAdvisoryReleaseProfile
    $packRoot=Split-Path -Parent $script:StreetAdvisoryReleaseProfileRoot
    return [System.IO.Path]::GetFullPath((Join-Path $packRoot ([string]$release.LearnerDefaultProfileRelativePath)))
}

function Get-StreetAdvisoryLearnerConfigPath {
    param([AllowEmptyString()][string]$BasePath='')
    $release=Get-StreetAdvisoryReleaseProfile
    $base=([string]$BasePath).Trim()
    if([string]::IsNullOrWhiteSpace($base)){
        $base=if([string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[System.IO.Path]::GetTempPath()}else{[string]$env:LOCALAPPDATA}
    }
    return [System.IO.Path]::GetFullPath((Join-Path $base ([string]$release.LearnerExternalProfileRelativePath)))
}

function ConvertTo-StreetAdvisoryLearnerProfile {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [AllowEmptyString()][string]$ConfigPath='',
        [ValidateSet('package-default','external-config','candidate')][string]$Source='candidate'
    )
    if($null -eq $Config){throw 'Learner profile is empty.'}
    $allowed=@('schemaVersion','agentId','displayName','objectiveId','compatibilityRoleKey')
    $unknown=@($Config.PSObject.Properties.Name|Where-Object{$_ -notin $allowed})
    if($unknown.Count -gt 0){throw ('Learner profile contains unsupported field(s): '+($unknown -join ', '))}
    foreach($required in $allowed){if($null -eq $Config.PSObject.Properties[$required]){throw ('Learner profile is missing required field: '+$required)}}
    $release=Get-StreetAdvisoryReleaseProfile
    $schema=0
    try{$schema=[int]$Config.schemaVersion}catch{throw 'Learner profile schemaVersion must be an integer.'}
    if($schema -ne [int]$release.LearnerConfigSchemaVersion){throw ('Unsupported learner profile schemaVersion '+[string]$schema+'; expected '+[string]$release.LearnerConfigSchemaVersion+'.')}
    $agentId=([string]$Config.agentId).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($agentId) -or $agentId -notmatch '^[a-z0-9][a-z0-9_-]{0,47}$'){throw 'Learner agentId is blank or invalid. Use 1-48 lowercase letters, digits, underscore, or hyphen, starting with a letter/digit.'}
    if($agentId -in @('louis','caine')){throw 'Learner agentId cannot collide with permanent reviewer/manager ids.'}
    $display=([string]$Config.displayName).Trim()
    if([string]::IsNullOrWhiteSpace($display) -or $display.Length -gt 64 -or $display -match '[\r\n\t]'){throw 'Learner displayName must be 1-64 printable characters on one line.'}
    $objective=([string]$Config.objectiveId).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($objective) -or $objective -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Learner objectiveId is blank or invalid.'}
    $compat=([string]$Config.compatibilityRoleKey).Trim().ToLowerInvariant()
    if($compat -ne 'street'){throw 'The staged learner framework requires compatibilityRoleKey=street so existing state/history remains intact.'}
    $maxOutput=if($null -ne $release.PSObject.Properties['LearnerMaxOutputTokens']){[int]$release.LearnerMaxOutputTokens}else{[int]$release.StreetMaxOutputTokens}
    return [pscustomobject]@{
        SchemaVersion=$schema
        AgentId=$agentId
        DisplayName=$display
        ObjectiveId=$objective
        CompatibilityRoleKey=$compat
        MaxOutputTokens=$maxOutput
        StateScopeKey=(Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile ([pscustomobject]@{AgentId=$agentId;ObjectiveId=$objective}))
        ConfigPath=([string]$ConfigPath)
        Source=$Source
    }
}

function Get-StreetAdvisoryLearnerDefaultProfile {
    $path=Get-StreetAdvisoryLearnerDefaultProfilePath
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Packaged learner default profile is missing: '+$path)}
    $raw=[System.IO.File]::ReadAllText($path,[System.Text.Encoding]::UTF8)
    if([string]::IsNullOrWhiteSpace($raw)){throw ('Packaged learner default profile is empty: '+$path)}
    $obj=$null
    try{$obj=$raw|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Packaged learner default profile is invalid JSON: '+$_.Exception.Message)}
    return (ConvertTo-StreetAdvisoryLearnerProfile -Config $obj -ConfigPath $path -Source 'package-default')
}

function Initialize-StreetAdvisoryLearnerConfig {
    param([AllowEmptyString()][string]$ConfigPath='')
    $path=([string]$ConfigPath).Trim()
    if([string]::IsNullOrWhiteSpace($path)){$path=Get-StreetAdvisoryLearnerConfigPath}
    $path=[System.IO.Path]::GetFullPath($path)
    if(Test-Path -LiteralPath $path -PathType Leaf){return $path}
    if(Test-Path -LiteralPath $path){throw ('Learner config path exists but is not a file: '+$path)}
    $default=Get-StreetAdvisoryLearnerDefaultProfile
    $templatePath=Get-StreetAdvisoryLearnerDefaultProfilePath
    $raw=[System.IO.File]::ReadAllText($templatePath,[System.Text.Encoding]::UTF8).TrimEnd()+[Environment]::NewLine
    $dir=Split-Path -Parent $path
    if([string]::IsNullOrWhiteSpace($dir)){throw ('Learner config path has no parent directory: '+$path)}
    New-Item -ItemType Directory -Path $dir -Force|Out-Null
    $encoding=New-Object System.Text.UTF8Encoding($false)
    $tempPath=Join-Path $dir ('.learner-profile.'+[guid]::NewGuid().ToString('N')+'.tmp')
    try{
        [System.IO.File]::WriteAllText($tempPath,$raw,$encoding)
        try{[System.IO.File]::Move($tempPath,$path)}catch [System.IO.IOException]{if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw}}
    }finally{if(Test-Path -LiteralPath $tempPath -PathType Leaf){Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue}}
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Learner config initialization did not create the expected file: '+$path)}
    return $path
}

function Get-StreetAdvisoryLearnerProfile {
    param([AllowEmptyString()][string]$ConfigPath='')
    $path=Initialize-StreetAdvisoryLearnerConfig -ConfigPath $ConfigPath
    $raw=[System.IO.File]::ReadAllText($path,[System.Text.Encoding]::UTF8)
    if([string]::IsNullOrWhiteSpace($raw)){throw ('Learner configuration is empty: '+$path)}
    $obj=$null
    try{$obj=$raw|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Learner configuration is invalid JSON at '+$path+': '+$_.Exception.Message)}
    $learnerResolved=ConvertTo-StreetAdvisoryLearnerProfile -Config $obj -ConfigPath $path -Source 'external-config'
    $default=Get-StreetAdvisoryLearnerDefaultProfile
    $objectivePack=Get-StreetAdvisoryObjectivePack -ObjectiveId ([string]$learnerResolved.ObjectiveId)
    if([string]$learnerResolved.CompatibilityRoleKey -ne [string]$default.CompatibilityRoleKey -or [string]$objectivePack.CompatibilityRoleKey -ne [string]$learnerResolved.CompatibilityRoleKey){throw ('Learner/objective compatibilityRoleKey must remain '+[string]$default.CompatibilityRoleKey+' during the staged migration.')}
    $learnerResolved|Add-Member -NotePropertyName ObjectiveDisplayName -NotePropertyValue ([string]$objectivePack.DisplayName) -Force
    $learnerResolved|Add-Member -NotePropertyName ObjectivePackPath -NotePropertyValue ([string]$objectivePack.ConfigPath) -Force
    return $learnerResolved
}

function Get-StreetAdvisoryLearnerStateScopeKey {
    param($LearnerProfile=$null)
    $learner=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile}
    $agent=([string]$learner.AgentId).Trim().ToLowerInvariant()
    $objective=([string]$learner.ObjectiveId).Trim().ToLowerInvariant()
    if($agent -notmatch '^[a-z0-9][a-z0-9_-]{0,47}$' -or $objective -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Learner state scope cannot be formed from an invalid learner profile.'}
    # Keep future Windows state paths short and make the agent/objective pair collision-resistant.
    # The human-readable prefixes are diagnostic only; the hash is authoritative identity.
    $agentPrefix=if($agent.Length -gt 24){$agent.Substring(0,24)}else{$agent}
    $objectivePrefix=if($objective.Length -gt 24){$objective.Substring(0,24)}else{$objective}
    $identityBytes=[System.Text.Encoding]::UTF8.GetBytes($agent+"`n"+$objective)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$digest=$sha.ComputeHash($identityBytes)}finally{$sha.Dispose()}
    $identityHash=([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant().Substring(0,16)
    return ($agentPrefix+'--'+$objectivePrefix+'--'+$identityHash)
}

function Test-StreetAdvisoryLearnerUsesLegacyState {
    param($LearnerProfile=$null)
    $learner=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile}
    $default=Get-StreetAdvisoryLearnerDefaultProfile
    return (([string]$learner.AgentId).ToLowerInvariant() -eq ([string]$default.AgentId).ToLowerInvariant() -and ([string]$learner.ObjectiveId).ToLowerInvariant() -eq ([string]$default.ObjectiveId).ToLowerInvariant() -and ([string]$learner.CompatibilityRoleKey).ToLowerInvariant() -eq ([string]$default.CompatibilityRoleKey).ToLowerInvariant())
}

function Get-StreetAdvisoryLearnerScopedStateRoot {
    param($LearnerProfile=$null,[AllowEmptyString()][string]$BasePath='')
    $release=Get-StreetAdvisoryReleaseProfile
    $learner=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile}
    $base=([string]$BasePath).Trim()
    if([string]::IsNullOrWhiteSpace($base)){$base=if([string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[System.IO.Path]::GetTempPath()}else{[string]$env:LOCALAPPDATA}}
    $base=[System.IO.Path]::GetFullPath($base)
    $legacyRoot=[System.IO.Path]::GetFullPath((Join-Path $base 'StreetAdvisoryAI'))
    if(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner){return $legacyRoot}
    $scope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner
    $scopedBase=[System.IO.Path]::GetFullPath((Join-Path $base ([string]$release.LearnerScopedStateRelativeRoot)))
    return [System.IO.Path]::GetFullPath((Join-Path $scopedBase $scope))
}

function Get-StreetAdvisoryLearnerDocumentDropPath {
    param(
        [Parameter(Mandatory=$true)][string]$ManagerWorkspace,
        $LearnerProfile=$null
    )
    $workspace=[System.IO.Path]::GetFullPath($ManagerWorkspace)
    $learner=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile}
    $root=[System.IO.Path]::GetFullPath((Join-Path $workspace 'document-dropbox'))
    if(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner){return $root}
    $scope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner
    return [System.IO.Path]::GetFullPath((Join-Path (Join-Path $root 'learner-scopes') $scope))
}

function Get-StreetAdvisoryRequiredAgentIds {
    param($LearnerProfile=$null)
    $learner=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile}
    return @([string]$learner.AgentId,'louis','caine')
}

function Get-StreetAdvisoryRoleForAgentId {
    param(
        [Parameter(Mandatory=$true)][string]$AgentId,
        $LearnerProfile=$null
    )
    $id=([string]$AgentId).Trim().ToLowerInvariant()
    $learnerProfile=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile}
    $learner=([string]$learnerProfile.AgentId).ToLowerInvariant()
    if($id -eq $learner){return 'street'}
    if($id -eq 'louis'){return 'louis'}
    if($id -eq 'caine'){return 'caine'}
    return ''
}

function Get-StreetAdvisoryRoleDisplayName {
    param(
        [Parameter(Mandatory=$true)][ValidateSet('street','learner','louis','caine')][string]$Role,
        $LearnerProfile=$null
    )
    if($Role -in @('street','learner')){$learnerResolved=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile};return [string]$learnerResolved.DisplayName}
    if($Role -eq 'louis'){return 'Louis'}
    return 'Caine'
}


function Get-StreetAdvisoryAgentEfficiencyProfile {
    param([Parameter(Mandatory=$true)][ValidateSet('street','learner','louis','caine')][string]$Role)
    $release=Get-StreetAdvisoryReleaseProfile
    $semanticRole=if($Role -eq 'learner'){'street'}else{$Role}
    switch($semanticRole){
        'street' {
            return [pscustomobject]@{
                Role='street'
                Skills=@('street-advisory-research')
                ToolProfile='minimal'
                AlsoAllow=@('read','web_search','web_fetch')
                MaxOutputTokens=if($null -ne $release.PSObject.Properties['LearnerMaxOutputTokens']){[int]$release.LearnerMaxOutputTokens}else{[int]$release.StreetMaxOutputTokens}
            }
        }
        'louis' {
            return [pscustomobject]@{
                Role='louis'
                Skills=@('street-advisory-peer-review')
                ToolProfile='minimal'
                AlsoAllow=@('read')
                MaxOutputTokens=[int]$release.LouisMaxOutputTokens
            }
        }
        'caine' {
            return [pscustomobject]@{
                Role='caine'
                # Caine's responsibility to improve the system is permanent in his
                # managed role block. The detailed improvement protocol is injected
                # only on the staged post-audit review turn, so it does not consume
                # skill metadata on every routine Caine turn.
                Skills=@('street-advisory-proactive')
                ToolProfile='minimal'
                AlsoAllow=@('read','write')
                MaxOutputTokens=[int]$release.CaineMaxOutputTokens
            }
        }
    }
}
