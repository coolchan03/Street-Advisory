param([Parameter(Mandatory=$true)][string]$PackRoot,[Parameter(Mandatory=$true)][string]$ResultPath,[Parameter(Mandatory=$true)][string]$ProgressPath,[Parameter(Mandatory=$true)][int]$GatewayTimeoutSeconds)
$ErrorActionPreference='Stop'
$libRoot=Join-Path $PackRoot 'lib'
. (Join-Path $libRoot 'PortableWorker.ps1')
foreach($library in @('PathCompat.ps1','HostAdapter.ps1','AtomicFiles.ps1','ControllerLock.ps1','PortableSession.ps1')){. (Join-Path $libRoot $library)}
try{
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'gateway-controller-start' -Detail 'Starting owned private Gateway controller.'
    $gateway=Invoke-StreetPortableGatewayControl -Action start -TimeoutSeconds $GatewayTimeoutSeconds -ProgressPath $ProgressPath
    $result=[pscustomobject]@{Success=[bool]$gateway.Success;Detail=[string]$gateway.Output}
    Write-StreetPortableWorkerJson -Path $ResultPath -Object $result -Depth 6
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'gateway-controller-complete' -Detail ([string]$result.Detail)
    if(-not $result.Success){exit 2}
    exit 0
}catch{
    $result=[pscustomobject]@{Success=$false;Detail=$_.Exception.Message}
    try{Write-StreetPortableWorkerJson -Path $ResultPath -Object $result -Depth 6}catch{}
    try{Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'gateway-controller-failed' -Detail ([string]$_.Exception.Message)}catch{}
    exit 3
}
