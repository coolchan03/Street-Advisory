[CmdletBinding()]
param(
    [switch]$CertificationMode,
    [switch]$FocusedGatewayStreetCertification
)
if($FocusedGatewayStreetCertification){$CertificationMode=$true}
$ErrorActionPreference='Stop'
# F128 retains the F127 safeguard: never let an inherited smoke-test flag alter an ordinary operator launch.
Remove-Item Env:STREET_ADVISORY_PORTABLE_DASHBOARD_SMOKE_MODE -ErrorAction SilentlyContinue
$script:StreetPortableControlBuild='v25.9-F130'
$Root=[System.IO.Path]::GetFullPath($PSScriptRoot)
# PortableDiagnostics is written before the full application libraries are loaded so
# startup can leave an early breadcrumb. Refuse an existing reparse-point diagnostics
# root before deleting a prior clean-shutdown marker or creating any diagnostic file.
$earlyPortableDiagnosticsRoot=Join-Path $Root 'PortableDiagnostics'
if(Test-Path -LiteralPath $earlyPortableDiagnosticsRoot){
    $earlyPortableDiagnosticsItem=Get-Item -LiteralPath $earlyPortableDiagnosticsRoot -Force -ErrorAction Stop
    if(($earlyPortableDiagnosticsItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){
        throw 'PortableDiagnostics is a reparse point; refusing diagnostic writes before startup verification.'
    }
}
# P-only portable execution: bind every Street-owned child cache, home and TEMP to
# this installation's P: volume before the first external runtime is started.
# Environment changes are process-local and never modify the Windows user profile.
. (Join-Path $Root 'Application\lib\PortablePOnlyEnvironment.ps1')
$script:POnlyRuntimeEnvironment=Initialize-StreetPortablePOnlyEnvironment -PortableRoot $Root
# F26: portable startup always leaves a bounded, shareable diagnostic breadcrumb on
# the USB itself. This is intentionally independent of the normal operator log so
# failures that occur before Street's runtime/logging domains exist are still visible.
$script:PortableStartupStarted=Get-Date
$script:PortableStartupPhase='bootstrap'
$script:PortableStartupFailurePhase=''
$script:PortableStartupDiagnosticEnabled=$false
$script:PortableSafeRemoveCommitted=$false
$script:PortableDiagnosticsSuppressedForFinalMarker=$false
$startupDiagnosticRoot=Join-Path $Root 'PortableDiagnostics\startup'
$startupDiagnosticRunId=($script:PortableStartupStarted.ToString('yyyyMMdd-HHmmss-fff')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$startupDiagnosticArchive=Join-Path $startupDiagnosticRoot ('startup-'+$startupDiagnosticRunId+'.txt')
$startupDiagnosticSummaryArchive=Join-Path $startupDiagnosticRoot ('startup-'+$startupDiagnosticRunId+'.json')
$startupDiagnosticLatest=Join-Path $startupDiagnosticRoot 'LATEST.txt'
$startupDiagnosticLatestJson=Join-Path $startupDiagnosticRoot 'LATEST.json'
$safeToRemoveMarker=Join-Path $Root 'PortableDiagnostics\SAFE-TO-REMOVE.txt'
if(Test-Path -LiteralPath $safeToRemoveMarker -PathType Leaf){Remove-Item -LiteralPath $safeToRemoveMarker -Force -ErrorAction Stop}
try{
    New-Item -ItemType Directory -Path $startupDiagnosticRoot -Force -ErrorAction Stop|Out-Null
    foreach($pattern in @('startup-*.txt','startup-*.json')){
        @(Get-ChildItem -LiteralPath $startupDiagnosticRoot -Filter $pattern -File -ErrorAction SilentlyContinue|Sort-Object LastWriteTimeUtc -Descending|Select-Object -Skip 20)|ForEach-Object{Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue}
    }
    foreach($path in @($startupDiagnosticArchive,$startupDiagnosticLatest)){[System.IO.File]::WriteAllText($path,'',(New-Object System.Text.UTF8Encoding($false)))}
    $script:PortableStartupDiagnosticEnabled=$true
}catch{
    Write-Warning ('Portable startup diagnostics could not be initialized: '+$_.Exception.Message)
}
function Write-StreetPortableStartupDiagnosticEvent {
    param([Parameter(Mandatory=$true)][string]$Status,[Parameter(Mandatory=$true)][string]$Phase,[string]$Message='')
    if(-not $script:PortableStartupDiagnosticEnabled){return}
    $safeMessage=([string]$Message -replace "[\r\n]+",' ').Trim()
    $line=((Get-Date).ToString('o')+' ['+$Status+'] ['+$Phase+'] '+$safeMessage).TrimEnd()+[Environment]::NewLine
    foreach($path in @($startupDiagnosticArchive,$startupDiagnosticLatest)){
        try{[System.IO.File]::AppendAllText($path,$line,(New-Object System.Text.UTF8Encoding($false)))}catch{}
    }
}
function Write-StreetPortableStartupDiagnosticSummary {
    param([Parameter(Mandatory=$true)][ValidateSet('RUNNING','PASS','FAIL')][string]$Status,[string]$ErrorDetail='')
    if(-not $script:PortableStartupDiagnosticEnabled){return}
    $release='unknown'
    try{if($null -ne $manifest -and $null -ne $manifest.PSObject.Properties['releaseVersion']){$release=[string]$manifest.releaseVersion}}catch{}
    $portableStateRoot=$null
    try{if($null -ne $usbSession){$portableStateRoot=[string]$usbSession.PortableRoot}}catch{}
    $runtimeSessionRoot=$null
    try{if(-not[string]::IsNullOrWhiteSpace([string]$runtimeDir)){$runtimeSessionRoot=[string]$runtimeDir}}catch{}
    $summary=[pscustomobject]@{
        schemaVersion=1
        releaseVersion=$release
        status=$Status
        started=$script:PortableStartupStarted.ToString('o')
        updated=(Get-Date).ToString('o')
        lastPhase=$script:PortableStartupPhase
        errorDetail=[string]$ErrorDetail
        portableRoot=$Root
        localSessionRoot=$null
        openClawMode=$(if($null -ne $openClawEphemeralSession){'disposable-host-session'}elseif($null -ne $openClawLocalSession){'legacy-local-cache'}elseif($openClawDirectUsb){'upstream-usb-portable'}else{'not-bound'})
        portableStateRoot=$portableStateRoot
        runtimeSessionRoot=$runtimeSessionRoot
        diagnosticRoot=$startupDiagnosticRoot
        startupLog=$startupDiagnosticArchive
        latestLog=$startupDiagnosticLatest
        portableCertificationReport=(Join-Path $Root 'StreetAdvisoryData\portable-certification\LATEST.json')
        certificationMode=[bool]$CertificationMode
        note='Contains startup status, portable/runtime paths, and error text only; OpenClaw config contents and secret/token values are not copied into this summary.'
    }
    $json=($summary|ConvertTo-Json -Depth 6)+[Environment]::NewLine
    foreach($path in @($startupDiagnosticSummaryArchive,$startupDiagnosticLatestJson)){
        try{[System.IO.File]::WriteAllText($path,$json,(New-Object System.Text.UTF8Encoding($false)))}catch{}
    }
}
function Set-StreetPortableStartupPhase {
    param([Parameter(Mandatory=$true)][string]$Phase,[string]$Message='')
    $script:PortableStartupPhase=$Phase
    Write-StreetPortableStartupDiagnosticEvent -Status 'RUNNING' -Phase $Phase -Message $Message
    Write-StreetPortableStartupDiagnosticSummary -Status 'RUNNING'
}
function Test-StreetPortableWritableDirectory {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Description)
    try{
        if(-not(Test-Path -LiteralPath $Path -PathType Container)){New-Item -ItemType Directory -Path $Path -Force -ErrorAction Stop|Out-Null}
        $probe=Join-Path $Path ('.street-write-probe-'+[guid]::NewGuid().ToString('N')+'.tmp')
        [System.IO.File]::WriteAllText($probe,'street portable write probe',(New-Object System.Text.UTF8Encoding($false)))
        Remove-Item -LiteralPath $probe -Force -ErrorAction Stop
        return $true
    }catch{
        try{if(-not[string]::IsNullOrWhiteSpace([string]$probe) -and (Test-Path -LiteralPath $probe -PathType Leaf)){Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue}}catch{}
        throw ($Description+' is not writable: '+$Path+'. '+$_.Exception.Message)
    }
}

function Get-StreetPortableCertificationAssistantTexts {
    param([string]$JsonText='')
    $texts=New-Object 'System.Collections.Generic.List[string]'
    if([string]::IsNullOrWhiteSpace($JsonText)){return [string[]]@()}
    try{$payload=$JsonText|ConvertFrom-Json -ErrorAction Stop}catch{return [string[]]@()}
    foreach($candidate in @(
        $payload.finalAssistantVisibleText,
        $payload.finalAssistantRawText,
        $payload.meta.finalAssistantVisibleText,
        $payload.meta.finalAssistantRawText,
        $payload.result.finalAssistantVisibleText,
        $payload.result.finalAssistantRawText,
        $payload.result.meta.finalAssistantVisibleText,
        $payload.result.meta.finalAssistantRawText
    )){
        if(-not[string]::IsNullOrWhiteSpace([string]$candidate)){$texts.Add([string]$candidate)}
    }
    foreach($entries in @($payload.payloads,$payload.result.payloads)){
        foreach($entry in @($entries)){
            if($null -eq $entry){continue}
            if($null -ne $entry.PSObject.Properties['text'] -and -not[string]::IsNullOrWhiteSpace([string]$entry.text)){$texts.Add([string]$entry.text)}
        }
    }
    return [string[]]$texts.ToArray()
}

function Get-StreetPortableCertificationFailureSummary {
    param([Parameter(Mandatory=$true)][object]$Turn)
    $parts=New-Object 'System.Collections.Generic.List[string]'
    $parts.Add('exit='+[string]$Turn.ExitCode)
    if([bool]$Turn.TimedOut){$parts.Add('parentTimeout=true')}
    try{
        if(-not[string]::IsNullOrWhiteSpace([string]$Turn.StdOut)){
            $payload=([string]$Turn.StdOut)|ConvertFrom-Json -ErrorAction Stop
            foreach($candidate in @(
                $payload.error.message,
                $payload.meta.error.message,
                $payload.result.error.message,
                $payload.result.meta.error.message
            )){
                if(-not[string]::IsNullOrWhiteSpace([string]$candidate)){$parts.Add(([string]$candidate).Trim())}
            }
            foreach($entries in @($payload.payloads,$payload.result.payloads)){
                foreach($entry in @($entries)){
                    if($null -eq $entry){continue}
                    if($null -ne $entry.PSObject.Properties['isError'] -and [bool]$entry.isError -and -not[string]::IsNullOrWhiteSpace([string]$entry.text)){$parts.Add(([string]$entry.text).Trim())}
                }
            }
        }
    }catch{}
    if($parts.Count -le 1){
        $fallback=(([string]$Turn.Output -replace '[\r\n]+',' ') -replace '\s+',' ').Trim()
        if(-not[string]::IsNullOrWhiteSpace($fallback)){$parts.Add($fallback)}
    }
    $summary=($parts.ToArray() -join ' | ')
    if($summary.Length -gt 1200){$summary=$summary.Substring(0,1200)+'...'}
    return $summary
}

function Test-StreetPortableGatewayDeterministicFailure {
    param([string]$Detail='')
    # F135: PowerShell writes a '#< CLIXML ... xmlns="http://schemas.microsoft.com/..."' progress
    # record to redirected stderr. Its 'schemas' text used to satisfy the config...schema pattern,
    # so a plain slow-start timeout was misclassified as a deterministic config error and never retried.
    $clean=([string]$Detail) -replace '(?s)#<\s*CLIXML.*?</Objs>',''
    return ($clean -match '(?i)EADDRINUSE|port 18790 is already in use|unknown option|unknown command|not recognized|executable is missing|access is denied|permission denied|gateway\.mode|config(?:uration)?[^\r\n|]{0,120}(?:invalid|parse error|schema)|OPENCLAW_CONFIG_PATH|cannot find|not found')
}

function Test-StreetPortableGatewayOpaqueLifecycleFailure {
    param([string]$Detail='')
    if(Test-StreetPortableGatewayDeterministicFailure -Detail $Detail){return $false}
    return ([string]$Detail -match '(?i)Private Gateway exited before becoming ready|Private Gateway did not become startup-ready|gateway start worker exceeded|worker exit')
}

function Test-StreetPortableCertificationRetryableFailure {
    param([Parameter(Mandatory=$true)][object]$Turn,[switch]$MarkerMissing)
    if($MarkerMissing -or [bool]$Turn.TimedOut){return $true}
    $detail=[string]$Turn.Output
    return ($detail -match '(?i)agent output did not contain|model idle timeout|did not produce a response before the model idle timeout|gateway request timeout for agent|command timed out|timed out and could not be terminated cleanly|rate limit reached|rate_limit_exceeded|HTTP\s+(?:429|503|529)|upstream connect error|disconnect/reset before headers|connection timeout|ECONNRESET|ETIMEDOUT|EAI_AGAIN|socket hang up')
}


function Test-StreetPortableGatewayFocusedRetryableFailure {
    param([Parameter(Mandatory=$true)][string]$Detail)
    if($Detail -match '(?i)EADDRINUSE|port 18790 is already in use|access is denied|permission denied|unknown option|unknown command|not recognized|executable is missing|gateway\.mode|config(?:uration)?[^\r\n]*(?:invalid|parse|schema)|OPENCLAW_CONFIG_PATH|cannot find|not found'){return $false}
    return ($Detail -match '(?i)exceeded \d+ seconds|did not become startup-ready|startup endpoint is not ready|connection refused|actively refused|ECONNREFUSED|ECONNRESET|ETIMEDOUT|socket hang up|startup probe unavailable')
}

function Get-StreetFocusedRetestRemainingSeconds {
    if(-not $FocusedGatewayStreetCertification){return [int]::MaxValue}
    $text=[string]$env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC
    $deadline=[DateTime]::MinValue
    if([string]::IsNullOrWhiteSpace($text) -or -not[DateTime]::TryParse($text,[ref]$deadline)){
        $deadline=[DateTime]::UtcNow.AddSeconds(2340)
        $env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC=$deadline.ToString('o')
    }
    return [int][Math]::Floor(($deadline.ToUniversalTime()-[DateTime]::UtcNow).TotalSeconds)
}

function Get-StreetFocusedRetestTimeoutSeconds {
    param([Parameter(Mandatory=$true)][int]$RequestedSeconds,[int]$ReserveSeconds=45,[int]$MinimumSeconds=10,[string]$Phase='focused operation')
    if(-not $FocusedGatewayStreetCertification){return $RequestedSeconds}
    $remaining=Get-StreetFocusedRetestRemainingSeconds
    $available=$remaining-$ReserveSeconds
    if($available -lt $MinimumSeconds){throw ('FOCUSED_RETEST_BUDGET_EXHAUSTED: phase='+$Phase+'; remaining='+[string]$remaining+'s; reserve='+[string]$ReserveSeconds+'s; minimum='+[string]$MinimumSeconds+'s. Stopping before a nested timeout can collide with the outer controller.')}
    return [int][Math]::Min($RequestedSeconds,$available)
}

function Assert-StreetPortableCertificationInferenceLaneReady {
    param([string]$Phase='certification preflight')
    # Lane inspection runs the sanctioned cleanup+status sequence through one
    # reader so corrupt legacy slot metadata can recover exactly once: only
    # Enter-StreetInferenceSlot may replace slot records, and it does so while
    # holding the acquisition mutex. Valid records are never deleted here, and
    # every non-corrupt path keeps the original order, errors, and messages.
    $readLane={
        if(Get-Command Clear-StreetOrphanedMonitoredRunners -CommandType Function -ErrorAction SilentlyContinue){
            $cleared=@(Clear-StreetOrphanedMonitoredRunners)
            if($cleared.Count -gt 0){Write-Host ('Portable certification: cleared definitely orphaned monitored runner(s) before '+$Phase+': '+(@($cleared|ForEach-Object{[string]$_.ProcessId}) -join ', ')+'.') -ForegroundColor Yellow}
        }
        return Get-StreetInferenceSystemStatus
    }
    $status=$null
    try{
        $status=& $readLane
    }catch{
        if($_.Exception.Message -notmatch 'INFERENCE_SLOT_METADATA_CORRUPT'){throw}
        $sanitize=Enter-StreetInferenceSlot -AgentId '__cert_preflight__' -SessionLabel ('Portable '+$Phase+' sanitize') -RunId ([guid]::NewGuid().ToString('N'))
        if(-not[bool]$sanitize.Acquired){throw ('FOCUSED_INFERENCE_MUTEX_BUSY: phase='+$Phase+'; the single DeepSeek inference mutex is owned by another process while corrupt inference-slot metadata is present.')}
        Exit-StreetInferenceSlot -Slot $sanitize
        $status=& $readLane
    }
    if([bool]$status.SlotActive -or @($status.Runners).Count -gt 0 -or @($status.DetachedAgentProcesses).Count -gt 0){
        $owner=if($null -ne $status.Owner){' ownerPid='+[string]$status.Owner.pid+' agent='+[string]$status.Owner.agentId}else{''}
        $runners=@($status.Runners|ForEach-Object{[string]$_.ProcessId}) -join ','
        $detached=@($status.DetachedAgentProcesses|ForEach-Object{[string]$_.ProcessId}) -join ','
        throw ('FOCUSED_INFERENCE_LANE_BUSY: phase='+$Phase+'; slotActive='+[string][bool]$status.SlotActive+$owner+'; runners='+$(if($runners){$runners}else{'none'})+'; detached='+$(if($detached){$detached}else{'none'})+'. A real live request is preserved; the focused certification will not wait behind it.')
    }
    # The probe must write a runId that satisfies the reader's
    # ^[0-9a-fA-F]{32}$ contract: a 'preflight-' prefix would make the live
    # record rejectable by any concurrent reader and strand corrupt metadata if
    # the run is interrupted before release.
    $probe=Enter-StreetInferenceSlot -AgentId '__cert_preflight__' -SessionLabel ('Portable '+$Phase) -RunId ([guid]::NewGuid().ToString('N'))
    if(-not[bool]$probe.Acquired){throw ('FOCUSED_INFERENCE_MUTEX_BUSY: phase='+$Phase+'; the single DeepSeek inference mutex is owned by another process.')}
    Exit-StreetInferenceSlot -Slot $probe
    return $true
}

function Wait-StreetPortableCertificationInferenceLaneQuiescent {
    param([int]$TimeoutSeconds=12,[string]$Phase='post-turn')
    $clock=[Diagnostics.Stopwatch]::StartNew()
    do{
        if(Get-Command Clear-StreetOrphanedMonitoredRunners -CommandType Function -ErrorAction SilentlyContinue){[void](Clear-StreetOrphanedMonitoredRunners)}
        $status=Get-StreetInferenceSystemStatus
        if(-not[bool]$status.SlotActive -and @($status.Runners).Count -eq 0 -and @($status.DetachedAgentProcesses).Count -eq 0){$clock.Stop();return $true}
        Start-Sleep -Milliseconds 250
    }while($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds)
    $clock.Stop()
    $status=Get-StreetInferenceSystemStatus
    throw ('PORTABLE_CERTIFICATION_INFERENCE_LANE_NOT_QUIESCENT: phase='+$Phase+'; slotActive='+[string][bool]$status.SlotActive+'; runners='+[string]@($status.Runners).Count+'; detached='+[string]@($status.DetachedAgentProcesses).Count+'. Refusing to begin the next agent with ambiguous prior-turn residue.')
}

function Test-StreetPortableGatewayAgentRoutes {
    param([Parameter(Mandatory=$true)][string[]]$RequiredAgents,[int]$TimeoutSeconds=5)
    $response=$null;$body='';$statusCode=0
    try{
        $request=[System.Net.HttpWebRequest]::Create('http://127.0.0.1:18790/v1/models')
        $request.Method='GET';$request.Proxy=$null;$request.KeepAlive=$false;$request.AllowAutoRedirect=$false
        $request.Timeout=([Math]::Max(1,$TimeoutSeconds)*1000);$request.ReadWriteTimeout=$request.Timeout
        $response=[System.Net.HttpWebResponse]$request.GetResponse();$statusCode=[int]$response.StatusCode
        $reader=New-Object System.IO.StreamReader($response.GetResponseStream())
        try{$body=$reader.ReadToEnd()}finally{$reader.Dispose()}
        if($body.Length -gt 262144){throw 'Gateway /v1/models response exceeded 256 KiB.'}
        $json=$body|ConvertFrom-Json -ErrorAction Stop
        $ids=@($json.data|ForEach-Object{[string]$_.id})
        $missing=New-Object 'System.Collections.Generic.List[string]'
        foreach($agent in @($RequiredAgents)){$expected='openclaw/'+$agent;if($ids -notcontains $expected){$missing.Add($expected)}}
        if($statusCode -ne 200){return [pscustomobject]@{Success=$false;Detail=('HTTP '+[string]$statusCode+' from /v1/models')}}
        if($missing.Count -gt 0){return [pscustomobject]@{Success=$false;Detail=('missing Gateway agent route(s): '+($missing.ToArray()-join ', ')+'; advertised='+($ids-join ', '))}}
        return [pscustomobject]@{Success=$true;Detail=('advertised='+($ids-join ', '))}
    }catch{return [pscustomobject]@{Success=$false;Detail=$_.Exception.Message}}
    finally{if($null -ne $response){try{$response.Dispose()}catch{}}}
}

function Invoke-StreetPortableCertificationAgentTurn {
    param(
        [Parameter(Mandatory=$true)][string]$OpenClawPath,
        [Parameter(Mandatory=$true)][string]$Agent,
        [Parameter(Mandatory=$true)][string]$Marker
    )
    # F123: certification now uses the exact portable dashboard transport. In a
    # portable session RuntimeTelemetry maps this agent request onto OpenClaw's
    # private loopback Chat Completions endpoint instead of the WebSocket CLI
    # operator client, avoiding machine/device-pairing state while preserving the
    # normal Gateway agent runtime, routing, session key, Ollama watchdog, and
    # process ownership boundaries.
    $maxAttempts=2
    $openClawTurnTimeoutSeconds=360
    for($attempt=1;$attempt -le $maxAttempts;$attempt++){
        if($FocusedGatewayStreetCertification){$openClawTurnTimeoutSeconds=Get-StreetFocusedRetestTimeoutSeconds -RequestedSeconds 360 -ReserveSeconds 60 -MinimumSeconds 30 -Phase ('Street agent turn attempt '+[string]$attempt)}
        $sessionId=('street-portable-cert-'+$Agent+'-'+[guid]::NewGuid().ToString('N')+'-'+[string]$attempt)
        $prompt='For this certification check, reply with the single ASCII token below. Do not explain, reason aloud, add a suffix, or include quotation marks or punctuation. Your visible response must contain only that token.'+[Environment]::NewLine+$Marker
        if($attempt -gt 1){$prompt+=''+[Environment]::NewLine+'This is a strict-format retry. Any additional words (including "only"), reasoning, or tags invalidate the reply. Output the token alone.'}
        $promptPath=Join-Path ([IO.Path]::GetTempPath()) ('street-portable-cert-'+[guid]::NewGuid().ToString('N')+'.txt')
        try{
            [IO.File]::WriteAllText($promptPath,$prompt,(New-Object System.Text.UTF8Encoding($false)))
            $turn=Invoke-StreetOpenClawCaptureMonitored -Arguments @('agent','--agent',$Agent,'--session-key',$sessionId,'--message-file',$promptPath,'--thinking','off','--timeout',[string]$openClawTurnTimeoutSeconds,'--json') -AgentId $Agent -SessionLabel ('Portable certification '+$Agent) -Activity ('Portable certification '+$Agent+' Gateway turn') -DisableOllamaAutoRecovery -RefuseIfInferenceBusy
        }finally{
            Remove-Item -LiteralPath $promptPath -Force -ErrorAction SilentlyContinue
        }
        $parsed=$null
        try{$parsed=ConvertFrom-StreetOpenClawAgentJson -Raw ([string]$turn.Output) -ExitCode ([int]$turn.ExitCode)}catch{}
        # F132: DeepSeek replies like "STREET_PORTABLE_CERT_OK.\n[/reply_to:current]" -- the
        # marker plus a trailing period and an OpenClaw reply-routing tag. Strip only
        # those (tags, wrapping quotes/backticks/asterisks, trailing . or !) and still
        # require an exact, case-sensitive match, so the check keeps proving the model
        # follows instructions without failing every launch on punctuation.
        $normalizedReply=''
        if($null -ne $parsed){
            $normalizedReply=(([string]$parsed.AssistantText) -replace '\[\[?\s*/?\s*reply_to[^\]]*\]\]?','').Trim()
            $normalizedReply=$normalizedReply.Trim([char[]]@([char]96,[char]34,[char]39,[char]42)).TrimEnd([char[]]@([char]46,[char]33)).Trim()
        }
        $markerFound=($null -ne $parsed -and [bool]$parsed.ModelOk -and $normalizedReply -ceq $Marker)
        if([bool]$turn.Success -and $markerFound){return [pscustomobject]@{Success=$true;Attempt=$attempt;SessionId=$sessionId;Detail='PASS'}}
        $detail='exit='+[string]$turn.ExitCode
        if($null -ne $parsed -and -not[string]::IsNullOrWhiteSpace([string]$parsed.Summary)){$detail+=' | '+[string]$parsed.Summary}
        elseif(-not[string]::IsNullOrWhiteSpace([string]$turn.Output)){$detail+=' | '+(([string]$turn.Output -replace '[\r\n]+',' ') -replace '\s+',' ').Trim()}
        $markerMissing=([bool]$turn.Success -and -not $markerFound)
        if($markerMissing){$detail='assistant marker missing | '+$detail}
        $watchdogRunnerLoss=([int]$turn.ExitCode -eq 124 -and $detail -match '(?i)absent from /api/ps|runner had been active and then disappeared|DeepSeek runner is missing')
        # A successful Gateway reply containing a nonliteral marker still fails this
        # attempt, but receives one independent, fresh-session retry. Never accept
        # a substring or weaken the exact marker comparison above.
        $retryable=($markerMissing -or $watchdogRunnerLoss -or $detail -match '(?i)model idle timeout|gateway request timeout|timed out|rate limit|HTTP\s+(?:429|503|529)|ECONNRESET|ETIMEDOUT|EAI_AGAIN|socket hang up')
        if($attempt -lt $maxAttempts -and $retryable){
            if($watchdogRunnerLoss){[void](Wait-StreetPortableCertificationInferenceLaneQuiescent -TimeoutSeconds 12 -Phase ('before retry after '+$Agent+' runner loss'))}
            $retryReason=if($markerMissing){'nonliteral exact-marker response'}else{'transient transport/model failure'}
            Write-Warning ('Portable certification: '+$retryReason+' for '+$Agent+'; retrying once with fresh session. '+$detail)
            Start-Sleep -Seconds 2
            continue
        }
        return [pscustomobject]@{Success=$false;Attempt=$attempt;SessionId=$sessionId;Detail=$detail;Retryable=$retryable}
    }
    return [pscustomobject]@{Success=$false;Attempt=$maxAttempts;SessionId='';Detail='certification turn exhausted without a result';Retryable=$false}
}
$script:PortableBootstrapGuardActive=$true
try{
Set-StreetPortableStartupPhase -Phase 'bootstrap' -Message 'Portable launcher entered.'
Write-Host ('PORTABLE_CONTROL_BUILD: '+$script:StreetPortableControlBuild) -ForegroundColor DarkCyan
$manifestPath=Join-Path $Root 'portable-runtime.json'
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'portable-runtime.json is missing.'}
$manifestItem=Get-Item -LiteralPath $manifestPath -Force -ErrorAction Stop
# F111: bootstrap code executes before the shared path guards are loaded. Reject
# any manifest/source reparse indirection here so a direct USB launch cannot be
# redirected to stale or host-local control code before the normal integrity gate.
if(($manifestItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'PORTABLE_BOOTSTRAP_REPARSE_REFUSED: portable-runtime.json must be a regular file on the portable root.'}
# Safeguard: portable identity is bounded before AtomicFiles.ps1 is loaded.
if([int64]$manifestItem.Length -gt 262144){throw 'portable-runtime.json exceeds the 256 KiB bootstrap safety ceiling.'}
$manifest=([System.IO.File]::ReadAllText($manifestPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop)
if([version]([string]$manifest.releaseVersion) -ge [version]'21.5' -and -not(Test-Path -LiteralPath (Join-Path $Root 'EXPORT-COMPLETE.txt') -PathType Leaf)){throw 'Export did not finish verification. Do not launch this partial copy; re-export to an empty destination.'}
if([int]$manifest.schemaVersion -notin @(3,4,5)){throw 'Unsupported portable runtime schema; expected 3, 4, or 5.'}
if(-not [bool]$manifest.includedOpenClawState){throw 'Portable operation requires its own OpenClaw state. Re-export with -IncludeOpenClawState; host-state fallback is no longer permitted.'}
if([int]$manifest.schemaVersion -ge 5 -and [string]$manifest.portableMode -eq 'fully-self-contained-windows' -and [string]$manifest.portableStatePolicy -ne 'usb-authoritative-mutable-state'){throw 'Unsupported full-portable mutable-state policy. Portable startup requires usb-authoritative-mutable-state; run the current one-click launcher/U5 upgrade first.'}
$appRoot=Join-Path $Root 'Application';$libRoot=Join-Path $appRoot 'lib'
foreach($bootstrapDirectory in @($appRoot,$libRoot)){
    if(-not(Test-Path -LiteralPath $bootstrapDirectory -PathType Container)){throw ('PORTABLE_BOOTSTRAP_DIRECTORY_MISSING: '+$bootstrapDirectory)}
    $bootstrapDirectoryItem=Get-Item -LiteralPath $bootstrapDirectory -Force -ErrorAction Stop
    if(($bootstrapDirectoryItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('PORTABLE_BOOTSTRAP_REPARSE_REFUSED: '+$bootstrapDirectory)}
}
$bootstrapLibraries=@('PathCompat.ps1','HostAdapter.ps1','PortableRuntime.ps1')
foreach($bootstrapLibrary in $bootstrapLibraries){
    $bootstrapLibraryPath=Join-Path $libRoot $bootstrapLibrary
    if(-not(Test-Path -LiteralPath $bootstrapLibraryPath -PathType Leaf)){throw ('PORTABLE_BOOTSTRAP_LIBRARY_MISSING: '+$bootstrapLibraryPath)}
    $bootstrapLibraryItem=Get-Item -LiteralPath $bootstrapLibraryPath -Force -ErrorAction Stop
    if(($bootstrapLibraryItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('PORTABLE_BOOTSTRAP_REPARSE_REFUSED: '+$bootstrapLibraryPath)}
    if([int64]$bootstrapLibraryItem.Length -gt 8388608){throw ('PORTABLE_BOOTSTRAP_LIBRARY_OVERSIZED: '+$bootstrapLibraryPath)}
}
. (Join-Path $libRoot 'PathCompat.ps1')
. (Join-Path $libRoot 'HostAdapter.ps1')
. (Join-Path $libRoot 'PortableRuntime.ps1')
foreach($library in @('ReleaseProfile.ps1','AtomicFiles.ps1','ControllerLock.ps1','PortableSync.ps1','PortableSession.ps1','PortableOpenClawCache.ps1','PortableEphemeralOpenClaw.ps1','PortableOpenClawUpstream.ps1','PortableWorker.ps1','PortableOllamaLifecycle.ps1','PortableHostReadiness.ps1','PortableRecovery.ps1','PortableUpgradeProtection.ps1','PortableCapabilityAudit.ps1','OpenClawMemory.ps1','OpenClawConfigMutation.ps1','OpenClawAgentJson.ps1','RuntimeTelemetry.ps1','AgentContextProfile.ps1')){. (Join-Path $libRoot $library)}
[void](Assert-StreetPortableRootOnline -Root $Root)
# F131: corrected PortableSync path-rebase functions (PortableSync.ps1 itself is
# integrity-pinned). Must load after PortableSync.ps1; see the file header.
$portableSyncArrayFix=Join-Path $libRoot 'PortableSyncArrayFix.ps1'
if(Test-Path -LiteralPath $portableSyncArrayFix -PathType Leaf){
    if(((Get-Item -LiteralPath $portableSyncArrayFix -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('PORTABLE_BOOTSTRAP_REPARSE_REFUSED: '+$portableSyncArrayFix)}
    . $portableSyncArrayFix
}
# F75: when launched by the verified one-click package, independently re-check the
# last-moment handoff receipt against the bytes this USB process is about to execute.
$handoffReceiptFromLauncher=[string]$env:STREET_ADVISORY_HANDOFF_ATTESTATION
if(-not[string]::IsNullOrWhiteSpace($handoffReceiptFromLauncher)){
    $handoffPath=[IO.Path]::GetFullPath($handoffReceiptFromLauncher)
    $handoffRoot=[IO.Path]::GetFullPath((Join-Path $Root 'PortableDiagnostics\startup'))
    [void](Assert-StreetPathWithinRoot -Root $handoffRoot -Path $handoffPath -Description 'portable handoff attestation receipt')
    if(-not(Test-Path -LiteralPath $handoffPath -PathType Leaf)){throw 'PORTABLE_HANDOFF_ATTESTATION_MISSING: one-click handoff receipt disappeared before USB startup.'}
    $handoffItem=Get-Item -LiteralPath $handoffPath -Force -ErrorAction Stop
    if([int64]$handoffItem.Length -gt 262144){throw 'PORTABLE_HANDOFF_ATTESTATION_OVERSIZED: handoff receipt exceeds 256 KiB.'}
    $handoff=[IO.File]::ReadAllText($handoffPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    if([string]$handoff.result -cne 'PASS'){throw 'PORTABLE_HANDOFF_ATTESTATION_INVALID: handoff receipt is not PASS.'}
    if([string]$handoff.portableInstanceId -cne [string]$manifest.portableInstanceId){throw 'PORTABLE_HANDOFF_ATTESTATION_IDENTITY_MISMATCH: receipt belongs to another portable appliance.'}
    if([IO.Path]::GetFullPath([string]$handoff.portableRoot) -cne $Root){throw 'PORTABLE_HANDOFF_ATTESTATION_ROOT_MISMATCH: receipt root differs from current portable root.'}
    $requiredHandoff=@('START-STREET-PORTABLE.ps1','Application/lib/PortableEphemeralOpenClaw.ps1','Application/lib/PortableOpenClawUpstream.ps1','Application/lib/PortableOpenClawCache.ps1','Application/lib/PortableHostReadiness.ps1','Application/lib/PortableRuntime.ps1','Application/lib/PortableSession.ps1','Application/lib/PortableOllamaLifecycle.ps1','Application/lib/ReleaseProfile.ps1','Application/lib/HostAdapter.ps1')
    $byRelative=@{}
    foreach($entry in @($handoff.controlFiles)){
        $relative=[string]$entry.relativePath
        if([string]::IsNullOrWhiteSpace($relative) -or $byRelative.ContainsKey($relative)){throw ('PORTABLE_HANDOFF_ATTESTATION_DUPLICATE_OR_BLANK: '+$relative)}
        $byRelative[$relative]=$entry
    }
    foreach($relative in $requiredHandoff){if(-not $byRelative.ContainsKey($relative)){throw ('PORTABLE_HANDOFF_ATTESTATION_INCOMPLETE: missing '+$relative)}}
    # Revalidate every file in the attested operational closure immediately before
    # startup continues. This prevents an unlisted stale library from overriding a
    # current function after the quick freshness probe.
    foreach($relative in @($byRelative.Keys)){
        $target=Join-StreetRelativePath -Root $Root -RelativePath $relative
        if(-not(Test-Path -LiteralPath $target -PathType Leaf)){throw ('PORTABLE_HANDOFF_ATTESTATION_TARGET_MISSING: '+$relative)}
        $actual=Get-StreetPortableFileSha256 -Path $target
        if($actual -cne [string]$byRelative[$relative].sha256){throw ('PORTABLE_HANDOFF_ATTESTATION_CHANGED: '+$relative+' changed after package attestation.')}
    }
    Remove-Item Env:STREET_ADVISORY_HANDOFF_ATTESTATION -ErrorAction SilentlyContinue
    Write-StreetPortableStartupDiagnosticEvent -Status 'PASS' -Phase 'handoff-attestation' -Message 'Exact one-click package-to-USB control-byte attestation was revalidated inside USB startup.'
}

# F108: bind and prove the exact current disposable-OpenClaw implementation inside
# the USB startup process itself.  The physical F107 run proved the USB bytes were
# current yet surfaced a retired SADV ownership exception that no longer exists in
# the shipped source.  Re-dot-sourcing the already-attested library immediately
# before use closes any runtime function-shadowing/provenance gap, while the exact
# resolved work-base assertion prevents a legacy short-root implementation from
# becoming authoritative even if another library later redefines a function.
function Assert-StreetPortableEphemeralRuntimeProvenance {
    param([switch]$Rebind)
    $libraryPath=[IO.Path]::GetFullPath((Join-Path $libRoot 'PortableEphemeralOpenClaw.ps1'))
    if(-not(Test-Path -LiteralPath $libraryPath -PathType Leaf)){throw ('PORTABLE_EPHEMERAL_RUNTIME_LIBRARY_MISSING: '+$libraryPath)}
    [void](Assert-StreetNoReparsePointPath -Root $Root -Path $libraryPath -Description 'portable ephemeral OpenClaw runtime library')
    if($Rebind){. $libraryPath}

    foreach($functionName in @('Get-StreetPortableEphemeralControlBuild','Get-StreetPortableShortHostRoot','Initialize-StreetPortableShortHostRoot')){
        $command=Get-Command $functionName -CommandType Function -ErrorAction SilentlyContinue
        if($null -eq $command){throw ('PORTABLE_EPHEMERAL_RUNTIME_FUNCTION_MISSING: '+$functionName)}
    }
    $libraryBuild=[string](Get-StreetPortableEphemeralControlBuild)
    if($libraryBuild -cne $script:StreetPortableControlBuild){
        throw ('PORTABLE_EPHEMERAL_RUNTIME_BUILD_MISMATCH: startup='+$script:StreetPortableControlBuild+' library='+$libraryBuild)
    }
    $rootCommand=Get-Command Get-StreetPortableShortHostRoot -CommandType Function -ErrorAction Stop
    $definition=[string]$rootCommand.Definition
    if($definition.IndexOf('StreetAdvisoryAI\work',[StringComparison]::Ordinal) -lt 0 -or $definition.IndexOf('LOCALAPPDATA',[StringComparison]::OrdinalIgnoreCase) -lt 0){
        throw 'PORTABLE_EPHEMERAL_RUNTIME_PROVENANCE_MISMATCH: loaded short-host-root function is not the v25.9 LocalAppData work-base implementation.'
    }
    $sourceFile=''
    try{$sourceFile=[string]$rootCommand.ScriptBlock.File}catch{}
    if(-not[string]::IsNullOrWhiteSpace($sourceFile) -and [IO.Path]::GetFullPath($sourceFile) -cne $libraryPath){
        throw ('PORTABLE_EPHEMERAL_RUNTIME_SOURCE_MISMATCH: loaded short-host-root function came from '+$sourceFile+' instead of '+$libraryPath)
    }

    $localApp=[string]$env:LOCALAPPDATA
    if([string]::IsNullOrWhiteSpace($localApp)){$localApp=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)}
    if([string]::IsNullOrWhiteSpace($localApp)){throw 'PORTABLE_EPHEMERAL_RUNTIME_LOCALAPPDATA_UNAVAILABLE'}
    $expectedWorkBase=[IO.Path]::GetFullPath((Join-Path $localApp 'StreetAdvisoryAI\work'))
    $actualWorkBase=[IO.Path]::GetFullPath([string](Get-StreetPortableShortHostRoot))
    if(-not $actualWorkBase.Equals($expectedWorkBase,(Get-StreetPathComparison))){
        throw ('PORTABLE_EPHEMERAL_RUNTIME_WORKBASE_MISMATCH: expected '+$expectedWorkBase+' but loaded implementation resolved '+$actualWorkBase)
    }
    return [pscustomobject][ordered]@{LibraryPath=$libraryPath;WorkBase=$actualWorkBase;SourceFile=$sourceFile;Rebound=[bool]$Rebind;ControlBuild=$libraryBuild}
}

$verifyScript=Join-Path $Root 'VERIFY-STREET-PORTABLE.ps1'
if(-not(Test-Path -LiteralPath $verifyScript -PathType Leaf)){throw 'VERIFY-STREET-PORTABLE.ps1 is missing.'}
if($FocusedGatewayStreetCertification){
    # The focused F123 controller already hashes and atomically installs only the
    # changed production controls. Do not replay the 72k-file U4 payload walk here;
    # the final full Quick/Overnight run remains responsible for whole-appliance attestation.
    $verification=[pscustomobject]@{Success=$true;Mode='FOCUSED-CHANGED-CONTROLS-ONLY'}
    Write-Host 'FOCUSED RETEST: skipping full portable payload hash verification; changed production controls were hash-verified by the focused controller.' -ForegroundColor Yellow
}else{
    $verification=& $verifyScript -Root $Root -Quick -NoPause
    if($null -eq $verification -or -not[bool]$verification.Success){throw 'Portable integrity verification did not return PASS.'}
}
$preRecoveryLauncherLock=Join-Path $Root '.portable-runtime\portable-launcher.lock.json'
if(Test-Path -LiteralPath $preRecoveryLauncherLock -PathType Leaf){
    $preRecoveryOwner=Get-StreetControllerLockOwner -LockPath $preRecoveryLauncherLock
    if($null -eq $preRecoveryOwner -or -not(Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $preRecoveryOwner)){throw 'PORTABLE_UPGRADE_RESTORE_RECOVERY_BLOCKED_BY_ACTIVE_LAUNCHER: another portable launcher is active or lock ownership is ambiguous.'}
}
Set-StreetPortableStartupPhase -Phase 'upgrade-restore-recovery' -Message 'Repairing any interrupted USB-contained upgrade restore before mutable state is bound.'
[void](Repair-StreetPortableInterruptedUpgradeRestore -PortableRoot $Root)
$authoritativeRoots=Assert-StreetPortableAuthoritativeStateRoots -PortableRoot $Root
$freeSpace=Assert-StreetPortableRuntimeFreeSpace -PortableRoot $Root
Write-Host ('Portable startup: path-containment/reparse guard passed; free space '+('{0:N2}' -f ([double]$freeSpace.AvailableBytes/1GB))+' GiB.') -ForegroundColor Green
Set-StreetPortableStartupPhase -Phase 'write-preflight' -Message 'Proving the USB authoritative state roots are writable before startup begins.'
[void](Test-StreetPortableWritableDirectory -Path $Root -Description 'portable USB root')
[void](Test-StreetPortableWritableDirectory -Path (Join-Path $Root 'StreetAdvisoryData') -Description 'portable Street state root')
[void](Test-StreetPortableWritableDirectory -Path (Join-Path $Root 'OpenClawState') -Description 'portable OpenClaw state root')
Write-Host 'Portable startup: writable preflight passed for USB root, Street state, and OpenClaw state.' -ForegroundColor Green
$coordRoot=Join-Path $Root '.portable-runtime';New-Item -ItemType Directory -Path $coordRoot -Force|Out-Null
$launcherLockPath=Join-Path $Root '.portable-runtime/portable-launcher.lock.json'
$launcherLock=Enter-StreetControllerLock -LockPath $launcherLockPath -ControllerName 'Street portable launcher' -Mode 'portable-launcher'
# F111: bind every long-running media-identity probe to this exact launcher lock
# token. A different/cloned/remounted tree with only the same portableInstanceId
# cannot silently replace the active appliance mid-session.
$env:STREET_ADVISORY_PORTABLE_LAUNCH_TOKEN=[string]$launcherLock.token
$env:STREET_ADVISORY_PORTABLE_LAUNCH_PID=[string]$launcherLock.pid
$usbSession=$null
$upstreamOpenClawEnvironment=$null
$openClawDirectUsb=$false
$openClawLocalSession=$null
$openClawLocalRuntimeAccepted=$false
$openClawEphemeralSession=$null
$useOpenClawLocalCache=$false
$useOpenClawEphemeralState=$true
$hostTempSession=$null
$gatewayLaunchAttempted=$false
$portableRecoverySessionResolved=$false
$hostTempCleanupResolved=$false
$runtimeQuiescent=$false
$dashboardHandoffConfirmed=$false
$portableSessionCompletedNormally=$false
$portableStartupPrimaryError=$null
$powerHoldActive=$false
try{
$priorRecoverySession=Get-StreetPortableInterruptedSessionState -PortableRoot $Root
if([bool]$priorRecoverySession.Interrupted){Write-Warning ('RECOVERY: prior portable session did not clear its active-session marker. Treating the previous shutdown/removal as interrupted; last verified OpenClaw recovery snapshots are retained at OpenClawBackup\Recovery.')}
[void](Start-StreetPortableRecoverySession -PortableRoot $Root)
$hostTempSession=Start-StreetPortableHostTempSession -PortableRoot $Root -Manifest $manifest
Write-Host ('Portable startup: host temporary files isolated to Street-owned session sandbox: '+[string]$hostTempSession.Root) -ForegroundColor DarkCyan
Set-StreetPortableStartupPhase -Phase 'host-preparation' -Message 'Clearing only recognized Ollama conflicts and proving private ports are free.'
Write-Host 'Portable startup: performing safe host preparation...' -ForegroundColor Cyan
$hostPreparation=Invoke-StreetPortableSafeHostPreparation -PortableRoot $Root
Write-Host ('Portable startup: host process/port preparation passed; stopped known Ollama processes='+[string]$hostPreparation.StoppedKnownOllamaProcesses+'.') -ForegroundColor Green
Set-StreetPortableStartupPhase -Phase 'host-readiness' -Message 'Checking filesystem, path depth, clock, USB small-file latency, and generic HTTPS readiness.'
$hostReadiness=Get-StreetPortableHostReadiness -PortableRoot $Root
# v25.3: OpenClaw is an execution engine, not Street's durable memory store.
# Every portable launch uses a fresh short host-local OpenClaw state/environment.
# Only the small USB openclaw.json is seeded into it; StreetAdvisoryData remains
# the durable intelligence authority. No multi-thousand-file OpenClaw cache sync occurs.
$useOpenClawLocalCache=$false
$useOpenClawEphemeralState=$true
$hostTimingScale=[double]$hostReadiness.TimingScale
$hostTimingClass=[string]$hostReadiness.TimingClass
$executableProbeTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds 30 -TimingScale $hostTimingScale -MaximumSeconds 180
$pythonDependencyTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds 30 -TimingScale $hostTimingScale -MaximumSeconds 180
$portableBaseProfile=Get-StreetAdvisoryBaseReleaseProfile
$ollamaReadyTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds ([int]$portableBaseProfile.PortableOllamaApiReadyTimeoutSeconds) -TimingScale $hostTimingScale -MaximumSeconds ([int]$portableBaseProfile.PortableOllamaApiReadyTimeoutMaximumSeconds)
$ollamaProbeTimeoutSeconds=[int]$portableBaseProfile.PortableOllamaApiProbeTimeoutSeconds
$ollamaModelListGraceSeconds=[int]$portableBaseProfile.PortableOllamaModelListGraceSeconds
$contextParentTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds 20 -TimingScale $hostTimingScale -MaximumSeconds 120
$worktreeProbeTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds 30 -TimingScale $hostTimingScale -MaximumSeconds 180
$gatewayControlTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds 720 -TimingScale $hostTimingScale -MaximumSeconds 1080
$gatewayParentTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds 840 -TimingScale $hostTimingScale -MaximumSeconds 1200
if($FocusedGatewayStreetCertification){
    $ollamaReadyTimeoutSeconds=[Math]::Min(120,$ollamaReadyTimeoutSeconds)
    if($env:STREET_ADVISORY_P_ONLY -eq '1'){
        # P-only exFAT cold OpenClaw imports can exceed the former 210s focused
        # gate. Preserve the normal production limits and deadline reserve.
        $gatewayControlTimeoutSeconds=[Math]::Min(1080,[Math]::Max(900,$gatewayControlTimeoutSeconds))
        $gatewayParentTimeoutSeconds=[Math]::Min(1200,[Math]::Max(1080,$gatewayParentTimeoutSeconds))
    }else{
        $gatewayControlTimeoutSeconds=[Math]::Min(180,$gatewayControlTimeoutSeconds)
        $gatewayParentTimeoutSeconds=[Math]::Min(210,$gatewayParentTimeoutSeconds)
    }
    $contextParentTimeoutSeconds=[Math]::Min(20,$contextParentTimeoutSeconds)
    $worktreeProbeTimeoutSeconds=[Math]::Min(20,$worktreeProbeTimeoutSeconds)
}
$portableReleaseProfile=Get-StreetAdvisoryReleaseProfile
$dashboardReadyBaseSeconds=[int]$portableReleaseProfile.PortableDashboardReadyTimeoutSeconds
$dashboardReadyMaximumSeconds=[int]$portableReleaseProfile.PortableDashboardReadyTimeoutMaximumSeconds
$dashboardReadyTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds $dashboardReadyBaseSeconds -TimingScale $hostTimingScale -MaximumSeconds $dashboardReadyMaximumSeconds
# Slow P-only/exFAT cold reads can take longer than the generic dashboard gate.
# Keep a finite deadline, but do not kill a healthy, still-initializing console at 180s.
if($env:STREET_ADVISORY_P_ONLY -eq '1' -and [int]$hostReadiness.SmallFileLatencyMs -ge 750){
    $dashboardReadyTimeoutSeconds=[Math]::Max($dashboardReadyTimeoutSeconds,900)
}
$mediaIdentityCheckIntervalSeconds=[int][Math]::Min(30,[Math]::Max(5,[Math]::Ceiling(5.0*$hostTimingScale)))
$dashboardPollMilliseconds=[int][Math]::Min(2000,[Math]::Max(200,[Math]::Ceiling(200.0*$hostTimingScale)))
$hostReadinessPath=Join-Path $startupDiagnosticRoot 'HOST-READINESS-LATEST.json'
[System.IO.File]::WriteAllText($hostReadinessPath,(($hostReadiness|ConvertTo-Json -Depth 8)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
$env:STREET_ADVISORY_LOCAL_AI_READY=if([bool]$hostReadiness.LocalAiReady){'true'}else{'false'}
$internetResearchStatus=[string]$hostReadiness.InternetResearchStatus
$env:STREET_ADVISORY_INTERNET_RESEARCH_READY=if($internetResearchStatus -eq 'READY'){'true'}elseif($internetResearchStatus -eq 'BLOCKED'){'false'}else{'unknown'}
Write-Host ('LOCAL AI PREFLIGHT: '+$(if([bool]$hostReadiness.LocalAiReady){'READY'}else{'BLOCKED'})+' | filesystem='+[string]$hostReadiness.DriveFormat+' | path risk='+[string]$hostReadiness.PathRisk+' | USB small-file probe='+[string]$hostReadiness.SmallFileLatencyMs+'ms') -ForegroundColor $(if([bool]$hostReadiness.LocalAiReady){'Green'}else{'Red'})
Write-Host ('PORTABLE TIMING: '+$hostTimingClass+' | scale x'+[string]$hostTimingScale+' | gateway '+[string]$gatewayControlTimeoutSeconds+'s internal / '+[string]$gatewayParentTimeoutSeconds+'s parent') -ForegroundColor DarkCyan
Write-Host ('INTERNET RESEARCH: '+$internetResearchStatus+$(if($internetResearchStatus -eq 'UNKNOWN'){' - generic probe failed; actual research may still work'}else{''})) -ForegroundColor $(if($internetResearchStatus -eq 'READY'){'Green'}elseif($internetResearchStatus -eq 'BLOCKED'){'Red'}else{'Yellow'})
foreach($warning in @($hostReadiness.Warnings)){Write-Warning ('HOST COMPATIBILITY: '+[string]$warning)}
if(-not[bool]$hostReadiness.LocalAiReady){throw 'HOST COMPATIBILITY: local portable AI readiness failed. See PortableDiagnostics\startup\HOST-READINESS-LATEST.json.'}
$powerHold=Start-StreetPortablePowerHold;$powerHoldActive=[bool]$powerHold.Active;if(-not[bool]$powerHold.Success){Write-Warning ('HOST COMPATIBILITY: Windows sleep-inhibition request was unavailable; startup remains bounded. '+[string]$powerHold.Detail)}
Set-StreetPortableStartupPhase -Phase 'portable-relocation' -Message 'Checking portable drive location and rebasing portable-owned paths if the drive/root changed.'
$portableLocation=Update-StreetPortableLocation -PortableRoot $Root -Manifest $manifest -ShowProgress
$compatibleRuntime=([string]$manifest.hostPlatform -eq (Get-StreetHostPlatform))
if($null -ne $manifest.PSObject.Properties['sourceArchitecture'] -and [string]$manifest.sourceArchitecture -ne (Get-StreetHostArchitecture)){$compatibleRuntime=$false}
$fullPortable=([int]$manifest.schemaVersion -ge 5 -and [string]$manifest.portableMode -eq 'fully-self-contained-windows')
if($fullPortable){
    if(-not $compatibleRuntime){throw 'Fully portable manifest requires a matching Windows architecture; host-runtime fallback is disabled for this mode.'}
    foreach($property in @('includedPortableOllamaRuntime','includedPortableOpenClawRuntime','includedPortablePythonRuntime','includedPortableNodeRuntime','includedOllamaModels','includedOpenClawState','verifiedOpenClawBackup')){
        if($null -eq $manifest.PSObject.Properties[$property] -or -not[bool]$manifest.$property){throw ('Fully portable manifest requires bundled '+$property+'.')}
    }
}
if(-not $compatibleRuntime){Write-Warning 'Bundled runtimes are for another OS/architecture. Only compatible installed host runtimes will be selected; model data remains portable.'}
$env:STREET_ADVISORY_HOST_PLATFORM=Get-StreetHostPlatform
$ollama=Resolve-StreetPortableRuntimeCommand -PortableRoot $Root -CommandName 'ollama' -PortableEnabled ([bool]$manifest.includedPortableOllamaRuntime -and $compatibleRuntime) -PortableCommandRelativePath ([string]$manifest.portableOllamaCommand)
$openclaw=Resolve-StreetPortableRuntimeCommand -PortableRoot $Root -CommandName 'openclaw' -PortableEnabled ([bool]$manifest.includedPortableOpenClawRuntime -and $compatibleRuntime) -PortableCommandRelativePath ([string]$manifest.portableOpenClawCommand)
$env:STREET_ADVISORY_PORTABLE_OLLAMA_PATH=[string]$ollama.Path
$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH=[string]$openclaw.Path
Add-StreetPortableRuntimeDirectoryToPath -Directory ([string]$openclaw.Directory)
Add-StreetPortableRuntimeDirectoryToPath -Directory ([string]$ollama.Directory)
if($compatibleRuntime){
    foreach($runtimeName in @('Node','Python')){
        $directory=Join-Path $Root ('Runtime/'+$runtimeName)
        if(Test-Path -LiteralPath $directory -PathType Container){Add-StreetPortableRuntimeDirectoryToPath -Directory $directory}
    }
}
# F36: installed/portable Ollama cleanup and required-port ownership checks are handled by PortableHostReadiness before relocation.
Set-StreetPortableStartupPhase -Phase 'legacy-state-migration' -Message 'Checking for one-time F27 hybrid staged state that must be recovered before USB-native operation.'
$legacyMigration=Repair-StreetPortableLegacyHybridStateIfNeeded -PortableRoot $Root -Manifest $manifest -ShowProgress
if([bool]$legacyMigration.Migrated){Write-Host ('Portable startup: '+[string]$legacyMigration.Detail) -ForegroundColor Green}
Set-StreetPortableStartupPhase -Phase 'usb-authoritative-state' -Message 'Binding Street durable memory directly to USB and creating a disposable short OpenClaw execution session.'
Set-StreetPortableStartupPhase -Phase 'usb-runtime-provenance' -Message 'Validating exact disposable OpenClaw library build and P-drive work base.'
$ephemeralRuntimeProvenance=Assert-StreetPortableEphemeralRuntimeProvenance -Rebind
Write-Host ('Portable startup: disposable OpenClaw runtime provenance PASS | build='+[string]$ephemeralRuntimeProvenance.ControlBuild+' | workBase='+[string]$ephemeralRuntimeProvenance.WorkBase+' | source='+[string]$ephemeralRuntimeProvenance.LibraryPath) -ForegroundColor DarkCyan
Set-StreetPortableStartupPhase -Phase 'usb-legacy-cache-check' -Message 'Checking legacy ownership markers; old disposable sessions are deferred for offline cleanup rather than recursively deleted during startup.'
$legacyCacheGate=Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode -PortableRoot $Root -Manifest $manifest
Write-Host ('Portable startup: '+[string]$legacyCacheGate.Detail) -ForegroundColor DarkCyan
Set-StreetPortableStartupPhase -Phase 'usb-runtime-session-create' -Message 'Creating bounded P-only runtime session ownership record.'
$usbSession=Start-StreetPortableUsbStateSession -PortableRoot $Root -Manifest $manifest
$runtimeDir=[string]$usbSession.RuntimeRoot
$ollamaProfileRoot=[IO.Path]::GetFullPath((Join-Path ([string]$hostTempSession.Root) 'ollama-profile'))
$openClawOriginal=$openclaw
# A P-only launch maps LOCALAPPDATA into the same exFAT volume as the sealed
# OpenClaw runtime. Do not mirror tens of thousands of files from P back to P
# for a supposed NTFS performance cache: execute the sealed P runtime directly.
if([IO.Path]::GetPathRoot([string]$env:LOCALAPPDATA).Equals([IO.Path]::GetPathRoot($Root),[StringComparison]::OrdinalIgnoreCase)){
    $env:STREET_ADVISORY_PORTABLE_DISABLE_RUNTIME_STAGE='1'
    Write-Host 'Portable startup: P-only mode, redundant same-volume OpenClaw runtime staging disabled.' -ForegroundColor DarkCyan
}

if($useOpenClawEphemeralState){
    Set-StreetPortableStartupPhase -Phase 'openclaw-disposable-session' -Message 'Creating a fresh short host-local OpenClaw execution session from the USB config seed; no cache/session tree is synchronized.'
    $openClawEphemeralSession=Start-StreetPortableEphemeralOpenClawSession -PortableRoot $Root -Manifest $manifest
    $activeOpenClawStateRoot=[string]$openClawEphemeralSession.StateRoot
    $env:STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT=[string]$openClawEphemeralSession.LocalRoot
    $openClawDirectUsb=$false
    Write-Host ('Portable startup: disposable OpenClaw state ready: '+$activeOpenClawStateRoot+' | durable intelligence=USB StreetAdvisoryData | OpenClaw session sync=NONE') -ForegroundColor Green
    $upstreamOpenClawEnvironment=Initialize-StreetPortableUpstreamOpenClawEnvironment -PortableRoot $Root -OpenClawStateRoot $activeOpenClawStateRoot -RuntimeDirectory $runtimeDir -OriginalOpenClawCommand ([string]$openClawOriginal.Path) -EnvironmentRoot ([string]$openClawEphemeralSession.EnvironmentRoot) -HostLocalRoot ([string]$openClawEphemeralSession.LocalRoot)
}else{
    $activeOpenClawStateRoot=[string]$usbSession.OpenClawRoot
    $openClawDirectUsb=$true
    $upstreamOpenClawEnvironment=Initialize-StreetPortableUpstreamOpenClawEnvironment -PortableRoot $Root -OpenClawStateRoot $activeOpenClawStateRoot -RuntimeDirectory $runtimeDir -OriginalOpenClawCommand ([string]$openClawOriginal.Path)
}
$bridgePath=[IO.Path]::GetFullPath([string]$upstreamOpenClawEnvironment.BridgePath)
$wrapperPath=[IO.Path]::GetFullPath([string]$upstreamOpenClawEnvironment.WrapperPath)
$expectedBridge=[IO.Path]::GetFullPath([IO.Path]::Combine($runtimeDir,'openclaw-upstream-portable.ps1'))
if($bridgePath -cne $expectedBridge -or $wrapperPath -cne $expectedBridge -or [IO.Path]::GetExtension($bridgePath).ToLowerInvariant() -cne '.ps1'){
    throw ('PORTABLE_OPENCLAW_BRIDGE_CONTRACT_VIOLATION: expected exact PowerShell bridge '+$expectedBridge+' but received bridge='+$bridgePath+' wrapper='+$wrapperPath)
}
if(-not(Test-Path -LiteralPath $bridgePath -PathType Leaf)){throw ('PORTABLE_OPENCLAW_BRIDGE_CONTRACT_VIOLATION: PowerShell bridge is missing: '+$bridgePath)}
$deprecatedCmdBridge=[IO.Path]::Combine($runtimeDir,'openclaw-upstream-portable.cmd')
if(Test-Path -LiteralPath $deprecatedCmdBridge -PathType Leaf){throw ('PORTABLE_OPENCLAW_DEPRECATED_CMD_BRIDGE_PRESENT: refusing deprecated cmd.exe bridge: '+$deprecatedCmdBridge)}
$openclaw=[pscustomobject][ordered]@{Path=$bridgePath;Directory=(Split-Path -Parent $bridgePath);Source='upstream-portable-powershell-bridge';OriginalPath=[string]$openClawOriginal.Path}
$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH=[string]$openclaw.Path
$portableRecoverySessionResolved=$true
$env:STREET_ADVISORY_PORTABLE_ROOT=$Root
$env:STREET_ADVISORY_HOME=[string]$usbSession.StreetRoot
$env:OPENCLAW_STATE_DIR=$activeOpenClawStateRoot
$baseOpenClawConfig=Join-Path $env:OPENCLAW_STATE_DIR 'openclaw.json'
if(-not(Test-Path -LiteralPath $baseOpenClawConfig -PathType Leaf)){throw ('Portable OpenClaw config was not found in the active disposable OpenClaw state: '+$baseOpenClawConfig)}
$env:OPENCLAW_CONFIG_PATH=$baseOpenClawConfig
# F130: OPENCLAW_STATE_DIR/OPENCLAW_CONFIG_PATH only override two specific paths.
# Without OPENCLAW_HOME, OpenClaw's internal path defaults (plugin installer cache,
# credentials, onboarding workspace) still fall back to the real Windows user
# profile's %USERPROFILE%\.openclaw -- i.e. host residue, on every launch, silently.
# Anchoring OPENCLAW_HOME to the same disposable state root closes that gap at the
# source instead of relying solely on post-hoc TEMP scavenging.
$env:OPENCLAW_HOME=$env:OPENCLAW_STATE_DIR
Set-StreetPortableStartupPhase -Phase 'host-executable-probes' -Message 'Executing bounded version probes for each bundled runtime after USB-authoritative state is bound, so host policy failures identify the exact executable without allowing runtime probes to touch host-local state.'
$executableProbes=@()
$executableProbes += Assert-StreetPortableExecutableReady -Name 'Ollama' -Path ([string]$ollama.Path) -Arguments @('--version') -TimeoutSeconds $executableProbeTimeoutSeconds
$openClawExecutableProbe=Assert-StreetPortableExecutableReady -Name 'OpenClaw' -Path ([string]$openclaw.Path) -Arguments @('--version') -TimeoutSeconds $executableProbeTimeoutSeconds
$openClawOriginalItem=Get-Item -LiteralPath ([string]$openClawOriginal.Path) -Force -ErrorAction Stop
$openClawExecutableProbe|Add-Member -NotePropertyName OriginalRuntimePath -NotePropertyValue ([IO.Path]::GetFullPath([string]$openClawOriginal.Path)) -Force
$openClawExecutableProbe|Add-Member -NotePropertyName OriginalRuntimeLength -NotePropertyValue ([int64]$openClawOriginalItem.Length) -Force
$openClawExecutableProbe|Add-Member -NotePropertyName OriginalRuntimeSha256 -NotePropertyValue ((Get-FileHash -LiteralPath ([string]$openClawOriginal.Path) -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()) -Force
$executableProbes += $openClawExecutableProbe
if($fullPortable){
    $portableNodePath=Join-Path $Root 'Runtime\Node\node.exe'
    $portablePythonPath=Join-Path $Root 'Runtime\Python\python.exe'
    $executableProbes += Assert-StreetPortableExecutableReady -Name 'Node' -Path $portableNodePath -Arguments @('--version') -TimeoutSeconds $executableProbeTimeoutSeconds
    $executableProbes += Assert-StreetPortableExecutableReady -Name 'Python' -Path $portablePythonPath -Arguments @('--version') -TimeoutSeconds $executableProbeTimeoutSeconds
}
# F103 crash recovery: a power loss while the 2026.9.2 core-only compatibility
# guard is active can leave the disposable local cache with its plugin index
# temporarily suppressed. Restore that exact guarded metadata before this launch
# performs any config/plugin inventory work. The USB master was never modified.
if($null -ne $openClawLocalSession){
    $portablePythonForGuard=Join-Path $Root 'Runtime\Python\python.exe'
    $guardRecovery=Restore-StreetPortableOpenClawCoreOnlyPluginIndexGuard -PortableRoot $Root -LocalRoot ([string]$openClawLocalSession.LocalRoot) -OpenClawStateRoot ([string]$openClawLocalSession.OpenClawRoot) -RuntimeDirectory $runtimeDir -PythonPath $portablePythonForGuard
    if($null -ne $guardRecovery.PSObject.Properties['restored'] -and [bool]$guardRecovery.restored){
        Write-Warning 'Portable startup: recovered an interrupted core-only plugin-index guard in the host-local OpenClaw cache; original plugin metadata was restored exactly before startup continued.'
    }
}
$executionProbePath=Join-Path $startupDiagnosticRoot 'EXECUTABLE-READINESS-LATEST.json'
[IO.File]::WriteAllText($executionProbePath,((($executableProbes|ConvertTo-Json -Depth 5)+[Environment]::NewLine)),(New-Object System.Text.UTF8Encoding($false)))
Write-Host ('HOST EXECUTABLES: READY | probes='+[string]$executableProbes.Count+' | diagnostic='+$executionProbePath) -ForegroundColor Green
Write-Host ('Mutable state: Street=USB DIRECT / DURABLE AUTHORITY | OpenClaw='+$(if($null -ne $openClawEphemeralSession){'DISPOSABLE HOST SESSION / NO SYNC'}elseif($null -ne $openClawLocalSession){'LEGACY LOCAL CACHE'}else{'USB DIRECT'})+' | active='+[string]$env:OPENCLAW_STATE_DIR+' | runtime=Street certified bundled OpenClaw/Node') -ForegroundColor Cyan
$configCommitJournalPath=Join-Path $Root '.portable-runtime/openclaw-config-commit.json'
[void](Repair-StreetPortableInterruptedOpenClawConfigCommit -PortableRoot $Root)
try{
$platform=Get-StreetHostPlatform
Write-Host ('Host platform: '+$platform+' | PowerShell='+[string](Get-StreetPowerShellExecutable)) -ForegroundColor Cyan
Write-Host ('Ollama runtime: '+[string]$ollama.Source+' | '+[string]$ollama.Path) -ForegroundColor Cyan
Write-Host ('OpenClaw runtime: '+[string]$openclaw.Source+' | '+[string]$openclaw.Path) -ForegroundColor Cyan
# F40: Ollama/OpenClaw execution was already proven by the bounded executable
# preflight above. Do not run duplicate unbounded --version commands here.
$python=Get-StreetPythonCommand
$pythonProbeArguments=@($python.Prefix)+@('-c','import pymupdf')
$pythonDependencyProbe=Invoke-StreetPortableCommandCapture -FilePath ([string]$python.Path) -Arguments $pythonProbeArguments -TimeoutSeconds $pythonDependencyTimeoutSeconds
if(-not[bool]$pythonDependencyProbe.Success){
    $pythonProbeDetail=([string]$pythonDependencyProbe.Output).Trim()
    if([string]::IsNullOrWhiteSpace($pythonProbeDetail)){$pythonProbeDetail='exit code '+[string]$pythonDependencyProbe.ExitCode}
    throw ('Portable PDF learning requires PyMuPDF in the selected Python. The bounded dependency probe failed: '+$pythonProbeDetail)
}

# ---------------------------------------------------------------------------
# F137: model tiers. The drive carries up to four models (data\model-tiers.json):
# T1 primary 8B 5-bit, T2 same 8B 4-bit, T3 4B 4-bit, T4 emergency 3B (no learning).
# The tier is chosen per computer and remembered on the drive in
# StreetAdvisoryData\config\model-tier-hosts.json. A computer moves down one tier
# after two slow speed checks in a row, or at once when its model fails to run.
# Only tiers that are actually installed on the drive are ever selected.
# ---------------------------------------------------------------------------
function Get-StreetPortableModelTierMemoryPath {param([string]$Root) return (Join-Path $Root 'StreetAdvisoryData\config\model-tier-hosts.json')}
function Get-StreetPortableModelTierHostKey {$n=[string]$env:COMPUTERNAME;if([string]::IsNullOrWhiteSpace($n)){$n='UNKNOWN'};return $n.ToUpperInvariant()}
function Read-StreetPortableModelTierMemory {
    param([string]$Root)
    $path=Get-StreetPortableModelTierMemoryPath -Root $Root
    $hosts=New-Object 'System.Collections.Generic.List[object]'
    if(Test-Path -LiteralPath $path -PathType Leaf){
        try{$raw=[IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop;foreach($h in @($raw.hosts)){if($null -ne $h -and -not[string]::IsNullOrWhiteSpace([string]$h.host)){$hosts.Add($h)}}}
        catch{Write-Warning ('Model tier memory was unreadable and will be rebuilt: '+$_.Exception.Message)}
    }
    return ,$hosts
}
function Save-StreetPortableModelTierMemory {
    param([string]$Root,$Hosts)
    $path=Get-StreetPortableModelTierMemoryPath -Root $Root
    $dir=Split-Path -Parent $path;if(-not(Test-Path -LiteralPath $dir -PathType Container)){[void](New-Item -ItemType Directory -Path $dir -Force)}
    $out=[pscustomobject][ordered]@{schemaVersion=1;note='Per-computer model tier for Street Advisory. mode=auto lets Street choose; T1-T4 forces a tier. Delete a computer entry to reset it.';updatedAt=(Get-Date).ToString('o');hosts=@($Hosts|ForEach-Object{$_})}
    Write-StreetJsonAtomic -Path $path -Object $out -Depth 8
}
function Get-StreetPortableModelTierEntry {
    param($Hosts,[string]$HostKey)
    foreach($h in $Hosts){if(([string]$h.host).ToUpperInvariant() -ceq $HostKey){
        foreach($pair in @(@('mode','auto'),@('currentTier','T1'),@('slowStreak',0),@('lastTokensPerSecond',0),@('lastMeasuredTier',''),@('lastMeasuredAt',''),@('lastFailure',''),@('history',@()))){if($null -eq $h.PSObject.Properties[$pair[0]]){$h|Add-Member -NotePropertyName $pair[0] -NotePropertyValue $pair[1] -Force}}
        return $h
    }}
    $entry=[pscustomobject][ordered]@{host=$HostKey;mode='auto';currentTier='T1';slowStreak=0;lastTokensPerSecond=0;lastMeasuredTier='';lastMeasuredAt='';lastFailure='';history=@()}
    $Hosts.Add($entry)
    return $entry
}
function Test-StreetPortableModelTagInstalled {
    param([string]$ModelsRoot,[string]$RuntimeModel)
    if([string]::IsNullOrWhiteSpace($ModelsRoot) -or [string]::IsNullOrWhiteSpace($RuntimeModel)){return $false}
    $name=$RuntimeModel;$tag='latest'
    if($RuntimeModel -match '^(?<n>[^:]+):(?<t>[^:]+)$'){$name=$Matches['n'];$tag=$Matches['t']}
    $relative=if($name -match '/'){$name.Replace('/','\')}else{'library\'+$name}
    return (Test-Path -LiteralPath (Join-Path $ModelsRoot ('manifests\registry.ollama.ai\'+$relative+'\'+$tag)) -PathType Leaf)
}
function Get-StreetPortableInstalledModelTiers {
    param([string]$ModelsRoot,[string]$PrimaryTag)
    $installed=[ordered]@{}
    $installed['T1']=Test-StreetPortableModelTagInstalled -ModelsRoot $ModelsRoot -RuntimeModel $PrimaryTag
    $catalog=$null;try{$catalog=Get-StreetAdvisoryModelTierCatalog}catch{$catalog=$null}
    foreach($id in @('T2','T3','T4')){
        $installed[$id]=$false
        if($null -eq $catalog){continue}
        $def=@($catalog.tiers|Where-Object{[string]$_.id -eq $id})|Select-Object -First 1
        if($null -ne $def -and $null -ne $def.profile){$installed[$id]=Test-StreetPortableModelTagInstalled -ModelsRoot $ModelsRoot -RuntimeModel ([string]$def.profile.runtimeModel)}
    }
    return $installed
}
function Get-StreetPortableNextLowerTier {
    param($Installed,[string]$Tier,[switch]$AllowEmergency)
    $order=@('T1','T2','T3','T4');$i=[Array]::IndexOf($order,$Tier)
    for($j=$i+1;$j -lt $order.Count;$j++){$candidate=$order[$j];if($candidate -eq 'T4' -and -not $AllowEmergency){continue};if([bool]$Installed[$candidate]){return $candidate}}
    return ''
}
function Select-StreetPortableModelTier {
    param([string]$Root,[string]$ModelsRoot,[string]$PrimaryTag,$HostProfile,[string]$ForcedTier='',[string]$ForcedReason='')
    $installed=Get-StreetPortableInstalledModelTiers -ModelsRoot $ModelsRoot -PrimaryTag $PrimaryTag
    $hosts=Read-StreetPortableModelTierMemory -Root $Root
    $entry=Get-StreetPortableModelTierEntry -Hosts $hosts -HostKey (Get-StreetPortableModelTierHostKey)
    $mode=([string]$entry.mode).Trim().ToUpperInvariant()
    $tier='T1';$reason='primary model'
    if(-not[string]::IsNullOrWhiteSpace($ForcedTier)){
        $tier=$ForcedTier;$reason=$ForcedReason
        # a smaller tier remembered for this computer (after a failure) still wins over the forced one
        $rememberedForced=([string]$entry.currentTier).Trim().ToUpperInvariant()
        if($rememberedForced -match '^T[1-4]$' -and [string]::CompareOrdinal($rememberedForced,$tier) -gt 0 -and [bool]$installed[$rememberedForced]){$tier=$rememberedForced;$reason=($ForcedReason+'; stepped down earlier: '+[string]$entry.lastFailure)}
    }
    elseif($mode -match '^T[1-4]$'){$tier=$mode;$reason='chosen for this computer with SET-STREET-MODEL-TIER'}
    else{
        $remembered=([string]$entry.currentTier).Trim().ToUpperInvariant()
        if($remembered -match '^T[1-4]$' -and $remembered -ne 'T1'){$tier=$remembered;$reason=('remembered for this computer: '+[string]$entry.lastFailure).Trim().TrimEnd(':')}
        if($tier -eq 'T1' -and [double]$HostProfile.RamGB -gt 0 -and [double]$HostProfile.RamGB -lt 12 -and [bool]$installed['T2']){$tier='T2';$reason=('this computer has '+[string]$HostProfile.RamGB+' GB RAM (under 12 GB)')}
    }
    if(-not [bool]$installed[$tier]){
        $fallback=Get-StreetPortableNextLowerTier -Installed $installed -Tier $tier -AllowEmergency:($tier -eq 'T4' -or -not[string]::IsNullOrWhiteSpace($ForcedTier))
        if([string]::IsNullOrWhiteSpace($fallback)){$fallback='T1'}
        $reason=($reason+'; '+$tier+' is not installed on the drive, using '+$fallback)
        $tier=$fallback
    }
    Save-StreetPortableModelTierMemory -Root $Root -Hosts $hosts
    return [pscustomobject]@{Tier=$tier;Reason=$reason;Installed=$installed;Mode=$mode}
}
function Update-StreetPortableModelTierAfterSpeedCheck {
    param([string]$Root,[string]$ModelsRoot,[string]$PrimaryTag,[string]$Tier,[double]$TokensPerSecond)
    try{
        $hosts=Read-StreetPortableModelTierMemory -Root $Root
        $entry=Get-StreetPortableModelTierEntry -Hosts $hosts -HostKey (Get-StreetPortableModelTierHostKey)
        $entry.lastTokensPerSecond=$TokensPerSecond;$entry.lastMeasuredTier=$Tier;$entry.lastMeasuredAt=(Get-Date).ToString('o')
        $entry.history=@(@($entry.history)+@([pscustomobject]@{tier=$Tier;tokensPerSecond=$TokensPerSecond;at=(Get-Date).ToString('o')})|Select-Object -Last 20)
        $message=''
        $definition=$null;try{$definition=Get-StreetAdvisoryModelTierDefinition -Tier $Tier}catch{}
        $minimum=if($null -ne $definition){[double]$definition.minTokensPerSecond}else{0}
        if(([string]$entry.mode).Trim().ToUpperInvariant() -eq 'AUTO' -and $TokensPerSecond -gt 0 -and $minimum -gt 0){
            if($TokensPerSecond -lt $minimum){$entry.slowStreak=[int]$entry.slowStreak+1}else{$entry.slowStreak=0}
            if([int]$entry.slowStreak -ge 2){
                $installed=Get-StreetPortableInstalledModelTiers -ModelsRoot $ModelsRoot -PrimaryTag $PrimaryTag
                $lower=Get-StreetPortableNextLowerTier -Installed $installed -Tier $Tier
                if(-not[string]::IsNullOrWhiteSpace($lower)){
                    $entry.currentTier=$lower;$entry.slowStreak=0
                    $entry.lastFailure=($Tier+' measured '+[string]$TokensPerSecond+' tokens/s twice, below its '+[string]$minimum+' minimum')
                    $message=('This computer is slow for model '+$Tier+' ('+[string]$TokensPerSecond+' tokens/s). Street will use the smaller '+$lower+' model from the next launch.')
                }
            }
        }
        Save-StreetPortableModelTierMemory -Root $Root -Hosts $hosts
        return $message
    }catch{Write-Warning ('Model tier speed record skipped: '+$_.Exception.Message);return ''}
}
function Register-StreetPortableModelTierFailure {
    param([string]$Root,[string]$ModelsRoot,[string]$PrimaryTag,[string]$Tier,[string]$Detail)
    try{
        $hosts=Read-StreetPortableModelTierMemory -Root $Root
        $entry=Get-StreetPortableModelTierEntry -Hosts $hosts -HostKey (Get-StreetPortableModelTierHostKey)
        if(([string]$entry.mode).Trim().ToUpperInvariant() -ne 'AUTO'){return ''}
        $installed=Get-StreetPortableInstalledModelTiers -ModelsRoot $ModelsRoot -PrimaryTag $PrimaryTag
        $lower=Get-StreetPortableNextLowerTier -Installed $installed -Tier $Tier -AllowEmergency
        if([string]::IsNullOrWhiteSpace($lower)){return ''}
        $shortDetail=[string]$Detail;if($shortDetail.Length -gt 200){$shortDetail=$shortDetail.Substring(0,200)}
        $entry.currentTier=$lower;$entry.slowStreak=0;$entry.lastFailure=($Tier+' failed to run: '+$shortDetail)
        Save-StreetPortableModelTierMemory -Root $Root -Hosts $hosts
        return $lower
    }catch{return ''}
}
    . (Join-Path $libRoot 'HostProfile.ps1')
    Set-StreetPortableStartupPhase -Phase 'host-profile' -Message 'Profiling destination host.'
    Write-Host 'Portable startup: profiling destination host and enforcing resource admission...' -ForegroundColor Cyan
    # F128: critical memory pressure gets one short bounded re-measure window; LOW memory continues at 16K.
    $hostAdmissionWaitSeconds=if($FocusedGatewayStreetCertification){12}else{20}
    $destinationHost=Wait-StreetHostCapabilityAdmission -MaxWaitSeconds $hostAdmissionWaitSeconds -SampleSeconds 4
    [System.IO.File]::WriteAllText((Join-Path $runtimeDir 'destination-host-profile.json'),($destinationHost|ConvertTo-Json -Depth 8)+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    Write-Host ('Destination host: '+(Get-StreetHostProfileSummary -HostProfile $destinationHost)) -ForegroundColor Cyan
    Write-Host ('Portable resource preflight: totalRAM='+[string]$destinationHost.RamGB+'GiB | availableRAM='+[string]$destinationHost.AvailableRamGB+'GiB | commitHeadroom='+[string]$destinationHost.CommitHeadroomGB+'GiB | runtimeClass='+[string]$destinationHost.RuntimeClass+' | memoryPressure='+[string]$destinationHost.MemoryPressureClass+' | admission='+[string]$destinationHost.AdmissionStatus) -ForegroundColor DarkCyan
    if([string]$destinationHost.MemoryPressureClass -eq 'LOW'){Write-Warning ('LOW MEMORY ADVISORY: '+[string]$destinationHost.ResourceReason+' Top memory consumers: '+(Get-StreetHostTopMemoryConsumersSummary -Top 5))}
    $script:StreetForcedModelTier='';$script:StreetForcedModelTierReason=''
    if($fullPortable -and [string]$destinationHost.AdmissionStatus -ne 'PASS'){
        # F137: a computer with too little RAM for the 8B model can still run a smaller
        # installed tier (T3 from 6 GB, emergency T4 from 4 GB) at an 8K context.
        $lowRam=[double]$destinationHost.RamGB
        $lowRamInstalled=$null;try{$lowRamInstalled=Get-StreetPortableInstalledModelTiers -ModelsRoot (Join-Path $Root 'OllamaModels') -PrimaryTag $(if(-not[string]::IsNullOrWhiteSpace([string]$manifest.requiredOllamaTag)){[string]$manifest.requiredOllamaTag}else{'deepseek:latest'})}catch{$lowRamInstalled=$null}
        if($lowRam -gt 0 -and $lowRam -lt [double]$destinationHost.MinimumFullPortableRamGB -and $null -ne $lowRamInstalled -and (($lowRam -ge 6 -and [bool]$lowRamInstalled['T3']) -or ($lowRam -ge 4 -and [bool]$lowRamInstalled['T4']))){
            $script:StreetForcedModelTier=if($lowRam -ge 6 -and [bool]$lowRamInstalled['T3']){'T3'}else{'T4'}
            $script:StreetForcedModelTierReason=('this computer has only '+[string]$lowRam+' GB RAM')
            $destinationHost.ContextCapTokens=8192
            Write-Warning ('LOW-RAM COMPUTER: '+[string]$destinationHost.ResourceReason+' Continuing on the smaller installed model tier '+$script:StreetForcedModelTier+' with an 8K context.')
        }else{
            throw ('HOST COMPATIBILITY: '+[string]$destinationHost.ResourceReason+' Top memory consumers: '+(Get-StreetHostTopMemoryConsumersSummary -Top 5))
        }
    }
    if([int]$destinationHost.ContextCapTokens -le 0){throw 'HOST COMPATIBILITY: destination host did not produce a usable context ceiling.'}
    $portableContextTokens=[Math]::Max(8192,[int]$portableReleaseProfile.AdaptiveStandardContextTokens)
    if([int]$destinationHost.ContextCapTokens -lt $portableContextTokens){$portableContextTokens=[int]$destinationHost.ContextCapTokens}
    $env:STREET_ADVISORY_HOST_CONTEXT_CAP=[string]$portableContextTokens
    Write-Host ('Host context ceiling ENFORCED: '+[string]$portableContextTokens+' tokens | Stage 2 conservative portable default; detected host maximum='+[string]$destinationHost.ContextCapTokens+'. '+[string]$destinationHost.ResourceReason) -ForegroundColor Yellow
    if([bool]$destinationHost.IsRaspberryPi){Write-Host 'Raspberry Pi host detected. Street Advisory uses the shared PowerShell controller through the Linux host adapter; model speed/acceleration remains hardware-runtime dependent.' -ForegroundColor Yellow}
    # F137: choose this session's model tier before the OpenClaw policy is prepared, so every
    # child (policy worker, Gateway, dashboard, learners) inherits the same model.
    $modelTierPrimaryTag=if(-not[string]::IsNullOrWhiteSpace([string]$manifest.requiredOllamaTag)){[string]$manifest.requiredOllamaTag}else{'deepseek:latest'}
    $modelTierModelsRoot=Join-Path $Root 'OllamaModels'
    $modelTierSelection=$null
    try{
        $modelTierSelection=Select-StreetPortableModelTier -Root $Root -ModelsRoot $modelTierModelsRoot -PrimaryTag $modelTierPrimaryTag -HostProfile $destinationHost -ForcedTier $script:StreetForcedModelTier -ForcedReason $script:StreetForcedModelTierReason
    }catch{Write-Warning ('Model tier selection failed; using the primary model. '+$_.Exception.Message)}
    $env:STREET_ADVISORY_MODEL_TIER=if($null -ne $modelTierSelection){[string]$modelTierSelection.Tier}else{'T1'}
    $env:STREET_ADVISORY_MODEL_TIER_REASON=if($null -ne $modelTierSelection){[string]$modelTierSelection.Reason}else{'primary model'}
    $activeTierProfile=Get-StreetAdvisoryActiveModelProfile
    if([string]$activeTierProfile.Tier -ne 'T1'){
        if([int]$activeTierProfile.ContextTokens -lt $portableContextTokens){$portableContextTokens=[int]$activeTierProfile.ContextTokens;$env:STREET_ADVISORY_HOST_CONTEXT_CAP=[string]$portableContextTokens}
        Write-Warning ('MODEL TIER '+[string]$activeTierProfile.Tier+': using '+[string]$activeTierProfile.RuntimeModel+' ('+[string]$activeTierProfile.TierLabel+') because '+[string]$env:STREET_ADVISORY_MODEL_TIER_REASON+'.'+$(if(-not[bool]$activeTierProfile.LearningAllowed){' LEARNING IS OFF on this emergency tier; chat still works.'}else{''}))
    }else{
        Write-Host ('Model tier T1: primary model '+$modelTierPrimaryTag+' | '+[string]$env:STREET_ADVISORY_MODEL_TIER_REASON) -ForegroundColor Cyan
    }
    $ollamaServer=$null;$ollamaIdentity=$null
    $env:STREET_ADVISORY_PORTABLE_SESSION=$runtimeDir
    $env:OPENCLAW_GATEWAY_PORT='18790'
    if($FocusedGatewayStreetCertification){
        [void](Assert-StreetPortableCertificationInferenceLaneReady -Phase 'early focused preflight')
        Write-Host ('FOCUSED RETEST: inference lane/mutex preflight PASS before policy/Gateway startup | remaining budget='+[string](Get-StreetFocusedRetestRemainingSeconds)+'s.') -ForegroundColor Green
    }
    Set-StreetPortableStartupPhase -Phase 'launcher-ownership' -Message 'Establishing native launcher ownership identity.'
    Write-Host 'Portable startup: establishing native launcher ownership identity...' -ForegroundColor Cyan
    $ownerSnapshot=Get-StreetProcessIdentitySnapshot -ProcessId $PID;if(-not [bool]$ownerSnapshot.Alive){throw 'Could not establish portable launcher process identity.'};$sessionRecord=[pscustomobject]@{ownerPid=$PID;ownerStartTicks=[int64]$ownerSnapshot.StartTicks;gatewayPort=18790;openclawPath=[string]$openclaw.Path;openclawOriginalPath=[string]$openClawOriginal.Path;openClawMode=$(if($null -ne $openClawEphemeralSession){'disposable-host-session'}elseif($null -ne $openClawLocalSession){'legacy-local-cache'}else{'upstream-usb-portable'});portableRoot=$Root;portableStateRoot=$Root;streetStateRoot=$env:STREET_ADVISORY_HOME;openClawStateRoot=$env:OPENCLAW_STATE_DIR;openClawEphemeralSessionId=$(if($null -ne $openClawEphemeralSession){[string]$openClawEphemeralSession.SessionId}else{''});portableInstanceId=[string]$manifest.portableInstanceId}
    Write-StreetJsonAtomic -Path (Join-Path $runtimeDir 'session.json') -Object $sessionRecord
    Set-StreetPortableStartupPhase -Phase 'openclaw-config' -Message 'Preparing isolated OpenClaw configuration.'
    Write-Host 'Portable startup: preparing isolated OpenClaw configuration...' -ForegroundColor Cyan
    $sessionConfig=Join-Path $runtimeDir 'openclaw-session-prepolicy-candidate.json' # F32: all launch-time OpenClaw mutation is isolated until bundled validation passes.
    $configObject=Read-StreetOpenClawConfigObject -Path $baseOpenClawConfig
    # F39: normalize deterministic legacy schema debris in-memory before any path,
    # gateway, channel, or model mutation touches the isolated launch candidate.
    # The bundled OpenClaw validator remains authoritative before commit.
    [void](Repair-StreetOpenClawLegacySchemaShapes -Config $configObject -RemoveInvalidOptionalSelectors)
    # F40: openclaw.json is intentionally excluded from generic raw-state rebasing.
    # Rebase only Street-owned workspace/agentDir fields from proven historical
    # portable roots (for example the observed D: -> E: move), then apply the
    # original OpenClaw-source mapping, and only then enforce current-root containment.
    $configObject=Update-StreetPortableOpenClawConfigPathsFromKnownPortableRoots -Config $configObject -PortableRoot $Root -KnownPortableRoots @($portableLocation.KnownPriorRoots)
    if($null -ne $openClawEphemeralSession){
        $configObject=Update-StreetPortableOpenClawConfigPathsForDisposableSession -Config $configObject -UsbOpenClawStateRoot (Join-Path $Root 'OpenClawState') -DisposableOpenClawStateRoot $env:OPENCLAW_STATE_DIR -StreetStateRoot $env:STREET_ADVISORY_HOME
    }
    if([bool]$manifest.includedOpenClawState -and $null -ne $manifest.PSObject.Properties['sourceOpenClawState'] -and -not[string]::IsNullOrWhiteSpace([string]$manifest.sourceOpenClawState)){
        $configObject=Update-StreetPortableOpenClawConfigPaths -Config $configObject -SourceStateRoot ([string]$manifest.sourceOpenClawState) -PortableStateRoot $env:OPENCLAW_STATE_DIR -SourceStreetRoot $env:STREET_ADVISORY_HOME -PortableStreetRoot $env:STREET_ADVISORY_HOME
    }
    $configObject=Update-StreetPortableOpenClawConfigPaths -Config $configObject -SourceStateRoot $env:OPENCLAW_STATE_DIR -PortableStateRoot $env:OPENCLAW_STATE_DIR -SourceStreetRoot $env:STREET_ADVISORY_HOME -PortableStreetRoot $env:STREET_ADVISORY_HOME -RequireContainedPaths
    if($null -eq $configObject.gateway){$configObject|Add-Member -NotePropertyName gateway -NotePropertyValue ([pscustomobject]@{})}
    Set-StreetObjectProperty -Object $configObject.gateway -Name port -Value 18790 | Out-Null
    Set-StreetObjectProperty -Object $configObject.gateway -Name bind -Value 'loopback' | Out-Null
    Set-StreetObjectProperty -Object $configObject.gateway -Name mode -Value 'local' | Out-Null
    # F123: portable operator traffic uses OpenClaw's private loopback HTTP agent
    # surface. It is the same Gateway agent runtime as `openclaw agent`, but does
    # not require persisting machine/device pairing identity across disposable
    # OpenClaw sessions. The Gateway itself still binds only to loopback.
    if($null -eq $configObject.gateway.PSObject.Properties['http'] -or $null -eq $configObject.gateway.http){Set-StreetObjectProperty -Object $configObject.gateway -Name http -Value ([pscustomobject]@{})|Out-Null}
    if($null -eq $configObject.gateway.http.PSObject.Properties['endpoints'] -or $null -eq $configObject.gateway.http.endpoints){Set-StreetObjectProperty -Object $configObject.gateway.http -Name endpoints -Value ([pscustomobject]@{})|Out-Null}
    if($null -eq $configObject.gateway.http.endpoints.PSObject.Properties['chatCompletions'] -or $null -eq $configObject.gateway.http.endpoints.chatCompletions){Set-StreetObjectProperty -Object $configObject.gateway.http.endpoints -Name chatCompletions -Value ([pscustomobject]@{})|Out-Null}
    Set-StreetObjectProperty -Object $configObject.gateway.http.endpoints.chatCompletions -Name enabled -Value $true|Out-Null
    $env:STREET_ADVISORY_PORTABLE_GATEWAY_HTTP='1'
    $env:STREET_ADVISORY_PORTABLE_GATEWAY_HTTP_URL='http://127.0.0.1:18790/v1/chat/completions'
    # A copied Telegram/Discord/etc account must not start a second poller.
    if($null -ne $configObject.channels){foreach($channel in $configObject.channels.PSObject.Properties){if($channel.Value -is [pscustomobject]){Set-StreetObjectProperty -Object $channel.Value -Name enabled -Value $false|Out-Null}}}
    if([bool]$manifest.includedOllamaModels){
        $env:OLLAMA_MODELS=Join-Path $Root 'OllamaModels'
        $portablePort=if($null -ne $manifest.portableOllamaPort){[int]$manifest.portableOllamaPort}else{11435}
        if($portablePort -ne 11435){throw 'Unsupported portable Ollama port; expected 11435.'}
        $env:OLLAMA_HOST='127.0.0.1:11435';$portableBaseUrl='http://127.0.0.1:11435'
        if($null -ne $configObject.models -and $null -ne $configObject.models.providers -and $null -ne $configObject.models.providers.ollama){
            $portableOllamaProvider=$configObject.models.providers.ollama
            Set-StreetObjectProperty -Object $portableOllamaProvider -Name 'baseUrl' -Value $portableBaseUrl
            Set-StreetObjectProperty -Object $portableOllamaProvider -Name 'api' -Value 'ollama'
            Set-StreetObjectProperty -Object $portableOllamaProvider -Name 'apiKey' -Value 'ollama-local'
        }else{throw 'OpenClaw config does not contain models.providers.ollama; portable model routing cannot be isolated safely.'}
        Write-StreetJsonAtomic -Path $sessionConfig -Object $configObject -Depth 64
        $env:OPENCLAW_CONFIG_PATH=$sessionConfig
    $portableReleaseProfile=Get-StreetAdvisoryBaseReleaseProfile
    $policyValidationBaseSeconds=[Math]::Max(30,[int]$portableReleaseProfile.OpenClawConfigValidationTimeoutSeconds)
    $policyValidationTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds $policyValidationBaseSeconds -TimingScale $hostTimingScale -MaximumSeconds 300
    $policyParentTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds ($policyValidationBaseSeconds+60) -TimingScale $hostTimingScale -MaximumSeconds 660
    if($FocusedGatewayStreetCertification){$policyValidationTimeoutSeconds=[Math]::Min(150,$policyValidationTimeoutSeconds);$policyParentTimeoutSeconds=[Math]::Min(180,$policyParentTimeoutSeconds);$policyParentTimeoutSeconds=Get-StreetFocusedRetestTimeoutSeconds -RequestedSeconds $policyParentTimeoutSeconds -ReserveSeconds 480 -MinimumSeconds 60 -Phase 'runtime policy';$policyValidationTimeoutSeconds=[Math]::Min($policyValidationTimeoutSeconds,[Math]::Max(30,$policyParentTimeoutSeconds-20))}
    Set-StreetPortableStartupPhase -Phase 'runtime-policy' -Message ('Preparing and validating required OpenClaw runtime policy with a '+[string]$policyParentTimeoutSeconds+'-second parent deadline.')
    Write-Host ('Portable startup: preparing required OpenClaw runtime policy ('+[string]$policyParentTimeoutSeconds+'s max; validator '+[string]$policyValidationTimeoutSeconds+'s)...') -ForegroundColor Cyan
    $policyWorkerPath=Join-Path $appRoot 'tools/workers/INVOKE-STREET-PORTABLE-POLICY-WORKER.ps1'
    $policyInputPath=Join-Path $runtimeDir 'policy-input-openclaw.json'
    $policyOutputPath=Join-Path $runtimeDir 'openclaw-session-policy-output.json'
    $policyResultPath=Join-Path $runtimeDir 'policy-sync-result.json'
    $policyProgressPath=Join-Path $runtimeDir 'policy-sync-progress.json'
    Copy-Item -LiteralPath $sessionConfig -Destination $policyInputPath -Force -ErrorAction Stop
    $policyRun=Invoke-StreetPortableBoundedWorker -ScriptPath $policyWorkerPath -Arguments @('-PackRoot',$appRoot,'-InputConfigPath',$policyInputPath,'-OutputConfigPath',$policyOutputPath,'-ResultPath',$policyResultPath,'-ProgressPath',$policyProgressPath,'-ValidationTimeoutSeconds',[string]$policyValidationTimeoutSeconds) -ProgressPath $policyProgressPath -ResultPath $policyResultPath -TimeoutSeconds $policyParentTimeoutSeconds -Description 'runtime-policy worker' -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId) -MediaIdentityCheckIntervalSeconds $mediaIdentityCheckIntervalSeconds -NoticeIntervalSeconds $mediaIdentityCheckIntervalSeconds
    $policyReady=$false;$policyFailureDetail=''
    if([bool]$policyRun.TimedOut){
        $lastPolicyName=if($null -ne $policyRun.LastProgress){[string]$policyRun.LastProgress.phase}else{'unknown'}
        $policyFailureDetail='Policy preparation exceeded the '+[string]$policyParentTimeoutSeconds+'-second parent deadline; last worker phase='+$lastPolicyName+'.'
        Write-Warning ('Portable startup: policy preparation exceeded '+[string]$policyParentTimeoutSeconds+' seconds at phase '+$lastPolicyName+'; portable startup will stop before Gateway launch.')
    }elseif([int]$policyRun.ExitCode -eq 0 -and (Test-Path -LiteralPath $policyOutputPath -PathType Leaf)){
        try{
            $preparedPolicy=[System.IO.File]::ReadAllText($policyOutputPath,[System.Text.Encoding]::UTF8)
            if([string]::IsNullOrWhiteSpace($preparedPolicy)){throw 'Policy worker produced an empty config.'}
            # Do not mutate the authoritative USB config yet. The candidate must first
            # survive the private Gateway /startupz and runtime handoff using these exact
            # bytes. This replaces the repeatedly hanging full CLI validator with actual
            # bounded runtime acceptance while preserving rollback-by-noncommit on failure.
            $env:OPENCLAW_CONFIG_PATH=$policyOutputPath
            $policyReady=$true
            Write-Host 'Portable startup: structurally verified policy candidate staged; authoritative USB config remains unchanged until private Gateway/runtime acceptance.' -ForegroundColor Green
        }catch{$policyFailureDetail='Policy worker output was not accepted for runtime proof: '+$_.Exception.Message;Write-Warning ('Portable startup: policy worker output was not accepted for runtime proof. '+$_.Exception.Message)}
    }else{
        $policyDetail=if($null -ne $policyRun.Result){[string]$policyRun.Result.Detail}else{'worker exit '+[string]$policyRun.ExitCode}
        $policyFailureDetail=$policyDetail
        Write-Warning ('Portable startup: required runtime policy was not verified. '+$policyDetail)
    }
    if(-not $policyReady){
        if([string]::IsNullOrWhiteSpace($policyFailureDetail)){$policyFailureDetail='Required runtime policy did not produce a verified config.'}
        throw ('Portable startup stopped before Gateway launch because required OpenClaw runtime policy is not verified. '+$policyFailureDetail)
    }
        Set-StreetPortableStartupPhase -Phase 'ollama-start' -Message 'Starting private Street-owned Ollama on 127.0.0.1:11435.'
        # Intel Iris Xe needs its integrated Vulkan device explicitly enabled.
        # Preserve default backend selection on hosts with a dedicated GPU.
        $preferIntelXeVulkan=([string]$destinationHost.AccelerationClass -eq 'INTEGRATED/INTEL' -and @($destinationHost.GpuNames|Where-Object{[string]$_ -match '(?i)Intel.*Iris.*Xe'}).Count -gt 0)
        if($preferIntelXeVulkan){Write-Host 'Portable Ollama: Intel Iris Xe detected; attempting its verified Vulkan backend before CPU recovery.' -ForegroundColor Cyan}
        Write-Host 'Portable startup: starting private Street-owned Ollama on 127.0.0.1:11435...' -ForegroundColor Cyan
        $ollamaIdentity=Start-StreetPortableOwnedOllama -OllamaExecutable ([string]$ollama.Path) -WorkingDirectory $runtimeDir -ProfileRoot $ollamaProfileRoot -OllamaBaseUrl $portableBaseUrl -PreferIntelVulkan:$preferIntelXeVulkan
        # F124: publish the exact private Ollama process identity to the monitored
        # agent-turn guard. Portable inference must validate Street's owned 11435
        # server, not machine-global Ollama processes on unrelated ports.
        $env:STREET_ADVISORY_PORTABLE_OLLAMA_PID=[string]$ollamaIdentity.pid
        $env:STREET_ADVISORY_PORTABLE_OLLAMA_START_UTC=[string]$ollamaIdentity.startUtc
        $env:STREET_ADVISORY_PORTABLE_OLLAMA_BINDING=[string]$ollamaIdentity.networkBinding
        Write-StreetJsonAtomic -Path (Join-Path $runtimeDir 'ollama-process.json') -Object $ollamaIdentity
        $requiredTag=if(-not[string]::IsNullOrWhiteSpace([string]$manifest.requiredOllamaTag)){[string]$manifest.requiredOllamaTag}else{'deepseek:latest'}
        # F137: the session's model tier decides which installed model is loaded and proven.
        if([string]$env:STREET_ADVISORY_MODEL_TIER -match '^T[2-4]$'){$requiredTag=[string](Get-StreetAdvisoryActiveModelProfile).RuntimeModel}
        if($FocusedGatewayStreetCertification){
            $ollamaReadyTimeoutSeconds=Get-StreetFocusedRetestTimeoutSeconds -RequestedSeconds $ollamaReadyTimeoutSeconds -ReserveSeconds 360 -MinimumSeconds 30 -Phase 'private Ollama readiness'
            # The focused gate should detect an unresponsive GPU backend promptly,
            # leaving time for the existing owned recovery attempt and model proof.
            $firstReadinessCap=if($preferIntelXeVulkan){85}else{60}
            $ollamaReadyTimeoutSeconds=[Math]::Min($firstReadinessCap,$ollamaReadyTimeoutSeconds)
        }
        Set-StreetPortableStartupPhase -Phase 'ollama-readiness' -Message ('Waiting up to '+[string]$ollamaReadyTimeoutSeconds+' seconds for the Street-owned Ollama API/model tag.')
        try{
            [void](Wait-StreetPortableOwnedOllamaReady -OllamaBaseUrl $portableBaseUrl -RequiredModel $requiredTag -Record $ollamaIdentity -TimeoutSeconds $ollamaReadyTimeoutSeconds -ModelsRoot ([string]$env:OLLAMA_MODELS) -ProbeTimeoutSeconds $ollamaProbeTimeoutSeconds -ModelListGraceSeconds $ollamaModelListGraceSeconds -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId) -MediaIdentityCheckIntervalSeconds $mediaIdentityCheckIntervalSeconds)
        }catch{
            # v25.3: one bounded clean restart is allowed when the owned Ollama process
            # stays alive but never exposes its API.  Never adopt an unowned listener.
            $firstOllamaError=$_.Exception.Message
            # Retry with CPU only when the process is alive but GPU/bootstrap
            # discovery has left /api/version unresponsive. Other errors keep
            # their existing normal-restart behavior.
            $cpuOnlyRecovery=($firstOllamaError -match 'STREET_PORTABLE_OLLAMA_NOT_READY:.*apiReady=False')
            Write-Warning ('Portable startup: first private Ollama readiness attempt failed; performing one identity-safe clean restart. '+$firstOllamaError)
            if($cpuOnlyRecovery){Write-Warning 'Portable Ollama: API never became ready; retrying owned child in CPU-only mode to bypass stalled GPU discovery.'}
            [void](Stop-StreetPortableOwnedOllama -Record $ollamaIdentity -OllamaBaseUrl $portableBaseUrl)
            [void](Assert-StreetPortableOwnedOllamaQuiescent -Record $ollamaIdentity -Port 11435)
            [void](Assert-StreetPortableMediaIdentity -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId))
            $ollamaIdentity=Start-StreetPortableOwnedOllama -OllamaExecutable ([string]$ollama.Path) -WorkingDirectory $runtimeDir -ProfileRoot $ollamaProfileRoot -OllamaBaseUrl $portableBaseUrl -CpuOnly:$cpuOnlyRecovery -PreferIntelVulkan:$preferIntelXeVulkan
            $env:STREET_ADVISORY_PORTABLE_OLLAMA_PID=[string]$ollamaIdentity.pid
            $env:STREET_ADVISORY_PORTABLE_OLLAMA_START_UTC=[string]$ollamaIdentity.startUtc
            $env:STREET_ADVISORY_PORTABLE_OLLAMA_BINDING=[string]$ollamaIdentity.networkBinding
            Write-StreetJsonAtomic -Path (Join-Path $runtimeDir 'ollama-process.json') -Object $ollamaIdentity
            if($FocusedGatewayStreetCertification){$ollamaReadyTimeoutSeconds=Get-StreetFocusedRetestTimeoutSeconds -RequestedSeconds $ollamaReadyTimeoutSeconds -ReserveSeconds 360 -MinimumSeconds 30 -Phase 'private Ollama recovery readiness'}
            [void](Wait-StreetPortableOwnedOllamaReady -OllamaBaseUrl $portableBaseUrl -RequiredModel $requiredTag -Record $ollamaIdentity -TimeoutSeconds $ollamaReadyTimeoutSeconds -ModelsRoot ([string]$env:OLLAMA_MODELS) -ProbeTimeoutSeconds $ollamaProbeTimeoutSeconds -ModelListGraceSeconds $ollamaModelListGraceSeconds -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId) -MediaIdentityCheckIntervalSeconds $mediaIdentityCheckIntervalSeconds)
            Write-Host 'Portable startup: private Ollama recovered after one clean owned-process restart.' -ForegroundColor Yellow
        }
        $smokeTimeoutSeconds=600
        if($FocusedGatewayStreetCertification){
            $smokeTimeoutSeconds=Get-StreetFocusedRetestTimeoutSeconds -RequestedSeconds 150 -ReserveSeconds 360 -MinimumSeconds 90 -Phase 'model prewarm'
            Set-StreetPortableStartupPhase -Phase 'ollama-inference-prewarm' -Message ('Prewarming '+$requiredTag+' with a bounded '+[string]$smokeTimeoutSeconds+'-second real generation before Gateway startup.')
            Write-Host ('FOCUSED RETEST: prewarming '+$requiredTag+' before Gateway startup ('+[string]$smokeTimeoutSeconds+'s max). A cold-load timeout will step this computer down one installed model tier and request one clean focused relaunch.') -ForegroundColor Cyan
        }else{
            Set-StreetPortableStartupPhase -Phase 'ollama-inference-smoke' -Message ('Proving a real '+[string]$portableContextTokens+'-token generation with a 600-second cold-load ceiling.')
        }
        $ollamaProofWorker=Join-Path $appRoot 'tools/workers/INVOKE-STREET-PORTABLE-OLLAMA-PROOF-WORKER.ps1'
        try{
            $smoke=Invoke-StreetPortableOllamaGenerationProof -OllamaBaseUrl $portableBaseUrl -RequiredModel $requiredTag -RuntimeDirectory $runtimeDir -WorkerScriptPath $ollamaProofWorker -ContextTokens $portableContextTokens -TimeoutSeconds $smokeTimeoutSeconds -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId) -MediaIdentityCheckIntervalSeconds $mediaIdentityCheckIntervalSeconds
        }catch{
            $tierFallback=''
            $modelFailurePattern='STREET_PORTABLE_OLLAMA_(INFERENCE_FAILED|INFERENCE_WORKER_EXIT|EMPTY_RESPONSE)'
            if($FocusedGatewayStreetCertification){$modelFailurePattern='STREET_PORTABLE_OLLAMA_(?:COLD_LOAD_TIMEOUT|INFERENCE_FAILED|INFERENCE_WORKER_EXIT|EMPTY_RESPONSE)'}
            if($_.Exception.Message -match $modelFailurePattern){$tierFallback=Register-StreetPortableModelTierFailure -Root $Root -ModelsRoot (Join-Path $Root 'OllamaModels') -PrimaryTag $(if(-not[string]::IsNullOrWhiteSpace([string]$manifest.requiredOllamaTag)){[string]$manifest.requiredOllamaTag}else{'deepseek:latest'}) -Tier ([string]$env:STREET_ADVISORY_MODEL_TIER) -Detail $_.Exception.Message}
            if(-not[string]::IsNullOrWhiteSpace($tierFallback)){
                Write-Warning ('MODEL TIER FALLBACK: '+$requiredTag+' was too slow or failed on this computer. The next clean launch will use '+$tierFallback+'.')
                if($FocusedGatewayStreetCertification){Write-Host ('FOCUSED_MODEL_TIER_FALLBACK_REQUIRED: '+$tierFallback) -ForegroundColor Yellow}
            }
            throw
        }
        $smokeTokensPerSecond=0.0;try{if($null -ne $smoke.PSObject.Properties['TokensPerSecond']){$smokeTokensPerSecond=[double]$smoke.TokensPerSecond}}catch{}
        if($FocusedGatewayStreetCertification){Write-Host ('FOCUSED RETEST: model prewarm PASS | model '+$requiredTag+' | generation '+[string]$smoke.ElapsedSeconds+'s | speed '+$(if($smokeTokensPerSecond -gt 0){[string]$smokeTokensPerSecond+' tokens/s'}else{'not measured'})) -ForegroundColor Green}
        else{Write-Host ('Portable startup: private Ollama ready and inference-proven at '+[string]$portableContextTokens+' tokens | model '+$requiredTag+' | generation '+[string]$smoke.ElapsedSeconds+'s | speed '+$(if($smokeTokensPerSecond -gt 0){[string]$smokeTokensPerSecond+' tokens/s'}else{'not measured'})) -ForegroundColor Green}
        $env:STREET_ADVISORY_MODEL_TOKENS_PER_SECOND=[string]$smokeTokensPerSecond
        if($smokeTokensPerSecond -gt 0){
            $tierMessage=Update-StreetPortableModelTierAfterSpeedCheck -Root $Root -ModelsRoot (Join-Path $Root 'OllamaModels') -PrimaryTag $(if(-not[string]::IsNullOrWhiteSpace([string]$manifest.requiredOllamaTag)){[string]$manifest.requiredOllamaTag}else{'deepseek:latest'}) -Tier ([string]$env:STREET_ADVISORY_MODEL_TIER) -TokensPerSecond $smokeTokensPerSecond
            if(-not[string]::IsNullOrWhiteSpace($tierMessage)){Write-Warning ('MODEL TIER: '+$tierMessage)}
        }
    }else{
        throw 'This copy has no private model store. Re-export with Ollama models for standalone operation.'
    }
    if($FocusedGatewayStreetCertification){
        $contextRefreshReady=$false
        $env:STREET_ADVISORY_PORTABLE_CONTEXT_READY='0'
        $env:STREET_ADVISORY_PORTABLE_CONTEXT_REFRESH_STATUS='FOCUSED-SKIP'
        Write-Host 'FOCUSED RETEST: skipping managed-context refresh; previously staged USB agent context is used unchanged.' -ForegroundColor Yellow
    }else{
        Set-StreetPortableStartupPhase -Phase 'agent-context' -Message ('Refreshing managed agent context with a '+[string]$contextParentTimeoutSeconds+'-second adaptive parent deadline.')
        Write-Host ('Portable startup: refreshing managed agent context ('+[string]$contextParentTimeoutSeconds+'s max)...') -ForegroundColor Cyan
        $contextWorkerPath=Join-Path $appRoot 'tools/workers/INVOKE-STREET-PORTABLE-CONTEXT-WORKER.ps1'
        $contextResultPath=Join-Path $runtimeDir 'context-sync-result.json'
        $contextProgressPath=Join-Path $runtimeDir 'context-sync-progress.json'
        $contextRun=Invoke-StreetPortableBoundedWorker -ScriptPath $contextWorkerPath -Arguments @('-PackRoot',$appRoot,'-ResultPath',$contextResultPath,'-ProgressPath',$contextProgressPath) -ProgressPath $contextProgressPath -ResultPath $contextResultPath -TimeoutSeconds $contextParentTimeoutSeconds -Description 'managed-context worker' -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId) -MediaIdentityCheckIntervalSeconds $mediaIdentityCheckIntervalSeconds -NoticeIntervalSeconds $mediaIdentityCheckIntervalSeconds
        $contextRefreshReady=$false
        if([bool]$contextRun.TimedOut){
            Write-Warning ('Portable startup: context refresh exceeded '+[string]$contextParentTimeoutSeconds+' seconds; continuing with previously staged managed context. The controller system prompts remain authoritative.')
        }elseif([int]$contextRun.ExitCode -eq 0 -and $null -ne $contextRun.Result){
            $contextRefreshReady=[bool]$contextRun.Result.Success
            if($contextRefreshReady){Write-Host 'Portable startup: managed agent context refresh complete.' -ForegroundColor Green}else{Write-Warning 'Portable startup: managed context refresh returned incomplete; continuing with previously staged managed context.'}
        }else{
            $contextDetail=if($null -ne $contextRun.Result){[string]$contextRun.Result.Detail}else{'worker exit '+[string]$contextRun.ExitCode}
            Write-Warning ('Portable startup: managed context refresh did not complete; continuing with previously staged managed context. '+$contextDetail)
        }
        $env:STREET_ADVISORY_PORTABLE_CONTEXT_READY=$(if($contextRefreshReady){'1'}else{'0'})
        $env:STREET_ADVISORY_PORTABLE_CONTEXT_REFRESH_STATUS=$(if($contextRefreshReady){'READY'}else{'DEFERRED'})
    }
    Set-StreetPortableStartupPhase -Phase 'portable-capability-audit' -Message 'Auditing OpenClaw config for host-bound filesystem and SecretRef dependencies.'
    $portableConfigObject=Read-StreetOpenClawConfigObject -Path ([string]$env:OPENCLAW_CONFIG_PATH)
    $capabilityAudit=Test-StreetPortableOpenClawConfigPortability -Config $portableConfigObject -PortableRoot $Root -OpenClawStateRoot ([string]$env:OPENCLAW_STATE_DIR)
    if(-not[bool]$capabilityAudit.Success){throw ('PORTABLE_CONFIG_CRITICAL_HOST_DEPENDENCY: '+(@($capabilityAudit.Critical) -join ' | '))}
    if(@($capabilityAudit.Optional).Count -gt 0){Write-Warning ('PORTABLE CONFIG DEGRADED: optional host-bound references were found and will not block local AI. '+(@($capabilityAudit.Optional) -join ' | '))}

    # OpenClaw documents that existing managed worktrees keep their recorded
    # absolute paths when worktreeRoot/state moves. Never edit that registry here.
    # When this appliance has moved, ask OpenClaw for a bounded read-only listing
    # and fail only when it positively proves a record still points at an old USB
    # root. If the optional command itself is unavailable, warn and leave state
    # untouched rather than making up a database migration.
    if(-not $FocusedGatewayStreetCertification){
        if(@($portableLocation.KnownPriorRoots).Count -gt 0){
            Set-StreetPortableStartupPhase -Phase 'openclaw-worktree-preflight' -Message 'Checking OpenClaw managed-worktree registry for stale portable paths.'
            $worktreeProbe=Invoke-StreetPortableCommandCapture -FilePath ([string]$openclaw.Path) -Arguments @('worktrees','list','--json') -TimeoutSeconds $worktreeProbeTimeoutSeconds
            if([bool]$worktreeProbe.Success){
                try{$worktreeRegistry=([string]$worktreeProbe.StdOut)|ConvertFrom-Json -ErrorAction Stop}
                catch{throw ('OPENCLAW_MANAGED_WORKTREE_REGISTRY_UNREADABLE: worktrees list succeeded but did not return valid JSON. '+$_.Exception.Message)}
                $staleWorktreeRoots=@(Find-StreetPortableHistoricRootReferences -Value $worktreeRegistry -KnownPortableRoots @($portableLocation.KnownPriorRoots))
                if($staleWorktreeRoots.Count -gt 0){
                    throw ('OPENCLAW_MANAGED_WORKTREE_STALE_PORTABLE_PATH: OpenClaw has registered managed-worktree state that still references prior portable root(s): '+($staleWorktreeRoots -join ', ')+'. Street will not rewrite OpenClaw registry/database state. Use OpenClaw worktree cleanup/restore tools while the original path is available, then retry.')
                }
                Write-Host 'Portable startup: OpenClaw managed-worktree registry contains no proven stale portable-root references.' -ForegroundColor Green
            }else{
                Write-Warning ('Portable startup: optional OpenClaw managed-worktree portability preflight is UNKNOWN; registry listing was unavailable and no registry/database mutation was attempted. '+([string]$worktreeProbe.Output).Trim())
            }
        }
    }else{Write-Host 'FOCUSED RETEST: skipping unrelated managed-worktree registry probe.' -ForegroundColor Yellow}


    # Gateway control remains child-supervised. Both controller and parent deadlines are derived
    # from the bounded USB timing profile so slow removable media gets more time without unbounded waits.
    # If OpenClaw positively reports a managed-plugin peer-link failure, normal portable startup
    # never mutates plugin packages on the live USB. Quarantine only the isolated session config
    # and retry Gateway exactly once; authoritative config and plugin registry remain unchanged.
    Set-StreetPortableStartupPhase -Phase 'openclaw-gateway' -Message ('Starting private OpenClaw gateway with adaptive '+[string]$gatewayParentTimeoutSeconds+'-second parent deadline; controller '+[string]$gatewayControlTimeoutSeconds+' seconds.')
    $gatewayWorkerPath=Join-Path $appRoot 'tools/workers/INVOKE-STREET-PORTABLE-GATEWAY-WORKER.ps1'
    $gatewayResultPath=Join-Path $runtimeDir 'gateway-start-result.json'
    $gatewayProgressPath=Join-Path $runtimeDir 'gateway-start-progress.json'
    $gatewayAttempt=0
    $gatewayReady=$false
    $pluginsGloballyDisabled=$false

    # F120: a cold plugin inventory is advisory unless it positively identifies a
    # known-broken dependency/peer-link. A timeout/unavailable listing is not proof
    # that plugins are unhealthy and must not pre-empt OpenClaw's own bounded startup
    # convergence/repair path. Authoritative USB config/plugin state remains unchanged.
    if($FocusedGatewayStreetCertification){
        Set-StreetPortableStartupPhase -Phase 'openclaw-plugin-preflight' -Message 'Focused retest quarantines only optional external search plugins; required local model/browser/memory plugins remain enabled.'
        $focusedOptionalPlugins=@('duckduckgo','parallel','exa','firecrawl','searxng')
        $focusedQuarantine=Disable-StreetPortableOpenClawPluginForSession -PortableRoot $Root -RuntimeDirectory $runtimeDir -OpenClawPath ([string]$openclaw.Path) -PluginIds $focusedOptionalPlugins -Reason 'Focused Gateway/agent certification: isolate optional external search startup variables while retaining required local plugins.' -ValidationTimeoutSeconds ([int](Get-StreetFocusedRetestTimeoutSeconds -RequestedSeconds ([int][Math]::Min(120,$policyValidationTimeoutSeconds)) -ReserveSeconds 330 -MinimumSeconds 30 -Phase 'focused OpenClaw plugin isolation'))
        $pluginsGloballyDisabled=$false
        $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false'
        Write-Host ('FOCUSED RETEST: optional external search plugins quarantined for this session; Ollama/browser/memory plugins remain available. Diagnostic: '+[string]$focusedQuarantine.Diagnostic) -ForegroundColor Yellow
    }elseif([string]$env:STREET_ADVISORY_PLUGIN_PREFLIGHT -ne '1'){
        # F135: the cold 'plugins list' inventory re-reads all of OpenClaw from the USB right before the
        # Gateway does the same, costing minutes on slow media and competing with the Gateway for I/O.
        # It is advisory only; the Gateway retry path below already quarantines positively broken plugins.
        # Set STREET_ADVISORY_PLUGIN_PREFLIGHT=1 to run it for troubleshooting.
        Write-Host 'Portable startup: skipping advisory cold plugin inventory; the Gateway start verifies plugins itself.' -ForegroundColor DarkCyan
    }else{
        Set-StreetPortableStartupPhase -Phase 'openclaw-plugin-preflight' -Message 'Running bounded cold OpenClaw plugin inventory before Gateway attempt 1.'
        $pluginPreflightBaseSeconds=[Math]::Max(15,[int]$portableReleaseProfile.OpenClawUtilityTimeoutSeconds)
        $pluginPreflightTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds $pluginPreflightBaseSeconds -TimingScale $hostTimingScale -MaximumSeconds 300
        $pluginPreflight=Invoke-StreetPortableCommandCapture -FilePath ([string]$openclaw.Path) -Arguments @('plugins','list','--json') -TimeoutSeconds $pluginPreflightTimeoutSeconds
        $pluginPreflightDetail=[string]$pluginPreflight.Output
        $pluginPreflightPositivelyBroken=[bool]($pluginPreflightDetail -match '(?i)missing-openclaw-peer-link|configured plugin payload verification failed|peer link audit failed|points to\s+.*AppData\\Roaming\\npm\\node_modules\\openclaw|dependencyStatus[^\r\n]{0,160}(?:missing|broken|error)')
        if($pluginPreflightPositivelyBroken){
            $preflightReason='OpenClaw cold plugin inventory positively reported an unhealthy managed-plugin dependency/peer-link: '+$pluginPreflightDetail
            Write-Warning ('Portable startup: '+$preflightReason+' Falling back to an isolated core-only OpenClaw session before Gateway attempt 1; authoritative plugin/config state will not be mutated.')
            $coreOnly=Disable-StreetPortableOpenClawAllPluginsForSession -PortableRoot $Root -RuntimeDirectory $runtimeDir -OpenClawPath ([string]$openclaw.Path) -Reason $preflightReason -ValidationTimeoutSeconds ([int][Math]::Min(300,$policyValidationTimeoutSeconds))
            $pluginsGloballyDisabled=$true
            $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false'
            Write-Warning ('OPENCLAW CORE-ONLY: pluginsGloballyDisabled=$true for this portable session. LOCAL AI/Gateway core will start without optional plugin discovery; INTERNET RESEARCH may be degraded. Diagnostic: '+[string]$coreOnly.Diagnostic)
        }elseif(-not[bool]$pluginPreflight.Success){
            Write-Warning ('Portable startup: cold OpenClaw plugin inventory was unavailable within its bounded preflight; continuing with the exact validated session so OpenClaw can perform its own bounded startup convergence. '+$pluginPreflightDetail)
        }else{
            Write-Host 'Portable startup: cold OpenClaw plugin inventory passed before Gateway launch.' -ForegroundColor Green
        }
    }
    $gatewayAttemptLimit=if($FocusedGatewayStreetCertification){2}else{3}
    while($gatewayAttempt -lt $gatewayAttemptLimit -and -not $gatewayReady){
        $gatewayAttempt++
        Remove-Item -LiteralPath $gatewayResultPath,$gatewayProgressPath -Force -ErrorAction SilentlyContinue
        $activeGatewayParentTimeoutSeconds=$gatewayParentTimeoutSeconds;$activeGatewayControlTimeoutSeconds=$gatewayControlTimeoutSeconds
        if($FocusedGatewayStreetCertification){
            $focusedRequested=if($env:STREET_ADVISORY_P_ONLY -eq '1'){[Math]::Min(1080,$gatewayParentTimeoutSeconds)}else{[Math]::Min(1200,$gatewayParentTimeoutSeconds)}
            $activeGatewayParentTimeoutSeconds=Get-StreetFocusedRetestTimeoutSeconds -RequestedSeconds $focusedRequested -ReserveSeconds 300 -MinimumSeconds 120 -Phase 'private Gateway startup'
            $activeGatewayControlTimeoutSeconds=[Math]::Min($gatewayControlTimeoutSeconds,[Math]::Max(60,$activeGatewayParentTimeoutSeconds-15))
        }
        Write-Host ('Portable startup: starting private OpenClaw gateway ('+[string]$activeGatewayControlTimeoutSeconds+'s controller / '+[string]$activeGatewayParentTimeoutSeconds+'s parent; '+$hostTimingClass+'; attempt '+[string]$gatewayAttempt+'/'+[string]$gatewayAttemptLimit+')...') -ForegroundColor Cyan
        $gatewayLaunchAttempted=$true
        $gatewayRun=Invoke-StreetPortableBoundedWorker -ScriptPath $gatewayWorkerPath -Arguments @('-PackRoot',$appRoot,'-ResultPath',$gatewayResultPath,'-ProgressPath',$gatewayProgressPath,'-GatewayTimeoutSeconds',[string]$activeGatewayControlTimeoutSeconds) -ProgressPath $gatewayProgressPath -ResultPath $gatewayResultPath -TimeoutSeconds $activeGatewayParentTimeoutSeconds -Description 'gateway worker' -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId) -MediaIdentityCheckIntervalSeconds $mediaIdentityCheckIntervalSeconds -NoticeIntervalSeconds $mediaIdentityCheckIntervalSeconds
        $gatewayFailureDetail=''
        if([bool]$gatewayRun.TimedOut){
            try{$gatewayProbe=Invoke-StreetPortableGatewayHttpProbe -Port 18790 -Mode startup -TimeoutSeconds 2;$gatewayReady=[bool]$gatewayProbe.Ready}catch{$gatewayProbe=$null;$gatewayReady=$false}
            if($gatewayReady){Write-Warning 'Portable startup: gateway controller worker exceeded its adaptive parent deadline, but the private Gateway startup endpoint is ready; continuing under recorded portable ownership.'}
            else{$lastGatewayName=if($null -ne $gatewayRun.LastProgress){[string]$gatewayRun.LastProgress.phase}else{'unknown'};$gatewayDiag=Get-StreetPortableGatewayDiagnosticTail -SessionDirectory $runtimeDir -Port 18790;$gatewayProbeDetail=if($null -ne $gatewayProbe){[string]$gatewayProbe.Detail}else{'startup probe unavailable'};$gatewayFailureDetail=('Portable gateway start worker exceeded '+[string]$activeGatewayParentTimeoutSeconds+' seconds at phase '+$lastGatewayName+' and the private startup endpoint is not ready. '+$gatewayProbeDetail+'; '+$gatewayDiag)}
        }elseif([int]$gatewayRun.ExitCode -eq 0 -and $null -ne $gatewayRun.Result){
            $gatewayReady=[bool]$gatewayRun.Result.Success
            if(-not $gatewayReady){$gatewayFailureDetail='Private OpenClaw gateway start failed: '+[string]$gatewayRun.Result.Detail}
        }else{
            $gatewayDetail=if($null -ne $gatewayRun.Result){[string]$gatewayRun.Result.Detail}else{'worker exit '+[string]$gatewayRun.ExitCode}
            $gatewayFailureDetail='Private OpenClaw gateway start failed: '+$gatewayDetail
        }
        if($gatewayReady){break}
        if($FocusedGatewayStreetCertification){
            if($gatewayAttempt -lt $gatewayAttemptLimit -and (Test-StreetPortableGatewayFocusedRetryableFailure -Detail $gatewayFailureDetail)){
                Write-Warning ('FOCUSED RETEST: transient Gateway startup failure on attempt '+[string]$gatewayAttempt+'/'+[string]$gatewayAttemptLimit+'; capturing evidence, stopping only Street-owned Gateway state, and retrying once. '+$gatewayFailureDetail)
                try{[void](Invoke-StreetPortableGatewayControl -Action stop -TimeoutSeconds 20)}catch{Write-Warning ('FOCUSED RETEST: owned Gateway cleanup before retry reported: '+$_.Exception.Message)}
                Start-Sleep -Seconds 2
                continue
            }
            throw ('FOCUSED_GATEWAY_START_FAILED: '+$gatewayFailureDetail)
        }
        if(Test-StreetOpenClawGatewayPluginConvergenceRestart -Detail $gatewayFailureDetail){
            if($gatewayAttempt -eq 1){
                Write-Warning ('Portable startup: OpenClaw changed its disposable plugin inventory during startup convergence. Retrying the exact validated session once so Doctor can start against the final local inventory. '+$gatewayFailureDetail)
                Start-Sleep -Seconds 2
                continue
            }
            if(-not $pluginsGloballyDisabled){
                Write-Warning 'Portable startup: plugin inventory changed again after the exact restart. Switching to a true session-only core configuration that removes plugin requests and hides machine plugin metadata; authoritative USB config remains unchanged.'
                $coreOnly=Disable-StreetPortableOpenClawAllPluginsForSession -PortableRoot $Root -RuntimeDirectory $runtimeDir -OpenClawPath ([string]$openclaw.Path) -Reason $gatewayFailureDetail -ValidationTimeoutSeconds ([int][Math]::Min(300,$policyValidationTimeoutSeconds))
                $pluginsGloballyDisabled=$true
                $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false'
                Write-Warning ('OPENCLAW CORE-ONLY: plugin requests removed from the isolated session config for the final bounded Gateway retry. Diagnostic: '+[string]$coreOnly.Diagnostic)
                continue
            }
        }
        if(Test-StreetOpenClawGatewayPluginRepairableFailure -Detail $gatewayFailureDetail){
            if($gatewayAttempt -eq 1 -and -not $pluginsGloballyDisabled){
                $pluginIds=@(Get-StreetOpenClawGatewayPluginIdsFromFailure -Detail $gatewayFailureDetail)
                if($pluginIds.Count -eq 0){
                    Write-Warning 'Portable startup: plugin verification failed without a reliable plugin id. Falling back to a core-only OpenClaw session rather than guessing or mutating package state.'
                    $coreOnly=Disable-StreetPortableOpenClawAllPluginsForSession -PortableRoot $Root -RuntimeDirectory $runtimeDir -OpenClawPath ([string]$openclaw.Path) -Reason $gatewayFailureDetail -ValidationTimeoutSeconds ([int][Math]::Min(300,$policyValidationTimeoutSeconds))
                    $pluginsGloballyDisabled=$true
                    $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false'
                    Write-Warning ('OPENCLAW CORE-ONLY: all plugins disabled for this portable session only. LOCAL AI/Gateway core will retry; plugin/internet capabilities are degraded. Diagnostic: '+[string]$coreOnly.Diagnostic)
                    continue
                }
                Write-Warning ('Portable startup: optional managed plugin failure detected. Normal startup will not mutate npm/plugin packages on the live USB; quarantining only the isolated session config. plugins='+($pluginIds -join ','))
                try{
                    $quarantine=Disable-StreetPortableOpenClawPluginForSession -PortableRoot $Root -RuntimeDirectory $runtimeDir -OpenClawPath ([string]$openclaw.Path) -PluginIds $pluginIds -Reason $gatewayFailureDetail -ValidationTimeoutSeconds ([int][Math]::Min(300,$policyValidationTimeoutSeconds))
                    $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false'
                    Write-Warning ('PLUGIN DEGRADED: '+($pluginIds -join ',')+' disabled for this portable session only. Authoritative OpenClaw config remains unchanged. LOCAL AI continues; INTERNET RESEARCH may be degraded. Diagnostic: '+[string]$quarantine.Diagnostic)
                    continue
                }catch{
                    if($_.Exception.Message -notmatch '^OPENCLAW_PLUGIN_CRITICAL_UNAVAILABLE:'){throw}
                    Write-Warning ('Portable startup: a plugin required by the configured OpenClaw plugin slots is unhealthy. To preserve dashboard/local-AI availability, retrying once in session-only core mode. '+$_.Exception.Message)
                    $coreOnly=Disable-StreetPortableOpenClawAllPluginsForSession -PortableRoot $Root -RuntimeDirectory $runtimeDir -OpenClawPath ([string]$openclaw.Path) -Reason ($gatewayFailureDetail+' | '+$_.Exception.Message) -ValidationTimeoutSeconds ([int][Math]::Min(300,$policyValidationTimeoutSeconds))
                    $pluginsGloballyDisabled=$true
                    $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false'
                    Write-Warning ('OPENCLAW CORE-ONLY: all plugins disabled for this portable session only. LOCAL AI/Gateway core will retry; plugin/internet capabilities are degraded. Diagnostic: '+[string]$coreOnly.Diagnostic)
                    continue
                }
            }
            if($gatewayAttempt -eq 2 -and -not $pluginsGloballyDisabled){
                Write-Warning 'Portable startup: Gateway still reports plugin verification failure after targeted quarantine. Retrying once in core-only session mode with all plugins disabled; authoritative USB plugin state remains unchanged.'
                $coreOnly=Disable-StreetPortableOpenClawAllPluginsForSession -PortableRoot $Root -RuntimeDirectory $runtimeDir -OpenClawPath ([string]$openclaw.Path) -Reason $gatewayFailureDetail -ValidationTimeoutSeconds ([int][Math]::Min(300,$policyValidationTimeoutSeconds))
                $pluginsGloballyDisabled=$true
                $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false'
                Write-Warning ('OPENCLAW CORE-ONLY: all plugins disabled for this portable session only. LOCAL AI/Gateway core will retry; plugin/internet capabilities are degraded. Diagnostic: '+[string]$coreOnly.Diagnostic)
                continue
            }
        }
        if(Test-StreetPortableGatewayOpaqueLifecycleFailure -Detail $gatewayFailureDetail){
            if($gatewayAttempt -eq 1){
                Write-Warning ('Portable startup: private Gateway exited before readiness without a deterministic config/port/binary signature. Retrying the exact validated session once before degrading. '+$gatewayFailureDetail)
                Start-Sleep -Seconds 2
                continue
            }
            if($gatewayAttempt -eq 2 -and -not $pluginsGloballyDisabled){
                Write-Warning 'Portable startup: the exact validated Gateway start failed twice without a deterministic signature. Retrying once in session-only core mode; authoritative USB config and package state remain unchanged.'
                $coreOnly=Disable-StreetPortableOpenClawAllPluginsForSession -PortableRoot $Root -RuntimeDirectory $runtimeDir -OpenClawPath ([string]$openclaw.Path) -Reason $gatewayFailureDetail -ValidationTimeoutSeconds ([int][Math]::Min(300,$policyValidationTimeoutSeconds))
                $pluginsGloballyDisabled=$true
                $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false'
                Write-Warning ('OPENCLAW CORE-ONLY: all plugins disabled for this final bounded Gateway retry. Diagnostic: '+[string]$coreOnly.Diagnostic)
                continue
            }
        }
        throw $gatewayFailureDetail
    }
    Write-Host 'Portable startup: private OpenClaw gateway ready.' -ForegroundColor Green
    Set-StreetPortableStartupPhase -Phase 'runtime-handoff' -Message 'Verifying private Ollama and OpenClaw loopback readiness with a bounded stabilization window.'
    Write-Host 'Portable startup: verifying private Ollama and OpenClaw readiness...' -ForegroundColor Cyan
    $handoffDeadlineSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds 60 -TimingScale $hostTimingScale -MaximumSeconds 180
    if($FocusedGatewayStreetCertification){$handoffDeadlineSeconds=Get-StreetFocusedRetestTimeoutSeconds -RequestedSeconds ([Math]::Min(30,$handoffDeadlineSeconds)) -ReserveSeconds 315 -MinimumSeconds 8 -Phase 'runtime handoff'}
    Write-Host ('Portable startup: verifying private Ollama and OpenClaw readiness ('+[string]$handoffDeadlineSeconds+'s stabilization window)...') -ForegroundColor Cyan
    $handoffClock=[Diagnostics.Stopwatch]::StartNew();$handoffAttempt=0;$handoff=$null
    while($handoffClock.Elapsed.TotalSeconds -lt $handoffDeadlineSeconds){
        $handoffAttempt++
        $handoff=Test-StreetPortableRuntimeHandoff -OllamaBaseUrl $portableBaseUrl -RequiredTag $requiredTag -GatewayPort 18790 -ProbeTimeoutSeconds 3 -Attempt $handoffAttempt
        if([bool]$handoff.Success){break}
        if($handoffAttempt -eq 1 -or ($handoffAttempt % 5) -eq 0){Write-Host ('Portable runtime handoff not ready yet | '+[string]$handoff.Detail) -ForegroundColor DarkCyan}
        Start-Sleep -Milliseconds 1000
    }
    $handoffClock.Stop()
    if($null -eq $handoff -or -not[bool]$handoff.Success){$detail=if($null -ne $handoff){[string]$handoff.Detail}else{'no handoff probe completed'};throw ('Portable runtime handoff did not stabilize within '+[string]$handoffDeadlineSeconds+' seconds. '+$detail)}
    $env:STREET_ADVISORY_LOCAL_AI_READY='true'
    Write-Host 'Portable startup: private runtime handoff ready. LOCAL AI READY.' -ForegroundColor Green
    $requiredGatewayAgents=@('street','louis','caine')
    $gatewayRouteProbe=Test-StreetPortableGatewayAgentRoutes -RequiredAgents $requiredGatewayAgents -TimeoutSeconds 5
    if(-not[bool]$gatewayRouteProbe.Success){throw ('PORTABLE_GATEWAY_AGENT_ROUTE_UNAVAILABLE: '+[string]$gatewayRouteProbe.Detail)}
    Write-Host ('Portable startup: Gateway Chat Completions agent-route preflight PASS | '+[string]$gatewayRouteProbe.Detail) -ForegroundColor Green
    # The URL is available only after the owned Gateway and agent routes have
    # passed readiness. It is loopback-only; do not print a LAN/WAN address.
    Write-Host ('Portable OpenClaw: READY on '+(Get-StreetPortableOpenClawDashboardUrl -Port 18790)+' | browser dashboard (this computer only)') -ForegroundColor Green
    if($null -ne $openClawLocalSession){$openClawLocalRuntimeAccepted=$true}
    if($FocusedGatewayStreetCertification){
        Write-Host 'FOCUSED RETEST: Gateway handoff passed; skipping config commit and web canary because they are outside the failed Street agent-turn path.' -ForegroundColor Yellow
    }else{
        Set-StreetPortableStartupPhase -Phase 'openclaw-config-commit' -Message 'Committing the runtime-accepted Street policy to the authoritative USB OpenClaw config.'
        if([string]$env:STREET_ADVISORY_MODEL_TIER -match '^T[2-4]$'){
            # F137: a lower model tier is for this session only; never commit it as the saved policy.
            Write-Host ('Portable startup: model tier '+[string]$env:STREET_ADVISORY_MODEL_TIER+' is session-only; the saved OpenClaw policy was left unchanged.') -ForegroundColor DarkCyan
        }else{
            $configCommit=Commit-StreetPortableValidatedOpenClawConfig -PortableRoot $Root -ValidatedConfigPath $policyOutputPath
            if(-not[bool]$configCommit.Success){throw 'Runtime-accepted OpenClaw policy did not commit.'}
            Write-Host 'Portable startup: runtime-accepted OpenClaw policy committed atomically after Gateway/runtime acceptance.' -ForegroundColor Green
        }
        Set-StreetPortableStartupPhase -Phase 'internet-research-canary' -Message 'Checking the actual OpenClaw web-search capability without making local AI depend on it.'
        if([string]$env:STREET_ADVISORY_INTERNET_RESEARCH_READY -eq 'false'){
            Write-Warning 'INTERNET RESEARCH DEGRADED: startup already identified an unavailable optional web/plugin dependency. LOCAL AI remains ready.'
        }elseif(-not $CertificationMode -and [string]$env:STREET_ADVISORY_FORCE_STARTUP_WEB_CANARY -ne '1'){
            # A cold OpenClaw CLI canary repeatedly consumed the full 360-second startup
            # budget even when the gateway and HTTPS had already passed. Defer this
            # optional provider probe to the research cycle's bounded, verified
            # SearXNG/Parallel Free/DuckDuckGo portfolio. Never override explicit false.
            if([string]$env:STREET_ADVISORY_INTERNET_RESEARCH_READY -eq 'true'){
                $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='unknown'
            }
            $webCanaryLog=Join-Path $startupDiagnosticRoot 'WEB-CANARY-LATEST.txt'
            try{
                [IO.File]::WriteAllText($webCanaryLog,((Get-Date).ToString('o')+' | deferred=True | reason=optional cold-CLI canary skipped during normal startup; real web research retains per-provider verification.'+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
            }catch{}
            Write-Host 'INTERNET RESEARCH: live provider probe deferred to the first research cycle; local AI and bounded provider checks remain available.' -ForegroundColor DarkCyan
        }else{
            # F134: the canary is a cold OpenClaw CLI start that loads every web plugin
            # off USB; 30s was shorter than that load alone, so it timed out on every
            # launch and switched web research off for the whole session.
            $webCanaryTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds 240 -TimingScale $hostTimingScale -MaximumSeconds 360
            $webCanary=Invoke-StreetPortableCommandCapture -FilePath ([string]$openclaw.Path) -Arguments @('infer','web','search','--query','Street Advisory connectivity canary','--json') -TimeoutSeconds $webCanaryTimeoutSeconds
            $webCanaryReady=$false
            if([bool]$webCanary.Success){
                try{$webCanaryJson=([string]$webCanary.StdOut)|ConvertFrom-Json -ErrorAction Stop;$webCanaryReady=($null -ne $webCanaryJson -and $null -ne $webCanaryJson.PSObject.Properties['ok'] -and [bool]$webCanaryJson.ok)}catch{$webCanaryReady=$false}
            }
            try{
                $webCanaryLog=Join-Path $startupDiagnosticRoot 'WEB-CANARY-LATEST.txt'
                $webCanaryText=((Get-Date).ToString('o')+' | ready='+[string]$webCanaryReady+' | success='+[string]$webCanary.Success+' | exit='+[string]$webCanary.ExitCode+' | timeoutSeconds='+[string]$webCanaryTimeoutSeconds+[Environment]::NewLine+([string]$webCanary.Output)+[Environment]::NewLine)
                [IO.File]::WriteAllText($webCanaryLog,$webCanaryText,(New-Object System.Text.UTF8Encoding($false)))
            }catch{}
            if($webCanaryReady){$env:STREET_ADVISORY_INTERNET_RESEARCH_READY='true';Write-Host 'INTERNET RESEARCH: READY | OpenClaw web-search canary passed.' -ForegroundColor Green}
            elseif([string]$env:STREET_ADVISORY_INTERNET_RESEARCH_READY -eq 'true'){
                # F134: host HTTPS preflight already proved the network works. One failed
                # canary search (slow cold start, one provider cooling down) must not block
                # every research cycle, which rotates its own providers; only an explicit
                # 'false' blocks, so mark it unknown and let research try.
                $env:STREET_ADVISORY_INTERNET_RESEARCH_READY='unknown'
                Write-Warning ('INTERNET RESEARCH: canary did not pass, but the network preflight did; web research stays enabled and will rotate providers. Detail: '+$webCanaryLog)
            }
            else{$env:STREET_ADVISORY_INTERNET_RESEARCH_READY='false';Write-Warning ('INTERNET RESEARCH DEGRADED: OpenClaw web-search canary failed; LOCAL AI remains ready. '+([string]$webCanary.Output).Trim())}
        }
    }
    if($CertificationMode){
        Set-StreetPortableStartupPhase -Phase 'certification-core-turn' -Message 'Running real Street/Louis/Caine turns through the production portable runtime without opening the interactive dashboard.'
        $certificationProbes=if($FocusedGatewayStreetCertification){
            @([pscustomobject]@{Agent='street';Marker='STREET_PORTABLE_CERT_OK'})
        }else{
            @(
                [pscustomobject]@{Agent='street';Marker='STREET_PORTABLE_CERT_OK'},
                [pscustomobject]@{Agent='louis';Marker='LOUIS_PORTABLE_CERT_OK'},
                [pscustomobject]@{Agent='caine';Marker='CAINE_PORTABLE_CERT_OK'}
            )
        }
        Write-Host $(if($FocusedGatewayStreetCertification){'FOCUSED RETEST: Gateway ready; proving Street through the production portable transport...'}else{'Portable certification: runtime-ready; proving Street, Louis, and Caine through the exact private Gateway...'}) -ForegroundColor Cyan
        foreach($probe in @($certificationProbes)){
            [void](Assert-StreetPortableCertificationInferenceLaneReady -Phase ('before '+[string]$probe.Agent+' certification turn'))
            $certTurn=Invoke-StreetPortableCertificationAgentTurn -OpenClawPath ([string]$openclaw.Path) -Agent ([string]$probe.Agent) -Marker ([string]$probe.Marker)
            if(-not[bool]$certTurn.Success){throw ('PORTABLE_CERTIFICATION_AGENT_TURN_FAILED: agent='+[string]$probe.Agent+'; attempt='+[string]$certTurn.Attempt+'; '+[string]$certTurn.Detail)}
            [void](Wait-StreetPortableCertificationInferenceLaneQuiescent -TimeoutSeconds 12 -Phase ('after '+[string]$probe.Agent+' certification turn'))
            Write-Host ('Portable certification: '+[string]$probe.Agent+' core turn PASS on attempt '+[string]$certTurn.Attempt+'; inference lane returned to idle.') -ForegroundColor Green
        }
        if($FocusedGatewayStreetCertification){
            Write-Host 'FOCUSED_GATEWAY_STREET_CERTIFICATION: PASS | private Gateway + production portable HTTP transport + Street turn.' -ForegroundColor Green
            $portableSessionCompletedNormally=$true
            Set-StreetPortableStartupPhase -Phase 'certification-complete' -Message 'Focused production portable startup certification completed; beginning normal owned-service cleanup.'
        }else{
            Write-Host 'Portable certification: Street/Louis/Caine core turns passed; continuing into the exact dashboard first-menu smoke path.' -ForegroundColor Green
            $env:STREET_ADVISORY_PORTABLE_DASHBOARD_SMOKE_MODE='1'
        }
    }
    if(-not $CertificationMode -or ($CertificationMode -and -not $FocusedGatewayStreetCertification)){
    Set-StreetPortableStartupPhase -Phase 'dashboard-start' -Message 'Opening Street Advisory dashboard.'
    Write-Host 'Portable startup: opening Street Advisory dashboard...' -ForegroundColor Cyan
    # F133: one visible window. Once the dashboard confirms its first menu, this
    # launcher console has nothing to show until shutdown, so it is hidden; every
    # exit path (dashboard close, dashboard failure, launcher cleanup) shows it
    # again so cleanup progress and errors stay visible. Best-effort: any failure
    # here just leaves the window as it was.
    function Set-StreetLauncherConsoleVisible {
        param([bool]$Visible)
        if($CertificationMode){return}
        try{
            if(-not('StreetF133.ConsoleWindow' -as [type])){
                Add-Type -Namespace StreetF133 -Name ConsoleWindow -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);' -ErrorAction Stop
            }
            $consoleHandle=[StreetF133.ConsoleWindow]::GetConsoleWindow()
            if($consoleHandle -ne [IntPtr]::Zero){[void][StreetF133.ConsoleWindow]::ShowWindow($consoleHandle,$(if($Visible){5}else{0}))}
        }catch{}
    }
    $dashboard=Join-Path $appRoot 'Street-Advisory-Dashboard.ps1'
    if(-not(Test-Path -LiteralPath $dashboard -PathType Leaf)){throw 'Street-Advisory-Dashboard.ps1 is missing from portable Application.'}
    $dashboardReadyFile=Join-Path $runtimeDir 'dashboard-first-menu.ready'
    $dashboardProgressFile=Join-Path $runtimeDir 'dashboard-startup.progress.txt'
    $env:STREET_ADVISORY_PORTABLE_DASHBOARD_READY_FILE=$dashboardReadyFile
    $dashboardRestartCount=0
    # Always give the operator a real, separately visible interactive dashboard console.
    # The launcher retains private-service ownership and closes/hides after handoff.
    $dashboardSharedConsole=$false
    do{
        if(Test-Path -LiteralPath $dashboardReadyFile -PathType Leaf){Remove-Item -LiteralPath $dashboardReadyFile -Force -ErrorAction Stop}
        if(Test-Path -LiteralPath $dashboardProgressFile -PathType Leaf){Remove-Item -LiteralPath $dashboardProgressFile -Force -ErrorAction SilentlyContinue}
        $dashboardReadyNonce=[guid]::NewGuid().ToString('N')
        $env:STREET_ADVISORY_PORTABLE_DASHBOARD_READY_NONCE=$dashboardReadyNonce
        # F40: use the shared PowerShell child launcher so the dashboard is placed
        # in Street's kill-on-parent-close Job Object. This also removes a second
        # hand-written ProcessStartInfo implementation from the portable path.
        # The shared-console -NoNewWindow mode could leave the dashboard alive without
        # completing its input/first-menu handshake. Use a visible dedicated console for
        # normal operation; certification retains its isolated hidden smoke console.
        if(-not $CertificationMode){
            $dashboardArgText=(@(Get-StreetPowerShellFileArguments -ScriptPath $dashboard -Arguments @())|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' '
            $dashboardProc=Start-Process -FilePath (Get-StreetPowerShellExecutable) -ArgumentList $dashboardArgText -WorkingDirectory $appRoot -WindowStyle Normal -PassThru -ErrorAction Stop
            $null=$dashboardProc.Handle  # cache the handle so ExitCode is available after exit
            Remove-Item Env:STREET_ADVISORY_AUTORUN -ErrorAction SilentlyContinue  # one-shot: a dashboard restart must not start the exam again
            try{[void](Register-StreetOwnedChildWithJobObject -Process $dashboardProc)}catch{Write-Warning ('Portable startup: dashboard Job Object containment was not applied: '+$_.Exception.Message)}
        }else{
            # Certification must retain the actual dashboard child's stdout/stderr.
            # A missing first-menu handshake previously reported only child exit=5.
            $dashboardSmokeOut=Join-Path $Root 'PortableDiagnostics\startup\DASHBOARD-FIRST-MENU-LATEST.stdout.txt'
            $dashboardSmokeErr=Join-Path $Root 'PortableDiagnostics\startup\DASHBOARD-FIRST-MENU-LATEST.stderr.txt'
            $dashboardArgText=(@(Get-StreetPowerShellFileArguments -ScriptPath $dashboard -Arguments @())|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' '
            $dashboardProc=Start-Process -FilePath (Get-StreetPowerShellExecutable) -ArgumentList $dashboardArgText -WorkingDirectory $appRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput $dashboardSmokeOut -RedirectStandardError $dashboardSmokeErr -ErrorAction Stop
            $null=$dashboardProc.Handle
            [void](Register-StreetOwnedChildWithJobObject -Process $dashboardProc)
        }
        if($null -eq $dashboardProc){throw 'Portable dashboard process did not start.'}
        $dashboardProcessStartUtc=''
        try{$dashboardProcessStartUtc=$dashboardProc.StartTime.ToUniversalTime().ToString('o')}catch{}
        try{
            Set-StreetPortableStartupPhase -Phase 'dashboard-first-menu' -Message ('Waiting up to '+[string]$dashboardReadyTimeoutSeconds+' seconds for the dashboard first menu.')
            Write-Host ('Portable startup: waiting for dashboard first-menu render ('+[string]$dashboardReadyTimeoutSeconds+'s max)...') -ForegroundColor Cyan
            $dashboardClock=[System.Diagnostics.Stopwatch]::StartNew();$lastDashboardNotice=-1;$lastDashboardMediaIdentityCheck=[DateTime]::MinValue;$dashboardReadyConfirmed=$false
            while(-not $dashboardReadyConfirmed -and -not [bool]$dashboardProc.HasExited -and $dashboardClock.Elapsed.TotalSeconds -lt $dashboardReadyTimeoutSeconds){
                $nowUtc=[DateTime]::UtcNow
                if($lastDashboardMediaIdentityCheck -eq [DateTime]::MinValue -or ($nowUtc-$lastDashboardMediaIdentityCheck).TotalSeconds -ge $mediaIdentityCheckIntervalSeconds){
                    [void](Assert-StreetPortableMediaIdentity -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId))
                    $lastDashboardMediaIdentityCheck=$nowUtc
                }
                if(Test-Path -LiteralPath $dashboardReadyFile -PathType Leaf){$dashboardReadyConfirmed=[bool](Test-StreetPortableDashboardReadyHandshake -Path $dashboardReadyFile -Nonce $dashboardReadyNonce -ProcessId ([int]$dashboardProc.Id) -ProcessStartUtc $dashboardProcessStartUtc)}
                $elapsed=[int][Math]::Floor($dashboardClock.Elapsed.TotalSeconds)
                if(-not $dashboardSharedConsole -and -not $dashboardReadyConfirmed -and $elapsed -ge 5 -and ($lastDashboardNotice -lt 0 -or ($elapsed-$lastDashboardNotice) -ge 5)){Write-Host ('Portable startup: dashboard still initializing | elapsed '+$elapsed+'s / '+[string]$dashboardReadyTimeoutSeconds+'s') -ForegroundColor DarkCyan;$lastDashboardNotice=$elapsed}
                if(-not $dashboardReadyConfirmed){try{[void]$dashboardProc.WaitForExit($dashboardPollMilliseconds)}catch{Start-Sleep -Milliseconds $dashboardPollMilliseconds}}
            }
            $dashboardClock.Stop()
            if(-not $dashboardReadyConfirmed){
                $earlyExit=if([bool]$dashboardProc.HasExited){try{[int]$dashboardProc.ExitCode}catch{-1}}else{-1}
                $dashboardChildDetail=''
                if($CertificationMode){
                    foreach($streamFile in @($dashboardSmokeErr,$dashboardSmokeOut)){
                        if(-not[string]::IsNullOrWhiteSpace([string]$streamFile) -and (Test-Path -LiteralPath $streamFile -PathType Leaf)){
                            try{
                                $lines=@(Get-Content -LiteralPath $streamFile -Encoding UTF8 -Tail 12 -ErrorAction Stop)
                                $excerpt=(@($lines|Where-Object{-not[string]::IsNullOrWhiteSpace([string]$_)}) -join ' | ')
                                if($excerpt.Length -gt 1400){$excerpt=$excerpt.Substring($excerpt.Length-1400)}
                                $dashboardChildDetail+=' '+[IO.Path]::GetFileName($streamFile)+': '+$excerpt
                            }catch{}
                        }
                    }
                }
                if(-not $CertificationMode -and (Test-Path -LiteralPath $dashboardProgressFile -PathType Leaf)){
                    try{$progressTail=@(Get-Content -LiteralPath $dashboardProgressFile -Tail 8 -ErrorAction Stop);$dashboardChildDetail+=' startup milestones: '+($progressTail -join ' | ')}catch{}
                }
                throw ('Portable dashboard did not render a valid first-menu handshake within '+[string]$dashboardReadyTimeoutSeconds+' seconds. Child exit='+[string]$earlyExit+'.'+$dashboardChildDetail)
            }
            $dashboardHandoffConfirmed=$true
            # First menu is verified: from now on the launcher is monitoring a live dashboard,
            # not waiting for dashboard startup. A later forced console interruption must not
            # be misreported as a failure to render the first menu.
            Set-StreetPortableStartupPhase -Phase 'dashboard-active' -Message 'Dashboard first-menu handshake verified; monitoring active dashboard until it closes.'
            if(-not $dashboardSharedConsole){
                Write-Host 'Portable startup: dashboard first-menu handoff confirmed.' -ForegroundColor Green
                Write-Host 'Portable startup: hiding this launcher window while the dashboard is open; it reappears when Street closes.' -ForegroundColor DarkGray
                Set-StreetLauncherConsoleVisible -Visible $false
            }
            if($CertificationMode){Write-Host 'Portable certification: dashboard first-menu smoke PASS.' -ForegroundColor Green}
            $dashboardSmokeExitTimeoutSeconds=20
            $dashboardExitClock=[System.Diagnostics.Stopwatch]::StartNew()
            while(-not [bool]$dashboardProc.HasExited){
                if($CertificationMode -and $dashboardExitClock.Elapsed.TotalSeconds -ge $dashboardSmokeExitTimeoutSeconds){break}
                $nowUtc=[DateTime]::UtcNow
                if($lastDashboardMediaIdentityCheck -eq [DateTime]::MinValue -or ($nowUtc-$lastDashboardMediaIdentityCheck).TotalSeconds -ge $mediaIdentityCheckIntervalSeconds){
                    [void](Assert-StreetPortableMediaIdentity -PortableRoot $Root -PortableInstanceId ([string]$manifest.portableInstanceId))
                    $lastDashboardMediaIdentityCheck=$nowUtc
                }
                try{[void]$dashboardProc.WaitForExit(1000)}catch{Start-Sleep -Milliseconds 1000}
            }
            $dashboardExitClock.Stop()
            if($CertificationMode -and -not [bool]$dashboardProc.HasExited){throw ('DASHBOARD_SMOKE_EXIT_TIMEOUT: dashboard rendered the first menu but did not exit within '+[string]$dashboardSmokeExitTimeoutSeconds+' seconds in certification smoke mode.')}
            $dashboardExit=[int]$dashboardProc.ExitCode
        }catch{
            if(-not [bool]$dashboardProc.HasExited){
                try{[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$dashboardProc.Id) -ProcessStartUtc $dashboardProcessStartUtc -GraceMilliseconds 500)}
                catch{try{$dashboardProc.Kill()}catch{}}
                try{[void]$dashboardProc.WaitForExit(2000)}catch{}
            }
            throw
        }finally{
            Set-StreetLauncherConsoleVisible -Visible $true
            if($dashboardClock -and $dashboardClock.IsRunning){$dashboardClock.Stop()}
            if($dashboardExitClock -and $dashboardExitClock.IsRunning){$dashboardExitClock.Stop()}
            $dashboardProc.Dispose()
        }
        if([int]$dashboardExit -eq 75){
            if($dashboardRestartCount -ge 3){throw 'DASHBOARD_RESTART_BUDGET_EXCEEDED: dashboard requested more than three restarts in one portable launch.'}
            $dashboardRestartCount++
            Write-Warning ('Portable dashboard requested restart '+[string]$dashboardRestartCount+' of 3.')
        }
    }while([int]$dashboardExit -eq 75)
    if([int]$dashboardExit -ne 0){throw ('Portable dashboard exited with code '+[string]$dashboardExit+'.')}
    $portableSessionCompletedNormally=$true
    Set-StreetPortableStartupPhase -Phase 'dashboard-closed' -Message 'Portable dashboard closed normally; beginning owned-service cleanup.'
    }
}catch{
    # Preserve the stage that actually failed before the cleanup finally-block
    # advances the live phase to cleanup. The terminal FAIL record must name the
    # causal stage, not merely the last stage that executed.
    $script:PortableStartupFailurePhase=$script:PortableStartupPhase
    $portableStartupPrimaryError=$_.Exception
    throw
}finally{
    if(Get-Command Set-StreetLauncherConsoleVisible -CommandType Function -ErrorAction SilentlyContinue){Set-StreetLauncherConsoleVisible -Visible $true}
    Set-StreetPortableStartupPhase -Phase 'cleanup' -Message 'Stopping owned portable services before direct-USB OpenClaw/temp cleanup.'
    $cleanupErrors=@()
    $gatewayOwnedRecord=$null
    try{
        $gatewayPidPath=Join-Path $runtimeDir 'gateway-process.json'
        if(Test-Path -LiteralPath $gatewayPidPath -PathType Leaf){
            $gatewayOwned=[System.IO.File]::ReadAllText($gatewayPidPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json
            $gatewayOwnedRecord=$gatewayOwned
            Stop-StreetPortableOwnedProcess -Record $gatewayOwned
            Remove-Item -LiteralPath $gatewayPidPath -Force -ErrorAction SilentlyContinue
        }
    }catch{$cleanupErrors += ('Gateway: '+$_.Exception.Message)}
    try{if($null -ne $ollamaIdentity){[void](Stop-StreetPortableOwnedOllama -Record $ollamaIdentity -OllamaBaseUrl $portableBaseUrl -ModelName $requiredTag)}}
    catch{$cleanupErrors += ('Ollama: '+$_.Exception.Message)}
    if($cleanupErrors.Count -eq 0){try{[void](Assert-StreetPortableRuntimeQuiescent -GatewayRecord $gatewayOwnedRecord -OllamaRecord $ollamaIdentity -Ports @(11435,18790));$runtimeQuiescent=$true}catch{$cleanupErrors += ('Runtime quiescence: '+$_.Exception.Message)}}
    Remove-Item Env:STREET_ADVISORY_PORTABLE_SESSION -ErrorAction SilentlyContinue
    Remove-Item Env:STREET_ADVISORY_PORTABLE_DASHBOARD_SMOKE_MODE -ErrorAction SilentlyContinue

    if($cleanupErrors.Count -eq 0 -and $null -ne $openClawLocalSession){
        try{
            $portablePythonForGuard=Join-Path $Root 'Runtime\Python\python.exe'
            $guardRestore=Restore-StreetPortableOpenClawCoreOnlyPluginIndexGuard -PortableRoot $Root -LocalRoot ([string]$openClawLocalSession.LocalRoot) -OpenClawStateRoot ([string]$openClawLocalSession.OpenClawRoot) -RuntimeDirectory $runtimeDir -PythonPath $portablePythonForGuard
            if($null -ne $guardRestore.PSObject.Properties['restored'] -and [bool]$guardRestore.restored){
                Write-Host 'Portable cleanup: temporary core-only OpenClaw plugin-index containment restored exactly before USB state handling.' -ForegroundColor Green
            }
        }catch{$cleanupErrors += ('OpenClaw core-only plugin-index restore: '+$_.Exception.Message)}
    }

    if($cleanupErrors.Count -eq 0 -and $null -ne $openClawLocalSession){
        try{
            if($openClawLocalRuntimeAccepted){
                [void](Complete-StreetPortableOpenClawLocalSession -PortableRoot $Root -Manifest $manifest -Session $openClawLocalSession -ShowProgress)
                Write-Host 'Portable cleanup: quiescent local OpenClaw working cache committed transactionally to the USB master and deleted.' -ForegroundColor Green
            }elseif([bool]$openClawLocalSession.Fresh -and -not[bool]$openClawLocalSession.Resumed){
                [void](Abort-StreetPortableOpenClawLocalSession -PortableRoot $Root -Manifest $manifest -Session $openClawLocalSession)
                Write-Host 'Portable cleanup: unaccepted fresh OpenClaw working cache discarded; authoritative USB state was not changed.' -ForegroundColor Yellow
            }else{
                throw 'OPENCLAW_LOCAL_CACHE_RECOVERY_REQUIRED: a resumed local cache could not reach runtime acceptance; preserving it for same-host recovery instead of discarding uncommitted state.'
            }
        }catch{$cleanupErrors += ('OpenClaw local working cache: '+$_.Exception.Message)}
    }

    if($cleanupErrors.Count -eq 0 -and $openClawDirectUsb){
        Write-Host 'Portable cleanup: OpenClaw state is already USB-resident; no host-cache snapshot, sync-back, or retry-cache retention is required.' -ForegroundColor Green
    }

    if($runtimeQuiescent -and $null -ne $upstreamOpenClawEnvironment){
        try{
            [void](Clear-StreetPortableUpstreamOpenClawTemp -UpstreamEnvironment $upstreamOpenClawEnvironment)
            Write-Host 'Portable cleanup: OpenClaw session TEMP/TMP area emptied and verified.' -ForegroundColor Green
        }catch{$cleanupErrors += ('OpenClaw session temp cleanup: '+$_.Exception.Message)}
    }

    # The disposable OpenClaw tree contains no durable Street intelligence.  If
    # owned runtime quiescence is proven, always attempt to remove it even when
    # an earlier cleanup substep reported an unrelated error.  This prevents a
    # harmless diagnostic/temp failure from manufacturing persistent host state.
    if($runtimeQuiescent -and $null -ne $openClawEphemeralSession){
        try{
            [void](Complete-StreetPortableEphemeralOpenClawSession -Session $openClawEphemeralSession -Manifest $manifest)
            Write-Host 'Portable cleanup: disposable OpenClaw session deleted; no OpenClaw cache/session tree was synchronized to USB.' -ForegroundColor Green
        }catch{$cleanupErrors += ('Disposable OpenClaw session cleanup: '+$_.Exception.Message)}
    }

    if($cleanupErrors.Count -eq 0 -and $null -ne $usbSession){
        try{
            Write-Host 'Portable cleanup: removing per-launch USB runtime/control files; governed Street and OpenClaw state remain directly on USB.' -ForegroundColor Cyan
            [void](Complete-StreetPortableUsbStateSession -PortableRoot $Root -Session $usbSession)
        }catch{$cleanupErrors += ('USB session cleanup: '+$_.Exception.Message)}
    }
    if($cleanupErrors.Count -eq 0 -and $portableRecoverySessionResolved){
        try{Complete-StreetPortableRecoverySession -PortableRoot $Root}catch{$cleanupErrors += ('Recovery session marker cleanup: '+$_.Exception.Message)}
    }
    if($null -ne $hostTempSession){
        if($runtimeQuiescent){
            try{
                $hostTempResult=Complete-StreetPortableHostTempSession -Manifest $manifest -Session $hostTempSession
                if(-not[bool]$hostTempResult.Completed -or (Test-Path -LiteralPath ([string]$hostTempSession.Root))){throw 'Portable host temp sandbox deletion could not be verified.'}
                $hostTempCleanupResolved=$true
                Write-Host 'Portable cleanup: Street-owned host TEMP/TMP sandbox deleted and verified absent.' -ForegroundColor Green
            }catch{$cleanupErrors += ('Host temp sandbox cleanup: '+$_.Exception.Message)}
        }else{
            Write-Warning ('Portable cleanup: host temp sandbox retained because owned runtime quiescence could not be proven. It will be scavenged only after its owner is definitely stale. Temp='+[string]$hostTempSession.Root)
        }
    }
    foreach($name in @('STREET_ADVISORY_MODEL_TIER','STREET_ADVISORY_MODEL_TIER_REASON','STREET_ADVISORY_MODEL_TOKENS_PER_SECOND','STREET_ADVISORY_PORTABLE_ROOT','STREET_ADVISORY_HOME','OPENCLAW_STATE_DIR','OPENCLAW_HOME','OPENCLAW_CONFIG_PATH','OPENCLAW_GATEWAY_PORT','OLLAMA_MODELS','OLLAMA_HOST','STREET_ADVISORY_PORTABLE_CONTEXT_READY','STREET_ADVISORY_PORTABLE_CONTEXT_REFRESH_STATUS','STREET_ADVISORY_PORTABLE_DASHBOARD_READY_FILE','STREET_ADVISORY_PORTABLE_DASHBOARD_READY_NONCE','STREET_ADVISORY_HOST_CONTEXT_CAP','STREET_ADVISORY_LOCAL_AI_READY','STREET_ADVISORY_INTERNET_RESEARCH_READY','STREET_ADVISORY_PORTABLE_OPENCLAW_PATH','STREET_ADVISORY_PORTABLE_OLLAMA_PATH','STREET_ADVISORY_PORTABLE_OLLAMA_PID','STREET_ADVISORY_PORTABLE_OLLAMA_START_UTC','STREET_ADVISORY_PORTABLE_OLLAMA_BINDING','STREET_ADVISORY_PORTABLE_GATEWAY_HTTP','STREET_ADVISORY_PORTABLE_GATEWAY_HTTP_URL','STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT')){Remove-Item -LiteralPath ('Env:'+ $name) -ErrorAction SilentlyContinue}
    if($cleanupErrors.Count -gt 0){
        $cleanupMessage=('Portable cleanup incomplete; SAFE-TO-REMOVE is blocked. '+($cleanupErrors -join ' | '))
        if($null -ne $portableStartupPrimaryError){
            Write-Warning ('Portable cleanup also encountered errors after the primary startup failure: '+$cleanupMessage)
        }else{
            throw $cleanupMessage
        }
    }
}


# F111 safe-removal ordering: every other USB diagnostic/control write must be
# complete before SAFE-TO-REMOVE is committed. Remove only this launcher's lock
# metadata while its kernel mutex is still held, then write the durable marker as
# the final successful USB mutation. The outer finally can then release the mutex
# without touching the portable filesystem.
Set-StreetPortableStartupPhase -Phase 'safe-removal' -Message 'Finalizing diagnostics and launcher ownership before the last durable SAFE-TO-REMOVE write.'
# Record the final PASS diagnostics before the safe-removal marker. Assign the
# in-memory phase directly here so the historical public phase transition can
# remain after the marker without causing another filesystem write.
$script:PortableStartupPhase='complete'
Write-StreetPortableStartupDiagnosticEvent -Status 'PASS' -Phase 'complete' -Message 'Portable startup/session completed cleanly; SAFE-TO-REMOVE is the final durable USB write.'
Write-StreetPortableStartupDiagnosticSummary -Status 'PASS'
$finalLockOwner=Get-StreetControllerLockOwner -LockPath $launcherLockPath
if($null -eq $finalLockOwner -or [int]$finalLockOwner.pid -ne $PID -or [string]$finalLockOwner.token -cne [string]$launcherLock.token){
    throw 'PORTABLE_SAFE_REMOVE_LOCK_OWNERSHIP_LOST: refusing to publish SAFE-TO-REMOVE because launcher lock ownership changed.'
}
Remove-Item -LiteralPath $launcherLockPath -Force -ErrorAction Stop
if(Test-Path -LiteralPath $launcherLockPath){throw 'PORTABLE_SAFE_REMOVE_LOCK_METADATA_DELETE_FAILED: launcher lock metadata still exists before final marker commit.'}
if($powerHoldActive){
    [void](Stop-StreetPortablePowerHold)
    $powerHoldActive=$false
}
# Disable further USB diagnostic writes before committing the final marker. The
# phase call after the marker is then memory-only and preserves the long-standing
# cleanup < safe-removal < marker < complete lifecycle contract.
$script:PortableDiagnosticsSuppressedForFinalMarker=[bool]$script:PortableStartupDiagnosticEnabled
$script:PortableStartupDiagnosticEnabled=$false
$safeToRemoveText=('Street Advisory portable session closed cleanly at '+(Get-Date).ToString('o')+'. Street-owned portable services are stopped; Street durable memory remained USB-authoritative; OpenClaw used a disposable short host-local execution session that was deleted without cache/session sync-back; Street-owned temporary areas were cleaned and verified. This marker is the final durable Street write to the portable filesystem for this session. Use Windows Eject/Safely Remove Hardware before unplugging the drive.'+[Environment]::NewLine)
Write-Host ('Portable cleanup complete; committing final SAFE-TO-REMOVE marker: '+$safeToRemoveMarker) -ForegroundColor Green
Write-StreetUtf8NoBomDurable -Path $safeToRemoveMarker -Text $safeToRemoveText
$script:PortableSafeRemoveCommitted=$true
Set-StreetPortableStartupPhase -Phase 'complete' -Message 'Portable Street Advisory session completed cleanly; no further portable-filesystem writes are permitted for this launch.'
}catch{
    $startupError=$_.Exception.Message
    # If the final durable marker did not complete, never leave a partial/stale
    # SAFE-TO-REMOVE signal behind. Diagnostics may resume because no successful
    # safe-removal marker exists whose last-write guarantee must be preserved.
    if(-not[bool]$script:PortableSafeRemoveCommitted -and [bool]$script:PortableDiagnosticsSuppressedForFinalMarker){
        try{if(Test-Path -LiteralPath $safeToRemoveMarker -PathType Leaf){Remove-Item -LiteralPath $safeToRemoveMarker -Force -ErrorAction Stop}}catch{Write-Warning ('Portable final-marker cleanup failed: '+$_.Exception.Message)}
        $script:PortableStartupDiagnosticEnabled=$true
    }
    if(-not[string]::IsNullOrWhiteSpace([string]$script:PortableStartupFailurePhase)){
        $script:PortableStartupPhase=$script:PortableStartupFailurePhase
    }
    Write-StreetPortableStartupDiagnosticEvent -Status 'FAIL' -Phase $script:PortableStartupPhase -Message $startupError
    Write-StreetPortableStartupDiagnosticSummary -Status 'FAIL' -ErrorDetail $startupError
    if($script:PortableStartupDiagnosticEnabled -and (Test-Path -LiteralPath $startupDiagnosticLatest -PathType Leaf)){
        Write-Host ('Portable startup diagnostic: '+$startupDiagnosticLatest) -ForegroundColor Yellow
    }else{
        Write-Warning 'Portable startup diagnostic unavailable; no report file exists for this run.'
    }
    throw
}finally{
    Remove-Item Env:STREET_ADVISORY_PORTABLE_LAUNCH_TOKEN -ErrorAction SilentlyContinue
    Remove-Item Env:STREET_ADVISORY_PORTABLE_LAUNCH_PID -ErrorAction SilentlyContinue
    if($powerHoldActive){[void](Stop-StreetPortablePowerHold)}
    Exit-StreetControllerLock -LockPath $launcherLockPath -LockRecord $launcherLock
}
}catch{
    $fatalRecord=$_
    $fatalMessage=[string]$fatalRecord.Exception.Message
    $fatalPosition=''
    try{$fatalPosition=[string]$fatalRecord.InvocationInfo.PositionMessage}catch{}
    try{
        if($script:PortableStartupDiagnosticEnabled){
            Write-StreetPortableStartupDiagnosticEvent -Status 'FAIL' -Phase $script:PortableStartupPhase -Message $fatalMessage
            Write-StreetPortableStartupDiagnosticSummary -Status 'FAIL' -ErrorDetail $fatalMessage
        }
    }catch{}
    Write-Host ''
    Write-Host '===============================================================================' -ForegroundColor Red
    Write-Host '                 STREET ADVISORY PORTABLE STARTUP FAILED' -ForegroundColor Red
    Write-Host '===============================================================================' -ForegroundColor Red
    Write-Host ('Build : '+$script:StreetPortableControlBuild) -ForegroundColor Yellow
    Write-Host ('Phase : '+[string]$script:PortableStartupPhase) -ForegroundColor Yellow
    Write-Host ('Error : '+$fatalMessage) -ForegroundColor Red
    if(-not[string]::IsNullOrWhiteSpace($fatalPosition)){
        Write-Host 'Location:' -ForegroundColor Yellow
        Write-Host $fatalPosition -ForegroundColor Yellow
    }
    if($script:PortableStartupDiagnosticEnabled -and (Test-Path -LiteralPath $startupDiagnosticLatest -PathType Leaf)){
        Write-Host ('Diagnostic: '+$startupDiagnosticLatest) -ForegroundColor Yellow
    }
    Write-Host 'The launcher will return a non-zero exit code. The .bat wrapper will keep the window open.' -ForegroundColor Yellow
    exit 1
}
