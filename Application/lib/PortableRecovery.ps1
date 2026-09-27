if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Assert-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'PathCompat.ps1')}
if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Assert-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue)){throw 'PORTABLE_RECOVERY_PATH_GUARD_UNAVAILABLE'}

function Test-StreetPortableRecoveryArchiveLeaf {
    param([Parameter(Mandatory=$true)][string]$Leaf,[ValidateSet('offline','native')][string]$Mode)
    if($Mode -eq 'offline'){return ($Leaf -match '^\d{8}-\d{6}-\d{3}-(clean-shutdown|manual|failed-session)-openclaw-state$')}
    return ($Leaf -match '^\d{8}-\d{6}-\d{3}-(clean-shutdown|manual)-[A-Za-z0-9._-]{1,180}\.tar\.gz$')
}

function Remove-StreetPortableRecoveryOwnedTree {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateSet('offline-stage','native-stage','offline-archive')][string]$Kind
    )
    if(-not(Test-Path -LiteralPath $Path -PathType Container)){return}
    $root=[IO.Path]::GetFullPath($PortableRoot);$candidate=[IO.Path]::GetFullPath($Path)
    if($Kind -eq 'offline-stage'){$parent=Join-Path $root '.portable-runtime\recovery-staging-offline';$leafPattern='^[0-9a-fA-F]{32}$'}
    elseif($Kind -eq 'native-stage'){$parent=Join-Path $root '.portable-runtime\recovery-staging';$leafPattern='^[0-9a-fA-F]{32}$'}
    else{$parent=Join-Path $root 'OpenClawBackup\RecoveryOffline';$leafPattern=''}
    [void](Assert-StreetPathWithinRoot -Root $parent -Path $candidate -Description ('portable recovery '+$Kind+' cleanup'))
    $leaf=Split-Path -Leaf $candidate
    if($Kind -eq 'offline-archive'){if(-not(Test-StreetPortableRecoveryArchiveLeaf -Leaf $leaf -Mode offline)){throw ('RECOVERY_TREE_OWNERSHIP_AMBIGUOUS: '+$candidate)}}
    elseif($leaf -notmatch $leafPattern){throw ('RECOVERY_TREE_OWNERSHIP_AMBIGUOUS: '+$candidate)}
    [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $parent -Target $candidate -Description ('portable recovery '+$Kind+' cleanup'))
    # Safeguard: offline failed-session snapshots may contain exact OpenClaw leaves beyond classic MAX_PATH.
    [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $parent -Target $candidate -Description ('portable recovery '+$Kind+' cleanup'))
}

function Get-StreetPortableRecoverySessionMarkerPath {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'PortableDiagnostics\session\ACTIVE.json')
}

function Get-StreetPortableInterruptedSessionState {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $path=Get-StreetPortableRecoverySessionMarkerPath -PortableRoot $root
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return [pscustomobject]@{Interrupted=$false;MarkerPath=$path;Previous=$null}}
    try{
        # Safeguard: existing recovery evidence is bounded and must validate before a new session can overwrite it.
        $previous=Read-StreetJsonBounded -Path $path -MaximumBytes 65536 -Description 'portable recovery active-session marker'
        if([int]$previous.schemaVersion -ne 1){throw 'unsupported schemaVersion'}
        if([string]$previous.state -cne 'active'){throw 'state is not active'}
        if([string]::IsNullOrWhiteSpace([string]$previous.startedAt)){throw 'startedAt is missing'}
        $started=[datetimeoffset]::MinValue
        if(-not [datetimeoffset]::TryParse([string]$previous.startedAt,[ref]$started)){throw 'startedAt is invalid'}
        $recordRoot=[IO.Path]::GetFullPath([string]$previous.portableRoot)
        if(-not $recordRoot.Equals($root,(Get-StreetPathComparison))){throw 'portableRoot does not match the live portable root'}
        $priorPid=0
        if(-not [int]::TryParse([string]$previous.pid,[ref]$priorPid) -or $priorPid -le 0){throw 'pid is invalid'}
    }catch{
        # Preserve the marker and fail closed. Overwriting ambiguous recovery evidence would destroy the only crash record.
        throw ('PORTABLE_RECOVERY_ACTIVE_SESSION_CORRUPT: existing active-session evidence is unreadable or invalid and was preserved at '+$path+'. '+$_.Exception.Message)
    }
    return [pscustomobject]@{Interrupted=$true;MarkerPath=$path;Previous=$previous}
}

function Start-StreetPortableRecoverySession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $path=Get-StreetPortableRecoverySessionMarkerPath -PortableRoot $PortableRoot
    $parent=Split-Path -Parent $path
    New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop|Out-Null
    $record=[pscustomobject][ordered]@{schemaVersion=1;startedAt=(Get-Date).ToString('o');portableRoot=[IO.Path]::GetFullPath($PortableRoot);pid=$PID;state='active'}
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'PORTABLE_RECOVERY_ATOMIC_PERSISTENCE_UNAVAILABLE: refusing to create a non-atomic active-session marker.'}
    Write-StreetJsonAtomic -Path $path -Object $record -Depth 5 -Durable
    return $record
}

function Complete-StreetPortableRecoverySession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $path=Get-StreetPortableRecoverySessionMarkerPath -PortableRoot $PortableRoot
    if(Test-Path -LiteralPath $path -PathType Leaf){Remove-Item -LiteralPath $path -Force -ErrorAction Stop}
}

function Get-StreetPortableOfflineOpenClawSnapshotEntries {
    param([Parameter(Mandatory=$true)][string]$Root)
    $sourceRoot=[IO.Path]::GetFullPath($Root).TrimEnd([char[]]@('\','/'))
    [void](Assert-StreetNoReparsePointAncestors -Path $sourceRoot -Description 'offline OpenClaw recovery source root')
    $rootItem=Get-Item -LiteralPath $sourceRoot -Force -ErrorAction Stop
    if(($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Offline OpenClaw recovery refuses reparse-point root: '+$sourceRoot)}
    $queue=New-Object 'System.Collections.Generic.Queue[string]';$queue.Enqueue($sourceRoot)
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        foreach($item in @(Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)){
            $relative=$item.FullName.Substring($sourceRoot.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
            if([string]::IsNullOrWhiteSpace($relative)){continue}
            if(Test-StreetPortableGeneratedOpenClawRuntimeSurfaceRelativePath -RelativePath $relative){
                Write-Output ([pscustomobject][ordered]@{Kind='generated-surface';RelativePath=$relative;FullName=[string]$item.FullName;IsReparse=(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)})
                continue
            }
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Offline OpenClaw recovery refuses non-generated link: '+$item.FullName)}
            if($item.PSIsContainer){$queue.Enqueue([string]$item.FullName);continue}
            Write-Output ([pscustomobject][ordered]@{Kind='file';RelativePath=$relative;FullName=[string]$item.FullName;Length=[int64]$item.Length})
        }
    }
}

function New-StreetPortableOfflineOpenClawStateSnapshot {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [ValidateSet('clean-shutdown','manual','failed-session')][string]$Reason='clean-shutdown',
        [string]$NativeFailure='',
        [string]$SourceStateRoot=''
    )
    if(-not(Get-Command Get-StreetPortableOfflineOpenClawSnapshotEntries -CommandType Function -ErrorAction SilentlyContinue)){throw 'Offline OpenClaw recovery enumerator is unavailable.'}
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'Offline OpenClaw recovery requires Write-StreetJsonAtomic.'}
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $sourceRoot=if(-not[string]::IsNullOrWhiteSpace($SourceStateRoot)){[IO.Path]::GetFullPath($SourceStateRoot)}else{Join-Path $root 'OpenClawState'}
    if(-not(Test-Path -LiteralPath $sourceRoot -PathType Container)){throw 'Offline OpenClaw recovery source is missing.'}
    $recoveryRoot=Join-Path $root 'OpenClawBackup\RecoveryOffline'
    $stagingParent=Join-Path $root '.portable-runtime\recovery-staging-offline'
    $stage=Join-Path $stagingParent ([guid]::NewGuid().ToString('N'))
    $stageState=Join-Path $stage 'OpenClawState'
    New-Item -ItemType Directory -Path $recoveryRoot -Force -ErrorAction Stop|Out-Null
    New-Item -ItemType Directory -Path $stageState -Force -ErrorAction Stop|Out-Null
    $clock=[Diagnostics.Stopwatch]::StartNew();$lastNotice=0.0;$rows=New-Object 'System.Collections.Generic.List[object]';$generatedSurfaces=New-Object 'System.Collections.Generic.List[object]';[int64]$totalBytes=0;$final=''
    try{
        foreach($entry in @(Get-StreetPortableOfflineOpenClawSnapshotEntries -Root $sourceRoot)){
            if([string]$entry.Kind -ceq 'generated-surface'){
                $generatedSurfaces.Add([pscustomobject][ordered]@{path=([string]$entry.RelativePath).Replace('\','/');reparse=[bool]$entry.IsReparse})
                continue
            }
            $relative=[string]$entry.RelativePath
            if([string]::IsNullOrWhiteSpace($relative)){continue}
            $destination=[IO.Path]::Combine($stageState,$relative.Replace('/',[IO.Path]::DirectorySeparatorChar))
            $parent=[IO.Path]::GetDirectoryName($destination)
            if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop|Out-Null}
            if($destination.Length -le 259){[void](Assert-StreetPortableFilePathLength -Path $destination -Description 'offline recovery destination file')}else{[void](Assert-StreetPortableExtendedFilePathLength -Path $destination -Description 'offline recovery destination file')}
            Copy-StreetFileBytesLongPathSafe -SourcePath ([string]$entry.FullName) -DestinationPath $destination -FailIfExists
            $sourceHash=Get-StreetFileSha256Atomic -Path ([string]$entry.FullName)
            $destHash=Get-StreetFileSha256Atomic -Path $destination
            if($sourceHash -cne $destHash){throw ('Offline OpenClaw recovery hash mismatch: '+$relative)}
            $rows.Add([pscustomobject][ordered]@{path=$relative.Replace('\','/');length=[int64]$entry.Length;sha256=$destHash})
            $totalBytes += [int64]$entry.Length
            if(($clock.Elapsed.TotalSeconds-$lastNotice) -ge 15){Write-Host ('Portable cleanup: offline OpenClaw state snapshot still copying | files='+[string]$rows.Count+' | bytes='+[string]$totalBytes+' | elapsed '+$clock.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor DarkCyan;$lastNotice=$clock.Elapsed.TotalSeconds}
        }
        $manifest=[pscustomobject][ordered]@{schemaVersion=2;createdAt=(Get-Date).ToString('o');reason=$Reason;backupMode='street-offline-state-directory';verifiedByOpenClaw=$false;workspaceIncluded=$false;nativeBackupFailure=$NativeFailure;fileCount=$rows.Count;totalBytes=$totalBytes;excludedGeneratedSurfaceCount=$generatedSurfaces.Count;excludedGeneratedSurfaces=@($generatedSurfaces.ToArray());files=@($rows.ToArray())}
        $manifestPath=Join-Path $stage 'snapshot-manifest.json'
        Write-StreetJsonAtomic -Path $manifestPath -Object $manifest -Depth 8 -Durable
        $manifestHash=([string](Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
        $stamp=(Get-Date).ToString('yyyyMMdd-HHmmss-fff')
        $final=Join-Path $recoveryRoot ($stamp+'-'+$Reason+'-openclaw-state')
        if(Test-Path -LiteralPath $final){throw ('Offline OpenClaw recovery destination already exists: '+$final)}
        Move-Item -LiteralPath $stage -Destination $final -ErrorAction Stop
        $complete=[pscustomobject][ordered]@{schemaVersion=2;createdAt=(Get-Date).ToString('o');backupMode='street-offline-state-directory';verifiedByOpenClaw=$false;workspaceIncluded=$false;manifestSha256=$manifestHash;fileCount=$rows.Count;totalBytes=$totalBytes;excludedGeneratedSurfaceCount=$generatedSurfaces.Count}
        Write-StreetJsonAtomic -Path (Join-Path $final 'COMPLETE.json') -Object $complete -Depth 5 -Durable
        $verifyManifest=Join-Path $final 'snapshot-manifest.json'
        $verifyHash=([string](Get-FileHash -LiteralPath $verifyManifest -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
        if($verifyHash -cne $manifestHash){throw 'Offline OpenClaw recovery manifest hash changed during promotion.'}
        $pruneWarnings=@()
        $old=@(Get-ChildItem -LiteralPath $recoveryRoot -Directory -ErrorAction Stop|Where-Object{Test-Path -LiteralPath (Join-Path $_.FullName 'COMPLETE.json') -PathType Leaf}|Sort-Object LastWriteTimeUtc -Descending|Select-Object -Skip 3)
        foreach($directory in $old){try{if(-not(Test-StreetPortableRecoveryArchiveLeaf -Leaf $directory.Name -Mode offline)){throw ('RECOVERY_TREE_OWNERSHIP_AMBIGUOUS: '+$directory.FullName)};Remove-StreetPortableRecoveryOwnedTree -PortableRoot $root -Path $directory.FullName -Kind offline-archive}catch{$pruneWarnings += ('Could not prune '+$directory.FullName+': '+$_.Exception.Message)}}
        foreach($warning in @($pruneWarnings)){Write-Warning ('Offline OpenClaw recovery pruning warning: '+$warning)}
        $retained=@(Get-ChildItem -LiteralPath $recoveryRoot -Directory -ErrorAction Stop|Where-Object{Test-Path -LiteralPath (Join-Path $_.FullName 'COMPLETE.json') -PathType Leaf}).Count
        return [pscustomobject][ordered]@{Success=$true;Archive=$final;Sha256=$manifestHash;Retained=$retained;BackupMode='street-offline-state-directory';WorkspaceIncluded=$false;VerifiedByOpenClaw=$false;PrimaryFailure=$NativeFailure;PruneWarnings=@($pruneWarnings)}
    }catch{
        $failure=$_.Exception.Message
        if(-not[string]::IsNullOrWhiteSpace($final) -and (Test-Path -LiteralPath $final -PathType Container)){try{Remove-StreetPortableRecoveryOwnedTree -PortableRoot $root -Path $final -Kind offline-archive}catch{}}
        throw ('Offline OpenClaw recovery snapshot failed: '+$failure)
    }finally{
        if($clock.IsRunning){$clock.Stop()}
        if(Test-Path -LiteralPath $stage -PathType Container){try{Remove-StreetPortableRecoveryOwnedTree -PortableRoot $root -Path $stage -Kind offline-stage}catch{Write-Warning ('Offline recovery staging cleanup retained: '+$_.Exception.Message)}}
    }
}

function New-StreetPortableOpenClawRecoverySnapshot {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$OpenClawCommandPath,
        [ValidateSet('clean-shutdown','manual')][string]$Reason='clean-shutdown'
    )
    if(-not(Get-Command Invoke-StreetPortableCommandCapture -CommandType Function -ErrorAction SilentlyContinue)){throw 'Portable recovery requires Invoke-StreetPortableCommandCapture.'}
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $recoveryRoot=Join-Path $root 'OpenClawBackup\Recovery'
    $stagingRoot=Join-Path $root ('.portable-runtime\recovery-staging\'+[guid]::NewGuid().ToString('N'))
    $openClawStateRoot=if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_STATE_DIR)){[IO.Path]::GetFullPath([string]$env:OPENCLAW_STATE_DIR)}else{Join-Path $root 'OpenClawState'}
    [int64]$openClawStateBytes=0
    if(Test-Path -LiteralPath $openClawStateRoot -PathType Container){
        foreach($stateFile in @(Get-ChildItem -LiteralPath $openClawStateRoot -File -Recurse -Force -ErrorAction Stop)){$openClawStateBytes += [int64]$stateFile.Length}
    }
    [int64]$requiredSnapshotBytes=[Math]::Max([int64]536870912,([int64]$openClawStateBytes*2L)+[int64]134217728)
    [int64]$snapshotReserveBytes=2147483648
    $snapshotDrive=New-Object IO.DriveInfo([IO.Path]::GetPathRoot($root))
    if(-not $snapshotDrive.IsReady){throw 'RECOVERY_SNAPSHOT_INSUFFICIENT_SPACE: portable drive is not ready.'}
    [int64]$requiredSnapshotFree=$snapshotReserveBytes+$requiredSnapshotBytes
    if([int64]$snapshotDrive.AvailableFreeSpace -lt $requiredSnapshotFree){throw ('RECOVERY_SNAPSHOT_INSUFFICIENT_SPACE: OpenClawStateBytes='+[string]$openClawStateBytes+' requiredSnapshotBytes='+[string]$requiredSnapshotBytes+' reserve='+[string]$snapshotReserveBytes+' requiredFree='+[string]$requiredSnapshotFree+' availableFree='+[string]$snapshotDrive.AvailableFreeSpace+'.')}
    New-Item -ItemType Directory -Path $recoveryRoot -Force -ErrorAction Stop|Out-Null
    New-Item -ItemType Directory -Path $stagingRoot -Force -ErrorAction Stop|Out-Null
    try{
        $backupMode='openclaw-full'
        $workspaceIncluded=$true
        $primaryFailure=''
        $result=Invoke-StreetPortableCommandCapture -FilePath $OpenClawCommandPath -Arguments @('backup','create','--output',$stagingRoot,'--verify','--json') -TimeoutSeconds 600 -ProgressIntervalSeconds 15 -ProgressMessage 'Portable cleanup: OpenClaw full recovery backup still running'
        if(-not[bool]$result.Success){
            $primaryFailure=[string]$result.Output
            # OpenClaw explicitly supports this degraded mode when a legacy/invalid
            # config prevents reliable custom-workspace discovery. It still creates
            # and verifies an OpenClaw-state recovery archive; Street records that the
            # custom workspace was not included rather than pretending this is full.
            Remove-StreetPortableRecoveryOwnedTree -PortableRoot $root -Path $stagingRoot -Kind native-stage;New-Item -ItemType Directory -Path $stagingRoot -Force -ErrorAction Stop|Out-Null
            $backupMode='openclaw-no-workspace'
            $workspaceIncluded=$false
            $result=Invoke-StreetPortableCommandCapture -FilePath $OpenClawCommandPath -Arguments @('backup','create','--output',$stagingRoot,'--verify','--json','--no-include-workspace') -TimeoutSeconds 600 -ProgressIntervalSeconds 15 -ProgressMessage 'Portable cleanup: OpenClaw no-workspace recovery backup still running'
            if(-not[bool]$result.Success){
                $nativeFailure=('primary backup failed: '+$primaryFailure+' | no-workspace fallback failed: '+[string]$result.Output)
                Write-Warning ('Portable cleanup: OpenClaw native backup could not publish a verified archive; using Street offline state snapshot fallback. '+$nativeFailure)
                return (New-StreetPortableOfflineOpenClawStateSnapshot -PortableRoot $root -Reason $Reason -NativeFailure $nativeFailure -SourceStateRoot $openClawStateRoot)
            }
        }
        $created=@(Get-ChildItem -LiteralPath $stagingRoot -File -Filter '*.tar.gz' -ErrorAction Stop)
        if($created.Count -ne 1){throw ('Verified OpenClaw recovery snapshot expected exactly one archive; found '+[string]$created.Count+'.')}
        $source=$created[0]
        $sourceHash=([string](Get-FileHash -LiteralPath $source.FullName -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
        if($sourceHash -notmatch '^[0-9a-f]{64}$'){throw 'Verified OpenClaw recovery snapshot produced an invalid SHA256.'}
        $stamp=(Get-Date).ToString('yyyyMMdd-HHmmss-fff')
        $destination=Join-Path $recoveryRoot ($stamp+'-'+$Reason+'-'+$source.Name)
        if(-not(Test-StreetPortableRecoveryArchiveLeaf -Leaf (Split-Path -Leaf $destination) -Mode native)){throw ('RECOVERY_ARCHIVE_OWNERSHIP_AMBIGUOUS: '+$destination)}
        $stagedHashPath=$source.FullName+'.sha256'
        $stagedMetadataPath=$source.FullName+'.json'
        [IO.File]::WriteAllText($stagedHashPath,($sourceHash+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
        $metadata=[pscustomobject][ordered]@{schemaVersion=2;createdAt=(Get-Date).ToString('o');reason=$Reason;archive=(Split-Path -Leaf $destination);sha256=$sourceHash;verifiedByOpenClaw=$true;backupMode=$backupMode;workspaceIncluded=[bool]$workspaceIncluded;primaryFailure=$primaryFailure}
        [IO.File]::WriteAllText($stagedMetadataPath,(($metadata|ConvertTo-Json -Depth 5)+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))

        # Recovery commit marker: sidecars move first and the archive moves last. If
        # any promotion/hash step fails, remove only this snapshot's newly promoted
        # ring artifacts so a failed attempt never looks committed on the next boot.
        $promotedPaths=@()
        try{
            $hashDestination=$destination+'.sha256'
            $metadataDestination=$destination+'.json'
            Move-Item -LiteralPath $stagedHashPath -Destination $hashDestination -Force -ErrorAction Stop;$promotedPaths += $hashDestination
            Move-Item -LiteralPath $stagedMetadataPath -Destination $metadataDestination -Force -ErrorAction Stop;$promotedPaths += $metadataDestination
            Move-Item -LiteralPath $source.FullName -Destination $destination -Force -ErrorAction Stop;$promotedPaths += $destination
            $promotedHash=([string](Get-FileHash -LiteralPath $destination -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
            if($promotedHash -cne $sourceHash){throw 'OpenClaw recovery snapshot hash changed during promotion.'}
        }catch{
            $promotionError=$_.Exception.Message
            foreach($promotedPath in @($promotedPaths)){
                try{if(Test-Path -LiteralPath $promotedPath -PathType Leaf){Remove-Item -LiteralPath $promotedPath -Force -ErrorAction Stop}}catch{}
            }
            throw ('OpenClaw recovery snapshot promotion failed and new ring artifacts were removed. '+$promotionError)
        }

        # Promotion and hash verification happen before pruning. Prune failures do not
        # invalidate the new verified snapshot, but they are surfaced explicitly.
        $pruneWarnings=@()
        $old=@(Get-ChildItem -LiteralPath $recoveryRoot -File -Filter '*.tar.gz' -ErrorAction Stop|Sort-Object LastWriteTimeUtc -Descending|Select-Object -Skip 3)
        foreach($archive in $old){
            foreach($path in @($archive.FullName,($archive.FullName+'.sha256'),($archive.FullName+'.json'))){
                try{if(Test-Path -LiteralPath $path -PathType Leaf){Remove-Item -LiteralPath $path -Force -ErrorAction Stop}}
                catch{$pruneWarnings += ('Could not prune '+$path+': '+$_.Exception.Message)}
            }
        }
        foreach($warning in @($pruneWarnings)){Write-Warning ('OpenClaw recovery snapshot pruning warning: '+$warning)}
        return [pscustomobject][ordered]@{Success=$true;Archive=$destination;Sha256=$promotedHash;Retained=@(Get-ChildItem -LiteralPath $recoveryRoot -File -Filter '*.tar.gz' -ErrorAction Stop).Count;BackupMode=$backupMode;WorkspaceIncluded=[bool]$workspaceIncluded;PrimaryFailure=$primaryFailure;PruneWarnings=@($pruneWarnings)}
    }finally{
        try{Remove-StreetPortableRecoveryOwnedTree -PortableRoot $root -Path $stagingRoot -Kind native-stage}catch{Write-Warning ('OpenClaw recovery staging cleanup retained: '+$_.Exception.Message)}
    }
}
