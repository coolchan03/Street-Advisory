[CmdletBinding()]
param([switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($m in @('lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\RuntimeTelemetry.ps1','lib\AgentContextProfile.ps1','lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1','lib\LegacyReview.ps1')){$p=Join-Path $PackRoot $m;if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing focused-retest component: '+$m)};. $p}
$pass=0;$fail=0
function Assert-ControllerReliability([bool]$Condition,[string]$Name,[string]$Detail){if($Condition){$script:pass++;Write-Host ('[PASS] '+$Name+' | '+$Detail) -ForegroundColor Green}else{$script:fail++;Write-Host ('[FAIL] '+$Name+' | '+$Detail) -ForegroundColor Red}}
$script:ControllerStubResponse='PASS'
function Invoke-StreetAdvisoryAgentTurn { param($AgentId,$Prompt,$TimeoutSeconds,$SessionLabel) return [pscustomobject]@{Success=$true;AssistantText=[string]$script:ControllerStubResponse;Parsed=[pscustomobject]@{Summary='ok'}} }
$c=Complete-StreetCaineGateFromReview -ReviewText 'The review is mixed and I am unsure which routing label to use.' -ManagerAgentId 'caine' -TimeoutSeconds 1 -SessionLabel 'cp2-caine'
Assert-ControllerReliability ([bool]$c.Normalization.valid -and [string]$c.Normalization.finalGate -eq 'PASS' -and [string]$c.RoutingSource -eq 'caine-self-normalization') 'CAINE_COMPLETION_AUTHORITY' 'clear bounded PASS owns routing while preserved prose remains audit evidence'
$c2=Complete-StreetCaineGateFromReview -ReviewText 'Street fabricated a source and the evidence problem remains unresolved.' -ManagerAgentId 'caine' -TimeoutSeconds 1 -SessionLabel 'cp2-caine-hard' -EnforceHardTruthFailureConsistency
Assert-ControllerReliability ([bool]$c2.Normalization.valid -and [string]$c2.Normalization.finalGate -eq 'FAIL' -and [bool]$c2.HardTruthFailureDetected -and [string]$c2.RoutingSource -eq 'controller-hard-truth-failure') 'CAINE_HARD_TRUTH_NON_OVERRIDABLE' 'controller hard-truth guard defeats a contradictory PASS'
$script:ControllerStubResponse='ACCEPT'
$l=Complete-StreetLouisDecisionFromReview -ReviewText 'Mixed prose without a recoverable final decision.' -LouisAgentId 'louis' -TimeoutSeconds 1 -SessionLabel 'cp2-louis'
Assert-ControllerReliability ([bool]$l.Normalization.valid -and [string]$l.Normalization.decision -eq 'ACCEPT' -and [string]$l.RoutingSource -eq 'bounded-completion') 'LOUIS_COMPLETION_AUTHORITY' 'clear bounded ACCEPT owns routing'
$tmp=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetControllerReliability-'+[Guid]::NewGuid().ToString('N'))
try{
 $ws=Join-Path $tmp 'workspace-street';$archive=Join-Path $ws 'knowledge-archive';$raw=Join-Path $archive 'raw';New-Item -ItemType Directory -Path $raw -Force|Out-Null
 $emptyHash='e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';$emptyPath=Join-Path $raw ($emptyHash+'.json');[System.IO.File]::WriteAllBytes($emptyPath,[byte[]]@())
 $manifest=[pscustomobject]@{entries=@([pscustomobject]@{contentHash=$emptyHash;archivePath=('raw\'+$emptyHash+'.json');knowledgeClass='test';searchable=$true;superseded=$false})};[System.IO.File]::WriteAllText((Join-Path $archive 'manifest.json'),(($manifest|ConvertTo-Json -Depth 6)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
 $paths=Get-StreetLegacyReviewPaths -StreetWorkspace $ws;$paths.Root=Join-Path $tmp 'review';$paths.State=Join-Path $paths.Root 'state.json';$paths.Runs=Join-Path $paths.Root 'runs';$paths.Latest=Join-Path $paths.Root 'LATEST.txt';$paths.StopFile=Join-Path $paths.Root 'STOP.txt'
 $state=New-StreetLegacyReviewState;[void](Sync-StreetLegacyReviewState -StreetWorkspace $ws -Paths $paths -State $state);$caught=$null
 try{[void](Get-StreetLegacyReviewRecordText -Entry $state.entries[0] -Paths $paths)}catch{$caught=Get-StreetLegacyInputFailureInfo -Exception $_.Exception}
 if($null -ne $caught){[void](Set-StreetLegacyReviewQuarantine -Paths $paths -State $state -ContentHash $caught.ContentHash -Issue $caught.Code -Detail $caught.Message)};[void](Sync-StreetLegacyReviewState -StreetWorkspace $ws -Paths $paths -State $state);$row=$state.entries[0]
 Assert-ControllerReliability ($null -ne $caught -and [string]$caught.Code -eq 'EMPTY_RECORD' -and [bool]$row.sourceQuarantined -and -not [bool]$row.sourceActive -and [string]$row.louisStatus -eq 'pending' -and [string]$row.caineStatus -eq 'pending') 'EMPTY_LEGACY_RECORD_QUARANTINE' 'zero-byte e3b0 record is preserved, inactive, and not falsely reviewed'
}finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue}}
$id1=Get-StreetStableControllerTaskId -Scope 'cp2' -Keys @('a','b');$id2=Get-StreetStableControllerTaskId -Scope 'cp2' -Keys @('a','b');$id3=Get-StreetStableControllerTaskId -Scope 'cp2' -Keys @('a','c')
Assert-ControllerReliability ($id1 -eq $id2 -and $id1 -ne $id3 -and $id1 -match '^satask-[0-9a-f]{24}$') 'STABLE_CONTROLLER_TASK_ID' 'same workflow keys reproduce one deterministic controller task id'
$uri=ConvertTo-StreetFileUri -Path 'C:\Temp\Street Advisory\LATEST.txt';Assert-ControllerReliability ($uri -eq 'file:///C:/Temp/Street%20Advisory/LATEST.txt') 'FILE_URI_FORMATTING' ('uri='+$uri)
Write-Host ('CONTROLLER RELIABILITY RETEST: PASS='+[string]$pass+' FAIL='+[string]$fail)
if(-not $NoPause){[void](Read-Host 'Press Enter to close')};if($fail -gt 0){exit 1}else{exit 0}
