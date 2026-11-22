[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$PortableRoot,[switch]$OperationalOnly,[switch]$NoPause)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PortableRoot)
$manifestPath=Join-Path $root 'portable-runtime.json'
$results=New-Object 'System.Collections.Generic.List[object]'
function Read-StreetPortableCertificationJsonBootstrapBounded {
    param([Parameter(Mandatory=$true)][string]$Path,[ValidateRange(1,16777216)][int]$MaximumBytes=262144,[string]$Description='portable certification JSON')
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ($Description+' is missing: '+$Path)}
    $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if([int64]$item.Length -gt [int64]$MaximumBytes){throw ('PORTABLE_CERTIFICATION_JSON_TOO_LARGE: '+$Description+' exceeds '+[string]$MaximumBytes+' bytes: '+$Path)}
    return ([IO.File]::ReadAllText($Path,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop)
}
function Add-PortableResult([string]$Name,[bool]$Success,[string]$Detail){$results.Add([pscustomobject][ordered]@{name=$Name;status=$(if($Success){'PASS'}else{'FAIL'});detail=$Detail})}
function Invoke-Probe([string]$Name,[string]$FilePath,[string[]]$Arguments,[hashtable]$Environment=@{},[int]$TimeoutSeconds=60,[switch]$RetryOnTimeout,[int]$RetryTimeoutSeconds=120){
    try{
        $probe=Invoke-StreetPortableCommandCapture -FilePath $FilePath -Arguments $Arguments -TimeoutSeconds $TimeoutSeconds -Environment $Environment
        if($probe.Success){Add-PortableResult $Name $true (([string]$probe.Output).Trim());return}
        if($RetryOnTimeout -and [bool]$probe.TimedOut){
            Start-Sleep -Milliseconds 500
            $retry=Invoke-StreetPortableCommandCapture -FilePath $FilePath -Arguments $Arguments -TimeoutSeconds $RetryTimeoutSeconds -Environment $Environment
            if($retry.Success){Add-PortableResult $Name $true ('cold-start retry PASS; first attempt timed out after '+[string]$TimeoutSeconds+' seconds; '+(([string]$retry.Output).Trim()));return}
            Add-PortableResult $Name $false ('cold-start retry failed; first attempt timed out after '+[string]$TimeoutSeconds+' seconds; retry exit='+[string]$retry.ExitCode+'; '+([string]$retry.Output).Trim());return
        }
        Add-PortableResult $Name $false ('exit='+[string]$probe.ExitCode+'; '+([string]$probe.Output).Trim())
    }catch{Add-PortableResult $Name $false $_.Exception.Message}
}
try{
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'portable-runtime.json is missing.'}
    $manifest=Read-StreetPortableCertificationJsonBootstrapBounded -Path $manifestPath -MaximumBytes 262144 -Description 'portable runtime manifest'
    $appRoot=Join-Path $root 'Application'
    # U4 must not execute USB libraries before attesting them when it is launched
    # from the current extracted certification package. Select that package as
    # the trusted verifier/control source first. A root-level self-hosted copy
    # cannot independently prove current-package bytes and therefore fails U4.
    $packageCoreCandidate=Split-Path -Parent $PSScriptRoot
    $packageManifestCandidate=Join-Path $packageCoreCandidate 'PACKAGE-MANIFEST.json'
    if((Test-Path -LiteralPath $packageManifestCandidate -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $packageCoreCandidate 'lib/PortableRuntime.ps1') -PathType Leaf)){
        $certificationCoreRoot=[IO.Path]::GetFullPath($packageCoreCandidate)
        $certificationToolsRoot=[IO.Path]::GetFullPath($PSScriptRoot)
        $certificationProvenance='CURRENT_EXTRACTED_PACKAGE'
    }else{
        throw 'U4 certification must be run from the current extracted Street Advisory package so USB code is not trusted before attestation. Use START-STREET-PORTABLE-ONECLICK.bat or the host Street portable dashboard.'
    }
    $instanceOk=([string]$manifest.portableInstanceId -match '^[0-9a-fA-F]{32}$')
    $portableMode=[string]$manifest.portableMode;$statePolicy=[string]$manifest.portableStatePolicy
    $statePolicyOk=($instanceOk -and (($portableMode -eq 'prepared-portable' -and $statePolicy -eq 'direct-portable-state') -or ($portableMode -eq 'fully-self-contained-windows' -and $statePolicy -eq 'usb-authoritative-mutable-state')))
    Add-PortableResult 'Portable mutable-state policy' $statePolicyOk $(if($statePolicyOk){'mode='+$portableMode+'; policy='+$statePolicy+'; portableInstanceId='+[string]$manifest.portableInstanceId}else{'unsupported mode/state-policy combination or invalid portableInstanceId: mode='+$portableMode+'; policy='+$statePolicy})
    foreach($relative in @('PathCompat.ps1','AtomicFiles.ps1','HostAdapter.ps1','ControllerLock.ps1','PortableRuntime.ps1','PortableSync.ps1','PortableSession.ps1')){. (Join-Path $certificationCoreRoot ('lib/'+$relative))}
    Add-PortableResult 'Certification code provenance' $true ('Trusted verification/control code loaded from current extracted package: '+$certificationCoreRoot)
    try{$stateRoots=Assert-StreetPortableAuthoritativeStateRoots -PortableRoot $root;$space=Assert-StreetPortableRuntimeFreeSpace -PortableRoot $root;Add-PortableResult 'USB state containment and reserve' $true ('Street='+[string]$stateRoots.StreetRoot+'; OpenClaw='+[string]$stateRoots.OpenClawRoot+'; freeBytes='+[string]$space.AvailableBytes+'; minimumReserve='+[string]$space.MinimumFreeBytes)}catch{Add-PortableResult 'USB state containment and reserve' $false $_.Exception.Message}
    $verifyScript=Join-Path $certificationToolsRoot 'VERIFY-STREET-PORTABLE.ps1'
    $receiptPath=Join-Path $root '.portable-runtime\last-full-verification.json'
    if(-not(Test-Path -LiteralPath $receiptPath -PathType Leaf)){throw 'U3 full verification receipt is missing. Run U3 successfully before U4.'}
    try{$receipt=Read-StreetPortableRuntimeJsonBounded -Path $receiptPath -MaximumBytes 4194304 -Description 'U3 full verification receipt'}catch{throw ('U3 full verification receipt is unreadable: '+$_.Exception.Message)}
    if([string]$receipt.portableInstanceId -cne [string]$manifest.portableInstanceId){throw 'U3 verification receipt belongs to a different portable instance. Run U3 again.'}
    $currentInventorySha=Get-StreetPortableFileSha256 -Path (Join-Path $root 'portable-integrity.json')
    if([string]$receipt.inventorySha256 -cne [string]$currentInventorySha){throw 'U3 verification receipt does not match the current portable inventory. Run U3 again.'}
    try{$verification=& $verifyScript -Root $root -Quick -NoPause;if($null -eq $verification -or -not[bool]$verification.Success){throw 'Verifier did not return PASS.'};Add-PortableResult 'Portable immutable integrity' $true ('U3 full receipt accepted; quick preflight files='+[string]$verification.FileCount+'; schema='+[string]$verification.SchemaVersion)}catch{Add-PortableResult 'Portable immutable integrity' $false $_.Exception.Message}
    try{$syncPreflight=Test-StreetPortableKnowledgeSyncPreflight -Root $root;if(-not $syncPreflight.Success){throw (@($syncPreflight.Errors)-join ' | ')};Add-PortableResult 'Knowledge-sync quick preflight' $true ('critical files checked='+[string]$syncPreflight.CheckedFiles+'; model/runtime blobs intentionally not re-hashed')}catch{Add-PortableResult 'Knowledge-sync quick preflight' $false $_.Exception.Message}

    # Prove the layout-derived operational application/control closure installed on the USB is
    # exactly the same closure shipped by this certification package.
    try{
        function Resolve-CertificationControlSource([string]$Relative){
            $normalized=$Relative.Replace([string][char]92,'/')
            if($normalized.StartsWith('Application/tools/')){return (Join-Path $certificationToolsRoot $normalized.Substring('Application/tools/'.Length))}
            if($normalized.StartsWith('Application/lib/')){return (Join-Path $certificationCoreRoot ('lib/'+$normalized.Substring('Application/lib/'.Length)))}
            if($normalized.StartsWith('Application/')){return (Join-Path $certificationCoreRoot $normalized.Substring('Application/'.Length))}
            return (Join-Path $certificationToolsRoot $normalized)
        }
        $launchClosure=@(Get-StreetPortableLaunchControlClosure -OperationalOnly:$OperationalOnly)
        foreach($relative in $launchClosure){
            $expected=Resolve-CertificationControlSource -Relative ([string]$relative)
            $installed=Join-Path $root ([string]$relative)
            if(-not(Test-Path -LiteralPath $expected -PathType Leaf)){throw ('certification source is missing: '+[string]$relative)}
            if(-not(Test-Path -LiteralPath $installed -PathType Leaf)){throw ('installed launch-control file is missing: '+[string]$relative)}
            $expectedHash=Get-StreetPortableFileSha256 -Path $expected;$installedHash=Get-StreetPortableFileSha256 -Path $installed
            if($installedHash -cne $expectedHash){throw ('installed launch-control hash mismatch: '+[string]$relative)}
        }
        $closureScope=if($OperationalOnly){'operational runtime (package-only quick harness excluded)'}else{'full software'}
        Add-PortableResult 'Portable launch-control revision' $true ('Layout-derived '+$closureScope+' application/control closure matches this certification package; files='+[string]$launchClosure.Count)
    }catch{Add-PortableResult 'Portable launch-control revision' $false $_.Exception.Message}

    $usbProbePaths=New-Object 'System.Collections.Generic.List[string]'
    try{
        $probeId=[guid]::NewGuid().ToString('N')
        $streetProbe=Join-Path (Join-Path $root 'StreetAdvisoryData') ('portable-certification/direct-write-'+$probeId+'.txt')
        $openClawProbe=Join-Path (Join-Path $root 'OpenClawState') ('.street-direct-write-'+$probeId+'.txt')
        foreach($probePath in @($streetProbe,$openClawProbe)){
            $parent=Split-Path -Parent $probePath
            if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
            $payload='usb-authoritative-'+$probeId
            [IO.File]::WriteAllText($probePath,$payload,(New-Object Text.UTF8Encoding($false)))
            [void]$usbProbePaths.Add($probePath)
            if(-not(Test-Path -LiteralPath $probePath -PathType Leaf)){throw ('direct USB state probe was not created: '+$probePath)}
            if([IO.File]::ReadAllText($probePath,[Text.Encoding]::UTF8) -cne $payload){throw ('direct USB state probe read-back mismatch: '+$probePath)}
        }
        foreach($probePath in $usbProbePaths.ToArray()){Remove-Item -LiteralPath $probePath -Force -ErrorAction Stop}
        $usbProbePaths.Clear()
        Add-PortableResult 'Direct USB state persistence' $true 'StreetAdvisoryData and OpenClawState accepted direct write/read/delete probes on the portable drive; no host-local staging was used'
    }catch{Add-PortableResult 'Direct USB state persistence' $false $_.Exception.Message}
    finally{foreach($probePath in $usbProbePaths.ToArray()){Remove-Item -LiteralPath $probePath -Force -ErrorAction SilentlyContinue}}

    $modelsRoot=Join-Path $root 'OllamaModels'
    try{$modelCheck=Test-StreetPortableOllamaModelStore -ModelsRoot $modelsRoot;if(-not $modelCheck.Success){throw (@($modelCheck.Errors)-join ' | ')};$tagOk=Test-StreetPortableOllamaRequiredTag -ModelsRoot $modelsRoot -ModelTag ([string]$manifest.requiredOllamaTag);if(-not $tagOk){throw ('required tag missing: '+[string]$manifest.requiredOllamaTag)};Add-PortableResult 'Model store' $true ('requiredOllamaTag='+[string]$manifest.requiredOllamaTag+'; manifests='+[string]$modelCheck.ManifestCount)}catch{Add-PortableResult 'Model store' $false $_.Exception.Message}

    $backupRoot=Join-Path $root 'OpenClawBackup';$archives=@(Get-ChildItem -LiteralPath $backupRoot -File -Filter '*.tar.gz' -ErrorAction SilentlyContinue)
    $backupOk=([bool]$manifest.verifiedOpenClawBackup -and $archives.Count -ge 1)
    Add-PortableResult 'OpenClaw backup' $backupOk $(if($backupOk){'verified recovery archives='+[string]$archives.Count+'; '+(@($archives.Name)-join ',')}else{'no verified .tar.gz recovery archive is available'})

    $node=Join-Path $root 'Runtime\Node\node.exe';$python=Join-Path $root 'Runtime\Python\python.exe'
    $ollama=Resolve-StreetPortableRelativePath -Root $root -RelativePath ([string]$manifest.portableOllamaCommand)
    $openclaw=Resolve-StreetPortableRelativePath -Root $root -RelativePath ([string]$manifest.portableOpenClawCommand)
    $portablePath=(Split-Path -Parent $node)+[IO.Path]::PathSeparator+(Split-Path -Parent $openclaw)+[IO.Path]::PathSeparator+(Split-Path -Parent $ollama)
    Invoke-Probe 'Ollama runtime' $ollama @('--version') @{PATH=$portablePath} 45
    Invoke-Probe 'Node runtime' $node @('--version') @{PATH=$portablePath} 30 -RetryOnTimeout -RetryTimeoutSeconds 120
    Invoke-Probe 'Python runtime' $python @('-c','import pymupdf; import sys; print(sys.version.split()[0]); raise SystemExit(0 if sys.version_info >= (3,10) else 1)') @{PATH=$portablePath} 45 -RetryOnTimeout -RetryTimeoutSeconds 120
    Invoke-Probe 'OpenClaw runtime' $openclaw @('--version') @{PATH=$portablePath} 60

    $passCount=@($results|Where-Object status -eq 'PASS').Count;$failCount=@($results|Where-Object status -eq 'FAIL').Count
    $report=[pscustomobject][ordered]@{schemaVersion=1;resultType='PORTABLE_CERTIFICATION';portableRoot=$root;releaseVersion=[string]$manifest.releaseVersion;portableMode=[string]$manifest.portableMode;completedAt=(Get-Date).ToString('o');passCount=$passCount;failCount=$failCount;results=@($results|ForEach-Object{$_})}
    $reportRoot=Join-Path $root 'StreetAdvisoryData\portable-certification';New-Item -ItemType Directory -Path $reportRoot -Force|Out-Null
    $reportPath=Join-Path $reportRoot 'LATEST.json';[IO.File]::WriteAllText($reportPath,($report|ConvertTo-Json -Depth 8)+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))
    Write-Host ('PORTABLE_CERTIFICATION: PASS='+[string]$passCount+' FAIL='+[string]$failCount) -ForegroundColor $(if($failCount -eq 0){'Green'}else{'Red'})
    foreach($row in $results){Write-Host ('['+[string]$row.status+'] '+[string]$row.name+' :: '+[string]$row.detail) -ForegroundColor $(if([string]$row.status -eq 'PASS'){'Green'}else{'Red'})}
    Write-Host ('Report: '+$reportPath)
    if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
    if($failCount -gt 0){exit 1}else{exit 0}
}catch{
    Write-Host ('PORTABLE_CERTIFICATION failed before completion: '+$_.Exception.Message) -ForegroundColor Red
    exit 1
}
