# F128 inherits F127 port-owner diagnostics and adds low-memory-safe Ollama child limits.
function Get-StreetPortableOllamaPortOwnerDiagnostic {
    param([Parameter(Mandatory=$true)][int]$Port)
    $pidValue=0;$name='unknown';$path='unknown'
    try{
        if(Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue){
            $connections=@(Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue|Select-Object -First 1)
            if($connections.Count -gt 0){$pidValue=[int]$connections[0].OwningProcess}
        }
        if($pidValue -gt 0){$process=Get-Process -Id $pidValue -ErrorAction Stop;$name=[string]$process.ProcessName;try{$path=[string]$process.Path}catch{}}
    }catch{}
    return ('ownerPid='+$(if($pidValue -gt 0){[string]$pidValue}else{'unknown'})+'; ownerName='+$name+'; ownerPath='+$path)
}

# F47 Stage 2: one portable Ollama lifecycle shared by the real launcher and the standalone verifier.
function Start-StreetPortableOwnedOllama {
    param(
        [Parameter(Mandatory=$true)][string]$OllamaExecutable,
        [Parameter(Mandatory=$true)][string]$WorkingDirectory,
        [Parameter(Mandatory=$true)][string]$ProfileRoot,
        [string]$OllamaBaseUrl='http://127.0.0.1:11435',
        [switch]$CpuOnly,
        [switch]$PreferIntelVulkan
    )
    if(-not(Test-Path -LiteralPath $OllamaExecutable -PathType Leaf)){throw ('STREET_PORTABLE_OLLAMA_MISSING: '+$OllamaExecutable)}
    $baseUri=[Uri]$OllamaBaseUrl;$privatePort=[int]$baseUri.Port
    $baseHost=(([string]$baseUri.Host) -replace '^\[|\]$','').ToLowerInvariant()
    if($baseUri.Scheme -cne 'http' -or $baseHost -notin @('127.0.0.1','localhost','::1')){throw ('STREET_PORTABLE_OLLAMA_NON_LOOPBACK_REFUSED: '+$OllamaBaseUrl)}
    if([string]::IsNullOrWhiteSpace([string]$env:OLLAMA_MODELS)){throw 'STREET_PORTABLE_OLLAMA_MODELS_NOT_BOUND: OLLAMA_MODELS must point at the verified portable model store before launch.'}
    $profileRootFull=[IO.Path]::GetFullPath($ProfileRoot)
    $homeRoot=Join-Path $profileRootFull 'home';$localApp=Join-Path $profileRootFull 'LocalAppData';$roaming=Join-Path $profileRootFull 'AppData\Roaming'
    foreach($dir in @($profileRootFull,$homeRoot,$localApp,$roaming)){
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $dir -AllowMissingLeaf -Description 'portable Ollama disposable profile')}
        if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop|Out-Null}
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $dir -Description 'portable Ollama disposable profile')}
    }
    try{$listeners=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()|Where-Object Port -eq $privatePort)}catch{throw ('STREET_PORTABLE_OLLAMA_PORT_CHECK_FAILED: '+$_.Exception.Message)}
    if($listeners.Count -gt 0){$ownerDiag=Get-StreetPortableOllamaPortOwnerDiagnostic -Port $privatePort;throw ('STREET_PORTABLE_OLLAMA_ALREADY_RUNNING: private port '+[string]$privatePort+' is already listening; Street will not adopt an unowned server. '+$ownerDiag)}

    # F114 keeps the useful portable-profile isolation from F113, but applies it
    # directly to the Ollama child. This eliminates the parent-environment mutation
    # window entirely while retaining Street's private loopback-only network policy.
    $bindingHost=if($baseHost -eq '::1'){'[::1]'}else{$baseHost}
    $networkBinding=$bindingHost+':'+[string]$privatePort
    # F128: the private Ollama child must honor the same conservative context
    # ceiling already enforced by portable startup. Do not inherit a stale host
    # OLLAMA_CONTEXT_LENGTH from another installation/session. Keep one runner and
    # one loaded model to minimize memory pressure on 16-GB-class portable hosts.
    $portableContextCap=16384
    try{$candidateContextCap=[int]$env:STREET_ADVISORY_HOST_CONTEXT_CAP;if($candidateContextCap -ge 4096 -and $candidateContextCap -le 50000){$portableContextCap=$candidateContextCap}}catch{}
    $ollamaEnvironment=@{
        USERPROFILE=$homeRoot
        HOME=$homeRoot
        LOCALAPPDATA=$localApp
        APPDATA=$roaming
        OLLAMA_HOST=$networkBinding
        OLLAMA_CONTEXT_LENGTH=$portableContextCap
        OLLAMA_NUM_PARALLEL='1'
        OLLAMA_MAX_LOADED_MODELS='1'
    }
    # T3 + Intel Iris Xe: use compressed K/V cache only after focused memory
    # and evidence tests; CPU recovery and higher tiers retain their defaults.
    if(-not $CpuOnly -and $PreferIntelVulkan -and ([string]$env:STREET_ADVISORY_MODEL_TIER).Trim().ToUpperInvariant() -ceq 'T3'){
        $ollamaEnvironment.OLLAMA_FLASH_ATTENTION='1'
        $ollamaEnvironment.OLLAMA_KV_CACHE_TYPE='q8_0'
    }
    # A hung GPU discovery can leave Ollama listening but unable to answer even
    # /api/version. Only the recovery child receives these tested CPU settings;
    # normal launches retain GPU acceleration.
    if($CpuOnly){
        $ollamaEnvironment.OLLAMA_VULKAN='false'
        $ollamaEnvironment.CUDA_VISIBLE_DEVICES='-1'
        $ollamaEnvironment.GGML_VK_VISIBLE_DEVICES='-1'
        $ollamaEnvironment.ROCR_VISIBLE_DEVICES='-1'
        $ollamaEnvironment.HIP_VISIBLE_DEVICES='-1'
        $ollamaEnvironment.OLLAMA_LLM_LIBRARY='cpu_avx2'
        $ollamaEnvironment.OLLAMA_NO_CLOUD='true'
    }elseif($PreferIntelVulkan){
        # Only selected for a host whose actual graphics adapter is Intel Iris Xe.
        # The bundled Vulkan backend detects Vulkan0 when Intel iGPU support is
        # explicitly enabled; GPU discovery can be slower on portable exFAT.
        $ollamaEnvironment.OLLAMA_VULKAN='1'
        $ollamaEnvironment.OLLAMA_IGPU_ENABLE='1'
        $ollamaEnvironment.OLLAMA_LLM_LIBRARY='vulkan'
        $ollamaEnvironment.GGML_VK_VISIBLE_DEVICES='0'
        $ollamaEnvironment.CUDA_VISIBLE_DEVICES='-1'
        $ollamaEnvironment.HIP_VISIBLE_DEVICES='-1'
        $ollamaEnvironment.ROCR_VISIBLE_DEVICES='-1'
        $ollamaEnvironment.OLLAMA_NO_CLOUD='true'
    }
    $process=Start-StreetHostProcess -FilePath $OllamaExecutable -ArgumentList @('serve') -WorkingDirectory $WorkingDirectory -Hidden -ContainToParent -EnvironmentOverrides $ollamaEnvironment -EnvironmentRemovals @('OLLAMA_ORIGINS')
    if($null -eq $process){throw 'STREET_PORTABLE_OLLAMA_START_FAILED: owned Ollama process was not created.'}
    try{
        $snapshot=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$process.Id)
        if(-not[bool]$snapshot.Alive){throw 'STREET_PORTABLE_OLLAMA_START_IDENTITY_FAILED: bundled Ollama started without a provable process identity.'}
        return [pscustomobject][ordered]@{pid=[int]$process.Id;startTicks=[int64]$snapshot.StartTicks;startUtc=[string]$snapshot.StartUtc;executable=[IO.Path]::GetFullPath($OllamaExecutable);profileRoot=$profileRootFull;networkBinding=$networkBinding}
    }finally{$process.Dispose()}
}

function Invoke-StreetPortableOllamaHttpJsonProbe {
    param(
        [Parameter(Mandatory=$true)][string]$OllamaBaseUrl,
        [Parameter(Mandatory=$true)][ValidateSet('version','tags')][string]$Mode,
        [ValidateRange(1,10)][int]$TimeoutSeconds=3
    )
    $path=if($Mode -eq 'version'){'/api/version'}else{'/api/tags'}
    $uri=($OllamaBaseUrl.TrimEnd('/')+$path)
    $response=$null;$statusCode=0;$body='';$errorText='';$json=$null
    try{
        $request=[System.Net.HttpWebRequest]::Create($uri)
        $request.Method='GET';$request.Proxy=$null;$request.KeepAlive=$false;$request.AllowAutoRedirect=$false
        $request.Timeout=([int]$TimeoutSeconds*1000);$request.ReadWriteTimeout=([int]$TimeoutSeconds*1000)
        try{$response=[System.Net.HttpWebResponse]$request.GetResponse()}
        catch [System.Net.WebException]{if($null -ne $_.Exception.Response){$response=[System.Net.HttpWebResponse]$_.Exception.Response}else{throw}}
        $statusCode=[int]$response.StatusCode
        $stream=$response.GetResponseStream()
        if($null -ne $stream){
            $reader=New-Object System.IO.StreamReader($stream)
            try{
                $maximumCharacters=262144;$buffer=New-Object 'char[]' 8192;$builder=New-Object System.Text.StringBuilder
                while(($count=$reader.Read($buffer,0,$buffer.Length)) -gt 0){
                    if(($builder.Length+$count) -gt $maximumCharacters){throw ('OLLAMA_PROBE_RESPONSE_TOO_LARGE: '+$path+' exceeded 256 KiB.')}
                    [void]$builder.Append($buffer,0,$count)
                }
                $body=$builder.ToString()
            }finally{$reader.Dispose()}
        }
        if(-not[string]::IsNullOrWhiteSpace($body)){$json=$body|ConvertFrom-Json -ErrorAction Stop}
    }catch{$errorText=$_.Exception.Message}
    finally{if($null -ne $response){try{$response.Dispose()}catch{}}}
    $success=($statusCode -eq 200 -and $null -ne $json)
    if($Mode -eq 'version'){$success=($success -and $null -ne $json.PSObject.Properties['version'] -and -not[string]::IsNullOrWhiteSpace([string]$json.version))}
    $detail=('path='+$path+'; statusCode='+[string]$statusCode+'; error='+$(if([string]::IsNullOrWhiteSpace($errorText)){'<none>'}else{$errorText}))
    return [pscustomobject][ordered]@{Success=[bool]$success;Json=$json;StatusCode=$statusCode;Path=$path;Detail=$detail}
}

function Wait-StreetPortableOwnedOllamaReady {
    param(
        [Parameter(Mandatory=$true)][string]$OllamaBaseUrl,
        [Parameter(Mandatory=$true)][string]$RequiredModel,
        [Parameter(Mandatory=$true)]$Record,
        [ValidateRange(5,600)][int]$TimeoutSeconds=180,
        [string]$ModelsRoot='',
        [ValidateRange(1,10)][int]$ProbeTimeoutSeconds=3,
        [ValidateRange(0,120)][int]$ModelListGraceSeconds=30,
        [string]$PortableRoot='',
        [string]$PortableInstanceId='',
        [ValidateRange(1,60)][int]$MediaIdentityCheckIntervalSeconds=5
    )
    $clock=[Diagnostics.Stopwatch]::StartNew();$lastMediaCheck=-1;$lastDetail='';$apiReadyAt=$null;$lastTagsDetail='not attempted';$staticTagVerified=$false
    if(-not[string]::IsNullOrWhiteSpace($ModelsRoot)){
        if(-not(Test-Path -LiteralPath $ModelsRoot -PathType Container)){throw ('STREET_PORTABLE_OLLAMA_MODEL_STORE_MISSING: '+$ModelsRoot)}
        $staticTagVerified=[bool](Test-StreetPortableOllamaRequiredTag -ModelsRoot $ModelsRoot -ModelTag $RequiredModel)
        if(-not $staticTagVerified){throw ('STREET_PORTABLE_OLLAMA_REQUIRED_TAG_MISSING: '+$RequiredModel+' is absent from the verified portable model store.')}
    }
    try{
        while($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds){
            $elapsed=[int][Math]::Floor($clock.Elapsed.TotalSeconds)
            $identity=Get-StreetProcessIdentity -ProcessId ([int]$Record.pid) -ExpectedStartUtc ([string]$Record.startUtc)
            if(-not $identity.Alive){throw 'STREET_PORTABLE_OLLAMA_EXITED_EARLY: owned Ollama exited before readiness.'}
            if(-not $identity.MatchesExpected){throw ('PROCESS_IDENTITY_MISMATCH: portable Ollama PID '+[string]$Record.pid+' was reused before readiness.')}
            if(-not[string]::IsNullOrWhiteSpace($PortableRoot) -and -not[string]::IsNullOrWhiteSpace($PortableInstanceId) -and ($lastMediaCheck -lt 0 -or ($elapsed-$lastMediaCheck) -ge $MediaIdentityCheckIntervalSeconds)){
                [void](Assert-StreetPortableMediaIdentity -PortableRoot $PortableRoot -PortableInstanceId $PortableInstanceId)
                $lastMediaCheck=$elapsed
            }
            $versionProbe=Invoke-StreetPortableOllamaHttpJsonProbe -OllamaBaseUrl $OllamaBaseUrl -Mode version -TimeoutSeconds $ProbeTimeoutSeconds
            if([bool]$versionProbe.Success){
                if($null -eq $apiReadyAt){$apiReadyAt=$clock.Elapsed.TotalSeconds}
                $tagsProbe=Invoke-StreetPortableOllamaHttpJsonProbe -OllamaBaseUrl $OllamaBaseUrl -Mode tags -TimeoutSeconds $ProbeTimeoutSeconds
                $lastTagsDetail=[string]$tagsProbe.Detail
                if([bool]$tagsProbe.Success){
                    $names=@($tagsProbe.Json.models|ForEach-Object{[string]$_.name})
                    if($names -contains $RequiredModel){return [pscustomobject]@{Success=$true;ElapsedSeconds=[Math]::Round($clock.Elapsed.TotalSeconds,3);Models=@($names);Verification='api-tags';Version=[string]$versionProbe.Json.version}}
                    $lastDetail=('required model '+$RequiredModel+' absent from /api/tags; found='+($names -join ','))
                }else{$lastDetail=('Ollama API is live but /api/tags is not ready: '+$lastTagsDetail)}
                if($staticTagVerified -and (($clock.Elapsed.TotalSeconds-[double]$apiReadyAt) -ge $ModelListGraceSeconds)){
                    # Safeguard: do not let a slow /api/tags enumeration veto an owned, live
                    # Ollama server when the USB model store has already proven the required
                    # tag. The immediately following real /api/generate proof is authoritative.
                    return [pscustomobject]@{Success=$true;ElapsedSeconds=[Math]::Round($clock.Elapsed.TotalSeconds,3);Models=@($RequiredModel);Verification='verified-static-store-generation-required';Version=[string]$versionProbe.Json.version;TagProbeDetail=$lastTagsDetail}
                }
            }else{$lastDetail=('Ollama /api/version not ready: '+[string]$versionProbe.Detail)}
            Start-Sleep -Milliseconds 500
        }
    }finally{$clock.Stop()}
    throw ('STREET_PORTABLE_OLLAMA_NOT_READY: '+$lastDetail+'; processAlive=True; apiReady='+[string]($null -ne $apiReadyAt)+'; tagProbe='+$lastTagsDetail)
}

function Invoke-StreetPortableOllamaGenerationProof {
    param(
        [Parameter(Mandatory=$true)][string]$OllamaBaseUrl,
        [Parameter(Mandatory=$true)][string]$RequiredModel,
        [Parameter(Mandatory=$true)][string]$RuntimeDirectory,
        [Parameter(Mandatory=$true)][string]$WorkerScriptPath,
        [ValidateRange(4096,50000)][int]$ContextTokens=16384,
        [ValidateRange(30,600)][int]$TimeoutSeconds=600,
        [string]$PortableRoot='',
        [string]$PortableInstanceId='',
        [ValidateRange(1,60)][int]$MediaIdentityCheckIntervalSeconds=15
    )
    if(-not(Test-Path -LiteralPath $RuntimeDirectory -PathType Container)){[void](New-Item -ItemType Directory -Path $RuntimeDirectory -Force)}
    $nonce=[guid]::NewGuid().ToString('N')
    $progressPath=Join-Path $RuntimeDirectory ('ollama-proof-'+$nonce+'-progress.json')
    $resultPath=Join-Path $RuntimeDirectory ('ollama-proof-'+$nonce+'-result.json')
    try{
        $run=Invoke-StreetPortableBoundedWorker -ScriptPath $WorkerScriptPath -Arguments @('-BaseUrl',$OllamaBaseUrl,'-Model',$RequiredModel,'-ContextTokens',[string]$ContextTokens,'-ProgressPath',$progressPath,'-ResultPath',$resultPath) -ProgressPath $progressPath -ResultPath $resultPath -TimeoutSeconds $TimeoutSeconds -Description 'portable Ollama cold-load/generation proof' -PortableRoot $PortableRoot -PortableInstanceId $PortableInstanceId -NoticeIntervalSeconds 15 -MediaIdentityCheckIntervalSeconds $MediaIdentityCheckIntervalSeconds
        if([bool]$run.TimedOut){throw ('STREET_PORTABLE_OLLAMA_COLD_LOAD_TIMEOUT: real '+[string]$ContextTokens+'-token generation did not finish inside '+[string]$TimeoutSeconds+' seconds.')}
        if([int]$run.ExitCode -ne 0){throw ('STREET_PORTABLE_OLLAMA_INFERENCE_WORKER_EXIT: '+[string]$run.ExitCode)}
        if($null -eq $run.Result -or -not[bool]$run.Result.Success){throw ('STREET_PORTABLE_OLLAMA_INFERENCE_FAILED: '+$(if($null -ne $run.Result){[string]$run.Result.Error}else{'worker result missing'}))}
        if([string]::IsNullOrWhiteSpace([string]$run.Result.Response)){throw 'STREET_PORTABLE_OLLAMA_EMPTY_RESPONSE: generation completed without assistant text.'}
        return $run.Result
    }finally{
        Remove-Item -LiteralPath $progressPath -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $resultPath -Force -ErrorAction SilentlyContinue
    }
}

function Assert-StreetPortableOwnedOllamaQuiescent {
    param([Parameter(Mandatory=$false)]$Record,[int]$Port=11435)
    $problems=New-Object 'System.Collections.Generic.List[string]'
    if($null -ne $Record){
        $identity=Get-StreetProcessIdentity -ProcessId ([int]$Record.pid) -ExpectedStartUtc ([string]$Record.startUtc)
        if($identity.Alive -and $identity.MatchesExpected){$problems.Add('owned Ollama PID '+[string]$Record.pid+' is still alive')}
        elseif($identity.Alive -and -not $identity.MatchesExpected){$problems.Add('PROCESS_IDENTITY_MISMATCH: Ollama PID '+[string]$Record.pid+' was reused')}
    }
    try{
        $listeners=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()|Where-Object Port -eq $Port)
        if($listeners.Count -gt 0){$problems.Add('private Ollama port '+[string]$Port+' is still listening')}
    }catch{$problems.Add('private Ollama port check failed: '+$_.Exception.Message)}
    if($problems.Count -gt 0){throw ('STREET_PORTABLE_OLLAMA_NOT_QUIESCENT: '+($problems.ToArray() -join ' | '))}
    return $true
}

function Stop-StreetPortableOwnedOllama {
    param(
        [Parameter(Mandatory=$false)]$Record,
        [string]$OllamaBaseUrl='http://127.0.0.1:11435',
        [string]$ModelName=''
    )
    $errors=New-Object 'System.Collections.Generic.List[string]'
    if(-not[string]::IsNullOrWhiteSpace($ModelName)){
        try{
            $unload=[pscustomobject][ordered]@{model=$ModelName;keep_alive=0}
            [void](Invoke-RestMethod -Uri ($OllamaBaseUrl.TrimEnd('/')+'/api/generate') -Method Post -ContentType 'application/json' -Body ($unload|ConvertTo-Json -Compress) -TimeoutSec 30 -ErrorAction Stop)
        }catch{
            # Server may already be gone. Final quiescence verification is authoritative.
            $errors.Add('unload: '+$_.Exception.Message)
        }
    }
    if($null -ne $Record){
        for($attempt=1;$attempt -le 3;$attempt++){
            try{
                $identity=Get-StreetProcessIdentity -ProcessId ([int]$Record.pid) -ExpectedStartUtc ([string]$Record.startUtc)
                if(-not $identity.Alive){break}
                if(-not $identity.MatchesExpected){throw ('PROCESS_IDENTITY_MISMATCH: refusing to terminate reused PID '+[string]$Record.pid+'.')}
                [void](Stop-StreetOwnedProcessTree -ProcessId ([int]$Record.pid) -ProcessStartUtc ([string]$Record.startUtc) -GraceMilliseconds 1500)
            }catch{$errors.Add('stop attempt '+[string]$attempt+': '+$_.Exception.Message)}
            Start-Sleep -Milliseconds 350
        }
    }
    try{[void](Assert-StreetPortableOwnedOllamaQuiescent -Record $Record)}catch{$errors.Add($_.Exception.Message)}
    if($errors.Count -gt 0){
        try{[void](Assert-StreetPortableOwnedOllamaQuiescent -Record $Record);return $true}catch{}
        throw ('STREET_PORTABLE_OLLAMA_CLEANUP_FAILED: '+($errors.ToArray() -join ' | '))
    }
    return $true
}
