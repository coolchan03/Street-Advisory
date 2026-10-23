function Get-StreetHostPlatform {
    $edition=if($PSVersionTable.ContainsKey('PSEdition')){[string]$PSVersionTable.PSEdition}else{'Desktop'}
    if($edition -eq 'Desktop'){return 'windows'}
    $v=Get-Variable IsWindows -ErrorAction SilentlyContinue;if($null -ne $v -and [bool]$v.Value){return 'windows'}
    $v=Get-Variable IsLinux -ErrorAction SilentlyContinue;if($null -ne $v -and [bool]$v.Value){return 'linux'}
    $v=Get-Variable IsMacOS -ErrorAction SilentlyContinue;if($null -ne $v -and [bool]$v.Value){return 'macos'}
    if([System.IO.Path]::DirectorySeparatorChar -eq '\'){return 'windows'}
    return 'linux'
}

function Test-StreetHostWindows { return ((Get-StreetHostPlatform) -eq 'windows') }

function Test-StreetNativeProcessNameRunning {
    param([Parameter(Mandatory=$true)][string]$ProcessName)
    $processes=$null
    try{
        # Use the .NET native process snapshot rather than Get-Process/CIM/WMI.
        # This startup safety probe only needs a name-presence answer and must not
        # touch process paths, performance counters, or Windows management services.
        $processes=[System.Diagnostics.Process]::GetProcessesByName($ProcessName)
        return (@($processes).Count -gt 0)
    }finally{
        foreach($process in @($processes)){try{$process.Dispose()}catch{}}
    }
}

function Get-StreetProcessIdentitySnapshot {
    param([Parameter(Mandatory=$true)][int]$ProcessId)
    if(Test-StreetHostWindows){
        if($null -eq ('StreetAdvisory.NativeProcessIdentity' -as [type])){
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace StreetAdvisory {
  public static class NativeProcessIdentity {
    const UInt32 PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
    [StructLayout(LayoutKind.Sequential)] struct FILETIME { public UInt32 Low; public UInt32 High; }
    [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr OpenProcess(UInt32 desiredAccess, bool inheritHandle, Int32 processId);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool GetProcessTimes(IntPtr process, out FILETIME creation, out FILETIME exit, out FILETIME kernel, out FILETIME user);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool CloseHandle(IntPtr handle);
    public static bool TryGetStartTicks(Int32 processId, out Int64 startTicks) {
      startTicks = 0;
      IntPtr process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, processId);
      if(process == IntPtr.Zero) return false;
      try {
        FILETIME creation, exit, kernel, user;
        if(!GetProcessTimes(process, out creation, out exit, out kernel, out user)) return false;
        Int64 exitTime = ((Int64)exit.High << 32) | exit.Low;
        if(exitTime != 0) return false;
        Int64 fileTime = ((Int64)creation.High << 32) | creation.Low;
        startTicks = DateTime.FromFileTimeUtc(fileTime).Ticks;
        return startTicks > 0;
      } finally { CloseHandle(process); }
    }
  }
}
"@
        }
        try{
            [int64]$startTicks=0
            if([StreetAdvisory.NativeProcessIdentity]::TryGetStartTicks($ProcessId,[ref]$startTicks)){
                $startUtc=(New-Object DateTime($startTicks,[DateTimeKind]::Utc)).ToString('o')
                return [pscustomobject]@{Alive=$true;ProcessId=$ProcessId;StartTicks=$startTicks;StartUtc=$startUtc}
            }
        }catch{}
        return [pscustomobject]@{Alive=$false;ProcessId=$ProcessId;StartTicks=0L;StartUtc=''}
    }
    $fallback=Get-StreetProcessScalarSnapshot -ProcessId $ProcessId
    $ticks=0L
    if([bool]$fallback.Alive){try{$ticks=[DateTime]::Parse([string]$fallback.StartUtc).ToUniversalTime().Ticks}catch{$ticks=0L}}
    return [pscustomobject]@{Alive=[bool]$fallback.Alive;ProcessId=$ProcessId;StartTicks=[int64]$ticks;StartUtc=[string]$fallback.StartUtc}
}

function Write-StreetConsoleBestEffort {
    param(
        [Parameter(Mandatory=$true)][AllowEmptyString()][string]$Text,
        [string]$ForegroundColor=''
    )
    # Console rendering is operator convenience, never durable workflow state.
    # Windows can invalidate a shared console/output pipe after a child process
    # teardown failure (Win32 0xE9). Never allow that display-only condition to
    # abort Street/Louis/Caine work or suppress the already-written operator log.
    try{
        if([string]::IsNullOrWhiteSpace($ForegroundColor)){Write-Host $Text}
        else{Write-Host $Text -ForegroundColor $ForegroundColor}
        return $true
    }catch{
        return $false
    }
}

function Get-StreetNamedMutexName {
    param([Parameter(Mandatory=$true)][string]$BaseName)
    $safe=([string]$BaseName -replace '[^A-Za-z0-9_.-]','_')
    if(Test-StreetHostWindows){return ('Local\'+$safe)}
    return $safe
}

function Get-StreetProcessScalarSnapshot {
    param([Parameter(Mandatory=$true)][int]$ProcessId)
    $process=$null
    try{
        $process=Get-Process -Id $ProcessId -ErrorAction Stop
        $path='';$cpu=0.0;$handleCount=-1;$privateBytes=-1L;$workingSet=-1L;$threadCount=-1
        try{$path=[string]$process.Path}catch{}
        try{$cpu=[double]$process.CPU}catch{}
        try{$privateBytes=[long]$process.PrivateMemorySize64}catch{}
        try{$workingSet=[long]$process.WorkingSet64}catch{}
        try{$threadCount=[int]$process.Threads.Count}catch{}
        if(Test-StreetHostWindows){try{$handleCount=[int]$process.HandleCount}catch{}}
        return [pscustomobject]@{Alive=$true;ProcessId=$ProcessId;Name=[string]$process.ProcessName;StartUtc=$process.StartTime.ToUniversalTime().ToString('o');Path=$path;CpuSeconds=$cpu;HandleCount=$handleCount;PrivateMemoryBytes=$privateBytes;WorkingSetBytes=$workingSet;ThreadCount=$threadCount}
    }catch{
        return [pscustomobject]@{Alive=$false;ProcessId=$ProcessId;Name='';StartUtc='';Path='';CpuSeconds=0.0;HandleCount=-1;PrivateMemoryBytes=-1L;WorkingSetBytes=-1L;ThreadCount=-1}
    }finally{if($null -ne $process){$process.Dispose()}}
}

function Initialize-StreetOwnedChildJobObject {
    if(-not(Test-StreetHostWindows)){return [IntPtr]::Zero}
    if($null -ne $script:StreetOwnedChildJobHandle -and $script:StreetOwnedChildJobHandle -ne [IntPtr]::Zero){return $script:StreetOwnedChildJobHandle}
    if($null -eq ('StreetAdvisory.NativeJob' -as [type])){
        Add-Type -TypeDefinition @"
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace StreetAdvisory {
  public static class NativeJob {
    public const UInt32 JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x00002000;
    [StructLayout(LayoutKind.Sequential)] public struct IO_COUNTERS { public UInt64 ReadOperationCount, WriteOperationCount, OtherOperationCount, ReadTransferCount, WriteTransferCount, OtherTransferCount; }
    [StructLayout(LayoutKind.Sequential)] public struct JOBOBJECT_BASIC_LIMIT_INFORMATION { public Int64 PerProcessUserTimeLimit, PerJobUserTimeLimit; public UInt32 LimitFlags; public UIntPtr MinimumWorkingSetSize, MaximumWorkingSetSize; public UInt32 ActiveProcessLimit; public UIntPtr Affinity; public UInt32 PriorityClass, SchedulingClass; }
    [StructLayout(LayoutKind.Sequential)] public struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION { public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation; public IO_COUNTERS IoInfo; public UIntPtr ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed; }
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr CreateJobObject(IntPtr lpJobAttributes, string lpName);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool SetInformationJobObject(IntPtr hJob, int infoType, IntPtr lpJobObjectInfo, UInt32 cbJobObjectInfoLength);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr OpenProcess(UInt32 access, bool inheritHandle, Int32 processId);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool TerminateProcess(IntPtr process, UInt32 exitCode);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool CloseHandle(IntPtr handle);
    public const UInt32 PROCESS_TERMINATE = 0x0001;
    public static IntPtr CreateKillOnCloseJob() {
      IntPtr job=CreateJobObject(IntPtr.Zero, null); if(job==IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
      JOBOBJECT_EXTENDED_LIMIT_INFORMATION info=new JOBOBJECT_EXTENDED_LIMIT_INFORMATION(); info.BasicLimitInformation.LimitFlags=JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
      int length=Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION)); IntPtr ptr=Marshal.AllocHGlobal(length);
      try { Marshal.StructureToPtr(info,ptr,false); if(!SetInformationJobObject(job,9,ptr,(UInt32)length)) throw new Win32Exception(Marshal.GetLastWin32Error()); }
      finally { Marshal.FreeHGlobal(ptr); }
      return job;
    }
    public static void Assign(IntPtr job, IntPtr process) { if(!AssignProcessToJobObject(job,process)) throw new Win32Exception(Marshal.GetLastWin32Error()); }
    public static int TerminateProcessById(Int32 processId, UInt32 exitCode) {
      IntPtr process=OpenProcess(PROCESS_TERMINATE,false,processId); if(process==IntPtr.Zero) return Marshal.GetLastWin32Error();
      try { if(!TerminateProcess(process,exitCode)) return Marshal.GetLastWin32Error(); return 0; } finally { CloseHandle(process); }
    }
    public static void CloseKillOnCloseJob(IntPtr job) { if(job!=IntPtr.Zero && !CloseHandle(job)) throw new Win32Exception(Marshal.GetLastWin32Error()); }
  }
}
"@
    }
    try{$script:StreetOwnedChildJobHandle=[StreetAdvisory.NativeJob]::CreateKillOnCloseJob()}catch{Write-Verbose ('Street owned-child Job Object unavailable; explicit cleanup remains active. '+$_.Exception.Message);$script:StreetOwnedChildJobHandle=[IntPtr]::Zero}
    return $script:StreetOwnedChildJobHandle
}

function Register-StreetOwnedChildWithJobObject {
    param([Parameter(Mandatory=$true)][System.Diagnostics.Process]$Process)
    if(-not(Test-StreetHostWindows)){return $false}
    $job=Initialize-StreetOwnedChildJobObject
    if($job -eq [IntPtr]::Zero){return $false}
    try{[StreetAdvisory.NativeJob]::Assign($job,$Process.Handle);return $true}catch{Write-Verbose ('Street owned child could not be assigned to kill-on-parent-close Job Object; explicit cleanup remains active. '+$_.Exception.Message);return $false}
}


function New-StreetDedicatedKillJob {
    if(-not(Test-StreetHostWindows)){return [IntPtr]::Zero}
    [void](Initialize-StreetOwnedChildJobObject)
    try{return [StreetAdvisory.NativeJob]::CreateKillOnCloseJob()}catch{Write-Verbose ('Dedicated Street kill-on-close Job Object unavailable: '+$_.Exception.Message);return [IntPtr]::Zero}
}

function Add-StreetProcessToDedicatedKillJob {
    param(
        [Parameter(Mandatory=$true)][IntPtr]$JobHandle,
        [Parameter(Mandatory=$true)][System.Diagnostics.Process]$Process
    )
    if(-not(Test-StreetHostWindows) -or $JobHandle -eq [IntPtr]::Zero){return $false}
    try{[StreetAdvisory.NativeJob]::Assign($JobHandle,$Process.Handle);return $true}catch{Write-Verbose ('Street process could not be assigned to its dedicated kill-on-close Job Object: '+$_.Exception.Message);return $false}
}

function Close-StreetDedicatedKillJob {
    param([Parameter(Mandatory=$true)][IntPtr]$JobHandle)
    if(-not(Test-StreetHostWindows) -or $JobHandle -eq [IntPtr]::Zero){return $true}
    try{[StreetAdvisory.NativeJob]::CloseKillOnCloseJob($JobHandle);return $true}catch{Write-Verbose ('Dedicated Street kill-on-close Job Object close failed: '+$_.Exception.Message);return $false}
}

function Reset-StreetOwnedChildJobObject {
    if(-not(Test-StreetHostWindows)){return [pscustomobject]@{Success=$false;Recycled=$false;Detail='Street owned-child Job Object recycle is Windows-only.'}}
    $old=[IntPtr]::Zero
    try{if($null -ne $script:StreetOwnedChildJobHandle){$old=$script:StreetOwnedChildJobHandle}}catch{}
    if($old -eq [IntPtr]::Zero){$newHandle=Initialize-StreetOwnedChildJobObject;return [pscustomobject]@{Success=($newHandle -ne [IntPtr]::Zero);Recycled=$false;Detail='No prior Street owned-child Job Object handle existed; initialized a fresh handle.'}}
    try{
        $script:StreetOwnedChildJobHandle=[IntPtr]::Zero
        [StreetAdvisory.NativeJob]::CloseKillOnCloseJob($old)
        Start-Sleep -Milliseconds 200
        $newHandle=Initialize-StreetOwnedChildJobObject
        if($newHandle -eq [IntPtr]::Zero){return [pscustomobject]@{Success=$false;Recycled=$true;Detail='Old kill-on-close Job Object was closed, but a fresh replacement could not be initialized.'}}
        return [pscustomobject]@{Success=$true;Recycled=$true;Detail='Closed and recreated the Street owned-child kill-on-close Job Object.'}
    }catch{
        if($script:StreetOwnedChildJobHandle -eq [IntPtr]::Zero){$script:StreetOwnedChildJobHandle=$old}
        return [pscustomobject]@{Success=$false;Recycled=$false;Detail=('Street owned-child Job Object recycle failed: '+$_.Exception.Message)}
    }
}

function Get-StreetPowerShellExecutable {
    # F22 portable hardening: resolving the current PowerShell executable must
    # never depend on process enumeration. $PSHOME is authoritative for the
    # currently running host and avoids the Get-Process family entirely.
    if(Test-StreetHostWindows){
        foreach($leaf in @('powershell.exe','pwsh.exe')){
            $candidate=Join-Path $PSHOME $leaf
            if(Test-Path -LiteralPath $candidate -PathType Leaf){return [System.IO.Path]::GetFullPath($candidate)}
        }
        $legacy=Get-Command powershell.exe -CommandType Application -ErrorAction SilentlyContinue
        if($null -ne $legacy){return [string]$legacy.Source}
        $core=Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue
        if($null -ne $core){return [string]$core.Source}
    }else{
        $candidate=Join-Path $PSHOME 'pwsh'
        if(Test-Path -LiteralPath $candidate -PathType Leaf){return [System.IO.Path]::GetFullPath($candidate)}
        $core=Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue
        if($null -ne $core){return [string]$core.Source}
    }
    throw 'No supported PowerShell host was found. Windows requires powershell.exe or pwsh; Linux/Raspberry Pi requires PowerShell 7 (pwsh).'
}

function Get-StreetPowerShellFileArguments {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $processArgs=New-Object 'System.Collections.Generic.List[string]'
    $processArgs.Add('-NoLogo');$processArgs.Add('-NoProfile')
    if(Test-StreetHostWindows){$processArgs.Add('-ExecutionPolicy');$processArgs.Add('Bypass')}
    $processArgs.Add('-File');$processArgs.Add([System.IO.Path]::GetFullPath($ScriptPath))
    foreach($arg in @($Arguments)){$processArgs.Add([string]$arg)}
    return @($processArgs | ForEach-Object { $_ })
}

function Invoke-StreetPowerShellFile {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@(),[switch]$Capture,[switch]$SuperviseControls)
    $exe=Get-StreetPowerShellExecutable
    $processArgs=Get-StreetPowerShellFileArguments -ScriptPath $ScriptPath -Arguments $Arguments
    # Do not inherit a previous command's success when the new child never starts.
    $global:LASTEXITCODE=$null
    if($Capture){
        $output=& $exe @processArgs 2>&1 | Out-String
        if($null -eq $LASTEXITCODE){throw ('EXIT_CODE_UNAVAILABLE: PowerShell child did not report a numeric exit code: '+$ScriptPath)}
        $exitCode=[int]$LASTEXITCODE
        return [pscustomobject]@{ExitCode=$exitCode;Success=($exitCode -eq 0);Output=$output;Executable=$exe}
    }

    # A normal dashboard window needs the child to inherit the real console.
    # Routing stdout through the PowerShell object pipeline makes
    # [Console]::IsOutputRedirected true inside the child, which intentionally
    # selects the line-oriented telemetry fallback and turns the live status
    # display into a scrolling log. Launching an attached Diagnostics.Process
    # preserves one redraw-in-place screen and still keeps a separate process
    # safety boundary.
    $interactiveConsole=$false
    try{
        $interactiveConsole=(-not [Console]::IsOutputRedirected -and -not [Console]::IsInputRedirected)
        if($interactiveConsole){$null=[Console]::WindowWidth}
    }catch{$interactiveConsole=$false}

    if($interactiveConsole){
        $argumentBuilder=New-Object 'System.Collections.Generic.List[string]'
        foreach($arg in @($processArgs)){$argumentBuilder.Add((ConvertTo-StreetNativeArgument -Argument ([string]$arg)))}
        $psi=New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName=[string]$exe
        $psi.Arguments=($argumentBuilder.ToArray() -join ' ')
        $psi.UseShellExecute=$false
        $psi.CreateNoWindow=$false
        $psi.RedirectStandardInput=$false
        $psi.RedirectStandardOutput=$false
        $psi.RedirectStandardError=$false
        $child=New-Object System.Diagnostics.Process
        $child.StartInfo=$psi
        try{
            if(-not $child.Start()){throw ('PowerShell child did not start: '+$ScriptPath)}
            $childStartUtc='';try{$childStartUtc=$child.StartTime.ToUniversalTime().ToString('o')}catch{}
            $controlAction='';$controlDeadline=$null;$pauseRequested=$false
            while(-not [bool]$child.HasExited){
                if($SuperviseControls -and [string]::IsNullOrWhiteSpace($controlAction) -and (Get-Command Read-StreetConsoleControlHotkey -CommandType Function -ErrorAction SilentlyContinue)){
                    $action=Read-StreetConsoleControlHotkey
                    if($action -in @('PAUSE','RESTART','DASHBOARD','QUIT')){
                        $controlAction=$action;$pauseRequested=($action -eq 'PAUSE')
                        $stopAction=if($action -eq 'PAUSE'){'PAUSE'}else{$action}
                        if(Get-Command Request-StreetAdvisorySafeStop -CommandType Function -ErrorAction SilentlyContinue){[void](Request-StreetAdvisorySafeStop -GraceSeconds 10 -Action $stopAction)}
                        elseif(Get-Command Write-StreetGlobalStopRequest -CommandType Function -ErrorAction SilentlyContinue){[void](Write-StreetGlobalStopRequest -Reason ('Supervising parent '+$action.ToLowerInvariant()+' request') -Action $stopAction)}
                        if(Get-Command Request-StreetActiveTurnStop -CommandType Function -ErrorAction SilentlyContinue){try{[void](Request-StreetActiveTurnStop -GraceSeconds 10 -Action $stopAction)}catch{}}
                        $controlDeadline=(Get-Date).AddSeconds(10)
                        try{Write-Host ('[CONTROL] '+$action+' requested; waiting up to 10 seconds for a safe child shutdown.') -ForegroundColor Yellow}catch{}
                    }
                }
                if($null -ne $controlDeadline -and (Get-Date) -ge $controlDeadline -and -not [bool]$child.HasExited){
                    if(Get-Command Stop-StreetOwnedProcessTree -CommandType Function -ErrorAction SilentlyContinue){try{[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$child.Id) -ProcessStartUtc $childStartUtc)}catch{}}
                    $controlDeadline=$null
                }
                try{[void]$child.WaitForExit(125)}catch{Start-Sleep -Milliseconds 125}
                try{$child.Refresh()}catch{}
            }
            $child.WaitForExit()
            $exitCode=[int]$child.ExitCode
            if(-not[string]::IsNullOrWhiteSpace($controlAction)){
                if($pauseRequested){
                    try{
                        Write-Host ''
                        Write-Host 'PAUSED BY OPERATOR - pending work is preserved.' -ForegroundColor Yellow
                        Write-Host '[P] Resume/restart this workflow   [Z] Dashboard   [Q] Quit' -ForegroundColor Cyan
                        while($true){
                            $resume=Read-StreetConsoleControlHotkey
                            if($resume -eq 'PAUSE'){$controlAction='RESTART';break}
                            if($resume -in @('DASHBOARD','QUIT')){$controlAction=$resume;break}
                            Start-Sleep -Milliseconds 100
                        }
                    }catch{$controlAction='DASHBOARD'}
                }
                if($controlAction -eq 'RESTART'){
                    # Restart only this supervised child with the same arguments; durable state decides the exact resume point.
                    $child.Dispose()
                    return (Invoke-StreetPowerShellFile -ScriptPath $ScriptPath -Arguments $Arguments -SuperviseControls)
                }
                $global:LASTEXITCODE=130
                return 130
            }
            $global:LASTEXITCODE=$exitCode
            return $exitCode
        }finally{
            if($null -ne $child){try{$child.Dispose()}catch{}}
        }
    }

    # Redirected/noninteractive callers retain R6's durable best-effort
    # forwarding path so a broken output pipe remains presentation-only and
    # cannot manufacture a workflow failure.
    & $exe @processArgs 2>&1 | ForEach-Object{[void](Write-StreetConsoleBestEffort -Text ([string]$_))}
    if($null -eq $LASTEXITCODE){throw ('EXIT_CODE_UNAVAILABLE: PowerShell child did not report a numeric exit code: '+$ScriptPath)}
    return [int]$LASTEXITCODE
}

function ConvertTo-StreetNativeArgument {
    param([AllowEmptyString()][string]$Argument='')
    # Start-Process joins ArgumentList with spaces. Quote each argv element using
    # the native Windows/.NET command-line backslash/quote rules.
    $builder=New-Object System.Text.StringBuilder
    [void]$builder.Append('"');$slashes=0
    foreach($character in $Argument.ToCharArray()){
        if($character -eq [char]92){$slashes++;continue}
        if($character -eq [char]34){[void]$builder.Append(('\' * (2*$slashes+1)))}
        elseif($slashes -gt 0){[void]$builder.Append(('\' * $slashes))}
        [void]$builder.Append($character);$slashes=0
    }
    if($slashes -gt 0){[void]$builder.Append(('\' * (2*$slashes)))}
    [void]$builder.Append('"')
    return $builder.ToString()
}

function Start-StreetHostProcess {
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [string[]]$ArgumentList=@(),
        [string]$WorkingDirectory='',
        [switch]$Hidden,
        [switch]$Wait,
        [switch]$ContainToParent,
        [hashtable]$EnvironmentOverrides=@{},
        [string[]]$EnvironmentRemovals=@()
    )
    $argumentText=if($ArgumentList.Count -gt 0){(@($ArgumentList | ForEach-Object { ConvertTo-StreetNativeArgument -Argument ([string]$_) }) -join ' ')}else{''}
    $hasEnvironmentChanges=($EnvironmentOverrides.Count -gt 0 -or $EnvironmentRemovals.Count -gt 0)
    if($hasEnvironmentChanges){
        # PowerShell 5.1 Start-Process has no -Environment parameter. Use
        # ProcessStartInfo so environment isolation belongs only to the child;
        # never mutate Street's parent process environment as a launch shim.
        $startInfo=New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName=$FilePath;$startInfo.UseShellExecute=$false
        if(-not[string]::IsNullOrWhiteSpace($argumentText)){$startInfo.Arguments=$argumentText}
        if(-not[string]::IsNullOrWhiteSpace($WorkingDirectory)){$startInfo.WorkingDirectory=$WorkingDirectory}
        if($Hidden){$startInfo.CreateNoWindow=$true;if(Test-StreetHostWindows){$startInfo.WindowStyle=[System.Diagnostics.ProcessWindowStyle]::Hidden}}
        foreach($name in @($EnvironmentRemovals)){
            if([string]::IsNullOrWhiteSpace([string]$name)){continue}
            [void]$startInfo.EnvironmentVariables.Remove([string]$name)
        }
        foreach($name in @($EnvironmentOverrides.Keys)){
            if([string]::IsNullOrWhiteSpace([string]$name)){continue}
            $value=$EnvironmentOverrides[$name]
            if($null -eq $value){[void]$startInfo.EnvironmentVariables.Remove([string]$name)}
            else{$startInfo.EnvironmentVariables[[string]$name]=[string]$value}
        }
        $proc=New-Object System.Diagnostics.Process;$proc.StartInfo=$startInfo
        if(-not $proc.Start()){$proc.Dispose();throw ('PROCESS_START_FAILED: '+$FilePath)}
    }else{
        $params=@{FilePath=$FilePath;PassThru=$true;ErrorAction='Stop'}
        if(-not[string]::IsNullOrWhiteSpace($argumentText)){$params.ArgumentList=$argumentText}
        if(-not[string]::IsNullOrWhiteSpace($WorkingDirectory)){$params.WorkingDirectory=$WorkingDirectory}
        if(Test-StreetHostWindows){if($Hidden){$params.WindowStyle='Hidden'}}
        $proc=Start-Process @params
    }
    if($ContainToParent){[void](Register-StreetOwnedChildWithJobObject -Process $proc)}
    if($Wait){$proc.WaitForExit()}
    return $proc
}

function Start-StreetPowerShellFile {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@(),[string]$WorkingDirectory='',[switch]$Hidden,[switch]$Wait,[switch]$NoParentContainment)
    $exe=Get-StreetPowerShellExecutable;$processArgs=Get-StreetPowerShellFileArguments -ScriptPath $ScriptPath -Arguments $Arguments
    return (Start-StreetHostProcess -FilePath $exe -ArgumentList $processArgs -WorkingDirectory $WorkingDirectory -Hidden:$Hidden -Wait:$Wait -ContainToParent:(-not [bool]$NoParentContainment))
}

function Start-StreetDetachedProcess {
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [string[]]$ArgumentList=@(),
        [string]$WorkingDirectory='',
        [switch]$Hidden
    )
    $process=$null
    try{
        $process=Start-StreetHostProcess -FilePath $FilePath -ArgumentList $ArgumentList -WorkingDirectory $WorkingDirectory -Hidden:$Hidden
        $startUtc=''
        try{$startUtc=$process.StartTime.ToUniversalTime().ToString('o')}catch{}
        return [pscustomobject]@{Pid=[int]$process.Id;ProcessStartUtc=$startUtc;FilePath=$FilePath}
    }finally{
        if($null -ne $process){$process.Dispose()}
    }
}

function Start-StreetDetachedPowerShellFile {
    param(
        [Parameter(Mandatory=$true)][string]$ScriptPath,
        [string[]]$Arguments=@(),
        [string]$WorkingDirectory='',
        [switch]$Hidden
    )
    $exe=Get-StreetPowerShellExecutable
    $processArgs=Get-StreetPowerShellFileArguments -ScriptPath $ScriptPath -Arguments $Arguments
    return (Start-StreetDetachedProcess -FilePath $exe -ArgumentList $processArgs -WorkingDirectory $WorkingDirectory -Hidden:$Hidden)
}

function Get-StreetProcessIdentity {
    param([Parameter(Mandatory=$true)][int]$ProcessId,[string]$ExpectedStartUtc='')
    $process=$null
    try{
        $process=Get-Process -Id $ProcessId -ErrorAction Stop
        $startUtc=$process.StartTime.ToUniversalTime()
        $identityMatches=$true
        if(-not[string]::IsNullOrWhiteSpace($ExpectedStartUtc)){
            $expected=[datetime]::Parse($ExpectedStartUtc).ToUniversalTime()
            $identityMatches=([Math]::Abs(($startUtc-$expected).TotalSeconds) -le 2)
        }
        return [pscustomobject]@{Alive=$true;ProcessId=$ProcessId;StartUtc=$startUtc.ToString('o');MatchesExpected=$identityMatches}
    }catch{
        return [pscustomobject]@{Alive=$false;ProcessId=$ProcessId;StartUtc='';MatchesExpected=$false}
    }finally{
        if($null -ne $process){$process.Dispose()}
    }
}

function Get-StreetProcessSnapshot {
    $table=@{}
    if(Test-StreetHostWindows){
        try{
            foreach($row in @(Get-CimInstance Win32_Process -OperationTimeoutSec 5 -ErrorAction Stop)){
                $pidValue=0
                try{$pidValue=[int]$row.ProcessId}catch{}
                if($pidValue -gt 0){$table[$pidValue]=$row}
            }
        }catch{}
        return $table
    }

    $psCommand=Get-Command ps -CommandType Application -ErrorAction SilentlyContinue
    if($null -eq $psCommand){return $table}
    $rows=@()
    try{$rows=@(& $psCommand.Source '-eo' 'pid=,ppid=,comm=,args=' 2>$null)}catch{return $table}
    foreach($line in $rows){
        $match=[regex]::Match([string]$line,'^\s*(?<pid>\d+)\s+(?<ppid>\d+)\s+(?<name>\S+)\s*(?<args>.*)$')
        if(-not $match.Success){continue}
        $pidValue=[int]$match.Groups['pid'].Value
        $ppidValue=[int]$match.Groups['ppid'].Value
        $start=$null;$path='';$cpu=0.0;$process=$null
        try{
            $process=Get-Process -Id $pidValue -ErrorAction Stop
            $start=$process.StartTime.ToUniversalTime()
            try{$path=[string]$process.Path}catch{Write-Verbose ('Process path unavailable for PID '+$pidValue+': '+$_.Exception.Message)}
            try{$cpu=[double]$process.CPU}catch{Write-Verbose ('Process CPU unavailable for PID '+$pidValue+': '+$_.Exception.Message)}
        }catch{Write-Verbose ('Process metadata unavailable for PID '+$pidValue+': '+$_.Exception.Message)}
        finally{if($null -ne $process){$process.Dispose()}}
        $table[$pidValue]=[pscustomobject]@{
            ProcessId=$pidValue
            ParentProcessId=$ppidValue
            Name=[string]$match.Groups['name'].Value
            ExecutablePath=$path
            CommandLine=[string]$match.Groups['args'].Value
            CreationDate=$start
            ProcessStartUtc=$(if($null -ne $start){$start.ToString('o')}else{''})
            CpuSeconds=$cpu
        }
    }
    return $table
}

function Get-StreetProcessDescendants {
    param([Parameter(Mandatory=$true)][int]$RootProcessId,$ProcessTable=$null)
    if($RootProcessId -le 0){return @()}
    if($null -eq $ProcessTable){$ProcessTable=Get-StreetProcessSnapshot}
    $children=@{}
    foreach($row in @($ProcessTable.Values)){
        $pidValue=0;$parentValue=0
        try{$pidValue=[int]$row.ProcessId;$parentValue=[int]$row.ParentProcessId}catch{continue}
        if(-not $children.ContainsKey($parentValue)){$children[$parentValue]=New-Object 'System.Collections.Generic.List[object]'}
        $children[$parentValue].Add($row)
    }
    $result=New-Object 'System.Collections.Generic.List[object]'
    $queue=New-Object 'System.Collections.Generic.Queue[object]'
    $queue.Enqueue([pscustomobject]@{Pid=$RootProcessId;Depth=0})
    $visited=@{}
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        if($visited.ContainsKey([int]$current.Pid)){continue}
        $visited[[int]$current.Pid]=$true
        if(-not $children.ContainsKey([int]$current.Pid)){continue}
        foreach($row in $children[[int]$current.Pid].ToArray()){
            $depth=[int]$current.Depth+1
            $startUtc=''
            if($null -ne $row.PSObject.Properties['ProcessStartUtc']){$startUtc=[string]$row.ProcessStartUtc}
            elseif($null -ne $row.PSObject.Properties['CreationDate']){try{$startUtc=([datetime]$row.CreationDate).ToUniversalTime().ToString('o')}catch{}}
            $item=[pscustomobject]@{ProcessId=[int]$row.ProcessId;ParentProcessId=[int]$row.ParentProcessId;Depth=$depth;ProcessStartUtc=$startUtc;Row=$row}
            $result.Add($item);$queue.Enqueue([pscustomobject]@{Pid=[int]$row.ProcessId;Depth=$depth})
        }
    }
    return @($result|Sort-Object Depth -Descending)
}

function Invoke-StreetIdentityCheckedCimTerminate {
    param(
        [Parameter(Mandatory=$true)][int]$ProcessId,
        [Parameter(Mandatory=$true)][string]$ProcessStartUtc
    )
    if(-not(Test-StreetHostWindows)){return [pscustomobject]@{Attempted=$false;Stopped=$false;ReturnValue=-1;Detail='CIM termination is Windows-only.'}}
    $identity=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc $ProcessStartUtc
    if(-not [bool]$identity.Alive){return [pscustomobject]@{Attempted=$false;Stopped=$true;ReturnValue=0;Detail='Process already exited before CIM termination.'}}
    if(-not [bool]$identity.MatchesExpected){throw ('PROCESS_IDENTITY_MISMATCH: refusing CIM termination for reused PID '+[string]$ProcessId+'.')}
    $cim=$null
    try{
        $cim=@(Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId='+[string]$ProcessId) -OperationTimeoutSec 5 -ErrorAction Stop|Select-Object -First 1)[0]
        if($null -eq $cim){return [pscustomobject]@{Attempted=$false;Stopped=$true;ReturnValue=0;Detail='Process exited before CIM lookup completed.'}}
        $pre=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc $ProcessStartUtc
        if(-not [bool]$pre.Alive){return [pscustomobject]@{Attempted=$false;Stopped=$true;ReturnValue=0;Detail='Process exited before CIM termination.'}}
        if(-not [bool]$pre.MatchesExpected){throw ('PROCESS_IDENTITY_MISMATCH: refusing CIM termination for reused PID '+[string]$ProcessId+'.')}
        $result=Invoke-CimMethod -InputObject $cim -MethodName 'Terminate' -Arguments @{Reason=1} -ErrorAction Stop
        $returnValue=-1;try{$returnValue=[int]$result.ReturnValue}catch{}
        Start-Sleep -Milliseconds 150
        $after=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc $ProcessStartUtc
        $stopped=(-not [bool]$after.Alive)
        return [pscustomobject]@{Attempted=$true;Stopped=$stopped;ReturnValue=$returnValue;Detail=('Identity-checked Win32_Process Terminate returnValue='+[string]$returnValue+'; stopped='+[string]$stopped+'.')}
    }catch{
        return [pscustomobject]@{Attempted=$true;Stopped=$false;ReturnValue=-1;Detail=('Identity-checked Win32_Process Terminate failed: '+$_.Exception.Message)}
    }
}

function Invoke-StreetIdentityCheckedNativeTerminate {
    param(
        [Parameter(Mandatory=$true)][int]$ProcessId,
        [Parameter(Mandatory=$true)][string]$ProcessStartUtc
    )
    if(-not(Test-StreetHostWindows)){return [pscustomobject]@{Attempted=$false;Stopped=$false;Win32Error=-1;Detail='Native TerminateProcess is Windows-only.'}}
    $identity=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc $ProcessStartUtc
    if(-not [bool]$identity.Alive){return [pscustomobject]@{Attempted=$false;Stopped=$true;Win32Error=0;Detail='Process already exited before native termination.'}}
    if(-not [bool]$identity.MatchesExpected){throw ('PROCESS_IDENTITY_MISMATCH: refusing native TerminateProcess for reused PID '+[string]$ProcessId+'.')}
    try{
        $errorCode=[StreetAdvisory.NativeJob]::TerminateProcessById($ProcessId,1)
        Start-Sleep -Milliseconds 150
        $after=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc $ProcessStartUtc
        $stopped=(-not [bool]$after.Alive)
        return [pscustomobject]@{Attempted=$true;Stopped=$stopped;Win32Error=[int]$errorCode;Detail=('Identity-checked native TerminateProcess win32Error='+[string]$errorCode+'; stopped='+[string]$stopped+'.')}
    }catch{
        return [pscustomobject]@{Attempted=$true;Stopped=$false;Win32Error=-1;Detail=('Identity-checked native TerminateProcess failed: '+$_.Exception.Message)}
    }
}

function Stop-StreetOwnedProcessTree {
    param(
        [Parameter(Mandatory=$true)][int]$ProcessId,
        [string]$ProcessStartUtc='',
        [ValidateRange(0,10000)][int]$GraceMilliseconds=1500
    )
    if($ProcessId -le 0){return [pscustomobject]@{Stopped=$false;ProcessId=$ProcessId;Detail='Invalid PID.'}}
    $rootIdentity=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc $ProcessStartUtc
    if(-not $rootIdentity.Alive){return [pscustomobject]@{Stopped=$true;ProcessId=$ProcessId;Detail='Process already exited.'}}
    if(-not[string]::IsNullOrWhiteSpace($ProcessStartUtc) -and -not $rootIdentity.MatchesExpected){throw ('PROCESS_IDENTITY_MISMATCH: refusing to terminate reused PID '+[string]$ProcessId+'.')}

    $snapshot=Get-StreetProcessSnapshot
    $descendants=@(Get-StreetProcessDescendants -RootProcessId $ProcessId -ProcessTable $snapshot)
    if(Test-StreetHostWindows){
        $taskkill=Get-Command taskkill.exe -ErrorAction SilentlyContinue
        if($null -ne $taskkill){
            # Recheck immediately before the PID-based tree kill. If the PID was reused,
            # fail closed rather than risking an unrelated process tree.
            $windowsIdentity=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc ([string]$rootIdentity.StartUtc)
            if(-not $windowsIdentity.Alive){return [pscustomobject]@{Stopped=$true;ProcessId=$ProcessId;Detail='Process exited before Windows tree termination.'}}
            if(-not $windowsIdentity.MatchesExpected){throw ('PROCESS_IDENTITY_MISMATCH: refusing Windows tree termination for reused PID '+[string]$ProcessId+'.')}
            & $taskkill.Source /PID ([string]$ProcessId) /T /F 2>$null|Out-Null
            $taskkillExit=$LASTEXITCODE
            if($GraceMilliseconds -gt 0){Start-Sleep -Milliseconds ([Math]::Min($GraceMilliseconds,1500))}
            $afterTaskkill=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc ([string]$rootIdentity.StartUtc)
            if($afterTaskkill.Alive -and $afterTaskkill.MatchesExpected){
                # Windows fallback: taskkill itself can fail to initialize (for
                # example 0xC0000142) even though the target process identity is
                # still safely known. Fall back to identity-checked Stop-Process
                # for the captured descendants and root instead of immediately
                # turning cleanup into a fatal workflow exception.
                foreach($descendant in $descendants){
                    if([string]::IsNullOrWhiteSpace([string]$descendant.ProcessStartUtc)){continue}
                    $identity=Get-StreetProcessIdentity -ProcessId ([int]$descendant.ProcessId) -ExpectedStartUtc ([string]$descendant.ProcessStartUtc)
                    if($identity.Alive -and $identity.MatchesExpected){try{Stop-Process -Id ([int]$descendant.ProcessId) -Force -ErrorAction Stop}catch{Write-Verbose ('Windows fallback descendant forced stop failed: '+$_.Exception.Message)}}
                }
                $rootNow=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc ([string]$rootIdentity.StartUtc)
                if($rootNow.Alive -and $rootNow.MatchesExpected){try{Stop-Process -Id $ProcessId -Force -ErrorAction Stop}catch{Write-Verbose ('Windows fallback root forced stop failed: '+$_.Exception.Message)}}
                if($GraceMilliseconds -gt 0){Start-Sleep -Milliseconds ([Math]::Min([Math]::Max(100,$GraceMilliseconds),1500))}

                # R3 final Windows fallback: if taskkill could not initialize and
                # Stop-Process also left an owned PID alive, ask Win32_Process to
                # terminate only after the captured start-time identity still matches.
                foreach($descendant in $descendants){
                    if([string]::IsNullOrWhiteSpace([string]$descendant.ProcessStartUtc)){continue}
                    $identity=Get-StreetProcessIdentity -ProcessId ([int]$descendant.ProcessId) -ExpectedStartUtc ([string]$descendant.ProcessStartUtc)
                    if($identity.Alive -and $identity.MatchesExpected){$cimStop=Invoke-StreetIdentityCheckedCimTerminate -ProcessId ([int]$descendant.ProcessId) -ProcessStartUtc ([string]$descendant.ProcessStartUtc);if(-not [bool]$cimStop.Stopped){Write-Verbose ([string]$cimStop.Detail)}}
                }
                $rootBeforeCim=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc ([string]$rootIdentity.StartUtc)
                if($rootBeforeCim.Alive -and $rootBeforeCim.MatchesExpected){$cimRoot=Invoke-StreetIdentityCheckedCimTerminate -ProcessId $ProcessId -ProcessStartUtc ([string]$rootIdentity.StartUtc);if(-not [bool]$cimRoot.Stopped){Write-Verbose ([string]$cimRoot.Detail)}}

                # R4 last per-PID Windows fallback. Stop-Process and CIM both
                # ultimately depend on Windows process services that can themselves
                # be degraded. Recheck the exact captured start identity, then use a
                # minimal PROCESS_TERMINATE handle directly. PID reuse still fails closed.
                foreach($descendant in $descendants){
                    if([string]::IsNullOrWhiteSpace([string]$descendant.ProcessStartUtc)){continue}
                    $identity=Get-StreetProcessIdentity -ProcessId ([int]$descendant.ProcessId) -ExpectedStartUtc ([string]$descendant.ProcessStartUtc)
                    if($identity.Alive -and $identity.MatchesExpected){$nativeStop=Invoke-StreetIdentityCheckedNativeTerminate -ProcessId ([int]$descendant.ProcessId) -ProcessStartUtc ([string]$descendant.ProcessStartUtc);if(-not [bool]$nativeStop.Stopped){Write-Verbose ([string]$nativeStop.Detail)}}
                }
                $rootBeforeNative=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc ([string]$rootIdentity.StartUtc)
                if($rootBeforeNative.Alive -and $rootBeforeNative.MatchesExpected){$nativeRoot=Invoke-StreetIdentityCheckedNativeTerminate -ProcessId $ProcessId -ProcessStartUtc ([string]$rootIdentity.StartUtc);if(-not [bool]$nativeRoot.Stopped){Write-Verbose ([string]$nativeRoot.Detail)}}
                Start-Sleep -Milliseconds 150
                $remaining=New-Object 'System.Collections.Generic.List[int]'
                foreach($descendant in $descendants){
                    if([string]::IsNullOrWhiteSpace([string]$descendant.ProcessStartUtc)){continue}
                    $identity=Get-StreetProcessIdentity -ProcessId ([int]$descendant.ProcessId) -ExpectedStartUtc ([string]$descendant.ProcessStartUtc)
                    if($identity.Alive -and $identity.MatchesExpected){$remaining.Add([int]$descendant.ProcessId)}
                }
                $rootFinal=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc ([string]$rootIdentity.StartUtc)
                if($rootFinal.Alive -and $rootFinal.MatchesExpected){$remaining.Add($ProcessId)}
                if($remaining.Count -gt 0){throw ('PROCESS_TREE_TERMINATION_FAILED: taskkill exit='+[string]$taskkillExit+'; identity-safe Windows Stop-Process/CIM fallback could not terminate owned PID(s) '+($remaining.ToArray() -join ',')+'.')}
                return [pscustomobject]@{Stopped=$true;ProcessId=$ProcessId;Detail=('Windows owned process tree terminated by identity-safe Stop-Process/CIM fallback after taskkillExit='+[string]$taskkillExit+'.')}
            }
            return [pscustomobject]@{Stopped=$true;ProcessId=$ProcessId;Detail=('Windows owned process tree terminated; taskkillExit='+[string]$taskkillExit+'.')}
        }
    }

    foreach($descendant in $descendants){
        if([string]::IsNullOrWhiteSpace([string]$descendant.ProcessStartUtc)){
            Write-Warning ('PROCESS_IDENTITY_UNKNOWN: cannot safely identify descendant PID '+[string]$descendant.ProcessId+'; skipping termination for that PID.')
            continue
        }
        $identity=Get-StreetProcessIdentity -ProcessId ([int]$descendant.ProcessId) -ExpectedStartUtc ([string]$descendant.ProcessStartUtc)
        if($identity.Alive -and $identity.MatchesExpected){try{Stop-Process -Id ([int]$descendant.ProcessId) -ErrorAction Stop}catch{Write-Verbose ('Descendant graceful stop failed: '+$_.Exception.Message)}}
    }
    try{Stop-Process -Id $ProcessId -ErrorAction Stop}catch{Write-Verbose ('Root graceful stop failed: '+$_.Exception.Message)}
    if($GraceMilliseconds -gt 0){Start-Sleep -Milliseconds $GraceMilliseconds}
    foreach($descendant in $descendants){
        if([string]::IsNullOrWhiteSpace([string]$descendant.ProcessStartUtc)){continue}
        $identity=Get-StreetProcessIdentity -ProcessId ([int]$descendant.ProcessId) -ExpectedStartUtc ([string]$descendant.ProcessStartUtc)
        if($identity.Alive -and $identity.MatchesExpected){try{Stop-Process -Id ([int]$descendant.ProcessId) -Force -ErrorAction Stop}catch{Write-Verbose ('Descendant forced stop failed: '+$_.Exception.Message)}}
    }
    $rootNow=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc ([string]$rootIdentity.StartUtc)
    if($rootNow.Alive -and $rootNow.MatchesExpected){try{Stop-Process -Id $ProcessId -Force -ErrorAction Stop}catch{Write-Verbose ('Root forced stop failed: '+$_.Exception.Message)}}
    Start-Sleep -Milliseconds 100
    $rootFinal=Get-StreetProcessIdentity -ProcessId $ProcessId -ExpectedStartUtc ([string]$rootIdentity.StartUtc)
    if($rootFinal.Alive -and $rootFinal.MatchesExpected){throw ('PROCESS_TREE_TERMINATION_FAILED: owned PID '+[string]$ProcessId+' remains alive after forced termination.')}
    return [pscustomobject]@{Stopped=$true;ProcessId=$ProcessId;Detail=('Platform-neutral owned process tree terminated or exited; descendants='+[string]$descendants.Count+'.')}
}

function Open-StreetHostPath {
    param([Parameter(Mandatory=$true)][string]$Path)
    $target=[System.IO.Path]::GetFullPath($Path)
    $platform=Get-StreetHostPlatform
    if($platform -eq 'windows'){
        $cmd=Get-Command explorer.exe -CommandType Application -ErrorAction SilentlyContinue
        if($null -eq $cmd){return $false}
        [void](Start-StreetDetachedProcess -FilePath ([string]$cmd.Source) -ArgumentList @($target))
        return $true
    }
    if($platform -eq 'macos'){
        $cmd=Get-Command open -CommandType Application -ErrorAction SilentlyContinue
        if($null -eq $cmd){return $false}
        [void](Start-StreetDetachedProcess -FilePath ([string]$cmd.Source) -ArgumentList @($target))
        return $true
    }
    $cmd=Get-Command xdg-open -CommandType Application -ErrorAction SilentlyContinue
    if($null -ne $cmd){[void](Start-StreetDetachedProcess -FilePath ([string]$cmd.Source) -ArgumentList @($target));return $true}
    $gio=Get-Command gio -CommandType Application -ErrorAction SilentlyContinue
    if($null -ne $gio){[void](Start-StreetDetachedProcess -FilePath ([string]$gio.Source) -ArgumentList @('open',$target));return $true}
    return $false
}

function Open-StreetHostUri {
    param([Parameter(Mandatory=$true)][string]$Uri)
    $parsed=$null
    if(-not[uri]::TryCreate($Uri,[System.UriKind]::Absolute,[ref]$parsed)){throw 'Refusing to open an invalid URI.'}
    if($parsed.Scheme -notin @('http','https')){throw 'Refusing to open a non-HTTP(S) dashboard URI.'}
    if(Test-StreetHostWindows){Start-Process -FilePath $parsed.AbsoluteUri -ErrorAction Stop|Out-Null;return $true}
    if((Get-StreetHostPlatform) -eq 'macos'){
        $cmd=Get-Command open -CommandType Application -ErrorAction SilentlyContinue
        if($null -eq $cmd){return $false};[void](Start-StreetDetachedProcess -FilePath ([string]$cmd.Source) -ArgumentList @($parsed.AbsoluteUri));return $true
    }
    $cmd=Get-Command xdg-open -CommandType Application -ErrorAction SilentlyContinue
    if($null -ne $cmd){[void](Start-StreetDetachedProcess -FilePath ([string]$cmd.Source) -ArgumentList @($parsed.AbsoluteUri));return $true}
    $gio=Get-Command gio -CommandType Application -ErrorAction SilentlyContinue
    if($null -ne $gio){[void](Start-StreetDetachedProcess -FilePath ([string]$gio.Source) -ArgumentList @('open',$parsed.AbsoluteUri));return $true}
    return $false
}

function ConvertTo-StreetBoundedNativeDiagnostic {
    param([AllowEmptyString()][string]$StdOut='',[AllowEmptyString()][string]$StdErr='',[int]$MaxChars=1200)
    if($MaxChars -lt 256){$MaxChars=256}
    $parts=New-Object 'System.Collections.Generic.List[string]'
    if(-not[string]::IsNullOrWhiteSpace($StdErr)){$parts.Add('stderr='+$StdErr)}
    if(-not[string]::IsNullOrWhiteSpace($StdOut)){$parts.Add('stdout='+$StdOut)}
    $text=($parts.ToArray() -join ' | ')
    $text=($text -replace '(?i)(Authorization:\s*Bearer\s+)[^\s]+','$1***')
    $text=($text -replace '(?i)([?&](?:token|auth|api[_-]?key|key)=)[^&\s]+','$1***')
    $text=($text -replace '[\r\n\t ]+',' ').Trim()
    if([string]::IsNullOrWhiteSpace($text)){return 'no stdout/stderr diagnostic was returned'}
    if($text.Length -gt $MaxChars){$text=$text.Substring(0,$MaxChars)+'...'}
    return $text
}

function Get-StreetOpenClawDashboardConnection {
    param([switch]$AllowStart,[ValidateRange(5,120)][int]$TimeoutSeconds=45)
    $openClawPath=Get-StreetBoundOpenClawExecutablePath
    if([string]::IsNullOrWhiteSpace($openClawPath)){throw 'OpenClaw command was not found at the certified portable path or PATH fallback.'}
    $attempts=@(@('dashboard','--json'))
    if($AllowStart){$attempts+=,@('dashboard','--yes','--json')}
    $lastError=''
    foreach($commandArguments in $attempts){
        $process=$null
        try{
            # Run through the current PowerShell executable so Windows npm .cmd
            # shims and native executables resolve exactly as they do elsewhere.
            $shell=Get-StreetPowerShellExecutable
            $payload='& '+(ConvertTo-StreetNativeArgument -Argument $openClawPath)+' '+(@($commandArguments|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' ')
            $start=New-Object Diagnostics.ProcessStartInfo
            $start.FileName=$shell
            $shellArgs=@('-NoLogo','-NoProfile')
            if(Test-StreetHostWindows){$shellArgs+=@('-ExecutionPolicy','Bypass')}
            $shellArgs+=@('-Command',$payload)
            $start.Arguments=(@($shellArgs|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' ')
            $start.UseShellExecute=$false;$start.CreateNoWindow=$true
            $start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
            $process=New-Object Diagnostics.Process;$process.StartInfo=$start
            if(-not $process.Start()){throw 'Could not start OpenClaw dashboard discovery.'}
            $stdoutTask=$process.StandardOutput.ReadToEndAsync();$stderrTask=$process.StandardError.ReadToEndAsync()
            if(-not $process.WaitForExit($TimeoutSeconds*1000)){
                try{$process.Kill()}catch{};throw ('OpenClaw dashboard discovery exceeded '+[string]$TimeoutSeconds+' seconds.')
            }
            $stdout=$stdoutTask.Result;$stderr=$stderrTask.Result;$exitCode=[int]$process.ExitCode
            if($exitCode -ne 0){$nativeDiagnostic=ConvertTo-StreetBoundedNativeDiagnostic -StdOut $stdout -StdErr $stderr -MaxChars 1200;$lastError=('OpenClaw dashboard exited '+[string]$exitCode+'. Diagnostic: '+$nativeDiagnostic);continue}
            $json=$null
            try{$json=$stdout|ConvertFrom-Json}catch{$lastError='OpenClaw dashboard returned malformed JSON.';continue}
            $browserUrl=[string]$json.browserUrl
            if([string]::IsNullOrWhiteSpace($browserUrl)){$lastError='OpenClaw dashboard JSON did not include browserUrl.';continue}
            $parsed=$null
            if(-not[uri]::TryCreate($browserUrl,[System.UriKind]::Absolute,[ref]$parsed) -or $parsed.Scheme -notmatch '^https?$'){$lastError='OpenClaw dashboard returned an unsafe browserUrl.';continue}
            return [pscustomobject]@{Success=$true;browserUrl=$browserUrl;httpUrl=[string]$json.httpUrl;wsUrl=[string]$json.wsUrl;port=$json.port;tokenIncluded=$json.tokenIncluded;ExitCode=$exitCode}
        }catch{$lastError=$_.Exception.Message}
        finally{if($null -ne $process){$process.Dispose()}}
    }
    throw $(if([string]::IsNullOrWhiteSpace($lastError)){'OpenClaw dashboard discovery failed.'}else{$lastError})
}

function Show-StreetOpenClawDashboardAccess {
    param([Parameter(Mandatory=$true)][string]$DisplayUrl)

    Write-Host ''
    Write-Host ('OpenClaw URL      : '+$DisplayUrl) -ForegroundColor Cyan

    # The portable appliance intentionally runs its private loopback Gateway with
    # authentication disabled. The durable USB config can still contain a token for
    # non-portable/OpenClaw maintenance, but that token is NOT the password for the
    # running portable Gateway and must not be shown as though it were required.
    if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_SESSION)){
        Write-Host 'OpenClaw password : NOT REQUIRED (private Street-owned loopback Gateway)' -ForegroundColor Green
        Write-Host 'If the page asks for a password anyway, refresh this exact URL; do not use an old saved OpenClaw login.' -ForegroundColor DarkGray
        return
    }

    $mode=''
    $credential=''
    if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_GATEWAY_PASSWORD)){
        $mode='password';$credential=[string]$env:OPENCLAW_GATEWAY_PASSWORD
    }elseif(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_GATEWAY_TOKEN)){
        $mode='token';$credential=[string]$env:OPENCLAW_GATEWAY_TOKEN
    }

    if([string]::IsNullOrWhiteSpace($credential)){
        $configPath=''
        try{
            if(Get-Command Get-StreetOpenClawConfigPathForRead -CommandType Function -ErrorAction SilentlyContinue){
                $configPath=[string](Get-StreetOpenClawConfigPathForRead)
            }elseif(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_CONFIG_PATH)){
                $configPath=[IO.Path]::GetFullPath([string]$env:OPENCLAW_CONFIG_PATH)
            }
        }catch{$configPath=''}

        if(-not[string]::IsNullOrWhiteSpace($configPath) -and (Test-Path -LiteralPath $configPath -PathType Leaf)){
            try{
                $item=Get-Item -LiteralPath $configPath -Force -ErrorAction Stop
                if($item.Length -le 1048576){
                    $config=[IO.File]::ReadAllText($configPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    $auth=$config.gateway.auth
                    if($null -ne $auth){
                        $configuredMode=([string]$auth.mode).Trim().ToLowerInvariant()
                        if($configuredMode -in @('password','token')){$mode=$configuredMode}
                        if($mode -eq 'password'){
                            $p=$auth.PSObject.Properties['password']
                            if($null -ne $p -and $p.Value -is [string]){$credential=[string]$p.Value}
                        }elseif($mode -eq 'token'){
                            $p=$auth.PSObject.Properties['token']
                            if($null -ne $p -and $p.Value -is [string]){$credential=[string]$p.Value}
                        }else{
                            $passwordProp=$auth.PSObject.Properties['password']
                            $tokenProp=$auth.PSObject.Properties['token']
                            if($null -ne $passwordProp -and $passwordProp.Value -is [string] -and -not[string]::IsNullOrWhiteSpace([string]$passwordProp.Value)){$mode='password';$credential=[string]$passwordProp.Value}
                            elseif($null -ne $tokenProp -and $tokenProp.Value -is [string] -and -not[string]::IsNullOrWhiteSpace([string]$tokenProp.Value)){$mode='token';$credential=[string]$tokenProp.Value}
                        }
                    }
                }
            }catch{}
        }
    }

    if(-not[string]::IsNullOrWhiteSpace($credential)){
        $label=if($mode -eq 'password'){'password'}else{'token'}
        # Deliberately console-only: never send this value to Street's operator log,
        # diagnostics, return object, or browser command line.
        Write-Host ('OpenClaw '+$label.PadRight(8)+' : '+$credential) -ForegroundColor Yellow
        Write-Host 'Paste that value into the Control UI only if it asks for shared-secret authentication.' -ForegroundColor DarkGray
    }else{
        $modeText=if([string]::IsNullOrWhiteSpace($mode)){'unknown/automatic'}else{$mode}
        Write-Host ('OpenClaw login    : '+$modeText+'; no plain credential is available to display. The browser handoff should authenticate automatically.') -ForegroundColor Yellow
    }
}

function Open-StreetOpenClawDashboard {
    param([string]$AgentId='',[switch]$AllowStart)
    $connection=$null
    if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_SESSION)){
        # F137: the private portable Gateway runs with --auth none on loopback. 'openclaw dashboard'
        # reads the USB config (token mode) and builds a one-time bootstrap-token link that this
        # Gateway cannot accept, so the Control UI showed "Could not connect". Open the plain
        # loopback URL of the running private Gateway instead.
        $portableGatewayPort=18790
        if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_GATEWAY_PORT)){try{$portableGatewayPort=[int]$env:OPENCLAW_GATEWAY_PORT}catch{$portableGatewayPort=18790}}
        $target='http://127.0.0.1:'+[string]$portableGatewayPort+'/'
        $displayTarget=$target
    }else{
        $connection=Get-StreetOpenClawDashboardConnection -AllowStart:$AllowStart
        $target=[string]$connection.browserUrl
        $displayTarget=[string]$connection.httpUrl
        if([string]::IsNullOrWhiteSpace($displayTarget)){
            $cleanBuilder=New-Object System.UriBuilder($target)
            $cleanBuilder.Query='';$cleanBuilder.Fragment=''
            $displayTarget=$cleanBuilder.Uri.AbsoluteUri
        }
    }
    if(-not[string]::IsNullOrWhiteSpace($AgentId)){
        foreach($name in @('target','displayTarget')){
            $value=Get-Variable -Name $name -ValueOnly
            $builder=New-Object System.UriBuilder($value)
            $basePath=$builder.Path.TrimEnd('/')
            $builder.Path=$basePath+'/chat/'+[uri]::EscapeDataString($AgentId)
            Set-Variable -Name $name -Value $builder.Uri.AbsoluteUri
        }
    }
    Show-StreetOpenClawDashboardAccess -DisplayUrl $displayTarget
    if(-not(Open-StreetHostUri -Uri $target)){throw 'No supported browser opener is available on this host.'}
    return [pscustomobject]@{Success=$true;AgentId=$AgentId}
}

function Get-StreetHostHomeDirectory {
    if([string]$env:STREET_ADVISORY_P_ONLY -ceq '1'){
        $p=[IO.Path]::GetFullPath([string]$env:USERPROFILE)
        $expected=[IO.Path]::GetPathRoot([string]$env:STREET_ADVISORY_PORTABLE_HOST_CACHE_ROOT)
        if([string]::IsNullOrWhiteSpace($expected) -or -not $p.StartsWith($expected,[StringComparison]::OrdinalIgnoreCase)){throw 'P_ONLY_HOME_PATH_ESCAPED_PORTABLE_VOLUME'}
        return $p
    }
    $userHomePath=[Environment]::GetFolderPath('UserProfile')
    if([string]::IsNullOrWhiteSpace($userHomePath)){$userHomePath=[string]$env:HOME}
    if([string]::IsNullOrWhiteSpace($userHomePath)){throw 'Could not resolve the current user home directory.'}
    return [System.IO.Path]::GetFullPath($userHomePath)
}

function Get-StreetHostDataDirectory {
    if(Test-StreetHostWindows){
        if(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){return [System.IO.Path]::GetFullPath([string]$env:LOCALAPPDATA)}
        return [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    }
    if(-not[string]::IsNullOrWhiteSpace([string]$env:XDG_DATA_HOME)){return [System.IO.Path]::GetFullPath([string]$env:XDG_DATA_HOME)}
    return [System.IO.Path]::GetFullPath((Join-Path (Get-StreetHostHomeDirectory) '.local/share'))
}

function Test-StreetHostRaspberryPi {
    if((Get-StreetHostPlatform) -ne 'linux'){return $false}
    foreach($path in @('/proc/device-tree/model','/sys/firmware/devicetree/base/model')){
        try{if(Test-Path -LiteralPath $path -PathType Leaf){$text=[System.IO.File]::ReadAllText($path,[System.Text.Encoding]::UTF8).Trim([char]0);if($text -match '(?i)raspberry\s+pi'){return $true}}}catch{}
    }
    return $false
}

function Get-StreetHostArchitecture {
    try{return ([string][System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture).ToLowerInvariant()}
    catch{
        $architecture=([string]$env:PROCESSOR_ARCHITECTURE).ToLowerInvariant()
        if($architecture -eq 'amd64'){return 'x64'}
        if(-not[string]::IsNullOrWhiteSpace($architecture)){return $architecture}
        return 'unknown'
    }
}

function Invoke-StreetPythonCandidateProbe {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [string[]]$Prefix=@(),
        [ValidateRange(1,30)][int]$TimeoutSeconds=10
    )
    $process=$null
    try{
        $probeCode='import sys; print("STREET_PY_VERSION=%d.%d" % (sys.version_info[0], sys.version_info[1])); print("STREET_PY_EXECUTABLE="+sys.executable); raise SystemExit(0 if sys.version_info >= (3,10) else 3)'
        $argv=@($Prefix)+@('-c',$probeCode)
        $start=New-Object Diagnostics.ProcessStartInfo
        $start.FileName=[string]$Path
        $start.Arguments=(@($argv|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' ')
        $start.UseShellExecute=$false;$start.CreateNoWindow=$true
        $start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
        $start.EnvironmentVariables['PYTHONUTF8']='1';$start.EnvironmentVariables['PYTHONDONTWRITEBYTECODE']='1'
        $process=New-Object Diagnostics.Process;$process.StartInfo=$start
        if(-not $process.Start()){return [pscustomobject]@{Success=$false;Path=$Path;Prefix=@($Prefix);ExitCode=125;Detail='process did not start'}}
        $stdoutTask=$process.StandardOutput.ReadToEndAsync();$stderrTask=$process.StandardError.ReadToEndAsync()
        if(-not $process.WaitForExit($TimeoutSeconds*1000)){
            try{$process.Kill();[void]$process.WaitForExit(3000)}catch{}
            return [pscustomobject]@{Success=$false;Path=$Path;Prefix=@($Prefix);ExitCode=124;Detail='probe timed out'}
        }
        $process.WaitForExit();$code=[int]$process.ExitCode
        $stdout=[string]$stdoutTask.GetAwaiter().GetResult();$stderr=[string]$stderrTask.GetAwaiter().GetResult()
        if($code -ne 0){
            $detail=($stderr.Trim() -replace '\s+',' ');if($detail.Length -gt 320){$detail=$detail.Substring(0,320)}
            return [pscustomobject]@{Success=$false;Path=$Path;Prefix=@($Prefix);ExitCode=$code;Detail=$detail}
        }
        $version=[regex]::Match($stdout,'(?m)^STREET_PY_VERSION=(?<major>\d+)\.(?<minor>\d+)\s*$')
        $executable=[regex]::Match($stdout,'(?m)^STREET_PY_EXECUTABLE=(?<path>.+)\s*$')
        if(-not $version.Success -or -not $executable.Success){return [pscustomobject]@{Success=$false;Path=$Path;Prefix=@($Prefix);ExitCode=$code;Detail='probe sentinel missing'}}
        if([int]$version.Groups['major'].Value -ne 3 -or [int]$version.Groups['minor'].Value -lt 10){return [pscustomobject]@{Success=$false;Path=$Path;Prefix=@($Prefix);ExitCode=3;Detail='Python is older than 3.10'}}
        $actual=([string]$executable.Groups['path'].Value).Trim()
        if(-not[string]::IsNullOrWhiteSpace($actual) -and (Test-Path -LiteralPath $actual -PathType Leaf)){
            return [pscustomobject]@{Success=$true;Path=[System.IO.Path]::GetFullPath($actual);Prefix=@();ProbePath=$Path;ProbePrefix=@($Prefix);Version=([string]$version.Groups['major'].Value+'.'+[string]$version.Groups['minor'].Value)}
        }
        return [pscustomobject]@{Success=$true;Path=$Path;Prefix=@($Prefix);ProbePath=$Path;ProbePrefix=@($Prefix);Version=([string]$version.Groups['major'].Value+'.'+[string]$version.Groups['minor'].Value)}
    }catch{
        return [pscustomobject]@{Success=$false;Path=$Path;Prefix=@($Prefix);ExitCode=125;Detail=$_.Exception.Message}
    }finally{
        if($null -ne $process){try{if(-not $process.HasExited){$process.Kill();[void]$process.WaitForExit(3000)}}catch{};try{$process.Dispose()}catch{}}
    }
}

function Get-StreetPythonCommand {
    $attempts=New-Object 'System.Collections.Generic.List[string]'
    $seen=@{}
    # F137: on the portable drive, use the drive's own bundled Python first so learning,
    # PDF tools and tests never depend on (or differ with) whatever Python the host has.
    $portablePythonRoot=[string]$env:STREET_ADVISORY_PORTABLE_ROOT
    if(-not[string]::IsNullOrWhiteSpace($portablePythonRoot)){
        $portablePython=Join-Path $portablePythonRoot 'Runtime\Python\python.exe'
        if(Test-Path -LiteralPath $portablePython -PathType Leaf){
            $portablePython=[System.IO.Path]::GetFullPath($portablePython)
            $portableProbe=Invoke-StreetPythonCandidateProbe -Path $portablePython -Prefix ([string[]]@())
            if([bool]$portableProbe.Success){
                # Also require the PDF library; checked once and then remembered for child processes.
                $pdfLibraryOk=([string]$env:STREET_ADVISORY_PORTABLE_PYTHON_PDF_OK -eq '1')
                if(-not $pdfLibraryOk){
                    $importProcess=$null
                    try{
                        $importStart=New-Object Diagnostics.ProcessStartInfo
                        $importStart.FileName=$portablePython;$importStart.Arguments='-c "import pymupdf"'
                        $importStart.UseShellExecute=$false;$importStart.CreateNoWindow=$true;$importStart.RedirectStandardOutput=$true;$importStart.RedirectStandardError=$true
                        $importProcess=[Diagnostics.Process]::Start($importStart)
                        $importOut=$importProcess.StandardOutput.ReadToEndAsync();$importErr=$importProcess.StandardError.ReadToEndAsync()
                        if($importProcess.WaitForExit(90000)){$pdfLibraryOk=($importProcess.ExitCode -eq 0)}else{try{$importProcess.Kill()}catch{$pdfLibraryOk=$false}}
                    }catch{$pdfLibraryOk=$false}
                    finally{if($null -ne $importProcess){$importProcess.Dispose()}}
                    if($pdfLibraryOk){$env:STREET_ADVISORY_PORTABLE_PYTHON_PDF_OK='1'}
                }
                if($pdfLibraryOk){return $portableProbe}
                $attempts.Add('portable -> '+$portablePython+' is missing the PyMuPDF library; trying this computer''s Python')
            }else{
                $attempts.Add(('portable -> '+$portablePython+' exit='+[string]$portableProbe.ExitCode+' '+[string]$portableProbe.Detail).Trim())
            }
            $seen[$portablePython.ToLowerInvariant()]=$true
        }
    }
    foreach($name in @('python','python3','py')){
        $command=Get-Command $name -CommandType Application -ErrorAction SilentlyContinue
        if($null -eq $command){continue}
        $resolvedPath=if($null -ne $command.PSObject.Properties['Source'] -and -not[string]::IsNullOrWhiteSpace([string]$command.Source)){[string]$command.Source}elseif($null -ne $command.PSObject.Properties['Path']){[string]$command.Path}else{''}
        if([string]::IsNullOrWhiteSpace($resolvedPath)){continue}
        try{$resolvedPath=[System.IO.Path]::GetFullPath($resolvedPath)}catch{}
        $key=$resolvedPath.ToLowerInvariant();if($seen.ContainsKey($key)){continue};$seen[$key]=$true
        # Do not encode the two probe forms as nested arrays. PowerShell can flatten
        # an empty nested array, which would silently skip the required plain probe.
        foreach($probeMode in @('plain','py3')){
            $prefix=if($probeMode -eq 'py3'){@('-3')}else{[string[]]@()}
            $probe=Invoke-StreetPythonCandidateProbe -Path $resolvedPath -Prefix @($prefix)
            if([bool]$probe.Success){return $probe}
            $prefixText=if(@($prefix).Count -gt 0){@($prefix)-join ' '}else{'<none>'}
            $attempts.Add(([string]$name+' -> '+$resolvedPath+' prefix='+$prefixText+' exit='+[string]$probe.ExitCode+' '+[string]$probe.Detail).Trim())
        }
    }
    $detail=if($attempts.Count -gt 0){' Attempts: '+($attempts.ToArray()-join ' | ')}else{''}
    throw ('PYTHON_PREREQUISITE: Street Advisory managed learning requires Python 3.10 or newer. Install a supported Python runtime, then use dashboard F or T to verify it.'+$detail)
}

function Get-StreetBoundOpenClawExecutablePath {
    $portable=[string]$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH
    if(-not[string]::IsNullOrWhiteSpace($portable) -and (Test-Path -LiteralPath $portable -PathType Leaf)){return [IO.Path]::GetFullPath($portable)}
    $bundleRoot=Split-Path -Parent $PackRoot
    $bundled=Join-Path $bundleRoot 'Runtime\OpenClaw\openclaw.cmd'
    if(Test-Path -LiteralPath $bundled -PathType Leaf){return [IO.Path]::GetFullPath($bundled)}
    $command=Get-Command openclaw -CommandType Application,ExternalScript -ErrorAction SilentlyContinue|Select-Object -First 1
    if($null -eq $command){return ''}
    $path=if($null -ne $command.PSObject.Properties['Path'] -and -not[string]::IsNullOrWhiteSpace([string]$command.Path)){[string]$command.Path}else{[string]$command.Source}
    return $path
}

function Get-StreetBoundOllamaExecutablePath {
    $portable=[string]$env:STREET_ADVISORY_PORTABLE_OLLAMA_PATH
    if(-not[string]::IsNullOrWhiteSpace($portable) -and (Test-Path -LiteralPath $portable -PathType Leaf)){return [IO.Path]::GetFullPath($portable)}
    $command=Get-Command ollama.exe -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    if($null -eq $command){$command=Get-Command ollama -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1}
    if($null -eq $command){return ''}
    return $(if($command.Source){[string]$command.Source}else{[string]$command.Path})
}

function Start-StreetPortablePowerHold {
    if(-not(Test-StreetHostWindows)){return [pscustomobject]@{Success=$false;Active=$false;Detail='Windows power hold is not required on this host adapter.'}}
    if($null -eq ('StreetAdvisory.NativePower' -as [type])){
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace StreetAdvisory {
  public static class NativePower {
    [DllImport("kernel32.dll", SetLastError=true)] public static extern UInt32 SetThreadExecutionState(UInt32 esFlags);
    public const UInt32 ES_CONTINUOUS=0x80000000;
    public const UInt32 ES_SYSTEM_REQUIRED=0x00000001;
  }
}
"@
    }
    try{
        $result=[StreetAdvisory.NativePower]::SetThreadExecutionState([StreetAdvisory.NativePower]::ES_CONTINUOUS -bor [StreetAdvisory.NativePower]::ES_SYSTEM_REQUIRED)
        return [pscustomobject]@{Success=($result -ne 0);Active=($result -ne 0);Detail=$(if($result -ne 0){'Portable session requested ES_SYSTEM_REQUIRED without changing the permanent power plan.'}else{'SetThreadExecutionState returned zero.'})}
    }catch{return [pscustomobject]@{Success=$false;Active=$false;Detail=$_.Exception.Message}}
}

function Stop-StreetPortablePowerHold {
    if(-not(Test-StreetHostWindows)){return $true}
    if($null -eq ('StreetAdvisory.NativePower' -as [type])){return $true}
    try{[void][StreetAdvisory.NativePower]::SetThreadExecutionState([StreetAdvisory.NativePower]::ES_CONTINUOUS);return $true}catch{return $false}
}

