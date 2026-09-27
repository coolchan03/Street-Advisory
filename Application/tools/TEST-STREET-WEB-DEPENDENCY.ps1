[CmdletBinding()]
param([switch]$NoPause,[string]$JsonReportPath='')
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
. (Join-Path $PackRoot 'lib\ReleaseProfile.ps1')
. (Join-Path $PackRoot 'lib\AtomicFiles.ps1')
$releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version
$rows=New-Object 'System.Collections.Generic.List[object]'
function Add-Row([string]$Status,[string]$Name,[string]$Detail){$rows.Add([pscustomobject]@{status=$Status;name=$Name;detail=$Detail});$color=if($Status -eq 'PASS'){'Green'}else{'Red'};Write-Host ('['+$Status+'] '+$Name+' :: '+$Detail) -ForegroundColor $color}
Write-Host ('='*72)
Write-Host ('STREET ADVISORY v'+$releaseVersion+' - WEB SEARCH DEPENDENCY FOCUSED RETEST')
Write-Host 'No model inference and no real web request.'
Write-Host ('='*72)
try{
    Remove-Item Function:\Start-StreetPowerShellFile -ErrorAction SilentlyContinue
    . (Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1')
    if(-not(Get-Command Start-StreetPowerShellFile -CommandType Function -ErrorAction SilentlyContinue)){throw 'RuntimeTelemetry did not load Start-StreetPowerShellFile.'}
    Remove-Item Function:\Start-StreetPowerShellFile -ErrorAction SilentlyContinue
    . (Join-Path $PackRoot 'lib\OpenClawMemory.ps1')
    if(-not(Get-Command Start-StreetPowerShellFile -CommandType Function -ErrorAction SilentlyContinue)){throw 'OpenClawMemory fallback did not load Start-StreetPowerShellFile.'}
    $web=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-WEB-RESEARCH.ps1'),[Text.Encoding]::UTF8)
    $hostPos=$web.IndexOf("'lib\HostAdapter.ps1'")
    $telemetryPos=$web.IndexOf("'lib\RuntimeTelemetry.ps1'")
    if($hostPos -lt 0 -or $telemetryPos -lt 0 -or $hostPos -gt $telemetryPos){throw 'Web research does not explicitly load HostAdapter before RuntimeTelemetry.'}
    if($web -notmatch "'Start-StreetPowerShellFile'"){throw 'Web research startup contract does not verify Start-StreetPowerShellFile.'}
    Add-Row PASS 'Web-search host-process dependency' 'RuntimeTelemetry and OpenClawMemory self-load HostAdapter, and web research loads it before telemetry.'
}catch{Add-Row FAIL 'Web-search host-process dependency' ([string]$_.Exception.Message)}
$pass=@($rows|Where-Object status -eq 'PASS').Count;$fail=@($rows|Where-Object status -eq 'FAIL').Count
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) ('Street-v'+$releaseVersion+'-web-dependency.json')}
$report=[pscustomobject]@{schemaVersion=1;releaseVersion=$releaseVersion;scope='WEB_SEARCH_HOST_ADAPTER_DEPENDENCY';passCount=$pass;warnCount=0;failCount=$fail;results=@($rows|ForEach-Object{$_});liveModelChecks='NOT_RUN'}
Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 6
$textPath=[IO.Path]::ChangeExtension($JsonReportPath,'.txt');$lines=@(('STREET ADVISORY v'+$releaseVersion+' - WEB SEARCH DEPENDENCY FOCUSED RETEST'),'PASS='+$pass+' WARN=0 FAIL='+$fail,'')+@($rows|ForEach-Object{'['+$_.status+'] '+$_.name+' :: '+$_.detail});Write-StreetUtf8NoBom -Path $textPath -Text ($lines -join [Environment]::NewLine)
Write-Host ('SUMMARY: PASS='+$pass+' WARN=0 FAIL='+$fail)
Write-Host ('Report: '+$textPath)
if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
if($fail -gt 0){exit 1}else{exit 0}
