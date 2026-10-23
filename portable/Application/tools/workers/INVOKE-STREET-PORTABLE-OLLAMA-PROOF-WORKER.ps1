[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BaseUrl,
    [Parameter(Mandatory=$true)][string]$Model,
    [ValidateRange(4096,50000)][int]$ContextTokens=16384,
    [Parameter(Mandatory=$true)][string]$ProgressPath,
    [Parameter(Mandatory=$true)][string]$ResultPath
)
$ErrorActionPreference='Stop'
function Write-OllamaProofJson {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Value)
    $parent=Split-Path -Parent $Path
    if(-not[string]::IsNullOrWhiteSpace($parent) -and -not(Test-Path -LiteralPath $parent -PathType Container)){[void](New-Item -ItemType Directory -Path $parent -Force)}
    $tmp=$Path+'.tmp-'+[guid]::NewGuid().ToString('N')
    try{[IO.File]::WriteAllText($tmp,(($Value|ConvertTo-Json -Depth 8)+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)));Move-Item -LiteralPath $tmp -Destination $Path -Force}
    finally{Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
}
function Write-OllamaProofProgress {
    param([string]$Phase,[string]$Detail='')
    Write-OllamaProofJson -Path $ProgressPath -Value ([pscustomobject][ordered]@{phase=$Phase;detail=$Detail;updated=(Get-Date).ToString('o');pid=$PID})
}
$clock=[Diagnostics.Stopwatch]::StartNew()
try{
    Write-OllamaProofProgress -Phase 'inference-request' -Detail ('Requesting real generation from '+$Model+' at context '+[string]$ContextTokens+'.')
    $body=[pscustomobject][ordered]@{model=$Model;prompt='Reply with exactly: STAGE2_OK';stream=$false;keep_alive='5m';options=[pscustomobject][ordered]@{num_ctx=$ContextTokens;num_predict=8;temperature=0}}
    # Qwen3 uses its small generation allowance for thinking by default; with
    # num_predict=8 the proof sees an empty response even when inference works.
    # The T3 profile explicitly requests non-thinking output. Keep the DeepSeek
    # T1 and other tiers unchanged.
    $disableQwen3Thinking=([string]$Model -match '^(?i:street-t3|qwen3):')
    if($disableQwen3Thinking){$body|Add-Member -NotePropertyName think -NotePropertyValue $false}
    $response=Invoke-RestMethod -Method Post -Uri ($BaseUrl.TrimEnd('/')+'/api/generate') -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 8 -Compress) -TimeoutSec 590 -ErrorAction Stop
    $text=[string]$response.response
    if([string]::IsNullOrWhiteSpace($text)){throw 'OLLAMA_EMPTY_GENERATION: /api/generate completed without assistant text.'}
    $clock.Stop();Write-OllamaProofProgress -Phase 'inference-complete' -Detail ('Generation completed in '+[Math]::Round($clock.Elapsed.TotalSeconds,3)+' seconds.')
    # F137: short warm speed probe (model already loaded) so the launcher can pick a smaller
    # model tier on slow computers. Best-effort: a failure here never fails the proof.
    $tokensPerSecond=0.0;$speedDetail='not measured'
    if($clock.Elapsed.TotalSeconds -lt 300){
        try{
            Write-OllamaProofProgress -Phase 'speed-probe' -Detail 'Measuring warm generation speed.'
            $speedBody=[pscustomobject][ordered]@{model=$Model;prompt='In three short sentences, explain what a fixed-fee legal engagement is.';stream=$false;keep_alive='5m';options=[pscustomobject][ordered]@{num_ctx=$ContextTokens;num_predict=64;temperature=0}}
            if($disableQwen3Thinking){$speedBody|Add-Member -NotePropertyName think -NotePropertyValue $false}
            $speed=Invoke-RestMethod -Method Post -Uri ($BaseUrl.TrimEnd('/')+'/api/generate') -ContentType 'application/json' -Body ($speedBody|ConvertTo-Json -Depth 8 -Compress) -TimeoutSec ([int][Math]::Max(10,[Math]::Min(150,540-$clock.Elapsed.TotalSeconds))) -ErrorAction Stop
            $evalCount=[double]$speed.eval_count;$evalNs=[double]$speed.eval_duration
            if($evalCount -gt 0 -and $evalNs -gt 0){$tokensPerSecond=[Math]::Round($evalCount/($evalNs/1e9),2);$speedDetail=([string]$evalCount+' tokens in '+[string][Math]::Round($evalNs/1e9,2)+'s')}
            else{$speedDetail='Ollama returned no eval timing'}
        }catch{$speedDetail=('speed probe failed: '+$_.Exception.Message)}
    }else{$speedDetail='skipped: cold load already used most of the proof budget'}
    Write-OllamaProofJson -Path $ResultPath -Value ([pscustomobject][ordered]@{Success=$true;Model=$Model;ContextTokens=$ContextTokens;Response=$text.Trim();ElapsedSeconds=[Math]::Round($clock.Elapsed.TotalSeconds,3);TokensPerSecond=$tokensPerSecond;SpeedDetail=$speedDetail;Completed=(Get-Date).ToString('o')})
    exit 0
}catch{
    if($clock.IsRunning){$clock.Stop()};$message=$_.Exception.Message
    try{Write-OllamaProofProgress -Phase 'inference-failed' -Detail $message}catch{}
    try{Write-OllamaProofJson -Path $ResultPath -Value ([pscustomobject][ordered]@{Success=$false;Model=$Model;ContextTokens=$ContextTokens;Response='';ElapsedSeconds=[Math]::Round($clock.Elapsed.TotalSeconds,3);Error=$message;Completed=(Get-Date).ToString('o')})}catch{}
    [Console]::Error.WriteLine('STREET_PORTABLE_OLLAMA_INFERENCE_FAILED: '+$message);exit 2
}
