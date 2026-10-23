[CmdletBinding()]
param(
    [string]$PortableRoot='',
    [switch]$SkipInternet,
    [ValidateRange(10,120)][int]$MaxMinutes=45,
    [string]$OnlyStage='',
    [switch]$RetestLastFailure,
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
if([string]::IsNullOrWhiteSpace($release)){throw 'QUICK_CERT_RELEASE_MISSING: ReleaseProfile.Version is blank.'}
$script:QuickControlBuild=('v'+$release+'-F130')
$script:QuickHistoryDir=('v'+$release+'-quick-certification')
$revision=[string]$releaseProfile.CompatibilityRevision
if([string]::IsNullOrWhiteSpace($revision)){throw 'QUICK_CERT_COMPATIBILITY_REVISION_MISSING: ReleaseProfile.CompatibilityRevision is blank.'}
# F129: whole-run mutual exclusion. The stage-08 portable-launcher lock only engages
# after minutes of setup; without an outer guard a second certification wastes its
# whole budget and dies mid-stage against the first run's genuinely active launcher.
# A named mutex is held for this process's lifetime: Windows releases or abandons it
# on process exit/crash, so no stale file can ever block the next run.
$quickCertMutex=New-Object System.Threading.Mutex -ArgumentList $false,'Local\StreetAdvisoryQuickCertification'
$quickCertMutexAcquired=$false
try{
    $quickCertMutexAcquired=$quickCertMutex.WaitOne([TimeSpan]::Zero)
}catch [System.Threading.AbandonedMutexException]{
    $quickCertMutexAcquired=$true
    Write-Warning 'A previous quick certification exited without releasing the controller mutex; taking over. Its stale processes will be judged by the existing ownership checks.'
}
if(-not $quickCertMutexAcquired){
    $quickCertMutex.Dispose()
    Write-Host '[FAIL] QUICK_CERT_ALREADY_RUNNING :: another quick certification controller is already running in this session. Wait for it to finish before starting a second run; two controllers racing one portable root is exactly what the stage-08 launcher lock refuses mid-run.' -ForegroundColor Red
    exit 3
}
$runId=(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8)
$streetHome=Get-StreetAdvisoryHome
$runRoot=Join-Path (Join-Path $streetHome ('dashboard\'+$script:QuickHistoryDir)) $runId
$logRoot=Join-Path $runRoot 'logs'
New-Item -ItemType Directory -Path $logRoot -Force|Out-Null
$rows=New-Object 'System.Collections.Generic.List[object]'
$ownedChildren=New-Object 'System.Collections.Generic.List[object]'
$PowerShellExe=Get-StreetPowerShellExecutable
$quickStarted=Get-Date
$quickDeadline=$quickStarted.AddMinutes($MaxMinutes)
$script:QuickContainmentUnsafe=$false
$script:QuickContainmentDetail=''
$script:SelectedQuickStage=''
$script:QuickFocusedRetest=$false
$script:QuickStageNames=@(
    '01-PACKAGE-AND-SOURCE-GATE',
    '02-NATIVE-CONFIG-HARDENING',
    '03-WINDOWS-REGRESSION-CLOSURE',
    '04-SHORT-PATH-ATOMIC-WRITE',
    '05-WEB-FALLBACK-CANARY',
    '06-DETERMINISTIC-TRUTH-AND-ROUTING',
    '07-PORTABLE-ROOT-IDENTITY',
    '08-PRODUCTION-PORTABLE-STARTUP',
    '09-DISPOSABLE-OPENCLAW-BRIDGE',
    '10-OLLAMA-RECOVERY-CORE-BOOT',
    '11-PORTABLE-CLEANLINESS-CHECKPOINT'
)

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

function Get-QuickByteSha256 {
    param([Parameter(Mandatory=$true)][byte[]]$Bytes)
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return (($sha.ComputeHash($Bytes)|ForEach-Object{$_.ToString('x2')}) -join '')}finally{$sha.Dispose()}
}

function Get-QuickReleaseVerifierExpectation {
    $manifestPath=Join-Path $PackRoot 'PACKAGE-MANIFEST.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ('QUICK_CERT_PACKAGE_MANIFEST_MISSING: '+$manifestPath)}
    $manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    if([string]$manifest.certificationPackageRevision -cne $revision){throw ('QUICK_CERT_PACKAGE_REVISION_MISMATCH: expected='+$revision+' actual='+[string]$manifest.certificationPackageRevision)}
    $relative='tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'
    $manifestMatches=@($manifest.files|Where-Object{([string]$_.path).Replace('/','\') -ceq $relative})
    if($manifestMatches.Count -ne 1){throw ('QUICK_CERT_VERIFIER_MANIFEST_ENTRY_INVALID: expected exactly one '+$relative+' entry, got '+[string]$manifestMatches.Count)}
    $entry=$manifestMatches[0]
    $hash=([string]$entry.sha256).ToLowerInvariant()
    if($hash -notmatch '^[0-9a-f]{64}$'){throw 'QUICK_CERT_VERIFIER_MANIFEST_HASH_INVALID'}
    $size=[int64]$entry.size
    if($size -le 0 -or $size -gt 1048576){throw ('QUICK_CERT_VERIFIER_MANIFEST_SIZE_INVALID: '+[string]$size)}
    return [pscustomobject]@{Relative=$relative;Sha256=$hash;Size=$size;Target=(Join-Path $PackRoot $relative)}
}

function Write-QuickRecoveredVerifier {
    param([Parameter(Mandatory=$true)]$Expectation,[Parameter(Mandatory=$true)][byte[]]$Bytes,[Parameter(Mandatory=$true)][string]$Source)
    if([int64]$Bytes.LongLength -ne [int64]$Expectation.Size){throw ('QUICK_CERT_RECOVERY_SIZE_MISMATCH: source='+$Source+' expected='+[string]$Expectation.Size+' actual='+[string]$Bytes.LongLength)}
    $hash=Get-QuickByteSha256 -Bytes $Bytes
    if($hash -cne [string]$Expectation.Sha256){throw ('QUICK_CERT_RECOVERY_HASH_MISMATCH: source='+$Source+' expected='+[string]$Expectation.Sha256+' actual='+$hash)}
    Write-StreetBytesAtomic -Path ([string]$Expectation.Target) -Bytes $Bytes
    if(-not(Test-Path -LiteralPath ([string]$Expectation.Target) -PathType Leaf)){throw ('QUICK_CERT_RECOVERY_WRITE_MISSING: '+[string]$Expectation.Target)}
    $written=Get-StreetFileSha256Atomic -Path ([string]$Expectation.Target)
    if($written -cne [string]$Expectation.Sha256){throw ('QUICK_CERT_RECOVERY_WRITE_HASH_MISMATCH: '+[string]$Expectation.Target)}
    return [pscustomobject]@{Repaired=$true;Source=$Source;Target=[string]$Expectation.Target;Sha256=$written}
}

function Restore-QuickReleaseVerifierFromAdjacentArchive {
    param([Parameter(Mandatory=$true)]$Expectation)
    $coreItem=Get-Item -LiteralPath $PackRoot -Force -ErrorAction Stop
    if($null -eq $coreItem.Parent -or $null -eq $coreItem.Parent.Parent){return $null}
    $packageRoot=$coreItem.Parent.Parent.FullName
    $packageParent=Split-Path -Parent $packageRoot
    $packageLeaf=Split-Path -Leaf $packageRoot
    $archivePath=Join-Path $packageParent ($packageLeaf+'.zip')
    if(-not(Test-Path -LiteralPath $archivePath -PathType Leaf)){return $null}
    try{Add-Type -AssemblyName System.IO.Compression -ErrorAction SilentlyContinue}catch{}
    try{Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue}catch{}
    $zip=$null;$entryStream=$null;$memory=$null
    try{
        $zip=[IO.Compression.ZipFile]::OpenRead($archivePath)
        $entryName='app/Street-Advisory-Core/tools/VERIFY-STREET-RELEASE-PACKAGE.ps1'
        $zipMatches=@($zip.Entries|Where-Object{[string]$_.FullName -ceq $entryName})
        if($zipMatches.Count -ne 1){throw ('QUICK_CERT_RECOVERY_ZIP_ENTRY_INVALID: archive='+$archivePath+' matches='+[string]$zipMatches.Count)}
        $entry=$zipMatches[0]
        if([int64]$entry.Length -ne [int64]$Expectation.Size){throw ('QUICK_CERT_RECOVERY_ZIP_SIZE_MISMATCH: archive='+$archivePath)}
        $entryStream=$entry.Open()
        $memory=[IO.MemoryStream]::new()
        $entryStream.CopyTo($memory)
        [byte[]]$bytes=$memory.ToArray()
        return Write-QuickRecoveredVerifier -Expectation $Expectation -Bytes $bytes -Source ('adjacent ZIP '+$archivePath)
    }finally{
        if($null -ne $memory){$memory.Dispose()}
        if($null -ne $entryStream){$entryStream.Dispose()}
        if($null -ne $zip){$zip.Dispose()}
    }
}

function Restore-QuickReleaseVerifierFromSourceBundle {
    param([Parameter(Mandatory=$true)]$Expectation)
    $coreItem=Get-Item -LiteralPath $PackRoot -Force -ErrorAction Stop
    if($null -eq $coreItem.Parent -or $null -eq $coreItem.Parent.Parent){return $null}
    $packageRoot=$coreItem.Parent.Parent.FullName
    $bundlePath=Join-Path $packageRoot ('Street-Advisory-v'+$release+'-FULL-SOURCE.txt')
    if(-not(Test-Path -LiteralPath $bundlePath -PathType Leaf)){return $null}
    $raw=[IO.File]::ReadAllText($bundlePath,[Text.Encoding]::UTF8)
    $normalized=$raw.Replace("`r`n","`n").Replace("`r","`n")
    $sourceRelative='app/Street-Advisory-Core/tools/VERIFY-STREET-RELEASE-PACKAGE.ps1'
    $header='FILE: '+$sourceRelative+"`n"
    $headerAt=$normalized.IndexOf($header,[StringComparison]::Ordinal)
    if($headerAt -lt 0){throw ('QUICK_CERT_RECOVERY_SOURCE_SECTION_MISSING: '+$bundlePath)}
    $separator=('-'*88)+"`n"
    $separatorAt=$normalized.IndexOf($separator,$headerAt,[StringComparison]::Ordinal)
    if($separatorAt -lt 0){throw ('QUICK_CERT_RECOVERY_SOURCE_SEPARATOR_MISSING: '+$bundlePath)}
    $contentAt=$separatorAt+$separator.Length
    $nextMarker="`n`n"+('='*88)+"`n`nFILE: "
    $contentEnd=$normalized.IndexOf($nextMarker,$contentAt,[StringComparison]::Ordinal)
    if($contentEnd -lt 0){throw ('QUICK_CERT_RECOVERY_SOURCE_BOUNDARY_MISSING: '+$bundlePath)}
    $body=$normalized.Substring($contentAt,$contentEnd-$contentAt)
    $utf8=[Text.UTF8Encoding]::new($false)
    $textCandidates=@($body,$body+"`n",($body -replace "`n","`r`n"),(($body -replace "`n","`r`n")+"`r`n"))
    foreach($candidateText in $textCandidates){
        [byte[]]$bytes=$utf8.GetBytes([string]$candidateText)
        if([int64]$bytes.LongLength -eq [int64]$Expectation.Size -and (Get-QuickByteSha256 -Bytes $bytes) -ceq [string]$Expectation.Sha256){
            return Write-QuickRecoveredVerifier -Expectation $Expectation -Bytes $bytes -Source ('plain-text source bundle '+$bundlePath)
        }
    }
    throw ('QUICK_CERT_RECOVERY_SOURCE_HASH_MISMATCH: '+$bundlePath)
}

function Repair-QuickReleaseVerifierIfMissing {
    $expectation=Get-QuickReleaseVerifierExpectation
    if(Test-Path -LiteralPath ([string]$expectation.Target) -PathType Leaf){return [pscustomobject]@{Repaired=$false;Source='existing verified-path candidate';Target=[string]$expectation.Target}}
    $errors=New-Object 'System.Collections.Generic.List[string]'
    try{
        $result=Restore-QuickReleaseVerifierFromAdjacentArchive -Expectation $expectation
        if($null -ne $result){return $result}
    }catch{$errors.Add($_.Exception.Message)}
    try{
        $result=Restore-QuickReleaseVerifierFromSourceBundle -Expectation $expectation
        if($null -ne $result){return $result}
    }catch{$errors.Add($_.Exception.Message)}
    $detail=if($errors.Count -gt 0){$errors.ToArray() -join ' | '}else{'Neither the exact adjacent ZIP nor the complete plain-text source bundle was available.'}
    throw ('QUICK_CERT_RELEASE_VERIFIER_MISSING_AND_RECOVERY_FAILED: target='+[string]$expectation.Target+' | '+$detail)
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

function Resolve-QuickStageSelector {
    param([Parameter(Mandatory=$true)][string]$Selector)
    $candidate=([string]$Selector).Trim()
    if([string]::IsNullOrWhiteSpace($candidate)){throw 'QUICK_CERT_STAGE_SELECTOR_EMPTY'}
    if($candidate -match '^\d{1,2}$'){
        $number=[int]$candidate
        if($number -lt 1 -or $number -gt 11){throw ('QUICK_CERT_STAGE_SELECTOR_OUT_OF_RANGE: '+$candidate)}
        $prefix=('{0:D2}-' -f $number)
        $stageMatches=@($script:QuickStageNames|Where-Object{([string]$_).StartsWith($prefix,[StringComparison]::Ordinal)})
    }else{
        $stageMatches=@($script:QuickStageNames|Where-Object{[string]::Equals([string]$_,$candidate,[StringComparison]::OrdinalIgnoreCase)})
    }
    if($stageMatches.Count -ne 1){throw ('QUICK_CERT_STAGE_SELECTOR_UNKNOWN: '+$candidate+' | valid='+($script:QuickStageNames -join ','))}
    return [string]$stageMatches[0]
}

function Get-QuickLastFailedStage {
    param([Parameter(Mandatory=$true)][string]$ExpectedPortableRoot,[Parameter(Mandatory=$true)][string]$ExpectedPortableInstanceId)
    $historyRoot=Join-Path $streetHome ('dashboard\'+$script:QuickHistoryDir)
    if(-not(Test-Path -LiteralPath $historyRoot -PathType Container)){throw ('QUICK_CERT_HISTORY_MISSING: '+$historyRoot)}
    $summaryFiles=@(Get-ChildItem -LiteralPath $historyRoot -Filter 'SUMMARY.json' -File -Recurse -ErrorAction SilentlyContinue|Sort-Object LastWriteTimeUtc -Descending)
    foreach($summaryFile in $summaryFiles){
        try{
            if([int64]$summaryFile.Length -le 0 -or [int64]$summaryFile.Length -gt 4194304){continue}
            $doc=[IO.File]::ReadAllText($summaryFile.FullName,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$doc.releaseVersion -cne $release){continue}
            $docInstance=if($null -ne $doc.PSObject.Properties['portableInstanceId']){[string]$doc.portableInstanceId}else{''}
            $docRoot=if($null -ne $doc.PSObject.Properties['portableRoot']){[string]$doc.portableRoot}else{''}
            $identityMatch=(-not[string]::IsNullOrWhiteSpace($docInstance) -and [string]::Equals($docInstance,$ExpectedPortableInstanceId,[StringComparison]::OrdinalIgnoreCase))
            $legacySameRoot=([string]::IsNullOrWhiteSpace($docInstance) -and -not[string]::IsNullOrWhiteSpace($docRoot) -and [string]::Equals([IO.Path]::GetFullPath($docRoot).TrimEnd('\'),[IO.Path]::GetFullPath($ExpectedPortableRoot).TrimEnd('\'),[StringComparison]::OrdinalIgnoreCase))
            if(-not $identityMatch -and -not $legacySameRoot){continue}
            $failed=@($doc.results|Where-Object{[string]$_.status -eq 'FAIL' -and $script:QuickStageNames -contains [string]$_.name})
            if($failed.Count -eq 0){continue}
            $matchMode=if($identityMatch){'portableInstanceId'}else{'legacy same-root'}
            return [pscustomobject]@{Stage=[string]$failed[0].name;SummaryPath=$summaryFile.FullName;RunId=[string]$doc.runId;MatchMode=$matchMode}
        }catch{continue}
    }
    throw ('QUICK_CERT_HISTORY_NO_MATCHING_PORTABLE_INSTANCE: no failed v'+$release+' summary matched portableInstanceId='+$ExpectedPortableInstanceId+' or legacy same-root='+$ExpectedPortableRoot)
}

function Test-QuickStageSelected {
    param([Parameter(Mandatory=$true)][string]$Name)
    if([string]::IsNullOrWhiteSpace($script:SelectedQuickStage)){return $true}
    return [string]::Equals($script:SelectedQuickStage,$Name,[StringComparison]::Ordinal)
}

function Write-QuickSummary {
    $pass=@($rows|Where-Object status -eq 'PASS').Count
    $warn=@($rows|Where-Object status -eq 'WARN').Count
    $fail=@($rows|Where-Object status -eq 'FAIL').Count
    $skip=@($rows|Where-Object status -eq 'SKIP').Count
    $final=if($fail -eq 0 -and $skip -eq 0){'PASS'}elseif($fail -eq 0){'WARN'}else{'FAIL'}
    $report=[pscustomobject][ordered]@{schemaVersion=4;releaseVersion=$release;compatibilityRevision=$revision;controlBuild=$script:QuickControlBuild;portableInstanceId=$script:ResolvedQuickPortableInstanceId;runId=$runId;startedAt=$quickStarted.ToString('o');completedAt=(Get-Date).ToString('o');maxMinutes=$MaxMinutes;status=$final;focusedRetest=[bool]$script:QuickFocusedRetest;selectedStage=[string]$script:SelectedQuickStage;portableRoot=$script:ResolvedQuickRoot;containmentUnsafe=[bool]$script:QuickContainmentUnsafe;containmentDetail=[string]$script:QuickContainmentDetail;passCount=$pass;warnCount=$warn;failCount=$fail;skipCount=$skip;results=@($rows.ToArray())}
    $json=Join-Path $runRoot 'SUMMARY.json'
    $txt=Join-Path $runRoot 'SUMMARY.txt'
    Write-StreetJsonAtomic -Path $json -Object $report -Depth 12 -Durable
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('STREET ADVISORY v'+$release+' QUICK CERTIFICATION')
    $lines.Add(('='*76))
    $lines.Add('Status: '+$final)
    $lines.Add('Mode: '+$(if($script:QuickFocusedRetest){'FOCUSED RETEST'}else{'FULL QUICK'}))
    if($script:QuickFocusedRetest){$lines.Add('Selected stage: '+[string]$script:SelectedQuickStage)}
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
$script:ResolvedQuickPortableInstanceId=''
$summary=$null
$exitCode=1
try{
    Write-Host '================================================================================' -ForegroundColor Cyan
    Write-Host (' STREET ADVISORY v'+$release+' - QUICK FAILURE-CLOSURE / PORTABILITY CERTIFICATION') -ForegroundColor Cyan
    Write-Host '================================================================================' -ForegroundColor Cyan
    Write-Host ('This is a short pre-overnight gate for the exact failures seen in the prior 8-hour run plus the simplified portable architecture. Wall-clock budget: '+[string]$MaxMinutes+' minutes.') -ForegroundColor DarkCyan
    Write-Host ('Control closure build: '+$script:QuickControlBuild+' | quick harness: F128') -ForegroundColor DarkCyan
    if($RetestLastFailure -and -not[string]::IsNullOrWhiteSpace($OnlyStage)){throw 'QUICK_CERT_STAGE_SELECTION_CONFLICT: use -OnlyStage or -RetestLastFailure, not both.'}
    if($RetestLastFailure){
        $script:ResolvedQuickRoot=Resolve-QuickPortableRoot
        $identityPath=Join-Path $script:ResolvedQuickRoot 'portable-runtime.json'
        $identityDoc=[IO.File]::ReadAllText($identityPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
        $script:ResolvedQuickPortableInstanceId=[string]$identityDoc.portableInstanceId
        if($script:ResolvedQuickPortableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'QUICK_CERT_PORTABLE_INSTANCE_ID_INVALID'}
        $lastFailure=Get-QuickLastFailedStage -ExpectedPortableRoot $script:ResolvedQuickRoot -ExpectedPortableInstanceId $script:ResolvedQuickPortableInstanceId
        $script:SelectedQuickStage=Resolve-QuickStageSelector -Selector ([string]$lastFailure.Stage)
        $script:QuickFocusedRetest=$true
        Write-Host ('FOCUSED RETEST: '+$script:SelectedQuickStage+' | source='+[string]$lastFailure.SummaryPath+' | match='+[string]$lastFailure.MatchMode) -ForegroundColor Yellow
    }elseif(-not[string]::IsNullOrWhiteSpace($OnlyStage)){
        $script:SelectedQuickStage=Resolve-QuickStageSelector -Selector $OnlyStage
        $script:QuickFocusedRetest=$true
        Write-Host ('FOCUSED RETEST: '+$script:SelectedQuickStage+' | explicitly selected') -ForegroundColor Yellow
    }

    # Package integrity is a hard prerequisite. During a normal/full quick run it always executes.
    # A focused retest deliberately executes only the selected stage so a known
    # physical failure can be iterated without replaying already-passed stages.
    # The final release acceptance still requires a later full quick/overnight run.
    $packageOk=$true
    $packageStageName=[string]$script:QuickStageNames[0]
    if(Test-QuickStageSelected $packageStageName){
        $packageOk=$false
        try{
            $verifierRecovery=Repair-QuickReleaseVerifierIfMissing
            if([bool]$verifierRecovery.Repaired){
                Add-QuickResult '00-EXTRACTION-RECOVERY' WARN ('Recovered the missing release verifier from '+[string]$verifierRecovery.Source+'; sha256='+[string]$verifierRecovery.Sha256) 'package-extraction-recovery'
            }
            $packageOk=Invoke-QuickChild -Name '01-PACKAGE-AND-SOURCE-GATE' -ScriptRelativePath 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1' -Arguments @('-CoreRoot',$PackRoot,'-ExpectedRevision',$revision) -TimeoutSeconds 180 -FailureClass 'package-source-integrity'
        }catch{
            Add-QuickResult '01-PACKAGE-AND-SOURCE-GATE' FAIL ('verifier bootstrap/recovery failed: '+$_.Exception.Message) 'package-source-integrity'
            $packageOk=$false
        }
    }
    if($packageOk){
        if(Test-QuickStageSelected -Name '02-NATIVE-CONFIG-HARDENING'){
            [void](Invoke-QuickChild -Name '02-NATIVE-CONFIG-HARDENING' -ScriptRelativePath 'tools\TEST-STREET-HARDENING.ps1' -Arguments @('-NoPause') -TimeoutSeconds 300 -FailureClass 'native-config-policy')
        }

        if(Test-QuickStageSelected -Name '03-WINDOWS-REGRESSION-CLOSURE'){
            $pythonFiles=@('test_quick_certification.py','test_upgrade_rehearsal.py','test_release_regressions.py')
            [void](Invoke-QuickChild -Name '03-WINDOWS-REGRESSION-CLOSURE' -ScriptRelativePath 'tools\TEST-STREET-PYTHON.ps1' -Arguments @('-FileNamesCsv',($pythonFiles -join ';'),'-NoPause') -TimeoutSeconds 300 -FailureClass 'windows-regression')
        }

        if(Test-QuickStageSelected -Name '04-SHORT-PATH-ATOMIC-WRITE'){
            try{
                $userProfilePath=[Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
                if([string]::IsNullOrWhiteSpace($userProfilePath)){throw 'user profile is unavailable'}
                $sx=[IO.Path]::GetFullPath((Join-Path $userProfilePath 'SX'))
                $probeRoot=Join-Path $sx ('q-'+[guid]::NewGuid().ToString('N').Substring(0,8))
                $probe=Join-Path $probeRoot 'i\StreetAdvisoryAI\recovery\p\x\s\StreetAdvisoryData\config\learner-registry.json'
                if([IO.Path]::GetFullPath($probe).Length -gt 240){throw ('new short rehearsal layout still has insufficient path headroom: '+[IO.Path]::GetFullPath($probe).Length)}
                Write-StreetJsonAtomic -Path $probe -Object ([pscustomobject]@{schemaVersion=1;probe='v25.9-short-path'}) -Depth 4 -Durable
                $round=Read-StreetJsonBounded -Path $probe -MaximumBytes 65536 -Description 'v25.9 short-path probe'
                if([string]$round.probe -cne 'v25.9-short-path'){throw 'short-path read-back mismatch'}
                [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $sx -Target $probeRoot -Description 'v25.9 quick short-path probe')
                if((Test-Path -LiteralPath $sx -PathType Container) -and @(Get-ChildItem -LiteralPath $sx -Force -ErrorAction Stop).Count -eq 0){[IO.Directory]::Delete($sx,$false)}
                Add-QuickResult '04-SHORT-PATH-ATOMIC-WRITE' PASS ('pathLength='+[IO.Path]::GetFullPath($probe).Length+'; write/read/delete passed') 'windows-path-length'
            }catch{Add-QuickResult '04-SHORT-PATH-ATOMIC-WRITE' FAIL $_.Exception.Message 'windows-path-length'}
        }

        if(Test-QuickStageSelected -Name '05-WEB-FALLBACK-CANARY'){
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
        }

        if(Test-QuickStageSelected -Name '06-DETERMINISTIC-TRUTH-AND-ROUTING'){
            [void](Invoke-QuickChild -Name '06-DETERMINISTIC-TRUTH-AND-ROUTING' -ScriptRelativePath 'tools\TEST-STREET-QUICK-TRUTH-ROUTING.ps1' -Arguments @('-NoPause') -TimeoutSeconds 90 -FailureClass 'judge-manager-truth-gates')
        }

        $needsPortableRoot=(-not $script:QuickFocusedRetest) -or $script:SelectedQuickStage -in @('07-PORTABLE-ROOT-IDENTITY','08-PRODUCTION-PORTABLE-STARTUP','09-DISPOSABLE-OPENCLAW-BRIDGE','10-OLLAMA-RECOVERY-CORE-BOOT','11-PORTABLE-CLEANLINESS-CHECKPOINT')
        if($needsPortableRoot){
            try{
                $script:ResolvedQuickRoot=Resolve-QuickPortableRoot
                $quickManifest=[IO.File]::ReadAllText((Join-Path $script:ResolvedQuickRoot 'portable-runtime.json'),[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                $script:ResolvedQuickPortableInstanceId=[string]$quickManifest.portableInstanceId
                if(Test-QuickStageSelected -Name '07-PORTABLE-ROOT-IDENTITY'){Add-QuickResult '07-PORTABLE-ROOT-IDENTITY' PASS ('root='+$script:ResolvedQuickRoot) 'portable-usb-identity'}
                elseif($script:QuickFocusedRetest){Write-Host ('Focused retest portable root: '+$script:ResolvedQuickRoot) -ForegroundColor DarkCyan}
            }catch{
                if(Test-QuickStageSelected -Name '07-PORTABLE-ROOT-IDENTITY'){Add-QuickResult '07-PORTABLE-ROOT-IDENTITY' FAIL $_.Exception.Message 'portable-usb-identity'}
                elseif($script:QuickFocusedRetest){Add-QuickResult $script:SelectedQuickStage FAIL ('portable root resolution failed before focused stage: '+$_.Exception.Message) 'portable-root-unavailable'}
            }
        }

        if(-not[string]::IsNullOrWhiteSpace($script:ResolvedQuickRoot)){
            $stage08Ok=$true
            if(Test-QuickStageSelected '08-PRODUCTION-PORTABLE-STARTUP'){
                if($RetestLastFailure){
                    Write-Host 'FOCUSED SUBTEST: prior Stage 08 failed; executing only private Gateway + Street agent-turn closure.' -ForegroundColor Yellow
                    # F129: publish an outer-anchored shared deadline (stage budget minus
                    # a 60s cleanup reserve) so the nested controllers stop themselves
                    # with FOCUSED_RETEST_BUDGET_EXHAUSTED before this stage's 900s
                    # controller has to hard-kill them and leave stale lock residue.
                    $priorOuterFocusedDeadline=[string]$env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC
                    $stage08OuterBudget=[Math]::Max(61,[Math]::Min(2400,[int][Math]::Floor(($quickDeadline-(Get-Date)).TotalSeconds)))
                    $env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC=([DateTime]::UtcNow.AddSeconds($stage08OuterBudget-60)).ToString('o')
                    try{
                        $stage08Ok=Invoke-QuickChild -Name '08-PRODUCTION-PORTABLE-STARTUP' -ScriptRelativePath 'tools\TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' -Arguments @('-PortableRoot',$script:ResolvedQuickRoot,'-Quick','-FocusedGatewayStreet','-NoPause') -TimeoutSeconds 2400 -FailureClass 'gateway-street-agent-turn'
                    }finally{
                        if([string]::IsNullOrWhiteSpace($priorOuterFocusedDeadline)){Remove-Item Env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC=$priorOuterFocusedDeadline}
                    }
                }else{
                    $stage08Ok=Invoke-QuickChild -Name '08-PRODUCTION-PORTABLE-STARTUP' -ScriptRelativePath 'tools\TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' -Arguments @('-PortableRoot',$script:ResolvedQuickRoot,'-Quick','-NoPause') -TimeoutSeconds 1800 -FailureClass 'ollama-openclaw-gateway'
                }
            }
            if(-not $script:QuickFocusedRetest -and -not $stage08Ok){
                foreach($blocked in @('09-DISPOSABLE-OPENCLAW-BRIDGE','10-OLLAMA-RECOVERY-CORE-BOOT','11-PORTABLE-CLEANLINESS-CHECKPOINT')){
                    Add-QuickResult $blocked SKIP 'Blocked because 08-PRODUCTION-PORTABLE-STARTUP failed; fail-fast avoids redundant runtime work.' 'production-startup-prerequisite'
                }
            }else{
                if(Test-QuickStageSelected -Name '09-DISPOSABLE-OPENCLAW-BRIDGE'){
                    [void](Invoke-QuickChild -Name '09-DISPOSABLE-OPENCLAW-BRIDGE' -ScriptRelativePath 'tools\TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1' -Arguments @() -TimeoutSeconds 240 -FailureClass 'disposable-openclaw')
                }
                if(Test-QuickStageSelected -Name '10-OLLAMA-RECOVERY-CORE-BOOT'){
                    [void](Invoke-QuickChild -Name '10-OLLAMA-RECOVERY-CORE-BOOT' -ScriptRelativePath 'tools\TEST-STREET-STAGE4-CORE-BOOT.ps1' -Arguments @() -TimeoutSeconds 480 -FailureClass 'portable-ollama-lifecycle')
                }
                if(Test-QuickStageSelected -Name '11-PORTABLE-CLEANLINESS-CHECKPOINT'){
                    [void](Invoke-QuickChild -Name '11-PORTABLE-CLEANLINESS-CHECKPOINT' -ScriptRelativePath 'tools\TEST-STREET-PORTABLE-OVERNIGHT.ps1' -Arguments @('-Phase','Soak','-PortableRoot',$script:ResolvedQuickRoot,'-NoPause') -TimeoutSeconds 180 -FailureClass 'portable-host-cleanliness')
                }
            }
        }elseif(-not $script:QuickFocusedRetest){
            foreach($name in @('08-PRODUCTION-PORTABLE-STARTUP','09-DISPOSABLE-OPENCLAW-BRIDGE','10-OLLAMA-RECOVERY-CORE-BOOT','11-PORTABLE-CLEANLINESS-CHECKPOINT')){Add-QuickResult $name SKIP 'Portable root was not safely resolved.' 'portable-root-unavailable'}
        }
    }elseif(-not $script:QuickFocusedRetest){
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
