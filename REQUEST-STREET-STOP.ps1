[CmdletBinding()]
param([switch]$NoPause)

$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\RuntimeTelemetry.ps1')){
    $path=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Stop helper component missing: '+$relative)}
    . $path
}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
$result=Request-StreetAdvisorySafeStop -GraceSeconds ([int]$releaseProfile.StopActiveTurnGraceSeconds)
Write-Host 'Stop requested for managed learning, regular research, Street-only web, and legacy-review loops.' -ForegroundColor Yellow
if($result.Requested){Write-Host ([string]$result.Detail) -ForegroundColor Yellow}
else{Write-Host ([string]$result.Detail) -ForegroundColor DarkGray}
Write-Host 'This stop request also reaches bounded OpenClaw preflight/search/fetch commands. Ollama and the OpenClaw gateway are not stopped; only Street Advisory-owned child request trees may be terminated after their grace period.' -ForegroundColor DarkGray
if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
