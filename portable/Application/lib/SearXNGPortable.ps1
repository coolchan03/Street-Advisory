# Street Advisory portable SearXNG sidecar. Windows-only, USB-resident, lazy-started by web research.
$script:StreetSearXNGApplicationRoot=[IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$script:StreetSearXNGExpectedCommit='374939b888c8644b408b793fe42d584454631cec'
$script:StreetSearXNGPort=18888

function Get-StreetSearXNGPortableRoot {
    $candidate=([string]$env:STREET_ADVISORY_PORTABLE_ROOT).Trim()
    if([string]::IsNullOrWhiteSpace($candidate)){$candidate=Split-Path -Parent $script:StreetSearXNGApplicationRoot}
    return [IO.Path]::GetFullPath($candidate).TrimEnd([char[]]@('\','/'))
}

function Get-StreetSearXNGOwnerToken {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $instance=''
    $identity=Join-Path $PortableRoot 'portable-runtime.json'
    if(Test-Path -LiteralPath $identity -PathType Leaf){try{$instance=[string](([IO.File]::ReadAllText($identity,[Text.Encoding]::UTF8)|ConvertFrom-Json).portableInstanceId)}catch{}}
    if([string]::IsNullOrWhiteSpace($instance)){$instance=$PortableRoot.ToLowerInvariant()}
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$bytes=$sha.ComputeHash([Text.Encoding]::UTF8.GetBytes('street-searxng|'+$instance));return ([BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant())}finally{$sha.Dispose()}
}

function Get-StreetSearXNGContext {
    $root=Get-StreetSearXNGPortableRoot
    $runtime=Join-Path $root 'Runtime\SearXNG'
    # A regular C: installation uses the existing recovery assets, not a second
    # USB-style runtime under the Git checkout. Portable installs keep their own Runtime.
    if(-not(Test-Path -LiteralPath (Join-Path $runtime 'searxng.commit') -PathType Leaf)){
        $configured=([string]$env:STREET_ADVISORY_SEARXNG_RUNTIME_ROOT).Trim()
        if(-not[string]::IsNullOrWhiteSpace($configured)){
            $runtime=[IO.Path]::GetFullPath($configured)
        }elseif(-not(Test-Path -LiteralPath (Join-Path $root 'portable-runtime.json') -PathType Leaf)){
            $localAssets=[IO.Path]::GetFullPath((Join-Path $root '..\..\..\assets\Runtime\SearXNG'))
            if(Test-Path -LiteralPath (Join-Path $localAssets 'searxng.commit') -PathType Leaf){$runtime=$localAssets}
        }
    }
    $stateHome=([string]$env:STREET_ADVISORY_HOME).Trim()
    if([string]::IsNullOrWhiteSpace($stateHome)){
        if(Test-Path -LiteralPath (Join-Path $root 'portable-runtime.json') -PathType Leaf){$stateHome=Join-Path $root 'StreetAdvisoryData'}
        else{$stateHome=Join-Path $env:LOCALAPPDATA 'StreetAdvisoryAI'}
    }else{$stateHome=[IO.Path]::GetFullPath($stateHome)}
    $stateRoot=Join-Path $stateHome 'runtime\searxng'
    return [pscustomobject][ordered]@{
        PortableRoot=$root;RuntimeRoot=$runtime;StateRoot=$stateRoot;Python=(Join-Path $runtime 'python\python.exe');Pythonw=(Join-Path $runtime 'python\pythonw.exe')
        Settings=(Join-Path $runtime 'settings.yml');CommitFile=(Join-Path $runtime 'searxng.commit');SourceRoot=(Join-Path $runtime 'searxng\searx')
        Runner=(Join-Path $script:StreetSearXNGApplicationRoot 'tools\searxng_runner.py');TempRoot=(Join-Path $stateRoot 'tmp');SecretFile=(Join-Path $stateRoot 'secret_key')
        Port=$script:StreetSearXNGPort;ExpectedCommit=$script:StreetSearXNGExpectedCommit;OwnerToken=(Get-StreetSearXNGOwnerToken -PortableRoot $root)
    }
}

function Test-StreetSearXNGRuntimeAvailable {
    if($env:OS -ne 'Windows_NT'){return $false}
    $c=Get-StreetSearXNGContext
    foreach($path in @($c.Python,$c.Pythonw,$c.Settings,$c.CommitFile,$c.Runner)){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $false}}
    if(-not(Test-Path -LiteralPath $c.SourceRoot -PathType Container)){return $false}
    try{if(([IO.File]::ReadAllText($c.CommitFile,[Text.Encoding]::UTF8)).Trim() -cne $c.ExpectedCommit){return $false}}catch{return $false}
    return $true
}

function Get-StreetSearXNGListeners {
    param([int]$Port=$script:StreetSearXNGPort)
    if($env:OS -ne 'Windows_NT'){return @()}
    try{return @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop)}catch{return @()}
}

function Test-StreetSearXNGOwnedProcess {
    param([Parameter(Mandatory=$true)][int]$ProcessId,[Parameter(Mandatory=$true)]$Context)
    try{$p=Get-CimInstance Win32_Process -Filter ("ProcessId = "+$ProcessId) -ErrorAction Stop}catch{return $false}
    $exe=[string]$p.ExecutablePath;$cmd=[string]$p.CommandLine
    if([string]::IsNullOrWhiteSpace($exe) -or -not $exe.Equals([string]$Context.Pythonw,[StringComparison]::OrdinalIgnoreCase)){return $false}
    if($cmd.IndexOf([string]$Context.Runner,[StringComparison]::OrdinalIgnoreCase) -lt 0){return $false}
    if($cmd.IndexOf([string]$Context.OwnerToken,[StringComparison]::Ordinal) -lt 0){return $false}
    return $true
}

function Start-StreetSearXNG {
    param([ValidateRange(5,120)][int]$StartupTimeoutSeconds=90)
    if(-not(Test-StreetSearXNGRuntimeAvailable)){throw 'SEARXNG_RUNTIME_UNAVAILABLE: the pinned portable SearXNG runtime is incomplete or does not match the certified commit.'}
    $c=Get-StreetSearXNGContext
    $listeners=@(Get-StreetSearXNGListeners -Port $c.Port)
    if($listeners.Count -gt 0){
        $pids=@($listeners|Select-Object -ExpandProperty OwningProcess -Unique)
        if($pids.Count -eq 1 -and @($listeners|Where-Object{$_.LocalAddress -ne '127.0.0.1'}).Count -eq 0 -and (Test-StreetSearXNGOwnedProcess -ProcessId ([int]$pids[0]) -Context $c)){
            try{$h=Invoke-WebRequest -Uri ('http://127.0.0.1:'+$c.Port+'/') -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop;if([int]$h.StatusCode -eq 200){return [pscustomobject]@{Started=$false;Pid=[int]$pids[0];Port=[int]$c.Port;Context=$c}}}catch{}
        }
        throw ('SEARXNG_PORT_OCCUPIED: port '+[string]$c.Port+' is already in use by an unowned or unhealthy listener; Street will not take it over.')
    }
    New-Item -ItemType Directory -Force -Path $c.TempRoot,(Split-Path -Parent $c.SecretFile)|Out-Null
    if(-not(Test-Path -LiteralPath $c.SecretFile -PathType Leaf)){
        $bytes=New-Object byte[] 32;$rng=[Security.Cryptography.RandomNumberGenerator]::Create();try{$rng.GetBytes($bytes)}finally{$rng.Dispose()}
        [IO.File]::WriteAllText($c.SecretFile,[BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant(),(New-Object Text.UTF8Encoding($false)))
    }
    $secret=([IO.File]::ReadAllText($c.SecretFile,[Text.Encoding]::UTF8)).Trim();if([string]::IsNullOrWhiteSpace($secret)){throw 'SEARXNG_SECRET_EMPTY: portable secret file is empty.'}
    $envNames=@('TEMP','TMP','PYTHONDONTWRITEBYTECODE','SEARXNG_SETTINGS_PATH','SEARXNG_PORT','SEARXNG_BIND_ADDRESS','SEARXNG_BASE_URL','SEARXNG_SECRET');$old=@{}
    foreach($name in $envNames){$old[$name]=[Environment]::GetEnvironmentVariable($name,'Process')}
    $initial=$null
    try{
        $env:TEMP=$c.TempRoot;$env:TMP=$c.TempRoot;$env:PYTHONDONTWRITEBYTECODE='1';$env:SEARXNG_SETTINGS_PATH=$c.Settings;$env:SEARXNG_PORT=[string]$c.Port;$env:SEARXNG_BIND_ADDRESS='127.0.0.1';$env:SEARXNG_BASE_URL=('http://127.0.0.1:'+$c.Port+'/');$env:SEARXNG_SECRET=$secret
        $runnerArguments='"'+$c.Runner+'" --street-owner-token '+$c.OwnerToken
        $initial=Start-Process -FilePath $c.Pythonw -ArgumentList $runnerArguments -WorkingDirectory $c.RuntimeRoot -WindowStyle Hidden -PassThru -ErrorAction Stop
        $deadline=[DateTime]::UtcNow.AddSeconds($StartupTimeoutSeconds)
        $lastHttp='not-ready';$lastListener='not-observed';$startupClock=[Diagnostics.Stopwatch]::StartNew()
        do{
            Start-Sleep -Milliseconds 500
            try{$h=Invoke-WebRequest -Uri ('http://127.0.0.1:'+$c.Port+'/') -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop;$lastHttp=[string]$h.StatusCode}catch{$h=$null;$lastHttp=$_.Exception.GetType().Name}
            if($null -ne $h -and [int]$h.StatusCode -eq 200){
                $active=@(Get-StreetSearXNGListeners -Port $c.Port);$pids=@($active|Select-Object -ExpandProperty OwningProcess -Unique)
                $lastListener=('listeners='+$active.Count+' owners='+$pids.Count+' addresses='+(@($active|ForEach-Object {[string]$_.LocalAddress}|Select-Object -Unique)-join ','))
                if($pids.Count -eq 1 -and @($active|Where-Object{$_.LocalAddress -ne '127.0.0.1'}).Count -eq 0 -and (Test-StreetSearXNGOwnedProcess -ProcessId ([int]$pids[0]) -Context $c)){return [pscustomobject]@{Started=$true;Pid=[int]$pids[0];Port=[int]$c.Port;Context=$c}}
            }
        }while([DateTime]::UtcNow -lt $deadline)
        $initial.Refresh()
        throw ('SEARXNG_START_TIMEOUT: localhost health/ownership proof did not pass within '+[string]$StartupTimeoutSeconds+' seconds; elapsed='+[math]::Round($startupClock.Elapsed.TotalSeconds,1)+'s; pythonExited='+[string]$initial.HasExited+'; HTTP='+$lastHttp+'; '+$lastListener+'.')
    }catch{
        $active=@(Get-StreetSearXNGListeners -Port $c.Port);foreach($listener in $active){if(Test-StreetSearXNGOwnedProcess -ProcessId ([int]$listener.OwningProcess) -Context $c){try{Stop-Process -Id ([int]$listener.OwningProcess) -Force -ErrorAction SilentlyContinue}catch{}}}
        if($null -ne $initial -and -not $initial.HasExited){try{Stop-Process -Id $initial.Id -Force -ErrorAction SilentlyContinue}catch{}}
        throw
    }finally{foreach($name in $envNames){if($null -eq $old[$name]){Remove-Item ('Env:'+$name) -ErrorAction SilentlyContinue}else{Set-Item ('Env:'+$name) $old[$name]}}}
}

function Stop-StreetSearXNG {
    $c=Get-StreetSearXNGContext;$listeners=@(Get-StreetSearXNGListeners -Port $c.Port)
    if($listeners.Count -eq 0){return [pscustomobject]@{Stopped=$false;WasRunning=$false;Port=[int]$c.Port}}
    $pids=@($listeners|Select-Object -ExpandProperty OwningProcess -Unique)
    if($pids.Count -ne 1 -or @($listeners|Where-Object{$_.LocalAddress -ne '127.0.0.1'}).Count -gt 0 -or -not(Test-StreetSearXNGOwnedProcess -ProcessId ([int]$pids[0]) -Context $c)){throw ('SEARXNG_STOP_REFUSED: listener on port '+[string]$c.Port+' is not provably owned by this Street runtime.')}
    Stop-Process -Id ([int]$pids[0]) -Force -ErrorAction Stop
    for($i=0;$i -lt 20;$i++){Start-Sleep -Milliseconds 250;if(@(Get-StreetSearXNGListeners -Port $c.Port).Count -eq 0){return [pscustomobject]@{Stopped=$true;WasRunning=$true;Pid=[int]$pids[0];Port=[int]$c.Port}}}
    throw ('SEARXNG_STOP_TIMEOUT: owned PID '+[string]$pids[0]+' exited slowly or port '+[string]$c.Port+' remained occupied.')
}

function Invoke-StreetSearXNGSearchCapture {
    param([Parameter(Mandatory=$true)][string]$Query,[ValidateRange(5,60)][int]$TimeoutSeconds=30,[ValidateRange(1,50)][int]$MaximumResults=16)
    $clock=[Diagnostics.Stopwatch]::StartNew()
    try{
        $owned=Start-StreetSearXNG
        $c=$owned.Context;$encoded=[Uri]::EscapeDataString($Query)
        $uri='http://127.0.0.1:'+$c.Port+'/search?q='+$encoded+'&format=json'
        $normalized=$null
        $responseDiagnostic='no successful JSON response'
        for($searchAttempt=1;$searchAttempt -le 2;$searchAttempt++){
            $response=Invoke-RestMethod -Uri $uri -Method Get -TimeoutSec $TimeoutSeconds -ErrorAction Stop
            $rawCount=if($null -eq $response.results){0}else{@($response.results).Count}
            $engineFailures=New-Object 'System.Collections.Generic.List[string]'
            if($null -ne $response -and $null -ne $response.PSObject.Properties['unresponsive_engines']){
                foreach($engineRow in @($response.unresponsive_engines | Select-Object -First 8)){
                    $parts=@($engineRow | ForEach-Object{([string]$_).Trim()} | Where-Object{$_})
                    if($parts.Count -gt 0){$engineFailures.Add(($parts -join ':'))}
                }
            }
            $responseDiagnostic='attempt='+$searchAttempt+'; rawResultCount='+$rawCount+'; unresponsiveEngines='+$(if($engineFailures.Count -gt 0){$engineFailures -join ','}else{'none reported'})
            $normalized=New-Object 'System.Collections.Generic.List[object]'
            foreach($item in @($response.results)){
                if($normalized.Count -ge $MaximumResults){break}
                $url=[string]$item.url;if([string]::IsNullOrWhiteSpace($url)){continue}
                $content=[string]$item.content;if($content.Length -gt 4000){$content=$content.Substring(0,4000)}
                $engines=@();if($null -ne $item.PSObject.Properties['engines']){$engines=@($item.engines|ForEach-Object{[string]$_}|Where-Object{$_})};if($engines.Count -eq 0 -and $null -ne $item.PSObject.Properties['engine'] -and -not[string]::IsNullOrWhiteSpace([string]$item.engine)){$engines=@([string]$item.engine)}
                $score=$null;if($null -ne $item.PSObject.Properties['score']){$score=$item.score}
                $normalized.Add([pscustomobject][ordered]@{url=$url;title=[string]$item.title;content=$content;sourceEngines=@($engines);category=[string]$item.category;score=$score;query=$Query})
            }
            if($normalized.Count -gt 0){break}
            if($searchAttempt -lt 2){Start-Sleep -Milliseconds 750}
        }
        if($null -eq $normalized -or $normalized.Count -lt 1){throw ('SEARXNG_NO_RESULTS: SearXNG returned no usable URL results after one bounded retry; '+$responseDiagnostic)}
        $envelope=[pscustomobject][ordered]@{ok=$true;provider='searxng-local';outputs=@($normalized.ToArray());query=$Query;resultCount=$normalized.Count;elapsedMs=[int]$clock.ElapsedMilliseconds}
        return [pscustomobject]@{Success=$true;ExitCode=0;Output=($envelope|ConvertTo-Json -Depth 10 -Compress);Elapsed=$clock.Elapsed}
    }catch{
        $errorEnvelope=[pscustomobject][ordered]@{ok=$false;provider='searxng-local';error=[string]$_.Exception.Message;query=$Query;elapsedMs=[int]$clock.ElapsedMilliseconds}
        return [pscustomobject]@{Success=$false;ExitCode=1;Output=($errorEnvelope|ConvertTo-Json -Depth 6 -Compress);Elapsed=$clock.Elapsed}
    }finally{$clock.Stop()}
}
