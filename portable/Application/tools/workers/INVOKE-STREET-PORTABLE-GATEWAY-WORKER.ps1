param([Parameter(Mandatory=$true)][string]$PackRoot,[Parameter(Mandatory=$true)][string]$ResultPath,[Parameter(Mandatory=$true)][string]$ProgressPath,[Parameter(Mandatory=$true)][int]$GatewayTimeoutSeconds)
$ErrorActionPreference='Stop'
$libRoot=Join-Path $PackRoot 'lib'
. (Join-Path $libRoot 'PortableWorker.ps1')
foreach($library in @('PathCompat.ps1','HostAdapter.ps1','AtomicFiles.ps1','ControllerLock.ps1','PortableSession.ps1')){. (Join-Path $libRoot $library)}
try{
    # The controller budget passed from the launcher is an advisory gate; the launcher's
    # parent bounded-worker deadline is the binding wall. Padding the internal readiness
    # probe keeps this worker alive past its own 240s controller budget so a gateway that
    # becomes /startupz-ready shortly after 240s (cold USB cold-import observed ~227s
    # listen / ~233s ready) is reported as Success instead of throwing and skipping the
    # launcher's parent-deadline "ready anyway, continue" valve. The parent kill at its
    # wall still classifies a genuinely-unready gateway correctly.
    # F135: slow/cold USB media can need more than 10 minutes for a first Gateway start (observed:
    # node took ~8 minutes before its first log line, then ~2.5 minutes to become ready). Allow up to
    # 20 minutes here and lift the matching 600-second cap inside the session library for this worker only.
    $effectiveGatewayTimeoutSeconds=[Math]::Min(1200,$GatewayTimeoutSeconds+60)
    try{
        $gatewayControlCommand=Get-Command Invoke-StreetPortableGatewayControl -CommandType Function -ErrorAction Stop
        $gatewayControlCap='$gatewayLimit=[math]::Min(600,[math]::Max(10,$TimeoutSeconds))'
        if($gatewayControlCommand.Definition.Contains($gatewayControlCap)){
            $gatewayControlSource=$gatewayControlCommand.Definition.Replace($gatewayControlCap,'$gatewayLimit=[math]::Min(1200,[math]::Max(10,$TimeoutSeconds))')
            Set-Item -Path function:script:Invoke-StreetPortableGatewayControl -Value ([scriptblock]::Create($gatewayControlSource))
        }
    }catch{}
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'gateway-controller-start' -Detail ('Starting owned private Gateway controller (requested '+[string]$GatewayTimeoutSeconds+'s; effective '+[string]$effectiveGatewayTimeoutSeconds+'s so the launcher parent deadline governs final classification).')
    $gateway=Invoke-StreetPortableGatewayControl -Action start -TimeoutSeconds $effectiveGatewayTimeoutSeconds -ProgressPath $ProgressPath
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
