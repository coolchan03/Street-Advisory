param([Parameter(Mandatory=$true)][string]$PackRoot,[Parameter(Mandatory=$true)][string]$ResultPath,[Parameter(Mandatory=$true)][string]$ProgressPath)
$ErrorActionPreference='Stop'
$libRoot=Join-Path $PackRoot 'lib'
. (Join-Path $libRoot 'PortableWorker.ps1')
foreach($library in @('ReleaseProfile.ps1','AtomicFiles.ps1','PathCompat.ps1','HostAdapter.ps1','OpenClawMemory.ps1','AgentContextProfile.ps1')){. (Join-Path $libRoot $library)}
try{
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'context-sync-start' -Detail 'Refreshing managed agent context.'
    $sync=Sync-StreetAdvisoryAgentContextProfile -PackRoot $PackRoot -PortableStartup -SkipRuntimePolicy
    $result=[pscustomobject]@{Success=[bool]$sync.Success;Detail='Managed context refresh complete.';Verified=@($sync.Verified)}
    Write-StreetPortableWorkerJson -Path $ResultPath -Object $result -Depth 8
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'context-sync-complete' -Detail ([string]$result.Detail)
    if(-not $result.Success){exit 2}
    exit 0
}catch{
    $result=[pscustomobject]@{Success=$false;Detail=$_.Exception.Message;Verified=@()}
    try{Write-StreetPortableWorkerJson -Path $ResultPath -Object $result -Depth 8}catch{}
    try{Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'context-sync-failed' -Detail ([string]$_.Exception.Message)}catch{}
    exit 3
}
