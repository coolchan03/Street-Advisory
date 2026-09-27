
function Get-StreetPortableTimingProfile {
    param([ValidateRange(0,2147483647)][int]$SmallFileLatencyMs)
    # The readiness probe measures eight write/read/delete cycles. Keep the
    # proven F40 deadlines as the minimum and scale only upward. The scale is
    # deliberately tiered and capped so one pathological probe can never turn
    # a bounded startup into an unbounded wait.
    $timingClass='NORMAL';$timingScale=1.0
    if($SmallFileLatencyMs -le 1000){$timingClass='NORMAL';$timingScale=1.0}
    elseif($SmallFileLatencyMs -le 5000){$timingClass='DEGRADED';$timingScale=1.5}
    elseif($SmallFileLatencyMs -le 15000){$timingClass='SLOW';$timingScale=2.0}
    elseif($SmallFileLatencyMs -le 30000){$timingClass='VERY_SLOW';$timingScale=3.0}
    elseif($SmallFileLatencyMs -le 60000){$timingClass='SEVERE';$timingScale=4.0}
    else{$timingClass='EXTREME';$timingScale=5.0}
    return [pscustomobject][ordered]@{TimingClass=$timingClass;TimingScale=[double]$timingScale;SmallFileLatencyMs=$SmallFileLatencyMs}
}

function Get-StreetPortableAdaptiveTimeoutSeconds {
    param(
        [Parameter(Mandatory=$true)][ValidateRange(1,3600)][int]$BaseSeconds,
        [Parameter(Mandatory=$true)][ValidateRange(1.0,5.0)][double]$TimingScale,
        [Parameter(Mandatory=$true)][ValidateRange(1,3600)][int]$MaximumSeconds
    )
    if($MaximumSeconds -lt $BaseSeconds){throw 'Adaptive timeout maximum must be greater than or equal to its base deadline.'}
    $safeScale=[Math]::Min(5.0,[Math]::Max(1.0,$TimingScale))
    $scaled=[int][Math]::Ceiling(([double]$BaseSeconds)*$safeScale)
    return [Math]::Min($MaximumSeconds,[Math]::Max($BaseSeconds,$scaled))
}

function Test-StreetPortablePathUnder {
    param([AllowEmptyString()][string]$Path='',[AllowEmptyString()][string]$Parent='')
    if([string]::IsNullOrWhiteSpace($Path) -or [string]::IsNullOrWhiteSpace($Parent)){return $false}
    try{
        $pathFull=[IO.Path]::GetFullPath($Path)
        $parentFull=[IO.Path]::GetFullPath($Parent).TrimEnd([char[]]@('\','/'))
        $prefix=$parentFull+[IO.Path]::DirectorySeparatorChar
        return $pathFull.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or $pathFull.Equals($parentFull,[StringComparison]::OrdinalIgnoreCase)
    }catch{return $false}
}

function Test-StreetPortablePortInUse {
    param([Parameter(Mandatory=$true)][int]$Port)
    try{
        foreach($endpoint in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()){
            if([int]$endpoint.Port -eq $Port){return $true}
        }
        return $false
    }catch{
        # Port ownership must fail closed. If listeners cannot be enumerated Street
        # cannot prove that starting a private service is safe.
        return $true
    }
}

function Wait-StreetPortablePortFree {
    param([Parameter(Mandatory=$true)][int]$Port,[int]$Seconds=15)
    $clock=[Diagnostics.Stopwatch]::StartNew()
    while($clock.Elapsed.TotalSeconds -lt $Seconds){
        if(-not(Test-StreetPortablePortInUse -Port $Port)){return $true}
        Start-Sleep -Milliseconds 250
    }
    return (-not(Test-StreetPortablePortInUse -Port $Port))
}

function Invoke-StreetPortableSafeHostPreparation {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $portableOllama=[IO.Path]::GetFullPath((Join-Path $root 'Runtime\Ollama'))
    $knownRoots=New-Object 'System.Collections.Generic.List[string]'
    [void]$knownRoots.Add($portableOllama)
    $localApp=[string]$env:LOCALAPPDATA
    if(-not[string]::IsNullOrWhiteSpace($localApp)){
        foreach($relative in @('Programs\Ollama','Ollama')){
            try{[void]$knownRoots.Add([IO.Path]::GetFullPath((Join-Path $localApp $relative)))}catch{}
        }
    }

    $names=@('ollama','ollama app','ollama_llama_server')
    $stopped=0
    $all=$null
    try{
        $all=[Diagnostics.Process]::GetProcesses()
        foreach($proc in @($all)){
            if(([string]$proc.ProcessName).ToLowerInvariant() -notin $names){continue}
            $path=''
            try{$path=[string]$proc.MainModule.FileName}catch{}
            $recognized=$false
            foreach($known in @($knownRoots.ToArray())){
                if(Test-StreetPortablePathUnder -Path $path -Parent $known){$recognized=$true;break}
            }
            if(-not $recognized){
                throw ('UNKNOWN_OLLAMA_PROCESS: refusing to terminate an unidentified Ollama-family process. PID='+[string]$proc.Id+'; name='+[string]$proc.ProcessName+'; path='+$(if([string]::IsNullOrWhiteSpace($path)){'<unavailable>'}else{$path})+'. Close it manually; Street never kills an unrecognized owner.')
            }
            Write-Host ('  stopping known Ollama PID '+[string]$proc.Id+' | '+$path) -ForegroundColor DarkCyan
            Stop-Process -Id ([int]$proc.Id) -Force -ErrorAction Stop
            $stopped++
        }
    }finally{
        foreach($proc in @($all)){try{$proc.Dispose()}catch{}}
    }

    foreach($port in @(11434,11435)){
        if(-not(Wait-StreetPortablePortFree -Port $port -Seconds 15)){
            throw ('PORT_IN_USE: '+[string]$port+' remained occupied after known Ollama cleanup. Street will not terminate an unknown owner.')
        }
    }
    if(Test-StreetPortablePortInUse -Port 18790){throw 'PORT_IN_USE: 18790 is occupied; refusing to terminate an unknown OpenClaw/Gateway owner.'}
    return [pscustomobject][ordered]@{Success=$true;StoppedKnownOllamaProcesses=$stopped;PortsReady=$true}
}


 function Assert-StreetPortableExecutableReady {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][string]$Name,
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][string]$Path,
        [string[]]$Arguments=@('--version'),
        [ValidateRange(5,300)][int]$TimeoutSeconds=30
    )
    if(-not(Get-Command Invoke-StreetPortableCommandCapture -CommandType Function -ErrorAction SilentlyContinue)){
        throw 'HOST_EXECUTABLE_PROBE_UNAVAILABLE: PortableRuntime command capture is not loaded.'
    }
    try{
        $isPSScript=[IO.Path]::GetExtension($Path).ToLowerInvariant() -eq '.ps1'
        $probeTimeout=if($isPSScript){[Math]::Min(180,$TimeoutSeconds)}else{$TimeoutSeconds}
        $probe=Invoke-StreetPortableCommandCapture -FilePath $Path -Arguments $Arguments -TimeoutSeconds $probeTimeout -NonInteractive
        if(-not[bool]$probe.Success){
            $detail=([string]$probe.Output).Trim()
            if([string]::IsNullOrWhiteSpace($detail)){$detail='exit code '+[string]$probe.ExitCode}
            throw $detail
        }
        $versionText=([string]$probe.Output).Trim()
        if([string]::IsNullOrWhiteSpace($versionText)){throw 'version/readiness command exited 0 but returned no identifying output.'}
        $fullPath=[IO.Path]::GetFullPath($Path)
        $item=Get-Item -LiteralPath $fullPath -Force -ErrorAction Stop
        $sha=(Get-FileHash -LiteralPath $fullPath -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
        return [pscustomobject][ordered]@{Name=$Name;Path=$fullPath;Success=$true;Output=$versionText;Length=[int64]$item.Length;Sha256=$sha}
    }catch{
        throw ('HOST_EXECUTABLE_BLOCKED: '+$Name+' could not execute. Path='+$Path+' | '+$_.Exception.Message+' | Street will not bypass AppLocker, WDAC, SmartScreen, Defender, antivirus, or other host security policy.')
    }
}

function Get-StreetPortableHostReadiness {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $warnings=New-Object 'System.Collections.Generic.List[string]'
    $localAiReady=$true
    $internetResearchReady=$false
    $internetResearchStatus='BLOCKED'

    $driveRoot=[IO.Path]::GetPathRoot($root)
    $drive=New-Object IO.DriveInfo($driveRoot)
    if(-not $drive.IsReady){throw 'HOST COMPATIBILITY: portable drive is not ready.'}
    if($drive.DriveType -eq [IO.DriveType]::Network){throw 'HOST_NETWORK_DRIVE_UNSUPPORTED: full portable mutable operation requires a local fixed or removable drive; network shares are not accepted.'}
    if($drive.DriveType -notin @([IO.DriveType]::Fixed,[IO.DriveType]::Removable)){throw ('HOST_DRIVE_TYPE_UNSUPPORTED: full portable mutable operation requires Fixed or Removable storage; detected '+[string]$drive.DriveType+'.')}
    $fileSystem=[string]$drive.DriveFormat
    $fileSystemStatus='SUPPORTED'
    if($fileSystem -eq 'FAT32'){
        $fileSystemStatus='UNSUPPORTED'
        $localAiReady=$false
        $warnings.Add('FAT32 is not supported for the full portable appliance; use NTFS or exFAT without reformatting automatically.')
    }elseif($fileSystem -eq 'NTFS'){
        $fileSystemStatus='PREFERRED'
    }elseif($fileSystem -eq 'exFAT'){
        $fileSystemStatus='SUPPORTED-WITH-DURABILITY-WARNING'
        $warnings.Add('exFAT is supported, but NTFS is preferred because exFAT lacks NTFS filesystem journaling.')
    }else{
        $fileSystemStatus='UNKNOWN-FILESYSTEM'
        $warnings.Add('Filesystem '+$fileSystem+' is not one of the explicitly certified Windows portable formats NTFS/exFAT.')
    }

    $pathRisk=if($root.Length -gt 140){'HIGH'}elseif($root.Length -gt 96){'ELEVATED'}else{'LOW'}
    if($pathRisk -eq 'HIGH'){$localAiReady=$false;$warnings.Add('Portable root is too deep for reliable legacy Windows path handling. Move Street Advisory closer to the drive root.')}
    elseif($pathRisk -eq 'ELEVATED'){$warnings.Add('Portable root path is unusually deep; a shorter root reduces Windows/npm/OpenClaw path-length risk.')}

    $now=[DateTime]::UtcNow
    $clockReady=($now.Year -ge 2025 -and $now.Year -le 2100)
    if(-not $clockReady){$warnings.Add('System clock is implausible for TLS/freshness checks. Local AI may run, but internet research is disabled until the clock is corrected.')}

    $probeDir=Join-Path $root '.portable-runtime\host-readiness-probe'
    New-Item -ItemType Directory -Path $probeDir -Force -ErrorAction Stop|Out-Null
    $probeTargetCycles=8
    $probeCyclesCompleted=0
    $probeEarlyStopAfterMilliseconds=5000
    $clock=[Diagnostics.Stopwatch]::StartNew()
    try{
        for($i=0;$i -lt $probeTargetCycles;$i++){
            $bytes=New-Object byte[] 4096
            for($j=0;$j -lt $bytes.Length;$j++){$bytes[$j]=[byte](($j+($i*37))%251)}
            $probe=Join-Path $probeDir ('probe-'+[guid]::NewGuid().ToString('N')+'.bin')
            [IO.File]::WriteAllBytes($probe,$bytes)
            $read=[IO.File]::ReadAllBytes($probe)
            if($read.Length -ne $bytes.Length){throw 'Small-file USB readiness probe read length mismatch.'}
            for($j=0;$j -lt $bytes.Length;$j++){
                if($read[$j] -ne $bytes[$j]){throw ('Small-file USB readiness probe content mismatch at byte '+[string]$j+'.')}
            }
            Remove-Item -LiteralPath $probe -Force -ErrorAction Stop
            if(Test-Path -LiteralPath $probe){throw 'Small-file USB readiness probe delete verification failed.'}
            $probeCyclesCompleted++
            if($probeCyclesCompleted -ge 2 -and $clock.Elapsed.TotalMilliseconds -ge $probeEarlyStopAfterMilliseconds){break}
        }
    }finally{
        $clock.Stop()
        Remove-Item -LiteralPath $probeDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    if($probeCyclesCompleted -le 0){throw 'Small-file USB readiness probe did not complete any cycles.'}
    $measuredProbeMs=[int][Math]::Ceiling($clock.Elapsed.TotalMilliseconds)
    $estimatedEightCycleMs=[int][Math]::Ceiling(([double]$measuredProbeMs*[double]$probeTargetCycles)/[double]$probeCyclesCompleted)
    $smallFileLatencyMs=$estimatedEightCycleMs
    $timingProfile=Get-StreetPortableTimingProfile -SmallFileLatencyMs $smallFileLatencyMs
    if($smallFileLatencyMs -gt 5000){$warnings.Add('USB small-file latency is high ('+[string]$smallFileLatencyMs+' ms for the readiness probe). Heavy learning may be slow even when the program is healthy. Portable startup deadlines will use bounded timing class '+[string]$timingProfile.TimingClass+' (x'+[string]$timingProfile.TimingScale+').')}

    if($clockReady){
        $internetResearchStatus='UNKNOWN'
        try{
            $probe=Invoke-WebRequest -Uri 'https://example.com/' -UseBasicParsing -TimeoutSec 4 -ErrorAction Stop
            if([int]$probe.StatusCode -ge 200 -and [int]$probe.StatusCode -lt 500){$internetResearchStatus='READY'}
        }catch{
            $internetResearchStatus='UNKNOWN'
            $warnings.Add('Generic HTTPS connectivity probe failed. Local AI remains available and actual research destinations may still be reachable; Street will let the real research request decide. '+$_.Exception.Message)
        }
    }else{
        $internetResearchStatus='BLOCKED'
    }
    $internetResearchReady=($internetResearchStatus -eq 'READY')

    return [pscustomobject][ordered]@{
        SchemaVersion=2;CheckedAt=(Get-Date).ToString('o');PortableRoot=$root;DriveFormat=$fileSystem;FileSystemStatus=$fileSystemStatus;
        DriveType=[string]$drive.DriveType;PathRisk=$pathRisk;ClockReady=$clockReady;SmallFileLatencyMs=$smallFileLatencyMs;LocalAiReady=$localAiReady;
        SmallFileProbeCycles=$probeCyclesCompleted;SmallFileProbeMeasuredMs=$measuredProbeMs;
        TimingClass=[string]$timingProfile.TimingClass;TimingScale=[double]$timingProfile.TimingScale;
        InternetResearchStatus=$internetResearchStatus;InternetResearchReady=$internetResearchReady;Warnings=@($warnings|ForEach-Object{$_})
    }
}
