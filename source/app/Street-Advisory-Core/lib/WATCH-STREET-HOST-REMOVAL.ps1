[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$PortableInstanceId,
    [string]$PortableRoot='',
    [string]$LibRoot='',
    [string]$SentinelPath='',
    [int]$LauncherProcessId=0,
    [int64]$LauncherStartTicks=0,
    [int]$PollSeconds=3,
    [int]$PostRemovalDeadlineSeconds=180,
    [switch]$SimulateRemovalNow,
    [switch]$NoBanner
)
# =====================================================================================
# Street Advisory F129 - Host removal wipe guardian
# -------------------------------------------------------------------------------------
# This script is launched into HOST memory by START-STREET-PORTABLE.ps1 while the USB
# appliance is still mounted. It loads the existing, already-audited Street portable
# libraries into its own process memory, then watches the USB identity. The instant the
# drive is gone it removes ONLY this appliance's disposable host residue under
# %LOCALAPPDATA%\StreetAdvisoryAI\work by calling the same ownership-gated,
# reparse-guarded scavengers the launcher itself uses. No new delete logic is defined
# here: every deletion is performed by the shipped helpers, so this watcher can never
# remove another application's files or arbitrary user directories.
#
# Because a program cannot execute from a drive that has already been removed, the
# guardian caches the library FUNCTIONS in RAM at startup. After that it touches the USB
# only to read the identity sentinel; that read failing IS the removal signal. If it
# cannot run in time (host powered off, process killed), the launcher's own clean-exit
# cleanup and the next-launch scavenge remain the backstops.
# =====================================================================================
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$script:StreetHostWatchBuild='v25.9-F129'

function Write-StreetHostWatchLine {
    param([Parameter(Mandatory=$true)][string]$Status,[Parameter(Mandatory=$true)][string]$Message)
    $safeMessage=([string]$Message -replace "[\r\n]+",' ').Trim()
    Write-Host ((Get-Date).ToString('o')+' ['+$Status+'] [host-removal-watch] '+$safeMessage)
}

if($PortableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){
    Write-StreetHostWatchLine -Status 'FAIL' -Message ('HOST_REMOVAL_WATCH_INVALID_INSTANCE_ID: '+$PortableInstanceId)
    exit 2
}

# ------------------------------------------------------------------------------------
# Resolve the library root while the USB is present and dot-source the exact ordered
# closure the launcher uses (through PortableEphemeralOpenClaw.ps1). These are pure
# function libraries, so loading them only defines functions in this process.
# ------------------------------------------------------------------------------------
if([string]::IsNullOrWhiteSpace($LibRoot)){
    if([string]::IsNullOrWhiteSpace($PortableRoot)){
        $LibRoot=[IO.Path]::GetFullPath($PSScriptRoot)
    }else{
        $candidateLib=[IO.Path]::GetFullPath((Join-Path (Join-Path $PortableRoot 'Application') 'lib'))
        if(Test-Path -LiteralPath $candidateLib -PathType Container){$LibRoot=$candidateLib}
        else{$LibRoot=[IO.Path]::GetFullPath($PSScriptRoot)}
    }
}
if(-not(Test-Path -LiteralPath $LibRoot -PathType Container)){
    Write-StreetHostWatchLine -Status 'FAIL' -Message ('HOST_REMOVAL_WATCH_LIBRARY_ROOT_MISSING: '+$LibRoot)
    exit 2
}
$orderedLibraries=@(
    'PathCompat.ps1','HostAdapter.ps1','PortableRuntime.ps1','ReleaseProfile.ps1',
    'AtomicFiles.ps1','ControllerLock.ps1','PortableSync.ps1','PortableSession.ps1',
    'PortableOpenClawCache.ps1','PortableEphemeralOpenClaw.ps1'
)
foreach($library in $orderedLibraries){
    $libraryPath=Join-Path $LibRoot $library
    if(-not(Test-Path -LiteralPath $libraryPath -PathType Leaf)){
        Write-StreetHostWatchLine -Status 'FAIL' -Message ('HOST_REMOVAL_WATCH_LIBRARY_MISSING: '+$libraryPath)
        exit 2
    }
    $libraryItem=Get-Item -LiteralPath $libraryPath -Force -ErrorAction Stop
    if(($libraryItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){
        Write-StreetHostWatchLine -Status 'FAIL' -Message ('HOST_REMOVAL_WATCH_LIBRARY_REPARSE_REFUSED: '+$libraryPath)
        exit 2
    }
    if([int64]$libraryItem.Length -gt 8388608){
        Write-StreetHostWatchLine -Status 'FAIL' -Message ('HOST_REMOVAL_WATCH_LIBRARY_OVERSIZED: '+$libraryPath)
        exit 2
    }
    . $libraryPath
}
foreach($requiredFunction in @('Remove-StreetPortableAbandonedEphemeralOpenClawSessions','Remove-StreetPortableAbandonedShortHostTempSessions','Get-StreetProcessIdentitySnapshot','Get-StreetPortableEphemeralOpenClawSessionRoot')){
    if(-not(Get-Command $requiredFunction -CommandType Function -ErrorAction SilentlyContinue)){
        Write-StreetHostWatchLine -Status 'FAIL' -Message ('HOST_REMOVAL_WATCH_HELPER_UNAVAILABLE: '+$requiredFunction)
        exit 2
    }
}

# The scavengers only need the identity to prove ownership. The full manifest never has
# to leave the USB for the wipe to run after removal.
$portableManifest=[pscustomobject]@{portableInstanceId=$PortableInstanceId}

if([string]::IsNullOrWhiteSpace($SentinelPath) -and -not[string]::IsNullOrWhiteSpace($PortableRoot)){
    $SentinelPath=[IO.Path]::GetFullPath((Join-Path $PortableRoot 'portable-runtime.json'))
}

function Test-StreetApplianceRemoved {
    # True when the intended appliance is no longer mounted at the sentinel path, or the
    # medium there now reports a different portableInstanceId (a different drive).
    if([string]::IsNullOrWhiteSpace($SentinelPath)){return $false}
    try{
        if(-not(Test-Path -LiteralPath $SentinelPath -PathType Leaf)){return $true}
        $raw=[System.IO.File]::ReadAllText($SentinelPath,[System.Text.Encoding]::UTF8)
        $parsed=$raw|ConvertFrom-Json -ErrorAction Stop
        if([string]$parsed.portableInstanceId -cne $PortableInstanceId){return $true}
        return $false
    }catch{
        # An unreadable sentinel means the medium is gone or unstable; treat as removed.
        return $true
    }
}

function Test-StreetLauncherAlive {
    if($LauncherProcessId -le 0){return $false}
    try{
        $snapshot=Get-StreetProcessIdentitySnapshot -ProcessId $LauncherProcessId
    }catch{
        return $false
    }
    if(-not[bool]$snapshot.Alive){return $false}
    if($LauncherStartTicks -gt 0 -and [int64]$snapshot.StartTicks -ne $LauncherStartTicks){return $false}
    return $true
}

function Invoke-StreetHostResidueScavengePass {
    # One ownership-gated pass over this appliance's disposable host residue. Each helper
    # removes only leaves whose owner.json proves this portableInstanceId and whose owner
    # process is provably gone; ambiguous, ownerless, or other-owner content is preserved.
    $removedTotal=0
    foreach($scavenger in @('Remove-StreetPortableAbandonedEphemeralOpenClawSessions','Remove-StreetPortableAbandonedShortHostTempSessions','Remove-StreetPortableAbandonedHostTempSessions')){
        if(-not(Get-Command $scavenger -CommandType Function -ErrorAction SilentlyContinue)){continue}
        try{
            $passRemoved=(& $scavenger -Manifest $portableManifest)
            if($null -ne $passRemoved){$removedTotal+=[int]$passRemoved}
        }catch{
            # A live file handle can make one leaf undeletable for a moment; report and
            # let the retry loop try again. This never widens what is eligible.
            Write-StreetHostWatchLine -Status 'WARN' -Message ($scavenger+': '+$_.Exception.Message)
        }
    }
    return $removedTotal
}

function Measure-StreetOwnedHostResidue {
    # Count residue leaves under this appliance's work base that still assert this
    # portableInstanceId, so the wipe loop knows whether more owned residue remains.
    $owned=0
    try{
        $sessionBase=Get-StreetPortableEphemeralOpenClawSessionRoot
        if(Test-Path -LiteralPath $sessionBase -PathType Container){
            foreach($dir in @(Get-ChildItem -LiteralPath $sessionBase -Directory -Force -ErrorAction SilentlyContinue)){
                if((Split-Path -Leaf $dir.FullName) -notmatch '^s-[0-9a-fA-F]{8}$'){continue}
                $ownerPath=Join-Path $dir.FullName 'owner.json'
                if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){continue}
                try{$owner=[System.IO.File]::ReadAllText($ownerPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}catch{continue}
                if([string]$owner.portableInstanceId -ceq $PortableInstanceId){$owned++}
            }
        }
    }catch{}
    $localApp=[string]$env:LOCALAPPDATA
    if(-not[string]::IsNullOrWhiteSpace($localApp)){
        $tempBase=[IO.Path]::GetFullPath((Join-Path $localApp 'StreetAdvisoryAI\work\T'))
        try{
            if(Test-Path -LiteralPath $tempBase -PathType Container){
                foreach($dir in @(Get-ChildItem -LiteralPath $tempBase -Directory -Force -ErrorAction SilentlyContinue)){
                    if((Split-Path -Leaf $dir.FullName) -notmatch '^t-[0-9a-fA-F]{8}$'){continue}
                    $ownerPath=Join-Path $dir.FullName '.street-portable-temp.json'
                    if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){continue}
                    try{$owner=[System.IO.File]::ReadAllText($ownerPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}catch{continue}
                    if([string]$owner.portableInstanceId -ceq $PortableInstanceId){$owned++}
                }
            }
        }catch{}
    }
    return $owned
}

function Invoke-StreetHostRemovalWipe {
    # Runs after removal is confirmed (or when simulating). Keeps scavenging until this
    # appliance's owned residue is gone or the deadline passes. The deadline exists only
    # to bound the wait for lingering child file handles to close after the drive left.
    Write-StreetHostWatchLine -Status 'RUNNING' -Message 'Appliance removal confirmed; wiping this appliance''s disposable host residue.'
    $deadline=(Get-Date).AddSeconds([Math]::Max(5,$PostRemovalDeadlineSeconds))
    $totalRemoved=0
    while($true){
        $totalRemoved+=(Invoke-StreetHostResidueScavengePass)
        $remaining=Measure-StreetOwnedHostResidue
        $launcherStillAlive=Test-StreetLauncherAlive
        if($remaining -le 0 -and -not $launcherStillAlive){break}
        if((Get-Date) -ge $deadline){
            Write-StreetHostWatchLine -Status 'WARN' -Message ('Removal wipe deadline reached with owned residue remaining='+[string]$remaining+'. Next Street launch on this host will scavenge it.')
            break
        }
        Start-Sleep -Seconds ([Math]::Max(1,[Math]::Min(5,$PollSeconds)))
    }
    $residual=Measure-StreetOwnedHostResidue
    if($residual -le 0){
        Write-StreetHostWatchLine -Status 'PASS' -Message ('Host residue wipe complete; removed leaves this pass='+[string]$totalRemoved+'; owned residue remaining=0.')
        return 0
    }
    Write-StreetHostWatchLine -Status 'WARN' -Message ('Host residue wipe finished with owned residue remaining='+[string]$residual+'.')
    return 3
}

if(-not $NoBanner){
    Write-StreetHostWatchLine -Status 'RUNNING' -Message ('Guardian '+$script:StreetHostWatchBuild+' resident; instance='+$PortableInstanceId+'; sentinel='+$SentinelPath+'; pollSeconds='+[string]$PollSeconds+'.')
}

if($SimulateRemovalNow){
    exit (Invoke-StreetHostRemovalWipe)
}

# ------------------------------------------------------------------------------------
# Session-long watch loop. Removal is checked BEFORE launcher liveness so that a yank is
# always classified as removal (wipe) rather than a clean exit.
# ------------------------------------------------------------------------------------
$loopInterval=[Math]::Max(1,[Math]::Min(15,$PollSeconds))
while($true){
    if(Test-StreetApplianceRemoved){
        exit (Invoke-StreetHostRemovalWipe)
    }
    if(-not (Test-StreetLauncherAlive)){
        # Launcher exited with the drive still present: normal shutdown or a crash whose
        # own cleanup ran. Do one safe ownership-gated pass to clear anything left behind
        # (removes only provably dead-owned leaves), then stand down. The next launch on
        # this host remains the backstop for anything not yet eligible.
        [void](Invoke-StreetHostResidueScavengePass)
        Write-StreetHostWatchLine -Status 'PASS' -Message 'Launcher exited with drive present; guardian standing down after a safe scavenge pass.'
        exit 0
    }
    Start-Sleep -Seconds $loopInterval
}
