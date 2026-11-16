[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$appRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$portableRoot=[IO.Path]::GetFullPath((Join-Path $appRoot '..'))
$sessionLib=Join-Path $appRoot 'lib\PortableSession.ps1'
$dashboard=Join-Path $appRoot 'Street-Advisory-Dashboard.ps1'
$launcher=Join-Path $portableRoot 'START-STREET-PORTABLE.ps1'
foreach($path in @($sessionLib,$dashboard,$launcher)){
    $tokens=$null;$errors=$null
    [void][Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
    if(@($errors).Count -gt 0){throw ('POWERSHELL_PARSE_FAILED: '+$path)}
}
. $sessionLib
$url=Get-StreetPortableOpenClawDashboardUrl -Port 18790
if($url -cne 'http://127.0.0.1:18790/'){throw ('INCORRECT_PORTABLE_URL: '+$url)}
if((Get-StreetPortableOpenClawDashboardUrl -Port 19999) -cne 'http://127.0.0.1:19999/'){throw 'DYNAMIC_PORT_FAILED'}
$invalidRejected=$false
try{[void](Get-StreetPortableOpenClawDashboardUrl -Port 0)}catch{$invalidRejected=$true}
if(-not $invalidRejected){throw 'INVALID_PORT_ACCEPTED'}
$dashboardText=[IO.File]::ReadAllText($dashboard)
$launcherText=[IO.File]::ReadAllText($launcher)
if($dashboardText -notmatch 'Portable OpenClaw: READY on ' -or $dashboardText -notmatch 'Get-StreetPortableOpenClawDashboardUrl -Port 18790'){throw 'DASHBOARD_URL_DISPLAY_MISSING'}
if($launcherText -notmatch 'Portable OpenClaw: READY on ' -or $launcherText -notmatch 'Get-StreetPortableOpenClawDashboardUrl -Port 18790'){throw 'STARTUP_URL_DISPLAY_MISSING'}
$gateText=[IO.File]::ReadAllText((Join-Path $appRoot 'tools\RUN-STREET-PORTABLE-GATEWAY.ps1'))
if($gateText -notmatch 'gateway run --port \$Port --bind loopback --auth none'){throw 'GATEWAY_LOOPBACK_POLICY_CHANGED'}
if($url -match '[?#]' -or $url -match '0\.0\.0\.0'){throw 'UNSAFE_DISPLAY_URL'}
Write-Host ('[PASS] Portable OpenClaw URL: '+$url) -ForegroundColor Green
Write-Host '[PASS] Dashboard and launcher show a verified, loopback-only browser URL.' -ForegroundColor Green
Write-Host '[PASS] Invalid ports and accidental remote binding are guarded.' -ForegroundColor Green
exit 0
