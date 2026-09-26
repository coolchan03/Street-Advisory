[CmdletBinding()]
param(
    [string]$PortableRoot='',
    [string]$HostStreetHome='',
    [string]$HostOpenClawState='',
    [switch]$SkipKnowledgeMerge,
    [switch]$KnowledgeOnly,
    [switch]$Preview,
    [switch]$NoPause
)
$ErrorActionPreference='Stop'
$toolRoot=$PSScriptRoot
$runningFromPortableRoot=(Test-Path -LiteralPath (Join-Path $toolRoot 'Application') -PathType Container)
$PackRoot=if($runningFromPortableRoot){Join-Path $toolRoot 'Application'}else{Split-Path -Parent $toolRoot}
if([string]::IsNullOrWhiteSpace($PortableRoot)){$PortableRoot=if($runningFromPortableRoot){$toolRoot}else{Split-Path -Parent $PackRoot}}
# Dashboard children execute Application/tools, not the exported root helper.
# Resolve the original host through its baseline in either entry path.
$embeddedPortableRoot=Split-Path -Parent $PackRoot
$insidePortableApplication=((Split-Path -Leaf $PackRoot) -eq 'Application' -and (Test-Path -LiteralPath (Join-Path $embeddedPortableRoot 'portable-runtime.json') -PathType Leaf))
$runningFromPortableRoot=($runningFromPortableRoot -or $insidePortableApplication)
$portable=[System.IO.Path]::GetFullPath($PortableRoot)
$appRoot=$PackRoot # Never load a potentially older target's sync implementation.
if(-not(Test-Path -LiteralPath (Join-Path $portable 'portable-runtime.json') -PathType Leaf)){throw 'Select an exported portable root containing portable-runtime.json.'}
foreach($relative in @('lib\ReleaseProfile.ps1','lib\PathCompat.ps1','lib\AtomicFiles.ps1','lib\HostAdapter.ps1','lib\ControllerLock.ps1','lib\ArtifactRecord.ps1','lib\KnowledgeLifecycle.ps1','lib\KnowledgeTransfer.ps1','lib\PortableRuntime.ps1','lib\PortableSync.ps1')){. (Join-Path $appRoot $relative)}
# F131: corrected path-rebase functions; must load after PortableSync.ps1 (see file header).
$portableSyncArrayFix=Join-Path $appRoot 'lib\PortableSyncArrayFix.ps1'
if(Test-Path -LiteralPath $portableSyncArrayFix -PathType Leaf){. $portableSyncArrayFix}
# Knowledge-only mode delegates to PortableSync.ps1 -> Merge-StreetPortableKnowledgeBothWays; it never raw-syncs OpenClaw state.
if($KnowledgeOnly){
    if([string]::IsNullOrWhiteSpace($HostStreetHome) -and $runningFromPortableRoot){
        $baselineHintPath=Join-Path $portable 'sync-baseline.json'
        $baselineHint=if(Test-Path -LiteralPath $baselineHintPath -PathType Leaf){Read-StreetPortableSyncBaseline -Path $baselineHintPath}else{$null}
        if($null -ne $baselineHint -and $null -ne $baselineHint.PSObject.Properties['hostStreetRoot']){$candidate=[string]$baselineHint.hostStreetRoot;if(-not[string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Container)){$HostStreetHome=$candidate}}
    }
    if([string]::IsNullOrWhiteSpace($HostStreetHome)){$HostStreetHome=Get-StreetAdvisoryHome}
    if(Get-Command Get-StreetWorkflowLockOwner -CommandType Function -ErrorAction SilentlyContinue){$owner=Get-StreetWorkflowLockOwner;if($null -ne $owner){throw ('Portable knowledge sync refused while Street Advisory workflow is active: PID='+[string]$owner.pid+'; mode='+[string]$owner.mode)}}
    # Knowledge-only sync intentionally avoids re-hashing multi-gigabyte model/runtime payloads.
    # U3 is the explicit full immutable verifier; U2/K validate the signed inventory plus
    # the small executable sync surface before merging governed knowledge.
    $preflight=Test-StreetPortableKnowledgeSyncPreflight -Root $portable
    if(-not $preflight.Success){throw ('Portable knowledge sync preflight failed: '+(@($preflight.Errors)-join ' | '))}
    if($Preview){$plan=Get-StreetPortableKnowledgeOnlyPreview -PortableRoot $portable -HostStreetRoot $HostStreetHome;$plan|ConvertTo-Json -Depth 8|Write-Output;if(-not $NoPause){[void](Read-Host 'Preview only: no knowledge was written. Press Enter')};exit 0}
    $result=Invoke-StreetPortableKnowledgeOnlySync -PortableRoot $portable -HostStreetRoot $HostStreetHome
    $preserved=0;try{if($null -ne $result.Knowledge.PSObject.Properties['PreservedConflicts']){$preserved=[int]$result.Knowledge.PreservedConflicts}}catch{}
    if($result.Success -and $preserved -gt 0){Write-Host ('KNOWLEDGE SYNC PASS WITH PRESERVED CONFLICTS: '+[string]$preserved+' occurrence(s) preserved for governed review. '+[string]$result.Knowledge.Detail) -ForegroundColor Yellow}
    elseif($result.Success){Write-Host ('KNOWLEDGE SYNC PASS: '+[string]$result.Knowledge.Detail) -ForegroundColor Green}
    else{Write-Host ('KNOWLEDGE SYNC INCOMPLETE: '+[string]$result.Knowledge.Detail) -ForegroundColor Yellow}
    Write-Host ('Report: '+[string]$result.ReportPath)
    if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
    if($result.Success){exit 0}else{exit 2}
}
if($runningFromPortableRoot -and ([string]::IsNullOrWhiteSpace($HostStreetHome) -or [string]::IsNullOrWhiteSpace($HostOpenClawState))){
    $baselineHintPath=Join-Path $portable 'sync-baseline.json'
    $baselineHint=if(Test-Path -LiteralPath $baselineHintPath -PathType Leaf){Read-StreetPortableSyncBaseline -Path $baselineHintPath}else{$null}
    if([string]::IsNullOrWhiteSpace($HostStreetHome) -and $null -ne $baselineHint -and $null -ne $baselineHint.PSObject.Properties['hostStreetRoot']){$candidate=[string]$baselineHint.hostStreetRoot;if(-not[string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Container)){$HostStreetHome=$candidate}}
    if([string]::IsNullOrWhiteSpace($HostOpenClawState) -and $null -ne $baselineHint -and $null -ne $baselineHint.PSObject.Properties['hostOpenClawRoot']){$candidate=[string]$baselineHint.hostOpenClawRoot;if(-not[string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Container)){$HostOpenClawState=$candidate}}
    if([string]::IsNullOrWhiteSpace($HostStreetHome) -or [string]::IsNullOrWhiteSpace($HostOpenClawState)){throw 'Portable sync cannot safely infer the original host roots from this portable copy. Supply explicit -HostStreetHome and -HostOpenClawState.'}
}
if([string]::IsNullOrWhiteSpace($HostStreetHome)){$HostStreetHome=Get-StreetAdvisoryHome}
if([string]::IsNullOrWhiteSpace($HostOpenClawState)){$HostOpenClawState=if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_STATE_DIR)){[string]$env:OPENCLAW_STATE_DIR}else{Join-Path (Get-StreetHostHomeDirectory) '.openclaw'}}
if(Get-Command Get-StreetWorkflowLockOwner -CommandType Function -ErrorAction SilentlyContinue){$owner=Get-StreetWorkflowLockOwner;if($null -ne $owner){throw ('Portable sync refused while Street Advisory workflow is active: PID='+[string]$owner.pid+'; mode='+[string]$owner.mode)}}
$integrityPath=Join-Path $portable 'portable-integrity.json'
$checksumPath=Join-Path $portable 'portable-integrity.sha256'
if(-not(Test-Path -LiteralPath $checksumPath -PathType Leaf)){throw 'Portable sync requires the completed export integrity inventory and checksum.'}
$expected=([IO.File]::ReadAllText($checksumPath,[Text.Encoding]::UTF8)).Trim().ToLowerInvariant()
if($expected -cne (Get-StreetPortableFileSha256 -Path $integrityPath)){throw 'Immutable inventory checksum mismatch; sync did not start.'}
$integrity=Test-StreetPortableIntegrityInventory -Root $portable -InventoryPath $integrityPath
if(-not $integrity.Success){throw ('Portable sync refused because immutable payload integrity failed: '+(@($integrity.Errors)-join ' | '))}
if($Preview){
    $plan=Get-StreetPortableSyncPreview -PortableRoot $portable -HostStreetRoot $HostStreetHome -HostOpenClawRoot $HostOpenClawState -SkipKnowledgeMerge:$SkipKnowledgeMerge
    $plan | ConvertTo-Json -Depth 8 | Write-Output
    if(-not $NoPause){[void](Read-Host 'Preview only: no state or baseline was written. Press Enter')}
    exit 0
}
$result=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $HostStreetHome -HostOpenClawRoot $HostOpenClawState -SkipKnowledgeMerge:$SkipKnowledgeMerge
if($result.Conflicts -gt 0){Write-Host ('SYNC COMPLETED WITH CONFLICTS: '+[string]$result.Conflicts+' preserved under '+[string]$result.ConflictRoot) -ForegroundColor Yellow}elseif(-not $result.Success){Write-Host ('SYNC INCOMPLETE: '+[string]$result.Knowledge.Detail) -ForegroundColor Yellow}else{Write-Host ('SYNC PASS: copied='+[string]$result.Copied+'; knowledge='+[string]$result.Knowledge.Detail) -ForegroundColor Green}
Write-Host ('Report: '+[string]$result.ReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
if(-not $result.Success){exit 2}else{exit 0}
