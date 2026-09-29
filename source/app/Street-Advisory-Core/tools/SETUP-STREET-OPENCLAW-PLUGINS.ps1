param([string]$PackageRoot='')
$ErrorActionPreference='Stop'
$scriptPath=[IO.Path]::GetFullPath($MyInvocation.MyCommand.Path)
$coreRoot=[IO.Path]::GetFullPath((Split-Path -Parent (Split-Path -Parent $scriptPath)))
$packageRoot=if([string]::IsNullOrWhiteSpace($PackageRoot)){[IO.Path]::GetFullPath((Split-Path -Parent (Split-Path -Parent $coreRoot)))}else{[IO.Path]::GetFullPath($PackageRoot)}
$verifyScript=Join-Path $coreRoot 'tools\VERIFY-STREET-RELEASE-PACKAGE.ps1'
$resolverScript=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'

function Invoke-F49Child {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $powershell=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    & $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ScriptPath @Arguments
    if($LASTEXITCODE -ne 0){throw ('Child PowerShell failed: '+$ScriptPath+'; exit='+[string]$LASTEXITCODE)}
}
function Get-F49PortableRoot {
    $powershell=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-f49-resolver-'+[guid]::NewGuid().ToString('N')+'.txt')
    try{
        $rows=@(& $powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolverScript 2> $stderr|ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
        if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw 'F49_PLUGIN_SETUP_PORTABLE_ROOT_FAILED'}
        return [IO.Path]::GetFullPath($rows[0])
    }finally{Remove-Item -LiteralPath $stderr -Force -ErrorAction SilentlyContinue}
}
function Invoke-F49PluginCommand {
    param([Parameter(Mandatory=$true)][string]$OpenClawPath,[Parameter(Mandatory=$true)][string[]]$Arguments,[Parameter(Mandatory=$true)][string]$Label,[int]$TimeoutSeconds=600)
    Write-Host ('OpenClaw plugin setup: '+$Label+' ...') -ForegroundColor Cyan
    $capture=Invoke-StreetPortableCommandCapture -FilePath $OpenClawPath -Arguments $Arguments -TimeoutSeconds $TimeoutSeconds -ProgressIntervalSeconds 15 -ProgressMessage ('OpenClaw plugin setup: '+$Label)
    return $capture
}

Write-Host '==========================================================================' -ForegroundColor Cyan
Write-Host ' STREET ADVISORY - F49 CONTROLLED OPENCLAW PLUGIN SETUP' -ForegroundColor Cyan
Write-Host '==========================================================================' -ForegroundColor Cyan
Write-Host 'This is a one-time controlled provisioning action. Normal Street startup does not install or update plugins.'

$portableRoot='';$manifest=$null;$usbSession=$null;$upstream=$null;$completed=$false;$primaryError='';$cleanupError=''
$oldState=$env:OPENCLAW_STATE_DIR;$oldConfig=$env:OPENCLAW_CONFIG_PATH;$oldOpenClaw=$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH
try{
    Invoke-F49Child -ScriptPath $verifyScript -Arguments @('-CoreRoot',$coreRoot)
    $portableRoot=Get-F49PortableRoot
    foreach($lib in @('PathCompat.ps1','HostAdapter.ps1','AtomicFiles.ps1','PortableRuntime.ps1','PortableSync.ps1','PortableSession.ps1','PortableWorker.ps1','PortableOpenClawCache.ps1','PortableOpenClawUpstream.ps1','PortableOpenClawPluginPortfolio.ps1')){. (Join-Path $coreRoot ('lib\'+$lib))}
    $manifestPath=Join-Path $portableRoot 'portable-runtime.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'F49_PLUGIN_SETUP_MANIFEST_MISSING'}
    $manifest=Read-StreetPortableJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'OpenClaw plugin setup portable runtime manifest'
    $openClawPath=Resolve-StreetPortableRelativePath -Root $portableRoot -RelativePath ([string]$manifest.portableOpenClawCommand)
    if(-not(Test-Path -LiteralPath $openClawPath -PathType Leaf)){throw ('F49_PLUGIN_SETUP_OPENCLAW_MISSING: '+$openClawPath)}
    [void](Assert-StreetPortableLegacyOpenClawCacheReadyForUsbDirectMode -PortableRoot $portableRoot -Manifest $manifest)
    $usbSession=Start-StreetPortableUsbStateSession -PortableRoot $portableRoot -Manifest $manifest
    $upstream=Initialize-StreetPortableUpstreamOpenClawEnvironment -PortableRoot $portableRoot -OpenClawStateRoot ([string]$usbSession.OpenClawRoot) -RuntimeDirectory ([string]$usbSession.RuntimeRoot) -OriginalOpenClawCommand $openClawPath
    $openClawPath=[string]$upstream.WrapperPath
    $env:OPENCLAW_STATE_DIR=[string]$usbSession.OpenClawRoot
    $activeConfig=Join-Path $env:OPENCLAW_STATE_DIR 'openclaw.active.json'
    $legacyConfig=Join-Path $env:OPENCLAW_STATE_DIR 'openclaw.json'
    $env:OPENCLAW_CONFIG_PATH=if(Test-Path -LiteralPath $activeConfig -PathType Leaf){$activeConfig}else{$legacyConfig}
    $env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH=$openClawPath

    $versionCapture=Invoke-F49PluginCommand -OpenClawPath $openClawPath -Arguments @('--version') -Label 'version probe' -TimeoutSeconds 60
    $openClawVersion=if([bool]$versionCapture.Success){([string]$versionCapture.Output).Trim()}else{'unknown'}
    $results=New-Object 'System.Collections.Generic.List[object]'
    foreach($spec in @(Get-StreetPortableOpenClawPluginPortfolio)){
        $installed=$false;$enabled=$false;$runtimeVerified=$false;$detail=''
        try{
            if([bool]$spec.Bundled){
                $enable=Invoke-F49PluginCommand -OpenClawPath $openClawPath -Arguments @('plugins','enable',[string]$spec.Id) -Label ('enable '+[string]$spec.Id) -TimeoutSeconds 180
                if(-not[bool]$enable.Success){throw ([string]$enable.Output)}
                $installed=$true;$enabled=$true
            }else{
                $inspectExisting=Invoke-F49PluginCommand -OpenClawPath $openClawPath -Arguments @('plugins','inspect',[string]$spec.Id,'--runtime','--json') -Label ('inspect existing '+[string]$spec.Id) -TimeoutSeconds 90
                if(-not[bool]$inspectExisting.Success){
                    $install=Invoke-F49PluginCommand -OpenClawPath $openClawPath -Arguments @('plugins','install',[string]$spec.Package,'--pin') -Label ('install pinned '+[string]$spec.Package) -TimeoutSeconds 600
                    if(-not[bool]$install.Success){throw ([string]$install.Output)}
                }
                $installed=$true
                $enable=Invoke-F49PluginCommand -OpenClawPath $openClawPath -Arguments @('plugins','enable',[string]$spec.Id) -Label ('enable '+[string]$spec.Id) -TimeoutSeconds 180
                if(-not[bool]$enable.Success){throw ([string]$enable.Output)}
                $enabled=$true
            }
            $inspect=Invoke-F49PluginCommand -OpenClawPath $openClawPath -Arguments @('plugins','inspect',[string]$spec.Id,'--runtime','--json') -Label ('runtime inspect '+[string]$spec.Id) -TimeoutSeconds 120
            if(-not[bool]$inspect.Success){throw ([string]$inspect.Output)}
            $runtimeVerified=$true;$detail='ready'
        }catch{$detail=[string]$_.Exception.Message}
        $results.Add([pscustomobject][ordered]@{id=[string]$spec.Id;package=[string]$spec.Package;bundled=[bool]$spec.Bundled;installed=$installed;enabled=$enabled;runtimeVerified=$runtimeVerified;ready=($installed -and $enabled -and $runtimeVerified);detail=$detail})
    }

    $streetState=Join-Path $portableRoot 'StreetAdvisoryData'
    [void](Clear-StreetPortableUpstreamOpenClawTemp -UpstreamEnvironment $upstream)
    [void](Complete-StreetPortableUsbStateSession -PortableRoot $portableRoot -Session $usbSession)
    $usbSession=$null
    $completed=$true
    # Publish readiness only after direct USB OpenClaw commands completed and portable temp was cleaned.
    $statusPath=Write-StreetPortableOpenClawPluginPortfolioStatus -StateRoot $streetState -PluginResults @($results.ToArray()) -OpenClawVersion $openClawVersion
    $ready=@($results|Where-Object{[bool]$_.ready}).Count;$total=$results.Count
    Write-Host ('PLUGIN SETUP COMPLETE: ready='+[string]$ready+'/'+[string]$total+'; OpenClawState=USB-DIRECT') -ForegroundColor $(if($ready -eq $total){'Green'}else{'Yellow'})
    Write-Host ('Status: '+$statusPath)
}catch{$primaryError=[string]$_.Exception.Message}finally{
    if($null -ne $upstream){try{[void](Clear-StreetPortableUpstreamOpenClawTemp -UpstreamEnvironment $upstream)}catch{$cleanupError=[string]$_.Exception.Message}}
    if(-not $completed -and $null -ne $usbSession -and -not[string]::IsNullOrWhiteSpace($portableRoot)){try{[void](Complete-StreetPortableUsbStateSession -PortableRoot $portableRoot -Session $usbSession)}catch{$cleanupError=[string]$_.Exception.Message}}
    $env:OPENCLAW_STATE_DIR=$oldState;$env:OPENCLAW_CONFIG_PATH=$oldConfig;$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH=$oldOpenClaw
}
if(-not[string]::IsNullOrWhiteSpace($primaryError)){
    $message='primary='+$primaryError;if(-not[string]::IsNullOrWhiteSpace($cleanupError)){$message+=' | cleanup='+$cleanupError}
    Write-Host ('PLUGIN SETUP FAILED: '+$message) -ForegroundColor Red;exit 1
}
if(-not[string]::IsNullOrWhiteSpace($cleanupError)){Write-Host ('PLUGIN SETUP FAILED: cleanup='+$cleanupError) -ForegroundColor Red;exit 1}
exit 0
