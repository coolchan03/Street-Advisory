[CmdletBinding()]
param(
    [string]$PortableRoot='',
    [switch]$SkipInternet,
    [ValidateRange(10,120)][int]$MaxMinutes=45,
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$PackRoot=[IO.Path]::GetFullPath($PSScriptRoot)
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','HostAdapter','PortableRuntime','PortableSession','PortableFinalCertification','ResearchProviderFallback')){
    $path=Join-Path $PackRoot ('lib\'+$name+'.ps1')
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('QUICK_CERT_LIB_MISSING: '+$path)}
    . $path
}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
$release=[string]$releaseProfile.Version
if($release -cne '25.5'){throw ('QUICK_CERT_RELEASE_MISMATCH: expected 25.5, got '+$release)}
$revision=[string]$releaseProfile.CompatibilityRevision
if([string]::IsNullOrWhiteSpace($revision)){throw 'QUICK_CERT_COMPATIBILITY_REVISION_MISSING: ReleaseProfile.CompatibilityRevision is blank.'}
$runId=(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8)
$streetHome=Get-StreetAdvisoryHome
$runRoot=Join-Path $streetHome ('dashboard\v25.5-quick-certification\'+$runId)
$logRoot=Join-Path $runRoot 'logs'
New-Item -ItemType Directory -Path $logRoot -Force|Out-Null
$rows=New-Object 'System.Collections.Generic.List[object]'
$ownedChildren=New-Object 'System.Collections.Generic.List[object]'
$PowerShellExe=Get-StreetPowerShellExecutable
$quickStarted=Get-Date
$quickDeadline=$quickStarted.AddMinutes($MaxMinutes)
$script:QuickContainmentUnsafe=$false
$script:QuickContainmentDetail=''

function Add-QuickResult {
    param([string]$Name,[ValidateSet('PASS','WARN','FAIL','SKIP')][string]$Status,[string]$Detail='',[string]$FailureClass='')
    $rows.Add([pscustomobject][ordered]@{name=$Name;status=$Status;failureClass=$FailureClass;detail=$Detail})
    $color=if($Status -eq 'PASS'){'Green'}elseif($Status -eq 'WARN'){'Yellow'}elseif($Status -eq 'FAIL'){'Red'}else{'DarkYellow'}
    Write-Host ('['+$Status+'] '+$Name+' :: '+$Detail) -ForegroundColor $color
}

function Register-QuickOwnedChild {
    param([Parameter(Mandatory=$true)][Diagnostics.Process]$Process,[Parameter(Mandatory=$true)][string]$Name)
    $record=[pscustomobject]@{pid=[int]$Process.Id;startTicks=[int64]$Process.StartTime.ToUniversalTime().Ticks;name=$Name}
    $ownedChildren.Add($record)
    if(Get-Command Register-StreetOwnedChildWithJobObject -CommandType Function -ErrorAction SilentlyContinue){
        [void](Register-StreetOwnedChildWithJobObject -Process $Process)
    }
    return $record
}

function Stop-QuickOwnedRecord {
    param([Parameter(Mandatory=$true)]$Record,[string]$Reason='cleanup')
    try{
        Stop-StreetPortableOwnedProcess -Record $Record
        return $true
    }catch{
        $script:QuickContainmentUnsafe=$true
        $script:QuickContainmentDetail=('Owned child cleanup failed for '+[string]$Record.name+' PID '+[string]$Record.pid+' during '+$Reason+': '+$_.Exception.Message)
        return $false
    }
}

function Stop-AllQuickOwnedChildren {
    $failures=New-Object 'System.Collections.Generic.List[string]'
    for($i=$ownedChildren.Count-1;$i -ge 0;$i--){
        $record=$ownedChildren[$i]
        try{
            $snap=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$record.pid)
            if([bool]$snap.Alive -and [int64]$snap.StartTicks -eq [int64]$record.startTicks){
                if(-not(Stop-QuickOwnedRecord -Record $record -Reason 'final cleanup')){$failures.Add([string]$script:QuickContainmentDetail)}
            }
        }catch{$failures.Add(('Final owned-child cleanup inspection failed for PID '+[string]$record.pid+': '+$_.Exception.Message))}
    }
    try{
        if(Get-Command Reset-StreetOwnedChildJobObject -CommandType Function -ErrorAction SilentlyContinue){
            $reset=Reset-StreetOwnedChildJobObject
            if($null -ne $reset -and $reset.PSObject.Properties.Name -contains 'Success' -and -not[bool]$reset.Success){$failures.Add([string]$reset.Detail)}
        }
    }catch{$failures.Add(('Kill-on-close Job Object recycle failed: '+$_.Exception.Message))}
    if($failures.Count -gt 0){return [pscustomobject]@{Success=$false;Detail=($failures.ToArray() -join ' | ')}}
    return [pscustomobject]@{Success=$true;Detail=('Tracked child processes='+[string]$ownedChildren.Count+'; no owned process remains; kill-on-close Job Object recycled.')}
}

function Get-QuickLogTail {
    param([string]$Path,[int]$MaximumCharacters=1800)
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    try{
        $item=Get-Item -LiteralPath $Path -ErrorAction Stop
        if([int64]$item.Length -le 0){return ''}
        $stream=$null;$reader=$null
        try{
            $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
            $readBytes=[int][Math]::Min([int64]65536,[int64]$stream.Length)
            if($readBytes -lt $stream.Length){[void]$stream.Seek(-$readBytes,[IO.SeekOrigin]::End)}
            $reader=[IO.StreamReader]::new($stream,[Text.Encoding]::UTF8,$true,4096,$true)
            $text=$reader.ReadToEnd()
        }finally{if($null -ne $reader){$reader.Dispose()};if($null -ne $stream){$stream.Dispose()}}
        if($text.Length -gt $MaximumCharacters){return $text.Substring($text.Length-$MaximumCharacters)}
        return $text
    }catch{return ''}
}

function Write-QuickHeartbeat {
    param([string]$Name,[Diagnostics.Process]$Process,[Diagnostics.Stopwatch]$Clock,[int]$TimeoutSeconds,[string]$StdoutPath,[string]$StderrPath)
    $outBytes=0L;$errBytes=0L
    try{if(Test-Path -LiteralPath $StdoutPath -PathType Leaf){$outBytes=[int64](Get-Item -LiteralPath $StdoutPath).Length}}catch{}
    try{if(Test-Path -LiteralPath $StderrPath -PathType Leaf){$errBytes=[int64](Get-Item -LiteralPath $StderrPath).Length}}catch{}
    $alive=$false
    try{$Process.Refresh();$alive=-not $Process.HasExited}catch{}
    $elapsed=[int][Math]::Floor($Clock.Elapsed.TotalSeconds)
    $left=[Math]::Max(0,$TimeoutSeconds-$elapsed)
    Write-Host ('[RUNNING] '+$Name+' | elapsed='+[string]$elapsed+'s | hard-left='+[string]$left+'s | childAlive='+[string]$alive+' | stdout='+[string]$outBytes+'B | stderr='+[string]$errBytes+'B') -ForegroundColor DarkCyan
    $tail=(Get-QuickLogTail -Path $StdoutPath -MaximumCharacters 360).Trim()
    if([string]::IsNullOrWhiteSpace($tail)){$tail=(Get-QuickLogTail -Path $StderrPath -MaximumCharacters 360).Trim()}
    if(-not[string]::IsNullOrWhiteSpace($tail)){
        $last=@($tail -split '\r?\n'|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})|Select-Object -Last 1
        if($last){if($last.Length -gt 300){$last=$last.Substring($last.Length-300)};Write-Host ('          last: '+$last) -ForegroundColor DarkGray}
    }
}

function Invoke-QuickChild {
    param(
        [string]$Name,[string]$ScriptRelativePath,[string[]]$Arguments=@(),
        [int]$TimeoutSeconds=900,[string]$FailureClass='',
        [ValidateSet('FAIL','WARN')][string]$NonZeroStatus='FAIL',
        [ValidateRange(2,60)][int]$HeartbeatSeconds=10
    )
    if($script:QuickContainmentUnsafe){
        Add-QuickResult $Name SKIP ('Blocked by unresolved owned-process containment: '+$script:QuickContainmentDetail) 'quick-containment-quarantine'
        return $false
    }
    $scriptPath=Join-Path $PackRoot $ScriptRelativePath
    if(-not(Test-Path -LiteralPath $scriptPath -PathType Leaf)){Add-QuickResult $Name FAIL ('missing script: '+$scriptPath) $FailureClass;return $false}
    $remainingSeconds=[int][Math]::Floor(($quickDeadline-(Get-Date)).TotalSeconds)
    if($remainingSeconds -le 0){Add-QuickResult $Name FAIL ('quick-certification wall-clock budget exhausted before stage start; maxMinutes='+[string]$MaxMinutes) 'quick-budget';return $false}
    $effectiveTimeout=[Math]::Max(1,[Math]::Min($TimeoutSeconds,$remainingSeconds))
    $safe=[regex]::Replace($Name,'[^A-Za-z0-9_.-]','-')
    $stdout=Join-Path $logRoot ($safe+'.stdout.txt')
    $stderr=Join-Path $logRoot ($safe+'.stderr.txt')
    Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue
    $nativeArgs=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$scriptPath)+@($Arguments)
    $argumentText=(@($nativeArgs|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' ')
    $proc=$null;$identity=$null
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $timedOut=$false
    try{
        Write-Host ('[START] '+$Name+' | timeout='+[string]$effectiveTimeout+'s | logs='+$stdout) -ForegroundColor Cyan
        $proc=Start-Process -FilePath $PowerShellExe -ArgumentList $argumentText -WorkingDirectory $PackRoot -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden -PassThru -ErrorAction Stop
        $identity=Register-QuickOwnedChild -Process $proc -Name $Name
        $nextHeartbeat=[DateTime]::UtcNow.AddSeconds([Math]::Min(2,$HeartbeatSeconds))
        while($true){
            $proc.Refresh()
            if($proc.HasExited){break}
            if($clock.Elapsed.TotalSeconds -ge $effectiveTimeout){$timedOut=$true;break}
            if([DateTime]::UtcNow -ge $nextHeartbeat){
                Write-QuickHeartbeat -Name $Name -Process $proc -Clock $clock -TimeoutSeconds $effectiveTimeout -StdoutPath $stdout -StderrPath $stderr
                $nextHeartbeat=[DateTime]::UtcNow.AddSeconds($HeartbeatSeconds)
            }
            Start-Sleep -Milliseconds 500
        }
        if($timedOut){
            if(-not(Stop-QuickOwnedRecord -Record $identity -Reason ('timeout after '+[string]$effectiveTimeout+' seconds'))){throw ('timeout plus unresolved process containment after '+[string]$effectiveTimeout+' seconds: '+$script:QuickContainmentDetail)}
            try{[void]$proc.WaitForExit(10000)}catch{}
            throw ('timeout after '+[string]$effectiveTimeout+' seconds; owned process tree was terminated and verified; quick maxMinutes='+[string]$MaxMinutes)
        }
        $proc.WaitForExit()
        $proc.Refresh()
        if([int]$proc.ExitCode -ne 0){
            $tail=((Get-QuickLogTail -Path $stderr -MaximumCharacters 1800)+[Environment]::NewLine+(Get-QuickLogTail -Path $stdout -MaximumCharacters 1800)).Trim()
            $detail='exit='+[string]$proc.ExitCode+'; tail='+$tail+'; stdout='+$stdout+'; stderr='+$stderr
            Add-QuickResult $Name $NonZeroStatus $detail $FailureClass
            return $false
        }
        Add-QuickResult $Name PASS ('elapsed='+[Math]::Round($clock.Elapsed.TotalSeconds,1)+'s; logs='+$stdout) $FailureClass
        return $true
    }catch{
        if($null -ne $identity){
            try{
                $snap=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$identity.pid)
                if([bool]$snap.Alive -and [int64]$snap.StartTicks -eq [int64]$identity.startTicks){[void](Stop-QuickOwnedRecord -Record $identity -Reason 'child failure cleanup')}
            }catch{$script:QuickContainmentUnsafe=$true;$script:QuickContainmentDetail=('Failed to inspect/clean child '+$Name+': '+$_.Exception.Message)}
        }
        $detail=$_.Exception.Message
        $tail=((Get-QuickLogTail -Path $stderr -MaximumCharacters 1200)+[Environment]::NewLine+(Get-QuickLogTail -Path $stdout -MaximumCharacters 1200)).Trim()
        if(-not[string]::IsNullOrWhiteSpace($tail)){$detail+=' | tail='+$tail}
        if($script:QuickContainmentUnsafe){$detail+=' | CONTAINMENT='+$script:QuickContainmentDetail}
        Add-QuickResult $Name FAIL ($detail+'; stdout='+$stdout+'; stderr='+$stderr) $FailureClass
        return $false
    }finally{
        $clock.Stop()
        if($null -ne $proc){try{$proc.Dispose()}catch{}}
    }
}

function Resolve-QuickPortableRoot {
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){
        $candidate=[IO.Path]::GetFullPath($PortableRoot)
        if(-not(Test-Path -LiteralPath (Join-Path $candidate 'portable-runtime.json') -PathType Leaf)){throw ('QUICK_CERT_PORTABLE_ROOT_INVALID: '+$candidate)}
        return $candidate
    }
    if($script:QuickContainmentUnsafe){throw ('Portable-root resolution blocked by containment quarantine: '+$script:QuickContainmentDetail)}
    $resolver=Join-Path $PackRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
    $psi=[Diagnostics.ProcessStartInfo]::new()
    $psi.FileName=$PowerShellExe
    $psi.WorkingDirectory=$PackRoot
    $psi.UseShellExecute=$false
    $psi.CreateNoWindow=$true
    $psi.RedirectStandardOutput=$true
    $psi.RedirectStandardError=$true
    $resolverArgs=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$resolver)
    $psi.Arguments=(@($resolverArgs|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' ')
    $p=[Diagnostics.Process]::new()
    $p.StartInfo=$psi
    $identity=$null
    $outTask=$null
    $errTask=$null
    try{
        if(-not$p.Start()){throw 'portable resolver did not start'}
        $identity=Register-QuickOwnedChild -Process $p -Name 'portable-root-resolver'
        $outTask=$p.StandardOutput.ReadToEndAsync()
        $errTask=$p.StandardError.ReadToEndAsync()
        $remaining=[Math]::Max(1,[Math]::Min(60,[int][Math]::Floor(($quickDeadline-(Get-Date)).TotalSeconds)))
        if(-not$p.WaitForExit($remaining*1000)){
            if(-not(Stop-QuickOwnedRecord -Record $identity -Reason 'portable resolver timeout')){throw ('portable resolver timeout with unresolved containment: '+$script:QuickContainmentDetail)}
            throw ('portable resolver timed out after '+[string]$remaining+' seconds')
        }
        $p.WaitForExit()
        $out=$outTask.GetAwaiter().GetResult()
        $err=$errTask.GetAwaiter().GetResult()
        if($p.ExitCode -ne 0){throw ('portable resolver exit='+$p.ExitCode+'; '+$err)}
        $lines=@($out -split '\r?\n'|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($lines.Count -ne 1){throw ('portable resolver returned '+$lines.Count+' paths')}
        return [IO.Path]::GetFullPath($lines[0].Trim())
    }finally{
        if($null -ne $identity){
            try{
                $snap=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$identity.pid)
                if([bool]$snap.Alive -and [int64]$snap.StartTicks -eq [int64]$identity.startTicks){[void](Stop-QuickOwnedRecord -Record $identity -Reason 'portable resolver final cleanup')}
            }catch{}
        }
        try{$p.Dispose()}catch{}
    }
}

function Write-QuickSummary {
    $pass=@($rows|Where-Object status -eq 'PASS').Count
    $warn=@($rows|Where-Object status -eq 'WARN').Count
    $fail=@($rows|Where-Object status -eq 'FAIL').Count
    $skip=@($rows|Where-Object status -eq 'SKIP').Count
    $final=if($fail -eq 0 -and $skip -eq 0){'PASS'}elseif($fail -eq 0){'WARN'}else{'FAIL'}
    $report=[pscustomobject][ordered]@{schemaVersion=2;releaseVersion=$release;compatibilityRevision=$revision;runId=$runId;startedAt=$quickStarted.ToString('o');completedAt=(Get-Date).ToString('o');maxMinutes=$MaxMinutes;status=$final;portableRoot=$script:ResolvedQuickRoot;containmentUnsafe=[bool]$script:QuickContainmentUnsafe;containmentDetail=[string]$script:QuickContainmentDetail;passCount=$pass;warnCount=$warn;failCount=$fail;skipCount=$skip;results=@($rows.ToArray())}
    $json=Join-Path $runRoot 'SUMMARY.json'
    $txt=Join-Path $runRoot 'SUMMARY.txt'
    Write-StreetJsonAtomic -Path $json -Object $report -Depth 12 -Durable
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('STREET ADVISORY v25.5 QUICK CERTIFICATION')
    $lines.Add(('='*76))
    $lines.Add('Status: '+$final)
    $lines.Add('PASS='+$pass+' WARN='+$warn+' FAIL='+$fail+' SKIP='+$skip)
    $lines.Add('Portable root: '+$(if($script:ResolvedQuickRoot){$script:ResolvedQuickRoot}else{'NOT RESOLVED'}))
    $lines.Add('Containment unsafe: '+[string]$script:QuickContainmentUnsafe)
    $lines.Add('')
    foreach($r in $rows){$lines.Add('['+[string]$r.status+'] '+[string]$r.name+' :: '+[string]$r.detail)}
    Write-StreetUtf8NoBom -Path $txt -Text (($lines -join [Environment]::NewLine)+[Environment]::NewLine)
    Write-Host ''
    Write-Host ('QUICK CERTIFICATION: '+$final+' | PASS='+$pass+' WARN='+$warn+' FAIL='+$fail+' SKIP='+$skip) -ForegroundColor $(if($final -eq 'PASS'){'Green'}elseif($final -eq 'WARN'){'Yellow'}else{'Red'})
    Write-Host ('Report: '+$txt)
    return [pscustomobject]@{Status=$final;TextPath=$txt;JsonPath=$json}
}

$script:ResolvedQuickRoot=''
$summary=$null
$exitCode=1
try{
    Write-Host '================================================================================' -ForegroundColor Cyan
    Write-Host ' STREET ADVISORY v25.5 - QUICK FAILURE-CLOSURE / PORTABILITY CERTIFICATION' -ForegroundColor Cyan
    Write-Host '================================================================================' -ForegroundColor Cyan
    Write-Host ('This is a short pre-overnight gate for the exact failures seen in the prior 8-hour run plus the simplified portable architecture. Wall-clock budget: '+[string]$MaxMinutes+' minutes.') -ForegroundColor DarkCyan

    # Package integrity is a hard prerequisite. Never execute more package code after this gate fails.
    $packageOk=Invoke-QuickChild -Name '01-PACKAGE-AND-SOURCE-GATE' -ScriptRelativePath 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1' -Arguments @('-CoreRoot',$PackRoot,'-ExpectedRevision',$revision) -TimeoutSeconds 180 -FailureClass 'package-source-integrity'
    if($packageOk){
        [void](Invoke-QuickChild -Name '02-NATIVE-CONFIG-HARDENING' -ScriptRelativePath 'tools\TEST-STREET-HARDENING.ps1' -Arguments @('-NoPause') -TimeoutSeconds 300 -FailureClass 'native-config-policy')

        $pythonFiles=@(
            'test_v25_2_f103_openclaw_core_only_plugin_index_guard.py',
            'test_v25_2_f67_host_temp_and_downstream_cleanup.py',
            'test_v25_2_f98_exfat_sqlite_working_cache.py',
            'test_v25_2_f105_overnight_stability_portability_hardening.py',
            'test_upgrade_rehearsal.py',
            'test_v25_3_portable_runtime_simplification.py',
            'test_v25_3_quick_failure_closure.py',
            'test_v25_4_quick_launcher_cleanup.py'
        )
        [void](Invoke-QuickChild -Name '03-WINDOWS-REGRESSION-CLOSURE' -ScriptRelativePath 'tools\TEST-STREET-PYTHON.ps1' -Arguments @('-FileNamesCsv',($pythonFiles -join ';'),'-NoPause') -TimeoutSeconds 300 -FailureClass 'windows-regression')

        try{
            $userProfilePath=[Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
            if([string]::IsNullOrWhiteSpace($userProfilePath)){throw 'user profile is unavailable'}
            $sx=[IO.Path]::GetFullPath((Join-Path $userProfilePath 'SX'))
            $probeRoot=Join-Path $sx ('q-'+[guid]::NewGuid().ToString('N').Substring(0,8))
            $probe=Join-Path $probeRoot 'i\StreetAdvisoryAI\recovery\p\x\s\StreetAdvisoryData\config\learner-registry.json'
            if([IO.Path]::GetFullPath($probe).Length -gt 240){throw ('new short rehearsal layout still has insufficient path headroom: '+[IO.Path]::GetFullPath($probe).Length)}
            Write-StreetJsonAtomic -Path $probe -Object ([pscustomobject]@{schemaVersion=1;probe='v25.5-short-path'}) -Depth 4 -Durable
            $round=Read-StreetJsonBounded -Path $probe -MaximumBytes 65536 -Description 'v25.5 short-path probe'
            if([string]$round.probe -cne 'v25.5-short-path'){throw 'short-path read-back mismatch'}
            [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $sx -Target $probeRoot -Description 'v25.5 quick short-path probe')
            if((Test-Path -LiteralPath $sx -PathType Container) -and @(Get-ChildItem -LiteralPath $sx -Force -ErrorAction Stop).Count -eq 0){[IO.Directory]::Delete($sx,$false)}
            Add-QuickResult '04-SHORT-PATH-ATOMIC-WRITE' PASS ('pathLength='+[IO.Path]::GetFullPath($probe).Length+'; write/read/delete passed') 'windows-path-length'
        }catch{Add-QuickResult '04-SHORT-PATH-ATOMIC-WRITE' FAIL $_.Exception.Message 'windows-path-length'}

        if($SkipInternet){Add-QuickResult '05-WEB-FALLBACK-CANARY' SKIP 'Skipped by -SkipInternet.' 'web-provider-fallback'}else{
            try{
                $private=Invoke-StreetBoundedHttpText -Url 'https://127.0.0.1/' -TimeoutSeconds 2 -MaximumCharacters 2000
                if([bool]$private.Success){throw 'public-URL guard accepted loopback'}
                $page=Invoke-StreetResearchPageFetchPortfolio -Url 'https://example.com/' -MaximumCharacters 6000 -OpenClawFetch {return [pscustomobject]@{Success=$false;Provider='openclaw-web-fetch';Evidence='';Failure='SIMULATED_FIRECRAWL_429';Elapsed=[timespan]::Zero}}
                if(-not[bool]$page.Success){throw ('Jina/direct fallback did not produce a page before simulated Firecrawl failure: '+[string]$page.Failure)}
                if([string]$page.Provider -eq 'openclaw-web-fetch'){throw 'OpenClaw/Firecrawl fallback was used even though it was deliberately failed.'}
                Add-QuickResult '05-WEB-FALLBACK-CANARY' PASS ('provider='+[string]$page.Provider+'; loopback guard refused private target; Firecrawl simulation was not required') 'web-provider-fallback'
            }catch{Add-QuickResult '05-WEB-FALLBACK-CANARY' FAIL $_.Exception.Message 'web-provider-fallback'}
        }

        [void](Invoke-QuickChild -Name '06-DETERMINISTIC-TRUTH-AND-ROUTING' -ScriptRelativePath 'tools\TEST-STREET-QUICK-TRUTH-ROUTING.ps1' -Arguments @('-NoPause') -TimeoutSeconds 90 -FailureClass 'judge-manager-truth-gates')

        try{$script:ResolvedQuickRoot=Resolve-QuickPortableRoot;Add-QuickResult '07-PORTABLE-ROOT-IDENTITY' PASS ('root='+$script:ResolvedQuickRoot) 'portable-usb-identity'}catch{Add-QuickResult '07-PORTABLE-ROOT-IDENTITY' FAIL $_.Exception.Message 'portable-usb-identity'}
        if(-not[string]::IsNullOrWhiteSpace($script:ResolvedQuickRoot)){
            [void](Invoke-QuickChild -Name '08-PRODUCTION-PORTABLE-STARTUP' -ScriptRelativePath 'tools\TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' -Arguments @('-PortableRoot',$script:ResolvedQuickRoot,'-NoPause') -TimeoutSeconds 720 -FailureClass 'ollama-openclaw-gateway')
            [void](Invoke-QuickChild -Name '09-DISPOSABLE-OPENCLAW-BRIDGE' -ScriptRelativePath 'tools\TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1' -Arguments @() -TimeoutSeconds 240 -FailureClass 'disposable-openclaw')
            [void](Invoke-QuickChild -Name '10-OLLAMA-RECOVERY-CORE-BOOT' -ScriptRelativePath 'tools\TEST-STREET-STAGE4-CORE-BOOT.ps1' -Arguments @() -TimeoutSeconds 480 -FailureClass 'portable-ollama-lifecycle')
            [void](Invoke-QuickChild -Name '11-PORTABLE-CLEANLINESS-CHECKPOINT' -ScriptRelativePath 'tools\TEST-STREET-PORTABLE-OVERNIGHT.ps1' -Arguments @('-Phase','Soak','-PortableRoot',$script:ResolvedQuickRoot,'-NoPause') -TimeoutSeconds 180 -FailureClass 'portable-host-cleanliness')
        }else{
            foreach($name in @('08-PRODUCTION-PORTABLE-STARTUP','09-DISPOSABLE-OPENCLAW-BRIDGE','10-OLLAMA-RECOVERY-CORE-BOOT','11-PORTABLE-CLEANLINESS-CHECKPOINT')){Add-QuickResult $name SKIP 'Portable root was not safely resolved.' 'portable-root-unavailable'}
        }
    }else{
        foreach($name in @('02-NATIVE-CONFIG-HARDENING','03-WINDOWS-REGRESSION-CLOSURE','04-SHORT-PATH-ATOMIC-WRITE','05-WEB-FALLBACK-CANARY','06-DETERMINISTIC-TRUTH-AND-ROUTING','07-PORTABLE-ROOT-IDENTITY','08-PRODUCTION-PORTABLE-STARTUP','09-DISPOSABLE-OPENCLAW-BRIDGE','10-OLLAMA-RECOVERY-CORE-BOOT','11-PORTABLE-CLEANLINESS-CHECKPOINT')){
            Add-QuickResult $name SKIP 'Package/source gate failed; no additional package code was executed.' 'package-gate-blocked'
        }
    }
}catch{
    Add-QuickResult '98-QUICK-CONTROLLER' FAIL $_.Exception.Message 'quick-controller'
}finally{
    $cleanup=Stop-AllQuickOwnedChildren
    if([bool]$cleanup.Success){Add-QuickResult '99-OWNED-PROCESS-CLEANUP' PASS ([string]$cleanup.Detail) 'process-cleanup'}else{Add-QuickResult '99-OWNED-PROCESS-CLEANUP' FAIL ([string]$cleanup.Detail) 'process-cleanup'}
    try{$summary=Write-QuickSummary}catch{Write-Host ('[FAIL] Could not write quick-certification summary: '+$_.Exception.Message) -ForegroundColor Red;$summary=$null}
}

if($null -ne $summary -and [string]$summary.Status -eq 'PASS'){$exitCode=0}else{$exitCode=1}
if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
exit $exitCode
