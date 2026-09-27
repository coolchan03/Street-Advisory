[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Destination,
    [switch]$RefreshExisting,
    [switch]$IncludeOllamaModels,
    [switch]$ActiveModelsOnly,
    [switch]$IncludeOpenClawState,
    [switch]$AcknowledgeSensitiveState,
    [switch]$AutoBundleHostRuntimes,
    [switch]$IncludeVerifiedOpenClawBackup,
    [string]$PortableOllamaRuntime='',
    [string]$PortableOpenClawRuntime='',
    [string]$PortablePythonRuntime='',
    [string]$PortableNodeRuntime=''
)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
. (Join-Path $PackRoot 'lib\ReleaseProfile.ps1')
. (Join-Path $PackRoot 'lib\PathCompat.ps1')
. (Join-Path $PackRoot 'lib\AtomicFiles.ps1')
. (Join-Path $PackRoot 'lib\HostAdapter.ps1')
. (Join-Path $PackRoot 'lib\ControllerLock.ps1')
. (Join-Path $PackRoot 'lib\PortableRuntime.ps1')
. (Join-Path $PackRoot 'lib\PortableSync.ps1')
. (Join-Path $PackRoot 'lib\PortableUpgradeProtection.ps1')
. (Join-Path $PackRoot 'lib\PortableSession.ps1')
$requestedDest='';$stageDest=''
function Test-StreetPortableExistingDestination {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path)){return [pscustomobject]@{State='missing';Unknown=@();Detail='Destination does not exist yet.'}}
    $rootItem=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if(-not $rootItem.PSIsContainer){return [pscustomobject]@{State='unsafe';Unknown=@([string]$rootItem.Name);Detail='Destination exists but is not a directory.'}}
    $children=@(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)
    if($children.Count -eq 0){return [pscustomobject]@{State='empty';Unknown=@();Detail='Destination directory is empty.'}}
    $allowed=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach($name in @(
        'Application','StreetAdvisoryData','OpenClawState','PortableDiagnostics','OllamaModels','Runtime','OpenClawBackup','SyncConflicts','sync-reports','.portable-runtime',
        'HostProfile.json','START-STREET-PORTABLE.ps1','START-STREET-PORTABLE.bat','START-STREET-PORTABLE.sh','VERIFY-STREET-PORTABLE.ps1',
        'TEST-STREET-PORTABLE.ps1','TEST-STREET-PORTABLE.bat','TEST-STREET-STAGE5-CROSS-HOST.ps1','TEST-STREET-STAGE5-CROSS-HOST.bat','TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1','TEST-STREET-STAGE6-FAILURE-RECOVERY.bat','TEST-STREET-PORTABLE-CERTIFICATION.bat','SYNC-STREET-PORTABLE.ps1','SYNC-STREET-PORTABLE.sh','README-PORTABLE.txt',
        'portable-runtime.json','sync-baseline.json','EXPORT-COMPLETE.txt','portable-integrity.json','portable-integrity.sha256'
    )){[void]$allowed.Add($name)}
    $unknown=@($children|Where-Object{-not $allowed.Contains([string]$_.Name)}|ForEach-Object{[string]$_.Name})
    if($unknown.Count -gt 0){return [pscustomobject]@{State='unsafe';Unknown=$unknown;Detail=('Refusing to replace an unrelated non-empty directory; unrecognized item(s): '+($unknown -join ', '))}}
    $hasManifest=Test-Path -LiteralPath (Join-Path $Path 'portable-runtime.json') -PathType Leaf
    $hasApplication=Test-Path -LiteralPath (Join-Path $Path 'Application') -PathType Container
    $knownFootprints=@('Application','StreetAdvisoryData','OpenClawState','OllamaModels','Runtime','OpenClawBackup','START-STREET-PORTABLE.bat','portable-integrity.json')
    $hasFootprint=$false;foreach($name in $knownFootprints){if(Test-Path -LiteralPath (Join-Path $Path $name)){$hasFootprint=$true;break}}
    if($hasManifest -and $hasApplication){return [pscustomobject]@{State='ready';Unknown=@();Detail='Existing Street Advisory portable root recognized.'}}
    if($hasFootprint){return [pscustomobject]@{State='incomplete';Unknown=@();Detail='Incomplete Street Advisory portable export recognized; safe refresh can replace it after a new staged build verifies.'}}
    return [pscustomobject]@{State='unsafe';Unknown=@();Detail='REFRESH_DESTINATION_NOT_PORTABLE: Refusing to replace an unrelated non-empty directory.'}
}
function Get-StreetPortableExportPromotionJournalPath {
    param([Parameter(Mandatory=$true)][string]$RequestedDestination)
    $parent=Split-Path -Parent $RequestedDestination;$leaf=Split-Path -Leaf $RequestedDestination
    return (Join-Path $parent ('.'+$leaf+'.portable-export-promotion.json'))
}
function Get-StreetPortableAuthoritativeRefreshItems {
    # These items are the USB appliance's authoritative mutable state. U1 refresh
    # must preserve them byte-for-byte; U2/K is the deliberate knowledge merge path.
    return @('StreetAdvisoryData','OpenClawState','PortableDiagnostics','SyncConflicts','sync-reports','sync-baseline.json')
}
function Move-StreetPortableRefreshItem {
    param([Parameter(Mandatory=$true)][string]$SourceRoot,[Parameter(Mandatory=$true)][string]$DestinationRoot,[Parameter(Mandatory=$true)][string]$Name)
    $source=Join-Path $SourceRoot $Name;$destination=Join-Path $DestinationRoot $Name
    if(-not(Test-Path -LiteralPath $source)){return $false}
    if(Test-Path -LiteralPath $destination){
        $item=Get-Item -LiteralPath $destination -Force -ErrorAction Stop
        if($item.PSIsContainer){[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $DestinationRoot -Target $destination -Description 'staged replaceable mutable state');Remove-Item -LiteralPath $destination -Recurse -Force -ErrorAction Stop}
        else{Remove-Item -LiteralPath $destination -Force -ErrorAction Stop}
    }
    $sourceItem=Get-Item -LiteralPath $source -Force -ErrorAction Stop
    if($sourceItem.PSIsContainer){[IO.Directory]::Move($source,$destination)}else{[IO.File]::Move($source,$destination)}
    return $true
}
function Test-StreetPortablePromotedRootBasicIntegrity {
    param([Parameter(Mandatory=$true)][string]$Root)
    $manifest=Join-Path $Root 'portable-runtime.json';$inventory=Join-Path $Root 'portable-integrity.json';$sha=Join-Path $Root 'portable-integrity.sha256'
    foreach($path in @($manifest,$inventory,$sha)){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $false}}
    try{return ((Get-StreetPortableFileSha256 -Path $inventory) -ceq ([IO.File]::ReadAllText($sha,[Text.Encoding]::UTF8).Trim().ToLowerInvariant()))}catch{return $false}
}
function Repair-StreetPortableInterruptedExportPromotion {
    param([Parameter(Mandatory=$true)][string]$RequestedDestination)
    $requested=[IO.Path]::GetFullPath($RequestedDestination);$journalPath=Get-StreetPortableExportPromotionJournalPath -RequestedDestination $requested
    if(-not(Test-Path -LiteralPath $journalPath -PathType Leaf)){return [pscustomobject]@{Recovered=$false}}
    $journal=[IO.File]::ReadAllText($journalPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    if([int]$journal.schemaVersion -ne 1 -or -not([IO.Path]::GetFullPath([string]$journal.requestedDestination).Equals($requested,(Get-StreetPathComparison)))){throw 'Interrupted U1 promotion journal does not match the requested destination; refusing to guess.'}
    $stage=[IO.Path]::GetFullPath([string]$journal.stageDestination);$rollback=[IO.Path]::GetFullPath([string]$journal.rollbackPath)
    $parent=Split-Path -Parent $requested
    foreach($path in @($stage,$rollback)){[void](Assert-StreetPathWithinRoot -Root $parent -Path $path -Description 'U1 recovery path')}
    $requestedLeaf=Split-Path -Leaf $requested
    $stageLeaf=Split-Path -Leaf $stage;$rollbackLeaf=Split-Path -Leaf $rollback
    $expectedStagePrefix='.'+$requestedLeaf+'.StreetPortableBuild-'
    $expectedRollbackPrefix='.'+$requestedLeaf+'.StreetPortablePrevious-'
    if(-not $stageLeaf.StartsWith($expectedStagePrefix,[StringComparison]::OrdinalIgnoreCase) -or $stageLeaf.Substring($expectedStagePrefix.Length) -notmatch '^[0-9a-fA-F]{32}$'){throw 'U1_PROMOTION_RECOVERY_IDENTITY_MISMATCH: stage path is not owned by this appliance; recovery material retained.'}
    if(-not $rollbackLeaf.StartsWith($expectedRollbackPrefix,[StringComparison]::OrdinalIgnoreCase) -or $rollbackLeaf.Substring($expectedRollbackPrefix.Length) -notmatch '^[0-9a-fA-F]{32}$'){throw 'U1_PROMOTION_RECOVERY_IDENTITY_MISMATCH: rollback path is not owned by this appliance; recovery material retained.'}
    if([string]$journal.phase -eq 'new-root-activated' -and (Test-Path -LiteralPath $requested -PathType Container) -and (Test-StreetPortablePromotedRootBasicIntegrity -Root $requested)){
        if(Test-Path -LiteralPath $rollback -PathType Container){[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $parent -Target $rollback -Description 'completed U1 rollback root');Remove-Item -LiteralPath $rollback -Recurse -Force -ErrorAction Stop}
        if(Test-Path -LiteralPath $stage -PathType Container){[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $parent -Target $stage -Description 'completed U1 stage root');Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Stop}
        Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
        Write-Host 'U1 recovery: prior promotion had activated a verified new root; cleanup completed.' -ForegroundColor Green
        return [pscustomobject]@{Recovered=$true;Committed=$true}
    }
    # Roll back to the previous root. Any authoritative state already moved into
    # stage/new root is moved back before old-root restoration.
    if(Test-Path -LiteralPath $rollback -PathType Container){
        foreach($name in @(Get-StreetPortableAuthoritativeRefreshItems)){
            $old=Join-Path $rollback $name
            foreach($candidateRoot in @($requested,$stage)){
                if(-not(Test-Path -LiteralPath $old) -and (Test-Path -LiteralPath (Join-Path $candidateRoot $name))){[void](Move-StreetPortableRefreshItem -SourceRoot $candidateRoot -DestinationRoot $rollback -Name $name)}
            }
        }
        if(Test-Path -LiteralPath $requested -PathType Container){[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $parent -Target $requested -Description 'interrupted U1 new root');Remove-Item -LiteralPath $requested -Recurse -Force -ErrorAction Stop}
        if(Test-Path -LiteralPath $stage -PathType Container){[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $parent -Target $stage -Description 'interrupted U1 stage root');Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Stop}
        [IO.Directory]::Move($rollback,$requested)
    }elseif(-not(Test-Path -LiteralPath $requested -PathType Container)){
        throw 'Interrupted U1 promotion cannot find either the previous or active portable root; manual recovery is required.'
    }
    Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
    Write-Host 'U1 recovery: interrupted promotion rolled back to the previous portable appliance; portable-only learning was preserved.' -ForegroundColor Yellow
    return [pscustomobject]@{Recovered=$true;Committed=$false}
}
function Assert-StreetPortableReadyForRefresh {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $launcherLock=Join-Path $root '.portable-runtime\portable-launcher.lock.json'
    if(Test-Path -LiteralPath $launcherLock -PathType Leaf){
        $owner=Get-StreetControllerLockOwner -LockPath $launcherLock
        if($null -eq $owner -or -not(Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $owner)){throw 'U1_REFRESH_REQUIRES_CLEAN_BOUNDARY: portable launcher is active or ownership is ambiguous. Close portable Street first.'}
    }
    try{[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))}
    catch{throw ('U1_REFRESH_REQUIRES_CLEAN_BOUNDARY: '+$_.Exception.Message)}

    # The upgrade-restore journal is wholly USB-contained, so it is safe to repair
    # here before refresh. Host-local session/cache journals are different: the
    # normal launcher must recover them on the host that owns their local state.
    [void](Repair-StreetPortableInterruptedUpgradeRestore -PortableRoot $PortableRoot)
    $pending=@(
        '.portable-runtime\portable-session-active.json',
        '.portable-runtime\openclaw-local-active.json',
        '.portable-runtime\portable-state-commit.json',
        '.portable-runtime\openclaw-local-commit.json',
        '.portable-runtime\openclaw-config-commit.json',
        'PortableDiagnostics\session\ACTIVE.json'
    )
    foreach($relative in $pending){
        $candidate=Join-Path $root $relative
        if(Test-Path -LiteralPath $candidate){throw ('U1_REFRESH_PENDING_RECOVERY: '+$relative+' is still present. Launch this portable appliance on the owning host, allow recovery/commit to finish, shut down to SAFE-TO-REMOVE, then retry U1. U1 will not discard pending recovery coordination.')}
    }
    return $true
}

function Preserve-StreetPortableAuthoritativeStateForRefresh {
    param([Parameter(Mandatory=$true)][string]$PreviousRoot,[Parameter(Mandatory=$true)][string]$StageRoot,[Parameter(Mandatory=$true)]$Journal,[Parameter(Mandatory=$true)][string]$JournalPath)
    $moved=New-Object 'System.Collections.Generic.List[string]'
    foreach($name in @(Get-StreetPortableAuthoritativeRefreshItems)){
        if(Move-StreetPortableRefreshItem -SourceRoot $PreviousRoot -DestinationRoot $StageRoot -Name $name){[void]$moved.Add($name);$Journal.movedItems=@($moved.ToArray());$Journal.phase=('state-moved-'+$name);Write-StreetJsonAtomic -Path $JournalPath -Object $Journal -Depth 8}
    }
    return @($moved.ToArray())
}
function Promote-StreetPortableStagedExport {
    param(
        [Parameter(Mandatory=$true)][string]$StageDestination,
        [Parameter(Mandatory=$true)][string]$RequestedDestination,
        [Parameter(Mandatory=$true)][ValidateSet('missing','empty','ready','incomplete')][string]$ExistingState,
        [switch]$PreserveAuthoritativeState
    )
    $requested=[IO.Path]::GetFullPath($RequestedDestination);$stage=[IO.Path]::GetFullPath($StageDestination)
    $parent=Split-Path -Parent $requested;$leaf=Split-Path -Leaf $requested
    $rollbackPath=Join-Path $parent ('.'+$leaf+'.StreetPortablePrevious-'+[guid]::NewGuid().ToString('N'))
    $journalPath=Get-StreetPortableExportPromotionJournalPath -RequestedDestination $requested
    if(Test-Path -LiteralPath $journalPath -PathType Leaf){throw 'An unresolved U1 promotion journal exists; recovery must complete before another promotion.'}
    $journal=[pscustomobject][ordered]@{schemaVersion=1;requestedDestination=$requested;stageDestination=$stage;rollbackPath=$rollbackPath;preserveAuthoritativeState=[bool]$PreserveAuthoritativeState;movedItems=@();phase='prepared';createdAt=(Get-Date).ToString('o')}
    Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8
    $removedEmpty=$false
    try{
        if(Test-Path -LiteralPath $requested){
            if($ExistingState -eq 'empty'){[IO.Directory]::Delete($requested,$false);$removedEmpty=$true}
            else{[IO.Directory]::Move($requested,$rollbackPath);$journal.phase='old-root-moved';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8}
        }
        if($PreserveAuthoritativeState -and (Test-Path -LiteralPath $rollbackPath -PathType Container)){
            [void](Preserve-StreetPortableAuthoritativeStateForRefresh -PreviousRoot $rollbackPath -StageRoot $stage -Journal $journal -JournalPath $journalPath)
            $journal.phase='state-preserved';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8
        }
        [IO.Directory]::Move($stage,$requested)
        $journal.phase='new-root-activated';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8
        if(-not(Test-StreetPortablePromotedRootBasicIntegrity -Root $requested)){throw 'Promoted U1 root failed final inventory checksum verification.'}
        if(Test-Path -LiteralPath $rollbackPath -PathType Container){[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $parent -Target $rollbackPath -Description 'successful U1 rollback root');Remove-Item -LiteralPath $rollbackPath -Recurse -Force -ErrorAction Stop}
        Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
    }catch{
        $promotionError=$_.Exception.Message
        try{[void](Repair-StreetPortableInterruptedExportPromotion -RequestedDestination $requested)}catch{$promotionError+=' | U1 recovery error: '+$_.Exception.Message}
        if($removedEmpty -and -not(Test-Path -LiteralPath $requested)){[void](New-Item -ItemType Directory -Path $requested -Force)}
        throw ('Portable staged promotion failed; recovery was attempted and portable-only learning is never intentionally replaced by host state. '+$promotionError)
    }
}
if($IncludeOpenClawState -and -not $AcknowledgeSensitiveState){throw 'Cloning OpenClaw state can copy credentials, private memory, and inline secrets. Use -AcknowledgeSensitiveState only for your own protected portable drive; use knowledge-only sync for a separate Pi.'}
if($IncludeVerifiedOpenClawBackup -and -not $IncludeOpenClawState){throw '-IncludeVerifiedOpenClawBackup requires -IncludeOpenClawState.'}
$autoTempRoot=''
$openClawGatewayWasHealthy=$false;$openClawGatewayStopped=$false;$openClawBackupArchive='';$openClawCommandPath=''
if($AutoBundleHostRuntimes){
    if(-not $AcknowledgeSensitiveState){throw 'Fully portable creation includes private OpenClaw state and credentials. Re-run only after explicitly acknowledging sensitive-state handling.'}
    $IncludeOpenClawState=$true;$IncludeOllamaModels=$true;$IncludeVerifiedOpenClawBackup=$true
    if(-not $PSBoundParameters.ContainsKey('ActiveModelsOnly')){$ActiveModelsOnly=$true}
}
if(Get-Command Get-StreetWorkflowLockOwner -CommandType Function -ErrorAction SilentlyContinue){
    $workflowOwner=Get-StreetWorkflowLockOwner
    if($null -ne $workflowOwner){throw ('Portable export refused while a Street Advisory workflow is active: PID='+[string]$workflowOwner.pid+'; mode='+[string]$workflowOwner.mode+'.')}
}
if($ActiveModelsOnly -and -not $IncludeOllamaModels){throw '-ActiveModelsOnly requires -IncludeOllamaModels.'}
$exportLock=Enter-StreetWorkflowLock -Mode 'portable-export' -ControllerName 'Street portable export'
try{
if($AutoBundleHostRuntimes){
    $PortableOllamaRuntime=Get-StreetPortableInstalledOllamaRuntimeRoot
    $PortableNodeRuntime=Get-StreetPortableInstalledNodeRuntimeRoot
    $PortablePythonRuntime=Get-StreetPortableInstalledPythonRuntimeRoot
    $autoTempRoot=Join-Path ([IO.Path]::GetTempPath()) ('StreetPortableF4-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $autoTempRoot -Force|Out-Null
    $openClawStage=New-StreetPortableOpenClawRuntimeStage -StageRoot (Join-Path $autoTempRoot 'OpenClawRuntime')
    $PortableOpenClawRuntime=[string]$openClawStage.Root
}
$requestedDest=[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Destination))
[void](Repair-StreetPortableInterruptedExportPromotion -RequestedDestination $requestedDest)
$existingDestination=Test-StreetPortableExistingDestination -Path $requestedDest
$preserveExistingAuthoritativeState=([bool]$RefreshExisting -and [string]$existingDestination.State -eq 'ready')
$existingPortableManifest=$null
if($preserveExistingAuthoritativeState){
    $existingPortableManifest=Read-StreetJsonBounded -Path (Join-Path $requestedDest 'portable-runtime.json') -MaximumBytes 262144 -Description 'existing portable runtime manifest'
    [void](Assert-StreetPortableReadyForRefresh -PortableRoot $requestedDest)
    Write-Host 'U1 refresh: existing USB-authoritative Street/OpenClaw state will be preserved; portable-only learning will not be replaced by laptop state.' -ForegroundColor Cyan
}
if([string]$existingDestination.State -eq 'unsafe'){throw ('REFRESH_DESTINATION_NOT_PORTABLE: '+[string]$existingDestination.Detail)}
if([string]$existingDestination.State -in @('ready','incomplete') -and -not $RefreshExisting){throw ('Destination already contains Street Advisory portable data. Re-run with -RefreshExisting to replace it transactionally after the new build verifies.')}
$requestedParent=Split-Path -Parent $requestedDest
if([string]::IsNullOrWhiteSpace($requestedParent)){throw 'Portable destination must have a parent directory.'}
if(-not(Test-Path -LiteralPath $requestedParent -PathType Container)){New-Item -ItemType Directory -Path $requestedParent -Force|Out-Null}
$requestedLeaf=Split-Path -Leaf $requestedDest
$stageDest=Join-Path $requestedParent ('.'+$requestedLeaf+'.StreetPortableBuild-'+[guid]::NewGuid().ToString('N'))
$dest=$stageDest

function Test-PortablePathOverlap {
    param([string]$Source,[string]$DestinationPath)
    if([string]::IsNullOrWhiteSpace($Source)){return $false}
    $sourceFull=[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Source)).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $destinationFull=[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($DestinationPath)).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    if($sourceFull.Equals($destinationFull,(Get-StreetPathComparison))){return $true}
    $sourcePrefix=$sourceFull+[System.IO.Path]::DirectorySeparatorChar
    $destinationPrefix=$destinationFull+[System.IO.Path]::DirectorySeparatorChar
    return ($sourceFull.StartsWith($destinationPrefix,(Get-StreetPathComparison)) -or $destinationFull.StartsWith($sourcePrefix,(Get-StreetPathComparison)))
}

function Test-PortableTransientRelativePath {
    param([string]$RelativePath,[ValidateSet('street','openclaw')][string]$Kind)
    $normalized=([string]$RelativePath).Replace('\','/').Trim('/')
    $segments=@($normalized -split '/')
    foreach($segment in $segments){
        $name=([string]$segment).ToLowerInvariant()
        if($Kind -eq 'street' -and $name -in @('dashboard','runtime','tmp','temp')){return $true}
        if($Kind -eq 'openclaw' -and $name -in @('logs','log','tmp','temp','cache','caches','runtime','sessions','node_modules')){return $true}
    }
    # OpenClaw's npm project/package tree is generated machine-local runtime state.
    # Exclude it before reparse checks so ordinary npm junctions do not block a
    # portable export; durable config/workspace/knowledge links remain forbidden.
    if($Kind -eq 'openclaw' -and $segments.Count -gt 0 -and ([string]$segments[0]).ToLowerInvariant() -eq 'npm'){return $true}
    # OpenClaw's plugin-skills directory is a generated publication surface for
    # plugin-shipped skills. Its links are rebuilt from installed/enabled plugins,
    # so they are excluded before reparse checks rather than copied as durable state.
    if($Kind -eq 'openclaw' -and $segments.Count -gt 0 -and ([string]$segments[0]).ToLowerInvariant() -eq 'plugin-skills'){return $true}
    $leaf=if($segments.Count -gt 0){[string]$segments[$segments.Count-1]}else{''}
    if($Kind -eq 'street' -and $leaf -in @('unattended.lock.json','STOP-UNATTENDED.txt')){return $true}
    if($leaf -match '(?i)\.(pid|lock|sock)$'){return $true}
    return $false
}

function Get-PortableDurableTreeItems {
    param([string]$Source,[ValidateSet('street','openclaw')][string]$Kind)
    $sourceFull=[System.IO.Path]::GetFullPath($Source).TrimEnd([char[]]@('\','/'))
    $rootItem=Get-Item -LiteralPath $sourceFull -Force -ErrorAction Stop
    if(($rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Portable export refuses reparse-point source item: '+$rootItem.FullName)}
    $queue=New-Object 'System.Collections.Generic.Queue[string]'
    $files=New-Object 'System.Collections.Generic.List[object]'
    $queue.Enqueue($sourceFull)
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        foreach($sourceItem in @(Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)){
            $relative=$sourceItem.FullName.Substring($sourceFull.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
            if(Test-PortableTransientRelativePath -RelativePath $relative -Kind $Kind){continue}
            if(($sourceItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Portable export refuses reparse-point source item: '+$sourceItem.FullName)}
            if($sourceItem.PSIsContainer){$queue.Enqueue([string]$sourceItem.FullName)}else{$files.Add($sourceItem)}
        }
    }
    return @($files|ForEach-Object{$_})
}

function Copy-PortableFilteredTree {
    param([string]$Source,[string]$Destination,[ValidateSet('street','openclaw')][string]$Kind)
    if(-not(Test-Path -LiteralPath $Source -PathType Container)){return}
    $sourceFull=[System.IO.Path]::GetFullPath($Source).TrimEnd([char[]]@('\','/'))
    New-Item -ItemType Directory -Path $Destination -Force|Out-Null
    foreach($file in @(Get-PortableDurableTreeItems -Source $sourceFull -Kind $Kind)){
        $relative=$file.FullName.Substring($sourceFull.Length).TrimStart([char[]]@('\','/'))
        $target=Join-Path $Destination $relative
        $parent=Split-Path -Parent $target;if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
    }
}

$streetHome=Get-StreetAdvisoryHome
$openclawSource=if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_STATE_DIR)){[System.IO.Path]::GetFullPath([string]$env:OPENCLAW_STATE_DIR)}else{Join-Path (Get-StreetHostHomeDirectory) '.openclaw'}
$openclawConfigSource=if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_CONFIG_PATH)){[System.IO.Path]::GetFullPath([string]$env:OPENCLAW_CONFIG_PATH)}else{$activeConfig=Join-Path $openclawSource 'openclaw.active.json';if(Test-Path -LiteralPath $activeConfig -PathType Leaf){$activeConfig}else{Join-Path $openclawSource 'openclaw.json'}}
$ollamaSource=if(-not[string]::IsNullOrWhiteSpace([string]$env:OLLAMA_MODELS)){[System.IO.Path]::GetFullPath([string]$env:OLLAMA_MODELS)}else{Join-Path (Join-Path (Get-StreetHostHomeDirectory) '.ollama') 'models'}
$overlapSources=New-Object 'System.Collections.Generic.List[string]'
$overlapSources.Add([string]$PackRoot);$overlapSources.Add([string]$streetHome)
if($IncludeOpenClawState){$overlapSources.Add([string]$openclawSource);$overlapSources.Add([string]$openclawConfigSource)}
if($IncludeOllamaModels){$overlapSources.Add([string]$ollamaSource)}
if(-not[string]::IsNullOrWhiteSpace($PortableOllamaRuntime)){$overlapSources.Add([string]$PortableOllamaRuntime)}
if(-not[string]::IsNullOrWhiteSpace($PortableOpenClawRuntime)){$overlapSources.Add([string]$PortableOpenClawRuntime)}
foreach($extra in @($PortablePythonRuntime,$PortableNodeRuntime)){if($extra){$overlapSources.Add([string]$extra)}}
foreach($sourceTree in $overlapSources){foreach($candidateDest in @($requestedDest,$stageDest)){if(Test-PortablePathOverlap -Source $sourceTree -DestinationPath $candidateDest){throw ('Portable export destination overlaps source tree: '+[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($sourceTree)))}}}

# Prepared Python/Node are optional, but when supplied they must be complete
# standalone folders. Do not copy a venv tied to an absolute interpreter path.
if($PortablePythonRuntime){
    if(Test-Path -LiteralPath (Join-Path $PortablePythonRuntime 'pyvenv.cfg')){throw 'A Python virtual environment is not a relocatable runtime. Supply a prepared standalone Python directory.'}
    $pythonExe=Join-Path $PortablePythonRuntime 'python.exe'
    if(-not(Test-Path -LiteralPath $pythonExe -PathType Leaf)){throw 'Prepared Windows Python runtime must contain python.exe at its root.'}
    & $pythonExe -c 'import sys, pymupdf; sys.exit(0 if sys.version_info >= (3,10) else 1)' | Out-Host
    if($LASTEXITCODE -ne 0){throw 'Prepared Python requires Python 3.10+ and PyMuPDF. No packages were downloaded or installed.'}
}
if($PortableNodeRuntime -and -not(Test-Path -LiteralPath (Join-Path $PortableNodeRuntime 'node.exe') -PathType Leaf)){throw 'Prepared Windows Node runtime must contain node.exe at its root.'}
if($IncludeOpenClawState -and $IncludeVerifiedOpenClawBackup){
    $ocCommand=Get-Command openclaw -CommandType Application,ExternalScript -ErrorAction SilentlyContinue|Select-Object -First 1
    if($null -eq $ocCommand){throw 'OpenClaw command is required to create a verified portable state backup.'}
    $openClawCommandPath=if($null -ne $ocCommand.PSObject.Properties['Path'] -and -not[string]::IsNullOrWhiteSpace([string]$ocCommand.Path)){[string]$ocCommand.Path}else{[string]$ocCommand.Source}
    $statusProbe=Invoke-StreetPortableCommandCapture -FilePath $openClawCommandPath -Arguments @('gateway','status','--require-rpc','--json') -TimeoutSeconds 30
    $openClawGatewayWasHealthy=[bool]$statusProbe.Success
    $stopResult=Invoke-StreetPortableCommandCapture -FilePath $openClawCommandPath -Arguments @('gateway','stop','--force','--json') -TimeoutSeconds 90
    if(-not $stopResult.Success){throw ('OpenClaw Gateway could not be stopped safely before backup/state capture: '+[string]$stopResult.Output)}
    $openClawGatewayStopped=$true
    if([string]::IsNullOrWhiteSpace($autoTempRoot)){
        $autoTempRoot=Join-Path ([IO.Path]::GetTempPath()) ('StreetPortableF4-'+[guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $autoTempRoot -Force|Out-Null
    }
    $backupTempRoot=Join-Path $autoTempRoot 'OpenClawBackup'
    New-Item -ItemType Directory -Path $backupTempRoot -Force|Out-Null
    $backupResult=Invoke-StreetPortableCommandCapture -FilePath $openClawCommandPath -Arguments @('backup','create','--output',$backupTempRoot,'--verify','--json') -TimeoutSeconds 600
    if(-not $backupResult.Success){throw ('Verified OpenClaw backup failed; portable state was not accepted. '+[string]$backupResult.Output)}
    $backupFiles=@(Get-ChildItem -LiteralPath $backupTempRoot -File -Filter '*.tar.gz' -ErrorAction SilentlyContinue|Sort-Object LastWriteTimeUtc -Descending)
    if($backupFiles.Count -ne 1){throw ('Verified OpenClaw backup did not produce exactly one .tar.gz archive in '+$backupTempRoot+'.')}
    $openClawBackupArchive=[string]$backupFiles[0].FullName
}

$estimatedBytes=[int64]0;$largestFile=[int64]0
$selectedModels=@()
if($IncludeOllamaModels -and $ActiveModelsOnly){
    $releaseForModels=Get-StreetAdvisoryReleaseProfile
    $selectedModels=@(@([string]$releaseForModels.OllamaRuntimeTag) | Select-Object -Unique)
}
$capacityFiles=New-Object 'System.Collections.Generic.List[object]'
foreach($f in @(Get-StreetPortableRegularFiles -Root $PackRoot)){$capacityFiles.Add($f)}
if(-not $preserveExistingAuthoritativeState -and (Test-Path -LiteralPath $streetHome -PathType Container)){foreach($f in @(Get-PortableDurableTreeItems -Source $streetHome -Kind street)){$capacityFiles.Add($f)}}
if(-not $preserveExistingAuthoritativeState -and $IncludeOpenClawState){foreach($f in @(Get-PortableDurableTreeItems -Source $openclawSource -Kind openclaw)){$capacityFiles.Add($f)}}
foreach($extra in @($PortablePythonRuntime,$PortableNodeRuntime,$PortableOllamaRuntime,$PortableOpenClawRuntime)){if($extra){foreach($f in @(Get-StreetPortableRegularFiles -Root $extra)){$capacityFiles.Add($f)}}}
if(-not[string]::IsNullOrWhiteSpace($openClawBackupArchive)){$capacityFiles.Add((Get-Item -LiteralPath $openClawBackupArchive -Force -ErrorAction Stop))}
if($IncludeOllamaModels -and $ActiveModelsOnly){
    $pythonCommand=Get-StreetPythonCommand
    $previewArgs=@($pythonCommand.Prefix)+@((Join-Path $PSScriptRoot 'ollama_store_subset.py'),'--source',$ollamaSource,'--destination',(Join-Path $dest 'OllamaModels'),'--preview')
    foreach($modelName in $selectedModels){$previewArgs+=@('--model',$modelName)}
    $previewOutput=& ([string]$pythonCommand.Path) @previewArgs
    if($LASTEXITCODE -ne 0){throw 'Active-model capacity preview failed. No destination was created.'}
    $closure=($previewOutput -join [Environment]::NewLine)|ConvertFrom-Json
    $estimatedBytes+=[int64]$closure.bytes;$largestFile=[int64]$closure.largestFileBytes
}elseif($IncludeOllamaModels){foreach($f in @(Get-StreetPortableRegularFiles -Root $ollamaSource)){$capacityFiles.Add($f)}}
foreach($f in $capacityFiles){$estimatedBytes+=[int64]$f.Length;$largestFile=[math]::Max($largestFile,[int64]$f.Length)}
[void](Assert-StreetPortableDestinationCapacity -Destination $requestedDest -RequiredBytes $estimatedBytes -LargestFileBytes $largestFile)
$capacityFiles.Clear()

New-Item -ItemType Directory -Path $dest -Force|Out-Null
[void](Test-StreetPortableDestinationWriteSafety -Destination $dest)
$app=Join-Path $dest 'Application';$data=Join-Path $dest 'StreetAdvisoryData';$oc=Join-Path $dest 'OpenClawState';$models=Join-Path $dest 'OllamaModels';$runtimeRoot=Join-Path $dest 'Runtime';$openClawBackupRoot=Join-Path $dest 'OpenClawBackup'
Copy-Item -LiteralPath $PackRoot -Destination $app -Recurse -Force
if($preserveExistingAuthoritativeState){
    New-Item -ItemType Directory -Path $data -Force|Out-Null
    New-Item -ItemType Directory -Path $oc -Force|Out-Null
    Write-Host 'U1 refresh: skipping host Street/OpenClaw state copy; the USB authoritative state will be moved into the verified stage during promotion.' -ForegroundColor DarkCyan
}else{
    Copy-PortableFilteredTree -Source $streetHome -Destination $data -Kind street
    [void](Rebase-StreetPortableSyncTreeForDestination -Root $data -SourceRoot $streetHome -DestinationRoot (Join-Path $requestedDest 'StreetAdvisoryData') -Scope street)
    if($IncludeOpenClawState){
        if(-not(Test-Path -LiteralPath $openclawSource -PathType Container)){throw ('OpenClaw state directory not found: '+$openclawSource)}
        if(-not(Test-Path -LiteralPath $openclawConfigSource -PathType Leaf)){throw ('OpenClaw config file not found: '+$openclawConfigSource)}
        Copy-PortableFilteredTree -Source $openclawSource -Destination $oc -Kind openclaw
        Copy-Item -LiteralPath $openclawConfigSource -Destination (Join-Path $oc 'openclaw.json') -Force
        [void](Rebase-StreetPortableSyncTreeForDestination -Root $oc -SourceRoot $openclawSource -DestinationRoot (Join-Path $requestedDest 'OpenClawState') -Scope openclaw)
        $portableConfigPath=Join-Path $oc 'openclaw.json'
        $portableConfig=[System.IO.File]::ReadAllText($portableConfigPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json
        $portableConfig=Update-StreetPortableOpenClawConfigPaths -Config $portableConfig -SourceStateRoot $openclawSource -PortableStateRoot (Join-Path $requestedDest 'OpenClawState') -SourceStreetRoot $streetHome -PortableStreetRoot (Join-Path $requestedDest 'StreetAdvisoryData') -RequireContainedPaths
        Write-StreetJsonAtomic -Path $portableConfigPath -Object $portableConfig -Depth 64
    }else{New-Item -ItemType Directory -Path $oc -Force|Out-Null}
}
if(-not[string]::IsNullOrWhiteSpace($openClawBackupArchive)){
    New-Item -ItemType Directory -Path $openClawBackupRoot -Force|Out-Null
    Copy-Item -LiteralPath $openClawBackupArchive -Destination (Join-Path $openClawBackupRoot (Split-Path -Leaf $openClawBackupArchive)) -Force
}
# The quiesced OpenClaw snapshot is complete at this point. A model copy can take
# many minutes on USB media, so restore a previously healthy host Gateway now
# instead of leaving it offline for the remainder of the large immutable copy.
if($openClawGatewayStopped -and $openClawGatewayWasHealthy -and -not[string]::IsNullOrWhiteSpace($openClawCommandPath)){
    $restartResult=Invoke-StreetPortableCommandCapture -FilePath $openClawCommandPath -Arguments @('gateway','start','--json') -TimeoutSeconds 120
    if(-not $restartResult.Success){throw ('OpenClaw state snapshot succeeded but the host Gateway could not be restarted: '+[string]$restartResult.Output)}
    $openClawGatewayStopped=$false
    Write-Host 'Portable export restarted the host OpenClaw Gateway after its quiesced state snapshot.' -ForegroundColor Green
}

if($IncludeOllamaModels){
    if(-not(Test-Path -LiteralPath $ollamaSource -PathType Container)){throw ('Ollama model store not found: '+$ollamaSource)}
    if($ActiveModelsOnly){
        $pythonCommand=Get-StreetPythonCommand
        $copyArgs=@($pythonCommand.Prefix)+@((Join-Path $PSScriptRoot 'ollama_store_subset.py'),'--source',$ollamaSource,'--destination',$models)
        foreach($modelName in $selectedModels){$copyArgs+=@('--model',$modelName)}
        & ([string]$pythonCommand.Path) @copyArgs | Out-Host
        if($LASTEXITCODE -ne 0){throw 'Active-model export failed; the staged portable build was not promoted. Source models and any previous portable destination are unchanged.'}
    }else{
    foreach($item in @(Get-ChildItem -LiteralPath $ollamaSource -Force -Recurse -ErrorAction Stop)){if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Portable export refuses reparse point in Ollama model store: '+$item.FullName)}}
    New-Item -ItemType Directory -Path $models -Force|Out-Null
    foreach($item in @(Get-ChildItem -LiteralPath $ollamaSource -Force -ErrorAction Stop)){Copy-Item -LiteralPath $item.FullName -Destination $models -Recurse -Force}
    }
}else{New-Item -ItemType Directory -Path $models -Force|Out-Null}

$portableOllamaCommand='';$portableOpenClawCommand=''
$includePortableOllama=-not[string]::IsNullOrWhiteSpace($PortableOllamaRuntime)
$includePortableOpenClaw=-not[string]::IsNullOrWhiteSpace($PortableOpenClawRuntime)
New-Item -ItemType Directory -Path $runtimeRoot -Force|Out-Null
if($includePortableOllama){
    $sourceCommand=Find-StreetPortableRuntimeCommand -RuntimeRoot $PortableOllamaRuntime -CommandName ollama
    $runtimeDest=Join-Path $runtimeRoot 'Ollama';Copy-StreetPortableRuntimeDirectory -Source $PortableOllamaRuntime -Destination $runtimeDest
    $destCommand=Find-StreetPortableRuntimeCommand -RuntimeRoot $runtimeDest -CommandName ollama
    $portableOllamaCommand=Get-StreetPortableRelativePath -Root $dest -Path $destCommand
}
if($includePortableOpenClaw){
    $sourceCommand=Find-StreetPortableRuntimeCommand -RuntimeRoot $PortableOpenClawRuntime -CommandName openclaw
    $runtimeDest=Join-Path $runtimeRoot 'OpenClaw';Copy-StreetPortableRuntimeDirectory -Source $PortableOpenClawRuntime -Destination $runtimeDest
    $destCommand=Find-StreetPortableRuntimeCommand -RuntimeRoot $runtimeDest -CommandName openclaw
    $portableOpenClawCommand=Get-StreetPortableRelativePath -Root $dest -Path $destCommand
}

if($PortablePythonRuntime){Copy-StreetPortableRuntimeDirectory -Source $PortablePythonRuntime -Destination (Join-Path $runtimeRoot 'Python')}
if($PortableNodeRuntime){Copy-StreetPortableRuntimeDirectory -Source $PortableNodeRuntime -Destination (Join-Path $runtimeRoot 'Node')}
if($AutoBundleHostRuntimes){
    $portableOllamaExe=Find-StreetPortableRuntimeCommand -RuntimeRoot (Join-Path $runtimeRoot 'Ollama') -CommandName ollama
    $ollamaProbe=Invoke-StreetPortableCommandCapture -FilePath $portableOllamaExe -Arguments @('--version') -TimeoutSeconds 30
    if(-not $ollamaProbe.Success){throw ('Portable Ollama runtime verification failed: '+[string]$ollamaProbe.Output)}
    $portableNodeExe=Join-Path (Join-Path $runtimeRoot 'Node') 'node.exe'
    $nodeProbe=Invoke-StreetPortableCommandCapture -FilePath $portableNodeExe -Arguments @('--version') -TimeoutSeconds 30
    if(-not $nodeProbe.Success){throw ('Portable Node runtime verification failed: '+[string]$nodeProbe.Output)}
    $portablePythonExe=Join-Path (Join-Path $runtimeRoot 'Python') 'python.exe'
    $pythonProbe=Invoke-StreetPortableCommandCapture -FilePath $portablePythonExe -Arguments @('-c','import sys, pymupdf; raise SystemExit(0 if sys.version_info >= (3,10) else 1)') -TimeoutSeconds 45
    if(-not $pythonProbe.Success){throw ('Portable Python runtime verification failed: '+[string]$pythonProbe.Output)}
    $portableOpenClawExe=Find-StreetPortableRuntimeCommand -RuntimeRoot (Join-Path $runtimeRoot 'OpenClaw') -CommandName openclaw
    $portablePath=(Join-Path $runtimeRoot 'Node')+[IO.Path]::PathSeparator+(Join-Path $runtimeRoot 'OpenClaw')+[IO.Path]::PathSeparator+[string]$env:PATH
    $openClawProbe=Invoke-StreetPortableCommandCapture -FilePath $portableOpenClawExe -Arguments @('--version') -TimeoutSeconds 45 -Environment @{PATH=$portablePath}
    if(-not $openClawProbe.Success){throw ('Portable OpenClaw runtime verification failed: '+[string]$openClawProbe.Output)}
}
$hostProfile=Get-StreetHostCapabilityProfile
[System.IO.File]::WriteAllText((Join-Path $dest 'HostProfile.json'),($hostProfile|ConvertTo-Json -Depth 8)+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'START-STREET-PORTABLE.ps1') -Destination (Join-Path $dest 'START-STREET-PORTABLE.ps1') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'START-STREET-PORTABLE.bat') -Destination (Join-Path $dest 'START-STREET-PORTABLE.bat') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'START-STREET-PORTABLE.sh') -Destination (Join-Path $dest 'START-STREET-PORTABLE.sh') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'VERIFY-STREET-PORTABLE.ps1') -Destination (Join-Path $dest 'VERIFY-STREET-PORTABLE.ps1') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'TEST-STREET-PORTABLE.ps1') -Destination (Join-Path $dest 'TEST-STREET-PORTABLE.ps1') -Force
$portableTestBat=@'
@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-STREET-PORTABLE.ps1" -PortableRoot "%~dp0"
exit /b %ERRORLEVEL%
'@
[IO.File]::WriteAllText((Join-Path $dest 'TEST-STREET-PORTABLE.bat'),$portableTestBat,(New-Object Text.UTF8Encoding($false)))
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'TEST-STREET-STAGE5-CROSS-HOST.ps1') -Destination (Join-Path $dest 'TEST-STREET-STAGE5-CROSS-HOST.ps1') -Force
$stage5Bat=@'
@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-STREET-STAGE5-CROSS-HOST.ps1" -PortableRoot "%~dp0"
exit /b %ERRORLEVEL%
'@
[IO.File]::WriteAllText((Join-Path $dest 'TEST-STREET-STAGE5-CROSS-HOST.bat'),$stage5Bat,(New-Object Text.UTF8Encoding($false)))
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1') -Destination (Join-Path $dest 'TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1') -Force
$stage6Bat=@'
@echo off
setlocal
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1" -PortableRoot "%~dp0"
exit /b %ERRORLEVEL%
'@
[IO.File]::WriteAllText((Join-Path $dest 'TEST-STREET-STAGE6-FAILURE-RECOVERY.bat'),$stage6Bat,(New-Object Text.UTF8Encoding($false)))
$finalCertificationBat=@'
@echo off
setlocal
set "SCRIPT=%~dp0Application\tools\TEST-STREET-PORTABLE-CERTIFICATION.ps1"
if not exist "%SCRIPT%" (
  echo [FAIL] Final portable certification tool is missing from Application\tools.
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
exit /b %ERRORLEVEL%
'@
[IO.File]::WriteAllText((Join-Path $dest 'TEST-STREET-PORTABLE-CERTIFICATION.bat'),$finalCertificationBat,(New-Object Text.UTF8Encoding($false)))

Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'SYNC-STREET-PORTABLE.ps1') -Destination (Join-Path $dest 'SYNC-STREET-PORTABLE.ps1') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'SYNC-STREET-PORTABLE.sh') -Destination (Join-Path $dest 'SYNC-STREET-PORTABLE.sh') -Force
$portableReadme=@'
STREET ADVISORY PORTABLE RUNTIME - v25.2 PRETEST-HARDENED F53

1. Windows: run START-STREET-PORTABLE.bat. Linux launchers are provided but full controller operation on Linux/Pi is NOT CERTIFIED.
2. The USB is the authoritative Street/OpenClaw state between sessions. The launcher verifies immutable application/runtime/model payloads before starting anything.
3. Bundled Ollama/OpenClaw/Node/Python runtimes and selected models remain portable; normal startup does not depend on globally installed OpenClaw or Ollama.
4. OpenClaw live mutable state uses the verified local cache and commits back only after quiescent shutdown; SAFE-TO-REMOVE requires verified cleanup.
5. Routine U2/K sync remains governed knowledge exchange. Runtime/model payloads and raw OpenClaw databases are not copied by normal knowledge sync.
6. Before an existing ready appliance is refreshed by U1, F53 writes a verified mutable-state upgrade snapshot under PortableDiagnostics\upgrade-snapshots.
7. Run TEST-STREET-PORTABLE-CERTIFICATION.bat after real Stage 5 and Stage 6 PASS evidence exists to consolidate the final portability proof.
8. Close an unrelated installed Ollama before portable launch. Street owns its private portable Ollama endpoint at 127.0.0.1:11435.

Run VERIFY-STREET-PORTABLE.ps1 manually for an integrity-only check.
'@
[System.IO.File]::WriteAllText((Join-Path $dest 'README-PORTABLE.txt'),$portableReadme,(New-Object System.Text.UTF8Encoding($false)))

$release=Get-StreetAdvisoryReleaseProfile
$manifest=[pscustomobject][ordered]@{
    schemaVersion=5;createdAt=(Get-Date).ToString('o');releaseVersion=[string]$release.Version;portableMode=$(if($AutoBundleHostRuntimes){'fully-self-contained-windows'}else{'prepared-portable'});runtimeAutoBundled=[bool]$AutoBundleHostRuntimes;
    portableInstanceId=$(if($preserveExistingAuthoritativeState){[string]$existingPortableManifest.portableInstanceId}else{[guid]::NewGuid().ToString('N')});portableStatePolicy=$(if($AutoBundleHostRuntimes){'usb-authoritative-mutable-state'}else{'direct-portable-state'});
    exportedPortableRoot=$requestedDest;sourceArchitecture=(Get-StreetHostArchitecture);
    application='Application';streetHome='StreetAdvisoryData';openClawState='OpenClawState';ollamaModels='OllamaModels';runtimeRoot='Runtime';
    hostProfile='HostProfile.json';integrityFile='portable-integrity.json';integrityShaFile='portable-integrity.sha256';
    activeModelsOnly=[bool]$ActiveModelsOnly;includedOpenClawState=[bool]$IncludeOpenClawState;includedOllamaModels=[bool]$IncludeOllamaModels;
    includedPortableOllamaRuntime=[bool]$includePortableOllama;includedPortableOpenClawRuntime=[bool]$includePortableOpenClaw;
    portableOllamaCommand=$portableOllamaCommand;portableOpenClawCommand=$portableOpenClawCommand;portableOllamaPort=11435;portableGatewayPort=18790;
    includedPortablePythonRuntime=[bool]$PortablePythonRuntime;includedPortableNodeRuntime=[bool]$PortableNodeRuntime;verifiedOpenClawBackup=[bool](-not[string]::IsNullOrWhiteSpace($openClawBackupArchive));openClawBackupRoot='OpenClawBackup';
    preparationState=$(if($AutoBundleHostRuntimes){'READY_VERIFIED_FULL_PORTABLE'}else{'PREPARED_REQUIRES_DESTINATION_READINESS'});destinationAtomicWriteCheck=$true;
    requiredOllamaTag=[string]$release.OllamaRuntimeTag;requiredContextTokens=[int]$release.PreferredContextTokens;
    requiredAgentIds=@(Get-StreetAdvisoryRequiredAgentIds);
    sourceOpenClawState=$(if($preserveExistingAuthoritativeState -and $null -ne $existingPortableManifest.PSObject.Properties['sourceOpenClawState']){[string]$existingPortableManifest.sourceOpenClawState}else{$openclawSource});sourceOpenClawConfig=$(if($preserveExistingAuthoritativeState -and $null -ne $existingPortableManifest.PSObject.Properties['sourceOpenClawConfig']){[string]$existingPortableManifest.sourceOpenClawConfig}else{$openclawConfigSource});sourceOllamaModels=$ollamaSource;
    sourcePortableOllamaRuntime=$(if($includePortableOllama){[System.IO.Path]::GetFullPath($PortableOllamaRuntime)}else{''});
    sourcePortableOpenClawRuntime=$(if($includePortableOpenClaw){[System.IO.Path]::GetFullPath($PortableOpenClawRuntime)}else{''});
    runtimeSelectionPolicy=$(if($AutoBundleHostRuntimes){'portable-only'}else{'portable-first-then-host'});syncBaseline='sync-baseline.json';syncPolicy='bidirectional-durable-state-no-deletion-conflict-preserving';hostPlatform=$(if(Get-Command Get-StreetHostPlatform -CommandType Function -ErrorAction SilentlyContinue){Get-StreetHostPlatform}else{'windows'});
    note=$(if($AutoBundleHostRuntimes){'v25.2 PRETEST-HARDENED F53 portable export: the USB is the authoritative Street/OpenClaw state between sessions, bundled runtimes/models remain portable, OpenClaw live state uses the verified local cache, and U1 refreshes protect mutable state with verified upgrade snapshots.'}else{'Prepared portable export; missing runtimes may fall back to installed host commands.'})
}
$manifestPath=Join-Path $dest 'portable-runtime.json'
[System.IO.File]::WriteAllText($manifestPath,($manifest|ConvertTo-Json -Depth 10)+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
if(-not $preserveExistingAuthoritativeState){[void](Write-StreetPortableSyncBaseline -PortableRoot $dest -HostStreetRoot $streetHome -HostOpenClawRoot $openclawSource)}
$integrityPath=Join-Path $dest 'portable-integrity.json'
Write-Host 'Portable export stage: building immutable integrity inventory (this can take time on flash media).' -ForegroundColor Cyan
$inventory=New-StreetPortableIntegrityInventory -Root $dest -OutputPath $integrityPath -ShowProgress
$integritySha=Get-StreetPortableFileSha256 -Path $integrityPath
[System.IO.File]::WriteAllText((Join-Path $dest 'portable-integrity.sha256'),$integritySha+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
$verified=Test-StreetPortableIntegrityInventoryStructure -Root $dest -InventoryPath $integrityPath
if(-not $verified.Success){throw ('Exported portable integrity inventory failed structural validation: '+(@($verified.Errors)-join ' | '))}
if($IncludeOllamaModels){$modelCheck=Test-StreetPortableOllamaModelStore -ModelsRoot $models;if(-not $modelCheck.Success){throw ('Exported Ollama model store failed manifest/blob validation: '+(@($modelCheck.Errors)-join ' | '))}}
Write-StreetUtf8NoBom -Path (Join-Path $dest 'EXPORT-COMPLETE.txt') -Text ('Export '+[string]$release.Version+' completed integrity-inventory creation. Run U3 for the independent full payload re-hash before portable launch.')
if($preserveExistingAuthoritativeState){$upgradeSnapshot=New-StreetPortableUpgradeStateSnapshot -PortableRoot $requestedDest -Reason 'pre-u1-refresh';Write-Host ('U1 upgrade-protection snapshot: '+[string]$upgradeSnapshot.SnapshotId) -ForegroundColor DarkCyan}
Promote-StreetPortableStagedExport -StageDestination $stageDest -RequestedDestination $requestedDest -ExistingState ([string]$existingDestination.State) -PreserveAuthoritativeState:$preserveExistingAuthoritativeState
$stageDest=''
Write-Host ('Portable runtime prepared: '+$requestedDest) -ForegroundColor Green
Write-Host ('Integrity inventory: PASS | files='+[string]$inventory.fileCount+' | SHA256='+$integritySha) -ForegroundColor Green
Write-Host ('OpenClaw state='+[string][bool]$IncludeOpenClawState+' | Ollama models='+[string][bool]$IncludeOllamaModels+' | portable Ollama runtime='+[string]$includePortableOllama+' | portable OpenClaw runtime='+[string]$includePortableOpenClaw)
Write-Host $(if($AutoBundleHostRuntimes){'Destination launch policy: FULL PORTABLE - bundled runtimes required. Portable models stay isolated on 127.0.0.1:11435.'}else{'Destination launch policy: bundled runtime first, installed host command second. Portable models stay isolated on 127.0.0.1:11435.'})

}finally{
    if($openClawGatewayStopped -and $openClawGatewayWasHealthy -and -not[string]::IsNullOrWhiteSpace($openClawCommandPath)){
        try{
            $restartResult=Invoke-StreetPortableCommandCapture -FilePath $openClawCommandPath -Arguments @('gateway','start','--json') -TimeoutSeconds 90
            if(-not $restartResult.Success){Write-Warning ('Host OpenClaw Gateway was healthy before export but could not be restarted automatically: '+[string]$restartResult.Output)}
        }catch{Write-Warning ('Host OpenClaw Gateway restart check failed: '+$_.Exception.Message)}
    }
    if(-not[string]::IsNullOrWhiteSpace($autoTempRoot) -and (Test-Path -LiteralPath $autoTempRoot -PathType Container)){Remove-Item -LiteralPath $autoTempRoot -Recurse -Force -ErrorAction SilentlyContinue}
    if(-not[string]::IsNullOrWhiteSpace($stageDest) -and (Test-Path -LiteralPath $stageDest -PathType Container)){Remove-Item -LiteralPath $stageDest -Recurse -Force -ErrorAction SilentlyContinue}
    Exit-StreetWorkflowLock -WorkflowLock $exportLock
}
