function Read-StreetReliabilityTextBounded {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(1,67108864)][int64]$MaximumBytes=33554432,
        [string]$Description='Street recoverable state'
    )
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ($Description+' file does not exist: '+$Path)}
    $stream=$null;$reader=$null
    try{
        $share=[System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
        $stream=[System.IO.File]::Open($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,$share)
        if([int64]$stream.Length -gt [int64]$MaximumBytes){throw ('STATE_INPUT_TOO_LARGE: '+$Description+' exceeds '+[string]$MaximumBytes+' bytes: '+$Path)}
        $reader=New-Object System.IO.StreamReader($stream,[System.Text.Encoding]::UTF8,$true,4096,$true)
        $text=$reader.ReadToEnd()
        if([int64][System.Text.Encoding]::UTF8.GetByteCount($text) -gt [int64]$MaximumBytes){throw ('STATE_INPUT_TOO_LARGE: '+$Description+' grew beyond '+[string]$MaximumBytes+' bytes while reading: '+$Path)}
        return $text
    }finally{
        if($null -ne $reader){$reader.Dispose()}
        if($null -ne $stream){$stream.Dispose()}
    }
}

function Read-StreetReliabilityJsonBounded {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(1,67108864)][int64]$MaximumBytes=33554432,
        [string]$Description='Street recoverable JSON state'
    )
    $raw=Read-StreetReliabilityTextBounded -Path $Path -MaximumBytes $MaximumBytes -Description $Description
    try{return ($raw|ConvertFrom-Json -ErrorAction Stop)}catch{throw ($Description+' is invalid JSON: '+$Path+' | '+$_.Exception.Message)}
}

function Get-StreetReliabilityPaths {
    param([string]$StateBase='')
    $stateHome=if(-not [string]::IsNullOrWhiteSpace($StateBase)){[System.IO.Path]::GetFullPath($StateBase)}elseif(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $runtime=Join-Path $stateHome 'runtime'
    return [pscustomobject]@{
        Home=$stateHome
        Runtime=$runtime
        State=(Join-Path $runtime 'reliability-state.json')
        StateBackup=(Join-Path $runtime 'reliability-state.json.bak')
        Heartbeat=(Join-Path $runtime 'controller-heartbeat.json')
        RuntimeFingerprint=(Join-Path $runtime 'runtime-fingerprint.json')
    }
}

function Get-StreetReliabilityProfileValue {
    param([Parameter(Mandatory=$true)][string]$Name,$Default)
    if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){
        try{
            $releaseProfileLocal=Get-StreetAdvisoryReleaseProfile
            if($null -ne $releaseProfileLocal.PSObject.Properties[$Name]){return $releaseProfileLocal.$Name}
        }catch{}
    }
    return $Default
}

function New-StreetReliabilityState {
    return [pscustomobject]@{
        schemaVersion=1
        generation=0
        updatedAt=''
        sourceLimitedStreak=0
        providers=[pscustomobject]@{}
        failureFingerprints=@()
        recentCommittedIds=@()
        lastRuntimeFingerprint=''
        lastRuntimeFingerprintAt=''
        lastRecovery=''
    }
}

function Test-StreetReliabilityStateObject {
    param($Value)
    if($null -eq $Value){return $false}
    if($null -eq $Value.PSObject.Properties['schemaVersion']){return $false}
    if([int]$Value.schemaVersion -gt 1){throw ('STATE_UNSUPPORTED_SCHEMA: reliability state schema '+[string]$Value.schemaVersion+' is newer than this release supports (1).')}
    return $true
}

function Read-StreetRecoverableJson {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$BackupPath,
        [scriptblock]$Validator=$null,
        [string]$Description='critical JSON state'
    )
    # Recovery contract: primary -> validated backup -> quarantine corrupt primary -> restore -> revalidate.
    # A caller validator can throw STATE_UNSUPPORTED_SCHEMA to prevent silent downgrade recovery.
    $readOne={
        param([string]$Candidate)
        if(-not(Test-Path -LiteralPath $Candidate -PathType Leaf)){return [pscustomobject]@{Exists=$false;Valid=$false;Value=$null;Error='missing';Unsupported=$false}}
        try{
            $value=$null;$readAttempt=0
            while($true){
                $readAttempt++
                try{$value=Read-StreetReliabilityJsonBounded -Path $Candidate -MaximumBytes 33554432 -Description $Description;break}
                catch{
                    # Retry only transient sharing/permission contention (AV, indexer, dashboard); a stable parse failure still falls through as invalid.
                    if($readAttempt -ge 4 -or $_.Exception.Message -notmatch '(?i)being used by another process|sharing violation|access to the path|Access is denied|UnauthorizedAccess'){throw}
                    Start-Sleep -Milliseconds (150*$readAttempt)
                }
            }
            if($null -ne $Validator){
                try{$valid=[bool](& $Validator $value)}catch{
                    $message=[string]$_.Exception.Message
                    if($message -match '^STATE_UNSUPPORTED_SCHEMA:'){return [pscustomobject]@{Exists=$true;Valid=$false;Value=$value;Error=$message;Unsupported=$true}}
                    return [pscustomobject]@{Exists=$true;Valid=$false;Value=$value;Error=$message;Unsupported=$false}
                }
                if(-not $valid){return [pscustomobject]@{Exists=$true;Valid=$false;Value=$value;Error='validator rejected value';Unsupported=$false}}
            }
            return [pscustomobject]@{Exists=$true;Valid=$true;Value=$value;Error='';Unsupported=$false}
        }catch{
            return [pscustomobject]@{Exists=$true;Valid=$false;Value=$null;Error=[string]$_.Exception.Message;Unsupported=$false}
        }
    }
    $primary=& $readOne $Path
    if($primary.Unsupported){throw $primary.Error}
    if($primary.Valid){
        # A parseable primary can still be stale after a filesystem rollback or
        # snapshot restore. When both copies carry monotonic generations, prefer
        # a strictly newer validated backup instead of silently accepting rollback.
        $newerBackup=& $readOne $BackupPath
        if($newerBackup.Unsupported){throw $newerBackup.Error}
        $primaryGeneration=$null;$backupGeneration=$null
        if($null -ne $primary.Value.PSObject.Properties['generation']){try{$primaryGeneration=[long]$primary.Value.generation}catch{$primaryGeneration=$null}}
        if($newerBackup.Valid -and $null -ne $newerBackup.Value.PSObject.Properties['generation']){try{$backupGeneration=[long]$newerBackup.Value.generation}catch{$backupGeneration=$null}}
        if($null -ne $primaryGeneration -and $null -ne $backupGeneration -and $backupGeneration -gt $primaryGeneration){
            $quarantine=$Path+'.stale-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,8)
            Copy-Item -LiteralPath $Path -Destination $quarantine -Force -ErrorAction Stop
            Write-StreetJsonAtomic -Path $Path -Object $newerBackup.Value -Depth 32 -Durable
            $restored=& $readOne $Path
            if(-not $restored.Valid){throw ('STATE_UNRECOVERABLE: '+$Description+' newer-generation backup restore did not revalidate. '+$restored.Error)}
            return [pscustomobject]@{Value=$restored.Value;Recovered=$true;Source='backup-newer-generation';QuarantinePath=$quarantine;Description=$Description;RecoveryReason='STALE_PRIMARY_GENERATION'}
        }
        return [pscustomobject]@{Value=$primary.Value;Recovered=$false;Source='primary';QuarantinePath='';Description=$Description;RecoveryReason=''}
    }
    $backup=& $readOne $BackupPath
    if($backup.Unsupported){throw $backup.Error}
    if(-not $backup.Valid){throw ('STATE_UNRECOVERABLE: '+$Description+' primary and backup are not both safely recoverable. primary='+$primary.Error+' | backup='+$backup.Error)}
    $quarantine=''
    if($primary.Exists){
        $quarantine=$Path+'.corrupt-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,8)
        Copy-Item -LiteralPath $Path -Destination $quarantine -Force -ErrorAction Stop
    }
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'STATE_UNRECOVERABLE: AtomicFiles.ps1 is required for validated state recovery.'}
    Write-StreetJsonAtomic -Path $Path -Object $backup.Value -Depth 32 -Durable
    $restored=& $readOne $Path
    if(-not $restored.Valid){throw ('STATE_UNRECOVERABLE: '+$Description+' backup restore did not revalidate. '+$restored.Error)}
    return [pscustomobject]@{Value=$restored.Value;Recovered=$true;Source='backup';QuarantinePath=$quarantine;Description=$Description;RecoveryReason='INVALID_PRIMARY'}
}

function Get-StreetReliabilityState {
    param([string]$StateBase='')
    $paths=Get-StreetReliabilityPaths -StateBase $StateBase
    if(-not(Test-Path -LiteralPath $paths.State -PathType Leaf) -and -not(Test-Path -LiteralPath $paths.StateBackup -PathType Leaf)){return New-StreetReliabilityState}
    $result=Read-StreetRecoverableJson -Path $paths.State -BackupPath $paths.StateBackup -Validator ${function:Test-StreetReliabilityStateObject} -Description 'Street reliability state'
    $state=$result.Value
    foreach($pair in @(
        @('generation',0),@('sourceLimitedStreak',0),@('updatedAt',''),@('lastRuntimeFingerprint',''),@('lastRuntimeFingerprintAt',''),@('lastRecovery','')
    )){if($null -eq $state.PSObject.Properties[$pair[0]]){$state|Add-Member -NotePropertyName $pair[0] -NotePropertyValue $pair[1] -Force}}
    if($null -eq $state.PSObject.Properties['providers']){$state|Add-Member -NotePropertyName providers -NotePropertyValue ([pscustomobject]@{}) -Force}
    if($null -eq $state.PSObject.Properties['failureFingerprints']){$state|Add-Member -NotePropertyName failureFingerprints -NotePropertyValue @() -Force}
    if($null -eq $state.PSObject.Properties['recentCommittedIds']){$state|Add-Member -NotePropertyName recentCommittedIds -NotePropertyValue @() -Force}
    if($result.Recovered){$state.lastRecovery=('STATE_RECOVERED '+[string]$result.Source+' '+[string]$result.QuarantinePath)}
    return $state
}

function Set-StreetReliabilityState {
    param([Parameter(Mandatory=$true)]$State,[string]$StateBase='')
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'AtomicFiles.ps1 is required before ReliabilityGuard.ps1 state writes.'}
    $paths=Get-StreetReliabilityPaths -StateBase $StateBase
    $State.generation=[int]$State.generation+1
    $State.updatedAt=(Get-Date).ToUniversalTime().ToString('o')
    Write-StreetJsonAtomic -Path $paths.State -Object $State -Depth 24 -BackupPath $paths.StateBackup -Durable
    return $State
}

function Get-StreetStorageHealth {
    param([string]$Path='',[long]$AvailableBytes=-1,[long]$TotalBytes=-1,[long]$LowBytes=-1,[long]$CriticalBytes=-1)
    if($LowBytes -lt 0){$LowBytes=[long](Get-StreetReliabilityProfileValue -Name 'ReliabilityDiskLowBytes' -Default 2147483648)}
    if($CriticalBytes -lt 0){$CriticalBytes=[long](Get-StreetReliabilityProfileValue -Name 'ReliabilityDiskCriticalBytes' -Default 536870912)}
    if($AvailableBytes -lt 0){
        try{
            if([string]::IsNullOrWhiteSpace($Path)){$Path=(Get-StreetReliabilityPaths).Home}
            $root=[System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($Path))
            $drive=New-Object System.IO.DriveInfo($root)
            $AvailableBytes=[long]$drive.AvailableFreeSpace;$TotalBytes=[long]$drive.TotalSize
        }catch{return [pscustomobject]@{Classification='UNKNOWN';AvailableBytes=-1;TotalBytes=-1;Detail=[string]$_.Exception.Message}}
    }
    $classification=if($AvailableBytes -le $CriticalBytes){'CRITICAL'}elseif($AvailableBytes -le $LowBytes){'LOW'}else{'HEALTHY'}
    return [pscustomobject]@{Classification=$classification;AvailableBytes=$AvailableBytes;TotalBytes=$TotalBytes;LowBytes=$LowBytes;CriticalBytes=$CriticalBytes;Detail=''}
}

function Get-StreetPhysicalMemorySnapshot {
    try{
        if($env:OS -eq 'Windows_NT'){
            Add-Type -AssemblyName Microsoft.VisualBasic -ErrorAction SilentlyContinue
            $computer=New-Object Microsoft.VisualBasic.Devices.ComputerInfo
            return [pscustomobject]@{AvailableBytes=[long]$computer.AvailablePhysicalMemory;TotalBytes=[long]$computer.TotalPhysicalMemory;Source='ComputerInfo'}
        }
        if(Test-Path -LiteralPath '/proc/meminfo' -PathType Leaf){
            $values=@{}
            foreach($line in [System.IO.File]::ReadAllLines('/proc/meminfo',[System.Text.Encoding]::UTF8)){
                if($line -match '^([^:]+):\s+(\d+)\s+kB'){$values[$matches[1]]=[long]$matches[2]*1024}
            }
            if($values.ContainsKey('MemTotal')){
                $available=if($values.ContainsKey('MemAvailable')){[long]$values['MemAvailable']}elseif($values.ContainsKey('MemFree')){[long]$values['MemFree']}else{-1}
                return [pscustomobject]@{AvailableBytes=$available;TotalBytes=[long]$values['MemTotal'];Source='/proc/meminfo'}
            }
        }
        $sysctl=Get-Command sysctl -ErrorAction SilentlyContinue
        $vmStat=Get-Command vm_stat -ErrorAction SilentlyContinue
        if($null -ne $sysctl -and $null -ne $vmStat){
            $total=[long](& $sysctl.Source -n hw.memsize 2>$null)
            $vm=@(& $vmStat.Source 2>$null)
            $pageSize=4096
            if($vm.Count -gt 0 -and $vm[0] -match 'page size of (\d+) bytes'){$pageSize=[long]$matches[1]}
            $freePages=[long]0
            foreach($line in $vm){if($line -match '^(Pages free|Pages inactive|Pages speculative):\s+(\d+)\.'){$freePages+=[long]$matches[2]}}
            if($total -gt 0){return [pscustomobject]@{AvailableBytes=($freePages*$pageSize);TotalBytes=$total;Source='vm_stat'}}
        }
    }catch{
        return [pscustomobject]@{AvailableBytes=-1;TotalBytes=-1;Source='';Error=[string]$_.Exception.Message}
    }
    return [pscustomobject]@{AvailableBytes=-1;TotalBytes=-1;Source='';Error='Physical memory could not be determined on this platform.'}
}

function Get-StreetAdaptiveMemoryThresholds {
    param([Parameter(Mandatory=$true)][long]$TotalMemoryBytes,[double]$LowPercent=-1,[double]$CriticalPercent=-1)
    if($TotalMemoryBytes -le 0){throw 'Total memory must be positive for adaptive thresholds.'}
    if($LowPercent -lt 0){$LowPercent=[double](Get-StreetReliabilityProfileValue -Name 'ReliabilityMemoryLowPercent' -Default 25)}
    if($CriticalPercent -lt 0){$CriticalPercent=[double](Get-StreetReliabilityProfileValue -Name 'ReliabilityMemoryCriticalPercent' -Default 2)}
    if($CriticalPercent -le 0 -or $LowPercent -le $CriticalPercent -or $LowPercent -ge 100){throw 'Adaptive memory percentages must satisfy 0 < critical < low < 100.'}
    $lowByPercent=[long][Math]::Floor($TotalMemoryBytes*($LowPercent/100.0))
    $criticalByPercent=[long][Math]::Floor($TotalMemoryBytes*($CriticalPercent/100.0))
    $lowFloor=[long](128MB);$criticalFloor=[long](64MB)
    $lowCap=[long](2GB);$criticalCap=[long](256MB)
    $low=[long][Math]::Min($lowCap,[Math]::Max($lowFloor,$lowByPercent))
    $critical=[long][Math]::Min($criticalCap,[Math]::Max($criticalFloor,$criticalByPercent))
    if($critical -ge $low){$critical=[long][Math]::Max(1,[Math]::Floor($low*0.5))}
    return [pscustomobject]@{LowBytes=$low;CriticalBytes=$critical;LowPercent=$LowPercent;CriticalPercent=$CriticalPercent;TotalBytes=$TotalMemoryBytes}
}

function Get-StreetMemoryHealth {
    param([long]$AvailableMemoryBytes=-1,[long]$TotalMemoryBytes=-1,[long]$LowBytes=-1,[long]$CriticalBytes=-1)
    $detail='';$source='provided'
    if($AvailableMemoryBytes -lt 0 -or $TotalMemoryBytes -lt 0){
        $snapshot=Get-StreetPhysicalMemorySnapshot
        if($AvailableMemoryBytes -lt 0){$AvailableMemoryBytes=[long]$snapshot.AvailableBytes}
        if($TotalMemoryBytes -lt 0){$TotalMemoryBytes=[long]$snapshot.TotalBytes}
        $source=[string]$snapshot.Source
        if($null -ne $snapshot.PSObject.Properties['Error']){$detail=[string]$snapshot.Error}
    }
    if($AvailableMemoryBytes -lt 0){return [pscustomobject]@{Classification='UNKNOWN';AvailableBytes=-1;TotalBytes=$TotalMemoryBytes;LowBytes=-1;CriticalBytes=-1;Source=$source;Detail=$detail}}
    if($LowBytes -lt 0 -or $CriticalBytes -lt 0){
        if($TotalMemoryBytes -gt 0){
            $adaptive=Get-StreetAdaptiveMemoryThresholds -TotalMemoryBytes $TotalMemoryBytes
            if($LowBytes -lt 0){$LowBytes=[long]$adaptive.LowBytes}
            if($CriticalBytes -lt 0){$CriticalBytes=[long]$adaptive.CriticalBytes}
        }else{
            if($LowBytes -lt 0){$LowBytes=[long](Get-StreetReliabilityProfileValue -Name 'ReliabilityMemoryLowBytes' -Default 2147483648)}
            if($CriticalBytes -lt 0){$CriticalBytes=[long](Get-StreetReliabilityProfileValue -Name 'ReliabilityMemoryCriticalBytes' -Default 268435456)}
        }
    }
    $classification=if($AvailableMemoryBytes -le $CriticalBytes){'CRITICAL'}elseif($AvailableMemoryBytes -le $LowBytes){'LOW'}else{'HEALTHY'}
    return [pscustomobject]@{Classification=$classification;AvailableBytes=$AvailableMemoryBytes;TotalBytes=$TotalMemoryBytes;LowBytes=$LowBytes;CriticalBytes=$CriticalBytes;Source=$source;Detail=$detail}
}

function Test-StreetTransientResourcePressureMessage {
    param([AllowEmptyString()][string]$Message='')
    # Resource pressure is an admission/scheduling condition, not a learning
    # failure. Keep the legacy MEMORY_DEFERRED token recognizable so preserved
    # child results from older releases also resume safely.
    return ([string]$Message -match '(?i)RESOURCE_PRESSURE_(?:MEMORY_(?:CRITICAL|DEFERRED)|DISK_(?:CRITICAL|DEFERRED))|(?:^|\s)(?:MEMORY_CRITICAL|DISK_CRITICAL):')
}

function Test-StreetTransientHostRuntimeMessage {
    param([AllowEmptyString()][string]$Message='')
    # Windows can transiently fail to initialize taskkill/PowerShell/OpenClaw
    # utility children (0xC0000142 / STATUS_DLL_INIT_FAILED). A quarantined,
    # identity-known utility tree is likewise an availability/recovery condition,
    # not evidence that Street/Louis/Caine learning itself failed.
    return ([string]$Message -match '(?i)OPENCLAW_UTILITY_CLEANUP_PENDING|OpenClaw utility cleanup failure was quarantined|(?:exit(?: code)?|taskkill exit)\s*=\s*-1073741502|-1073741502|0xC0000142|C0000142|STATUS_DLL_INIT_FAILED|application was unable to start correctly|Validating Street Advisory local-model runtime policy exceeded its bounded [0-9]+-second timeout')
}

function Get-StreetOpenClawCleanupRecoveryPolicy {
    param([int]$AttemptCount=1)
    $attempt=[Math]::Max(1,$AttemptCount)
    $fastAttempts=[Math]::Max(1,[int](Get-StreetReliabilityProfileValue -Name 'OpenClawUtilityRecoveryFastAttempts' -Default 3))
    $jobRecycleAttempt=[Math]::Max(1,[int](Get-StreetReliabilityProfileValue -Name 'OpenClawUtilityJobRecycleAttempt' -Default 3))
    $fastRetry=[Math]::Max(5,[int](Get-StreetReliabilityProfileValue -Name 'OpenClawUtilityRecoveryRetrySeconds' -Default 10))
    $degradedRetry=[Math]::Max(60,[int](Get-StreetReliabilityProfileValue -Name 'OpenClawUtilityRecoveryDegradedRetrySeconds' -Default 120))
    $logEvery=[Math]::Max(5,[int](Get-StreetReliabilityProfileValue -Name 'OpenClawUtilityRecoveryDegradedLogEveryAttempts' -Default 30))
    $phase='FAST';$nextRetry=$fastRetry;$shouldRecycle=$false;$shouldLog=$true
    if($attempt -eq $jobRecycleAttempt){$phase='JOB_RECYCLE';$shouldRecycle=$true}
    elseif($attempt -gt $fastAttempts){
        $phase='DEGRADED';$nextRetry=$degradedRetry
        $firstDegraded=$fastAttempts+1
        $shouldLog=($attempt -eq $firstDegraded -or (($attempt-$firstDegraded) % $logEvery) -eq 0)
    }
    return [pscustomobject]@{AttemptCount=$attempt;Phase=$phase;NextRetrySeconds=$nextRetry;ShouldRecycleJob=$shouldRecycle;ShouldLog=$shouldLog;FastAttemptLimit=$fastAttempts;JobRecycleAttempt=$jobRecycleAttempt;DegradedRetrySeconds=$degradedRetry}
}

function Wait-StreetModelResourceAdmission {
    [CmdletBinding()]
    param(
        [string]$StateBase='',
        [int]$MaxWaitSeconds=0,
        [int]$SampleSeconds=0,
        [int]$HealthySamplesRequired=0,
        [long]$ResumeMarginBytes=-1,
        [long]$DiskResumeMarginBytes=-1,
        [scriptblock]$MemoryProbe=$null,
        [scriptblock]$StorageProbe=$null
    )

    if($MaxWaitSeconds -le 0){$MaxWaitSeconds=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityModelAdmissionWaitSeconds' -Default 120)}
    if($SampleSeconds -le 0){$SampleSeconds=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityModelAdmissionSampleSeconds' -Default 5)}
    if($HealthySamplesRequired -le 0){$HealthySamplesRequired=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityModelAdmissionHealthySamples' -Default 2)}
    if($ResumeMarginBytes -lt 0){$ResumeMarginBytes=[long](Get-StreetReliabilityProfileValue -Name 'ReliabilityMemoryResumeMarginBytes' -Default 536870912)}
    if($DiskResumeMarginBytes -lt 0){$DiskResumeMarginBytes=[long](Get-StreetReliabilityProfileValue -Name 'ReliabilityDiskResumeMarginBytes' -Default 536870912)}
    $MaxWaitSeconds=[Math]::Max(1,$MaxWaitSeconds)
    $SampleSeconds=[Math]::Max(1,[Math]::Min(30,$SampleSeconds))
    $HealthySamplesRequired=[Math]::Max(1,[Math]::Min(10,$HealthySamplesRequired))
    $paths=Get-StreetReliabilityPaths -StateBase $StateBase

    $started=[System.Diagnostics.Stopwatch]::StartNew()
    $samples=0;$healthySamples=0;$sawPressure=$false;$lastMemory=$null;$lastStorage=$null
    try{
        while($true){
            $samples++
            $lastMemory=if($null -ne $MemoryProbe){& $MemoryProbe}else{Get-StreetMemoryHealth}
            $lastStorage=if($null -ne $StorageProbe){& $StorageProbe}else{Get-StreetStorageHealth -Path $paths.Home}
            $memoryClass=[string]$lastMemory.Classification
            $diskClass=[string]$lastStorage.Classification

            if($diskClass -eq 'CRITICAL'){
                throw ('RESOURCE_PRESSURE_DISK_CRITICAL: refusing new model turn; availableBytes='+[string]$lastStorage.AvailableBytes+'; criticalBytes='+[string]$lastStorage.CriticalBytes)
            }
            if($memoryClass -eq 'CRITICAL'){
                throw ('RESOURCE_PRESSURE_MEMORY_CRITICAL: refusing new model turn; availableBytes='+[string]$lastMemory.AvailableBytes+'; criticalBytes='+[string]$lastMemory.CriticalBytes)
            }

            # LOW memory is advisory in v25.1 R2. Ollama may already have the
            # model resident on GPU, so free physical RAM alone is not a reason to
            # block a healthy turn. Disk LOW remains an admission gate because a
            # full state/artifact volume can make durable writes unsafe.
            $underPressure=($diskClass -eq 'LOW')
            if($underPressure){
                $sawPressure=$true;$healthySamples=0
            }elseif(-not $sawPressure){
                $combined=if($memoryClass -eq 'LOW'){'MEMORY_LOW_WARNING'}elseif($memoryClass -eq 'UNKNOWN' -or $diskClass -eq 'UNKNOWN'){'UNKNOWN'}else{'HEALTHY'}
                return [pscustomobject]@{Admitted=$true;Classification=$combined;Memory=$lastMemory;Storage=$lastStorage;Samples=$samples;WaitedSeconds=[int][Math]::Ceiling($started.Elapsed.TotalSeconds);Reason=$(if($memoryClass -eq 'LOW'){'Memory is below the advisory threshold, but model work is permitted.'}else{'Initial memory and storage admission sample permits model work.'})}
            }else{
                $diskRecovered=($diskClass -eq 'HEALTHY' -and [long]$lastStorage.AvailableBytes -ge ([long]$lastStorage.LowBytes+[long]$DiskResumeMarginBytes))
                if($diskRecovered){$healthySamples++}else{$healthySamples=0}
                if($healthySamples -ge $HealthySamplesRequired){
                    $recoveredClass=if($memoryClass -eq 'LOW'){'RECOVERED_MEMORY_LOW_WARNING'}else{'RECOVERED'}
                    return [pscustomobject]@{Admitted=$true;Classification=$recoveredClass;Memory=$lastMemory;Storage=$lastStorage;Samples=$samples;WaitedSeconds=[int][Math]::Ceiling($started.Elapsed.TotalSeconds);Reason=('Disk recovered above its hysteresis threshold for '+[string]$healthySamples+' consecutive sample(s); memory LOW, when present, remains advisory.')}
                }
            }

            if($started.Elapsed.TotalSeconds -ge $MaxWaitSeconds){
                if($diskClass -eq 'LOW' -or $sawPressure){
                    throw ('RESOURCE_PRESSURE_DISK_DEFERRED: model admission remained below the disk reliability resume threshold for '+[string][int][Math]::Ceiling($started.Elapsed.TotalSeconds)+' seconds; availableBytes='+[string]$lastStorage.AvailableBytes+'; lowBytes='+[string]$lastStorage.LowBytes+'; no DeepSeek request was started.')
                }
            }
            $remaining=[Math]::Max(1,[int][Math]::Ceiling($MaxWaitSeconds-$started.Elapsed.TotalSeconds))
            Start-Sleep -Seconds ([Math]::Min($SampleSeconds,$remaining))
        }
    }finally{$started.Stop()}
}

function Get-StreetMonotonicSeconds {
    return ([double][System.Diagnostics.Stopwatch]::GetTimestamp()/[double][System.Diagnostics.Stopwatch]::Frequency)
}

function Write-StreetControllerHeartbeat {
    param([string]$StateBase='',[string]$Release='',[string]$SessionId='',[string]$Mode='',[string]$Phase='idle',[string]$WorkId='',[string]$Health='ACTIVE',[datetime]$UtcNow=[datetime]::UtcNow)
    $paths=Get-StreetReliabilityPaths -StateBase $StateBase
    $processStart=''
    if(Get-Command Get-StreetProcessScalarSnapshot -CommandType Function -ErrorAction SilentlyContinue){$selfSnapshot=Get-StreetProcessScalarSnapshot -ProcessId $PID;if([bool]$selfSnapshot.Alive){$processStart=[string]$selfSnapshot.StartUtc}}
    else{$selfProcess=$null;try{$selfProcess=Get-Process -Id $PID -ErrorAction Stop;$processStart=$selfProcess.StartTime.ToUniversalTime().ToString('o')}catch{}finally{if($null -ne $selfProcess){$selfProcess.Dispose()}}}
    $record=[pscustomobject]@{
        schemaVersion=1;release=$Release;pid=$PID;processStartUtc=$processStart;sessionId=$SessionId;mode=$Mode;phase=$Phase;workId=$WorkId
        heartbeatUtc=$UtcNow.ToString('o');monotonicSeconds=(Get-StreetMonotonicSeconds);health=$Health
    }
    # Diagnostic only: a transient AV/dashboard lock on the heartbeat file must never terminate a 24h controller.
    $persisted=$true
    $persistenceError=''
    try{Write-StreetJsonAtomic -Path $paths.Heartbeat -Object $record -Depth 8}catch{
        $persisted=$false
        $persistenceError=[string]$_.Exception.Message
        # A diagnostic write failure is nonfatal, but must be visible to callers/operators.
        $warningAt=[datetime]::UtcNow
        if($null -eq $script:StreetHeartbeatWriteWarningAt -or ($warningAt-[datetime]$script:StreetHeartbeatWriteWarningAt).TotalMinutes -ge 5){
            $script:StreetHeartbeatWriteWarningAt=$warningAt
            try{Write-Warning ('STREET_HEARTBEAT_WRITE_FAILED: controller continues; heartbeat not saved. '+$persistenceError)}catch{}
        }
    }
    Add-Member -InputObject $record -NotePropertyName Persisted -NotePropertyValue $persisted -Force
    Add-Member -InputObject $record -NotePropertyName PersistenceError -NotePropertyValue $persistenceError -Force
    return $record
}

function Get-StreetHeartbeatStatus {
    param([string]$StateBase='',[int]$StaleSeconds=0,[datetime]$UtcNow=[datetime]::UtcNow)
    if($StaleSeconds -le 0){$StaleSeconds=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityHeartbeatStaleSeconds' -Default 120)}
    $paths=Get-StreetReliabilityPaths -StateBase $StateBase
    if(-not(Test-Path -LiteralPath $paths.Heartbeat -PathType Leaf)){return [pscustomobject]@{Status='UNKNOWN';AgeSeconds=-1;Record=$null;Detail='No controller heartbeat exists.'}}
    if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){return [pscustomobject]@{Status='UNKNOWN';AgeSeconds=-1;Record=$null;Detail='Bounded JSON reader unavailable.'}}
    try{$record=Read-StreetJsonBounded -Path $paths.Heartbeat -MaximumBytes 262144 -Description 'controller heartbeat'}catch{return [pscustomobject]@{Status='UNKNOWN';AgeSeconds=-1;Record=$null;Detail=[string]$_.Exception.Message}}
    try{$age=[Math]::Max(0,[int]($UtcNow-([datetime]::Parse([string]$record.heartbeatUtc).ToUniversalTime())).TotalSeconds)}catch{return [pscustomobject]@{Status='UNKNOWN';AgeSeconds=-1;Record=$record;Detail='Heartbeat timestamp is invalid.'}}
    $live=$false
    try{
        if(Get-Command Get-StreetProcessScalarSnapshot -CommandType Function -ErrorAction SilentlyContinue){$ownerSnapshot=Get-StreetProcessScalarSnapshot -ProcessId ([int]$record.pid);if([bool]$ownerSnapshot.Alive){$actual=[datetime]::Parse([string]$ownerSnapshot.StartUtc).ToUniversalTime();$expected=[datetime]::Parse([string]$record.processStartUtc).ToUniversalTime();$live=([Math]::Abs(($actual-$expected).TotalSeconds) -le 2)}}
        else{$p=$null;try{$p=Get-Process -Id ([int]$record.pid) -ErrorAction Stop;$actual=$p.StartTime.ToUniversalTime();$expected=[datetime]::Parse([string]$record.processStartUtc).ToUniversalTime();$live=([Math]::Abs(($actual-$expected).TotalSeconds) -le 2)}finally{if($null -ne $p){$p.Dispose()}}}
    }catch{$live=$false}
    if(-not $live){return [pscustomobject]@{Status='IDLE';AgeSeconds=$age;Record=$record;Detail='No live controller owns this prior heartbeat; Street Advisory is idle.'}}
    if([string]$record.health -match 'RECOVER|SUSPEND'){return [pscustomobject]@{Status='SUSPENDED/RECOVERING';AgeSeconds=$age;Record=$record;Detail='Controller reports recovery state.'}}
    if([string]$record.health -eq 'BUSY'){
        $agentTimeout=[int](Get-StreetReliabilityProfileValue -Name 'AgentTimeoutSeconds' -Default 600)
        # AgentTimeoutSeconds is 0 (unbounded turns) in this release, so also allow a full web/review cycle (30 min) before a BUSY heartbeat looks stale.
        $busyCeiling=[Math]::Max([Math]::Max($StaleSeconds,($agentTimeout+120)),1800)
        if($age -le $busyCeiling){return [pscustomobject]@{Status='SLOW/BUSY';AgeSeconds=$age;Record=$record;Detail='Controller is inside a bounded long-running model/review cycle.'}}
    }
    if($age -le [Math]::Max(20,[int]($StaleSeconds/3))){$status='ACTIVE'}elseif($age -le $StaleSeconds){$status='SLOW/BUSY'}else{$status='STALE'}
    return [pscustomobject]@{Status=$status;AgeSeconds=$age;Record=$record;Detail=''}
}

function Get-StreetTimeDiscontinuity {
    param($PreviousHeartbeat,[datetime]$UtcNow=[datetime]::UtcNow,[int]$ForwardGapSeconds=180,[int]$BackwardJumpSeconds=30)
    if($null -eq $PreviousHeartbeat){return [pscustomobject]@{Detected=$false;Classification='NONE';GapSeconds=0}}
    try{$prior=[datetime]::Parse([string]$PreviousHeartbeat.heartbeatUtc).ToUniversalTime()}catch{return [pscustomobject]@{Detected=$true;Classification='WAKE_REVALIDATION';GapSeconds=0}}
    $delta=[int]($UtcNow-$prior).TotalSeconds
    if($delta -lt (-1*$BackwardJumpSeconds)){return [pscustomobject]@{Detected=$true;Classification='WAKE_REVALIDATION';GapSeconds=$delta;Reason='CLOCK_BACKWARD_JUMP'}}
    if($delta -gt $ForwardGapSeconds){return [pscustomobject]@{Detected=$true;Classification='WAKE_REVALIDATION';GapSeconds=$delta;Reason='SLEEP_OR_FORWARD_GAP'}}
    return [pscustomobject]@{Detected=$false;Classification='NONE';GapSeconds=$delta;Reason=''}
}

function Get-StreetReliabilityProviderRecord {
    param([Parameter(Mandatory=$true)]$State,[Parameter(Mandatory=$true)][string]$ProviderId)
    if($null -eq $State.providers){$State.providers=[pscustomobject]@{}}
    $prop=$State.providers.PSObject.Properties[$ProviderId]
    if($null -eq $prop){
        $record=[pscustomobject]@{consecutiveTransportFailures=0;lastFailureUtc='';lastFailureClass='';lastSuccessUtc='';cooldownUntilUtc='';cooldownSeconds=0}
        $State.providers|Add-Member -NotePropertyName $ProviderId -NotePropertyValue $record -Force
        return $record
    }
    return $prop.Value
}

function Get-StreetProviderCircuitDecision {
    param([Parameter(Mandatory=$true)][string]$ProviderId,[string]$StateBase='',[datetime]$UtcNow=[datetime]::UtcNow)
    $state=Get-StreetReliabilityState -StateBase $StateBase
    $record=Get-StreetReliabilityProviderRecord -State $state -ProviderId $ProviderId
    $until=$null
    if(-not [string]::IsNullOrWhiteSpace([string]$record.cooldownUntilUtc)){try{$until=[datetime]::Parse([string]$record.cooldownUntilUtc).ToUniversalTime()}catch{$until=$null}}
    if($null -ne $until -and $until -gt $UtcNow){return [pscustomobject]@{Allow=$false;Classification='PROVIDER_CIRCUIT_OPEN';ProviderId=$ProviderId;CooldownUntilUtc=$until.ToString('o');HalfOpen=$false}}
    $threshold=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityProviderFailureThreshold' -Default 2)
    $halfOpen=([int]$record.consecutiveTransportFailures -ge $threshold -and $null -ne $until)
    return [pscustomobject]@{Allow=$true;Classification=$(if($halfOpen){'HALF_OPEN'}else{'CLOSED'});ProviderId=$ProviderId;CooldownUntilUtc='';HalfOpen=$halfOpen}
}

function Register-StreetProviderResult {
    param([Parameter(Mandatory=$true)][string]$ProviderId,[ValidateSet('Success','TransportFailure')][string]$Outcome,[string]$FailureClass='',[string]$StateBase='',[datetime]$UtcNow=[datetime]::UtcNow)
    $state=Get-StreetReliabilityState -StateBase $StateBase
    $record=Get-StreetReliabilityProviderRecord -State $state -ProviderId $ProviderId
    if($Outcome -eq 'Success'){
        $record.consecutiveTransportFailures=0;$record.lastSuccessUtc=$UtcNow.ToString('o');$record.lastFailureClass='';$record.cooldownUntilUtc='';$record.cooldownSeconds=0
        [void](Set-StreetReliabilityState -State $state -StateBase $StateBase)
        return [pscustomobject]@{Classification='CLOSED';Opened=$false;ProviderId=$ProviderId}
    }
    $record.consecutiveTransportFailures=[int]$record.consecutiveTransportFailures+1;$record.lastFailureUtc=$UtcNow.ToString('o');$record.lastFailureClass=$FailureClass
    $threshold=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityProviderFailureThreshold' -Default 2)
    $opened=([int]$record.consecutiveTransportFailures -ge $threshold)
    if($opened){
        $base=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityProviderCooldownSeconds' -Default 300)
        $max=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityProviderCooldownMaxSeconds' -Default 1800)
        $power=[Math]::Max(0,[int]$record.consecutiveTransportFailures-$threshold)
        $seconds=[Math]::Min($max,[int]($base*[Math]::Pow(2,$power)))
        $record.cooldownSeconds=$seconds;$record.cooldownUntilUtc=$UtcNow.AddSeconds($seconds).ToString('o')
    }
    [void](Set-StreetReliabilityState -State $state -StateBase $StateBase)
    return [pscustomobject]@{Classification=$(if($opened){'PROVIDER_CIRCUIT_OPEN'}else{'CLOSED'});Opened=$opened;ProviderId=$ProviderId;ConsecutiveFailures=[int]$record.consecutiveTransportFailures;CooldownUntilUtc=[string]$record.cooldownUntilUtc}
}

function Get-StreetProviderCooldownWaitSeconds {
    param(
        [Parameter(Mandatory=$true)][string]$CooldownUntilUtc,
        [datetime]$UtcNow=[datetime]::UtcNow,
        [ValidateRange(1,300)][int]$MinSeconds=1,
        [ValidateRange(1,1800)][int]$MaxSeconds=1800
    )
    $until=$null
    try{$until=[datetime]::Parse($CooldownUntilUtc).ToUniversalTime()}catch{$until=$null}
    if($null -eq $until){return $MinSeconds}
    $seconds=[int][Math]::Ceiling(($until-$UtcNow.ToUniversalTime()).TotalSeconds)
    if($seconds -lt $MinSeconds){$seconds=$MinSeconds}
    if($seconds -gt $MaxSeconds){$seconds=$MaxSeconds}
    return $seconds
}

function Get-StreetProviderCooldownRetryAtUtc {
    param([AllowEmptyString()][string]$Detail='')
    if([string]::IsNullOrWhiteSpace($Detail)){return $null}
    $match=[regex]::Match($Detail,'(?i)(?:^|[;\s])retryAtUtc=(?<ts>[0-9T:.+\-Z]+)')
    if(-not $match.Success){return $null}
    $parsed=[DateTimeOffset]::MinValue
    if(-not [DateTimeOffset]::TryParse([string]$match.Groups['ts'].Value,[ref]$parsed)){return $null}
    return $parsed.UtcDateTime
}

function Get-StreetSourceLimitedDelaySeconds {
    param([int]$Streak,[int]$BaseSeconds=20,[int]$MaxSeconds=0)
    if($MaxSeconds -le 0){$MaxSeconds=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilitySourceLimitedDelayMaxSeconds' -Default 900)}
    if($Streak -le 1){return [Math]::Min($BaseSeconds,$MaxSeconds)}
    return [Math]::Min($MaxSeconds,[int]($BaseSeconds*[Math]::Pow(2,[Math]::Min(8,$Streak-1))))
}

function Get-StreetSha256Text {
    param([AllowEmptyString()][string]$Text='')
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($Text);$hash=$sha.ComputeHash($bytes)}finally{$sha.Dispose()}
    return ([System.BitConverter]::ToString($hash)).Replace('-','').ToLowerInvariant()
}

function Get-StreetRuntimeFingerprint {
    param([string]$Release='',[string]$PythonExecutable='',[string]$PythonVersion='',[string]$OpenClawExecutable='',[string]$OpenClawVersion='',[string]$OllamaModel='',[string]$OllamaModelId='',[string]$ModelProfileHash='',[string]$LearnerId='',[string]$ObjectiveId='')
    # Fingerprint fields intentionally name Python, OpenClaw, Ollama, ModelProfile, Learner, Objective, and Release.
    $canonical=@('Release='+$Release,'PythonExecutable='+$PythonExecutable,'PythonVersion='+$PythonVersion,'OpenClawExecutable='+$OpenClawExecutable,'OpenClawVersion='+$OpenClawVersion,'OllamaModel='+$OllamaModel,'OllamaModelId='+$OllamaModelId,'ModelProfile='+$ModelProfileHash,'Learner='+$LearnerId,'Objective='+$ObjectiveId) -join "`n"
    return [pscustomobject]@{Fingerprint=(Get-StreetSha256Text -Text $canonical);Release=$Release;Python=$PythonExecutable;PythonVersion=$PythonVersion;OpenClaw=$OpenClawExecutable;OpenClawVersion=$OpenClawVersion;Ollama=$OllamaModel;OllamaModelId=$OllamaModelId;ModelProfile=$ModelProfileHash;Learner=$LearnerId;Objective=$ObjectiveId}
}

function Get-StreetFailureFingerprint {
    param([string]$Release='',[string]$WorkId='',[string]$Stage='',[string]$FailureClass='',[string]$ErrorSignature='')
    $normalized=([regex]::Replace(([string]$ErrorSignature).Trim().ToLowerInvariant(),'\s+',' '))
    if($normalized.Length -gt 400){$normalized=$normalized.Substring(0,400)}
    return Get-StreetSha256Text -Text ($Release+'|'+$WorkId+'|'+$Stage+'|'+$FailureClass+'|'+$normalized)
}

function Register-StreetFailureFingerprint {
    param([string]$Release='',[string]$WorkId='',[string]$Stage='',[string]$FailureClass='',[string]$ErrorSignature='',[string]$Decision='',[string]$StateBase='')
    # Source exhaustion and legitimate reviewer decisions are scheduling/governance outcomes,
    # while deterministic configuration and terminal Manager semantic failures are systemic.
    # None may be hidden by quarantining one work item.
    if($FailureClass -in @('SOURCE_LIMITED','DETERMINISTIC_CONFIGURATION','TERMINAL_SEMANTIC') -or $Decision -in @('REVISE','FAIL')){return [pscustomobject]@{Classification='EXCLUDED';Quarantined=$false;Count=0;Fingerprint=''}}
    $fingerprint=Get-StreetFailureFingerprint -Release $Release -WorkId $WorkId -Stage $Stage -FailureClass $FailureClass -ErrorSignature $ErrorSignature
    $state=Get-StreetReliabilityState -StateBase $StateBase
    $rows=New-Object 'System.Collections.Generic.List[object]'
    $match=$null
    foreach($row in @($state.failureFingerprints)){
        if([string]$row.fingerprint -eq $fingerprint){$match=$row}
        $rows.Add($row)
    }
    if($null -eq $match){$match=[pscustomobject]@{fingerprint=$fingerprint;workId=$WorkId;stage=$Stage;failureClass=$FailureClass;count=0;lastSeenUtc='';quarantined=$false};$rows.Add($match)}
    $match.count=[int]$match.count+1;$match.lastSeenUtc=[datetime]::UtcNow.ToString('o')
    $limit=[int](Get-StreetReliabilityProfileValue -Name 'ReliabilityFailureFingerprintLimit' -Default 2)
    if([int]$match.count -ge $limit){$match.quarantined=$true}
    $state.failureFingerprints=@($rows|Select-Object -Last 128)
    [void](Set-StreetReliabilityState -State $state -StateBase $StateBase)
    return [pscustomobject]@{Classification=$(if($match.quarantined){'WORK_QUARANTINED'}else{'TRACKING'});Quarantined=[bool]$match.quarantined;Count=[int]$match.count;Fingerprint=$fingerprint}
}

function Get-StreetDeterministicCommitId {
    param([string]$WorkId='',[string]$RecordIdentity='',[string]$LearnerId='',[string]$ObjectiveId='')
    return Get-StreetSha256Text -Text (($WorkId.Trim())+'|'+($RecordIdentity.Trim())+'|'+($LearnerId.Trim())+'|'+($ObjectiveId.Trim()))
}

function Register-StreetCommittedWorkId {
    param([Parameter(Mandatory=$true)][string]$CommitId,[string]$StateBase='')
    $state=Get-StreetReliabilityState -StateBase $StateBase
    $ids=@($state.recentCommittedIds|ForEach-Object{[string]$_}|Where-Object{$_})
    if($CommitId -in $ids){return [pscustomobject]@{AlreadyCommitted=$true;CommitId=$CommitId;Classification='IDEMPOTENT_REPLAY'}}
    $state.recentCommittedIds=@($ids+@($CommitId)|Select-Object -Last 256)
    [void](Set-StreetReliabilityState -State $state -StateBase $StateBase)
    return [pscustomobject]@{AlreadyCommitted=$false;CommitId=$CommitId;Classification='REGISTERED'}
}

function Invoke-StreetReliabilityPreflight {
    param([string]$StateBase='',[string]$Release='',[string]$SessionId='',[string]$Mode='preflight',[long]$AvailableDiskBytes=-1,[long]$AvailableMemoryBytes=-1)
    $paths=Get-StreetReliabilityPaths -StateBase $StateBase
    New-Item -ItemType Directory -Path $paths.Runtime -Force|Out-Null
    $storage=Get-StreetStorageHealth -Path $paths.Home -AvailableBytes $AvailableDiskBytes
    $memory=Get-StreetMemoryHealth -AvailableMemoryBytes $AvailableMemoryBytes
    if($storage.Classification -eq 'CRITICAL'){throw ('DISK_CRITICAL: availableBytes='+[string]$storage.AvailableBytes)}
    if($memory.Classification -eq 'CRITICAL'){throw ('MEMORY_CRITICAL: availableBytes='+[string]$memory.AvailableBytes)}
    $health=if($storage.Classification -eq 'LOW'){'DISK_LOW'}elseif($memory.Classification -eq 'LOW'){'MEMORY_LOW'}else{'ACTIVE'}
    $heartbeat=Write-StreetControllerHeartbeat -StateBase $StateBase -Release $Release -SessionId $SessionId -Mode $Mode -Phase 'preflight' -Health $health
    return [pscustomobject]@{Success=$true;Storage=$storage;Memory=$memory;Heartbeat=$heartbeat;Health=$health;Paths=$paths}
}
