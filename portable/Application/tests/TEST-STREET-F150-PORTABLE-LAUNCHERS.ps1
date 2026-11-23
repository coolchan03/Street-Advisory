# F150 scoped offline tests. No real model, gateway, or host C: paths.
[CmdletBinding()]param([string]$PortableRoot='P:\AI Projects\Street Advisory')
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PortableRoot).TrimEnd('\')
if([IO.Path]::GetPathRoot($root) -ine 'P:\'){throw 'TEST_NON_P_ROOT'}
$script:checks=0
function Require-F150([bool]$ok,[string]$label){if(-not $ok){throw ('F150_LAUNCHER_TEST_FAILED '+$label)};$script:checks++}
$src=Join-Path $root 'Application\lib\PortableEphemeralOpenClaw.ps1'
$t=$null;$errors=$null
[void][Management.Automation.Language.Parser]::ParseFile($src,[ref]$t,[ref]$errors)
Require-F150 (@($errors).Count -eq 0) 'portable ephemeral source parse'
. $src
# Override ONLY session-root lookup in this short-lived isolated test process.
$script:mockSession=Join-Path $root 'PortableDiagnostics\repairs\v26.2-F150-20261122\mock-owner-scan'
function Initialize-StreetPortableShortHostRoot {return $script:mockSession}
function Get-StreetPortableEphemeralOpenClawSessionRoot {return $script:mockSession}
$result=Remove-StreetPortableAbandonedEphemeralOpenClawSessions -Manifest ([pscustomobject]@{portableInstanceId='fixture'}) -DeferDeletion -FastStartup
Require-F150 ([bool]$result.ScanDeferred) 'fast startup defers owner scans'
Require-F150 (-not [bool]$result.ActiveCountKnown) 'never claim active-count verified on fast path'
$blocked=$false
try{[void](Remove-StreetPortableAbandonedEphemeralOpenClawSessions -Manifest ([pscustomobject]@{portableInstanceId='fixture'}) -FastStartup)}catch{$blocked=($_.Exception.Message -match 'FAST_STARTUP_CANNOT_DELETE')}
Require-F150 $blocked 'fast path cannot delete old sessions'
$bats=@('START-STREET-PORTABLE.bat','RUN-STREET-OVERNIGHT-EXAM.bat','RUN-STREET-WEBONLY-LEARNING.bat','RUN-STREET-LIVE-LEARNING.bat','WATCH-STREET-LEARNING.bat','BACKUP-STREET-ESSENTIALS.bat','TEST-STREET-PORTABLE.bat','TEST-STREET-PORTABLE-CERTIFICATION.bat','TEST-STREET-STAGE5-CROSS-HOST.bat','TEST-STREET-STAGE6-FAILURE-RECOVERY.bat','STOP-STREET-ADVISORY.bat','CHECK-STREET-STATUS.bat')
foreach($bat in $bats){
    $p=Join-Path $root $bat
    Require-F150 (Test-Path -LiteralPath $p -PathType Leaf) ('root BAT exists '+$bat)
    $text=[IO.File]::ReadAllText($p)
    Require-F150 ($text -match '(?im)^@echo off' -and $text -match '(?im)^exit /b ') ('root BAT syntax '+$bat)
}
$backup=[IO.File]::ReadAllText((Join-Path $root 'BACKUP-STREET-ESSENTIALS.bat'))
Require-F150 ($backup -notmatch '(?i)USERPROFILE|\s/MIR\b' -and $backup -match '(?i)Street Advisory-Backups') 'backup stays P and nondeleting'
$overnight=[IO.File]::ReadAllText((Join-Path $root 'RUN-STREET-OVERNIGHT-EXAM.bat'))
Require-F150 ($overnight -match 'STREET_ADVISORY_EXAM_THEN_WEB=1') 'exam to web learning'
Require-F150 ($overnight -notmatch 'STREET_ADVISORY_UNATTENDED_LAUNCH=1') 'operator failures remain visible'
Require-F150 ($overnight -match 'STOP_RC=%ERRORLEVEL%') 'exam stop exit retained'
# Test F150's launcher invariants on any subsequent compatible release.
$profileText=[IO.File]::ReadAllText((Join-Path $root 'Application\lib\ReleaseProfile.ps1'))
$releaseMatch=[regex]::Match($profileText,"DisplayVersion\s*=\s*'v26\.(\d+)-F(\d+)'")
Require-F150 ($releaseMatch.Success -and [int]$releaseMatch.Groups[1].Value -ge 2 -and [int]$releaseMatch.Groups[2].Value -ge 150) 'release F150-compatible or newer'
Write-Output ('F150_LAUNCHER_STARTUP_PASS checks='+$script:checks)
