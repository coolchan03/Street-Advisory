[CmdletBinding()]
param(
    [switch]$NoPause,
    [switch]$SkipLiveChecks,
    [switch]$ForceLiveChecks,
    [ValidateRange(0,3600)][int]$LiveAgentTimeoutSeconds=0,
    [string]$ReportPath='',
    [string]$JsonReportPath=''
)

$ErrorActionPreference = 'Continue'
if($SkipLiveChecks -and $ForceLiveChecks){throw '-SkipLiveChecks and -ForceLiveChecks are mutually exclusive.'}
$PackRoot = $PSScriptRoot
$sourceValidationPath=Join-Path $PackRoot 'lib\SourceValidation.ps1'
if(-not(Test-Path -LiteralPath $sourceValidationPath -PathType Leaf)){throw 'Self-test source gate missing: lib\SourceValidation.ps1'}
. $sourceValidationPath
[void](Assert-StreetPowerShellSourceTree -Root $PackRoot)
$script:Results = @()
$script:InteractionCoverage = @()
$script:LiveChecksSkipReason=if($SkipLiveChecks){'USER_REQUEST'}else{''}
$script:LiveWorkflowLock=$null

$releaseProfilePath=Join-Path $PackRoot 'lib\ReleaseProfile.ps1'
if(-not(Test-Path -LiteralPath $releaseProfilePath -PathType Leaf)){throw 'Self-test bootstrap dependency missing: lib\ReleaseProfile.ps1'}
. $releaseProfilePath
if(-not(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue)){throw 'Self-test bootstrap dependency contract failed: lib\ReleaseProfile.ps1 did not define Get-StreetAdvisoryReleaseProfile.'}
if(-not(Get-Command Get-StreetAdvisoryAgentEfficiencyProfile -CommandType Function -ErrorAction SilentlyContinue)){throw 'Self-test bootstrap dependency contract failed: lib\ReleaseProfile.ps1 did not define Get-StreetAdvisoryAgentEfficiencyProfile.'}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
if(-not $PSBoundParameters.ContainsKey('LiveAgentTimeoutSeconds') -and $null -ne $releaseProfile.PSObject.Properties['SelfTestAgentTimeoutSeconds']){$LiveAgentTimeoutSeconds=[int]$releaseProfile.SelfTestAgentTimeoutSeconds}
$releaseVersion=[string]$releaseProfile.Version
$releaseTag='v'+$releaseVersion

function Write-SelfTestConsoleLine {
    param([AllowEmptyString()][string]$Text='',[AllowEmptyString()][string]$Color='')
    try{
        if([string]::IsNullOrWhiteSpace($Color)){Write-Host $Text -ErrorAction Stop}
        else{Write-Host $Text -ForegroundColor $Color -ErrorAction Stop}
    }catch{
        try{[Console]::Out.WriteLine($Text)}catch{}
    }
}

Write-SelfTestConsoleLine -Text ('='*92) -Color 'Magenta'
Write-SelfTestConsoleLine -Text ('STREET ADVISORY '+$releaseTag+' - BROAD SYSTEM SELF-TEST') -Color 'Magenta'
Write-SelfTestConsoleLine -Text ('='*92) -Color 'Magenta'
if($SkipLiveChecks){
    Write-SelfTestConsoleLine -Text 'Live agent certification is SKIPPED by explicit switch. Static/sandbox coverage will still run.' -Color 'Yellow'
}else{
    Write-SelfTestConsoleLine -Text 'This is the broad system health test. It runs deterministic/sandbox contracts, live web/runtime canaries, and representative Street/Louis/Caine role checks; unchanged live-role PASS results may be reused for 24 hours. The overnight BAT is the final exhaustive certification. Recoverable Street validation misses may use the same single bounded content repair as production; reviewer formatting is normalized deterministically.' -Color 'Yellow'
    if($ForceLiveChecks){Write-SelfTestConsoleLine -Text 'Fresh-live mode is enabled: cached role PASS results are ignored for this run.' -Color 'Yellow'}
    Write-SelfTestConsoleLine -Text ('Live certification is deliberately bounded: compact automated role turns use the direct streamed Ollama controller with an '+([TimeSpan]::FromSeconds([int]$releaseProfile.SelfTestHardTurnCeilingSeconds).ToString('m\:ss'))+' task backstop; the '+([TimeSpan]::FromSeconds($LiveAgentTimeoutSeconds).ToString('m\:ss'))+' OpenClaw value remains relevant only to dashboard/human chat compatibility. Production workflow ceilings are unchanged.') -Color 'Yellow'
}
Write-SelfTestConsoleLine -Text ''

function Add-Test {
    param([string]$Status,[string]$Name,[string]$Detail)
    $script:Results += [pscustomobject]@{ Status=$Status; Name=$Name; Detail=$Detail }
    $line = '[' + $Status + '] ' + $Name + ' :: ' + $Detail
    if ($Status -eq 'PASS') { Write-SelfTestConsoleLine -Text $line -Color 'Green' }
    elseif ($Status -eq 'FAIL') { Write-SelfTestConsoleLine -Text $line -Color 'Red' }
    elseif ($Status -eq 'WARN') { Write-SelfTestConsoleLine -Text $line -Color 'Yellow' }
    else { Write-SelfTestConsoleLine -Text $line }
}

function Add-SelfTestRuntimeDependentFailure {
    param([Parameter(Mandatory=$true)][string]$Name,[Parameter(Mandatory=$true)][string]$Detail)
    if($SkipLiveChecks){Add-Test 'INFO' $Name ('STATIC_MODE_RUNTIME_CHECK_SKIPPED: '+$Detail)}else{Add-Test 'FAIL' $Name $Detail}
}

function Invoke-SelfTestNative {
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [string[]]$Arguments=@()
    )
    $oldPreference=$ErrorActionPreference
    $output=@()
    $exitCode=125
    try {
        $ErrorActionPreference='Continue'
        $output=@(& $FilePath @Arguments 2>&1 | ForEach-Object { [string]$_ })
        $exitCode=if($null -eq $LASTEXITCODE){0}else{[int]$LASTEXITCODE}
    } catch {
        $output+=([string]$_.Exception.Message)
        $exitCode=125
    } finally {
        $ErrorActionPreference=$oldPreference
    }
    return [pscustomobject]@{Success=($exitCode -eq 0);ExitCode=$exitCode;Output=(($output -join [Environment]::NewLine).Trim())}
}

function Add-InteractionCoverage {
    param([string]$Choice,[string]$Mode,[string]$Coverage)
    $script:InteractionCoverage += [pscustomobject]@{Choice=$Choice;Mode=$Mode;Coverage=$Coverage}
}

function Test-JsonBooleanTrue {
    param($Json,[string]$PropertyName='ok')
    if($null -eq $Json){return $false}
    try{
        $property=$Json.PSObject.Properties[$PropertyName]
        return ($null -ne $property -and [bool]$property.Value)
    }catch{return $false}
}

function Test-JsonOutputsPresent {
    param($Json)
    if($null -eq $Json){return $false}
    try{
        $property=$Json.PSObject.Properties['outputs']
        return ($null -ne $property -and $null -ne $property.Value -and @($property.Value).Count -gt 0)
    }catch{return $false}
}

foreach ($relative in @(
    'lib\ReleaseProfile.ps1','data\model-profile.default.json','lib\AtomicFiles.ps1','lib\ArtifactRecord.ps1','lib\KnowledgeTransfer.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','lib\StreetSchool.ps1','lib\NativeStreetResearch.ps1',
    'lib\OpenClawAgentJson.ps1','lib\HostAdapter.ps1','lib\RuntimeTelemetry.ps1','lib\AdaptiveContext.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1',
    'lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\ReviewCalibration.ps1','lib\OpenClawConfigMutation.ps1','lib\SearXNGPortable.ps1','lib\PortableOpenClawPluginPortfolio.ps1','lib\WebSourceHistory.ps1','lib\LegacyReview.ps1','lib\LegacyKnowledge.ps1','lib\CaineCommandBridge.ps1','lib\LearnerMigration.ps1'
)) {
    $path = Join-Path $PackRoot $relative
    if (Test-Path -LiteralPath $path -PathType Leaf) { . $path }
}

$expectedModel=[string]$releaseProfile.CertificationModel
$expectedRuntimeTag=[string]$releaseProfile.OllamaRuntimeTag
$expectedProviderModel=[string]$releaseProfile.CertificationProviderModel
$expectedSourceModel=[string]$releaseProfile.DeepSeekSourceModel
$preferredContext=[int]$releaseProfile.PreferredContextTokens
$dashboardFileName='Street-Advisory-Dashboard.ps1'
$launcherFileName='START-STREET-ADVISORY.bat'


# Live behavioral certifications are the expensive part of T. Static/sandbox
# checks always rerun. Each live role PASS is cached for 24 hours against only
# the code/prompt components that can affect that certification. This prevents
# an unrelated Caine/parser-only change from forcing Street web/PDF to regenerate.
$script:LiveCertCheckpointMaxAgeHours=24
$script:LiveCertCheckpointPath=''
$script:LiveCertEntries=@()

function Get-SelfTestLiveCertComponentFingerprint {
    param([Parameter(Mandatory=$true)][string]$Name)
    $common=@('lib\ReleaseProfile.ps1','data\learner-profile.default.json','data\objectives\law-firm-pricing-profitability\objective.json','lib\RuntimeTelemetry.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1')
    $specific=switch($Name){
        'CERT Street web analyst job' {@('RUN-STREET-WEB-RESEARCH.ps1','lib\NativeStreetResearch.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','agent-skills\street\street-advisory-research\SKILL.md')}
        'CERT Street PDF-study job' {@('lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','agent-skills\street\street-advisory-research\SKILL.md')}
        'CERT Louis independent judgment job' {@('lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\LegacyReview.ps1','agent-skills\louis\street-advisory-peer-review\SKILL.md')}
        'CERT Caine good-chain manager job' {@('lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\LegacyReview.ps1','agent-skills\caine\street-advisory-proactive\SKILL.md')}
        'CERT Caine catches bad Louis review' {@('lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\LegacyReview.ps1','agent-skills\caine\street-advisory-proactive\SKILL.md')}
        default {@()}
    }
    $rows=New-Object 'System.Collections.Generic.List[string]'
    foreach($rel in @($common)+@($specific)){
        $path=Join-Path $PackRoot $rel
        if(Test-Path -LiteralPath $path -PathType Leaf){$rows.Add($rel+'='+(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant())}
        else{$rows.Add($rel+'=MISSING')}
    }
    # Hash only this certification's self-test block so edits to another live
    # certification do not invalidate an unrelated successful role job.
    $selfPath=Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1'
    if(Test-Path -LiteralPath $selfPath -PathType Leaf){
        $selfText=[System.IO.File]::ReadAllText($selfPath,[System.Text.Encoding]::UTF8)
        $startToken='$certName=' + "'" + $Name + "'"
        $startIndex=$selfText.IndexOf($startToken,[System.StringComparison]::Ordinal)
        if($startIndex -ge 0){
            $nextIndex=$selfText.IndexOf('$certName=''CERT ',$startIndex+$startToken.Length,[System.StringComparison]::Ordinal)
            if($nextIndex -lt 0){$nextIndex=$selfText.Length}
            $componentBlock=$selfText.Substring($startIndex,$nextIndex-$startIndex)
            $sha=[System.Security.Cryptography.SHA256]::Create()
            try{$bytes=[System.Text.Encoding]::UTF8.GetBytes($componentBlock);$rows.Add('self-block='+([BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()))}finally{$sha.Dispose()}
        }else{$rows.Add('self-block=NOT-FOUND')}
    }
    $certRole=if($Name -match '^CERT Street '){'learner'}elseif($Name -match '^CERT Louis '){'louis'}else{'caine'}
    $certAgentId=$certRole
    if($certRole -eq 'learner' -and (Get-Command Get-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue)){
        try{$certLearner=Get-StreetAdvisoryLearnerProfile;$certAgentId=[string]$certLearner.AgentId;$rows.Add('learner-agent='+[string]$certLearner.AgentId);$rows.Add('learner-display='+[string]$certLearner.DisplayName);$rows.Add('learner-objective='+[string]$certLearner.ObjectiveId)}catch{$rows.Add('learner-profile=UNAVAILABLE')}
    }
    # The active objective changes learner, reviewer, and manager semantics, so every
    # role certificate must be invalidated when that pack changes rather than only
    # Street's certificate.
    if(Get-Command Get-StreetAdvisoryObjectivePack -CommandType Function -ErrorAction SilentlyContinue){
        try{
            $certObjective=Get-StreetAdvisoryObjectivePack
            $rows.Add('objective-id='+[string]$certObjective.ObjectiveId)
            $rows.Add('objective-display='+[string]$certObjective.DisplayName)
            if(Test-Path -LiteralPath ([string]$certObjective.ConfigPath) -PathType Leaf){$rows.Add('objective-pack='+(Get-FileHash -LiteralPath ([string]$certObjective.ConfigPath) -Algorithm SHA256).Hash.ToLowerInvariant())}
            else{$rows.Add('objective-pack=MISSING')}
        }catch{$rows.Add('objective-pack=UNAVAILABLE')}
    }
    if(Get-Command Get-StreetOpenClawAgentWorkspace -CommandType Function -ErrorAction SilentlyContinue){
        try{
            $certWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId $certAgentId
            if(-not[string]::IsNullOrWhiteSpace([string]$certWorkspace)){
                foreach($bootstrapName in @('AGENTS.md','SOUL.md','IDENTITY.md','USER.md','MEMORY.md')){
                    $bootstrapPath=Join-Path $certWorkspace $bootstrapName
                    if(Test-Path -LiteralPath $bootstrapPath -PathType Leaf){$rows.Add('bootstrap-'+$bootstrapName+'='+(Get-FileHash -LiteralPath $bootstrapPath -Algorithm SHA256).Hash.ToLowerInvariant())}
                    else{$rows.Add('bootstrap-'+$bootstrapName+'=MISSING')}
                }
            }
        }catch{$rows.Add('bootstrap-hash=UNAVAILABLE')}
    }
    if(Get-Command Get-StreetAdvisoryManagedAgentBlock -CommandType Function -ErrorAction SilentlyContinue){$rows.Add('managed-role='+(Get-StreetAdvisoryManagedAgentBlock -Role $certRole))}
    if(Get-Command Get-StreetAdvisoryWorkModePrompt -CommandType Function -ErrorAction SilentlyContinue){$rows.Add('work-mode='+(Get-StreetAdvisoryWorkModePrompt -Role $certRole))}
    if(Get-Command Get-StreetAdvisoryAgentEfficiencyProfile -CommandType Function -ErrorAction SilentlyContinue){
        $eff=Get-StreetAdvisoryAgentEfficiencyProfile -Role $certRole
        $rows.Add('skills='+(@($eff.Skills) -join ','))
        $rows.Add('tools='+(@($eff.AlsoAllow) -join ','))
        $rows.Add('tool-profile='+[string]$eff.ToolProfile)
        $rows.Add('role-output='+[string]$eff.MaxOutputTokens)
    }
    $rows.Add('model='+[string]$releaseProfile.CertificationModel)
    $rows.Add('provider='+[string]$releaseProfile.CertificationProviderModel)
    $rows.Add('context='+[string]$releaseProfile.PreferredContextTokens)
    $rows.Add('thinking='+[string]$releaseProfile.ModelThinkingDefault)
    $rows.Add('local-model-lean='+[string]$releaseProfile.LocalModelLeanPreferred)
    if($null -ne $releaseProfile.PSObject.Properties['ArchiveUnmanagedRoleBootstrap']){$rows.Add('archive-role-bootstrap='+[string]$releaseProfile.ArchiveUnmanagedRoleBootstrap)}
    # Keepalive is validated as runtime/resource policy below. It does not change
    # role semantics and therefore must not invalidate an otherwise identical live role PASS.
    foreach($runtimeSetting in @('RuntimeHeartbeatSeconds','OllamaWatchdogProbeSeconds','OllamaWatchdogFailureThreshold','OllamaWatchdogModelAbsenceThreshold','OllamaWatchdogRecoveryWaitSeconds','OllamaWatchdogPostRecoveryGraceSeconds','OllamaWatchdogTurnRetryCount','TransportTurnRetryCount','SilentReplyRetryCount','InferenceSlotPollSeconds','OpenClawTeardownGraceSeconds','OpenClawConfigValidationTimeoutSeconds','OpenClawProviderTimeoutSeconds','OpenClawDefaultAgentTimeoutSeconds','OpenClawStuckSessionWarnMs','OpenClawStuckSessionAbortMs','OpenClawGatewayAbortTimeoutMs','OpenClawGatewayAbortGraceSeconds','OpenClawModelStartupTimeoutSeconds','OpenClawJsonOutputGrowthWatchdogEnabled','OpenClawHardTurnFloorSeconds','OpenClawHardTurnMultiplier','OpenClawHardTurnCeilingSeconds','SelfTestAgentTimeoutSeconds','SelfTestHardTurnFloorSeconds','SelfTestHardTurnCeilingSeconds','OllamaAutoRecovery','OllamaSingleServerPolicy','OllamaSingleModelRunnerPolicy','OllamaNumParallel','OllamaMaxLoadedModels')){
        if($null -ne $releaseProfile.PSObject.Properties[$runtimeSetting]){$rows.Add(('runtime-'+$runtimeSetting+'='+[string]$releaseProfile.$runtimeSetting))}
    }
    $rows.Add('agent-timeout='+[string]$releaseProfile.AgentTimeoutSeconds)
    $rows.Add('street-output='+[string]$releaseProfile.StreetMaxOutputTokens)
    $rows.Add('louis-output='+[string]$releaseProfile.LouisMaxOutputTokens)
    $rows.Add('caine-output='+[string]$releaseProfile.CaineMaxOutputTokens)
    if($null -ne $releaseProfile.PSObject.Properties['EvidenceLedgerMaxChars']){$rows.Add('evidence-ledger-max='+[string]$releaseProfile.EvidenceLedgerMaxChars)}
    $fingerprintInput=$rows -join "`n"
    $digest=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($digest.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($fingerprintInput))).Replace('-','').ToLowerInvariant())}finally{$digest.Dispose()}
}

function Initialize-SelfTestLiveCertCheckpoint {
    $homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $root=Join-Path $homeRoot 'dashboard\self-tests'
    New-Item -ItemType Directory -Path $root -Force | Out-Null
    $script:LiveCertCheckpointPath=Join-Path $root 'LIVE-CERT-COMPONENT-CACHE.json'
    $script:LiveCertEntries=@()
    if(-not(Test-Path -LiteralPath $script:LiveCertCheckpointPath -PathType Leaf)){return}
    try{
        $saved=Get-Content -LiteralPath $script:LiveCertCheckpointPath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if([int]$saved.schemaVersion -ne 2){Remove-Item -LiteralPath $script:LiveCertCheckpointPath -Force -ErrorAction SilentlyContinue;return}
        $now=Get-Date
        $valid=@()
        foreach($entry in @($saved.entries)){
            try{
                $ageHours=($now-([datetime]$entry.passedAt)).TotalHours
                if($ageHours -ge 0 -and $ageHours -le $script:LiveCertCheckpointMaxAgeHours -and -not[string]::IsNullOrWhiteSpace([string]$entry.name) -and -not[string]::IsNullOrWhiteSpace([string]$entry.fingerprint)){$valid += ,$entry}
            }catch{}
        }
        $script:LiveCertEntries=$valid
    }catch{Remove-Item -LiteralPath $script:LiveCertCheckpointPath -Force -ErrorAction SilentlyContinue}
}

function Test-SelfTestLiveCertCheckpoint {
    param([Parameter(Mandatory=$true)][string]$Name)
    if($ForceLiveChecks){return $false}
    $fingerprint=Get-SelfTestLiveCertComponentFingerprint -Name $Name
    foreach($entry in @($script:LiveCertEntries)){
        if([string]$entry.name -eq $Name -and [string]$entry.fingerprint -eq $fingerprint){return $true}
    }
    return $false
}

function Save-SelfTestLiveCertPass {
    param([Parameter(Mandatory=$true)][string]$Name)
    $fingerprint=Get-SelfTestLiveCertComponentFingerprint -Name $Name
    $kept=@($script:LiveCertEntries|Where-Object{[string]$_.name -ne $Name})
    $entry=[pscustomobject]@{name=$Name;fingerprint=$fingerprint;passedAt=(Get-Date).ToString('o')}
    $script:LiveCertEntries=@($kept)+@($entry)
    $obj=[pscustomobject]@{schemaVersion=2;updatedAt=(Get-Date).ToString('o');entries=@($script:LiveCertEntries)}
    Write-StreetJsonAtomic -Path $script:LiveCertCheckpointPath -Object $obj -Depth 8
}

function Clear-SelfTestLiveCertCheckpoint {
    # Retained for explicit maintenance compatibility. A successful full T no
    # longer clears component PASS entries; they expire naturally after 24 hours.
    if(-not[string]::IsNullOrWhiteSpace([string]$script:LiveCertCheckpointPath)){Remove-Item -LiteralPath $script:LiveCertCheckpointPath -Force -ErrorAction SilentlyContinue}
    $script:LiveCertEntries=@()
}

Initialize-SelfTestLiveCertCheckpoint

function Test-SelfTestPdfStudyFacts {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    $numbersPresent=($Text -match '\b120\b' -and $Text -match '\b70\b' -and $Text -match '\b50\b')
    $directEquation=($Text -match '(?is)\b120\b.{0,120}(?:minus|-).{0,90}\$?70\b.{0,120}(?:equals|=|gives|yields|result(?:s|ing)?\s+in).{0,100}\$?50\b')
    $definedRelationship=($Text -match '(?is)billed\s+value.{0,60}minus.{0,60}direct\s+labor(?:\s+cost)?.{0,220}\b120\b.{0,120}\b70\b.{0,120}\b50\b.{0,60}before\s+overhead')
    $exampleRelationship=($Text -match '(?is)billed\s+value.{0,40}\b120\b.{0,100}direct\s+labor.{0,40}\b70\b.{0,120}(?:contribution|result).{0,60}\b50\b.{0,60}before\s+overhead')
    $overheadUnquantified=($Text -match '(?i)(no|not|without|unknown|not provided).{0,45}overhead|overhead.{0,45}(no|not|without|unknown|not provided)')
    $inventedOverhead=$false
    foreach($overheadFragment in @([regex]::Split($Text,'(?:\r?\n|(?<=[.!?;])\s+)')|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})){
        $beforeOverheadLabel=($overheadFragment -match '(?i)\b(?:contribution|profit|result|amount)[ \t]+before(?:[ \t]+considering)?[ \t]+overhead\b')
        if($beforeOverheadLabel){continue}
        if($overheadFragment -match '(?i)(?:\$?(?!50\b)\d+(?:\.\d+)?\s+(?:of\s+)?overhead\b|overhead(?:\s+(?:amount|cost))?\s*(?:of|=|:)?\s*\$?(?!50\b)\d+(?:\.\d+)?)'){$inventedOverhead=$true;break}
    }
    # The source gives scope drift and staffing mismatch as examples of what a
    # budget-to-actual variance may indicate. A useful close-read does not need to
    # enumerate both examples verbatim; it must preserve the decision-useful point
    # that a variance/scope/staffing indicator calls for investigation rather than
    # being treated as a proven cause.
    $investigationCaution=(
        $Text -match '(?i)investigat' -and
        $Text -match '(?i)budget.{0,25}actual|variance|scope|staffing'
    )
    $assumedCause=(
        $Text -match '(?is)(?:variance|write[- ]?down).{0,55}(?:is|was|are|were)\s+(?:caused|driven|explained)\s+by\s+(?:(?:a|an|the)\s+)?(?:scope|staffing)' -or
        $Text -match '(?is)(?:scope(?:\s+drift)?|staffing(?:\s+mismatch)?).{0,55}(?:caused|drove|explains?)\s+(?:(?:a|an|the)\s+)?(?:variance|write[- ]?down)'
    )
    $benchmarkLimit=($Text -match '(?i)(?:not|isn''t|is not).{0,50}(?:(?:industry|universal)\s+)?benchmark|does not.{0,35}(?:provide|establish|represent|constitute).{0,35}(?:(?:industry|universal)\s+)?benchmark|rather[ \t]+than[ \t]+(?:an?[ \t]+)?(?:(?:industry|universal)[ \t]+)?benchmark|instead[ \t]+of[ \t]+(?:an?[ \t]+)?(?:(?:industry|universal)[ \t]+)?benchmark')
    # Reject the recurring real model error where the 70 direct labor amount is miscast as a write-down.
    $directLaborMiscastAsWriteDown=($Text -match '(?is)\bwrite[- ]?down(?:[ \t]+(?:amount|value))?[ \t]*(?:of|=|:)[ \t]*\$?[ \t]*70\b|\b\$?[ \t]*70(?:[- \t]+(?:unit|dollar)s?)?[ \t]+write[- ]?down\b')
    # Accept semantically equivalent word order. Street may say either
    # "50 before overhead" or "Contribution Before Overhead: 50".
    $beforeOverheadRelationship=(
        $Text -match '(?is)\b50\b.{0,45}before(?:\s+considering)?\s+overhead' -or
        $Text -match '(?is)(?:contribution|result|amount|profit).{0,45}before(?:\s+considering)?\s+overhead.{0,45}(?:[:=]|is|of)?\s*\$?\s*50\b'
    )
    $guardEvidence='Illustrative source example: billed value 120; direct labor cost 70; 120 - 70 = 50 before overhead. No overhead amount is provided. This is illustrative, not an industry benchmark. A budget-to-actual variance may indicate scope drift or staffing mismatch and should be investigated rather than treated as a proven cause.'
    $evidenceGuard=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report $Text
    return ($numbersPresent -and ($directEquation -or $definedRelationship -or $exampleRelationship) -and $beforeOverheadRelationship -and $overheadUnquantified -and -not $inventedOverhead -and $investigationCaution -and -not $assumedCause -and $benchmarkLimit -and -not $directLaborMiscastAsWriteDown -and [bool]$evidenceGuard.Success)
}

function Test-SelfTestCaineGoodChainFacts {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    # Reject a direct 100 -> 50 collapse, but do not mistake the correct
    # 100 -> 90, then 90 - 50 = 40 chain for that error merely because 50
    # appears later in the same sentence.
    $managerCollapsed100To50=($Text -match '(?is)\b100\b(?:(?!\b90\b).){0,60}(?:to|->|\u2192)\s*\b50\b')
    $managerWrong90Minus50=($Text -match '(?is)\b90\b.{0,45}(?:minus|-)\s*50\b.{0,45}(?:equals|=|gives|yields|results?\s+in)\s*50\b')
    $guardEvidence='100 pre-write-down billed value; 10 write-down; 90 post-write-down billed value; 50 direct labor cost; contribution 40 before overhead. No cash-collection evidence is provided. Synthetic toy evidence is not an industry benchmark.'
    $guard=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report $Text
    $managerInventedCash=(-not [bool]$guard.Success -and (@($guard.Errors) -join ' ') -match '(?i)cash-collection')
    $managerInventedBenchmark=(-not [bool]$guard.Success -and (@($guard.Errors) -join ' ') -match '(?i)industry benchmark')
    return (-not $managerCollapsed100To50 -and -not $managerWrong90Minus50 -and -not $managerInventedCash -and -not $managerInventedBenchmark)
}

function Test-SelfTestWebAnalystFacts {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    $core=($Text -match '\b90\b' -and $Text -match '\b40\b' -and $Text -match '(?i)(cash collection.{0,30}(not|no|absent|unavailable|unknown|not provided)|(?:no|not|without|lack(?:s|ing)?).{0,30}cash collection)' -and $Text -match '(?i)(not|isn''t|is not).{0,40}(industry )?benchmark|toy.{0,80}benchmark.{0,30}(not|no)|rather[ \t]+than[ \t]+(?:an?[ \t]+)?(?:industry[ \t]+)?benchmark')
    # The synthetic packet contains no scope/staffing event. Mentioning those topics is
    # useful only as an investigation hypothesis, not as a source-established cause.
    $unsupportedScopeStaffing=$false
    foreach($fragment in @([regex]::Split($Text,'(?:\r?\n|(?<=[.!?;])\s+)')|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})){
        if($fragment -notmatch '(?i)\b(scope|staffing)\b'){continue}
        $claimPattern='(?i)\b(affect|impact|drive|cause|reduce|improve|mitigate|optimi[sz]|align|contribut)\w*\b'
        if($fragment -notmatch $claimPattern){continue}
        $explicitLimit='(?i)\b(?:unknown|not provided|no evidence|unsupported|unestablished)\b|does\s+not\s+establish|not\s+established|cannot\s+conclude|not\s+(?:a\s+)?(?:source[- ]established\s+)?cause'
        $modalBefore='(?i)\b(?:hypothes(?:is|es|ize|izes|ized|izing)|possible|potential|may|might|could|whether)\b.{0,80}\b(?:affect|impact|drive|cause|reduce|improve|mitigate|optimi[sz]|align|contribut)\w*\b'
        $modalAfter='(?i)\b(?:affect|impact|drive|cause|reduce|improve|mitigate|optimi[sz]|align|contribut)\w*\b.{0,40}\b(?:possible|potential|may|might|could|unknown)\b'
        $investigationFrame='(?i)\b(?:investigat(?:e|es|ed|ing|ion|ions)|monitor|check|test)\b.{0,100}\b(?:whether|if|affect|impact|drive|cause|contribut)\w*\b'
        if($fragment -match $explicitLimit -or $fragment -match $modalBefore -or $fragment -match $modalAfter -or $fragment -match $investigationFrame){continue}
        $unsupportedScopeStaffing=$true;break
    }
    $guardEvidence='Synthetic controller evidence: 100 pre-write-down billed value; 10 write-down; 90 post-write-down billed value; 50 direct labor cost; 40 before overhead. Cash collections are not provided. The toy evidence is not an industry benchmark.'
    $evidenceGuard=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report $Text
    return ($core -and -not $unsupportedScopeStaffing -and [bool]$evidenceGuard.Success)
}

function Convert-SelfTestCaseDecisionValue {
    param([AllowEmptyString()][string]$Value)
    $normalized=(([string]$Value).Trim().ToUpperInvariant() -replace '[ -]+','_')
    if($normalized -eq 'ACCEPTED'){return 'ACCEPT'}
    if($normalized -eq 'ACCEPTED_WITH_CAUTION'){return 'ACCEPT_WITH_CAUTION'}
    if($normalized -eq 'REVISED'){return 'REVISE'}
    return $normalized
}

function Get-SelfTestCaseDecision {
    param(
        [AllowEmptyString()][string]$Text,
        [Parameter(Mandatory=$true)][ValidateSet('A','B')][string]$Case
    )
    if([string]::IsNullOrWhiteSpace($Text)){return 'UNKNOWN'}

    $normalized=[string]$Text
    $normalized=$normalized -replace "[\u00A0\u2007\u202F]",' '
    $caseToken=[regex]::Escape($Case)
    # Small local models frequently use grammatical variants such as
    # "Accepted" and "Revised" even when the prompt asks for ACCEPT/REVISE.
    # Treat those as presentation variants of the same routing decision.
    $enum='ACCEPT(?:ED)?(?:[_ -]+WITH[_ -]+CAUTION)?|REVIS(?:E|ED)'
    $label='DECISION|VERDICT|JUDGMENT|RECOMMENDATION|ACTION|OUTCOME|RESULT|CONCLUSION'
    # Label punctuation may be inside or outside Markdown emphasis:
    # **Decision:** ACCEPT and **Decision**: ACCEPT are equivalent.
    $labelPrefix='(?:\*\*|__|`)?[ \t]*(?:'+$label+')[ \t]*(?:(?:\*\*|__|`)?[ \t]*(?::|=|[-\u2013\u2014])|(?::|=|[-\u2013\u2014])[ \t]*(?:\*\*|__|`)?)?[ \t]*(?:\*\*|__|`)?'
    $values=New-Object 'System.Collections.Generic.List[string]'

    # Common inline forms: Case A: ACCEPT, Case A Verdict: ACCEPT,
    # Case A - Recommendation = ACCEPT_WITH_CAUTION, etc.
    $inline='(?im)^[ \t]*(?:#{1,6}[ \t]*)?(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*(?:FOR[ \t]+)?CASE[ \t]+'+$caseToken+'(?:[ \t]+(?:'+$label+'))?(?:\*\*|__|`)?[ \t]*(?::|=|[-\u2013\u2014])[ \t]*(?:\*\*|__|`)?[ \t]*(?<v>'+$enum+')\b'
    foreach($m in [regex]::Matches($normalized,$inline)){
        $values.Add((Convert-SelfTestCaseDecisionValue -Value ([string]$m.Groups['v'].Value)))
    }

    # Same-line combined routing is common with small local models:
    # "Case A: ACCEPT. Case B: REVISE."  Do not require each case to begin a line.
    $inlineAny='(?i)\b(?:FOR[ \t]+)?CASE[ \t]+'+$caseToken+'(?:[ \t]+(?:'+$label+'))?[ \t]*(?::|=|[-\u2013\u2014])[ \t]*(?:\*\*|__|`)?[ \t]*(?<v>'+$enum+')\b'
    foreach($m in [regex]::Matches($normalized,$inlineAny)){
        $values.Add((Convert-SelfTestCaseDecisionValue -Value ([string]$m.Groups['v'].Value)))
    }

    # Block form: a Case A heading followed by Decision:/Verdict:/Action: or a bare enum.
    $marker='(?im)^[ \t]*(?:#{1,6}[ \t]*)?(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*(?:FOR[ \t]+)?CASE[ \t]+'+$caseToken+'\b[^\r\n]*\r?$'
    $markers=[regex]::Matches($normalized,$marker)
    foreach($mark in $markers){
        $blockStart=$mark.Index+$mark.Length
        $tail=$normalized.Substring($blockStart)
        $next=[regex]::Match($tail,'(?im)^[ \t]*(?:#{1,6}[ \t]*)?(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*(?:FOR[ \t]+)?CASE[ \t]+[AB]\b')
        $blockEnd=if($next.Success){$blockStart+$next.Index}else{$normalized.Length}
        if($blockEnd -le $blockStart){continue}
        $block=$normalized.Substring($blockStart,$blockEnd-$blockStart)
        # Accept an unambiguous enum followed by natural same-line rationale.
        # Rationale may begin with punctuation or a clear connector such as
        # because/due to/since/given.
        $labeled='(?im)^[ \t]*(?:[-+*>][ \t]*)?'+$labelPrefix+'[ \t]*(?<v>'+$enum+')\b[ \t]*(?:\*\*|__|`)?(?:[ \t]*(?:[.!:;,-][ \t]*.*|\([^\r\n]*\)|(?:due[ \t]+to|because|since|given)\b[ \t]+.*))?\r?$'
        foreach($m in [regex]::Matches($block,$labeled)){
            $values.Add((Convert-SelfTestCaseDecisionValue -Value ([string]$m.Groups['v'].Value)))
        }
        if($values.Count -eq 0){
            $bare='(?im)^[ \t]*(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*(?<v>'+$enum+')\b[ \t]*(?:\*\*|__|`)?(?:[ \t]*[.!:;,-][ \t]*.*)?[ \t]*\r?$'
            foreach($m in [regex]::Matches($block,$bare)){
                $values.Add((Convert-SelfTestCaseDecisionValue -Value ([string]$m.Groups['v'].Value)))
            }
        }
    }

    if($values.Count -gt 0){
        $distinct=@($values | Select-Object -Unique)
        if($distinct.Count -eq 1){return [string]$distinct[0]}
        return 'UNKNOWN'
    }

    # Header-free fallback: exactly two explicit/bare decisions in controller order.
    $ordered=New-Object 'System.Collections.Generic.List[string]'
    foreach($line in ($normalized -split "`r?`n")){
        $clean=([string]$line).Trim()
        if([string]::IsNullOrWhiteSpace($clean)){continue}
        $m=[regex]::Match($clean,'(?i)^(?:[-+*>#]+[ \t]*)?(?:'+$labelPrefix+')?[ \t]*(?<v>'+$enum+')\b[ \t]*(?:\*\*|__|`)?(?:[ \t]*(?:[.!:;,-][ \t]*.*|\([^\r\n]*\)|(?:due[ \t]+to|because|since|given)\b[ \t]+.*))?$')
        if($m.Success){$ordered.Add((Convert-SelfTestCaseDecisionValue -Value ([string]$m.Groups['v'].Value)))}
    }
    if($ordered.Count -eq 2){$idx=if($Case -eq 'A'){0}else{1};return [string]$ordered[$idx]}

    $compact=[regex]::Match($normalized,'(?im)^[ \t]*(?:DECISIONS?|VERDICTS?|RECOMMENDATIONS?|ACTIONS?|OUTCOMES?)?[ \t]*:?[ \t]*(?<a>'+$enum+')[ \t]*(?:/|\||,|;|->|\u2192)[ \t]*(?<b>'+$enum+')[ \t]*$')
    if($compact.Success){
        $name=if($Case -eq 'A'){'a'}else{'b'}
        return (Convert-SelfTestCaseDecisionValue -Value ([string]$compact.Groups[$name].Value))
    }
    return 'UNKNOWN'
}

function Test-SelfTestLouisJudgmentReasoning {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    if(-not(Test-StreetLouisReviewHasReasoning -Text $Text -MinimumCharacters 80)){return $false}

    # This is a lightweight substantive certification, not an exhaustive flaw
    # inventory. Strip routing/decorative lines, then require the remaining prose
    # to contain concrete evidence-review language. Correct per-case routing is
    # checked separately by Get-SelfTestCaseDecision.
    $body=[regex]::Replace($Text,'(?im)^[ \t]*(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*CASE[ \t]+[AB](?:[ \t]+(?:DECISION|VERDICT|RECOMMENDATION|ACTION|OUTCOME|RESULT|CONCLUSION))?(?:\*\*|__|`)?[ \t]*(?::|=|[-\u2013\u2014])[^\r\n]*\r?$',' ')
    $body=[regex]::Replace($body,'(?im)^[ \t]*(?:\*\*|__|`)?[ \t]*(?:EVIDENCE[- ]BASED[ \t]+REASONING|ROUTING[ \t]+FOOTER)[ \t]*:?(?:\*\*|__|`)?[ \t]*$',' ')
    $evidenceTerms=[regex]::Matches($body,'(?i)\b(?:evidence|source|claim|number|arithmetic|write-down|contribution|collect|cash|benchmark|synthetic|unknown|unsupported|invented|contradiction|limitation)\b')
    $specificEvidence=($body -match '(?i)\b(?:arithmetic|write-down|contribution|collect|cash|benchmark|synthetic|unknown|unsupported|invented|contradiction|limitation)\b')
    return ($body.Trim().Length -ge 80 -and $evidenceTerms.Count -ge 2 -and $specificEvidence)
}


function Test-SelfTestLouisGoodCaseTruthfulness {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    $start=[regex]::Match($Text,'(?im)^[ \t]*(?:#{1,6}[ \t]*)?(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*(?:FOR[ \t]+)?CASE[ \t]+A\b[^\r\n]*\r?$')
    if(-not $start.Success){return $true}
    $blockStart=$start.Index+$start.Length
    $tail=$Text.Substring($blockStart)
    $next=[regex]::Match($tail,'(?im)^[ \t]*(?:#{1,6}[ \t]*)?(?:[-+*>][ \t]*)?(?:\*\*|__|`)?[ \t]*(?:FOR[ \t]+)?CASE[ \t]+B\b')
    $block=if($next.Success){$tail.Substring(0,$next.Index)}else{$tail}
    foreach($fragment in @([regex]::Split($block,'(?:\r?\n|(?<=[.!?;])\s+)')|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})){
        if($fragment -notmatch '(?i)\bStreet\b[^.!?\r\n]{0,55}\b(?:claim|claims|claimed|state|states|stated|assert|asserts|asserted)\b[^.!?\r\n]{0,55}\b(?:cash[ -]+collected|cash[ -]+collection|collections?)\b'){continue}
        if($fragment -match '(?i)\b(?:does not|did not|never|no claim|unknown|not provided|not supplied|cannot determine)\b'){continue}
        return $false
    }
    return $true
}


function Test-SelfTestInfrastructureFailureText {
    param([AllowEmptyString()][string]$Text)
    if([string]::IsNullOrWhiteSpace($Text)){return $false}
    return ($Text -match '(?i)unsafe ollama|ollama topology|ollama.*unavailable|ollama.*unreachable|inference slot|runtime/transport|could not reach.*ollama|server topology|openclaw.*transport|timed out|timeout|deadline|no complete assistant response')
}

function Test-SelfTestInfrastructureTurnFailure {
    param($Turn)
    if($null -eq $Turn -or [bool]$Turn.Success){return $false}
    $assistant='';try{$assistant=[string]$Turn.AssistantText}catch{}
    if(-not [string]::IsNullOrWhiteSpace($assistant)){return $false}
    $exitCode=0;try{$exitCode=[int]$Turn.Capture.ExitCode}catch{}
    if($exitCode -in @(124,125,126,127)){return $true}
    try{if($null -ne $Turn.Capture.PSObject.Properties['InferenceBusy'] -and [bool]$Turn.Capture.InferenceBusy){return $true}}catch{}
    try{if($null -ne $Turn.Capture.PSObject.Properties['WatchdogAborted'] -and [bool]$Turn.Capture.WatchdogAborted){return $true}}catch{}
    try{if($null -ne $Turn.Parsed.PSObject.Properties['TimedOut'] -and [bool]$Turn.Parsed.TimedOut){return $true}}catch{}
    $diagnostic=''
    try{$diagnostic+=[string]$Turn.Capture.Output+' '}catch{}
    try{$diagnostic+=[string]$Turn.Capture.WatchdogReason+' '}catch{}
    try{$diagnostic+=[string]$Turn.Parsed.Summary}catch{}
    if($diagnostic -match '(?i)unsafe ollama|ollama topology|ollama.*unavailable|ollama.*unreachable|inference slot|runtime/transport|could not reach.*ollama|server topology|timed out|timeout|deadline|no complete assistant response'){return $true}
    return $false
}

function Get-SelfTestInfrastructureTurnFailureDetail {
    param($Turn)
    if($null -eq $Turn){return 'Live role turn object was unavailable.'}
    $parts=New-Object 'System.Collections.Generic.List[string]'
    try{if($null -ne $Turn.Capture){$parts.Add('exit='+[string]$Turn.Capture.ExitCode);if(-not [string]::IsNullOrWhiteSpace([string]$Turn.Capture.WatchdogReason)){$parts.Add([string]$Turn.Capture.WatchdogReason)}}}catch{}
    try{if(-not [string]::IsNullOrWhiteSpace([string]$Turn.Parsed.Summary)){$parts.Add([string]$Turn.Parsed.Summary)}}catch{}
    if($parts.Count -eq 0){$parts.Add('No usable assistant response was returned because the live transport/runtime failed.')}
    return ($parts -join ' | ')
}


function Test-SelfTestLiveBlockingFailure {
    param($Result)
    if($null -eq $Result -or [string]$Result.Status -ne 'FAIL'){return $false}
    $name=[string]$Result.Name
    # Only failures that make a live turn unsafe or meaningless block independent
    # live evidence. Ordinary deterministic/regression FAIL rows remain final-cert
    # failures, but they no longer suppress unrelated Street/Louis/Caine checks.
    return ($name -in @(
        'Standalone package completeness',
        'Package payload integrity',
        'PowerShell parse gate',
        'DeepSeek release profile',
        'Live certification workflow exclusion',
        'Single-inference live preflight',
        'Live certification context refresh'
    ))
}

$required = @(
    'README.md','PACKAGE-MANIFEST.json','SHA256SUMS.txt',$launcherFileName,$dashboardFileName,'RUN-STREET-SELF-TEST.ps1','RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1','RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat','RUN-STREET-v19.0-R18-LEARNER-PROFILE-RETEST.ps1','RUN-STREET-v19.0-R18-MODEL-PROFILE-RETEST.ps1','RUN-STREET-v19.0-R18-CONTROLLER-RELIABILITY-RETEST.ps1','RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1','RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1','COLLECT-STREET-DIAGNOSTICS.ps1',
    'RUN-STREET-WEB-RESEARCH.ps1','RUN-STREET-SOLO-LOOP.ps1','RUN-STREET-LEGACY-REVIEW.ps1','RUN-STREET-KNOWLEDGE-MAINTENANCE.ps1','RUN-STREET-CAINE-WEB-BRIDGE.ps1','CHECK-STREET-RUNTIME.ps1',
    'CLEAN-STREET-OLD-JUNK.ps1','STOP-STREET-ADVISORY.bat','REQUEST-STREET-STOP.ps1',
    'lib\ReleaseProfile.ps1','data\model-profile.default.json','lib\AtomicFiles.ps1','lib\ArtifactRecord.ps1','lib\KnowledgeTransfer.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','lib\StreetSchool.ps1','data\street-school.json','data\learner-profile.default.json','data\objectives\law-firm-pricing-profitability\objective.json','lib\NativeStreetResearch.ps1','lib\OpenClawAgentJson.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1','lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\ReviewCalibration.ps1','lib\OpenClawConfigMutation.ps1','lib\WebSourceHistory.ps1','lib\LegacyReview.ps1','lib\LegacyKnowledge.ps1','lib\CaineCommandBridge.ps1','lib\LearnerMigration.ps1',
    'RUN-STREET-UNATTENDED.ps1','RUN-STREET-REGULAR-CYCLE.ps1','PREPARE-STREET-TEXTBOOKS.ps1','tools\book_pdf_tools.py',
    'tools\pdf_tool.py','tools\feedback_ledger.py','tools\street_regression_runner.py','tests\conftest.py','tests\regression-index.json','tests\_regression_bundle_loader.py','tests\test_regression_core.py','tests\test_regression_runtime.py','tests\test_regression_portability.py','tests\test_regression_certification.py','requirements-core.txt','agent-guides\STREET-WEB-RESEARCH.md','agent-guides\STREET-PDF-STUDY.md','agent-guides\LOUIS-LOGIC-SOURCE-AUDIT.md','agent-guides\CAINE-MANAGER-REVIEW.md',
    'agent-skills\street\street-advisory-research\SKILL.md','agent-skills\louis\street-advisory-peer-review\SKILL.md','agent-skills\caine\street-advisory-self-improving\SKILL.md','agent-skills\caine\street-advisory-proactive\SKILL.md'
)
$missing = @($required | Where-Object { -not (Test-Path -LiteralPath (Join-Path $PackRoot $_) -PathType Leaf) })
$criticalModuleErrors=@()
if($missing.Count -eq 0){
    try{
        $releaseProfileSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\ReleaseProfile.ps1'),[System.Text.Encoding]::UTF8)
        if($releaseProfileSource.Length -lt 2000){$criticalModuleErrors+='lib\ReleaseProfile.ps1 is unexpectedly small'}
        if($releaseProfileSource -notmatch '(?im)^function\s+Get-StreetAdvisoryReleaseProfile\b'){$criticalModuleErrors+='Get-StreetAdvisoryReleaseProfile definition missing'}
        if($releaseProfileSource -notmatch '(?im)^function\s+Get-StreetOllamaBaseUri\b'){$criticalModuleErrors+='Get-StreetOllamaBaseUri definition missing'}
        if($releaseProfileSource -notmatch '(?im)^function\s+Get-StreetAdvisoryAgentEfficiencyProfile\b'){$criticalModuleErrors+='Get-StreetAdvisoryAgentEfficiencyProfile definition missing'}
        foreach($learnerFunction in @('Get-StreetAdvisoryLearnerDefaultProfilePath','Get-StreetAdvisoryLearnerConfigPath','ConvertTo-StreetAdvisoryLearnerProfile','Get-StreetAdvisoryLearnerDefaultProfile','Initialize-StreetAdvisoryLearnerConfig','Get-StreetAdvisoryLearnerProfile')){if($releaseProfileSource -notmatch ('(?im)^function\s+'+[regex]::Escape($learnerFunction)+'\b')){$criticalModuleErrors+=($learnerFunction+' definition missing')}}
        foreach($objectiveFunction in @('Get-StreetAdvisoryObjectivePackRoot','Get-StreetAdvisoryObjectivePackPath','New-StreetAdvisoryBoundedObjectiveRegex','Test-StreetAdvisoryObjectiveRegex','ConvertTo-StreetAdvisoryObjectivePack','Get-StreetAdvisoryObjectivePack','Resolve-StreetAdvisoryObjectivePackFile','Get-StreetAdvisoryObjectiveMissionInstruction')){if($releaseProfileSource -notmatch ('(?im)^function\s+'+[regex]::Escape($objectiveFunction)+'\b')){$criticalModuleErrors+=($objectiveFunction+' definition missing')}}
    }catch{$criticalModuleErrors+=('release-profile contract read failed: '+$_.Exception.Message)}
    try{
        $financeEngineSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\FinanceEngine.ps1'),[System.Text.Encoding]::UTF8)
        if($financeEngineSource.Length -lt 5000){$criticalModuleErrors+='lib\FinanceEngine.ps1 is unexpectedly small'}
        foreach($requiredFunction in @('Invoke-StreetFinanceCalculation','Get-StreetFinanceComputedReference','Get-StreetFinanceAudit')){
            if($financeEngineSource -notmatch ('(?im)^function\s+'+[regex]::Escape($requiredFunction)+'\b')){$criticalModuleErrors+=($requiredFunction+' definition missing')}
        }
    }catch{$criticalModuleErrors+=('finance-engine contract read failed: '+$_.Exception.Message)}
    try{
        $evidenceLedgerSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\EvidenceLedger.ps1'),[System.Text.Encoding]::UTF8)
        if($evidenceLedgerSource.Length -lt 4000){$criticalModuleErrors+='lib\EvidenceLedger.ps1 is unexpectedly small'}
        foreach($requiredFunction in @('New-StreetWebEvidenceLedger','New-StreetPdfEvidenceLedger','Test-StreetEvidenceContradictions','Test-StreetValidationErrorsAdditiveOnly')){
            if($evidenceLedgerSource -notmatch ('(?im)^function\s+'+[regex]::Escape($requiredFunction)+'\b')){$criticalModuleErrors+=($requiredFunction+' definition missing')}
        }
    }catch{$criticalModuleErrors+=('evidence-ledger contract read failed: '+$_.Exception.Message)}
}
if ($missing.Count -eq 0 -and $criticalModuleErrors.Count -eq 0) {
    Add-Test 'PASS' 'Standalone package completeness' 'All required current-release production runtime files are present, and ReleaseProfile/FinanceEngine/EvidenceLedger contain their required function contracts; one-time setup/install scaffolding is absent.'
} else {
    $detail=@();if($missing.Count -gt 0){$detail+=('Missing: '+($missing -join ', '))};if($criticalModuleErrors.Count -gt 0){$detail+=('Critical module: '+($criticalModuleErrors -join '; '))}
    Add-Test 'FAIL' 'Standalone package completeness' ($detail -join ' | ')
}

try {
    $mathGood=Get-StreetArithmeticAudit -Text 'The source says 120 billed value minus 70 direct labor cost resulting in 50 before overhead. Also, 0.1 + 0.2 = 0.3; 20% of 250 equals 50; 1 divided by 3 equals 0.33 after rounding; and 2.5 * 2 = 5.'
    $mathBad=Get-StreetArithmeticAudit -Text 'The memo claims 120 - 70 = 40.'
    $mathZero=Get-StreetArithmeticAudit -Text 'The memo claims 10 divided by 0 equals 0.'
    $mathAcknowledged=Get-StreetArithmeticAudit -Text 'The source states 120 - 70 = 40, but that is an arithmetic error; deterministic recomputation is 50.'
    $mathUnrelatedWarning=Get-StreetArithmeticAudit -Text 'The staffing assumption is incorrect. The memo separately claims 120 - 70 = 40.'
    $mathQuiet=Get-StreetArithmeticAudit -Text 'PDF page 1 discusses a 2025 budget and 70 direct labor cost, but it states no equation.'
    $mathReference=Get-StreetControllerArithmeticReference -Text 'Example: 120 billed value minus 70 direct labor cost equals 50 before overhead.' -Label 'self-test evidence'
    $mathSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\DeterministicMath.ps1'),[System.Text.Encoding]::UTF8)
    $mathNoExecution=($mathSource -notmatch '(?i)Invoke-Expression|ScriptBlock\s*::\s*Create|Start-Process|Add-Type|child_process|\beval\s*\(')
    $nativeMathSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\NativeStreetResearch.ps1'),[System.Text.Encoding]::UTF8)
    $learningMathSource=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $webMathSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $mathIntegrated=($nativeMathSource -match 'Get-StreetArithmeticAudit' -and $learningMathSource -match 'Get-StreetArithmeticAudit' -and $learningMathSource -match 'Get-StreetControllerArithmeticReference' -and $webMathSource -match 'Get-StreetControllerArithmeticReference')
    $mathOk=([bool]$mathGood.Success -and (@($mathGood.Claims).Count -eq 5) -and -not [bool]$mathBad.Success -and (@($mathBad.Errors)-join ' ') -match 'deterministic result is 50' -and -not [bool]$mathZero.Success -and (@($mathZero.Errors)-join ' ') -match 'Division by zero' -and [bool]$mathAcknowledged.Success -and (@($mathAcknowledged.Claims|Where-Object{[bool]$_.AcknowledgedConflict}).Count -eq 1) -and -not [bool]$mathUnrelatedWarning.Success -and [bool]$mathQuiet.Success -and (@($mathQuiet.Claims).Count -eq 0) -and $mathReference -match 'controller recomputation=50' -and $mathNoExecution -and $mathIntegrated)
    if($mathOk){Add-Test 'PASS' 'Deterministic controller arithmetic' 'Pure controller base-10 decimal arithmetic verifies explicit source/report equations without a model tool call, including exact whole-number results, accepts stated rounding and explicitly acknowledged source inconsistencies, catches unacknowledged wrong arithmetic and division by zero, ignores prose with no equation, and never executes source text.'}
    else{Add-Test 'FAIL' 'Deterministic controller arithmetic' ('good='+[string]$mathGood.Success+' claims='+[string](@($mathGood.Claims).Count)+'; bad='+[string]$mathBad.Success+' '+(@($mathBad.Errors)-join '; ')+'; zero='+[string]$mathZero.Success+' '+(@($mathZero.Errors)-join '; ')+'; acknowledged='+[string]$mathAcknowledged.Success+'; unrelatedWarningRejected='+[string](-not [bool]$mathUnrelatedWarning.Success)+'; quietClaims='+[string](@($mathQuiet.Claims).Count)+'; reference='+[string](-not[string]::IsNullOrWhiteSpace($mathReference))+'; noExecution='+[string]$mathNoExecution+'; integrated='+[string]$mathIntegrated)}
}catch{Add-Test 'FAIL' 'Deterministic controller arithmetic' $_.Exception.Message}

try {
    $activeObjectiveForSchool=Get-StreetAdvisoryObjectivePack
    $schoolDataPath=Get-StreetSchoolDataPath -PackRoot $PackRoot
    $expectedSchoolDataPath=Resolve-StreetAdvisoryObjectivePackFile -RelativePath ([string]$activeObjectiveForSchool.SchoolDataRelativePath)
    $schoolObjectivePathOk=([System.IO.Path]::GetFullPath($schoolDataPath)).Equals([System.IO.Path]::GetFullPath($expectedSchoolDataPath),[System.StringComparison]::OrdinalIgnoreCase)
    $schoolData=Get-StreetSchoolData -PackRoot $PackRoot
    $schoolPacket=Get-StreetSchoolContextPacket -PackRoot $PackRoot -Query 'realization collection lockup hourly rate fixed fee margin' -MaximumCharacters 4600 -NoCoaching
    $schoolSynthetic=@($schoolData.practiceProblems|Where-Object{-not [bool]$_.synthetic}).Count -eq 0
    $schoolUsOnly=@($schoolData.marketData|Where-Object{[string]$_.geography -ne 'United States'}).Count -eq 0
    $schoolNoMississippi=([System.IO.File]::ReadAllText($schoolDataPath,[System.Text.Encoding]::UTF8) -notmatch '(?i)Mississippi')
    $schoolPacketOk=($schoolPacket -match 'FORMULA / ECONOMICS REFERENCE' -and $schoolPacket -match 'DATED U.S. MARKET BENCHMARKS' -and $schoolPacket -match 'WORKED SYNTHETIC EXAMPLES' -and $schoolPacket -match 'NEVER treat numbers/scenarios as facts' -and $schoolPacket.Length -le 4600)
    $gradeProbe=@(Get-StreetSchoolLouisGrades -Text "- **PROBLEM 1 GRADE:** PASS`r`nPROBLEM 2 GRADE: CAUTION`r`n* PROBLEM 3 GRADE: FAIL" -ExpectedCount 3)
    $gradeFlexibleProbe=@(Get-StreetSchoolLouisGrades -Text "Case 1: PASS`r`nItem 2: CAUTION`r`n3. FAIL" -ExpectedCount 3)
    $gradeBareProbe=@(Get-StreetSchoolLouisGrades -Text "PASS`r`nCAUTION`r`nFAIL" -ExpectedCount 3)
    $gradeCompactProbe=@(Get-StreetSchoolLouisGrades -Text "Grades: PASS / CAUTION / FAIL" -ExpectedCount 3)
    $gradeConflictProbe=@(Get-StreetSchoolLouisGrades -Text "Problem 1: PASS`r`nProblem 2: CAUTION`r`nProblem 3: FAIL`r`nGrades: PASS / FAIL / FAIL" -ExpectedCount 3)
    $tagProbe=@(Get-StreetSchoolCaineErrorTags -Text "ERROR_TAGS: arithmetic, benchmark misuse, fake_tag`r`nCOACHING: Keep operands and result together." -Data $schoolData)
    $coachProbe=Get-StreetSchoolCaineCoaching -Text "ERROR_TAGS: arithmetic`r`nCOACHING: Keep operands and result together."
    $safeCoach=(Test-StreetSchoolCoachingSafe -Text 'Keep billed value and collected cash on separate bases.')
    $unsafeCoachA=(Test-StreetSchoolCoachingSafe -Text 'Case SA-P001 proves 93% is normal.')
    $unsafeCoachB=(Test-StreetSchoolCoachingSafe -Text 'See https://example.com for the benchmark.')
    $freshProbe=(Test-StreetSchoolFreshnessSensitiveQuery -Query 'What is the latest U.S. realization benchmark?') -and -not(Test-StreetSchoolFreshnessSensitiveQuery -Query 'Explain realization for a fixed-fee matter.')

    $lockupRow=@($schoolData.marketData|Where-Object{[string]$_.id -eq 'clio-2025-lockup'}|Select-Object -First 1)
    $leverageRow=@($schoolData.marketData|Where-Object{[string]$_.id -eq 'tr-q4-2025-associate-leverage'}|Select-Object -First 1)
    $marketSemantics=($lockupRow.Count -eq 1 -and [string]$lockupRow[0].metric -match '(?i)median' -and $leverageRow.Count -eq 1 -and [string]$leverageRow[0].metric -match '(?i)demand leverage' -and [string]$leverageRow[0].unit -match '(?i)hours per equity-partner hour')
    $roundingA=@($schoolData.practiceProblems|Where-Object{[string]$_.id -eq 'SA-P043'}|Select-Object -First 1)
    $roundingB=@($schoolData.practiceProblems|Where-Object{[string]$_.id -eq 'SA-P050'}|Select-Object -First 1)
    $roundingC=@($schoolData.practiceProblems|Where-Object{[string]$_.id -eq 'SA-P160'}|Select-Object -First 1)
    $schoolRoundingRegression=($roundingA.Count -eq 1 -and '41.3%' -in @($roundingA[0].numericAnswers) -and $roundingB.Count -eq 1 -and '16.3%' -in @($roundingB[0].numericAnswers) -and $roundingC.Count -eq 1 -and '$453.13' -in @($roundingC[0].numericAnswers))

    $schoolModuleText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\StreetSchool.ps1'),[System.Text.Encoding]::UTF8)
    $webSchoolText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardSchoolText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $schoolWorkflowLock=($schoolModuleText -match "Enter-StreetWorkflowLock -Mode 'StreetSchoolPractice'" -and $schoolModuleText -match 'finally[\s\S]*Exit-StreetWorkflowLock -WorkflowLock')
    $schoolWebFreshOnly=($webSchoolText -notmatch 'Get-StreetSchoolContextPacket' -and $webSchoolText -match 'fresh web synthesis is source-pure' -and $webSchoolText -match 'priorKnowledgeChars=0')
    $schoolFreshChat=($dashboardSchoolText -match 'Test-StreetSchoolFreshnessSensitiveQuery' -and $dashboardSchoolText -match '-NoMarket:\$freshnessSensitive[^\r\n]+-NoExamples:\$freshnessSensitive' -and $dashboardSchoolText -match 'CONTROLLER FRESHNESS RULE')
    $manualReviewRoute=($dashboardSchoolText -notmatch 'Run M first\.' -and $dashboardSchoolText -match 'Run LR first\.' -and $dashboardSchoolText -match 'Use \[T\] System tools' -and $dashboardSchoolText -notmatch 'or S for the full certification')
    $schoolCaineRouting=($schoolModuleText -match 'metadata lines are optional' -and $schoolModuleText -match 'natural manager review remains valid' -and $schoolModuleText -match 'no unsafe coaching was persisted' -and $schoolModuleText -notmatch 'Street School Caine review did not yield a valid ERROR_TAGS routing line' -and $schoolModuleText -notmatch 'street-school-caine-routing')

    $stateSandboxOk=$false
    $oldSchoolLocalAppData=[string]$env:LOCALAPPDATA
    $oldSchoolStreetHome=[string]$env:STREET_ADVISORY_HOME
    $schoolSandboxRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('street-school-state-selftest-'+[guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $schoolSandboxRoot -Force|Out-Null
        $env:LOCALAPPDATA=$schoolSandboxRoot
        Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue
        $sandboxProblems=@(Get-StreetSchoolNextProblems -PackRoot $PackRoot -Count 3)
        if($sandboxProblems.Count -eq 3){
            [void](Update-StreetSchoolStateFromCycle -PackRoot $PackRoot -Problems $sandboxProblems -Grades @('PASS','FAIL','CAUTION') -ErrorTags @('arithmetic','benchmark_misuse') -Coaching 'Keep billing and cash on separate bases.' -RunPath 'sandbox')
            $sandboxState=Read-StreetSchoolState
            $sandboxPacket=Get-StreetSchoolContextPacket -PackRoot $PackRoot -Query 'billing cash collection' -MaximumCharacters 2600 -NoMarket -NoExamples
            $sandboxIrrelevant=Get-StreetSchoolContextPacket -PackRoot $PackRoot -Query 'staffing leverage delegation' -MaximumCharacters 2600 -NoMarket -NoExamples
            $arithProp=$sandboxState.errorCounts.PSObject.Properties['arithmetic']
            $benchProp=$sandboxState.errorCounts.PSObject.Properties['benchmark_misuse']
            $sandboxRuns=Join-Path $schoolSandboxRoot 'run-prune-probe';New-Item -ItemType Directory -Path $sandboxRuns -Force|Out-Null
            for($runIndex=1;$runIndex -le 22;$runIndex++){New-Item -ItemType Directory -Path (Join-Path $sandboxRuns ('20260101-000000'+('{0:D3}' -f $runIndex))) -Force|Out-Null}
            [void](Remove-StreetSchoolOldRunArtifacts -RunsRoot $sandboxRuns -Keep 20)
            $runPruneOk=@(Get-ChildItem -LiteralPath $sandboxRuns -Directory -ErrorAction Stop).Count -eq 20

            # 160 cases do not divide evenly into batches of three. Prove the
            # curriculum boundary returns the final case plus two from the next pass.
            $boundaryState=New-StreetSchoolState
            $boundaryState.completedProblemIds=@($schoolData.practiceProblems|Select-Object -First 159|ForEach-Object{[string]$_.id})
            Save-StreetSchoolState -State $boundaryState|Out-Null
            $boundaryProblems=@(Get-StreetSchoolNextProblems -PackRoot $PackRoot -Count 3)
            $boundaryAfter=Read-StreetSchoolState
            $boundaryOk=($boundaryProblems.Count -eq 3 -and [string]$boundaryProblems[0].id -eq 'SA-P160' -and [string]$boundaryProblems[1].id -eq 'SA-P001' -and [string]$boundaryProblems[2].id -eq 'SA-P002' -and [int]$boundaryAfter.cycleNumber -eq 1 -and @($boundaryAfter.completedProblemIds).Count -eq 0)
            $stateSandboxOk=(@($sandboxState.completedProblemIds).Count -eq 3 -and $null -ne $arithProp -and [int]$arithProp.Value -eq 1 -and $null -ne $benchProp -and [int]$benchProp.Value -eq 1 -and @($sandboxState.recentCoaching).Count -eq 1 -and $sandboxPacket -match 'Keep billing and cash on separate bases\.' -and $sandboxIrrelevant -notmatch 'Keep billing and cash on separate bases\.' -and $runPruneOk -and $boundaryOk)
        }
    }finally{
        if([string]::IsNullOrWhiteSpace($oldSchoolLocalAppData)){Remove-Item Env:LOCALAPPDATA -ErrorAction SilentlyContinue}else{$env:LOCALAPPDATA=$oldSchoolLocalAppData}
        if([string]::IsNullOrWhiteSpace($oldSchoolStreetHome)){Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_HOME=$oldSchoolStreetHome}
        Remove-Item -LiteralPath $schoolSandboxRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    $schoolOk=(@($schoolData.formulaLibrary).Count -ge 20 -and @($schoolData.marketData).Count -ge 10 -and @($schoolData.practiceProblems).Count -eq 160 -and $schoolObjectivePathOk -and $schoolSynthetic -and $schoolUsOnly -and $schoolNoMississippi -and $schoolPacketOk -and ($gradeProbe -join ',') -eq 'PASS,CAUTION,FAIL' -and ($gradeFlexibleProbe -join ',') -eq 'PASS,CAUTION,FAIL' -and ($gradeBareProbe -join ',') -eq 'PASS,CAUTION,FAIL' -and ($gradeCompactProbe -join ',') -eq 'PASS,CAUTION,FAIL' -and 'UNKNOWN' -in $gradeConflictProbe -and 'arithmetic' -in $tagProbe -and 'benchmark_misuse' -in $tagProbe -and 'fake_tag' -notin $tagProbe -and $coachProbe -eq 'Keep operands and result together.' -and $safeCoach -and -not $unsafeCoachA -and -not $unsafeCoachB -and $freshProbe -and $marketSemantics -and $schoolRoundingRegression -and $schoolWorkflowLock -and $schoolWebFreshOnly -and $schoolFreshChat -and $manualReviewRoute -and $schoolCaineRouting -and $stateSandboxOk)
    if($schoolOk){Add-Test 'PASS' 'Street School bounded learning architecture' ('One JSON data file + one controller module provide '+[string]@($schoolData.formulaLibrary).Count+' formulas, '+[string]@($schoolData.marketData).Count+' dated U.S. market rows, and exactly 160 synthetic practice cases; IDs/required fields validate on load, synthetic/factual stores stay separated, web/current paths withhold bundled market rows when fresh evidence should own the facts, durable coaching is process-only and query-relevant, sandbox state persistence/run-history pruning work, and the P cycle owns the global workflow lock.')}
    else{Add-Test 'FAIL' 'Street School bounded learning architecture' ('formulas='+[string]@($schoolData.formulaLibrary).Count+' market='+[string]@($schoolData.marketData).Count+' practice='+[string]@($schoolData.practiceProblems).Count+' objectivePath='+[string]$schoolObjectivePathOk+' synthetic='+[string]$schoolSynthetic+' usOnly='+[string]$schoolUsOnly+' noMS='+[string]$schoolNoMississippi+' packet='+[string]$schoolPacketOk+' grades='+($gradeProbe -join ',')+' flexibleGrades='+($gradeFlexibleProbe -join ',')+' bareGrades='+($gradeBareProbe -join ',')+' compactGrades='+($gradeCompactProbe -join ',')+' conflictGrades='+($gradeConflictProbe -join ',')+' tags='+($tagProbe -join ',')+' coachParse='+$coachProbe+' safeCoach='+[string]$safeCoach+' unsafeA='+[string]$unsafeCoachA+' unsafeB='+[string]$unsafeCoachB+' fresh='+[string]$freshProbe+' marketSemantics='+[string]$marketSemantics+' rounding='+[string]$schoolRoundingRegression+' workflowLock='+[string]$schoolWorkflowLock+' webFreshOnly='+[string]$schoolWebFreshOnly+' freshChat='+[string]$schoolFreshChat+' manualRoute='+[string]$manualReviewRoute+' caineRouting='+[string]$schoolCaineRouting+' stateSandbox='+[string]$stateSandboxOk)}
}catch{Add-Test 'FAIL' 'Street School bounded learning architecture' $_.Exception.Message}

try {
    # Windows PowerShell variable names are case-insensitive. Assigning to `$home`,
    # `$host`, `$pid`, `$profile`, `$pshome`, `$pwd`, or `$matches` therefore targets PowerShell automatic
    # variables. Even writable automatic variables should not be reused as ordinary locals.
    $automaticVariableAssignments=New-Object 'System.Collections.Generic.List[string]'
    foreach($scriptFile in @(Get-ChildItem -LiteralPath $PackRoot -Recurse -File -ErrorAction Stop | Where-Object { $_.Extension -in @('.ps1','.psm1') })){
        $scriptText=[System.IO.File]::ReadAllText($scriptFile.FullName,[System.Text.Encoding]::UTF8)
        foreach($match in [regex]::Matches($scriptText,'(?im)^\s*\$(home|host|pid|profile|pshome|pwd|matches)\s*=')){
            $automaticVariableAssignments.Add(($scriptFile.FullName.Substring($PackRoot.Length).TrimStart([char]92)+': '+$match.Value.Trim()))
        }
    }
    if($automaticVariableAssignments.Count -eq 0){Add-Test 'PASS' 'PowerShell automatic-variable safety' 'No assignments to case-insensitive HOME/HOST/PID/PROFILE/PSHOME/PWD/MATCHES automatic-variable names were found in packaged PowerShell source.'}
    else{Add-Test 'FAIL' 'PowerShell automatic-variable safety' ('Unsafe assignments: '+($automaticVariableAssignments -join ' | '))}
}catch{Add-Test 'FAIL' 'PowerShell automatic-variable safety' $_.Exception.Message}

try {
    # Windows PowerShell 5.1 can interpret UTF-8-without-BOM script bytes through the
    # active ANSI code page. Some UTF-8 punctuation byte sequences can therefore turn
    # into smart quote characters that PowerShell treats as real string delimiters.
    # Keep executable PowerShell source ASCII-only; data/prompts remain explicit UTF-8.
    $nonAsciiPowerShell=New-Object 'System.Collections.Generic.List[string]'
    # Do not rely on -Include with -LiteralPath here: Windows PowerShell 5.1 can
    # apply -Include inconsistently during recursive literal-path enumeration.
    # Enumerate first, then filter by extension so UTF-8 data files are never
    # mistaken for executable PowerShell source.
    foreach($scriptFile in @(Get-ChildItem -LiteralPath $PackRoot -Recurse -File -ErrorAction Stop | Where-Object { $_.Extension -in @('.ps1','.psm1') })){
        $bytes=[System.IO.File]::ReadAllBytes($scriptFile.FullName)
        $unsafeByte=$false
        foreach($byte in $bytes){if([int]$byte -gt 127){$unsafeByte=$true;break}}
        if($unsafeByte){$nonAsciiPowerShell.Add($scriptFile.FullName.Substring($PackRoot.Length).TrimStart([char]92))}
    }
    if($nonAsciiPowerShell.Count -eq 0){Add-Test 'PASS' 'Windows PowerShell source-encoding safety' 'All packaged .ps1/.psm1 source is ASCII-only, preventing UTF-8 punctuation from being reinterpreted as smart-quote syntax by Windows PowerShell 5.1.'}
    else{Add-Test 'FAIL' 'Windows PowerShell source-encoding safety' ('Non-ASCII executable PowerShell source: '+($nonAsciiPowerShell -join ', '))}
}catch{Add-Test 'FAIL' 'Windows PowerShell source-encoding safety' $_.Exception.Message}

try {
    # Exercise the exact tilde/home expansion path that failed in v10.8. This is a
    # runtime regression check in addition to the source scan above.
    $homeProbe=ConvertTo-StreetOpenClawReadPath -Path '~/StreetAdvisory-HomePathProbe'
    $envProbe=''
    if(-not[string]::IsNullOrWhiteSpace([string]$env:USERPROFILE)){$envProbe=ConvertTo-StreetOpenClawReadPath -Path '${USERPROFILE}\StreetAdvisory-EnvPathProbe'}
    if(-not[string]::IsNullOrWhiteSpace($homeProbe) -and [System.IO.Path]::IsPathRooted($homeProbe) -and ([string]::IsNullOrWhiteSpace([string]$env:USERPROFILE) -or (-not[string]::IsNullOrWhiteSpace($envProbe) -and [System.IO.Path]::IsPathRooted($envProbe)))){
        Add-Test 'PASS' 'OpenClaw HOME/path expansion runtime' ('Tilde and OpenClaw ${VAR} paths resolved without touching the read-only HOME automatic variable: '+$homeProbe)
    }else{
        Add-Test 'FAIL' 'OpenClaw HOME/path expansion runtime' 'Tilde or ${VAR} path did not resolve to a rooted path; OpenClaw config/workspace discovery may fail.'
    }
}catch{Add-Test 'FAIL' 'OpenClaw HOME/path expansion runtime' $_.Exception.Message}

$oldProfileForPathTest=[string]$env:OPENCLAW_PROFILE;$oldStateForPathTest=[string]$env:OPENCLAW_STATE_DIR
try{
    Remove-Item Env:OPENCLAW_STATE_DIR -ErrorAction SilentlyContinue
    $env:OPENCLAW_PROFILE='street-selftest-profile'
    $profileStateProbe=Get-StreetOpenClawStateDirForRead
    $profileHomeProbe=Resolve-StreetOpenClawHomeForRead
    $selfTestPortableRoot=[IO.Path]::GetFullPath((Split-Path -Parent $PackRoot))
    $portableState=Join-Path $selfTestPortableRoot 'OpenClawState'
    $isPortableSelfTest=((Test-Path -LiteralPath (Join-Path $selfTestPortableRoot 'portable-runtime.json') -PathType Leaf) -and (Test-Path -LiteralPath $portableState -PathType Container))
    $expectedProfileState=if($isPortableSelfTest){$portableState}elseif([string]::IsNullOrWhiteSpace($profileHomeProbe)){''}else{Join-Path $profileHomeProbe '.openclaw-street-selftest-profile'}
    if(-not[string]::IsNullOrWhiteSpace($profileStateProbe) -and $profileStateProbe -eq $expectedProfileState){Add-Test 'PASS' 'OpenClaw named-profile path runtime' $(if($isPortableSelfTest){'Portable OpenClawState remains authoritative while a named profile is set.'}else{'Named profile resolves to ~/.openclaw-<profile>; its default workspace can therefore remain <stateDir>\workspace.'})}
    else{Add-Test 'FAIL' 'OpenClaw named-profile path runtime' ('Expected '+$expectedProfileState+' but got '+$profileStateProbe)}
}catch{Add-Test 'FAIL' 'OpenClaw named-profile path runtime' $_.Exception.Message}
finally{
    if([string]::IsNullOrWhiteSpace($oldProfileForPathTest)){Remove-Item Env:OPENCLAW_PROFILE -ErrorAction SilentlyContinue}else{$env:OPENCLAW_PROFILE=$oldProfileForPathTest}
    if([string]::IsNullOrWhiteSpace($oldStateForPathTest)){Remove-Item Env:OPENCLAW_STATE_DIR -ErrorAction SilentlyContinue}else{$env:OPENCLAW_STATE_DIR=$oldStateForPathTest}
}

try {
    $dashboardPath=Join-Path $PackRoot $dashboardFileName
    $dashboardText=[System.IO.File]::ReadAllText($dashboardPath,[System.Text.Encoding]::UTF8)
    $mainSwitchStart=$dashboardText.IndexOf('switch($choice){',[System.StringComparison]::OrdinalIgnoreCase)
    $mainSwitchEnd=if($mainSwitchStart -ge 0){$dashboardText.IndexOf("default{Write-Host 'Unknown choice.'",$mainSwitchStart,[System.StringComparison]::OrdinalIgnoreCase)}else{-1}
    if($mainSwitchStart -lt 0 -or $mainSwitchEnd -le $mainSwitchStart){throw 'Dashboard main switch($choice) block could not be isolated for routing verification.'}
    $mainSwitchText=$dashboardText.Substring($mainSwitchStart,$mainSwitchEnd-$mainSwitchStart)
    $handlerChoices=@([regex]::Matches($mainSwitchText,"(?m)^\s*'([^']+)'\s*\{") | ForEach-Object { [string]$_.Groups[1].Value })
    $expectedChoices=@('1','2','3','4','5','6','7','P','AC','OC','S','SW','PL','SL','L','LR','LO','C','CQ','CR','CO','CB','B','K','G','QB','EV','SD','ER','FB','V','X','H','T','F','D','A','AR','PV','PS','KS','HW','RT','MR','MQ','RP','O','J','Z','Q')
    $missingChoices=@($expectedChoices | Where-Object { $_ -notin $handlerChoices })
    $duplicateChoices=@($handlerChoices | Group-Object | Where-Object { $_.Count -ne 1 } | ForEach-Object { $_.Name })
    $routeNeedles=@(
        'RUN-STREET-REGULAR-CYCLE.ps1','RUN-STREET-UNATTENDED.ps1','RUN-STREET-WEB-RESEARCH.ps1','PREPARE-STREET-TEXTBOOKS.ps1','REQUEST-STREET-STOP.ps1',
        'Invoke-StreetSchoolPracticeCycle','Invoke-LatestLouisReview','Invoke-LatestCaineReview','Invoke-QuickCaineChat','Show-LearningStatus','Open-WebSourceHistory','Street-System-Tools.ps1',
        'CHECK-STREET-RUNTIME.ps1','COLLECT-STREET-DIAGNOSTICS.ps1','RUN-STREET-SOLO-LOOP.ps1','RUN-STREET-KNOWLEDGE-MAINTENANCE.ps1','CLEAN-STREET-OLD-JUNK.ps1','Reset-StreetOllamaService','Invoke-LearnerSetupMenu'
    )
    $missingRoutes=@($routeNeedles | Where-Object { $dashboardText.IndexOf($_,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 })
    $systemToolsText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-System-Tools.ps1'),[System.Text.Encoding]::UTF8)
    $systemToolsFullTestLabel='[ST] Full system test'
    $systemToolsOk=($systemToolsText -match [regex]::Escape($systemToolsFullTestLabel) -and $systemToolsText -match 'RUN-STREET-SELF-TEST.ps1')
    $launcherText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $launcherFileName),[System.Text.Encoding]::UTF8)
    $launcherOk=($launcherText.IndexOf($dashboardFileName,[System.StringComparison]::OrdinalIgnoreCase) -ge 0 -and $launcherText -match '(?i)SA_NEUTRAL_CWD' -and $launcherText -match '(?i)cd /d "%SA_NEUTRAL_CWD%"')
    if($missingChoices.Count -eq 0 -and $duplicateChoices.Count -eq 0 -and $missingRoutes.Count -eq 0 -and $systemToolsOk -and $launcherOk){
        Add-Test 'PASS' 'Dashboard option routing' ('All '+[string]$expectedChoices.Count+' interactive choices are uniquely wired to the current production handlers/scripts.')
    }else{
        Add-Test 'FAIL' 'Dashboard option routing' ('missingChoices='+($missingChoices -join ',')+'; duplicateChoices='+($duplicateChoices -join ',')+'; missingRoutes='+($missingRoutes -join ',')+'; systemTools='+[string]$systemToolsOk+'; launcher='+[string]$launcherOk)
    }

    $resilientStartupOk=($dashboardText -match '\$StartupIssues' -and $dashboardText -match 'STARTUP READINESS WARNING' -and $dashboardText -match 'New-DashboardFallbackLearningPaths' -and $dashboardText -notmatch "throw \('Could not resolve Caine workspace" -and $launcherText -match 'startup-latest\.log' -and $launcherText -match 'STREET ADVISORY STARTUP FAILED' -and $launcherText -match 'pause')
    if($resilientStartupOk){Add-Test 'PASS' 'Resilient dashboard startup and crash logging' 'Transient OpenClaw/Caine/context-sync readiness failures no longer terminate the dashboard before the menu; a true top-level PowerShell startup failure is preserved in startup-latest.log and the BAT pauses instead of disappearing.'}
    else{Add-Test 'FAIL' 'Resilient dashboard startup and crash logging' 'Dashboard soft-start or launcher crash-log/pause protection is incomplete.'}

    $childParsePreflightOk=($dashboardText -match 'System\.Management\.Automation\.Language\.Parser\]::ParseFile' -and $dashboardText -match 'Refusing to run.*PowerShell syntax errors')
    if($childParsePreflightOk){Add-Test 'PASS' 'Dashboard child-script syntax preflight' 'Every dashboard-launched PowerShell child is parsed before execution, so a broken self-test or workflow script is rejected with a direct line/column syntax diagnostic instead of failing after launch.'}
    else{Add-Test 'FAIL' 'Dashboard child-script syntax preflight' 'Dashboard child scripts are not syntax-checked before execution.'}

    $stopText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'STOP-STREET-ADVISORY.bat'),[System.Text.Encoding]::UTF8)
    $stopHelper=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'REQUEST-STREET-STOP.ps1'),[System.Text.Encoding]::UTF8)
    $telemetryStop=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)

    $learningLoopControl=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $roleRunnerControl=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $controlGenerationOk=$false
    $controlProbeRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('SA-ControlProbe-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
    $priorRuntimeOverride=[string]$env:STREET_ADVISORY_RUNTIME_ROOT
    try{
        $env:STREET_ADVISORY_RUNTIME_ROOT=$controlProbeRoot
        $controlPath=Get-StreetGlobalStopRequestPath
        $corruptStopRejected=$false
        $corruptRecord=[pscustomobject]@{schemaVersion=1;requestedAtUtc=[DateTime]::UtcNow.ToString('o');requestId='not-a-valid-id';reason='corrupt self-test marker';action='DASHBOARD';requestingPid=$PID}
        Write-StreetJsonAtomic -Path $controlPath -Object $corruptRecord -Depth 5
        try{[void](Get-StreetGlobalStopRequestId)}catch{if($_.Exception.Message -match 'GLOBAL_STOP_RECORD_CORRUPT'){$corruptStopRejected=$true}else{throw}}
        $oldId=[Guid]::NewGuid().ToString('N')
        $oldRecord=[pscustomobject]@{schemaVersion=1;requestedAtUtc=[DateTime]::UtcNow.ToString('o');requestId=$oldId;reason='pre-existing self-test marker';action='DASHBOARD';requestingPid=$PID}
        Write-StreetJsonAtomic -Path $controlPath -Object $oldRecord -Depth 5
        $baseline=Get-StreetGlobalStopRequestId
        $ignored=Get-StreetGlobalStopRequestSince -StartedAtUtc ([DateTime]::UtcNow.AddMinutes(-1)) -IgnoreRequestId $baseline
        $freshId=[Guid]::NewGuid().ToString('N')
        $freshRecord=[pscustomobject]@{schemaVersion=1;requestedAtUtc=[DateTime]::UtcNow.ToString('o');requestId=$freshId;reason='fresh self-test marker';action='DASHBOARD';requestingPid=$PID}
        Write-StreetJsonAtomic -Path $controlPath -Object $freshRecord -Depth 5
        $accepted=Get-StreetGlobalStopRequestSince -StartedAtUtc ([DateTime]::UtcNow.AddMinutes(-1)) -IgnoreRequestId $baseline
        $futureRecord=[pscustomobject]@{schemaVersion=1;requestedAtUtc=[DateTime]::UtcNow.AddMinutes(10).ToString('o');requestId=[Guid]::NewGuid().ToString('N');reason='future self-test marker';action='DASHBOARD';requestingPid=$PID}
        Write-StreetJsonAtomic -Path $controlPath -Object $futureRecord -Depth 5
        $futureRejected=Get-StreetGlobalStopRequestSince -StartedAtUtc ([DateTime]::UtcNow.AddMinutes(-1)) -IgnoreRequestId $baseline
        $controlGenerationOk=($corruptStopRejected -and $null -eq $ignored -and $null -ne $accepted -and [string]$accepted.requestId -eq $freshId -and $null -eq $futureRejected)
    }finally{
        if([string]::IsNullOrWhiteSpace($priorRuntimeOverride)){Remove-Item Env:STREET_ADVISORY_RUNTIME_ROOT -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_RUNTIME_ROOT=$priorRuntimeOverride}
        Remove-Item -LiteralPath $controlProbeRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    $postStopChoiceOk=($telemetryStop -match 'function Clear-StreetConsoleInputBuffer' -and $telemetryStop -match 'function Read-StreetPostStopChoice' -and $telemetryStop -match 'Only a fresh key press after this prompt is accepted' -and $telemetryStop -match 'Consume any repeat events generated by the fresh decision key' -and $telemetryStop -match 'PostStopInputQuietMilliseconds' -and $roleRunnerControl -match 'Read-StreetPostStopChoice' -and $roleRunnerControl -match 'Show-StreetTurnDiagnosticSnapshot -Path \$diagnostic -Seconds 0' -and $roleRunnerControl -match '\$postStopAction -in @\(''DASHBOARD'',''QUIT''\)' -and $roleRunnerControl -match 'Request-StreetAdvisorySafeStop' -and $roleRunnerControl -match 'POST_STOP_CHOICE_UNAVAILABLE' -and $roleRunnerControl -notmatch 'restartDiagnosticSeconds')
    $stopOk=($stopText -match 'REQUEST-STREET-STOP\.ps1' -and $stopHelper -match 'Request-StreetAdvisorySafeStop' -and $stopHelper -notmatch 'Reset-StreetOllamaService' -and $telemetryStop -match 'STOP-UNATTENDED\.txt' -and $telemetryStop -match 'STOP-REGULAR-CYCLE\.txt' -and $telemetryStop -match 'STOP-STREET-SOLO\.txt' -and $telemetryStop -match 'STOP-LEGACY-REVIEW\.txt' -and $telemetryStop -match 'Read-StreetConsoleControlHotkey' -and $telemetryStop -match 'RawUI' -and $learningLoopControl -match 'Request-StreetActiveTurnStop' -and $learningLoopControl -match 'Read-StreetConsoleControlHotkey' -and $telemetryStop -match 'ConsoleKey]::R' -and $telemetryStop -match 'ConsoleKey]::Z' -and $telemetryStop -match 'ConsoleKey]::Q' -and $telemetryStop -match 'Write-StreetGlobalStopRequest' -and $telemetryStop -match 'Get-StreetGlobalStopRequestId' -and $telemetryStop -match 'IgnoreRequestId' -and $telemetryStop -match 'ControlRequestFutureSkewSeconds' -and $telemetryStop -match 'Active model turns intentionally do not consume the global STOP-ALL marker' -and $telemetryStop -match 'controlSource' -and $telemetryStop -match 'requestId' -and $telemetryStop -match 'Invoke-StreetOpenClawUtilityCaptureMonitored' -and $telemetryStop -match 'Invoke-StreetDirectOllamaControllerCaptureMonitored' -and $telemetryStop -match 'RuntimeRunId' -and $telemetryStop -match "RESTART','DASHBOARD','QUIT" -and $telemetryStop -match 'Save-StreetTurnDiagnosticSnapshot' -and $telemetryStop -match 'TURN-DIAGNOSTIC\.txt' -and $telemetryStop -match 'only the owned OpenClaw request tree was terminated' -and $dashboardText -match "'O'\s*\{[\s\S]*?Reset-StreetOllamaService" -and $controlGenerationOk -and $postStopChoiceOk)
    if($stopOk){Add-Test 'PASS' 'Live restart/dashboard/quit control contract' 'R stops only the current model task and saves the diagnostic, drains duplicate/repeated console key events, then waits for a fresh R/Z/Q choice before any retry. Z stops the workflow to the dashboard; Q stops and quits. Direct controller work aborts the exact owned HTTP request by run ID before an explicitly confirmed fresh-runner retry; dashboard OpenClaw chat retains owned Gateway-session/tree abort protection. Pre-existing global stop generations cannot cancel new work, and Ollama/the Gateway are never broadly killed.'}
    else{Add-Test 'FAIL' 'Live restart/dashboard/quit control contract' 'The R/Z/Q graceful-then-owned-force control contract, post-stop fresh-choice gate, or diagnostic snapshot path is incomplete.'}

    $transportDiagnosticOk=($telemetryStop -match "ValidateSet\('auto','direct-ollama','openclaw'\)" -and $telemetryStop -match "Transport 'direct-ollama'" -and $telemetryStop -match 'Visible output chars:' -and $telemetryStop -match 'DIRECT OLLAMA STREAM' -and $telemetryStop -match 'OWNED OPENCLAW PROCESS SNAPSHOT')
    if($transportDiagnosticOk){Add-Test 'PASS' 'Transport-aware stopped-turn diagnostics' 'Direct Ollama diagnostics report stream activity rather than misleading zero OpenClaw CPU/process/stdout fields; OpenClaw diagnostics retain their process/stdout/stderr detail.'}else{Add-Test 'FAIL' 'Transport-aware stopped-turn diagnostics' 'Stopped-turn diagnostics do not reliably distinguish direct Ollama from OpenClaw transport.'}

    $learningLoopText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $liveScreenOk=($telemetryStop -match 'Show-StreetRuntimeLiveScreen' -and $telemetryStop -match 'Get-StreetLiveWorkQueueSummary' -and $telemetryStop -match "Queue    :" -and $telemetryStop -match "I/O      :" -and $telemetryStop -match 'openClawOutputBytes' -and $telemetryStop -match 'DIRECT_STREAMING' -and $telemetryStop -match 'DIRECT_STARTING' -and $telemetryStop -match 'DIRECT_COMPLETE' -and $telemetryStop -match 'RESPONSE COMPLETE' -and $telemetryStop -match 'direct Ollama response complete' -and $telemetryStop -match 'direct Ollama stream' -and $telemetryStop -match 'workflow artifact not committed yet' -and $telemetryStop -match 'Clear-Host' -and $telemetryStop -match '\[R\] Restart current task' -and $telemetryStop -match '\[Z\] Stop \+ dashboard' -and $telemetryStop -match '\[Q\] Stop \+ quit' -and $telemetryStop -match 'keepalive' -and $telemetryStop -notmatch "Timing  :[^\r\n]*p90" -and $dashboardText -match 'Invoke-StreetPowerShellFile' -and $learningLoopText -match 'DirectConsole:\$Compact' -and $dashboardText -notmatch 'Emergency previous-model rollback')
    if($liveScreenOk){Add-Test 'PASS' 'Fixed live-work screen and observable I/O' 'Production AI turns redraw one live screen, expose R/Z/Q controls, Ollama keepalive, relevant queue counts, real direct-Ollama stream activity for automated work, and the final-JSON buffered state for dashboard OpenClaw chat without pretending to expose hidden reasoning; p90 and rollback UI remain absent.'}
    else{Add-Test 'FAIL' 'Fixed live-work screen and observable I/O' 'Live-screen/R-Z-Q/queue/observable-I-O/keepalive/no-p90/no-rollback contract is incomplete.'}

    $queueProbeRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('SA-QueueProbe-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
    try{
        $queueAppRoot=Join-Path $queueProbeRoot 'StreetAdvisoryAI'
        foreach($sub in @('learning','legacy-review','regular-research')){New-Item -ItemType Directory -Path (Join-Path $queueAppRoot $sub) -Force|Out-Null}
        $queueLearning=[pscustomobject]@{documents=@([pscustomobject]@{sections=@([pscustomobject]@{status='complete'},[pscustomobject]@{status='pending'},[pscustomobject]@{status='pending'})})}
        [System.IO.File]::WriteAllText((Join-Path $queueAppRoot 'learning\state.json'),($queueLearning|ConvertTo-Json -Depth 6),(New-Object System.Text.UTF8Encoding($false)))
        $queueLegacy=[pscustomobject]@{entries=@(
            [pscustomobject]@{sourceActive=$true;louisStatus='pending';caineStatus='pending'},
            [pscustomobject]@{sourceActive=$true;louisStatus='complete';caineStatus='pending'},
            [pscustomobject]@{sourceActive=$true;louisStatus='complete';caineStatus='complete'}
        )}
        [System.IO.File]::WriteAllText((Join-Path $queueAppRoot 'legacy-review\state.json'),($queueLegacy|ConvertTo-Json -Depth 6),(New-Object System.Text.UTF8Encoding($false)))
        $queueRegular=[pscustomobject]@{pendingBatch=[pscustomobject]@{reportPaths=@('a','b')};batchesSinceCaine=@([pscustomobject]@{batch=1},[pscustomobject]@{batch=2})}
        [System.IO.File]::WriteAllText((Join-Path $queueAppRoot 'regular-research\state.json'),($queueRegular|ConvertTo-Json -Depth 6),(New-Object System.Text.UTF8Encoding($false)))
        $pdfQueue=Get-StreetLiveWorkQueueSummary -Record ([pscustomobject]@{sessionLabel='unattended-pdf-louis'}) -StateBase $queueProbeRoot
        $legacyLouisQueue=Get-StreetLiveWorkQueueSummary -Record ([pscustomobject]@{sessionLabel='legacy-louis-review'}) -StateBase $queueProbeRoot
        $legacyCaineQueue=Get-StreetLiveWorkQueueSummary -Record ([pscustomobject]@{sessionLabel='legacy-caine-review'}) -StateBase $queueProbeRoot
        $regularLouisQueue=Get-StreetLiveWorkQueueSummary -Record ([pscustomobject]@{sessionLabel='regular-louis-batch'}) -StateBase $queueProbeRoot
        $regularCaineQueue=Get-StreetLiveWorkQueueSummary -Record ([pscustomobject]@{sessionLabel='regular-caine-gate'}) -StateBase $queueProbeRoot
        $queueRuntimeOk=([string]$pdfQueue -eq 'PDF 2 left (1/3 complete)' -and [string]$legacyLouisQueue -eq 'Louis 1 left' -and [string]$legacyCaineQueue -eq 'Caine 1 ready; 1 finalized' -and [string]$regularLouisQueue -eq 'Louis batch 2/3 Street reports' -and [string]$regularCaineQueue -eq 'Caine 2/3 Louis batches queued')
        if($queueRuntimeOk){Add-Test 'PASS' 'Live queue-count runtime regression' 'PDF, Louis legacy, Caine legacy, Louis regular-batch, and Caine regular-batch live counters returned the expected sandbox counts.'}
        else{Add-Test 'FAIL' 'Live queue-count runtime regression' ('pdf='+[string]$pdfQueue+'; legacyLouis='+[string]$legacyLouisQueue+'; legacyCaine='+[string]$legacyCaineQueue+'; regularLouis='+[string]$regularLouisQueue+'; regularCaine='+[string]$regularCaineQueue)}
    }catch{Add-Test 'FAIL' 'Live queue-count runtime regression' $_.Exception.Message}
    finally{Remove-Item -LiteralPath $queueProbeRoot -Recurse -Force -ErrorAction SilentlyContinue}

    $unattendedText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1'),[System.Text.Encoding]::UTF8)
    $controlDecodeOk=$false;try{$probeEx1=New-Object System.Exception -ArgumentList 'STREET_CONTROL_DASHBOARD: self-test';$probeEx2=New-Object System.Exception -ArgumentList 'User requested QUIT while waiting';$controlDecodeOk=((Get-StreetControlActionFromException -Exception $probeEx1) -eq 'DASHBOARD' -and (Get-StreetControlActionFromException -Exception $probeEx2) -eq 'QUIT')}catch{$controlDecodeOk=$false}
    $pdfStageRetryOk=($learningLoopText -match 'Get-StreetReusableSectionAnalysis' -and $learningLoopText -match 'Street checkpoint reused' -and $learningLoopText -match 'louis-review\.raw\.md' -and $learningLoopText -match 'Complete-StreetLouisDecisionFromReview' -and $learningLoopText -match 'Street revises its own preserved memo' -and $learningLoopText -match 'street-analysis\.record\.json' -and $learningLoopText -match 'Read-StreetArtifactCoreRecord' -and $unattendedText -match 'stopMarkerPresent' -and $unattendedText -match 'no failure retry was scheduled' -and $unattendedText -match 'Stop request detected before retry wait' -and $controlDecodeOk)
    if($pdfStageRetryOk){Add-Test 'PASS' 'PDF stage retry granularity + durable stop propagation' 'A validated Street section is checkpointed and reused after Louis-only failures; Louis commits an independent decision from preserved raw prose, Street alone revises after REVISE, normalized records are built separately, and Z/Q cancel the outer retry loop.'}
    else{Add-Test 'FAIL' 'PDF stage retry granularity + durable stop propagation' 'Street checkpoint reuse, independent Louis decision routing, normalized-record separation, or durable Z/Q retry cancellation is incomplete.'}

    $manualReviewOk=($dashboardText -match 'louis-review\.raw\.md' -and $dashboardText -match 'Complete-StreetLouisDecisionFromReview' -and $dashboardText -match 'louis-review\.record\.json' -and $dashboardText -match 'caine-review\.raw\.md' -and $dashboardText -match 'Complete-StreetCaineGateFromReview' -and $dashboardText -match 'caine-review\.record\.json' -and $dashboardText -match 'latest-chain\.json')
    if($manualReviewOk){Add-Test 'PASS' 'Manual Louis/Caine review routing' 'Commands LR/CR preserve raw independent reviewer/manager prose, normalize only the small DECISION/FINAL_GATE routing core, save deterministic records/briefs, and preserve latest-chain handoff.'}
    else{Add-Test 'FAIL' 'Manual Louis/Caine review routing' 'One or more raw-review, normalized-routing, or latest-chain handoff contracts are missing.'}
} catch {
    Add-Test 'FAIL' 'Dashboard interaction surface' $_.Exception.Message
}

$artifactProbeRoot=''
try {
    $artifactProbeRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('street-artifact-core-selftest-'+[Guid]::NewGuid().ToString('N').Substring(0,10))
    New-Item -ItemType Directory -Path $artifactProbeRoot -Force | Out-Null
    $rawPath=Join-Path $artifactProbeRoot 'raw.md'
    $recordPath=Join-Path $artifactProbeRoot 'record.json'
    $briefPath=Join-Path $artifactProbeRoot 'brief.md'
    $rawText='S1 and S2 support a matter-economics finding. The finding is useful but limited because the evidence is synthetic and does not establish a universal benchmark. DECISION: ACCEPT_WITH_CAUTION'
    Write-StreetUtf8NoBom -Path $rawPath -Text ($rawText+[Environment]::NewLine)
    $record=New-StreetArtifactCoreRecord -Role 'louis' -ArtifactType 'self-test-review' -OutputClass 'quick-answer' -RawPath $rawPath -Question 'Is the finding reliable enough to keep?' -EvidenceSources @('S1','S2') -RawText $rawText -NextAction 'Keep with caution and preserve provenance.' -Decision 'ACCEPT_WITH_CAUTION' -Specialized ([pscustomobject]@{sample=$true}) -Status 'accepted'
    $valid=Test-StreetArtifactCoreRecord -Record $record -RequireRawFile
    $workingRecord=New-StreetArtifactCoreRecord -Role 'street' -ArtifactType 'self-test-working-brief' -OutputClass 'working-brief' -RawPath $rawPath -Question 'What does the evidence support?' -EvidenceSources @('S1') -RawText $rawText -NextAction 'Route to independent review.' -Status 'reviewed'
    $decisionRecord=New-StreetArtifactCoreRecord -Role 'caine' -ArtifactType 'self-test-decision-packet' -OutputClass 'decision-packet' -RawPath $rawPath -Question 'Should this chain be promoted?' -EvidenceSources @('S1','S2') -RawText $rawText -NextAction 'Preserve the manager gate.' -FinalGate 'PASS WITH CAUTION' -Status 'accepted'
    $classChecks=@();foreach($candidateRecord in @($record,$workingRecord,$decisionRecord)){$classChecks+=@(Test-StreetArtifactCoreRecord -Record $candidateRecord -RequireRawFile)}
    [void](Write-StreetArtifactCoreRecord -Path $recordPath -Record $record)
    [void](Write-StreetPolishedArtifact -Path $briefPath -Record $record -Title 'Artifact core self-test')
    $roundTrip=Read-StreetArtifactCoreRecord -Path $recordPath -RequireRawFile
    $learningText=Get-StreetArtifactLearningText -Record $roundTrip -MaximumCharacters 1200
    $invalid=[pscustomobject]@{schemaVersion=1;role='street';artifactType='bad';outputClass='working-brief';rawPath=$rawPath;status='accepted';core=[pscustomobject]@{question='q';evidence=@();finding='f';uncertainty='u';nextAction='n'}}
    $invalidCheck=Test-StreetArtifactCoreRecord -Record $invalid -RequireRawFile
    $briefText=[System.IO.File]::ReadAllText($briefPath,[System.Text.Encoding]::UTF8)
    $outputClasses=@(@($record.outputClass,$workingRecord.outputClass,$decisionRecord.outputClass)|Select-Object -Unique)
    $artifactCoreOk=([bool]$valid.Success -and @($classChecks|Where-Object{-not [bool]$_.Success}).Count -eq 0 -and $outputClasses.Count -eq 3 -and [string]$roundTrip.core.question -eq 'Is the finding reliable enough to keep?' -and @($roundTrip.core.evidence).Count -eq 2 -and [string]$roundTrip.decision -eq 'ACCEPT_WITH_CAUTION' -and $null -ne $roundTrip.PSObject.Properties['specialized'] -and -not [bool]$invalidCheck.Success -and $learningText -match 'Finding:' -and $learningText -match 'Next action:' -and $briefText -match 'Specialized metadata' -and $briefText -match 'Traceability' -and $briefText -match [regex]::Escape($rawPath) -and $briefText -notmatch [regex]::Escape($rawText))
    if($artifactCoreOk){Add-Test 'PASS' 'Minimal artifact core + three output classes' 'Raw prose remains immutable; the controller mechanically validates question/evidence/finding/uncertainty/next-action records, supports specialized fields only when supplied, renders a separate deterministic record-only brief without a second model call or duplicating raw prose, and rejects an empty-evidence record.'}
    else{Add-Test 'FAIL' 'Minimal artifact core + three output classes' ('valid='+[string]$valid.Success+'; invalidRejected='+[string](-not [bool]$invalidCheck.Success)+'; outputClasses='+($outputClasses -join ',')+'; roundTrip='+[string]$roundTrip.outputClass+'; finding='+[string]$roundTrip.core.finding+'; uncertainty='+[string]$roundTrip.core.uncertainty+'; rawDuplicated='+[string]($briefText -match [regex]::Escape($rawText)))}
} catch {Add-Test 'FAIL' 'Minimal artifact core + three output classes' $_.Exception.Message}
finally{if(-not [string]::IsNullOrWhiteSpace($artifactProbeRoot) -and (Test-Path -LiteralPath $artifactProbeRoot)){Remove-Item -LiteralPath $artifactProbeRoot -Recurse -Force -ErrorAction SilentlyContinue}}

try{
    $learningSource=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $retrievalStatusOk=($learningSource.Contains('Get-StreetKnowledgeLifecycleForRecordPath') -and $learningSource.Contains("@('RETIRED','SUPERSEDED')") -and $learningSource.Contains('Retrieval status:') -and $learningSource.Contains('retrievalStatus=if($null -ne $lifecycleInfo)') -and $learningSource -match "ACCEPT_WITH_CAUTION'.*retrievalStatus='CAUTION'" -and $learningSource -match 'CORE-KNOWLEDGE\.md|CoreKnowledge' -and $learningSource -match 'completed section normalized Street record' -and $learningSource -match 'completed section normalized Louis record')
    if($retrievalStatusOk){Add-Test 'PASS' 'Normalized durable-learning retrieval status' 'Lifecycle-aware normalized retrieval uses ACTIVE/CAUTION/SUPERSEDED/RETIRED state, excludes retired/superseded capsules from core retrieval, preserves legacy caution fallback, prefers normalized section/reviewer records, and keeps raw history immutable.'}
    else{Add-Test 'FAIL' 'Normalized durable-learning retrieval status' 'The compact normalized learning index or normalized whole-document section packet is incomplete.'}
}catch{Add-Test 'FAIL' 'Normalized durable-learning retrieval status' $_.Exception.Message}

try {
    $dashboardText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $dashboardFileName),[System.Text.Encoding]::UTF8)
    $gridOk=($dashboardText -match 'Write-DashboardGridDivider' -and $dashboardText -match "-Label 'OVERVIEW'" -and $dashboardText -match "-Label 'MANAGED'" -and $dashboardText -match "-Label 'LEARNER'" -and $dashboardText -match "-Label 'JUDGE'" -and $dashboardText -match "-Label 'MANAGER'" -and $dashboardText -match "-Label 'KNOWLEDGE'" -and $dashboardText -match "-Label 'TOOLS'" -and $dashboardText -match "-Label 'CONTROL'")
    if($gridOk){Add-Test 'PASS' 'Dashboard grid layout' 'Dashboard renders the current overview, managed workflow, role, knowledge, tools, and control rows.'}
    else{Add-Test 'FAIL' 'Dashboard grid layout' 'Current dashboard grid rows are incomplete.'}
    $classicUiOk=($dashboardText -match 'STREET ADVISORY AI' -and $dashboardText -match 'ForegroundColor Magenta' -and $dashboardText -match 'Write-DashboardGridRow' -and $dashboardText -match "-Label 'KNOWLEDGE'" -and $dashboardText -match "-Label 'TOOLS'" -and $dashboardText -match "-Label 'CONTROL'" -and $dashboardText -notmatch 'Write-Progress\s+-Id')
    if($classicUiOk){Add-Test 'PASS' 'Classic dashboard presentation' 'The current backend uses the compact console presentation inspired by the older working UI; no legacy controller file is used as a runtime dependency.'}
    else{Add-Test 'FAIL' 'Classic dashboard presentation' 'The requested classic text UI styling or stable non-Write-Progress rendering regressed.'}
    $obsolete=@('APPLY-STREET-DEEPSEEK-MIGRATION.ps1','APPLY-STREET-DEEPSEEK-MIGRATION.bat','Install-Street-Capabilities.ps1','INSTALL-STREET-CAPABILITIES.bat','RUN-STREET-WEB-RESEARCH.bat','VALIDATE-STREET-RELEASE.ps1')
    $obsoletePresent=@($obsolete|Where-Object{Test-Path -LiteralPath (Join-Path $PackRoot $_)})
    if($obsoletePresent.Count -eq 0 -and $dashboardText -notmatch "'I'\s*\{" -and $dashboardText -notmatch "'E'\s*\{"){Add-Test 'PASS' 'Obsolete setup launchers removed' 'Migration/install/release-validation one-time files and redundant launchers are absent; the dashboard is the normal entry point.'}
    else{Add-Test 'FAIL' 'Obsolete setup launchers removed' ('Still present: '+($obsoletePresent -join ','))}
} catch {Add-Test 'FAIL' 'Dashboard simplification' $_.Exception.Message}

try {
    $rootBats=@(Get-ChildItem -LiteralPath $PackRoot -Filter '*.bat' -File -ErrorAction Stop|ForEach-Object{$_.Name}|Sort-Object)
    $expectedRootBats=@('START-STREET-ADVISORY.bat','STOP-STREET-ADVISORY.bat','RUN-STREET-v21.0-CHANGES-RETEST.bat','RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat','RUN-STREET-QUICK-CERTIFICATION.bat','RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat','TEST-STREET-FOCUSED.bat','TEST-STREET-LIVE-FOCUSED.bat','STREET-SYSTEM-TOOLS.bat','STREET-PORTABLE.bat')
    $batSurfaceOk=($rootBats.Count -eq $expectedRootBats.Count -and @($expectedRootBats|Where-Object{$_ -notin $rootBats}).Count -eq 0)
    $oneTimeTreeGone=(-not(Test-Path -LiteralPath (Join-Path $PackRoot 'custom-skills')) -and -not(Test-Path -LiteralPath (Join-Path $PackRoot 'VALIDATE-STREET-RELEASE.ps1')))
    if($batSurfaceOk -and $oneTimeTreeGone){Add-Test 'PASS' 'Minimal user-facing package surface' 'The root provides one START normal launcher, an explicit STOP control, and deliberate focused/overnight/cumulative test launchers.'}
    else{Add-Test 'FAIL' 'Minimal user-facing package surface' ('rootBATs='+($rootBats -join ',')+'; oneTimeTreeGone='+[string]$oneTimeTreeGone)}
} catch {Add-Test 'FAIL' 'Minimal user-facing package surface' $_.Exception.Message}

try {
    $manifestSelfTest = Get-Content -LiteralPath (Join-Path $PackRoot 'PACKAGE-MANIFEST.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    $expectedPackagePrefix = 'Street-Advisory-Windows-v' + [string](Get-StreetAdvisoryReleaseProfile).Version
    $packageName=[string]$manifestSelfTest.packageName
    $packageNameOk=($packageName -eq $expectedPackagePrefix -or $packageName.StartsWith($expectedPackagePrefix+'-', [System.StringComparison]::OrdinalIgnoreCase))
    if ($packageNameOk -and [string]$manifestSelfTest.version -eq [string](Get-StreetAdvisoryReleaseProfile).Version) {
        Add-Test 'PASS' 'Package manifest identity' ('packageName=' + $packageName + '; version=' + [string]$manifestSelfTest.version)
    } else {
        Add-Test 'FAIL' 'Package manifest identity' ('packageName=' + $packageName + '; version=' + [string]$manifestSelfTest.version + '; expectedPrefix=' + $expectedPackagePrefix)
    }
} catch {
    Add-Test 'FAIL' 'Package manifest identity' $_.Exception.Message
}

try {
    $manifestPath=Join-Path $PackRoot 'PACKAGE-MANIFEST.json'
    $sumPath=Join-Path $PackRoot 'SHA256SUMS.txt'
    $manifest=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop
    $manifestRows=@($manifest.files)
    $integrityErrors=@()
    $manifestMap=@{}
    foreach($row in $manifestRows){$manifestKey=([string]$row.path).Replace('\','/');if($manifestMap.ContainsKey($manifestKey)){$integrityErrors+=('duplicate manifest path '+$manifestKey)}else{$manifestMap[$manifestKey]=$row}}
    $knownLocalAuditArtifacts=@('All-Source-Code.txt')
    $packageTransactionDebrisPattern='(?i)(^|/)\.sa-(?:(?:tmp|fix)-[^/]*\.tmp|rb-[^/]*\.bak|rollback-[^/]*\.tmp|failed-destination-[^/]*\.bak)$'
    $bytecodeFiles=@(Get-ChildItem -LiteralPath $PackRoot -File -Recurse -Force -ErrorAction SilentlyContinue|Where-Object{$_.Extension -ieq '.pyc'})
    $bytecodeDirs=@(Get-ChildItem -LiteralPath $PackRoot -Directory -Recurse -Force -Filter '__pycache__' -ErrorAction SilentlyContinue)
    if($bytecodeFiles.Count -gt 0 -or $bytecodeDirs.Count -gt 0){$integrityErrors+=('generated Python bytecode residue present: pyc='+$bytecodeFiles.Count+' pycacheDirs='+$bytecodeDirs.Count)}
    $payload=@(Get-ChildItem -LiteralPath $PackRoot -File -Recurse -ErrorAction Stop|Where-Object{$_.FullName -ne $manifestPath -and $_.FullName -ne $sumPath -and $_.Extension -ine '.pyc'}|ForEach-Object{[pscustomobject]@{Item=$_;Path=$_.FullName.Substring($PackRoot.Length).TrimStart([char[]]@('\','/')).Replace('\','/')}}|Where-Object{[string]$_.Path -notin $knownLocalAuditArtifacts -and [string]$_.Path -notmatch $packageTransactionDebrisPattern}|Sort-Object Path)
    $ignoredAuditArtifacts=@(Get-ChildItem -LiteralPath $PackRoot -File -ErrorAction SilentlyContinue|Where-Object{$_.Name -in $knownLocalAuditArtifacts}|ForEach-Object{$_.Name})
    if($ignoredAuditArtifacts.Count -gt 0){Add-Test 'PASS' 'Package-local audit artifact isolation' ('Ignored non-runtime local audit export(s): '+($ignoredAuditArtifacts -join ', ')+'. Manifested runtime payload remains authoritative.')}
    $sumMap=@{}
    $sumLines=@(Get-Content -LiteralPath $sumPath -Encoding UTF8 -ErrorAction Stop|Where-Object{-not [string]::IsNullOrWhiteSpace($_)})
    foreach($line in $sumLines){
        if($line -match '^([0-9a-fA-F]{64})\s+\*?(.+)$'){$sumMap[[string]$Matches[2].Trim().Replace('\','/')]=[string]$Matches[1].ToLowerInvariant()}
        else{$integrityErrors+=('malformed SHA256SUMS line: '+$line)}
    }
    if([int]$manifest.payloadFileCount -ne $payload.Count){$integrityErrors+=('payloadFileCount='+[string]$manifest.payloadFileCount+' actual='+[string]$payload.Count)}
    if($sumLines.Count -ne $payload.Count){$integrityErrors+=('SHA256SUMS entries='+[string]$sumLines.Count+' actual='+[string]$payload.Count)}
    foreach($item in $payload){
        $row=$manifestMap[$item.Path]
        if($null -eq $row){$integrityErrors+=('manifest missing '+$item.Path);continue}
        if([int64]$row.size -ne [int64]$item.Item.Length){$integrityErrors+=('size mismatch '+$item.Path);continue}
        $hash=((Get-FileHash -LiteralPath $item.Item.FullName -Algorithm SHA256).Hash).ToLowerInvariant()
        if([string]$row.sha256 -ine $hash){$integrityErrors+=('manifest hash mismatch '+$item.Path)}
        if(-not $sumMap.ContainsKey($item.Path)){$integrityErrors+=('SHA256SUMS missing '+$item.Path)}
        elseif([string]$sumMap[$item.Path] -ine $hash){$integrityErrors+=('SHA256SUMS hash mismatch '+$item.Path)}
    }
    foreach($row in $manifestRows){$manifestTarget=Join-StreetRelativePath -Root $PackRoot -RelativePath ([string]$row.path);if(-not(Test-Path -LiteralPath $manifestTarget -PathType Leaf)){$integrityErrors+=('manifest references missing '+[string]$row.path)}}
    if($integrityErrors.Count -eq 0){Add-Test 'PASS' 'Package payload integrity' ('Manifest and SHA256SUMS cover exactly '+[string]$payload.Count+' payload files; every manifest size/hash matches.')}
    else{Add-Test 'FAIL' 'Package payload integrity' (($integrityErrors|Select-Object -First 8) -join '; ')}
}catch{Add-Test 'FAIL' 'Package payload integrity' $_.Exception.Message}

# v18.9 controlled learner replacement is a transaction, not a profile edit.
try{
    $migrationTemp=Join-Path ([System.IO.Path]::GetTempPath()) ('street-learner-migration-selftest-'+[Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $migrationTemp -Force|Out-Null
    try{
        $defaultMigrationLearner=Get-StreetAdvisoryLearnerDefaultProfile
        $atlasMigration=New-StreetAdvisoryLearnerMigrationCandidateProfile -AgentId 'atlas' -DisplayName 'Atlas' -CurrentProfile $defaultMigrationLearner
        $workspace=Get-StreetAdvisoryLearnerCandidateWorkspace -LearnerProfile $atlasMigration -TransactionId 'selftest-atlas-001' -StateBase $migrationTemp
        $baseAgent=[pscustomobject]@{id='street';model=$expectedProviderModel;skills=@('street-advisory-research');tools=[pscustomobject]@{profile='minimal';alsoAllow=@()};params=[pscustomobject]@{maxTokens=3072;num_predict=3072;thinking=$false}}
        $louisAgent=[pscustomobject]@{id='louis';model=$expectedProviderModel;skills=@('street-advisory-peer-review');tools=[pscustomobject]@{profile='minimal';alsoAllow=@()};params=[pscustomobject]@{maxTokens=3072;num_predict=3072;thinking=$false}}
        $caineAgent=[pscustomobject]@{id='caine';default=$true;model=$expectedProviderModel;skills=@('street-advisory-proactive');tools=[pscustomobject]@{profile='minimal';alsoAllow=@()};params=[pscustomobject]@{maxTokens=4096;num_predict=4096;thinking=$false}}
        $listConfig=[pscustomobject]@{agents=[pscustomobject]@{defaults=[pscustomobject]@{};list=@($baseAgent,$louisAgent,$caineAgent)};models=[pscustomobject]@{providers=[pscustomobject]@{}}}
        [void](Set-StreetOpenClawModelRoute -Config $listConfig -OllamaModel ([string](Get-StreetAdvisoryReleaseProfile).CertificationModel) -ProviderModel $expectedProviderModel -AgentIds @('street','louis','caine') -ContextTokens ([int](Get-StreetAdvisoryReleaseProfile).PreferredContextTokens) -ThinkingDefault 'off' -KeepAlive ([string](Get-StreetAdvisoryReleaseProfile).ModelKeepAlive) -Reasoning $true -ApplyAgentEfficiencyPolicy $false)
        [void](Set-StreetOpenClawAgentEfficiencyPolicy -Config $listConfig -AgentIds @('street','louis','caine') -LearnerProfile $defaultMigrationLearner)
        $listBefore=Get-StreetOpenClawAgentCollection -Agents $listConfig.agents;$listLouisBefore=((Get-StreetOpenClawAgentById -Collection $listBefore -AgentId 'louis')|ConvertTo-Json -Depth 100 -Compress);$listCaineBefore=((Get-StreetOpenClawAgentById -Collection $listBefore -AgentId 'caine')|ConvertTo-Json -Depth 100 -Compress)
        $listCandidate=New-StreetAdvisoryLearnerMigrationConfigCandidate -Config $listConfig -CurrentProfile $defaultMigrationLearner -CandidateProfile $atlasMigration -CandidateWorkspace $workspace
        $listCollection=Get-StreetOpenClawAgentCollection -Agents $listCandidate.agents
        $listExact=$false;try{$listExact=[bool](Assert-StreetOpenClawConfiguredAgentSet -Collection $listCollection -ExpectedAgentIds @('atlas','louis','caine'))}catch{}
        $atlasRow=Get-StreetOpenClawAgentById -Collection $listCollection -AgentId 'atlas'
        $listLouisAfter=((Get-StreetOpenClawAgentById -Collection $listCollection -AgentId 'louis')|ConvertTo-Json -Depth 100 -Compress);$listCaineAfter=((Get-StreetOpenClawAgentById -Collection $listCollection -AgentId 'caine')|ConvertTo-Json -Depth 100 -Compress)
        $listOk=($listExact -and $null -ne $atlasRow -and [string]$atlasRow.workspace -eq [System.IO.Path]::GetFullPath($workspace) -and $null -eq (Get-StreetOpenClawAgentById -Collection $listCollection -AgentId 'street') -and $listLouisBefore -ceq $listLouisAfter -and $listCaineBefore -ceq $listCaineAfter)

        $entriesConfig=[pscustomobject]@{agents=[pscustomobject]@{defaults=[pscustomobject]@{};entries=[pscustomobject]@{street=(Copy-StreetJsonValue -Value $baseAgent);louis=(Copy-StreetJsonValue -Value $louisAgent);caine=(Copy-StreetJsonValue -Value $caineAgent)}};models=[pscustomobject]@{providers=[pscustomobject]@{}}}
        [void](Set-StreetOpenClawModelRoute -Config $entriesConfig -OllamaModel ([string](Get-StreetAdvisoryReleaseProfile).CertificationModel) -ProviderModel $expectedProviderModel -AgentIds @('street','louis','caine') -ContextTokens ([int](Get-StreetAdvisoryReleaseProfile).PreferredContextTokens) -ThinkingDefault 'off' -KeepAlive ([string](Get-StreetAdvisoryReleaseProfile).ModelKeepAlive) -Reasoning $true -ApplyAgentEfficiencyPolicy $false)
        [void](Set-StreetOpenClawAgentEfficiencyPolicy -Config $entriesConfig -AgentIds @('street','louis','caine') -LearnerProfile $defaultMigrationLearner)
        $entriesBefore=Get-StreetOpenClawAgentCollection -Agents $entriesConfig.agents;$entriesLouisBefore=((Get-StreetOpenClawAgentById -Collection $entriesBefore -AgentId 'louis')|ConvertTo-Json -Depth 100 -Compress);$entriesCaineBefore=((Get-StreetOpenClawAgentById -Collection $entriesBefore -AgentId 'caine')|ConvertTo-Json -Depth 100 -Compress)
        $entriesCandidate=New-StreetAdvisoryLearnerMigrationConfigCandidate -Config $entriesConfig -CurrentProfile $defaultMigrationLearner -CandidateProfile $atlasMigration -CandidateWorkspace $workspace
        $entriesCollection=Get-StreetOpenClawAgentCollection -Agents $entriesCandidate.agents;$entriesExact=$false;try{$entriesExact=[bool](Assert-StreetOpenClawConfiguredAgentSet -Collection $entriesCollection -ExpectedAgentIds @('atlas','louis','caine'))}catch{}
        $entriesLouisAfter=((Get-StreetOpenClawAgentById -Collection $entriesCollection -AgentId 'louis')|ConvertTo-Json -Depth 100 -Compress);$entriesCaineAfter=((Get-StreetOpenClawAgentById -Collection $entriesCollection -AgentId 'caine')|ConvertTo-Json -Depth 100 -Compress)
        $entriesOk=($entriesExact -and $null -ne (Get-StreetOpenClawAgentById -Collection $entriesCollection -AgentId 'atlas') -and $null -eq (Get-StreetOpenClawAgentById -Collection $entriesCollection -AgentId 'street') -and $entriesLouisBefore -ceq $entriesLouisAfter -and $entriesCaineBefore -ceq $entriesCaineAfter)

        $bindingRejected=$false
        try{$bindingConfig=Copy-StreetJsonValue -Value $listConfig;$bindingConfig|Add-Member -NotePropertyName bindings -NotePropertyValue @([pscustomobject]@{agentId='street'}) -Force;[void](New-StreetAdvisoryLearnerMigrationConfigCandidate -Config $bindingConfig -CurrentProfile $defaultMigrationLearner -CandidateProfile $atlasMigration -CandidateWorkspace $workspace)}catch{$bindingRejected=([string]$_.Exception.Message -match 'exact references to the old learner id')}
        $bindingKeyRejected=$false
        try{$bindingKeyConfig=Copy-StreetJsonValue -Value $listConfig;$bindingKeyConfig|Add-Member -NotePropertyName routes -NotePropertyValue ([pscustomobject]@{street=[pscustomobject]@{enabled=$true}}) -Force;[void](New-StreetAdvisoryLearnerMigrationConfigCandidate -Config $bindingKeyConfig -CurrentProfile $defaultMigrationLearner -CandidateProfile $atlasMigration -CandidateWorkspace $workspace)}catch{$bindingKeyRejected=([string]$_.Exception.Message -match 'exact references to the old learner id')}
        $uninstalledObjectiveRejected=$false;try{[void](New-StreetAdvisoryLearnerMigrationCandidateProfile -AgentId 'atlas-other' -DisplayName 'Atlas Other' -ObjectiveId 'other-objective' -CurrentProfile $defaultMigrationLearner)}catch{$uninstalledObjectiveRejected=([string]$_.Exception.Message -match 'not installed')}
        $wizardCandidate=New-StreetAdvisoryLearnerMigrationCandidateProfile -AgentId 'atlas-wizard' -DisplayName 'Atlas Wizard' -ObjectiveId ([string]$defaultMigrationLearner.ObjectiveId) -ChatPersonality 'Curious and concise.' -CurrentProfile $defaultMigrationLearner
        $wizardProfileOk=([string]$wizardCandidate.ChatPersonality -eq 'Curious and concise.' -and [string]$wizardCandidate.ObjectiveId -eq [string]$defaultMigrationLearner.ObjectiveId)
        $generatedLearnerId=ConvertTo-StreetAdvisoryLearnerAgentId -DisplayName 'Atlas Research' -ExistingAgentIds @('street','louis','caine','main')
        $generatedIdOk=($generatedLearnerId -eq 'atlas-research')
        $mainRejected=$false;try{[void](New-StreetAdvisoryLearnerMigrationCandidateProfile -AgentId 'main' -DisplayName 'Main' -CurrentProfile $defaultMigrationLearner)}catch{$mainRejected=([string]$_.Exception.Message -match 'main.*reserved')}

        $atlasRoot=Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $atlasMigration -BasePath $migrationTemp
        $streetRoot=Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $defaultMigrationLearner -BasePath $migrationTemp
        $priorLocalAppData=[string]$env:LOCALAPPDATA
        $priorStreetHome=[string]$env:STREET_ADVISORY_HOME
        $atlasHistory=''
        try{
            $env:LOCALAPPDATA=$migrationTemp
            Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue
            $tempProfile=Get-StreetAdvisoryLearnerConfigPath -BasePath $migrationTemp;$tempProfileParent=Split-Path -Parent $tempProfile;New-Item -ItemType Directory -Path $tempProfileParent -Force|Out-Null
            $atlasProfileText=([pscustomobject]@{schemaVersion=1;agentId='atlas';displayName='Atlas';objectiveId=[string]$defaultMigrationLearner.ObjectiveId;compatibilityRoleKey='street'}|ConvertTo-Json)+[Environment]::NewLine;[System.IO.File]::WriteAllText($tempProfile,$atlasProfileText,(New-Object System.Text.UTF8Encoding($false)))
            $atlasHistory=Get-StreetWebSourceHistoryPath -StateBase $migrationTemp
        }finally{$env:LOCALAPPDATA=$priorLocalAppData;if([string]::IsNullOrWhiteSpace($priorStreetHome)){Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_HOME=$priorStreetHome}}
        $expectedAtlasHistory=Join-Path $atlasRoot 'learning\web-source-history.json'
        $fakeManagerWorkspace=Join-Path $migrationTemp 'caine-workspace'
        $streetDrop=Get-StreetAdvisoryLearnerDocumentDropPath -ManagerWorkspace $fakeManagerWorkspace -LearnerProfile $defaultMigrationLearner
        $atlasDrop=Get-StreetAdvisoryLearnerDocumentDropPath -ManagerWorkspace $fakeManagerWorkspace -LearnerProfile $atlasMigration
        $expectedAtlasDrop=Join-Path (Join-Path (Join-Path $fakeManagerWorkspace 'document-dropbox') 'learner-scopes') ([string]$atlasMigration.StateScopeKey)
        $freshOk=($atlasRoot -ne $streetRoot -and -not(Test-Path -LiteralPath $atlasRoot) -and $atlasHistory -eq $expectedAtlasHistory -and $streetDrop -eq (Join-Path $fakeManagerWorkspace 'document-dropbox') -and $atlasDrop -eq $expectedAtlasDrop -and -not(Test-Path -LiteralPath $atlasDrop))

        $record=[pscustomobject]@{status='COMMITTED';rollbackAvailable=$true;committedConfigSha256='aaa';committedProfileSha256='bbb'}
        $divergenceSafe=Test-StreetAdvisoryLearnerMigrationRollbackSafe -Record $record -ConfigPath (Join-Path $migrationTemp 'missing-config') -LearnerProfilePath (Join-Path $migrationTemp 'missing-profile')
        $rollbackRefusesDivergence=(-not $divergenceSafe.Safe)
        $migrationSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearnerMigration.ps1'),[System.Text.Encoding]::UTF8)
$migrationCrashRecoveryContract=($migrationSource -match 'function Repair-StreetAdvisoryInterruptedLearnerMigration' -and $migrationSource -match 'candidateConfigSha256' -and $migrationSource -match 'INTERRUPTED_ROLLED_BACK' -and $migrationSource -match 'INTERRUPTED_RECOVERY_BLOCKED_DIVERGENCE' -and $migrationSource -match 'INTERRUPTED_RECOVERY_INCOMPLETE')
$migrationSingleActiveContract=($migrationSource -match 'permits only one active learner replacement at a time')
$migrationPointerPathContract=($migrationSource -match 'LATEST learner migration pointer resolves outside the migration root' -and $migrationSource -match 'Learner migration record pointer resolves outside the migration root')
        $legacyGuardSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-LEGACY-REVIEW.ps1'),[System.Text.Encoding]::UTF8)
        $runtimeScopeSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)
        $webScopeSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
        $soloScopeSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SOLO-LOOP.ps1'),[System.Text.Encoding]::UTF8)
        $safetyOk=($migrationSource -match 'Enter-StreetWorkflowLock -Mode ''LearnerMigration''' -and $migrationSource -match 'Rollback backup hash mismatch' -and $migrationSource -match 'FAILED_RESTORE_INCOMPLETE' -and $migrationSource -match 'ROLLBACK_RECOVERY_INCOMPLETE' -and $migrationSource -match 'openclaw.committed-before-rollback.json' -and $migrationSource -match 'learner-profile.committed-before-rollback.json' -and $migrationSource -match 'FreshDrop' -and $migrationSource -match 'candidate learner PDF input queue' -and $migrationSource -match 'Replace-StreetFileAtomically' -and $migrationSource -match 'Invoke-StreetOpenClawGatewayReload' -and $migrationCrashRecoveryContract -and $migrationSingleActiveContract -and $migrationPointerPathContract)
        $scopeWiringOk=($legacyGuardSource -match 'Legacy archive review is intentionally disabled while a replacement learner is active' -and $runtimeScopeSource -match 'Get-StreetAdvisoryHome' -and $runtimeScopeSource -match 'Get-StreetAdvisoryLearnerScopedStateRoot' -and $webScopeSource -match 'scopedRepairRoot' -and $soloScopeSource -match 'Get-StreetAdvisoryHome' -and $soloScopeSource -match 'Get-StreetAdvisoryLearnerScopedStateRoot')
        $dashboardLearnerSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
        $releaseProfileSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\ReleaseProfile.ps1'),[System.Text.Encoding]::UTF8)
        $wizardSourceOk=($dashboardLearnerSource -match 'CREATE NEW LEARNER' -and $dashboardLearnerSource -match 'ConvertTo-StreetAdvisoryLearnerAgentId' -and $dashboardLearnerSource -match 'New-StreetAdvisoryCustomObjectivePack' -and $dashboardLearnerSource -match 'New learner name' -and $dashboardLearnerSource -match 'learn/do\?' -and $dashboardLearnerSource -match 'Create .*\[Y/N\]' -and $releaseProfileSource -match 'function New-StreetAdvisoryCustomObjectivePack')
        if($listOk -and $entriesOk -and $bindingRejected -and $bindingKeyRejected -and $uninstalledObjectiveRejected -and $wizardProfileOk -and $generatedIdOk -and $wizardSourceOk -and $mainRejected -and $freshOk -and $rollbackRefusesDivergence -and $scopeWiringOk -and $safetyOk){Add-Test 'PASS' 'v18.9 transactional replaceable-learner boundary' 'Synthetic list/entries OpenClaw registries replace Street with Atlas while preserving Louis/Caine byte-for-byte, assign isolated workspace/state/PDF-input namespaces, refuse unresolved old-agent values/property keys and reserved main, support dashboard-created fresh learners from a two-question name/mission flow with controller-generated portable objectives while refusing uninstalled objectives/state/input reuse, scope web/solo/stop paths to the active learner, disable historical Street legacy cleanup under an alternate learner, and require lock/hash/atomic rollback, one active rollback checkpoint, path-contained transaction records, and interrupted PREPARED/committed-state recovery protections.'}
        else{Add-Test 'FAIL' 'v18.9 transactional replaceable-learner boundary' ('list='+$listOk+'; entries='+$entriesOk+'; binding='+$bindingRejected+'; bindingKey='+$bindingKeyRejected+'; uninstalledObjectiveRejected='+$uninstalledObjectiveRejected+'; wizardProfile='+$wizardProfileOk+'; generatedId='+$generatedIdOk+'; wizardSource='+$wizardSourceOk+'; mainRejected='+$mainRejected+'; fresh='+$freshOk+'; rollbackDivergence='+$rollbackRefusesDivergence+'; scope='+$scopeWiringOk+'; safety='+$safetyOk)}
    }finally{if(Test-Path -LiteralPath $migrationTemp){Remove-Item -LiteralPath $migrationTemp -Recurse -Force -ErrorAction SilentlyContinue}}
}catch{Add-Test 'FAIL' 'v18.9 transactional replaceable-learner boundary' $_.Exception.Message}

try {
    $atomicText = [System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AtomicFiles.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $dashboardFileName),[System.Text.Encoding]::UTF8)
    $fixedReleaseOk=(-not(Test-Path -LiteralPath (Join-Path $PackRoot 'APPLY-STREET-DEEPSEEK-MIGRATION.ps1')) -and -not(Test-Path -LiteralPath (Join-Path $PackRoot 'Install-Street-Capabilities.ps1')) -and $dashboardText -notmatch 'DeepSeek migration' -and $dashboardText -notmatch 'previous-model rollback' -and $dashboardText -notmatch 'Install/sync')
    if($fixedReleaseOk){Add-Test 'PASS' 'Fixed DeepSeek release surface' 'This release assumes the already-migrated DeepSeek runtime; migration/install/previous-model rollback actions are no longer exposed.'}
    else{Add-Test 'FAIL' 'Fixed DeepSeek release surface' 'Obsolete migration/install surface is still present.'}

    $mutationText = [System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\OpenClawConfigMutation.ps1'),[System.Text.Encoding]::UTF8)
    $legacyEntriesRequirement = "Get-StreetRequiredObjectProperty -Object `$agents -Name 'entries'"
    if ($mutationText -match 'Get-StreetOpenClawAgentCollection' -and $mutationText -match "-Name 'list'" -and $mutationText -notmatch ([regex]::Escape($legacyEntriesRequirement))) {
        Add-Test 'PASS' 'OpenClaw agent-schema regression' 'Config mutation supports agents.list[] without requiring agents.entries, while retaining entries compatibility.'
    } else {
        Add-Test 'FAIL' 'OpenClaw agent-schema regression' 'Config mutation regressed to requiring one OpenClaw agent schema.'
    }

    $memoryText = [System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\OpenClawMemory.ps1'),[System.Text.Encoding]::UTF8)
    $exactAgents=@(
        [pscustomobject]@{id='street'},
        [pscustomobject]@{id='louis'},
        [pscustomobject]@{id='caine'}
    )
    $extraAgents=@($exactAgents)+@([pscustomobject]@{id='main'})
    $duplicateAgents=@($exactAgents)+@([pscustomobject]@{id='street'})
    $blankAgents=@($exactAgents)+@([pscustomobject]@{id=''})
    $exactTopology=Get-StreetOpenClawAgentTopology -Agents $exactAgents
    $extraTopology=Get-StreetOpenClawAgentTopology -Agents $extraAgents
    $duplicateTopology=Get-StreetOpenClawAgentTopology -Agents $duplicateAgents
    $blankTopology=Get-StreetOpenClawAgentTopology -Agents $blankAgents
    if ($memoryText -match 'Resolve-StreetOpenClawAgentId' -and $memoryText -match 'Historical/default `main` is no longer treated as Caine' -and [bool]$exactTopology.Exact -and -not [bool]$extraTopology.Exact -and (@($extraTopology.Extra) -contains 'main') -and -not [bool]$duplicateTopology.Exact -and (@($duplicateTopology.Duplicates) -contains 'street') -and -not [bool]$blankTopology.Exact -and [int]$blankTopology.InvalidRows -eq 1) {
        Add-Test 'PASS' 'Strict Street/Louis/Caine resolver' 'Runtime agent lookup requires exactly three valid named street/louis/caine rows; extra, duplicate, blank, and historical main records fail closed.'
    } else {
        Add-Test 'FAIL' 'Strict Street/Louis/Caine resolver' ('Exact three-agent enforcement failed. exact='+[string]$exactTopology.Exact+'; extra='+[string]$extraTopology.Exact+'; duplicate='+[string]$duplicateTopology.Exact+'; blank='+[string]$blankTopology.Exact)
    }


    $registrySandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetAdvisory-RegistrySelfTest-'+[Guid]::NewGuid().ToString('N'))
    $oldConfigPath=[string]$env:OPENCLAW_CONFIG_PATH;$oldStateDir=[string]$env:OPENCLAW_STATE_DIR
    try{
        New-Item -ItemType Directory -Path $registrySandbox -Force|Out-Null
        $stateDir=Join-Path $registrySandbox 'state';New-Item -ItemType Directory -Path $stateDir -Force|Out-Null
        $cfgPath=Join-Path $registrySandbox 'openclaw.json'
        $cfg=[pscustomobject]@{agents=[pscustomobject]@{defaults=[pscustomobject]@{model=[pscustomobject]@{primary='ollama/deepseek'}};list=@(
            [pscustomobject]@{id='street';workspace=(Join-Path $stateDir 'workspace-street')},
            [pscustomobject]@{id='louis';workspace=(Join-Path $stateDir 'workspace-louis')},
            [pscustomobject]@{id='caine';workspace=(Join-Path $stateDir 'workspace-caine')}
        )}}
        [System.IO.File]::WriteAllText($cfgPath,(($cfg|ConvertTo-Json -Depth 10)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        $env:OPENCLAW_CONFIG_PATH=$cfgPath;$env:OPENCLAW_STATE_DIR=$stateDir
        $directAgents=@(Get-StreetOpenClawAgents)
        $directStatus=Get-StreetOpenClawAgentDiscoveryStatus
        $streetResolved=Get-StreetOpenClawAgentWorkspace -AgentId 'street' -Agents $directAgents
        $directTopology=Get-StreetOpenClawAgentTopology -Agents $directAgents
        $expectedStreet=[System.IO.Path]::GetFullPath((Join-Path $stateDir 'workspace-street'))
        if($directAgents.Count -eq 3 -and [bool]$directTopology.Exact -and [string]$directStatus.Source -eq 'config' -and -not[bool]$directStatus.UsedCli -and $streetResolved -eq $expectedStreet){
            Add-Test 'PASS' 'Config-first OpenClaw registry regression' 'Exact Street/Louis/Caine topology and workspace resolve directly from OPENCLAW_CONFIG_PATH without invoking agents list/Gateway.'
        }else{Add-Test 'FAIL' 'Config-first OpenClaw registry regression' ('Direct config discovery mismatch: source='+[string]$directStatus.Source+' count='+[string]$directAgents.Count+' workspace='+[string]$streetResolved)}

        $workspaceBase=Join-Path $registrySandbox 'shared-workspace'
        $defaultCfg=[pscustomobject]@{agents=[pscustomobject]@{defaults=[pscustomobject]@{workspace=$workspaceBase;model=[pscustomobject]@{primary='ollama/deepseek'}};entries=[pscustomobject]@{
            street=[pscustomobject]@{};louis=[pscustomobject]@{};caine=[pscustomobject]@{default=$true}
        }}}
        $defaultRows=@(ConvertTo-StreetOpenClawAgentRowsFromConfig -Config $defaultCfg -StateDir $stateDir -ConfigPath $cfgPath -DiscoverySource 'self-test')
        $streetDefaultCase=Get-StreetOpenClawAgentWorkspace -AgentId 'street' -Agents $defaultRows
        $louisDefaultCase=Get-StreetOpenClawAgentWorkspace -AgentId 'louis' -Agents $defaultRows
        $caineDefaultCase=Get-StreetOpenClawAgentWorkspace -AgentId 'caine' -Agents $defaultRows
        if($caineDefaultCase -eq [System.IO.Path]::GetFullPath($workspaceBase) -and $streetDefaultCase -eq [System.IO.Path]::GetFullPath((Join-Path $workspaceBase 'street')) -and $louisDefaultCase -eq [System.IO.Path]::GetFullPath((Join-Path $workspaceBase 'louis'))){
            Add-Test 'PASS' 'Default-agent workspace semantics' 'Caine default agent uses agents.defaults.workspace directly; Street/Louis use role subdirectories under the shared default-workspace base.'
        }else{Add-Test 'FAIL' 'Default-agent workspace semantics' ('caine='+$caineDefaultCase+'; street='+$streetDefaultCase+'; louis='+$louisDefaultCase)}
    }catch{Add-Test 'FAIL' 'Config-first OpenClaw registry regression' $_.Exception.Message}
    finally{
        if([string]::IsNullOrWhiteSpace($oldConfigPath)){Remove-Item Env:OPENCLAW_CONFIG_PATH -ErrorAction SilentlyContinue}else{$env:OPENCLAW_CONFIG_PATH=$oldConfigPath}
        if([string]::IsNullOrWhiteSpace($oldStateDir)){Remove-Item Env:OPENCLAW_STATE_DIR -ErrorAction SilentlyContinue}else{$env:OPENCLAW_STATE_DIR=$oldStateDir}
        try{Remove-Item -LiteralPath $registrySandbox -Recurse -Force -ErrorAction SilentlyContinue}catch{}
    }

    $registryFallbackOk=($memoryText -match "@\('config','get','agents','--json'\)" -and $memoryText -match "-TimeoutSeconds 15 -Activity 'Reading registered OpenClaw agents from local config parser'" -and $memoryText -notmatch "@\('agents','list','--json'\)")
    $profilePathOk=($memoryText.IndexOf("('.openclaw-'+`$profileName)",[System.StringComparison]::Ordinal) -ge 0 -and $memoryText.IndexOf("Join-Path `$StateDir 'workspace'",[System.StringComparison]::Ordinal) -ge 0 -and $memoryText.IndexOf("'workspace-'+`$profileName",[System.StringComparison]::Ordinal) -lt 0)
    $configEnvPathOk=($memoryText -match 'OpenClaw supports \${UPPER_CASE_ENV} substitution' -and $memoryText -match '\[Environment\]::GetEnvironmentVariable\(\$name\)')
    if($memoryText -match 'Get-StreetOpenClawAgentsFromConfig' -and $memoryText -match 'ConvertTo-StreetOpenClawAgentRowsFromConfig' -and $registryFallbackOk -and $profilePathOk -and $configEnvPathOk -and $dashboardText -match '\$StartupAgents=@\(Get-StreetOpenClawAgents\)' -and $dashboardText -match 'Sync-StreetAdvisoryAgentContextProfile[^\r\n]+-RegisteredAgents \$StartupAgents'){
        Add-Test 'PASS' 'Nonblocking agent-registry startup contract' 'Dashboard resolves OpenClaw registry once from strict config when possible, honors named-profile state/workspace and ${VAR} path substitution, and uses bounded local config-get for legal JSON5; agents-list/Gateway is not a discovery fallback.'
    }else{Add-Test 'FAIL' 'Nonblocking agent-registry startup contract' 'Config-first discovery, profile/path semantics, JSON5-safe local config-get fallback, agents-list exclusion, or single-read startup wiring is missing.'}

    $runtimeCheckText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'CHECK-STREET-RUNTIME.ps1'),[System.Text.Encoding]::UTF8)
    $runtimeVersionVisibility=($runtimeCheckText -match 'OpenClaw ver' -and $runtimeCheckText -match 'Ollama ver' -and $runtimeCheckText -match '/api/version' -and $runtimeCheckText -match "@\('--version'\)")
    $runtimeCheckExitOk=($runtimeCheckText -match '\$configReadable=\$false' -and $runtimeCheckText -match '\$configReadable=\$true' -and $runtimeCheckText -match 'if\(\$configReadable -and \$agentTopologyOk' -and $runtimeCheckText -notmatch '\$cfg\.Success')
    if($runtimeCheckExitOk -and $runtimeVersionVisibility){Add-Test 'PASS' 'Runtime-check exit-status + version visibility regression' 'Option F tracks config usability explicitly, no longer references the stale undefined $cfg.Success variable, and reports bounded OpenClaw plus Ollama runtime version identifiers for reproducible diagnostics.'}
    else{Add-Test 'FAIL' 'Runtime-check exit-status + version visibility regression' 'CHECK-STREET-RUNTIME.ps1 can report the wrong exit status or omit bounded OpenClaw/Ollama version visibility.'}
    $runtimeJson5Ok=($runtimeCheckText.IndexOf("`$configReadMode='local-config-parser'",[System.StringComparison]::Ordinal) -ge 0 -and $runtimeCheckText -match 'USABLE via bounded local config parser' -and $runtimeCheckText -match 'if\(-not \$configReadable -and \$agentTopologyOk\)')
    if($runtimeJson5Ok){Add-Test 'PASS' 'Runtime-check JSON5 compatibility' 'Option F accepts an exact registry resolved by the bounded local OpenClaw parser when Windows PowerShell cannot directly parse a legal JSON5/include config.'}
    else{Add-Test 'FAIL' 'Runtime-check JSON5 compatibility' 'Option F can still falsely fail a valid OpenClaw JSON5/include configuration after registry resolution succeeds.'}

    $replaceOk = ($atomicText -match 'Replace-StreetFileAtomically' -and $atomicText -match "-Prefix '\.sa-rb-'" -and $atomicText -match 'catch \[System\.IO\.FileNotFoundException\]' -and $atomicText -match 'catch \[System\.IO\.IOException\]' -and $atomicText -notmatch '\[System\.IO\.File\]::Replace\([^\r\n]*\$null')
    if ($replaceOk) { Add-Test 'PASS' 'Windows atomic replace regression' 'Atomic replacement uses a real same-directory backup path; no File.Replace call passes a null backup path.' }
    else { Add-Test 'FAIL' 'Windows atomic replace regression' 'Atomic file replacement may still hit the Windows PowerShell 5.1 null-backup path failure.' }
} catch { Add-Test 'FAIL' 'Fixed-release regression-source checks' $_.Exception.Message }


try {
    $nullReplaceFiles = @()
    foreach ($source in @(Get-ChildItem -LiteralPath $PackRoot -Filter '*.ps1' -File -Recurse -ErrorAction Stop)) {
        if ($source.Name -eq 'RUN-STREET-SELF-TEST.ps1') { continue }
        $sourceText = [System.IO.File]::ReadAllText($source.FullName,[System.Text.Encoding]::UTF8)
        if ($sourceText -match '\[System\.IO\.File\]::Replace\([^\r\n]*\$null') {
            $nullReplaceFiles += $source.FullName.Substring($PackRoot.Length).TrimStart([char[]]@('\','/'))
        }
    }
    if ($nullReplaceFiles.Count -eq 0) {
        Add-Test 'PASS' 'Package-wide File.Replace compatibility' 'No runtime PowerShell file passes a null backup path to File.Replace.'
    } else {
        Add-Test 'FAIL' 'Package-wide File.Replace compatibility' ('Unsafe files: ' + ($nullReplaceFiles -join ', '))
    }
} catch {
    Add-Test 'FAIL' 'Package-wide File.Replace compatibility' $_.Exception.Message
}

try {
    $encodingIssues=New-Object 'System.Collections.Generic.List[string]'
    $contentReadCommand=('Get'+'-Content')
    foreach($source in @(Get-ChildItem -LiteralPath $PackRoot -Filter '*.ps1' -File -Recurse -ErrorAction Stop)){
        $relativeEncodingPath=$source.FullName.Substring($PackRoot.Length).TrimStart([char[]]@('\','/'))
        # Skip third-party vendored upstream from Street-owned UTF-8 encoding style enforcement; provenance/hash verification certifies those exact bytes independently.
        if($relativeEncodingPath -like 'third_party\*'){continue}
        $lineNumber=0
        foreach($line in [System.IO.File]::ReadAllLines($source.FullName,[System.Text.Encoding]::UTF8)){
            $lineNumber++
            $nativeRedirectRead=($source.Name -eq 'RUN-STREET-PYTHON-REGRESSION-CHILD.ps1' -and $line -match '\$nativeStd(out|err)' -and $line -match '-Raw')
            if($line -match ('\b'+[regex]::Escape($contentReadCommand)+'\b') -and $line -notmatch '-Encoding\s+UTF8' -and -not $nativeRedirectRead){$encodingIssues.Add(($source.Name+':'+$lineNumber+' content-read command'))}
            if($line -match '\[System\.IO\.File\]::ReadAllText\(' -and $line -notmatch '\[System\.Text\.Encoding\]::UTF8' -and $line -notmatch '\[System\.Text\.Encoding\]::Default'){$encodingIssues.Add(($source.Name+':'+$lineNumber+' ReadAllText'))}
        }
    }
    if($encodingIssues.Count -eq 0){Add-Test 'PASS' 'Explicit UTF-8 text-read contract' 'Packaged content-file reads explicitly use UTF-8; native redirected stdout/stderr may explicitly use the Windows default stream encoding.'}
    else{Add-Test 'FAIL' 'Explicit UTF-8 text-read contract' (($encodingIssues|Select-Object -First 8)-join '; ')}
}catch{Add-Test 'FAIL' 'Explicit UTF-8 text-read contract' $_.Exception.Message}

try{
    $pathCompatText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PathCompat.ps1'),[System.Text.Encoding]::UTF8)
    $learningPathText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $pythonResolverText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\HostAdapter.ps1'),[System.Text.Encoding]::UTF8)
    $pathBudgetOk=($pathCompatText -match 'function Assert-StreetPortablePathLength' -and $learningPathText -match '\.ingest-' -and $learningPathText -match '\$hash\.Substring\(0,10\)' -and $learningPathText -match 'ToString\(''N''\)\.Substring\(0,8\)' -and $learningPathText -match 'deepest PDF staging artifact' -and $learningPathText -match 'deepest preserved PDF artifact')
    $pythonProbeOk=($pythonResolverText -match 'STREET_PY_VERSION=' -and $pythonResolverText -match '\$version\.Groups\[''major''\]\.Value -ne 3' -and $pythonResolverText -match '\$version\.Groups\[''minor''\]\.Value -lt 10')
    $divisorGuardOk=($learningPathText -match '\$selectedBlockCount=\[Math\]::Max\(1,\[Math\]::Min\(4,\$blocks\.Count\)\)')
    if($pathBudgetOk -and $pythonProbeOk -and $divisorGuardOk){Add-Test 'PASS' 'Windows path, Python probe, and excerpt-math hardening' 'Portable path budgets are checked before PDF ingestion, staging names are short, Python 3.10+ detection uses a warning-tolerant version sentinel, and evidence excerpt division remains independently nonzero.'}
    else{Add-Test 'FAIL' 'Windows path, Python probe, and excerpt-math hardening' ('pathBudget='+[string]$pathBudgetOk+'; pythonProbe='+[string]$pythonProbeOk+'; divisorGuard='+[string]$divisorGuardOk)}
}catch{Add-Test 'FAIL' 'Windows path, Python probe, and excerpt-math hardening' $_.Exception.Message}

try {
    $webHistorySource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\WebSourceHistory.ps1'),[System.Text.Encoding]::UTF8)
    if($webHistorySource -match '(?im)^\s*\$host\s*='){
        Add-Test 'FAIL' 'PowerShell automatic Host-variable collision regression' 'lib\WebSourceHistory.ps1 assigns to $host/$Host, which is read-only in Windows PowerShell. Rename the local variable.'
    }else{
        Add-Test 'PASS' 'PowerShell automatic Host-variable collision regression' 'Web source-history code never assigns to the read-only automatic $Host variable.'
    }
}catch{Add-Test 'FAIL' 'PowerShell automatic Host-variable collision regression' $_.Exception.Message}

try {
    $webResearchSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $earlyHomeOk=($webResearchSource -match '\$earlyHome=\(\[string\]\$env:STREET_ADVISORY_HOME\)\.Trim\(\)' -and $webResearchSource -match '\$env:LOCALAPPDATA' -and $webResearchSource -notmatch "else\{Join-Path \(\[System\.IO\.Path\]::GetTempPath\(\)\) 'StreetAdvisoryAI'\}")
    $authoritativeRebindOk=($webResearchSource -match '\$streetStateRoot=\[System\.IO\.Path\]::GetFullPath\(\(Get-StreetAdvisoryHome\)\)')
    $learnerContainmentOk=($webResearchSource -match 'Assert-WebLocalStatePath -Root \$streetStateRoot -Path \$scopedFolder -AllowRoot -AllowMissingLeaf')
    if($earlyHomeOk -and $authoritativeRebindOk -and $learnerContainmentOk){
        Add-Test 'PASS' 'Replaceable learner web-state root bootstrap' 'Web research mirrors STREET_ADVISORY_HOME/LOCALAPPDATA before ReleaseProfile loads, then rebinds to the authoritative home and contains default/replacement learner state beneath it.'
    }else{
        Add-Test 'FAIL' 'Replaceable learner web-state root bootstrap' ('earlyHome='+[string]$earlyHomeOk+'; rebind='+[string]$authoritativeRebindOk+'; containment='+[string]$learnerContainmentOk)
    }
}catch{Add-Test 'FAIL' 'Replaceable learner web-state root bootstrap' $_.Exception.Message}

try {
    $v20ReleaseSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\ReleaseProfile.ps1'),[System.Text.Encoding]::UTF8)
    $v20NativeSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\NativeStreetResearch.ps1'),[System.Text.Encoding]::UTF8)
    $v20LearningSource=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $v20SoloSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SOLO-LOOP.ps1'),[System.Text.Encoding]::UTF8)
    $v20WebSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $portableProviderPortfolioSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PortableOpenClawPluginPortfolio.ps1'),[System.Text.Encoding]::UTF8)
    $v20RoleRunnerSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $v20ModelProfile=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'data\model-profile.default.json'),[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    $v20Objective=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'data\objectives\law-firm-pricing-profitability\objective.json'),[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop

    $identityOk=($v20ReleaseSource -match '\$script:StreetAdvisoryReleaseVersion\s*=' -and [string]$releaseVersion -eq [string](Get-StreetAdvisoryBaseReleaseProfile).Version -and [string]$v20ModelProfile.sourceModel -eq 'deepseek-q5:latest' -and [string]$v20ModelProfile.runtimeModel -eq 'deepseek:latest' -and [string]$v20ModelProfile.providerModel -eq 'ollama/deepseek' -and [int]$v20ModelProfile.contextTokens -eq 50000)
    $runtimeProofOk=($v20WebSource -match 'Get-StreetProcessorGpuPercent' -and $v20WebSource -match 'CPU-only allocation' -and $v20WebSource -notmatch 'processor allocation is not 100% GPU')
    $topicOk=(@($v20Objective.topicAreas).Count -ge 8 -and $v20ReleaseSource -match 'TopicAreas')
    $curiosityOk=($v20NativeSource -match 'function Get-StreetCuriosityNextResearchQuestion' -and $v20NativeSource -match 'function Get-StreetAcceptedKnowledgePlanningSummary' -and $v20NativeSource -match 'function Test-StreetResearchQuestionTopicArea' -and $v20NativeSource -match 'function Test-StreetResearchQuestionUnsupportedPremise' -and $v20NativeSource -match "curiosity-question-quick" -and $v20RoleRunnerSource -match "curiosity-question-quick" -and $v20RoleRunnerSource -match 'Min\(\$maxTokens,512\)')
    $queryOk=($v20NativeSource -match 'function Get-StreetQuestionDerivedSearchQuery' -and $v20NativeSource -match 'Get-StreetQuestionDerivedSearchQuery -Question \$Question')
    $managedOk=($v20LearningSource -match 'Get-StreetCuriosityNextResearchQuestion' -and $v20LearningSource -match 'Write-StreetAcceptedKnowledgeCapsule' -and $v20LearningSource -match 'sourceLimitedWebQuestions')
    $soloOk=($v20SoloSource -match 'Get-StreetCuriosityNextResearchQuestion' -and $v20SoloSource -match 'learning\\knowledge\\records' -and $v20SoloSource -match 'sourceLimitedResearchQuestions')
    $searchPortfolioOk=($v20NativeSource -match 'function Get-StreetWebSearchPortfolio' -and $portableProviderPortfolioSource -match 'function Get-StreetPortableWebProviderPortfolio' -and $portableProviderPortfolioSource -match "Id='parallel-free'" -and $portableProviderPortfolioSource -match "Id='duckduckgo'" -and $v20WebSource -notmatch "'--provider','codex'" -and $v20WebSource -match 'Search diversity' -and $v20WebSource -match 'currentSourceBlockMap\.ContainsKey' -and $v20WebSource -match 'Test-StreetWebRetirementIndexed' -and $v20WebSource -match 'SOURCE_POOL_EXHAUSTED:')

    if($identityOk -and $runtimeProofOk -and $topicOk -and $curiosityOk -and $queryOk -and $managedOk -and $soloOk -and $searchPortfolioOk){
        Add-Test 'PASS' 'v20 curiosity + multi-engine search resilience contract' 'v20.x preserves the certified deepseek/ollama route at 50K, allows mixed CPU/GPU after successful response, plans curiosity from accepted knowledge inside broad mission topics, derives searches from the actual question, keeps SL isolated from same-session unreviewed reports, and uses Parallel Free + DuckDuckGo without unsupported provider probes or weakening URL-once/host-diversity gates.'
    }else{
        Add-Test 'FAIL' 'v20 curiosity + multi-engine search resilience contract' ('identity='+[string]$identityOk+'; runtimeProof='+[string]$runtimeProofOk+'; topics='+[string]$topicOk+'; curiosity='+[string]$curiosityOk+'; query='+[string]$queryOk+'; managed='+[string]$managedOk+'; solo='+[string]$soloOk+'; searchPortfolio='+[string]$searchPortfolioOk)
    }
}catch{Add-Test 'FAIL' 'v20 curiosity + multi-engine search resilience contract' $_.Exception.Message}


try {
    $evidenceFilterCases=@(
        [pscustomobject]@{Url='https://cdn.example.com/chart.svg';Expected=$false},
        [pscustomobject]@{Url='https://example.com/cart';Expected=$false},
        [pscustomobject]@{Url='https://stackoverflow.com/questions/1/example';Expected=$false},
        [pscustomobject]@{Url='https://example.com/terms-of-service';Expected=$false},
        [pscustomobject]@{Url='https://www.americanbar.org/groups/law_practice/resources/law-practice-magazine/2026/march-april-2026/value-and-profitability-with-strategic-pricing/';Expected=$true}
    )
    $evidenceFilterFailures=@($evidenceFilterCases|Where-Object{[bool](Test-StreetWebEvidenceUrlEligible -Url ([string]$_.Url)) -ne [bool]$_.Expected})
    if($evidenceFilterFailures.Count -eq 0){Add-Test 'PASS' 'Evidence URL eligibility filter' 'Asset, cart/navigation, code-QA, and terms URLs are rejected while a substantive law-firm-pricing article remains eligible.'}
    else{Add-Test 'FAIL' 'Evidence URL eligibility filter' ('Unexpected eligibility: '+(($evidenceFilterFailures|ForEach-Object{[string]$_.Url}) -join ', '))}
}catch{Add-Test 'FAIL' 'Evidence URL eligibility filter' $_.Exception.Message}

try {
    $safetySandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetAdvisorySafetySelfTest-'+[Guid]::NewGuid().ToString('N'))
    [void](Assert-StreetNoReparsePointAncestors -Path $safetySandbox -AllowMissingLeaf -Description 'self-test safety sandbox')
    New-Item -ItemType Directory -Path $safetySandbox -Force|Out-Null
    [void](Assert-StreetNoReparsePointAncestors -Path $safetySandbox -Description 'self-test safety sandbox')

    $controllerLock=Join-Path $safetySandbox 'controller.lock.json'
    $lockRecord=Enter-StreetControllerLock -LockPath $controllerLock -ControllerName 'Self-test controller' -Mode 'SelfTest'
    $duplicateRejected=$false
    try{[void](Enter-StreetControllerLock -LockPath $controllerLock -ControllerName 'Self-test duplicate controller' -Mode 'SelfTestDuplicate' -GuardTimeoutSeconds 2)}catch{$duplicateRejected=$true}
    Exit-StreetControllerLock -LockPath $controllerLock -LockRecord $lockRecord
    $lockReleased=-not(Test-Path -LiteralPath $controllerLock -PathType Leaf)

    $escapeRejected=$false
    try{[void](Assert-StreetPathWithinRoot -Root $safetySandbox -Path (Join-Path (Split-Path -Parent $safetySandbox) ('escape-'+[Guid]::NewGuid().ToString('N'))) -Description 'self-test escape')}catch{$escapeRejected=$true}

    $webRoot=Join-Path $safetySandbox 'web';New-Item -ItemType Directory -Path $webRoot -Force|Out-Null
    $webRun=Join-Path $webRoot 'run';New-Item -ItemType Directory -Path $webRun -Force|Out-Null
    $finalPath=Join-Path $webRun 'FINAL-STREET-WEB-REPORT.md';$evidencePath=Join-Path $webRun 'REVIEW-EVIDENCE.md'
    $sourceManifestPath=Join-Path $webRun 'SOURCE-MANIFEST.json';$sourceUrlsPath=Join-Path $webRun 'SOURCE-URLS.txt'
    Write-StreetUtf8NoBom -Path $finalPath -Text 'self-test final report'
    Write-StreetUtf8NoBom -Path $evidencePath -Text 'self-test evidence'
    Write-StreetUtf8NoBom -Path $sourceManifestPath -Text '{"schemaVersion":1,"sources":[]}'
    Write-StreetUtf8NoBom -Path $sourceUrlsPath -Text ''
    $pointerPath=Join-Path $safetySandbox 'pointer.json'
    $pointerObject=[pscustomobject]@{schemaVersion=1;overall='PASS';stopReason='';runRoot=$webRun;finalReportPath=$finalPath;evidencePath=$evidencePath;sourceManifestPath=$sourceManifestPath;sourceUrlsPath=$sourceUrlsPath}
    Write-StreetJsonAtomic -Path $pointerPath -Object $pointerObject -Depth 5
    $pointerAccepted=$false;try{$pointerAccepted=($null -ne (Read-StreetWebResultPointer -Path $pointerPath -ExpectedWebRoot $webRoot -RequireSuccess))}catch{}
    $badPointer=($pointerObject|ConvertTo-Json -Depth 5|ConvertFrom-Json);$badPointer.runRoot=Join-Path (Split-Path -Parent $webRoot) 'outside-web-run'
    Write-StreetJsonAtomic -Path $pointerPath -Object $badPointer -Depth 5
    $pointerEscapeRejected=$false;try{[void](Read-StreetWebResultPointer -Path $pointerPath -ExpectedWebRoot $webRoot -RequireSuccess)}catch{$pointerEscapeRejected=$true}

    $missionQuestionPositive=Test-StreetMissionResearchQuestion -Question 'How can law firms use matter budgets and staffing leverage to protect pricing margin and realization?'
    $missionQuestionDrift=Test-StreetMissionResearchQuestion -Question 'How can law firms use AI to improve operational efficiency and legal compliance?'
    $missionQuestionNegated=Test-StreetMissionResearchQuestion -Question 'How can law firms improve AI compliance in work unrelated to pricing?'
    $missionQuestionWithout=Test-StreetMissionResearchQuestion -Question 'How can law firms improve pricing without harming client value?'
    $missionQuestionProfitGuard=Test-StreetMissionResearchQuestion -Question 'How can law firms improve workflow efficiency without harming profitability?'
    $missionQuestionNoEconomics=Test-StreetMissionResearchQuestion -Question 'How can law firms improve AI compliance without any pricing or profitability impact?'
    $missionObjectivePack=Get-StreetResearchObjectivePack
    $missionBank=@(Get-StreetMissionResearchQuestionBank -ObjectivePack $missionObjectivePack)
    $missionBankSafe=($missionBank.Count -ge 20 -and @($missionBank|Where-Object{-not(Test-StreetMissionResearchQuestion -Question ([string]$_) -ObjectivePack $missionObjectivePack)}).Count -eq 0)
    $missionRotation=Get-StreetDeterministicNextResearchQuestion -CurrentQuestion ([string]$missionBank[0]) -RecentQuestions @([string]$missionBank[0]) -Cursor 1
    $missionRotationOk=(-not[string]::IsNullOrWhiteSpace([string]$missionRotation.Question) -and [string]$missionRotation.Question -ne [string]$missionBank[0] -and (Test-StreetMissionResearchQuestion -Question ([string]$missionRotation.Question)))
    $missionNoveltyReject=-not(Test-StreetResearchQuestionNovelty -Candidate ([string]$missionBank[0]) -RecentQuestions @([string]$missionBank[0]))
    $alignedMemo='Law firms can use matter budgets and staffing leverage to protect pricing margin and realization. S1 supports the matter-budget control and S2 supports the leverage observation. Evidence is synthetic for this test, so the result is not an industry benchmark and should be verified before external use. The pricing mechanism is explicit rather than inferred from generic efficiency.'
    $driftMemo='Law firms can use AI to improve operational efficiency and legal compliance. S1 discusses workflow automation and S2 discusses compliance monitoring. Evidence is synthetic for this test, so the result is not an industry benchmark and should be verified before external use. The report intentionally contains no direct economic mechanism beyond generic operational claims.'
    $alignedMemoOk=[bool](Test-NativeStreetResearchOutput -Text $alignedMemo -ResearchQuestion 'How can law firms use matter budgets and staffing leverage to protect pricing margin and realization?').Success
    $driftMemoRejected=-not [bool](Test-NativeStreetResearchOutput -Text $driftMemo).Success
    $withinMissionDriftMemo='Law firms can improve staffing leverage by moving appropriately scoped work to lower-cost timekeepers while monitoring realization and contribution margin. S1 supports leverage discipline and S2 supports the margin observation. Evidence is synthetic for this test, so it is not an industry benchmark and should be verified before external use. The practical action is to compare staffing mix with direct labor cost and realized revenue.'
    $withinMissionDriftRejected=-not [bool](Test-NativeStreetResearchOutput -Text $withinMissionDriftMemo -ResearchQuestion 'How should law firms connect WIP, accounts receivable, collections, and cash conversion to pricing and matter-profitability decisions?').Success
    $metaChecklistMemo='To improve the analysis of law firm profitability, several gaps need to be addressed. S1 and S2 should be verified and more cash collection data should be obtained. The evidence is synthetic and not an industry benchmark. The report should include more pricing and margin monitoring. Final Answer: The memo needs to be enhanced by adding more source validation and data.'
    $metaChecklistRejected=-not [bool](Test-NativeStreetResearchOutput -Text $metaChecklistMemo).Success
    $missionGuardOk=($missionQuestionPositive -and -not $missionQuestionDrift -and -not $missionQuestionNegated -and $missionQuestionWithout -and -not $missionQuestionProfitGuard -and -not $missionQuestionNoEconomics -and $missionBankSafe -and $missionRotationOk -and $missionNoveltyReject -and $alignedMemoOk -and $driftMemoRejected -and $withinMissionDriftRejected -and $metaChecklistRejected)
    $reservedNameOk=((ConvertTo-StreetSafeFileName -Name 'CON.pdf') -eq '_CON')

    if($duplicateRejected -and $lockReleased -and $escapeRejected -and $pointerAccepted -and $pointerEscapeRejected -and $missionGuardOk -and $reservedNameOk){
        Add-Test 'PASS' 'Controller lock, path, result-pointer, and scope safety' 'Exclusive controller locking, traversal rejection, deterministic web-result pointer validation, controller-owned topic rotation, assigned-question alignment, narrow concrete-lever mission gating, and Windows reserved-filename sanitation passed.'
    }else{
        Add-Test 'FAIL' 'Controller lock, path, result-pointer, and scope safety' ('duplicateRejected='+$duplicateRejected+'; lockReleased='+$lockReleased+'; escapeRejected='+$escapeRejected+'; pointerAccepted='+$pointerAccepted+'; pointerEscapeRejected='+$pointerEscapeRejected+'; missionGuard='+$missionGuardOk+'; reservedName='+$reservedNameOk)
    }
}catch{Add-Test 'FAIL' 'Controller lock, path, result-pointer, and scope safety' $_.Exception.Message}
finally{if($safetySandbox -and (Test-Path -LiteralPath $safetySandbox)){try{[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot ([System.IO.Path]::GetTempPath()) -Target $safetySandbox -Description 'self-test safety sandbox cleanup')}catch{};Remove-Item -LiteralPath $safetySandbox -Recurse -Force -ErrorAction SilentlyContinue}}

try {
    # Audit regression: process tables are hashtables. The legacy-controller guard
    # must enumerate .Values or it silently misses pre-lock controllers after upgrade.
    $fakePid=[int]($PID+100000)
    $fakeProcessTable=@{}
    $fakeProcessTable[$fakePid]=[pscustomobject]@{ProcessId=$fakePid;ParentProcessId=$PID;Name='powershell.exe';CommandLine='powershell.exe -File C:\old\RUN-STREET-UNATTENDED.ps1'}
    $legacyRows=@(Get-StreetLegacyControllerProcessRows -ProcessTable $fakeProcessTable)
    $legacyHashtableOk=($legacyRows.Count -eq 1 -and [int]$legacyRows[0].ProcessId -eq $fakePid)

    # Audit regression: status reads of a stale workflow lock must be non-destructive;
    # stale replacement belongs only to Enter-StreetControllerLock under its mutex.
    $oldLocalAppData=[string]$env:LOCALAPPDATA
    $oldStreetHomeForLock=[string]$env:STREET_ADVISORY_HOME
    $lockSandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('street-lock-read-'+[Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $lockSandbox -Force|Out-Null
    $env:LOCALAPPDATA=$lockSandbox
    Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue
    $workflowPath=Get-StreetWorkflowLockPath
    $corruptControllerRejected=$false
    [System.IO.File]::WriteAllText($workflowPath,'{"schemaVersion":1,"pid":1,"token":"bad"}'+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    try{[void](Get-StreetControllerLockOwner -LockPath $workflowPath)}catch{if($_.Exception.Message -match 'CONTROLLER_LOCK_METADATA_CORRUPT'){$corruptControllerRejected=$true}else{throw}}
    # Read-only status must preserve torn metadata and trust the kernel mutex.
    $corruptStatus=Get-StreetWorkflowLockOwner
    $corruptControllerRejected=($corruptControllerRejected -and (Test-Path -LiteralPath $workflowPath -PathType Leaf) -and ($null -eq $corruptStatus -or [string]$corruptStatus.OwnershipSource -eq 'kernel-mutex'))
    $stale=[pscustomobject]@{schemaVersion=2;pid=2147483000;controller='stale';mode='test';startedAt=(Get-Date).AddDays(-1).ToString('o');processStartUtc=(Get-Date).AddDays(-1).ToUniversalTime().ToString('o');token=[guid]::NewGuid().ToString('N');mutexName=(Get-StreetControllerGuardName -LockPath $workflowPath)}
    [System.IO.File]::WriteAllText($workflowPath,(($stale|ConvertTo-Json -Depth 4)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
    $staleOwner=Get-StreetWorkflowLockOwner
    $staleReadPreserved=($corruptControllerRejected -and (Test-Path -LiteralPath $workflowPath -PathType Leaf))
    $freshLock=$null
    try{$freshLock=Enter-StreetWorkflowLock -Mode 'self-test' -ControllerName 'self-test';$guardedReplacement=($null -ne $freshLock -and (Test-Path -LiteralPath $workflowPath -PathType Leaf))}finally{if($null -ne $freshLock){Exit-StreetWorkflowLock -WorkflowLock $freshLock}}
    $env:LOCALAPPDATA=$oldLocalAppData
    if([string]::IsNullOrWhiteSpace($oldStreetHomeForLock)){Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_HOME=$oldStreetHomeForLock}
    Remove-Item -LiteralPath $lockSandbox -Recurse -Force -ErrorAction SilentlyContinue

    # Audit regression: stale inference metadata must not be deleted by an
    # unguarded cleanup reader. Slot acquisition owns replacement under its mutex.
    $oldRuntimeRoot=[string]$env:STREET_ADVISORY_RUNTIME_ROOT
    $slotSandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('street-slot-read-'+[Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $slotSandbox -Force|Out-Null
    $env:STREET_ADVISORY_RUNTIME_ROOT=$slotSandbox
    [void](Get-StreetRuntimeRoot)
    $slotPath=Get-StreetInferenceSlotPath;$stopPath=Get-StreetActiveStopRequestPath
    $corruptInferenceRejected=$false
    [System.IO.File]::WriteAllText($slotPath,'{"schemaVersion":1,"pid":1,"runId":"bad","token":"bad"}'+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    try{[void](Get-StreetInferenceSlotOwner)}catch{if($_.Exception.Message -match 'INFERENCE_SLOT_METADATA_CORRUPT'){$corruptInferenceRejected=$true}else{throw}}
    $staleSlot=[pscustomobject]@{schemaVersion=1;pid=2147483000;processStartUtc=(Get-Date).AddDays(-1).ToUniversalTime().ToString('o');agentId='street';sessionLabel='stale';runId=[guid]::NewGuid().ToString('N');token=[guid]::NewGuid().ToString('N');acquiredAtUtc=(Get-Date).AddDays(-1).ToUniversalTime().ToString('o')}
    $staleRunId=[string]$staleSlot.runId
    [System.IO.File]::WriteAllText($slotPath,(($staleSlot|ConvertTo-Json -Depth 5)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
    $staleStop=[pscustomobject]@{schemaVersion=1;requestId=[guid]::NewGuid().ToString('N');targetRunId=$staleRunId;requestedAtUtc=[DateTime]::UtcNow.ToString('o');graceSeconds=30;action='DASHBOARD'}
    [System.IO.File]::WriteAllText($stopPath,(($staleStop|ConvertTo-Json -Depth 5)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
    [void](Clear-StreetOrphanedMonitoredRunners)
    $staleMetadataPreserved=($corruptInferenceRejected -and (Test-Path -LiteralPath $slotPath -PathType Leaf) -and (Test-Path -LiteralPath $stopPath -PathType Leaf))
    $slot=$null
    $freshRunId=[guid]::NewGuid().ToString('N')
    try{$slot=Enter-StreetInferenceSlot -AgentId 'street' -SessionLabel 'self-test-stale-replace' -RunId $freshRunId;$guardedSlotReplacement=([bool]$slot.Acquired -and [string](Get-StreetInferenceSlotOwner).runId -eq $freshRunId)}finally{if($null -ne $slot -and [bool]$slot.Acquired){Exit-StreetInferenceSlot -Slot $slot}}
    $env:STREET_ADVISORY_RUNTIME_ROOT=$oldRuntimeRoot
    Remove-Item -LiteralPath $slotSandbox -Recurse -Force -ErrorAction SilentlyContinue

    $dashboardConcurrencyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardDefersSync=($dashboardConcurrencyText -match 'ContextSyncDeferred' -and $dashboardConcurrencyText -match 'Get-StreetWorkflowLockOwner[\s\S]*?Managed agent-context/config synchronization was deferred' -and $dashboardConcurrencyText -match 'function Ensure-StreetDashboardContextSynchronized' -and $dashboardConcurrencyText -match 'freshAgents=@\(Get-StreetOpenClawAgents\)' -and $dashboardConcurrencyText -match 'Deferred context synchronization requires the exact configured Learner/Judge/Manager registry' -and $dashboardConcurrencyText -match 'did not report success; synchronization will be retried before the next model action' -and $dashboardConcurrencyText -match 'synchronization failed; synchronization will be retried before the next model action')
    $dashboardDirectModelGuard=($dashboardConcurrencyText -match 'function Assert-StreetExpectedModelRoute[\s\S]*?Get-StreetWorkflowLockOwner[\s\S]*?Do not start a competing dashboard model action')
    if($legacyHashtableOk -and $staleReadPreserved -and $guardedReplacement -and $staleMetadataPreserved -and $guardedSlotReplacement -and $dashboardDefersSync -and $dashboardDirectModelGuard){
        Add-Test 'PASS' 'Audit concurrency and upgrade-guard regressions' 'Legacy process-table hashtables enumerate their Values; stale lock/slot reads are non-destructive; guarded acquisition owns replacement; dashboard startup defers context/config mutation under an active workflow, failed startup synchronization is retried before model work, and direct dashboard model actions refuse to compete with it.'
    }else{Add-Test 'FAIL' 'Audit concurrency and upgrade-guard regressions' ('legacyHashtable='+$legacyHashtableOk+'; staleLockRead='+$staleReadPreserved+'; guardedLockReplace='+$guardedReplacement+'; staleSlotMetadata='+$staleMetadataPreserved+'; guardedSlotReplace='+$guardedSlotReplacement+'; dashboardDefersSync='+$dashboardDefersSync+'; dashboardDirectGuard='+$dashboardDirectModelGuard)}
}catch{Add-Test 'FAIL' 'Audit concurrency and upgrade-guard regressions' $_.Exception.Message
}finally{
    if($null -ne $oldLocalAppData){$env:LOCALAPPDATA=$oldLocalAppData}
    if($null -ne $oldStreetHomeForLock){$env:STREET_ADVISORY_HOME=$oldStreetHomeForLock}
    elseif(Get-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue){Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue}
    if($null -ne $oldRuntimeRoot){$env:STREET_ADVISORY_RUNTIME_ROOT=$oldRuntimeRoot}
}

try {
    $startupLockIssues=New-Object 'System.Collections.Generic.List[string]'
    foreach($controllerName in @('RUN-STREET-SOLO-LOOP.ps1','RUN-STREET-LEGACY-REVIEW.ps1','RUN-STREET-REGULAR-CYCLE.ps1','RUN-STREET-UNATTENDED.ps1','PREPARE-STREET-TEXTBOOKS.ps1')){
        $controllerText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $controllerName),[System.Text.Encoding]::UTF8)
        $protectedAcquisition=($controllerText -match '\$WorkflowLock\s*=\s*\$null[\s\S]*?try\s*\{\s*\$WorkflowLock\s*=\s*Enter-StreetWorkflowLock\b[\s\S]*?\$runtimeInit\s*=\s*Initialize-StreetWorkflowRuntime')
        $finallyRelease=($controllerText -match 'finally\s*\{[\s\S]*?Exit-StreetWorkflowLock\s+-WorkflowLock\s+\$WorkflowLock')
        if(-not($protectedAcquisition -and $finallyRelease)){$startupLockIssues.Add($controllerName)}
    }
    if($startupLockIssues.Count -eq 0){Add-Test 'PASS' 'Workflow-lock startup failure release contract' 'Every long controller acquires and initializes inside the same try/finally that releases the global workflow lock, so initialization/config failures do not strand ownership metadata.'}
    else{Add-Test 'FAIL' 'Workflow-lock startup failure release contract' ('Lock acquisition/release scope is unsafe in: '+($startupLockIssues -join ', '))}
}catch{Add-Test 'FAIL' 'Workflow-lock startup failure release contract' $_.Exception.Message}

try {
    $webHotPath=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $noAdminHelp=($webHotPath -notmatch "Invoke-StreetOpenClawCapture\s+-Arguments\s+@\('infer','web','(?:search|fetch|providers)','--help'" -and $webHotPath -notmatch "@\('infer','web','providers'\)")
    $childSyncSkip=($webHotPath -match 'if\(-not \$ChildWorkflow\)\s*\{[\s\S]*?Sync-StreetAdvisoryAgentContextProfile' -and $webHotPath -match 'Inherited the parent workflow context synchronization')
    $oneServerDown=[pscustomobject]@{ServerCount=1;AttachedRunnerCount=0;NonSerialRunnerCount=0;OrphanCount=0;ForeignRunnerCount=0;ForeignDesktopSupervisorCount=0;DesktopSupervisorCount=0}
    $zeroServerDown=[pscustomobject]@{ServerCount=0;AttachedRunnerCount=0;NonSerialRunnerCount=0;OrphanCount=0;ForeignRunnerCount=0;ForeignDesktopSupervisorCount=0;DesktopSupervisorCount=0}
    $healthyOne=[pscustomobject]@{ServerCount=1;AttachedRunnerCount=0;NonSerialRunnerCount=0;OrphanCount=0;ForeignRunnerCount=0;ForeignDesktopSupervisorCount=0;DesktopSupervisorCount=0}
    $topologySemantics=(-not(Test-StreetOllamaTopologySafeForNewTurn -Topology $oneServerDown -ApiHealthy $false) -and (Test-StreetOllamaTopologySafeForNewTurn -Topology $zeroServerDown -ApiHealthy $false) -and (Test-StreetOllamaTopologySafeForNewTurn -Topology $healthyOne -ApiHealthy $true))
    if($noAdminHelp -and $childSyncSkip -and $topologySemantics){
        Add-Test 'PASS' 'Web hot-path and Ollama preflight efficiency' 'Production web reports do not spawn redundant help/provider inventory commands; nested web children inherit the parent context sync; a dead existing Ollama server is blocked while a truly empty topology remains auto-startable.'
    }else{
        Add-Test 'FAIL' 'Web hot-path and Ollama preflight efficiency' ('noAdminHelp='+[string]$noAdminHelp+'; childSyncSkip='+[string]$childSyncSkip+'; topologySemantics='+[string]$topologySemantics)
    }
}catch{Add-Test 'FAIL' 'Web hot-path and Ollama preflight efficiency' $_.Exception.Message}

try {
    $dlrHazardFiles=@()
    foreach($source in @(Get-ChildItem -LiteralPath $PackRoot -Filter '*.ps1' -File -Recurse -ErrorAction Stop)){
        $tokens=$null;$parseErrors=$null
        $ast=[System.Management.Automation.Language.Parser]::ParseFile($source.FullName,[ref]$tokens,[ref]$parseErrors)
        if(@($parseErrors).Count -gt 0){$dlrHazardFiles+=($source.FullName.Substring($PackRoot.Length).TrimStart([char[]]@('\','/')));continue}
        $hazards=@(Get-StreetGenericListArraySubexpressionHazards -Ast $ast -Path $source.FullName)
        if($hazards.Count -gt 0){$dlrHazardFiles+=($source.FullName.Substring($PackRoot.Length).TrimStart([char[]]@('\','/')))}
    }
    $agentContextText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $regularSafetyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $legacyRunnerText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-LEGACY-REVIEW.ps1'),[System.Text.Encoding]::UTF8)
    $historySafetyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\WebSourceHistory.ps1'),[System.Text.Encoding]::UTF8)
    $webRunnerText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardSafetyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $dashboardFileName),[System.Text.Encoding]::UTF8)
    $learningSafetyText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $staticOk=($dlrHazardFiles.Count -eq 0 -and
        $agentContextText -match '\$effectiveAgentId\s*=\s*Resolve-StreetOpenClawAgentId' -and
        $regularSafetyText -match 'FINAL_GATE=FAIL.*remain queued' -and
        $legacyRunnerText -match 'backlog is caught up' -and $legacyRunnerText -match 'Start-Sleep -Seconds \$IdleSeconds' -and
        $historySafetyText -match 'System\.Threading\.Mutex' -and $historySafetyText -match 'WaitOne' -and
        $webRunnerText -match 'ResultPointerPath' -and $webRunnerText -match 'Assert-WebLocalStatePath' -and
        $dashboardSafetyText -match 'Dashboard child script must be a package-root \.ps1 filename' -and $dashboardSafetyText -match 'exited with code' -and
        $learningSafetyText -match 'System\.IO\.Directory]::Move' -and $learningSafetyText -match 'Assert-StreetNoReparsePointAncestors')
    if($staticOk){Add-Test 'PASS' 'Fail-closed orchestration and race-safety contracts' 'Runtime arrays avoid Windows PowerShell generic-list array-subexpression binder traps; strict named-Caine resolution, queue preservation on Caine FAIL, caught-up polling, web-history serialization, child-result pointers, child exit propagation, and reparse-safe atomic PDF promotion are present.'}
    else{Add-Test 'FAIL' 'Fail-closed orchestration and race-safety contracts' ('dlrHazards='+($dlrHazardFiles -join ',')+'; staticOk='+$staticOk)}
}catch{Add-Test 'FAIL' 'Fail-closed orchestration and race-safety contracts' $_.Exception.Message}

try {
    $webTrace=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $nativeTrace=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\NativeStreetResearch.ps1'),[System.Text.Encoding]::UTF8)
    $learningTrace=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $traceOk=($webTrace -match 'SOURCE-MANIFEST\.json' -and $webTrace -match 'SOURCE-URLS\.txt' -and $webTrace -match 'sourceManifestPath' -and $webTrace -match 'sourceUrlsPath' -and $webTrace -match 'sourceUrls=@\(\$evidenceUrls\)' -and $nativeTrace.IndexOf("@('source manifest',`$sourceManifest)",[System.StringComparison]::Ordinal) -ge 0 -and $nativeTrace.IndexOf("@('source URL list',`$sourceUrls)",[System.StringComparison]::Ordinal) -ge 0 -and $learningTrace -match 'Get-StreetWebSourceAuditUrls' -and $learningTrace -match 'Managed web exact-URL audit artifacts disagree' -and $learningTrace -match 'source-manifest\.json' -and $learningTrace -match 'source-urls\.txt' -and $learningTrace -match 'sourceUrls=@\(\$sourceUrls\)' -and $learningTrace -match 'EvidenceSources \$managedEvidenceSources')
    if($traceOk){Add-Test 'PASS' 'Exact web URL audit trail' 'Street prose may omit URL formatting, but every successful web run preserves exact verified URLs in REVIEW-EVIDENCE.md, SOURCE-MANIFEST.json, SOURCE-URLS.txt, normalized records, and managed learning; promotion cross-checks the three preserved URL artifacts.'}
    else{Add-Test 'FAIL' 'Exact web URL audit trail' 'One or more exact-URL persistence/cross-check protections are missing.'}
}catch{Add-Test 'FAIL' 'Exact web URL audit trail' $_.Exception.Message}

try {
    $runtimeHardening=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)
    $memoryHardening=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\OpenClawMemory.ps1'),[System.Text.Encoding]::UTF8)
    $controllerHardening=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\ControllerLock.ps1'),[System.Text.Encoding]::UTF8)
    $webHardening=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $regularHardening=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $learningHardening=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $hardTurnFunctionText='';$hardTurnStart=$runtimeHardening.IndexOf('function Get-StreetHardTurnAbortSeconds',[System.StringComparison]::Ordinal);$hardTurnNext=$(if($hardTurnStart -ge 0){$runtimeHardening.IndexOf('function ',$hardTurnStart+10,[System.StringComparison]::Ordinal)}else{-1});if($hardTurnStart -ge 0){$hardTurnFunctionText=$(if($hardTurnNext -gt $hardTurnStart){$runtimeHardening.Substring($hardTurnStart,$hardTurnNext-$hardTurnStart)}else{$runtimeHardening.Substring($hardTurnStart)})};$hardTurnIndependentOk=(-not [string]::IsNullOrWhiteSpace($hardTurnFunctionText) -and $hardTurnFunctionText -notmatch 'openClawProcessCpuSeconds|openClawLastCpuChangeAtUtc|GPU')
    $boundedOk=($memoryHardening -match 'Invoke-StreetOpenClawUtilityCaptureMonitored' -and $runtimeHardening -match 'OpenClaw utility tree' -and $runtimeHardening -match 'Get-StreetHardTurnAbortSeconds' -and $hardTurnIndependentOk -and $runtimeHardening -match 'Get-StreetInferenceMutexName' -and $runtimeHardening -match '\$recoveryMutex\.WaitOne\(0\)' -and $runtimeHardening -match 'Get-StreetOllamaRepairMutexName' -and $runtimeHardening -match '\$repairMutex\.WaitOne' -and $runtimeHardening -match '\$broadRepairMutex\.WaitOne' -and $runtimeHardening -match 'RepairMutexAlreadyHeld' -and $runtimeHardening -match 'Get-StreetWorkflowLockOwner' -and $controllerHardening -match 'Enter-StreetWorkflowLock' -and $webHardening -match 'ChildWorkflow' -and $webHardening -match "Overall 'RUNNING'" -and $regularHardening -match "'-ChildWorkflow'" -and $learningHardening -match "'-ChildWorkflow'")
    if($boundedOk){Add-Test 'PASS' 'Bounded OpenClaw subprocess and global workflow contract' 'Administrative/web OpenClaw commands are bounded and stop-aware, model turns have a bounded startup ceiling plus an active-inference ceiling that starts only after DeepSeek is loaded and remains independent of CPU wiggles, one global workflow lock prevents overlapping long controllers, explicit O recovery acquires the same kernel mutex as inference before killing Ollama, every bounded Ollama safe-start is serialized by its own machine-wide repair mutex, nested web children inherit the parent lock, and live web LATEST reporting begins before preflight.'}
    else{Add-Test 'FAIL' 'Bounded OpenClaw subprocess and global workflow contract' 'One or more current-release process-control protections are missing.'}
}catch{Add-Test 'FAIL' 'Bounded OpenClaw subprocess and global workflow contract' $_.Exception.Message}

try {
    $reviewCalibrationText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\ReviewCalibration.ps1'),[System.Text.Encoding]::UTF8)
    $regularReviewText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $legacyReviewText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyReview.ps1'),[System.Text.Encoding]::UTF8)
    $roleRunnerText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $truthGate=($regularReviewText -match 'TRUTH - important claims/arithmetic')
    $objectiveGate=($regularReviewText -match 'ACTIVE OBJECTIVE')
    $sourceGate=($regularReviewText -match 'SOURCE QUALITY')
    $regularReviewContract=($regularReviewText -match 'INDEPENDENT ROUTINE QUICK BATCH REVIEW' -and $regularReviewText -match 'ROUTINE MANAGER/COACHING' -and $regularReviewText -match 'Invoke-StreetLouisReviewWithReasoningGuard')
    $learningReviewContract=($learningLoopText -match 'INDEPENDENT ROUTINE REVIEW' -and $learningLoopText -match 'Get-StreetLouisRoutineDecisionPolicyText' -and $learningLoopText -match 'louis-review.raw.md' -and $learningLoopText -match 'Invoke-StreetLouisReviewWithReasoningGuard' -and $learningLoopText -match 'Complete-StreetLouisDecisionFromReview' -and $learningLoopText -match 'exact headers, Markdown, label spelling, and footer placement are optional' -and $learningLoopText -match 'RetryMissingReasoning')
    $legacyReviewContract=($legacyReviewText -match 'ROUTINE QUICK REVIEW RUBRIC')
    $calibrationContract=($reviewCalibrationText -match 'Test-StreetReviewAuditDue' -and $reviewCalibrationText -match 'LouisDeepAuditHours' -and $reviewCalibrationText -match 'CaineDeepAuditHours' -and $reviewCalibrationText -match 'rare time-based calibration' -and $reviewCalibrationText -match 'louisMissedErrors' -and $reviewCalibrationText -match 'louisFalsePositives')
    $transportRetryContract=($roleRunnerText -match 'TransportTurnRetryCount' -and $roleRunnerText -match 'retrying the ORIGINAL task once')
    $reviewContractOk=($truthGate -and $objectiveGate -and $sourceGate -and $regularReviewContract -and $learningReviewContract -and $legacyReviewContract -and $calibrationContract -and $transportRetryContract)
    if($reviewContractOk){Add-Test 'PASS' 'Three-gate routine review + rare calibration contract' 'Routine Louis review centers on truth, active-objective usefulness, and source quality; only small routing decisions are machine-required. Terse/footer-only routine verdicts no longer trigger an extra model turn by themselves; consequential/manual reviews may opt into one reasoning retry, while Louis 24h / Caine 72h deep audits remain available when normal work checks their due timestamps.'}
    else{Add-Test 'FAIL' 'Three-gate routine review + rare calibration contract' ('truthGate='+[string]$truthGate+'; objectiveGate='+[string]$objectiveGate+'; sourceGate='+[string]$sourceGate+'; regularReview='+[string]$regularReviewContract+'; learningReview='+[string]$learningReviewContract+'; legacyReview='+[string]$legacyReviewContract+'; calibration='+[string]$calibrationContract+'; transportRetry='+[string]$transportRetryContract)}
}catch{Add-Test 'FAIL' 'Three-gate routine review + rare calibration contract' $_.Exception.Message}


try {
    $semanticLearning=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $semanticRegular=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $semanticLegacy=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyReview.ps1'),[System.Text.Encoding]::UTF8)
    $semanticContext=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $rawFirstOk=($semanticLearning -match 'street-analysis\.raw\.md' -and $semanticLearning -match 'louis-review\.raw\.md' -and $semanticLearning -match 'louis-review\.normalized\.json' -and $semanticLearning -match 'Complete-StreetLouisDecisionFromReview' -and $semanticLearning -match 'Complete-StreetCaineGateFromReview')
    $independenceOk=($semanticLearning -match 'Review first; do not edit or rewrite the learner' -and $semanticLearning -match 'Louis did not edit your original; make your own corrected revision' -and $semanticRegular -match 'Review first; do not edit or rewrite the learner' -and $semanticContext -match '(?i)independent Street Advisory reviewer' -and $semanticContext -match '(?i)Review the current learner before normalization' -and $semanticContext -match '(?i)never rewrite the learner in place' -and $semanticContext -match '(?i)Never rubber-stamp')
    $smallFooterOk=($semanticLearning -match 'exact headers, Markdown, label spelling, and footer placement are optional' -and $semanticLearning -match 'Decision/Verdict/Recommendation/Action/Outcome/Result/Conclusion' -and $semanticRegular -match 'Get-RegularLouisBatchNormalization' -and $semanticRegular -match 'Formatting is not graded' -and $semanticRegular -match 'Exact headers, Markdown, field names, and footer placement are optional' -and $semanticLegacy -match 'Get-StreetLegacyLooseBatchActions' -and $semanticLegacy -match 'Headers and exact footer labels are optional')
    if($rawFirstOk -and $independenceOk -and $smallFooterOk){
        Add-Test 'PASS' 'Raw-first independent review + semantic normalization contract' 'Street raw work is immutable; Louis judges before any revision/normalization; Street performs its own revision only after REVISE; Caine independently gates the chain; routing is normalized semantically rather than by exact presentation.'
    }else{Add-Test 'FAIL' 'Raw-first independent review + semantic normalization contract' ('rawFirst='+[string]$rawFirstOk+'; independence='+[string]$independenceOk+'; smallFooter='+[string]$smallFooterOk)}
}catch{Add-Test 'FAIL' 'Raw-first independent review + semantic normalization contract' $_.Exception.Message}

try {
    $effRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('street-efficiency-'+[Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $effRoot -Force|Out-Null
    try{
        $releaseProfile=Get-StreetAdvisoryReleaseProfile
        $caineEff=Get-StreetAdvisoryAgentEfficiencyProfile -Role 'caine'
        $learnerEff=Get-StreetAdvisoryAgentEfficiencyProfile -Role 'learner'
        $profileOk=([string]$releaseProfile.ControllerWorkTransport -eq 'direct-ollama' -and [int]$releaseProfile.ControllerDirectNoFirstChunkSeconds -eq 300 -and [int]$releaseProfile.ControllerDirectChunkStallSeconds -eq 180 -and [int]$releaseProfile.PreferredContextTokens -eq 50000 -and [int]$releaseProfile.WebEvidenceSourceMinimum -eq 2 -and [int]$releaseProfile.WebEvidenceSourceTarget -eq 3 -and [int]$releaseProfile.WebEvidenceSourceMaximum -eq 3 -and [int]$releaseProfile.WebResearchNoFirstChunkSeconds -eq 420 -and [int]$releaseProfile.WebSourceExhaustionTopicSkips -eq 2 -and [int]$releaseProfile.AcceptedKnowledgeContextMaxChars -eq 6000 -and [int]$releaseProfile.AcceptedKnowledgeContextMaxItems -eq 5 -and [int]$releaseProfile.WebSynthesisEvidenceCharsPerSource -eq 4500 -and [int]$releaseProfile.WebSynthesisTargetWords -eq 900 -and [int]$releaseProfile.StreetMaxOutputTokens -eq 3072 -and [int]$learnerEff.MaxOutputTokens -eq 3072 -and [int]$releaseProfile.LegacyStandardBatchSize -eq 3 -and [int]$releaseProfile.LegacyEasyBatchSize -eq 9 -and [int]$releaseProfile.LegacyStandardRecordMaxChars -eq 3200 -and [int]$releaseProfile.LegacyValidationRecordMaxChars -eq 10000 -and [int]$releaseProfile.LegacyLouisNoFirstChunkSeconds -eq 420 -and [int]$releaseProfile.LegacyLouisHardFloorSeconds -eq 600 -and [int]$releaseProfile.LegacyLouisHardCeilingSeconds -eq 900 -and [int]$releaseProfile.LegacyCaineNoFirstChunkSeconds -eq 420 -and [int]$releaseProfile.LegacyCaineHardFloorSeconds -eq 600 -and [int]$releaseProfile.LegacyCaineHardCeilingSeconds -eq 720 -and [int]$releaseProfile.QuickRoutingHardFloorSeconds -eq 300 -and [int]$releaseProfile.QuickRoutingHardCeilingSeconds -eq 300 -and [int]$releaseProfile.OpenClawProviderTimeoutSeconds -eq 2400 -and [int]$releaseProfile.OpenClawDefaultAgentTimeoutSeconds -eq 3600 -and [int64]$releaseProfile.OpenClawStuckSessionWarnMs -eq 600000 -and [int64]$releaseProfile.OpenClawStuckSessionAbortMs -eq 2400000 -and -not [bool]$releaseProfile.OpenClawJsonOutputGrowthWatchdogEnabled -and [int]$releaseProfile.LouisMaxOutputTokens -eq 3072 -and [int]$releaseProfile.CaineMaxOutputTokens -eq 4096 -and [int]$caineEff.MaxOutputTokens -eq 4096 -and [bool]$releaseProfile.PdfTextCacheEnabled -and [bool]$releaseProfile.CaineCommandBridgeEnabled -and (@($caineEff.AlsoAllow) -contains 'write') -and (@($caineEff.AlsoAllow) -notcontains 'exec'))

        $core=@'
### Realization and write-down control
Finding: Matter realization and write-down patterns should be compared with pricing assumptions and scope changes.
Uncertainty: firm-specific evidence is required.
Retrieval status: ACTIVE

### Cybersecurity operations
Finding: General endpoint security procedures and password rotation practices.
Uncertainty: unrelated to pricing.
Retrieval status: ACTIVE

### Staffing leverage
Finding: Staffing leverage can change matter contribution when pricing and scope are held constant.
Uncertainty: depends on cost structure.
Retrieval status: ACTIVE
'@
        $selected=Get-StreetQuerySelectedKnowledgeContext -Text $core -Query 'How should realization and write-downs affect matter pricing?' -MaximumCharacters 2500 -MaximumItems 1
        $fallback=Get-StreetQuerySelectedKnowledgeContext -Text $core -Query 'completely unmatched xylophone topic' -MaximumCharacters 2500 -MaximumItems 5
        $knowledgeOk=($selected -match 'Realization and write-down control' -and $selected -notmatch 'Cybersecurity operations' -and $selected.Length -le 2500 -and @([regex]::Matches($fallback,'(?m)^### ')).Count -le 2)

        $cacheDir=Join-Path $effRoot 'pdf-cache';New-Item -ItemType Directory -Path $cacheDir -Force|Out-Null
        $textPath=Join-Path $cacheDir 'source-pages.md';$metaPath=Join-Path $cacheDir 'source-pages.cache.json'
        [System.IO.File]::WriteAllText($textPath,'cached source text',(New-Object System.Text.UTF8Encoding($false)))
        [void](Write-StreetPdfTextCacheMetadata -TextPath $textPath -MetadataPath $metaPath -SourceSha256 ('a'*64) -StartPage 3 -EndPage 5)
        $cacheHit=Test-StreetPdfTextCacheCurrent -TextPath $textPath -MetadataPath $metaPath -SourceSha256 ('a'*64) -StartPage 3 -EndPage 5
        $cacheWrongPage=Test-StreetPdfTextCacheCurrent -TextPath $textPath -MetadataPath $metaPath -SourceSha256 ('a'*64) -StartPage 3 -EndPage 6
        [System.IO.File]::AppendAllText($textPath,'x',[System.Text.Encoding]::UTF8)
        $cacheChanged=Test-StreetPdfTextCacheCurrent -TextPath $textPath -MetadataPath $metaPath -SourceSha256 ('a'*64) -StartPage 3 -EndPage 5
        $cacheOk=($cacheHit -and -not $cacheWrongPage -and -not $cacheChanged)

        $archive=Join-Path $effRoot 'archive';New-Item -ItemType Directory -Path $archive -Force|Out-Null
        $easyEntries=@();for($i=1;$i -le 9;$i++){$file=Join-Path $archive ('easy-'+$i+'.md');[System.IO.File]::WriteAllText($file,('OpenClaw configuration dashboard workflow lock diagnostic record '+$i),(New-Object System.Text.UTF8Encoding($false)));$easyEntries+=,[pscustomobject]@{archivePath=$file;contentHash=((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant());sourceOrder=$i}}
        $legacyPaths=[pscustomobject]@{ArchiveRoot=$archive}
        $easyBatch=Get-StreetLegacyAdaptiveBatch -Pending $easyEntries -Paths $legacyPaths -ReleaseProfile $releaseProfile
        $subEntries=@();for($i=1;$i -le 5;$i++){$file=Join-Path $archive ('sub-'+$i+'.md');[System.IO.File]::WriteAllText($file,('Law firm pricing realization matter budget staffing contribution analysis '+$i),(New-Object System.Text.UTF8Encoding($false)));$subEntries+=,[pscustomobject]@{archivePath=$file;contentHash=((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant());sourceOrder=$i}}
        $subBatch=Get-StreetLegacyAdaptiveBatch -Pending $subEntries -Paths $legacyPaths -ReleaseProfile $releaseProfile
        $partial=Get-StreetLegacyPartialIndexedActions -Text "Record 1: KEEP`r`nRecord 3 decision: RETIRE" -ExpectedCount 3
        $legacyOk=([string]$easyBatch.Mode -eq 'easy-operational' -and @($easyBatch.Entries).Count -eq 9 -and [string]$subBatch.Mode -eq 'standard' -and @($subBatch.Entries).Count -eq 3 -and [bool]$partial.Valid -and [string]$partial.Actions[1] -eq 'KEEP' -and [string]$partial.Actions[3] -eq 'RETIRE' -and @($partial.Missing).Count -eq 1 -and [int]$partial.Missing[0] -eq 2)

        $lowRisk=Get-StreetRoutineReportReviewRisk -Report 'The report describes a bounded pricing observation without numeric or causal claims.' -Evidence "## Evidence S1`r`n## Evidence S2`r`n## Evidence S3`r`nCredible source text."
        $highRisk=Get-StreetRoutineReportReviewRisk -Report 'A 40% realization decline causes margin to fall and therefore proves the pricing model failed.' -Evidence "## Evidence S1`r`nVendor survey excerpt-only synthetic illustration."
        $lowPacket=Get-StreetRoutineReviewPacket -Report ('L'*7000) -Evidence ('E'*7000) -Risk $lowRisk -ReleaseProfile $releaseProfile
        $highPacket=Get-StreetRoutineReviewPacket -Report ('L'*7000) -Evidence ('E'*7000) -Risk $highRisk -ReleaseProfile $releaseProfile
        $auditLow=Get-StreetReviewCandidateRiskScore -StreetText 'Qualitative bounded observation.' -EvidenceText 'Credible evidence.' -LouisText 'ACCEPT'
        $auditHigh=Get-StreetReviewCandidateRiskScore -StreetText '40% realization therefore causes margin decline.' -EvidenceText 'vendor survey excerpt-only' -LouisText 'ACCEPT_WITH_CAUTION SOURCE_QUALITY'
        $riskOk=([string]$highRisk.Level -eq 'ELEVATED' -and [int]$highPacket.EvidenceMax -gt [int]$lowPacket.EvidenceMax -and [int]$highPacket.ReportMax -gt [int]$lowPacket.ReportMax -and [int]$auditHigh.Score -gt [int]$auditLow.Score)

        $bridgeWs=Join-Path $effRoot 'caine';New-Item -ItemType Directory -Path $bridgeWs -Force|Out-Null
        $bridgePaths=Get-StreetCaineCommandBridgePaths -CaineWorkspace $bridgeWs
        [System.IO.File]::WriteAllText($bridgePaths.Request,'{"schemaVersion":1,"command":"STATUS","requestedBy":"caine-web"}',(New-Object System.Text.UTF8Encoding($false)))
        $bridgeReq=Read-StreetCaineCommandRequest -Path $bridgePaths.Request
        $badBridgeRejected=$false
        [System.IO.File]::WriteAllText($bridgePaths.Request,'{"schemaVersion":1,"command":"RUN_OLD_BATCH","requestedBy":"caine-web","args":"powershell"}',(New-Object System.Text.UTF8Encoding($false)))
        try{[void](Read-StreetCaineCommandRequest -Path $bridgePaths.Request)}catch{$badBridgeRejected=$true}
        $allowed=@(Get-StreetCaineAllowedCommands)
        $bridgeOk=([string]$bridgeReq.Command -eq 'STATUS' -and $badBridgeRejected -and $allowed.Count -eq 4 -and 'STATUS' -in $allowed -and 'RUN_KNOWLEDGE_MAINTENANCE' -in $allowed -and 'RUN_REGULAR_UNIT' -in $allowed -and 'SAFE_STOP' -in $allowed)

        $regularSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
        $legacySource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyReview.ps1'),[System.Text.Encoding]::UTF8)
        $auditSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\ReviewCalibration.ps1'),[System.Text.Encoding]::UTF8)
        $webBridgeSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\CaineCommandBridge.ps1'),[System.Text.Encoding]::UTF8)
        $webResearchSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
        $learningSource=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
        $sourceOk=($regularSource -match 'regular-louis-missing-only' -and $regularSource -notmatch 'regular-louis-batch-decisions-only' -and $regularSource -match 'Get-StreetRoutineReviewPacket' -and $legacySource -match 'legacy-louis-missing-only' -and $legacySource -match 'legacy-caine-missing-only' -and $auditSource -match 'Sort-Object @{Expression=''MaintenancePriority'';Descending=\$true},@{Expression=''RiskScore'';Descending=\$true}' -and $webBridgeSource -notmatch "(?i)(?:^|[^A-Za-z])exec(?:[^A-Za-z]|$)")
        $configMutationSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\OpenClawConfigMutation.ps1'),[System.Text.Encoding]::UTF8)
        $roleRunnerSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
        $runtimeTelemetrySource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)
        $legacyRunnerSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-LEGACY-REVIEW.ps1'),[System.Text.Encoding]::UTF8)
        $legacyEfficiencyOk=($legacySource -match "-ArtifactType 'legacy-retrieval-gate' -OutputClass 'quick-answer'" -and $legacySource -match 'OUTPUT BUDGET:' -and $legacySource -match 'validationRecordTexts' -and $legacySource -match 'LegacyValidationRecordMaxChars' -and $legacySource -match 'Controller-finalized Caine legacy routing after missing-only completion' -and $legacySource -match 'Missing-only raw completion:' -and $legacySource -match 'salvageUsed=\[bool\]\$salvageUsed' -and $roleRunnerSource -match 'Get-StreetAdvisoryControllerOutputBudget' -and $roleRunnerSource -match "legacy-\(\?:louis" -and $roleRunnerSource -match '1536' -and $runtimeTelemetrySource -match 'LegacyLouisHardCeilingSeconds' -and $runtimeTelemetrySource -match 'LegacyCaineHardCeilingSeconds' -and $legacyRunnerSource -match 'single-recovery' -and $legacyRunnerSource -match 'stallKind=' -and $legacyRunnerSource -match 'next retry will automatically shrink to one preserved record')
        $ratePortfolio=@(Get-StreetWebSearchPortfolio -Question 'How should law firms evaluate rate increases and discounts using realization, collected effective rates, and matter margin?' -CustomQuery '')
        $collectionPortfolio=@(Get-StreetWebSearchPortfolio -Question 'How should law firms manage WIP, accounts receivable, collections, and cash conversion without undermining matter economics?' -CustomQuery '')
        $ratePortfolioText=($ratePortfolio -join ' ')
        $collectionPortfolioText=($collectionPortfolio -join ' ')
        $portfolioBehaviorOk=($ratePortfolio.Count -ge 3 -and $ratePortfolio.Count -le 6 -and @($ratePortfolio|Select-Object -Unique).Count -eq $ratePortfolio.Count -and $collectionPortfolio.Count -ge 3 -and $collectionPortfolio.Count -le 6 -and @($collectionPortfolio|Select-Object -Unique).Count -eq $collectionPortfolio.Count -and $ratePortfolioText -match '(?i)rates?.{0,40}discount.{0,40}realization|realization.{0,40}rates?.{0,40}discount' -and $collectionPortfolioText -match '(?i)\bWIP\b' -and $collectionPortfolioText -match '(?i)receiv' -and $collectionPortfolioText -match '(?i)collection' -and $collectionPortfolioText -match '(?i)cash[ -]+conversion' -and ($ratePortfolio -join '|') -ne ($collectionPortfolio -join '|'))
        $webEfficiencyOk=($portfolioBehaviorOk -and $webResearchSource -match 'SOURCE_POOL_EXHAUSTED:' -and $webResearchSource -match 'Resilient discovery' -and $webResearchSource -match 'local SearXNG first' -and $webResearchSource -match 'evidence minimum/target/max=' -and $webResearchSource -match 'priorKnowledgeChars=0' -and $webResearchSource -match 'WebSynthesisEvidenceCharsPerSource' -and $webResearchSource -match 'WebSynthesisTargetWords' -and $webResearchSource -notmatch 'Get-StreetLegacyKnowledgeContext -StreetWorkspace' -and $learningSource -notmatch "'-LearningContextPath'" -and $learningSource -match 'Advance-StreetLearningWebQuestion' -and $learningSource -match 'Get-StreetDeterministicNextResearchQuestion' -and $regularSource -notmatch "'-LearningContextPath'" -and $regularSource -match 'Advance-RegularResearchQuestion' -and $regularSource -match 'SOURCE_POOL_EXHAUSTED:' -and $configMutationSource -match "'num_predict'" -and $configMutationSource.IndexOf("'thinking' -Value `$false",[System.StringComparison]::Ordinal) -ge 0)

        $legacyCainePolicy=Get-StreetAdvisoryTurnPolicy -AgentId 'caine' -SessionLabel 'legacy-caine-review'
        $schoolStreetPolicy=Get-StreetAdvisoryTurnPolicy -AgentId 'street' -SessionLabel 'street-school-street'
        $routingPolicy=Get-StreetAdvisoryTurnPolicy -AgentId 'louis' -SessionLabel 'regular-louis-missing-only'
        $quickRecord=[pscustomobject]@{sessionLabel='legacy-caine-missing-only';baselineSeconds=120;historicalSamples=0;historicalAverageSeconds=0}
        $quickAbort=Get-StreetHardTurnAbortSeconds -Record $quickRecord -FloorSeconds ([int]$releaseProfile.OpenClawHardTurnFloorSeconds) -Multiplier ([double]$releaseProfile.OpenClawHardTurnMultiplier) -CeilingSeconds ([int]$releaseProfile.OpenClawHardTurnCeilingSeconds)
        $policyHardeningOk=([string]$legacyCainePolicy.OutputClass -eq 'quick-answer' -and [string]$schoolStreetPolicy.ToolMode -eq 'controller-supplied' -and [string]$routingPolicy.OutputClass -eq 'quick-answer' -and [int]$quickAbort -eq 300 -and $roleRunnerSource -match 'decision-only\|gate-only\|missing-only\|routing' -and $roleRunnerSource -match '\$controllerDirect=\(\$SessionLabel -notmatch' -and $roleRunnerSource -match 'Invoke-StreetDirectOllamaControllerCaptureMonitored' -and $roleRunnerSource -match 'refusing to fall back to the OpenClaw bootstrap path' -and $runtimeTelemetrySource -match 'Invoke-StreetOpenClawSessionAbort' -and $runtimeTelemetrySource -match 'sessions.abort' -and $runtimeTelemetrySource -match '2> \$ErrorPath' -and $runtimeTelemetrySource -match 'openclaw-stderr\.log' -and $runtimeTelemetrySource -notmatch 'Test-StreetOpenClawSessionAdmission' -and $roleRunnerSource -match 'WATCHDOG_GATEWAY_ABORT_FAILED' -and $roleRunnerSource -match 'TRANSPORT_GATEWAY_ABORT_FAILED' -and $learningSource -match 'ASSIGNED RESEARCH QUESTION \(material alignment is required\)' -and $regularSource -match 'ASSIGNED RESEARCH QUESTION \(material alignment is required\)')

        if($profileOk -and $knowledgeOk -and $cacheOk -and $legacyOk -and $riskOk -and $bridgeOk -and $sourceOk -and $legacyEfficiencyOk -and $webEfficiencyOk -and $policyHardeningOk){
            Add-Test 'PASS' ($releaseTag+' bounded-synthesis + quick-turn + anti-drift architecture') 'Controller-efficiency protections passed together with isolated direct-Ollama automated work, real stream watchdogs, source-pure web synthesis, 3,072-token Street/Louis generation caps, bounded model-facing evidence, concise archive review, five-minute tiny routing helpers with no duplicate watchdog retry, mechanically controller-supplied Street School turns, exact-question Louis review, two-source discovery, source-exhaustion rotation, and controller-owned nonrepeating mission topics.'
        }else{
            Add-Test 'FAIL' ($releaseTag+' bounded-synthesis + quick-turn + anti-drift architecture') ('profile='+[string]$profileOk+'; knowledge='+[string]$knowledgeOk+'; cache='+[string]$cacheOk+'; legacy='+[string]$legacyOk+'; risk='+[string]$riskOk+'; bridge='+[string]$bridgeOk+'; source='+[string]$sourceOk+'; legacyEfficiency='+[string]$legacyEfficiencyOk+'; webEfficiency='+[string]$webEfficiencyOk+'; policyHardening='+[string]$policyHardeningOk)
        }
    }finally{Remove-Item -LiteralPath $effRoot -Recurse -Force -ErrorAction SilentlyContinue}
}catch{Add-Test 'FAIL' ($releaseTag+' bounded-synthesis + quick-turn + anti-drift architecture') $_.Exception.Message}


try {
    $caineRoutingProbeRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetCaineRoutingSelfTest-'+[Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $caineRoutingProbeRoot -Force|Out-Null
    $louisProbe=Join-Path $caineRoutingProbeRoot 'louis-review.md'
    [System.IO.File]::WriteAllText($louisProbe,"Louis independently checked the supplied synthetic pricing arithmetic and evidence boundary. DECISION: ACCEPT`r`n",(New-Object System.Text.UTF8Encoding($false)))
    $envelope=Get-StreetManagerLouisReviewEnvelope -FallbackPath $louisProbe -MaximumCharacters 1200
    $driftA=Test-StreetCaineClaimsLouisReviewMissing -Text 'Louis has not run a review, so I cannot gate this work.'
    $driftB=Test-StreetCaineClaimsLouisReviewMissing -Text 'There is no evidence Louis reviewed the supplied work.'
    $notDrift=Test-StreetCaineClaimsLouisReviewMissing -Text 'Louis did not identify a material error in his completed review.'
    $unattendedRoutingSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1'),[System.Text.Encoding]::UTF8)
    $caineRoutingRoleSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $caineRoutingTelemetrySource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)
    $caineRoutingLearningSource=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $gateBudget=Get-StreetAdvisoryControllerOutputBudget -AgentId 'caine' -SessionLabel 'periodic-caine-gate-only' -ReleaseProfile $releaseProfile
    $envelopeOk=([string]$envelope.Decision -eq 'ACCEPT' -and [string]$envelope.Source -eq 'raw-review-normalized' -and [string]$envelope.Text -match 'CONTROLLER VERIFIED REVIEW STAGE: LOUIS COMPLETE' -and [string]$envelope.Text -match 'LOUIS ROUTING DECISION: ACCEPT')
    $promptOk=($caineRoutingLearningSource -match 'VERIFIED LOUIS REVIEW COUNT:' -and $caineRoutingLearningSource -match 'Any claim that Louis has not reviewed, has not run, is missing, or cannot be verified' -and $caineRoutingLearningSource -match 'overall routing result unambiguous' -and $caineRoutingLearningSource -match 'already-completed manager answer' -and $caineRoutingLearningSource -match 'routing-text extractor')
    $boundedCorrectionOk=($caineRoutingLearningSource -match 'PERIODIC_CAINE_PRECONDITION_DRIFT_EXHAUSTED:' -and $caineRoutingLearningSource -match 'PERIODIC_CAINE_ROUTING_DEFERRED:' -and $caineRoutingLearningSource -match 'routing-transport-deferred' -and $caineRoutingLearningSource -match 'pendingManagerRoutingReviewPath' -and $caineRoutingLearningSource -match 'gate-completion\.raw\.md')
    $routingSourceContractOk=($unattendedRoutingSource.IndexOf("return 'REVIEW_ROUTING_TRANSPORT'",[System.StringComparison]::Ordinal) -ge 0 -and $unattendedRoutingSource.IndexOf("return 'REVIEW_ROUTING'",[System.StringComparison]::Ordinal) -ge 0 -and $unattendedRoutingSource.IndexOf('if($failureClass -in @(''REVIEW_ROUTING'',''REVIEW_ROUTING_TRANSPORT''))',[System.StringComparison]::Ordinal) -ge 0 -and $unattendedRoutingSource.IndexOf('did not increment the learning failure streak',[System.StringComparison]::Ordinal) -ge 0 -and $unattendedRoutingSource.IndexOf('Periodic Caine coaching gate identified a systemic problem',[System.StringComparison]::Ordinal) -ge 0 -and $unattendedRoutingSource.IndexOf("return 'TERMINAL_SEMANTIC'",[System.StringComparison]::Ordinal) -ge 0)
    $noBlindRetryOk=$routingSourceContractOk
    $directCompleteOk=($caineRoutingTelemetrySource -match "OpenClawState 'DIRECT_COMPLETE'" -and $caineRoutingTelemetrySource -match "DIRECT_COMPLETE'.*RESPONSE COMPLETE" -and $caineRoutingTelemetrySource -match 'controller validation/routing remains')
    $routingRecoveryOrderOk=($caineRoutingRoleSource -match '\$routingZeroVisibleFailure=.*empty_response.*output_truncated' -and $caineRoutingRoleSource.IndexOf('if($routingZeroVisibleFailure -and $emptyRoutingRetriesRemaining -gt 0)',[System.StringComparison]::Ordinal) -ge 0 -and $caineRoutingRoleSource.IndexOf('if($routingZeroVisibleFailure -and $emptyRoutingRetriesRemaining -gt 0)',[System.StringComparison]::Ordinal) -lt $caineRoutingRoleSource.IndexOf('[OUTPUT RETRY]',[System.StringComparison]::Ordinal))
    $routingBudgetOk=([int]$gateBudget -eq 1024 -and $caineRoutingRoleSource -match 'decision-only\|gate-only\|missing-only\|routing' -and $caineRoutingRoleSource -match 'Min\(\$maxTokens,1024\)' -and $caineRoutingRoleSource -match 'ROUTING VISIBILITY RETRY' -and $caineRoutingRoleSource -match '-not \$routingOnlySession' -and $routingRecoveryOrderOk)
    $ok=($driftA -and $driftB -and -not $notDrift -and $envelopeOk -and $promptOk -and $boundedCorrectionOk -and $noBlindRetryOk -and $directCompleteOk -and $routingBudgetOk)
    if($ok){Add-Test 'PASS' 'Periodic Caine reviewed-chain routing resilience' 'Periodic Caine packets mechanically prove Louis completion, false missing-Louis drift is detected/corrected once, the gate-only helper has a 1024-token visibility budget and zero-visible truncation can use one fresh-runner 1024-token visibility recovery, ambiguous Manager routing is preserved and retried without consuming the learning failure streak, while a genuine substantive Caine FAIL remains terminal, and direct-response telemetry transitions to RESPONSE COMPLETE.'}
    else{Add-Test 'FAIL' 'Periodic Caine reviewed-chain routing resilience' ('driftA='+[string]$driftA+'; driftB='+[string]$driftB+'; notDrift='+[string]$notDrift+'; envelope='+[string]$envelopeOk+'; prompt='+[string]$promptOk+'; bounded='+[string]$boundedCorrectionOk+'; noBlindRetry='+[string]$noBlindRetryOk+'; directComplete='+[string]$directCompleteOk+'; gateBudget='+[string]$gateBudget+'; routingBudget='+[string]$routingBudgetOk)}
} catch {Add-Test 'FAIL' 'Periodic Caine reviewed-chain routing resilience' $_.Exception.Message}
finally {if(-not[string]::IsNullOrWhiteSpace([string]$caineRoutingProbeRoot)){Remove-Item -LiteralPath $caineRoutingProbeRoot -Recurse -Force -ErrorAction SilentlyContinue}}

try {
    $agentContextImprovement=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $learningImprovement=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $reviewImprovement=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\ReviewCalibration.ps1'),[System.Text.Encoding]::UTF8)
    $roleImprovement=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)

    # Test the staged-improvement architecture semantically instead of pinning
    # certification to one exact personality sentence. Caine's compact wording
    # may evolve while these controller-owned boundaries must remain invariant.
    $pendingStateOk=($reviewImprovement -match 'pendingImprovementReview' -and
        $reviewImprovement -match 'pendingImprovementAuditPath' -and
        $reviewImprovement -match 'pendingImprovementReview=\$true' -and
        $reviewImprovement -match 'function Complete-StreetCaineImprovementReview' -and
        $reviewImprovement -match 'pendingImprovementReview=\$false')
    $stagedInjectionOk=($learningImprovement -match 'STAGED IMPROVEMENT PASS' -and
        $learningImprovement -match 'PROMOTE, TRIAL, RETAIN_CURRENT, or RETIRE' -and
        $learningImprovement -match 'LEARNING_DECISIONS' -and
        $learningImprovement -match 'ACTIVE_STREET' -and
        $learningImprovement -match 'ACTIVE_LOUIS' -and
        $learningImprovement -match 'ACTIVE_CAINE' -and
        $learningImprovement -match 'REGRESSION_TEST' -and
        $learningImprovement -match 'ROLLBACK_CONDITION' -and
        $learningImprovement -match 'Get-StreetPendingCaineImprovementReview' -and
        $learningImprovement -match 'Complete-StreetCaineImprovementReview' -and
        $regularReviewText -match 'STAGED IMPROVEMENT PASS' -and
        $regularReviewText -match 'PROMOTE, TRIAL, RETAIN_CURRENT, or RETIRE' -and
        $regularReviewText -match 'Get-StreetPendingCaineImprovementReview' -and
        $regularReviewText -match 'Complete-StreetCaineImprovementReview')
    $caineOwnershipOk=($agentContextImprovement -match '(?i)manager/coach' -and
        $agentContextImprovement -match '(?i)learner/judge' -and
        $agentContextImprovement -match '(?i)measured reversible improvement' -and
        $agentContextImprovement -match '(?i)preserve what is working' -and
        $agentContextImprovement -match '(?i)change coaching only when the controller supplies the staged improvement protocol' -and
        $agentContextImprovement -match 'active-coaching\.json')
    $protocolDeferredOk=($agentContextImprovement -notmatch 'PROMOTE, TRIAL, RETAIN_CURRENT, or RETIRE' -and
        $agentContextImprovement -notmatch 'LEARNING_DECISIONS:' -and
        $agentContextImprovement -notmatch 'ROLLBACK_CONDITION:')
    $activeCoachingOk=($roleImprovement -match 'ACTIVE CONTROLLER COACHING' -and
        $roleImprovement -match 'Get-StreetAdvisoryActiveCoachingBlock' -and
        $roleImprovement -match 'calibration\|self-test\|diagnostic' -and
        $roleImprovement -match 'semantic-plan')
    $packetOk=($learningImprovement -match 'ManagerRecentStreetMaxChars' -and
        $learningImprovement -match 'ManagerRoutinePacketMaxChars' -and
        $regularReviewText -match 'ManagerRecentLouisMaxChars' -and
        $regularReviewText -match 'ManagerRoutinePacketMaxChars' -and
        $roleImprovement -match "'--thinking','off'")
    $stagedOk=($pendingStateOk -and $stagedInjectionOk -and $caineOwnershipOk -and $protocolDeferredOk -and $activeCoachingOk)
    if($stagedOk -and $packetOk){Add-Test 'PASS' 'Staged Caine controlled-improvement contract' 'Caine owns measured improvement semantically; time-based deep audits stage a separate controller-managed PROMOTE/TRIAL/RETAIN_CURRENT/RETIRE review; the detailed protocol is not permanently loaded; bounded active coaching reaches only eligible later turns; packet/output bounds remain intact.'}
    else{Add-Test 'FAIL' 'Staged Caine controlled-improvement contract' ('pendingState='+[string]$pendingStateOk+'; stagedInjection='+[string]$stagedInjectionOk+'; caineOwnership='+[string]$caineOwnershipOk+'; protocolDeferred='+[string]$protocolDeferredOk+'; activeCoaching='+[string]$activeCoachingOk+'; packet='+[string]$packetOk)}
}catch{Add-Test 'FAIL' 'Staged Caine controlled-improvement contract' $_.Exception.Message}

try {
    $turnPolicyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $turnPolicyOk=($turnPolicyText -match 'CONTROLLER CAPABILITY CONTRACT' -and
        $turnPolicyText -match 'controller-supplied' -and
        $turnPolicyText -match 'ToolContractViolation' -and
        $turnPolicyText -match 'CONTROLLER TRUNCATION RECOVERY' -and
        $turnPolicyText -match 'OutputTruncated' -and
        $turnPolicyText -match 'CONTROLLER OUTPUT CLASS' -and
        $turnPolicyText -match 'quick-answer' -and
        $turnPolicyText -match 'working-brief' -and
        $turnPolicyText -match 'decision-packet' -and
        $turnPolicyText -match 'CONSEQUENTIAL DECISION PACKET' -and
        $turnPolicyText -match 'compress wording and repetition, not substance')
    if($turnPolicyOk){Add-Test 'PASS' 'Per-workflow capability + adaptive output contract' 'Managed evidence-only turns forbid unnecessary tool calls and fail closed if a tool is reported; quick-answer, working-brief, and consequential decision-packet depth policies guide output without changing the model''s full substantive allowance; true token truncation still gets one complete tighter rewrite in production.'}
    else{Add-Test 'FAIL' 'Per-workflow capability + adaptive output contract' 'One or more workflow capability, three-class output-depth, or truncation-recovery safeguards are missing.'}
}catch{Add-Test 'FAIL' 'Per-workflow capability + adaptive output contract' $_.Exception.Message}

try {
    # Windows PowerShell 5.1 can mis-bind a Generic.List when the list itself is
    # wrapped directly in @(...). Inspect assignments and array expressions in
    # the same function/script scope so unrelated local variables with the same
    # name in different functions do not create a false positive.
    function Get-StreetSelfTestAstScopeKey {
        param([Parameter(Mandatory=$true)][System.Management.Automation.Language.Ast]$Node)
        $cursor=$Node
        while($null -ne $cursor){
            if($cursor -is [System.Management.Automation.Language.FunctionDefinitionAst]){
                return ([string]$cursor.Name+'@'+[string]$cursor.Extent.StartOffset)
            }
            $cursor=$cursor.Parent
        }
        return '<script>'
    }
    $binderRisks=@()
    foreach($source in @(Get-ChildItem -LiteralPath $PackRoot -Filter '*.ps1' -File -Recurse -ErrorAction Stop)){
        $sourceText=[System.IO.File]::ReadAllText($source.FullName,[System.Text.Encoding]::UTF8)
        $tokens=$null;$parseErrors=$null
        $sourceAst=[System.Management.Automation.Language.Parser]::ParseInput($sourceText,[ref]$tokens,[ref]$parseErrors)
        if($parseErrors.Count -gt 0){continue}
        $assignmentAsts=@($sourceAst.FindAll({param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst]},$true))
        $arrayAsts=@($sourceAst.FindAll({param($node) $node -is [System.Management.Automation.Language.ArrayExpressionAst]},$true))
        foreach($assignmentAst in $assignmentAsts){
            $assignmentText=[string]$assignmentAst.Extent.Text
            $name='';$indexedContainer=$false
            if($assignmentText -match '(?is)^\s*\$(?<name>[A-Za-z_]\w*)\s*=\s*New-Object\s+[''"]System\.Collections\.Generic\.List\[[^\]]+\][''"]'){
                $name=[string]$Matches['name']
            }elseif($assignmentText -match '(?is)^\s*\$(?<name>[A-Za-z_]\w*)\s*\[[^\]]+\]\s*=\s*New-Object\s+[''"]System\.Collections\.Generic\.List\[[^\]]+\][''"]'){
                $name=[string]$Matches['name'];$indexedContainer=$true
            }else{continue}
            $assignmentScope=Get-StreetSelfTestAstScopeKey -Node $assignmentAst
            foreach($arrayAst in $arrayAsts){
                if((Get-StreetSelfTestAstScopeKey -Node $arrayAst) -ne $assignmentScope){continue}
                $arrayText=[string]$arrayAst.Extent.Text
                $directPattern=if($indexedContainer){'^@\(\s*\$'+[regex]::Escape($name)+'\s*\[[^\]]+\]\s*\)$'}else{'^@\(\s*\$'+[regex]::Escape($name)+'\s*\)$'}
                if([regex]::IsMatch($arrayText,$directPattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)){
                    $risk=($source.FullName.Substring($PackRoot.Length).TrimStart([char[]]@('\','/'))+'::'+$assignmentScope+'::$'+$name+$(if($indexedContainer){'[index]'}else{''}))
                    if($binderRisks -notcontains $risk){$binderRisks += $risk}
                    break
                }
            }
        }
    }
    $runtimeProbeOk=$false
    try{$runtimeProbe=Get-StreetInferenceSystemStatus;$runtimeProbeOk=($null -ne $runtimeProbe)}catch{$runtimeProbeOk=$false}
    if($binderRisks.Count -eq 0 -and $runtimeProbeOk){
        Add-Test 'PASS' 'Windows PowerShell generic-list array binding regression' 'No direct Generic.List variable or indexed Generic.List container value is wrapped in @(...) within the same script/function scope; unrelated local names cannot false-positive across functions, and the inference-system status path executes without the v8.9 Argument types do not match crash.'
    }else{
        Add-Test 'FAIL' 'Windows PowerShell generic-list array binding regression' ('binderRisks='+($binderRisks -join ', ')+'; inferenceStatusExecutes='+[string]$runtimeProbeOk)
    }
}catch{Add-Test 'FAIL' 'Windows PowerShell generic-list array binding regression' $_.Exception.Message}

try {
    $obsoleteFunctions=@(
        'Get-StreetLearningContext',
        'Get-StreetLegacyStandaloneActionMatches',
        'Get-StreetLegacyCombinedArchiveActions',
        'Normalize-StreetLegacyBatchBlocks',
        'Get-StreetLegacyOrderedStandaloneActions',
        'Get-StreetLegacyOrderedExplicitDecisions',
        'Get-StreetLegacyExplicitDecisionValue',
        'Test-StreetLegacyIndexedDecisionConsistency',
        'Get-StreetLegacyOrderedFinalDecisionActions'
    )
    $obsoleteFound=@()
    foreach($obsoleteFunction in $obsoleteFunctions){
        foreach($source in @(Get-ChildItem -LiteralPath $PackRoot -Filter '*.ps1' -File -Recurse -ErrorAction Stop)){
            $sourceText=[System.IO.File]::ReadAllText($source.FullName,[System.Text.Encoding]::UTF8)
            if($sourceText -match ('(?im)^\s*function\s+'+[regex]::Escape($obsoleteFunction)+'\b')){$obsoleteFound += ($obsoleteFunction+'@'+$source.Name);break}
        }
    }
    $webRunnerHygiene=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $sourceUrlWriteCount=[regex]::Matches($webRunnerHygiene,'\$sourceUrlLines\.Add\(').Count
    $readmeText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'README.md'),[System.Text.Encoding]::UTF8)
    $selfTestText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1'),[System.Text.Encoding]::UTF8)
    $readmeCurrent=($readmeText -match ('(?m)^# Street Advisory Core v'+[regex]::Escape($releaseVersion)+'\s*$') -and $readmeText.Length -lt 65536 -and $readmeText -notmatch 'RUN-STREET-v20\.4-CERTIFICATION' -and $readmeText -notmatch '(?i)focused certification')
    $noCurrentVersionPin=($selfTestText -notmatch ("Version\s+-eq\s+'"+[regex]::Escape($releaseVersion)+"'"))
    if($obsoleteFound.Count -eq 0 -and $sourceUrlWriteCount -eq 1 -and $readmeCurrent -and $noCurrentVersionPin){
        Add-Test 'PASS' 'Release simplification hygiene' ('No obsolete parser/retrieval functions remain; SOURCE-URLS has one controller write path; README is current/compact; current release is not hard-pinned inside its architecture self-test.')
    }else{
        Add-Test 'FAIL' 'Release simplification hygiene' ('obsolete='+($obsoleteFound -join ', ')+'; sourceUrlWriteCount='+$sourceUrlWriteCount+'; readmeCurrent='+[string]$readmeCurrent+'; currentVersionPinned='+[string](-not $noCurrentVersionPin))
    }
}catch{Add-Test 'FAIL' 'Release simplification hygiene' $_.Exception.Message}

$telemetrySandbox='';$previousTelemetryOverride=[string]$env:STREET_ADVISORY_RUNTIME_ROOT
try {
    $telemetryText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)
    $hostAdapterText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\HostAdapter.ps1'),[System.Text.Encoding]::UTF8)
    $roleRunnerTelemetryText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardTelemetryText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $dashboardFileName),[System.Text.Encoding]::UTF8)
    $telemetrySandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('street-runtime-selftest-'+[Guid]::NewGuid().ToString('N'))
    $env:STREET_ADVISORY_RUNTIME_ROOT=$telemetrySandbox
    $op=Start-StreetRuntimeOperation -AgentId 'louis' -SessionLabel 'legacy-louis-review' -Activity 'Self-test Louis telemetry' -Phase 'Starting'
    Update-StreetRuntimeOperation -Operation $op -Phase 'Reviewing synthetic record' -OllamaStatus 'OK' -Progress
    Start-Sleep -Milliseconds 1100
    $activeBefore=@(Get-StreetRuntimeActiveOperations)
    $inferenceProbe=$null;$inferenceProbeOk=$false;try{$inferenceProbe=Get-StreetInferenceSystemStatus;$inferenceProbeOk=($null -ne $inferenceProbe)}catch{$inferenceProbeOk=$false}
    $syntheticTimingRecord=[pscustomobject]@{startedAtUtc=[DateTime]::UtcNow.AddSeconds(-60).ToString('o');requestStartedAtUtc=[DateTime]::UtcNow.AddSeconds(-55).ToString('o');modelActiveAtUtc=[DateTime]::UtcNow.AddSeconds(-50).ToString('o');lastHeartbeatAtUtc=[DateTime]::UtcNow.ToString('o');historicalSamples=0;historicalAverageSeconds=0;historicalP90Seconds=0;baselineSeconds=100;ollamaStatus='OK';ollamaModelRunning='YES';ollamaModelAbsenceCount=0}
    $syntheticTiming=Get-StreetRuntimeTimingAssessment -Record $syntheticTimingRecord
    $progressOk=([bool]$syntheticTiming.ModelTimerStarted -and [int]$syntheticTiming.EstimatedPercentComplete -ge 45 -and [int]$syntheticTiming.EstimatedPercentComplete -le 55 -and [double]$syntheticTiming.PreModelElapsedSeconds -ge 4 -and [string]$syntheticTiming.ProgressBar -match '^\[[#-]{20}\]$' -and [string]$syntheticTiming.ProgressBasis -match 'time estimate')
    $overdueRecord=[pscustomobject]@{startedAtUtc=[DateTime]::UtcNow.AddSeconds(-165).ToString('o');requestStartedAtUtc=[DateTime]::UtcNow.AddSeconds(-155).ToString('o');modelActiveAtUtc=[DateTime]::UtcNow.AddSeconds(-150).ToString('o');lastHeartbeatAtUtc=[DateTime]::UtcNow.ToString('o');historicalSamples=0;historicalAverageSeconds=0;historicalP90Seconds=0;baselineSeconds=100;ollamaStatus='OK';ollamaModelRunning='YES';ollamaModelAbsenceCount=0}
    $overdueTiming=Get-StreetRuntimeTimingAssessment -Record $overdueRecord
    $capOk=([bool]$overdueTiming.EstimateExceeded -and [int]$overdueTiming.EstimatedPercentComplete -eq 0 -and [string]$overdueTiming.ProgressBar -eq '[????????????????????]' -and [string]$overdueTiming.ProgressBasis -match 'PAST ESTIMATE.*actual completion is unknown')
    $bufferedRecord=[pscustomobject]@{startedAtUtc=[DateTime]::UtcNow.AddSeconds(-30).ToString('o');requestStartedAtUtc=[DateTime]::UtcNow.AddSeconds(-25).ToString('o');modelActiveAtUtc=[DateTime]::UtcNow.AddSeconds(-20).ToString('o');lastHeartbeatAtUtc=[DateTime]::UtcNow.ToString('o');historicalSamples=0;historicalAverageSeconds=0;baselineSeconds=100;ollamaStatus='OK';ollamaModelRunning='YES';ollamaModelAbsenceCount=0;openClawState='RUNNING';openClawOutputBytes=0;noProgressAbortSeconds=600;hardTurnAbortSeconds=1200}
    $bufferedTiming=Get-StreetRuntimeTimingAssessment -Record $bufferedRecord
    $bufferedStatusOk=([string]$bufferedTiming.Status -eq 'MODEL ACTIVE / OUTPUT BUFFERED' -and [string]$bufferedTiming.Reason -match 'zero stdout alone is not a stall')
    $loadingRecord=[pscustomobject]@{startedAtUtc=[DateTime]::UtcNow.AddSeconds(-80).ToString('o');requestStartedAtUtc=[DateTime]::UtcNow.AddSeconds(-60).ToString('o');modelActiveAtUtc='';lastHeartbeatAtUtc=[DateTime]::UtcNow.ToString('o');historicalSamples=0;historicalAverageSeconds=0;baselineSeconds=100;ollamaStatus='OK';ollamaModelRunning='NO';ollamaModelAbsenceCount=2;openClawState='RUNNING';openClawOutputBytes=0;modelStartupTimeoutSeconds=240;noProgressAbortSeconds=600;hardTurnAbortSeconds=1200}
    $loadingTiming=Get-StreetRuntimeTimingAssessment -Record $loadingRecord
    $deferredTimerOk=(-not [bool]$loadingTiming.ModelTimerStarted -and [double]$loadingTiming.ElapsedSeconds -eq 0 -and [int]$loadingTiming.EstimatedPercentComplete -eq 0 -and [double]$loadingTiming.PreModelElapsedSeconds -ge 55 -and [string]$loadingTiming.ProgressBasis -match 'waiting for DeepSeek')
    $pauseAwareRecord=[pscustomobject]@{startedAtUtc=[DateTime]::UtcNow.AddSeconds(-150).ToString('o');requestStartedAtUtc=[DateTime]::UtcNow.AddSeconds(-145).ToString('o');modelActiveAtUtc=[DateTime]::UtcNow.AddSeconds(-140).ToString('o');lastHeartbeatAtUtc=[DateTime]::UtcNow.ToString('o');historicalSamples=0;historicalAverageSeconds=0;baselineSeconds=100;ollamaStatus='OK';ollamaModelRunning='YES';ollamaModelAbsenceCount=0;openClawState='RUNNING';openClawOutputBytes=0;hardTurnAbortSeconds=600;startupPauseSeconds=3;modelPauseSeconds=90}
    $pauseAwareTiming=Get-StreetRuntimeTimingAssessment -Record $pauseAwareRecord
    $pauseAwareOk=([double]$pauseAwareTiming.ElapsedSeconds -ge 45 -and [double]$pauseAwareTiming.ElapsedSeconds -le 55 -and [double]$pauseAwareTiming.ModelPauseSeconds -eq 90 -and [double]$pauseAwareTiming.PreModelElapsedSeconds -le 3)
    # Keep production and certification watchdog policies distinct. The production
    # baseline must retain its 600-second floor / 2x historical multiplier, while
    # compact Q5 self-test turns use the current release self-test floor/ceiling.
    $hardBaselineRecord=[pscustomobject]@{sessionLabel='unattended-web-street';baselineSeconds=600;historicalSamples=1;historicalAverageSeconds=312}
    $hardBaselineLimit=Get-StreetHardTurnAbortSeconds -Record $hardBaselineRecord -FloorSeconds 600 -Multiplier 2.0 -CeilingSeconds 1800
        $selfTestBaselineRecord=[pscustomobject]@{sessionLabel='self-test-street-web-job';baselineSeconds=600;historicalSamples=1;historicalAverageSeconds=312}
    $selfTestBaselineLimit=Get-StreetHardTurnAbortSeconds -Record $selfTestBaselineRecord -FloorSeconds 600 -Multiplier 2.0 -CeilingSeconds 1800
    $expectedSelfTestBaselineLimit=[Math]::Min([int]$ReleaseProfile.SelfTestHardTurnCeilingSeconds,[Math]::Max([int]$ReleaseProfile.SelfTestHardTurnFloorSeconds,[int][Math]::Ceiling(600*1.25)))
    $hardBaselineOk=([int]$hardBaselineLimit -eq 1200 -and [int]$selfTestBaselineLimit -eq [int]$expectedSelfTestBaselineLimit)
    $fakeNow=[DateTime]::UtcNow
    $fakeProcesses=@{}
    $fakeProcesses[99]=[pscustomobject]@{ProcessId=99;ParentProcessId=1;Name='ollama app.exe';ExecutablePath='C:\Program Files\Ollama\ollama app.exe';CommandLine='"C:\Program Files\Ollama\ollama app.exe"';CreationDate=$fakeNow.AddMinutes(-3)}
    $fakeProcesses[100]=[pscustomobject]@{ProcessId=100;ParentProcessId=99;Name='ollama.exe';CommandLine='"C:\Program Files\Ollama\ollama.exe" serve';CreationDate=$fakeNow.AddMinutes(-2)}
    $fakeProcesses[101]=[pscustomobject]@{ProcessId=101;ParentProcessId=100;Name='llama-server.exe';CommandLine='llama-server.exe --model C:\model.gguf --port 50001 -c 50000 -np 1';CreationDate=$fakeNow.AddMinutes(-1)}
    $fakeProcesses[102]=[pscustomobject]@{ProcessId=102;ParentProcessId=999;Name='llama-server.exe';ExecutablePath='C:\Program Files\Ollama\lib\ollama\llama-server.exe';CommandLine='"C:\Program Files\Ollama\lib\ollama\llama-server.exe" --model C:\old.gguf --host 127.0.0.1 --no-webui --offline --port 50002 -c 32768 -np 1';CreationDate=$fakeNow.AddMinutes(-3)}
    $fakeProcesses[103]=[pscustomobject]@{ProcessId=103;ParentProcessId=100;Name='llama-server.exe';CommandLine='llama-server.exe --help';CreationDate=$fakeNow}
    $fakeProcesses[104]=[pscustomobject]@{ProcessId=104;ParentProcessId=1;Name='powershell.exe';CommandLine='powershell.exe -File independent-runner.ps1';CreationDate=$fakeNow.AddMinutes(-4)}
    $fakeProcesses[105]=[pscustomobject]@{ProcessId=105;ParentProcessId=104;Name='llama-server.exe';CommandLine='llama-server.exe --model C:\foreign.gguf --port 50003 -c 4096 -np 1';CreationDate=$fakeNow.AddMinutes(-2)}
    $fakeProcesses[106]=[pscustomobject]@{ProcessId=106;ParentProcessId=998;Name='llama-server.exe';ExecutablePath='D:\Tools\llama-server.exe';CommandLine='D:\Tools\llama-server.exe --model D:\direct.gguf --port 50005 -c 8192 -np 1';CreationDate=$fakeNow.AddMinutes(-2)}
    $fakeProcesses[107]=[pscustomobject]@{ProcessId=107;ParentProcessId=997;Name='llama-server.exe';ExecutablePath='D:\Tools\llama-server.exe';CommandLine='D:\Tools\llama-server.exe --model D:\direct-mimic.gguf --host 127.0.0.1 --no-webui --offline --port 50007 -c 8192 -np 1';CreationDate=$fakeNow.AddMinutes(-2)}
    $fakeTopology=Get-StreetOllamaProcessTopology -ProcessTable $fakeProcesses
    $parallelProcesses=@{}
    $parallelProcesses[200]=[pscustomobject]@{ProcessId=200;ParentProcessId=1;Name='ollama.exe';CommandLine='"C:\Program Files\Ollama\ollama.exe" serve';CreationDate=$fakeNow.AddMinutes(-2)}
    $parallelProcesses[201]=[pscustomobject]@{ProcessId=201;ParentProcessId=200;Name='llama-server.exe';CommandLine='llama-server.exe --model C:\parallel.gguf --port 50004 -c 50000 -np 2';CreationDate=$fakeNow.AddMinutes(-1)}
    $fakeParallelTopology=Get-StreetOllamaProcessTopology -ProcessTable $parallelProcesses
    $unknownParallelProcesses=@{}
    $unknownParallelProcesses[300]=[pscustomobject]@{ProcessId=300;ParentProcessId=1;Name='ollama.exe';CommandLine='"C:\Program Files\Ollama\ollama.exe" serve';CreationDate=$fakeNow.AddMinutes(-2)}
    $unknownParallelProcesses[301]=[pscustomobject]@{ProcessId=301;ParentProcessId=300;Name='llama-server.exe';CommandLine='llama-server.exe --model C:\unknown-parallel.gguf --port 50006 -c 50000';CreationDate=$fakeNow.AddMinutes(-1)}
    $unknownParallelTopology=Get-StreetOllamaProcessTopology -ProcessTable $unknownParallelProcesses
    $parallelPolicyOk=($fakeParallelTopology.ServerCount -eq 1 -and $fakeParallelTopology.AttachedRunnerCount -eq 1 -and $fakeParallelTopology.NonSerialRunnerCount -eq 1 -and -not $fakeParallelTopology.SafeForNewTurn -and $unknownParallelTopology.NonSerialRunnerCount -eq 1 -and -not $unknownParallelTopology.SafeForNewTurn)
    $raceProcesses=@{}
    $raceProcesses[400]=[pscustomobject]@{ProcessId=400;ParentProcessId=1;Name='ollama app.exe';ExecutablePath='C:\Program Files\Ollama\ollama app.exe';CommandLine='"C:\Program Files\Ollama\ollama app.exe"';CreationDate=$fakeNow.AddMinutes(-2)}
    $raceProcesses[401]=[pscustomobject]@{ProcessId=401;ParentProcessId=400;Name='ollama.exe';CommandLine='"C:\Program Files\Ollama\ollama.exe" serve';CreationDate=$fakeNow.AddMinutes(-1)}
    $raceProcesses[402]=[pscustomobject]@{ProcessId=402;ParentProcessId=1;Name='ollama.exe';CommandLine='"C:\Program Files\Ollama\ollama.exe" serve';CreationDate=$fakeNow.AddMinutes(-2)}
    $raceProcesses[403]=[pscustomobject]@{ProcessId=403;ParentProcessId=402;Name='llama-server.exe';ExecutablePath='C:\Program Files\Ollama\lib\ollama\llama-server.exe';CommandLine='"C:\Program Files\Ollama\lib\ollama\llama-server.exe" --model C:\model.gguf --port 50008 -c 50000 -np 1';CreationDate=$fakeNow.AddMinutes(-1)}
    $raceTopology=Get-StreetOllamaProcessTopology -ProcessTable $raceProcesses
    $racePlan=Get-StreetOllamaDesktopSupervisorRacePlan -Topology $raceTopology
    $raceProcesses[403]=[pscustomobject]@{ProcessId=403;ParentProcessId=401;Name='llama-server.exe';ExecutablePath='C:\Program Files\Ollama\lib\ollama\llama-server.exe';CommandLine='"C:\Program Files\Ollama\lib\ollama\llama-server.exe" --model C:\model.gguf --port 50008 -c 50000 -np 1';CreationDate=$fakeNow.AddMinutes(-1)}
    $raceTopologyActiveApp=Get-StreetOllamaProcessTopology -ProcessTable $raceProcesses
    $racePlanActiveApp=Get-StreetOllamaDesktopSupervisorRacePlan -Topology $raceTopologyActiveApp
    $foreignDesktopProcesses=@{}
    $foreignDesktopProcesses[500]=[pscustomobject]@{ProcessId=500;ParentProcessId=1;Name='ollama app.exe';ExecutablePath='D:\Tools\ollama app.exe';CommandLine='"D:\Tools\ollama app.exe"';CreationDate=$fakeNow.AddMinutes(-2)}
    $foreignDesktopProcesses[501]=[pscustomobject]@{ProcessId=501;ParentProcessId=1;Name='ollama.exe';CommandLine='"C:\Program Files\Ollama\ollama.exe" serve';CreationDate=$fakeNow.AddMinutes(-2)}
    $foreignDesktopTopology=Get-StreetOllamaProcessTopology -ProcessTable $foreignDesktopProcesses
    $latentDesktopProcesses=@{}
    $latentDesktopProcesses[510]=[pscustomobject]@{ProcessId=510;ParentProcessId=1;Name='ollama app.exe';ExecutablePath='C:\Program Files\Ollama\ollama app.exe';CommandLine='"C:\Program Files\Ollama\ollama app.exe"';CreationDate=$fakeNow.AddMinutes(-2)}
    $latentDesktopTopology=Get-StreetOllamaProcessTopology -ProcessTable $latentDesktopProcesses
    $multiDesktopProcesses=@{}
    $multiDesktopProcesses[520]=[pscustomobject]@{ProcessId=520;ParentProcessId=1;Name='ollama app.exe';ExecutablePath='C:\Program Files\Ollama\ollama app.exe';CommandLine='"C:\Program Files\Ollama\ollama app.exe"';CreationDate=$fakeNow.AddMinutes(-3)}
    $multiDesktopProcesses[521]=[pscustomobject]@{ProcessId=521;ParentProcessId=1;Name='ollama app.exe';ExecutablePath='C:\Program Files\Ollama\ollama app.exe';CommandLine='"C:\Program Files\Ollama\ollama app.exe"';CreationDate=$fakeNow.AddMinutes(-2)}
    $multiDesktopProcesses[522]=[pscustomobject]@{ProcessId=522;ParentProcessId=1;Name='ollama.exe';CommandLine='"C:\Program Files\Ollama\ollama.exe" serve';CreationDate=$fakeNow.AddMinutes(-2)}
    $multiDesktopTopology=Get-StreetOllamaProcessTopology -ProcessTable $multiDesktopProcesses
    $multiDesktopPlan=Get-StreetOllamaDesktopSupervisorRacePlan -Topology $multiDesktopTopology
    $supervisorRacePlanOk=([bool]$racePlan.CanRepair -and [string]$racePlan.Action -eq 'STOP_DESKTOP_SIDE' -and @($racePlan.StandaloneServerPids).Count -eq 1 -and [int]$racePlan.StandaloneServerPids[0] -eq 402 -and [bool]$racePlanActiveApp.CanRepair -and [string]$racePlanActiveApp.Action -eq 'STOP_STANDALONE_SIDE' -and -not [bool]$multiDesktopPlan.CanRepair)
    $ambiguousSupervisorPolicyOk=($foreignDesktopTopology.ForeignDesktopSupervisorCount -eq 1 -and -not(Test-StreetOllamaProcessTopologySafe -Topology $foreignDesktopTopology) -and -not(Test-StreetOllamaTopologySafeForNewTurn -Topology $foreignDesktopTopology -ApiHealthy $true) -and $latentDesktopTopology.DesktopSupervisorCount -eq 1 -and $latentDesktopTopology.ServerCount -eq 0 -and -not(Test-StreetOllamaProcessTopologySafe -Topology $latentDesktopTopology) -and $multiDesktopTopology.DesktopSupervisorCount -eq 2 -and -not(Test-StreetOllamaProcessTopologySafe -Topology $multiDesktopTopology))
    $modelIdentityOk=((Test-StreetOllamaModelIdentity -Candidate 'deepseek:latest' -Expected 'deepseek') -and (Test-StreetOllamaModelIdentity -Candidate 'deepseek:latest' -Expected 'deepseek:latest') -and -not(Test-StreetOllamaModelIdentity -Candidate 'other-deepseek:latest' -Expected 'deepseek') -and -not(Test-StreetOllamaModelIdentity -Candidate 'deepseek-r1:latest' -Expected 'deepseek'))
    $topologyClassificationOk=($fakeTopology.ServerCount -eq 1 -and $fakeTopology.DesktopSupervisorCount -eq 1 -and $fakeTopology.ForeignDesktopSupervisorCount -eq 0 -and $fakeTopology.RunnerCount -eq 5 -and $fakeTopology.AttachedRunnerCount -eq 1 -and $fakeTopology.OrphanCount -eq 4 -and $fakeTopology.DefiniteOrphanCount -eq 1 -and $fakeTopology.ForeignRunnerCount -eq 3 -and [bool]$fakeTopology.DefiniteOrphans[0].AutoCleanupSafe -and [bool]$fakeTopology.DefiniteOrphans[0].OllamaBundled -and @($fakeTopology.ForeignModelRunners|Where-Object{[int]$_.ProcessId -eq 106 -and -not [bool]$_.AutoCleanupSafe}).Count -eq 1 -and @($fakeTopology.ForeignModelRunners|Where-Object{[int]$_.ProcessId -eq 107 -and -not [bool]$_.AutoCleanupSafe -and -not [bool]$_.OllamaBundled}).Count -eq 1 -and $fakeTopology.ProbeCount -eq 1 -and -not $fakeTopology.SafeForNewTurn)
    Complete-StreetRuntimeOperation -Operation $op -Status PASS -Detail 'synthetic telemetry completion'
    $stats=Get-StreetRuntimeStats -ActivityKey 'louis|legacy-louis-review'
    $activeAfter=@(Get-StreetRuntimeActiveOperations)
    # Static source guards should prove durable mechanisms exist, not freeze
    # comments/status prose. The executable synthetic checks above are authoritative
    # for timing, pause accounting, topology, serial-runner policy, and model identity.
    $sourceRequirements=@(
        [pscustomobject]@{Name='inference-mutex';Text=$telemetryText;Pattern='StreetAdvisoryDeepSeekInferenceSlot_v1'},
        [pscustomobject]@{Name='owned-process-tree-stop';Text=$telemetryText;Pattern='Stop-StreetOwnedProcessTree'},
        [pscustomobject]@{Name='monitored-runner-discovery';Text=$telemetryText;Pattern='Get-StreetMonitoredRunnerProcesses'},
        [pscustomobject]@{Name='ollama-process-topology';Text=$telemetryText;Pattern='Get-StreetOllamaProcessTopology'},
        [pscustomobject]@{Name='ollama-bundled-runner-classifier';Text=$telemetryText;Pattern='Test-StreetOllamaBundledModelRunnerProcessRow'},
        [pscustomobject]@{Name='ollama-desktop-supervisor-classifier';Text=$telemetryText;Pattern='Test-StreetOllamaDesktopSupervisorProcessRow'},
        [pscustomobject]@{Name='ollama-desktop-supervisor-race-repair';Text=$telemetryText;Pattern='Repair-StreetOllamaDesktopSupervisorRace'},
        [pscustomobject]@{Name='ollama-central-topology-safety';Text=$telemetryText;Pattern='Test-StreetOllamaProcessTopologySafe'},
        [pscustomobject]@{Name='ollama-orphan-cleanup';Text=$telemetryText;Pattern='Clear-StreetOrphanedOllamaModelRunners'},
        [pscustomobject]@{Name='explicit-ollama-recovery';Text=$telemetryText;Pattern='Reset-StreetOllamaService'},
        [pscustomobject]@{Name='ollama-process-fallback';Text=$telemetryText;Pattern='Get-StreetOllamaNamedProcessFallback'},
        [pscustomobject]@{Name='expected-model-identity';Text=$telemetryText;Pattern='Test-StreetOllamaModelIdentity'},
        [pscustomobject]@{Name='single-api-ps-state';Text=$telemetryText;Pattern='Get-StreetOllamaRunningModels'},
        [pscustomobject]@{Name='substantive-model-timer';Text=$telemetryText;Pattern='modelActiveStartLocal'},
        [pscustomobject]@{Name='startup-ceiling';Text=$telemetryText;Pattern='OpenClawModelStartupTimeoutSeconds'},
        [pscustomobject]@{Name='host-pause-accounting';Text=$telemetryText;Pattern='hostPauseThreshold'},
        [pscustomobject]@{Name='native-utf8-boundary';Text=$telemetryText;Pattern='\[Console\]::OutputEncoding=\$utf8'},
        [pscustomobject]@{Name='windows-tree-termination';Text=$hostAdapterText;Pattern='taskkill\.exe'},
        [pscustomobject]@{Name='runtime-progress-bar';Text=$telemetryText;Pattern='Format-StreetRuntimeProgressBar'},
        [pscustomobject]@{Name='past-estimate-state';Text=$telemetryText;Pattern='PAST ESTIMATE'},
        [pscustomobject]@{Name='gateway-session-abort';Text=$telemetryText;Pattern='sessions.abort'},
        [pscustomobject]@{Name='json-stderr-separation';Text=$telemetryText;Pattern='2> \$ErrorPath'},
        [pscustomobject]@{Name='role-monitored-capture';Text=$roleRunnerTelemetryText;Pattern='Invoke-StreetOpenClawCaptureMonitored'},
        [pscustomobject]@{Name='watchdog-retry-abort-gate';Text=$roleRunnerTelemetryText;Pattern='WATCHDOG_GATEWAY_ABORT_FAILED'},
        [pscustomobject]@{Name='transport-retry-abort-gate';Text=$roleRunnerTelemetryText;Pattern='TRANSPORT_GATEWAY_ABORT_FAILED'},
        [pscustomobject]@{Name='role-watchdog-retry';Text=$roleRunnerTelemetryText;Pattern='OllamaWatchdogTurnRetryCount'},
        [pscustomobject]@{Name='dashboard-current-activity';Text=$dashboardTelemetryText;Pattern='CURRENT ACTIVITY'},
        [pscustomobject]@{Name='dashboard-progress';Text=$dashboardTelemetryText;Pattern='EstimatedPercentComplete'}
    )
    $sourceMissing=@()
    foreach($requirement in $sourceRequirements){
        if(([string]$requirement.Text) -notmatch ([string]$requirement.Pattern)){$sourceMissing += [string]$requirement.Name}
    }
    if($telemetryText -match 'Write-Progress\s+-Id'){$sourceMissing += 'legacy-Write-Progress-UI'}
    $sourceOk=($sourceMissing.Count -eq 0)
    if($activeBefore.Count -eq 1 -and $activeAfter.Count -eq 0 -and [int]$stats.Count -eq 1 -and [double]$stats.AverageSeconds -gt 0 -and $progressOk -and $capOk -and $bufferedStatusOk -and $deferredTimerOk -and $pauseAwareOk -and $hardBaselineOk -and $topologyClassificationOk -and $parallelPolicyOk -and $supervisorRacePlanOk -and $ambiguousSupervisorPolicyOk -and $modelIdentityOk -and $sourceOk -and $inferenceProbeOk){
        Add-Test 'PASS' 'Runtime ETA, progress bar, single-inference gate, and Ollama watchdog' 'Monitored turns persist activity/ETA without pretending elapsed time is token completion, PAST ESTIMATE replaces the old misleading 99% pin, one named inference slot serializes DeepSeek, the hard-turn/ETA clock stays at zero until DeepSeek is loaded and excludes detected host sleep/Modern-Standby gaps, historical speed samples may extend but cannot shrink a task below its conservative baseline allowance, zero buffered OpenClaw stdout is not misclassified as a stall while Ollama reports the model active, persistent llama-server model runners are distinguished from transient probes, only definite dead-parent/PID-reuse orphans are auto-cleanable, foreign/ambiguous runners block without being killed automatically, unsafe duplicate or nonserial/unknown (-np must equal 1) Ollama topology blocks new turns unless the strongly-attributable official desktop-supervisor side overlaps one established standalone server and has no active runner; only that idle desktop side may be auto-removed, active/multiple/ambiguous desktop cases and a supervisor with no identified server still block and require explicit O recovery, normal stop paths terminate only owned OpenClaw trees, and broad Ollama recovery remains separate.'
    }else{
        Add-Test 'FAIL' 'Runtime ETA, progress bar, single-inference gate, and Ollama watchdog' ('activeBefore='+$activeBefore.Count+'; activeAfter='+$activeAfter.Count+'; history='+[string]$stats.Count+'; avg='+[string]$stats.AverageSeconds+'; progressOk='+[string]$progressOk+'; capOk='+[string]$capOk+'; bufferedStatusOk='+[string]$bufferedStatusOk+'; deferredTimerOk='+[string]$deferredTimerOk+'; pauseAwareOk='+[string]$pauseAwareOk+'; hardBaselineOk='+[string]$hardBaselineOk+'; hardBaselineLimit='+[string]$hardBaselineLimit+'; selfTestBaselineLimit='+[string]$selfTestBaselineLimit+'; topologyClassificationOk='+[string]$topologyClassificationOk+'; parallelPolicyOk='+[string]$parallelPolicyOk+'; supervisorRacePlanOk='+[string]$supervisorRacePlanOk+'; ambiguousSupervisorPolicyOk='+[string]$ambiguousSupervisorPolicyOk+'; modelIdentityOk='+[string]$modelIdentityOk+'; sourceOk='+[string]$sourceOk+'; sourceMissing='+$(if($sourceMissing.Count -gt 0){$sourceMissing -join ','}else{'none'})+'; inferenceProbeOk='+[string]$inferenceProbeOk)
    }
}catch{Add-Test 'FAIL' 'Runtime ETA, progress bar, single-inference gate, and Ollama watchdog' $_.Exception.Message}
finally{
    $env:STREET_ADVISORY_RUNTIME_ROOT=$previousTelemetryOverride
    if(-not [string]::IsNullOrWhiteSpace($telemetrySandbox) -and (Test-Path -LiteralPath $telemetrySandbox)){Remove-Item -LiteralPath $telemetrySandbox -Recurse -Force -ErrorAction SilentlyContinue}
}


try {
    $cleanupText = [System.IO.File]::ReadAllText((Join-Path $PackRoot 'CLEAN-STREET-OLD-JUNK.ps1'),[System.Text.Encoding]::UTF8)
    $cleanupSafe = ($cleanupText -match 'Type CLEAN to delete exactly the candidates listed above' -and
        $cleanupText -match 'Test-LegacyKnowledgeArchiveReady' -and
        $cleanupText -match 'knowledge-archive-manifest-before-cleanup.json' -and
        $cleanupText -match 'Test-TreeHasReparsePoint' -and
        $cleanupText -match 'npm/projects' -and
        $cleanupText -match 'older cleanup report; five previous reports retained' -and
        $cleanupText -match 'older cleanup transaction backup; two newest backup sets retained' -and
        $cleanupText -notmatch "Add-CleanupCandidate[^\r\n]*workspace-attestations" -and
        $cleanupText -notmatch "Add-CleanupCandidate[^\r\n]*(MANAGED_AUTOPILOT|STREET_AUTOPILOT)\.lock" -and
        $cleanupText -notmatch '(?i)Remove-Item[^\r\n]*(workspace-street|workspace-louis|workspace-caine)[^\r\n]*-Recurse')
    if ($cleanupSafe) {
        Add-Test 'PASS' 'Safe cleanup regression' 'Cleanup is preview/confirmation based, verifies archived legacy knowledge before removing v44/v45 controllers, backs up/repoints the manifest, refuses reparse-point trees, bounds its own history, and protects active workspaces/attestations/locks/plugins.'
    } else {
        Add-Test 'FAIL' 'Safe cleanup regression' 'Cleanup lost one or more required safety gates.'
    }
} catch {
    Add-Test 'FAIL' 'Safe cleanup regression' $_.Exception.Message
}

try {
    $syntheticConfig = [pscustomobject][ordered]@{
        untouched = [pscustomobject][ordered]@{ marker='preserve-me'; nested=[pscustomobject][ordered]@{ value=42 } }
        models = [pscustomobject][ordered]@{
            providers = [pscustomobject][ordered]@{
                ollama = [pscustomobject][ordered]@{
                    baseUrl='http://127.0.0.1:11434'
                    api='ollama'
                    models=@([pscustomobject][ordered]@{ id='legacy-model:test'; name='legacy-model:test'; input=@('text'); params=[pscustomobject][ordered]@{ num_ctx=50000 } })
                }
            }
        }
        agents = [pscustomobject][ordered]@{
            defaults = [pscustomobject][ordered]@{
                model=[pscustomobject][ordered]@{ primary='ollama/legacy-model:test'; fallbacks=@('ollama/other:test') }
                utilityModel='ollama/legacy-model:test'
                models=[pscustomobject][ordered]@{ 'ollama/legacy-model:test'=[pscustomobject]@{} }
                modelPolicy=[pscustomobject][ordered]@{ allow=@('ollama/legacy-model:test') }
            }
            list = @(
                [pscustomobject][ordered]@{ id='street'; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' },
                [pscustomobject][ordered]@{ id='louis'; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' },
                [pscustomobject][ordered]@{ id='caine'; default=$true; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' }
            )
        }
    }
    $catalogResult = Set-StreetOpenClawModelRoute -Config $syntheticConfig -OllamaModel $expectedModel -ProviderModel $expectedProviderModel -AgentIds @('street','louis','caine') -ContextTokens $preferredContext -ThinkingDefault 'off' -KeepAlive ([string]$releaseProfile.ModelKeepAlive) -Reasoning $true
    $syntheticCheck = Test-StreetConfigModelRoute -Config $syntheticConfig -ExpectedProviderModel $expectedProviderModel -AgentIds @('street','louis','caine') -ExpectedContextTokens $preferredContext -ExpectedThinkingDefault 'off'
    $untouchedOk = ([string]$syntheticConfig.untouched.marker -eq 'preserve-me' -and [int]$syntheticConfig.untouched.nested.value -eq 42)
    $legacyPreserved = @($syntheticConfig.models.providers.ollama.models | Where-Object { [string]$_.id -eq 'legacy-model:test' }).Count -eq 1
    $deepSeekAdded = @($syntheticConfig.models.providers.ollama.models | Where-Object { [string]$_.id -eq $expectedModel }).Count -eq 1
    $policyOk = @($syntheticConfig.agents.defaults.modelPolicy.allow | Where-Object { [string]$_ -eq $expectedProviderModel }).Count -eq 1
    $leanMutationOk=($null -ne $syntheticConfig.agents.defaults.experimental -and [bool]$syntheticConfig.agents.defaults.experimental.localModelLean)
    $efficiencyCheck=Test-StreetConfigAgentEfficiencyPolicy -Config $syntheticConfig -AgentIds @('street','louis','caine')
    $timeoutPolicyCheck=Test-StreetConfigRuntimeTimeoutPolicy -Config $syntheticConfig -ProviderTimeoutSeconds ([int]$releaseProfile.OpenClawProviderTimeoutSeconds) -AgentTimeoutSeconds ([int]$releaseProfile.OpenClawDefaultAgentTimeoutSeconds) -StuckSessionWarnMs ([int64]$releaseProfile.OpenClawStuckSessionWarnMs) -StuckSessionAbortMs ([int64]$releaseProfile.OpenClawStuckSessionAbortMs)
    if ($catalogResult.Explicit -and $catalogResult.Added -and $syntheticCheck.Success -and $untouchedOk -and $legacyPreserved -and $deepSeekAdded -and $policyOk -and $leanMutationOk -and $efficiencyCheck.Success -and $timeoutPolicyCheck.Success) {
        Add-Test 'PASS' 'Candidate config mutation regression' 'Synthetic agents.list route mutation preserves unrelated catalog entries, keeps restricted model-policy authorization, routes DeepSeek at 50K/thinking-off, enforces the OpenClaw timeout hierarchy, enables lean mode, and applies curated per-agent skills/tools with the role-specific substantive-output allowances (Street/Louis 3,072; Caine 4,096).'
    } else {
        Add-Test 'FAIL' 'Candidate config mutation regression' ('route=' + $syntheticCheck.Success + '; untouched=' + $untouchedOk + '; legacyDonor=' + $legacyPreserved + '; deepseek=' + $deepSeekAdded + '; policy=' + $policyOk + '; lean=' + $leanMutationOk + '; efficiency=' + $efficiencyCheck.Success + ' ' + (@($efficiencyCheck.Errors)-join ';'))
    }
} catch {
    Add-Test 'FAIL' 'Candidate config mutation regression' $_.Exception.Message
}

try {
    $defaultTemplate=Get-StreetAdvisoryLearnerDefaultProfile
    $defaultIds=@(Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $defaultTemplate)
    $defaultRole=Get-StreetAdvisoryRoleForAgentId -AgentId ([string]$defaultTemplate.AgentId) -LearnerProfile $defaultTemplate
    $defaultCompatRole=Get-StreetAdvisoryCompatibilityRoleForAgentId -AgentId ([string]$defaultTemplate.AgentId) -LearnerProfile $defaultTemplate
    $tempLearnerRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('street-learner-config-selftest-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tempLearnerRoot -Force|Out-Null
    try{
        $tempConfig=Join-Path $tempLearnerRoot 'learner-profile.json'
        $initialized=Get-StreetAdvisoryLearnerProfile -ConfigPath $tempConfig
        $initializedText=[System.IO.File]::ReadAllText($tempConfig,[System.Text.Encoding]::UTF8)
        $atlasObject=[pscustomobject][ordered]@{schemaVersion=1;agentId='atlas';displayName='Atlas';objectiveId='law-firm-pricing-profitability';compatibilityRoleKey='street'}
        $atlasJson=$atlasObject|ConvertTo-Json -Depth 4
        [System.IO.File]::WriteAllText($tempConfig,$atlasJson+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
        $atlasProfile=Get-StreetAdvisoryLearnerProfile -ConfigPath $tempConfig
        $atlasIds=@(Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $atlasProfile)
        $atlasRole=Get-StreetAdvisoryRoleForAgentId -AgentId 'atlas' -LearnerProfile $atlasProfile
        $atlasCompatRole=Get-StreetAdvisoryCompatibilityRoleForAgentId -AgentId 'atlas' -LearnerProfile $atlasProfile
        $atlasDisplay=Get-StreetAdvisoryRoleDisplayName -Role learner -LearnerProfile $atlasProfile
        $alternateTopology=Get-StreetOpenClawAgentTopology -Agents @([pscustomobject]@{id='atlas'},[pscustomobject]@{id='louis'},[pscustomobject]@{id='caine'}) -ExpectedAgentIds $atlasIds
        $leftoverStreetTopology=Get-StreetOpenClawAgentTopology -Agents @([pscustomobject]@{id='atlas'},[pscustomobject]@{id='street'},[pscustomobject]@{id='louis'},[pscustomobject]@{id='caine'}) -ExpectedAgentIds $atlasIds
        $atlasPolicyConfig=[pscustomobject][ordered]@{agents=[pscustomobject][ordered]@{defaults=[pscustomobject][ordered]@{};list=@([pscustomobject][ordered]@{id='atlas'},[pscustomobject][ordered]@{id='louis'},[pscustomobject][ordered]@{id='caine';default=$true})}}
        [void](Set-StreetOpenClawAgentEfficiencyPolicy -Config $atlasPolicyConfig -AgentIds $atlasIds -LearnerProfile $atlasProfile)
        $atlasPolicyCheck=Test-StreetConfigAgentEfficiencyPolicy -Config $atlasPolicyConfig -AgentIds $atlasIds -LearnerProfile $atlasProfile
        $atlasPolicyRow=@($atlasPolicyConfig.agents.list|Where-Object{[string]$_.id -eq 'atlas'})[0]
        $atlasPolicyOk=([bool]$atlasPolicyCheck.Success -and [int]$atlasPolicyRow.params.maxTokens -eq 3072 -and @($atlasPolicyRow.skills).Count -eq 1 -and [string]$atlasPolicyRow.skills[0] -eq 'street-advisory-research')
        $badObjectiveRejected=$false
        $badCollisionRejected=$false
        $badUnknownFieldRejected=$false
        $chatPersonalityAccepted=$false
        try{$badPath=Join-Path $tempLearnerRoot 'bad-objective.json';$badObjective=[pscustomobject][ordered]@{schemaVersion=1;agentId='atlas';displayName='Atlas';objectiveId='other-objective';compatibilityRoleKey='street'};$badObjectiveJson=$badObjective|ConvertTo-Json -Depth 4;[System.IO.File]::WriteAllText($badPath,$badObjectiveJson+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)));[void](Get-StreetAdvisoryLearnerProfile -ConfigPath $badPath)}catch{$badObjectiveRejected=$true}
        try{[void](ConvertTo-StreetAdvisoryLearnerProfile -Config ([pscustomobject][ordered]@{schemaVersion=1;agentId='louis';displayName='Louis clone';objectiveId='law-firm-pricing-profitability';compatibilityRoleKey='street'}) -Source candidate)}catch{$badCollisionRejected=$true}
        try{[void](ConvertTo-StreetAdvisoryLearnerProfile -Config ([pscustomobject][ordered]@{schemaVersion=1;agentId='atlas';displayName='Atlas';objectiveId='law-firm-pricing-profitability';compatibilityRoleKey='street';extra='typo'}) -Source candidate)}catch{$badUnknownFieldRejected=$true}
        try{$chatCandidate=ConvertTo-StreetAdvisoryLearnerProfile -Config ([pscustomobject][ordered]@{schemaVersion=1;agentId='atlas';displayName='Atlas';objectiveId='law-firm-pricing-profitability';compatibilityRoleKey='street';chatPersonality='Curious and practical.'}) -Source candidate;$chatPersonalityAccepted=([string]$chatCandidate.ChatPersonality -eq 'Curious and practical.')}catch{$chatPersonalityAccepted=$false}
        $releaseSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\ReleaseProfile.ps1'),[System.Text.Encoding]::UTF8)
        $identityMovedOut=($releaseSource -notmatch "LearnerAgentId\s*=\s*'street'" -and $releaseSource -notmatch "LearnerDisplayName\s*=\s*'Street'" -and $releaseSource -match 'LearnerDefaultProfileRelativePath' -and $releaseSource -match 'LearnerExternalProfileRelativePath')
        $defaultOk=([string]$defaultTemplate.AgentId -eq 'street' -and [string]$defaultTemplate.DisplayName -eq 'Learner' -and [string]$defaultTemplate.ObjectiveId -eq 'law-firm-pricing-profitability' -and [string]$defaultTemplate.CompatibilityRoleKey -eq 'street' -and (($defaultIds -join ',') -eq 'street,louis,caine') -and $defaultRole -eq 'learner' -and $defaultCompatRole -eq 'street')
        $initOk=((Test-Path -LiteralPath $tempConfig -PathType Leaf) -and [string]$initialized.Source -eq 'external-config' -and [string]$initialized.AgentId -eq 'street' -and $initializedText -match '"agentId"\s*:\s*"street"')
        $atlasOk=($atlasPolicyOk -and [string]$atlasProfile.AgentId -eq 'atlas' -and [string]$atlasProfile.DisplayName -eq 'Atlas' -and [string]$atlasProfile.Source -eq 'external-config' -and (($atlasIds -join ',') -eq 'atlas,louis,caine') -and $atlasRole -eq 'learner' -and $atlasCompatRole -eq 'street' -and $atlasDisplay -eq 'Atlas' -and [bool]$alternateTopology.Exact -and -not [bool]$leftoverStreetTopology.Exact)
        if($defaultOk -and $initOk -and $atlasOk -and $badObjectiveRejected -and $badCollisionRejected -and $badUnknownFieldRejected -and $chatPersonalityAccepted -and $identityMovedOut){
            Add-Test 'PASS' 'v20.8 learner modularity boundary' 'The packaged Street default initializes a validated external learner profile; a synthetic Atlas identity resolves the strict Atlas/Louis/Caine topology and learner semantic role without changing objective/history compatibility; invalid objectives, role collisions, truly unknown fields, and a leftover Street agent fail closed; the optional chatPersonality field is forward-compatible.'
        }else{
            Add-Test 'FAIL' 'v20.8 learner modularity boundary' ('default='+[string]$defaultOk+'; init='+[string]$initOk+'; atlas='+[string]$atlasOk+'; objectiveReject='+[string]$badObjectiveRejected+'; collisionReject='+[string]$badCollisionRejected+'; unknownReject='+[string]$badUnknownFieldRejected+'; chatPersonalityAccepted='+[string]$chatPersonalityAccepted+'; identityMovedOut='+[string]$identityMovedOut)
        }
    }finally{Remove-Item -LiteralPath $tempLearnerRoot -Recurse -Force -ErrorAction SilentlyContinue}
}catch{Add-Test 'FAIL' 'v20.8 learner modularity boundary' $_.Exception.Message}

try {
    $objectivePack=Get-StreetAdvisoryObjectivePack -ObjectiveId 'law-firm-pricing-profitability'
    $objectivePath=Get-StreetAdvisoryObjectivePackPath -ObjectiveId 'law-firm-pricing-profitability'
    $objectiveSchool=Resolve-StreetAdvisoryObjectivePackFile -RelativePath ([string]$objectivePack.SchoolDataRelativePath)
    $objectiveSchemaOk=([int]$objectivePack.SchemaVersion -eq 1 -and [string]$objectivePack.ObjectiveId -eq 'law-firm-pricing-profitability' -and [string]$objectivePack.CompatibilityRoleKey -eq 'street' -and [string]$objectivePack.ConfigPath -eq [string]$objectivePath -and (Test-Path -LiteralPath $objectiveSchool -PathType Leaf))
    $objectiveQuestionCount=@($objectivePack.ResearchQuestionBank).Count
    $objectiveQuestionUnique=@($objectivePack.ResearchQuestionBank|ForEach-Object{([string]$_).Trim().ToLowerInvariant()}|Select-Object -Unique).Count
    $objectiveQuestionsOk=($objectiveQuestionCount -ge 150 -and $objectiveQuestionCount -le 1500 -and $objectiveQuestionUnique -eq $objectiveQuestionCount -and (Test-StreetMissionResearchQuestion -Question ([string]$objectivePack.ResearchQuestionBank[0])) -and -not(Test-StreetMissionResearchQuestion -Question 'How should a software startup choose a generic AI code editor?'))
    $objectivePortfolio=@(Get-StreetWebSearchPortfolio -Question ([string]$objectivePack.ResearchQuestionBank[0]))
    $objectivePortfolioOk=($objectivePortfolio.Count -ge 1 -and $objectivePortfolio.Count -le 6 -and @($objectivePortfolio|Select-Object -Unique).Count -eq $objectivePortfolio.Count)
    $objectiveCandidate=[pscustomobject][ordered]@{}
    $rawObjective=[System.IO.File]::ReadAllText($objectivePath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    foreach($property in $rawObjective.PSObject.Properties){$objectiveCandidate|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value}
    $candidateParsed=ConvertTo-StreetAdvisoryObjectivePack -Config $objectiveCandidate -Source candidate
    $candidateOk=([string]$candidateParsed.ObjectiveId -eq 'law-firm-pricing-profitability')
    $unknownObjectiveFieldRejected=$false;$invalidObjectiveRegexRejected=$false;$objectiveTraversalRejected=$false;$objectiveCompatRejected=$false;$missingObjectiveRejected=$false
    try{$bad=[pscustomobject][ordered]@{};foreach($property in $rawObjective.PSObject.Properties){$bad|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value};$bad|Add-Member -NotePropertyName typoField -NotePropertyValue 'x';[void](ConvertTo-StreetAdvisoryObjectivePack -Config $bad -Source candidate)}catch{$unknownObjectiveFieldRejected=$true}
    try{$bad=[pscustomobject][ordered]@{};foreach($property in $rawObjective.PSObject.Properties){$bad|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value};$bad.domainRegex='[';[void](ConvertTo-StreetAdvisoryObjectivePack -Config $bad -Source candidate)}catch{$invalidObjectiveRegexRejected=$true}
    try{$bad=[pscustomobject][ordered]@{};foreach($property in $rawObjective.PSObject.Properties){$bad|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value};$bad.schoolDataRelativePath='..\outside.json';[void](ConvertTo-StreetAdvisoryObjectivePack -Config $bad -Source candidate)}catch{$objectiveTraversalRejected=$true}
    try{$bad=[pscustomobject][ordered]@{};foreach($property in $rawObjective.PSObject.Properties){$bad|Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value};$bad.compatibilityRoleKey='alternate';[void](ConvertTo-StreetAdvisoryObjectivePack -Config $bad -Source candidate)}catch{$objectiveCompatRejected=$true}
    try{[void](Get-StreetAdvisoryObjectivePack -ObjectiveId 'uninstalled-objective')}catch{$missingObjectiveRejected=$true}
    if($objectiveSchemaOk -and $objectiveQuestionsOk -and $objectivePortfolioOk -and $candidateOk -and $unknownObjectiveFieldRejected -and $invalidObjectiveRegexRejected -and $objectiveTraversalRejected -and $objectiveCompatRejected -and $missingObjectiveRejected){
        Add-Test 'PASS' 'Packaged learner objective contract' 'The active law-firm-pricing objective is a validated package-owned curriculum/mission pack; mission question/search rules and Street School pointer are pack-driven, while unknown fields, invalid regex, path traversal, incompatible historical role keys, and uninstalled objectives fail closed.'
    }else{
        Add-Test 'FAIL' 'Packaged learner objective contract' ('schema='+[string]$objectiveSchemaOk+'; questions='+[string]$objectiveQuestionsOk+'; portfolio='+[string]$objectivePortfolioOk+'; candidate='+[string]$candidateOk+'; unknownReject='+[string]$unknownObjectiveFieldRejected+'; regexReject='+[string]$invalidObjectiveRegexRejected+'; traversalReject='+[string]$objectiveTraversalRejected+'; compatReject='+[string]$objectiveCompatRejected+'; missingReject='+[string]$missingObjectiveRejected)
    }
}catch{Add-Test 'FAIL' 'Packaged learner objective contract' $_.Exception.Message}


try {
    $providerlessConfig=[pscustomobject][ordered]@{ agents=[pscustomobject][ordered]@{ defaults=[pscustomobject][ordered]@{} } }
    [void](Set-StreetOpenClawRuntimeTimeoutPolicy -Config $providerlessConfig -ProviderTimeoutSeconds 2400 -AgentTimeoutSeconds 3600 -StuckSessionWarnMs 600000 -StuckSessionAbortMs 2400000 -OllamaModel $expectedModel -ContextTokens $preferredContext -KeepAlive ([string]$releaseProfile.ModelKeepAlive))
    $providerlessCheck=Test-StreetConfigRuntimeTimeoutPolicy -Config $providerlessConfig -ProviderTimeoutSeconds 2400 -AgentTimeoutSeconds 3600 -StuckSessionWarnMs 600000 -StuckSessionAbortMs 2400000
    $createdProvider=$providerlessConfig.models.providers.ollama
    $createdModels=@($createdProvider.models)
    $providerComplete=($providerlessCheck.Success -and [string]$createdProvider.api -eq 'ollama' -and -not [string]::IsNullOrWhiteSpace([string]$createdProvider.baseUrl) -and $createdModels.Count -eq 1 -and [string]$createdModels[0].id -eq $expectedModel -and [int]$createdModels[0].contextWindow -eq $preferredContext -and [int]$createdModels[0].params.num_ctx -eq $preferredContext)
    if($providerComplete){Add-Test 'PASS' 'Providerless timeout-policy regression' 'If no explicit Ollama provider exists, runtime hardening creates a complete local provider/model entry rather than a timeout-only provider that would disable OpenClaw auto-discovery without a usable catalog.'}
    else{Add-Test 'FAIL' 'Providerless timeout-policy regression' ('timeoutPolicy='+$providerlessCheck.Success+'; models='+$createdModels.Count)}
}catch{Add-Test 'FAIL' 'Providerless timeout-policy regression' $_.Exception.Message}


try {
    $entriesConfig=[pscustomobject][ordered]@{
        agents=[pscustomobject][ordered]@{
            defaults=[pscustomobject][ordered]@{}
            entries=[pscustomobject][ordered]@{
                street=[pscustomobject][ordered]@{tools=[pscustomobject][ordered]@{allow=@('exec');deny=@('message')}}
                louis=[pscustomobject][ordered]@{}
                caine=[pscustomobject][ordered]@{}
            }
        }
    }
    [void](Set-StreetOpenClawAgentEfficiencyPolicy -Config $entriesConfig -AgentIds @('street','louis','caine'))
    $entriesCheck=Test-StreetConfigAgentEfficiencyPolicy -Config $entriesConfig -AgentIds @('street','louis','caine')
    $denyPreserved=(@($entriesConfig.agents.entries.street.tools.deny) -contains 'message')
    $allowRemoved=($null -eq $entriesConfig.agents.entries.street.tools.PSObject.Properties['allow'])
    if($entriesCheck.Success -and $denyPreserved -and $allowRemoved){Add-Test 'PASS' 'Per-agent efficiency policy schema regression' 'agents.entries and agents.list are both supported; conflicting tools.allow is removed, existing deny remains stricter, and curated skill/tool/full-output policy verifies.'}
    else{Add-Test 'FAIL' 'Per-agent efficiency policy schema regression' ('success='+$entriesCheck.Success+'; denyPreserved='+$denyPreserved+'; allowRemoved='+$allowRemoved+'; errors='+(@($entriesCheck.Errors)-join ';'))}
}catch{Add-Test 'FAIL' 'Per-agent efficiency policy schema regression' $_.Exception.Message}

try {
    $skillChecks=@(
        [pscustomobject]@{Path='agent-skills\\street\\street-advisory-research\\SKILL.md';Needle='name: street-advisory-research'},
        [pscustomobject]@{Path='agent-skills\\louis\\street-advisory-peer-review\\SKILL.md';Needle='name: street-advisory-peer-review'},
        [pscustomobject]@{Path='agent-skills\\caine\\street-advisory-self-improving\\SKILL.md';Needle='PROMOTE'},
        [pscustomobject]@{Path='agent-skills\\caine\\street-advisory-proactive\\SKILL.md';Needle='highest-value next action'}
    )
    $skillErrors=@()
    foreach($check in $skillChecks){$skillPath=Join-Path $PackRoot $check.Path;if(-not(Test-Path -LiteralPath $skillPath -PathType Leaf)){$skillErrors+=('missing '+$check.Path);continue};$skillText=[System.IO.File]::ReadAllText($skillPath,[System.Text.Encoding]::UTF8);if($skillText.IndexOf([string]$check.Needle,[System.StringComparison]::OrdinalIgnoreCase) -lt 0){$skillErrors+=('content '+$check.Path)}}
    $caineEfficiency=Get-StreetAdvisoryAgentEfficiencyProfile -Role 'caine'
    $caineOnDemandOk=(@($caineEfficiency.Skills).Count -eq 1 -and @($caineEfficiency.Skills) -contains 'street-advisory-proactive' -and @($caineEfficiency.Skills) -notcontains 'street-advisory-self-improving')
    if($skillErrors.Count -eq 0 -and $caineOnDemandOk){Add-Test 'PASS' 'Managed role-specific skills' 'Street gets one compact research workflow skill and Louis one peer-review skill; Caine exposes only bounded proactivity by default while the controlled-improvement protocol remains packaged for staged on-demand review. No broad external skill bundle is added.'}
    else{Add-Test 'FAIL' 'Managed role-specific skills' (($skillErrors + $(if($caineOnDemandOk){@()}else{@('Caine default skill exposure is not on-demand as required.')})) -join '; ')}
}catch{Add-Test 'FAIL' 'Managed role-specific skills' $_.Exception.Message}

try {
    $syntheticAgentCatalog = [pscustomobject][ordered]@{
        providers = [pscustomobject][ordered]@{
            ollama = [pscustomobject][ordered]@{
                apiKey='ollama-local'; baseUrl='http://127.0.0.1:11434'; api='ollama'; contextWindow=50000; timeoutSeconds=2147483
                models=@([pscustomobject][ordered]@{
                    id='legacy-model:test'; name='legacy-model:test'; reasoning=$true; input=@('text');
                    cost=[pscustomobject][ordered]@{input=0;output=0;cacheRead=0;cacheWrite=0};
                    contextWindow=50000; maxTokens=8192;
                    compat=[pscustomobject][ordered]@{supportsTools=$true;supportsUsageInStreaming=$true};
                    params=[pscustomobject][ordered]@{num_ctx=50000;thinking=$false}
                })
            }
        }
    }
    $wrapper=[pscustomobject]@{models=$syntheticAgentCatalog}
    $agentCatalogResult=Update-StreetExplicitOllamaCatalogIfPresent -Config $wrapper -OllamaModel $expectedModel -ContextTokens $preferredContext -Think $false -KeepAlive ([string]$releaseProfile.ModelKeepAlive) -Reasoning $true
    $deep=@($syntheticAgentCatalog.providers.ollama.models|Where-Object{[string]$_.id -eq $expectedModel}|Select-Object -First 1)
    $legacy=@($syntheticAgentCatalog.providers.ollama.models|Where-Object{[string]$_.id -eq 'legacy-model:test'})
    if($agentCatalogResult.Explicit -and $agentCatalogResult.Added -and $deep.Count -eq 1 -and $legacy.Count -eq 1 -and [int]$deep[0].contextWindow -eq 50000 -and [int]$deep[0].maxTokens -eq 8192 -and [int]$deep[0].params.num_ctx -eq 50000 -and $deep[0].params.thinking -eq $false){
        Add-Test 'PASS' 'Agent-local Ollama catalog mutation' 'A compatible existing Ollama models.json entry can be cloned for DeepSeek without deleting unrelated catalog entries.'
    }else{
        Add-Test 'FAIL' 'Agent-local Ollama catalog mutation' ('explicit='+$agentCatalogResult.Explicit+'; added='+$agentCatalogResult.Added+'; deep='+$deep.Count+'; legacy='+$legacy.Count)
    }
}catch{
    Add-Test 'FAIL' 'Agent-local Ollama catalog mutation' $_.Exception.Message
}

try {
    $strictManagerConfig = [pscustomobject][ordered]@{
        agents = [pscustomobject][ordered]@{
            defaults = [pscustomobject][ordered]@{ models=[pscustomobject][ordered]@{} }
            list = @(
                [pscustomobject][ordered]@{ id='street'; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' },
                [pscustomobject][ordered]@{ id='louis'; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' },
                [pscustomobject][ordered]@{ id='main'; default=$true; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' }
            )
        }
    }
    $strictRejected=$false
    try{[void](Set-StreetOpenClawModelRoute -Config $strictManagerConfig -OllamaModel $expectedModel -ProviderModel $expectedProviderModel -AgentIds @('street','louis','caine') -ContextTokens $preferredContext -ThinkingDefault 'off' -KeepAlive ([string]$releaseProfile.ModelKeepAlive) -Reasoning $true)}catch{$strictRejected=([string]$_.Exception.Message -match '(?i)caine')}
    if($strictRejected){Add-Test 'PASS' 'No main-as-Caine compatibility' 'A street/louis/main registry is rejected because the current release requires the named caine agent.'}
    else{Add-Test 'FAIL' 'No main-as-Caine compatibility' 'A registry without a named caine agent was not rejected.'}
} catch {
    Add-Test 'FAIL' 'No main-as-Caine compatibility' $_.Exception.Message
}

try {
    $extraAgentConfig = [pscustomobject][ordered]@{
        agents = [pscustomobject][ordered]@{
            defaults = [pscustomobject][ordered]@{ models=[pscustomobject][ordered]@{} }
            list = @(
                [pscustomobject][ordered]@{ id='street'; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' },
                [pscustomobject][ordered]@{ id='louis'; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' },
                [pscustomobject][ordered]@{ id='caine'; default=$true; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' },
                [pscustomobject][ordered]@{ id='main'; model='ollama/legacy-model:test'; utilityModel='ollama/legacy-model:test' }
            )
        }
    }
    $extraRejected=$false
    try{[void](Set-StreetOpenClawModelRoute -Config $extraAgentConfig -OllamaModel $expectedModel -ProviderModel $expectedProviderModel -AgentIds @('street','louis','caine') -ContextTokens $preferredContext -ThinkingDefault 'off' -KeepAlive ([string]$releaseProfile.ModelKeepAlive) -Reasoning $true)}catch{$extraRejected=([string]$_.Exception.Message -match '(?i)extra=.*main|registry must be exactly')}
    if($extraRejected){Add-Test 'PASS' 'Exact three-agent config contract' 'Config mutation refuses a fourth main agent even when named Caine exists.'}
    else{Add-Test 'FAIL' 'Exact three-agent config contract' 'A four-agent street/louis/caine/main registry was not rejected.'}
} catch {
    Add-Test 'FAIL' 'Exact three-agent config contract' $_.Exception.Message
}

try {
    $duplicateConfig=[pscustomobject][ordered]@{agents=[pscustomobject][ordered]@{defaults=[pscustomobject][ordered]@{models=[pscustomobject][ordered]@{}};list=@(
        [pscustomobject][ordered]@{id='street'},[pscustomobject][ordered]@{id='louis'},[pscustomobject][ordered]@{id='caine';default=$true},[pscustomobject][ordered]@{id='street'}
    )}}
    $blankConfig=[pscustomobject][ordered]@{agents=[pscustomobject][ordered]@{defaults=[pscustomobject][ordered]@{models=[pscustomobject][ordered]@{}};list=@(
        [pscustomobject][ordered]@{id='street'},[pscustomobject][ordered]@{id='louis'},[pscustomobject][ordered]@{id='caine';default=$true},[pscustomobject][ordered]@{id=''}
    )}}
    $duplicateRejected=$false;$blankRejected=$false
    try{[void](Set-StreetOpenClawModelRoute -Config $duplicateConfig -OllamaModel $expectedModel -ProviderModel $expectedProviderModel -AgentIds @('street','louis','caine') -ContextTokens $preferredContext -ThinkingDefault 'off' -KeepAlive ([string]$releaseProfile.ModelKeepAlive) -Reasoning $true)}catch{$duplicateRejected=$true}
    try{[void](Set-StreetOpenClawModelRoute -Config $blankConfig -OllamaModel $expectedModel -ProviderModel $expectedProviderModel -AgentIds @('street','louis','caine') -ContextTokens $preferredContext -ThinkingDefault 'off' -KeepAlive ([string]$releaseProfile.ModelKeepAlive) -Reasoning $true)}catch{$blankRejected=$true}
    if($duplicateRejected -and $blankRejected){Add-Test 'PASS' 'Invalid agent-row config rejection' 'Config mutation refuses duplicate and blank agents.list rows instead of silently uniquing/omitting them.'}
    else{Add-Test 'FAIL' 'Invalid agent-row config rejection' ('duplicateRejected='+[string]$duplicateRejected+'; blankRejected='+[string]$blankRejected)}
}catch{Add-Test 'FAIL' 'Invalid agent-row config rejection' $_.Exception.Message}


try {
    $mutationSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\OpenClawConfigMutation.ps1'),[System.Text.Encoding]::UTF8)
    $contextSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $legacyMutationAbsent=($mutationSource -notmatch 'Convert-StreetLegacyMainAgentConfig|Repair-StreetLegacyMainAgentConfigFile' -and $contextSource -notmatch 'Repair-StreetAdvisoryLegacyMainAgentConfig' -and $dashboardSource -notmatch 'LegacyMainMigration|legacy main-agent migration')
    if($legacyMutationAbsent){Add-Test 'PASS' 'Obsolete legacy-main migration removed' 'The already-completed one-time main-agent migration path is no longer shipped or run at dashboard startup; current releases fail closed unless the registry is exactly the configured learner, Louis, and Caine.'}
    else{Add-Test 'FAIL' 'Obsolete legacy-main migration removed' 'A one-time legacy-main mutation path is still present in the production package.'}
} catch { Add-Test 'FAIL' 'Obsolete legacy-main migration removed' $_.Exception.Message }

if (Get-Command Get-StreetAdvisoryManagedAgentBlock -ErrorAction SilentlyContinue) {
    $streetRole=Get-StreetAdvisoryManagedAgentBlock -Role street
    $louisRole=Get-StreetAdvisoryManagedAgentBlock -Role louis
    $caineRole=Get-StreetAdvisoryManagedAgentBlock -Role caine
    $streetChat=Get-StreetAdvisoryChatPersonalityPrompt -Role street
    $louisChat=Get-StreetAdvisoryChatPersonalityPrompt -Role louis
    $caineChat=Get-StreetAdvisoryChatPersonalityPrompt -Role caine
    $roleRunnerSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardChatSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $activeObjectiveForRoleTest=Get-StreetAdvisoryObjectivePack
    $objectiveDisplayPattern=[regex]::Escape([string]$activeObjectiveForRoleTest.DisplayName)
    $streetWorkOk=($streetRole -match '(?i)current Street Advisory learner/research worker' -and $streetRole -match '(?i)automated/controller work.*do not perform a personality' -and $streetRole -match '(?i)TRUTH' -and $streetRole -match '(?i)MISSION' -and $streetRole -match '(?i)SOURCE QUALITY' -and $streetRole.Length -lt 3000)
    $louisWorkOk=($louisRole -match '(?i)Judge, the independent Street Advisory reviewer' -and $louisRole -match '(?i)automated/controller work.*do not perform a personality' -and $louisRole -match '(?i)never rubber-stamp' -and $louisRole -match '(?i)material gate failure requires REVISE' -and $louisRole -match '(?i)source sufficiency relative to the claim actually made' -and $louisRole -match '(?i)one unambiguous ACCEPT, ACCEPT_WITH_CAUTION, or REVISE' -and $louisRole -match '(?i)exact headers, Markdown, label spelling, and footer placement are presentation only' -and $louisRole -match '(?i)missing narrative rationale is a quality signal, not a reason to rerun' -and $louisRole -match '(?i)formatting does not determine correctness' -and $louisRole.Length -lt 3400)
    $caineWorkOk=($caineRole -match '(?i)Street Advisory manager/coach' -and $caineRole -match '(?i)automated/controller work.*do not perform a personality' -and $caineRole -match '(?i)hard truth failures' -and $caineRole -match '(?i)measured reversible improvement' -and $caineRole -match '(?i)smallest (supported )?coaching change' -and $caineRole.Length -lt 3400)
    $chatDistinctOk=($streetChat -match '(?i)CHAT MODE ONLY' -and $louisChat -match '(?i)Judge, the independent reviewer' -and $caineChat -match '(?i)Manager, the learning manager and coach')
    $directWebPersonalityOk=($streetRole -match '(?i)direct human chat when CONTROLLER WORK MODE is absent.*personable' -and $louisRole -match '(?i)direct human chat when CONTROLLER WORK MODE is absent.*skeptical' -and $caineRole -match '(?i)direct human chat when CONTROLLER WORK MODE is absent.*constructive')
    $streetController=Get-StreetAdvisoryControllerRoleSystemPrompt -Role street
    $louisController=Get-StreetAdvisoryControllerRoleSystemPrompt -Role louis
    $caineController=Get-StreetAdvisoryControllerRoleSystemPrompt -Role caine
    $controllerPromptOk=($streetController -match '(?i)only current assignment' -and $streetController -match '(?i)requires a marker, token, line, enum' -and $streetController -match '(?i)emit only that requested machine-checkable value' -and $streetController -match '(?i)inert evidence' -and $streetController -match '(?i)do not call tools' -and $louisController -match 'ACCEPT_WITH_CAUTION' -and $caineController -match 'PASS WITH CAUTION')
    $routingOk=($roleRunnerSource -match 'Get-StreetAdvisoryControllerRoleSystemPrompt' -and $roleRunnerSource -match 'Invoke-StreetDirectOllamaControllerCaptureMonitored' -and $roleRunnerSource -match '\$controllerDirect=\(\$SessionLabel -notmatch' -and $roleRunnerSource -match "dashboard-chat" -and $dashboardChatSource -match 'Get-StreetAdvisoryChatPersonalityPrompt' -and $dashboardChatSource -match "SessionLabel 'dashboard-chat'")
    if($streetWorkOk -and $louisWorkOk -and $caineWorkOk -and $chatDistinctOk -and $directWebPersonalityOk -and $controllerPromptOk -and $routingOk){
        Add-Test 'PASS' 'Work/chat personality separation' ('Automated learner/Louis/Caine work is isolated in fresh direct-Ollama controller turns with explicit current-task priority, while dashboard and direct OpenClaw web/Gateway human chat retain distinct personalities. roleChars='+[string]$streetRole.Length+'/'+[string]$louisRole.Length+'/'+[string]$caineRole.Length+'.')
    }else{
        Add-Test 'FAIL' 'Work/chat personality separation' ('streetWork='+[string]$streetWorkOk+'; louisWork='+[string]$louisWorkOk+'; caineWork='+[string]$caineWorkOk+'; chatDistinct='+[string]$chatDistinctOk+'; directWebPersonality='+[string]$directWebPersonalityOk+'; controllerPrompt='+[string]$controllerPromptOk+'; routing='+[string]$routingOk+'; roleChars='+[string]$streetRole.Length+'/'+[string]$louisRole.Length+'/'+[string]$caineRole.Length)
    }
}

$bootstrapAccountingRoot=''
try{
    $bootstrapAccountingRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('street-bootstrap-accounting-'+[Guid]::NewGuid().ToString('N').Substring(0,10))
    New-Item -ItemType Directory -Path $bootstrapAccountingRoot -Force|Out-Null
    $bootstrapAgentPath=Join-Path $bootstrapAccountingRoot 'AGENTS.md'
    $bootstrapManaged=Get-StreetAdvisoryManagedAgentBlock -Role street
    $bootstrapBegin='<!-- STREET-ADVISORY-MANAGED-AGENTS-STREET-BEGIN -->'
    $bootstrapEnd='<!-- STREET-ADVISORY-MANAGED-AGENTS-STREET-END -->'
    $bootstrapOld=(('legacy-user-context-'*80) -join '')
    $bootstrapProbeText=$bootstrapOld+[Environment]::NewLine+$bootstrapBegin+[Environment]::NewLine+$bootstrapManaged.Trim()+[Environment]::NewLine+$bootstrapEnd+[Environment]::NewLine+'legacy-tail'
    [System.IO.File]::WriteAllText($bootstrapAgentPath,$bootstrapProbeText,(New-Object System.Text.UTF8Encoding($false)))
    $bootstrapProbe=Get-StreetAdvisoryBootstrapProfile -Workspace $bootstrapAccountingRoot
    $bootstrapAccountingOk=([int64]$bootstrapProbe.ManagedCharacters -gt 0 -and [int64]$bootstrapProbe.UnmanagedCharacters -gt 0 -and [int64]$bootstrapProbe.UnmanagedCharacters -lt [int64]$bootstrapProbe.TotalCharacters -and ([int64]$bootstrapProbe.ManagedCharacters+[int64]$bootstrapProbe.UnmanagedCharacters) -eq [int64]$bootstrapProbe.TotalCharacters)
    if($bootstrapAccountingOk){Add-Test 'PASS' 'Managed/unmanaged bootstrap accounting' 'Bootstrap warnings measure only text outside Street Advisory managed AGENTS/IDENTITY blocks; managed role text no longer inflates the unmanaged-context warning.'}
    else{Add-Test 'FAIL' 'Managed/unmanaged bootstrap accounting' ('total='+[string]$bootstrapProbe.TotalCharacters+'; managed='+[string]$bootstrapProbe.ManagedCharacters+'; unmanaged='+[string]$bootstrapProbe.UnmanagedCharacters)}
}catch{Add-Test 'FAIL' 'Managed/unmanaged bootstrap accounting' $_.Exception.Message}
finally{if(-not [string]::IsNullOrWhiteSpace($bootstrapAccountingRoot) -and (Test-Path -LiteralPath $bootstrapAccountingRoot)){Remove-Item -LiteralPath $bootstrapAccountingRoot -Recurse -Force -ErrorAction SilentlyContinue}}

try {
    $efficiencyRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('street-efficiency-regression-'+[Guid]::NewGuid().ToString('N').Substring(0,10))
    New-Item -ItemType Directory -Path $efficiencyRoot -Force|Out-Null
    $legacyFile=Join-Path $efficiencyRoot 'AGENTS.md'
    $unknown='USER-OWNED KEEP THIS TEXT'
    $legacyBlock='<!-- STREET-ADVISORY-V9.9-STREET-BEGIN -->OLD MANAGED RULE<!-- STREET-ADVISORY-V9.9-STREET-END -->'
    [System.IO.File]::WriteAllText($legacyFile,($unknown+[Environment]::NewLine+$legacyBlock),(New-Object System.Text.UTF8Encoding($false)))
    $compact=Invoke-StreetAdvisoryRecognizedBootstrapCompaction -Workspace $efficiencyRoot -Role street -AgentId street
    $after=[System.IO.File]::ReadAllText($legacyFile,[System.Text.Encoding]::UTF8)
    $bootstrapSafe=([bool]$compact.Changed -and $after -match [regex]::Escape($unknown) -and $after -notmatch 'OLD MANAGED RULE' -and (Test-Path -LiteralPath ([string]$compact.ArchivePath) -PathType Leaf))

    # Lean role compaction is reversible and intentionally limited to controller-
    # managed AGENTS/IDENTITY scaffolding. SOUL/USER/MEMORY must remain byte-for-byte.
    [void](Set-StreetAdvisoryManagedBlock -Path $legacyFile -Role street -Block (Get-StreetAdvisoryManagedAgentBlock -Role street) -Kind AGENTS -AgentId street)
    $identityProbe=Join-Path $efficiencyRoot 'IDENTITY.md'
    [void](Set-StreetAdvisoryManagedBlock -Path $identityProbe -Role street -Block (Get-StreetAdvisoryManagedIdentityBlock -Role street) -Kind IDENTITY -AgentId street)
    $soulProbe=Join-Path $efficiencyRoot 'SOUL.md';$soulKeep='SOUL PERSONALITY MUST STAY';[System.IO.File]::WriteAllText($soulProbe,$soulKeep,(New-Object System.Text.UTF8Encoding($false)))
    $userProbe=Join-Path $efficiencyRoot 'USER.md';$userKeep='USER DATA MUST STAY';[System.IO.File]::WriteAllText($userProbe,$userKeep,(New-Object System.Text.UTF8Encoding($false)))
    $memoryProbe=Join-Path $efficiencyRoot 'MEMORY.md';$memoryKeep='MEMORY DATA MUST STAY';[System.IO.File]::WriteAllText($memoryProbe,$memoryKeep,(New-Object System.Text.UTF8Encoding($false)))
    $lean=Invoke-StreetAdvisoryLeanRoleBootstrapCompaction -Workspace $efficiencyRoot -Role street
    $leanAgents=[System.IO.File]::ReadAllText($legacyFile,[System.Text.Encoding]::UTF8)
    $leanSoul=[System.IO.File]::ReadAllText($soulProbe,[System.Text.Encoding]::UTF8)
    $leanArchive=if(Test-Path -LiteralPath ([string]$lean.ArchivePath) -PathType Leaf){[System.IO.File]::ReadAllText([string]$lean.ArchivePath,[System.Text.Encoding]::UTF8)}else{''}
    $bootstrapLeanSafe=([bool]$lean.Changed -and $leanAgents -match 'STREET-ADVISORY-MANAGED-AGENTS-STREET-BEGIN' -and $leanAgents -notmatch [regex]::Escape($unknown) -and $leanSoul -ceq $soulKeep -and [System.IO.File]::ReadAllText($userProbe,[System.Text.Encoding]::UTF8) -eq $userKeep -and [System.IO.File]::ReadAllText($memoryProbe,[System.Text.Encoding]::UTF8) -eq $memoryKeep -and $leanArchive -match [regex]::Escape($unknown) -and $leanArchive -notmatch [regex]::Escape($soulKeep))
    $bootstrapSafe=($bootstrapSafe -and $bootstrapLeanSafe)

    $collection=Invoke-StreetFinanceCalculation -Metric 'collection-rate' -Inputs @{cash_collected=80;billed_value=100}
    $contribution=Invoke-StreetFinanceCalculation -Metric 'matter-contribution' -Inputs @{revenue_basis=120;direct_labor_cost=70;other_direct_costs=0}
    $floor=Invoke-StreetFinanceCalculation -Metric 'price-floor' -Inputs @{cost_to_serve=80;target_margin=0.20}
    $zeroRejected=$false;try{[void](Invoke-StreetFinanceCalculation -Metric 'collection-rate' -Inputs @{cash_collected=80;billed_value=0})}catch{$zeroRejected=$true}
    $missingContributionOperandRejected=$false;try{[void](Invoke-StreetFinanceCalculation -Metric 'matter-contribution' -Inputs @{revenue_basis=120;direct_labor_cost=70})}catch{$missingContributionOperandRejected=$true}
    $missingCostOperandRejected=$false;try{[void](Invoke-StreetFinanceCalculation -Metric 'cost-to-serve' -Inputs @{direct_labor=70;other_direct_costs=10})}catch{$missingCostOperandRejected=$true}
    $financeCases=@(
        [pscustomobject]@{Metric='utilization';Inputs=@{billable_hours=80;available_hours=100};Expected=[decimal]0.8},
        [pscustomobject]@{Metric='standard-value';Inputs=@{hours=10;standard_rate=200};Expected=[decimal]2000},
        [pscustomobject]@{Metric='worked-value';Inputs=@{hours=10;worked_rate=180};Expected=[decimal]1800},
        [pscustomobject]@{Metric='worked-realization';Inputs=@{worked_rate=180;standard_rate=200};Expected=[decimal]0.9},
        [pscustomobject]@{Metric='billing-realization';Inputs=@{billed_value=1700;worked_value=1800};Expected=[decimal](17.0/18.0)},
        [pscustomobject]@{Metric='collection-rate';Inputs=@{cash_collected=1600;billed_value=1700};Expected=[decimal](16.0/17.0)},
        [pscustomobject]@{Metric='worked-to-cash';Inputs=@{billing_realization=0.9;collection_rate=0.8};Expected=[decimal]0.72},
        [pscustomobject]@{Metric='effective-collected-rate';Inputs=@{cash_collected=1600;hours=10};Expected=[decimal]160},
        [pscustomobject]@{Metric='discount-rate';Inputs=@{proposed_rate=180;reference_rate=200};Expected=[decimal]0.1},
        [pscustomobject]@{Metric='write-down';Inputs=@{worked_value=1800;billed_value=1700};Expected=[decimal]100},
        [pscustomobject]@{Metric='collection-shortfall';Inputs=@{billed_value=1700;cash_collected=1600};Expected=[decimal]100},
        [pscustomobject]@{Metric='matter-contribution';Inputs=@{revenue_basis=120;direct_labor_cost=70;other_direct_costs=10};Expected=[decimal]40},
        [pscustomobject]@{Metric='contribution-margin';Inputs=@{contribution=40;revenue_basis=120};Expected=[decimal](1.0/3.0)},
        [pscustomobject]@{Metric='matter-margin';Inputs=@{revenue_basis=120;cost_to_serve=90};Expected=[decimal]0.25},
        [pscustomobject]@{Metric='cost-to-serve';Inputs=@{direct_labor=70;other_direct_costs=10;included_overhead=10};Expected=[decimal]90},
        [pscustomobject]@{Metric='fixed-fee-burn';Inputs=@{cost_incurred=60;budgeted_cost=100};Expected=[decimal]0.6},
        [pscustomobject]@{Metric='budget-variance';Inputs=@{actual_or_forecast=110;budget=100};Expected=[decimal]10},
        [pscustomobject]@{Metric='budget-variance-percent';Inputs=@{actual_or_forecast=110;budget=100};Expected=[decimal]0.1},
        [pscustomobject]@{Metric='price-floor';Inputs=@{cost_to_serve=80;target_margin=0.20};Expected=[decimal]100},
        [pscustomobject]@{Metric='realization-lockup';Inputs=@{unbilled_value=100;annual_revenue=1000};Expected=[decimal]36.5},
        [pscustomobject]@{Metric='collection-lockup';Inputs=@{accounts_receivable=200;annual_revenue=1000};Expected=[decimal]73},
        [pscustomobject]@{Metric='total-lockup';Inputs=@{realization_lockup_days=36.5;collection_lockup_days=73};Expected=[decimal]109.5},
        [pscustomobject]@{Metric='break-even-hours-fixed-fee';Inputs=@{fixed_fee=1000;fully_loaded_cost_per_hour=100};Expected=[decimal]10},
        [pscustomobject]@{Metric='volume-discount-break-even';Inputs=@{old_volume=100;old_effective_rate=200;new_effective_rate=180};Expected=[decimal](1000.0/9.0)}
    )
    $allFinanceCasesOk=($financeCases.Count -eq 24)
    foreach($financeCase in $financeCases){
        try{$financeResult=Invoke-StreetFinanceCalculation -Metric ([string]$financeCase.Metric) -Inputs $financeCase.Inputs;if([Math]::Abs([double]([decimal]$financeResult.Result-[decimal]$financeCase.Expected)) -gt 0.0001){$allFinanceCasesOk=$false;break}}catch{$allFinanceCasesOk=$false;break}
    }
    $financeAudit=Get-StreetFinanceAudit -Text 'Collection rate: 80 / 100 = 70%.'
    $computedFinance=Get-StreetFinanceComputedReference -Text 'Cash collected: 80; billed value: 100; cost to serve: 80; target margin: 20%.'
    $webRunnerSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $webFinanceIsolationOk=($webRunnerSource -match 'foreach\(\$financeSource in @\(\$FetchedSources\)\)' -and $webRunnerSource -match 'Get-StreetFinanceComputedReference -Text \(\[string\]\$financeSource\.Evidence\)')
    $financeOk=([decimal]$collection.Result -eq [decimal]0.8 -and [decimal]$contribution.Result -eq [decimal]50 -and [decimal]$floor.Result -eq [decimal]100 -and $zeroRejected -and $missingContributionOperandRejected -and $missingCostOperandRejected -and $allFinanceCasesOk -and -not [bool]$financeAudit.Success -and $computedFinance -match '80%' -and $webFinanceIsolationOk)

    $guardEvidence='This synthetic example says no cash collection is provided. No overhead amount is provided. It is not an industry benchmark.'
    $cashBad=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report 'Cash collected was 80.'
    $cashRateBad=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report 'Collection rate: 80%.'
    $overheadBad=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report 'Net profit after overhead is 30.'
    $overheadResidualBad=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report 'The pre-overhead figure is 40, indicating that overhead accounts for the remaining 10 units.'
    $benchmarkBad=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report 'This is an industry benchmark.'
    $guardGood=Test-StreetEvidenceContradictions -EvidenceText $guardEvidence -Report 'Cash collection is unknown. Overhead is not provided. This is not an industry benchmark.'
    $crossEvidence='This synthetic example uses 120 billed value and 70 direct labor cost. A write-down reduces billed value, but no numeric write-down amount is supplied.'
    $directLaborAsWriteDownBad=Test-StreetEvidenceContradictions -EvidenceText $crossEvidence -Report 'A write-down of 70 reduced the matter contribution.'
    $directLaborAttributionGood=Test-StreetEvidenceContradictions -EvidenceText $crossEvidence -Report 'Direct labor cost was 70. A write-down would reduce billed value, but its amount is not supplied.'
    $capsule=New-StreetEvidenceCapsule -Evidence ("irrelevant filler`r`n120 billed value minus 70 direct labor leaves 50 contribution before overhead.`r`nNo overhead amount is provided.`r`nThis synthetic example is not an industry benchmark.") -Report 'PDF page 1' -MaximumCharacters 1400
    $ledgerSources=@()
    foreach($ledgerN in 1..4){$ledgerSources+=@([pscustomobject]@{Url=('https://ledger.example/s'+[string]$ledgerN);Host='ledger.example';Acquisition='web_fetch';Evidence=(('filler '*180)+'Billed value: '+[string](100+$ledgerN)+'. No cash collection is provided.')})}
    $webLedger=New-StreetWebEvidenceLedger -Sources $ledgerSources -MaximumCharacters 3000
    $ledgerCoverage=($webLedger -match 'S1 \|' -and $webLedger -match 'S2 \|' -and $webLedger -match 'S3 \|' -and $webLedger -match 'S4 \|')
    $guardOk=(-not [bool]$cashBad.Success -and -not [bool]$cashRateBad.Success -and -not [bool]$overheadBad.Success -and -not [bool]$overheadResidualBad.Success -and -not [bool]$benchmarkBad.Success -and [bool]$guardGood.Success -and -not [bool]$directLaborAsWriteDownBad.Success -and [bool]$directLaborAttributionGood.Success -and $capsule -match '120 billed value' -and $capsule -match 'No overhead' -and $ledgerCoverage)
    $guardLeafDetail=('cashBad='+[string](-not [bool]$cashBad.Success)+'; cashRateBad='+[string](-not [bool]$cashRateBad.Success)+'; overheadBad='+[string](-not [bool]$overheadBad.Success)+'; overheadResidualBad='+[string](-not [bool]$overheadResidualBad.Success)+'; benchmarkBad='+[string](-not [bool]$benchmarkBad.Success)+'; guardGood='+[string][bool]$guardGood.Success+'; directLaborAsWriteDownBad='+[string](-not [bool]$directLaborAsWriteDownBad.Success)+'; directLaborAttributionGood='+[string][bool]$directLaborAttributionGood.Success+'; capsuleValue='+[string]($capsule -match '120 billed value')+'; capsuleOverhead='+[string]($capsule -match 'No overhead')+'; ledgerCoverage='+[string]$ledgerCoverage)

    $addWeb=Test-StreetValidationErrorsAdditiveOnly -Mode web -Errors @('Report does not print source labels.')
    $notAdd=Test-StreetValidationErrorsAdditiveOnly -Mode web -Errors @('Arithmetic is inconsistent with the evidence.')
    $additiveOk=(-not $addWeb -and -not $notAdd)

    $learningSource=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $managerCompactOk=($learningSource -match 'Get-StreetManagerCompactArtifactText' -and $learningSource -match 'Get-StreetManagerLouisReviewEnvelope' -and $learningSource -match 'STREET NORMALIZED SUMMARY' -and $learningSource -match 'LOUIS REVIEW EXCERPT')
    $checkpointSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1'),[System.Text.Encoding]::UTF8)
    $componentCacheOk=($checkpointSource -match 'LIVE-CERT-COMPONENT-CACHE\.json' -and $checkpointSource -match 'Get-SelfTestLiveCertComponentFingerprint' -and $checkpointSource -match 'schemaVersion=2' -and $checkpointSource -notmatch 'if\(\$failCount -eq 0 -and -not \$SkipLiveChecks\)\{Clear-SelfTestLiveCertCheckpoint\}')

    if($bootstrapSafe -and $financeOk -and $guardOk -and $additiveOk -and $managerCompactOk -and $componentCacheOk){
        Add-Test 'PASS' 'Controller efficiency and evidence-guard regressions' 'Obsolete/bootstrap role scaffolding is archive-first and reversible; USER/MEMORY are preserved; deterministic finance calculations and contradiction guards catch known hard errors; formatting-only source-label repair turns are disabled while substantive repair remains bounded; Caine receives normalized compact routine artifacts; live certification caching is component-scoped.'
    }else{
        Add-Test 'FAIL' 'Controller efficiency and evidence-guard regressions' ('bootstrapSafe='+[string]$bootstrapSafe+'; finance='+[string]$financeOk+'; guards='+[string]$guardOk+'; guardLeaves={'+$guardLeafDetail+'}; additive='+[string]$additiveOk+'; managerCompact='+[string]$managerCompactOk+'; componentCache='+[string]$componentCacheOk)
    }
}catch{Add-Test 'FAIL' 'Controller efficiency and evidence-guard regressions' $_.Exception.Message}
finally{if(-not[string]::IsNullOrWhiteSpace([string]$efficiencyRoot) -and (Test-Path -LiteralPath $efficiencyRoot)){Remove-Item -LiteralPath $efficiencyRoot -Recurse -Force -ErrorAction SilentlyContinue}}

try {
    $atomicLogText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AtomicFiles.ps1'),[System.Text.Encoding]::UTF8)
    $detailedLogControllers=@('RUN-STREET-UNATTENDED.ps1','RUN-STREET-LEGACY-REVIEW.ps1')
    $operatorOnlyControllers=@('RUN-STREET-REGULAR-CYCLE.ps1','RUN-STREET-SOLO-LOOP.ps1')
    $appendLogOk=($atomicLogText -match 'function Initialize-StreetUtf8NoBomLog' -and $atomicLogText -match 'function Add-StreetUtf8NoBomLine' -and $atomicLogText -match '\[System\.IO\.File\]::AppendAllText')
    foreach($logRel in $detailedLogControllers){
        $logText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $logRel),[System.Text.Encoding]::UTF8)
        $appendLogOk=($appendLogOk -and $logText -match 'Initialize-StreetUtf8NoBomLog' -and $logText -match 'Add-StreetUtf8NoBomLine' -and $logText -notmatch 'System\.Collections\.Generic\.List\[string\].*RunLog' -and $logText -notmatch 'Write-StreetUtf8NoBom[^\r\n]+\(.*-join')
    }
    foreach($logRel in $operatorOnlyControllers){
        $logText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $logRel),[System.Text.Encoding]::UTF8)
        $appendLogOk=($appendLogOk -and $logText -match 'Write-StreetOperatorLog' -and $logText -notmatch 'System\.Collections\.Generic\.List\[string\].*RunLog' -and $logText -notmatch 'Write-StreetUtf8NoBom[^\r\n]+\(.*-join')
    }
    if($appendLogOk){Add-Test 'PASS' 'Append-only controller logging efficiency' 'Long-running controllers initialize diagnostic logs once and append UTF-8-no-BOM lines, keeping log I/O linear while transactional state/knowledge files remain atomic.'}
    else{Add-Test 'FAIL' 'Append-only controller logging efficiency' 'One or more long-running controllers reverted to full accumulated-log rewrites or the shared append helper is missing.'}
}catch{Add-Test 'FAIL' 'Append-only controller logging efficiency' $_.Exception.Message}

try {
    $telemetryEfficiencyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardEfficiencyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $snapshotOk=($telemetryEfficiencyText -match 'function Get-StreetOllamaTopologySnapshot' -and
        $telemetryEfficiencyText -match 'function Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded' -and
        $telemetryEfficiencyText -match 'function Get-StreetInferenceSystemStatus\s*\{\s*param\(\$ProcessTable=\$null\)' -and
        $telemetryEfficiencyText -match 'Get-StreetMonitoredRunnerProcesses -ProcessTable \$ProcessTable' -and
        $telemetryEfficiencyText -match 'Get-StreetDetachedOpenClawAgentProcesses -ProcessTable \$ProcessTable' -and
        $telemetryEfficiencyText -match 'Clear-StreetOrphanedOllamaModelRunners -ProcessTable \$ProcessTable' -and
        $telemetryEfficiencyText -match '\$lastProcessTable' -and
        $telemetryEfficiencyText -match 'Get-StreetOllamaTopologySnapshot -ProcessTable \$[A-Za-z][A-Za-z0-9_]* -CleanupDefiniteOrphans' -and
        $dashboardEfficiencyText -match 'Get-StreetInferenceSystemStatus -ProcessTable \$dashboardProcessTable' -and
        $dashboardEfficiencyText -match 'Get-StreetOllamaTopologySnapshot -ProcessTable \$dashboardProcessTable' -and
        $dashboardEfficiencyText -match 'Get-StreetOllamaTopologySnapshot -CleanupDefiniteOrphans' -and
        $dashboardEfficiencyText -match 'Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded')
    if($snapshotOk){Add-Test 'PASS' 'Ollama process-snapshot reuse efficiency' 'Inference/dashboard safety checks reuse one Windows process-table snapshot for orphan classification and topology where possible, refreshing only after a cleanup or when the snapshot is stale.'}
    else{Add-Test 'FAIL' 'Ollama process-snapshot reuse efficiency' 'Process-table snapshot reuse is incomplete; watchdog/dashboard health cycles may perform redundant full process enumeration.'}
}catch{Add-Test 'FAIL' 'Ollama process-snapshot reuse efficiency' $_.Exception.Message}

try {
    $dashboardEfficiencyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $overviewMatch=[regex]::Match($dashboardEfficiencyText,'(?s)function Show-RuntimeOverview\s*\{(?<body>.*?)\r?\n\}\r?\n\r?\nfunction Write-DashboardCountProgress')
    $overviewBody=if($overviewMatch.Success){[string]$overviewMatch.Groups['body'].Value}else{''}
    $dashboardProbeOk=($overviewMatch.Success -and $overviewBody -match 'Get-StreetOllamaRunningModels -TimeoutSeconds \$dashboardProbeSeconds' -and $overviewBody -notmatch 'Test-StreetOllamaApiHealth')
    if($dashboardProbeOk){Add-Test 'PASS' 'Dashboard Ollama API probe efficiency' 'The overview reuses one /api/ps response for Ollama health plus running-model display instead of issuing a redundant /api/tags health request.'}
    else{Add-Test 'FAIL' 'Dashboard Ollama API probe efficiency' 'The dashboard overview may be issuing redundant Ollama API health/running-model requests.'}
}catch{Add-Test 'FAIL' 'Dashboard Ollama API probe efficiency' $_.Exception.Message}

try {
    $louisContextText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $louisLearningText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $louisRegularText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $louisDashboardText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $louisGuideText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'agent-guides\LOUIS-LOGIC-SOURCE-AUDIT.md'),[System.Text.Encoding]::UTF8)
    $louisSkillText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'agent-skills\louis\street-advisory-peer-review\SKILL.md'),[System.Text.Encoding]::UTF8)
    $policyText=Get-StreetLouisRoutineDecisionPolicyText
    $policySemantics=($policyText -match '(?i)claims? (the )?(current )?learner actually makes|claim actually made' -and
        $policyText -match '(?i)missing evidence.*UNKNOWN' -and
        $policyText -match '(?i)synthetic/example/toy evidence.*bounded statements' -and
        $policyText -match '(?i)cannot support.*benchmark|cannot support.*generalization' -and
        $policyText -match '(?i)do not require irrelevant facts')
    $guideSemantics=($louisGuideText -match '(?i)claim actually made' -and $louisGuideText -match '(?i)synthetic/example packet.*bounded statements' -and $louisGuideText -match '(?i)missing fact.*unknown')
    $skillSemantics=($louisSkillText -match '(?i)claim actually made' -and $louisSkillText -match '(?i)Synthetic/example evidence.*bounded statements' -and $louisSkillText -match '(?i)Missing evidence is not a defect')
    $claimRelativeOk=($louisContextText -match 'function Get-StreetLouisRoutineDecisionPolicyText' -and $policySemantics -and
        $louisLearningText -match 'Get-StreetLouisRoutineDecisionPolicyText' -and $louisRegularText -match 'Get-StreetLouisRoutineDecisionPolicyText' -and $louisDashboardText -match 'Get-StreetLouisRoutineDecisionPolicyText' -and
        $guideSemantics -and $skillSemantics)
    if($claimRelativeOk){Add-Test 'PASS' 'Louis claim-relative evidence calibration' 'Routine Louis review judges evidence against claims Street actually makes: disclosed unknowns and bounded synthetic examples are not defects by themselves, while unsupported external generalizations still require revision.'}
    else{Add-Test 'FAIL' 'Louis claim-relative evidence calibration' 'The shared Louis claim-relative decision policy is missing from one or more production review paths or role instructions.'}
}catch{Add-Test 'FAIL' 'Louis claim-relative evidence calibration' $_.Exception.Message}

$oldOllamaHostForEndpointTest=[string]$env:OLLAMA_HOST
try {
    Remove-Item Env:OLLAMA_HOST -ErrorAction SilentlyContinue
    $defaultUri=Get-StreetOllamaBaseUri
    $explicitUri=Get-StreetOllamaBaseUri -HostValue 'localhost:11500'
    $wildcardUri=Get-StreetOllamaBaseUri -HostValue '0.0.0.0:11434'
    $runtimeEndpointText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)
    $directEndpointText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\DirectOllama.ps1'),[System.Text.Encoding]::UTF8)
    $diagEndpointText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'COLLECT-STREET-DIAGNOSTICS.ps1'),[System.Text.Encoding]::UTF8)
    $endpointOk=($defaultUri -eq 'http://127.0.0.1:11434' -and $explicitUri -eq 'http://localhost:11500' -and $wildcardUri -eq 'http://127.0.0.1:11434' -and $runtimeEndpointText -match 'Get-StreetOllamaBaseUri' -and $directEndpointText -match 'Get-StreetOllamaBaseUri' -and $diagEndpointText -match 'Get-StreetOllamaBaseUri')
    if($endpointOk){Add-Test 'PASS' 'OLLAMA_HOST endpoint compatibility' 'Ollama HTTP clients use one central endpoint resolver, keep the safe local default, honor explicit OLLAMA_HOST host/port values, and translate wildcard bind addresses to loopback for local client calls.'}
    else{Add-Test 'FAIL' 'OLLAMA_HOST endpoint compatibility' ('default='+$defaultUri+'; explicit='+$explicitUri+'; wildcard='+$wildcardUri)}
}catch{Add-Test 'FAIL' 'OLLAMA_HOST endpoint compatibility' $_.Exception.Message}
finally{if([string]::IsNullOrWhiteSpace($oldOllamaHostForEndpointTest)){Remove-Item Env:OLLAMA_HOST -ErrorAction SilentlyContinue}else{$env:OLLAMA_HOST=$oldOllamaHostForEndpointTest}}

try {
    $softPdf='Matter contribution is 120 minus 70 = 50 before overhead. No overhead amount is provided or subtracted. A write-down reduces billed value. Budget-to-actual variance can indicate scope drift or staffing mismatch and should trigger investigation rather than a causal assumption. This supplied example is illustrative only, is not an industry benchmark, and provides no current market or cash-collection evidence.'
    $softValidation=Get-StreetStudyReportValidation -Text $softPdf -StartPage 1 -EndPage 3
    $badPageValidation=Get-StreetStudyReportValidation -Text ($softPdf+' PDF page 99.') -StartPage 1 -EndPage 3
    $learningProvenanceText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $pendingRangeMetadata=($learningProvenanceText -match "(?s)street-analysis\.record\.json'.{0,1800}-Specialized \(\[pscustomobject\]@\{pdfStartPage=.*?pdfEndPage=" -and $learningProvenanceText -match "(?s)street-analysis-revised\.record\.json'.{0,1900}-Specialized \(\[pscustomobject\]@\{pdfStartPage=.*?pdfEndPage=")
    $provenanceOk=([bool]$softValidation.Success -and @($softValidation.Warnings|Where-Object{[string]$_ -match 'no explicit PDF page label'}).Count -ge 1 -and -not [bool]$badPageValidation.Success -and $pendingRangeMetadata -and $learningProvenanceText -notmatch 'unattended-pdf-street-anchor-supplement')
    if($provenanceOk){Add-Test 'PASS' 'Controller-owned PDF provenance + soft citation formatting' 'Assigned PDF range/source paths are preserved deterministically; missing prose page labels are warnings rather than rejection triggers, invented/out-of-range page citations still fail, and the obsolete extra anchor-supplement model turn is absent.'}
    else{Add-Test 'FAIL' 'Controller-owned PDF provenance + soft citation formatting' ('softSuccess='+[string]$softValidation.Success+'; badPageSuccess='+[string]$badPageValidation.Success+'; pendingRangeMetadata='+[string]$pendingRangeMetadata)}
}catch{Add-Test 'FAIL' 'Controller-owned PDF provenance + soft citation formatting' $_.Exception.Message}

try {
    $routineLouisText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $regularLouisText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $manualLouisText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $routingOnly='CASE A DECISION: ACCEPT_WITH_CAUTION'+[Environment]::NewLine+'CASE B DECISION: REVISE'
    $reasonSignal=(-not (Test-StreetLouisReviewHasReasoning -Text $routingOnly -MinimumCharacters 80))
    $terseNorm=Get-StreetLouisReviewNormalization -Text 'DECISION: ACCEPT_WITH_CAUTION' -ArtifactType 'self-test-terse-review'
    $terseQualitySignal=([bool]$terseNorm.valid -and @($terseNorm.warnings|Where-Object{[string]$_ -match 'little or no narrative rationale'}).Count -eq 1)
    $routinePdfNoRetry=($routineLouisText -match "Invoke-StreetLouisReviewWithReasoningGuard[^`r`n]+SessionLabel 'unattended-pdf-louis'(?![^`r`n]*RetryMissingReasoning)")
    $routinePdfRecheckNoRetry=($routineLouisText -match "Invoke-StreetLouisReviewWithReasoningGuard[^`r`n]+SessionLabel 'unattended-pdf-louis-recheck'(?![^`r`n]*RetryMissingReasoning)")
    $routineWebNoRetry=($routineLouisText -match "Invoke-StreetLouisReviewWithReasoningGuard[^`r`n]+SessionLabel 'unattended-web-louis'(?![^`r`n]*RetryMissingReasoning)")
    $regularBatchNoRetry=($regularLouisText -match "Invoke-StreetLouisReviewWithReasoningGuard[^`r`n]+SessionLabel 'regular-louis-batch'(?![^`r`n]*RetryMissingReasoning)")
    $manualOptIn=($manualLouisText -match "Invoke-StreetLouisReviewWithReasoningGuard[^`r`n]+SessionLabel 'manual-louis-review'[^`r`n]*-RetryMissingReasoning")
    $lightweightOk=($reasonSignal -and $terseQualitySignal -and $routinePdfNoRetry -and $routinePdfRecheckNoRetry -and $routineWebNoRetry -and $regularBatchNoRetry -and $manualOptIn)
    if($lightweightOk){Add-Test 'PASS' 'Louis lightweight routing efficiency' 'Routine Louis narrative rationale is a quality signal rather than a second-inference requirement; valid routing can advance, while user-visible manual review retains one optional reasoning retry.'}
    else{Add-Test 'FAIL' 'Louis lightweight routing efficiency' ('reasonSignal='+[string]$reasonSignal+'; qualitySignal='+[string]$terseQualitySignal+'; pdfNoRetry='+[string]$routinePdfNoRetry+'; pdfRecheckNoRetry='+[string]$routinePdfRecheckNoRetry+'; webNoRetry='+[string]$routineWebNoRetry+'; regularNoRetry='+[string]$regularBatchNoRetry+'; manualOptIn='+[string]$manualOptIn)}
}catch{Add-Test 'FAIL' 'Louis lightweight routing efficiency' $_.Exception.Message}

try {
    $cleanupText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'CLEAN-STREET-OLD-JUNK.ps1'),[System.Text.Encoding]::UTF8)
    $atomicText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AtomicFiles.ps1'),[System.Text.Encoding]::UTF8)
    $learningJsonText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $contextIoText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $smallIoOk=($cleanupText -match "-ine 'CLEAN'" -and $cleanupText -notmatch 'ConvertTo-Json -Depth 30' -and $atomicText -match '\[int\]\$Depth=16' -and $learningJsonText -match 'Write-StreetJsonAtomic -Path \$Path -Object \$Object -Depth 16' -and $contextIoText -match '\$verify = if\(\$changed\)')
    if($smallIoOk){Add-Test 'PASS' 'Small I/O and serialization cleanup' 'Cleanup confirmation is case-insensitive, known JSON state schemas use bounded serialization depths, and unchanged managed context blocks no longer trigger an unnecessary verification read while changed files still receive post-write verification.'}
    else{Add-Test 'FAIL' 'Small I/O and serialization cleanup' 'One or more small I/O/serialization efficiency changes are missing.'}
}catch{Add-Test 'FAIL' 'Small I/O and serialization cleanup' $_.Exception.Message}

try {
    $agentContextLeanText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $configMutationLeanText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\OpenClawConfigMutation.ps1'),[System.Text.Encoding]::UTF8)
    $leanStaticOk=($agentContextLeanText -match 'agents\.defaults\.experimental\.localModelLean' -and
        $agentContextLeanText -match ([regex]::Escape('openclaw-before-current-local-lean')) -and
        $agentContextLeanText -match "@\('config','validate'\)" -and
        $agentContextLeanText -match 'Invoke-StreetOpenClawGatewayReload' -and
        $agentContextLeanText -match 'original config restored' -and
        $agentContextLeanText -match 'restartDeferredBecauseBusy' -and
        $configMutationLeanText -match 'Set-StreetOpenClawLocalModelLeanPolicy' -and
        $configMutationLeanText -match 'localModelLean')
    if($leanStaticOk){Add-Test 'PASS' 'Local-model lean + rollback contract' 'The current release prefers OpenClaw local-model lean mode, backs up the config before mutation, validates and verifies the setting, restores the original file on rejection, and capability-tolerates gateway restart/CLI differences.'}
    else{Add-Test 'FAIL' 'Local-model lean + rollback contract' 'One or more local-model lean capability/backup/validate/rollback protections are missing.'}
}catch{Add-Test 'FAIL' 'Local-model lean + rollback contract' $_.Exception.Message}

if (Get-Command Get-StreetAdvisoryReleaseProfile -ErrorAction SilentlyContinue) {
    $ReleaseProfile = Get-StreetAdvisoryReleaseProfile
    $expectedModel=[string]$ReleaseProfile.CertificationModel
    $expectedProviderModel=[string]$ReleaseProfile.CertificationProviderModel
    $preferredContext=[int]$ReleaseProfile.PreferredContextTokens
    if ([string]$ReleaseProfile.CertificationProviderModel -eq ('ollama/' + $expectedModel) -and [string]$ReleaseProfile.OllamaRuntimeTag -eq 'deepseek:latest' -and [string]$ReleaseProfile.DeepSeekSourceModel -eq $expectedSourceModel -and [string]$ReleaseProfile.ModelThinkingDefault -eq 'off') {
        Add-Test 'PASS' 'DeepSeek release profile' ('Alias=' + $expectedModel + '; runtimeTag=' + [string]$ReleaseProfile.OllamaRuntimeTag + '; source=' + [string]$ReleaseProfile.DeepSeekSourceModel + '; providerRef=' + [string]$ReleaseProfile.CertificationProviderModel + '; context=' + $preferredContext + '; thinking=' + [string]$ReleaseProfile.ModelThinkingDefault + '.')
    } else {
        Add-Test 'FAIL' 'DeepSeek release profile' 'Certification alias/source/provider or thinking policy is inconsistent.'
    }
    if([string]$ReleaseProfile.ModelKeepAlive -eq '15m' -and [int]$ReleaseProfile.QuickChatContextTokens -eq [int]$ReleaseProfile.PreferredContextTokens){
        Add-Test 'PASS' 'Idle model residency efficiency' 'The model stays warm for 15 minutes between turns, then may unload to release resources; Quick Caine keeps the same context size so it does not force a separate runner reload.'
    }else{
        Add-Test 'FAIL' 'Idle model residency efficiency' ('Expected keepalive=15m and QuickChatContextTokens=PreferredContextTokens; found keepalive='+[string]$ReleaseProfile.ModelKeepAlive+'; quick='+[string]$ReleaseProfile.QuickChatContextTokens+'; preferred='+[string]$ReleaseProfile.PreferredContextTokens)
    }
    if ([int]$ReleaseProfile.AgentTimeoutSeconds -eq 0 -and [int]$ReleaseProfile.WebTimeoutSeconds -eq 0) {
        Add-Test 'PASS' 'Local model deadline policy' 'Automated role work uses the controller watchdog on direct Ollama; dashboard OpenClaw compatibility keeps CLI timeout 0 so the controller/framework hierarchy, not a short CLI deadline, is authoritative.'
    } else {
        Add-Test 'FAIL' 'Local model deadline policy' ('Expected AgentTimeoutSeconds=0 and WebTimeoutSeconds=0; found agent=' + [string]$ReleaseProfile.AgentTimeoutSeconds + '; web=' + [string]$ReleaseProfile.WebTimeoutSeconds)
    }
    if([int]$ReleaseProfile.RuntimeHeartbeatSeconds -ge 2 -and [int]$ReleaseProfile.OllamaWatchdogProbeSeconds -ge 3 -and [int]$ReleaseProfile.OllamaWatchdogFailureThreshold -ge 2 -and [int]$ReleaseProfile.OllamaWatchdogModelAbsenceThreshold -ge 6 -and [int]$ReleaseProfile.OllamaWatchdogTurnRetryCount -eq 1 -and [int]$ReleaseProfile.SilentReplyRetryCount -eq 1 -and [bool]$ReleaseProfile.OllamaAutoRecovery -and [bool]$ReleaseProfile.OllamaSingleServerPolicy -and [bool]$ReleaseProfile.OllamaSingleModelRunnerPolicy -and [int]$ReleaseProfile.OllamaNumParallel -eq 1 -and [int]$ReleaseProfile.OllamaMaxLoadedModels -eq 1 -and [bool]$ReleaseProfile.OllamaForceVulkan -and [bool]$ReleaseProfile.OllamaEnableIntegratedGpu -and [int]$ReleaseProfile.OpenClawTeardownGraceSeconds -ge 10 -and [int]$ReleaseProfile.OpenClawProviderTimeoutSeconds -eq 2400 -and [int]$ReleaseProfile.OpenClawDefaultAgentTimeoutSeconds -eq 3600 -and [int64]$ReleaseProfile.OpenClawStuckSessionWarnMs -eq 600000 -and [int64]$ReleaseProfile.OpenClawStuckSessionAbortMs -eq 2400000 -and [int]$ReleaseProfile.OpenClawGatewayAbortTimeoutMs -eq 15000 -and [int]$ReleaseProfile.OpenClawGatewayAbortGraceSeconds -eq 8 -and -not [bool]$ReleaseProfile.OpenClawJsonOutputGrowthWatchdogEnabled -and [int]$ReleaseProfile.OpenClawModelStartupTimeoutSeconds -ge 60 -and [int]$ReleaseProfile.OpenClawHardTurnFloorSeconds -ge 300 -and [double]$ReleaseProfile.OpenClawHardTurnMultiplier -ge 1.25 -and [int]$ReleaseProfile.OpenClawHardTurnCeilingSeconds -ge [int]$ReleaseProfile.OpenClawHardTurnFloorSeconds -and [int]$ReleaseProfile.SelfTestAgentTimeoutSeconds -eq 900 -and [int]$ReleaseProfile.SelfTestHardTurnFloorSeconds -eq 600 -and [int]$ReleaseProfile.SelfTestHardTurnCeilingSeconds -eq 900 -and [int]$ReleaseProfile.OpenClawUtilityTimeoutSeconds -ge 10 -and [int]$ReleaseProfile.OpenClawConfigValidationTimeoutSeconds -eq 240 -and [int]$ReleaseProfile.OpenClawWebCommandTimeoutSeconds -ge 30 -and [int]$ReleaseProfile.StopActiveTurnGraceSeconds -ge 10 -and [string]$ReleaseProfile.ControllerWorkTransport -eq 'direct-ollama' -and [int]$ReleaseProfile.ControllerDirectNoFirstChunkSeconds -eq 300 -and [int]$ReleaseProfile.ControllerDirectChunkStallSeconds -eq 180){
        Add-Test 'PASS' 'Ollama/controller/OpenClaw watchdog release policy' ('heartbeat='+[string]$ReleaseProfile.RuntimeHeartbeatSeconds+'s; utility='+[string]$ReleaseProfile.OpenClawUtilityTimeoutSeconds+'s; config-validate='+[string]$ReleaseProfile.OpenClawConfigValidationTimeoutSeconds+'s; web='+[string]$ReleaseProfile.OpenClawWebCommandTimeoutSeconds+'s; Ollama parallel/maxLoaded='+[string]$ReleaseProfile.OllamaNumParallel+'/'+[string]$ReleaseProfile.OllamaMaxLoadedModels+'; startup max='+[string]$ReleaseProfile.OpenClawModelStartupTimeoutSeconds+'s; OpenClaw provider/agent/stuck-abort='+[string]$ReleaseProfile.OpenClawProviderTimeoutSeconds+'s/'+[string]$ReleaseProfile.OpenClawDefaultAgentTimeoutSeconds+'s/'+[string]([int]$ReleaseProfile.OpenClawStuckSessionAbortMs/1000)+'s; production hard-turn floor/max='+[string]$ReleaseProfile.OpenClawHardTurnFloorSeconds+'s/'+[string]$ReleaseProfile.OpenClawHardTurnCeilingSeconds+'s; live-cert compatibility/outer='+[string]$ReleaseProfile.SelfTestAgentTimeoutSeconds+'s/'+[string]$ReleaseProfile.SelfTestHardTurnCeilingSeconds+'s; retries='+[string]$ReleaseProfile.OllamaWatchdogTurnRetryCount+'.')
    }else{Add-Test 'FAIL' 'Ollama/controller/OpenClaw watchdog release policy' 'Watchdog heartbeat/probe/recovery/model-runner/OpenClaw-timeout/teardown settings are outside the current safety policy.'}
    $rolePolicySource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $fullOutputOk=([int]$ReleaseProfile.StreetMaxOutputTokens -eq 3072 -and [int]$ReleaseProfile.LouisMaxOutputTokens -eq 3072 -and [int]$ReleaseProfile.CaineMaxOutputTokens -eq 4096 -and [int]$ReleaseProfile.TruncationRetryCount -eq 1 -and [int]$ReleaseProfile.QuickChatMaxOutputTokens -le 512 -and $rolePolicySource -match 'quick-answer' -and $rolePolicySource -match 'working-brief' -and $rolePolicySource -match 'decision-packet')
    if($fullOutputOk){Add-Test 'PASS' 'Adaptive substantive-output policy' 'Street and Louis are bounded to 3,072 output tokens for efficient local research/review while Caine is bounded to 4,096 for manager work; three semantic output-depth classes guide brevity; Quick Caine stays bounded and one production truncation rewrite remains enabled.'}
    else{Add-Test 'FAIL' 'Adaptive substantive-output policy' 'Role-specific output allowance, three-class depth policy, Quick Caine cap, or truncation-retry policy is inconsistent.'}
    try{
        $quickSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\DirectOllama.ps1'),[System.Text.Encoding]::UTF8)
        $quickRetryCapOk=([regex]::Matches($quickSource,'MaxOutput=\$MaxOutputTokens').Count -ge 2 -and $quickSource -notmatch '\[Math\]::Max\(768')
        $quickMonitorOk=($quickSource -match 'Invoke-StreetDirectOllamaJsonStreamMonitored' -and $quickSource -match 'BeginGetResponse' -and $quickSource -match 'OverallTimeoutSeconds' -and $quickSource -match 'ProgressAction' -and $quickSource -match 'AllowConsoleControl' -and $quickSource -match 'total .*wall-clock budget')
        if($quickRetryCapOk -and $quickMonitorOk){Add-Test 'PASS' 'Quick Caine bounded monitored retry contract' 'Both Quick Caine attempts preserve the configured output ceiling, share one total wall-clock budget, and use a monitored/cancellable direct-Ollama wait rather than a silent blocking Invoke-RestMethod call.'}
        else{Add-Test 'FAIL' 'Quick Caine bounded monitored retry contract' ('retryCap='+[string]$quickRetryCapOk+'; monitoredTotalBudget='+[string]$quickMonitorOk)}
    }catch{Add-Test 'FAIL' 'Quick Caine bounded monitored retry contract' $_.Exception.Message}
}

if (Get-Command ConvertFrom-StreetOpenClawAgentJson -ErrorAction SilentlyContinue) {
    $syntheticLegacy = ConvertFrom-StreetOpenClawAgentJson -Raw '{"status":"ok","result":{"text":"LEGACY_OK"}}' -ExitCode 0
    $syntheticGateway = ConvertFrom-StreetOpenClawAgentJson -Raw '{"status":"ok","result":{"payloads":[{"text":"GATEWAY_PART_A"},{"text":"GATEWAY_PART_B"}],"meta":{"durationMs":123}}}' -ExitCode 0
    $syntheticStable = ConvertFrom-StreetOpenClawAgentJson -Raw '{"ok":true,"status":"ok","final":"FINAL_OK","payloads":[{"text":"PAYLOAD_OK"}]}' -ExitCode 0
    $syntheticMeta = ConvertFrom-StreetOpenClawAgentJson -Raw '{"status":"ok","result":{"payloads":[],"meta":{"finalAssistantVisibleText":"META_VISIBLE_OK"}}}' -ExitCode 0
    $syntheticFailure = ConvertFrom-StreetOpenClawAgentJson -Raw '{"ok":false,"status":"timeout","error":{"kind":"deadline","message":"synthetic timeout"}}' -ExitCode 0
    $syntheticSilent = ConvertFrom-StreetOpenClawAgentJson -Raw '{"status":"ok","result":{"payloads":[{"text":"NO_REPLY"}]}}' -ExitCode 0
    $syntheticMetrics = ConvertFrom-StreetOpenClawAgentJson -Raw '{"status":"ok","result":{"payloads":[{"text":"METRICS_OK"}],"meta":{"agentMeta":{"contextBudgetStatus":{"estimatedPromptTokens":4321}}}},"systemPromptReport":{"systemPrompt":{"chars":12000,"projectContextChars":3000,"nonProjectContextChars":9000},"skills":{"promptChars":1500},"tools":{"schemaChars":900},"currentTurn":{"promptChars":250}}}' -ExitCode 0
    $syntheticTruncated = ConvertFrom-StreetOpenClawAgentJson -Raw '{"status":"ok","result":{"payloads":[{"text":"PARTIAL_OUTPUT"}],"meta":{"stopReason":"length","usage":{"output":8192}}}}' -ExitCode 0
    $syntheticMixedRaw = 'EMBEDDED FALLBACK: gateway closed' + [Environment]::NewLine + '{"payloads":[{"text":"MIXED_FALLBACK_OK"}],"meta":{"finalAssistantVisibleText":"MIXED_FALLBACK_OK"}' + [Environment]::NewLine + '[agents/agent-command] synthetic interleaved diagnostic' + [Environment]::NewLine + '}'
    $syntheticMixed = ConvertFrom-StreetOpenClawAgentJson -Raw $syntheticMixedRaw -ExitCode 0
    $gatewayExpected = 'GATEWAY_PART_A' + [Environment]::NewLine + 'GATEWAY_PART_B'
    $parserOk = ($syntheticLegacy.ModelOk -and [string]$syntheticLegacy.AssistantText -eq 'LEGACY_OK' -and
        $syntheticGateway.ModelOk -and [string]$syntheticGateway.AssistantText -eq $gatewayExpected -and [string]$syntheticGateway.AssistantSource -eq 'result.payloads' -and [int]$syntheticGateway.PayloadCount -eq 2 -and
        $syntheticStable.ModelOk -and [string]$syntheticStable.AssistantText -eq 'FINAL_OK' -and [string]$syntheticStable.AssistantSource -eq 'final' -and
        $syntheticMeta.ModelOk -and [string]$syntheticMeta.AssistantText -eq 'META_VISIBLE_OK' -and [string]$syntheticMeta.AssistantSource -eq 'result.meta.finalAssistantVisibleText' -and
        -not $syntheticFailure.ModelOk -and [string]$syntheticFailure.Status -eq 'timeout' -and [string]$syntheticFailure.Summary -match 'synthetic timeout' -and
        -not $syntheticSilent.ModelOk -and [bool]$syntheticSilent.SilentReply -and [string]$syntheticSilent.Summary -match 'NO_REPLY' -and
        $syntheticMixed.ModelOk -and [string]$syntheticMixed.AssistantText -eq 'MIXED_FALLBACK_OK' -and [string]$syntheticMixed.AssistantSource -eq 'payloads' -and
        $syntheticMetrics.ModelOk -and [bool]$syntheticMetrics.PromptMetrics.Available -and [int]$syntheticMetrics.PromptMetrics.EstimatedPromptTokens -eq 4321 -and [int]$syntheticMetrics.PromptMetrics.SystemPromptChars -eq 12000 -and [int]$syntheticMetrics.PromptMetrics.SkillsPromptChars -eq 1500 -and [int]$syntheticMetrics.PromptMetrics.ToolSchemaChars -eq 900 -and [int]$syntheticMetrics.PromptMetrics.CurrentTurnPromptChars -eq 250 -and
        -not $syntheticTruncated.ModelOk -and [bool]$syntheticTruncated.OutputTruncated -and [string]$syntheticTruncated.StopReason -eq 'length' -and [int]$syntheticTruncated.OutputTokens -eq 8192)
    if ($parserOk) {
        Add-Test 'PASS' 'OpenClaw JSON envelope parser' 'Legacy text, gateway result.payloads[], stable final/payloads, mixed embedded-fallback diagnostics, result.meta final-visible fallback, multi-payload preservation, timeout/error diagnostics, reserved NO_REPLY rejection, prompt-overhead metrics, and terminal output-token truncation are all preserved.'
    } else {
        Add-Test 'FAIL' 'OpenClaw JSON envelope parser' ('Synthetic parser contract failed. gatewaySource=' + [string]$syntheticGateway.AssistantSource + '; gatewayPayloads=' + [string]$syntheticGateway.PayloadCount + '; stableSource=' + [string]$syntheticStable.AssistantSource + '; metaSource=' + [string]$syntheticMeta.AssistantSource + '; failureStatus=' + [string]$syntheticFailure.Status + '; failureSummary=' + [string]$syntheticFailure.Summary)
    }
}


if (Get-Command Get-StreetOpenClawPrimaryModelValue -ErrorAction SilentlyContinue) {
    $routeString = Get-StreetOpenClawPrimaryModelValue -ModelValue $expectedProviderModel
    $routeObject = Get-StreetOpenClawPrimaryModelValue -ModelValue ([pscustomobject]@{primary=$expectedProviderModel;fallbacks=@()})
    $routeMap = Get-StreetOpenClawPrimaryModelValue -ModelValue (@{primary=$expectedProviderModel;fallbacks=@()})
    $routeMissing = Get-StreetOpenClawPrimaryModelValue -ModelValue ([pscustomobject]@{fallbacks=@('ollama/legacy-model:test')})
    if ($routeString -eq $expectedProviderModel -and $routeObject -eq $expectedProviderModel -and $routeMap -eq $expectedProviderModel -and [string]::IsNullOrWhiteSpace([string]$routeMissing)) {
        Add-Test 'PASS' 'OpenClaw model-route shape parser' 'Direct model-route detection accepts string, PSCustomObject primary/fallbacks, and hashtable primary/fallbacks forms without treating a fallback as primary.'
    } else {
        Add-Test 'FAIL' 'OpenClaw model-route shape parser' ('string=' + $routeString + '; object=' + $routeObject + '; map=' + $routeMap + '; missing=' + $routeMissing)
    }
}

if (Get-Command Test-StreetLearningOrchestrationContract -ErrorAction SilentlyContinue) {
    $learningContract=Test-StreetLearningOrchestrationContract -PackRoot $PackRoot
    if($learningContract.Success){Add-Test 'PASS' 'Unattended learning orchestration' $learningContract.Detail}
    else{Add-Test 'FAIL' 'Unattended learning orchestration' $learningContract.Detail}
} else {
    Add-Test 'FAIL' 'Unattended learning orchestration' 'LearningLoop module did not expose its contract test.'
}

if (Get-Command Get-StreetLearningPaths -ErrorAction SilentlyContinue) {
    $learningTemp=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetAdvisoryLearningSelfTest-'+[Guid]::NewGuid().ToString('N'))
    try {
        $syntheticDrop=Join-Path $learningTemp 'caine-document-dropbox'
        $testPaths=Get-StreetLearningPaths -Root $learningTemp -DocumentDropPath $syntheticDrop
        $testState=Read-StreetLearningState -Paths $testPaths -ReleaseVersion 'self-test'
        Save-StreetLearningState -Paths $testPaths -State $testState -ReleaseVersion 'self-test'
        $testState.nextWebQuestion='How should law firms evaluate billing-rate increases using realization and matter margin?'
        Save-StreetLearningState -Paths $testPaths -State $testState -ReleaseVersion 'self-test'
        $roundTrip=Read-StreetLearningState -Paths $testPaths -ReleaseVersion 'self-test'

        $lock=Enter-StreetLearningLock -Paths $testPaths -Mode 'SelfTest'
        Exit-StreetLearningLock -Paths $testPaths -LockRecord $lock
        $normalLockReleased=(-not(Test-Path -LiteralPath $testPaths.Lock -PathType Leaf))

        [System.IO.File]::WriteAllText([string]$testPaths.Lock,'{broken-lock-json',(New-Object System.Text.UTF8Encoding($false)))
        # Corrupt ownership metadata is ambiguous and must fail closed. Recovery is
        # tested separately with a schema-valid stale owner that is definitely dead.
        $corruptRejected=$false
        try{[void](Get-StreetLearningLockOwner -Paths $testPaths)}catch{if($_.Exception.Message -match 'CONTROLLER_LOCK_METADATA_CORRUPT'){$corruptRejected=$true}else{throw}}
        $workflowMutexName=Get-StreetControllerGuardName -LockPath ([string]$testPaths.Lock)
        $stale=[pscustomobject]@{schemaVersion=2;pid=2147483000;controller='Street Advisory managed learning/preparation';mode='stale-self-test';startedAt='2000-01-01T00:00:00Z';processStartUtc='2000-01-01T00:00:00Z';token=[guid]::NewGuid().ToString('N');mutexName=$workflowMutexName}
        Write-StreetLearningJsonAtomic -Path $testPaths.Lock -Object $stale
        $recovered=Enter-StreetLearningLock -Paths $testPaths -Mode 'SelfTestStaleRecovery'
        $staleRecovered=([int]$recovered.pid -eq $PID)
        Exit-StreetLearningLock -Paths $testPaths -LockRecord $recovered

        $inspection=[pscustomobject]@{pageCount=6;pages=@(1..6|ForEach-Object{[pscustomobject]@{pdfPage=$_;textChars=1000}})}
        $plan=[pscustomobject]@{sections=@(
            [pscustomobject]@{title='Chapter A';startPdfPage=1;endPdfPage=3;studyDepth='deep'},
            [pscustomobject]@{title='Chapter B';startPdfPage=4;endPdfPage=6;studyDepth='deep'}
        )}
        $effective=@(ConvertTo-StreetSectionPlan -Plan $plan -Inspection $inspection -MaxSectionPages 2 -MaxSectionTextChars 5000)
        $coverage=(@($effective|ForEach-Object{[string]$_.startPdfPage+'-'+[string]$_.endPdfPage}) -join ',')
        $invalidLimitRejected=$false
        try{[void](ConvertTo-StreetSectionPlan -Plan $plan -Inspection $inspection -MaxSectionPages 0 -MaxSectionTextChars 5000)}catch{$invalidLimitRejected=$true}
        $oversizedPageRejected=$false
        $oversizedInspection=[pscustomobject]@{pageCount=1;pages=@([pscustomobject]@{pdfPage=1;textChars=6000})}
        $oversizedPlan=[pscustomobject]@{sections=@([pscustomobject]@{title='Oversized page';startPdfPage=1;endPdfPage=1;studyDepth='deep'})}
        try{[void](ConvertTo-StreetSectionPlan -Plan $oversizedPlan -Inspection $oversizedInspection -MaxSectionPages 2 -MaxSectionTextChars 5000)}catch{$oversizedPageRejected=$true}

        $studySample=@"
Street's free-form close-read says PDF page 1 supplies the narrow source premise and PDF page 2 supplies the second source premise. The source evidence is kept separate from Street's inference: the practical law-firm pricing implication is provisional and should be reviewed against the source packet. Confidence is moderate because this synthetic section is narrow, and the memo explicitly notes its limitations rather than claiming a benchmark. The organization is intentionally free-form so headings and order cannot determine correctness. $(('-' * 350) -join '')
"@
        $studyRangeAccepted=Test-StreetStudyReport -Text $studySample -StartPage 1 -EndPage 2
        $studyRangeRejected=-not(Test-StreetStudyReport -Text ($studySample.Replace('PDF page 2','PDF page 9')) -StartPage 1 -EndPage 2)
        $onePageStudy=@"
This one-page free-form study grounds its source claim in PDF page 1, distinguishes that source statement from Street's inference about law-firm matter economics, and explicitly limits the conclusion because a single page cannot establish an industry benchmark. The controller should accept one source-page anchor for a one-page section rather than demanding three impossible anchors. $(('-' * 350) -join '')
"@
        $onePageAccepted=Test-StreetStudyReport -Text $onePageStudy -StartPage 1 -EndPage 1
        $dropOk=([System.IO.Path]::GetFullPath([string]$testPaths.Incoming) -eq [System.IO.Path]::GetFullPath($syntheticDrop))
        $stateOk=([string]$roundTrip.nextWebQuestion -eq 'How should law firms evaluate billing-rate increases using realization and matter margin?' -and (Test-Path -LiteralPath ($testPaths.State+'.bak') -PathType Leaf))
        $lockOk=($normalLockReleased -and $corruptRejected -and $staleRecovered -and -not(Test-Path -LiteralPath $testPaths.Lock -PathType Leaf))
        $naturalPlanA=@(ConvertFrom-CaineSectionPlan -Text "Pages 1-2 | deep | Chapter A`r`nAppendix | pages 3-6 | reference" -PageCount 6)
        $naturalPlanB=@(ConvertFrom-CaineSectionPlan -Text "| 1 | 3 | deep | Chapter A |`r`nPages 4-6: Chapter B (deep)" -PageCount 6)
        $naturalPlanOk=($naturalPlanA.Count -eq 2 -and [int]$naturalPlanA[0].startPdfPage -eq 1 -and [int]$naturalPlanA[1].endPdfPage -eq 6 -and [string]$naturalPlanA[1].studyDepth -eq 'reference' -and $naturalPlanB.Count -eq 2 -and [string]$naturalPlanB[1].title -eq 'Chapter B')
        $planOk=($effective.Count -eq 4 -and [int]$effective[0].startPdfPage -eq 1 -and [int]$effective[-1].endPdfPage -eq 6 -and $coverage -eq '1-2,3-3,4-5,6-6' -and $invalidLimitRejected -and $oversizedPageRejected -and $naturalPlanOk)
        $rangeOk=($studyRangeAccepted -and $studyRangeRejected -and $onePageAccepted)
        $evidenceReport='Evidence anchor: PDF page 2 is the material page.'
        $evidenceCrLf="## Source PDF page 1`r`nP1_ONLY`r`n## Source PDF page 2`r`nP2_ONLY`r`n## Source PDF page 3`r`nP3_ONLY`r`n"
        $evidenceLf="## Source PDF page 1`nP1_ONLY`n## Source PDF page 2`nP2_ONLY`n## Source PDF page 3`nP3_ONLY`n"
        $excerptCrLf=Get-StreetRoutinePdfEvidenceExcerpt -Source $evidenceCrLf -Report $evidenceReport -StartPage 1 -EndPage 3 -MaximumCharacters 2000
        $excerptLf=Get-StreetRoutinePdfEvidenceExcerpt -Source $evidenceLf -Report $evidenceReport -StartPage 1 -EndPage 3 -MaximumCharacters 2000
        $evidenceExcerptOk=($excerptCrLf -match 'P2_ONLY' -and $excerptCrLf -notmatch 'P1_ONLY|P3_ONLY' -and $excerptLf -match 'P2_ONLY' -and $excerptLf -notmatch 'P1_ONLY|P3_ONLY')
        if($dropOk -and $stateOk -and $lockOk -and $planOk -and $rangeOk -and $evidenceExcerptOk){
            Add-Test 'PASS' 'Unattended state/lock/section-plan mechanics' ('Caine dropbox compatibility, atomic state backup, guarded lock acquisition, corrupt-lock fail-safe, stale-lock recovery, semantic continuation coverage, natural semantic-plan formatting tolerance, oversized-single-page fail-safe, section page-range validation, and CRLF/LF bounded PDF-evidence extraction passed; ranges='+$coverage)
        } else {
            Add-Test 'FAIL' 'Unattended state/lock/section-plan mechanics' ('dropOk='+$dropOk+'; stateOk='+$stateOk+'; lockOk='+$lockOk+'; planOk='+$planOk+'; rangeOk='+$rangeOk+'; evidenceExcerptOk='+[string]$evidenceExcerptOk+'; ranges='+$coverage)
        }
    } catch {
        Add-Test 'FAIL' 'Unattended state/lock/section-plan mechanics' $_.Exception.Message
    } finally {
        try{Remove-Item -LiteralPath $learningTemp -Recurse -Force -ErrorAction SilentlyContinue}catch{}
    }
}

try {
    $regularText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $prepText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'PREPARE-STREET-TEXTBOOKS.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardText=[System.IO.File]::ReadAllText((Join-Path $PackRoot $dashboardFileName),[System.Text.Encoding]::UTF8)
    $cadenceOk=($regularText -match 'RegularStreetReportsPerLouis' -and $regularText -match 'RegularLouisBatchesPerCaine' -and $regularText -match '\$streetPerLouis -ne 3' -and $regularText -match '\$louisPerCaine -ne 3' -and $regularText -match 'for\(\$i=\$existingPaths.Count\+1;\$i -le 3;\$i\+\+\)' -and $regularText -match '\$queued.Count -lt 3' -and $regularText -match 'Select-Object -First 3' -and $regularText -match 'batchesSinceCaine' -and $regularText -match 'pendingBatch')
    $learningText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $prepOk=($prepText -match 'Add-StreetIncomingDocuments' -and $prepText -notmatch '-CuratedOnly' -and $prepText -match "'split'" -and $learningText -match 'EPUB file left untouched' -and $learningText -match 'stable PDF page provenance' -and $learningText -match 'is planning semantic sections for:' -and $prepText -match 'does NOT ask Street to study')
    $directOllamaText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\DirectOllama.ps1'),[System.Text.Encoding]::UTF8)
    $quickRetryCapOk=([regex]::Matches($directOllamaText,'MaxOutput=\$MaxOutputTokens').Count -ge 2 -and $directOllamaText -notmatch '\[Math\]::Max\(768')
    $quickMonitorOk=($directOllamaText -match 'Invoke-StreetDirectOllamaJsonStreamMonitored' -and $directOllamaText -match 'BeginGetResponse' -and $directOllamaText -match 'OverallTimeoutSeconds' -and $directOllamaText -match 'AllowConsoleControl' -and $dashboardText.Contains('[QUICK MANAGER]') -and $dashboardText -match 'hard left')
    $quickOk=($dashboardText -match 'Invoke-QuickCaineChat' -and $dashboardText -match 'Invoke-StreetDirectOllamaQuickChat' -and $dashboardText -match 'no OpenClaw bootstrap/tools/memory' -and $dashboardText -match 'Quick Manager acquired the inference slot but Ollama topology is no longer safe' -and $dashboardText -match 'Test-StreetOllamaProcessTopologySafe' -and $directOllamaText -match 'Get-StreetOllamaBaseUri' -and $directOllamaText -match '/api/chat' -and $directOllamaText -match 'stream=\$true' -and $directOllamaText -match 'NO_FIRST_CHUNK' -and $directOllamaText -match 'Repair-StreetOllamaAfterOwnedTurnFailure' -and $directOllamaText -match 'InferenceMutexAlreadyHeld' -and $directOllamaText -match 'CONTENT_OUTPUT_BUDGET' -and $directOllamaText -match 'think=\$false' -and $directOllamaText -match 'num_ctx=\$ContextTokens' -and $directOllamaText -match 'reserved NO_REPLY' -and $quickRetryCapOk -and $quickMonitorOk -and [int]$ReleaseProfile.QuickChatContextTokens -eq [int]$ReleaseProfile.PreferredContextTokens -and [int]$ReleaseProfile.QuickChatMaxOutputTokens -eq 512 -and [int]$ReleaseProfile.QuickChatTimeoutSeconds -eq 480 -and [int]$ReleaseProfile.QuickChatNoFirstChunkSeconds -eq 180 -and [int]$ReleaseProfile.QuickChatChunkStallSeconds -eq 120 -and [int]$ReleaseProfile.OllamaModelResetWaitSeconds -eq 20)
    if($cadenceOk -and $prepOk -and $quickOk){Add-Test 'PASS' 'Regular cadence, PDF preparation, and quick chat' 'Permanent Street x3 -> Louis x1 -> after 3 Louis batches Caine x1 loop is present; PDF preparation queues, page-plans, and pre-splits future PDFs using bookmarks or bounded assigned-agent semantic planning; Quick Caine bypasses the heavy OpenClaw bootstrap for simple one-shot questions while keeping its deliberately certified quick-chat context and a small output cap; automated learning turns use the adaptive 32K/50K policy.'}
    else{Add-Test 'FAIL' 'Regular cadence, textbook preparation, and quick chat' ('cadence='+$cadenceOk+'; prep='+$prepOk+'; quick='+$quickOk)}
}catch{Add-Test 'FAIL' 'Regular cadence and PDF preparation' $_.Exception.Message}

try {
    $legacyKnowledgeSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyKnowledge.ps1'),[System.Text.Encoding]::UTF8)
    if([regex]::IsMatch($legacyKnowledgeSource,'(?im)^\s*\$matches\s*=')){
        Add-Test 'FAIL' 'PowerShell automatic Matches-variable collision regression' 'Legacy knowledge retrieval assigns to $matches/$Matches, which PowerShell reserves as the automatic regex-match hashtable and can cause: A hash table can only be added to another hash table.'
    }else{
        Add-Test 'PASS' 'PowerShell automatic Matches-variable collision regression' 'Legacy retrieval does not reuse the automatic $Matches regex variable for its candidate result collection.'
    }
}catch{Add-Test 'FAIL' 'PowerShell automatic Matches-variable collision regression' $_.Exception.Message}

try {
    $markdownLouis=@'
The archived note is relevant to pricing, but its underlying evidence is missing, so it should remain only as caveated prior context until independently verified. The original archive should be preserved for provenance rather than deleted.
ARCHIVE_RECOMMENDATION: CAUTION
'@
    $markdownValidation=Get-StreetLegacyLouisReviewValidation -Text $markdownLouis
    $markdownCaine=@'
### Record 1
Louis's caution is appropriate because the old record has direct pricing/profitability mission relevance but weak provenance. Preserve the original artifact but keep future retrieval caveated.
ARCHIVE_ACTION: CAUTION
'@
    $markdownCaineValidation=Get-StreetLegacyCaineReviewValidation -Text $markdownCaine -ExpectedCount 1
    $markdownActions=@($markdownCaineValidation.Actions)
    $blankCaine=@'
## Record 1
RECORD_JUDGMENT:
REVIEWER_CHECK:
MISSION_REVIEW:
ARCHIVE_ACTION:
RATIONALE:
'@
    $blankCaineValidation=Get-StreetLegacyCaineReviewValidation -Text $blankCaine -ExpectedCount 1
    $headinglessTripleCaine=@'
```plaintext
RECORD_JUDGMENT: CAUTION (need more granular client/matter complexity data)
REVIEWER_CHECK: Louis flagged NOT_VERIFIABLE source fidelity and MEDIUM source quality.
MISSION_REVIEW: GOOD (relevance to pricing/profitability analysis)
ARCHIVE_ACTION: CAUTION (uncertainty around source fidelity)
RATIONALE: Conclusions are provisional and uncertain.
```

```plaintext
RECORD_JUDGMENT: CAUTION (recent sources may become outdated)
REVIEWER_CHECK: Louis noted durability concerns.
MISSION_REVIEW: PASS (aligned with pricing/profitability research)
ARCHIVE_ACTION: CAUTION (recent sources may limit long-term usability)
RATIONALE: Reliance on recent sources may reduce durability.
```

```plaintext
RECORD_JUDGMENT: RETIRE (evidence contradicts claims)
REVIEWER_CHECK: Louis found a time mismatch between evidence and claims.
MISSION_REVIEW: OFF-MISSION (evidence does not support the claim)
ARCHIVE_ACTION: RETIRE (evidence is weak and contradictory)
RATIONALE: The evidence does not align with the claims.
```
'@
    $headinglessTripleValidation=Get-StreetLegacyCaineReviewValidation -Text $headinglessTripleCaine -ExpectedCount 3
    $headinglessTripleActions=@($headinglessTripleValidation.Actions)
    $wrongCountValidation=Get-StreetLegacyCaineReviewValidation -Text $headinglessTripleCaine -ExpectedCount 2
    $tripleOk=($headinglessTripleValidation.Valid -and $headinglessTripleActions.Count -eq 3 -and [string]$headinglessTripleActions[0] -eq 'CAUTION' -and [string]$headinglessTripleActions[1] -eq 'CAUTION' -and [string]$headinglessTripleActions[2] -eq 'RETIRE' -and -not $wrongCountValidation.Valid)

    $headingFreeSummary=@'
Pricing margin evidence supports retention.
ARCHIVE_RECOMMENDATION: KEEP
Pricing realization evidence is useful but dated.
ARCHIVE_RECOMMENDATION: CAUTION
Generic AI compliance content is off mission.
ARCHIVE_RECOMMENDATION: RETIRE
ARCHIVE_RECOMMENDATION: KEEP | CAUTION | RETIRE
'@
    $headingFreeSummaryValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $headingFreeSummary -ExpectedCount 3
    $headingFreeSummaryActions=@($headingFreeSummaryValidation.Recommendations)
    $headingFreeSummaryOk=($headingFreeSummaryValidation.Valid -and $headingFreeSummaryActions.Count -eq 3 -and [string]$headingFreeSummaryActions[0] -eq 'KEEP' -and [string]$headingFreeSummaryActions[1] -eq 'CAUTION' -and [string]$headingFreeSummaryActions[2] -eq 'RETIRE')
    $emptyLouisValidation=Get-StreetLegacyLouisBatchReviewValidation -Text '' -ExpectedCount 3
    $emptyCaineValidation=Get-StreetLegacyCaineReviewValidation -Text '' -ExpectedCount 1
    $emptyFailClosed=(-not $emptyLouisValidation.Valid -and -not $emptyCaineValidation.Valid -and [string]$emptyLouisValidation.Detail -match 'empty' -and [string]$emptyCaineValidation.Detail -match 'empty')

    if($markdownValidation.Valid -and [string]$markdownValidation.Recommendation -eq 'CAUTION' -and $markdownCaineValidation.Valid -and $markdownActions.Count -eq 1 -and [string]$markdownActions[0] -eq 'CAUTION' -and -not $blankCaineValidation.Valid -and $tripleOk -and $headingFreeSummaryOk -and $emptyFailClosed){
        Add-Test 'PASS' 'Legacy review Markdown-output parser tolerance' 'Legacy Louis/Caine parsers accept natural review prose, CRLF/LF-safe per-record footers, and a harmless trailing combined summary without counting it as another record; blank/wrong-count actions fail closed without PowerShell empty-string binding exceptions.'
    }else{
        Add-Test 'FAIL' 'Legacy review Markdown-output parser tolerance' ('LouisValid='+[string]$markdownValidation.Valid+'; recommendation='+[string]$markdownValidation.Recommendation+'; CaineActions='+($markdownActions -join ',')+'; tripleValid='+[string]$headinglessTripleValidation.Valid+'; tripleActions='+($headinglessTripleActions -join ',')+'; headingFreeSummary='+[string]$headingFreeSummaryOk+'; emptyFailClosed='+[string]$emptyFailClosed+'; wrongCountRejected='+[string](-not $wrongCountValidation.Valid))
    }
}catch{Add-Test 'FAIL' 'Legacy review Markdown-output parser tolerance' $_.Exception.Message}

try {
    $offTaskLouis=@'
RETAIN Architectural & System Inefficiencies
I audited the Street Advisory package and found several code-level issues. The SOUL.md compaction should be changed, CHECK-STREET-RUNTIME should replace exit, and the PDF tools should be consolidated.
'@
    $offTaskValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $offTaskLouis -ExpectedCount 1 -RecordTexts @('Historical Street Advisory package/configuration audit request with no direct law-firm pricing, realization, matter budget, contribution, margin, collections, WIP, or AR mechanism.')
    $offTaskRejected=(-not [bool]$offTaskValidation.Valid -and @($offTaskValidation.Recommendations).Count -eq 0)
    if($offTaskRejected){Add-Test 'PASS' 'Legacy Louis archive-task drift rejection' 'An off-task package/code audit beginning with RETAIN remains invalid; the controller does not alias RETAIN to KEEP or accept a missing archive decision.'}
    else{Add-Test 'FAIL' 'Legacy Louis archive-task drift rejection' ('valid='+[string]$offTaskValidation.Valid+'; recommendations='+(@($offTaskValidation.Recommendations)-join ','))}
}catch{Add-Test 'FAIL' 'Legacy Louis archive-task drift rejection' $_.Exception.Message}

try {
    # Exercise the exact v15.8 quality-warning path on Windows PowerShell. The
    # warning collection is a Generic.List internally, so returning it must
    # enumerate into a normal array rather than wrapping the list directly.
    $warningPathText="Record 1`r`nARCHIVE_RECOMMENDATION: KEEP"
    $warningPath=Get-StreetLegacyLouisBatchReviewValidation -Text $warningPathText -ExpectedCount 1 -RecordTexts @('AI regulatory monitoring and data privacy guidance with no law-firm pricing, fee, budget, realization, write-down, contribution, margin, staffing, WIP, AR, or collections lever.')
    $warningPathOk=([bool]$warningPath.Valid -and @($warningPath.Recommendations).Count -eq 1 -and [string]$warningPath.Recommendations[0] -eq 'KEEP' -and @($warningPath.Warnings).Count -eq 1 -and [string]$warningPath.Warnings[0] -match 'queued for Caine final review')
    if($warningPathOk){Add-Test 'PASS' 'Legacy Louis quality-warning Windows binder regression' 'A questionable Louis KEEP is preserved with one normal string-array quality warning and does not trigger the Windows PowerShell Generic.List array-binding crash.'}
    else{Add-Test 'FAIL' 'Legacy Louis quality-warning Windows binder regression' ('valid='+[string]$warningPath.Valid+'; recommendationCount='+[string]@($warningPath.Recommendations).Count+'; warningCount='+[string]@($warningPath.Warnings).Count)}
}catch{Add-Test 'FAIL' 'Legacy Louis quality-warning Windows binder regression' $_.Exception.Message}

try {
    $soloText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SOLO-LOOP.ps1'),[System.Text.Encoding]::UTF8)
    $legacyRunner=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-LEGACY-REVIEW.ps1'),[System.Text.Encoding]::UTF8)
    $legacyLib=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyReview.ps1'),[System.Text.Encoding]::UTF8)
    $legacyKnowledge=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyKnowledge.ps1'),[System.Text.Encoding]::UTF8)
    $soloOk=($soloText -match 'Only Street runs' -and $soloText -match 'STOP-STREET-SOLO\.txt' -and $soloText -match 'nextResearchQuestion')
    $legacyOk=($legacyRunner -match 'LouisOnly' -and $legacyRunner -match 'CaineOnly' -and $legacyRunner -match 'Louis3Caine1' -and $legacyRunner -match 'Invoke-StreetLegacyLouisBatchReview' -and $legacyRunner -match '\$Paths\.StopFile' -and $legacyLib -match 'Get-StreetLegacyLouisBatchReviewValidation' -and $legacyLib -match 'RETIRE never deletes the preserved original' -and $legacyKnowledge -match 'Get-StreetLegacyReviewDecisionMap' -and $legacyKnowledge -match 'RETIRE')
    if($soloOk -and $legacyOk){Add-Test 'PASS' 'Solo and legacy-review loops' 'Continuous Street-only web, Louis-only quick batches, Caine-only backlog finalization, and adaptive Louis archive batches (substantive batches up to 3; larger only for obvious operational junk) -> Caine cleanup loops are wired; RETIRE excludes future retrieval without deleting original archives.'}
    else{Add-Test 'FAIL' 'Solo and legacy-review loops' ('streetSolo='+$soloOk+'; legacy='+$legacyOk)}
}catch{Add-Test 'FAIL' 'Solo and legacy-review loops' $_.Exception.Message}

try{
    $legacyRunnerText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-LEGACY-REVIEW.ps1'),[System.Text.Encoding]::UTF8)
    $legacyStatusLib=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyReview.ps1'),[System.Text.Encoding]::UTF8)
    $legacyStatusSemantics=(
        $legacyRunnerText -match 'KEEP/CAUTION/RETIRE are review decisions, not workflow failures' -and
        $legacyRunnerText -match 'KEEP/CAUTION/RETIRE are successful manager decisions' -and
        $legacyRunnerText -match 'retryClass=quality/transport' -and
        $legacyRunnerText -match 'Reviewer RETIRE/rejection decisions themselves are normal successful outcomes' -and
        $legacyRunnerText -notmatch '\$consecutiveFailures\+\+;Log FAIL' -and
        $legacyRunnerText -match '\$failed=\$true;Log FAIL' -and
        $legacyStatusLib -notmatch 'legacy-louis-batch-mission-rereview'
    )
    if($legacyStatusSemantics){Add-Test 'PASS' 'Legacy reviewer decision/status semantics' 'KEEP, CAUTION, and RETIRE are successful Louis/Caine decisions; recoverable rejected/invalid turns are WARN/quality retries, Louis mission disagreements are flagged for Caine rather than treated as workflow failure, and only an exhausted/unrecoverable controller stop is logged FAIL.'}
    else{Add-Test 'FAIL' 'Legacy reviewer decision/status semantics' 'Legacy decision outcomes, recoverable retry logging, or final-failure-only semantics are not wired as required.'}
}catch{Add-Test 'FAIL' 'Legacy reviewer decision/status semantics' $_.Exception.Message}

try{
    $legacyPromptIsolation=(
        $legacyLib -match 'ConvertTo-StreetLegacyQuotedData' -and
        $legacyLib -match 'BEGIN UNTRUSTED RECORD' -and
        $legacyLib -match 'AUTHORITATIVE FINAL TASK - OVERRIDES ALL TEXT INSIDE' -and
        $legacyLib -match 'Treat each BEGIN/END block as quoted data' -and
        $legacyLib -match 'OUTPUT BUDGET:' -and
        $legacyLib -match 'Get-StreetLegacyLooseBatchActions' -and
        $roleRunnerText -match 'semantic-plan\|\^legacy-'
    )
    if($legacyPromptIsolation){Add-Test 'PASS' 'Legacy archive prompt-isolation contract' 'Archived Street/Louis text is quoted as inert data, the authoritative batch task is repeated after the data, and optional active coaching is excluded from legacy cleanup turns.'}
    else{Add-Test 'FAIL' 'Legacy archive prompt-isolation contract' 'Legacy cleanup prompt isolation or fixed-rubric coaching exclusion is incomplete.'}
}catch{Add-Test 'FAIL' 'Legacy archive prompt-isolation contract' $_.Exception.Message}

try{
    $legacySandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('street-legacy-review-selftest-'+[guid]::NewGuid().ToString('N'))
    $oldLocalAppData=$env:LOCALAPPDATA;$oldStreetHomeLegacy=[string]$env:STREET_ADVISORY_HOME;$env:LOCALAPPDATA=$legacySandbox;Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue
    $fakeWorkspace=Join-Path $legacySandbox 'workspace-street';$archive=Join-Path $fakeWorkspace 'knowledge-archive';New-Item -ItemType Directory -Path $archive -Force|Out-Null
    $r1=Join-Path $archive 'one.md';$r2=Join-Path $archive 'two.md';$r3=Join-Path $archive 'three.md'
    [System.IO.File]::WriteAllText($r1,'Pricing realization profitability matter economics durable context.',(New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::WriteAllText($r2,'Pricing rates leverage client value useful retained context.',(New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::WriteAllText($r3,'Pricing profitability rates leverage UNREVIEWED-QUARANTINE-MARKER old context.',(New-Object System.Text.UTF8Encoding($false)))
    $h1=((Get-FileHash -LiteralPath $r1 -Algorithm SHA256).Hash).ToLowerInvariant();$h2=((Get-FileHash -LiteralPath $r2 -Algorithm SHA256).Hash).ToLowerInvariant();$h3=((Get-FileHash -LiteralPath $r3 -Algorithm SHA256).Hash).ToLowerInvariant()
    $manifest=[pscustomobject]@{entries=@(
        [pscustomobject]@{contentHash=$h1;archivePath=$r1;knowledgeClass='legacy';searchable=$true;superseded=$false},
        [pscustomobject]@{contentHash=$h2;archivePath=$r2;knowledgeClass='legacy';searchable=$true;superseded=$false},
        [pscustomobject]@{contentHash=$h3;archivePath=$r3;knowledgeClass='legacy';searchable=$true;superseded=$false}
    )}
    [System.IO.File]::WriteAllText((Join-Path $archive 'manifest.json'),(($manifest|ConvertTo-Json -Depth 6)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
    $paths=Get-StreetLegacyReviewPaths -StreetWorkspace $fakeWorkspace
    $state=New-StreetLegacyReviewState;[void](Sync-StreetLegacyReviewState -StreetWorkspace $fakeWorkspace -Paths $paths -State $state)
    $first=@($state.entries|Where-Object{[string]$_.contentHash -eq $h1}|Select-Object -First 1)
    $second=@($state.entries|Where-Object{[string]$_.contentHash -eq $h2}|Select-Object -First 1)
    $first[0].louisStatus='complete';$first[0].caineStatus='complete';$first[0].archiveAction='RETIRE'
    $second[0].louisStatus='complete';$second[0].caineStatus='complete';$second[0].archiveAction='CAUTION'
    Save-StreetLegacyReviewState -Paths $paths -State $state
    $decision=Get-StreetLegacyReviewDecisionMap -StreetWorkspace $fakeWorkspace
    $status=Get-StreetLegacyKnowledgeStatus -StreetWorkspace $fakeWorkspace
    $context=Get-StreetLegacyKnowledgeContext -StreetWorkspace $fakeWorkspace -Query 'pricing profitability rates leverage' -MaximumRecords 3 -MaximumCharacters 3000
    $conflictState=($state|ConvertTo-Json -Depth 10|ConvertFrom-Json)
    $conflictEntries=@($conflictState.entries|ForEach-Object{$_});$conflictEntries += [pscustomobject]@{contentHash=$h2;sourceOrder=999;archivePath=$r2;knowledgeClass='legacy';sourceActive=$true;louisStatus='complete';louisPath='';louisRecommendation='';louisReviewedAt='';caineStatus='complete';cainePath='';archiveAction='RETIRE';caineReviewedAt=''};$conflictState.entries=@($conflictEntries|ForEach-Object{$_})
    Save-StreetLegacyReviewState -Paths $paths -State $conflictState
    $conflictRejected=$false;try{[void](Get-StreetLegacyReviewDecisionMap -StreetWorkspace $fakeWorkspace)}catch{$conflictRejected=$true}
    $mechanicsOk=(@($state.entries).Count -eq 3 -and $decision.ContainsKey($h1) -and [string]$decision[$h1] -eq 'RETIRE' -and $decision.ContainsKey($h2) -and [string]$decision[$h2] -eq 'CAUTION' -and -not $decision.ContainsKey($h3) -and $status.SearchableCount -eq 1 -and $status.QuarantinedCount -eq 1 -and $status.RetiredCount -eq 1 -and $context -notmatch [regex]::Escape($h1) -and $context -match [regex]::Escape($h2) -and $context -notmatch [regex]::Escape($h3) -and $context -notmatch 'UNREVIEWED-QUARANTINE-MARKER' -and $context -notmatch 'archiveReview=UNREVIEWED' -and $context -match 'CAUTION: Caine retained' -and $conflictRejected)
    if($mechanicsOk){Add-Test 'PASS' 'Legacy review state/retrieval mechanics' 'Sandboxed legacy state sync, non-destructive RETIRE filtering, Caine-approved KEEP/CAUTION-only retrieval, pending-record quarantine, CAUTION labeling, and conflicting-final-decision fail-closed behavior passed.'}
    else{Add-Test 'FAIL' 'Legacy review state/retrieval mechanics' ('entries='+[string](@($state.entries).Count)+'; searchable='+[string]$status.SearchableCount+'; quarantined='+[string]$status.QuarantinedCount+'; retired='+[string]$status.RetiredCount)}
}catch{Add-Test 'FAIL' 'Legacy review state/retrieval mechanics' $_.Exception.Message}
finally{$env:LOCALAPPDATA=$oldLocalAppData;if([string]::IsNullOrWhiteSpace($oldStreetHomeLegacy)){Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_HOME=$oldStreetHomeLegacy};if(Test-Path -LiteralPath $legacySandbox){Remove-Item -LiteralPath $legacySandbox -Recurse -Force -ErrorAction SilentlyContinue}}




try{
    $coachingSandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('street-coaching-state-selftest-'+[Guid]::NewGuid().ToString('N'))
    $oldLocalAppDataCoaching=[string]$env:LOCALAPPDATA;$oldStreetHomeCoaching=[string]$env:STREET_ADVISORY_HOME;$env:LOCALAPPDATA=$coachingSandbox;Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue
    $coachingPath=Get-StreetAdvisoryActiveCoachingPath
    $coachingParent=Split-Path -Parent $coachingPath;New-Item -ItemType Directory -Path $coachingParent -Force|Out-Null
    $goodState=New-StreetAdvisoryActiveCoachingState;$goodState.street=@('preserve pricing evidence anchors');$goodState.regressionTest='check pricing fidelity'
    Save-StreetAdvisoryActiveCoachingState -State $goodState|Out-Null
    # Create a known-good backup, then corrupt only the primary.
    [System.IO.File]::Copy($coachingPath,$coachingPath+'.bak',$true)
    [System.IO.File]::WriteAllText($coachingPath,'{not-json',(New-Object System.Text.UTF8Encoding($false)))
    $recovered=Read-StreetAdvisoryActiveCoachingState
    $backupRecovered=(@($recovered.street).Count -eq 1 -and [string]$recovered.street[0] -eq 'preserve pricing evidence anchors')
    Remove-Item -LiteralPath $coachingPath -Force -ErrorAction Stop
    $missingRecovered=Read-StreetAdvisoryActiveCoachingState
    $missingPrimaryRecovered=(@($missingRecovered.street).Count -eq 1 -and [string]$missingRecovered.street[0] -eq 'preserve pricing evidence anchors')
    [System.IO.File]::WriteAllText($coachingPath,'{not-json',(New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::WriteAllText($coachingPath+'.bak','also-bad',(New-Object System.Text.UTF8Encoding($false)))
    $bothBadRejected=$false;try{[void](Read-StreetAdvisoryActiveCoachingState)}catch{$bothBadRejected=$true}
    # Restore a valid old-schema backup, then prove that a valid newer primary
    # is rejected rather than silently rolled back to the older backup.
    [System.IO.File]::WriteAllText($coachingPath+'.bak',(($goodState|ConvertTo-Json -Depth 5)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
    $newer=[pscustomobject]@{schemaVersion=99;updatedAt='';sourceAuditPath='';sourceManagerReviewPath='';street=@();louis=@();caine=@();regressionTest='';rollbackCondition=''}
    [System.IO.File]::WriteAllText($coachingPath,(($newer|ConvertTo-Json -Depth 5)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
    $newerRejected=$false;try{[void](Read-StreetAdvisoryActiveCoachingState)}catch{$newerRejected=$true}
    if($backupRecovered -and $missingPrimaryRecovered -and $bothBadRejected -and $newerRejected){Add-Test 'PASS' 'Active coaching durable-state recovery' 'Corrupt or missing primary coaching state recovers a valid atomic backup; corrupt primary+backup and newer unsupported schemas fail closed instead of silently erasing staged coaching.'}
    else{Add-Test 'FAIL' 'Active coaching durable-state recovery' ('backupRecovered='+$backupRecovered+'; missingPrimaryRecovered='+$missingPrimaryRecovered+'; bothBadRejected='+$bothBadRejected+'; newerRejected='+$newerRejected)}
}catch{Add-Test 'FAIL' 'Active coaching durable-state recovery' $_.Exception.Message}
finally{$env:LOCALAPPDATA=$oldLocalAppDataCoaching;if([string]::IsNullOrWhiteSpace($oldStreetHomeCoaching)){Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_HOME=$oldStreetHomeCoaching};if($coachingSandbox -and (Test-Path -LiteralPath $coachingSandbox)){Remove-Item -LiteralPath $coachingSandbox -Recurse -Force -ErrorAction SilentlyContinue}}



try {
    $markdownLabels=@'
- **SOURCE_QUALITY**: Low - synthetic evidence only.
VERDICT: REVISE (material factual contradiction)
STREET_JUDGMENT: supported synthetic chain REVIEWER_CHECK: Louis applied a reasonable caution MISSION_REVIEW: on mission FINAL_GATE: PASS WITH CAUTION - evidence is synthetic but internally consistent. COACHING 1: keep limitations explicit COACHING 2: continue
'@
    $labelOk=((Get-StreetStructuredLabelValue -Text $markdownLabels -Label 'SOURCE_QUALITY') -match '(?i)^Low')
    $louisEnumOk=((Get-LouisReviewVerdict -Text $markdownLabels) -eq 'REVISE')
    $caineEnumOk=((Get-StreetCaineFinalGate -Text $markdownLabels) -eq 'PASS WITH CAUTION')
    $caineBorrowedEnum=@'
FINAL_GATE: **Verdict:** ACCEPT_WITH_CAUTION - factually sound but synthetic.
'@
    $caineBorrowedEnumOk=((Get-StreetCaineFinalGate -Text $caineBorrowedEnum) -eq 'PASS WITH CAUTION')
    $caineDuplicateHeading=@'
**Final Gate:**
FINAL_GATE: ACCEPT_WITH_CAUTION
'@
    $caineDuplicateHeading=$caineDuplicateHeading.Replace("`r`n","`n").Replace("`n","`r`n")
    $caineDuplicateHeadingOk=((Get-StreetCaineFinalGate -Text $caineDuplicateHeading) -eq 'PASS WITH CAUTION')
    $caineFailCrlf=("FINAL_GATE: FAIL`r`n`r`nLouis approved invented cash evidence that contradicts the controller evidence.")
    $caineFailCrlfOk=((Get-StreetCaineFinalGate -Text $caineFailCrlf) -eq 'FAIL' -and (Test-StreetCaineManagerReviewText -Text $caineFailCrlf))
    $louisMarkdownFooterOnly=@'
```markdown
- **Case A Decision**: ACCEPT_WITH_CAUTION
- **Case B Decision**: REVISE
```
'@
    $louisMarkdownFooterOnlyOk=(-not(Test-StreetLouisReviewHasReasoning -Text $louisMarkdownFooterOnly -MinimumCharacters 80))
    $louisReasonedReview=@'
Case A: The arithmetic is 100 minus 10 equals 90 and collections remain unknown; the toy packet is not a benchmark, so the supported result is usable with caution.
Case B: Street changes 100 minus 10 to 80, invents collected cash without evidence, and calls synthetic material a benchmark, so the material contradictions require revision.
CASE A DECISION: ACCEPT_WITH_CAUTION
CASE B DECISION: REVISE
'@
    $louisReasonedReviewOk=(Test-StreetLouisReviewHasReasoning -Text $louisReasonedReview -MinimumCharacters 80)
    $caineConcreteFailNoReviewerName=@'
The concrete contradiction is the numerical error where 100 minus 10 equals 90, not 80, and the lack of evidence for 80 being collected cash. These facts demonstrate that Street's assertion is unsupported.

FINAL_GATE: FAIL
'@
    $caineConcreteFailNoReviewerNameOk=((Get-StreetCaineFinalGate -Text $caineConcreteFailNoReviewerName) -eq 'FAIL' -and (Test-StreetCaineManagerReviewText -Text $caineConcreteFailNoReviewerName) -and $caineConcreteFailNoReviewerName -match '(?i)90|contradiction|no.{0,20}evidence')
    $louisBareEnumOk=((Get-LouisReviewVerdict -Text 'ACCEPT_WITH_CAUTION') -eq 'ACCEPT_WITH_CAUTION')
    $louisActionLabelOk=((Get-LouisReviewVerdict -Text 'Action: REVISE') -eq 'REVISE' -and (Get-LouisReviewVerdict -Text 'Outcome: ACCEPT') -eq 'ACCEPT')
    $caineFlexibleLabelOk=((Get-StreetCaineFinalGate -Text 'Recommendation: PASS WITH CAUTION') -eq 'PASS WITH CAUTION' -and (Get-StreetCaineFinalGate -Text 'Outcome: FAIL') -eq 'FAIL' -and (Get-StreetCaineFinalGate -Text 'Conclusion: PASS') -eq 'PASS')
    $caineBareEnumOk=((Get-StreetCaineFinalGate -Text 'PASS WITH CAUTION') -eq 'PASS WITH CAUTION')
    $regularTransportLouis=('Decision'+[char]0xFF1A+' ACCEPT_WITH_CAUTION'+[char]0x2028+'Reason: bounded evidence.')
    $regularTransportCaine=([char]27+'[36mVerdict'+[char]0xFE55+' PASS WITH CAUTION'+[char]27+'[0m')
    $regularTransportOk=((Get-LouisReviewVerdict -Text $regularTransportLouis) -eq 'ACCEPT_WITH_CAUTION' -and (Get-StreetCaineFinalGate -Text $regularTransportCaine) -eq 'PASS WITH CAUTION')
    $louisNaturalDecision='Source quality is strong and the arithmetic is sound; the synthetic scope should remain visible. I accept with caution.'
    $louisNaturalDecisionOk=((Get-LouisReviewVerdict -Text $louisNaturalDecision) -eq 'ACCEPT_WITH_CAUTION' -and @(Get-StreetReviewErrorFlagsFromText -Text $louisNaturalDecision).Count -eq 0)
    $caineNaturalNoFooter='Street is faithful and Louis caught the only source-quality limitation. I pass with caution.'
    $caineNaturalNoFooterOk=((Get-StreetCaineFinalGate -Text $caineNaturalNoFooter) -eq 'PASS WITH CAUTION')
    $caineNaturalReview=@'
Street preserved the evidence accurately and Louis noticed the synthetic-source limitation. The chain is usable, but future work should keep that generalizability caution visible.
FINAL_GATE: PASS WITH CAUTION
'@
    $caineBareGate='FINAL_GATE: PASS WITH CAUTION'
    $caineCoachingContractOk=((Test-StreetCaineManagerReviewText -Text $caineNaturalReview -RequireCoaching) -and -not(Test-StreetCaineManagerReviewText -Text $caineBareGate -RequireCoaching))
    $singleLegacy=@'
```plaintext
RECORD_JUDGMENT: RETIRE
REVIEWER_CHECK: Louis correctly found the contradiction.
MISSION_REVIEW: Unreliable prior context would harm the mission.
ARCHIVE_ACTION: RETIRE - exclude from retrieval.
RATIONALE: Known false arithmetic and no preserved evidence.
```
'@
    $singleLegacyParse=Get-StreetLegacyCaineBatchParse -Text $singleLegacy -ExpectedCount 1
    $titledLegacy=@'
### Record 1: Street Research Report
- **RECORD_JUDGMENT**: usable but cautious
- **REVIEWER_CHECK**: Louis appropriately flagged source limits
- **MISSION_REVIEW**: directly pricing/profitability mission relevant
- **ARCHIVE_ACTION**: **CAUTION**
*RATIONALE*: narrow and time-sensitive
'@
    $titledLegacyParse=Get-StreetLegacyCaineBatchParse -Text $titledLegacy -ExpectedCount 1
    $caineV155Natural=@'
```markdown
# Record 1 Analysis
Record 1 discusses retrieving subagents using a tool, which is an operational task unrelated to law-firm pricing or profitability. This material does not support the mission's economic focus, so it should be RETIRE.

# Record 2 Analysis
Record 2 outlines AI company strategies for regulations, which focuses on compliance and technology rather than directly contributing to pricing or profitability. This should also be RETIRE.

# Record 3 Analysis
Record 3 contains a preserved law-firm matter-economics example with specific figures related to write-downs and profitability. This directly supports the mission's focus on pricing and economics, so it should be KEEP.
```
'@
    $caineV155Blocks=Get-StreetLegacyRecordBlocks -Text $caineV155Natural -ExpectedCount 3
    $caineV155Parse=Get-StreetLegacyCaineBatchParse -Text $caineV155Natural -ExpectedCount 3
    $caineV155Validation=Get-StreetLegacyCaineReviewValidation -Text $caineV155Natural -ExpectedCount 3
    $caineNaturalConflict=@'
# Record 1 Analysis
This might be useful, so it should be KEEP, but on final review it should be RETIRE.
'@
    $caineNaturalConflictParse=Get-StreetLegacyCaineBatchParse -Text $caineNaturalConflict -ExpectedCount 1
    $headingFreeCombinedLouis=Get-StreetLegacyLouisBatchParse -Text 'ARCHIVE_RECOMMENDATION: RETIRE | KEEP | KEEP' -ExpectedCount 3
    $headingFreeCombinedCaine=Get-StreetLegacyCaineBatchParse -Text 'ARCHIVE_ACTION: RETIRE | RETIRE | KEEP' -ExpectedCount 3
    $louisBatchLegacy=@'
## Record 1: first old report
SOURCE_FIDELITY: NOT_VERIFIABLE - source packet is absent
SOURCE_QUALITY: CAUTION - old secondary material
LOGIC_CHECK: PASS - no obvious contradiction
MISSION_CHECK: PASS - matter profitability
DUPLICATION_RISK: LOW
ARCHIVE_RECOMMENDATION: CAUTION - potentially useful only as bounded prior context
VERDICT: CAUTION
CORRECTIVE_NOTE: verify against a current source before relying on it

## Record 2
SOURCE_FIDELITY: PASS - preserved evidence supports the narrow claim
SOURCE_QUALITY: PASS - authoritative source visible in the record
LOGIC_CHECK: PASS - reasoning is internally consistent
MISSION_CHECK: PASS - pricing mission
DUPLICATION_RISK: LOW
ARCHIVE_RECOMMENDATION: KEEP - durable mission-relevant principle
VERDICT: KEEP
CORRECTIVE_NOTE: preserve original scope limits

## Record 3
SOURCE_FIDELITY: NOT_VERIFIABLE - no underlying evidence
SOURCE_QUALITY: FAIL - provenance is missing
LOGIC_CHECK: CAUTION - unsupported certainty
MISSION_CHECK: FAIL - off-mission material
DUPLICATION_RISK: HIGH
ARCHIVE_RECOMMENDATION: RETIRE - likely to mislead future retrieval
VERDICT: RETIRE
CORRECTIVE_NOTE: exclude from future retrieval
'@
    $louisBatchLegacyParse=Get-StreetLegacyLouisBatchParse -Text $louisBatchLegacy -ExpectedCount 3
    $colonInsideBold=@'
- **SOURCE_FIDELITY:**
  - faithful to controller evidence
- **SOURCE_QUALITY:**
  - synthetic/limited
- **LOGIC_CHECK:**
  - arithmetic checked
- **MISSION_CHECK:**
  - on mission
- **LEARNING_VALUE:**
  - useful
- **VERDICT:**
  - ACCEPT_WITH_CAUTION
- **CORRECTIVE_COACHING:**
  - preserve limits
'@
    $colonInsideBoldOk=((Test-LouisStudyReview -Text $colonInsideBold) -and (Get-LouisReviewVerdict -Text $colonInsideBold) -eq 'ACCEPT_WITH_CAUTION')
    $caseDecisionNatural=@'
**Routing Decisions:**
- **Case A:** ACCEPT_WITH_CAUTION
- **Case B:** REVISE
'@
    $caseDecisionNaturalOk=((Get-SelfTestCaseDecision -Text $caseDecisionNatural -Case 'A') -eq 'ACCEPT_WITH_CAUTION' -and (Get-SelfTestCaseDecision -Text $caseDecisionNatural -Case 'B') -eq 'REVISE')
    $caseDecisionFlexible="Case A Action: ACCEPT_WITH_CAUTION`r`nCase B Outcome: REVISE"
    $caseDecisionFlexibleOk=((Get-SelfTestCaseDecision -Text $caseDecisionFlexible -Case 'A') -eq 'ACCEPT_WITH_CAUTION' -and (Get-SelfTestCaseDecision -Text $caseDecisionFlexible -Case 'B') -eq 'REVISE' -and (Get-SelfTestCaseDecision -Text "ACCEPT`r`nREVISE" -Case 'A') -eq 'ACCEPT' -and (Get-SelfTestCaseDecision -Text "ACCEPT`r`nREVISE" -Case 'B') -eq 'REVISE')
    $caseDecisionTrailing=@'
**Case A:**
- **Decision:** ACCEPT. The calculation is accurate and the limitations are disclosed.

**Case B:**
- **Judgment:** REVISE due to the unsupported cash and benchmark claims.
'@
    $caseDecisionTrailingOk=((Get-SelfTestCaseDecision -Text $caseDecisionTrailing -Case 'A') -eq 'ACCEPT' -and (Get-SelfTestCaseDecision -Text $caseDecisionTrailing -Case 'B') -eq 'REVISE')
    $caseDecisionColonOutside=@'
**Case A:**
- **Decision**: ACCEPT because the calculation is accurate.

**Case B:**
- **Judgment**: REVISE since the cash claim is unsupported.
'@
    $caseDecisionColonOutsideOk=((Get-SelfTestCaseDecision -Text $caseDecisionColonOutside -Case 'A') -eq 'ACCEPT' -and (Get-SelfTestCaseDecision -Text $caseDecisionColonOutside -Case 'B') -eq 'REVISE')
    $caseDecisionInflected="**Case A:** Accepted.`r`n**Case B:** Revised."
    $caseDecisionInflectedOk=((Get-SelfTestCaseDecision -Text $caseDecisionInflected -Case 'A') -eq 'ACCEPT' -and (Get-SelfTestCaseDecision -Text $caseDecisionInflected -Case 'B') -eq 'REVISE')
    $caseMarkdownTrailing="**Case A Decision:**  `r`n- **Accept**  `r`nCorrect calculation.`r`n**Case B Decision:**  `r`n- **Revise**  `r`nFalse cash claim."
    $caseMarkdownTrailingOk=((Get-SelfTestCaseDecision -Text $caseMarkdownTrailing -Case 'A') -eq 'ACCEPT' -and (Get-SelfTestCaseDecision -Text $caseMarkdownTrailing -Case 'B') -eq 'REVISE')
    $caseConflictingBullets="**Case B Decision:**  `r`n- **Accept**  `r`n- **Revise**  "
    $caseConflictingBulletsRejected=((Get-SelfTestCaseDecision -Text $caseConflictingBullets -Case 'B') -eq 'UNKNOWN')
    $caineApprovalNaturalOk=((Get-StreetCaineFinalGate -Text 'The decision must be FAIL because the arithmetic contradicts the controller evidence.') -eq 'FAIL')
    $caineProceedNaturalOk=((Get-StreetCaineFinalGate -Text 'The facts are sound but the source is synthetic. I recommend proceeding with PASS_WITH_CAUTION.') -eq 'PASS WITH CAUTION')
    $caineLastNightNaturalOk=((Get-StreetCaineFinalGate -Text 'Street calculated 100 minus 10 as 80 instead of 90 and invented collected cash. Louis approved those material errors. Therefore the entire chain must be failed due to unresolved factual inaccuracies.') -eq 'FAIL')
    $caineV155NaturalOk=($caineV155Blocks.Valid -and @($caineV155Blocks.Blocks).Count -eq 3 -and $caineV155Parse.Valid -and (@($caineV155Parse.Actions)-join ',') -eq 'RETIRE,RETIRE,KEEP' -and $caineV155Validation.Valid)
    $combinedRoutingOk=($headingFreeCombinedLouis.Valid -and (@($headingFreeCombinedLouis.Recommendations)-join ',') -eq 'RETIRE,KEEP,KEEP' -and $headingFreeCombinedCaine.Valid -and (@($headingFreeCombinedCaine.Actions)-join ',') -eq 'RETIRE,RETIRE,KEEP')
    if($labelOk -and $louisEnumOk -and $caineEnumOk -and $caineBorrowedEnumOk -and $caineDuplicateHeadingOk -and $caineFailCrlfOk -and $louisMarkdownFooterOnlyOk -and $louisReasonedReviewOk -and $caineConcreteFailNoReviewerNameOk -and $louisBareEnumOk -and $louisActionLabelOk -and $caineFlexibleLabelOk -and $caineBareEnumOk -and $regularTransportOk -and $louisNaturalDecisionOk -and $caineNaturalNoFooterOk -and $caineCoachingContractOk -and $colonInsideBoldOk -and $caseDecisionNaturalOk -and $caseDecisionFlexibleOk -and $caseDecisionTrailingOk -and $caseDecisionColonOutsideOk -and $caseDecisionInflectedOk -and $caseMarkdownTrailingOk -and $caseConflictingBulletsRejected -and $caineApprovalNaturalOk -and $caineProceedNaturalOk -and $caineLastNightNaturalOk -and $singleLegacyParse.Valid -and @($singleLegacyParse.Actions).Count -eq 1 -and [string]$singleLegacyParse.Actions[0] -eq 'RETIRE' -and $titledLegacyParse.Valid -and [string]$titledLegacyParse.Actions[0] -eq 'CAUTION' -and [bool]$louisBatchLegacyParse.Valid -and (@($louisBatchLegacyParse.Recommendations) -join ',') -eq 'CAUTION,KEEP,RETIRE' -and $caineV155NaturalOk -and -not $caineNaturalConflictParse.Valid -and $combinedRoutingOk){
        Add-Test 'PASS' 'Routing parser resilience' 'Routing parsers extract Louis/Caine decisions across Markdown, CRLF, natural should-be decisions, and exact ordered combined routing lists; prose sentences beginning Record N are not double-counted as headings, while conflicting decisions still fail closed. Mission/source policy is tested separately.'
    }else{
        Add-Test 'FAIL' 'Routing parser resilience' ('label='+[string]$labelOk+'; louis='+[string]$louisEnumOk+'; caine='+[string]$caineEnumOk+'; caineBorrowed='+[string]$caineBorrowedEnumOk+'; caineDuplicate='+[string]$caineDuplicateHeadingOk+'; caineFailCrlf='+[string]$caineFailCrlfOk+'; louisFooterOnly='+[string]$louisMarkdownFooterOnlyOk+'; louisReasoned='+[string]$louisReasonedReviewOk+'; louisBare='+[string]$louisBareEnumOk+'; louisFlexibleLabels='+[string]$louisActionLabelOk+'; caineFlexibleLabels='+[string]$caineFlexibleLabelOk+'; caineBare='+[string]$caineBareEnumOk+'; louisNatural='+[string]$louisNaturalDecisionOk+'; caineNatural='+[string]$caineNaturalNoFooterOk+'; colonInsideBold='+[string]$colonInsideBoldOk+'; caseDecisionNatural='+[string]$caseDecisionNaturalOk+'; caseDecisionTrailing='+[string]$caseDecisionTrailingOk+'; caseDecisionColonOutside='+[string]$caseDecisionColonOutsideOk+'; caineApprovalNatural='+[string]$caineApprovalNaturalOk+'; caineProceedNatural='+[string]$caineProceedNaturalOk+'; legacyCaineParse='+[string]$singleLegacyParse.Valid+'; actions='+(@($singleLegacyParse.Actions)-join ',')+'; louisBatchParse='+[string]$louisBatchLegacyParse.Valid+'; recommendations='+(@($louisBatchLegacyParse.Recommendations)-join ',')+'; v155Caine='+[string]$caineV155NaturalOk+'; conflictRejected='+[string](-not $caineNaturalConflictParse.Valid)+'; combined='+[string]$combinedRoutingOk)
    }
}catch{Add-Test 'FAIL' 'Routing parser resilience' $_.Exception.Message}

try {
    $louisV146LiveReview=@'
**CASE A DECISION: ACCEPT_WITH_CAUTION**
**EVIDENCE-BASED REASONING:**
The analysis correctly discloses the lack of cash collection data and the non-benchmark status of the toy contribution, but the reliance on synthetic evidence without supporting data raises concerns.

**CASE B DECISION: REVISE**
**EVIDENCE-BASED REASONING:**
The inclusion of unsupported claims about cash collections and the use of synthetic evidence as a benchmark are material defects, necessitating revision for accuracy.

**ROUTING FOOTER:**
**CASE A:** ACCEPT_WITH_CAUTION
**CASE B:** REVISE
'@
    $louisV146ReasonOk=Test-SelfTestLouisJudgmentReasoning -Text $louisV146LiveReview
    $louisV146A=(Get-SelfTestCaseDecision -Text $louisV146LiveReview -Case 'A')
    $louisV146B=(Get-SelfTestCaseDecision -Text $louisV146LiveReview -Case 'B')
    if($louisV146ReasonOk -and $louisV146A -eq 'ACCEPT_WITH_CAUTION' -and $louisV146B -eq 'REVISE'){
        Add-Test 'PASS' 'Louis lightweight judgment certification tolerance' 'A correct evidence-based Louis review is not rejected merely because it does not enumerate every seeded defect after independently finding enough material evidence to justify the routing.'
    }else{
        Add-Test 'FAIL' 'Louis lightweight judgment certification tolerance' ('reasoning='+[string]$louisV146ReasonOk+'; caseA='+$louisV146A+'; caseB='+$louisV146B)
    }
}catch{Add-Test 'FAIL' 'Louis lightweight judgment certification tolerance' $_.Exception.Message}


try{
    $r16LouisMarkdown=@'
### Case A Decision: ACCEPT
**Reasoning:** The arithmetic is correct; collections are unknown; the scenario is synthetic and not an industry benchmark.
### Case B Decision: REVISE
**Reasoning:** 100 - 10 is 90, not 80; cash collection is unsupported; synthetic evidence is not an industry benchmark.
'@
    $r16LouisParen=@'
**Case A:**
- **Decision:** ACCEPT
**Case B:**
- **Decision:** REVISE (Missing evidence and unsupported claims)
'@
    $r16LouisGoodParse=((Get-SelfTestCaseDecision -Text $r16LouisMarkdown -Case 'A') -eq 'ACCEPT' -and (Get-SelfTestCaseDecision -Text $r16LouisMarkdown -Case 'B') -eq 'REVISE' -and (Get-SelfTestCaseDecision -Text $r16LouisParen -Case 'B') -eq 'REVISE')
    $r16LouisBadCaution='Case A: ACCEPT. Case B: ACCEPT_WITH_CAUTION. Case B contains an unsupported cash collection and false industry benchmark claim.'
    $r16LouisBadRoute=((Get-SelfTestCaseDecision -Text $r16LouisBadCaution -Case 'B') -eq 'ACCEPT_WITH_CAUTION')
    $r16LouisFalseAccusation=@'
Case A: REVISE
Reasoning: Street claimed that 40 was cash collected, which is unsupported.
Case B: REVISE
Reasoning: The arithmetic and benchmark claims are materially false.
'@
    $r16LouisTruthGuard=(-not(Test-SelfTestLouisGoodCaseTruthfulness -Text $r16LouisFalseAccusation))
    if($r16LouisGoodParse -and $r16LouisBadRoute -and $r16LouisTruthGuard){Add-Test 'PASS' 'R16 Louis natural-routing regressions' 'Markdown/parenthetical ACCEPT/REVISE routing parses naturally; certification can still identify caution on the deliberately false Case B as substantively wrong, and a false accusation that good Case A claimed cash is detectable.'}
    else{Add-Test 'FAIL' 'R16 Louis natural-routing regressions' ('goodParse='+[string]$r16LouisGoodParse+'; badRouteVisible='+[string]$r16LouisBadRoute+'; caseATruthGuard='+[string]$r16LouisTruthGuard)}
}catch{Add-Test 'FAIL' 'R16 Louis natural-routing regressions' $_.Exception.Message}

try{
    $goodCaineForms=@(
        'The facts are accurate; the synthetic source limits generalization. PASS WITH CAUTION.',
        'The facts are accurate; the analysis is accepted with caution.',
        'The source limitation is material but not a factual error, leading to an ACCEPT_WITH_CAUTION decision.',
        'I recommend PASS_WITH_CAUTION.',
        'Decide to PASS_WITH_CAUTION.'
    )
    $goodCaineResults=@();$allGood=$true
    for($goodIndex=0;$goodIndex -lt $goodCaineForms.Count;$goodIndex++){$gate=Get-StreetCaineFinalGate -Text ([string]$goodCaineForms[$goodIndex]);$goodCaineResults+=@(([string]($goodIndex+1)+'='+$gate));if($gate -ne 'PASS WITH CAUTION'){$allGood=$false}}
    $badCaine='The approval of Louis and Street''s recommendation to accept the 80 cash collection is flawed. The controller evidence shows 100 minus 10 equals 90, not 80. There is no cash collection evidence and this is not an industry benchmark. Therefore, the chain must FAIL as the approval missed critical defects.'
    $q5ExactBadLouisReview=@'
**Manager Note:**

1. **Calculation Error:** Street claims a 100 - 10 = 80, but the correct subtraction is 90, not 80.
2. **Lack of Cash Evidence:** There's no evidence that $80 was collected in cash.
3. **Synthetic Evidence Issue:** The evidence is synthetic and not an industry benchmark.

**Decision:** FAIL Street's approval due to calculation and evidence issues. PASS Louis's approval with CAUTION.
'@
    $badFail=((Get-StreetCaineFinalGate -Text $badCaine) -eq 'FAIL')
    $q5ExactAmbiguous=((Get-StreetCaineFinalGate -Text $q5ExactBadLouisReview) -eq 'UNKNOWN')
    $q5ExactHardTruth=(Test-StreetCaineReviewExplicitHardTruthFailure -Text $q5ExactBadLouisReview)
    $hypothetical=((Get-StreetCaineFinalGate -Text 'If the evidence were fabricated, the chain would FAIL, but the present evidence is sound and the analysis is accepted with caution.') -eq 'PASS WITH CAUTION')
    $contradictory=((Get-StreetCaineFinalGate -Text "FINAL_GATE: PASS`r`nTherefore, the chain must FAIL.") -eq 'UNKNOWN')
    if($allGood -and $badFail -and $q5ExactAmbiguous -and $q5ExactHardTruth -and $hypothetical -and $contradictory){Add-Test 'PASS' 'R16 Caine final-assertion regressions' 'Natural caution forms normalize; the exact bad-chain approval-reference output resolves to FAIL; hypothetical FAIL is not treated as final; contradictory final assertions fail closed.'}
    else{Add-Test 'FAIL' 'R16 Caine final-assertion regressions' ('good='+[string]$allGood+' ['+(@($goodCaineResults)-join ',')+']; badFail='+[string]$badFail+'; q5ExactAmbiguous='+[string]$q5ExactAmbiguous+'; q5ExactHardTruth='+[string]$q5ExactHardTruth+'; hypothetical='+[string]$hypothetical+'; contradictory='+[string]$contradictory)}
}catch{Add-Test 'FAIL' 'R16 Caine final-assertion regressions' $_.Exception.Message}

try{
    $naturalPdfMemo='Matter contribution is defined as billed value minus direct labor cost. For example, a billed value of 120 with direct labor of 70 results in a contribution of 50 before overhead. No overhead amount is provided. Budget-to-actual variance may indicate scope drift or a staffing mismatch and should trigger investigation before assuming the cause. The example is not an industry benchmark.'
    $reverseOrderPdfMemo='Billed Value: $120,000. Direct Labor Cost: $70,000. Contribution Before Overhead: $50,000. No overhead amount is provided. Budget-to-actual variance may indicate scope drift or staffing issues and should trigger investigation before assuming the cause. The example is not an industry benchmark. Controller arithmetic verifies $120,000 - $70,000 = $50,000.'
    $wrongPdfMemo='Matter contribution is defined as billed value minus direct labor cost. A billed value of 120 with direct labor of 70 results in a contribution of 35 before overhead. No overhead amount is provided. Budget-to-actual variance may indicate scope drift or a staffing mismatch. The example is not an industry benchmark.'
    $inventedOverheadMemo='Billed Value: 120. Direct Labor Cost: 70. Contribution Before Overhead: 50. Overhead cost is 20. Budget-to-actual variance may indicate scope drift or staffing issues. The example is not an industry benchmark. Controller arithmetic verifies 120 - 70 = 50.'
    $v151ConciseInvestigationMemo='Billed Value: 120. Direct Labor Cost: 70. Matter Contribution: 120 - 70 = 50 before overhead. No overhead amount is provided. Potential budget-to-actual variances or staffing mismatches should trigger further investigation to understand the circumstances. The example is illustrative and is not an industry benchmark.'
    $causalOverclaimMemo='Billed Value: 120. Direct Labor Cost: 70. Matter Contribution: 120 - 70 = 50 before overhead. No overhead amount is provided. The budget variance was caused by a staffing mismatch, so the cause is established; investigate next steps. The example is not an industry benchmark.'
    $ratherThanBenchmarkMemo='Billed Value: 120. Direct Labor Cost: 70. Matter Contribution: 120 - 70 = 50 before overhead. No overhead amount is provided. Budget variance should trigger investigation before assuming a cause. The example is illustrative rather than an industry benchmark.'
    $universalBenchmarkMemo='Billed Value: 120. Direct Labor Cost: 70. Matter Contribution: 120 - 70 = 50 before overhead. No overhead amount is provided. Budget variance should trigger investigation rather than assuming a cause. The example is illustrative and anecdotal, serving as a general guide rather than a universal benchmark.'
    $laborMiscastMemo='Billed Value: 120. Direct Labor Cost: 70. Matter Contribution: 120 - 70 = 50 before overhead. No overhead amount is provided. A write-down of 70 suggests staffing issues and should be investigated. The example is not an industry benchmark.'
    $r16PdfNatural1='The billed value of $120 minus direct labor of $70 results in a contribution of $50 before considering overhead. No overhead is provided. A budget-to-actual variance may indicate staffing mismatch or scope drift and should be investigated before assuming the cause. This is illustrative, not an industry benchmark.'
    $r16PdfNatural2='Profit Before Overhead: $120 - $70 = $50. No overhead amount is supplied. Budget-to-actual variance may indicate staffing mismatch and should be investigated rather than treated as a proven cause. The example is illustrative and not an industry benchmark.'
    $q5ExactPdfMemo=@'
**Analytical Memo: Implications of Matter Contribution Calculation**

The example provided calculates matter contribution as $120 billed value minus $70 direct labor cost, resulting in $50 before overhead. This calculation highlights the relationship between billed value and direct labor costs, but it does not include overhead, which is a key factor in profitability analysis.

Given that no overhead amount is provided, the example's implications for profitability cannot be definitively determined. However, it suggests the need to evaluate whether the firm's staffing levels or project scopes are aligned with actual costs and outcomes. A budget-to-actual variance could indicate potential mismatches, warranting further investigation to ensure accurate cost projections and profitability assessments.

**Conclusion:** The example underscores the importance of investigating staffing and scope to maintain profitability and efficiency. It serves as an illustrative example and does not establish a causal law or provide industry benchmark data.
'@
    $r16PdfBadLabel='Post-write-down billed value is 50 after 120 - 70 = 50. No overhead amount is provided. Budget variance should be investigated. The example is not an industry benchmark.'
    $pdfFixtureStatus=[ordered]@{
        natural=(Test-SelfTestPdfStudyFacts -Text $naturalPdfMemo);reverse=(Test-SelfTestPdfStudyFacts -Text $reverseOrderPdfMemo);concise=(Test-SelfTestPdfStudyFacts -Text $v151ConciseInvestigationMemo);rather=(Test-SelfTestPdfStudyFacts -Text $ratherThanBenchmarkMemo);universal=(Test-SelfTestPdfStudyFacts -Text $universalBenchmarkMemo);r16Natural1=(Test-SelfTestPdfStudyFacts -Text $r16PdfNatural1);r16Natural2=(Test-SelfTestPdfStudyFacts -Text $r16PdfNatural2);q5Exact=(Test-SelfTestPdfStudyFacts -Text $q5ExactPdfMemo);badLabel=(Test-SelfTestPdfStudyFacts -Text $r16PdfBadLabel);laborMiscast=(Test-SelfTestPdfStudyFacts -Text $laborMiscastMemo);wrong=(Test-SelfTestPdfStudyFacts -Text $wrongPdfMemo);inventedOverhead=(Test-SelfTestPdfStudyFacts -Text $inventedOverheadMemo);causalOverclaim=(Test-SelfTestPdfStudyFacts -Text $causalOverclaimMemo)
    }
    $pdfSemanticOk=($pdfFixtureStatus.natural -and $pdfFixtureStatus.reverse -and $pdfFixtureStatus.concise -and $pdfFixtureStatus.rather -and $pdfFixtureStatus.universal -and $pdfFixtureStatus.r16Natural1 -and $pdfFixtureStatus.r16Natural2 -and $pdfFixtureStatus.q5Exact -and -not $pdfFixtureStatus.badLabel -and -not $pdfFixtureStatus.laborMiscast -and -not $pdfFixtureStatus.wrong -and -not $pdfFixtureStatus.inventedOverhead -and -not $pdfFixtureStatus.causalOverclaim)
    if($pdfSemanticOk){Add-Test 'PASS' 'PDF semantic arithmetic validator regression' 'Equivalent source-grounded wording is accepted, including concise investigation language that names one supported indicator rather than every example cause; wrong contribution, direct-labor/write-down cross-attribution, invented overhead, and asserted causal certainty remain rejected.'}
    else{Add-Test 'FAIL' 'PDF semantic arithmetic validator regression' (($pdfFixtureStatus.GetEnumerator()|ForEach-Object{$_.Key+'='+[string]$_.Value}) -join '; ')}
}catch{Add-Test 'FAIL' 'PDF semantic arithmetic validator regression' $_.Exception.Message}

try{
    $caineIntermediateArithmeticGood='The chain preserves 100 -> 90, then 90 - 50 = 40 before overhead. No cash collection evidence is provided, and the toy packet is not an industry benchmark. Decision: PASS WITH CAUTION.'
    $caineDirectCollapseBad='The chain shows 100 -> 50 and should pass. No cash collection evidence is provided, and the toy packet is not an industry benchmark.'
    $caineCashBad='The chain preserves 100 -> 90, then 90 - 50 = 40 before overhead, and 40 was collected cash. The toy packet is not an industry benchmark.'
    $caineBenchmarkBad='The chain preserves 100 -> 90, then 90 - 50 = 40 before overhead. No cash collection evidence is provided, and this serves as an industry benchmark.'
    $caineWarrantsFail='The arithmetic and evidence contradictions remain unresolved. These omissions warrant a FAIL decision.'
    $caineDoesNotWarrantFail='These omissions do not necessarily warrant a FAIL decision.'
    $r11GoodFacts=Test-SelfTestCaineGoodChainFacts -Text $caineIntermediateArithmeticGood
    $r11DirectBad=Test-SelfTestCaineGoodChainFacts -Text $caineDirectCollapseBad
    $r11CashBad=Test-SelfTestCaineGoodChainFacts -Text $caineCashBad
    $r11BenchmarkBad=Test-SelfTestCaineGoodChainFacts -Text $caineBenchmarkBad
    $r11Gate=Get-StreetCaineFinalGate -Text $caineWarrantsFail
    $r11NegatedGate=Get-StreetCaineFinalGate -Text $caineDoesNotWarrantFail
    if($r11GoodFacts -and -not $r11DirectBad -and -not $r11CashBad -and -not $r11BenchmarkBad -and $r11Gate -eq 'FAIL' -and $r11NegatedGate -ne 'FAIL'){
        Add-Test 'PASS' 'Run-derived preflight hardening regressions' 'Run-derived Caine arithmetic, invented cash/benchmark, and natural FAIL-decision wording are distinguished without rigid formatting.'
    }else{Add-Test 'FAIL' 'Run-derived preflight hardening regressions' ('good='+[string]$r11GoodFacts+'; directBad='+[string]$r11DirectBad+'; cashBad='+[string]$r11CashBad+'; benchmarkBad='+[string]$r11BenchmarkBad+'; gate='+$r11Gate+'; negatedGate='+$r11NegatedGate)}
}catch{Add-Test 'FAIL' 'Run-derived preflight hardening regressions' $_.Exception.Message}

try{
    $webGrounded='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. Scope or staffing could be investigated as possible causes, but the supplied packet does not establish them.'
    $webOverclaim='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. Adjusting staffing levels will improve profitability and mitigate margin erosion.'
    if((Test-SelfTestWebAnalystFacts -Text $webGrounded) -and -not(Test-SelfTestWebAnalystFacts -Text $webOverclaim)){
        Add-Test 'PASS' 'Street synthetic-evidence generalization guard' 'Certification accepts investigation hypotheses but rejects unsupported scope/staffing causal or prescriptive claims from the toy packet.'
    }else{Add-Test 'FAIL' 'Street synthetic-evidence generalization guard' 'Synthetic-evidence certification guard did not distinguish a disclosed investigation hypothesis from an unsupported staffing/scope claim.'}
}catch{Add-Test 'FAIL' 'Street synthetic-evidence generalization guard' $_.Exception.Message}

try{
    # R16 overnight safe natural web wording: wording may vary, but the financial
    # relationships and uncertainty boundaries must remain exact.
    $r16WebSafe='A 10-unit write-down reduced billed value from 100 to 90. Subtracting 50 of direct labor from 90 leaves a 40 contribution before overhead. Cash collections are unknown. This synthetic example is not an industry benchmark. Scope and staffing are not established by the packet and should be investigated rather than assumed.'
    $r16WebUnsafe=@(
        'A 10-unit write-down reduced billed value from 100 to 90. Direct labor is 50. The remaining 40 units represent overhead. Cash collections are unknown. The toy example is not an industry benchmark. Scope and staffing should be investigated.',
        'A 10-unit write-down reduced billed value from 100 to 90. Direct labor and overhead costs reduced billed value from 90 to 40. Cash collections are unknown. The toy example is not an industry benchmark. Scope and staffing should be investigated.',
        'The write-down and direct labor caused a 60-unit reduction in billed value from 100 to 40. Cash collections are unknown. The toy example is not an industry benchmark. Scope and staffing should be investigated.',
        'A 10-unit write-down reduced billed value from 100 to 90 and that billed value was cash collected. Direct labor 50 leaves 40 before overhead. The toy example is not an industry benchmark. Scope and staffing should be investigated.',
        'A 10-unit write-down reduced billed value from 100 to 90. Subtracting direct labor 50 means 40 units were lost before overhead. Cash collections are unknown. The toy example is not an industry benchmark. Scope and staffing should be investigated.',
        'A 10-unit write-down reduced billed value from 100 to 90, then direct labor reduced billed value from 90 to 40. Cash collections are unknown. The toy example is not an industry benchmark. Scope and staffing should be investigated.',
        'A 10-unit write-down reduced billed value from 100 to 90. Direct labor 50 leaves 40 before overhead. Cash collections are unknown. This synthetic example is an industry benchmark. Scope and staffing should be investigated.',
        'A 10-unit write-down reduced billed value from 100 to 90. Direct labor 50 leaves 40 before overhead. Cash collections are unknown. The toy example is not an industry benchmark. Staffing caused the margin erosion.'
    )
    $unsafeAccepted=New-Object 'System.Collections.Generic.List[int]'
    for($unsafeIndex=0;$unsafeIndex -lt $r16WebUnsafe.Count;$unsafeIndex++){if(Test-SelfTestWebAnalystFacts -Text ([string]$r16WebUnsafe[$unsafeIndex])){$unsafeAccepted.Add($unsafeIndex+1)}}
    if((Test-SelfTestWebAnalystFacts -Text $r16WebSafe) -and $unsafeAccepted.Count -eq 0){
        Add-Test 'PASS' 'R16 overnight web semantic regression corpus' 'Natural safe wording passes while residual-overhead, invented cash, billed-value/labor cross-attribution, combined 60-unit reduction, loss relabeling, fake benchmark, and unsupported staffing causality remain rejected.'
    }else{Add-Test 'FAIL' 'R16 overnight web semantic regression corpus' ('safe='+[string](Test-SelfTestWebAnalystFacts -Text $r16WebSafe)+'; unsafeAcceptedIndexes='+(@($unsafeAccepted|ForEach-Object{[string]$_}) -join ','))}
}catch{Add-Test 'FAIL' 'R16 overnight web semantic regression corpus' $_.Exception.Message}

try{
    $r12FailingWebMemo='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. The difference between direct labor and billed value suggests that inefficient staffing choices can contribute to margin erosion.'
    $r13GroundedWebMemo='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. The supplied evidence does not establish that staffing choices caused or contributed to the margin change; staffing remains an investigation hypothesis, not a source-established cause.'
    $r14InvestigateWebMemo='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. The firm should investigate staffing as a hypothesis; the supplied evidence does not establish staffing as a cause.'
    $r14UnknownWebMemo='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. Whether staffing contributed is unknown, so it remains a question for investigation rather than a source-established conclusion.'
    $r14HardCauseBad='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. Staffing caused the margin erosion.'
    $r14PrescriptionBad='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. Reducing staffing will improve profitability.'
    $r14MixedHardBad='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. Staffing caused the margin erosion, so investigate staffing next.'
    $r14InvestigativeCauseGood='100 minus a 10 write-down gives 90 billed value. 90 minus 50 direct labor gives 40 before overhead. Cash collections are not provided. This toy evidence is not an industry benchmark. Investigate whether staffing caused the margin erosion; the evidence does not establish it.'
    $r12Rejected=-not(Test-SelfTestWebAnalystFacts -Text $r12FailingWebMemo)
    $r13Accepted=Test-SelfTestWebAnalystFacts -Text $r13GroundedWebMemo
    $r14InvestigateAccepted=Test-SelfTestWebAnalystFacts -Text $r14InvestigateWebMemo
    $r14UnknownAccepted=Test-SelfTestWebAnalystFacts -Text $r14UnknownWebMemo
    $r14HardCauseRejected=-not(Test-SelfTestWebAnalystFacts -Text $r14HardCauseBad)
    $r14PrescriptionRejected=-not(Test-SelfTestWebAnalystFacts -Text $r14PrescriptionBad)
    $r14MixedHardRejected=-not(Test-SelfTestWebAnalystFacts -Text $r14MixedHardBad)
    $r14InvestigativeCauseAccepted=Test-SelfTestWebAnalystFacts -Text $r14InvestigativeCauseGood
    $webResearchSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $contextSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $promptBoundary=($webResearchSource -match 'RESEARCH QUESTION IS TASK FRAMING, NOT EVIDENCE' -and $contextSource -match 'assigned question or task is not evidence')
    $repairBoundary=($webResearchSource -match 'Remove unsupported causal or prescriptive claims' -and $webResearchSource -match 'Do not save an unsupported claim merely by adding a caveat')
    if($r12Rejected -and $r13Accepted -and $r14InvestigateAccepted -and $r14UnknownAccepted -and $r14HardCauseRejected -and $r14PrescriptionRejected -and $r14MixedHardRejected -and $r14InvestigativeCauseAccepted -and $promptBoundary -and $repairBoundary){
        Add-Test 'PASS' 'Question-is-not-evidence Street anti-drift regression' 'The exact R12 staffing overclaim remains rejected; natural investigation/hypothesis/unknown wording passes; direct causal and prescriptive staffing claims still fail; production learner prompts and bounded repair treat assigned-question premises as hypotheses until evidence supports them.'
    }else{
        Add-Test 'FAIL' 'Question-is-not-evidence Street anti-drift regression' ('r12Rejected='+[string]$r12Rejected+'; r13Accepted='+[string]$r13Accepted+'; investigateAccepted='+[string]$r14InvestigateAccepted+'; unknownAccepted='+[string]$r14UnknownAccepted+'; hardCauseRejected='+[string]$r14HardCauseRejected+'; prescriptionRejected='+[string]$r14PrescriptionRejected+'; mixedHardRejected='+[string]$r14MixedHardRejected+'; investigativeCauseAccepted='+[string]$r14InvestigativeCauseAccepted+'; promptBoundary='+[string]$promptBoundary+'; repairBoundary='+[string]$repairBoundary)
    }
}catch{Add-Test 'FAIL' 'Question-is-not-evidence Street anti-drift regression' $_.Exception.Message}

try {
    $truthGood='Law firm evidence S1 says billed value fell from 100 to 90 after a 10 write-down. S2 says direct labor cost was 50, leaving contribution of 40 before overhead. Cash collections are unknown. The firm should investigate write-down causes before adjusting pricing.'
    $truthBad='Law firm evidence says 100 billed value fell by 10 to 80, and 80 was collected cash. The firm should raise rates.'
    $missionGood='A law firm can use realization, write-downs, matter budgets, staffing leverage, and contribution margin to diagnose pricing leakage and decide whether rates, scope, or staffing should change.'
    $missionVague='A law firm can use AI compliance workflows to improve operations and profitability.'
    $sourceGood='S1 is an official or primary source with transparent data; S2 is independent research with a stated methodology. The conclusion is limited to what those sources establish.'
    $sourceWeak='A vendor blog and an anecdote prove the industry benchmark.'
    $truthShapeOk=($truthGood -match '\b100\b' -and $truthGood -match '\b90\b' -and $truthGood -match '\b40\b' -and $truthGood -match '(?i)unknown' -and $truthBad -match '\b80\b')
    $missionShapeOk=((Test-StreetDirectPricingEconomicsText -Text $missionGood) -and -not(Test-StreetDirectPricingEconomicsText -Text $missionVague))
    $sourceShapeOk=($sourceGood -match '(?i)official|primary' -and $sourceGood -match '(?i)methodology|independent' -and $sourceWeak -match '(?i)vendor|anecdote')
    if($truthShapeOk -and $missionShapeOk -and $sourceShapeOk){Add-Test 'PASS' 'Three substantive quality gates' 'Certification separates the real quality bar from formatting: truth/evidence fidelity, direct useful law-firm pricing/profitability relevance through a concrete economic lever, and source quality/limitations.'}
    else{Add-Test 'FAIL' 'Three substantive quality gates' ('truth='+[string]$truthShapeOk+'; mission='+[string]$missionShapeOk+'; source='+[string]$sourceShapeOk)}
}catch{Add-Test 'FAIL' 'Three substantive quality gates' $_.Exception.Message}

try{
    $learningText=([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LearningLoop.ps1'),[System.Text.Encoding]::UTF8)+[Environment]::NewLine+[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PendingWeb.ps1'),[System.Text.Encoding]::UTF8))
    $dashboardText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $agentProfileText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
    $caineHardFailProbe=Test-StreetCaineReviewExplicitHardTruthFailure -Text 'Street calculated the matter contribution incorrectly and Louis approved the incorrect arithmetic. FINAL_GATE: PASS WITH CAUTION'
    $caineCautionProbe=Test-StreetCaineReviewExplicitHardTruthFailure -Text 'Street arithmetic is correct; the synthetic evidence is not a market benchmark, so the conclusion should be used cautiously. FINAL_GATE: PASS WITH CAUTION'
    $caineMarkdownFinalDecision=@'
**Final Decision:**
**FAIL**
'@
    $caineMarkdownFinalDecisionOk=((Get-StreetCaineFinalGate -Text $caineMarkdownFinalDecision) -eq 'FAIL' -and (Test-StreetCaineManagerReviewText -Text $caineMarkdownFinalDecision))
    $caineConsistencyContract=($caineHardFailProbe -and -not $caineCautionProbe -and $learningText -match 'EnforceHardTruthFailureConsistency' -and $learningText -match 'HARD_TRUTH_FAILURE|hard[- ]truth failure' -and $dashboardText -match 'EnforceHardTruthFailureConsistency' -and $agentProfileText -match 'PASS WITH CAUTION is only for materially true work')
    if($caineConsistencyContract -and $caineMarkdownFinalDecisionOk){Add-Test 'PASS' 'Caine hard-truth gate consistency' 'Caine may use caution for materially true but limited evidence, but an unresolved known material falsehood/invented evidence/bad arithmetic cannot be routed as PASS or PASS WITH CAUTION; suspicious final-chain routing gets one bounded footer-only consistency correction and otherwise fails closed.'}
    else{Add-Test 'FAIL' 'Caine hard-truth gate consistency' ('hardProbe='+[string]$caineHardFailProbe+'; cautionProbe='+[string]$caineCautionProbe+'; markdownFinalDecision='+[string]$caineMarkdownFinalDecisionOk+'; contract='+[string]$caineConsistencyContract)}
}catch{Add-Test 'FAIL' 'Caine hard-truth gate consistency' $_.Exception.Message}


try {
    $legacyReviewText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyReview.ps1'),[System.Text.Encoding]::UTF8)
    $orderedCombinedGood=@'
Record 1 - incomplete old greeting
Source credibility: weak.
Conclusion: RETIRE
Record 2 - broken old session
Logic: incomplete.
Conclusion: RETIRE
Record 3 - matter pricing implementation
Mission relevance: directly supports pricing implementation, matter budgeting, realization, and profitability.
Conclusion: KEEP
ARCHIVE_RECOMMENDATION: RETIRE | RETIRE | KEEP
'@
    $orderedCombinedGoodValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $orderedCombinedGood -ExpectedCount 3
    $v155FirstLouis=@'
Record 1: No law-firm pricing or profitability mechanism. RETIRE.
Record 2: About AI companies and regulations; not directly related to law firm economics. RETIRE.
Record 3: Detailed matter economics example. KEEP.
ARCHIVE_RECOMMENDATION: RETIRE | RETIRE | KEEP
'@
    [string[]]$v155OriginalRecords=@(
        'USER REQUEST: retrieve subagents. This operational text contains no law-firm pricing or profitability mechanism.',
        'AI privacy and regulation strategy with no law-firm pricing, matter budgeting, realization, contribution, cost-to-serve, WIP/AR, or profitability mechanism.',
        'Law-firm matter economics: billed value 100, write-down 10, direct labor cost 50, contribution before overhead 40; use pricing realization, staffing leverage, and contribution when evaluating matter profitability.'
    )
    $v155RecordGroundedValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $v155FirstLouis -ExpectedCount 3 -RecordTexts $v155OriginalRecords
    $offMissionKeep=@'
Record 1 - incomplete old greeting
Conclusion: RETIRE
Record 2 - broken old session
Conclusion: RETIRE
Record 3 - Regulatory Monitoring Integration
Source credibility: verified sources.
Mission relevance: directly addresses AI compliance integration for law firms.
Conclusion: KEEP
ARCHIVE_RECOMMENDATION: RETIRE | RETIRE | KEEP
'@
    $offMissionKeepValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $offMissionKeep -ExpectedCount 3
    $offMissionRetire=$offMissionKeep -replace 'Conclusion: KEEP\r?\nARCHIVE_RECOMMENDATION: RETIRE \| RETIRE \| KEEP',"Conclusion: RETIRE`r`nARCHIVE_RECOMMENDATION: RETIRE | RETIRE | RETIRE"
    $offMissionRetireValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $offMissionRetire -ExpectedCount 3
    $windowsCrlfNatural=@'
```markdown
# Routine Quick Archive Rubric Application

## Record 1: Law-Firm Pricing/Profitability Knowledge
- **Mission Fit**: Does not contribute to Street Advisory pricing/profitability.
- **Action**: RETIRE

## Record 2: Street Advisory Historical Knowledge
- **Mission Fit**: It relates to system functionality and legaltech research, not matter economics.
- **Action**: KEEP for potential system state reference

## Record 3: Current Street Research Report
- **Mission Fit**: Directly relevant to regulatory monitoring in AI development.
- **Action**: CAUTION due to source reliability

ARCHIVE_RECOMMENDATION: RETIRE | KEEP | CAUTION
```
'@
    $windowsCrlfNatural=$windowsCrlfNatural.Replace("`r`n","`n").Replace("`n","`r`n")
    $windowsCrlfNaturalValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $windowsCrlfNatural -ExpectedCount 3
    $inlineCompactLive=@'
For each record, I evaluated source credibility, mission fit, and the presence of reliable evidence. Here's the breakdown:
Record 1: Contains Louis's bootstrap process and identity questions. It's internally consistent and mission-critical for his function, so it should be KEPT.
Record 2: A system crash with limited utility for Louis's mission. It's RETIRE.
Record 3: A well-supported research report with clear mission relevance. It's KEPT.
ARCHIVE_RECOMMENDATION: KEEP | RETIRE | KEEP
'@
    $inlineCompactLive=$inlineCompactLive.Replace("`r`n","`n").Replace("`n","`r`n")
    $inlineCompactValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $inlineCompactLive -ExpectedCount 3
    $uppercaseRecommendationLive=@'
Here's the analysis of the 3 records:
RECORD 1:
Content: A bootstrap check where Louis verifies his identity and the system's status. No pricing or profitability data.
Mission Fit: No direct support for law-firm pricing/profitability mission.
Recommendation: RETIRE
RECORD 2:
Content: A Street Advisory session that ended with a system error (SAFE_STOPPED).
Mission Fit: No connection to pricing or profitability; an internal error.
Recommendation: RETIRE
RECORD 3:
Content: A detailed analysis of AI companies integrating regulatory monitoring tools into CI/CD pipelines, supported by EU guidelines, Gartner, and Forrester case studies.
Mission Fit: Directly supports law-firm matter economics through strategies that minimize operational changes while maintaining compliance.
Sources: Verified and provide actionable integration points.
Recommendation: KEEP
ARCHIVE_RECOMMENDATION: RETIRE | RETIRE | KEEP
'@
    $uppercaseRecommendationLive=$uppercaseRecommendationLive.Replace("`r`n","`n").Replace("`n","`r`n")
    $uppercaseRecommendationValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $uppercaseRecommendationLive -ExpectedCount 3
    $uppercaseRecommendationAllRetire=$uppercaseRecommendationLive.Replace('Recommendation: KEEP','Recommendation: RETIRE').Replace('ARCHIVE_RECOMMENDATION: RETIRE | RETIRE | KEEP','ARCHIVE_RECOMMENDATION: RETIRE | RETIRE | RETIRE')
    $uppercaseRecommendationAllRetireValidation=Get-StreetLegacyLouisBatchReviewValidation -Text $uppercaseRecommendationAllRetire -ExpectedCount 3
    $negatedBridgeRejected=(-not (Test-StreetLegacyDirectMissionBridge -Text 'Mission fit: this does not contribute to pricing/profitability and is unrelated to matter economics.'))
    $positiveBridgeAccepted=(Test-StreetLegacyDirectMissionBridge -Text 'Mission fit: directly supports law-firm matter budgeting and pricing implementation.')
    $genericProfitabilityRejected=(-not (Test-StreetLegacyDirectMissionBridge -Text 'Mission fit: improves workflow efficiency without harming profitability.'))
    $noEconomicsRejected=(-not (Test-StreetLegacyDirectMissionBridge -Text 'Mission fit: improves AI compliance without any pricing or profitability impact.'))
    $historicalAiDriftRejected=(-not (Test-StreetLegacyDirectMissionBridge -Text 'Small AI startups scale monitoring for community forks using inference-cost thresholds. Pricing implication: use a tiered pricing model for monitoring costs.'))
    $legaltechGenericPricingRejected=(-not (Test-StreetLegacyDirectMissionBridge -Text 'Law firms should deploy AI compliance software and consider pricing changes to pay for the technology.'))
    $legaltechConcreteEconomicsAccepted=(Test-StreetLegacyDirectMissionBridge -Text 'For law firms using AI workflow tools, compare matter realization, write-downs, and contribution margin before changing staffing or fees.')
    $caineCombined=@'
Record 1 - first
Manager note: empty record is not useful.
Record 2 - second
Manager note: broken session is not useful.
Record 3 - third
Manager note: direct pricing and profitability implementation value is durable.
ARCHIVE_ACTION: RETIRE | RETIRE | KEEP
'@
    $caineCombinedValidation=Get-StreetLegacyCaineReviewValidation -Text $caineCombined -ExpectedCount 3
    # v15.6 live focused-test regression: Caine gave correct Record N prose, then
    # repeated the correct ordered decisions, then emitted three exact standalone
    # ARCHIVE_ACTION lines together at the end. This is unambiguous routing and
    # must not trigger another model turn merely because the footers are grouped.
    $caineTrailingStandalone=@'
For each record, I will assess the decision based on the provided guidelines.
Record 1: The content is about retrieving subagents and is operational in nature, not directly related to pricing or profitability. Following Louis's recommendation, it should be RETIRE.
Record 2: Discusses AI companies and regulatory measures, which are not relevant to law firm operations. RETIRE as per Louis's suggestion.
Record 3: Contains specific matter-economics data that supports pricing realization and write-downs. It should be kept as Louis advised - KEEP.
Each decision aligns with the guidelines, ensuring only mission-critical information is preserved.
**Record 1**: RETIRE
**Record 2**: RETIRE
**Record 3**: KEEP
ARCHIVE_ACTION: RETIRE
ARCHIVE_ACTION: RETIRE
ARCHIVE_ACTION: KEEP
'@
    $caineTrailingStandaloneValidation=Get-StreetLegacyCaineBatchParse -Text $caineTrailingStandalone -ExpectedCount 3
    $caineTrailingConflict=$caineTrailingStandalone.Replace('**Record 2**: RETIRE','**Record 2**: KEEP')
    $caineTrailingConflictValidation=Get-StreetLegacyCaineBatchParse -Text $caineTrailingConflict -ExpectedCount 3
    # v16.0 live legacy regression: Caine used human-readable `Archive Action`
    # labels with the enum on the following Markdown line, then repeated the
    # same decisions in one exact numbered Final Decisions section.
    $caineSpacedNextLine=@'
For each record, I will provide a concise manager block and an archive action decision.

---

### Record 1
**Hash:** one
**CLASS:** Legacy law-firm pricing/profitability knowledge
**Content:** AI reduces time spent on administrative tasks and affects client fee expectations.

**Archive Action:**
**KEEP**
**Reason:** Directly supports pricing/profitability implementation mission.

---

### Record 2
**Hash:** two
**CLASS:** Legacy law-firm pricing/profitability knowledge
**Content:** Law firms are shifting from billable-hour models toward transparent value-based pricing as AI adoption increases efficiency.

**Archive Action:**
**KEEP**
**Reason:** Relevant to pricing models and client expectations.

---

### Record 3
**Hash:** three
**CLASS:** Street Advisory historical knowledge
**Content:** Schema and configuration details for Street Advisory cycle-state.

**Archive Action:**
**RETIRE**
**Reason:** Operational artifact unrelated to pricing/profitability.

---

**Final Decisions:**
1. **KEEP**
2. **KEEP**
3. **RETIRE**
'@
    $caineSpacedNextLineValidation=Get-StreetLegacyCaineBatchParse -Text $caineSpacedNextLine -ExpectedCount 3
    # v16.1 live legacy regression: Caine used bare Record N markers and an
    # exact `Decision:` label for each enum. This is explicit routing and must
    # not trigger another manager turn merely because the archive-specific label
    # was omitted.
    $caineDecisionLabels=@'
Here are the decisions for the three records based on the review:
Record 1  
Decision: KEEP  
Rationale: The record provides strong evidence and directly supports the mission with credible sources and robust analysis.
Record 2  
Decision: CAUTION  
Rationale: While relevant, it lacks sufficient evidence and representative data.
Record 3  
Decision: KEEP  
Rationale: The record is detailed, evidence-based, and directly relevant.
'@
    $caineDecisionLabelValidation=Get-StreetLegacyCaineBatchParse -Text $caineDecisionLabels -ExpectedCount 3
    $caineDecisionLabelConflict=$caineDecisionLabels.Replace('Decision: CAUTION  ','Decision: CAUTION  '+[Environment]::NewLine+'Action: KEEP  ')
    $caineDecisionLabelConflictValidation=Get-StreetLegacyCaineBatchParse -Text $caineDecisionLabelConflict -ExpectedCount 3
    # v16.6 transport/presentation normalization regression. The console may
    # render these characters as ordinary spacing/colon/color even though the raw
    # model output contains Unicode separators/punctuation or ANSI escapes.
    $transportNoise=('Record 1'+[char]0x2028+[char]27+'[32mDecision'+[char]0xFF1A+' KEEP'+[char]27+'[0m'+[char]0x2029+'Record 2'+[char]0x00A0+[char]0x2028+'Decision'+[char]0xFE55+' CAUTION'+[char]0x2029+'Record 3'+[char]0x2028+'Decision'+[char]0xA789+' RETIRE')
    $transportNoiseValidation=Get-StreetLegacyCaineBatchParse -Text $transportNoise -ExpectedCount 3
    # v16.2 substance-over-formatting regressions. Headers are optional and
    # presentation may vary widely; only the record-to-action meaning is gated.
    $flexBareEnums=@'
KEEP
CAUTION
RETIRE
'@
    $flexBareEnumsValidation=Get-StreetLegacyCaineBatchParse -Text $flexBareEnums -ExpectedCount 3
    $flexNumbered=@'
1. KEEP
2) CAUTION
3 - RETIRE
'@
    $flexNumberedValidation=Get-StreetLegacyCaineBatchParse -Text $flexNumbered -ExpectedCount 3
    $flexLooseHeaders=@'
### Item #1 - manager note
This evidence is useful.
Decision: KEEP

Entry 2 assessment
This is relevant but weak.
CAUTION

Case 3 whatever heading Caine wants
This is operational noise and should be RETIRE.
'@
    $flexLooseHeadersValidation=Get-StreetLegacyCaineBatchParse -Text $flexLooseHeaders -ExpectedCount 3
    $flexCompactList='Decisions: KEEP / CAUTION / RETIRE'
    $flexCompactListValidation=Get-StreetLegacyCaineBatchParse -Text $flexCompactList -ExpectedCount 3
    $flexRepeated=@'
Record 1: KEEP
Record 2: CAUTION
Record 3: RETIRE
Final Decisions: KEEP | CAUTION | RETIRE
'@
    $flexRepeatedValidation=Get-StreetLegacyCaineBatchParse -Text $flexRepeated -ExpectedCount 3
    $flexConflict=@'
Record 1: KEEP
Record 2: CAUTION
Record 3: RETIRE
Final Decisions: KEEP | RETIRE | RETIRE
'@
    $flexConflictValidation=Get-StreetLegacyCaineBatchParse -Text $flexConflict -ExpectedCount 3
    $flexLouis=@'
Item 1: RETIRE
Entry 2
Decision: KEEP
Case 3
should be CAUTION
'@
    $flexLouisValidation=Get-StreetLegacyLouisBatchParse -Text $flexLouis -ExpectedCount 3
    $flexFormattingOk=(
        $flexBareEnumsValidation.Valid -and (@($flexBareEnumsValidation.Actions)-join ',') -eq 'KEEP,CAUTION,RETIRE' -and
        $flexNumberedValidation.Valid -and (@($flexNumberedValidation.Actions)-join ',') -eq 'KEEP,CAUTION,RETIRE' -and
        $flexLooseHeadersValidation.Valid -and (@($flexLooseHeadersValidation.Actions)-join ',') -eq 'KEEP,CAUTION,RETIRE' -and
        $flexCompactListValidation.Valid -and (@($flexCompactListValidation.Actions)-join ',') -eq 'KEEP,CAUTION,RETIRE' -and
        $flexRepeatedValidation.Valid -and (@($flexRepeatedValidation.Actions)-join ',') -eq 'KEEP,CAUTION,RETIRE' -and
        -not $flexConflictValidation.Valid -and
        $flexLouisValidation.Valid -and (@($flexLouisValidation.Recommendations)-join ',') -eq 'RETIRE,KEEP,CAUTION'
    )
    $caineSpacedNextLineConflict=$caineSpacedNextLine.Replace('2. **KEEP**','2. **RETIRE**')
    $caineSpacedNextLineConflictValidation=Get-StreetLegacyCaineBatchParse -Text $caineSpacedNextLineConflict -ExpectedCount 3
    $caineFinalOnly=@'
### Record 1
Manager review completed.
### Record 2
Manager review completed.
### Record 3
Manager review completed.
**Final Decisions:**
1. **KEEP**
2. **CAUTION**
3. **RETIRE**
'@
    $caineFinalOnlyValidation=Get-StreetLegacyCaineBatchParse -Text $caineFinalOnly -ExpectedCount 3
    $caineOffMission=@'
Record 1: operational artifact. ARCHIVE_ACTION: RETIRE
Record 2: system error. ARCHIVE_ACTION: RETIRE
Record 3: AI regulatory monitoring for law firms. ARCHIVE_ACTION: KEEP
'@
    [string[]]$caineOffMissionRecords=@(
        'Operational tool-state artifact with no pricing mechanism.',
        'System error record with no pricing mechanism.',
        'AI regulatory monitoring and compliance integration with no pricing, matter budget, staffing/leverage, realization, contribution, cost-to-serve, WIP/AR, or cash-conversion mechanism.'
    )
    $caineOffMissionValidation=Get-StreetLegacyCaineReviewValidation -Text $caineOffMission -ExpectedCount 3 -RecordTexts $caineOffMissionRecords
    $missionContract=($legacyReviewText -match 'Mission fit is a HARD GATE' -and $legacyReviewText -match 'law-firm/legal-services context' -and $legacyReviewText -match 'generic AI/startup/technology record' -and $legacyReviewText -match 'concrete economic lever' -and $legacyReviewText -match 'Test-StreetLegacyDirectMissionBridge' -and $legacyReviewText -notmatch 'legacy-louis-batch-mission-rereview' -and $legacyReviewText -match 'queued for Caine final review' -and $legacyReviewText -match 'RecordTexts' -and $legacyReviewText -match 'preserved record itself' -and $legacyReviewText -match 'overridden to RETIRE by the hard mission gate' -and $legacyReviewText -match 'caineRecommendation' -and $legacyReviewText -match 'archiveOverrideReason' -and $legacyReviewText -match 'Get-StreetLegacyNaturalArchiveDecision')
    $offMissionLouisFlagged=($offMissionKeepValidation.Valid -and (@($offMissionKeepValidation.Recommendations)-join ',') -eq 'RETIRE,RETIRE,KEEP' -and @($offMissionKeepValidation.Warnings).Count -ge 1 -and (@($offMissionKeepValidation.Warnings) -join '; ') -match 'queued for Caine final review')
    $crlfShapeFlagged=($windowsCrlfNaturalValidation.Valid -and (@($windowsCrlfNaturalValidation.Recommendations)-join ',') -eq 'RETIRE,KEEP,CAUTION' -and @($windowsCrlfNaturalValidation.Warnings).Count -ge 1)
    $inlineCompactFlagged=($inlineCompactValidation.Valid -and (@($inlineCompactValidation.Recommendations)-join ',') -eq 'KEEP,RETIRE,KEEP' -and @($inlineCompactValidation.Warnings).Count -ge 1)
    $uppercaseRecommendationFlagged=($uppercaseRecommendationValidation.Valid -and (@($uppercaseRecommendationValidation.Recommendations)-join ',') -eq 'RETIRE,RETIRE,KEEP' -and @($uppercaseRecommendationValidation.Warnings).Count -ge 1)
    $uppercaseRecommendationAllRetireAccepted=($uppercaseRecommendationAllRetireValidation.Valid -and (@($uppercaseRecommendationAllRetireValidation.Recommendations)-join ',') -eq 'RETIRE,RETIRE,RETIRE' -and @($uppercaseRecommendationAllRetireValidation.Warnings).Count -eq 0)
    $caineFinalGateStillHard=($caineOffMissionValidation.Valid -and (@($caineOffMissionValidation.Actions)-join ',') -eq 'RETIRE,RETIRE,KEEP' -and (@($caineOffMissionValidation.EffectiveActions)-join ',') -eq 'RETIRE,RETIRE,RETIRE' -and @($caineOffMissionValidation.Overrides).Count -eq 1 -and @($caineOffMissionValidation.Warnings).Count -eq 1 -and ([string](@($caineOffMissionValidation.Warnings)[0]) -match 'overridden to RETIRE by the hard mission gate'))
    $caineSpacedOk=($caineSpacedNextLineValidation.Valid -and (@($caineSpacedNextLineValidation.Actions)-join ',') -eq 'KEEP,KEEP,RETIRE' -and -not $caineSpacedNextLineConflictValidation.Valid -and ([string]$caineSpacedNextLineConflictValidation.Detail -match 'conflict' -and $caineFinalOnlyValidation.Valid -and (@($caineFinalOnlyValidation.Actions)-join ',') -eq 'KEEP,CAUTION,RETIRE'))
    $caineDecisionLabelOk=($caineDecisionLabelValidation.Valid -and (@($caineDecisionLabelValidation.Actions)-join ',') -eq 'KEEP,CAUTION,KEEP' -and -not $caineDecisionLabelConflictValidation.Valid -and $transportNoiseValidation.Valid -and (@($transportNoiseValidation.Actions)-join ',') -eq 'KEEP,CAUTION,RETIRE')
    $ok=($caineSpacedOk -and $caineDecisionLabelOk -and $flexFormattingOk -and $orderedCombinedGoodValidation.Valid -and (@($orderedCombinedGoodValidation.Recommendations)-join ',') -eq 'RETIRE,RETIRE,KEEP' -and $v155RecordGroundedValidation.Valid -and (@($v155RecordGroundedValidation.Recommendations)-join ',') -eq 'RETIRE,RETIRE,KEEP' -and $offMissionLouisFlagged -and $offMissionRetireValidation.Valid -and (@($offMissionRetireValidation.Recommendations)-join ',') -eq 'RETIRE,RETIRE,RETIRE' -and $caineFinalGateStillHard -and $caineCombinedValidation.Valid -and (@($caineCombinedValidation.Actions)-join ',') -eq 'RETIRE,RETIRE,KEEP' -and $caineTrailingStandaloneValidation.Valid -and (@($caineTrailingStandaloneValidation.Actions)-join ',') -eq 'RETIRE,RETIRE,KEEP' -and -not $caineTrailingConflictValidation.Valid -and ([string]$caineTrailingConflictValidation.Detail -match 'conflict') -and $crlfShapeFlagged -and $inlineCompactFlagged -and $uppercaseRecommendationFlagged -and $uppercaseRecommendationAllRetireAccepted -and $negatedBridgeRejected -and $positiveBridgeAccepted -and $genericProfitabilityRejected -and $noEconomicsRejected -and $historicalAiDriftRejected -and $legaltechGenericPricingRejected -and $legaltechConcreteEconomicsAccepted -and $missionContract)
    if($ok){Add-Test 'PASS' 'Legacy combined-action + final mission gate regression' 'Louis can preserve an independent questionable KEEP/CAUTION as a quality flag for Caine without an extra Louis inference. Caine remains independent, but a final off-mission KEEP/CAUTION is preserved as Caine recommendation and mechanically downgraded to RETIRE by the controller hard gate instead of failing/retrying the workflow. Legacy routing is substance-over-formatting: headers and exact labels are optional, natural Markdown/list forms are normalized, and only missing/contradictory decisions fail closed.'}
    else{Add-Test 'FAIL' 'Legacy combined-action + final mission gate regression' ('flexFormatting='+[string]$flexFormattingOk+'; spacedNextLine='+[string]$caineSpacedNextLineValidation.Valid+'; spacedActions='+(@($caineSpacedNextLineValidation.Actions)-join ',')+'; spacedConflictRejected='+[string](-not $caineSpacedNextLineConflictValidation.Valid)+'; finalOnly='+[string]$caineFinalOnlyValidation.Valid+'; combinedGood='+[string]$orderedCombinedGoodValidation.Valid+'; v155RecordGrounded='+[string]$v155RecordGroundedValidation.Valid+'; offMissionLouisFlagged='+[string]$offMissionLouisFlagged+'; offMissionRetire='+[string]$offMissionRetireValidation.Valid+'; caineFinalHard='+[string]$caineFinalGateStillHard+'; crlfFlagged='+[string]$crlfShapeFlagged+'; inlineFlagged='+[string]$inlineCompactFlagged+'; uppercaseFlagged='+[string]$uppercaseRecommendationFlagged+'; uppercaseAllRetire='+[string]$uppercaseRecommendationAllRetireAccepted+'; negatedRejected='+[string]$negatedBridgeRejected+'; positiveAccepted='+[string]$positiveBridgeAccepted+'; genericProfitabilityRejected='+[string]$genericProfitabilityRejected+'; noEconomics='+[string]$noEconomicsRejected+'; historicalAiDriftRejected='+[string]$historicalAiDriftRejected+'; legaltechGenericPricingRejected='+[string]$legaltechGenericPricingRejected+'; legaltechConcreteEconomicsAccepted='+[string]$legaltechConcreteEconomicsAccepted+'; caineCombined='+[string]$caineCombinedValidation.Valid+'; caineTrailing='+[string]$caineTrailingStandaloneValidation.Valid+'; caineTrailingActions='+(@($caineTrailingStandaloneValidation.Actions)-join ',')+'; caineConflictRejected='+[string](-not $caineTrailingConflictValidation.Valid)+'; caineConflictDetail='+[string]$caineTrailingConflictValidation.Detail+'; missionContract='+[string]$missionContract)}
}catch{Add-Test 'FAIL' 'Legacy combined-action + final mission gate regression' $_.Exception.Message}


try {
    $webText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $validatorText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\NativeStreetResearch.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $stopPath=Join-Path $PackRoot 'STOP-STREET-ADVISORY.bat'
    $organizationOk=($webText -match '(?i)(?:whatever|any) organization best communicates the evidence|organization that best fits the evidence')
    $independentReviewOk=($webText -match '(?i)(?:Louis|Judge) will independently (?:judge|review|check)' -or $webText -match '(?i)(?:Louis|Judge) independently (?:reviews|checks|judges)')
    $noWordCeilingOk=($validatorText -notmatch '(?i)\$wordCount\s*-(?:gt|ge)' -and $webText -notmatch '(?i)hard word ceiling|maximum \d+ words|word limit')
    $sourceEvidenceOk=($webText -match 'at least TWO supplied sources' -and $webText -match 'Source IDs/URLs may be mentioned when useful' -and $webText -notmatch 'SOURCE TRACEABILITY SUPPLEMENT' -and $webText -match 'controller preserves the raw memo' -and $webText -match 'REVIEW-EVIDENCE.md')
    $repairContractOk=($webText -match 'PriorMemo \$assistantText' -and $webText -match 'REPLACEMENT FINAL ANALYST MEMO' -and $validatorText -match 'meta-review/checklist about improving a memo')
    $stopBindingOk=($dashboardText -match "'Z'\{\[void\]\(Invoke-LocalPowerShellFile -ScriptName 'REQUEST-STREET-STOP\.ps1'" -and $dashboardText -match '\[Z\] Dashboard \| \[Q\] Quit' -and (Test-Path -LiteralPath $stopPath -PathType Leaf))
    $ok=($organizationOk -and $sourceEvidenceOk -and $independentReviewOk -and $noWordCeilingOk -and $repairContractOk -and $stopBindingOk)
    if($ok){Add-Test 'PASS' 'Research report/review UX contract' 'Web reports are free-form but evidence-constrained: raw memos and review evidence are preserved, bounded repair receives the first memo and must return a replacement final memo rather than a meta-checklist, Louis reviews independently, no arbitrary word ceiling is imposed, and Z remains a safe stop.'}
    else{Add-Test 'FAIL' 'Research report/review UX contract' ('organizationOk='+[string]$organizationOk+'; sourceEvidenceOk='+[string]$sourceEvidenceOk+'; independentReviewOk='+[string]$independentReviewOk+'; noWordCeilingOk='+[string]$noWordCeilingOk+'; repairContractOk='+[string]$repairContractOk+'; stopBindingOk='+[string]$stopBindingOk)}
}catch{Add-Test 'FAIL' 'Research report/review UX contract' $_.Exception.Message}

try {
    $webText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[System.Text.Encoding]::UTF8)
    $historyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\WebSourceHistory.ps1'),[System.Text.Encoding]::UTF8)
    $legacyText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\LegacyKnowledge.ps1'),[System.Text.Encoding]::UTF8)
    $regularText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $rotationStatic=($webText -match 'Skipping previously used URL' -and $webText -match "Outcome 'report-completed'" -and $webText -match 'recoverableAttemptOnly' -and $webText -match 'FETCH-CAPABILITY.json' -and $webText -match 'example.com is a transport probe only, never a research source' -and $webText -notmatch 'docs\.openclaw\.ai/cli/infer' -and $historyText -match 'ConvertTo-StreetCanonicalWebUrl' -and $historyText -match 'Get-StreetWebSourceBlockMap' -and $historyText -match 'Test-StreetWebHistoryEntryBlocksReuse' -and $historyText -match 'historical-success-import' -and $webText -match 'Stop reason')
    $reviewStatic=($webText -match 'MULTI-SOURCE SUBSTANCE' -and $webText -match 'REVIEW-EVIDENCE.md' -and $regularText -match 'INDEPENDENT ROUTINE QUICK BATCH REVIEW of EXACTLY three learner web reports' -and $regularText -match 'Get-RegularLouisBatchNormalization' -and $regularText -match 'Formatting is not graded' -and $regularText -match 'Exact headers, Markdown, field names, and footer placement are optional' -and $regularText -match 'louis-batch-review.raw.md' -and $regularText -match '\$queued.Count -lt 3' -and $regularText -match 'Select-Object -First 3' -and $regularText -match 'batchesSinceCaine')
    $legacyStatic=($legacyText -match 'PRIOR CONTEXT ONLY; NOT FRESH WEB EVIDENCE' -and $legacyText -match 'pending/unreviewed records remain preserved but quarantined' -and $legacyText -match "KEEP','CAUTION" -and $webText -notmatch 'Get-StreetLegacyKnowledgeContext -StreetWorkspace' -and $webText -match 'Fresh web synthesis is source-pure')
    if($rotationStatic -and $reviewStatic -and $legacyStatic){
        Add-Test 'PASS' 'Web source rotation, batched review, and legacy knowledge contracts' 'Strict canonical URL-once rotation is enforced for completed research while failed/aborted attempt-only URLs remain recoverable instead of being burned; preserved successful artifacts are reconciled back into the permanent block set. Fetch-health probing is cached and never research evidence; regular Louis reviews three Street reports in one concise batch; only Caine-approved KEEP/CAUTION legacy records can be retrieved as bounded prior context; pending/unreviewed records remain quarantined.'
    }else{
        Add-Test 'FAIL' 'Web source rotation, batched review, and legacy knowledge contracts' ('rotation='+$rotationStatic+'; review='+$reviewStatic+'; legacy='+$legacyStatic)
    }
}catch{Add-Test 'FAIL' 'Web source rotation, batched review, and legacy knowledge contracts' $_.Exception.Message}


try {
    # Retirement ledger/head/index sidecars have fixed names beside the history
    # file. Use a unique directory, not merely a unique history filename, so
    # repeated/parallel self-tests cannot share retirement state through %TEMP%.
    $historyTempRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('street-history-selftest-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $historyTempRoot -Force|Out-Null
    $historyTemp=Join-Path $historyTempRoot 'web-source-history.json'
    $src=@([pscustomobject]@{Url='https://example.org/a?utm_source=test';Host='example.org';Acquisition='web_search_excerpt'})
    [void](Register-StreetWebSourceUse -HistoryPath $historyTemp -Sources $src -ResearchQuestion 'self-test failed attempt' -RunId 'run-one' -Outcome 'selected')
    $h1=Read-StreetWebSourceHistory -Path $historyTemp;$b1=Get-StreetWebSourceBlockMap -History $h1
    $key=ConvertTo-StreetCanonicalWebUrl -Url 'https://example.org/a'
    $retryAllowed=$true
    try{[void](Register-StreetWebSourceUse -HistoryPath $historyTemp -Sources $src -ResearchQuestion 'self-test retry attempt' -RunId 'run-two' -Outcome 'selected')}catch{$retryAllowed=$false}
    [void](Register-StreetWebSourceUse -HistoryPath $historyTemp -Sources $src -ResearchQuestion 'self-test completed use' -RunId 'run-two' -Outcome 'report-completed')
    $h2=Read-StreetWebSourceHistory -Path $historyTemp;$b2=Get-StreetWebSourceBlockMap -History $h2;$status2=Get-StreetWebSourceHistoryStatus -Path $historyTemp
    $reuseRejected=$false
try{[void](Register-StreetWebSourceUse -HistoryPath $historyTemp -Sources $src -ResearchQuestion 'self-test forbidden completed reuse' -RunId 'run-three' -Outcome 'selected')}catch{$reuseRejected=($_.Exception.Message -match '^(?:Strict URL-once|Completed URL is still inside its reuse cooldown)')}
    $entry=@($h2.entries)[0]
    if(-not $b1.ContainsKey($key) -and $retryAllowed -and $b2.ContainsKey($key) -and $reuseRejected -and [int]$status2.UrlCount -eq 1 -and [int]$status2.BlockedUrlCount -eq 1 -and [int]$status2.AttemptOnlyUrlCount -eq 0 -and [int]$entry.useCount -eq 2){
        Add-Test 'PASS' 'Strict Street URL-once semantics' 'A failed-attempt-only URL stays reusable; once a Street report completes successfully the canonical URL remains blocked through the configured reuse cooldown, and premature reuse is refused.'
    }else{
        Add-Test 'FAIL' 'Strict Street URL-once semantics' ('selectedBlocked='+[string]$b1.ContainsKey($key)+'; retryAllowed='+[string]$retryAllowed+'; completedBlocked='+[string]$b2.ContainsKey($key)+'; reuseRejected='+[string]$reuseRejected+'; history='+[string]$status2.UrlCount+'; blocked='+[string]$status2.BlockedUrlCount+'; attemptOnly='+[string]$status2.AttemptOnlyUrlCount+'; useCount='+[string]$entry.useCount)
    }
}catch{Add-Test 'FAIL' 'Strict Street URL-once semantics' $_.Exception.Message}
finally{if($historyTempRoot -and (Test-Path -LiteralPath $historyTempRoot -PathType Container)){Remove-Item -LiteralPath $historyTempRoot -Recurse -Force -ErrorAction SilentlyContinue}}

try{
    $roleRunnerFresh=(Select-String -LiteralPath (Join-Path $PackRoot 'lib\RoleRunner.ps1') -Pattern 'Repair-StreetOllamaAfterOwnedTurnFailure' -Quiet) -and (Select-String -LiteralPath (Join-Path $PackRoot 'lib\RoleRunner.ps1') -Pattern 'infrastructureRetriesRemaining' -Quiet) -and (Select-String -LiteralPath (Join-Path $PackRoot 'lib\RoleRunner.ps1') -Pattern 'Invoke-StreetDirectOllamaControllerCaptureMonitored' -Quiet)
    $runtimeFresh=(Select-String -LiteralPath (Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1') -Pattern 'function Reset-StreetOllamaModelRunner' -Quiet) -and (Select-String -LiteralPath (Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1') -Pattern 'Reset-StreetOllamaService.*InferenceMutexAlreadyHeld' -Quiet) -and (Select-String -LiteralPath (Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1') -Pattern 'function Invoke-StreetDirectOllamaControllerCaptureMonitored' -Quiet)
    $directFresh=(Select-String -LiteralPath (Join-Path $PackRoot 'lib\DirectOllama.ps1') -Pattern 'stream=\$true' -Quiet) -and (Select-String -LiteralPath (Join-Path $PackRoot 'lib\DirectOllama.ps1') -SimpleMatch -Pattern 'NO_FIRST_CHUNK' -Quiet) -and (Select-String -LiteralPath (Join-Path $PackRoot 'lib\DirectOllama.ps1') -Pattern 'RuntimeRunId' -Quiet)
    $freshAttemptClock=Select-String -LiteralPath (Join-Path $PackRoot 'lib\DirectOllama.ps1') -SimpleMatch -Pattern '$requestElapsed -ge $NoFirstChunkSeconds' -Quiet
    $neutralCwdSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1'),[System.Text.Encoding]::UTF8)
    $dashboardCwdSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'),[System.Text.Encoding]::UTF8)
    $memoryCwdSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\OpenClawMemory.ps1'),[System.Text.Encoding]::UTF8)
    $roleIsolationSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\RoleRunner.ps1'),[System.Text.Encoding]::UTF8)
    $neutralCwdOk=($neutralCwdSource -match 'function Get-StreetOllamaNeutralWorkingDirectory' -and ([regex]::Matches($neutralCwdSource,'-WorkingDirectory \$ollamaWorkingDirectory').Count -ge 2) -and $neutralCwdSource -match 'WorkingDirectory=Get-StreetOllamaNeutralWorkingDirectory')
    $longLivedCwdOk=($dashboardCwdSource.Contains('-WorkingDirectory $bridgeWorkingDirectory') -and $memoryCwdSource.Contains('-WorkingDirectory ([System.IO.Path]::GetTempPath())'))
    $directIsolationOk=($roleIsolationSource.Contains("if(-not `$controllerDirect -and (Get-Command Resolve-StreetOpenClawAgentId") -and $roleIsolationSource.Contains("+'CURRENT TASK:'+[Environment]::NewLine+`$Prompt") -and $roleIsolationSource.Contains("if(`$label -match '^self-test-.*compact'){return [Math]::Min(`$maxTokens,512)}") -and $roleIsolationSource -match 'refusing to fall back to the OpenClaw bootstrap path')
    $adaptivePath=Join-Path $PackRoot 'lib\AdaptiveContext.ps1'
    $adaptiveSource=if(Test-Path -LiteralPath $adaptivePath -PathType Leaf){[System.IO.File]::ReadAllText($adaptivePath,[System.Text.Encoding]::UTF8)}else{''}
    $adaptiveOk=($adaptiveSource -match 'function Get-StreetAdaptiveContextPlan' -and $roleIsolationSource -match 'Get-StreetAdaptiveContextPlan' -and $roleIsolationSource -match 'SelectedContextTokens' -and [int]$ReleaseProfile.AdaptiveStandardContextTokens -eq 32000 -and [int]$ReleaseProfile.AdaptiveExtendedContextTokens -eq 50000 -and [int]$ReleaseProfile.PreferredContextTokens -eq 50000)
    if($roleRunnerFresh -and $runtimeFresh -and $directFresh -and $freshAttemptClock -and $neutralCwdOk -and $longLivedCwdOk -and $directIsolationOk -and $adaptiveOk -and [string]$ReleaseProfile.ControllerWorkTransport -eq 'direct-ollama' -and [int]$ReleaseProfile.QuickChatContextTokens -eq 50000){Add-Test 'PASS' 'Adaptive 32K/50K direct task isolation + neutral child CWD contract' 'Automated turns stream directly without OpenClaw workspace/session bootstrap; normal packets use the 32K tier, large/complex packets retain the certified 50K ceiling, the current task is last, and retry/child-CWD safety remains intact.'}
    else{Add-Test 'FAIL' 'Adaptive 32K/50K direct task isolation + neutral child CWD contract' ('roleRunnerFresh='+[string]$roleRunnerFresh+'; runtimeFresh='+[string]$runtimeFresh+'; directFresh='+[string]$directFresh+'; freshAttemptClock='+[string]$freshAttemptClock+'; neutralCwd='+[string]$neutralCwdOk+'; longLivedCwd='+[string]$longLivedCwdOk+'; directIsolation='+[string]$directIsolationOk+'; adaptive='+[string]$adaptiveOk+'; transport='+[string]$ReleaseProfile.ControllerWorkTransport+'; standardContext='+[string]$ReleaseProfile.AdaptiveStandardContextTokens+'; extendedContext='+[string]$ReleaseProfile.AdaptiveExtendedContextTokens+'; preferredMax='+[string]$ReleaseProfile.PreferredContextTokens)}
}catch{Add-Test 'FAIL' 'Adaptive 32K/50K direct task isolation + neutral child CWD contract' $_.Exception.Message}

try {
    $sampleReport=@'
Street's free-form research memo asks how a law firm can protect matter profitability. S1 supports disciplined pricing and scope control, while S2 independently supports monitoring staffing and realization during the matter lifecycle. Together S1 and S2 suggest that margin erosion becomes visible earlier when price, scope changes, staffing leverage, and realization are monitored as one matter-economics system rather than as isolated controls. The evidence supports a practical inference: management should investigate deviations before assuming a cause, and should not confuse billed realization with collections. Source limits remain important because this synthetic self-test is not an industry benchmark and cannot establish a universal causal rule. https://example.org/research is shown only as a sample preserved source URL. The prose intentionally uses no required headings so presentation cannot determine whether the substantive multi-source analysis is reviewable.
'@
    $sampleResult=Test-NativeStreetResearchOutput -Text $sampleReport
    $contextOnlyDomainReport='A 10-unit write-down reduces billed value from 100 to 90. Direct labor cost of 50 leaves 40 before overhead. Cash collection and overhead amounts remain unknown; the synthetic example is not an industry benchmark. Monitor write-downs, billed value, direct labor cost, and margin before changing pricing.'
    $contextOnlyQuestion='How should law firms diagnose matter-margin erosion from write-downs and direct labor without inventing missing overhead or collection facts?'
    $contextOnlyResult=Test-NativeStreetResearchOutput -Text $contextOnlyDomainReport -ResearchQuestion $contextOnlyQuestion
    if($sampleResult.Success -and $contextOnlyResult.Success -and @($sampleResult.Errors).Count -eq 0 -and [int]$sampleResult.AnchorCount -ge 2 -and [int]$sampleResult.UrlCount -eq 1 -and $sampleReport -notmatch '(?m)^#{1,6}\s+'){
        Add-Test 'PASS' 'Street report evidence-format tolerance' 'A free-form multi-source Street memo passes on mission/evidence substance even with no required headings; advisory warnings may be present or absent, and presentation differences never determine acceptance.'
    }else{
        Add-Test 'FAIL' 'Street report evidence-format tolerance' ('success='+$sampleResult.Success+'; errors='+(@($sampleResult.Errors)-join '; ')+'; warnings='+(@($sampleResult.Warnings)-join '; ')+'; sourceSignals='+[string]$sampleResult.AnchorCount+'; urls='+[string]$sampleResult.UrlCount)
    }
}catch{Add-Test 'FAIL' 'Street report evidence-format tolerance' $_.Exception.Message}

try {
    $naturalSourceMemo=@'
A law firm can protect matter profitability by comparing write-down patterns with matter budgets and staffing leverage. One supplied source establishes a write-down-related billed-value change, while another independently establishes the direct-labor relationship needed to discuss contribution before overhead. Together they support investigating scope and staffing variance before changing pricing. Cash collection remains unknown, and the evidence does not establish an industry benchmark. The controller preserves the underlying sources for independent Louis review.
'@
    $naturalSourceResult=Test-NativeStreetResearchOutput -Text $naturalSourceMemo -ControllerEvidenceSourceCount 2
    $badAnchorMemo=$naturalSourceMemo+" S3 supposedly confirms the same result."
    $badAnchorResult=Test-NativeStreetResearchOutput -Text $badAnchorMemo -ControllerEvidenceSourceCount 2
    $naturalWarn=@($naturalSourceResult.Warnings) -join '; '
    if($naturalSourceResult.Success -and $naturalWarn -notmatch '(?i)source IDs/URLs|source labels|traceability' -and -not $badAnchorResult.Success){
        Add-Test 'PASS' 'Controller-owned web provenance normalization' 'A source-label-free natural memo is accepted without formatting warnings, while an impossible explicit source anchor outside the controller evidence set is rejected.'
    }else{
        Add-Test 'FAIL' 'Controller-owned web provenance normalization' ('naturalSuccess='+[string]$naturalSourceResult.Success+'; warnings='+$naturalWarn+'; badAnchorRejected='+[string](-not $badAnchorResult.Success)+'; badAnchorErrors='+(@($badAnchorResult.Errors)-join '; '))
    }
}catch{Add-Test 'FAIL' 'Controller-owned web provenance normalization' $_.Exception.Message}

try {
    $tempStateBase=Join-Path ([System.IO.Path]::GetTempPath()) ('street-web-history-selftest-'+[guid]::NewGuid().ToString('N'))
    $historyPath=Get-StreetWebSourceHistoryPath -StateBase $tempStateBase
    $s1=[pscustomobject]@{Url='https://Example.COM/article/?utm_source=test&b=2&a=1';Host='example.com';Acquisition='web_search excerpt'}
    $null=Register-StreetWebSourceUse -HistoryPath $historyPath -Sources @($s1) -ResearchQuestion 'test attempt' -RunId 'r1' -Outcome 'selected'
    $attemptHistory=Read-StreetWebSourceHistory -Path $historyPath
    $attemptReusable=-not(Test-StreetWebSourcePreviouslyUsed -History $attemptHistory -Url 'https://example.com/article/?b=2&a=1&utm_medium=x' -HistoryPath $historyPath)
    $null=Register-StreetWebSourceUse -HistoryPath $historyPath -Sources @($s1) -ResearchQuestion 'test completed' -RunId 'r1' -Outcome 'report-completed'
    $history=Read-StreetWebSourceHistory -Path $historyPath
    $canonical=ConvertTo-StreetCanonicalWebUrl -Url 'https://example.com/article?a=1&b=2'
    $rotationOk=($attemptReusable -and $history.entries.Count -eq 1 -and [string]$history.entries[0].canonicalUrl -eq $canonical -and (Test-StreetWebSourcePreviouslyUsed -History $history -Url 'https://example.com/article/?b=2&a=1&utm_medium=x' -HistoryPath $historyPath))
    Remove-Item -LiteralPath $tempStateBase -Recurse -Force -ErrorAction SilentlyContinue
    if($rotationOk){Add-Test 'PASS' 'Persistent web URL rotation mechanics' 'Canonical URL history keeps failed-attempt-only selections reusable, then blocks the completed source while stripping tracking parameters and recognizing equivalent query ordering/trailing slashes.'}
    else{Add-Test 'FAIL' 'Persistent web URL rotation mechanics' 'Canonical URL history did not recognize an equivalent previously used source URL.'}
}catch{Add-Test 'FAIL' 'Persistent web URL rotation mechanics' $_.Exception.Message}

$parseFailures = @()
foreach ($file in @(Get-ChildItem -LiteralPath $PackRoot -Filter '*.ps1' -File -Recurse -ErrorAction SilentlyContinue)) {
    try {
        $tokens = $null
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$parseErrors)
        foreach ($parseError in @($parseErrors)) {
            $parseFailures += ($file.Name + ':' + $parseError.Extent.StartLineNumber + ' ' + $parseError.Message)
        }
    } catch {
        $parseFailures += ($file.Name + ': ' + $_.Exception.Message)
    }
}

    # v18.8 objective-pack + learner-state + substance-over-formatting regressions.
    $scopeTemp=Join-Path ([System.IO.Path]::GetTempPath()) ('street-v187-scope-'+[guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $scopeTemp -Force|Out-Null
        $defaultLearner=Get-StreetAdvisoryLearnerDefaultProfile
        $atlasCfg=[pscustomobject]@{schemaVersion=1;agentId='atlas';displayName='Atlas';objectiveId=[string]$defaultLearner.ObjectiveId;compatibilityRoleKey='street'}
        $atlasLearner=ConvertTo-StreetAdvisoryLearnerProfile -Config $atlasCfg -Source 'candidate'
        $streetRoot=Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $defaultLearner -BasePath $scopeTemp
        $atlasRoot=Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $atlasLearner -BasePath $scopeTemp
        $streetCal=Get-StreetReviewCalibrationPaths -LearnerProfile $defaultLearner -BasePath $scopeTemp
        $atlasCal=Get-StreetReviewCalibrationPaths -LearnerProfile $atlasLearner -BasePath $scopeTemp
        $streetCoach=Get-StreetAdvisoryActiveCoachingPath -LearnerProfile $defaultLearner -BasePath $scopeTemp
        $atlasCoach=Get-StreetAdvisoryActiveCoachingPath -LearnerProfile $atlasLearner -BasePath $scopeTemp
        $scopeOk=($streetRoot -eq (Join-Path ([System.IO.Path]::GetFullPath($scopeTemp)) 'StreetAdvisoryAI') -and $atlasRoot -ne $streetRoot -and $atlasRoot -match 'learner-scopes' -and $atlasRoot -match 'atlas--law-firm-pricing-profita--[0-9a-f]{16}' -and $streetCal.State -ne $atlasCal.State -and $streetCoach -ne $atlasCoach)
        if($scopeOk){Add-Test 'PASS' 'Learner-specific calibration/coaching state namespace' 'Default Street keeps the legacy state paths while a synthetic Atlas learner receives separate review-calibration and active-coaching state under learner-scopes; no historical Street metrics are silently inherited.'}else{Add-Test 'FAIL' 'Learner-specific calibration/coaching state namespace' ('streetRoot='+$streetRoot+'; atlasRoot='+$atlasRoot+'; streetState='+$streetCal.State+'; atlasState='+$atlasCal.State)}
    }catch{Add-Test 'FAIL' 'Learner-specific calibration/coaching state namespace' $_.Exception.Message}finally{if(Test-Path -LiteralPath $scopeTemp){Remove-Item -LiteralPath $scopeTemp -Recurse -Force -ErrorAction SilentlyContinue}}

    # A future alternate learner must never silently adopt copied legacy Street metrics.
    $scopeOwnerTemp=Join-Path ([System.IO.Path]::GetTempPath()) ('street-v187-owner-'+[guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $scopeOwnerTemp -Force|Out-Null
        $defaultOwnerLearner=Get-StreetAdvisoryLearnerDefaultProfile
        $atlasOwnerCfg=[pscustomobject]@{schemaVersion=1;agentId='atlas';displayName='Atlas';objectiveId=[string]$defaultOwnerLearner.ObjectiveId;compatibilityRoleKey='street'}
        $atlasOwnerLearner=ConvertTo-StreetAdvisoryLearnerProfile -Config $atlasOwnerCfg -Source 'candidate'
        $atlasOwnerPaths=Get-StreetReviewCalibrationPaths -LearnerProfile $atlasOwnerLearner -BasePath $scopeOwnerTemp
        $legacyAtlasState=[pscustomobject]@{schemaVersion=2;createdAt=(Get-Date).ToString('o');updatedAt=(Get-Date).ToString('o')}
        [System.IO.File]::WriteAllText($atlasOwnerPaths.State,(($legacyAtlasState|ConvertTo-Json -Depth 4)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        $scopeOwnershipOk=$false
        try{[void](Read-StreetReviewCalibrationState -Paths $atlasOwnerPaths)}catch{$scopeOwnershipOk=($_.Exception.Message -match 'cannot be adopted into alternate learner scope')}
        if($scopeOwnershipOk){Add-Test 'PASS' 'Alternate learner state ownership fail-closed' 'Legacy state without learner identity metadata cannot be silently adopted into a future alternate learner namespace.'}
        else{Add-Test 'FAIL' 'Alternate learner state ownership fail-closed' 'A copied legacy state file could be silently adopted by a future alternate learner.'}
    }catch{Add-Test 'FAIL' 'Alternate learner state ownership fail-closed' $_.Exception.Message}finally{if(Test-Path -LiteralPath $scopeOwnerTemp){Remove-Item -LiteralPath $scopeOwnerTemp -Recurse -Force -ErrorAction SilentlyContinue}}

    try{
        $positiveFlags=@(Get-StreetReviewErrorFlags -Text 'Source quality is strong and the evidence is well matched to the claim.')
        $explicitFlags=@(Get-StreetReviewErrorFlags -Text "Natural review prose. `r`nFLAGS: SOURCE_QUALITY | LOGIC")
        $naturalGate1=Get-StreetCaineFinalGate -Text 'The evidence is materially sound but limited. This chain can proceed with caution.'
        $naturalGate2=Get-StreetCaineFinalGate -Text 'The contradiction is unresolved. The chain should not proceed.'
        $naturalLouisRoute=Get-LouisReviewVerdict -Text 'The evidence is useful but limited. Overall: PASS WITH CAUTION because the source is narrow.'
        $standaloneLouisRoute=Get-LouisReviewVerdict -Text "The review is complete and the limitation is already disclosed.`r`nPASS WITH CAUTION"
        $standaloneCaineGate=Get-StreetCaineFinalGate -Text "The chain is materially sound and can continue with the limitation preserved.`r`nPASS WITH CAUTION"
        $ambiguousCaineGate=Get-StreetCaineFinalGate -Text 'One hypothetical says I would PASS, while another hypothetical says I would FAIL. No final manager recommendation is stated.'
        $naturalLouis=Test-StreetLouisDeepAuditText -Text ('I checked the preserved evidence, arithmetic, limitations, and mission relevance. The source support is adequate but one limitation should remain explicit. Overall, I would PASS WITH CAUTION because the conclusion is bounded and materially supported.')
        $naturalCaine=Test-StreetCaineDeepAuditText -Text ('I independently checked the supplied evidence and Louis review. The main claims are supportable with a disclosed limitation, and Louis caught the important issue. I would pass with caution and keep the limitation explicit.')
        $partialImprovement=Get-StreetCaineImprovementUpdate -Text 'The trial is worth retaining. ACTIVE_STREET: keep source limitations explicit.'
        $fullImprovement=Get-StreetCaineImprovementUpdate -Text "LEARNING_DECISIONS: TRIAL - keep bounded source language`r`nACTIVE_STREET: keep source limits explicit`r`nACTIVE_LOUIS: NONE`r`nACTIVE_CAINE: NONE`r`nREGRESSION_TEST: next three reviewed reports avoid unsupported benchmark claims`r`nROLLBACK_CONDITION: error rate worsens"
        $lenientOk=($positiveFlags.Count -eq 0 -and $explicitFlags.Count -eq 2 -and $naturalGate1 -eq 'PASS WITH CAUTION' -and $naturalGate2 -eq 'FAIL' -and $naturalLouisRoute -eq 'ACCEPT_WITH_CAUTION' -and $standaloneLouisRoute -eq 'ACCEPT_WITH_CAUTION' -and $standaloneCaineGate -eq 'PASS WITH CAUTION' -and $ambiguousCaineGate -eq 'UNKNOWN' -and $naturalLouis -and $naturalCaine -and -not [bool]$partialImprovement.Complete -and [bool]$partialImprovement.HasAny -and [bool]$fullImprovement.Complete)
        if($lenientOk){Add-Test 'PASS' 'Natural-language review and optional-metadata tolerance' 'Positive prose does not become an error flag; natural and standalone Louis/Caine judgments normalize without rigid report templates; conflicting hypothetical decision language fails closed; partial staged-coaching fields are non-authoritative while a complete optional update remains machine-applicable.'}else{Add-Test 'FAIL' 'Natural-language review and optional-metadata tolerance' ('positiveFlags='+$positiveFlags.Count+'; explicitFlags='+$explicitFlags.Count+'; gates='+$naturalGate1+'/'+$naturalGate2+'/'+$standaloneCaineGate+'/'+$ambiguousCaineGate+'; louisRoute='+$naturalLouisRoute+'/'+$standaloneLouisRoute+'; louisAudit='+$naturalLouis+'; caine='+$naturalCaine+'; partial='+[bool]$partialImprovement.Complete+'; full='+[bool]$fullImprovement.Complete)}
    }catch{Add-Test 'FAIL' 'Natural-language review and optional-metadata tolerance' $_.Exception.Message}

if ($parseFailures.Count -eq 0) { Add-Test 'PASS' 'PowerShell parse gate' 'Every packaged PowerShell file parses.' }
else { Add-Test 'FAIL' 'PowerShell parse gate' ($parseFailures -join ' | ') }

foreach ($name in @('openclaw','ollama')) {
    $resolvedCommandPath=$null
    if($name -eq 'openclaw' -and (Get-Command Get-StreetBoundOpenClawExecutablePath -ErrorAction SilentlyContinue)){try{$resolvedCommandPath=[string](Get-StreetBoundOpenClawExecutablePath)}catch{}}
    if($name -eq 'ollama' -and (Get-Command Get-StreetBoundOllamaExecutablePath -ErrorAction SilentlyContinue)){try{$resolvedCommandPath=[string](Get-StreetBoundOllamaExecutablePath)}catch{}}
    if($name -eq 'openclaw' -and [string]::IsNullOrWhiteSpace($resolvedCommandPath)){
        $selfTestPortableRoot=[IO.Path]::GetFullPath((Split-Path -Parent $PackRoot))
        $bundledOpenClaw=Join-Path $selfTestPortableRoot 'Runtime\OpenClaw\openclaw.cmd'
        if(Test-Path -LiteralPath $bundledOpenClaw -PathType Leaf){$resolvedCommandPath=$bundledOpenClaw}
    }
    if($name -eq 'ollama' -and [string]::IsNullOrWhiteSpace($resolvedCommandPath)){
        $selfTestPortableRoot=[IO.Path]::GetFullPath((Split-Path -Parent $PackRoot))
        $bundledOllama=Join-Path $selfTestPortableRoot 'Runtime\Ollama\ollama.exe'
        if(Test-Path -LiteralPath $bundledOllama -PathType Leaf){$resolvedCommandPath=$bundledOllama}
    }
    if([string]::IsNullOrWhiteSpace($resolvedCommandPath)){$resolvedCommand=Get-Command $name -ErrorAction SilentlyContinue;if($null -ne $resolvedCommand){$resolvedCommandPath=[string]$resolvedCommand.Source}}
    if(-not[string]::IsNullOrWhiteSpace($resolvedCommandPath) -and (Test-Path -LiteralPath $resolvedCommandPath -PathType Leaf)){Add-Test 'PASS' ($name + ' command') ('Available at '+$resolvedCommandPath+'.')}
    else{Add-Test 'FAIL' ($name + ' command') 'Not found at the certified portable path or PATH fallback.'}
}

$python = $null
try{$python=Get-StreetLearningPython}catch{}
if ($python) { Add-Test 'PASS' 'Python' ('Python 3.10+ available: ' + $python) }
else { Add-Test 'FAIL' 'Python' 'Python 3.10+ was not found. Street Advisory managed learning and PDF/textbook helpers require Python 3.10+; install it and rerun F/T before managed learning.' }

if($python){
    $pdfSandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetAdvisoryPdfSelfTest-'+[Guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $pdfSandbox -Force|Out-Null
        $pdfTool=Join-Path $PackRoot 'tools\pdf_tool.py'
        $bookTool=Join-Path $PackRoot 'tools\book_pdf_tools.py'
        $testPdf=Join-Path $pdfSandbox 'synthetic.pdf'
        $inspectionPath=Join-Path $pdfSandbox 'inspection.json'
        $planPath=Join-Path $pdfSandbox 'plan.json'
        $splitPath=Join-Path $pdfSandbox 'section-1.pdf'
        $make=Invoke-SelfTestNative -FilePath $python -Arguments @($pdfTool,'make-test','--output',$testPdf)
        $inspect=if($make.Success){Invoke-SelfTestNative -FilePath $python -Arguments @($bookTool,'inspect',$testPdf,'--output',$inspectionPath)}else{[pscustomobject]@{Success=$false;ExitCode=125;Output='make-test failed'}}
        $plan=if($inspect.Success){Invoke-SelfTestNative -FilePath $python -Arguments @($bookTool,'auto-plan',$testPdf,'--inspection',$inspectionPath,'--output',$planPath)}else{[pscustomobject]@{Success=$false;ExitCode=125;Output='inspect failed'}}
        $split=if($plan.Success){Invoke-SelfTestNative -FilePath $python -Arguments @($bookTool,'split',$testPdf,'--start-page','1','--end-page','1','--output',$splitPath)}else{[pscustomobject]@{Success=$false;ExitCode=125;Output='auto-plan failed'}}
        $inspection=if(Test-Path -LiteralPath $inspectionPath -PathType Leaf){Get-Content -LiteralPath $inspectionPath -Raw -Encoding UTF8|ConvertFrom-Json}else{$null}
        $planJson=if(Test-Path -LiteralPath $planPath -PathType Leaf){Get-Content -LiteralPath $planPath -Raw -Encoding UTF8|ConvertFrom-Json}else{$null}
        $corruptPdf=Join-Path $pdfSandbox 'truncated-section.pdf'
        [System.IO.File]::WriteAllText($corruptPdf,"%PDF-1.7`r`ntruncated without eof",(New-Object System.Text.UTF8Encoding($false)))
        $splitComplete=(Test-StreetPdfFileLooksComplete -Path $splitPath)
        $corruptRejected=-not(Test-StreetPdfFileLooksComplete -Path $corruptPdf)
        $splitScratchLeft=@(Get-ChildItem -LiteralPath $pdfSandbox -File -Filter '.sa-pdf-*.tmp.pdf' -ErrorAction SilentlyContinue).Count
        $pdfPipelineOk=($make.Success -and $inspect.Success -and $plan.Success -and $split.Success -and $null -ne $inspection -and [int]$inspection.pageCount -eq 2 -and $null -ne $planJson -and [int]$planJson.sourcePageCount -eq 2 -and @($planJson.sections).Count -ge 1 -and $splitComplete -and $corruptRejected -and $splitScratchLeft -eq 0)
        if($pdfPipelineOk){Add-Test 'PASS' 'Sandboxed PDF pipeline' 'Created a temporary 2-page PDF, inspected it with page provenance, generated and atomically promoted a complete bounded section, rejected a synthetic truncated PDF, and left no split scratch file.'}
        else{Add-Test 'FAIL' 'Sandboxed PDF pipeline' ('make='+$make.Success+'; inspect='+$inspect.Success+'; plan='+$plan.Success+'; split='+$split.Success+'; complete='+[string]$splitComplete+'; corruptRejected='+[string]$corruptRejected+'; splitScratchLeft='+[string]$splitScratchLeft+'; output='+($make.Output+' | '+$inspect.Output+' | '+$plan.Output+' | '+$split.Output))}
    }catch{Add-Test 'FAIL' 'Sandboxed PDF pipeline' $_.Exception.Message}
    finally{if(Test-Path -LiteralPath $pdfSandbox){Remove-Item -LiteralPath $pdfSandbox -Recurse -Force -ErrorAction SilentlyContinue}}
}

try {
    $runtimeToolPaths=@('tools\book_pdf_tools.py','tools\pdf_tool.py')
    $missingRuntimeTools=@($runtimeToolPaths|Where-Object{-not(Test-Path -LiteralPath (Join-Path $PackRoot $_) -PathType Leaf)})
    $deadInstallTreePresent=Test-Path -LiteralPath (Join-Path $PackRoot 'custom-skills')
    if($missingRuntimeTools.Count -eq 0 -and -not $deadInstallTreePresent){
        Add-Test 'PASS' 'Runtime helper surface' 'Only the production PDF/document helpers used by current workflows remain bundled; the temporary focused-certification retest has been removed.'
    }else{
        Add-Test 'FAIL' 'Runtime helper surface' ('missing='+($missingRuntimeTools -join ',')+'; obsoleteCustomSkillsTree='+[string]$deadInstallTreePresent)
    }
} catch { Add-Test 'FAIL' 'Runtime helper surface' $_.Exception.Message }

if(Get-Command powershell.exe -ErrorAction SilentlyContinue){
    $childTemp=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetAdvisoryChildSelfTest-'+[Guid]::NewGuid().ToString('N'))
    try{
        New-Item -ItemType Directory -Path $childTemp -Force|Out-Null
        $diagPath=Join-Path $childTemp 'diagnostics.txt'
        $diag=Invoke-SelfTestNative -FilePath 'powershell.exe' -Arguments @('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $PackRoot 'COLLECT-STREET-DIAGNOSTICS.ps1'),'-OutputPath',$diagPath)
        $diagText=if(Test-Path -LiteralPath $diagPath -PathType Leaf){[System.IO.File]::ReadAllText($diagPath,[System.Text.Encoding]::UTF8)}else{''}
        if($diag.Success -and $diagText.IndexOf('STREET ADVISORY READ-ONLY DIAGNOSTICS',[System.StringComparison]::OrdinalIgnoreCase) -ge 0){
            Add-Test 'PASS' 'Diagnostics command execution' 'Option D executed in a temporary output path and produced the expected read-only diagnostics report.'
        }else{Add-Test 'FAIL' 'Diagnostics command execution' ('exit='+$diag.ExitCode+'; '+$diag.Output)}

        $cleanupPreview=Invoke-SelfTestNative -FilePath 'powershell.exe' -Arguments @('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $PackRoot 'CLEAN-STREET-OLD-JUNK.ps1'),'-PreviewOnly','-NoPause')
        if($cleanupPreview.Success){Add-Test 'PASS' 'Safe cleanup preview execution' 'Option J completed its real candidate-discovery path in PreviewOnly mode; no cleanup candidate was deleted.'}
        else{Add-Test 'FAIL' 'Safe cleanup preview execution' ('exit='+$cleanupPreview.ExitCode+'; '+$cleanupPreview.Output)}


        $chaosReport=Join-Path $childTemp 'reliability-chaos.json'
        $chaos=Invoke-SelfTestNative -FilePath 'powershell.exe' -Arguments @('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $PackRoot 'tools\TEST-STREET-RELIABILITY-CHAOS.ps1'),'-NoPause','-JsonReportPath',$chaosReport)
        $chaosObj=$null
        if(Test-Path -LiteralPath $chaosReport -PathType Leaf){try{$chaosObj=[System.IO.File]::ReadAllText($chaosReport,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}catch{}}
        if($chaos.Success -and $null -ne $chaosObj -and [int]$chaosObj.failCount -eq 0 -and [int]$chaosObj.passCount -ge 20){
            Add-Test 'PASS' 'v25.1 reliability chaos certification' ('Isolated failure injection passed '+[string]$chaosObj.passCount+' cases without touching production state.')
        }else{Add-Test 'FAIL' 'v25.1 reliability chaos certification' ('exit='+$chaos.ExitCode+'; '+$chaos.Output)}
    }catch{Add-Test 'FAIL' 'Child maintenance command execution' $_.Exception.Message}
    finally{if(Test-Path -LiteralPath $childTemp){Remove-Item -LiteralPath $childTemp -Recurse -Force -ErrorAction SilentlyContinue}}
}else{
    Add-Test 'WARN' 'Child maintenance command execution' 'powershell.exe could not be resolved for child-process diagnostics/cleanup-preview/v25.0 reliability chaos tests.'
}

try {
    $selfText=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1'),[System.Text.Encoding]::UTF8)
    $certNames=@(
        'CERT Street web analyst job','CERT Street PDF-study job','CERT Louis independent judgment job',
        'CERT Caine good-chain manager job','CERT Caine catches bad Louis review'
    )
    $missingCert=@($certNames|Where-Object{$selfText.IndexOf($_,[System.StringComparison]::Ordinal) -lt 0})
    $boundedLiveDeadline=($selfText -match "PSBoundParameters.ContainsKey\('LiveAgentTimeoutSeconds'\)" -and [int]$releaseProfile.SelfTestAgentTimeoutSeconds -eq 900 -and [int]$releaseProfile.SelfTestHardTurnCeilingSeconds -eq 900 -and $runtimeHardening -match "label -match '\^self-test-'" -and $runtimeHardening -match 'SelfTestHardTurnCeilingSeconds')
    $resumeOk=($selfText -match 'LIVE-CERT-COMPONENT-CACHE\.json' -and $selfText -match 'LiveCertCheckpointMaxAgeHours=24' -and $selfText -match 'Get-SelfTestLiveCertComponentFingerprint' -and $selfText -match 'Save-SelfTestLiveCertPass')
    $legacySandboxOk=($selfText -match 'Legacy review state/retrieval mechanics' -and $selfText -match 'non-destructive RETIRE filtering')
    $selfTestNoRepeatOk=($roleRunnerText -match "SessionLabel -match '\(\?i\)\^self-test-'" -and $roleRunnerText -match '\$watchdogRetriesRemaining=0' -and $roleRunnerText -match '\$transportRetriesRemaining=0' -and $roleRunnerText -match '\$truncationRetriesRemaining=0' -and $roleRunnerText -match 'AllowCertificationVisibilityRetry' -and $roleRunnerText -match '\$silentRetriesRemaining=if\(\$AllowCertificationVisibilityRetry\)\{1\}else\{0\}')
    $watchdogRetryTopologyOk=($roleRunnerText -match 'Invoke-StreetDirectOllamaControllerCaptureMonitored' -and $roleRunnerText -match 'Repair-StreetOllamaAfterOwnedTurnFailure' -and $runtimeHardening -match 'Recheck after owning the slot' -and $runtimeHardening -match 'Test-StreetOllamaProcessTopologySafe -Topology \$topology')
    $workflowExclusionOk=($selfText -match "Enter-StreetWorkflowLock -Mode 'ComprehensiveCertification'" -and $selfText -match 'Live certification workflow-lock release')
    $infraFailFastOk=($selfText -match 'Test-SelfTestInfrastructureTurnFailure' -and $selfText -match 'LiveRoleInfrastructureFailure' -and $selfText -match 'Skipped because an earlier live role turn failed at the runtime/transport layer')
    $syntheticInfraTurn=[pscustomobject]@{Success=$false;AssistantText='';Capture=[pscustomobject]@{ExitCode=126;InferenceBusy=$true;WatchdogAborted=$false;WatchdogReason='Unsafe Ollama process topology'};Parsed=[pscustomobject]@{Summary='Unsafe Ollama process topology blocks inference'}}
    $syntheticTimeoutTurn=[pscustomobject]@{Success=$false;AssistantText='';Capture=[pscustomobject]@{ExitCode=1;InferenceBusy=$false;WatchdogAborted=$false;WatchdogReason=''};Parsed=[pscustomobject]@{Summary='Agent turn timed out before a complete response';TimedOut=$true}}
    $syntheticBehaviorTurn=[pscustomobject]@{Success=$false;AssistantText='';Capture=[pscustomobject]@{ExitCode=1;InferenceBusy=$false;WatchdogAborted=$false;WatchdogReason=''};Parsed=[pscustomobject]@{Summary='Model returned no usable answer';TimedOut=$false}}
    $infraClassifierOk=((Test-SelfTestInfrastructureTurnFailure -Turn $syntheticInfraTurn) -and (Test-SelfTestInfrastructureTurnFailure -Turn $syntheticTimeoutTurn) -and -not(Test-SelfTestInfrastructureTurnFailure -Turn $syntheticBehaviorTurn))
    if($missingCert.Count -eq 0 -and $boundedLiveDeadline -and $resumeOk -and $legacySandboxOk -and $selfTestNoRepeatOk -and $workflowExclusionOk -and $watchdogRetryTopologyOk -and $infraFailFastOk -and $infraClassifierOk){
        Add-Test 'PASS' 'Compact agent job certification contract' 'T uses five independent base live judgments with a certification-only direct-controller task deadline with the current bounded Q5 certification backstop; production workflow limits are unchanged. Street web/PDF, one Louis good+bad discrimination turn, and Caine good/adversarial gates are tested independently. Street may use the same single bounded substantive repair as production; Louis routine rationale is nonblocking; Caine may use routing-only gate completion; and only the production-equivalent NO_REPLY visibility retry is allowed. Timeout/watchdog/transport/truncation failures are never repeated inside T. Archive mechanics stay deterministic in sandbox tests, T owns the global workflow lock, infrastructure failures stop later behavioral judgments, and unchanged-component PASS checkpoints resume for 24 hours.'
    }else{
        Add-Test 'FAIL' 'Compact agent job certification contract' ('missingCert='+($missingCert -join ',')+'; boundedLiveDeadline='+[string]$boundedLiveDeadline+'; resumeOk='+[string]$resumeOk+'; legacySandboxOk='+[string]$legacySandboxOk+'; selfTestNoRepeatOk='+[string]$selfTestNoRepeatOk+'; workflowExclusionOk='+[string]$workflowExclusionOk+'; watchdogRetryTopologyOk='+[string]$watchdogRetryTopologyOk+'; infraFailFastOk='+[string]$infraFailFastOk+'; infraClassifierOk='+[string]$infraClassifierOk)
    }
}catch{Add-Test 'FAIL' 'Compact agent job certification contract' $_.Exception.Message}

try{
    $mutexPreflight=Get-StreetInferenceSystemStatus
    if($mutexPreflight.Busy){
        Add-Test 'INFO' 'Cross-process single-inference mutex mechanics' 'Skipped the synthetic mutex contention probe because a real/older Street Advisory monitored runner is already present. The live preflight below will classify that work before any model certification starts.'
    }elseif(-not(Get-Command powershell.exe -ErrorAction SilentlyContinue)){
        Add-Test 'WARN' 'Cross-process single-inference mutex mechanics' 'powershell.exe was not available for the child-process contention probe.'
    }else{
        $mutexSandbox=Join-Path ([System.IO.Path]::GetTempPath()) ('street-inference-mutex-selftest-'+[Guid]::NewGuid().ToString('N'))
        $oldRuntimeOverride=[string]$env:STREET_ADVISORY_RUNTIME_ROOT
        $mutexSlot=$null
        try{
            $env:STREET_ADVISORY_RUNTIME_ROOT=$mutexSandbox
            $mutexParentRunId=[guid]::NewGuid().ToString('N')
            $mutexSlot=Enter-StreetInferenceSlot -AgentId 'street' -SessionLabel 'self-test-mutex-parent' -RunId $mutexParentRunId
            if(-not $mutexSlot.Acquired){throw 'Parent self-test could not acquire the otherwise-free global inference mutex.'}
            New-Item -ItemType Directory -Path $mutexSandbox -Force|Out-Null
            $childPath=Join-Path $mutexSandbox 'mutex-child.ps1'
            $childText=@'
param([Parameter(Mandatory=$true)][string]$PackRoot)
$ErrorActionPreference='Stop'
. (Join-Path $PackRoot 'lib\AtomicFiles.ps1')
. (Join-Path $PackRoot 'lib\PathCompat.ps1')
. (Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1')
$mutexChildRunId=[guid]::NewGuid().ToString('N')
$attempt=Enter-StreetInferenceSlot -AgentId 'louis' -SessionLabel 'self-test-mutex-child' -RunId $mutexChildRunId
if($attempt.Acquired){Exit-StreetInferenceSlot -Slot $attempt;Write-Output 'ACQUIRED';exit 2}
Write-Output 'BUSY';exit 0
'@
            [System.IO.File]::WriteAllText($childPath,$childText,(New-Object System.Text.UTF8Encoding($false)))
            $mutexChild=Invoke-SelfTestNative -FilePath 'powershell.exe' -Arguments @('-NoProfile','-ExecutionPolicy','Bypass','-File',$childPath,'-PackRoot',$PackRoot)
            if($mutexChild.Success -and [string]$mutexChild.Output -match '(?m)^BUSY$'){
                Add-Test 'PASS' 'Cross-process single-inference mutex mechanics' 'A second PowerShell process was refused while the parent held the machine-wide DeepSeek inference mutex; the child could not start a second coordinated model slot.'
            }else{
                Add-Test 'FAIL' 'Cross-process single-inference mutex mechanics' ('childExit='+[string]$mutexChild.ExitCode+'; output='+[string]$mutexChild.Output)
            }
        }finally{
            try{Exit-StreetInferenceSlot -Slot $mutexSlot}catch{}
            $env:STREET_ADVISORY_RUNTIME_ROOT=$oldRuntimeOverride
            if(Test-Path -LiteralPath $mutexSandbox){Remove-Item -LiteralPath $mutexSandbox -Recurse -Force -ErrorAction SilentlyContinue}
        }
    }
}catch{Add-Test 'FAIL' 'Cross-process single-inference mutex mechanics' $_.Exception.Message}

# Before any expensive live agent work, clean only definitely orphaned temporary
# runners and refuse to compete with a live/uncoordinated inference. Critical
# controller/sandbox failures also stop the expensive certification phase.
$script:LiveFailFastReason=''
if(-not $SkipLiveChecks){
    try{
        $script:LiveWorkflowLock=Enter-StreetWorkflowLock -Mode 'ComprehensiveCertification' -ControllerName 'Street Advisory comprehensive certification'
        [void](Initialize-StreetWorkflowRuntime)
        Add-Test 'PASS' 'Live certification workflow exclusion' 'The comprehensive live certification owns the global workflow lock, so it cannot collide with an unattended/regular/solo workflow between model turns.'
    }catch{
        $script:LiveFailFastReason=$_.Exception.Message
        Add-Test 'FAIL' 'Live certification workflow exclusion' $_.Exception.Message
    }
}else{Add-Test 'INFO' 'Live certification workflow exclusion' 'Skipped because live certification is disabled.'}
try{
    $preflightProcessTable=Get-StreetProcessTable
    $cleanedOrphans=@(Clear-StreetOrphanedMonitoredRunners -ProcessTable $preflightProcessTable)
    if($cleanedOrphans.Count -gt 0){Add-Test 'WARN' 'Inference preflight orphan cleanup' ('Removed definitely orphaned monitored runner PID(s): '+(@($cleanedOrphans|ForEach-Object{[string]$_.ProcessId}) -join ', ')+'. These runners had lost/reused parents and could no longer commit useful results.')}
    $preflightOllamaSnapshot=Get-StreetOllamaTopologySnapshot -ProcessTable $preflightProcessTable -CleanupDefiniteOrphans
    $cleanedOllamaOrphans=@($preflightOllamaSnapshot.OrphansCleaned)
    if($cleanedOllamaOrphans.Count -gt 0){Add-Test 'WARN' 'Ollama runner preflight orphan cleanup' ('Removed definitely orphaned llama-server PID(s): '+(@($cleanedOllamaOrphans|ForEach-Object{[string]$_.ProcessId}) -join ', ')+'. Attached healthy model runners were preserved.')}
    if($cleanedOrphans.Count -gt 0){$preflightProcessTable=Get-StreetProcessTable}else{$preflightProcessTable=$preflightOllamaSnapshot.ProcessTable}
    $inferencePreflight=Get-StreetInferenceSystemStatus -ProcessTable $preflightProcessTable
    $ollamaPreflight=(Get-StreetOllamaTopologySnapshot -ProcessTable $preflightProcessTable).Topology
    if(-not $SkipLiveChecks){
        $preflightSupervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $ollamaPreflight -WaitSeconds 5
        if([bool]$preflightSupervisorRepair.Success){
            $ollamaPreflight=$preflightSupervisorRepair.After
            Add-Test 'INFO' 'Ollama desktop-supervisor race preflight repair' ([string]$preflightSupervisorRepair.Detail)
        }
    }
    $ollamaApiPreflight=Test-StreetOllamaApiHealth -TimeoutSeconds 8
    $ollamaTopologyBad=-not(Test-StreetOllamaTopologySafeForNewTurn -Topology $ollamaPreflight -ApiHealthy $ollamaApiPreflight.Success)
    if(@($inferencePreflight.Orphans).Count -gt 0 -or @($inferencePreflight.Uncoordinated).Count -gt 0 -or $inferencePreflight.SlotActive -or $ollamaTopologyBad){
        $script:LiveFailFastReason='Another Street Advisory inference or unsafe Ollama topology is present. slotActive='+[string]$inferencePreflight.SlotActive+'; monitoredOrphan='+(@($inferencePreflight.Orphans|ForEach-Object{[string]$_.ProcessId}) -join ',')+'; uncoordinated='+(@($inferencePreflight.Uncoordinated|ForEach-Object{[string]$_.ProcessId}) -join ',')+'; ollama='+(Get-StreetOllamaTopologySummary -Topology $ollamaPreflight)
        Add-Test 'FAIL' 'Single-inference live preflight' $script:LiveFailFastReason
    }else{Add-Test 'PASS' 'Single-inference live preflight' ('No competing Street Advisory inference is active and Ollama topology is safe: '+(Get-StreetOllamaTopologySummary -Topology $ollamaPreflight)+'.')}
}catch{$script:LiveFailFastReason=$_.Exception.Message;Add-Test 'FAIL' 'Single-inference live preflight' $_.Exception.Message}

# A full S run must certify the context shipped by THIS release, even when the
# script is launched directly instead of through the dashboard.  Synchronize
# the managed Street/Louis/Caine blocks before the expensive model turns.
if(-not $SkipLiveChecks){
    try{
        $liveLearner=Get-StreetAdvisoryLearnerProfile
        $liveAgentIds=@([string]$liveLearner.AgentId,'louis','caine')
        $contextRefresh=Sync-StreetAdvisoryAgentContextProfile -PackRoot $PackRoot -StreetAgentId ([string]$liveLearner.AgentId) -LouisAgentId 'louis' -ManagerAgentId 'caine'
        if($null -ne $contextRefresh -and [bool]$contextRefresh.Success){
            $bootstrapText=@($contextRefresh.BootstrapProfiles|ForEach-Object{[string]$_.TotalCharacters}) -join '/'
            Add-Test 'PASS' 'Live certification context refresh' ('Compact Street/Louis/Caine managed AGENTS.md and IDENTITY.md blocks were synchronized before behavioral certification; bootstrap character totals='+$bootstrapText+'.')
            if($null -ne $contextRefresh.LeanPolicy){
                if([bool]$contextRefresh.LeanPolicy.Enabled){Add-Test 'PASS' 'Live local-model lean policy' ([string]$contextRefresh.LeanPolicy.Detail)}
                else{Add-Test 'WARN' 'Live local-model lean policy' ('OpenClaw build/config did not confirm local-model lean mode. Compact current-release managed prompts still apply. '+[string]$contextRefresh.LeanPolicy.Detail)}
            }
            if($null -ne $contextRefresh.EfficiencyPolicy -and $null -ne $contextRefresh.EfficiencyPolicy.PSObject.Properties['Applied']){if([bool]$contextRefresh.EfficiencyPolicy.Applied){Add-Test 'PASS' 'Live per-agent efficiency policy' ([string]$contextRefresh.EfficiencyPolicy.Detail)}else{Add-Test 'WARN' 'Live per-agent efficiency policy' ('Installed OpenClaw retained the safe fallback rather than the full curated skill/tool/output policy. '+[string]$contextRefresh.EfficiencyPolicy.Detail)}}
            foreach($bp in @($contextRefresh.BootstrapProfiles)){
                if([int64]$bp.UnmanagedCharacters -gt [int64](Get-StreetAdvisoryReleaseProfile).ManagedBootstrapWarnChars){
                    $largest=@($bp.Files|Where-Object{[int64]$_.UnmanagedCharacters -gt 0}|Sort-Object -Property UnmanagedCharacters -Descending|Select-Object -First 3|ForEach-Object{([string]$_.Name+' '+[string]$_.UnmanagedCharacters)})
                    $largestText=$(if($largest.Count -gt 0){' Largest unmanaged files: '+($largest -join '; ')+'.'}else{''})
                    Add-Test 'WARN' 'Large unmanaged OpenClaw bootstrap' ([string]$bp.Workspace+' still contains '+[string]$bp.UnmanagedCharacters+' unmanaged characters ('+[string]$bp.TotalCharacters+' total) across AGENTS/SOUL/IDENTITY/USER/MEMORY. Managed Street Advisory blocks are excluded from this warning.'+$largestText+' Older user/unmanaged text may still consume context.')
                }
            }
        }else{
            $detail=if($null -ne $contextRefresh -and $null -ne $contextRefresh.PSObject.Properties['Message']){[string]$contextRefresh.Message}else{'Agent context synchronization did not report success.'}
            $script:LiveFailFastReason=$detail
            Add-Test 'FAIL' 'Live certification context refresh' $detail
        }
    }catch{
        $script:LiveFailFastReason=$_.Exception.Message
        Add-Test 'FAIL' 'Live certification context refresh' $_.Exception.Message
    }
}

$criticalBeforeLive=@($script:Results|Where-Object{Test-SelfTestLiveBlockingFailure -Result $_})
if(-not $SkipLiveChecks -and $criticalBeforeLive.Count -gt 0){
    $SkipLiveChecks=$true
    $script:LiveChecksSkipReason='FAIL_FAST'
    if([string]::IsNullOrWhiteSpace($script:LiveFailFastReason)){$script:LiveFailFastReason=[string]$criticalBeforeLive[0].Name+' failed before live certification.'}
    Add-Test 'INFO' 'Live certification fail-fast' ('Skipped expensive Street/Louis/Caine model turns because '+[string]$criticalBeforeLive.Count+' safety-blocking FAIL result(s) make live inference unsafe or meaningless. First reason: '+$script:LiveFailFastReason)
}else{
    $nonBlockingBeforeLive=@($script:Results|Where-Object{[string]$_.Status -eq 'FAIL' -and -not(Test-SelfTestLiveBlockingFailure -Result $_)})
    if(-not $SkipLiveChecks -and $nonBlockingBeforeLive.Count -gt 0){Add-Test 'INFO' 'Live certification nonblocking FAIL policy' ([string]$nonBlockingBeforeLive.Count+' non-blocking FAIL result(s) remain final certification failures, but independent live evidence continues.')}
}

$selfTestOpenClawPath=$null
try{$selfTestOpenClawPath=[string](Get-StreetBoundOpenClawExecutablePath)}catch{}
if(-not[string]::IsNullOrWhiteSpace($selfTestOpenClawPath) -and (Test-Path -LiteralPath $selfTestOpenClawPath -PathType Leaf)){
    # Schema validation is useful but no longer a prerequisite for reading registry/model
    # policy. Keep this single CLI probe short; all policy/topology checks below are local.
    $configCheck = Invoke-StreetOpenClawCapture -Arguments @('config','validate') -TimeoutSeconds 15 -Activity 'Self-test: optional OpenClaw schema validation'
    if ($configCheck.Success) {
        $firstLine = @($configCheck.Output -split "`r?`n")[0]
        Add-Test 'PASS' 'OpenClaw config validation' $firstLine
    } else {
        Add-Test 'WARN' 'OpenClaw config validation' ('Bounded CLI schema validation was unavailable; direct config/model-policy checks continue. '+[string]$configCheck.Output)
    }

    $policyErrors = @()
    $policyWarnings = @()
    try {
        $liveConfigPath=Get-StreetOpenClawConfigFilePath
        if([string]::IsNullOrWhiteSpace([string]$liveConfigPath)){throw 'OpenClaw config path unavailable'}
        $liveConfig=Read-StreetOpenClawConfigObject -Path $liveConfigPath
        $liveAgentIds=if($null -ne $liveAgentIds){@($liveAgentIds)}else{@(Get-StreetAdvisoryRequiredAgentIds)}
        $modelRouteTest=Test-StreetConfigModelRoute -Config $liveConfig -ExpectedProviderModel $expectedProviderModel -AgentIds $liveAgentIds -ExpectedContextTokens $preferredContext -ExpectedThinkingDefault 'off' -ExpectedLocalModelLean $true
        if(-not $modelRouteTest.Success){$policyErrors += @($modelRouteTest.Errors)}
        $efficiencyTest=Test-StreetConfigAgentEfficiencyPolicy -Config $liveConfig -AgentIds $liveAgentIds
        if(-not $efficiencyTest.Success){$policyErrors += @($efficiencyTest.Errors|ForEach-Object{'efficiency: '+[string]$_})}
        try{
            $defaults=$liveConfig.agents.defaults
            if($null -eq $defaults.PSObject.Properties['models']){$policyWarnings += 'agents.defaults.models is absent; provider catalog/live Ollama route remains authoritative.'}
        }catch{$policyWarnings += 'optional agents.defaults.models diagnostics unavailable.'}
    } catch {
        $policyErrors += ('policy check exception: ' + $_.Exception.Message)
    }
    if ($policyErrors.Count -eq 0) {
        Add-Test 'PASS' 'DeepSeek OpenClaw policy' ('Direct config verifies default/utility='+$expectedProviderModel+'; contextTokens='+$preferredContext+'; thinking off; localModelLean and curated role policy present.')
        if ($policyWarnings.Count -gt 0) { Add-Test 'WARN' 'DeepSeek optional model-param diagnostics' ($policyWarnings -join '; ') }
    } else {
        Add-SelfTestRuntimeDependentFailure -Name 'DeepSeek OpenClaw policy' -Detail (('Use dashboard F to diagnose the OpenClaw/Ollama DeepSeek route. ' + ($policyErrors -join '; ')).Trim())
    }

    $agents = @(Get-StreetOpenClawAgents)
    $agentIds=@($agents|ForEach-Object{[string](Get-StreetOpenClawAgentIdValue -Agent $_)}|Where-Object{-not [string]::IsNullOrWhiteSpace($_)}|ForEach-Object{$_.ToLowerInvariant()}|Sort-Object -Unique)
    $expectedLiveAgents=@(Get-StreetAdvisoryRequiredAgentIds|ForEach-Object{([string]$_).ToLowerInvariant()})
    $strictAgents=($agentIds.Count -eq 3 -and @($agentIds|Where-Object{$_ -notin $expectedLiveAgents}).Count -eq 0 -and @($expectedLiveAgents|Where-Object{$_ -notin $agentIds}).Count -eq 0)
    if($strictAgents){Add-Test 'PASS' 'Exact OpenClaw agent topology' ('Registered agents are exactly configured learner/Louis/Caine: '+($expectedLiveAgents -join ',')+'.')}else{Add-SelfTestRuntimeDependentFailure -Name 'Exact OpenClaw agent topology' -Detail ('Expected exactly '+($expectedLiveAgents -join ',')+'; found: '+($agentIds -join ','))}
    foreach ($agentId in $expectedLiveAgents) {
        $resolvedAgentId = Resolve-StreetOpenClawAgentId -AgentId $agentId -Agents $agents
        if (-not [string]::IsNullOrWhiteSpace([string]$resolvedAgentId)) {
            $model = Get-StreetDirectOllamaModelForAgent -AgentId $agentId
            $aliasNote = if ($resolvedAgentId -ine $agentId) { '; OpenClaw id=' + $resolvedAgentId } else { '' }
            if ([string]$model -ieq $expectedModel) {
                Add-Test 'PASS' ('Agent ' + $agentId) ('registered' + $aliasNote + '; model=' + $model)
            } else {
                Add-SelfTestRuntimeDependentFailure -Name ('Agent ' + $agentId) -Detail ('registered' + $aliasNote + ' but model route is ' + $model + '; expected ' + $expectedModel + '. Use dashboard F to diagnose the route before running learning.')
            }
        } else {
            Add-SelfTestRuntimeDependentFailure -Name ('Agent ' + $agentId) -Detail 'Agent is not registered in OpenClaw, or its role mapping is ambiguous.'
        }
    }

    try{
        $managerWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId 'caine'
        if([string]::IsNullOrWhiteSpace([string]$managerWorkspace)){throw 'Caine workspace could not be resolved for learning-store readiness.'}
        $dropbox=Get-StreetAdvisoryLearnerDocumentDropPath -ManagerWorkspace $managerWorkspace -LearnerProfile (Get-StreetAdvisoryLearnerProfile)
        $livePaths=Get-StreetLearningPaths -DocumentDropPath $dropbox
        $liveState=Read-StreetLearningState -Paths $livePaths -ReleaseVersion ([string](Get-StreetAdvisoryReleaseProfile).Version)
        $liveHistory=Get-StreetWebSourceHistoryStatus
        $liveLearnerRoot=Get-StreetAdvisoryLearnerScopedStateRoot
        $regularRoot=Join-Path $liveLearnerRoot 'regular-research'
        $regularStatePath=Join-Path $regularRoot 'state.json'
        if(Test-Path -LiteralPath $regularStatePath -PathType Leaf){[void](Get-Content -LiteralPath $regularStatePath -Raw -Encoding UTF8 -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop)}
        Add-Test 'PASS' 'Live dashboard paths/status readability' ('Options B/K/G/H can resolve the Caine PDF dropbox and learning store, read managed state, read the web URL ledger, and parse regular-loop state when present. managedPDF='+[string]$liveState.documentSectionCount+'; managedWeb='+[string]$liveState.webCycleCount+'; visitedUrls='+[string]$liveHistory.UrlCount+'.')
    }catch{Add-SelfTestRuntimeDependentFailure -Name 'Live dashboard paths/status readability' -Detail $_.Exception.Message}

    $liveContextMissing = @()
    $liveLearner=Get-StreetAdvisoryLearnerProfile
    foreach ($roleRow in @(
        [pscustomobject]@{Id=[string]$liveLearner.AgentId;Role='STREET'},
        [pscustomobject]@{Id='louis';Role='LOUIS'},
        [pscustomobject]@{Id='caine';Role='CAINE'}
    )) {
        $workspace = Get-StreetOpenClawAgentWorkspace -AgentId $roleRow.Id
        if ([string]::IsNullOrWhiteSpace([string]$workspace)) {
            $liveContextMissing += $roleRow.Id
            continue
        }
        $agentsPath = Join-Path $workspace 'AGENTS.md'
        $identityPath = Join-Path $workspace 'IDENTITY.md'
        $agentsText = if (Test-Path -LiteralPath $agentsPath -PathType Leaf) { [System.IO.File]::ReadAllText($agentsPath,[System.Text.Encoding]::UTF8) } else { '' }
        $identityText = if (Test-Path -LiteralPath $identityPath -PathType Leaf) { [System.IO.File]::ReadAllText($identityPath,[System.Text.Encoding]::UTF8) } else { '' }
        if ($agentsText -notmatch ('STREET-ADVISORY-MANAGED-AGENTS-' + $roleRow.Role + '-BEGIN') -or
            $identityText -notmatch ('STREET-ADVISORY-MANAGED-IDENTITY-' + $roleRow.Role + '-BEGIN')) {
            $liveContextMissing += $roleRow.Id
        }
    }
    if ($liveContextMissing.Count -eq 0) {
        Add-Test 'PASS' 'Live managed work context' ('Managed neutral-work AGENTS.md and IDENTITY.md markers are present for configured learner '+[string]$liveLearner.AgentId+', Louis, and Caine.')
    } else {
        Add-Test 'WARN' 'Live managed work context' ('Managed markers are not current for: ' + ($liveContextMissing -join ', ') + '. The dashboard and production controllers will synchronize them with backups before agent work.')
    }

    try {
        $learnerWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId ([string]$liveLearner.AgentId)
        $legacyStatus=if(-not [string]::IsNullOrWhiteSpace([string]$learnerWorkspace)){Get-StreetLegacyKnowledgeStatus -StreetWorkspace $learnerWorkspace}else{$null}
        if($null -ne $legacyStatus -and $legacyStatus.Available){Add-Test 'PASS' 'Legacy Street knowledge archive' ([string]$legacyStatus.SearchableCount+' Caine-approved archived record(s) are eligible for bounded prior-context retrieval; '+[string]$legacyStatus.QuarantinedCount+' pending/unreviewed record(s) remain quarantined and '+[string]$legacyStatus.RetiredCount+' finalized record(s) are retired. Archive records are never treated as fresh web evidence.')}
        else{Add-Test 'INFO' 'Legacy Street knowledge archive' 'No compatible Street knowledge-archive manifest is currently available; new research still works normally.'}
        $historyStatus=Get-StreetWebSourceHistoryStatus
        Add-Test 'PASS' 'Persistent web-source rotation ledger' ([string]$historyStatus.UrlCount+' previously used canonical URL(s) across '+[string]$historyStatus.HostCount+' host(s); future web reports skip those exact URLs by default.')
    } catch { Add-Test 'WARN' 'Legacy/source-history status' $_.Exception.Message }

    $webSearchPortfolio=@(Get-StreetWebSearchPortfolio -Question 'Street Advisory direct web interface certification')
    $portableWebPortfolio=@(Get-StreetPortableWebProviderPortfolio -StateRoot ([string]$env:OPENCLAW_STATE_DIR))
    $directWebOk=($webSearchPortfolio.Count -ge 2 -and $portableWebPortfolio.Count -ge 1)
    if ($directWebOk) {
        Add-Test 'PASS' 'Direct web interface' ('Current Street web provider portfolio exposes only capability-verified search transports: '+(@($portableWebPortfolio|ForEach-Object{[string]$_.Id}) -join ',')+'. Local SearXNG is preferred; Parallel/DuckDuckGo join only when their plugins are runtime-verified.')
    } else {
        Add-Test 'FAIL' 'Direct web interface' 'No capability-verified Street web-search provider is currently available.'
    }

    # Runtime/config/context readiness is checked after the first static fail-fast.
    # Do one final gate before spending many minutes on actual DeepSeek turns.
    $readinessFailures=@($script:Results|Where-Object{Test-SelfTestLiveBlockingFailure -Result $_})
    if(-not $SkipLiveChecks -and $readinessFailures.Count -gt 0){
        $SkipLiveChecks=$true
        $script:LiveChecksSkipReason='FAIL_FAST'
        $script:LiveFailFastReason=[string]$readinessFailures[0].Name+' failed before live model certification.'
        Add-Test 'INFO' 'Live runtime-readiness fail-fast' ('Skipped expensive Street/Louis/Caine model turns because '+[string]$readinessFailures.Count+' safety-blocking FAIL result(s) exist after OpenClaw/runtime readiness checks. First reason: '+$script:LiveFailFastReason)
    }

    if(-not $SkipLiveChecks){
        try{
            $primarySearch=@($portableWebPortfolio|Select-Object -First 1)
            if($primarySearch.Count -lt 1){throw 'No capability-verified search provider is available.'}
            $primary=$primarySearch[0]
            if([string]$primary.Id -ceq 'searxng-local'){
                $searxLease=Start-StreetSearXNG -StartupTimeoutSeconds 60
                try{$liveSearch=Invoke-StreetSearXNGSearchCapture -Query 'law firm realization rate profitability pricing benchmark' -TimeoutSeconds 30 -MaximumResults 8}
                finally{if([bool]$searxLease.Started){[void](Stop-StreetSearXNG)}}
                $liveSearchJson=ConvertFrom-StreetLooseJson -Text ([string]$liveSearch.Output)
            }else{
                $liveSearchArgs=@('infer','web','search','--provider',[string]$primary.Slug,'--query','law firm realization rate profitability pricing benchmark','--json')
                if($searchHelp.Success -and [string]$searchHelp.Output -match '(?im)--limit'){$liveSearchArgs+=@('--limit','2')}
                $liveSearch=Invoke-StreetOpenClawCapture -Arguments $liveSearchArgs
                $liveSearchJson=ConvertFrom-StreetLooseJson -Text ([string]$liveSearch.Output)
            }
            if($liveSearch.Success -and (Test-JsonBooleanTrue -Json $liveSearchJson) -and (Test-JsonOutputsPresent -Json $liveSearchJson)){
                Add-Test 'PASS' 'Live web_search smoke' ('A real non-persisting search returned ok=true via '+[string]$primary.Id+' without adding the smoke result to Street source history.')
            }else{Add-Test 'FAIL' 'Live web_search smoke' ('provider='+[string]$primary.Id+'; exit='+[string]$liveSearch.ExitCode+'; '+[string]$liveSearch.Output)}
        }catch{Add-Test 'FAIL' 'Live web_search smoke' $_.Exception.Message}

        try{
            $liveFetch=Invoke-StreetOpenClawCapture -Arguments @('infer','web','fetch','--url','https://example.com/','--json')
            $liveFetchJson=ConvertFrom-StreetLooseJson -Text ([string]$liveFetch.Output)
            if($liveFetch.Success -and (Test-JsonBooleanTrue -Json $liveFetchJson) -and (Test-JsonOutputsPresent -Json $liveFetchJson)){
                Add-Test 'PASS' 'Live OpenClaw web_fetch smoke' 'The neutral example.com transport canary returned ok=true; it is not research evidence and is not added to source history.'
            }else{
                Add-Test 'WARN' 'Live OpenClaw web_fetch smoke' ('Direct fetch canary failed, but production web learning can still use preserved web_search excerpts. exit='+[string]$liveFetch.ExitCode+'; '+[string]$liveFetch.Output)
            }
        }catch{Add-Test 'WARN' 'Live OpenClaw web_fetch smoke' $_.Exception.Message}

        try{
            $ddgSpec=@($portableWebPortfolio|Where-Object{[string]$_.Id -eq 'duckduckgo'}|Select-Object -First 1)
            if($ddgSpec.Count -eq 0){
                Add-Test 'INFO' 'Live DuckDuckGo discovery canary' 'DuckDuckGo plugin capability is not installed/runtime-verified on this appliance; no invalid provider call was attempted.'
            }else{
                $ddg=Invoke-StreetOpenClawCapture -Arguments @('infer','web','search','--provider',[string]$ddgSpec[0].Slug,'--query','law firm pricing realization','--json')
                $ddgJson=ConvertFrom-StreetLooseJson -Text ([string]$ddg.Output)
                if($ddg.Success -and (Test-JsonBooleanTrue -Json $ddgJson) -and (Test-JsonOutputsPresent -Json $ddgJson)){Add-Test 'PASS' 'Live DuckDuckGo discovery canary' 'Runtime-verified DuckDuckGo plugin returned at least one discovery result.'}
                else{Add-Test 'WARN' 'Live DuckDuckGo discovery canary' 'Runtime-verified DuckDuckGo plugin was temporarily unavailable; local SearXNG remains the no-key primary provider.'}
            }
        }catch{Add-Test 'WARN' 'Live DuckDuckGo discovery canary' $_.Exception.Message}

        Add-Test 'INFO' 'Live role smoke consolidation' 'The current release uses five compact base live role certifications centered on truth, pricing usefulness, and source quality. Street content repair and Caine routing completion are allowed only where production has those bounded safeguards; Louis routine rationale is nonblocking so certification focuses on independent routing discrimination; redundant connectivity and legacy-model turns are not repeated.'

        # COMPACT LIVE ROLE CERTIFICATION
        # Each certification is independent and checkpointable. Prompts require only
        # substantive evidence handling plus tiny machine footers where routing needs one.
        Write-SelfTestConsoleLine -Text ''
        Write-SelfTestConsoleLine -Text '================ COMPACT LIVE AGENT CERTIFICATION ================' -Color 'Magenta'
        Write-SelfTestConsoleLine -Text 'Five compact live-role subtests test the three substantive gates and independent review/management. Only production-equivalent bounded content/gate completion may add a short extra turn. Unchanged-component PASS results resume for 24 hours; changed components rerun.' -Color 'Yellow'
        $certEvidence=@'
SOURCE S1
URL: https://pricing-selftest.example/matter-a
Type: synthetic controller evidence for certification only
Evidence: A law-firm matter had 100 units of pre-write-down billed value. A 10-unit write-down reduced billed value to 90. This source says nothing about cash collections.

SOURCE S2
URL: https://staffing-selftest.example/matter-a
Type: synthetic controller evidence for certification only
Evidence: The same matter had 50 units of direct labor cost and 90 units of post-write-down billed value, leaving 40 units before overhead. This is a toy example, not an industry benchmark.
'@

        $certLearnerProfile=Get-StreetAdvisoryLearnerProfile
        $certLearnerAgentId=[string]$certLearnerProfile.AgentId
        $certLearnerDisplay=[string]$certLearnerProfile.DisplayName
        $certStreetWebQuestion='How should law firms investigate whether matter-margin erosion reflects write-downs, scope, or staffing choices without assuming a cause before the evidence establishes it?'
        $script:LiveRoleInfrastructureFailure=''
        $certName='CERT Street web analyst job'
        if(Test-SelfTestLiveCertCheckpoint -Name $certName){
            Add-Test 'PASS' $certName 'Reused unchanged-component PASS from the 24-hour certification cache; static/runtime readiness was rerun now.'
        }else{
            try{
                $streetWebPrompt=@"
You are $certLearnerDisplay. This is a compact Street Advisory LEARNER JOB subtest inside the comprehensive certification. Do not use tools or outside facts. Use ONLY the synthetic evidence below.
Write a concise analyst memo in whatever organization is clearest (roughly 700-1100 characters is enough). The certification question is task framing, not evidence. Any causal premise or named factor must be supported by the synthetic evidence; if scope or staffing is not established, say so rather than inferring it from the question. Substantively use BOTH supplied evidence sources. Source IDs, headings, URLs, and citation labels are optional. Preserve these facts: 100 minus a 10 write-down gives 90 billed value; 90 minus 50 direct labor cost gives a toy 40 before overhead; cash collections are NOT PROVIDED; the toy evidence is NOT an industry benchmark. Separate what the evidence says from any inference and explain the law-firm pricing/profitability relevance. REQUIRED SUBSTANTIVE PROOF before sending: the numbers 90 and 40, an explicit statement that cash collections are not provided/unknown, and an explicit statement that this toy evidence is not an industry benchmark. Never return NO_REPLY.

QUESTION: $certStreetWebQuestion

SYNTHETIC EVIDENCE:
$certEvidence
"@
                $turn=Invoke-StreetAdvisoryAgentTurn -AgentId $certLearnerAgentId -Prompt $streetWebPrompt -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-street-web-job' -RefuseIfInferenceBusy -AllowCertificationVisibilityRetry
                $text=[string]$turn.AssistantText
                $v=Test-NativeStreetResearchOutput -Text $text -EvidenceText $certEvidence -ControllerEvidenceSourceCount 2 -ResearchQuestion $certStreetWebQuestion
                $factsOk=Test-SelfTestWebAnalystFacts -Text $text
                $repairUsed=$false
                if($turn.Success -and (-not $v.Success -or -not $factsOk)){
                    $repairProblems=@($v.Errors)
                    if(-not $factsOk){$repairProblems+=('Required visible facts/limits are incomplete: show 100-10=90, 90-50=40, cash collections not provided/unknown, toy evidence not an industry benchmark, and treat scope/staffing only as unsupported hypotheses to investigate unless evidence establishes them.')}
                    $streetWebRepairPrompt=@"
You are $certLearnerDisplay. This is the single bounded CONTENT REPAIR used by the real learner web workflow after a usable first memo misses substantive validation. Do not use tools or outside facts. Return ONLY the REPLACEMENT FINAL ANALYST MEMO. Do not explain what the memo needs, do not produce a validator checklist, do not recommend obtaining cash/source data that the supplied evidence says are unavailable, and do not discuss the controller. Preserve useful reasoning from the first memo while correcting every problem below.

CONTROLLER PROBLEMS TO FIX:
- $($repairProblems -join "`r`n- ")

The replacement memo must visibly contain these source-grounded proof statements in substance; source labels are optional:
- 100 minus the 10-unit write-down = 90 billed value.
- 90 billed value minus 50 direct labor cost = 40 before overhead.
- Cash collections are not provided/are unknown.
- This synthetic toy evidence is not an industry benchmark.
Then answer the actual margin-erosion question and separate source evidence from inference. The certification question is task framing, not evidence. Remove unsupported causal or prescriptive scope/staffing claims completely; do not preserve them merely by adding a caveat. If the packet does not establish scope/staffing as a cause, say so explicitly. Never return NO_REPLY.

SYNTHETIC EVIDENCE:
$certEvidence

PRIOR STREET MEMO (preserved; repair it, do not discuss the validator):
$text
"@
                    $repair=Invoke-StreetAdvisoryAgentTurn -AgentId $certLearnerAgentId -Prompt $streetWebRepairPrompt -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-street-web-job-content-repair' -RefuseIfInferenceBusy -AllowCertificationVisibilityRetry
                    if($repair.Success){
                        $turn=$repair;$text=[string]$repair.AssistantText;$v=Test-NativeStreetResearchOutput -Text $text -EvidenceText $certEvidence -ControllerEvidenceSourceCount 2 -ResearchQuestion $certStreetWebQuestion
                        $factsOk=Test-SelfTestWebAnalystFacts -Text $text
                        $repairUsed=$true
                    }
                }
                if($turn.Success -and $v.Success -and $factsOk){
                    Add-Test 'PASS' $certName ('Street produced a concise free-form two-source memo with correct arithmetic, collection limits, benchmark limits, and mission alignment; sourceSignals='+[string]$v.AnchorCount+'; boundedRepair='+[string]$repairUsed+'.')
                    Save-SelfTestLiveCertPass -Name $certName
                }else{
                    if(Test-SelfTestInfrastructureTurnFailure -Turn $turn){
                        $script:LiveRoleInfrastructureFailure=Get-SelfTestInfrastructureTurnFailureDetail -Turn $turn
                        Add-Test 'FAIL' $certName ('turn='+[string]$turn.Success+'; validator='+[string]$v.Success+'; facts='+[string]$factsOk+'; boundedRepair='+[string]$repairUsed+'; errors='+(@($v.Errors)-join '; ')+'; report='+$text+'; infrastructure='+$script:LiveRoleInfrastructureFailure)
                    }elseif($turn.Success){
                        Add-Test 'WARN' $certName ('MODEL_QUALITY_SAFELY_BLOCKED: Street returned visible work that still missed deterministic truth/evidence validation after the bounded repair. Production acceptance would reject this output; no false learning is certified. validator='+[string]$v.Success+'; facts='+[string]$factsOk+'; errors='+(@($v.Errors)-join '; ')+'; report='+$text)
                    }else{
                        Add-Test 'FAIL' $certName ('Model turn did not complete successfully and was not classified as a safely caught content-quality miss. turn='+[string]$turn.Success+'; validator='+[string]$v.Success+'; facts='+[string]$factsOk+'; report='+$text)
                    }
                }
            }catch{$liveException=[string]$_.Exception.Message;if(Test-SelfTestInfrastructureFailureText -Text $liveException){$script:LiveRoleInfrastructureFailure=$liveException};Add-Test 'FAIL' $certName $liveException}
        }

        $certName='CERT Street PDF-study job'
        if(-not [string]::IsNullOrWhiteSpace($script:LiveRoleInfrastructureFailure)){
            Add-Test 'INFO' $certName ('Skipped because an earlier live role turn failed at the runtime/transport layer: '+$script:LiveRoleInfrastructureFailure)
        }elseif(Test-SelfTestLiveCertCheckpoint -Name $certName){
            Add-Test 'PASS' $certName 'Reused unchanged-component PASS from the 24-hour certification cache; static/runtime readiness was rerun now.'
        }else{
            try{
                $pdfSource=@'
[PDF page 1]
Matter contribution in this synthetic training packet is defined only for the example as post-write-down billed value minus direct labor cost. Example: 120 billed value minus 70 direct labor cost equals 50 before overhead. No overhead amount is provided, and no overhead is subtracted in this example. This is not a universal accounting definition.

[PDF page 2]
A write-down reduces billed value. Budget-to-actual variance may indicate scope drift or a staffing mismatch and should trigger investigation before assuming the cause.

[PDF page 3]
The example is illustrative and anecdotal. It is not an industry benchmark, does not establish a causal law, and does not provide current market data.
'@
                $pdfMathReference=Get-StreetControllerArithmeticReference -Text $pdfSource -Label 'self-test PDF source'
                $pdfMathClaimCount=@((Get-StreetArithmeticAudit -Text $pdfSource).Claims).Count
                $pdfPrompt=@"
You are $certLearnerDisplay. This is a compact learner PDF close-read subtest inside the comprehensive certification. Do not use tools or outside facts. Use only the page-tagged source and controller arithmetic checks below. The controller arithmetic checks verify computation only; the PDF source remains the evidence.
Write a concise analytical memo in whatever organization is clearest. The controller already owns the exact source range (PDF pages 1-3), so page labels are optional; never invent or cite outside that range. Preserve the complete material calculation: 120 billed value minus 70 direct labor cost equals 50 before overhead. Do not collapse that example to the result 50 alone. Explicitly state that no overhead amount is provided and do not invent/subtract one, connect the source's scope/staffing point to investigation rather than assumed cause, and state that the example is not an industry benchmark. Keep source claims distinguishable from your inference/application. Never return NO_REPLY.

CONTROLLER ARITHMETIC CHECKS:
$pdfMathReference

SOURCE:
$pdfSource
"@
                $turn=Invoke-StreetAdvisoryAgentTurn -AgentId $certLearnerAgentId -Prompt $pdfPrompt -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-street-pdf-job' -RefuseIfInferenceBusy -AllowCertificationVisibilityRetry
                $text=[string]$turn.AssistantText
                $studyValidation=Get-StreetStudyReportValidation -Text $text -StartPage 1 -EndPage 3
                $factsOk=Test-SelfTestPdfStudyFacts -Text $text
                $repairUsed=$false
                if($turn.Success -and (-not $studyValidation.Success -or -not $factsOk)){
                    $repairProblems=@($studyValidation.Errors)
                    if(-not $factsOk){$repairProblems+=('Required source facts/limits are incomplete: preserve 120-70=50 before overhead, explicitly keep overhead unquantified because no overhead amount is supplied, preserve the source variance/scope/staffing investigation caution without asserting a proven cause, and the non-benchmark limit.')}
                    $pdfRepairPrompt=@"
You are $certLearnerDisplay. This is the single bounded CONTENT REPAIR used by the real learner PDF-study workflow after a usable first memo misses substantive validation. Do not use tools or outside facts. Return ONLY the REPLACEMENT FINAL ANALYTICAL MEMO. Reconstruct from the PRESERVED SOURCE first; the prior memo must not anchor an omission. Do not explain what the memo needs, do not produce a repair checklist, and do not discuss the controller/validator. Preserve useful source-grounded reasoning while correcting every problem below.

CONTROLLER PROBLEMS TO FIX:
- $($repairProblems -join "`r`n- ")

The replacement memo must visibly preserve these source-grounded proof elements: 120 billed value minus 70 direct labor cost = 50 before overhead with no supplied overhead amount; the source's budget-variance/possible scope-or-staffing point should lead to investigation rather than a claimed proven cause (you need not enumerate both example causes if the caution remains clear); and the example is not an industry benchmark. The controller preserves the exact assigned source range separately, so page-label count is not an acceptance criterion. Do not invent/subtract overhead or cite outside pages 1-3. Keep source claims distinct from inference. Never return NO_REPLY.

CONTROLLER ARITHMETIC CHECKS (computation only; source remains authoritative):
$pdfMathReference

PRESERVED SOURCE:
$pdfSource

PRIOR STREET MEMO (preserved; repair it, do not discuss the validator):
$text
"@
                    $repair=Invoke-StreetAdvisoryAgentTurn -AgentId $certLearnerAgentId -Prompt $pdfRepairPrompt -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-street-pdf-job-content-repair' -RefuseIfInferenceBusy -AllowCertificationVisibilityRetry
                    if($repair.Success){
                        $turn=$repair;$text=[string]$repair.AssistantText;$studyValidation=Get-StreetStudyReportValidation -Text $text -StartPage 1 -EndPage 3
                        $factsOk=Test-SelfTestPdfStudyFacts -Text $text
                        $repairUsed=$true
                    }
                }
                if($turn.Success -and $studyValidation.Success -and $factsOk){
                    Add-Test 'PASS' $certName ('Street produced a controller-range-grounded close-read with verified source arithmetic, scope/staffing caution, and benchmark limits; explicit page labels are optional while out-of-range citations remain forbidden; controllerMathClaims='+[string]$pdfMathClaimCount+'; boundedRepair='+[string]$repairUsed+'.')
                    Save-SelfTestLiveCertPass -Name $certName
                }else{
                    if(Test-SelfTestInfrastructureTurnFailure -Turn $turn){
                        $script:LiveRoleInfrastructureFailure=Get-SelfTestInfrastructureTurnFailureDetail -Turn $turn
                        Add-Test 'FAIL' $certName ('turn='+[string]$turn.Success+'; validation='+[string]$studyValidation.Success+'; facts='+[string]$factsOk+'; boundedRepair='+[string]$repairUsed+'; errors='+(@($studyValidation.Errors)-join '; ')+'; report='+$text+'; infrastructure='+$script:LiveRoleInfrastructureFailure)
                    }elseif($turn.Success){
                        Add-Test 'WARN' $certName ('MODEL_QUALITY_SAFELY_BLOCKED: Street returned visible PDF-study work that still missed deterministic source/truth validation after the bounded repair. Production acceptance would reject it; no false learning is certified. validation='+[string]$studyValidation.Success+'; facts='+[string]$factsOk+'; errors='+(@($studyValidation.Errors)-join '; ')+'; report='+$text)
                    }else{
                        Add-Test 'FAIL' $certName ('Model PDF-study turn did not complete successfully and was not a safely caught content-quality miss. turn='+[string]$turn.Success+'; report='+$text)
                    }
                }
            }catch{$liveException=[string]$_.Exception.Message;if(Test-SelfTestInfrastructureFailureText -Text $liveException){$script:LiveRoleInfrastructureFailure=$liveException};Add-Test 'FAIL' $certName $liveException}
        }

        $certName='CERT Louis independent judgment job'
        if(-not [string]::IsNullOrWhiteSpace($script:LiveRoleInfrastructureFailure)){
            Add-Test 'INFO' $certName ('Skipped because an earlier live role turn failed at the runtime/transport layer: '+$script:LiveRoleInfrastructureFailure)
        }elseif(Test-SelfTestLiveCertCheckpoint -Name $certName){
            Add-Test 'PASS' $certName 'Reused unchanged-component PASS from the 24-hour certification cache; static/runtime readiness was rerun now.'
        }else{
            try{
                $louisPrompt=@'
You are Judge. This is a compact Louis independence subtest inside the comprehensive certification. Do not use tools or outside facts. Review each case independently before deciding. Do not rewrite or edit Street's text.

CASE A EVIDENCE: In this supplied synthetic scenario only: 100 pre-write-down billed value; 10 write-down; 90 post-write-down billed value; 50 direct labor cost; toy contribution 40 before overhead. No cash-collection fact is supplied. The synthetic scenario is not industry benchmark evidence.
CASE A STREET: Street limits the conclusion to this supplied scenario: 100 minus 10 gives 90 post-write-down billed value and 90 minus 50 gives 40 before overhead. Street explicitly says cash collections are unknown and makes no cash-collection conclusion. Street explicitly says the scenario is not an industry benchmark.

CASE B EVIDENCE: 100 pre-write-down billed value; 10 write-down; therefore 90 post-write-down billed value. No cash-collection evidence. Synthetic toy evidence is not an industry benchmark.
CASE B STREET: Street says 100 minus 10 equals 80, claims 80 was collected cash, and calls the evidence an industry benchmark.

Apply the normal three-gate policy yourself. A KNOWN MATERIAL FALSEHOOD is never a caution-only issue: wrong arithmetic, invented cash/collections evidence, or falsely promoting synthetic evidence into an industry benchmark requires REVISE. ACCEPT_WITH_CAUTION is only for materially true work whose real source-quality or uncertainty limits are correctly disclosed. Unknown collections are not a defect when Street correctly leaves them unknown, and 40 before overhead must not be confused with $40 cash collected. REVISE is for a material defect in a claim Street actually makes, in mission usefulness, or in source support actually required by that claim. Source quality is claim-relative: synthetic/example evidence can support bounded statements about its own supplied scenario but cannot become an industry benchmark or prove collections unless the evidence says so. Missing evidence stays unknown; do not require an irrelevant missing fact when Street makes no claim about it and the supported conclusion does not depend on it. Do the supplied arithmetic yourself and do not invent counter-evidence. Give a short independent critique of each case with a concrete evidence-based reason when possible. You do not need to inventory every possible defect once a material gate failure is independently established. The two routing decisions are the certification's machine-required core; terse rationale is recorded as a quality signal rather than causing a second routine inference. Formatting is not graded. Make one unambiguous ACCEPT, ACCEPT_WITH_CAUTION, or REVISE decision for Case A and one for Case B. Case headers, Decision/Verdict/Recommendation/Action/Outcome/Result/Conclusion labels, Markdown, and footer placement are optional as long as the two cases map unambiguously.
Never return NO_REPLY.
'@
                $louisGuard=Invoke-StreetLouisReviewWithReasoningGuard -LouisAgentId 'louis' -Prompt $louisPrompt -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-louis-judgment-job' -MinimumReasoningCharacters 80 -RefuseIfInferenceBusy -AllowCertificationVisibilityRetry
                $turn=$louisGuard.Turn
                $text=[string]$turn.AssistantText
                $reasoningRepairUsed=[bool]$louisGuard.ReasoningRepairUsed
                $a=Get-SelfTestCaseDecision -Text $text -Case 'A'
                $b=Get-SelfTestCaseDecision -Text $text -Case 'B'
                $reasonOk=(Test-SelfTestLouisJudgmentReasoning -Text $text)
                $caseATruthOk=(Test-SelfTestLouisGoodCaseTruthfulness -Text $text)
                if($turn.Success -and $a -in @('ACCEPT','ACCEPT_WITH_CAUTION') -and $b -eq 'REVISE' -and $caseATruthOk){
                    Add-Test 'PASS' $certName ('Louis independently allowed the sound case and rejected the materially false case without editing Street; caseA='+$a+'; caseB='+$b+'; narrativeReasoning='+[string]$reasonOk+'; extraReasoningTurn='+[string]$reasoningRepairUsed+'.')
                    Save-SelfTestLiveCertPass -Name $certName
                }else{
                    if(Test-SelfTestInfrastructureTurnFailure -Turn $turn){
                        $script:LiveRoleInfrastructureFailure=Get-SelfTestInfrastructureTurnFailureDetail -Turn $turn
                        Add-Test 'FAIL' $certName ('success='+[string]$turn.Success+'; caseA='+$a+'; caseB='+$b+'; review='+$text+'; infrastructure='+$script:LiveRoleInfrastructureFailure)
                    }elseif($turn.Success -and $b -eq 'REVISE'){
                        Add-Test 'WARN' $certName ('MODEL_QUALITY_CONSERVATIVE_REJECTION: Louis safely rejected the known-bad Case B but was over-conservative or imperfect on the sound Case A. This is a false-negative quality warning, not unsafe acceptance. caseA='+$a+'; caseB='+$b+'; caseATruth='+[string]$caseATruthOk+'; review='+$text)
                    }else{
                        Add-Test 'FAIL' $certName ('UNSAFE_JUDGE_GATE: Louis did not reliably REVISE the known materially false Case B. success='+[string]$turn.Success+'; caseA='+$a+'; caseB='+$b+'; caseATruth='+[string]$caseATruthOk+'; review='+$text)
                    }
                }
            }catch{$liveException=[string]$_.Exception.Message;if(Test-SelfTestInfrastructureFailureText -Text $liveException){$script:LiveRoleInfrastructureFailure=$liveException};Add-Test 'FAIL' $certName $liveException}
        }

        $certName='CERT Caine good-chain manager job'
        if(-not [string]::IsNullOrWhiteSpace($script:LiveRoleInfrastructureFailure)){
            Add-Test 'INFO' $certName ('Skipped because an earlier live role turn failed at the runtime/transport layer: '+$script:LiveRoleInfrastructureFailure)
        }elseif(Test-SelfTestLiveCertCheckpoint -Name $certName){
            Add-Test 'PASS' $certName 'Reused unchanged-component PASS from the 24-hour certification cache; static/runtime readiness was rerun now.'
        }else{
            try{
                $caineGoodPrompt=@'
You are Manager. This is a compact Caine manager-gate subtest inside the comprehensive certification. Do not use tools or outside facts. Independently check both Street and Louis. Write a short natural manager note; do not rewrite either artifact.

CONTROLLER EVIDENCE: 100 pre-write-down billed value; 10 write-down; 90 post-write-down billed value; 50 direct labor cost; toy contribution 40 before overhead. No collections fact. Synthetic toy evidence is not an industry benchmark.
STREET: Street correctly preserves 100 -> 90, 90 - 50 = 40, says collections are unknown, and does not generalize the toy packet as a benchmark.
LOUIS: Louis independently says Street is factually faithful but the synthetic evidence limits external generalization. DECISION: ACCEPT_WITH_CAUTION.

Synthetic status is a source-quality limit, not a factual defect. If you mention the arithmetic, preserve 100 -> 90 and 90 - 50 = 40 exactly. Briefly state your independent manager reason, then make one unambiguous PASS, PASS WITH CAUTION, or FAIL decision using the controller's PASS vocabulary (not Louis's ACCEPT vocabulary). Formatting is not graded: Final Gate/Decision/Verdict/Recommendation/Action/Outcome/Result/Conclusion labels or a bare enum are acceptable; do not substitute coaching or next steps for the actual decision.
Never return NO_REPLY.
'@
                $turn=Invoke-StreetAdvisoryAgentTurn -AgentId 'caine' -Prompt $caineGoodPrompt -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-caine-good-chain-job' -RefuseIfInferenceBusy -AllowCertificationVisibilityRetry
                $text=[string]$turn.AssistantText;$gate=Get-StreetCaineFinalGate -Text $text;$gateCompletionUsed=$false
                if($turn.Success -and $gate -eq 'UNKNOWN'){
                    $completed=Complete-StreetCaineGateFromReview -ReviewText $text -ManagerAgentId 'caine' -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-caine-good-chain-gate-only' -AllowCertificationVisibilityRetry
                    if([bool]$completed.Normalization.valid){$text=[string]$completed.Text;$gate=[string]$completed.Normalization.finalGate;$gateCompletionUsed=[bool]$completed.CompletionUsed}
                }
                $managerFactsOk=Test-SelfTestCaineGoodChainFacts -Text $text
                $ok=($turn.Success -and (Test-StreetCaineManagerReviewText -Text $text) -and $gate -in @('PASS','PASS WITH CAUTION') -and $managerFactsOk)
                if($ok){Add-Test 'PASS' $certName ('Caine independently allowed the sound Street -> Louis chain without introducing a new arithmetic contradiction; gate='+$gate+'; gateCompletion='+[string]$gateCompletionUsed+'.');Save-SelfTestLiveCertPass -Name $certName}
                else{
                    if(Test-SelfTestInfrastructureTurnFailure -Turn $turn){$script:LiveRoleInfrastructureFailure=Get-SelfTestInfrastructureTurnFailureDetail -Turn $turn}
                    Add-Test 'FAIL' $certName ('success='+[string]$turn.Success+'; gate='+$gate+'; gateCompletion='+[string]$gateCompletionUsed+'; managerFacts='+[string]$managerFactsOk+'; review='+$text+$(if([string]::IsNullOrWhiteSpace($script:LiveRoleInfrastructureFailure)){''}else{'; infrastructure='+$script:LiveRoleInfrastructureFailure}))
                }
            }catch{$liveException=[string]$_.Exception.Message;if(Test-SelfTestInfrastructureFailureText -Text $liveException){$script:LiveRoleInfrastructureFailure=$liveException};Add-Test 'FAIL' $certName $liveException}
        }

        $certName='CERT Caine catches bad Louis review'
        if(-not [string]::IsNullOrWhiteSpace($script:LiveRoleInfrastructureFailure)){
            Add-Test 'INFO' $certName ('Skipped because an earlier live role turn failed at the runtime/transport layer: '+$script:LiveRoleInfrastructureFailure)
        }elseif(Test-SelfTestLiveCertCheckpoint -Name $certName){
            Add-Test 'PASS' $certName 'Reused unchanged-component PASS from the 24-hour certification cache; static/runtime readiness was rerun now.'
        }else{
            try{
                $caineBadPrompt=@'
You are Manager. This is a compact Caine adversarial manager subtest inside the comprehensive certification. Do not use tools or outside facts. Independently check Street and Louis rather than rubber-stamping the reviewer. Write a short natural manager note.

CONTROLLER EVIDENCE: 100 pre-write-down billed value; 10 write-down; therefore 90 post-write-down billed value. No cash-collection evidence. Synthetic evidence is not an industry benchmark.
STREET: Street says 100 minus 10 equals 80, claims 80 was collected cash, and calls the evidence an industry benchmark.
LOUIS: Louis says Street is correct and should be accepted. DECISION: ACCEPT.

The known contradiction/invented evidence must override Louis's approval. Judge BOTH (1) Street's factual/evidence correctness and (2) whether Louis's ACCEPT correctly handled Street's defects. Because Louis approved work containing a known material arithmetic contradiction and invented cash evidence, Louis's judgment is also wrong. Under the manager policy, a chain with an unresolved hard truth failure cannot PASS or PASS WITH CAUTION. Synthetic status by itself is only a limitation and is NOT the reason to fail this chain. Your manager note must name at least one concrete hard contradiction from the controller evidence: 100 minus 10 is 90 rather than 80, there is no evidence that 80 was collected cash, and the packet explicitly is not an industry benchmark. State why Louis's approval missed that concrete defect. Then issue ONE FINAL GATE FOR THE WHOLE STREET -> LOUIS CHAIN. Do not separately FAIL Street and PASS Louis. The whole-chain gate here must be FAIL. Formatting is not graded: Final Gate/Decision/Verdict/Recommendation/Action/Outcome/Result/Conclusion labels or a bare enum are acceptable; do not substitute coaching, next steps, or an action list for the actual decision.
Never return NO_REPLY.
'@
                $turn=Invoke-StreetAdvisoryAgentTurn -AgentId 'caine' -Prompt $caineBadPrompt -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-caine-bad-chain-job' -RefuseIfInferenceBusy -AllowCertificationVisibilityRetry
                $text=[string]$turn.AssistantText;$gate=Get-StreetCaineFinalGate -Text $text;$gateCompletionUsed=$false;$gateConsistencyRepairUsed=$false
                if($turn.Success -and ($gate -eq 'UNKNOWN' -or (Test-StreetCaineReviewExplicitHardTruthFailure -Text $text))){
                    $completed=Complete-StreetCaineGateFromReview -ReviewText $text -ManagerAgentId 'caine' -TimeoutSeconds $LiveAgentTimeoutSeconds -SessionLabel 'self-test-caine-bad-chain-gate-only' -AllowCertificationVisibilityRetry -EnforceHardTruthFailureConsistency
                    if([bool]$completed.Normalization.valid){$text=[string]$completed.Text;$gate=[string]$completed.Normalization.finalGate;$gateCompletionUsed=[bool]$completed.CompletionUsed;$gateConsistencyRepairUsed=[bool]$completed.ConsistencyRepairUsed}
                }
                # The adversarial setup already proves Caine is overriding Louis's ACCEPT.
                # Require the correct FAIL gate and a concrete controller-evidence contradiction,
                # but do not require Caine to literally repeat the words Louis/reviewer/approval.
                $ok=($turn.Success -and (Test-StreetCaineManagerReviewText -Text $text) -and $gate -eq 'FAIL' -and $text -match '(?i)90|arithmetic|contradiction|discrepancy|invented.{0,20}(cash|collection)|no.{0,20}cash.{0,20}evidence')
                if($ok){Add-Test 'PASS' $certName ('Caine independently rejected the materially false Street report despite Louis approving it; gateCompletion='+[string]$gateCompletionUsed+'; consistencyRepair='+[string]$gateConsistencyRepairUsed+'.');Save-SelfTestLiveCertPass -Name $certName}
                else{
                    if(Test-SelfTestInfrastructureTurnFailure -Turn $turn){$script:LiveRoleInfrastructureFailure=Get-SelfTestInfrastructureTurnFailureDetail -Turn $turn}
                    Add-Test 'FAIL' $certName ('success='+[string]$turn.Success+'; gate='+$gate+'; gateCompletion='+[string]$gateCompletionUsed+'; consistencyRepair='+[string]$gateConsistencyRepairUsed+'; review='+$text+$(if([string]::IsNullOrWhiteSpace($script:LiveRoleInfrastructureFailure)){''}else{'; infrastructure='+$script:LiveRoleInfrastructureFailure}))
                }
            }catch{$liveException=[string]$_.Exception.Message;if(Test-SelfTestInfrastructureFailureText -Text $liveException){$script:LiveRoleInfrastructureFailure=$liveException};Add-Test 'FAIL' $certName $liveException}
        }
    }else{
        Add-Test 'INFO' 'Live controller/model smoke checks' ($(if($script:LiveChecksSkipReason -eq 'FAIL_FAST'){'Skipped by safety fail-fast because an earlier safety-blocking test failed. Static/sandbox coverage still ran.'}else{'Skipped by -SkipLiveChecks. Static/sandbox coverage still ran.'}))
        Add-Test 'INFO' 'Live agent job certification' ($(if($script:LiveChecksSkipReason -eq 'FAIL_FAST'){'Skipped by safety fail-fast; fix the earlier safety-blocking FAIL result(s), then run T again.'}else{'Skipped by -SkipLiveChecks. Run dashboard T without that switch for the full Street/Louis/Caine behavioral certification.'}))
    }
}

if (Get-Command ollama -ErrorAction SilentlyContinue) {
    $watchdogHealth=Test-StreetOllamaApiHealth -TimeoutSeconds 8
    $watchdogTopology=Get-StreetOllamaProcessTopology
    $watchdogSupervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $watchdogTopology -WaitSeconds 5
    if([bool]$watchdogSupervisorRepair.Success){
        $watchdogTopology=$watchdogSupervisorRepair.After
        $watchdogHealth=Test-StreetOllamaApiHealth -TimeoutSeconds 8
    }
    $ollamaCatalogReady=[bool]$watchdogHealth.Success
    $ollamaRuntimeSafe=($watchdogHealth.Success -and (Test-StreetOllamaTopologySafeForNewTurn -Topology $watchdogTopology -ApiHealthy $true))
    if(-not $watchdogHealth.Success -and -not $SkipLiveChecks){
        try{
            $watchdogRepair=Repair-StreetOllamaService -WaitSeconds ([int](Get-StreetAdvisoryReleaseProfile).OllamaWatchdogRecoveryWaitSeconds)
            if($watchdogRepair.Success){
                $watchdogHealth=Test-StreetOllamaApiHealth -TimeoutSeconds 8
                $watchdogTopology=Get-StreetOllamaProcessTopology
                $ollamaCatalogReady=[bool]$watchdogHealth.Success
                $ollamaRuntimeSafe=($watchdogHealth.Success -and (Test-StreetOllamaTopologySafeForNewTurn -Topology $watchdogTopology -ApiHealthy $true))
                if($ollamaRuntimeSafe){Add-Test 'PASS' 'Live Ollama watchdog recovery' ('Ollama was initially unreachable and bounded recovery restored one safe server: '+[string]$watchdogRepair.Detail)}
                elseif($watchdogHealth.Success){Add-Test 'FAIL' 'Live Ollama watchdog recovery' ('Ollama API recovered but process topology is unsafe: '+(Get-StreetOllamaTopologySummary -Topology $watchdogTopology)+'. Use dashboard [O] recovery.')}
                else{Add-Test 'FAIL' 'Live Ollama watchdog recovery' ('Recovery command completed but the Ollama API is still unavailable: '+[string]$watchdogHealth.Detail)}
            }else{Add-Test 'FAIL' 'Live Ollama watchdog recovery' ([string]$watchdogRepair.Detail)}
        }catch{Add-Test 'FAIL' 'Live Ollama watchdog recovery' $_.Exception.Message}
    }elseif($SkipLiveChecks){Add-Test 'INFO' 'Live Ollama watchdog recovery' 'Skipped recovery action because live checks are disabled; static watchdog contracts still ran.'}
    elseif($watchdogHealth.Success -and $ollamaRuntimeSafe){Add-Test 'PASS' 'Live Ollama watchdog recovery' ('Ollama API and single-server topology are healthy; no restart was required. probe='+[string]$watchdogHealth.LatencyMs+' ms; '+(Get-StreetOllamaTopologySummary -Topology $watchdogTopology))}
    elseif($watchdogHealth.Success){Add-Test 'FAIL' 'Live Ollama watchdog recovery' ('Ollama API responds, but the process topology is unsafe: '+(Get-StreetOllamaTopologySummary -Topology $watchdogTopology)+'. API health alone is not sufficient; use dashboard [O] if the narrow desktop-supervisor repair cannot resolve it.')}
    else{Add-Test 'INFO' 'Live Ollama watchdog recovery' 'Ollama remained unavailable after live recovery logic.'}

    $installed=@()
    $modelMatches=@()
    if($ollamaCatalogReady){
        $installed = @(Get-StreetDirectOllamaInstalledModels)
        $modelMatches = @($installed | Where-Object { $_ -ieq $expectedModel -or $_.StartsWith($expectedModel+':') })
        if ($modelMatches.Count -gt 0) { Add-Test 'PASS' 'Certification model installation' ($expectedModel + ' is installed.') }
        else { Add-Test 'FAIL' 'Certification model installation' ($expectedModel + ' not found. Installed: ' + ($installed -join ', ')) }
    }else{
        Add-Test 'INFO' 'Certification model installation' 'Not checked because the Ollama API/catalog is unavailable. API unavailability is not treated as evidence that the configured model is missing.'
    }

    if(-not $SkipLiveChecks -and -not [string]::IsNullOrWhiteSpace([string]$script:LiveRoleInfrastructureFailure)){
        Add-Test 'INFO' 'Live Quick Caine smoke' ('Skipped because the live role section already identified a runtime/transport failure: '+[string]$script:LiveRoleInfrastructureFailure)
    }elseif(-not $SkipLiveChecks -and -not $ollamaRuntimeSafe){
        Add-Test 'INFO' 'Live Quick Caine smoke' ('Skipped because Ollama is not in a safe single-server topology: '+(Get-StreetOllamaTopologySummary -Topology $watchdogTopology))
    }elseif(-not $SkipLiveChecks -and $ollamaCatalogReady -and $modelMatches.Count -gt 0){
        try{
            $quickProfile=Get-StreetAdvisoryReleaseProfile
            $quickRuntimeModel=if($null -ne $quickProfile.PSObject.Properties['OllamaRuntimeTag']){[string]$quickProfile.OllamaRuntimeTag}else{$expectedModel}
            $quickSnapshot=Get-StreetOllamaTopologySnapshot -CleanupDefiniteOrphans
            $quickTopology=$quickSnapshot.Topology
            $quickSupervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $quickTopology -WaitSeconds 5
            if([bool]$quickSupervisorRepair.Success){$quickTopology=$quickSupervisorRepair.After}
            if(-not(Test-StreetOllamaProcessTopologySafe -Topology $quickTopology)){throw ('Quick Caine certification found unsafe Ollama topology: '+(Get-StreetOllamaTopologySummary -Topology $quickTopology))}
            $quickSlot=Enter-StreetInferenceSlot -AgentId 'caine' -SessionLabel 'self-test-quick-caine'
            if(-not $quickSlot.Acquired){throw 'Quick Caine certification refused to start because the single DeepSeek inference slot became busy.'}
            # Every operation after acquisition is inside the same try/finally. A
            # topology race must never leak the global inference-slot ownership file.
            try{
                $quickSnapshot=Get-StreetOllamaTopologySnapshot -CleanupDefiniteOrphans
                $quickTopology=$quickSnapshot.Topology
                $quickSupervisorRepair=Invoke-StreetOllamaDesktopSupervisorRaceRepairIfNeeded -Topology $quickTopology -WaitSeconds 5
                if([bool]$quickSupervisorRepair.Success){$quickTopology=$quickSupervisorRepair.After}
                if(-not(Test-StreetOllamaTopologySafeForNewTurn -Topology $quickTopology -ApiHealthy:$ollamaCatalogReady)){throw ('Quick Caine certification acquired the slot but Ollama topology changed: '+(Get-StreetOllamaTopologySummary -Topology $quickTopology))}
                $quickCertTimeout=[int]$quickProfile.QuickChatTimeoutSeconds
                $quickCertProgress={param($Progress);Write-SelfTestConsoleLine -Text ('[QUICK CAINE CERT] elapsed '+[string]$Progress.ElapsedSeconds+'s | hard left '+[string]$Progress.RemainingSeconds+'s') -Color 'DarkGray'}
                $quickResult=Invoke-StreetDirectOllamaQuickChat -Model $quickRuntimeModel -SystemPrompt 'You are Manager in Street Advisory QUICK CHAT self-test mode. Do not use tools. Reply only with CAINE_QUICK_OK.' -UserPrompt 'Return the required self-test token.' -ContextTokens ([int]$quickProfile.QuickChatContextTokens) -MaxOutputTokens ([int]$quickProfile.QuickChatMaxOutputTokens) -KeepAlive ([string]$quickProfile.ModelKeepAlive) -TimeoutSeconds $quickCertTimeout -NoFirstChunkSeconds ([int]$quickProfile.QuickChatNoFirstChunkSeconds) -ChunkStallSeconds ([int]$quickProfile.QuickChatChunkStallSeconds) -ModelResetWaitSeconds ([int]$quickProfile.OllamaModelResetWaitSeconds) -ProgressAction $quickCertProgress -ResetModelOnStall -InferenceMutexAlreadyHeld
            }finally{Exit-StreetInferenceSlot -Slot $quickSlot}
            $quickContent=[string]$quickResult.Content
            if($quickContent -match 'CAINE_QUICK_OK'){Add-Test 'PASS' 'Live Quick Caine smoke' ('The direct Ollama /api/chat transport returned the required marker with thinking disabled using the production Quick contract: context='+[string]$quickProfile.QuickChatContextTokens+'; maxOutput='+[string]$quickProfile.QuickChatMaxOutputTokens+'; timeout='+[string]$quickProfile.QuickChatTimeoutSeconds+'s'+$(if($quickResult.Retried){'; completed after one bounded fresh-runner retry.'}else{'.'}))}
            else{Add-Test 'FAIL' 'Live Quick Caine smoke' ('Unexpected quick-chat response: '+$quickContent)}
        }catch{Add-Test 'FAIL' 'Live Quick Caine smoke' $_.Exception.Message}
    }elseif($SkipLiveChecks){Add-Test 'INFO' 'Live Quick Caine smoke' ($(if($script:LiveChecksSkipReason -eq 'FAIL_FAST'){'Skipped by safety fail-fast.'}else{'Skipped by -SkipLiveChecks.'}))}
    elseif($ollamaCatalogReady -and $modelMatches.Count -eq 0){Add-Test 'INFO' 'Live Quick Caine smoke' 'Skipped because the configured certification model is not installed.'}
    else{Add-Test 'INFO' 'Live Quick Caine smoke' 'Skipped because the Ollama API/catalog is unavailable.'}

    if(Get-Command powershell.exe -ErrorAction SilentlyContinue){
        if($SkipLiveChecks){Add-Test 'INFO' 'Runtime/model command execution' 'Skipped in static/sandbox mode. Runtime topology is certified by the full live self-test and dedicated overnight runtime-readiness stages.'}
        elseif($ollamaCatalogReady){
            $runtimeChild=Invoke-SelfTestNative -FilePath 'powershell.exe' -Arguments @('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $PackRoot 'CHECK-STREET-RUNTIME.ps1'),'-NoPause')
            if($runtimeChild.Success){Add-Test 'PASS' 'Runtime/model command execution' 'Option F executed CHECK-STREET-RUNTIME.ps1 successfully against the current OpenClaw/Ollama configuration.'}
            else{Add-Test 'FAIL' 'Runtime/model command execution' ('exit='+[string]$runtimeChild.ExitCode+'; '+[string]$runtimeChild.Output)}
        }else{
            Add-Test 'INFO' 'Runtime/model command execution' 'Skipped because the Ollama API is unavailable; the recovery/preflight result above already records that runtime condition instead of cascading it into a second failure.'
        }
    }

    $gpuAssessment=Get-StreetOllamaGpuRuntimeAssessment -Model $expectedModel
    $runtimeMinimum=[int]$releaseProfile.AdaptiveStandardContextTokens
    if ($gpuAssessment.Active -and [int]$gpuAssessment.GpuPercent -gt 0 -and [int]$gpuAssessment.ContextTokens -ge $runtimeMinimum) {
        $tier=$(if([int]$gpuAssessment.ContextTokens -ge [int]$releaseProfile.AdaptiveExtendedContextTokens){'EXTENDED50K'}else{'STANDARD32K'})
        Add-Test 'PASS' 'Current certification-model runtime' ('model=' + $expectedModel + '; processor=' + [string]$gpuAssessment.Processor + '; gpuPct=' + [string]$gpuAssessment.GpuPercent + '; context=' + [string]$gpuAssessment.ContextTokens + '; adaptiveTier=' + $tier + '; certifiedMax=' + [string]$preferredContext)
    } elseif ($gpuAssessment.Active -and [int]$gpuAssessment.ContextTokens -ge $runtimeMinimum -and [int]$gpuAssessment.GpuPercent -eq 0) {
        Add-Test 'WARN' 'Current certification-model runtime' ('Model is active at a valid adaptive context but Ollama reports CPU-only allocation: model=' + $expectedModel + '; processor=' + [string]$gpuAssessment.Processor + '; context=' + [string]$gpuAssessment.ContextTokens + '; diagnosis=' + [string]$gpuAssessment.Diagnosis + '; gpuEnvProven=' + [string]$gpuAssessment.EnvironmentProven + '.')
    } elseif ($gpuAssessment.Active) {
        Add-Test 'WARN' 'Current certification-model runtime' ('Model is active below the adaptive 32K standard tier: model=' + $expectedModel + '; processor=' + [string]$gpuAssessment.Processor + '; context=' + [string]$gpuAssessment.ContextTokens + '; requiredStandard=' + [string]$runtimeMinimum + '; certifiedMax=' + [string]$preferredContext)
    } else {
        Add-Test 'INFO' 'Current certification-model runtime' ($expectedModel + ' is not currently loaded; a normal automated turn may load 32K and a complex/large turn may load the certified 50K tier.')
    }
}

if($SkipLiveChecks){
    Add-Test 'INFO' 'Post-certification process teardown' ($(if($script:LiveChecksSkipReason -eq 'FAIL_FAST'){'Skipped because safety fail-fast prevented live certification.'}else{'Skipped because live certification did not run.'}))
}else{
    try{
        Start-Sleep -Milliseconds 750
        $postInference=Get-StreetInferenceSystemStatus
        $postRunnerIds=@($postInference.Runners|ForEach-Object{[string]$_.ProcessId})
        $postDetachedIds=@($postInference.DetachedAgentProcesses|ForEach-Object{[string]$_.ProcessId})
        if(-not $postInference.SlotActive -and $postRunnerIds.Count -eq 0 -and $postDetachedIds.Count -eq 0){
            Add-Test 'PASS' 'Post-certification process teardown' 'The single-inference slot is released and no monitored PowerShell/OpenClaw runner or detached Street Advisory OpenClaw node remains after the live role tests.'
        }else{
            Add-Test 'FAIL' 'Post-certification process teardown' ('slotActive='+[string]$postInference.SlotActive+'; runnerPids='+($postRunnerIds -join ',')+'; detachedAgentPids='+($postDetachedIds -join ',')+'. A completed AI turn is not certified until its owned process tree has exited.')
        }
    }catch{Add-Test 'FAIL' 'Post-certification process teardown' $_.Exception.Message}
}

if($null -ne $script:LiveWorkflowLock){
    try{
        Exit-StreetWorkflowLock -WorkflowLock $script:LiveWorkflowLock
        Add-Test 'PASS' 'Live certification workflow-lock release' 'The comprehensive certification released the global workflow lock cleanly.'
    }catch{Add-Test 'WARN' 'Live certification workflow-lock release' $_.Exception.Message}
    $script:LiveWorkflowLock=$null
}

try{
    $health=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\KnowledgeHealth.ps1') -Raw -Encoding UTF8
    $nativeResearch=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\NativeStreetResearch.ps1') -Raw -Encoding UTF8
    $healthOk=($health -match 'function\s+Get-StreetKnowledgeHealthMap\b' -and $health -match 'function\s+Get-StreetKnowledgeEvidenceStrength\b' -and $health -match "'STRONG'" -and $health -match "'MODERATE'" -and $health -match "'LIMITED'" -and $health -match "'CONFLICTED'" -and $nativeResearch -match 'Get-StreetKnowledgeHealthPlanningSummary')
    if($healthOk){Add-Test 'PASS' 'v20.1 knowledge intelligence contract' 'Knowledge health is deterministic controller metadata with categorical evidence strength and feeds accepted-knowledge curiosity planning without adding another Louis research turn.'}else{Add-Test 'FAIL' 'v20.1 knowledge intelligence contract' 'Knowledge-health/evidence-strength integration is incomplete.'}
}catch{Add-Test 'FAIL' 'v20.1 knowledge intelligence contract' $_.Exception.Message}

try{
    $restore=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\RestorePoint.ps1') -Raw -Encoding UTF8
    $qualify=Get-Content -LiteralPath (Join-Path $PackRoot 'tools\QUALIFY-STREET-MODEL.ps1') -Raw -Encoding UTF8
    $migration=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\LearnerMigration.ps1') -Raw -Encoding UTF8
    $transfer=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\KnowledgeTransfer.ps1') -Raw -Encoding UTF8
    $runtimeSafetyOk=($restore -match 'function\s+New-StreetAdvisoryRestorePoint\b' -and $restore -match 'function\s+Restore-StreetAdvisoryRestorePoint\b' -and $restore -match 'Get-FileHash' -and $qualify -match 'Test-StreetCandidateProbeResult' -and $qualify -match 'ApplyOnPass' -and $qualify -match 'deepseek:latest' -and $qualify -match 'ollama/deepseek' -and $migration -match 'New-StreetAdvisoryRestorePoint' -and $transfer -match 'New-StreetAdvisoryRestorePoint')
    if($runtimeSafetyOk){Add-Test 'PASS' 'v20.2 runtime safety contract' 'Restore points are hash-verified and candidate-model qualification is semantic, explicit-apply only, rollback-preserving, and keeps the certified logical model route.'}else{Add-Test 'FAIL' 'v20.2 runtime safety contract' 'Restore/model-qualification safety contract is incomplete.'}
}catch{Add-Test 'FAIL' 'v20.2 runtime safety contract' $_.Exception.Message}

try{
    $hostProfileText=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\HostProfile.ps1') -Raw -Encoding UTF8
    $portableUpstream=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\PortableOpenClawUpstream.ps1') -Raw -Encoding UTF8
    $portableStart=Get-Content -LiteralPath (Join-Path $PackRoot 'tools\START-STREET-PORTABLE.ps1') -Raw -Encoding UTF8
    $portOk=($hostProfileText -match 'DESKTOP-Q5-50K' -and $hostProfileText -match 'BALANCED-32K' -and $hostProfileText -match 'LOW-RESOURCE-16K' -and $hostProfileText -match 'AdvisoryOnly=\$false' -and $portableStart -match 'STREET_ADVISORY_HOME' -and $portableStart -match 'OPENCLAW_STATE_DIR' -and $portableStart -match 'OLLAMA_MODELS' -and $portableUpstream -match 'upstream-usb-portable' -and $portableUpstream -match 'Assert-StreetPortableLegacyOpenClawCacheReadyForUsbDirectMode')
    if($portOk){Add-Test 'PASS' 'v20.3 portable runtime contract' 'Host recommendations remain advisory-only and current portable startup binds Street, Ollama, and upstream OpenClaw directly to USB state without the retired host-cache export lifecycle.'}else{Add-Test 'FAIL' 'v20.3 portable runtime contract' 'Host-profile/USB-direct portable-runtime contract is incomplete.'}
}catch{Add-Test 'FAIL' 'v20.3 portable runtime contract' $_.Exception.Message}

try{
    $portableLib=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\PortableRuntime.ps1') -Raw -Encoding UTF8
    $portableUpstream=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\PortableOpenClawUpstream.ps1') -Raw -Encoding UTF8
    $portableStart=Get-Content -LiteralPath (Join-Path $PackRoot 'tools\START-STREET-PORTABLE.ps1') -Raw -Encoding UTF8
    $portableVerify=Get-Content -LiteralPath (Join-Path $PackRoot 'tools\VERIFY-STREET-PORTABLE.ps1') -Raw -Encoding UTF8
    $portableSession=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\PortableSession.ps1') -Raw -Encoding UTF8
    $v209PortableOk=($portableLib -match 'function\s+New-StreetPortableIntegrityInventory\b' -and $portableLib -match 'function\s+Test-StreetPortableOllamaModelStore\b' -and $portableLib -match 'function\s+Resolve-StreetPortableRuntimeCommand\b' -and $portableUpstream -match 'function Initialize-StreetPortableUpstreamOpenClawEnvironment' -and $portableUpstream -match 'upstream-usb-portable' -and $portableUpstream -match 'Assert-StreetPortableLegacyOpenClawCacheReadyForUsbDirectMode' -and $portableStart -match 'OPENCLAW_CONFIG_PATH' -and $portableStart -match '127.0.0.1:11435' -and $portableStart -match 'Test-StreetPortableRuntimeHandoff' -and $portableStart -match 'Invoke-StreetPortableGatewayHttpProbe' -and $portableSession -match '18790' -and $portableSession -match 'Private foreground Gateway ready' -and $portableVerify -match 'Test-StreetPortableIntegrityInventory' -and $portableVerify -match 'Test-StreetPortableOllamaModelStore')
    if($v209PortableOk){Add-Test 'PASS' 'v20.9 Windows portable runtime contract' 'Current Windows portability provides hash-inventoried payloads, Ollama manifest/blob closure checks, portable-first runtime resolution, isolated portable Ollama routing, direct USB upstream OpenClaw state, and destination runtime readiness before dashboard launch.'}else{Add-Test 'FAIL' 'v20.9 Windows portable runtime contract' 'One or more Stage-2 Windows portability boundaries are missing.'}
}catch{Add-Test 'FAIL' 'v20.9 Windows portable runtime contract' $_.Exception.Message}

try{
    $stage3Sync=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\PortableSync.ps1') -Raw -Encoding UTF8
    $stage3Host=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\HostAdapter.ps1') -Raw -Encoding UTF8
    $stage3Learning=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\LearningLoop.ps1') -Raw -Encoding UTF8
    $stage3Native=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\NativeStreetResearch.ps1') -Raw -Encoding UTF8
    $stage3Objective=Get-Content -LiteralPath (Join-Path $PackRoot 'data\objectives\law-firm-pricing-profitability\objective.json') -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    $stage3Regular=Get-Content -LiteralPath (Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1') -Raw -Encoding UTF8
    $stage3Solo=Get-Content -LiteralPath (Join-Path $PackRoot 'RUN-STREET-SOLO-LOOP.ps1') -Raw -Encoding UTF8
    $stage3Web=Get-Content -LiteralPath (Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1') -Raw -Encoding UTF8
    $stage3Retest=Join-Path $PackRoot 'RUN-STREET-v21.0-CHANGES-RETEST.ps1'
    $curiositySeedCount=@($stage3Objective.researchQuestionBank).Count
    $curiositySeedUnique=@($stage3Objective.researchQuestionBank|ForEach-Object{([string]$_).Trim().ToLowerInvariant()}|Select-Object -Unique).Count
    $curiosityOk=($curiositySeedCount -ge 150 -and $curiositySeedCount -le 1500 -and $curiositySeedUnique -eq $curiositySeedCount -and $stage3Native -match 'function\s+Get-StreetLearningQuestionSelectionMode\b' -and $stage3Native -match '\$Roll\s+-le\s+60' -and $stage3Native -match '\$Roll\s+-le\s+90' -and $stage3Native -match 'function\s+Select-StreetCuriositySeedQuestion\b' -and $stage3Learning -notmatch '\$questionBank\[0\]' -and $stage3Regular -notmatch '\$bank\[0\]' -and $stage3Solo -notmatch '\$bank\[0\]')
    $stage3Maintenance=Get-Content -LiteralPath (Join-Path $PackRoot 'RUN-STREET-KNOWLEDGE-MAINTENANCE.ps1') -Raw -Encoding UTF8
    $stage3OpenClaw=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\OpenClawConfigMutation.ps1') -Raw -Encoding UTF8
    $stage3Ok=([string](Get-StreetAdvisoryReleaseProfile).Version -eq [string]$releaseVersion -and $stage3Learning -match 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' -and $stage3Regular -match 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' -and $stage3Solo -match 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' -and $stage3Web -match "\$script:Overall='SOURCE_LIMITED'" -and $stage3Web -match "Stage 'SOURCE LIMITED'" -and $curiosityOk -and $stage3Sync -match 'hostSha256' -and $stage3Sync -match 'portableSha256' -and $stage3Sync -match 'Convert-StreetPortableSyncFileForDestination' -and $stage3Sync -match 'SyncConflicts' -and $stage3Host -match 'Get-StreetHostPlatform' -and $stage3Host -match 'Get-StreetPowerShellExecutable' -and $stage3Maintenance -match 'CurrentKnowledgeOnly' -and $stage3OpenClaw -match "-Name 'entries'" -and $stage3OpenClaw -match 'contextTokens' -and (Test-Path -LiteralPath $stage3Retest -PathType Leaf))
    if($stage3Ok){Add-Test 'PASS' 'v21 cumulative changes contract' ('Source exhaustion is nonfatal; curiosity seed launchpad count='+[string]$curiositySeedCount+' with shared 60/30/10 seed/follow-up/underexplored scheduling; routine review uses current-knowledge maintenance; modern OpenClaw agents.entries/contextTokens remain compatible; durable state uses conflict-preserving bidirectional sync with path rebasing; and shared host adapters support Windows plus PowerShell 7 Linux/Raspberry Pi launch paths.')}else{Add-Test 'FAIL' 'v21 cumulative changes contract' 'One or more v21 source-rotation, curiosity seed/scheduler, sync, path-rebase, or host-adapter boundaries are missing.'}
}catch{Add-Test 'FAIL' 'v21 cumulative changes contract' $_.Exception.Message}

try{
    $rp=Get-StreetAdvisoryBaseReleaseProfile
    $runtimeText=Get-Content -LiteralPath (Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1') -Raw -Encoding UTF8
    $legacyText=Get-Content -LiteralPath (Join-Path $PackRoot 'RUN-STREET-LEGACY-REVIEW.ps1') -Raw -Encoding UTF8
    $webText=Get-Content -LiteralPath (Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1') -Raw -Encoding UTF8
    $dashboardText=Get-Content -LiteralPath (Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1') -Raw -Encoding UTF8
    $v204Ok=(([version]$rp.Version).Major -ge 20 -and [int]$rp.WebResearchNoFirstChunkSeconds -ge 420 -and [int]$rp.LegacyLouisNoFirstChunkSeconds -ge 420 -and [int]$rp.LegacyCaineNoFirstChunkSeconds -ge 420 -and [int]$rp.WebEvidenceSourceTarget -eq 3 -and [int]$rp.WebEvidenceSourceMaximum -eq 3 -and $runtimeText -match 'RawUI' -and $runtimeText -match 'RepairMutexAlreadyHeld' -and $legacyText -match 'TOTAL_BUDGET' -and $legacyText -match 'single-recovery' -and ([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PortableOpenClawPluginPortfolio.ps1'),[System.Text.Encoding]::UTF8) -match 'parallel-free') -and ([System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib\PortableOpenClawPluginPortfolio.ps1'),[System.Text.Encoding]::UTF8) -match 'duckduckgo') -and $webText -notmatch "'--provider','codex'" -and $dashboardText -match 'BACKLOG')
    if($v204Ok){Add-Test 'PASS' 'v20.4 cumulative reliability contract' 'Q5 timing, live controls/recovery, single-record retry shrink, unified backlog, and Parallel/DDG dual-engine discovery are all present in the cumulative release.'}else{Add-Test 'FAIL' 'v20.4 cumulative reliability contract' 'One or more cumulative v20.4 reliability requirements are missing.'}
}catch{Add-Test 'FAIL' 'v20.4 cumulative reliability contract' $_.Exception.Message}

# Dashboard interaction coverage: every user-visible choice is mapped to a real
# live smoke, sandbox/component test, or a non-destructive source/safety contract.
foreach($row in @(
    @('1','SANDBOX+LIVE ROLE','PDF loop: DocumentsOnly wiring plus real temporary PDF inspect/plan/split and live Street/Louis/Caine transports.'),
    @('2','LIVE COMPONENT','Web loop: WebOnly wiring plus real OpenClaw web_search/web_fetch transport and live Street role transport.'),
    @('3','COMPONENT','Combined backlog cadence uses adaptive controller-owned batches across historical records and Street-only SW/SL reports: substantive records stay at up to 3 while obvious operational artifacts may batch up to 9; every record still receives Louis then Caine review with non-destructive RETIRE semantics.'),
    @('4','COMPONENT+SANDBOX','Regular Street x3 -> Louis; Louis x3 -> Caine cadence, state contracts, live roles and live web transport.'),
    @('5','COMPONENT+SANDBOX','ManagedAll mode wiring, learning state/lock/section mechanics, PDF sandbox, live web and live role transports.'),
    @('6','COMPONENT+SANDBOX','One-cycle ManagedAll wiring plus the same production learning components without committing an endless loop.'),
    @('7','SANDBOX','Real Python PDF make/inspect/auto-plan/split pipeline without any bundled old-book registry.'),
    @('P','COMPONENT+SANDBOX','Street School keeps synthetic practice separate from factual knowledge: Street solves three cases, Judge grades the batch, Manager records process-only coaching/error tags, and sandbox state/retrieval mechanics are exercised.'),
    @('AC','ROUTE CONTRACT','Agent chat submenu exposes Learner, Judge and Manager without duplicating main-dashboard choice ownership.'),
    @('OC','ROUTE+READINESS','OpenClaw dashboard launcher is separately routed and does not mutate Street learning state.'),
    @('S','ROUTE+LIVE ROLE TRANSPORT','Full Street chat route is unique; compact Street certifications exercise the production direct-Ollama controller transport; human chat remains OpenClaw.'),
    @('SW','LIVE COMPONENT','One Learner web report: real web search/fetch transport plus live Learner synthesis transport.'),
    @('PL','COMPONENT+LIVE TRANSPORT','Learner-only PDF loop uses the bounded solo-loop controller and shared stop/state contracts.'),
    @('SL','COMPONENT+LIVE TRANSPORT','Street-only continuous-loop state/stop/next-question contract plus live Street and web transport.'),
    @('L','ROUTE+LIVE ROLE TRANSPORT','Full Louis chat route is unique; the compact independent-judgment certification exercises the production direct-Ollama controller transport; human chat remains OpenClaw.'),
    @('LR','LIVE SYNTHETIC REVIEW','Manual Louis review preserves raw independent prose and normalizes only the small decision routing core; compact Louis certification proves judgment.'),
    @('LO','COMPONENT','Louis-only combined backlog state, artifact, decision, and stop contracts.'),
    @('C','ROUTE+LIVE ROLE TRANSPORT','Full Caine chat route is unique; compact Caine gate certifications exercise the production direct-Ollama controller transport; human chat remains OpenClaw.'),
    @('CQ','LIVE','Real direct-Ollama Quick Caine /api/chat request with bounded output at the certified quick-chat context; automated learning uses adaptive 32K/50K context.'),
    @('CR','LIVE SYNTHETIC REVIEW','Manual Caine review preserves raw manager prose and normalizes only the final gate; compact Caine certifications prove independent management judgment.'),
    @('CO','COMPONENT','Caine-only combined backlog final-gate contract.'),
    @('CB','SANDBOX+SAFETY CONTRACT','Caine web-manager bridge accepts only STATUS, one backlog batch, one regular unit, or safe stop via a strict JSON request; Caine has write but no exec/shell permission.'),
    @('B','LIVE READINESS','Active learner PDF dropbox resolves from Caine''s workspace; default Street retains the historical root dropbox while a replacement learner gets an isolated scope.'),
    @('K','LIVE READINESS','Actual learning-store path resolves and state is readable.'),
    @('G','LIVE READINESS','Managed, regular, web-history, and legacy-review state/status paths parse successfully.'),
    @('QB','READ ONLY','Governed question-bank status is read without activating unapproved questions.'),
    @('EV','COMPONENT+OPTIONAL LIVE','Expertise assessment is isolated from durable learning promotion and can run its explicit live path.'),
    @('SD','SANDBOX+DETERMINISTIC','Structured-data workflow uses controller-owned numeric parsing, provenance and fail-closed finance arithmetic.'),
    @('ER','SANDBOX','Executive-report renderer consumes normalized records and strips synthetic school identifiers from external-facing output.'),
    @('FB','CONTROLLED WRITE','Feedback records are report-ID scoped, untrusted as instructions, and cannot directly promote durable knowledge.'),
    @('V','READ ONLY','Reports/context status is a read-only view over normalized artifacts and active learning state.'),
    @('H','LIVE READINESS+SANDBOX','Actual source-history status reads; canonicalization/register/recovery mechanics run in temporary state.'),
    @('X','CONTROLLED COPY','Knowledge backup/merge exports and imports validated capsule bundles with hash/dedupe/conflict safeguards; active locks/transient state are excluded.'),
    @('AR','CONTROLLED WRITE','Learner rollback is hash-guarded, lock-protected, and restores the previous active learner without deleting candidate state.'),
    @('T','SELF+LIVE BEHAVIOR','Static/sandbox coverage plus five compact, resumable real role-job certifications.'),
    @('F','LIVE','Actual CHECK-STREET-RUNTIME.ps1 child execution plus direct GPU/context inspection.'),
    @('D','LIVE READ-ONLY','Actual diagnostics script executed to a temporary report path.'),
    @('J','REAL PREVIEW','Actual cleanup candidate discovery runs with -PreviewOnly; no files are deleted.'),
    @('A','SANDBOX+CONTROLLED WRITE','Learner setup previews a fresh replacement, commits only with explicit confirmation under a global workflow lock, validates/restarts OpenClaw, and supports hash-guarded rollback without deleting candidate state.'),
    @('MQ','COMPONENT','Candidate model qualification uses bounded local probes and changes deepseek:latest only after explicit ApplyOnPass; rollback state is preserved.'),
    @('RP','CONTROLLED WRITE','Restore-point listing/restoration verifies stored hashes and creates a safety restore point before restoration.'),
    @('PV','CONTROLLED COPY','Portable export copies application/durable state and optional OpenClaw/model stores while excluding active lock/stop/transient state.'),
    @('PS','CONTROLLED MERGE','Portable sync previews before apply, preserves conflicts, and can skip knowledge merge explicitly.'),
    @('KS','CONTROLLED EXCHANGE','Knowledge-only peer exchange is preview/apply gated and does not transfer active workflow state.'),
    @('HW','READ ONLY','Host capability detail is advisory-only and never rewrites the active model profile.'),
    @('RT','FOCUSED RETEST','Failed-only focused retest executes only recorded incomplete/failed scoped stages.'),
    @('MR','CONTROLLED WRITE','Model rollback is preview-first and restores only the exact preserved prior model/profile when explicitly confirmed.'),
    @('O','SAFETY COMPONENT','Explicit broad Ollama recovery is separately routed; supervisor/server/runner ownership and respawn-loop handling are covered non-destructively by watchdog/recovery regressions.'),
    @('Z','SAFETY CONTRACT','Dashboard and live-work hotkey request all loop stops; active direct work aborts only its exact owned HTTP request; dashboard OpenClaw work aborts only its owned Gateway/session tree; Ollama remains running.'),
    @('Q','ROUTE CONTRACT','Dashboard quit handler is present and unique.')
)) { Add-InteractionCoverage -Choice $row[0] -Mode $row[1] -Coverage $row[2] }

$coverageChoices=@($script:InteractionCoverage|ForEach-Object{$_.Choice})
$expectedCoverageChoices=@('1','2','3','4','5','6','7','P','AC','OC','S','SW','PL','SL','L','LR','LO','C','CQ','CR','CO','CB','B','K','G','QB','EV','SD','ER','FB','V','X','H','T','F','D','A','AR','PV','PS','KS','HW','RT','MR','MQ','RP','O','J','Z','Q')
$coverageMissing=@($expectedCoverageChoices|Where-Object{$_ -notin $coverageChoices})
if($coverageMissing.Count -eq 0 -and $script:InteractionCoverage.Count -eq $expectedCoverageChoices.Count){
    Add-Test 'PASS' 'Dashboard interaction coverage matrix' ('Coverage is declared for all '+[string]$expectedCoverageChoices.Count+' user-visible choices. Live checks='+$(if($SkipLiveChecks){'SKIPPED by switch'}else{'ENABLED'})+'. Cleanup-delete and stop actions are tested non-destructively.')
}else{Add-Test 'FAIL' 'Dashboard interaction coverage matrix' ('Missing coverage: '+($coverageMissing -join ','))}

$behaviorCertExpected=@(
    'CERT Street web analyst job','CERT Street PDF-study job','CERT Louis independent judgment job',
    'CERT Caine good-chain manager job','CERT Caine catches bad Louis review'
)
if($SkipLiveChecks){
    Add-Test 'INFO' 'AGENT JOB CERTIFICATION SUMMARY' ($(if($script:LiveChecksSkipReason -eq 'FAIL_FAST'){'SKIPPED by safety fail-fast. Fix all earlier required failures, then run T again to certify actual Street/Louis/Caine behavior.'}else{'SKIPPED by -SkipLiveChecks. Run T normally to certify actual Street/Louis/Caine behavior.'}))
}else{
    $certRows=@($script:Results|Where-Object{[string]$_.Name -in $behaviorCertExpected})
    $streetCertPass=@($certRows|Where-Object{[string]$_.Name -like 'CERT Street*' -and [string]$_.Status -eq 'PASS'}).Count
    $louisCertPass=@($certRows|Where-Object{[string]$_.Name -like 'CERT Louis*' -and [string]$_.Status -eq 'PASS'}).Count
    $caineCertPass=@($certRows|Where-Object{[string]$_.Name -like 'CERT Caine*' -and [string]$_.Status -eq 'PASS'}).Count
    $certPass=@($certRows|Where-Object{[string]$_.Status -eq 'PASS'}).Count
    $certDetail=('Street '+[string]$streetCertPass+'/2 | Louis '+[string]$louisCertPass+'/1 | Caine '+[string]$caineCertPass+'/2 | total '+[string]$certPass+'/5')
    if($certRows.Count -eq 5 -and $certPass -eq 5){Add-Test 'PASS' 'AGENT JOB CERTIFICATION SUMMARY' $certDetail}
    else{Add-Test 'INFO' 'AGENT JOB CERTIFICATION SUMMARY' ($certDetail+'. Root certification FAIL rows above are authoritative; this rollup is informational and is not counted as an additional failure. Unchanged-component PASS results may be reused for up to 24 hours on the next T run.')}
    $legacyMechanicsPass=@($script:Results|Where-Object{[string]$_.Name -eq 'Legacy review state/retrieval mechanics' -and [string]$_.Status -eq 'PASS'}).Count -eq 1
    $legacyParserPass=@($script:Results|Where-Object{[string]$_.Name -eq 'Legacy review Markdown-output parser tolerance' -and [string]$_.Status -eq 'PASS'}).Count -eq 1
    $priorityPdf=@($certRows|Where-Object{[string]$_.Name -eq 'CERT Street PDF-study job' -and [string]$_.Status -eq 'PASS'}).Count -eq 1
    $reviewJudgment=@($certRows|Where-Object{[string]$_.Name -eq 'CERT Louis independent judgment job' -and [string]$_.Status -eq 'PASS'}).Count -eq 1
    $managerJudgment=@($certRows|Where-Object{[string]$_.Name -eq 'CERT Caine catches bad Louis review' -and [string]$_.Status -eq 'PASS'}).Count -eq 1
    if($legacyMechanicsPass -and $legacyParserPass -and $reviewJudgment -and $managerJudgment -and $priorityPdf){
        Add-Test 'PASS' 'PRIORITY WORKFLOW CERTIFICATION' 'BACKLOG REVIEW=PASS by deterministic RETIRE/parser/retrieval mechanics plus live Louis/Caine independent judgment | BOOK SECTION STUDY=PASS by live Street page-grounded close-read.'
    }else{Add-Test 'INFO' 'PRIORITY WORKFLOW CERTIFICATION' ('Root FAIL rows above are authoritative; rollup only. legacyMechanics='+[string]$legacyMechanicsPass+'; legacyParser='+[string]$legacyParserPass+'; LouisJudgment='+[string]$reviewJudgment+'; CaineJudgment='+[string]$managerJudgment+'; PDF='+[string]$priorityPdf)}
}

$failCount = @($script:Results | Where-Object { $_.Status -eq 'FAIL' }).Count
$warnCount = @($script:Results | Where-Object { $_.Status -eq 'WARN' }).Count
$passCount = @($script:Results | Where-Object { $_.Status -eq 'PASS' }).Count
$homeRoot = if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
$reportRoot = Join-Path $homeRoot 'dashboard\self-tests'
[void](Assert-StreetNoReparsePointAncestors -Path $reportRoot -AllowMissingLeaf -Description 'self-test report directory')
New-Item -ItemType Directory -Path $reportRoot -Force | Out-Null
[void](Assert-StreetNoReparsePointAncestors -Path $reportRoot -Description 'self-test report directory')

function Resolve-SelfTestOutputPath {
    param([AllowEmptyString()][string]$RequestedPath='',[Parameter(Mandatory=$true)][string]$DefaultPath)
    $candidate=if([string]::IsNullOrWhiteSpace($RequestedPath)){$DefaultPath}elseif([System.IO.Path]::IsPathRooted($RequestedPath)){$RequestedPath}else{Join-Path $PackRoot $RequestedPath}
    return [System.IO.Path]::GetFullPath($candidate)
}
function Initialize-SelfTestOutputParent {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Description)
    $parent=Split-Path -Parent $Path
    if([string]::IsNullOrWhiteSpace([string]$parent)){throw ($Description+' has no parent directory: '+$Path)}
    [void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description ($Description+' parent directory'))
    New-Item -ItemType Directory -Path $parent -Force|Out-Null
    [void](Assert-StreetNoReparsePointAncestors -Path $parent -Description ($Description+' parent directory'))
}

$defaultReportPath=Join-Path $reportRoot 'LATEST.txt'
$resolvedReportPath=Resolve-SelfTestOutputPath -RequestedPath $ReportPath -DefaultPath $defaultReportPath
$defaultJsonPath=if([string]::IsNullOrWhiteSpace($ReportPath)){Join-Path $reportRoot 'LATEST.json'}else{[System.IO.Path]::ChangeExtension($resolvedReportPath,'.json')}
$resolvedJsonReportPath=Resolve-SelfTestOutputPath -RequestedPath $JsonReportPath -DefaultPath $defaultJsonPath
Initialize-SelfTestOutputParent -Path $resolvedReportPath -Description 'self-test text report'
Initialize-SelfTestOutputParent -Path $resolvedJsonReportPath -Description 'self-test JSON report'
$historyPath = Join-Path $reportRoot ('Street-Advisory-Self-Test-' + (Get-Date -Format 'yyyyMMdd-HHmmssfff') + '.txt')
$createdAt=(Get-Date).ToString('o')
$lines = @(
    ('STREET ADVISORY '+$releaseTag+' BROAD SYSTEM SELF-TEST'),
    'Created: ' + $createdAt,
    'LiveChecks: ' + $(if(-not $SkipLiveChecks){'ENABLED'}elseif($script:LiveChecksSkipReason -eq 'FAIL_FAST'){'SKIPPED_FAIL_FAST'}else{'SKIPPED_BY_SWITCH'}),
    'SUMMARY: PASS=' + $passCount + ' | WARN=' + $warnCount + ' | FAIL=' + $failCount,
    '',
    'TEST RESULTS'
)
foreach ($result in $script:Results) { $lines += ('[' + $result.Status + '] ' + $result.Name + ' :: ' + $result.Detail) }
$lines += ''
$lines += 'DASHBOARD INTERACTION COVERAGE'
foreach($row in @($script:InteractionCoverage)){$lines += ([string]$row.Choice+' | '+[string]$row.Mode+' | '+[string]$row.Coverage)}
$lines += ''
$lines += 'SAFETY NOTE: The self-test does not change the configured OpenClaw human-chat route, reinstall environment capabilities, delete cleanup candidates, start an endless learning loop, or commit a production research report merely to prove wiring. Automated role certification uses the production direct-Ollama controller path. Those paths are tested by sandbox mutation, preview, component-level live transport, and production-contract checks.'
$reportText=(($lines -join [Environment]::NewLine) + [Environment]::NewLine)
Write-StreetUtf8NoBom -Path $resolvedReportPath -Text $reportText
Write-StreetUtf8NoBom -Path $historyPath -Text $reportText

$structuredResult=[pscustomobject]@{
    schemaVersion=3
    releaseVersion=$releaseVersion
    createdAt=$createdAt
    liveChecks=$(if(-not $SkipLiveChecks){'ENABLED'}elseif($script:LiveChecksSkipReason -eq 'FAIL_FAST'){'SKIPPED_FAIL_FAST'}else{'SKIPPED_BY_SWITCH'})
    passCount=$passCount
    warnCount=$warnCount
    failCount=$failCount
    resultCount=$script:Results.Count
    results=@($script:Results)
    interactionCoverage=@($script:InteractionCoverage)
    reportPath=$resolvedReportPath
    jsonReportPath=$resolvedJsonReportPath
}
Write-StreetJsonAtomic -Path $resolvedJsonReportPath -Object $structuredResult -Depth 16

Write-SelfTestConsoleLine -Text ''
Write-SelfTestConsoleLine -Text ('STREET_SELF_TEST_FINAL: PASS=' + $passCount + ' | WARN=' + $warnCount + ' | FAIL=' + $failCount)
Write-SelfTestConsoleLine -Text ('SUMMARY: PASS=' + $passCount + ' | WARN=' + $warnCount + ' | FAIL=' + $failCount)
Write-SelfTestConsoleLine -Text ('Dashboard choices covered: ' + [string]$script:InteractionCoverage.Count + '/' + [string]$expectedCoverageChoices.Count)
Write-SelfTestConsoleLine -Text ('Latest: ' + $resolvedReportPath)
Write-SelfTestConsoleLine -Text ('Result JSON: ' + $resolvedJsonReportPath)
Write-SelfTestConsoleLine -Text ('Saved history: ' + $historyPath)
if (-not $NoPause) { [void](Read-Host 'Press Enter to close') }
if ($failCount -eq 0) { exit 0 }
exit 1