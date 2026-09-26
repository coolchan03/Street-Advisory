[CmdletBinding()]
param([switch]$NoPause)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'

# =====================================================================================
# Street Advisory F129 - STAGE 7 host removal wipe certification
# -------------------------------------------------------------------------------------
# Proves that WATCH-STREET-HOST-REMOVAL.ps1, on a confirmed appliance removal, deletes
# THIS appliance's disposable host residue (%LOCALAPPDATA%\StreetAdvisoryAI\work) while
# preserving content it cannot prove it owns. The test never touches a real USB or the
# real LocalAppData: it redirects LOCALAPPDATA to a throwaway sandbox, fabricates owned
# and non-owned residue, runs the guardian in -SimulateRemovalNow mode, and asserts the
# ownership boundary held.
# =====================================================================================

# Support release-package execution (this file under core\tools) and the exported USB
# copy (this file at the appliance root beside Application\), matching Stage 6.
if((Split-Path -Leaf $PSScriptRoot) -ieq 'tools'){
    $coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}else{
    $candidate=Join-Path $PSScriptRoot 'Application'
    if(Test-Path -LiteralPath (Join-Path $candidate 'lib\WATCH-STREET-HOST-REMOVAL.ps1') -PathType Leaf){$coreRoot=[IO.Path]::GetFullPath($candidate)}
    else{throw 'STAGE7_CORE_ROOT_NOT_FOUND'}
}
$coreLib=Join-Path $coreRoot 'lib'
$watcher=Join-Path $coreLib 'WATCH-STREET-HOST-REMOVAL.ps1'
if(-not(Test-Path -LiteralPath $watcher -PathType Leaf)){throw ('STAGE7_WATCHER_MISSING: '+$watcher)}

$testInstanceId=([guid]::NewGuid().ToString('N')).ToLowerInvariant()
$foreignInstanceId=([guid]::NewGuid().ToString('N')).ToLowerInvariant()
$deadOwnerPid=2147483644  # A pid that cannot be a live process on Windows.
$sandbox=Join-Path ([IO.Path]::GetTempPath()) ('street-stage7-'+[guid]::NewGuid().ToString('N'))
$utf8=New-Object System.Text.UTF8Encoding($false)

function New-Stage7Dir{param([Parameter(Mandatory=$true)][string]$Path)[void][System.IO.Directory]::CreateDirectory($Path)}
function Write-Stage7File{param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Text)[System.IO.File]::WriteAllText($Path,$Text,$utf8)}
function Write-Stage7Json{param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Object)Write-Stage7File -Path $Path -Text (($Object|ConvertTo-Json -Depth 6))}

Write-Host '==============================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY F129 - STAGE 7 HOST REMOVAL WIPE CERTIFICATION' -ForegroundColor Cyan
Write-Host '==============================================================================' -ForegroundColor Cyan

$savedLocalAppData=[string]$env:LOCALAPPDATA
$scenarios=@()
try{
    $workBase=Join-Path $sandbox 'StreetAdvisoryAI\work'
    $openClawBase=Join-Path $workBase 'O'
    $tempBase=Join-Path $workBase 'T'
    New-Stage7Dir -Path $openClawBase
    New-Stage7Dir -Path $tempBase

    # 1) Owned OpenClaw session leaf, provably dead owner -> must be REMOVED.
    $ownedOpenClaw=Join-Path $openClawBase 's-aaaaaaaa'
    New-Stage7Dir -Path (Join-Path $ownedOpenClaw 'state')
    Write-Stage7File -Path (Join-Path $ownedOpenClaw 'state\session.log') -Text 'disposable openclaw working data'
    Write-Stage7Json -Path (Join-Path $ownedOpenClaw 'owner.json') -Object ([pscustomobject][ordered]@{schemaVersion=3;purpose='street-disposable-openclaw';createdAt=(Get-Date).ToString('o');sessionId='aaaaaaaa00000000';portableInstanceId=$testInstanceId;ownerPid=$deadOwnerPid;ownerStartTicks=1})

    # 2) Owned host TEMP leaf, provably dead owner -> must be REMOVED.
    $ownedTemp=Join-Path $tempBase 't-bbbbbbbb'
    New-Stage7Dir -Path $ownedTemp
    Write-Stage7File -Path (Join-Path $ownedTemp 'scratch.tmp') -Text 'temp scratch'
    Write-Stage7Json -Path (Join-Path $ownedTemp '.street-portable-temp.json') -Object ([pscustomobject][ordered]@{schemaVersion=2;portableInstanceId=$testInstanceId;sessionId='bbbbbbbb000000000000000000000000';hostName=[Environment]::MachineName;ownerPid=$deadOwnerPid;ownerStartTicks=1})

    # 3) Ownerless, non-empty OpenClaw-shaped leaf -> must be PRESERVED (ambiguous).
    $ownerlessOpenClaw=Join-Path $openClawBase 's-cccccccc'
    New-Stage7Dir -Path $ownerlessOpenClaw
    Write-Stage7File -Path (Join-Path $ownerlessOpenClaw 'unknown.dat') -Text 'not provably Street-owned'

    # 4) Foreign-owned OpenClaw leaf (different portableInstanceId) -> must be PRESERVED.
    $foreignOpenClaw=Join-Path $openClawBase 's-dddddddd'
    New-Stage7Dir -Path $foreignOpenClaw
    Write-Stage7File -Path (Join-Path $foreignOpenClaw 'state.log') -Text 'another appliance'
    Write-Stage7Json -Path (Join-Path $foreignOpenClaw 'owner.json') -Object ([pscustomobject][ordered]@{schemaVersion=3;purpose='street-disposable-openclaw';createdAt=(Get-Date).ToString('o');sessionId='dddddddd00000000';portableInstanceId=$foreignInstanceId;ownerPid=$deadOwnerPid;ownerStartTicks=1})

    # Redirect LOCALAPPDATA so the shipped scavengers operate only inside the sandbox,
    # then run the guardian's wipe path as a child that inherits this environment.
    $env:LOCALAPPDATA=$sandbox
    $powershell=Join-Path $PSHOME 'powershell.exe'
    & $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $watcher -PortableInstanceId $testInstanceId -LibRoot $coreLib -SimulateRemovalNow -NoBanner -PollSeconds 1 -PostRemovalDeadlineSeconds 20 | Out-Host
    $watcherExit=$LASTEXITCODE

    function Add-Stage7Scenario{param([string]$Name,[bool]$Ok,[string]$Detail)$script:scenarios+=[pscustomobject]@{name=$Name;status=$(if($Ok){'PASS'}else{'FAIL'});detail=$Detail}}
    Add-Stage7Scenario -Name 'guardian-exit-clean' -Ok ($watcherExit -eq 0) -Detail ('watcher exit code='+[string]$watcherExit)
    Add-Stage7Scenario -Name 'owned-openclaw-session-removed' -Ok (-not(Test-Path -LiteralPath $ownedOpenClaw)) -Detail $ownedOpenClaw
    Add-Stage7Scenario -Name 'owned-host-temp-removed' -Ok (-not(Test-Path -LiteralPath $ownedTemp)) -Detail $ownedTemp
    Add-Stage7Scenario -Name 'ownerless-leaf-preserved' -Ok (Test-Path -LiteralPath $ownerlessOpenClaw) -Detail $ownerlessOpenClaw
    Add-Stage7Scenario -Name 'foreign-owned-leaf-preserved' -Ok (Test-Path -LiteralPath $foreignOpenClaw) -Detail $foreignOpenClaw

    foreach($row in $scenarios){
        $fg=if([string]$row.status -ceq 'PASS'){'Green'}else{'Red'}
        Write-Host ('['+[string]$row.status+'] '+[string]$row.name+' - '+[string]$row.detail) -ForegroundColor $fg
    }
    $failed=@($scenarios|Where-Object{[string]$_.status -cne 'PASS'}).Count
    if($failed -gt 0){throw ('STAGE7_SCENARIOS_FAILED: '+[string]$failed+' failure(s).')}
    Write-Host ('STAGE7 PASS - '+[string]$scenarios.Count+' host-removal-wipe scenarios passed; owned residue wiped, unproven content preserved.') -ForegroundColor Green
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 0
}catch{
    Write-Host ('STAGE7 FAIL - '+$_.Exception.Message) -ForegroundColor Red
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 1
}finally{
    if([string]::IsNullOrWhiteSpace($savedLocalAppData)){Remove-Item Env:LOCALAPPDATA -ErrorAction SilentlyContinue}else{$env:LOCALAPPDATA=$savedLocalAppData}
    try{if(Test-Path -LiteralPath $sandbox){Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue}}catch{}
}
