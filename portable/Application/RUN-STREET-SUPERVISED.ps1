[CmdletBinding()]
param(
    [ValidateSet('ManagedAll','DocumentsOnly','WebOnly')][string]$Mode='ManagedAll',
    [int]$BaseBackoffSeconds=30,
    [int]$MaxBackoffSeconds=900,
    [int]$MaxRestartsPerWindow=6,
    [int]$WindowMinutes=60,
    [int]$HealthyRunSeconds=3600,
    [switch]$Compact,
    [switch]$NoPause
)

# Long-run supervisor: relaunches the unattended learning controller after an unexpected non-zero exit,
# with capped exponential backoff, and refuses to flap. A clean exit (exit 0: operator Z/Q stop, -Once) ends supervision.
# Deterministic/fail-closed failures (configuration, state corruption, missing Python) are NOT retried because a restart cannot fix them.
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
if($BaseBackoffSeconds -lt 5){$BaseBackoffSeconds=5}
if($MaxBackoffSeconds -lt $BaseBackoffSeconds){$MaxBackoffSeconds=$BaseBackoffSeconds}
if($MaxRestartsPerWindow -lt 1){$MaxRestartsPerWindow=1}
if($WindowMinutes -lt 1){$WindowMinutes=1}

$stateHome=''
try{. (Join-Path $PackRoot 'lib\ReleaseProfile.ps1');$stateHome=[string](Get-StreetAdvisoryHome)}catch{}
$runtimeDir=if(-not [string]::IsNullOrWhiteSpace($stateHome)){Join-Path $stateHome 'runtime'}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI\runtime'}
try{New-Item -ItemType Directory -Path $runtimeDir -Force|Out-Null}catch{}
$fatalPath=Join-Path $runtimeDir 'UNATTENDED-FATAL-LATEST.txt'
$logPath=Join-Path $runtimeDir 'supervisor.log'

function Write-SupervisorLog([string]$Level,[string]$Text){
    $line=(Get-Date).ToString('o')+' ['+$Level+'] '+$Text
    try{
        if((Test-Path -LiteralPath $logPath -PathType Leaf) -and ((Get-Item -LiteralPath $logPath).Length -gt 2097152)){Move-Item -LiteralPath $logPath -Destination ($logPath+'.1') -Force}
        [System.IO.File]::AppendAllText($logPath,$line+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    }catch{}
    $color=if($Level -eq 'FAIL'){'Red'}elseif($Level -eq 'WARN'){'Yellow'}else{'Cyan'}
    try{Write-Host $line -ForegroundColor $color}catch{}
}

$nonRestartable='(?im)(?:^|\[FAIL\]\s+)(?:DETERMINISTIC_CONFIGURATION|STATE_CORRUPTION|STATE_UNRECOVERABLE|RETIREMENT_LEDGER_LOSS|PYTHON_PREREQUISITE|GOVERNED_LEARNING_TRANSPORT):|Deterministic runtime/configuration failure|Python 3\.10 or newer was not found|Stop requested|STREET_CONTROL_|An older/unlocked Street Advisory workflow|is already owned by another live controller'
$restartTimes=New-Object 'System.Collections.Generic.List[datetime]'
$consecutive=0
$exitCode=0
$unattended=Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1'
if(-not(Test-Path -LiteralPath $unattended -PathType Leaf)){Write-SupervisorLog FAIL 'RUN-STREET-UNATTENDED.ps1 is missing.';exit 2}
$powerShell=(Get-Process -Id $PID).Path
if([string]::IsNullOrWhiteSpace($powerShell)){$powerShell='powershell.exe'}
Write-SupervisorLog INFO ('Supervisor started: mode='+$Mode+' baseBackoff='+$BaseBackoffSeconds+'s maxBackoff='+$MaxBackoffSeconds+'s maxRestarts='+$MaxRestartsPerWindow+' per '+$WindowMinutes+' min.')

while($true){
    try{if(Test-Path -LiteralPath $fatalPath -PathType Leaf){Remove-Item -LiteralPath $fatalPath -Force -ErrorAction SilentlyContinue}}catch{}
    $startedAt=Get-Date
    $childArgs=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$unattended+'"'),'-Mode',$Mode,'-NoPause')
    if($Compact){$childArgs+='-Compact'}
    Write-SupervisorLog INFO 'Launching unattended controller.'
    # Wait on the controller process only (-Wait would also wait for surviving descendants such as the gateway); touch Handle so ExitCode is populated.
    $proc=Start-Process -FilePath $powerShell -ArgumentList $childArgs -NoNewWindow -PassThru
    $null=$proc.Handle
    $proc.WaitForExit()
    $exitCode=if($null -eq $proc.ExitCode){1}else{[int]$proc.ExitCode}
    $ranSeconds=[int]((Get-Date)-$startedAt).TotalSeconds
    if($exitCode -eq 0){Write-SupervisorLog INFO ('Controller exited cleanly after '+$ranSeconds+'s; supervision ends.');break}

    $fatalText=''
    try{if(Test-Path -LiteralPath $fatalPath -PathType Leaf){$fatalText=[System.IO.File]::ReadAllText($fatalPath,[System.Text.Encoding]::UTF8)}}catch{}
    $fatalFirstLine=($fatalText -split "`r?`n"|Select-Object -First 1)
    if(-not [string]::IsNullOrWhiteSpace($fatalText) -and ($fatalText -match $nonRestartable)){
        Write-SupervisorLog FAIL ('Controller exit '+$exitCode+' is fail-closed and will not be retried: '+$fatalFirstLine)
        $exitCode=2;break
    }

    if($ranSeconds -ge $HealthyRunSeconds){$consecutive=0;$restartTimes.Clear()}
    $consecutive++
    $now=Get-Date
    [void]$restartTimes.Add($now)
    $cutoff=$now.AddMinutes(-$WindowMinutes)
    [void]$restartTimes.RemoveAll([Predicate[datetime]]{param($t) $t -lt $cutoff})
    if($restartTimes.Count -gt $MaxRestartsPerWindow){
        Write-SupervisorLog FAIL ('Crash loop: '+$restartTimes.Count+' failures within '+$WindowMinutes+' minutes; supervisor stopping. Last: '+$fatalFirstLine)
        $exitCode=3;break
    }
    $delay=[int][Math]::Min([double]$MaxBackoffSeconds,[double]$BaseBackoffSeconds*[Math]::Pow(2,[Math]::Min(10,$consecutive-1)))
    Write-SupervisorLog WARN ('Controller exited '+$exitCode+' after '+$ranSeconds+'s (restart '+$restartTimes.Count+'/'+$MaxRestartsPerWindow+' in window). Restarting in '+$delay+'s. '+$fatalFirstLine)
    Start-Sleep -Seconds $delay
}

if($exitCode -ne 0 -and -not $NoPause){try{[void](Read-Host 'Press Enter to close')}catch{}}
exit $exitCode
