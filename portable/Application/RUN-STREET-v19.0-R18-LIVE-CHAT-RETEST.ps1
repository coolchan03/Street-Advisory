[CmdletBinding()]
param([switch]$NoPause,[string]$JsonReportPath='')
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
$Pass=0;$Warn=0;$Fail=0
$script:Results=@()
$script:ExceptionContext=@()
$script:StructuredReleaseVersion='19.0-R18'

function Add-ChatResult {
    param([ValidateSet('PASS','WARN','FAIL')][string]$Status,[string]$Name,[string]$Detail='')
    if($Status -eq 'PASS'){$script:Pass++;$color='Green'}elseif($Status -eq 'WARN'){$script:Warn++;$color='Yellow'}else{$script:Fail++;$color='Red'}
    $row=[pscustomobject]@{Status=$Status;Name=$Name;Detail=$Detail}
    $script:Results=@($script:Results)+@($row)
    Write-Host ('['+$Status+'] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor $color
}

function Get-ChatTurnDiagnostic {
    param($Turn)
    if($null -eq $Turn){return 'transport=unknown; assistantChars=0; diagnostic=no turn object returned'}
    $parts=New-Object 'System.Collections.Generic.List[string]'
    $parts.Add('transport='+[string]$Turn.Transport)
    $parts.Add('assistantChars='+[string]([string]$Turn.AssistantText).Length)
    if($null -ne $Turn.PSObject.Properties['TransportFailure']){$parts.Add('transportFailure='+[string][bool]$Turn.TransportFailure)}
    if($null -ne $Turn.PSObject.Properties['OutputTruncated']){$parts.Add('outputTruncated='+[string][bool]$Turn.OutputTruncated)}
    if($null -ne $Turn.PSObject.Properties['Capture'] -and $null -ne $Turn.Capture){
        if($null -ne $Turn.Capture.PSObject.Properties['ExitCode']){$parts.Add('exitCode='+[string]$Turn.Capture.ExitCode)}
        if($null -ne $Turn.Capture.PSObject.Properties['WatchdogReason'] -and -not[string]::IsNullOrWhiteSpace([string]$Turn.Capture.WatchdogReason)){$parts.Add('watchdog='+[string]$Turn.Capture.WatchdogReason)}
    }
    if($null -ne $Turn.PSObject.Properties['Parsed'] -and $null -ne $Turn.Parsed){
        if($null -ne $Turn.Parsed.PSObject.Properties['Status']){$parts.Add('status='+[string]$Turn.Parsed.Status)}
        if($null -ne $Turn.Parsed.PSObject.Properties['Summary'] -and -not[string]::IsNullOrWhiteSpace([string]$Turn.Parsed.Summary)){
            $summary=([string]$Turn.Parsed.Summary -replace '[\r\n\t ]+',' ').Trim()
            if($summary.Length -gt 360){$summary=$summary.Substring(0,360)+'...'}
            $parts.Add('diagnostic='+$summary)
        }
    }
    return ($parts.ToArray() -join '; ')
}


function Get-ChatGatewayDiagnostic {
    $fallback='Gateway diagnostic helper was unavailable.'
    if(-not(Get-Command Invoke-StreetOpenClawCapture -CommandType Function -ErrorAction SilentlyContinue)){return $fallback}
    try{
        $probe=Invoke-StreetOpenClawCapture -Arguments @('gateway','status','--json','--require-rpc') -TimeoutSeconds 20 -Activity 'Collecting live-chat failure Gateway diagnostic'
        $output=([string]$probe.Output -replace '[\r\n\t ]+',' ').Trim()
        $output=($output -replace '(?i)(Authorization:\s*Bearer\s+)[^\s]+','$1***')
        $output=($output -replace '(?i)([?&](?:token|auth|api[_-]?key|key)=)[^&\s]+','$1***')
        if($output.Length -gt 1200){$output=$output.Substring(0,1200)+'...'}
        if([string]::IsNullOrWhiteSpace($output)){$output='no output'}
        return ('success='+[string][bool]$probe.Success+'; exit='+[string]$probe.ExitCode+'; output='+$output)
    }catch{
        return ('gateway diagnostic exception='+$_.Exception.GetType().FullName+': '+$_.Exception.Message)
    }
}

function Add-ChatExceptionContext {
    param([string]$Role,[System.Exception]$Exception)
    $exceptionType=$Exception.GetType().FullName
    $exceptionMessage=[string]$Exception.Message
    $gatewayDiagnostic=Get-ChatGatewayDiagnostic
    $row=[pscustomobject]@{role=$Role;exceptionType=$exceptionType;exceptionMessage=$exceptionMessage;gatewayDiagnostic=$gatewayDiagnostic}
    $script:ExceptionContext=@($script:ExceptionContext)+@($row)
    return $row
}

function Write-ChatStructuredResult {
    if([string]::IsNullOrWhiteSpace($JsonReportPath)){return}
    $record=[pscustomobject]@{
        schemaVersion=1
        releaseVersion=$script:StructuredReleaseVersion
        resultType='focused-retest'
        testName='live-chat'
        passCount=[int]$script:Pass
        warnCount=[int]$script:Warn
        failCount=[int]$script:Fail
        resultCount=@($script:Results).Count
        results=@($script:Results)
        exceptions=@($script:ExceptionContext)
    }
    if(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue){
        Write-StreetJsonAtomic -Path $JsonReportPath -Object $record -Depth 8
    }else{
        $json=$record|ConvertTo-Json -Depth 8
        [System.IO.File]::WriteAllText($JsonReportPath,$json,(New-Object System.Text.UTF8Encoding($false)))
    }
}

try{
    foreach($m in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\OpenClawAgentJson.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1','lib\OpenClawConfigMutation.ps1')){. (Join-Path $PackRoot $m)}
    $release=Get-StreetAdvisoryReleaseProfile
    $script:StructuredReleaseVersion=[string]$release.Version
    $learner=Get-StreetAdvisoryLearnerProfile
    $cases=@(
        [pscustomobject]@{Role='street';AgentId=[string]$learner.AgentId;Marker='STREET_CHAT_CERT_OK';RolePattern='current learner|learner'},
        [pscustomobject]@{Role='louis';AgentId='louis';Marker='LOUIS_CHAT_CERT_OK';RolePattern='independent reviewer|Judge'},
        [pscustomobject]@{Role='caine';AgentId='caine';Marker='CAINE_CHAT_CERT_OK';RolePattern='learning manager|Manager|coach'}
    )
    foreach($case in $cases){
        $displayRole=switch([string]$case.Role){'street'{'LEARNER'}'louis'{'JUDGE'}'caine'{'MANAGER'}default{([string]$case.Role).ToUpperInvariant()}}
        $personality=Get-StreetAdvisoryChatPersonalityPrompt -Role ([string]$case.Role)
        $personalityOk=(-not [string]::IsNullOrWhiteSpace([string]$personality) -and $personality -match '(?i)CHAT MODE ONLY' -and $personality -match ('(?i)'+[string]$case.RolePattern))
        Add-ChatResult $(if($personalityOk){'PASS'}else{'FAIL'}) ($displayRole+' chat personality prompt') ('chars='+[string]$personality.Length)
        $prompt=$personality+[Environment]::NewLine+[Environment]::NewLine+'LIVE CHAT TRANSPORT CERTIFICATION. Reply briefly and naturally. Please include this marker somewhere in the answer: '+[string]$case.Marker+'. Do not use tools or start research for this tiny check.'
        $turn=$null
        try{
            $turn=Invoke-StreetAdvisoryAgentTurn -AgentId ([string]$case.AgentId) -Prompt $prompt -TimeoutSeconds ([int]$release.SelfTestAgentTimeoutSeconds) -SessionLabel 'dashboard-chat'
        }catch{
            $ctx=Add-ChatExceptionContext -Role $displayRole -Exception $_.Exception
            Add-ChatResult 'FAIL' ($displayRole+' live OpenClaw dashboard-chat transport') ('role='+$displayRole+'; exceptionType='+[string]$ctx.exceptionType+'; exceptionMessage='+[string]$ctx.exceptionMessage+'; gatewayDiagnostic='+[string]$ctx.gatewayDiagnostic)
            continue
        }
        $transportOk=([bool]$turn.Success -and [string]$turn.Transport -eq 'openclaw' -and -not [string]::IsNullOrWhiteSpace([string]$turn.AssistantText))
        Add-ChatResult $(if($transportOk){'PASS'}else{'FAIL'}) ($displayRole+' live OpenClaw dashboard-chat transport') (Get-ChatTurnDiagnostic -Turn $turn)
        if($transportOk){
            $markerSeen=([string]$turn.AssistantText -match [regex]::Escape([string]$case.Marker))
            Add-ChatResult $(if($markerSeen){'PASS'}else{'WARN'}) ($displayRole+' bounded chat task adherence') $(if($markerSeen){'requested marker observed'}else{'transport succeeded but the local model omitted the optional marker; preserved as model-quality warning'})
        }
    }
}catch{
    $ctx=Add-ChatExceptionContext -Role 'SETUP' -Exception $_.Exception
    Add-ChatResult 'FAIL' 'Live chat retest setup exception' ('role=SETUP; exceptionType='+[string]$ctx.exceptionType+'; exceptionMessage='+[string]$ctx.exceptionMessage+'; gatewayDiagnostic='+[string]$ctx.gatewayDiagnostic)
}finally{
    try{Write-ChatStructuredResult}catch{Write-Host ('[WARN] Could not write structured live-chat result :: '+$_.Exception.Message) -ForegroundColor Yellow}
}
Write-Host ''
Write-Host ('SUMMARY: PASS='+$Pass+' | WARN='+$Warn+' | FAIL='+$Fail)
if(-not $NoPause){Write-Host 'Press Enter to close.';[void](Read-Host)}
if($Fail -gt 0){exit 1}else{exit 0}
