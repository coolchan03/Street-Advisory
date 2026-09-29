[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$PortableRoot,
    [Parameter(Mandatory=$true)][string]$PackageCoreRoot,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{32}$')][string]$ExpectedPortableInstanceId,
    [switch]$OperationalOnly
)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PortableRoot)
$core=[IO.Path]::GetFullPath($PackageCoreRoot)
foreach($required in @('lib\\PathCompat.ps1','lib\\AtomicFiles.ps1','lib\\PortableRuntime.ps1')){
    $path=Join-Path $core $required
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('HANDOFF_PACKAGE_CONTROL_MISSING: '+$path)}
    . $path
}
[void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'portable handoff root')
$manifestPath=Join-Path $root 'portable-runtime.json'
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'HANDOFF_PORTABLE_IDENTITY_MISSING: portable-runtime.json is missing.'}
$manifestItem=Get-Item -LiteralPath $manifestPath -Force -ErrorAction Stop
if([int64]$manifestItem.Length -gt 262144){throw 'HANDOFF_PORTABLE_IDENTITY_OVERSIZED: portable-runtime.json exceeds 256 KiB.'}
$manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
$portableInstanceId=[string]$manifest.portableInstanceId
if($portableInstanceId -cne $ExpectedPortableInstanceId){throw ('HANDOFF_PORTABLE_IDENTITY_CHANGED: expected '+$ExpectedPortableInstanceId+' but found '+$portableInstanceId)}

function Get-StreetHandoffSha256 {
    param([Parameter(Mandatory=$true)][string]$Path)
    $stream=$null;$sha=$null
    try{
        $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        $sha=[Security.Cryptography.SHA256]::Create()
        return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-','').ToLowerInvariant()
    }finally{
        if($null -ne $sha){$sha.Dispose()}
        if($null -ne $stream){$stream.Dispose()}
    }
}

function Resolve-StreetHandoffPackageSource {
    param([Parameter(Mandatory=$true)][string]$Relative)
    $normalized=([string]$Relative).Replace('\','/')
    if($normalized -in @('START-STREET-PORTABLE.ps1','START-STREET-PORTABLE.bat','VERIFY-STREET-PORTABLE.ps1','TEST-STREET-PORTABLE.ps1','SYNC-STREET-PORTABLE.ps1')){
        return (Join-Path $core ('tools\'+$normalized))
    }
    if($normalized.StartsWith('Application/',[StringComparison]::OrdinalIgnoreCase)){
        return (Join-Path $core $normalized.Substring('Application/'.Length).Replace('/','\'))
    }
    throw ('HANDOFF_UNMAPPED_CONTROL_PATH: '+$Relative)
}

# Keep the explicit startup-critical seed for human auditability and compatibility
# with older release regressions, then expand it to the complete operational closure.
$critical=@(
    [pscustomobject]@{Relative='START-STREET-PORTABLE.ps1';Source=(Join-Path $core 'tools\START-STREET-PORTABLE.ps1')},
    [pscustomobject]@{Relative='START-STREET-PORTABLE.bat';Source=(Join-Path $core 'tools\START-STREET-PORTABLE.bat')},
    [pscustomobject]@{Relative='Application/tools/START-STREET-PORTABLE.ps1';Source=(Join-Path $core 'tools\START-STREET-PORTABLE.ps1')},
    [pscustomobject]@{Relative='Application/lib/PortableOpenClawUpstream.ps1';Source=(Join-Path $core 'lib\PortableOpenClawUpstream.ps1')},
    [pscustomobject]@{Relative='Application/lib/PortableOpenClawCache.ps1';Source=(Join-Path $core 'lib\PortableOpenClawCache.ps1')},
    [pscustomobject]@{Relative='Application/lib/PortableHostReadiness.ps1';Source=(Join-Path $core 'lib\PortableHostReadiness.ps1')},
    [pscustomobject]@{Relative='Application/lib/PortableRuntime.ps1';Source=(Join-Path $core 'lib\PortableRuntime.ps1')},
    [pscustomobject]@{Relative='Application/lib/PortableSession.ps1';Source=(Join-Path $core 'lib\PortableSession.ps1')},
    [pscustomobject]@{Relative='Application/lib/PortableEphemeralOpenClaw.ps1';Source=(Join-Path $core 'lib\PortableEphemeralOpenClaw.ps1')},
    [pscustomobject]@{Relative='Application/lib/PortableOllamaLifecycle.ps1';Source=(Join-Path $core 'lib\PortableOllamaLifecycle.ps1')},
    [pscustomobject]@{Relative='Application/lib/ReleaseProfile.ps1';Source=(Join-Path $core 'lib\ReleaseProfile.ps1')},
    [pscustomobject]@{Relative='Application/lib/HostAdapter.ps1';Source=(Join-Path $core 'lib\HostAdapter.ps1')},
    [pscustomobject]@{Relative='Application/lib/PathCompat.ps1';Source=(Join-Path $core 'lib\PathCompat.ps1')},
    [pscustomobject]@{Relative='Application/lib/AtomicFiles.ps1';Source=(Join-Path $core 'lib\AtomicFiles.ps1')}
)
$records=New-Object 'System.Collections.Generic.List[object]'
$criticalByRelative=@{}
foreach($entry in @($critical)){$criticalByRelative[[string]$entry.Relative]=$true}
foreach($relative in @(Get-StreetPortableLaunchControlClosure -OperationalOnly:$OperationalOnly)){
    $relativeText=[string]$relative
    if($criticalByRelative.ContainsKey($relativeText)){continue}
    $critical += [pscustomobject]@{Relative=$relativeText;Source=(Resolve-StreetHandoffPackageSource -Relative $relativeText)}
    $criticalByRelative[$relativeText]=$true
}
if($critical.Count -lt 10){throw ('HANDOFF_CONTROL_CLOSURE_UNEXPECTEDLY_SMALL: '+[string]$critical.Count)}
foreach($entry in $critical){
    $source=[IO.Path]::GetFullPath([string]$entry.Source)
    $target=[IO.Path]::GetFullPath((Join-StreetRelativePath -Root $root -RelativePath ([string]$entry.Relative)))
    if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('HANDOFF_PACKAGE_CONTROL_MISSING: '+[string]$entry.Relative)}
    if(-not(Test-Path -LiteralPath $target -PathType Leaf)){throw ('HANDOFF_USB_CONTROL_MISSING: '+[string]$entry.Relative)}
    [void](Assert-StreetNoReparsePointPath -Root $root -Path $target -Description ('handoff control '+[string]$entry.Relative))
    $sourceItem=Get-Item -LiteralPath $source -Force -ErrorAction Stop
    $targetItem=Get-Item -LiteralPath $target -Force -ErrorAction Stop
    $sourceSha=Get-StreetHandoffSha256 -Path $source
    $targetSha=Get-StreetHandoffSha256 -Path $target
    if([int64]$sourceItem.Length -ne [int64]$targetItem.Length -or $sourceSha -cne $targetSha){
        throw ('HANDOFF_CONTROL_HASH_MISMATCH: '+[string]$entry.Relative+' does not match the current verified package. U5/U4 must not hand off mixed-version control code.')
    }
    $records.Add([pscustomobject][ordered]@{relativePath=[string]$entry.Relative;length=[int64]$targetItem.Length;sha256=$targetSha})
}

$upstreamTarget=Join-StreetRelativePath -Root $root -RelativePath 'Application/lib/PortableOpenClawUpstream.ps1'
$upstreamItem=Get-Item -LiteralPath $upstreamTarget -Force -ErrorAction Stop
if([int64]$upstreamItem.Length -gt 1048576){throw 'HANDOFF_UPSTREAM_CONTROL_OVERSIZED: PortableOpenClawUpstream.ps1 exceeds 1 MiB.'}
$upstreamText=[IO.File]::ReadAllText($upstreamTarget,[Text.Encoding]::UTF8)
if($upstreamText.IndexOf('openclaw-upstream-portable.cmd',[StringComparison]::OrdinalIgnoreCase) -ge 0){
    throw 'HANDOFF_DEPRECATED_OPENCLAW_CMD_CONTRACT: installed PortableOpenClawUpstream.ps1 still contains the deprecated openclaw-upstream-portable.cmd bridge contract. Current Street requires the PowerShell bridge.'
}

$diagRoot=Join-Path $root 'PortableDiagnostics\\startup'
[void](Assert-StreetNoReparsePointAncestors -Path $diagRoot -AllowMissingLeaf -Description 'handoff diagnostic root')
New-Item -ItemType Directory -Path $diagRoot -Force -ErrorAction Stop|Out-Null
[void](Assert-StreetNoReparsePointAncestors -Path $diagRoot -Description 'handoff diagnostic root')
$receiptPath=Join-Path $diagRoot 'handoff-attestation-latest.json'
$receipt=[pscustomobject][ordered]@{
    schemaVersion=1
    result='PASS'
    createdAt=(Get-Date).ToString('o')
    portableInstanceId=$portableInstanceId
    portableRoot=$root
    controlFiles=@($records.ToArray())
    closureScope=$(if($OperationalOnly){'operational-runtime'}else{'full-software'})
    deprecatedOpenClawCmdContract=$false
}
Write-StreetJsonAtomic -Path $receiptPath -Object $receipt -Depth 8 -Durable
Write-Host ('PORTABLE_HANDOFF_ATTESTATION: PASS | files='+[string]$records.Count+' | receipt='+$receiptPath) -ForegroundColor Green
return $receiptPath
