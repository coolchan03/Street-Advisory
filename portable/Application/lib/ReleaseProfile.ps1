$script:StreetAdvisoryReleaseVersion = '25.9'
$script:StreetAdvisoryReleaseProfileRoot = $PSScriptRoot


function Read-StreetReleaseProfileTextBounded {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(1,16777216)][int]$MaximumBytes=1048576,
        [string]$Description='Street release/profile input'
    )
    # F145: Open the real file handle; Test-Path can return a transient false
    # on a busy P: portable volume. Never use cached or unverified profile bytes.
    for($attempt=1;$attempt -le 6;$attempt++){
        $stream=$null
        try{
            $share=[System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
            $stream=[System.IO.File]::Open($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,$share)
            $length=[int64]$stream.Length
            if($length -gt [int64]$MaximumBytes){throw ('RELEASE_PROFILE_INPUT_TOO_LARGE: '+$Description+' is '+[string]$length+' bytes; maximum is '+[string]$MaximumBytes+'. Path='+$Path)}
            $bytes=[byte[]]::new([int]$length)
            $offset=0
            while($offset -lt $bytes.Length){
                $read=$stream.Read($bytes,$offset,$bytes.Length-$offset)
                if($read -le 0){break}
                $offset+=$read
            }
            if($offset -ne $bytes.Length){throw ([IO.IOException]::new('RELEASE_PROFILE_INPUT_SHORT_READ: '+$Description+' changed while reading '+$Path))}
            return [Text.Encoding]::UTF8.GetString($bytes)
        }catch{
            $failure=$_.Exception
            if($failure.InnerException -is [IO.IOException]){$failure=$failure.InnerException}
            if($failure -isnot [IO.IOException]){throw}
            if($attempt -ge 6){
                if($failure -is [IO.FileNotFoundException] -or $failure -is [IO.DirectoryNotFoundException]){throw ($Description+' is missing: '+$Path)}
                throw ($Description+' is unavailable after bounded I/O retries at '+$Path+': '+$failure.Message)
            }
            Start-Sleep -Milliseconds ([Math]::Min(2500,250*$attempt*$attempt))
        }finally{if($null -ne $stream){$stream.Dispose()}}
    }
}

function Read-StreetReleaseProfileJsonBounded {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(1,16777216)][int]$MaximumBytes=1048576,
        [string]$Description='Street release/profile JSON'
    )
    $raw=Read-StreetReleaseProfileTextBounded -Path $Path -MaximumBytes $MaximumBytes -Description $Description
    if([string]::IsNullOrWhiteSpace($raw)){throw ($Description+' is empty: '+$Path)}
    try{return ($raw|ConvertFrom-Json -ErrorAction Stop)}catch{throw ($Description+' is invalid JSON: '+$Path+' | '+$_.Exception.Message)}
}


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

function Get-StreetAdvisoryLegacyStateBase {
    if(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){return [System.IO.Path]::GetFullPath([string]$env:LOCALAPPDATA)}
    if(-not[string]::IsNullOrWhiteSpace([string]$env:XDG_DATA_HOME)){return [System.IO.Path]::GetFullPath([string]$env:XDG_DATA_HOME)}
    $userHomePath=[Environment]::GetFolderPath('UserProfile');if([string]::IsNullOrWhiteSpace($userHomePath)){$userHomePath=[string]$env:HOME}
    if(-not[string]::IsNullOrWhiteSpace($userHomePath)){return [System.IO.Path]::GetFullPath((Join-Path $userHomePath '.local/share'))}
    return [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
}

function Get-StreetAdvisoryHome {
    param([AllowEmptyString()][string]$Path='')
    $candidate=([string]$Path).Trim()
    if([string]::IsNullOrWhiteSpace($candidate)){$candidate=([string]$env:STREET_ADVISORY_HOME).Trim()}
    if([string]::IsNullOrWhiteSpace($candidate)){$candidate=Join-Path (Get-StreetAdvisoryLegacyStateBase) 'StreetAdvisoryAI'}
    $candidate=[Environment]::ExpandEnvironmentVariables($candidate)
    return [System.IO.Path]::GetFullPath($candidate)
}

function Get-StreetAdvisoryHomeRelativePath {
    param([Parameter(Mandatory=$true)][string]$RelativePath)
    $relative=([string]$RelativePath).Trim().TrimStart([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    if([string]::IsNullOrWhiteSpace($relative) -or [System.IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)'){throw 'Street Advisory home-relative path is invalid.'}
    return [System.IO.Path]::GetFullPath((Join-Path (Get-StreetAdvisoryHome) $relative))
}

function Get-StreetAdvisoryBaseReleaseProfile {
    return [pscustomobject]@{
        Version = $script:StreetAdvisoryReleaseVersion
        # F146 identifies this patch build without changing the certified v25.9 schemas.
        BuildRevision = 'F151'
        DisplayVersion = 'v26.3-F151'
        ProductVersion = '26.3'
        CompatibilityRevision = 'AUTO-REMEDIATED-F83-PORTABLE'
        # OpenClaw addresses the model through alias deepseek / ollama/deepseek.
        # Ollama itself runs the locally retagged model as deepseek:latest.
        CertificationModel = 'deepseek'
        OllamaRuntimeTag = 'deepseek:latest'
        DeepSeekSourceModel = 'deepseek-q5:latest'
        CertificationProviderModel = 'ollama/deepseek'
        PreferredContextTokens = 50000
        # 50K remains the certified maximum while normal turns allocate 32K.
        # A deterministic packet-size/workflow selector escalates only when useful.
        AdaptiveStandardContextTokens = 32000
        AdaptiveExtendedContextTokens = 50000
        AdaptiveContextSafetyReserveTokens = 4096
        AdaptiveContextExtendedTriggerTokens = 24000
        AdaptiveContextMaximumRequiredTokens = 46000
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
        # R3 model-profile boundary. The legacy release-profile model properties are
        # projected from this independently configurable profile so existing runtime
        # callers remain compatible while model identity is no longer hard-coded.
        ModelProfileSchemaVersion = 1
        ModelDefaultProfileRelativePath = 'data\model-profile.default.json'
        ModelExternalProfileRelativePath = 'StreetAdvisoryAI\config\model-profile-r3.json'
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
        # Q5 8B can spend materially longer in model load/prompt prefill on a
        # 50K desktop context. Web synthesis keeps the 20-minute hard ceiling but
        # gets a wider first-chunk allowance to avoid false five-minute stalls.
        WebResearchNoFirstChunkSeconds = 420
        ControllerDirectChunkStallSeconds = 180
        OllamaModelResetWaitSeconds = 20
        ModelThinkingDefault = 'off'
        ModelKeepAlive = '15m'
        AgentTimeoutSeconds = 0
        WebTimeoutSeconds = 0
        # F137: search quota is limited and learning runs in a loop, so each question uses at
        # most 3 sources. Two is accepted, but such answers go into the open-questions ledger
        # so the question is revisited later with new sources.
        WebEvidenceSourceMinimum = 2
        WebEvidenceSourceTarget = 3
        WebEvidenceSourceMaximum = 3
        WebComplexEvidenceSourceTarget = 3
        WebComplexEvidenceSourceMaximum = 3
        WebFetchCapabilityCacheMinutes = 30
        WebSourceExhaustionTopicSkips = 2
        WebSourceLimitedCooldownHours = 24
        # F130: successful URLs remain in the immutable provenance ledger, but ordinary
        # completed sources become eligible again after a bounded cooldown so mature
        # learners do not permanently exhaust evergreen research results.
        WebCompletedUrlReuseCooldownDays = 7
        # Credentialed search engines are rescue capacity, not a per-query multiplier.
        # Each credentialed provider is limited independently in a rolling 24-hour window.
        # Exa + Brave + Tavily therefore provide at most 300 emergency searches per rolling day.
        WebSearchCredentialedRescueMaxQueriesPerProvider = 1
        WebSearchCredentialedRollingLimitPerProvider = 100
        WebSearchCredentialedRollingWindowHours = 24
        MaxStudySectionPages = 18
        MaxStudySourceChars = 120000
        LearningManagerReviewEvery = 3
        RegularStreetReportsPerLouis = 3
        RegularLouisBatchesPerCaine = 3
        LearningIdleSeconds = 20
        LearningMaxConsecutiveFailures = 3
        # Long-run (24h+) survival: a streak of unclassified/transient failures enters an escalating cooldown instead of ending the controller.
        LearningFailureCooldownBaseSeconds = 300
        LearningFailureCooldownMaxSeconds = 3600
        LearningMaxFailureCooldownRounds = 24
        # Wall-clock ceilings for native children so a hung PDF tool or web child cannot block a 24h run forever (0 disables).
        LearningNativeToolTimeoutSeconds = 900
        LearningWebChildTimeoutSeconds = 7200
        InferenceSlotMaxWaitSeconds = 1800
        RunHealthIntervalSeconds = 3600
        ArtifactRetentionDays = 30
        ArtifactRetentionKeepNewest = 300
        RuntimeHeartbeatSeconds = 10
        ReliabilityDiskLowBytes = 2147483648
        ReliabilityDiskCriticalBytes = 536870912
        ReliabilityMemoryLowBytes = 2147483648
        ReliabilityMemoryCriticalBytes = 268435456
        ReliabilityMemoryLowPercent = 25
        ReliabilityMemoryCriticalPercent = 2
        ReliabilityModelAdmissionWaitSeconds = 120
        ReliabilityModelAdmissionSampleSeconds = 5
        ReliabilityModelAdmissionHealthySamples = 2
        ReliabilityMemoryResumeMarginBytes = 536870912
        ReliabilityDiskResumeMarginBytes = 536870912
        ReliabilityResourcePressureRetrySeconds = 60
        HotWebReportLimit = 256
        WebSourceHotHistoryLimit = 2048
        ReliabilityHeartbeatStaleSeconds = 180
        ReliabilityProviderFailureThreshold = 2
        ReliabilityProviderCooldownSeconds = 300
        ReliabilityProviderCooldownMaxSeconds = 1800
        ReliabilityFailureFingerprintLimit = 2
        ReliabilitySourceLimitedDelayMaxSeconds = 900
        OllamaWatchdogProbeSeconds = 10
        OllamaApiTimeoutSeconds = 8
        OllamaWatchdogFailureThreshold = 3
        OllamaWatchdogModelAbsenceThreshold = 12
        OllamaWatchdogRecoveryWaitSeconds = 90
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
        SelfTestAgentTimeoutSeconds = 900
        SelfTestHardTurnFloorSeconds = 600
        SelfTestHardTurnCeilingSeconds = 900
        # The 50K long-context certification is intentionally much heavier than
        # compact self-test prompts. It gets its own bounded clock so a healthy cold
        # 39K-token prompt evaluation is not misclassified by the 300s compact-test floor.
        # Long-context certification separates configured 50K capacity from
        # practical retention and near-limit first-token performance. The default
        # overnight gate proves substantial retained context progressively; the
        # expensive near-limit probe is diagnostic-only unless explicitly requested.
        # The model has proven real marker retention above 10K actual prompt tokens on the
        # target laptop. Larger prompts can spend many minutes before the first token even
        # though the 50K runner is healthy. Release gating therefore uses measured
        # prompt_eval_count, while larger tiers are reported separately as performance.
        LongContextMinimumProvenTokens = 10000
        LongContextExtendedPerformanceMinimumTokens = 16000
        LongContextPracticalTimeoutSeconds = 600
        LongContextPracticalHardFloorSeconds = 420
        LongContextPracticalHardCeilingSeconds = 600
        LongContextPracticalNoFirstChunkSeconds = 360
        LongContextPracticalChunkStallSeconds = 120
        LongContextNearLimitTimeoutSeconds = 1200
        LongContextStressTimeoutSeconds = 1200
        LongContextStressHardFloorSeconds = 900
        LongContextStressHardCeilingSeconds = 1200
        LongContextStressNoFirstChunkSeconds = 900
        LongContextStressChunkStallSeconds = 240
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
        # Deep audits are time-based, but they are checked only when Street Advisory
        # completes normal work. Nothing runs in the background while the laptop/program is
        # closed. If a role is overdue when work resumes, it runs at most one audit and then
        # starts a fresh interval from that completed audit.
        LouisDeepAuditHours = 24
        CaineDeepAuditHours = 72
        DeepAuditFailureRetryHours = 6
        DeepAuditCandidateLimit = 100
        DeepAuditEvidenceMaxChars = 60000
        EvidenceLedgerMaxChars = 3000
        WebSynthesisEvidenceCharsPerSource = 4500
        WebComplexSynthesisEvidenceCharsPerSource = 6000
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
        # Q5 8B at 50K can spend several minutes in load/prefill before the first
        # streamed token on archive batches. Keep the review bounded, but do not
        # misclassify a healthy slow prefill as the old five-minute timeout.
        LegacyLouisNoFirstChunkSeconds = 420
        LegacyLouisHardFloorSeconds = 600
        LegacyLouisHardCeilingSeconds = 900
        # Caine's packet is intentionally tiny, but Q5 8B can still spend several
        # minutes loading/prefilling at 50K. Keep the manager gate concise while
        # allowing the same cold-start window proven necessary for archive review.
        LegacyCaineNoFirstChunkSeconds = 420
        LegacyCaineHardFloorSeconds = 600
        LegacyCaineHardCeilingSeconds = 720
        PdfTextCacheEnabled = $true
        CaineCommandBridgeEnabled = $true
        # R stops the owned turn first, then waits for a FRESH operator choice.
        # Drain key-repeat events before the post-stop R/Z/Q prompt so one physical
        # R press cannot accidentally cancel the newly retried turn.
        RestartDiagnosticDisplaySeconds = 0
        PostStopInputQuietMilliseconds = 1500
        PostStopInputDrainMaxMilliseconds = 5000
        # F131: cold `plugins list --json` on exFAT USB pages in large plugin module
        # files (observed exa cold-import ~93s inside the gateway; the same tree is
        # read by the preflight). A 45s preflight times out, warms nothing, and leaks
        # the killed process descendants. The preflight cap is 180s, so grant the full
        # practical budget: it completes, warms the OS page cache for the gateway's own
        # plugin load, and returns green instead of timing out.
        OpenClawUtilityTimeoutSeconds = 175
        # Safety-critical `openclaw config validate` can load active schemas,
        # plugins, and provider metadata. Physical F65 required more than 120s on
        # the certified laptop, so keep one shared 240s bound instead of false-
        # failing healthy cold starts. Portable timing can still scale this bound.
        # Validation remains fail-closed and never becomes unbounded.
        OpenClawConfigValidationTimeoutSeconds = 240
        # F70: portable Ollama readiness is split from model cold-load/generation.
        # /api/version proves the owned server is alive; the USB model-store contract
        # proves the required tag exists on disk; the subsequent 600-second generation
        # proof remains authoritative for actual model usability. /api/tags is diagnostic
        # evidence and gets a short grace period rather than being a single fatal gate.
        PortableOllamaApiReadyTimeoutSeconds = 180
        PortableOllamaApiReadyTimeoutMaximumSeconds = 360
        PortableOllamaApiProbeTimeoutSeconds = 3
        PortableOllamaModelListGraceSeconds = 30
        # F68: the physical F67 run reached the dashboard child but the original 30-second
        # first-menu deadline killed an otherwise-live dashboard during USB/source initialization.
        # Keep a shared bounded contract rather than a magic launcher literal.
        PortableDashboardReadyTimeoutSeconds = 420
        PortableDashboardReadyTimeoutMaximumSeconds = 900
        OpenClawWebCommandTimeoutSeconds = 120
        OpenClawUtilityStopGraceSeconds = 10
        OpenClawUtilityRecoveryRetrySeconds = 10
        # R4: cleanup recovery gets only a short fast window. The third
        # consecutive pending check may recycle the owned kill-on-close Job
        # Object when no model turn or unrelated utility is active. Continued
        # failure becomes a quiet degraded wait instead of a 10-second spam loop.
        OpenClawUtilityRecoveryFastAttempts = 3
        OpenClawUtilityJobRecycleAttempt = 3
        OpenClawUtilityRecoveryDegradedRetrySeconds = 120
        OpenClawUtilityRecoveryDegradedLogEveryAttempts = 30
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
        # Q5 remains certified through 50K. These values control diagnosis/recovery and
        # timing only; adaptive 32K/50K selection is based on packet need, never GPU chasing.
        OllamaGpuPrewarmTimeoutSeconds = 900
        OllamaGpuPrewarmNoFirstChunkSeconds = 600
        ProcessorTimingGpuHeavyMinPercent = 70
        ProcessorTimingMixedMinPercent = 20
        ProcessorTimingMixedMultiplier = 1.25
        ProcessorTimingCpuMultiplier = 1.75
        ProcessorTimingColdStartMultiplier = 1.50
        ProcessorTimingNoFirstChunkCeilingSeconds = 1200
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
        # slot for an entire watchdog window. Input context is selected adaptively at 32K or 50K.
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
        # Classic Win32 keeps a stricter directory-creation budget (MAX_PATH-12) than file I/O.
        PortablePathMaxChars = 248
        PortableFilePathMaxChars = 259
        # OpenClaw payload leaves can legitimately exceed classic MAX_PATH. Street handles
        # those exact-tree data files only through explicit Unicode extended-length I/O;
        # their parent directories still obey PortablePathMaxChars.
        PortableExtendedFilePathMaxChars = 512
    }
}

function Test-StreetAdvisoryModelIdentifier {
    param([Parameter(Mandatory=$true)][string]$Value,[Parameter(Mandatory=$true)][string]$Name)
    $candidate=([string]$Value).Trim()
    if([string]::IsNullOrWhiteSpace($candidate) -or $candidate.Length -gt 256 -or $candidate -match '[\r\n\t ]'){throw ($Name+' must be a non-empty one-line Ollama model identifier without spaces.')}
    if($candidate -notmatch '^[A-Za-z0-9][A-Za-z0-9._/-]*(?::[A-Za-z0-9][A-Za-z0-9._-]*)?$'){throw ($Name+' contains unsupported characters: '+$candidate)}
    return $candidate
}

function Get-StreetAdvisoryModelDefaultProfilePath {
    $release=Get-StreetAdvisoryBaseReleaseProfile
    $packRoot=Split-Path -Parent $script:StreetAdvisoryReleaseProfileRoot
    return [System.IO.Path]::GetFullPath((Join-Path $packRoot ([string]$release.ModelDefaultProfileRelativePath)))
}

function Get-StreetAdvisoryModelConfigPath {
    param([AllowEmptyString()][string]$BasePath='')
    $release=Get-StreetAdvisoryBaseReleaseProfile
    $base=([string]$BasePath).Trim()
    if([string]::IsNullOrWhiteSpace($base)){return (Get-StreetAdvisoryHomeRelativePath -RelativePath 'config\model-profile-r3.json')}
    return [System.IO.Path]::GetFullPath((Join-Path ([System.IO.Path]::GetFullPath($base)) ([string]$release.ModelExternalProfileRelativePath)))
}

function ConvertTo-StreetAdvisoryModelProfile {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [AllowEmptyString()][string]$ConfigPath='',
        [ValidateSet('package-default','external-config','candidate','tier-override')][string]$ProfileSource='candidate'
    )
    if($null -eq $Config){throw 'Model profile is empty.'}
    $allowed=@('schemaVersion','provider','alias','runtimeModel','sourceModel','providerModel','contextTokens','thinkingDefault','keepAlive')
    $unknown=@($Config.PSObject.Properties.Name|Where-Object{$_ -notin $allowed})
    if($unknown.Count -gt 0){throw ('Model profile contains unsupported field(s): '+($unknown -join ', '))}
    foreach($required in $allowed){if($null -eq $Config.PSObject.Properties[$required]){throw ('Model profile is missing required field: '+$required)}}
    $release=Get-StreetAdvisoryBaseReleaseProfile
    $schema=0
    try{$schema=[int]$Config.schemaVersion}catch{throw 'Model profile schemaVersion must be an integer.'}
    if($schema -ne [int]$release.ModelProfileSchemaVersion){throw ('Unsupported model profile schemaVersion '+[string]$schema+'; expected '+[string]$release.ModelProfileSchemaVersion+'.')}
    $provider=([string]$Config.provider).Trim().ToLowerInvariant()
    if($provider -ne 'ollama'){throw ('Unsupported model provider: '+$provider+'. Current production provider is ollama.')}
    $alias=Test-StreetAdvisoryModelIdentifier -Value ([string]$Config.alias) -Name 'Model alias'
    $runtimeModel=Test-StreetAdvisoryModelIdentifier -Value ([string]$Config.runtimeModel) -Name 'Runtime model'
    # IMPORTANT: this local name must never be shortened to $source. PowerShell variable
    # names are case-insensitive, and the v19.9-R2 startup regression was caused by a
    # model string colliding with a validated profile-source variable named $Source.
    $modelSource=Test-StreetAdvisoryModelIdentifier -Value ([string]$Config.sourceModel) -Name 'Source model'
    $providerModel=([string]$Config.providerModel).Trim()
    if([string]::IsNullOrWhiteSpace($providerModel) -or $providerModel.Length -gt 272 -or $providerModel -match '[\r\n\t ]' -or -not $providerModel.StartsWith('ollama/',[System.StringComparison]::OrdinalIgnoreCase)){throw 'providerModel must be a one-line ollama/<model> reference.'}
    [void](Test-StreetAdvisoryModelIdentifier -Value $providerModel.Substring(7) -Name 'Provider model')
    $contextTokens=0
    try{$contextTokens=[int]$Config.contextTokens}catch{throw 'Model contextTokens must be an integer.'}
    if($contextTokens -lt 1024 -or $contextTokens -gt 262144){throw 'Model contextTokens must be between 1024 and 262144.'}
    $thinking=([string]$Config.thinkingDefault).Trim().ToLowerInvariant()
    if($thinking -notin @('off','on')){throw 'Model thinkingDefault must be off or on.'}
    $keepAlive=([string]$Config.keepAlive).Trim()
    if([string]::IsNullOrWhiteSpace($keepAlive) -or $keepAlive.Length -gt 32 -or $keepAlive -match '[\r\n\t]'){throw 'Model keepAlive must be a non-empty one-line value of at most 32 characters.'}
    return [pscustomobject]@{
        SchemaVersion=$schema
        Provider=$provider
        Alias=$alias
        RuntimeModel=$runtimeModel
        SourceModel=$modelSource
        ProviderModel=$providerModel
        ContextTokens=$contextTokens
        ThinkingDefault=$thinking
        KeepAlive=$keepAlive
        ConfigPath=([string]$ConfigPath)
        ProfileSource=$ProfileSource
    }
}

function Get-StreetAdvisoryModelDefaultProfile {
    $path=Get-StreetAdvisoryModelDefaultProfilePath
    # Read the actual file handle with bounded retries; a transient Test-Path false
    # must not turn a present, immutable packaged profile into a startup failure.
    $obj=$null
    try{$obj=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 1048576 -Description 'packaged model default profile'}catch{throw ('Packaged model default profile is invalid or oversized: '+$_.Exception.Message)}
    return (ConvertTo-StreetAdvisoryModelProfile -Config $obj -ConfigPath $path -ProfileSource 'package-default')
}

function Initialize-StreetAdvisoryModelConfig {
    param([AllowEmptyString()][string]$ConfigPath='')
    $path=([string]$ConfigPath).Trim()
    if([string]::IsNullOrWhiteSpace($path)){$path=Get-StreetAdvisoryModelConfigPath}
    $path=[System.IO.Path]::GetFullPath($path)
    if(Test-Path -LiteralPath $path -PathType Leaf){return $path}
    if(Test-Path -LiteralPath $path){throw ('Model config path exists but is not a file: '+$path)}
    $templatePath=Get-StreetAdvisoryModelDefaultProfilePath
    [void](Get-StreetAdvisoryModelDefaultProfile)
    $raw=(Read-StreetReleaseProfileTextBounded -Path $templatePath -MaximumBytes 1048576 -Description 'packaged model default profile template').TrimEnd()+[Environment]::NewLine
    $dir=Split-Path -Parent $path
    if([string]::IsNullOrWhiteSpace($dir)){throw ('Model config path has no parent directory: '+$path)}
    New-Item -ItemType Directory -Path $dir -Force|Out-Null
    $encoding=New-Object System.Text.UTF8Encoding($false)
    $tempPath=Join-Path $dir ('.model-profile.'+[guid]::NewGuid().ToString('N')+'.tmp')
    try{
        [System.IO.File]::WriteAllText($tempPath,$raw,$encoding)
        try{[System.IO.File]::Move($tempPath,$path)}catch [System.IO.IOException]{if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw}}
    }finally{if(Test-Path -LiteralPath $tempPath -PathType Leaf){Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue}}
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Model config initialization did not create the expected file: '+$path)}
    return $path
}

function Get-StreetAdvisoryModelProfile {
    param([AllowEmptyString()][string]$ConfigPath='',[switch]$Initialize)
    $path=([string]$ConfigPath).Trim()
    if([string]::IsNullOrWhiteSpace($path)){$path=Get-StreetAdvisoryModelConfigPath}
    $path=[System.IO.Path]::GetFullPath($path)
    if($Initialize){$path=Initialize-StreetAdvisoryModelConfig -ConfigPath $path}
    $obj=$null
    try{$obj=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 1048576 -Description 'model configuration'}
    catch{
        # Only a persistently absent external config selects the packaged default.
        # An inaccessible/invalid existing config remains fail-closed, never silently downgraded.
        if(([string]$_.Exception.Message).StartsWith('model configuration is missing: ',[StringComparison]::Ordinal)){return (Get-StreetAdvisoryModelDefaultProfile)}
        throw ('Model configuration is invalid or oversized at '+$path+': '+$_.Exception.Message)
    }
    return (ConvertTo-StreetAdvisoryModelProfile -Config $obj -ConfigPath $path -ProfileSource 'external-config')
}

function Get-StreetAdvisoryModelTierCatalog {
    # F137: model tiers for slow or low-memory computers (data\model-tiers.json).
    $packRoot=Split-Path -Parent $script:StreetAdvisoryReleaseProfileRoot
    $path=[System.IO.Path]::GetFullPath((Join-Path $packRoot 'data\model-tiers.json'))
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    $obj=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 1048576 -Description 'model tier catalog'
    if([int]$obj.schemaVersion -ne 1){throw ('Unsupported model tier catalog schema '+[string]$obj.schemaVersion)}
    $obj|Add-Member -NotePropertyName Path -NotePropertyValue $path -Force
    return $obj
}

function Get-StreetAdvisoryModelTierDefinition {
    param([Parameter(Mandatory=$true)][string]$Tier)
    $id=([string]$Tier).Trim().ToUpperInvariant()
    $catalog=Get-StreetAdvisoryModelTierCatalog
    if($null -eq $catalog){return $null}
    foreach($t in @($catalog.tiers)){if(([string]$t.id).ToUpperInvariant() -ceq $id){$t|Add-Member -NotePropertyName Path -NotePropertyValue ([string]$catalog.Path) -Force;return $t}}
    return $null
}

function Get-StreetAdvisoryActiveModelTier {
    $tier=([string]$env:STREET_ADVISORY_MODEL_TIER).Trim().ToUpperInvariant()
    if($tier -notmatch '^T[1-4]$'){return 'T1'}
    return $tier
}

function Get-StreetAdvisoryActiveModelProfile {
    param([AllowEmptyString()][string]$ConfigPath='',[switch]$Initialize)
    $base=Get-StreetAdvisoryModelProfile -ConfigPath $ConfigPath -Initialize:$Initialize
    # F137: the portable launcher sets STREET_ADVISORY_MODEL_TIER for this session only.
    # T1 (or unset) is the normal configured model; T2-T4 come from data\model-tiers.json.
    $tier=Get-StreetAdvisoryActiveModelTier
    if($tier -ne 'T1'){
        $definition=$null
        try{$definition=Get-StreetAdvisoryModelTierDefinition -Tier $tier}catch{$definition=$null}
        if($null -ne $definition -and $null -ne $definition.profile){
            $tierProfile=ConvertTo-StreetAdvisoryModelProfile -Config $definition.profile -ConfigPath ([string]$definition.Path) -ProfileSource 'tier-override'
            $tierProfile|Add-Member -NotePropertyName Tier -NotePropertyValue $tier -Force
            $tierProfile|Add-Member -NotePropertyName LearningAllowed -NotePropertyValue ([bool]$definition.learningAllowed) -Force
            $tierProfile|Add-Member -NotePropertyName TierLabel -NotePropertyValue ([string]$definition.label) -Force
            return $tierProfile
        }
    }
    $base|Add-Member -NotePropertyName Tier -NotePropertyValue 'T1' -Force
    $base|Add-Member -NotePropertyName LearningAllowed -NotePropertyValue $true -Force
    $base|Add-Member -NotePropertyName TierLabel -NotePropertyValue 'Primary' -Force
    return $base
}

function Assert-StreetLearningAllowedForModelTier {
    param([string]$Activity='learning')
    $active=Get-StreetAdvisoryActiveModelProfile
    if(-not [bool]$active.LearningAllowed){
        throw ('MODEL_TIER_LEARNING_BLOCKED: this computer is running the emergency model tier '+[string]$active.Tier+' ('+[string]$active.RuntimeModel+'), which is for chat and small jobs only. '+$Activity+' is refused so nothing is learned from an unreliable model. Run Street on a stronger computer, or install/choose a higher tier with SET-STREET-MODEL-TIER.bat.')
    }
    return $true
}


function Assert-StreetReleaseModelAliasInvariant {
    # Protect the packaged Windows default without blocking an explicitly qualified
    # external model profile (or the separate EDGE-LITE profile).
    $packagedDefault=Get-StreetAdvisoryModelDefaultProfile
    if([string]$packagedDefault.Alias -cne 'deepseek'){throw ('Packaged default model alias invariant failed: expected deepseek, got '+[string]$packagedDefault.Alias)}
    if([string]$packagedDefault.RuntimeModel -cne 'deepseek:latest'){throw ('Packaged default runtime model invariant failed: expected deepseek:latest, got '+[string]$packagedDefault.RuntimeModel)}
    return $true
}

function Get-StreetAdvisoryPlatformProfile {
    $requested=([string]$env:STREET_ADVISORY_PLATFORM_PROFILE).Trim().ToUpperInvariant()
    if([string]::IsNullOrWhiteSpace($requested)){return $null}
    if($requested -ne 'EDGE-LITE'){throw ('Unsupported STREET_ADVISORY_PLATFORM_PROFILE: '+$requested)}
    $packRoot=Split-Path -Parent $script:StreetAdvisoryReleaseProfileRoot
    $path=Join-Path $packRoot 'data\platform-profiles\edge-lite.json'
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('EDGE-LITE platform profile is missing: '+$path)}
    $obj=$null
    try{$obj=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 1048576 -Description 'EDGE-LITE platform profile'}catch{throw ('EDGE-LITE platform profile is invalid or oversized: '+$_.Exception.Message)}
    if([int]$obj.schemaVersion -ne 1 -or [string]$obj.name -cne 'EDGE-LITE'){throw 'EDGE-LITE platform profile schema/name is invalid.'}
    if([int]$obj.standardContextTokens -lt 4096 -or [int]$obj.standardContextTokens -gt 8192){throw 'EDGE-LITE standardContextTokens must be between 4096 and 8192.'}
    if([int]$obj.extendedContextTokens -lt [int]$obj.standardContextTokens -or [int]$obj.extendedContextTokens -gt 16384){throw 'EDGE-LITE extendedContextTokens must be between standard context and 16384.'}
    return $obj
}

function Apply-StreetAdvisoryPlatformProfile {
    param([Parameter(Mandatory=$true)]$Release,$PlatformProfile=$null)
    if($null -eq $PlatformProfile){return $Release}
    if([string]$PlatformProfile.name -cne 'EDGE-LITE'){throw 'Only the EDGE-LITE platform overlay is currently supported.'}
    $Release.PreferredContextTokens=[Math]::Min([int]$Release.PreferredContextTokens,[int]$PlatformProfile.extendedContextTokens)
    $Release.QuickChatContextTokens=$Release.PreferredContextTokens
    $Release.AdaptiveStandardContextTokens=[int]$PlatformProfile.standardContextTokens
    $Release.AdaptiveExtendedContextTokens=[int]$PlatformProfile.extendedContextTokens
    $Release.AdaptiveContextSafetyReserveTokens=[int]$PlatformProfile.contextSafetyReserveTokens
    $Release.AdaptiveContextExtendedTriggerTokens=[int]$PlatformProfile.extendedTriggerTokens
    $Release.AdaptiveContextMaximumRequiredTokens=[int]$PlatformProfile.maximumRequiredTokens
    $Release.ControllerDirectNoFirstChunkSeconds=[int]$PlatformProfile.controllerDirectNoFirstChunkSeconds
    $Release.WebResearchNoFirstChunkSeconds=[int]$PlatformProfile.webResearchNoFirstChunkSeconds
    $Release.ControllerDirectChunkStallSeconds=[int]$PlatformProfile.controllerDirectChunkStallSeconds
    $Release.OpenClawModelStartupTimeoutSeconds=[int]$PlatformProfile.modelStartupTimeoutSeconds
    $Release.OpenClawHardTurnFloorSeconds=[int]$PlatformProfile.taskHardLimitFloorSeconds
    $Release.OpenClawHardTurnCeilingSeconds=[int]$PlatformProfile.taskHardLimitMaxSeconds
    $Release.OpenClawProviderTimeoutSeconds=[int]$PlatformProfile.providerTimeoutSeconds
    $Release.OpenClawDefaultAgentTimeoutSeconds=[int]$PlatformProfile.agentTimeoutSeconds
    $Release.OpenClawStuckSessionAbortMs=[int]$PlatformProfile.providerTimeoutSeconds*1000
    $Release.LearnerMaxOutputTokens=[int]$PlatformProfile.learnerMaxOutputTokens
    $Release.StreetMaxOutputTokens=[int]$PlatformProfile.learnerMaxOutputTokens
    $Release.LouisMaxOutputTokens=[int]$PlatformProfile.judgeMaxOutputTokens
    $Release.CaineMaxOutputTokens=[int]$PlatformProfile.managerMaxOutputTokens
    $Release.OllamaForceVulkan=[bool]$PlatformProfile.forceVulkan
    $Release|Add-Member -NotePropertyName PlatformProfile -NotePropertyValue ([string]$PlatformProfile.name) -Force
    return $Release
}

function Get-StreetAdvisoryReleaseProfile {
    # Do not use $profile here. PowerShell variable names are case-insensitive and
    # $profile aliases the automatic $PROFILE variable in this scope.
    [void](Assert-StreetReleaseModelAliasInvariant)
    $effectiveRelease=Get-StreetAdvisoryBaseReleaseProfile
    $model=Get-StreetAdvisoryActiveModelProfile
    $effectiveRelease.CertificationModel=[string]$model.Alias
    $effectiveRelease.OllamaRuntimeTag=[string]$model.RuntimeModel
    # Legacy property name retained for compatibility with existing runtime scripts.
    $effectiveRelease.DeepSeekSourceModel=[string]$model.SourceModel
    $effectiveRelease.CertificationProviderModel=[string]$model.ProviderModel
    $effectiveRelease.PreferredContextTokens=[int]$model.ContextTokens
    $effectiveRelease.QuickChatContextTokens=[int]$model.ContextTokens
    $effectiveRelease.ModelThinkingDefault=[string]$model.ThinkingDefault
    $effectiveRelease.ModelKeepAlive=[string]$model.KeepAlive
    $effectiveRelease|Add-Member -NotePropertyName ActiveModelProfileSource -NotePropertyValue ([string]$model.ProfileSource) -Force
    $effectiveRelease|Add-Member -NotePropertyName ActiveModelProfilePath -NotePropertyValue ([string]$model.ConfigPath) -Force
    # F137: expose the model tier and keep every context budget inside the tier's context.
    $effectiveRelease|Add-Member -NotePropertyName ModelTier -NotePropertyValue ([string]$model.Tier) -Force
    $effectiveRelease|Add-Member -NotePropertyName ModelTierLearningAllowed -NotePropertyValue ([bool]$model.LearningAllowed) -Force
    if([string]$model.Tier -ne 'T1'){
        $tierContext=[int]$model.ContextTokens
        $tierReserve=0;try{$tierReserve=[int]$effectiveRelease.AdaptiveContextSafetyReserveTokens}catch{$tierReserve=2048}
        $tierOutput=0;try{$tierOutput=[int]$effectiveRelease.LearnerMaxOutputTokens}catch{$tierOutput=1536}
        $tierMaximumRequired=[Math]::Max(2048,$tierContext-$tierReserve-$tierOutput)
        $tierTrigger=[Math]::Max(2048,[int][Math]::Floor($tierContext*0.75))
        $tierTargets=@{AdaptiveStandardContextTokens=$tierContext;AdaptiveExtendedContextTokens=$tierContext;AdaptiveContextMaximumRequiredTokens=$tierMaximumRequired;AdaptiveContextExtendedTriggerTokens=$tierTrigger}
        foreach($contextName in @($tierTargets.Keys)){
            if($null -ne $effectiveRelease.PSObject.Properties[$contextName]){try{$effectiveRelease.$contextName=[Math]::Min([int]$effectiveRelease.$contextName,[int]$tierTargets[$contextName])}catch{Write-Verbose ('tier context clamp skipped: '+$contextName)}}
        }
    }
    $platformProfile=Get-StreetAdvisoryPlatformProfile
    if($null -ne $platformProfile){$effectiveRelease=Apply-StreetAdvisoryPlatformProfile -Release $effectiveRelease -PlatformProfile $platformProfile}
    return $effectiveRelease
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

function Get-StreetAdvisoryCustomObjectivePackRoot {
    return (Get-StreetAdvisoryHomeRelativePath -RelativePath 'config\objectives')
}

function Get-StreetAdvisoryCustomObjectivePackPath {
    param([Parameter(Mandatory=$true)][string]$ObjectiveId)
    $id=([string]$ObjectiveId).Trim().ToLowerInvariant()
    if($id -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Custom objective id is blank or invalid.'}
    $root=[System.IO.Path]::GetFullPath((Get-StreetAdvisoryCustomObjectivePackRoot))
    $candidate=[System.IO.Path]::GetFullPath((Join-Path $root ($id+'.json')))
    $prefix=$root.TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))+[System.IO.Path]::DirectorySeparatorChar
    if(-not $candidate.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Custom objective path escaped STREET_ADVISORY_HOME: '+$candidate)}
    return $candidate
}

function Get-StreetAdvisoryCustomObjectiveId {
    param([Parameter(Mandatory=$true)][string]$AgentId,[Parameter(Mandatory=$true)][string]$Mission)
    $agent=(($AgentId.Trim().ToLowerInvariant()) -replace '_','-')
    if($agent -notmatch '^[a-z0-9][a-z0-9-]{0,47}$'){throw 'Custom learner agent id is invalid.'}
    $missionText=([string]$Mission).Trim()
    if([string]::IsNullOrWhiteSpace($missionText) -or $missionText.Length -gt 800 -or $missionText.IndexOf([char]0) -ge 0){throw 'Custom learner mission must be 1-800 characters without NUL data.'}
    $sha=[System.Security.Cryptography.SHA256]::Create();try{$digest=$sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($agent+"`n"+$missionText.ToLowerInvariant()))}finally{$sha.Dispose()}
    $hash=([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant().Substring(0,12)
    $prefix='custom-'+$agent;if($prefix.Length -gt 66){$prefix=$prefix.Substring(0,66).TrimEnd('-')}
    return ($prefix+'-'+$hash)
}

function New-StreetAdvisoryCustomObjectivePack {
    param([Parameter(Mandatory=$true)][string]$AgentId,[Parameter(Mandatory=$true)][string]$DisplayName,[Parameter(Mandatory=$true)][string]$Mission)
    $name=([string]$DisplayName).Trim();if([string]::IsNullOrWhiteSpace($name) -or $name.Length -gt 64 -or $name -match '[\r\n\t]'){throw 'Custom learner display name must be 1-64 characters on one line.'}
    $missionText=([string]$Mission).Trim();if([string]::IsNullOrWhiteSpace($missionText) -or $missionText.Length -gt 800 -or $missionText.IndexOf([char]0) -ge 0){throw 'Custom learner mission must be 1-800 characters without NUL data.'}
    $objectiveId=Get-StreetAdvisoryCustomObjectiveId -AgentId $AgentId -Mission $missionText
    $path=Get-StreetAdvisoryCustomObjectivePackPath -ObjectiveId $objectiveId
    if(Test-Path -LiteralPath $path -PathType Leaf){
        try{$existing=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 4194304 -Description 'existing custom objective'}catch{throw ('Existing custom objective is unreadable or oversized: '+$path+' | '+$_.Exception.Message)}
        $resolved=ConvertTo-StreetAdvisoryObjectivePack -Config $existing -ConfigPath $path -Source 'custom'
        if([string]$resolved.MissionSummary -ne $missionText){throw ('Custom objective id collision at '+$path+'. No file was overwritten.')}
        return $resolved
    }
    $stop=@('about','after','again','also','and','are','because','been','being','can','could','does','for','from','have','how','into','learn','more','most','need','needs','should','that','the','their','then','this','through','under','what','when','where','which','while','with','would','your')
    $tokens=New-Object 'System.Collections.Generic.List[string]'
    foreach($match in [regex]::Matches($missionText.ToLowerInvariant(),'[a-z0-9][a-z0-9-]{1,39}')){$word=[string]$match.Value;if($word -notin $stop -and -not $tokens.Contains($word)){$tokens.Add($word);if($tokens.Count -ge 24){break}}}
    if($tokens.Count -eq 0){$tokens.Add((([string]$AgentId).ToLowerInvariant() -replace '[^a-z0-9-]',''))}
    $escaped=@($tokens|ForEach-Object{[regex]::Escape([string]$_)});$missionRegex='(?:'+($escaped -join '|')+')'
    $anchor=$missionText;if($anchor.Length -gt 145){$anchor=$anchor.Substring(0,145).Trim()}
    $questionMission=$missionText;if($questionMission.Length -gt 260){$questionMission=$questionMission.Substring(0,260).Trim()}
    $config=[pscustomobject][ordered]@{
        schemaVersion=[int](Get-StreetAdvisoryReleaseProfile).LearnerObjectivePackSchemaVersion
        objectiveId=$objectiveId
        displayName=($name+' - Custom Mission')
        compatibilityRoleKey='street'
        missionLabel=($name+' custom mission')
        missionSummary=$missionText
        directChatFocus=('Help with the configured mission: '+$missionText)
        learnerMissionInstruction=('MISSION: Learn and work on this objective: '+$missionText+' Prefer supported, useful findings; distinguish facts, uncertainty, and hypotheses; do not invent missing evidence.')
        reviewerMissionInstruction=('MISSION: Independently judge whether the learner work is true, evidence-supported, and useful to this objective: '+$missionText+' Be strict about substance but tolerant of natural wording.')
        managerMissionInstruction=('MISSION: Independently gate the learner/Louis chain for truth, evidence quality, and usefulness to this objective: '+$missionText+' Reject material falsehoods; do not require rigid formatting.')
        domainRegex=$missionRegex
        leverRegex=$missionRegex
        missionTermsRegex=$missionRegex
        semanticAlignmentConcepts=@()
        researchQuestionBank=@(
            ('What foundational concepts are necessary to understand '+$questionMission+'?'),
            ('What authoritative evidence best supports decisions about '+$questionMission+'?'),
            ('What measurements, quantities, or indicators matter most for '+$questionMission+'?'),
            ('What common errors, limitations, or failure modes affect '+$questionMission+'?'),
            ('What parts of '+$questionMission+' are time-sensitive and need current evidence?'),
            ('What uncertainty or additional evidence would materially change a decision about '+$questionMission+'?')
        )
        alignmentStopWords=@('about','after','again','also','and','are','because','been','before','being','can','could','does','for','from','have','into','more','most','other','should','than','that','the','their','there','these','they','this','through','using','what','when','where','which','while','with','would','your')
        defaultSearchAnchor=$anchor
        sourceClassSuffixes=@('official source','primary source','research evidence','current data')
        searchRules=@([pscustomobject][ordered]@{triggerRegex='.*';primary=@(($anchor+' authoritative source'),($anchor+' primary source'));secondary=@(($anchor+' research evidence'),($anchor+' current data'));anchor=$anchor})
        schoolDataRelativePath='NONE'
    }
    $validated=ConvertTo-StreetAdvisoryObjectivePack -Config $config -ConfigPath $path -Source 'custom'
    $parent=Split-Path -Parent $path;New-Item -ItemType Directory -Path $parent -Force|Out-Null
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'OBJECTIVE_PACK_ATOMIC_PERSISTENCE_UNAVAILABLE: custom objective creation requires AtomicFiles.ps1.'}
    Write-StreetJsonAtomic -Path $path -Object $config -Depth 12 -Durable
    return (Get-StreetAdvisoryObjectivePack -ObjectiveId $objectiveId)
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
        [ValidateSet('package','custom','candidate')][string]$Source='candidate'
    )
    if($null -eq $Config){throw 'Objective pack is empty.'}
    $allowed=@('schemaVersion','objectiveId','displayName','compatibilityRoleKey','missionLabel','missionSummary','directChatFocus','learnerMissionInstruction','reviewerMissionInstruction','managerMissionInstruction','domainRegex','leverRegex','missionTermsRegex','semanticAlignmentConcepts','topicAreas','researchQuestionBank','alignmentStopWords','defaultSearchAnchor','sourceClassSuffixes','searchRules','schoolDataRelativePath')
    $required=@('schemaVersion','objectiveId','displayName','compatibilityRoleKey','missionLabel','missionSummary','directChatFocus','learnerMissionInstruction','reviewerMissionInstruction','managerMissionInstruction','domainRegex','leverRegex','missionTermsRegex','researchQuestionBank','alignmentStopWords','defaultSearchAnchor','sourceClassSuffixes','searchRules','schoolDataRelativePath')
    $unknown=@($Config.PSObject.Properties.Name|Where-Object{$_ -notin $allowed})
    if($unknown.Count -gt 0){throw ('Objective pack contains unsupported field(s): '+($unknown -join ', '))}
    foreach($requiredField in $required){if($null -eq $Config.PSObject.Properties[$requiredField]){throw ('Objective pack is missing required field: '+$requiredField)}}
    $release=Get-StreetAdvisoryReleaseProfile
    $schema=0;try{$schema=[int]$Config.schemaVersion}catch{throw 'Objective pack schemaVersion must be an integer.'}
    if($schema -ne [int]$release.LearnerObjectivePackSchemaVersion){throw ('Unsupported objective-pack schemaVersion '+[string]$schema+'; expected '+[string]$release.LearnerObjectivePackSchemaVersion+'.')}
    $id=([string]$Config.objectiveId).Trim().ToLowerInvariant()
    if($id -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Objective pack objectiveId is blank or invalid.'}
    $display=([string]$Config.displayName).Trim();if([string]::IsNullOrWhiteSpace($display) -or $display.Length -gt 100 -or $display -match '[\x00-\x1f\x7f]'){throw 'Objective pack displayName must be 1-100 printable characters on one line.'}
    $compat=([string]$Config.compatibilityRoleKey).Trim().ToLowerInvariant();if($compat -ne 'street'){throw 'Current objective packs must retain compatibilityRoleKey=street while historical state/artifacts are still Street-compatible.'}
    foreach($name in @('missionLabel','missionSummary','directChatFocus','learnerMissionInstruction','reviewerMissionInstruction','managerMissionInstruction','defaultSearchAnchor','schoolDataRelativePath')){
        $value=([string]$Config.$name).Trim();if([string]::IsNullOrWhiteSpace($value)){throw ('Objective pack '+$name+' is blank.')};if($value.Length -gt 1800){throw ('Objective pack '+$name+' is unexpectedly large.')};if($name -notin @('missionSummary','learnerMissionInstruction','reviewerMissionInstruction','managerMissionInstruction') -and $value -match '[\r\n\t]'){throw ('Objective pack '+$name+' must be one line.')}
    }
    foreach($regexName in @('domainRegex','leverRegex','missionTermsRegex')){[void](Test-StreetAdvisoryObjectiveRegex -Pattern ([string]$Config.$regexName) -Name $regexName)}
    $semanticConcepts=@()
    # Optional schema-1 extension. Older objective packs remain valid and simply
    # use the original literal research-question alignment behavior.
    if($null -ne $Config.PSObject.Properties['semanticAlignmentConcepts']){
        foreach($concept in @($Config.semanticAlignmentConcepts)){
            if($null -eq $concept){throw 'Objective pack contains an empty semanticAlignmentConcepts entry.'}
            $conceptAllowed=@('name','pattern');$conceptUnknown=@($concept.PSObject.Properties.Name|Where-Object{$_ -notin $conceptAllowed});if($conceptUnknown.Count -gt 0){throw ('Objective semantic concept contains unsupported field(s): '+($conceptUnknown -join ', '))};foreach($field in $conceptAllowed){if($null -eq $concept.PSObject.Properties[$field]){throw ('Objective semantic concept is missing '+$field+'.')}}
            $conceptName=([string]$concept.name).Trim().ToLowerInvariant();$conceptPattern=[string]$concept.pattern
            if($conceptName -notmatch '^[a-z0-9][a-z0-9-]{1,39}$'){throw 'Objective semantic concept name is invalid.'}
            [void](Test-StreetAdvisoryObjectiveRegex -Pattern $conceptPattern -Name ('semanticAlignmentConcepts.'+$conceptName))
            $semanticConcepts+=,[pscustomobject]@{Name=$conceptName;Pattern=$conceptPattern}
        }
    }
    if($semanticConcepts.Count -gt 60 -or @($semanticConcepts|Group-Object Name|Where-Object{$_.Count -gt 1}).Count -gt 0){throw 'Objective pack semanticAlignmentConcepts must contain no more than 60 unique bounded concepts.'}
    $topicAreas=New-Object 'System.Collections.Generic.List[object]'
    if($null -ne $Config.PSObject.Properties['topicAreas']){
        foreach($topic in @($Config.topicAreas)){
            if($null -eq $topic){throw 'Objective pack contains an empty topicAreas entry.'}
            $topicAllowed=@('name','pattern');$topicUnknown=@($topic.PSObject.Properties.Name|Where-Object{$_ -notin $topicAllowed});if($topicUnknown.Count -gt 0){throw ('Objective topic area contains unsupported field(s): '+($topicUnknown -join ', '))};foreach($field in $topicAllowed){if($null -eq $topic.PSObject.Properties[$field]){throw ('Objective topic area is missing '+$field+'.')}}
            $topicName=([string]$topic.name).Trim().ToLowerInvariant();$topicPattern=[string]$topic.pattern
            if($topicName -notmatch '^[a-z0-9][a-z0-9-]{1,49}$'){throw 'Objective topic area name is invalid.'}
            [void](Test-StreetAdvisoryObjectiveRegex -Pattern $topicPattern -Name ('topicAreas.'+$topicName))
            $topicAreas.Add([pscustomobject]@{Name=$topicName;Pattern=$topicPattern})
        }
    }
    if($topicAreas.Count -gt 40 -or @($topicAreas|Group-Object Name|Where-Object{$_.Count -gt 1}).Count -gt 0){throw 'Objective pack topicAreas must contain no more than 40 unique bounded areas.'}
    $questions=@($Config.researchQuestionBank|ForEach-Object{([string]$_).Trim()})
    if($questions.Count -lt 6 -or $questions.Count -gt 1500 -or @($questions|Where-Object{[string]::IsNullOrWhiteSpace($_) -or $_.Length -lt 12 -or $_.Length -gt 600}).Count -gt 0 -or @($questions|Group-Object|Where-Object{$_.Count -gt 1}).Count -gt 0){throw 'Objective pack researchQuestionBank must contain 6-1500 unique bounded questions.'}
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
        SchemaVersion=$schema;ObjectiveId=$id;DisplayName=$display;CompatibilityRoleKey=$compat;MissionLabel=([string]$Config.missionLabel).Trim();MissionSummary=([string]$Config.missionSummary).Trim();DirectChatFocus=([string]$Config.directChatFocus).Trim();LearnerMissionInstruction=([string]$Config.learnerMissionInstruction).Trim();ReviewerMissionInstruction=([string]$Config.reviewerMissionInstruction).Trim();ManagerMissionInstruction=([string]$Config.managerMissionInstruction).Trim();DomainRegex=[string]$Config.domainRegex;LeverRegex=[string]$Config.leverRegex;MissionTermsRegex=[string]$Config.missionTermsRegex;SemanticAlignmentConcepts=@($semanticConcepts|ForEach-Object{$_});TopicAreas=@($topicAreas|ForEach-Object{$_});ResearchQuestionBank=@($questions);AlignmentStopWords=@($stopWords);DefaultSearchAnchor=([string]$Config.defaultSearchAnchor).Trim();SourceClassSuffixes=@($sourceSuffixes);SearchRules=@($rules|ForEach-Object{$_});SchoolDataRelativePath=$schoolRel;ConfigPath=[string]$ConfigPath;Source=$Source
    }
}

function Get-StreetAdvisoryInstalledObjectivePacks {
    $packs=@()
    $root=Get-StreetAdvisoryObjectivePackRoot
    if(Test-Path -LiteralPath $root -PathType Container){foreach($dir in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction Stop|Sort-Object Name)){try{$packs+=@(Get-StreetAdvisoryObjectivePack -ObjectiveId ([string]$dir.Name))}catch{}}}
    $customRoot=Get-StreetAdvisoryCustomObjectivePackRoot
    if(Test-Path -LiteralPath $customRoot -PathType Container){foreach($file in @(Get-ChildItem -LiteralPath $customRoot -File -Filter '*.json' -ErrorAction SilentlyContinue|Sort-Object Name)){try{$packs+=@(Get-StreetAdvisoryObjectivePack -ObjectiveId ([System.IO.Path]::GetFileNameWithoutExtension($file.Name)))}catch{}}}
    return @($packs|Group-Object ObjectiveId|ForEach-Object{$_.Group[0]})
}

function Get-StreetAdvisoryObjectivePack {
    param([AllowEmptyString()][string]$ObjectiveId='')
    $id=([string]$ObjectiveId).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($id)){$learner=Get-StreetAdvisoryLearnerProfile;$id=[string]$learner.ObjectiveId}
    $packagePath=Get-StreetAdvisoryObjectivePackPath -ObjectiveId $id
    $customPath=Get-StreetAdvisoryCustomObjectivePackPath -ObjectiveId $id
    $path=$packagePath;$source='package';$obj=$null
    try{$obj=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 4194304 -Description 'learner objective pack'}
    catch{
        if(-not ([string]$_.Exception.Message).StartsWith('learner objective pack is missing: ',[StringComparison]::Ordinal)){
            throw ('Objective pack is invalid or oversized at '+$path+': '+$_.Exception.Message)
        }
        $path=$customPath;$source='custom'
        try{$obj=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 4194304 -Description 'learner objective pack'}
        catch{
            if(([string]$_.Exception.Message).StartsWith('learner objective pack is missing: ',[StringComparison]::Ordinal)){throw ('Configured learner objective pack is not installed: '+$id+' | checked package and portable custom-objective stores.')}
            throw ('Objective pack is invalid or oversized at '+$path+': '+$_.Exception.Message)
        }
    }
    $resolved=ConvertTo-StreetAdvisoryObjectivePack -Config $obj -ConfigPath $path -Source $source
    if([string]$resolved.ObjectiveId -ne $id){throw ('Objective pack identity mismatch: requested '+$id+' but file declares '+[string]$resolved.ObjectiveId+'.')}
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
    if([string]::IsNullOrWhiteSpace($base)){return (Get-StreetAdvisoryHomeRelativePath -RelativePath 'config\learner-profile.json')}
    return [System.IO.Path]::GetFullPath((Join-Path ([System.IO.Path]::GetFullPath($base)) ([string]$release.LearnerExternalProfileRelativePath)))
}

function ConvertTo-StreetAdvisoryLearnerProfile {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [AllowEmptyString()][string]$ConfigPath='',
        [ValidateSet('package-default','external-config','candidate')][string]$Source='candidate'
    )
    if($null -eq $Config){throw 'Learner profile is empty.'}
    $required=@('schemaVersion','agentId','displayName','objectiveId','compatibilityRoleKey')
    $allowed=@($required)+@('chatPersonality')
    $unknown=@($Config.PSObject.Properties.Name|Where-Object{$_ -notin $allowed})
    if($unknown.Count -gt 0){throw ('Learner profile contains unsupported field(s): '+($unknown -join ', '))}
    foreach($requiredField in $required){if($null -eq $Config.PSObject.Properties[$requiredField]){throw ('Learner profile is missing required field: '+$requiredField)}}
    $release=Get-StreetAdvisoryReleaseProfile
    $schema=0
    try{$schema=[int]$Config.schemaVersion}catch{throw 'Learner profile schemaVersion must be an integer.'}
    if($schema -ne [int]$release.LearnerConfigSchemaVersion){throw ('Unsupported learner profile schemaVersion '+[string]$schema+'; expected '+[string]$release.LearnerConfigSchemaVersion+'.')}
    $agentId=([string]$Config.agentId).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($agentId) -or $agentId -notmatch '^[a-z0-9][a-z0-9_-]{0,47}$'){throw 'Learner agentId is blank or invalid. Use 1-48 lowercase letters, digits, underscore, or hyphen, starting with a letter/digit.'}
    if($agentId -in @('louis','caine')){throw 'Learner agentId cannot collide with permanent reviewer/manager ids.'}
    $display=([string]$Config.displayName).Trim()
    if([string]::IsNullOrWhiteSpace($display) -or $display.Length -gt 64 -or $display -match '[\x00-\x1f\x7f]'){throw 'Learner displayName must be 1-64 printable characters on one line.'}
    $objective=([string]$Config.objectiveId).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($objective) -or $objective -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Learner objectiveId is blank or invalid.'}
    $compat=([string]$Config.compatibilityRoleKey).Trim().ToLowerInvariant()
    if($compat -ne 'street'){throw 'The staged learner framework requires compatibilityRoleKey=street so existing state/history remains intact.'}
    # Presentation migration only: no ID, profile file, path, or namespace is rewritten.
    # Existing explicitly customized learner names remain authoritative.
    $configuredDisplay=$display
    if($agentId -eq 'street' -and $objective -eq 'law-firm-pricing-profitability' -and $display -ceq 'Street'){$display='Learner'}
    $chatPersonality=''
    $chatPersonalityProperty=$Config.PSObject.Properties['chatPersonality']
    if($null -ne $chatPersonalityProperty -and $null -ne $chatPersonalityProperty.Value){
        if($chatPersonalityProperty.Value -isnot [string]){throw 'Learner chatPersonality must be a string when provided.'}
        $chatPersonality=([string]$chatPersonalityProperty.Value).Trim()
        if($chatPersonality.Length -gt 4096){throw 'Learner chatPersonality exceeds the 4096 character safety limit.'}
        if($chatPersonality.IndexOf([char]0) -ge 0){throw 'Learner chatPersonality contains a NUL character.'}
    }
    $maxOutput=if($null -ne $release.PSObject.Properties['LearnerMaxOutputTokens']){[int]$release.LearnerMaxOutputTokens}else{[int]$release.StreetMaxOutputTokens}
    return [pscustomobject]@{
        SchemaVersion=$schema
        AgentId=$agentId
        DisplayName=$display
        ConfiguredDisplayName=$configuredDisplay
        ObjectiveId=$objective
        CompatibilityRoleKey=$compat
        ChatPersonality=$chatPersonality
        MaxOutputTokens=$maxOutput
        StateScopeKey=(Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile ([pscustomobject]@{AgentId=$agentId;ObjectiveId=$objective}))
        ConfigPath=([string]$ConfigPath)
        Source=$Source
    }
}

function Get-StreetAdvisoryLearnerDefaultProfile {
    $path=Get-StreetAdvisoryLearnerDefaultProfilePath
    $obj=$null
    try{$obj=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 1048576 -Description 'packaged learner default profile'}catch{throw ('Packaged learner default profile is invalid or oversized: '+$_.Exception.Message)}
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
    $raw=(Read-StreetReleaseProfileTextBounded -Path $templatePath -MaximumBytes 1048576 -Description 'packaged learner default profile template').TrimEnd()+[Environment]::NewLine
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
    $obj=$null
    try{$obj=Read-StreetReleaseProfileJsonBounded -Path $path -MaximumBytes 1048576 -Description 'learner configuration'}catch{throw ('Learner configuration is invalid or oversized at '+$path+': '+$_.Exception.Message)}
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
    if([string]::IsNullOrWhiteSpace($base)){
        $homeRoot=Get-StreetAdvisoryHome
        if(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner){return $homeRoot}
        $scope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner
        return [System.IO.Path]::GetFullPath((Join-Path (Join-Path $homeRoot 'learner-scopes') $scope))
    }
    $base=[System.IO.Path]::GetFullPath($base)
    $legacyRoot=[System.IO.Path]::GetFullPath((Join-Path $base 'StreetAdvisoryAI'))
    if(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner){return $legacyRoot}
    $scope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner
    return [System.IO.Path]::GetFullPath((Join-Path (Join-Path $legacyRoot 'learner-scopes') $scope))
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
    if($id -eq $learner){return 'learner'}
    if($id -eq 'louis'){return 'louis'}
    if($id -eq 'caine'){return 'caine'}
    return ''
}

function Get-StreetAdvisoryCompatibilityRoleForAgentId {
    param(
        [Parameter(Mandatory=$true)][string]$AgentId,
        $LearnerProfile=$null
    )
    $semantic=Get-StreetAdvisoryRoleForAgentId -AgentId $AgentId -LearnerProfile $LearnerProfile
    if($semantic -eq 'learner'){
        $learnerProfile=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile}
        return ([string]$learnerProfile.CompatibilityRoleKey).Trim().ToLowerInvariant()
    }
    return $semantic
}

function Get-StreetAdvisoryRoleDisplayName {
    param(
        [Parameter(Mandatory=$true)][ValidateSet('street','learner','student','louis','judge','caine','manager')][string]$Role,
        $LearnerProfile=$null
    )
    if($Role -in @('street','learner','student')){
        $learnerResolved=if($null -ne $LearnerProfile){$LearnerProfile}else{Get-StreetAdvisoryLearnerProfile}
        $display=[string]$learnerResolved.DisplayName
        if([string]$learnerResolved.AgentId -eq 'street' -and [string]$learnerResolved.ObjectiveId -eq 'law-firm-pricing-profitability' -and $display -ceq 'Street'){return 'Learner'}
        return $display
    }
    if($Role -in @('louis','judge')){return 'Judge'}
    return 'Manager'
}

function Get-StreetAdvisoryAgentDisplayName {
    param([Parameter(Mandatory=$true)][string]$AgentId,$LearnerProfile=$null)
    $role=Get-StreetAdvisoryRoleForAgentId -AgentId $AgentId -LearnerProfile $LearnerProfile
    if([string]::IsNullOrWhiteSpace($role)){return $AgentId}
    return (Get-StreetAdvisoryRoleDisplayName -Role $role -LearnerProfile $LearnerProfile)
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

$knowledgeHealthPath=Join-Path $script:StreetAdvisoryReleaseProfileRoot 'KnowledgeHealth.ps1'
if(Test-Path -LiteralPath $knowledgeHealthPath -PathType Leaf){. $knowledgeHealthPath}

$restorePointPath=Join-Path $script:StreetAdvisoryReleaseProfileRoot 'RestorePoint.ps1'
if(Test-Path -LiteralPath $restorePointPath -PathType Leaf){. $restorePointPath}

$hostProfilePath=Join-Path $script:StreetAdvisoryReleaseProfileRoot 'HostProfile.ps1'
if(Test-Path -LiteralPath $hostProfilePath -PathType Leaf){. $hostProfilePath}

function Assert-StreetModelSwitchReady {
    $journalPath=Join-Path (Get-StreetAdvisoryHome) 'config/model-switch.json'
    if(Test-Path -LiteralPath $journalPath -PathType Leaf){
        $journal=Read-StreetReleaseProfileJsonBounded -Path $journalPath -MaximumBytes 262144 -Description 'model-switch journal'
        if([string]$journal.status -eq 'SWITCHING'){throw 'An interrupted model switch is unresolved. Model work is blocked; use MR to preview/restore the previous model.'}
    }
}
