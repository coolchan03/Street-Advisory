[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$cycleCount = 3
$contextTokens = 16384
$baseUrl = 'http://127.0.0.1:11435'
$f47Revision = 'AUTO-REMEDIATED-F83-PORTABLE'
$coreRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$portableApplication = ((Split-Path -Leaf $coreRoot) -ieq 'Application' -and (Test-Path -LiteralPath (Join-Path (Split-Path -Parent $coreRoot) 'portable-runtime.json') -PathType Leaf))
$packageRoot = if($portableApplication){[IO.Path]::GetFullPath((Split-Path -Parent $coreRoot))}else{[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))}
$componentEvidenceBase = if(-not [string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_COMPONENT_RESULT_ROOT)){[IO.Path]::GetFullPath([string]$env:STREET_ADVISORY_COMPONENT_RESULT_ROOT)}elseif(-not [string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'StreetAdvisoryAI\dashboard\portable-component-certification'))}else{[IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) 'StreetAdvisoryAI\portable-component-certification'))}
$resultsRoot = Join-Path $componentEvidenceBase 'Stage2'
$reportPath = Join-Path $resultsRoot 'STAGE2-LATEST.json'
$verifyScript = Join-Path $coreRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'
$resolverScript = Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
$prepareHostScript = Join-Path $coreRoot 'tools\PREPARE-STREET-PORTABLE-HOST.ps1'

function Invoke-Stage2Child {
    param(
        [Parameter(Mandatory=$true)][string]$ScriptPath,
        [string[]]$Arguments = @()
    )
    $powershell = Join-Path $PSHOME 'powershell.exe'
    & $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments
    if($LASTEXITCODE -ne 0){
        throw ('STAGE2_CHILD_FAILED: '+(Split-Path -Leaf $ScriptPath)+' exit='+[string]$LASTEXITCODE)
    }
}

function Get-Stage2PortableRoot {
    $powershell = Join-Path $PSHOME 'powershell.exe'
    $stderrPath = Join-Path ([IO.Path]::GetTempPath()) ('street-stage2-resolver-stderr-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $lines = @(& $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolverScript 2> $stderrPath)
        $exitCode = $LASTEXITCODE
        $stderr = ''
        if(Test-Path -LiteralPath $stderrPath -PathType Leaf){
            $stderr = [IO.File]::ReadAllText($stderrPath,[Text.Encoding]::UTF8).Trim()
        }
        if($exitCode -ne 0){
            $stdoutText = (($lines | ForEach-Object {[string]$_}) -join ' | ')
            throw ('STAGE2_PORTABLE_ROOT_FAILED: exit='+[string]$exitCode+'; stdout='+$stdoutText+'; stderr='+$stderr)
        }
        $rows = @($lines | ForEach-Object {[string]$_} | Where-Object {-not [string]::IsNullOrWhiteSpace($_)})
        if($rows.Count -ne 1){
            throw ('STAGE2_PORTABLE_ROOT_AMBIGUOUS: expected exactly one resolver stdout path; rows='+[string]$rows.Count+'; stderr='+$stderr)
        }
        return [IO.Path]::GetFullPath($rows[0])
    }finally{
        Remove-Item -LiteralPath $stderrPath -Force -ErrorAction SilentlyContinue
    }
}

function Write-Stage2Report {
    param(
        [Parameter(Mandatory=$true)][string]$Status,
        [Parameter(Mandatory=$true)][object[]]$Cycles,
        [string]$ErrorMessage = ''
    )
    if(-not(Test-Path -LiteralPath $resultsRoot)){
        [void](New-Item -ItemType Directory -Path $resultsRoot -Force)
    }
    $obj = [pscustomobject][ordered]@{
        schemaVersion = 1
        stage = 'Stage2'
        revision = $f47Revision
        status = $Status
        timestamp = (Get-Date).ToString('o')
        cycleCount = $cycleCount
        passedCycles = @($Cycles | Where-Object {$_.generationVerified -and $_.cleanupVerified}).Count
        cycles = @($Cycles)
        error = $ErrorMessage
    }
    $tmp = $reportPath+'.tmp-'+[guid]::NewGuid().ToString('N')
    try{
        [IO.File]::WriteAllText(
            $tmp,
            (($obj | ConvertTo-Json -Depth 12)+[Environment]::NewLine),
            (New-Object Text.UTF8Encoding($false))
        )
        Move-Item -LiteralPath $tmp -Destination $reportPath -Force
    }finally{
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
}

Write-Host '==========================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY - STAGE 2: OLLAMA OWNERSHIP / 3-CYCLE PROOF' -ForegroundColor Cyan
Write-Host '==========================================================================' -ForegroundColor Cyan

$cycles = New-Object 'System.Collections.Generic.List[object]'
$primaryError = ''
$oldModels = $env:OLLAMA_MODELS
$oldHost = $env:OLLAMA_HOST
$oldPath = $env:STREET_ADVISORY_PORTABLE_OLLAMA_PATH

try{
    Invoke-Stage2Child -ScriptPath $verifyScript -Arguments @('-CoreRoot',$coreRoot,'-ExpectedRevision',$f47Revision)
    $portableRoot = Get-Stage2PortableRoot
    . (Join-Path $coreRoot 'lib\ReleaseProfile.ps1')
    . (Join-Path $coreRoot 'lib\PathCompat.ps1')
    . (Join-Path $coreRoot 'lib\AtomicFiles.ps1')
    . (Join-Path $coreRoot 'lib\PortableSession.ps1')
    $manifestPath = Join-Path $portableRoot 'portable-runtime.json'
    $manifest = Read-StreetPortableJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'Stage 2 portable runtime manifest'
    $portableInstanceId = [string]$manifest.portableInstanceId
    $model = if(-not [string]::IsNullOrWhiteSpace([string]$manifest.requiredOllamaTag)){[string]$manifest.requiredOllamaTag}else{'deepseek:latest'}
    $ollamaExe = [IO.Path]::GetFullPath((Join-Path $portableRoot ([string]$manifest.portableOllamaCommand)))
    $modelRoot = Join-Path $portableRoot 'OllamaModels'

    Invoke-Stage2Child -ScriptPath $prepareHostScript -Arguments @('-PortableRoot',$portableRoot,'-NoPause')
    . (Join-Path $coreRoot 'lib\HostAdapter.ps1')
    . (Join-Path $coreRoot 'lib\PortableRuntime.ps1')
    . (Join-Path $coreRoot 'lib\PortableWorker.ps1')
    . (Join-Path $coreRoot 'lib\PortableOllamaLifecycle.ps1')

    $env:OLLAMA_MODELS = $modelRoot
    $env:OLLAMA_HOST = '127.0.0.1:11435'
    $env:STREET_ADVISORY_PORTABLE_OLLAMA_PATH = $ollamaExe
    $worker = Join-Path $coreRoot 'tools\workers\INVOKE-STREET-PORTABLE-OLLAMA-PROOF-WORKER.ps1'
    if(-not(Test-Path -LiteralPath $resultsRoot)){
        [void](New-Item -ItemType Directory -Path $resultsRoot -Force)
    }

    for($cycle=1;$cycle -le $cycleCount;$cycle++){
        Write-Host ('[Cycle '+[string]$cycle+'/'+[string]$cycleCount+'] Starting exact bundled Ollama...') -ForegroundColor Cyan
        $record = $null
        $generationVerified = $false
        $cleanupVerified = $false
        $cycleError = ''
        $cleanupError = ''
        $detail = ''
        $profileRoot = Join-Path $resultsRoot ('ollama-profile-'+[string]$cycle)
        if(Test-Path -LiteralPath $profileRoot -PathType Container){Remove-Item -LiteralPath $profileRoot -Recurse -Force -ErrorAction Stop}

        try{
            [void](Assert-StreetPortableMediaIdentity -PortableRoot $portableRoot -PortableInstanceId $portableInstanceId)
            $record = Start-StreetPortableOwnedOllama -OllamaExecutable $ollamaExe -WorkingDirectory (Split-Path -Parent $ollamaExe) -ProfileRoot $profileRoot -OllamaBaseUrl $baseUrl
            [void](Wait-StreetPortableOwnedOllamaReady -OllamaBaseUrl $baseUrl -RequiredModel $model -Record $record -TimeoutSeconds ([int](Get-StreetAdvisoryBaseReleaseProfile).PortableOllamaApiReadyTimeoutSeconds) -ModelsRoot ([string]$env:OLLAMA_MODELS) -ProbeTimeoutSeconds ([int](Get-StreetAdvisoryBaseReleaseProfile).PortableOllamaApiProbeTimeoutSeconds) -ModelListGraceSeconds ([int](Get-StreetAdvisoryBaseReleaseProfile).PortableOllamaModelListGraceSeconds) -PortableRoot $portableRoot -PortableInstanceId $portableInstanceId)
            $proof = Invoke-StreetPortableOllamaGenerationProof -OllamaBaseUrl $baseUrl -RequiredModel $model -RuntimeDirectory $resultsRoot -WorkerScriptPath $worker -ContextTokens $contextTokens -TimeoutSeconds 600 -PortableRoot $portableRoot -PortableInstanceId $portableInstanceId
            $generationVerified = -not [string]::IsNullOrWhiteSpace([string]$proof.Response)
            $detail = 'generationSeconds='+[string]$proof.ElapsedSeconds
        }catch{
            $cycleError = [string]$_.Exception.Message
        }finally{
            if($null -ne $record){
                try{
                    $cleanupVerified = [bool](Stop-StreetPortableOwnedOllama -Record $record -OllamaBaseUrl $baseUrl -ModelName $model)
                    [void](Assert-StreetPortableOwnedOllamaQuiescent -Record $record)
                }catch{
                    $cleanupVerified = $false
                    $cleanupError = [string]$_.Exception.Message
                }
            }else{
                $cleanupVerified = $true
            }
            if(Test-Path -LiteralPath $profileRoot -PathType Container){try{Remove-Item -LiteralPath $profileRoot -Recurse -Force -ErrorAction Stop}catch{$cleanupVerified=$false;$cleanupError=('profile='+$_.Exception.Message)}}
        }

        $cycles.Add([pscustomobject][ordered]@{
            cycle = $cycle
            generationVerified = $generationVerified
            cleanupVerified = $cleanupVerified
            detail = $detail
            primaryError = $cycleError
            cleanupError = $cleanupError
        })
        if(-not [string]::IsNullOrWhiteSpace($cycleError) -or -not($generationVerified -and $cleanupVerified)){
            throw ('STAGE2_CYCLE_FAILED: cycle '+[string]$cycle+'; primary='+$(if([string]::IsNullOrWhiteSpace($cycleError)){'none'}else{$cycleError})+'; cleanup='+$(if([string]::IsNullOrWhiteSpace($cleanupError)){'none'}else{$cleanupError}))
        }
    }
}catch{
    $primaryError = [string]$_.Exception.Message
}finally{
    $env:OLLAMA_MODELS = $oldModels
    $env:OLLAMA_HOST = $oldHost
    $env:STREET_ADVISORY_PORTABLE_OLLAMA_PATH = $oldPath
}

$passedCycles = @($cycles.ToArray() | Where-Object {$_.generationVerified -and $_.cleanupVerified}).Count
if([string]::IsNullOrWhiteSpace($primaryError) -and $passedCycles -eq $cycleCount){
    Write-Stage2Report -Status 'PASS' -Cycles $cycles.ToArray()
    Write-Host ''
    Write-Host 'STAGE2 PASS' -ForegroundColor Green
    Write-Host 'Three consecutive USB Ollama start -> 16K generate -> unload -> stop -> quiescence cycles passed.' -ForegroundColor Green
    Write-Host ('Report: '+$reportPath) -ForegroundColor DarkGray
    exit 0
}

if([string]::IsNullOrWhiteSpace($primaryError)){$primaryError='STAGE2_UNKNOWN_FAILURE'}
try{Write-Stage2Report -Status 'FAIL' -Cycles $cycles.ToArray() -ErrorMessage $primaryError}catch{}
Write-Host ''
Write-Host 'STAGE2 FAIL' -ForegroundColor Red
Write-Host $primaryError -ForegroundColor Red
Write-Host ('Report: '+$reportPath) -ForegroundColor DarkGray
exit 1
