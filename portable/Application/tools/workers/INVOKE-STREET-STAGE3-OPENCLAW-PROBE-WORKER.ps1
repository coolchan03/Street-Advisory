param(
    [Parameter(Mandatory=$true)][string]$PackRoot,
    [Parameter(Mandatory=$true)][string]$OpenClawPath,
    [Parameter(Mandatory=$true)][ValidateSet('plugins-list')][string]$Operation,
    [Parameter(Mandatory=$true)][string]$ResultPath,
    [Parameter(Mandatory=$true)][string]$ProgressPath,
    [ValidateRange(30,300)][int]$TimeoutSeconds=240
)
$ErrorActionPreference='Stop'
$libRoot=Join-Path $PackRoot 'lib'
. (Join-Path $libRoot 'PortableWorker.ps1')
foreach($library in @('PathCompat.ps1','HostAdapter.ps1','AtomicFiles.ps1','PortableRuntime.ps1')){. (Join-Path $libRoot $library)}
try{
    $arguments=@()
    $operationLabel=''
    switch($Operation){
        'plugins-list' {$arguments=@('plugins','list','--json');$operationLabel='plugins list --json'}
    }
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'openclaw-probe-start' -Detail ('Running bundled OpenClaw '+$operationLabel+' against the Stage 3 USB-resident OpenClaw state.')
    $capture=Invoke-StreetPortableCommandCapture -FilePath $OpenClawPath -Arguments $arguments -TimeoutSeconds $TimeoutSeconds
    if(-not [bool]$capture.Success){throw ('Bundled OpenClaw '+$operationLabel+' failed: '+[string]$capture.Output)}
    $result=[pscustomobject][ordered]@{Success=$true;Operation=$Operation;ExitCode=[int]$capture.ExitCode;Output=[string]$capture.Output}
    Write-StreetPortableWorkerJson -Path $ResultPath -Object $result -Depth 6
    Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'openclaw-probe-complete' -Detail ('Bundled OpenClaw '+$operationLabel+' passed.')
    exit 0
}catch{
    $result=[pscustomobject][ordered]@{Success=$false;Operation=$Operation;ExitCode=3;Output=[string]$_.Exception.Message}
    try{Write-StreetPortableWorkerJson -Path $ResultPath -Object $result -Depth 6}catch{}
    try{Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'openclaw-probe-failed' -Detail ([string]$_.Exception.Message)}catch{}
    exit 3
}
