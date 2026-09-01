function Get-StreetControllerLockOwner {
    param([Parameter(Mandatory=$true)][string]$LockPath)
    if (-not (Test-Path -LiteralPath $LockPath -PathType Leaf)) { return $null }
    try {
        return ([System.IO.File]::ReadAllText($LockPath,[System.Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        return $null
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
    return ('Local\StreetAdvisoryControllerLock_'+([System.BitConverter]::ToString($digest)).Replace('-','').Substring(0,24))
}

function Test-StreetControllerOwnerDefinitelyStale {
    param($OwnerRecord)
    if($null -eq $OwnerRecord){return $true}
    $ownerPid=0
    try{$ownerPid=[int]$OwnerRecord.pid}catch{}
    if($ownerPid -le 0){return $false}
    $process=Get-Process -Id $ownerPid -ErrorAction SilentlyContinue
    if($null -eq $process){return $true}
    $recorded=''
    if($null -ne $OwnerRecord.PSObject.Properties['processStartUtc']){$recorded=[string]$OwnerRecord.processStartUtc}
    if([string]::IsNullOrWhiteSpace($recorded)){return $false}
    try{
        $actual=$process.StartTime.ToUniversalTime()
        $expected=[datetime]::Parse($recorded).ToUniversalTime()
        return ([Math]::Abs(($actual-$expected).TotalSeconds) -gt 2)
    }catch{
        return $false
    }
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
    $guard=New-Object System.Threading.Mutex -ArgumentList $false,$guardName
    $held=$false
    try{
        try{$held=$guard.WaitOne([TimeSpan]::FromSeconds($GuardTimeoutSeconds))}
        catch [System.Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw ($ControllerName+' timed out waiting for its local lock-acquisition guard.')}

        $processStartUtc=''
        try{$processStartUtc=(Get-Process -Id $PID -ErrorAction Stop).StartTime.ToUniversalTime().ToString('o')}catch{}
        $record=[pscustomobject]@{
            schemaVersion=1
            pid=$PID
            controller=$ControllerName
            mode=$Mode
            startedAt=(Get-Date).ToString('o')
            processStartUtc=$processStartUtc
            token=[Guid]::NewGuid().ToString('N')
        }
        $json=($record|ConvertTo-Json -Depth 5)+[Environment]::NewLine
        $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($json)

        for($attempt=1;$attempt -le 2;$attempt++){
            try{
                $stream=[System.IO.File]::Open($LockPath,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::None)
                try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush()}finally{$stream.Dispose()}
                $verify=Get-StreetControllerLockOwner -LockPath $LockPath
                if($null -eq $verify -or [int]$verify.pid -ne $PID -or [string]$verify.token -ne [string]$record.token){
                    throw ($ControllerName+' could not verify its lock after creation.')
                }
                return $record
            }catch{
                if(-not(Test-Path -LiteralPath $LockPath -PathType Leaf)){
                    if($attempt -lt 2){continue}
                    throw ($ControllerName+' could not acquire its lock atomically. '+$_.Exception.Message)
                }
                $existing=$null
                try{$existing=[System.IO.File]::ReadAllText($LockPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}
                catch{
                    throw ($ControllerName+' lock exists but is unreadable or still being initialized. It was left untouched for safety: '+$LockPath+'. If no matching Street Advisory controller is running, inspect/remove it manually. '+$_.Exception.Message)
                }
                $ownerPid=0
                try{$ownerPid=[int]$existing.pid}catch{}
                if($ownerPid -le 0){throw ($ControllerName+' lock has no valid owner PID and was left untouched for safety: '+$LockPath)}
                if(-not(Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $existing)){
                    throw ($ControllerName+' is already running. PID='+[string]$ownerPid+'; mode='+[string]$existing.mode+'; started='+[string]$existing.startedAt)
                }
                Remove-Item -LiteralPath $LockPath -Force -ErrorAction Stop
                if($attempt -ge 2){throw ($ControllerName+' removed a stale lock but could not acquire a new lock.')}
            }
        }
        throw ($ControllerName+' could not acquire its controller lock.')
    }finally{
        if($held){try{$guard.ReleaseMutex()}catch{}}
        $guard.Dispose()
    }
}

function Exit-StreetControllerLock {
    param(
        [Parameter(Mandatory=$true)][string]$LockPath,
        [Parameter(Mandatory=$true)]$LockRecord
    )
    $existing=Get-StreetControllerLockOwner -LockPath $LockPath
    if($null -ne $existing -and [int]$existing.pid -eq $PID -and [string]$existing.token -eq [string]$LockRecord.token){
        Remove-Item -LiteralPath $LockPath -Force -ErrorAction SilentlyContinue
    }
}

function Get-StreetWorkflowLockPath {
    $base=if([string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[System.IO.Path]::GetTempPath()}else{[string]$env:LOCALAPPDATA}
    $root=Join-Path ([System.IO.Path]::GetFullPath($base)) 'StreetAdvisoryAI\runtime'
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
    try{Exit-StreetControllerLock -LockPath ([string]$WorkflowLock.Path) -LockRecord $WorkflowLock.Record}catch{}
}

function Get-StreetWorkflowLockOwner {
    $path=Get-StreetWorkflowLockPath
    $owner=Get-StreetControllerLockOwner -LockPath $path
    if($null -eq $owner){
        if(Test-Path -LiteralPath $path -PathType Leaf){throw ('Workflow lock exists but is unreadable/corrupt and was left untouched: '+$path)}
        return $null
    }
    # Status reads must never mutate the lock. Enter-StreetControllerLock owns
    # stale-lock replacement while holding the named acquisition mutex. Deleting
    # a stale-looking file here could race with a fresh owner replacing it.
    if(Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $owner){return $null}
    return $owner
}
