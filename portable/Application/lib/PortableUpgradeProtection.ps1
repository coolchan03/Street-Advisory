# v25.2 FINAL upgrade-state protection. Snapshots cover mutable portable state
# only; model/runtime/application payloads are deliberately excluded.

if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'AtomicFiles.ps1')}
if(-not(Get-Command Get-StreetPortableFileSha256 -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'PortableRuntime.ps1')}
if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'PathCompat.ps1')}

function Get-StreetPortableUpgradeSnapshotRoot {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'PortableDiagnostics\upgrade-snapshots')
}

function Get-StreetPortableUpgradeSnapshotItems {
    return @(
        [pscustomobject]@{name='StreetAdvisoryData';kind='Directory';restoreEligible=$true;referenceOnly=$false},
        [pscustomobject]@{name='OpenClawState';kind='Directory';restoreEligible=$true;referenceOnly=$false},
        [pscustomobject]@{name='HostProfile.json';kind='File';restoreEligible=$true;referenceOnly=$false},
        [pscustomobject]@{name='sync-baseline.json';kind='File';restoreEligible=$true;referenceOnly=$false},
        [pscustomobject]@{name='portable-runtime.json';kind='File';restoreEligible=$false;referenceOnly=$true}
    )
}

function Get-StreetPortableUpgradeSnapshotSourceMetrics {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot);[int64]$bytes=0;[int]$files=0
    foreach($spec in @(Get-StreetPortableUpgradeSnapshotItems)){
        $source=Join-Path $root ([string]$spec.name)
        if(-not(Test-Path -LiteralPath $source)){continue}
        $item=Get-Item -LiteralPath $source -Force -ErrorAction Stop
        if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('UPGRADE_SNAPSHOT_REPARSE_POINT: '+$source)}
        if($item.PSIsContainer){
            foreach($file in @(Get-ChildItem -LiteralPath $source -File -Recurse -Force -ErrorAction Stop)){
                if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('UPGRADE_SNAPSHOT_REPARSE_POINT: '+$file.FullName)}
                $bytes += [int64]$file.Length;$files++
            }
        }else{$bytes += [int64]$item.Length;$files++}
    }
    return [pscustomobject][ordered]@{FileCount=$files;TotalBytes=$bytes}
}

function Assert-StreetPortableUpgradeSnapshotCapacity {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Metrics)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $driveRoot=[IO.Path]::GetPathRoot($root)
    if([string]::IsNullOrWhiteSpace($driveRoot)){throw 'UPGRADE_SNAPSHOT_INSUFFICIENT_SPACE: portable drive root could not be determined.'}
    $drive=New-Object IO.DriveInfo($driveRoot)
    if(-not $drive.IsReady){throw 'UPGRADE_SNAPSHOT_INSUFFICIENT_SPACE: portable drive is not ready.'}
    [int64]$reserveBytes=2147483648
    [int64]$metadataAndCopyMargin=67108864
    [int64]$requiredBytes=[int64]$Metrics.TotalBytes+$metadataAndCopyMargin
    [int64]$requiredFree=$reserveBytes+$requiredBytes
    if([int64]$drive.AvailableFreeSpace -lt $requiredFree){throw ('UPGRADE_SNAPSHOT_INSUFFICIENT_SPACE: sourceBytes='+[string]$Metrics.TotalBytes+' margin='+[string]$metadataAndCopyMargin+' reserve='+[string]$reserveBytes+' requiredFree='+[string]$requiredFree+' availableFree='+[string]$drive.AvailableFreeSpace+'. Free space or remove old verified snapshots before retrying.')}
    return [pscustomobject][ordered]@{SourceBytes=[int64]$Metrics.TotalBytes;AvailableFreeBytes=[int64]$drive.AvailableFreeSpace;RequiredFreeBytes=$requiredFree;ReserveBytes=$reserveBytes}
}

function Invoke-StreetPortableUpgradeSnapshotRetention {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [int]$RetainCount=5,
        [string[]]$ProtectedSnapshotIds=@()
    )
    if($RetainCount -lt 1){throw 'Upgrade snapshot retention must keep at least one verified snapshot.'}
    $root=[IO.Path]::GetFullPath($PortableRoot);$snapRoot=Get-StreetPortableUpgradeSnapshotRoot -PortableRoot $root
    if(-not(Test-Path -LiteralPath $snapRoot -PathType Container)){return [pscustomobject]@{Pruned=0;Verified=0}}
    $manifest=Read-StreetJsonBounded -Path (Join-Path $root 'portable-runtime.json') -MaximumBytes 262144 -Description 'portable upgrade runtime manifest'
    $protected=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach($id in @($ProtectedSnapshotIds)){if(-not[string]::IsNullOrWhiteSpace([string]$id)){[void]$protected.Add([string]$id)}}
    $verified=New-Object 'System.Collections.Generic.List[object]'
    foreach($dir in @(Get-ChildItem -LiteralPath $snapRoot -Directory -Force -ErrorAction Stop|Where-Object{$_.Name -notlike '.stage-*'}|Sort-Object LastWriteTimeUtc -Descending)){
        $check=Test-StreetPortableUpgradeStateSnapshot -SnapshotPath $dir.FullName -ExpectedPortableInstanceId ([string]$manifest.portableInstanceId)
        if([bool]$check.Success){$verified.Add($dir)}
    }
    $pruned=0;$keptNonProtected=0
    foreach($dir in @($verified.ToArray())){
        if($protected.Contains([string]$dir.Name)){continue}
        if($keptNonProtected -lt $RetainCount){$keptNonProtected++;continue}
        [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $snapRoot -Target $dir.FullName -Description 'old verified upgrade snapshot')
        Remove-Item -LiteralPath $dir.FullName -Recurse -Force -ErrorAction Stop;$pruned++
    }
    return [pscustomobject][ordered]@{Pruned=$pruned;Verified=$verified.Count;RetainedNonProtected=[Math]::Min($keptNonProtected,$RetainCount)}
}

function Copy-StreetPortableUpgradeSnapshotItem {
    param([Parameter(Mandatory=$true)][string]$Source,[Parameter(Mandatory=$true)][string]$Destination)
    $item=Get-Item -LiteralPath $Source -Force -ErrorAction Stop
    if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('UPGRADE_SNAPSHOT_REPARSE_POINT: '+$Source)}
    $parent=Split-Path -Parent $Destination;if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop|Out-Null}
    if($item.PSIsContainer){
        foreach($child in @(Get-ChildItem -LiteralPath $Source -Force -Recurse -ErrorAction Stop)){if(($child.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('UPGRADE_SNAPSHOT_REPARSE_POINT: '+$child.FullName)}}
        New-Item -ItemType Directory -Path $Destination -Force -ErrorAction Stop|Out-Null
        foreach($child in @(Get-ChildItem -LiteralPath $Source -Force -ErrorAction Stop)){Copy-Item -LiteralPath $child.FullName -Destination $Destination -Recurse -Force -ErrorAction Stop}
    }else{Copy-Item -LiteralPath $Source -Destination $Destination -Force -ErrorAction Stop}
}

function New-StreetPortableUpgradeSnapshotInventory {
    param([Parameter(Mandatory=$true)][string]$SnapshotStage)
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($file in @(Get-ChildItem -LiteralPath $SnapshotStage -File -Recurse -Force -ErrorAction Stop|Sort-Object FullName)){
        $trimChars=[char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar);$rel=$file.FullName.Substring($SnapshotStage.Length).TrimStart($trimChars).Replace([IO.Path]::DirectorySeparatorChar,'/')
        if($rel -in @('inventory.json','snapshot.json')){continue}
        $rows.Add([pscustomobject][ordered]@{relativePath=$rel;length=[int64]$file.Length;sha256=([string](Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()})
    }
    return @($rows.ToArray())
}

function New-StreetPortableUpgradeStateSnapshot {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[string]$Reason='manual-upgrade-protection',[string[]]$ProtectedSnapshotIds=@())
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $metrics=Get-StreetPortableUpgradeSnapshotSourceMetrics -PortableRoot $root
    $capacity=Assert-StreetPortableUpgradeSnapshotCapacity -PortableRoot $root -Metrics $metrics
    $manifestPath=Join-Path $root 'portable-runtime.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UPGRADE_SNAPSHOT_PORTABLE_MANIFEST_MISSING'}
    $manifest=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'portable upgrade runtime manifest'
    $snapRoot=Get-StreetPortableUpgradeSnapshotRoot -PortableRoot $root
    if(-not(Test-Path -LiteralPath $snapRoot -PathType Container)){New-Item -ItemType Directory -Path $snapRoot -Force -ErrorAction Stop|Out-Null}
    $id=(Get-Date).ToString('yyyyMMdd-HHmmss-fff')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8)
    $stage=Join-Path $snapRoot ('.stage-'+$id);$final=Join-Path $snapRoot $id
    if(Test-Path -LiteralPath $stage){throw 'UPGRADE_SNAPSHOT_STAGE_COLLISION'}
    New-Item -ItemType Directory -Path $stage -Force -ErrorAction Stop|Out-Null
    $copied=New-Object 'System.Collections.Generic.List[object]'
    try{
        foreach($spec in @(Get-StreetPortableUpgradeSnapshotItems)){
            $source=Join-Path $root ([string]$spec.name)
            if(-not(Test-Path -LiteralPath $source)){continue}
            $bucket=if([bool]$spec.referenceOnly){'reference'}else{'state'}
            $destination=Join-Path (Join-Path $stage $bucket) ([string]$spec.name)
            Copy-StreetPortableUpgradeSnapshotItem -Source $source -Destination $destination
            $copied.Add([pscustomobject][ordered]@{name=[string]$spec.name;restoreEligible=[bool]$spec.restoreEligible;referenceOnly=[bool]$spec.referenceOnly})
        }
        $inventory=@(New-StreetPortableUpgradeSnapshotInventory -SnapshotStage $stage)
        Write-StreetJsonAtomic -Path (Join-Path $stage 'inventory.json') -Object ([pscustomobject][ordered]@{schemaVersion=1;algorithm='SHA256';fileCount=$inventory.Count;files=$inventory}) -Depth 12 -Durable
        Write-StreetJsonAtomic -Path (Join-Path $stage 'snapshot.json') -Object ([pscustomobject][ordered]@{schemaVersion=1;snapshotId=$id;createdAt=(Get-Date).ToString('o');reason=$Reason;portableInstanceId=[string]$manifest.portableInstanceId;sourceReleaseVersion=[string]$manifest.releaseVersion;sourcePortableRevision=$(try{[string]$manifest.revision}catch{''});items=@($copied.ToArray());fileCount=$inventory.Count}) -Depth 12 -Durable
        [IO.Directory]::Move($stage,$final)
        $retention=[pscustomobject]@{Pruned=0;Verified=1}
        try{$retention=Invoke-StreetPortableUpgradeSnapshotRetention -PortableRoot $root -RetainCount 5 -ProtectedSnapshotIds $ProtectedSnapshotIds}catch{Write-Warning ('Upgrade snapshot retention warning: '+$_.Exception.Message)}
    }catch{
        if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}
        throw
    }
    return [pscustomobject][ordered]@{SnapshotId=$id;Path=$final;FileCount=$inventory.Count;SourceBytes=[int64]$metrics.TotalBytes;PrunedSnapshotCount=[int]$retention.Pruned}
}

function Test-StreetPortableUpgradeStateSnapshot {
    param([Parameter(Mandatory=$true)][string]$SnapshotPath,[string]$ExpectedPortableInstanceId='')
    $path=[IO.Path]::GetFullPath($SnapshotPath);$errors=New-Object 'System.Collections.Generic.List[string]'
    $metaPath=Join-Path $path 'snapshot.json';$inventoryPath=Join-Path $path 'inventory.json'
    if(-not(Test-Path -LiteralPath $metaPath -PathType Leaf) -or -not(Test-Path -LiteralPath $inventoryPath -PathType Leaf)){return [pscustomobject]@{Success=$false;Errors=@('snapshot metadata/inventory missing');Metadata=$null}}
    try{$meta=Read-StreetJsonBounded -Path $metaPath -MaximumBytes 262144 -Description 'portable upgrade snapshot metadata';$inventory=Read-StreetJsonBounded -Path $inventoryPath -MaximumBytes 33554432 -Description 'portable upgrade snapshot inventory'}catch{return [pscustomobject]@{Success=$false;Errors=@('snapshot metadata/inventory invalid JSON: '+$_.Exception.Message);Metadata=$null}}
    if(-not[string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId) -and [string]$meta.portableInstanceId -cne $ExpectedPortableInstanceId){$errors.Add('snapshot portableInstanceId mismatch')}
    $rows=@($inventory.files);if([int]$inventory.fileCount -ne $rows.Count){$errors.Add('snapshot inventory count mismatch')}
    foreach($row in $rows){
        try{$full=Join-Path $path ([string]$row.relativePath);if(-not(Test-Path -LiteralPath $full -PathType Leaf)){throw 'missing'};$item=Get-Item -LiteralPath $full -Force;if([int64]$item.Length -ne [int64]$row.length){throw 'length'};$hash=([string](Get-FileHash -LiteralPath $full -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant();if($hash -cne [string]$row.sha256){throw 'sha256'}}catch{$errors.Add('snapshot file verification failed: '+[string]$row.relativePath)}
    }
    return [pscustomobject][ordered]@{Success=($errors.Count -eq 0);Errors=@($errors.ToArray());Metadata=$meta;Inventory=$inventory}
}

function Test-StreetPortableRestoredStateAgainstSnapshot {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)][string]$SnapshotPath,[Parameter(Mandatory=$true)]$Inventory)
    $root=[IO.Path]::GetFullPath($PortableRoot);$snapshot=[IO.Path]::GetFullPath($SnapshotPath)
    foreach($row in @($Inventory.files)){
        $rel=[string]$row.relativePath
        if(-not $rel.StartsWith('state/',[StringComparison]::OrdinalIgnoreCase)){continue}
        $targetRel=$rel.Substring(6).Replace('/',[IO.Path]::DirectorySeparatorChar)
        $target=Join-Path $root $targetRel
        if(-not(Test-Path -LiteralPath $target -PathType Leaf)){return $false}
        $item=Get-Item -LiteralPath $target -Force;if([int64]$item.Length -ne [int64]$row.length){return $false}
        $hash=([string](Get-FileHash -LiteralPath $target -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant();if($hash -cne [string]$row.sha256){return $false}
    }
    return $true
}

function Get-StreetPortableUpgradeRestoreJournalPath {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) '.portable-runtime\upgrade-restore.json')
}

function Write-StreetPortableUpgradeRestoreJournal {
    param([Parameter(Mandatory=$true)][string]$JournalPath,[Parameter(Mandatory=$true)]$Journal)
    $parent=Split-Path -Parent $JournalPath
    if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop|Out-Null}
    $Journal.updatedAt=(Get-Date).ToString('o')
    Write-StreetJsonAtomic -Path $JournalPath -Object $Journal -Depth 20 -Durable
}

function Remove-StreetPortableUpgradeRestoreTree {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Description)
    if(-not(Test-Path -LiteralPath $Path)){return}
    $coord=Join-Path ([IO.Path]::GetFullPath($PortableRoot)) '.portable-runtime'
    [void](Assert-StreetPathWithinRoot -Root $coord -Path $Path -Description $Description)
    [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $coord -Target $Path -Description $Description)
    Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
}

function Repair-StreetPortableInterruptedUpgradeRestore {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $journalPath=Get-StreetPortableUpgradeRestoreJournalPath -PortableRoot $root
    if(-not(Test-Path -LiteralPath $journalPath -PathType Leaf)){return [pscustomobject]@{Recovered=$false;Committed=$false}}
    $journal=$null
    try{$journal=Read-StreetJsonBounded -Path $journalPath -MaximumBytes 262144 -Description 'portable upgrade restore journal'}
    catch{throw ('UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: restore journal is unreadable; recovery material retained. '+$_.Exception.Message)}
    if([int]$journal.schemaVersion -ne 1){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: unsupported restore journal schema; recovery material retained.'}
    if([string]::IsNullOrWhiteSpace([string]$journal.portableRoot) -or -not([IO.Path]::GetFullPath([string]$journal.portableRoot).Equals($root,(Get-StreetPathComparison)))){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: restore journal portable root mismatch; recovery material retained.'}
    $coord=Join-Path $root '.portable-runtime'
    $stage=[IO.Path]::GetFullPath([string]$journal.stagePath)
    $rollback=[IO.Path]::GetFullPath([string]$journal.rollbackPath)
    [void](Assert-StreetPathWithinRoot -Root $coord -Path $stage -Description 'upgrade restore stage recovery path')
    [void](Assert-StreetPathWithinRoot -Root $coord -Path $rollback -Description 'upgrade restore rollback recovery path')
    $stageLeaf=Split-Path -Leaf $stage
    $rollbackLeaf=Split-Path -Leaf $rollback
    if($stageLeaf -notmatch '^upgrade-restore-stage-[0-9a-fA-F]{32}$'){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: invalid restore stage identity; recovery material retained.'}
    if($rollbackLeaf -notmatch '^upgrade-restore-rollback-[0-9a-fA-F]{32}$'){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: invalid restore rollback identity; recovery material retained.'}
    $snapshotRoot=Get-StreetPortableUpgradeSnapshotRoot -PortableRoot $root
    $snapshotPath=Join-Path $snapshotRoot ([string]$journal.snapshotId)
    [void](Assert-StreetPathWithinRoot -Root $snapshotRoot -Path $snapshotPath -Description 'upgrade restore snapshot recovery path')
    $manifestPath=Join-Path $root 'portable-runtime.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: portable manifest missing; recovery material retained.'}
    $manifest=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'portable upgrade runtime manifest'
    if([string]$journal.portableInstanceId -cne [string]$manifest.portableInstanceId){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: portable instance changed; recovery material retained.'}
    $snapshotCheck=Test-StreetPortableUpgradeStateSnapshot -SnapshotPath $snapshotPath -ExpectedPortableInstanceId ([string]$manifest.portableInstanceId)
    if(-not[bool]$snapshotCheck.Success){throw ('UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: target snapshot no longer verifies; recovery material retained. '+(@($snapshotCheck.Errors)-join ' | '))}

    # Recovery journals are data, not authority. Only the exact fixed set of
    # restore-eligible state items may drive filesystem mutation.
    $allowedRestoreItems=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
    foreach($spec in @(Get-StreetPortableUpgradeSnapshotItems|Where-Object{$_.restoreEligible})){[void]$allowedRestoreItems.Add([string]$spec.name)}
    $seenRestoreItems=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
    foreach($item in @($journal.items)){
        if($null -eq $item -or $null -eq $item.PSObject.Properties['name']){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: invalid restore item identity; recovery material retained.'}
        $journalItemName=[string]$item.name
        if(-not $allowedRestoreItems.Contains($journalItemName)){throw ('UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: invalid restore item identity '+$journalItemName+'; recovery material retained.')}
        if(-not $seenRestoreItems.Add($journalItemName)){throw ('UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: duplicate restore item identity '+$journalItemName+'; recovery material retained.')}
    }
    if($seenRestoreItems.Count -ne $allowedRestoreItems.Count){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: restore journal item set mismatch; recovery material retained.'}
    foreach($requiredRestoreItem in $allowedRestoreItems){if(-not $seenRestoreItems.Contains($requiredRestoreItem)){throw 'UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: restore journal item set mismatch; recovery material retained.'}}

    # Reconcile the two tiny crash windows where the filesystem move may have
    # completed immediately before its journal flag was durably updated.
    foreach($item in @($journal.items)){
        $name=[string]$item.name;$current=Join-Path $root $name;$old=Join-Path $rollback $name;$incoming=Join-Path $stage $name
        if([string]$journal.phase -ceq ('moving-old-'+$name) -and [bool]$item.originalHadCurrent -and -not[bool]$item.oldMoved){
            $currentExists=Test-Path -LiteralPath $current;$oldExists=Test-Path -LiteralPath $old
            if(-not $currentExists -and $oldExists){$item.oldMoved=$true;$journal.phase=('old-moved-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal}
            elseif($currentExists -and -not $oldExists){$journal.phase='prepared';Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal}
            else{throw ('UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: cannot determine whether old state moved for '+$name+'; recovery material retained.')}
        }
        if([string]$journal.phase -ceq ('activating-incoming-'+$name) -and [bool]$item.incomingWasPresent -and -not[bool]$item.incomingActivated){
            $currentExists=Test-Path -LiteralPath $current;$incomingExists=Test-Path -LiteralPath $incoming
            if($currentExists -and -not $incomingExists){$item.incomingActivated=$true;$journal.phase=('incoming-activated-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal}
            elseif(-not $currentExists -and $incomingExists){$journal.phase=if([bool]$item.oldMoved){('old-moved-'+$name)}else{'prepared'};Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal}
            else{throw ('UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: cannot determine whether incoming state activated for '+$name+'; recovery material retained.')}
        }
    }

    if([string]$journal.phase -eq 'verified'){
        if(Test-StreetPortableRestoredStateAgainstSnapshot -PortableRoot $root -SnapshotPath $snapshotPath -Inventory $snapshotCheck.Inventory){
            if(Test-Path -LiteralPath $rollback){Remove-StreetPortableUpgradeRestoreTree -PortableRoot $root -Path $rollback -Description 'verified upgrade restore rollback tree'}
            if(Test-Path -LiteralPath $stage){Remove-StreetPortableUpgradeRestoreTree -PortableRoot $root -Path $stage -Description 'verified upgrade restore stage tree'}
            Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
            return [pscustomobject]@{Recovered=$true;Committed=$true}
        }
        # Verified was recorded, but current bytes no longer match. Fail closed by
        # rolling back below rather than trusting stale evidence.
    }

    # Roll back in reverse item order. Only state proven to have been activated by
    # this transaction may be removed. Untouched current state is never deleted.
    $items=@($journal.items)
    [array]::Reverse($items)
    foreach($item in $items){
        $name=[string]$item.name;$current=Join-Path $root $name;$old=Join-Path $rollback $name
        if([bool]$item.incomingActivated){
            $journal.phase=('rolling-back-incoming-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
            if(Test-Path -LiteralPath $current){
                $currentItem=Get-Item -LiteralPath $current -Force -ErrorAction Stop
                if($currentItem.PSIsContainer){[void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $root -Target $current -Description ('activated upgrade restore state '+$name));Remove-Item -LiteralPath $current -Recurse -Force -ErrorAction Stop}else{Remove-Item -LiteralPath $current -Force -ErrorAction Stop}
            }
            $item.incomingActivated=$false;$journal.phase=('incoming-rolled-back-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
        }elseif([string]$journal.phase -ceq ('rolling-back-incoming-'+$name) -and -not(Test-Path -LiteralPath $current)){
            $item.incomingActivated=$false;$journal.phase=('incoming-rolled-back-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
        }
        if([bool]$item.oldMoved){
            $journal.phase=('restoring-old-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
            if(Test-Path -LiteralPath $current){throw ('UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: rollback target unexpectedly exists for '+$name+'; recovery material retained.')}
            if(-not(Test-Path -LiteralPath $old)){throw ('UPGRADE_RESTORE_RECOVERY_AMBIGUOUS: rollback source is missing for '+$name+'; recovery material retained.')}
            $oldItem=Get-Item -LiteralPath $old -Force -ErrorAction Stop
            if($oldItem.PSIsContainer){[IO.Directory]::Move($old,$current)}else{[IO.File]::Move($old,$current)}
            $item.oldMoved=$false;$journal.phase=('old-restored-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
        }elseif([string]$journal.phase -ceq ('restoring-old-'+$name) -and (Test-Path -LiteralPath $current) -and -not(Test-Path -LiteralPath $old)){
            $item.oldMoved=$false;$journal.phase=('old-restored-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
        }
    }
    if(Test-Path -LiteralPath $stage){Remove-StreetPortableUpgradeRestoreTree -PortableRoot $root -Path $stage -Description 'rolled back upgrade restore stage tree'}
    if(Test-Path -LiteralPath $rollback){Remove-StreetPortableUpgradeRestoreTree -PortableRoot $root -Path $rollback -Description 'completed upgrade restore rollback tree'}
    Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
    return [pscustomobject]@{Recovered=$true;Committed=$false}
}

function Restore-StreetPortableUpgradeStateSnapshot {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)][string]$SnapshotId)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $priorRepair=Repair-StreetPortableInterruptedUpgradeRestore -PortableRoot $root
    try{[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))}catch{throw ('UPGRADE_RESTORE_REQUIRES_QUIESCENCE: '+$_.Exception.Message)}
    if(Get-Command Get-StreetPortableOpenClawLocalActivePath -CommandType Function -ErrorAction SilentlyContinue){$active=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $root;if(Test-Path -LiteralPath $active -PathType Leaf){throw 'UPGRADE_RESTORE_REQUIRES_QUIESCENCE: OpenClaw local cache is active.'}}
    $manifest=Read-StreetJsonBounded -Path (Join-Path $root 'portable-runtime.json') -MaximumBytes 262144 -Description 'portable upgrade runtime manifest'
    $snapshotPath=Join-Path (Get-StreetPortableUpgradeSnapshotRoot -PortableRoot $root) $SnapshotId
    $check=Test-StreetPortableUpgradeStateSnapshot -SnapshotPath $snapshotPath -ExpectedPortableInstanceId ([string]$manifest.portableInstanceId)
    if(-not[bool]$check.Success){throw ('UPGRADE_SNAPSHOT_VERIFY_FAILED: '+(@($check.Errors)-join ' | '))}
    $safety=New-StreetPortableUpgradeStateSnapshot -PortableRoot $root -Reason 'pre-restore-safety' -ProtectedSnapshotIds @($SnapshotId)
    $coord=Join-Path $root '.portable-runtime';if(-not(Test-Path -LiteralPath $coord -PathType Container)){New-Item -ItemType Directory -Path $coord -Force -ErrorAction Stop|Out-Null}
    $token=[guid]::NewGuid().ToString('N')
    $stage=Join-Path $coord ('upgrade-restore-stage-'+$token);$rollback=Join-Path $coord ('upgrade-restore-rollback-'+$token)
    New-Item -ItemType Directory -Path $stage -Force -ErrorAction Stop|Out-Null;New-Item -ItemType Directory -Path $rollback -Force -ErrorAction Stop|Out-Null
    $stateSource=Join-Path $snapshotPath 'state'
    $journalPath=Get-StreetPortableUpgradeRestoreJournalPath -PortableRoot $root
    $journalWritten=$false;$rollbackRecoveryComplete=$false
    try{
        if(Test-Path -LiteralPath $stateSource -PathType Container){foreach($entry in @(Get-ChildItem -LiteralPath $stateSource -Force -ErrorAction Stop)){Copy-StreetPortableUpgradeSnapshotItem -Source $entry.FullName -Destination (Join-Path $stage $entry.Name)}}
        $items=New-Object 'System.Collections.Generic.List[object]'
        foreach($spec in @(Get-StreetPortableUpgradeSnapshotItems|Where-Object{$_.restoreEligible})){
            $name=[string]$spec.name;$current=Join-Path $root $name;$incoming=Join-Path $stage $name
            $items.Add([pscustomobject][ordered]@{name=$name;originalHadCurrent=[bool](Test-Path -LiteralPath $current);incomingWasPresent=[bool](Test-Path -LiteralPath $incoming);oldMoved=$false;incomingActivated=$false})
        }
        $journal=[pscustomobject][ordered]@{schemaVersion=1;portableRoot=$root;portableInstanceId=[string]$manifest.portableInstanceId;snapshotId=$SnapshotId;safetySnapshotId=[string]$safety.SnapshotId;stagePath=$stage;rollbackPath=$rollback;phase='prepared';createdAt=(Get-Date).ToString('o');updatedAt=(Get-Date).ToString('o');items=@($items.ToArray())}
        Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal;$journalWritten=$true
        foreach($item in @($journal.items)){
            $name=[string]$item.name;$current=Join-Path $root $name;$incoming=Join-Path $stage $name;$old=Join-Path $rollback $name
            if([bool]$item.originalHadCurrent){
                $journal.phase=('moving-old-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
                $currentItem=Get-Item -LiteralPath $current -Force -ErrorAction Stop
                if($currentItem.PSIsContainer){[IO.Directory]::Move($current,$old)}else{[IO.File]::Move($current,$old)}
                $item.oldMoved=$true;$journal.phase=('old-moved-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
            }
            if([bool]$item.incomingWasPresent){
                $journal.phase=('activating-incoming-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
                $incomingItem=Get-Item -LiteralPath $incoming -Force -ErrorAction Stop
                if($incomingItem.PSIsContainer){[IO.Directory]::Move($incoming,$current)}else{[IO.File]::Move($incoming,$current)}
                $item.incomingActivated=$true;$journal.phase=('incoming-activated-'+$name);Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
            }
        }
        if(-not(Test-StreetPortableRestoredStateAgainstSnapshot -PortableRoot $root -SnapshotPath $snapshotPath -Inventory $check.Inventory)){throw 'UPGRADE_RESTORE_VERIFY_FAILED'}
        $journal.phase='verified';Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
        if(Test-Path -LiteralPath $rollback){Remove-StreetPortableUpgradeRestoreTree -PortableRoot $root -Path $rollback -Description 'verified upgrade restore rollback tree'}
        if(Test-Path -LiteralPath $stage){Remove-StreetPortableUpgradeRestoreTree -PortableRoot $root -Path $stage -Description 'verified upgrade restore stage tree'}
        Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
        return [pscustomobject][ordered]@{RestoredSnapshotId=$SnapshotId;SafetySnapshotId=[string]$safety.SnapshotId;Verified=$true;RecoveredPriorTransaction=[bool]$priorRepair.Recovered}
    }catch{
        $original=$_.Exception.Message
        if($journalWritten){
            try{$recovery=Repair-StreetPortableInterruptedUpgradeRestore -PortableRoot $root;if([bool]$recovery.Recovered -and -not[bool]$recovery.Committed){$rollbackRecoveryComplete=$true;$original+=' | transactional rollback completed.'}}
            catch{$original+=' | rollback failed; recovery material retained: '+$_.Exception.Message}
        }else{
            try{if(Test-Path -LiteralPath $stage){Remove-StreetPortableUpgradeRestoreTree -PortableRoot $root -Path $stage -Description 'uncommitted upgrade restore stage tree'};if(Test-Path -LiteralPath $rollback){Remove-StreetPortableUpgradeRestoreTree -PortableRoot $root -Path $rollback -Description 'uncommitted upgrade restore rollback tree'}}catch{$original+=' | uncommitted staging cleanup warning: '+$_.Exception.Message}
        }
        throw $original
    }finally{
        if(-not $journalWritten -and (Test-Path -LiteralPath $stage)){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}
        if($rollbackRecoveryComplete -and (Test-Path -LiteralPath $rollback)){Remove-Item -LiteralPath $rollback -Recurse -Force -ErrorAction SilentlyContinue}
    }
}
