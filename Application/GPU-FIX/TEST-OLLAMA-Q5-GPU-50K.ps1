[CmdletBinding()]
param(
    [string]$Model = 'deepseek:latest',
    [int]$ContextTokens = 50000,
    [string]$Endpoint = 'http://127.0.0.1:11434',
    [switch]$RestartAndPrewarm,
    [int]$ServerStartTimeoutSec = 45,
    [int]$PrewarmTimeoutSec = 900
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Write-Section {
    param([string]$Title)
    Write-Host ''
    Write-Host ('=' * 88) -ForegroundColor DarkCyan
    Write-Host $Title -ForegroundColor Cyan
    Write-Host ('=' * 88) -ForegroundColor DarkCyan
}

function Convert-BytesToText {
    param([long]$Bytes)
    if($Bytes -ge 1GB){ return ('{0:N2} GiB' -f ($Bytes / 1GB)) }
    if($Bytes -ge 1MB){ return ('{0:N1} MiB' -f ($Bytes / 1MB)) }
    if($Bytes -ge 1KB){ return ('{0:N1} KiB' -f ($Bytes / 1KB)) }
    return ([string]$Bytes + ' B')
}

function Get-EndpointUri {
    param([string]$Value)
    try { return [Uri]$Value }
    catch { throw ('Invalid Ollama endpoint: ' + $Value) }
}

function Invoke-OllamaApi {
    param(
        [string]$Path,
        [string]$Method = 'GET',
        [object]$Body = $null,
        [int]$TimeoutSec = 10
    )
    $uri = $Endpoint.TrimEnd('/') + $Path
    if($null -eq $Body){
        return Invoke-RestMethod -Uri $uri -Method $Method -TimeoutSec $TimeoutSec
    }
    $json = $Body | ConvertTo-Json -Depth 8 -Compress
    return Invoke-RestMethod -Uri $uri -Method $Method -ContentType 'application/json' -Body $json -TimeoutSec $TimeoutSec
}

function Test-OllamaApiOnline {
    try {
        [void](Invoke-OllamaApi -Path '/api/tags' -TimeoutSec 3)
        return $true
    } catch {
        return $false
    }
}

function Get-OllamaPsState {
    try { return Invoke-OllamaApi -Path '/api/ps' -TimeoutSec 5 }
    catch { return $null }
}

function Get-ModelAllocation {
    param([object]$PsState)

    if($null -eq $PsState -or $null -eq $PsState.PSObject.Properties['models']){
        return [pscustomobject]@{
            Active = $false
            Classification = 'MODEL_NOT_LOADED'
            Processor = 'not loaded'
            GpuPercent = $null
            CpuPercent = $null
            Context = $null
            Size = $null
            SizeVram = $null
        }
    }

    $modelRow = $null
    foreach($row in @($PsState.models)){
        $rowName = ''
        if($null -ne $row.PSObject.Properties['name']){ $rowName = [string]$row.name }
        elseif($null -ne $row.PSObject.Properties['model']){ $rowName = [string]$row.model }
        if($rowName -ieq $Model){ $modelRow = $row; break }
    }

    if($null -eq $modelRow){
        return [pscustomobject]@{
            Active = $false
            Classification = 'MODEL_NOT_LOADED'
            Processor = 'not loaded'
            GpuPercent = $null
            CpuPercent = $null
            Context = $null
            Size = $null
            SizeVram = $null
        }
    }

    $size = 0L
    $sizeVram = 0L
    if($null -ne $modelRow.PSObject.Properties['size']){ $size = [long]$modelRow.size }
    if($null -ne $modelRow.PSObject.Properties['size_vram']){ $sizeVram = [long]$modelRow.size_vram }

    $gpuPercent = $null
    $cpuPercent = $null
    $processor = 'allocation unavailable'
    $classification = 'ALLOCATION_UNKNOWN'

    if($size -gt 0 -and $sizeVram -ge 0){
        $gpuPercent = [int][Math]::Round(([double]$sizeVram / [double]$size) * 100.0)
        if($gpuPercent -lt 0){ $gpuPercent = 0 }
        if($gpuPercent -gt 100){ $gpuPercent = 100 }
        $cpuPercent = 100 - $gpuPercent
        if($gpuPercent -eq 100){
            $processor = '100% GPU'
            $classification = 'GPU_ACTIVE'
        } elseif($gpuPercent -eq 0){
            $processor = '100% CPU'
            $classification = 'CPU_ONLY'
        } else {
            $processor = ([string]$cpuPercent + '%/' + [string]$gpuPercent + '% CPU/GPU')
            $classification = 'GPU_ACTIVE'
        }
    }

    $context = $null
    if($null -ne $modelRow.PSObject.Properties['context_length']){ $context = [int64]$modelRow.context_length }

    return [pscustomobject]@{
        Active = $true
        Classification = $classification
        Processor = $processor
        GpuPercent = $gpuPercent
        CpuPercent = $cpuPercent
        Context = $context
        Size = $size
        SizeVram = $sizeVram
    }
}

function Show-Allocation {
    param([object]$Allocation)
    Write-Host ('Model          : ' + $Model)
    Write-Host ('Context target : ' + [string]$ContextTokens)
    Write-Host ('State          : ' + [string]$Allocation.Classification)
    Write-Host ('Processor      : ' + [string]$Allocation.Processor)
    if($null -ne $Allocation.Context){ Write-Host ('Loaded context : ' + [string]$Allocation.Context) }
    if($null -ne $Allocation.Size -and [long]$Allocation.Size -gt 0){
        Write-Host ('Runner size    : ' + (Convert-BytesToText -Bytes ([long]$Allocation.Size)))
        Write-Host ('VRAM reported  : ' + (Convert-BytesToText -Bytes ([long]$Allocation.SizeVram)))
    }

    switch([string]$Allocation.Classification){
        'GPU_ACTIVE' {
            Write-Host 'Interpretation : Ollama reports GPU allocation for this model.' -ForegroundColor Green
        }
        'CPU_ONLY' {
            Write-Host 'Interpretation : Ollama reports CPU-only allocation for this model.' -ForegroundColor Yellow
        }
        'MODEL_NOT_LOADED' {
            Write-Host 'Interpretation : The model is not currently loaded, so processor placement cannot be measured yet.' -ForegroundColor Yellow
        }
        default {
            Write-Host 'Interpretation : Ollama did not expose enough allocation data to classify processor placement.' -ForegroundColor Yellow
        }
    }
}

function Get-OllamaWindowsProcessState {
    $rows = @()
    try {
        $rows = @(Get-CimInstance Win32_Process -Filter "Name='ollama.exe' OR Name='ollama app.exe'" -ErrorAction Stop)
    } catch {
        throw ('Could not inspect Ollama processes through Win32_Process: ' + $_.Exception.Message)
    }

    $serve = @()
    $desktop = @()
    foreach($row in $rows){
        $name = [string]$row.Name
        $cmd = [string]$row.CommandLine
        if($name -ieq 'ollama.exe' -and $cmd -match '(?i)(?:^|\s)serve(?:\s|$)'){
            $serve += $row
            continue
        }
        if($name -ieq 'ollama app.exe' -or $cmd -match '(?i)(?:^|\s)app(?:\s|$)'){
            $desktop += $row
        }
    }

    return [pscustomobject]@{
        All = $rows
        Serve = $serve
        Desktop = $desktop
    }
}

function Get-OllamaExecutable {
    $command = Get-Command ollama -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if($null -eq $command){ throw 'ollama.exe is not available on PATH.' }
    if([string]::IsNullOrWhiteSpace([string]$command.Source)){ throw 'Could not resolve the ollama.exe path.' }
    return [string]$command.Source
}

function Wait-OllamaApi {
    param(
        [bool]$ShouldBeOnline,
        [int]$TimeoutSec
    )
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSec)
    do {
        $online = Test-OllamaApiOnline
        if($online -eq $ShouldBeOnline){ return $true }
        Start-Sleep -Milliseconds 500
    } while([DateTime]::UtcNow -lt $deadline)
    return $false
}

function Stop-LoadedModelBestEffort {
    try {
        $body = @{
            model = $Model
            prompt = ''
            keep_alive = 0
            stream = $false
        }
        [void](Invoke-OllamaApi -Path '/api/generate' -Method 'POST' -Body $body -TimeoutSec 20)
    } catch {
        Write-Host ('Model unload warning: ' + $_.Exception.Message) -ForegroundColor DarkYellow
    }
}

function Start-OllamaGpuDiagnosticServer {
    param([string]$OllamaExe)

    $endpointUri = Get-EndpointUri -Value $Endpoint
    if(-not $endpointUri.IsLoopback){
        throw 'RestartAndPrewarm is allowed only for a loopback Ollama endpoint.'
    }

    $state = Get-OllamaWindowsProcessState
    if(@($state.Desktop).Count -gt 0){
        throw 'An Ollama desktop/app process is active. Exit the Ollama tray/desktop app first, then rerun with -RestartAndPrewarm so it cannot immediately respawn a server with different environment settings.'
    }
    if(@($state.Serve).Count -gt 1){
        throw ('Refusing restart because multiple Ollama serve processes are present: ' + [string]@($state.Serve).Count)
    }

    $apiWasOnline = Test-OllamaApiOnline
    if($apiWasOnline -and @($state.Serve).Count -eq 0){
        throw 'The Ollama API is online but no single local ollama.exe serve process could be identified. Refusing to stop an unowned or ambiguous server.'
    }

    if(@($state.Serve).Count -eq 1){
        $serverProcess = $state.Serve[0]
        Write-Host ('Stopping identified Ollama server PID ' + [string]$serverProcess.ProcessId + '...') -ForegroundColor Cyan
        Stop-LoadedModelBestEffort
        Stop-Process -Id ([int]$serverProcess.ProcessId) -Force -ErrorAction Stop
        if(-not (Wait-OllamaApi -ShouldBeOnline $false -TimeoutSec 15)){
            throw 'Ollama API remained online after the identified server was stopped. A supervisor or second server may be respawning it; refusing to continue.'
        }
    }

    $env:OLLAMA_VULKAN = '1'
    $env:OLLAMA_IGPU_ENABLE = '1'
    $env:OLLAMA_LOAD_TIMEOUT = '15m'
    $env:OLLAMA_NUM_PARALLEL = '1'
    $env:OLLAMA_MAX_LOADED_MODELS = '1'
    $env:OLLAMA_HOST = ($endpointUri.Host + ':' + [string]$endpointUri.Port)

    Write-Host 'Starting one Ollama server with Vulkan + integrated-GPU discovery enabled...' -ForegroundColor Cyan
    $ownedServer = Start-Process -FilePath $OllamaExe -ArgumentList @('serve') -WorkingDirectory ([IO.Path]::GetTempPath()) -WindowStyle Hidden -PassThru

    if(-not (Wait-OllamaApi -ShouldBeOnline $true -TimeoutSec $ServerStartTimeoutSec)){
        try { Stop-Process -Id $ownedServer.Id -Force -ErrorAction SilentlyContinue } catch {}
        throw ('The newly started Ollama server did not become ready within ' + [string]$ServerStartTimeoutSec + ' seconds.')
    }

    return $ownedServer
}

function Invoke-Fixed50KPrewarm {
    Write-Host ('Prewarming ' + $Model + ' at fixed ' + [string]$ContextTokens + ' context using Ollama API empty-prompt load...') -ForegroundColor Cyan
    $body = @{
        model = $Model
        prompt = ''
        stream = $false
        keep_alive = '15m'
        options = @{
            num_ctx = $ContextTokens
        }
    }
    $started = Get-Date
    [void](Invoke-OllamaApi -Path '/api/generate' -Method 'POST' -Body $body -TimeoutSec $PrewarmTimeoutSec)
    $elapsed = (Get-Date) - $started
    Write-Host ('Prewarm completed in ' + $elapsed.ToString()) -ForegroundColor Green
}

Write-Section 'OLLAMA Q5 GPU TEST - FIXED 50K - STANDALONE'
Write-Host 'This utility does not read or modify Street Advisory or OpenClaw configuration.'
Write-Host ('Endpoint       : ' + $Endpoint)
Write-Host ('Model          : ' + $Model)
Write-Host ('Context target : ' + [string]$ContextTokens)

$endpointUriMain = Get-EndpointUri -Value $Endpoint
if($ContextTokens -ne 50000){
    Write-Host ('NOTE: You selected ' + [string]$ContextTokens + ' rather than the normal 50000 diagnostic target.') -ForegroundColor Yellow
}

Write-Section 'WINDOWS GPU ADAPTERS'
try {
    $video = @(Get-CimInstance Win32_VideoController -ErrorAction Stop)
    if($video.Count -eq 0){
        Write-Host 'No Win32_VideoController rows were returned.' -ForegroundColor Yellow
    } else {
        foreach($adapter in $video){
            $adapterName = [string]$adapter.Name
            $driver = [string]$adapter.DriverVersion
            Write-Host ('- ' + $adapterName + ' | driver ' + $driver)
        }
    }
} catch {
    Write-Host ('GPU inventory unavailable: ' + $_.Exception.Message) -ForegroundColor Yellow
}

Write-Section 'CURRENT OLLAMA STATE - READ-ONLY'
$onlineBefore = Test-OllamaApiOnline
Write-Host ('Ollama API     : ' + $(if($onlineBefore){'ONLINE'}else{'OFFLINE'}))
if($onlineBefore){
    $beforeAllocation = Get-ModelAllocation -PsState (Get-OllamaPsState)
    Show-Allocation -Allocation $beforeAllocation
} else {
    Write-Host 'Processor placement cannot be measured until an Ollama server is online.' -ForegroundColor Yellow
}

if(-not $RestartAndPrewarm){
    Write-Section 'READ-ONLY RESULT'
    Write-Host 'No process was stopped or started.' -ForegroundColor Green
    Write-Host 'To perform a controlled local Ollama restart and fixed-50K prewarm, rerun:'
    Write-Host ('  powershell -ExecutionPolicy Bypass -File "' + $MyInvocation.MyCommand.Path + '" -RestartAndPrewarm') -ForegroundColor Cyan
    exit 0
}

Write-Section 'CONTROLLED RESTART + FIXED-50K PREWARM'
$ollamaExe = Get-OllamaExecutable
Write-Host ('Ollama binary  : ' + $ollamaExe)
Write-Host 'Restart mode is explicit. Only one identified local ollama.exe serve process may be stopped.'

$ownedServer = $null
try {
    $ownedServer = Start-OllamaGpuDiagnosticServer -OllamaExe $ollamaExe
    Write-Host ('Started server : PID ' + [string]$ownedServer.Id) -ForegroundColor Green
    Invoke-Fixed50KPrewarm

    Start-Sleep -Seconds 2
    $afterAllocation = Get-ModelAllocation -PsState (Get-OllamaPsState)
    Write-Section 'POST-PREWARM GPU RESULT'
    Show-Allocation -Allocation $afterAllocation

    if(-not $afterAllocation.Active){
        throw 'The prewarm request completed but deepseek:latest is not visible in /api/ps.'
    }
    if($null -ne $afterAllocation.Context -and [int64]$afterAllocation.Context -ne [int64]$ContextTokens){
        Write-Host ('WARNING: Ollama reports context ' + [string]$afterAllocation.Context + ' instead of requested ' + [string]$ContextTokens + '.') -ForegroundColor Yellow
    }

    if([string]$afterAllocation.Classification -eq 'GPU_ACTIVE'){
        Write-Host ''
        Write-Host 'RESULT: GPU_ACTIVE - Ollama assigned at least part of the model to GPU memory at fixed 50K.' -ForegroundColor Green
        exit 0
    }
    if([string]$afterAllocation.Classification -eq 'CPU_ONLY'){
        Write-Host ''
        Write-Host 'RESULT: CPU_ONLY - even after a clean GPU-enabled restart, Ollama still assigned this fixed-50K model to CPU memory.' -ForegroundColor Yellow
        Write-Host 'This isolates the next investigation to Ollama GPU/backend/driver selection rather than Street Advisory context configuration.' -ForegroundColor Yellow
        exit 2
    }

    Write-Host ''
    Write-Host 'RESULT: ALLOCATION_UNKNOWN - Ollama did not expose enough memory-allocation data to classify the runner.' -ForegroundColor Yellow
    exit 3
} catch {
    Write-Host ''
    Write-Host ('GPU diagnostic failed: ' + $_.Exception.Message) -ForegroundColor Red
    if($null -ne $ownedServer){
        try {
            if(-not $ownedServer.HasExited){
                Write-Host ('The server started by this script is PID ' + [string]$ownedServer.Id + ' and was left running because it may now be your active Ollama server.') -ForegroundColor Yellow
            }
        } catch {}
    }
    exit 1
}
