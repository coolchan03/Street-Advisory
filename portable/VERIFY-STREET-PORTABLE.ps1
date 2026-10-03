[CmdletBinding()]
param([string]$Root='',[switch]$Quick,[switch]$IdentityOnly,[switch]$NoPause,[switch]$ShowProgress)
$ErrorActionPreference='Stop'
function Read-StreetPortableVerifyJsonBootstrapBounded {
    param([Parameter(Mandatory=$true)][string]$Path,[ValidateRange(1,16777216)][int]$MaximumBytes=262144,[string]$Description='portable verification JSON')
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ($Description+' is missing: '+$Path)}
    $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if([int64]$item.Length -gt [int64]$MaximumBytes){throw ('PORTABLE_VERIFY_JSON_TOO_LARGE: '+$Description+' exceeds '+[string]$MaximumBytes+' bytes: '+$Path)}
    return ([System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop)
}
if([string]::IsNullOrWhiteSpace($Root)){$Root=$PSScriptRoot}
$Root=[System.IO.Path]::GetFullPath($Root)
$manifestPath=Join-Path $Root 'portable-runtime.json'
$integrityPath=Join-Path $Root 'portable-integrity.json'
$integrityShaPath=Join-Path $Root 'portable-integrity.sha256'
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){
    $portableFootprints=@('Application','StreetAdvisoryData','OpenClawState','OllamaModels','Runtime','OpenClawBackup','START-STREET-PORTABLE.bat','portable-integrity.json')
    $present=New-Object 'System.Collections.Generic.List[string]'
    foreach($name in $portableFootprints){if(Test-Path -LiteralPath (Join-Path $Root $name)){[void]$present.Add($name)}}
    if($present.Count -gt 0){throw ('INCOMPLETE_PORTABLE_EXPORT: portable-runtime.json is missing but portable payload item(s) exist: '+($present.ToArray()-join ', ')+'. Rerun U1 using this same portable root; the refresh is staged and will not replace the old/partial root until the new copy verifies.')}
    throw 'NOT_A_STREET_PORTABLE_ROOT: portable-runtime.json is missing and no Street Advisory portable payload was recognized. Select the correct portable root or run U1 first.'
}
$manifest=Read-StreetPortableVerifyJsonBootstrapBounded -Path $manifestPath -MaximumBytes 262144 -Description 'portable runtime manifest'
if([int]$manifest.schemaVersion -notin @(3,4,5)){throw 'Unsupported portable runtime schema; expected 3, 4, or 5.'}
$appRoot=Join-Path $Root 'Application'
if($IdentityOnly){
    if(-not(Test-Path -LiteralPath $appRoot -PathType Container)){throw 'Portable identity requires Application directory.'}
    foreach($relative in @('START-STREET-PORTABLE.bat','START-STREET-PORTABLE.ps1','portable-integrity.json','portable-integrity.sha256')){if(-not(Test-Path -LiteralPath (Join-Path $Root $relative) -PathType Leaf)){throw ('Portable identity is incomplete: '+$relative)}}
    if([int]$manifest.schemaVersion -ge 5){
        if($null -eq $manifest.PSObject.Properties['portableInstanceId'] -or [string]$manifest.portableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable identity requires a valid portableInstanceId.'}
        if([string]$manifest.portableMode -eq 'fully-self-contained-windows' -and [string]$manifest.portableStatePolicy -notin @('usb-authoritative-mutable-state','hybrid-local-mutable-state')){throw 'Portable identity has an unsupported mutable-state policy.'}
    }
    Write-Host ('PORTABLE_IDENTITY: PASS | root='+$Root+' | instance='+[string]$manifest.portableInstanceId) -ForegroundColor Green
    return [pscustomobject][ordered]@{Success=$true;IdentityOnly=$true;Root=$Root;PortableInstanceId=[string]$manifest.portableInstanceId;SchemaVersion=[int]$manifest.schemaVersion;PortableMode=[string]$manifest.portableMode}
}
if(-not(Test-Path -LiteralPath $integrityShaPath -PathType Leaf)){throw 'portable-integrity.sha256 is missing.'}
$portableLibRoot=Join-Path $appRoot 'lib'
$toolCoreRoot=Split-Path -Parent $PSScriptRoot
$hostLibRoot=Join-Path $toolCoreRoot 'lib'
$libRoot=if(Test-Path -LiteralPath (Join-Path $hostLibRoot 'PortableRuntime.ps1') -PathType Leaf){$hostLibRoot}else{$portableLibRoot}
if(-not(Test-Path -LiteralPath (Join-Path $libRoot 'PortableRuntime.ps1') -PathType Leaf)){throw 'Application portable runtime library is missing.'}
. (Join-Path $libRoot 'PathCompat.ps1')
. (Join-Path $libRoot 'PortableRuntime.ps1')
$integrityLease=$null
if(-not $Quick){$integrityLease=Enter-StreetPortableIntegrityMutex -Root $Root}
try{
    [void](Assert-StreetPortableRootOnline -Root $Root)
$expectedSha=([System.IO.File]::ReadAllText($integrityShaPath,[System.Text.Encoding]::UTF8)).Trim().ToLowerInvariant()
$actualSha=Get-StreetPortableFileSha256 -Path $integrityPath
if($expectedSha -ne $actualSha){throw 'portable-integrity.json SHA256 does not match portable-integrity.sha256.'}
if($Quick){
    $receiptPath=Join-Path $Root '.portable-runtime\last-full-verification.json'
    if(-not(Test-Path -LiteralPath $receiptPath -PathType Leaf)){throw 'TRUSTED_U3_RECEIPT_REQUIRED: U3 full verification receipt is missing; run U3 before quick verification.'}
    try{$receipt=Read-StreetPortableRuntimeJsonBounded -Path $receiptPath -MaximumBytes 4194304 -Description 'U3 full verification receipt'}catch{throw ('TRUSTED_U3_RECEIPT_REQUIRED: U3 full verification receipt is invalid: '+$_.Exception.Message)}
    if([int]$receipt.schemaVersion -ne 1){throw 'TRUSTED_U3_RECEIPT_REQUIRED: unsupported U3 verification receipt schema; run U3 again.'}
    if([string]$receipt.portableInstanceId -cne [string]$manifest.portableInstanceId){throw 'TRUSTED_U3_RECEIPT_REQUIRED: U3 verification receipt belongs to a different portable instance; run U3 again.'}
    if([string]$receipt.inventorySha256 -cne $actualSha){throw 'TRUSTED_U3_RECEIPT_REQUIRED: U3 verification receipt does not match the current portable inventory; run U3 again.'}
    $structure=$null
    $compiledStructureCommand=Get-Command Test-StreetPortableIntegrityInventoryCompiled -CommandType Function -ErrorAction SilentlyContinue
    if($null -ne $compiledStructureCommand){
        try{$structure=Test-StreetPortableIntegrityInventoryCompiled -Root $Root -InventoryPath $integrityPath -StructureOnly}
        catch{Write-Warning ('Compiled quick structure verifier unavailable; using compatibility structure verifier. '+$_.Exception.Message)}
    }
    if($null -eq $structure){$structure=Test-StreetPortableIntegrityInventoryStructure -Root $Root -InventoryPath $integrityPath}
    if(-not $structure.Success){throw ('Portable quick inventory structure failed: '+(@($structure.Errors)-join ' | '))}
    if([int]$receipt.fileCount -ne [int]$structure.FileCount){throw 'TRUSTED_U3_RECEIPT_REQUIRED: U3 receipt file count does not match the current inventory; run U3 again.'}
    $quickCheck=Test-StreetPortableKnowledgeSyncPreflight -Root $Root
    if(-not $quickCheck.Success){throw ('Portable quick integrity failed: '+(@($quickCheck.Errors)-join ' | '))}
    Write-Host ('Trusted U3 receipt: PASS | verified='+[string]$receipt.verifiedAt+' | files='+[string]$structure.FileCount) -ForegroundColor DarkCyan
    $integrity=[pscustomobject]@{Success=$true;FileCount=[int]$structure.FileCount;Errors=@()}
}else{
    $compiledCommand=Get-Command Test-StreetPortableIntegrityInventoryCompiled -CommandType Function -ErrorAction SilentlyContinue
    if($null -ne $compiledCommand){
        try{
            if($ShowProgress){Write-Host 'Portable verification: using compiled full SHA256 verifier.' -ForegroundColor Cyan}
            $integrity=Test-StreetPortableIntegrityInventoryCompiled -Root $Root -InventoryPath $integrityPath -ShowProgress:$ShowProgress
        }catch{
            Write-Warning ('Compiled portable verifier unavailable; falling back to compatibility verifier. '+$_.Exception.Message)
            $compiledCommand=$null
        }
    }
    if($null -eq $compiledCommand){
        $integrityCommand=Get-Command Test-StreetPortableIntegrityInventory -CommandType Function -ErrorAction Stop
        $supportsProgress=$integrityCommand.Parameters.ContainsKey('ShowProgress')
        if($ShowProgress -and $supportsProgress){$integrity=Test-StreetPortableIntegrityInventory -Root $Root -InventoryPath $integrityPath -ShowProgress}
        else{$integrity=Test-StreetPortableIntegrityInventory -Root $Root -InventoryPath $integrityPath}
    }
    if(-not $integrity.Success){throw ('Portable payload integrity failed: '+(@($integrity.Errors)-join ' | '))}
}
if([bool]$manifest.includedOpenClawState){
    $activeConfig=Join-Path $Root 'OpenClawState\openclaw.active.json'
    $legacyConfig=Join-Path $Root 'OpenClawState\openclaw.json'
    $config=if(Test-Path -LiteralPath $activeConfig -PathType Leaf){$activeConfig}else{$legacyConfig}
    if(-not(Test-Path -LiteralPath $config -PathType Leaf)){throw 'Portable OpenClaw state is declared but neither openclaw.active.json nor openclaw.json is available.'}
    try{[void](Read-StreetPortableRuntimeJsonBounded -Path $config -MaximumBytes 1048576 -Description 'portable OpenClaw config')}catch{throw ('Portable OpenClaw config is invalid JSON: '+$_.Exception.Message)}
}
if([bool]$manifest.includedOllamaModels){
    $modelsRoot=Join-Path $Root 'OllamaModels'
    $models=Test-StreetPortableOllamaModelStore -ModelsRoot $modelsRoot
    if(-not $models.Success){throw ('Portable Ollama model store failed validation: '+(@($models.Errors)-join ' | '))}
    if($null -ne $manifest.PSObject.Properties['requiredOllamaTag'] -and -not[string]::IsNullOrWhiteSpace([string]$manifest.requiredOllamaTag)){
        if(-not(Test-StreetPortableOllamaRequiredTag -ModelsRoot $modelsRoot -ModelTag ([string]$manifest.requiredOllamaTag))){throw ('Portable Ollama model store does not contain the required tag '+[string]$manifest.requiredOllamaTag+'.')}
    }
    Write-Host ('Ollama model store: PASS | manifests='+[string]$models.ManifestCount+' | blob references='+[string]$models.BlobReferenceCount) -ForegroundColor Green
}
$fullMode=([int]$manifest.schemaVersion -ge 5 -and [string]$manifest.portableMode -eq 'fully-self-contained-windows')
if($fullMode){
    if($null -eq $manifest.PSObject.Properties['portableInstanceId'] -or [string]$manifest.portableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Fully portable manifest requires a valid portableInstanceId.'}
    if($null -eq $manifest.PSObject.Properties['portableStatePolicy'] -or [string]$manifest.portableStatePolicy -ne 'usb-authoritative-mutable-state'){throw 'Fully portable manifest requires usb-authoritative-mutable-state policy.'}
    $requirements=@(
        @('includedPortableOllamaRuntime','Runtime\Ollama'),
        @('includedPortableOpenClawRuntime','Runtime\OpenClaw'),
        @('includedPortablePythonRuntime','Runtime\Python'),
        @('includedPortableNodeRuntime','Runtime\Node'),
        @('includedOllamaModels','OllamaModels'),
        @('includedOpenClawState','OpenClawState')
    )
    foreach($requirement in $requirements){$property=[string]$requirement[0];$path=[string]$requirement[1];if($null -eq $manifest.PSObject.Properties[$property] -or -not[bool]$manifest.$property){throw ('Fully portable manifest requires '+$property+'=true.')};if(-not(Test-Path -LiteralPath (Join-Path $Root $path) -PathType Container)){throw ('Fully portable manifest requires bundled '+$path+'.')}}
    if($null -eq $manifest.PSObject.Properties['verifiedOpenClawBackup'] -or -not[bool]$manifest.verifiedOpenClawBackup){throw 'Fully portable manifest requires a verified OpenClaw backup.'}
    $backupRoot=Join-Path $Root 'OpenClawBackup';$archives=@(Get-ChildItem -LiteralPath $backupRoot -File -Filter '*.tar.gz' -ErrorAction SilentlyContinue)
    if($archives.Count -ne 1){throw 'Fully portable manifest requires exactly one verified OpenClaw backup archive.'}
    foreach($relative in @('Runtime\Python\python.exe','Runtime\Node\node.exe')){if(-not(Test-Path -LiteralPath (Join-Path $Root $relative) -PathType Leaf)){throw ('Fully portable runtime file is missing: '+$relative)}}
    if([string]::IsNullOrWhiteSpace([string]$manifest.portableOllamaCommand) -or -not(Test-Path -LiteralPath (Resolve-StreetPortableRelativePath -Root $Root -RelativePath ([string]$manifest.portableOllamaCommand)) -PathType Leaf)){throw 'Fully portable Ollama command is missing.'}
    if([string]::IsNullOrWhiteSpace([string]$manifest.portableOpenClawCommand) -or -not(Test-Path -LiteralPath (Resolve-StreetPortableRelativePath -Root $Root -RelativePath ([string]$manifest.portableOpenClawCommand)) -PathType Leaf)){throw 'Fully portable OpenClaw command is missing.'}
    Write-Host 'Full portable asset contract: PASS' -ForegroundColor Green
}
Write-Host ('Portable integrity: '+$(if($Quick){'QUICK PASS'}else{'FULL PASS'})+' | files='+[string]$integrity.FileCount) -ForegroundColor Green
$result=[pscustomobject][ordered]@{Success=$true;FileCount=[int]$integrity.FileCount;ReleaseVersion=[string]$manifest.releaseVersion;SchemaVersion=[int]$manifest.schemaVersion;PortableMode=[string]$manifest.portableMode;FullPortable=$fullMode;VerificationMode=$(if($Quick){'quick'}else{'full'})}
if(-not $Quick){
    [void](Assert-StreetPortableRootOnline -Root $Root)
    $finalInventorySha=Get-StreetPortableFileSha256 -Path $integrityPath
    $finalExpectedSha=([IO.File]::ReadAllText($integrityShaPath,[Text.Encoding]::UTF8)).Trim().ToLowerInvariant()
    if($finalInventorySha -cne $actualSha -or $finalExpectedSha -cne $actualSha){throw 'PORTABLE_INVENTORY_CHANGED_DURING_U3: portable-integrity.json or its SHA marker changed while full U3 verification was running.'}
    $receiptRoot=Join-Path $Root '.portable-runtime';New-Item -ItemType Directory -Path $receiptRoot -Force|Out-Null
    $receiptPath=Join-Path $receiptRoot 'last-full-verification.json'
    $receipt=[pscustomobject][ordered]@{schemaVersion=1;portableInstanceId=[string]$manifest.portableInstanceId;inventorySha256=$actualSha;verifiedAt=(Get-Date).ToString('o');fileCount=[int]$integrity.FileCount;releaseVersion=[string]$manifest.releaseVersion}
    [System.IO.File]::WriteAllText($receiptPath,($receipt|ConvertTo-Json -Depth 6)+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    Write-Host ('U3 verification receipt recorded: '+$receiptPath) -ForegroundColor DarkCyan
}
if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
return $result
}finally{if($null -ne $integrityLease){Exit-StreetPortableIntegrityMutex -Lease $integrityLease}}
