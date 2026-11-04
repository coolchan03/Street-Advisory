[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
if(-not $root.StartsWith('P:\',[StringComparison]::OrdinalIgnoreCase)){throw 'P_ONLY_TEST_REQUIRED'}
$code=Join-Path $root 'Application\RUN-STREET-SUPERVISED.ps1'
$t=$null;$e=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($code,[ref]$t,[ref]$e)
if(@($e).Count -gt 0){throw ('SUPERVISOR_PARSE: '+(@($e|ForEach-Object{$_.Message}) -join '; '))}
$f=@($ast.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Test-StreetSupervisorStartupStall'},$true))
if($f.Count -ne 1){throw 'WATCHDOG_HELPER_NOT_FOUND'}
Invoke-Expression ([string]$f[0].Extent.Text)
$testRoot=Join-Path $root ('PortableDiagnostics\maintenance-20261026-stalled-controller\watchdog-test-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($testRoot)|Out-Null
$file=Join-Path $testRoot 'heartbeat.json'
$start=[datetime]'2026-10-26T20:00:00Z'
$now=$start.AddMinutes(30)
function Write-TestHeartbeat([int]$ProcessId,[string]$Phase,[datetime]$HeartbeatUtc,[datetime]$ProcessStartUtc){
    [IO.File]::WriteAllText($file,([pscustomobject]@{
        schemaVersion=1;pid=$ProcessId;phase=$Phase;
        processStartUtc=$ProcessStartUtc.ToString('o');heartbeatUtc=$HeartbeatUtc.ToString('o')
    }|ConvertTo-Json -Compress),(New-Object Text.UTF8Encoding($false)))
}
try{
    Write-TestHeartbeat -ProcessId 4321 -Phase 'preflight' -HeartbeatUtc $start -ProcessStartUtc $start
    $stalled=Test-StreetSupervisorStartupStall -HeartbeatPath $file -ControllerPid 4321 -ControllerStartUtc $start -NowUtc $now -ThresholdSeconds 900
    if(-not $stalled.Stalled -or $stalled.Phase -ne 'preflight'){throw 'STALE_PREFLIGHT_NOT_DETECTED'}
    Write-Output 'STALE_PREFLIGHT_DETECTED_PASS'
    Write-TestHeartbeat -ProcessId 4321 -Phase 'cycle-running' -HeartbeatUtc $start -ProcessStartUtc $start
    $result=Test-StreetSupervisorStartupStall -HeartbeatPath $file -ControllerPid 4321 -ControllerStartUtc $start -NowUtc $now -ThresholdSeconds 900
    if($result.Stalled){throw 'ACTIVE_CYCLE_WRONGLY_INTERRUPTED'}
    Write-Output 'ACTIVE_MODEL_CYCLE_PROTECTED_PASS'
    Write-TestHeartbeat -ProcessId 4321 -Phase 'preflight' -HeartbeatUtc $now.AddSeconds(-5) -ProcessStartUtc $start
    $result=Test-StreetSupervisorStartupStall -HeartbeatPath $file -ControllerPid 4321 -ControllerStartUtc $start -NowUtc $now -ThresholdSeconds 900
    if($result.Stalled){throw 'FRESH_PREFLIGHT_WRONGLY_INTERRUPTED'}
    Write-TestHeartbeat -ProcessId 5555 -Phase 'preflight' -HeartbeatUtc $start -ProcessStartUtc $start
    $result=Test-StreetSupervisorStartupStall -HeartbeatPath $file -ControllerPid 4321 -ControllerStartUtc $start -NowUtc $now -ThresholdSeconds 900
    if($result.Stalled){throw 'FOREIGN_CONTROLLER_WRONGLY_INTERRUPTED'}
    Write-TestHeartbeat -ProcessId 4321 -Phase 'preflight' -HeartbeatUtc $start -ProcessStartUtc $start.AddHours(-2)
    $result=Test-StreetSupervisorStartupStall -HeartbeatPath $file -ControllerPid 4321 -ControllerStartUtc $start -NowUtc $now -ThresholdSeconds 900
    if($result.Stalled){throw 'REUSED_PROCESS_ID_WRONGLY_INTERRUPTED'}
    Write-Output 'STALE_WATCHDOG_IDENTITY_AND_FRESHNESS_PASS'
}finally{Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue}
