if(-not (Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){
    $atomicPath=Join-Path $PSScriptRoot 'AtomicFiles.ps1'
    if(Test-Path -LiteralPath $atomicPath -PathType Leaf){. $atomicPath}
}
if(-not (Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){
    throw 'CONTROLLER_LOCK_ATOMIC_PERSISTENCE_UNAVAILABLE: AtomicFiles.ps1 is required for controller ownership metadata.'
}

if(-not (Get-Variable -Name StreetControllerHeldMutexNames -Scope Script -ErrorAction SilentlyContinue)){
    $script:StreetControllerHeldMutexNames=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
}

function Get-StreetControllerLockOwner {
    param([Parameter(Mandatory=$true)][string]$LockPath)
    if (-not (Test-Path -LiteralPath $LockPath -PathType Leaf)) { return $null }
    try {
        # Safeguard: lock metadata is bounded and schema-validated. Corruption is never interpreted as "no owner".
        $record=Read-StreetJsonBounded -Path $LockPath -MaximumBytes 65536 -Description 'controller lock metadata'
        if([int]$record.schemaVersion -ne 2){throw 'schemaVersion must be 2'}
        $ownerPid=0
        try{$ownerPid=[int]$record.pid}catch{throw 'pid is not an integer'}
        if($ownerPid -le 0){throw 'pid must be positive'}
        if([string]$record.token -notmatch '^[0-9a-fA-F]{32}$'){throw 'token is not a 32-character transaction identity'}
        $expectedMutex=Get-StreetControllerGuardName -LockPath $LockPath
        if([string]::IsNullOrWhiteSpace([string]$record.mutexName) -or [string]$record.mutexName -cne $expectedMutex){throw 'mutexName does not match the lock path identity'}
        $parsedStart=[datetime]::MinValue
        if(-not [datetime]::TryParse([string]$record.processStartUtc,[ref]$parsedStart)){throw 'processStartUtc is invalid'}
        if([string]::IsNullOrWhiteSpace([string]$record.controller)){throw 'controller is required'}
        return $record
    } catch {
        throw ('CONTROLLER_LOCK_METADATA_CORRUPT: '+$LockPath+' | '+$_.Exception.Message)
    }
}

function Get-StreetControllerGuardName {
    param([Parameter(Mandatory=$true)][string]$LockPath)
    $full=[System.IO.Path]::GetFullPath($LockPath).ToLowerInvariant()
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try {
        $utf8=New-Object System.Text.UTF8Encoding($false)
        $digest=$sha.ComputeHash($utf8.GetBytes($full))
    } finally {
        $sha.Dispose()
    }
    $base='StreetAdvisoryControllerLock_'+([System.BitConverter]::ToString($digest)).Replace('-','').Substring(0,24)
    if(Get-Command Get-StreetNamedMutexName -CommandType Function -ErrorAction SilentlyContinue){return (Get-StreetNamedMutexName -BaseName $base)}
    if($env:OS -eq 'Windows_NT'){return ('Local\'+$base)}
    return $base
}

function Get-StreetControllerMutexProbe {
    param([Parameter(Mandatory=$true)][string]$LockPath)

    $mutexName=Get-StreetControllerGuardName -LockPath $LockPath
    $mutex=New-Object System.Threading.Mutex -ArgumentList $false,$mutexName
    $acquired=$false
    $abandoned=$false
    try{
        try{
            $acquired=$mutex.WaitOne([TimeSpan]::Zero)
        }catch [System.Threading.AbandonedMutexException]{
            # WaitOne grants ownership when reporting abandonment. Treat that as
            # available-after-crash, release it below, and expose the condition
            # for diagnostics rather than reporting a phantom live owner.
            $acquired=$true
            $abandoned=$true
        }

        if($acquired){
            try{$mutex.ReleaseMutex()}catch{Write-Verbose ('Controller mutex probe release failed: '+$_.Exception.Message)}
            return [pscustomobject]@{
                Busy=$false
                Abandoned=$abandoned
                MutexName=$mutexName
            }
        }

        return [pscustomobject]@{
            Busy=$true
            Abandoned=$false
            MutexName=$mutexName
        }
    }finally{
        $mutex.Dispose()
    }
}

function Test-StreetControllerOwnerDefinitelyStale {
    param($OwnerRecord)
    if($null -eq $OwnerRecord){return $true}
    $ownerPid=0
    try{$ownerPid=[int]$OwnerRecord.pid}catch{return $false}
    if($ownerPid -le 0){return $false}

    $process=$null
    try{
        $process=Get-Process -Id $ownerPid -ErrorAction Stop
        $recorded=''
        if($null -ne $OwnerRecord.PSObject.Properties['processStartUtc']){$recorded=[string]$OwnerRecord.processStartUtc}
        if([string]::IsNullOrWhiteSpace($recorded)){return $false}
        $actual=$process.StartTime.ToUniversalTime()
        $expected=[datetime]::Parse($recorded).ToUniversalTime()
        return ([Math]::Abs(($actual-$expected).TotalSeconds) -gt 2)
    }catch{
        return $true
    }finally{
        if($null -ne $process){$process.Dispose()}
    }
}

function Write-StreetControllerLockMetadataAtomic {
    param(
        [Parameter(Mandatory=$true)][string]$LockPath,
        [Parameter(Mandatory=$true)]$Record
    )

    $parent=Split-Path -Parent $LockPath
    if(-not [string]::IsNullOrWhiteSpace($parent)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    # Controller metadata is diagnostic, but it participates in mixed-version overlap protection.
    # Use the shared durable atomic writer so a crash can never leave a delete-before-move gap.
    Write-StreetJsonAtomic -Path $LockPath -Object $Record -Depth 6 -Durable
}

function Enter-StreetControllerLock {
    param(
        [Parameter(Mandatory=$true)][string]$LockPath,
        [string]$ControllerName='Street Advisory controller',
        [string]$Mode='',
        [int]$GuardTimeoutSeconds=10
    )

    if($GuardTimeoutSeconds -lt 1){$GuardTimeoutSeconds=10}
    $parent=Split-Path -Parent $LockPath
    if(-not [string]::IsNullOrWhiteSpace($parent)){
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description ($ControllerName+' lock directory'))}
        New-Item -ItemType Directory -Path $parent -Force|Out-Null
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -Description ($ControllerName+' lock directory'))}
    }

    if(Test-Path -LiteralPath $LockPath){
        $lockItem=Get-Item -LiteralPath $LockPath -Force -ErrorAction Stop
        if($lockItem.PSIsContainer){throw ($ControllerName+' lock path is a directory: '+$LockPath)}
        if(($lockItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ($ControllerName+' lock path is a reparse point: '+$LockPath)}
    }

    $guardName=Get-StreetControllerGuardName -LockPath $LockPath
    if($script:StreetControllerHeldMutexNames.Contains($guardName)){
        throw ($ControllerName+' is already owned by this PowerShell process. Re-entrant controller acquisition is forbidden.')
    }
    $guard=New-Object System.Threading.Mutex -ArgumentList $false,$guardName
    $held=$false
    $success=$false
    $registeredLocal=$false
    try{
        try{$held=$guard.WaitOne([TimeSpan]::FromSeconds($GuardTimeoutSeconds))}
        catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){
            $existing=Get-StreetControllerLockOwner -LockPath $LockPath
            $ownerText=if($null -ne $existing){' PID='+[string]$existing.pid+'; mode='+[string]$existing.mode+'; started='+[string]$existing.startedAt}else{''}
            throw ($ControllerName+' is already owned by another live controller.'+$ownerText)
        }

        # The kernel mutex is authoritative for v24.8+. Metadata remains for status,
        # mixed-version safety, and diagnostics only. A dead owner abandons the mutex.
        # Holding the mutex proves no live v24.8+ owner, so torn/old-schema metadata (power loss, moved drive) is overwritten rather than wedging startup.
        try{$existing=Get-StreetControllerLockOwner -LockPath $LockPath}catch{$existing=$null;Write-Warning ('Ignoring unreadable controller lock metadata while holding the kernel mutex: '+$_.Exception.Message)}
        if($null -ne $existing -and -not(Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $existing)){
            throw ($ControllerName+' metadata identifies a still-live pre-existing owner. Refusing duplicate or mixed-version overlap. PID='+[string]$existing.pid)
        }

        $process=$null;$processStartUtc=''
        try{
            $process=Get-Process -Id $PID -ErrorAction Stop
            $processStartUtc=$process.StartTime.ToUniversalTime().ToString('o')
        }finally{
            if($null -ne $process){$process.Dispose()}
        }

        $diskRecord=[pscustomobject]@{
            schemaVersion=2
            pid=$PID
            controller=$ControllerName
            mode=$Mode
            startedAt=(Get-Date).ToString('o')
            processStartUtc=$processStartUtc
            token=[Guid]::NewGuid().ToString('N')
            mutexName=$guardName
        }
        Write-StreetControllerLockMetadataAtomic -LockPath $LockPath -Record $diskRecord
        [void]$script:StreetControllerHeldMutexNames.Add($guardName)
        $registeredLocal=$true

        $record=[pscustomobject]@{
            schemaVersion=2
            pid=$diskRecord.pid
            controller=$diskRecord.controller
            mode=$diskRecord.mode
            startedAt=$diskRecord.startedAt
            processStartUtc=$diskRecord.processStartUtc
            token=$diskRecord.token
            mutexName=$guardName
            Mutex=$guard
        }
        $success=$true
        return $record
    }finally{
        if(-not $success){
            if($registeredLocal){[void]$script:StreetControllerHeldMutexNames.Remove($guardName)}
            if($held){try{$guard.ReleaseMutex()}catch{Write-Verbose ('Controller lifecycle mutex release failed during unsuccessful acquisition: '+$_.Exception.Message)}}
            $guard.Dispose()
        }
    }
}

function Exit-StreetControllerLock {
    param(
        [Parameter(Mandatory=$true)][string]$LockPath,
        [Parameter(Mandatory=$true)]$LockRecord
    )

    try{
        $existing=Get-StreetControllerLockOwner -LockPath $LockPath
        if($null -ne $existing -and [int]$existing.pid -eq $PID -and [string]$existing.token -eq [string]$LockRecord.token){
            Remove-Item -LiteralPath $LockPath -Force -ErrorAction SilentlyContinue
        }
    }finally{
        if($null -ne $LockRecord.PSObject.Properties['mutexName'] -and -not[string]::IsNullOrWhiteSpace([string]$LockRecord.mutexName)){
            [void]$script:StreetControllerHeldMutexNames.Remove([string]$LockRecord.mutexName)
        }
        if($null -ne $LockRecord.PSObject.Properties['Mutex'] -and $null -ne $LockRecord.Mutex){
            try{$LockRecord.Mutex.ReleaseMutex()}finally{$LockRecord.Mutex.Dispose()}
        }
    }
}

function Get-StreetWorkflowLockPath {
    $homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $root=Join-Path $homeRoot 'runtime'
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $root -AllowMissingLeaf -Description 'global workflow-lock directory')}
    New-Item -ItemType Directory -Path $root -Force|Out-Null
    return (Join-Path $root 'workflow.lock.json')
}

function Enter-StreetWorkflowLock {
    param([string]$Mode='',[string]$ControllerName='Street Advisory workflow')
    $path=Get-StreetWorkflowLockPath
    $record=Enter-StreetControllerLock -LockPath $path -ControllerName $ControllerName -Mode $Mode
    return [pscustomobject]@{Path=$path;Record=$record}
}

function Exit-StreetWorkflowLock {
    param($WorkflowLock)
    if($null -eq $WorkflowLock){return}
    try{Exit-StreetControllerLock -LockPath ([string]$WorkflowLock.Path) -LockRecord $WorkflowLock.Record}catch{Write-Warning ('Workflow lock release failed: '+$_.Exception.Message)}
}

function Get-StreetWorkflowLockOwner {
    $path=Get-StreetWorkflowLockPath
    try{$owner=Get-StreetControllerLockOwner -LockPath $path}catch{$owner=$null}

    if($null -ne $owner -and -not (Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $owner)){
        if($null -eq $owner.PSObject.Properties['OwnershipSource']){
            $owner|Add-Member -NotePropertyName OwnershipSource -NotePropertyValue 'metadata+kernel-mutex' -Force
        }else{
            $owner.OwnershipSource='metadata+kernel-mutex'
        }
        return $owner
    }

    # Metadata can be torn, absent, or stale after a hard crash. The lifecycle
    # mutex is the synchronization authority, so a busy kernel mutex must never
    # be displayed as FREE merely because the diagnostic JSON cannot be trusted.
    $probe=Get-StreetControllerMutexProbe -LockPath $path
    if([bool]$probe.Busy){
        return [pscustomobject]@{
            pid=0
            controller='Street Advisory workflow'
            Mode='UNKNOWN-MUTEX-OWNER'
            startedAt=''
            processStartUtc=''
            token=''
            mutexName=[string]$probe.MutexName
            OwnershipSource='kernel-mutex'
        }
    }

    return $null
}
