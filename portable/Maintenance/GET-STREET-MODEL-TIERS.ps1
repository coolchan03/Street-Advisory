[CmdletBinding()]
param(
    [ValidateSet('ALL','T2','T3','T4')][string]$Tier='ALL',
    [switch]$Yes,
    [switch]$PreflightOnly,
    [ValidateRange(1,5)][int]$MaxAttempts=3,
    [string]$PortableRoot=''
)
Set-StrictMode -Version 2
$ErrorActionPreference='Stop'
$ScriptDir=[IO.Path]::GetFullPath($PSScriptRoot)
$Root=if([string]::IsNullOrWhiteSpace($PortableRoot)){
    [IO.Path]::GetFullPath((Join-Path $ScriptDir '..')).TrimEnd('\')
}else{[IO.Path]::GetFullPath($PortableRoot).TrimEnd('\')}
$PortableOllama=Join-Path $Root 'Runtime\Ollama\ollama.exe'
$PortableOllamaDir=Split-Path -Parent $PortableOllama
$PortableModels=Join-Path $Root 'OllamaModels'
$RunStamp=(Get-Date).ToString('yyyyMMdd-HHmmss')
$LogRoot=Join-Path $env:TEMP ('StreetAdvisory-ModelTierLogs-'+$RunStamp)
$StageRoot=Join-Path $env:TEMP ('StreetAdvisory-ModelTierStage-'+[guid]::NewGuid().ToString('N'))
$TierDefs=@(
    [pscustomobject]@{Id='T2';Alias='street-t2';Source='deepseek-r1:8b-llama-distill-q4_K_M';Description='Middle - DeepSeek R1 Distill Llama 8B, Q4_K_M';ApproxGB=4.9},
    [pscustomobject]@{Id='T3';Alias='street-t3';Source='qwen3:4b-q4_K_M';Description='Lower - Qwen3 4B, Q4_K_M';ApproxGB=2.6},
    [pscustomobject]@{Id='T4';Alias='street-t4';Source='llama3.2:3b-instruct-q4_K_M';Description='Emergency - Llama 3.2 3B Instruct, Q4_K_M';ApproxGB=2.0}
)
function Split-OllamaModelName {
    param([Parameter(Mandatory=$true)][string]$Model)
    $name=$Model;$tag='latest'
    if($Model -match '^(?<n>[^:]+):(?<t>.+)$'){$name=$Matches['n'];$tag=$Matches['t']}
    [pscustomobject]@{Name=$name;Tag=$tag}
}
function Get-ManifestPath {
    param([string]$ModelsRoot,[string]$Model)
    $p=Split-OllamaModelName $Model
    Join-Path $ModelsRoot ('manifests\registry.ollama.ai\library\'+$p.Name+'\'+$p.Tag)
}
function Test-TierInstalled {
    param($Def)
    Test-Path -LiteralPath (Get-ManifestPath -ModelsRoot $PortableModels -Model ($Def.Alias+':latest')) -PathType Leaf
}
function Test-RegistryManifest {
    param($Def)
    $p=Split-OllamaModelName $Def.Source
    $uri='https://registry.ollama.ai/v2/library/'+$p.Name+'/manifests/'+$p.Tag
    $sw=[Diagnostics.Stopwatch]::StartNew()
    try{
        $r=Invoke-WebRequest -UseBasicParsing -Uri $uri -Method Get -TimeoutSec 20
        if([int]$r.StatusCode -ne 200){throw ('HTTP '+[int]$r.StatusCode)}
        return ('PASS '+$Def.Source+' | '+$r.RawContentLength+' manifest bytes | '+[int]$sw.ElapsedMilliseconds+' ms')
    }catch{throw ('Registry manifest check failed for '+$Def.Source+': '+$_.Exception.Message)}
}
function Get-StageBytes {
    param([string]$ModelsRoot)
    $b=Join-Path $ModelsRoot 'blobs'
    if(-not(Test-Path -LiteralPath $b -PathType Container)){return [int64]0}
    $measure=Get-ChildItem -LiteralPath $b -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
    if($null -eq $measure -or $null -eq $measure.Sum){return [int64]0}
    return [int64]$measure.Sum
}
function Stop-StalePortableOllama {
    if(-not(Test-Path -LiteralPath $PortableOllama -PathType Leaf)){throw ('Portable Ollama is missing: '+$PortableOllama)}
    $exe=[IO.Path]::GetFullPath($PortableOllama)
    $servers=@(Get-CimInstance Win32_Process -Filter "Name='ollama.exe'" -ErrorAction SilentlyContinue|Where-Object{
        -not[string]::IsNullOrWhiteSpace([string]$_.ExecutablePath) -and
        [IO.Path]::GetFullPath([string]$_.ExecutablePath).Equals($exe,[StringComparison]::OrdinalIgnoreCase) -and
        [string]$_.CommandLine -match '(?i)\bserve\b'
    })
    foreach($s in $servers){
        Write-Host ('Cleaning prior portable Ollama server PID '+$s.ProcessId+'...') -ForegroundColor Yellow
        try{Stop-Process -Id ([int]$s.ProcessId) -Force -ErrorAction SilentlyContinue}catch{}
        $until=[DateTime]::UtcNow.AddSeconds(12)
        do{Start-Sleep -Milliseconds 250;$p=Get-Process -Id ([int]$s.ProcessId) -ErrorAction SilentlyContinue}while($p -and -not $p.HasExited -and [DateTime]::UtcNow -lt $until)
        if($p -and -not $p.HasExited){
            throw ('A previous portable Ollama server is wedged (PID '+$s.ProcessId+'). Restart Windows once, then rerun this installer. No model files were changed.')
        }
    }
}
function Copy-OllamaRuntimeToStage {
    param([string]$Destination)
    New-Item -ItemType Directory -Path $Destination -Force|Out-Null
    & robocopy.exe $PortableOllamaDir $Destination /E /COPY:DAT /R:2 /W:2 /NFL /NDL /NP /NJH /NJS | Out-Null
    $rc=$LASTEXITCODE
    if($rc -gt 7){throw ('Could not stage the portable Ollama runtime on C:. robocopy exit '+$rc)}
    $exe=Join-Path $Destination 'ollama.exe'
    if(-not(Test-Path -LiteralPath $exe -PathType Leaf)){throw 'Staged Ollama executable is missing.'}
    return $exe
}
function Get-FreeStagePort {
    $listeners=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners())
    foreach($port in 11436..11445){
        if(@($listeners|Where-Object Port -eq $port).Count -eq 0){return $port}
    }
    throw 'No free staging Ollama port is available in 11436-11445.'
}
function Start-StageServer {
    param([string]$Exe,[string]$ModelsRoot,[int]$Port,[string]$LogPrefix)
    $env:OLLAMA_HOST=('127.0.0.1:'+$Port)
    $env:OLLAMA_MODELS=$ModelsRoot
    $env:OLLAMA_KEEP_ALIVE='0'
    New-Item -ItemType Directory -Path $ModelsRoot -Force|Out-Null
    $out=$LogPrefix+'.server.out.txt';$err=$LogPrefix+'.server.err.txt'
    $p=Start-Process -FilePath $Exe -ArgumentList @('serve') -WorkingDirectory (Split-Path -Parent $Exe) -PassThru -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err
    $ready=$false
    for($i=0;$i -lt 60;$i++){
        if($p.HasExited){break}
        try{Invoke-RestMethod -Uri ('http://127.0.0.1:'+$Port+'/api/version') -TimeoutSec 2|Out-Null;$ready=$true;break}catch{Start-Sleep -Seconds 1}
    }
    if(-not $ready){
        try{if(-not $p.HasExited){Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue}}catch{}
        throw ('Staging Ollama did not become ready on port '+$Port+'. See '+$err)
    }
    return $p
}
function Stop-StageServer {
    param($Process)
    if($null -eq $Process){return}
    try{if(-not $Process.HasExited){Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue}}catch{}
    try{$Process.WaitForExit(10000)|Out-Null}catch{}
}
function Remove-StagePartials {
    param([string]$ModelsRoot)
    $blobRoot=Join-Path $ModelsRoot 'blobs'
    if(-not(Test-Path -LiteralPath $blobRoot -PathType Container)){return}
    foreach($f in @(Get-ChildItem -LiteralPath $blobRoot -File -Force -ErrorAction SilentlyContinue)){
        if($f.Length -eq 0 -or $f.Name -match '(?i)partial|\.tmp$'){
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
        }
    }
}
function Invoke-ModelPull {
    param([string]$Exe,[string]$ModelsRoot,[string]$Source,[string]$LogPrefix,[double]$ApproxGB)
    $out=$LogPrefix+'.pull.out.txt';$err=$LogPrefix+'.pull.err.txt'
    $p=Start-Process -FilePath $Exe -ArgumentList @('pull',$Source) -WorkingDirectory (Split-Path -Parent $Exe) -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
    $sw=[Diagnostics.Stopwatch]::StartNew();$lastBytes=Get-StageBytes $ModelsRoot
    $lastGrowth=[DateTime]::UtcNow;$lastNotice=[DateTime]::UtcNow.AddSeconds(-60);$reason=''
    while(-not $p.WaitForExit(2000)){
        $bytes=Get-StageBytes $ModelsRoot
        if($bytes -gt $lastBytes){$lastBytes=$bytes;$lastGrowth=[DateTime]::UtcNow}
        if(([DateTime]::UtcNow-$lastNotice).TotalSeconds -ge 30){
            $pct=if($ApproxGB -gt 0){[Math]::Min(99,[Math]::Round(($bytes/1GB)/$ApproxGB*100,1))}else{0}
            Write-Host ('    download active | staged '+('{0:N2}' -f ($bytes/1GB))+' GB | ~'+$pct+'% | elapsed '+[int]$sw.Elapsed.TotalMinutes+'m')
            $lastNotice=[DateTime]::UtcNow
        }
        if($sw.Elapsed.TotalHours -ge 3){$reason='three-hour model pull ceiling reached';break}
        if($bytes -gt 0 -and ([DateTime]::UtcNow-$lastGrowth).TotalMinutes -ge 7){$reason='no staged-byte growth for seven minutes';break}
    }
    if(-not[string]::IsNullOrWhiteSpace($reason)){try{Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue}catch{};try{$p.WaitForExit(10000)|Out-Null}catch{}}
    $exit=if($p.HasExited){[int]$p.ExitCode}else{-1}
    $tail='';foreach($f in @($out,$err)){if(Test-Path $f){$tail+=(Get-Content -LiteralPath $f -Tail 20 -ErrorAction SilentlyContinue)-join ' '}}
    [pscustomobject]@{Success=([string]::IsNullOrWhiteSpace($reason) -and $exit -eq 0);ExitCode=$exit;Reason=$reason;Tail=($tail -replace '[\r\n]+',' ');Bytes=$lastBytes}
}
function Get-AliasPayload {
    param([string]$ModelsRoot,[string]$Alias)
    $manifestPath=Get-ManifestPath -ModelsRoot $ModelsRoot -Model ($Alias+':latest')
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ('Alias manifest missing after pull/copy: '+$manifestPath)}
    $m=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json
    $items=New-Object 'System.Collections.Generic.List[object]'
    foreach($x in @($m.config)+@($m.layers)){
        if($null -eq $x){continue}
        $digest=[string]$x.digest
        if($digest -notmatch '^sha256:(?<h>[0-9a-f]{64})$'){throw ('Invalid blob digest in alias manifest: '+$digest)}
        $items.Add([pscustomobject]@{Digest=$digest;Hash=$Matches['h'];Size=[int64]$x.size})
    }
    [pscustomobject]@{ManifestPath=$manifestPath;Manifest=$m;Items=@($items.ToArray())}
}
function Assert-BlobHash {
    param([string]$Path,[string]$Hash,[int64]$Size)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Missing blob: '+$Path)}
    $f=Get-Item -LiteralPath $Path -Force
    if($f.Length -ne $Size){throw ('Blob size mismatch: '+$Path+' expected='+$Size+' actual='+$f.Length)}
    $actual=([string](Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash).ToLowerInvariant()
    if($actual -cne $Hash){throw ('Blob SHA256 mismatch: '+$Path)}
}
function Remove-PortablePartialDownloads {
    $blobRoot=Join-Path $PortableModels 'blobs'
    if(-not(Test-Path -LiteralPath $blobRoot -PathType Container)){return}
    foreach($f in @(Get-ChildItem -LiteralPath $blobRoot -File -Force -ErrorAction SilentlyContinue)){
        if($f.Length -eq 0 -or $f.Name -match '(?i)partial|\.tmp$'){
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
        }
    }
}
function Install-AliasToPortable {
    param([string]$StageModels,$Def)
    $payload=Get-AliasPayload -ModelsRoot $StageModels -Alias $Def.Alias
    $portableBlobs=Join-Path $PortableModels 'blobs';New-Item -ItemType Directory -Path $portableBlobs -Force|Out-Null
    $incoming=Join-Path $PortableModels ('.street-tier-incoming\'+$Def.Id+'-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $incoming -Force|Out-Null
    try{
        foreach($item in @($payload.Items)){
            $name='sha256-'+$item.Hash
            $src=Join-Path $StageModels ('blobs\'+$name)
            Assert-BlobHash -Path $src -Hash $item.Hash -Size $item.Size
            $dst=Join-Path $portableBlobs $name
            if(Test-Path -LiteralPath $dst -PathType Leaf){
                try{Assert-BlobHash -Path $dst -Hash $item.Hash -Size $item.Size;Write-Host ('    blob already verified on USB: '+$name);continue}catch{Remove-Item -LiteralPath $dst -Force -ErrorAction Stop}
            }
            $tmp=Join-Path $incoming $name
            Write-Host ('    copying verified blob to USB: '+$name+' ('+('{0:N2}' -f ($item.Size/1GB))+' GB)')
            Copy-Item -LiteralPath $src -Destination $tmp -Force -ErrorAction Stop
            Assert-BlobHash -Path $tmp -Hash $item.Hash -Size $item.Size
            Move-Item -LiteralPath $tmp -Destination $dst -ErrorAction Stop
        }
        $destManifest=Get-ManifestPath -ModelsRoot $PortableModels -Model ($Def.Alias+':latest')
        New-Item -ItemType Directory -Path (Split-Path -Parent $destManifest) -Force|Out-Null
        $manifestTmp=$destManifest+'.installing'
        Copy-Item -LiteralPath $payload.ManifestPath -Destination $manifestTmp -Force -ErrorAction Stop
        [void]([IO.File]::ReadAllText($manifestTmp,[Text.Encoding]::UTF8)|ConvertFrom-Json)
        if(Test-Path -LiteralPath $destManifest){Remove-Item -LiteralPath $destManifest -Force -ErrorAction Stop}
        Move-Item -LiteralPath $manifestTmp -Destination $destManifest -ErrorAction Stop
    }finally{Remove-Item -LiteralPath $incoming -Recurse -Force -ErrorAction SilentlyContinue}
}
if(-not(Test-Path -LiteralPath $PortableOllama -PathType Leaf)){throw ('Portable Ollama runtime is missing: '+$PortableOllama)}
if(-not(Test-Path -LiteralPath $PortableModels -PathType Container)){throw ('Portable model store is missing: '+$PortableModels)}
$selected=@($TierDefs|Where-Object{$Tier -eq 'ALL' -or $_.Id -eq $Tier})
Write-Host '==============================================================================='
Write-Host '  Street Advisory model tiers - reliable staged installer'
Write-Host '==============================================================================='
foreach($d in $TierDefs){
    $state=if(Test-TierInstalled $d){'installed'}else{'not installed'}
    Write-Host ('  '+$d.Id+'  '+$d.Description+'  ~'+$d.ApproxGB+' GB  -> '+$state)
}
Write-Host ''
Write-Host 'Checking official Ollama registry manifests...'
foreach($d in $selected){Write-Host ('  '+(Test-RegistryManifest $d))}
if($PreflightOnly){Write-Host 'PRECHECK PASS - no model data was downloaded or changed.';exit 0}
$needed=@($selected|Where-Object{-not(Test-TierInstalled $_)})
if($needed.Count -eq 0){Write-Host 'All requested model tiers are already installed.' -ForegroundColor Green;exit 0}
if(-not $Yes){
    $answer=Read-Host ('Install '+(($needed|ForEach-Object{$_.Id}) -join ', ')+' using safe C: staging? Type Y to continue')
    if($answer.Trim().ToUpperInvariant() -ne 'Y'){Write-Host 'No changes made.';exit 0}
}
Stop-StalePortableOllama
$c=Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
$required=[int64](([double](($needed|Measure-Object ApproxGB -Maximum).Maximum)+3.0)*1GB)
if([int64]$c.FreeSpace -lt $required){throw ('C: needs at least '+[Math]::Ceiling($required/1GB)+' GB free for one-model staging. Free now: '+[Math]::Round($c.FreeSpace/1GB,1)+' GB.')}
Remove-PortablePartialDownloads
New-Item -ItemType Directory -Path $LogRoot,$StageRoot -Force -ErrorAction Stop|Out-Null
$StageRuntime=Join-Path $StageRoot 'runtime'
$StageOllama=Copy-OllamaRuntimeToStage -Destination $StageRuntime
$oldHost=$env:OLLAMA_HOST;$oldModels=$env:OLLAMA_MODELS;$oldKeep=$env:OLLAMA_KEEP_ALIVE
$server=$null
try{
    foreach($d in $needed){
        Write-Host '';Write-Host ('--- '+$d.Id+': '+$d.Description) -ForegroundColor Cyan
        $StageModels=Join-Path $StageRoot ('models-'+$d.Id)
        Remove-Item -LiteralPath $StageModels -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Path $StageModels -Force|Out-Null
        $success=$false;$last=$null
        for($attempt=1;$attempt -le $MaxAttempts -and -not $success;$attempt++){
            if($attempt -eq 3){Write-Host '    third attempt: rebuilding a completely clean C: staging model store.' -ForegroundColor Yellow;Remove-Item -LiteralPath $StageModels -Recurse -Force -ErrorAction SilentlyContinue;New-Item -ItemType Directory -Path $StageModels -Force|Out-Null}
            $port=Get-FreeStagePort
            $logPrefix=Join-Path $LogRoot ($d.Id+'-attempt-'+$attempt)
            $server=Start-StageServer -Exe $StageOllama -ModelsRoot $StageModels -Port $port -LogPrefix $logPrefix
            Write-Host ('    pulling '+$d.Source+' on C: staging (attempt '+$attempt+'/'+$MaxAttempts+')...')
            $last=Invoke-ModelPull -Exe $StageOllama -ModelsRoot $StageModels -Source $d.Source -LogPrefix $logPrefix -ApproxGB $d.ApproxGB
            if($last.Success){$success=$true;break}
            Write-Warning ('Pull attempt '+$attempt+' failed: '+$(if($last.Reason){$last.Reason}else{'exit '+$last.ExitCode})+' | '+$last.Tail)
            Stop-StageServer $server;$server=$null
            if($attempt -eq 2){Remove-StagePartials $StageModels}
            Start-Sleep -Seconds 2
        }
        if(-not $success){throw ($d.Id+' could not be downloaded after '+$MaxAttempts+' bounded attempts. Logs: '+$LogRoot)}
        $copyBody=@{source=$d.Source;destination=($d.Alias+':latest')}|ConvertTo-Json -Compress
        Invoke-RestMethod -Uri ('http://127.0.0.1:'+$port+'/api/copy') -Method Post -ContentType 'application/json' -Body $copyBody -TimeoutSec 30|Out-Null
        [void](Get-AliasPayload -ModelsRoot $StageModels -Alias $d.Alias)
        Stop-StageServer $server;$server=$null
        Write-Host ('    download complete; verifying and installing '+$d.Alias+' onto USB...')
        Install-AliasToPortable -StageModels $StageModels -Def $d
        if(-not(Test-TierInstalled $d)){throw ($d.Id+' manifest was not installed on the portable model store.')}
        Write-Host ('    '+$d.Id+' PASS - '+$d.Alias+':latest installed and verified.') -ForegroundColor Green
        Remove-Item -LiteralPath $StageModels -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Host '';Write-Host 'MODEL TIER INSTALLATION PASS' -ForegroundColor Green
    Write-Host ('Logs: '+$LogRoot)
}finally{
    Stop-StageServer $server
    if($null -eq $oldHost){Remove-Item Env:OLLAMA_HOST -ErrorAction SilentlyContinue}else{$env:OLLAMA_HOST=$oldHost}
    if($null -eq $oldModels){Remove-Item Env:OLLAMA_MODELS -ErrorAction SilentlyContinue}else{$env:OLLAMA_MODELS=$oldModels}
    if($null -eq $oldKeep){Remove-Item Env:OLLAMA_KEEP_ALIVE -ErrorAction SilentlyContinue}else{$env:OLLAMA_KEEP_ALIVE=$oldKeep}
    Remove-Item -LiteralPath $StageRoot -Recurse -Force -ErrorAction SilentlyContinue
}
