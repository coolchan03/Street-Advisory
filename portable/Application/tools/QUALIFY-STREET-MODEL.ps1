[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$CandidateModel,
    [switch]$ApplyOnPass,
    [switch]$PreviewOnly,
    [int]$ContextTokens=50000
)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\PathCompat.ps1','lib\AtomicFiles.ps1','lib\HostAdapter.ps1','lib\ControllerLock.ps1','lib\RuntimeTelemetry.ps1')){. (Join-Path $PackRoot $relative)}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
$CandidateModel=$CandidateModel.Trim()
if($CandidateModel -notmatch '^[a-zA-Z0-9][a-zA-Z0-9._/-]*(?::[a-zA-Z0-9][a-zA-Z0-9._-]*)?$' -or $CandidateModel -match '\.\.') {throw 'CandidateModel must be an installed Ollama model name/tag, not arguments or a path.'}
if(($CandidateModel -split '/')[-1] -notmatch ':'){$CandidateModel+=':latest'}
if($CandidateModel -ieq 'deepseek:latest' -and -not $PreviewOnly){throw 'Choose a distinct source tag; deepseek:latest is the managed runtime alias.'}
$activeModel=Get-StreetAdvisoryModelProfile
if(-not $PSBoundParameters.ContainsKey('ContextTokens')){$ContextTokens=[int]$activeModel.ContextTokens}
if($ContextTokens -ne [int]$activeModel.ContextTokens){throw 'Qualification ContextTokens must match the active production context; a smaller test does not qualify a larger runtime.'}
if($PreviewOnly -and $ApplyOnPass){throw '-PreviewOnly cannot be combined with -ApplyOnPass.'}
$previousJournal=Join-Path (Get-StreetAdvisoryHome) 'config/model-switch.json'
if(-not $PreviewOnly -and (Test-Path -LiteralPath $previousJournal -PathType Leaf)){
    $oldJournal=[IO.File]::ReadAllText($previousJournal,[Text.Encoding]::UTF8)|ConvertFrom-Json
    if([string]$oldJournal.status -eq 'SWITCHING'){throw 'An interrupted model switch needs MR rollback before another qualification/apply.'}
}
$maintenanceMutex=$null;$maintenanceHeld=$false
$qualificationLock=Enter-StreetWorkflowLock -Mode 'model-qualification' -ControllerName 'Street model qualification'
try{
if(-not $PreviewOnly){
    $maintenanceMutex=New-Object Threading.Mutex -ArgumentList $false,(Get-StreetInferenceMutexName)
    try{$maintenanceHeld=$maintenanceMutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$maintenanceHeld=$true}
    if(-not $maintenanceHeld){throw 'Another inference owns the model slot; model maintenance did not start.'}
}

if([string]$releaseProfile.CertificationProviderModel -ne 'ollama/deepseek'){throw 'Unexpected logical OpenClaw route; refusing model qualification.'}
if($ContextTokens -lt 1024 -or $ContextTokens -gt 262144){throw 'ContextTokens must be between 1024 and 262144.'}
$ollamaCommand=Get-Command ollama -ErrorAction Stop
$script:StreetModelQualificationOllama=[string]$ollamaCommand.Source

function Invoke-OllamaCli {
    param([Parameter(Mandatory=$true)][string[]]$Arguments,[switch]$IgnoreFailure)
    $out=[System.IO.Path]::GetTempFileName();$err=[System.IO.Path]::GetTempFileName()
    try{
        $proc=Start-Process -FilePath $script:StreetModelQualificationOllama -ArgumentList (@($Arguments | ForEach-Object { ConvertTo-StreetNativeArgument -Argument $_ }) -join ' ') -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
        if(-not $proc.WaitForExit(120000)){try{$proc.Kill()}catch{};throw 'Ollama CLI exceeded its 120-second command deadline.'}
        $stdout=[System.IO.File]::ReadAllText($out,[System.Text.Encoding]::Default);$stderr=[System.IO.File]::ReadAllText($err,[System.Text.Encoding]::Default)
        if($proc.ExitCode -ne 0 -and -not $IgnoreFailure){throw ('ollama '+($Arguments -join ' ')+' failed with exit code '+[string]$proc.ExitCode+': '+$stderr.Trim())}
        return [pscustomobject]@{ExitCode=[int]$proc.ExitCode;StdOut=$stdout;StdErr=$stderr}
    }finally{Remove-Item -LiteralPath $out,$err -Force -ErrorAction SilentlyContinue}
}

function Get-OllamaModelRow {
    param([Parameter(Mandatory=$true)][string]$Name)
    $response=Invoke-RestMethod -Uri ((Get-StreetOllamaBaseUri)+'/api/tags') -Method Get -TimeoutSec 30
    $rows=@($response.models | Where-Object { [string]$_.name -ceq $Name })
    if($rows.Count -gt 1){throw ('Ambiguous Ollama model identity: '+$Name)}
    if($rows.Count -eq 0){return $null}
    $digest=[string]$rows[0].digest
    if($digest -notmatch '^(?:sha256:)?[a-fA-F0-9]{64}$'){throw ('Ollama did not report a full SHA-256 manifest identity for '+$Name)}
    return [pscustomobject]@{Name=$Name;ID=$digest;Size=[int64]$rows[0].size}
}

function Get-CandidateCapabilities {
    param([Parameter(Mandatory=$true)][string]$Model)
    $body=@{model=$Model}|ConvertTo-Json -Compress
    $info=Invoke-RestMethod -Uri ((Get-StreetOllamaBaseUri)+'/api/show') -Method Post -ContentType 'application/json' -Body $body -TimeoutSec 30
    $capabilities=@($info.capabilities | ForEach-Object {[string]$_})
    if($capabilities.Count -gt 0 -and 'completion' -notin $capabilities){throw ('Candidate is not a text-completion model: '+$Model)}
    $limits=@($info.model_info.PSObject.Properties | Where-Object {$_.Name -match '\.context_length$'} | ForEach-Object {[int64]$_.Value})
    if($limits.Count -gt 0 -and ($limits | Measure-Object -Maximum).Maximum -lt $ContextTokens){throw ('Candidate declares less than the required '+$ContextTokens+' context. No model/config was changed.')}
    return [pscustomobject]@{Thinking=('thinking' -in $capabilities);Capabilities=$capabilities;DeclaredContext=$limits}
}

function Test-StreetCandidateProbeResult {
    param([Parameter(Mandatory=$true)][ValidateRange(0,2)][int]$ProbeIndex,[AllowEmptyString()][string]$Response='')
    if([string]::IsNullOrWhiteSpace($Response)){return $false}
    $text=$Response.ToLowerInvariant()
    switch($ProbeIndex){
        0 {
            $billing=($text -match '\bbilling\b' -and $text -match '\brate\b')
            $actual=($text -match '\bcollect(?:ed|ion)?\b|\bactual\b|\brealiz(?:ed|ation)\b')
            $effective=($text -match '\beffective\b|\brealiz(?:ed|ation)\b')
            return ($billing -and $actual -and $effective)
        }
        1 {return ($text -match '\b85(?:\.0+)?\s*%|\b85(?:\.0+)?\s*percent\b')}
        2 {
            $caution=($text -match 'caution|limited|weak|insufficient|bias|promotional')
            $corroboration=($text -match 'corroborat|independent|verify|cross-check|additional source|other source|single source')
            return ($caution -and $corroboration)
        }
    }
    return $false
}

$baseUri=Get-StreetOllamaBaseUri
function Invoke-CandidateProbe {
    param([string]$Model,[int]$ProbeIndex,[string]$Prompt,[int]$Predict=160)
    $started=Get-Date
    $caps=Get-CandidateCapabilities -Model $Model
    $response='';$last=$null;$budget=$Predict
    try{
        # No conversation state is reused. Retry only output-starvation, not a
        # substantive wrong answer. The successful budget is reported honestly.
        foreach($budget in @($Predict,512)){
            $request=@{model=$Model;prompt=$Prompt;stream=$false;keep_alive='10m';options=@{num_ctx=$ContextTokens;num_predict=$budget}}
            if($caps.Thinking){$request.think=$false}
            $last=Invoke-RestMethod -Uri ($baseUri+'/api/generate') -Method Post -ContentType 'application/json' -Body ($request|ConvertTo-Json -Depth 8) -TimeoutSec 600
            $response=[string]$last.response
            if(-not[string]::IsNullOrWhiteSpace($response)){break}
        }
        $running=Invoke-RestMethod -Uri ($baseUri+'/api/ps') -Method Get -TimeoutSec 15
        $modelRows=@($running.models|Where-Object{[string]$_.name -ceq $Model -or [string]$_.model -ceq $Model})
        $contextOk=($modelRows.Count -eq 1 -and [int]$modelRows[0].context_length -eq $ContextTokens)
        $transport=(-not[string]::IsNullOrWhiteSpace($response))
        $semantic=($transport -and (Test-StreetCandidateProbeResult -ProbeIndex $ProbeIndex -Response $response))
        return [pscustomobject]@{Success=($semantic -and $contextOk);TransportSuccess=$transport;SemanticPass=$semantic;ContextVerified=$contextOk;Model=$Model;ProbeIndex=$ProbeIndex;Seconds=[math]::Round(((Get-Date)-$started).TotalSeconds,1);Response=$response;OutputBudget=$budget;PromptTokens=[int]$last.prompt_eval_count;OutputTokens=[int]$last.eval_count;Error=$(if($contextOk){''}else{'Ollama /api/ps did not prove the production context.'})}
    }catch{
        return [pscustomobject]@{Success=$false;TransportSuccess=$false;SemanticPass=$false;ContextVerified=$false;Model=$Model;ProbeIndex=$ProbeIndex;Seconds=[math]::Round(((Get-Date)-$started).TotalSeconds,1);Response=$response;OutputBudget=$budget;Error=$_.Exception.Message}
    }
}

$prompts=@(
    'Give a one-sentence distinction between billing rate and collected effective rate for a law firm.',
    'A matter bills 100000 and collects 85000. State collected realization as a percentage and show only one sentence.',
    'State one reason a law-firm pricing claim supported by one vendor blog should be treated cautiously and say what evidence would strengthen it.'
)
$currentRow=Get-OllamaModelRow -Name 'deepseek:latest'
$candidateRow=Get-OllamaModelRow -Name $CandidateModel
if($null -eq $currentRow){throw 'Current runtime model deepseek:latest is not installed.'}
if($null -eq $candidateRow){throw ('Candidate model is not installed: '+$CandidateModel)}
$candidateCapabilities=Get-CandidateCapabilities -Model $CandidateModel
if($PreviewOnly){
    [pscustomobject]@{PreviewOnly=$true;Candidate=$CandidateModel;Digest=$candidateRow.ID;ContextRequired=$ContextTokens;Capabilities=$candidateCapabilities.Capabilities;ModelCalls=0;ConfigChanged=$false}|Format-List|Out-Host
    return
}


# Run one model at a time. Interleaving current/candidate probes would repeatedly
# unload/reload multi-gigabyte models and make qualification unnecessarily slow.
$currentResults=New-Object 'System.Collections.Generic.List[object]'
$candidateResults=New-Object 'System.Collections.Generic.List[object]'
for($i=0;$i -lt $prompts.Count;$i++){$currentResults.Add((Invoke-CandidateProbe -Model 'deepseek:latest' -ProbeIndex $i -Prompt $prompts[$i]))}
[void](Invoke-OllamaCli -Arguments @('stop','deepseek:latest') -IgnoreFailure)
for($i=0;$i -lt $prompts.Count;$i++){$candidateResults.Add((Invoke-CandidateProbe -Model $CandidateModel -ProbeIndex $i -Prompt $prompts[$i]))}
# Qualification must not leave the candidate runner occupying memory when the
# operator only asked for a comparison or when semantic qualification fails.
[void](Invoke-OllamaCli -Arguments @('stop',$CandidateModel) -IgnoreFailure)
$currentPass=@($currentResults|Where-Object{$_.Success}).Count
$candidatePass=@($candidateResults|Where-Object{$_.Success}).Count
$passed=($candidatePass -eq $prompts.Count)
Write-Host ('Candidate '+$CandidateModel+' semantic probes: '+$candidatePass+'/'+$prompts.Count+' passed. Current runtime baseline: '+$currentPass+'/'+$prompts.Count+'.')
for($i=0;$i -lt $prompts.Count;$i++){
    $candidateResult=$candidateResults[$i]
    Write-Host ('  probe '+[string]($i+1)+': '+$(if([bool]$candidateResult.Success){'PASS'}else{'FAIL'})+'; '+[string]$candidateResult.Seconds+'s')
}
if(-not $passed){throw 'Candidate qualification failed semantic checks; deepseek:latest was not changed.'}
if(-not $ApplyOnPass){Write-Host 'PASS: candidate qualified. No model alias or config was changed; use -ApplyOnPass to switch deliberately.';return}

$cfg=Get-StreetAdvisoryModelConfigPath
if(-not(Test-Path -LiteralPath $cfg -PathType Leaf)){throw ('Street Advisory model profile was not found: '+$cfg)}
$profileBeforeBytes=[IO.File]::ReadAllBytes($cfg)
$profileBefore=[System.IO.File]::ReadAllText($cfg,[System.Text.Encoding]::UTF8)
$profileObject=$profileBefore|ConvertFrom-Json
# Validate the complete current profile before entering the model/config transaction.
[void](ConvertTo-StreetAdvisoryModelProfile -Config $profileObject -ConfigPath $cfg -ProfileSource 'candidate')
if([string]$profileObject.runtimeModel -ne 'deepseek:latest' -or [string]$profileObject.providerModel -ne 'ollama/deepseek'){throw 'Current model profile no longer uses the certified logical runtime route; refusing candidate apply.'}
$rp=New-StreetAdvisoryRestorePoint -Reason ('model switch to '+$CandidateModel)
$rollbackBase='deepseek-rollback-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,4)
$rollback=$rollbackBase+':latest'
if($null -ne (Get-OllamaModelRow -Name $rollback)){throw ('Unexpected rollback alias collision: '+$rollback)}
$journalPath=Join-Path (Get-StreetAdvisoryHome) 'config/model-switch.json'
$plannedProfile=$profileBefore|ConvertFrom-Json
$plannedProfile.sourceModel=$CandidateModel
$plannedProfileText=($plannedProfile|ConvertTo-Json -Depth 8)+[Environment]::NewLine
$hashAlgorithm=[Security.Cryptography.SHA256]::Create()
try{
    $beforeHash=([BitConverter]::ToString($hashAlgorithm.ComputeHash($profileBeforeBytes))).Replace('-','').ToLowerInvariant()
    $plannedHash=([BitConverter]::ToString($hashAlgorithm.ComputeHash([Text.Encoding]::UTF8.GetBytes($plannedProfileText)))).Replace('-','').ToLowerInvariant()
}finally{$hashAlgorithm.Dispose()}
$journal=[pscustomobject]@{schemaVersion=1;status='PREPARED';startedAt=(Get-Date).ToString('o');previousDigest=[string]$currentRow.ID;candidateDigest=[string]$candidateRow.ID;candidate=$CandidateModel;rollbackAlias=$rollback;profileBefore=$profileBefore;profileBeforeBase64=[Convert]::ToBase64String($profileBeforeBytes);profileBeforeHash=$beforeHash;profileAfterHash=$plannedHash;restorePoint=[string]$rp.Id}
Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 12
$aliasMutationStarted=$false;$profileMutationStarted=$false
try{
    [void](Invoke-OllamaCli -Arguments @('cp','deepseek:latest',$rollback))
    $rollbackRow=Get-OllamaModelRow -Name $rollback
    if($null -eq $rollbackRow -or [string]$rollbackRow.ID -ne [string]$currentRow.ID){throw 'Rollback alias identity verification failed before candidate apply.'}

    $journal.status='SWITCHING';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 12
    if([string]$candidateRow.ID -ne [string]$currentRow.ID){
        [void](Invoke-OllamaCli -Arguments @('stop','deepseek:latest') -IgnoreFailure)
        $aliasMutationStarted=$true
        [void](Invoke-OllamaCli -Arguments @('rm','deepseek:latest'))
        [void](Invoke-OllamaCli -Arguments @('cp',$CandidateModel,'deepseek:latest'))
        $runtimeRow=Get-OllamaModelRow -Name 'deepseek:latest'
        if($null -eq $runtimeRow -or [string]$runtimeRow.ID -ne [string]$candidateRow.ID){throw ('Candidate runtime identity verification failed. candidate='+[string]$candidateRow.ID+' runtime='+$(if($null -ne $runtimeRow){[string]$runtimeRow.ID}else{'missing'}))}
    }

    $profileObject.sourceModel=$CandidateModel
    [void](ConvertTo-StreetAdvisoryModelProfile -Config $profileObject -ConfigPath $cfg -ProfileSource 'candidate')
    if((Get-FileHash -LiteralPath $cfg -Algorithm SHA256).Hash.ToLowerInvariant() -cne $beforeHash){throw 'Model profile changed during qualification; refusing to overwrite it.'}
    $profileMutationStarted=$true
    Write-StreetJsonAtomic -Path $cfg -Object $profileObject -Depth 8
    $profileAfter=Get-StreetAdvisoryModelProfile -ConfigPath $cfg
    if([string]$profileAfter.RuntimeModel -ne 'deepseek:latest' -or [string]$profileAfter.ProviderModel -ne 'ollama/deepseek' -or [string]$profileAfter.SourceModel -ne $CandidateModel){throw 'Model profile verification failed after candidate apply.'}
    $runtimeAfter=Get-OllamaModelRow -Name 'deepseek:latest'
    if($null -eq $runtimeAfter -or [string]$runtimeAfter.ID -ne [string]$candidateRow.ID){throw 'Final runtime alias identity check failed after profile update.'}
    $journal.status='COMMITTED';$journal.profileAfterHash=(Get-FileHash -LiteralPath $cfg -Algorithm SHA256).Hash.ToLowerInvariant();Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 12
    Write-Host ('PASS: candidate applied and verified. Restore point='+[string]$rp.Id+'; rollback alias='+$rollback+'; model ID='+[string]$runtimeAfter.ID)
}catch{
    $applyError=$_.Exception.Message
    try{
        if($profileMutationStarted){
            $rollbackProfileHash=(Get-FileHash -LiteralPath $cfg -Algorithm SHA256).Hash.ToLowerInvariant()
            if($rollbackProfileHash -ceq $plannedHash){Write-StreetBytesAtomic -Path $cfg -Bytes $profileBeforeBytes}
            elseif($rollbackProfileHash -cne $beforeHash){throw 'Profile changed externally during rollback; preserved it and the recovery journal for manual resolution.'}
        }
        if($aliasMutationStarted){
            [void](Invoke-OllamaCli -Arguments @('stop','deepseek:latest') -IgnoreFailure)
            $runtimeNow=Get-OllamaModelRow -Name 'deepseek:latest'
            if($null -ne $runtimeNow){[void](Invoke-OllamaCli -Arguments @('rm','deepseek:latest'))}
            [void](Invoke-OllamaCli -Arguments @('cp',$rollback,'deepseek:latest'))
        }
        $restoredRow=Get-OllamaModelRow -Name 'deepseek:latest'
        if($null -eq $restoredRow -or [string]$restoredRow.ID -ne [string]$currentRow.ID){throw 'rollback runtime identity did not match the pre-switch model'}
        $restoredProfile=[System.IO.File]::ReadAllText($cfg,[System.Text.Encoding]::UTF8)
        if($restoredProfile -ne $profileBefore){throw 'rollback model profile did not match the pre-switch profile'}
    }catch{throw ('Candidate apply failed: '+$applyError+'. Automatic rollback also failed: '+$_.Exception.Message+'. Restore point '+[string]$rp.Id+' is available.')}
    $journal.status='ROLLED_BACK';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 12
    throw ('Candidate apply failed and the previous runtime/profile were restored: '+$applyError+'. Rollback alias='+$rollback+'; restore point='+[string]$rp.Id)
}

}finally{
    if($maintenanceHeld -and -not $PreviewOnly -and (Get-Command Invoke-OllamaCli -CommandType Function -ErrorAction SilentlyContinue)){try{[void](Invoke-OllamaCli -Arguments @('stop',$CandidateModel) -IgnoreFailure)}catch{}}
    if($maintenanceHeld){try{$maintenanceMutex.ReleaseMutex()}catch{}}
    if($null -ne $maintenanceMutex){$maintenanceMutex.Dispose()}
    Exit-StreetWorkflowLock -WorkflowLock $qualificationLock
}
