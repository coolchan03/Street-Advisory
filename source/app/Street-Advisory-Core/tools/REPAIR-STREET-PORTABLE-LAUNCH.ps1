[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$PortableRoot,
    [string]$ExpectedPortableInstanceId='',
    [switch]$ForceCriticalRewrite,
    [switch]$NoPause,
    [ValidateRange(5,300)][int]$DisconnectRecoverySeconds=45
)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','PortableRuntime')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}

function Resolve-StreetPortableLaunchRepairSource {
    param([Parameter(Mandatory=$true)][string]$Relative)
    $normalized=$Relative.Replace([string][char]92,'/')
    if($normalized.StartsWith('Application/tools/')){return (Join-Path $PackRoot ('tools/'+$normalized.Substring('Application/tools/'.Length)))}
    if($normalized.StartsWith('Application/lib/')){return (Join-Path $PackRoot ('lib/'+$normalized.Substring('Application/lib/'.Length)))}
    if($normalized.StartsWith('Application/')){return (Join-Path $PackRoot $normalized.Substring('Application/'.Length))}
    if($normalized -in @('START-STREET-PORTABLE.ps1','START-STREET-PORTABLE.bat','VERIFY-STREET-PORTABLE.ps1','TEST-STREET-PORTABLE.ps1','SYNC-STREET-PORTABLE.ps1')){return (Join-Path $PSScriptRoot $normalized)}
    throw ('No portable repair-source mapping exists for '+$Relative)
}

function Copy-StreetPortableRepairFileDurably {
    param(
        [Parameter(Mandatory=$true)][string]$Source,
        [Parameter(Mandatory=$true)][string]$Destination
    )
    if(-not(Test-Path -LiteralPath $Source -PathType Leaf)){throw ('U5 durable-copy source is missing: '+$Source)}
    $sourceItem=Get-Item -LiteralPath $Source -Force -ErrorAction Stop
    $expectedLength=[int64]$sourceItem.Length
    $expectedHash=Get-StreetPortableFileSha256 -Path $Source
    $parent=Split-Path -Parent $Destination
    if(-not[string]::IsNullOrWhiteSpace($parent)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    $temp=New-StreetAtomicSiblingPath -TargetPath $Destination -Prefix '.sa-u5-' -Extension '.tmp'
    $stream=$null
    try{
        $bytes=[IO.File]::ReadAllBytes($Source)
        $stream=New-Object System.IO.FileStream($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None,4096,[IO.FileOptions]::WriteThrough)
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush($true)
        $stream.Dispose();$stream=$null
        Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $Destination
        $actualItem=Get-Item -LiteralPath $Destination -Force -ErrorAction Stop
        $actualHash=Get-StreetPortableFileSha256 -Path $Destination
        if([int64]$actualItem.Length -ne $expectedLength -or $actualHash -cne $expectedHash){throw ('U5 durable-copy verification failed: '+$Destination)}
        return [pscustomobject]@{Length=$expectedLength;Sha256=$expectedHash}
    }finally{
        if($null -ne $stream){$stream.Dispose()}
        if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
    }
}

function Get-StreetPortableRepairBackupRoot {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)]$Journal)
    $coord=Join-StreetRelativePath -Root $Root -RelativePath '.portable-runtime'
    $schema=[int]$Journal.schemaVersion
    if($schema -eq 2){
        $relative=[string]$Journal.backupRelative
        if([string]::IsNullOrWhiteSpace($relative)){throw 'Interrupted U5 v2 journal has no backupRelative.'}
        $relativeNormalized=$relative.Replace([string][char]92,'/')
        if($relativeNormalized -notmatch '^\.portable-runtime/launcher-repair-[0-9a-fA-F]{32}$'){throw 'Interrupted U5 v2 journal has an invalid backupRelative identity.'}
        $backupRoot=[IO.Path]::GetFullPath((Join-StreetRelativePath -Root $Root -RelativePath $relativeNormalized))
    }else{
        $legacyLeaf=Split-Path -Leaf ([string]$journal.backupRoot)
        if([string]::IsNullOrWhiteSpace($legacyLeaf) -or $legacyLeaf -notmatch '^launcher-repair-[0-9a-fA-F]{32}$'){throw 'Interrupted U5 v1 journal has an invalid legacy backup root.'}
        $backupRoot=[IO.Path]::GetFullPath((Join-Path $coord $legacyLeaf))
    }
    [void](Assert-StreetPathWithinRoot -Root $coord -Path $backupRoot -Description 'U5 repair backup root')
    return $backupRoot
}

function Restore-StreetPortableRepairFile {
    param([Parameter(Mandatory=$true)][string]$Backup,[Parameter(Mandatory=$true)][string]$Destination,[string]$ExpectedSha256='',[int64]$ExpectedLength=-1)
    if(-not(Test-Path -LiteralPath $Backup -PathType Leaf)){throw ('Interrupted U5 recovery backup is missing: '+$Backup)}
    $backupItem=Get-Item -LiteralPath $Backup -Force -ErrorAction Stop
    $backupHash=Get-StreetPortableFileSha256 -Path $Backup
    if($ExpectedLength -ge 0 -and [int64]$backupItem.Length -ne $ExpectedLength){throw ('Interrupted U5 recovery backup length is invalid: '+$Backup)}
    if(-not[string]::IsNullOrWhiteSpace($ExpectedSha256) -and $backupHash -cne $ExpectedSha256.ToLowerInvariant()){throw ('Interrupted U5 recovery backup hash is invalid: '+$Backup)}
    [void](Copy-StreetPortableRepairFileDurably -Source $Backup -Destination $Destination)
    $restored=Get-StreetPortableFileSha256 -Path $Destination
    if($restored -cne $backupHash){throw ('Interrupted U5 recovery restore verification failed: '+$Destination)}
}

function Repair-StreetPortableInterruptedLaunchRepair {
    param([Parameter(Mandatory=$true)][string]$Root,[string]$ExpectedPortableInstanceId='')
    $root=[IO.Path]::GetFullPath($Root)
    $coord=Join-StreetRelativePath -Root $root -RelativePath '.portable-runtime'
    $journalPath=Join-Path $coord 'portable-launch-repair-journal.json'
    if(-not(Test-Path -LiteralPath $journalPath -PathType Leaf)){return [pscustomobject]@{Recovered=$false;Root=$root}}
    $manifestPath=Join-StreetRelativePath -Root $root -RelativePath 'portable-runtime.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'Interrupted U5 recovery cannot prove portable identity because portable-runtime.json is missing.'}
    $currentManifest=Read-StreetPortableRuntimeJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'U5 portable identity manifest'
    $currentId=[string]$currentManifest.portableInstanceId
    if($currentId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Interrupted U5 recovery found an invalid current portableInstanceId.'}
    if(-not[string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId) -and $currentId -cne $ExpectedPortableInstanceId){throw 'Interrupted U5 recovery found a different portable instance than the one that started this repair.'}
    $journal=Read-StreetPortableRuntimeJsonBounded -Path $journalPath -MaximumBytes 4194304 -Description 'U5 repair journal'
    if([int]$journal.schemaVersion -notin @(1,2)){throw 'Interrupted U5 journal has an unsupported schemaVersion.'}
    if([string]$journal.portableInstanceId -cne $currentId){throw 'Interrupted U5 journal belongs to a different portable instance.'}
    $backupRoot=Get-StreetPortableRepairBackupRoot -Root $root -Journal $journal
    if([string]$journal.phase -eq 'commit-complete'){
        $inventoryPath=Join-StreetRelativePath -Root $root -RelativePath 'portable-integrity.json';$shaPath=Join-StreetRelativePath -Root $root -RelativePath 'portable-integrity.sha256'
        if((Test-Path -LiteralPath $inventoryPath -PathType Leaf) -and (Test-Path -LiteralPath $shaPath -PathType Leaf)){
            $expected=(Read-StreetUtf8TextBounded -Path $shaPath -MaximumBytes 4096 -Description 'portable integrity SHA').Trim().ToLowerInvariant();$actual=Get-StreetPortableFileSha256 -Path $inventoryPath
            if($actual -ceq $expected){
                if(Test-Path -LiteralPath $backupRoot -PathType Container){Remove-Item -LiteralPath $backupRoot -Recurse -Force -ErrorAction Stop}
                Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
                Write-Host 'U5 recovery: prior repair had committed successfully; cleanup completed.' -ForegroundColor Green
                return [pscustomobject]@{Recovered=$true;Committed=$true;Root=$root}
            }
        }
    }
    if(-not(Test-Path -LiteralPath $backupRoot -PathType Container)){throw 'Interrupted U5 repair has no recovery backup; run U3/recreate portable control layer before launch.'}
    $allowedEntries=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach($allowedRelative in @(Get-StreetPortableLaunchControlClosure)){[void]$allowedEntries.Add(([string]$allowedRelative).Replace([string][char]92,'/'))}
    $seenEntries=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $entries=@($journal.entries)
    foreach($journalEntry in $entries){
        if($null -eq $journalEntry -or $null -eq $journalEntry.PSObject.Properties['relative']){throw 'Interrupted U5 recovery has an invalid journal entry identity.'}
        $journalRelative=([string]$journalEntry.relative).Replace([string][char]92,'/')
        if([string]::IsNullOrWhiteSpace($journalRelative) -or -not $allowedEntries.Contains($journalRelative)){throw ('Interrupted U5 recovery has an invalid journal entry identity: '+$journalRelative)}
        if(-not $seenEntries.Add($journalRelative)){throw ('Interrupted U5 recovery has a duplicate journal entry identity: '+$journalRelative)}
    }
    for($i=0;$i -lt $entries.Count;$i++){
        $entry=$entries[$i]
        $relative=[string]$entry.relative
        $destination=Join-StreetRelativePath -Root $root -RelativePath $relative
        $existedBefore=$true
        if($null -ne $entry.PSObject.Properties['existedBefore']){$existedBefore=[bool]$entry.existedBefore}
        if($existedBefore){
            $backup=Join-Path $backupRoot ('payload-'+[string]$i+'.bak')
            $oldHash='';$oldLength=[int64]-1
            if($null -ne $entry.PSObject.Properties['oldSha256']){$oldHash=[string]$entry.oldSha256}
            if($null -ne $entry.PSObject.Properties['oldLength']){$oldLength=[int64]$entry.oldLength}
            Restore-StreetPortableRepairFile -Backup $backup -Destination $destination -ExpectedSha256 $oldHash -ExpectedLength $oldLength
        }elseif(Test-Path -LiteralPath $destination -PathType Leaf){
            Remove-Item -LiteralPath $destination -Force -ErrorAction Stop
        }
    }
    foreach($name in @('portable-runtime.json','portable-integrity.json','portable-integrity.sha256','last-full-verification.json')){
        $backup=Join-Path $backupRoot $name
        if(Test-Path -LiteralPath $backup -PathType Leaf){
            $destination=if($name -eq 'last-full-verification.json'){Join-StreetRelativePath -Root $root -RelativePath '.portable-runtime/last-full-verification.json'}else{Join-StreetRelativePath -Root $root -RelativePath $name}
            Restore-StreetPortableRepairFile -Backup $backup -Destination $destination
        }
    }
    $restoredInventory=Join-StreetRelativePath -Root $root -RelativePath 'portable-integrity.json';$restoredSha=Join-StreetRelativePath -Root $root -RelativePath 'portable-integrity.sha256'
    $expectedRestored=(Read-StreetUtf8TextBounded -Path $restoredSha -MaximumBytes 4096 -Description 'restored portable integrity SHA').Trim().ToLowerInvariant();$actualRestored=Get-StreetPortableFileSha256 -Path $restoredInventory
    if($actualRestored -cne $expectedRestored){throw 'Interrupted U5 rollback restored an inventory whose hash does not match portable-integrity.sha256.'}
    Remove-Item -LiteralPath $backupRoot -Recurse -Force -ErrorAction Stop
    Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
    Write-Host 'U5 recovery: interrupted control-layer repair rolled back to the prior U3/U5-verified bytes.' -ForegroundColor Yellow
    return [pscustomobject]@{Recovered=$true;Committed=$false;Root=$root}
}

function Find-StreetPortableRepairRootByInstanceId {
    param([Parameter(Mandatory=$true)][string]$PortableInstanceId,[string]$PreferredRoot='')
    $candidates=@()
    if(-not[string]::IsNullOrWhiteSpace($PreferredRoot)){$candidates += $PreferredRoot}
    try{
        foreach($drive in @([IO.DriveInfo]::GetDrives() | Where-Object {$_.IsReady -and $_.DriveType -in @([IO.DriveType]::Fixed,[IO.DriveType]::Removable)} | Sort-Object Name)){
            $candidates += [IO.Path]::Combine(([string]$drive.RootDirectory.FullName),'Street Advisory')
        }
    }catch{}
    $matchingRoots=@()
    foreach($candidate in @($candidates | Select-Object -Unique)){
        try{
            if(-not[IO.Directory]::Exists([IO.Path]::GetFullPath($candidate))){continue}
            $manifestPath=Join-StreetRelativePath -Root $candidate -RelativePath 'portable-runtime.json'
            if(-not[IO.File]::Exists($manifestPath)){continue}
            $manifest=Read-StreetPortableRuntimeJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'U5 portable identity manifest'
            if([string]$manifest.portableInstanceId -cne $PortableInstanceId){continue}
            $resolved=[IO.Path]::GetFullPath($candidate)
            $rootAttributes=[IO.File]::GetAttributes($resolved)
            if(($rootAttributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){continue}
            $manifestAttributes=[IO.File]::GetAttributes($manifestPath)
            if(($manifestAttributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){continue}
            $matchingRoots += $resolved.TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar))
        }catch{continue}
    }
    $matchingRoots=@($matchingRoots|Sort-Object -Unique)
    if($matchingRoots.Count -gt 1){throw ('U5_AMBIGUOUS_PORTABLE_INSTANCE: more than one mounted Street Advisory root exposes portableInstanceId '+$PortableInstanceId+': '+($matchingRoots -join ' | '))}
    if($matchingRoots.Count -eq 1){return [string]$matchingRoots[0]}
    return ''
}

function Test-StreetPortableRepairRootIdentityDotNet {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$PortableInstanceId
    )
    try{
        $rootFull=[IO.Path]::GetFullPath($Root)
        if(-not[IO.Directory]::Exists($rootFull)){return $false}
        if(([IO.File]::GetAttributes($rootFull) -band [IO.FileAttributes]::ReparsePoint) -ne 0){return $false}
        $manifestPath=[IO.Path]::Combine($rootFull,'portable-runtime.json')
        if(-not[IO.File]::Exists($manifestPath)){return $false}
        if(([IO.File]::GetAttributes($manifestPath) -band [IO.FileAttributes]::ReparsePoint) -ne 0){return $false}
        $manifest=Read-StreetPortableRuntimeJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'U5 portable identity manifest'
        $currentId=[string]$manifest.portableInstanceId
        if($currentId -notmatch '^[0-9a-fA-F]{32}$'){return $false}
        return ($currentId -ceq $PortableInstanceId)
    }catch{return $false}
}

function Test-StreetU5TransientDeviceReadFailure {
    param([Parameter(Mandatory=$true)][System.Exception]$Exception)
    $cursor=$Exception
    while($null -ne $cursor){
        $message=[string]$cursor.Message
        if($message -match '(?i)(device which does not exist|device is not ready|device is not connected|I/O device error|fatal device hardware error|semaphore timeout period has expired|specified device is not available|cannot find drive|device has either stopped responding or has been disconnected)'){
            return $true
        }
        $cursor=$cursor.InnerException
    }
    return $false
}

function Wait-StreetPortableRepairRootByInstanceId {
    param([Parameter(Mandatory=$true)][string]$PortableInstanceId,[string]$PreferredRoot='',[int]$TimeoutSeconds=45)
    $deadline=[DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    $lastNotice=-1
    while([DateTime]::UtcNow -le $deadline){
        $found=Find-StreetPortableRepairRootByInstanceId -PortableInstanceId $PortableInstanceId -PreferredRoot $PreferredRoot
        if(-not[string]::IsNullOrWhiteSpace($found)){return $found}
        $remaining=[Math]::Max(0,[int][Math]::Ceiling(($deadline-[DateTime]::UtcNow).TotalSeconds))
        if($remaining -ne $lastNotice -and ($remaining % 5 -eq 0)){
            Write-Host ('U5 recovery: waiting for the same portable appliance to remount; seconds remaining='+[string]$remaining) -ForegroundColor Yellow
            $lastNotice=$remaining
        }
        Start-Sleep -Seconds 1
    }
    return ''
}

$root=[IO.Path]::GetFullPath($PortableRoot)
$expectedPortableInstanceIdNormalized=([string]$ExpectedPortableInstanceId).Trim()
if(-not[string]::IsNullOrWhiteSpace($expectedPortableInstanceIdNormalized) -and $expectedPortableInstanceIdNormalized -notmatch '^[0-9a-fA-F]{32}$'){throw 'ExpectedPortableInstanceId must be a 32-character hexadecimal portable identity.'}
$coord=Join-StreetRelativePath -Root $root -RelativePath '.portable-runtime'
[void](Assert-StreetNoReparsePointPath -Root $root -Path $coord -AllowMissingLeaf -Description 'portable coordination root')
if(-not(Test-Path -LiteralPath $coord -PathType Container)){New-Item -ItemType Directory -Path $coord -Force|Out-Null}
if([string]::IsNullOrWhiteSpace($expectedPortableInstanceIdNormalized)){[void](Repair-StreetPortableInterruptedLaunchRepair -Root $root)}else{[void](Repair-StreetPortableInterruptedLaunchRepair -Root $root -ExpectedPortableInstanceId $expectedPortableInstanceIdNormalized)}
$manifestPath=Join-StreetRelativePath -Root $root -RelativePath 'portable-runtime.json'
$inventoryPath=Join-StreetRelativePath -Root $root -RelativePath 'portable-integrity.json'
$inventoryShaPath=Join-StreetRelativePath -Root $root -RelativePath 'portable-integrity.sha256'
$receiptPath=Join-StreetRelativePath -Root $root -RelativePath '.portable-runtime/last-full-verification.json'
foreach($required in @($manifestPath,$inventoryPath,$inventoryShaPath,$receiptPath)){if(-not(Test-Path -LiteralPath $required -PathType Leaf)){throw ('Portable launcher repair requires a prior successful U3 and is missing: '+$required)}}
$forceRewriteRelative=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
if($ForceCriticalRewrite){
    foreach($relative in @(
        'START-STREET-PORTABLE.ps1',
        'START-STREET-PORTABLE.bat',
        'Application/tools/START-STREET-PORTABLE.ps1',
        'Application/lib/PortableEphemeralOpenClaw.ps1',
        'Application/lib/PortableRuntime.ps1',
        'Application/lib/PortableSession.ps1',
        'Application/lib/HostProfile.ps1',
        'Application/agent-guides/CAINE-MANAGER-REVIEW.md'
    )){[void]$forceRewriteRelative.Add($relative)}
    Write-Host ('U5 repair: forced durable rewrite enabled for '+[string]$forceRewriteRelative.Count+' startup-critical controls.') -ForegroundColor Yellow
}
$preMutationReady=$false
for($preMutationAttempt=1;$preMutationAttempt -le 3;$preMutationAttempt++){
    try{
        Write-Host 'U5 repair: loading and indexing prior U3 inventory...' -ForegroundColor DarkCyan
        $manifest=Read-StreetPortableRuntimeJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'U5 portable identity manifest'
        $portableInstanceId=[string]$manifest.portableInstanceId
        if($portableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest contains an invalid portableInstanceId.'}
        if(-not[string]::IsNullOrWhiteSpace($expectedPortableInstanceIdNormalized) -and $portableInstanceId -cne $expectedPortableInstanceIdNormalized){throw ('U5_PORTABLE_INSTANCE_MISMATCH: expected '+$expectedPortableInstanceIdNormalized+' but mounted root reports '+$portableInstanceId+'.')}
        $inventory=Read-StreetPortableRuntimeJsonBounded -Path $inventoryPath -MaximumBytes 67108864 -Description 'U5 portable integrity inventory'
        $receipt=Read-StreetPortableRuntimeJsonBounded -Path $receiptPath -MaximumBytes 4194304 -Description 'U5 prior verification receipt'
        $expectedInventorySha=(Read-StreetUtf8TextBounded -Path $inventoryShaPath -MaximumBytes 4096 -Description 'portable integrity SHA').Trim().ToLowerInvariant()
        $currentInventorySha=Get-StreetPortableFileSha256 -Path $inventoryPath
        if($currentInventorySha -cne $expectedInventorySha){throw 'portable-integrity.json does not match portable-integrity.sha256; run U3 again before repair.'}
        if([string]$receipt.portableInstanceId -cne $portableInstanceId){throw 'U3 verification receipt belongs to a different portable instance.'}
        if([string]$receipt.inventorySha256 -cne $currentInventorySha){throw 'U3 verification receipt does not match the current portable inventory; run U3 again before repair.'}

        $manifestPolicyNeedsPromotion=$false
        if([int]$manifest.schemaVersion -ge 5 -and [string]$manifest.portableMode -eq 'fully-self-contained-windows'){
            $currentPolicy=[string]$manifest.portableStatePolicy
            if($currentPolicy -eq 'hybrid-local-mutable-state'){$manifestPolicyNeedsPromotion=$true}
            elseif($currentPolicy -ne 'usb-authoritative-mutable-state'){throw ('U5 cannot safely promote unexpected portableStatePolicy: '+$currentPolicy)}
        }
        $sourceReleaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version
        if([string]::IsNullOrWhiteSpace($sourceReleaseVersion)){throw 'U5 could not resolve the source Application release version.'}
        $manifestReleaseNeedsRefresh=([string]$manifest.releaseVersion -cne $sourceReleaseVersion)

        $records=@($inventory.files)
        $recordByPath=@{}
        $indexed=0
        foreach($record in $records){
            $recordPath=([string]$record.relativePath).Replace([string][char]92,'/')
            if([string]::IsNullOrWhiteSpace($recordPath)){throw 'Portable inventory contains a blank relativePath.'}
            if($recordByPath.ContainsKey($recordPath)){throw ('Portable inventory contains duplicate relativePath: '+$recordPath)}
            $recordByPath[$recordPath]=$record
            $indexed++
            if(($indexed % 10000) -eq 0){Write-Host ('U5 repair: indexed '+[string]$indexed+' / '+[string]$records.Count+' inventory records.') -ForegroundColor DarkGray}
        }
        Write-Host ('U5 repair: validating operational application/control closure against '+[string]$records.Count+' inventory records...') -ForegroundColor DarkCyan
        $patchSpecs=@()
        $changeSpecs=@()
        $validatedControls=0
        foreach($relative in @(Get-StreetPortableLaunchControlClosure)){
            $relativeNormalized=([string]$relative).Replace([string][char]92,'/')
            $source=Resolve-StreetPortableLaunchRepairSource -Relative $relativeNormalized
            $destination=Join-StreetRelativePath -Root $root -RelativePath $relativeNormalized
            if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Repair source is missing: '+$source)}
            $targetExists=Test-Path -LiteralPath $destination -PathType Leaf
            $record=$recordByPath[$relativeNormalized]
            $recordExists=($null -ne $record)
            if($targetExists -ne $recordExists){throw ('Portable repair has inconsistent prior control state for '+$relativeNormalized+': targetExists='+[string]$targetExists+' inventoryRecordExists='+[string]$recordExists)}
            $isNewControl=(-not $targetExists -and -not $recordExists)
            $currentLength=[int64]-1;$actualHash=''
            if(-not $isNewControl){
                $item=Get-Item -LiteralPath $destination -Force -ErrorAction Stop
                $currentLength=[int64]$item.Length
                $actualHash=Get-StreetPortableFileSha256 -Path $destination
                if($currentLength -ne [int64]$record.length -or $actualHash -cne ([string]$record.sha256).ToLowerInvariant()){throw ('Current portable control bytes no longer match the U3/U5-verified inventory: '+$relativeNormalized)}
            }else{
                Write-Host ('U5 repair: new control file will be added transactionally: '+$relativeNormalized) -ForegroundColor DarkGray
            }
            $expectedItem=Get-Item -LiteralPath $source -Force -ErrorAction Stop
            $expectedHash=Get-StreetPortableFileSha256 -Path $source
            $forcedRewrite=($ForceCriticalRewrite -and $forceRewriteRelative.Contains($relativeNormalized))
            $needsPatch=($forcedRewrite -or $isNewControl -or $currentLength -ne [int64]$expectedItem.Length -or $actualHash -cne [string]$expectedHash)
            $patchSpecs += [pscustomobject]@{Relative=$relativeNormalized;Source=$source;Destination=$destination;Record=$record;ExistedBefore=(-not $isNewControl);IsNewControl=$isNewControl;NeedsPatch=[bool]$needsPatch;ForcedRewrite=[bool]$forcedRewrite;OldLength=$currentLength;OldSha256=$actualHash;ExpectedLength=[int64]$expectedItem.Length;ExpectedSha256=[string]$expectedHash}
            $spec=$patchSpecs[$patchSpecs.Count-1]
            if($needsPatch){$changeSpecs += $spec}
            $validatedControls++
            if(($validatedControls % 5) -eq 0){Write-Host ('U5 repair: validated '+[string]$validatedControls+' control files against prior inventory.') -ForegroundColor DarkGray}
        }
        Write-Host ('U5 repair: '+[string]$changeSpecs.Count+' / '+[string]$patchSpecs.Count+' control files require byte changes or forced durable rewrites.') -ForegroundColor DarkCyan

        if($changeSpecs.Count -eq 0 -and -not $manifestPolicyNeedsPromotion -and -not $manifestReleaseNeedsRefresh){
            $quick=Test-StreetPortableKnowledgeSyncPreflight -Root $root
            if(-not $quick.Success){throw ('Portable quick integrity failed after no-change launcher verification: '+(@($quick.Errors)-join ' | '))}
            Write-Host 'PORTABLE LAUNCHER REPAIR: PASS' -ForegroundColor Green
            Write-Host ('Verified operational application/control closure: '+[string]$patchSpecs.Count+' files; no byte changes were required.') -ForegroundColor Green
            Write-Host 'Prior U3 full verification remains valid; no repair transaction was written.' -ForegroundColor DarkCyan
            if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
            exit 0
        }

        # Refuse to begin a mutation transaction unless the USB can hold both the verified
        # rollback set and the atomic replacement staging bytes while retaining Street's
        # normal runtime reserve. This check happens before backup/journal creation.
        $transactionSafetyOverheadBytes=67108864
        [int64]$backupBytes=0
        [int64]$replacementBytes=0
        foreach($spec in @($changeSpecs)){
            if([bool]$spec.ExistedBefore -and [int64]$spec.OldLength -gt 0){$backupBytes += [int64]$spec.OldLength}
            if([int64]$spec.ExpectedLength -gt 0){$replacementBytes += [int64]$spec.ExpectedLength}
        }
        [int64]$metadataBytes=0
        foreach($path in @($manifestPath,$inventoryPath,$inventoryShaPath,$receiptPath)){
            if(Test-Path -LiteralPath $path -PathType Leaf){$metadataBytes += [int64](Get-Item -LiteralPath $path -Force -ErrorAction Stop).Length}
        }
        # Metadata is both backed up and atomically rewritten; double it conservatively.
        [int64]$requiredTransactionBytes=$backupBytes+$replacementBytes+($metadataBytes*2)+$transactionSafetyOverheadBytes
        $transactionSpace=Assert-StreetPortableRuntimeFreeSpace -PortableRoot $root
        [int64]$requiredFreeWithReserve=[int64]$transactionSpace.MinimumFreeBytes+$requiredTransactionBytes
        if([int64]$transactionSpace.AvailableBytes -lt $requiredFreeWithReserve){
            throw ('U5_INSUFFICIENT_SPACE_BEFORE_MUTATION: requiredTransactionBytes='+[string]$requiredTransactionBytes+' minimumReserve='+[string]$transactionSpace.MinimumFreeBytes+' requiredFree='+[string]$requiredFreeWithReserve+' availableFree='+[string]$transactionSpace.AvailableBytes+'. Free space before rerunning U5; no repair backup or journal was created.')
        }
        Write-Host ('U5 repair: transaction-space preflight passed; requiredTransactionBytes='+[string]$requiredTransactionBytes+'; reserve='+[string]$transactionSpace.MinimumFreeBytes+'; available='+[string]$transactionSpace.AvailableBytes+'.') -ForegroundColor DarkCyan
        $preMutationReady=$true
        break
    }catch{
        $preMutationError=$_.Exception
        $preMutationMessage=[string]$preMutationError.Message
        if($preMutationMessage -like 'U5_PORTABLE_INSTANCE_MISMATCH:*'){throw}
        $identityForRecovery=$expectedPortableInstanceIdNormalized
        if([string]::IsNullOrWhiteSpace($identityForRecovery)){$identityForRecovery=[string]$portableInstanceId}
        $identityIsUsable=($identityForRecovery -match '^[0-9a-fA-F]{32}$')
        $samePortableStillMounted=$false
        if($identityIsUsable){$samePortableStillMounted=Test-StreetPortableRepairRootIdentityDotNet -Root $root -PortableInstanceId $identityForRecovery}
        if($identityIsUsable -and -not $samePortableStillMounted){
            Write-Warning ('PORTABLE_DRIVE_DISCONNECTED_DURING_U5_PRECHECK: '+$preMutationMessage)
            $reacquired=Wait-StreetPortableRepairRootByInstanceId -PortableInstanceId $identityForRecovery -PreferredRoot $root -TimeoutSeconds $DisconnectRecoverySeconds
            if([string]::IsNullOrWhiteSpace($reacquired)){
                throw ('PORTABLE_DRIVE_DISCONNECTED_DURING_U5_PRECHECK: The exact portable appliance did not remount within the bounded recovery window. No U5 mutation was started. Reconnect the same USB and rerun one-click. Original error: '+$preMutationMessage)
            }
            Write-Host ('U5 precheck recovery: same portable appliance remounted at '+$reacquired+' before any mutation.') -ForegroundColor Yellow
            Write-Host 'U5_RETRY_REQUIRED: returning exit code 85 so the one-click launcher can re-resolve the drive and retry exactly once.' -ForegroundColor Yellow
            exit 85
        }
        $transientRead=Test-StreetU5TransientDeviceReadFailure -Exception $preMutationError
        if($transientRead -and $samePortableStillMounted -and $preMutationAttempt -lt 3){
            Write-Warning ('U5 transient removable-device read failure while the same portable identity is still mounted; retrying the read-only validation pass. attempt='+[string]$preMutationAttempt+' error='+$preMutationMessage)
            Start-Sleep -Milliseconds 750
            continue
        }
        throw
    }
}
if(-not $preMutationReady){throw 'U5 pre-mutation validation did not complete.'}

$backupLeaf='launcher-repair-'+[guid]::NewGuid().ToString('N')
$backupRoot=Join-Path $coord $backupLeaf
$backupRelative='.portable-runtime/'+$backupLeaf
Write-Host ('U5 repair: backing up current verified operational closure; changed control files='+[string]$changeSpecs.Count+'.') -ForegroundColor DarkCyan
try{
    New-Item -ItemType Directory -Path $backupRoot -Force|Out-Null
    for($i=0;$i -lt $changeSpecs.Count;$i++){
        $spec=$changeSpecs[$i]
        if([bool]$spec.ExistedBefore){[void](Copy-StreetPortableRepairFileDurably -Source $spec.Destination -Destination (Join-Path $backupRoot ('payload-'+[string]$i+'.bak')))}
    }
    [void](Copy-StreetPortableRepairFileDurably -Source $manifestPath -Destination (Join-Path $backupRoot 'portable-runtime.json'))
    [void](Copy-StreetPortableRepairFileDurably -Source $inventoryPath -Destination (Join-Path $backupRoot 'portable-integrity.json'))
    [void](Copy-StreetPortableRepairFileDurably -Source $inventoryShaPath -Destination (Join-Path $backupRoot 'portable-integrity.sha256'))
    [void](Copy-StreetPortableRepairFileDurably -Source $receiptPath -Destination (Join-Path $backupRoot 'last-full-verification.json'))
}catch{
    $backupError=$_.Exception.Message
    $backupDisconnect=($backupError -like 'ATOMIC_TARGET_VOLUME_UNAVAILABLE:*')
    if(-not $backupDisconnect){
        # Safeguard: PowerShell may transiently lose its removable-drive PSDrive while System.IO
        # still sees the same portable appliance. Do not misclassify that provider fault as removal.
        $backupDisconnect=(-not(Test-StreetPortableRepairRootIdentityDotNet -Root $root -PortableInstanceId $portableInstanceId))
    }
    if($backupDisconnect){
        Write-Warning ('PORTABLE_DRIVE_DISCONNECTED_DURING_U5_BACKUP: '+$backupError)
        $reacquired=Wait-StreetPortableRepairRootByInstanceId -PortableInstanceId $portableInstanceId -PreferredRoot $root -TimeoutSeconds $DisconnectRecoverySeconds
        if([string]::IsNullOrWhiteSpace($reacquired)){
            throw ('PORTABLE_DRIVE_DISCONNECTED_DURING_U5_BACKUP: The portable appliance did not remount within the bounded recovery window. No control file was changed. Reconnect the same USB and rerun one-click. Original error: '+$backupError)
        }
        $reacquiredBackupRoot=[IO.Path]::GetFullPath((Join-StreetRelativePath -Root $reacquired -RelativePath $backupRelative))
        if(Test-Path -LiteralPath $reacquiredBackupRoot -PathType Container){Remove-Item -LiteralPath $reacquiredBackupRoot -Recurse -Force -ErrorAction SilentlyContinue}
        Write-Host ('U5 disconnect recovery: same portable appliance remounted at '+$reacquired+' before mutation; partial backup staging was discarded.') -ForegroundColor Yellow
        Write-Host 'U5_RETRY_REQUIRED: returning exit code 85 so the one-click launcher can re-resolve the drive and retry exactly once.' -ForegroundColor Yellow
        exit 85
    }
    if(Test-Path -LiteralPath $backupRoot -PathType Container){Remove-Item -LiteralPath $backupRoot -Recurse -Force -ErrorAction SilentlyContinue}
    throw ('U5 backup failed before mutation; no control file was changed. '+$backupError)
}
$journalPath=Join-Path $coord 'portable-launch-repair-journal.json'
$journal=[pscustomobject][ordered]@{
    schemaVersion=2
    portableRootAtStart=$root
    portableInstanceId=$portableInstanceId
    backupRelative=$backupRelative
    phase='backup-complete'
    entries=@($changeSpecs|ForEach-Object{[pscustomobject]@{relative=$_.Relative;existedBefore=[bool]$_.ExistedBefore;oldLength=[int64]$_.OldLength;oldSha256=[string]$_.OldSha256}})
    createdAt=(Get-Date).ToString('o')
}
Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8 -Durable

try{
    Write-Host ('U5 repair: patching operational application/control closure; changed files='+[string]$changeSpecs.Count+'.') -ForegroundColor DarkCyan
    $newInventoryRecords=@()
    for($i=0;$i -lt $changeSpecs.Count;$i++){
        $spec=$changeSpecs[$i]
        [void](Copy-StreetPortableRepairFileDurably -Source $spec.Source -Destination $spec.Destination)
        $updated=Get-Item -LiteralPath $spec.Destination -Force -ErrorAction Stop;$actualPatchedHash=Get-StreetPortableFileSha256 -Path $spec.Destination
        if([int64]$updated.Length -ne [int64]$spec.ExpectedLength -or $actualPatchedHash -cne [string]$spec.ExpectedSha256){throw ('Portable launcher repair wrote unexpected bytes: '+$spec.Relative)}
        if([bool]$spec.IsNewControl){
            $newRecord=[pscustomobject][ordered]@{relativePath=$spec.Relative;length=[int64]$spec.ExpectedLength;sha256=[string]$spec.ExpectedSha256}
            $newInventoryRecords += $newRecord
            $recordByPath[$spec.Relative]=$newRecord
            $spec.Record=$newRecord
        }else{
            $spec.Record.length=[int64]$spec.ExpectedLength
            $spec.Record.sha256=[string]$spec.ExpectedSha256
        }
        if((($i+1) % 5 -eq 0) -or ($i+1 -eq $changeSpecs.Count)){Write-Host ('U5 repair: patched '+[string]($i+1)+' / '+[string]$changeSpecs.Count+' changed control files.') -ForegroundColor DarkGray}
    }
    if($newInventoryRecords.Count -gt 0){
        $inventory.files=[object[]]@(@($inventory.files)+@($newInventoryRecords))
        $inventory.fileCount=[int]@($inventory.files).Count
    }
    $manifestPolicyChanged=$false
    $manifestReleaseChanged=$false
    if($manifestPolicyNeedsPromotion){
        $manifest.portableStatePolicy='usb-authoritative-mutable-state'
        $manifestPolicyChanged=$true
    }
    if($manifestReleaseNeedsRefresh){
        $manifest.releaseVersion=$sourceReleaseVersion
        $manifestReleaseChanged=$true
    }
    if($manifestPolicyChanged -or $manifestReleaseChanged){
        Write-StreetJsonAtomic -Path $manifestPath -Object $manifest -Depth 10 -Durable
        $manifestRecord=$recordByPath['portable-runtime.json']
        if($null -eq $manifestRecord){throw 'Portable inventory does not contain portable-runtime.json for manifest metadata refresh.'}
        $manifestItem=Get-Item -LiteralPath $manifestPath -Force -ErrorAction Stop
        $manifestRecord.length=[int64]$manifestItem.Length
        $manifestRecord.sha256=Get-StreetPortableFileSha256 -Path $manifestPath
    }
    Write-Host 'U5 repair: validating updated inventory and quick preflight...' -ForegroundColor DarkCyan
    $inventory.createdAt=(Get-Date).ToString('o');Write-StreetJsonAtomic -Path $inventoryPath -Object $inventory -Depth 10 -Durable
    $structure=Test-StreetPortableIntegrityInventoryStructure -Root $root -InventoryPath $inventoryPath
    if(-not $structure.Success){throw ('Updated portable inventory structure failed: '+(@($structure.Errors)-join ' | '))}
    $newInventorySha=Get-StreetPortableFileSha256 -Path $inventoryPath;Write-StreetUtf8NoBomDurable -Path $inventoryShaPath -Text $newInventorySha
    $quick=Test-StreetPortableKnowledgeSyncPreflight -Root $root;if(-not $quick.Success){throw ('Portable quick integrity failed after launcher repair: '+(@($quick.Errors)-join ' | '))}
    $receipt.inventorySha256=$newInventorySha;$receipt.verifiedAt=(Get-Date).ToString('o');$receipt.fileCount=[int]$inventory.fileCount
    if($null -eq $receipt.PSObject.Properties['repairMode']){$receipt|Add-Member -NotePropertyName repairMode -NotePropertyValue 'controlled-delta-from-full'}else{$receipt.repairMode='controlled-delta-from-full'}
    Write-StreetJsonAtomic -Path $receiptPath -Object $receipt -Depth 8 -Durable
    $report=[pscustomobject][ordered]@{schemaVersion=2;result='PASS';portableInstanceId=$portableInstanceId;repairMode='controlled-delta-from-full';forcedCriticalRewrite=[bool]$ForceCriticalRewrite;manifestPolicy=[string]$manifest.portableStatePolicy;manifestPolicyChanged=[bool]$manifestPolicyChanged;releaseVersion=[string]$sourceReleaseVersion;manifestReleaseChanged=[bool]$manifestReleaseChanged;validatedCount=[int]$patchSpecs.Count;patched=@($changeSpecs|ForEach-Object{$_.Relative});inventorySha256=$newInventorySha;completedAt=(Get-Date).ToString('o')}
    Write-StreetJsonAtomic -Path (Join-Path $coord 'launcher-repair-latest.json') -Object $report -Depth 8 -Durable
    $journal.phase='commit-complete';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8 -Durable
    Remove-Item -LiteralPath $backupRoot -Recurse -Force -ErrorAction Stop;Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
    Write-Host 'PORTABLE LAUNCHER REPAIR: PASS' -ForegroundColor Green
    Write-Host ('Validated '+[string]$patchSpecs.Count+' operational application/control files; changed and attested '+[string]$changeSpecs.Count+' files. Models, runtimes, knowledge and OpenClaw state were not recopied.') -ForegroundColor Green
    Write-Host 'Prior U3 full verification remains chained through a journaled controlled verified delta.' -ForegroundColor DarkCyan
}catch{
    $message=$_.Exception.Message
    $disconnectEvidence=($message -like 'ATOMIC_TARGET_VOLUME_UNAVAILABLE:*')
    if(-not $disconnectEvidence){
        # Safeguard: distinguish a real USB loss from a stale PowerShell PSDrive view.
        # System.IO + portableInstanceId is authoritative for this classification.
        $samePortableStillMounted=Test-StreetPortableRepairRootIdentityDotNet -Root $root -PortableInstanceId $portableInstanceId
        if(-not $samePortableStillMounted){
            try{$disconnectEvidence=(-not(Test-Path -LiteralPath $root -PathType Container -ErrorAction SilentlyContinue))}catch{$disconnectEvidence=$true}
        }
    }
    if(-not $disconnectEvidence){
        try{[void](Repair-StreetPortableInterruptedLaunchRepair -Root $root -ExpectedPortableInstanceId $portableInstanceId)}catch{
            $rollbackError=$_.Exception.Message
            $rootStillThere=Test-StreetPortableRepairRootIdentityDotNet -Root $root -PortableInstanceId $portableInstanceId
            if($rootStillThere){throw ($message+' | Rollback error: '+$rollbackError)}
            $disconnectEvidence=$true
        }
        if(-not $disconnectEvidence){throw $message}
    }
    Write-Warning ('PORTABLE_DRIVE_DISCONNECTED_DURING_U5: '+$message)
    $reacquired=Wait-StreetPortableRepairRootByInstanceId -PortableInstanceId $portableInstanceId -PreferredRoot $root -TimeoutSeconds $DisconnectRecoverySeconds
    if([string]::IsNullOrWhiteSpace($reacquired)){
        throw ('PORTABLE_DRIVE_DISCONNECTED_DURING_U5: The portable appliance did not remount within the bounded recovery window. Reconnect the same USB and rerun one-click; the U5 journal/backups are intentionally retained for automatic rollback. Original error: '+$message)
    }
    [void](Repair-StreetPortableInterruptedLaunchRepair -Root $reacquired -ExpectedPortableInstanceId $portableInstanceId)
    Write-Host ('U5 disconnect recovery: same portable appliance remounted at '+$reacquired+'; interrupted repair was rolled back and verified.') -ForegroundColor Yellow
    Write-Host 'U5_RETRY_REQUIRED: returning exit code 85 so the one-click launcher can re-resolve the drive and retry exactly once.' -ForegroundColor Yellow
    exit 85
}
if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
