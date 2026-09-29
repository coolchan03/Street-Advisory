[CmdletBinding()]
param([int]$PollSeconds=3,[switch]$Once,[switch]$NoPause,[int]$ParentProcessId=0,[AllowEmptyString()][string]$ParentProcessStartUtc='')
$ErrorActionPreference='Stop'
function Test-StreetBridgeParentAlive {
    if($ParentProcessId -le 0){return $true}
    try{
        $parent=Get-StreetProcessScalarSnapshot -ProcessId $ParentProcessId
        if(-not [bool]$parent.Alive){return $false}
        if([string]::IsNullOrWhiteSpace($ParentProcessStartUtc)){return $true}
        $expected=[DateTime]::Parse($ParentProcessStartUtc).ToUniversalTime()
        $actual=[DateTime]::Parse([string]$parent.StartUtc).ToUniversalTime()
        return ([Math]::Abs(($actual-$expected).TotalSeconds) -lt 2)
    }catch{return $false}
}
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\HostAdapter.ps1','lib\OpenClawMemory.ps1','lib\ArtifactRecord.ps1','lib\KnowledgeLifecycle.ps1','lib\CaineCommandBridge.ps1')){
    $path=Join-Path $PackRoot $relative;if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing Caine bridge component: '+$relative)};. $path
}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
if(-not [bool]$releaseProfile.CaineCommandBridgeEnabled){throw 'Caine command bridge is disabled by the release profile.'}
$caineWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId 'caine'
if([string]::IsNullOrWhiteSpace($caineWorkspace)){throw 'Could not resolve the Caine OpenClaw workspace.'}
$homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
$bridgeRoot=Join-Path $homeRoot 'caine-web-bridge';New-Item -ItemType Directory -Path $bridgeRoot -Force|Out-Null
$stopPath=Join-Path $bridgeRoot 'STOP.txt'
if($PollSeconds -lt 2){$PollSeconds=2}
Write-Host ('Street Advisory v'+[string]$releaseProfile.Version+' Caine web-command bridge') -ForegroundColor Cyan
Write-Host ('Caine workspace: '+$caineWorkspace)
Write-Host 'Allowed commands: STATUS | RUN_KNOWLEDGE_MAINTENANCE | RUN_REGULAR_UNIT | SAFE_STOP'
Write-Host 'Caine has no exec/shell permission; this bridge alone validates and invokes allow-listed controller operations.' -ForegroundColor DarkGray
Write-Host ''
do{
    if(-not(Test-StreetBridgeParentAlive)){Write-Host 'Parent dashboard closed; Caine bridge exiting.' -ForegroundColor DarkGray;break}
    if(Test-Path -LiteralPath $stopPath -PathType Leaf){Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue;break}
    try{$result=Invoke-StreetCaineCommandBridgeOnce -PackRoot $PackRoot -CaineWorkspace $caineWorkspace;if($result.Processed){Write-Host ((Get-Date -Format 'HH:mm:ss')+' '+$result.Command+' -> '+$result.Status) -ForegroundColor $(if($result.Status -eq 'PASS'){'Green'}else{'Yellow'})}}catch{Write-Host ('Bridge request error: '+$_.Exception.Message) -ForegroundColor Yellow}
    if($Once){break};Start-Sleep -Seconds $PollSeconds
}while($true)
if(-not $NoPause -and $Once){[void](Read-Host 'Press Enter to close')}
