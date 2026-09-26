[CmdletBinding()]
param([switch]$Configure,[switch]$Apply,[switch]$NonInteractive,[string]$ConfigPath='',[string]$DefaultSshTarget='')
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($relative in @('lib/ReleaseProfile.ps1','lib/PathCompat.ps1','lib/AtomicFiles.ps1','lib/HostAdapter.ps1','lib/ControllerLock.ps1','lib/ArtifactRecord.ps1','lib/KnowledgeTransfer.ps1','lib/KnowledgeLifecycle.ps1','lib/RemoteKnowledge.ps1')){. (Join-Path $PackRoot $relative)}
$homeRoot=Get-StreetAdvisoryHome
$learner=Get-StreetAdvisoryLearnerProfile
$learnerScope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner
if([string]::IsNullOrWhiteSpace($ConfigPath)){$ConfigPath=Join-Path $homeRoot 'config/pi-knowledge-bridge.json'}
[void](Assert-StreetNoReparsePointAncestors -Path $ConfigPath -AllowMissingLeaf -Description 'knowledge bridge configuration')
if($NonInteractive -and ($Configure -or -not(Test-Path -LiteralPath $ConfigPath -PathType Leaf))){
    Write-Host 'NOT_CONFIGURED: configure the active learner knowledge peer using dashboard KS. No network request or state write was made.'
    exit 3
}
if($Configure -or -not(Test-Path -LiteralPath $ConfigPath -PathType Leaf)){
    Write-Host 'Knowledge-only exchange. This never copies OpenClaw credentials, models, configuration, or personalities.' -ForegroundColor Cyan
    $transportChoice=(Read-Host 'Transport: S = SSH to Pi; L = local/shared/USB workspace directory [S/L]').Trim().ToUpperInvariant()
    if($transportChoice -notin @('S','L')){throw 'Choose S or L.'}
    $target='';if($transportChoice -eq 'S'){$targetPrompt=if([string]::IsNullOrWhiteSpace($DefaultSshTarget)){'Pi SSH target (user@hostname or an existing SSH config alias)'}else{'Pi SSH target ['+$DefaultSshTarget+']'};$target=(Read-Host $targetPrompt).Trim();if([string]::IsNullOrWhiteSpace($target)){$target=$DefaultSshTarget};if($target -notmatch '^(?:[A-Za-z0-9_][A-Za-z0-9_.-]*@)?[A-Za-z0-9][A-Za-z0-9_.-]*$'){throw 'Invalid SSH target.'}}
    $workspace=(Read-Host 'Exact absolute path of the destination OpenClaw agent workspace').Trim()
    if([string]::IsNullOrWhiteSpace($workspace)){throw 'Workspace path is required.'}
    $peerId='pc-'+[guid]::NewGuid().ToString('N')
    if(Test-Path -LiteralPath $ConfigPath -PathType Leaf){
        $previous=[System.IO.File]::ReadAllText($ConfigPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json
        if([string]$previous.learnerScope -ceq $learnerScope -and [string]$previous.peerId -match '^[a-z0-9][a-z0-9_-]{0,47}$'){$peerId=[string]$previous.peerId}
    }
    $config=[pscustomobject][ordered]@{schemaVersion=1;peerId=$peerId;learnerScope=$learnerScope;transport=$(if($transportChoice -eq 'S'){'ssh'}else{'local'});target=$target;workspace=$workspace;inbox=(Join-Path (Join-Path (Join-Path $homeRoot 'remote-inbox') $learnerScope) $peerId)}
    Write-StreetJsonAtomic -Path $ConfigPath -Object $config -Depth 4
    Write-Host ('Configuration saved: '+$ConfigPath)
}
$config=[System.IO.File]::ReadAllText($ConfigPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json
if([int]$config.schemaVersion -ne 1){throw 'Unsupported knowledge bridge configuration schema.'}
if([string]$config.transport -ceq 'ssh' -and -not[string]::IsNullOrWhiteSpace($DefaultSshTarget) -and [string]$config.target -notmatch '@'){$defaultParts=$DefaultSshTarget.Split('@',2);if($defaultParts.Count -eq 2 -and [string]$defaultParts[1] -ceq [string]$config.target){$config.target=$DefaultSshTarget;Write-StreetJsonAtomic -Path $ConfigPath -Object $config -Depth 4;Write-Host ('Updated Pi SSH target to '+[string]$config.target) -ForegroundColor DarkCyan}}
if([string]$config.learnerScope -cne $learnerScope){
    if($NonInteractive){Write-Host 'NOT_CONFIGURED: peer configuration is unbound or belongs to another learner. Use KS to configure this learner.';exit 3}
    throw 'Peer configuration is unbound or belongs to another learner. Use KS and answer Y to configure. Existing notes and old peer snapshots are preserved, not silently inherited.'
}
if([string]$config.peerId -notmatch '^[a-z0-9][a-z0-9_-]{0,47}$'){throw 'Invalid peer ID. No inbox path was created.'}
# Recompute only the LOCAL inbox on relocation. Do not rebase the remote Pi path.
$expectedInbox=Join-Path (Join-Path (Join-Path $homeRoot 'remote-inbox') $learnerScope) ([string]$config.peerId)
[void](Assert-StreetNoReparsePointAncestors -Path $expectedInbox -AllowMissingLeaf -Description 'learner-specific peer inbox')
$config.inbox=$expectedInbox

$pythonCommand=Get-StreetPythonCommand
$python=[string]$pythonCommand.Path;$pythonPrefix=@($pythonCommand.Prefix)
$workflow=Enter-StreetWorkflowLock -Mode 'knowledge-only-sync' -ControllerName 'Street knowledge-only exchange'
try{
    $snapshot=Get-StreetRemoteReferenceSnapshot -HomeRoot $homeRoot
    $previewPath=Join-Path $homeRoot 'sync-reports/pi-reference-preview.md'
    Write-StreetUtf8NoBom -Path $previewPath -Text $snapshot.Text
    Write-Host ('Eligible capsules: '+[string]$snapshot.Included+' | skipped: '+[string]$snapshot.Skipped+' | preview file: '+$previewPath)
    if(-not $Apply){Write-Host 'PREVIEW: remote memory and the local research inbox will not be written.' -ForegroundColor Cyan}
    else{Write-Host 'APPLY: published research may be read by the remote ChatGPT-powered agent. Confirm you are authorized to share its content.' -ForegroundColor Yellow}
    $effectiveConfig=Join-Path ([IO.Path]::GetTempPath()) ('StreetPeer-'+[guid]::NewGuid().ToString('N')+'.json')
    Write-StreetJsonAtomic -Path $effectiveConfig -Object $config -Depth 8
    $commandArgs=@($pythonPrefix)+@((Join-Path $PSScriptRoot 'street_knowledge_bridge.py'),'--config',$effectiveConfig,'--snapshot',$previewPath,'--expected-scope',$learnerScope)
    if($Apply){$commandArgs+='--apply'}
    & $python @commandArgs
    $code=$LASTEXITCODE
    if($code -eq 2){throw 'Knowledge exchange preserved a remote snapshot conflict; review the Pi .street-advisory-bridge directory. No incoming notes were promoted.'}
    if($code -ne 0){throw ('Knowledge exchange failed with code '+[string]$code+'. Remote and local commits are not one distributed transaction; inspect the reported endpoint and retry safely.')}
    Write-Host ('Incoming notes are unreviewed, not accepted knowledge: '+[string]$config.inbox)
    Write-Host 'Pi return channel: publish only intended UTF-8 Markdown notes in <workspace>/street-advisory-outbox/. Ordinary private memory is never harvested.'
}finally{if($effectiveConfig -and (Test-Path -LiteralPath $effectiveConfig)){Remove-Item -LiteralPath $effectiveConfig -Force -ErrorAction SilentlyContinue};Exit-StreetWorkflowLock -WorkflowLock $workflow}
