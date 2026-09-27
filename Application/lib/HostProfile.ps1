function Get-StreetHostCapabilityProfile {
    $platform=if(Get-Command Get-StreetHostPlatform -CommandType Function -ErrorAction SilentlyContinue){Get-StreetHostPlatform}else{'windows'}
    $ramBytes=0L;$availableRamBytes=0L;$availableRamMeasurementSource='UNKNOWN';$commitHeadroomBytes=0L;$ramMeasurementSource='UNKNOWN';$logical=[Environment]::ProcessorCount;$gpuNames=@();$os=[Environment]::OSVersion.VersionString;$architecture=[System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString();$isPi=$false
    if($platform -eq 'windows'){
        try{$cs=Get-CimInstance Win32_ComputerSystem -OperationTimeoutSec 4 -ErrorAction Stop;$ramBytes=[int64]$cs.TotalPhysicalMemory;$logical=[int]$cs.NumberOfLogicalProcessors;if($ramBytes -gt 0){$ramMeasurementSource='CIM'}}catch{}
        if($ramBytes -le 0){
            try{
                Add-Type -AssemblyName Microsoft.VisualBasic -ErrorAction Stop
                $computerInfo=New-Object Microsoft.VisualBasic.Devices.ComputerInfo
                $ramBytes=[int64]$computerInfo.TotalPhysicalMemory
                if($ramBytes -gt 0){$ramMeasurementSource='Microsoft.VisualBasic.Devices.ComputerInfo'};if($availableRamBytes -le 0){$availableRamBytes=[int64]$computerInfo.AvailablePhysicalMemory;if($availableRamBytes -gt 0){$availableRamMeasurementSource='Microsoft.VisualBasic.Devices.ComputerInfo.AvailablePhysicalMemory'}}
            }catch{}
        }
        try{$osInfo=Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 4 -ErrorAction Stop;$os=[string]$osInfo.Caption;$availableRamBytes=[int64]$osInfo.FreePhysicalMemory*1KB;$commitHeadroomBytes=[int64]$osInfo.FreeVirtualMemory*1KB;if($availableRamBytes -gt 0){$availableRamMeasurementSource='CIM.Win32_OperatingSystem.FreePhysicalMemory'}}catch{}
        try{$gpuNames=@(Get-CimInstance Win32_VideoController -OperationTimeoutSec 4 -ErrorAction Stop|ForEach-Object{[string]$_.Name}|Where-Object{$_})}catch{$gpuNames=@()}
    }else{
        try{if(Test-Path -LiteralPath '/proc/meminfo' -PathType Leaf){$line=Get-Content -LiteralPath '/proc/meminfo' -TotalCount 1 -Encoding UTF8 -ErrorAction Stop;if($line -match '^MemTotal:\s+(\d+)\s+kB'){$ramBytes=[int64]$Matches[1]*1024;if($ramBytes -gt 0){$ramMeasurementSource='/proc/meminfo'}}}}catch{}
        try{$osText=& uname -a 2>$null;if(-not[string]::IsNullOrWhiteSpace([string]$osText)){$os=[string]$osText}}catch{}
        if(Get-Command Test-StreetHostRaspberryPi -CommandType Function -ErrorAction SilentlyContinue){$isPi=[bool](Test-StreetHostRaspberryPi)}
        if($isPi){$gpuNames=@('Raspberry Pi integrated GPU / accelerator capability is host-runtime dependent')}
        elseif(Get-Command lspci -ErrorAction SilentlyContinue){try{$gpuNames=@(& lspci 2>$null|Where-Object{$_ -match '(?i)(vga|3d|display)' }|ForEach-Object{[string]$_})}catch{}}
    }

    # Full Windows portable mode carries a large local model. Unknown RAM is not
    # guessed, and hosts below 8 GiB are rejected before model startup.
    $minimumFullPortableRamGB=8
    # Win32_ComputerSystem commonly reports a nominal 16 GB machine slightly below 16.0 GiB.
    # Keep already-proven 16-GB-class hosts (including the known 15.8-GiB host) in the 50K tier.
    $nominal16GiBDetectedFloor=15.5
    $ramGB=if($ramBytes -gt 0){[math]::Floor((($ramBytes/1GB)*10.0))/10.0}else{0};$availableRamGB=if($availableRamBytes -gt 0){[math]::Floor((($availableRamBytes/1GB)*10.0))/10.0}else{0};$commitHeadroomGB=if($commitHeadroomBytes -gt 0){[math]::Floor((($commitHeadroomBytes/1GB)*10.0))/10.0}else{0}

    # F128: align startup admission with the newer ReliabilityGuard policy.
    # LOW available memory is advisory and downshifts context; only the adaptive
    # CRITICAL tier fails closed. These byte thresholds intentionally mirror
    # Get-StreetAdaptiveMemoryThresholds without making HostProfile depend on the
    # much larger runtime reliability module during early portable startup.
    $availableMemoryLowBytes=0L;$availableMemoryCriticalBytes=0L
    if($ramBytes -gt 0){
        $availableMemoryLowBytes=[int64][Math]::Min([double](2GB),[Math]::Max([double](128MB),[Math]::Floor(([double]$ramBytes)*0.25)))
        $availableMemoryCriticalBytes=[int64][Math]::Min([double](256MB),[Math]::Max([double](64MB),[Math]::Floor(([double]$ramBytes)*0.02)))
    }
    $availableMemoryLowGB=if($availableMemoryLowBytes -gt 0){[math]::Round(($availableMemoryLowBytes/1GB),2)}else{0}
    $availableMemoryCriticalGB=if($availableMemoryCriticalBytes -gt 0){[math]::Round(($availableMemoryCriticalBytes/1GB),2)}else{0}

    $tier='UNSUPPORTED';$contextCap=0;$admissionStatus='FAIL';$resourceReason='';$memoryPressureClass='UNKNOWN'
    if($isPi){$tier='EDGE-LITE';$contextCap=if($ramGB -ge 8){8192}else{4096};$admissionStatus='PASS';$resourceReason='Raspberry Pi edge profile; full Windows portable model admission is not applied.';$memoryPressureClass='EDGE'}
    elseif($ramGB -le 0){
        $resourceReason='Physical RAM could not be measured. Full portable mode refuses to guess host capacity.'
    }elseif($ramGB -lt $minimumFullPortableRamGB){
        $resourceReason=('Full portable mode requires at least '+[string]$minimumFullPortableRamGB+' GiB RAM; detected '+[string]$ramGB+' GiB.')
    }elseif($ramGB -lt 12){$tier='LOW-RESOURCE-16K';$contextCap=16000}
    elseif($ramGB -lt $nominal16GiBDetectedFloor){$tier='BALANCED-32K';$contextCap=32000}
    else{$tier='DESKTOP-Q5-50K';$contextCap=50000}
    if($contextCap -gt 0 -and -not $isPi){
        if($availableRamBytes -gt 0){
            if($availableMemoryCriticalBytes -gt 0 -and $availableRamBytes -le $availableMemoryCriticalBytes){
                $memoryPressureClass='CRITICAL';$contextCap=0;$admissionStatus='FAIL';$resourceReason=('Critical memory pressure: '+[string]$availableRamGB+' GiB free is at or below the adaptive '+[string]$availableMemoryCriticalGB+' GiB critical threshold. Street will wait briefly for recovery before refusing local-model startup.')
            }elseif($availableMemoryLowBytes -gt 0 -and $availableRamBytes -le $availableMemoryLowBytes){
                $memoryPressureClass='LOW';$contextCap=[Math]::Min($contextCap,16000)
            }elseif($availableRamGB -lt 4.0){
                $memoryPressureClass='CONSTRAINED';$contextCap=[Math]::Min($contextCap,16000)
            }elseif($availableRamGB -lt 6.0){
                $memoryPressureClass='MODERATE';$contextCap=[Math]::Min($contextCap,32000)
            }else{$memoryPressureClass='HEALTHY'}
        }
        if($contextCap -gt 0){
            $admissionStatus='PASS'
            if($memoryPressureClass -eq 'LOW'){$resourceReason=('Low available-memory warning: '+[string]$availableRamGB+' GiB free (critical threshold '+[string]$availableMemoryCriticalGB+' GiB; low threshold '+[string]$availableMemoryLowGB+' GiB). Startup is permitted at 16K context under the newer reliability policy; paging may make model startup slower. Commit/virtual headroom='+[string]$commitHeadroomGB+' GiB.')}
            elseif($contextCap -eq 16000){$resourceReason='Low-resource compatible host; context is capped at 16K after installed/available-memory admission.'}
            elseif($contextCap -eq 32000){$resourceReason='Compatible host; context is capped at 32K after installed/available-memory admission.'}
            else{$resourceReason='Compatible host; certified 50K ceiling is available and current memory headroom is acceptable.'}
        }
    }

    $gpuText=(@($gpuNames)-join ' ')
    $acceleration=if($isPi){'CPU/EDGE'}elseif($gpuText -match '(?i)nvidia'){'NVIDIA'}elseif($gpuText -match '(?i)(amd|radeon)'){'AMD'}elseif($gpuText -match '(?i)intel'){'INTEGRATED/INTEL'}elseif(@($gpuNames).Count -gt 0){'GPU-UNKNOWN'}else{'CPU/UNKNOWN'}
    $runtimeClass=if($isPi){'EDGE-CPU'}elseif($acceleration -in @('NVIDIA','AMD','INTEGRATED/INTEL','GPU-UNKNOWN')){'GPU-CAPABLE'}else{'CPU-ONLY-OR-UNKNOWN'}
    return [pscustomobject][ordered]@{
        SchemaVersion=5;DetectedAt=(Get-Date).ToString('o');Platform=$platform;OS=$os;Architecture=$architecture;IsRaspberryPi=$isPi;
        RamGB=$ramGB;RamMeasurementSource=$ramMeasurementSource;AvailableRamGB=$availableRamGB;AvailableRamMeasurementSource=$availableRamMeasurementSource;CommitHeadroomGB=$commitHeadroomGB;LogicalProcessors=$logical;GpuNames=@($gpuNames);AccelerationClass=$acceleration;RuntimeClass=$runtimeClass;
        RecommendedProfile=$tier;RecommendedContextTokens=$contextCap;MinimumFullPortableRamGB=$minimumFullPortableRamGB;
        AdmissionStatus=$admissionStatus;ContextCapTokens=$contextCap;ResourceReason=$resourceReason;MemoryPressureClass=$memoryPressureClass;AvailableMemoryLowThresholdGB=$availableMemoryLowGB;AvailableMemoryCriticalThresholdGB=$availableMemoryCriticalGB;AdvisoryOnly=$false
    }
}

function Wait-StreetHostCapabilityAdmission {
    [CmdletBinding()]
    param([ValidateRange(1,60)][int]$MaxWaitSeconds=20,[ValidateRange(1,15)][int]$SampleSeconds=5)
    $hostProfile=Get-StreetHostCapabilityProfile
    if([string]$hostProfile.MemoryPressureClass -ne 'CRITICAL'){return $hostProfile}
    $clock=[Diagnostics.Stopwatch]::StartNew()
    try{
        Write-Host ('Portable resource recovery: critical memory pressure detected ('+[string]$hostProfile.AvailableRamGB+' GiB free). Waiting up to '+[string]$MaxWaitSeconds+' seconds for Windows to reclaim memory; Street will not terminate unrelated applications.') -ForegroundColor Yellow
        while($clock.Elapsed.TotalSeconds -lt $MaxWaitSeconds){
            $remaining=[Math]::Max(1,[int][Math]::Ceiling($MaxWaitSeconds-$clock.Elapsed.TotalSeconds))
            Start-Sleep -Seconds ([Math]::Min($SampleSeconds,$remaining))
            $hostProfile=Get-StreetHostCapabilityProfile
            Write-Host ('Portable resource recovery sample: availableRAM='+[string]$hostProfile.AvailableRamGB+'GiB | pressure='+[string]$hostProfile.MemoryPressureClass+' | admission='+[string]$hostProfile.AdmissionStatus) -ForegroundColor DarkYellow
            if([string]$hostProfile.MemoryPressureClass -ne 'CRITICAL'){return $hostProfile}
        }
        return $hostProfile
    }finally{$clock.Stop()}
}

function Get-StreetHostTopMemoryConsumersSummary {
    param([ValidateRange(1,10)][int]$Top=5)
    try{
        $rows=@(Get-Process -ErrorAction Stop|Sort-Object WorkingSet64 -Descending|Select-Object -First $Top|ForEach-Object{([string]$_.ProcessName+'#'+[string]$_.Id+'='+[string][math]::Round(($_.WorkingSet64/1MB),0)+'MB')})
        if($rows.Count -gt 0){return ($rows -join '; ')}
    }catch{}
    return '<unavailable>'
}

function Get-StreetHostProfileSummary {
    param([object]$HostProfile)
    $p=if($null -ne $HostProfile){$HostProfile}else{Get-StreetHostCapabilityProfile}
    $gpu=if(@($p.GpuNames).Count -gt 0){[string]$p.GpuNames[0]}else{'GPU unknown'}
    return (([string]$p.Platform)+' | RAM '+[string]$p.RamGB+'GB total / '+[string]$p.AvailableRamGB+'GB available ('+[string]$p.AvailableRamMeasurementSource+') | CPU '+[string]$p.LogicalProcessors+' logical | '+$gpu+' | '+[string]$p.AccelerationClass+' | '+[string]$p.RecommendedProfile+' | memory '+[string]$p.MemoryPressureClass+' | admission '+[string]$p.AdmissionStatus+' | context cap '+[string]$p.ContextCapTokens)
}
