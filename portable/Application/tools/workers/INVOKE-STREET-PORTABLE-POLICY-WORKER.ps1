param(
    [Parameter(Mandatory=$true)][string]$PackRoot,
    [Parameter(Mandatory=$true)][string]$InputConfigPath,
    [Parameter(Mandatory=$true)][string]$OutputConfigPath,
    [Parameter(Mandatory=$true)][string]$ResultPath,
    [Parameter(Mandatory=$true)][string]$ProgressPath,
    [Parameter(Mandatory=$true)][int]$ValidationTimeoutSeconds
)
$ErrorActionPreference='Stop'
$libRoot=Join-Path $PackRoot 'lib'
. (Join-Path $libRoot 'PortableWorker.ps1')
foreach($library in @('ReleaseProfile.ps1','AtomicFiles.ps1','PathCompat.ps1','HostAdapter.ps1','OpenClawMemory.ps1','OpenClawConfigMutation.ps1','RuntimeTelemetry.ps1','AgentContextProfile.ps1')){. (Join-Path $libRoot $library)}
try{
    $env:OPENCLAW_CONFIG_PATH=$InputConfigPath
    $env:STREET_ADVISORY_PORTABLE_POLICY_REPAIR='1'
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'policy-normalize-start' -Detail 'Normalizing Street-owned OpenClaw policy/model fields in isolated candidate.'
    $policy=Sync-StreetAdvisoryLocalModelEfficiencyPolicy -PackRoot $PackRoot -PortableOffline
    if(-not [bool]$policy.Applied){throw ('Portable runtime policy preparation failed: '+[string]$policy.Detail)}
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'policy-normalize-complete' -Detail ([string]$policy.Detail)
    $preparedObject=Read-StreetOpenClawConfigObject -Path $InputConfigPath
    [void](Assert-StreetOpenClawCompatibilityIdempotent -Config $preparedObject -RemoveInvalidOptionalSelectors)
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'policy-idempotence-complete' -Detail 'Compatibility canonicalization is byte-stable on a second pass.'
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'policy-structural-verify-start' -Detail 'Verifying Street-owned model, timeout, efficiency, and compatibility invariants without invoking the hanging full OpenClaw validator.'
    $release=Get-StreetAdvisoryReleaseProfile
    $modelProfile=Get-StreetAdvisoryActiveModelProfile
    $effectiveContextTokens=[int]$modelProfile.ContextTokens
    if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_HOST_CONTEXT_CAP)){
        $hostContextCap=0
        if(-not[int]::TryParse([string]$env:STREET_ADVISORY_HOST_CONTEXT_CAP,[ref]$hostContextCap) -or $hostContextCap -lt 4096 -or $hostContextCap -gt 50000){throw ('PORTABLE_HOST_CONTEXT_CAP_INVALID: '+[string]$env:STREET_ADVISORY_HOST_CONTEXT_CAP)}
        $effectiveContextTokens=[Math]::Min([int]$modelProfile.ContextTokens,$hostContextCap)
    }
    $managedAgentIds=if(Get-Command Get-StreetAdvisoryRequiredAgentIds -CommandType Function -ErrorAction SilentlyContinue){@(Get-StreetAdvisoryRequiredAgentIds)}else{@('street','louis','caine')}
    # Lower-level schema/candidate validators intentionally accept only 30..300 seconds.
    # Clamp here as a second contract boundary so future adaptive callers cannot recreate
    # the F120 physical quick-cert failure by passing (for example) 360 seconds.
    $boundedValidationTimeoutSeconds=[Math]::Min(300,[Math]::Max(30,$ValidationTimeoutSeconds))
    $capabilities=Get-StreetOpenClawRuntimeCapabilities -TimeoutSeconds $boundedValidationTimeoutSeconds
    $efficiency=Test-StreetConfigAgentEfficiencyPolicy -Config $preparedObject -AgentIds $managedAgentIds
    if(-not[bool]$efficiency.Success){throw ('Portable agent-efficiency policy verification failed: '+(@($efficiency.Errors)-join '; '))}
    $timeouts=Test-StreetConfigRuntimeTimeoutPolicy -Config $preparedObject -ProviderTimeoutSeconds ([int]$release.OpenClawProviderTimeoutSeconds) -AgentTimeoutSeconds ([int]$release.OpenClawDefaultAgentTimeoutSeconds) -StuckSessionWarnMs ([int]$release.OpenClawStuckSessionWarnMs) -StuckSessionAbortMs ([int]$release.OpenClawStuckSessionAbortMs) -SupportsStuckSessionThresholds ([bool]$capabilities.SupportsStuckSessionThresholds)
    if(-not[bool]$timeouts.Success){throw ('Portable runtime timeout-policy verification failed: '+(@($timeouts.Errors)-join '; '))}
    $route=Test-StreetConfigModelRoute -Config $preparedObject -ExpectedProviderModel ([string]$modelProfile.ProviderModel) -AgentIds $managedAgentIds -ExpectedContextTokens $effectiveContextTokens -ExpectedThinkingDefault ([string]$modelProfile.ThinkingDefault) -ExpectedLocalModelLean $true
    if(-not[bool]$route.Success){throw ('Portable active-model route verification failed: '+(@($route.Errors)-join '; '))}
    $structural=Test-StreetOpenClawCandidateConfig -Config $preparedObject -ActiveConfigPath $InputConfigPath -TimeoutSeconds $boundedValidationTimeoutSeconds -DisablePluginsForValidation -DeferRuntimeAcceptanceToGateway
    if(-not[bool]$structural.Success){throw ('Portable structural candidate verification failed: '+[string]$structural.Output)}
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'policy-structural-verify-complete' -Detail 'Street-owned policy invariants passed; gateway /startupz remains the bounded OpenClaw runtime acceptance authority.'
    $prepared=[System.IO.File]::ReadAllText($InputConfigPath,[System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText($OutputConfigPath,$prepared,(New-Object System.Text.UTF8Encoding($false)))
    $result=[pscustomobject]@{Success=$true;Detail=([string]$policy.Detail+' Street-owned portable policy invariants passed; gateway /startupz remains the bounded OpenClaw runtime acceptance authority.')}
    Write-StreetPortableWorkerJson -Path $ResultPath -Object $result -Depth 6
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'policy-complete' -Detail ([string]$result.Detail)
    exit 0
}catch{
    $result=[pscustomobject]@{Success=$false;Detail=$_.Exception.Message}
    try{Write-StreetPortableWorkerJson -Path $ResultPath -Object $result -Depth 6}catch{}
    try{Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'policy-failed' -Detail ([string]$_.Exception.Message)}catch{}
    exit 3
}
