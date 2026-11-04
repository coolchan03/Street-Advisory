[CmdletBinding()]
param([ValidateRange(3,60)][int]$RefreshSeconds=8,[switch]$Once)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PSScriptRoot)
if([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT -and
   [IO.Path]::GetPathRoot($root).ToUpperInvariant() -ne 'P:\'){
    throw 'STREET_WATCHER_P_ONLY_REQUIRED'
}
$operatorLog=Join-Path $root 'StreetAdvisoryData\logs\LATEST.txt'
$runtimeDir=Join-Path $root 'StreetAdvisoryData\runtime'
$supervisorLog=Join-Path $runtimeDir 'supervisor.log'
$heartbeat=Join-Path $runtimeDir 'controller-heartbeat.json'
$runHealth=Join-Path $runtimeDir 'RUN-HEALTH.md'
$session=Join-Path $root 'PortableDiagnostics\live-learning\STATUS.txt'
$startup=Join-Path $root 'PortableDiagnostics\startup\LATEST.txt'
function Show-StreetLearningStatus {
    if(-not $Once){Clear-Host}
    Write-Host ('STREET ADVISORY  |  LIVE LEARNING & REVIEW  |  '+(Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) -ForegroundColor Cyan
    Write-Host ('Drive: '+$root)
    Write-Host 'Workflow: Street researches -> Louis reviews -> Caine manages/accepts. No certification exam.' -ForegroundColor DarkCyan
    Write-Host ''
    if(Test-Path -LiteralPath $session -PathType Leaf){
        Get-Content -LiteralPath $session -Tail 9 -ErrorAction SilentlyContinue
    }else{Write-Host 'Waiting for live-learning launcher.' -ForegroundColor Yellow}
    Write-Host ''
    if(Test-Path -LiteralPath $heartbeat -PathType Leaf){
        try{
            $h=Get-Content -LiteralPath $heartbeat -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $phase=if($null -ne $h.PSObject.Properties['phase']){[string]$h.phase}else{'pending'}
            $health=if($null -ne $h.PSObject.Properties['health']){[string]$h.health}else{'pending'}
            $mode=if($null -ne $h.PSObject.Properties['mode']){[string]$h.mode}else{'unknown'}
            $time=if($null -ne $h.PSObject.Properties['updatedAt']){[string]$h.updatedAt}else{''}
            Write-Host ('CONTROLLER: mode='+$mode+'  phase='+$phase+'  health='+$health+'  update='+$time) -ForegroundColor Green
        }catch{Write-Host 'Controller heartbeat is being updated...' -ForegroundColor DarkYellow}
    }else{Write-Host 'Controller heartbeat not yet available.' -ForegroundColor DarkYellow}
    if(Test-Path -LiteralPath $runHealth -PathType Leaf){
        Write-Host ''
        Get-Content -LiteralPath $runHealth -Tail 11 -ErrorAction SilentlyContinue
    }
    Write-Host ''
    Write-Host 'RECENT ACTIVITY: learner / judge / manager' -ForegroundColor Cyan
    if(Test-Path -LiteralPath $operatorLog -PathType Leaf){
        Get-Content -LiteralPath $operatorLog -Tail 19 -ErrorAction SilentlyContinue
    }elseif(Test-Path -LiteralPath $startup -PathType Leaf){
        Get-Content -LiteralPath $startup -Tail 12 -ErrorAction SilentlyContinue
    }
    Write-Host ''
    Write-Host 'SUPERVISOR:' -ForegroundColor Cyan
    if(Test-Path -LiteralPath $supervisorLog -PathType Leaf){
        Get-Content -LiteralPath $supervisorLog -Tail 5 -ErrorAction SilentlyContinue
    }else{Write-Host 'Starting...'}
    if(-not $Once){
        Write-Host ''
        Write-Host ('Refreshing every '+$RefreshSeconds+' seconds. Ctrl+C closes this watcher ONLY.') -ForegroundColor DarkGray
        Write-Host 'To stop Street safely use STOP-STREET-ADVISORY.bat or dashboard Z/Q.' -ForegroundColor DarkGray
    }
}
do{
    Show-StreetLearningStatus
    if($Once){break}
    Start-Sleep -Seconds $RefreshSeconds
}while($true)
