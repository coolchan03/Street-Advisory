# Local evidence identities: successful stages are reusable only for identical
# executable payload, profiles, installed command metadata and active config.
function Get-StreetCertificationFingerprint {
    param([Parameter(Mandatory=$true)][string]$PackRoot,[switch]$PayloadOnly)
    $parts=New-Object 'System.Collections.Generic.List[string]'
    foreach($file in @(Get-ChildItem -LiteralPath $PackRoot -Recurse -File -Force | Where-Object {
        $_.Extension -in @('.ps1','.py','.bat','.sh','.json') -and $_.Name -notin @('PACKAGE-MANIFEST.json') -and $_.FullName -notmatch '[\\/]__pycache__[\\/]'
    } | Sort-Object FullName)){
        $relative=$file.FullName.Substring($PackRoot.TrimEnd('\','/').Length).Replace('\','/')
        $parts.Add($relative+'='+[string](Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash)
    }
    $parts.Add('engine='+[string]$PSVersionTable.PSVersion+'|'+[Environment]::OSVersion.VersionString+'|'+[Environment]::MachineName+'|'+[IO.Path]::GetTempPath())
    if(-not $PayloadOnly){
        $homeRoot=Get-StreetAdvisoryHome
        $paths=@((Join-Path $homeRoot 'config/model-profile-r3.json'),(Join-Path $homeRoot 'config/learner-profile.json'))
        $ocState=if($env:OPENCLAW_STATE_DIR){$env:OPENCLAW_STATE_DIR}else{Join-Path (Get-StreetHostHomeDirectory) '.openclaw'}
        $paths+=if($env:OPENCLAW_CONFIG_PATH){$env:OPENCLAW_CONFIG_PATH}else{Join-Path $ocState 'openclaw.json'}
        foreach($path in $paths){$parts.Add($path+'='+$(if(Test-Path -LiteralPath $path -PathType Leaf){[string](Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash}else{'MISSING'}))}
        $parts.Add('PowerShell='+[string]$PSVersionTable.PSVersion)
        foreach($name in @('ollama','openclaw','python')){
            $cmd=Get-Command $name -CommandType Application,ExternalScript -ErrorAction SilentlyContinue|Select-Object -First 1
            if($null -ne $cmd){
                $item=Get-Item -LiteralPath $cmd.Source;$parts.Add($name+'='+$item.FullName+'|'+$item.Length+'|'+$item.LastWriteTimeUtc.Ticks)
                if($name -eq 'openclaw'){
                    $pkg=Join-Path (Split-Path -Parent $item.FullName) 'node_modules/openclaw/package.json'
                    if(Test-Path -LiteralPath $pkg -PathType Leaf){$parts.Add('openclaw-package='+[string](Get-FileHash -LiteralPath $pkg -Algorithm SHA256).Hash)}
                }
            }
        }
        # The model store can change without changing a tag in model-profile.json.
        try{$base=Get-StreetOllamaBaseUri;$tags=Invoke-RestMethod -Uri ($base.TrimEnd('/')+'/api/tags') -TimeoutSec 3
            foreach($model in @($tags.models|Sort-Object name)){$parts.Add('model='+[string]$model.name+'|'+[string]$model.digest)}
        }catch{$parts.Add('model-inventory=UNAVAILABLE')}
    }
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($parts -join "`n"))))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
}

function Test-StreetReusableCertificationResult {
    param($Result,[Parameter(Mandatory=$true)][string]$Fingerprint)
    return ($null -ne $Result -and $Result.status -in @('PASS','WARN') -and
        $null -ne $Result.PSObject.Properties['fingerprint'] -and
        [string]$Result.fingerprint -ceq $Fingerprint)
}

function Get-StreetCertificationOwnerHeartbeat {
    param(
        $Owner,
        [string]$StateBase=''
    )
    $heartbeat=$null
    try{$heartbeat=Get-StreetHeartbeatStatus -StateBase $StateBase}catch{
        return [pscustomobject]@{Status='UNKNOWN';AgeSeconds=-1;Record=$null;MatchesOwner=$false;Detail=('Heartbeat status failed: '+$_.Exception.Message)}
    }
    if($null -eq $Owner){
        return [pscustomobject]@{Status=[string]$heartbeat.Status;AgeSeconds=[int]$heartbeat.AgeSeconds;Record=$heartbeat.Record;MatchesOwner=$false;Detail=[string]$heartbeat.Detail}
    }
    if($null -eq $heartbeat.Record){
        return [pscustomobject]@{Status='UNKNOWN';AgeSeconds=[int]$heartbeat.AgeSeconds;Record=$null;MatchesOwner=$false;Detail=[string]$heartbeat.Detail}
    }

    $ownerPid=0;$heartbeatPid=0
    try{$ownerPid=[int]$Owner.pid}catch{}
    try{$heartbeatPid=[int]$heartbeat.Record.pid}catch{}
    $identityMatches=($ownerPid -gt 0 -and $heartbeatPid -eq $ownerPid)
    if($identityMatches){
        $ownerStart='';$heartbeatStart=''
        try{$ownerStart=[string]$Owner.processStartUtc}catch{}
        try{$heartbeatStart=[string]$heartbeat.Record.processStartUtc}catch{}
        if(-not[string]::IsNullOrWhiteSpace($ownerStart) -and -not[string]::IsNullOrWhiteSpace($heartbeatStart)){
            try{
                $ownerUtc=[datetime]::Parse($ownerStart).ToUniversalTime()
                $heartbeatUtc=[datetime]::Parse($heartbeatStart).ToUniversalTime()
                if([Math]::Abs(($ownerUtc-$heartbeatUtc).TotalSeconds) -gt 2){$identityMatches=$false}
            }catch{$identityMatches=$false}
        }
    }
    if(-not $identityMatches){
        return [pscustomobject]@{Status='UNKNOWN';AgeSeconds=[int]$heartbeat.AgeSeconds;Record=$heartbeat.Record;MatchesOwner=$false;Detail='Controller heartbeat does not match the current workflow owner identity.'}
    }
    return [pscustomobject]@{Status=[string]$heartbeat.Status;AgeSeconds=[int]$heartbeat.AgeSeconds;Record=$heartbeat.Record;MatchesOwner=$true;Detail=[string]$heartbeat.Detail}
}

function Get-StreetCertificationAdmissionSnapshot {
    param([string]$StateBase='')
    $owner=$null;$workflowError=''
    try{$owner=Get-StreetWorkflowLockOwner}catch{
        $workflowError=[string]$_.Exception.Message
        $owner=[pscustomobject]@{
            pid=0;controller='Street Advisory workflow';Mode='UNKNOWN-WORKFLOW-OWNER';startedAt='';processStartUtc='';OwnershipSource='metadata-error';AdmissionError=$workflowError
        }
    }

    $inference=$null;$inferenceError=''
    try{$inference=Get-StreetInferenceSystemStatus}catch{
        $inferenceError=[string]$_.Exception.Message
        $inference=[pscustomobject]@{Busy=$true;OwnerAlive=$false;Owner=$null;Runners=@();DetachedAgentProcesses=@();AdmissionError=$inferenceError}
    }

    $heartbeat=Get-StreetCertificationOwnerHeartbeat -Owner $owner -StateBase $StateBase
    $ready=($null -eq $owner -and -not[bool]$inference.Busy -and [string]::IsNullOrWhiteSpace($workflowError) -and [string]::IsNullOrWhiteSpace($inferenceError))
    return [pscustomobject]@{
        Ready=$ready
        Owner=$owner
        WorkflowError=$workflowError
        Inference=$inference
        InferenceError=$inferenceError
        Heartbeat=$heartbeat
    }
}

function Wait-StreetCertificationAdmission {
    param(
        [string]$StateBase='',
        [ValidateRange(0,30)][double]$WaitForIdleMinutes=0,
        [switch]$RequestSafeStop,
        [string]$ContextLabel='CERTIFICATION'
    )
    $effectiveWaitMinutes=[double]$WaitForIdleMinutes
    if($RequestSafeStop -and $effectiveWaitMinutes -le 0){$effectiveWaitMinutes=2.0}
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $safeStopRequested=$false
    $safeStopDetail=''
    $lastReportSecond=-999
    try{
        while($true){
            $snapshot=Get-StreetCertificationAdmissionSnapshot -StateBase $StateBase
            if([bool]$snapshot.Ready){
                return [pscustomobject]@{
                    Ready=$true;Owner=$snapshot.Owner;WorkflowError=$snapshot.WorkflowError;Inference=$snapshot.Inference;InferenceError=$snapshot.InferenceError;Heartbeat=$snapshot.Heartbeat;
                    SafeStopRequested=$safeStopRequested;SafeStopDetail=$safeStopDetail;WaitedSeconds=[int][Math]::Ceiling($watch.Elapsed.TotalSeconds);EffectiveWaitMinutes=$effectiveWaitMinutes
                }
            }

            if($RequestSafeStop -and -not $safeStopRequested){
                $safeStopRequested=$true
                try{
                    $stop=Request-StreetAdvisorySafeStop -GraceSeconds 60 -Action 'DASHBOARD'
                    $safeStopDetail=[string]$stop.Detail
                }catch{$safeStopDetail=('SAFE_STOP_REQUEST_FAILED: '+$_.Exception.Message)}
            }

            if($effectiveWaitMinutes -le 0 -or $watch.Elapsed.TotalMinutes -ge $effectiveWaitMinutes){
                return [pscustomobject]@{
                    Ready=$false;Owner=$snapshot.Owner;WorkflowError=$snapshot.WorkflowError;Inference=$snapshot.Inference;InferenceError=$snapshot.InferenceError;Heartbeat=$snapshot.Heartbeat;
                    SafeStopRequested=$safeStopRequested;SafeStopDetail=$safeStopDetail;WaitedSeconds=[int][Math]::Ceiling($watch.Elapsed.TotalSeconds);EffectiveWaitMinutes=$effectiveWaitMinutes
                }
            }

            $elapsedSecond=[int][Math]::Floor($watch.Elapsed.TotalSeconds)
            if(($elapsedSecond-$lastReportSecond) -ge 10){
                $heartbeatText=if($null -ne $snapshot.Heartbeat){[string]$snapshot.Heartbeat.Status}else{'UNKNOWN'}
                Write-Host ('[INFO] '+$ContextLabel+' admission waiting for Street/OpenClaw idle state; elapsed='+[string]$elapsedSecond+'s; heartbeat='+$heartbeatText+'.') -ForegroundColor Cyan
                $lastReportSecond=$elapsedSecond
            }
            Start-Sleep -Seconds 2
        }
    }finally{$watch.Stop()}
}
