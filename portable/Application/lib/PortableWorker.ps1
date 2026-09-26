function Write-StreetPortableWorkerJson {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)]$Object,
        [ValidateRange(2,100)][int]$Depth=8
    )
    if(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue){
        Write-StreetJsonAtomic -Path $Path -Object $Object -Depth $Depth
        return
    }
    # Bootstrap fallback for unusual callers that load PortableWorker before
    # AtomicFiles. Packaged portable workers load AtomicFiles before first use.
    [System.IO.File]::WriteAllText($Path,(($Object|ConvertTo-Json -Depth $Depth)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
}

function Write-StreetPortableWorkerProgress {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Phase,
        [string]$Detail=''
    )
    $record=[pscustomobject][ordered]@{phase=$Phase;detail=$Detail;updated=(Get-Date).ToString('o');pid=$PID}
    Write-StreetPortableWorkerJson -Path $Path -Object $record -Depth 4
}

function Get-StreetPortableWorkerProgress {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return $null}
    try{
        if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){return $null}
        return (Read-StreetJsonBounded -Path $Path -MaximumBytes 65536 -Description 'portable worker progress')
    }catch{return $null}
}

function Invoke-StreetPortableBoundedWorker {
    param(
        [Parameter(Mandatory=$true)][string]$ScriptPath,
        [string[]]$Arguments=@(),
        [Parameter(Mandatory=$true)][string]$ProgressPath,
        [Parameter(Mandatory=$true)][string]$ResultPath,
        [ValidateRange(1,3600)][int]$TimeoutSeconds,
        [Parameter(Mandatory=$true)][string]$Description,
        [string]$PortableRoot='',
        [string]$PortableInstanceId='',
        [ValidateRange(1,60)][int]$NoticeIntervalSeconds=5,
        [ValidateRange(1,60)][int]$MediaIdentityCheckIntervalSeconds=5
    )
    if(-not(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){throw ($Description+' script is missing: '+$ScriptPath)}
    Remove-Item -LiteralPath $ProgressPath -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $ResultPath -Force -ErrorAction SilentlyContinue
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'worker-launch' -Detail ('Launching '+$Description+'.')
    $nativeArgs=Get-StreetPowerShellFileArguments -ScriptPath $ScriptPath -Arguments $Arguments
    $psi=New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName=[string](Get-StreetPowerShellExecutable)
    $psi.Arguments=(@($nativeArgs|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' ')
    $psi.UseShellExecute=$false
    $psi.CreateNoWindow=$true
    $psi.RedirectStandardOutput=$false
    $psi.RedirectStandardError=$false
    $proc=New-Object System.Diagnostics.Process
    $proc.StartInfo=$psi
    if(-not $proc.Start()){$proc.Dispose();throw ($Description+' did not start.')}
    $processStartUtc=''
    try{$processStartUtc=$proc.StartTime.ToUniversalTime().ToString('o')}catch{}
    if(Get-Command Register-StreetOwnedChildWithJobObject -CommandType Function -ErrorAction SilentlyContinue){[void](Register-StreetOwnedChildWithJobObject -Process $proc)}
    $clock=[System.Diagnostics.Stopwatch]::StartNew()
    $lastNotice=-1
    $lastPhase=''
    $lastMediaIdentityCheckSeconds=-1
    try{
        while(-not [bool]$proc.HasExited -and $clock.Elapsed.TotalSeconds -lt $TimeoutSeconds){
            $elapsed=[int][Math]::Floor($clock.Elapsed.TotalSeconds)
            if(-not[string]::IsNullOrWhiteSpace($PortableRoot) -and -not[string]::IsNullOrWhiteSpace($PortableInstanceId) -and (Get-Command Assert-StreetPortableMediaIdentity -CommandType Function -ErrorAction SilentlyContinue)){
                if($lastMediaIdentityCheckSeconds -lt 0 -or ($elapsed-$lastMediaIdentityCheckSeconds) -ge $MediaIdentityCheckIntervalSeconds){
                    [void](Assert-StreetPortableMediaIdentity -PortableRoot $PortableRoot -PortableInstanceId $PortableInstanceId)
                    $lastMediaIdentityCheckSeconds=$elapsed
                }
            }
            if($elapsed -ge $NoticeIntervalSeconds -and ($lastNotice -lt 0 -or ($elapsed-$lastNotice) -ge $NoticeIntervalSeconds)){
                $progress=Get-StreetPortableWorkerProgress -Path $ProgressPath
                $phase=if($null -ne $progress){[string]$progress.phase}else{'no-progress-file'}
                $note=if($phase -eq $lastPhase){'no new worker progress; hard deadline remains active'}else{'worker phase advanced'}
                Write-Host ('Portable startup: '+$Description+' PID '+[string]$proc.Id+' | phase='+$phase+' | '+$note+' | elapsed '+$elapsed+'s / '+[string]$TimeoutSeconds+'s') -ForegroundColor DarkCyan
                $lastPhase=$phase
                $lastNotice=$elapsed
            }
            try{[void]$proc.WaitForExit(200)}catch{Start-Sleep -Milliseconds 200}
        }
        $clock.Stop()
        $timedOut=(-not [bool]$proc.HasExited)
        if($timedOut){
            try{
                if(Get-Command Stop-StreetOwnedProcessTree -CommandType Function -ErrorAction SilentlyContinue){[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $processStartUtc -GraceMilliseconds 500)}
                else{$proc.Kill()}
            }catch{try{$proc.Kill()}catch{}}
            try{[void]$proc.WaitForExit(2000)}catch{}
        }
        $exitCode=if([bool]$proc.HasExited){try{[int]$proc.ExitCode}catch{-1}}else{-1}
        $result=$null
        if(Test-Path -LiteralPath $ResultPath -PathType Leaf){
            try{
                if(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue){$result=Read-StreetJsonBounded -Path $ResultPath -MaximumBytes 1048576 -Description 'portable worker result'}
                else{throw 'PORTABLE_WORKER_RESULT_BOUNDED_READER_UNAVAILABLE'}
            }catch{$result=$null}
        }
        $progress=Get-StreetPortableWorkerProgress -Path $ProgressPath
        return [pscustomobject][ordered]@{
            TimedOut=$timedOut
            ExitCode=$exitCode
            Result=$result
            LastProgress=$progress
            ElapsedSeconds=[Math]::Round($clock.Elapsed.TotalSeconds,3)
        }
    }finally{
        if($clock.IsRunning){$clock.Stop()}
        try{
            if(-not [bool]$proc.HasExited){
                if(Get-Command Stop-StreetOwnedProcessTree -CommandType Function -ErrorAction SilentlyContinue){[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $processStartUtc -GraceMilliseconds 500)}
                else{$proc.Kill()}
            }
        }catch{try{$proc.Kill()}catch{}}
        $proc.Dispose()
    }
}
