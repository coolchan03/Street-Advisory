function Get-StreetAdvisoryRestoreRoot {
    param([AllowEmptyString()][string]$HomeRoot='')
    $homePath=if([string]::IsNullOrWhiteSpace($HomeRoot)){Get-StreetAdvisoryHome}else{[System.IO.Path]::GetFullPath($HomeRoot)}
    return (Join-Path $homePath 'restore-points')
}

function Test-StreetAdvisoryRestorePointId {
    param([AllowEmptyString()][string]$Id='')
    return (-not [string]::IsNullOrWhiteSpace($Id) -and [regex]::IsMatch($Id,'^[0-9]{8}-[0-9]{6}-[0-9a-fA-F]{8}$'))
}

function Get-StreetAdvisoryRestoreLearnerStateRoot {
    param(
        [AllowEmptyString()][string]$HomeRoot='',
        [AllowEmptyString()][string]$ScopeKey='',
        [Nullable[bool]]$UsesLegacyState=$null
    )
    $homePath=if([string]::IsNullOrWhiteSpace($HomeRoot)){Get-StreetAdvisoryHome}else{[System.IO.Path]::GetFullPath($HomeRoot)}
    if($null -ne $UsesLegacyState){
        if([bool]$UsesLegacyState){return $homePath}
        if([string]::IsNullOrWhiteSpace($ScopeKey) -or $ScopeKey -notmatch '^[a-z0-9_-]{1,24}--[a-z0-9_-]{1,24}--[0-9a-f]{16}$'){throw 'Restore point learner scope key is invalid.'}
        return [System.IO.Path]::GetFullPath((Join-Path (Join-Path $homePath 'learner-scopes') $ScopeKey))
    }
    if([string]::IsNullOrWhiteSpace($HomeRoot) -and (Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue)){
        return [System.IO.Path]::GetFullPath((Get-StreetAdvisoryLearnerScopedStateRoot))
    }
    $learnerConfig=Join-Path $homePath 'config\learner-profile.json'
    $learner=if(Test-Path -LiteralPath $learnerConfig -PathType Leaf){Get-StreetAdvisoryLearnerProfile -ConfigPath $learnerConfig}else{Get-StreetAdvisoryLearnerDefaultProfile}
    if(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner){return $homePath}
    $scope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner
    return [System.IO.Path]::GetFullPath((Join-Path (Join-Path $homePath 'learner-scopes') $scope))
}

function Get-StreetAdvisoryRestoreCandidateMap {
    param(
        [AllowEmptyString()][string]$HomeRoot='',
        [AllowEmptyString()][string]$LearnerStateRoot=''
    )
    $homePath=if([string]::IsNullOrWhiteSpace($HomeRoot)){Get-StreetAdvisoryHome}else{[System.IO.Path]::GetFullPath($HomeRoot)}
    $stateRoot=if([string]::IsNullOrWhiteSpace($LearnerStateRoot)){Get-StreetAdvisoryRestoreLearnerStateRoot -HomeRoot $HomeRoot}else{[System.IO.Path]::GetFullPath($LearnerStateRoot)}
    return [ordered]@{
        'model-profile-r3.json'=(Join-Path $homePath 'config\model-profile-r3.json')
        'learner-profile.json'=(Join-Path $homePath 'config\learner-profile.json')
        'learning-state.json'=(Join-Path $stateRoot 'learning\state.json')
        'lifecycle-index.json'=(Join-Path $stateRoot 'learning\knowledge\lifecycle-index.json')
        'web-source-history.json'=(Join-Path $stateRoot 'learning\web-source-history.json')
    }
}

function Get-StreetAdvisoryRestoreCandidateFiles {
    param([AllowEmptyString()][string]$HomeRoot='')
    $map=Get-StreetAdvisoryRestoreCandidateMap -HomeRoot $HomeRoot
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($name in @('model-profile-r3.json','learner-profile.json','learning-state.json','lifecycle-index.json','web-source-history.json')){
        $rows.Add([pscustomobject]@{Name=$name;Path=[string]$map[$name]})
    }
    return @($rows|ForEach-Object{$_})
}

function Get-StreetAdvisoryRestoreLearnerMetadata {
    param([AllowEmptyString()][string]$HomeRoot='')
    $homePath=if([string]::IsNullOrWhiteSpace($HomeRoot)){Get-StreetAdvisoryHome}else{[System.IO.Path]::GetFullPath($HomeRoot)}
    $learnerConfig=Join-Path $homePath 'config\learner-profile.json'
    $learner=if(Test-Path -LiteralPath $learnerConfig -PathType Leaf){Get-StreetAdvisoryLearnerProfile -ConfigPath $learnerConfig}else{Get-StreetAdvisoryLearnerDefaultProfile}
    $legacy=[bool](Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner)
    $scope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner
    return [pscustomobject][ordered]@{usesLegacyState=$legacy;scopeKey=$scope;agentId=[string]$learner.AgentId;objectiveId=[string]$learner.ObjectiveId}
}

function New-StreetAdvisoryRestorePoint {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Reason,[AllowEmptyString()][string]$HomeRoot='')
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'RESTORE_POINT_ATOMIC_PERSISTENCE_UNAVAILABLE: AtomicFiles.ps1 must be loaded before a restore point is created.'}
    $root=Get-StreetAdvisoryRestoreRoot -HomeRoot $HomeRoot
    New-Item -ItemType Directory -Path $root -Force|Out-Null
    $id=(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8)
    $dir=Join-Path $root $id
    New-Item -ItemType Directory -Path $dir -Force|Out-Null
    $files=New-Object 'System.Collections.Generic.List[object]'
    foreach($row in @(Get-StreetAdvisoryRestoreCandidateFiles -HomeRoot $HomeRoot)){
        if(-not(Test-Path -LiteralPath $row.Path -PathType Leaf)){continue}
        $dest=Join-Path $dir $row.Name
        Copy-Item -LiteralPath $row.Path -Destination $dest -Force -ErrorAction Stop
        $hash=(Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash.ToLowerInvariant()
        $files.Add([pscustomobject][ordered]@{name=[string]$row.Name;sha256=$hash;size=[int64](Get-Item -LiteralPath $dest).Length})
    }
    $learnerState=Get-StreetAdvisoryRestoreLearnerMetadata -HomeRoot $HomeRoot
    $manifest=[pscustomobject][ordered]@{schemaVersion=2;id=$id;createdAt=(Get-Date).ToString('o');reason=$Reason;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;learnerState=$learnerState;files=@($files|ForEach-Object{$_})}
    $manifestPath=Join-Path $dir 'manifest.json'
    Write-StreetJsonAtomic -Path $manifestPath -Object $manifest -Depth 8 -Durable
    return [pscustomobject]@{Id=$id;Path=$dir;ManifestPath=$manifestPath;FileCount=$files.Count}
}

function Get-StreetAdvisoryRestorePoints {
    param([AllowEmptyString()][string]$HomeRoot='')
    if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){throw 'RESTORE_POINT_BOUNDED_READER_UNAVAILABLE: AtomicFiles.ps1 must be loaded before restore-point metadata is read.'}
    $root=Get-StreetAdvisoryRestoreRoot -HomeRoot $HomeRoot
    if(-not(Test-Path -LiteralPath $root -PathType Container)){return @()}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($dir in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue|Sort-Object Name -Descending)){
        if(-not(Test-StreetAdvisoryRestorePointId -Id $dir.Name)){continue}
        $manifest=Join-Path $dir.FullName 'manifest.json'
        if(-not(Test-Path -LiteralPath $manifest -PathType Leaf)){continue}
        try{
            $m=Read-StreetJsonBounded -Path $manifest -MaximumBytes 1048576 -Description 'restore-point manifest'
            if([string]$m.id -ne $dir.Name){continue}
            $rows.Add([pscustomobject]@{Id=[string]$m.id;CreatedAt=[string]$m.createdAt;Reason=[string]$m.reason;Path=$dir.FullName;FileCount=@($m.files).Count})
        }catch{}
    }
    return @($rows|ForEach-Object{$_})
}

function Get-StreetAdvisoryRestoreManifestStateRoot {
    param($Manifest,[string]$RestoreDirectory,[AllowEmptyString()][string]$HomeRoot='')
    if($null -ne $Manifest.learnerState){
        $legacy=$false
        try{$legacy=[bool]$Manifest.learnerState.usesLegacyState}catch{}
        $scope=[string]$Manifest.learnerState.scopeKey
        return Get-StreetAdvisoryRestoreLearnerStateRoot -HomeRoot $HomeRoot -ScopeKey $scope -UsesLegacyState $legacy
    }
    # Schema-1 compatibility: infer learner identity from the saved logical learner
    # profile rather than trusting its old absolute sourcePath fields.
    $savedLearnerPath=Join-Path $RestoreDirectory 'learner-profile.json'
    if(Test-Path -LiteralPath $savedLearnerPath -PathType Leaf){
        try{
            if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){throw 'RESTORE_POINT_BOUNDED_READER_UNAVAILABLE: AtomicFiles.ps1 must be loaded before legacy restore metadata is read.'}
            $savedLearner=Read-StreetJsonBounded -Path $savedLearnerPath -MaximumBytes 1048576 -Description 'saved learner profile in restore point'
            $legacy=[bool](Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $savedLearner)
            $scope=Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $savedLearner
            return Get-StreetAdvisoryRestoreLearnerStateRoot -HomeRoot $HomeRoot -ScopeKey $scope -UsesLegacyState $legacy
        }catch{}
    }
    return Get-StreetAdvisoryRestoreLearnerStateRoot -HomeRoot $HomeRoot
}

function Invoke-StreetAdvisoryAtomicFileCopy {
    param(
        [Parameter(Mandatory=$true)][string]$SourcePath,
        [Parameter(Mandatory=$true)][string]$DestinationPath,
        [AllowEmptyString()][string]$ExpectedSha256=''
    )
    foreach($required in @('New-StreetAtomicSiblingPath','Replace-StreetFileAtomically')){
        if(-not(Get-Command $required -CommandType Function -ErrorAction SilentlyContinue)){throw ('RESTORE_ATOMIC_PERSISTENCE_UNAVAILABLE: required helper is missing: '+$required)}
    }
    if(-not(Test-Path -LiteralPath $SourcePath -PathType Leaf)){throw ('Restore atomic copy source is missing: '+$SourcePath)}
    $parent=Split-Path -Parent $DestinationPath
    if(-not[string]::IsNullOrWhiteSpace($parent)){New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop|Out-Null}
    $expected=if([string]::IsNullOrWhiteSpace($ExpectedSha256)){([string](Get-FileHash -LiteralPath $SourcePath -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()}else{$ExpectedSha256.ToLowerInvariant()}
    $temp=New-StreetAtomicSiblingPath -TargetPath $DestinationPath -Prefix '.restore-' -Extension '.tmp'
    try{
        Copy-Item -LiteralPath $SourcePath -Destination $temp -Force -ErrorAction Stop
        $tempHash=([string](Get-FileHash -LiteralPath $temp -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
        if($tempHash -cne $expected){throw ('RESTORE_ATOMIC_COPY_HASH_MISMATCH: staged copy differs from expected source: '+$DestinationPath)}
        Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $DestinationPath
        $destinationHash=([string](Get-FileHash -LiteralPath $DestinationPath -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
        if($destinationHash -cne $expected){throw ('RESTORE_ATOMIC_COPY_HASH_MISMATCH: committed destination differs from expected source: '+$DestinationPath)}
    }finally{
        if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
    }
    return $expected
}

function Restore-StreetAdvisoryRestorePoint {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Id,[AllowEmptyString()][string]$HomeRoot='')
    if(-not(Test-StreetAdvisoryRestorePointId -Id $Id)){throw 'Restore point ID is invalid.'}
    foreach($required in @('New-StreetAtomicSiblingPath','Replace-StreetFileAtomically','Read-StreetJsonBounded')){if(-not(Get-Command $required -CommandType Function -ErrorAction SilentlyContinue)){throw ('RESTORE_ATOMIC_PERSISTENCE_UNAVAILABLE: required helper is missing: '+$required)}}
    if(Get-Command Get-StreetWorkflowLockOwner -CommandType Function -ErrorAction SilentlyContinue){
        $workflowOwner=Get-StreetWorkflowLockOwner
        if($null -ne $workflowOwner){throw ('Restore refused while a Street Advisory workflow is active: PID='+[string]$workflowOwner.pid+'; mode='+[string]$workflowOwner.mode+'.')}
    }
    $root=Get-StreetAdvisoryRestoreRoot -HomeRoot $HomeRoot
    $dir=Join-Path $root $Id
    $manifestPath=Join-Path $dir 'manifest.json'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ('Restore point not found: '+$Id)}
    $m=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 1048576 -Description 'restore-point manifest'
    if([string]$m.id -ne $Id){throw 'Restore manifest ID does not match its directory.'}
    $stateRoot=Get-StreetAdvisoryRestoreManifestStateRoot -Manifest $m -RestoreDirectory $dir -HomeRoot $HomeRoot
    $candidateMap=Get-StreetAdvisoryRestoreCandidateMap -HomeRoot $HomeRoot -LearnerStateRoot $stateRoot
    $validated=New-Object 'System.Collections.Generic.List[object]'
    $seen=@{}
    foreach($row in @($m.files)){
        $name=[string]$row.name
        if([string]::IsNullOrWhiteSpace($name) -or -not $candidateMap.Contains($name)){throw ('Restore manifest contains an unknown target: '+$name)}
        if($seen.ContainsKey($name)){throw ('Restore manifest contains a duplicate target: '+$name)}
        $seen[$name]=$true
        $source=Join-Path $dir $name
        if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Restore file missing: '+$name)}
        $actualSize=[int64](Get-Item -LiteralPath $source).Length
        if($null -ne $row.size -and [int64]$row.size -ne $actualSize){throw ('Restore size mismatch: '+$name)}
        $hash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
        if($hash -ne ([string]$row.sha256).ToLowerInvariant()){throw ('Restore hash mismatch: '+$name)}
        $validated.Add([pscustomobject]@{Name=$name;Source=$source;Destination=[string]$candidateMap[$name];Sha256=$hash})
    }
    # Only after every file and destination is validated do we create the safety
    # restore point or mutate live state.
    $safety=New-StreetAdvisoryRestorePoint -Reason ('pre-restore '+$Id) -HomeRoot $HomeRoot

    # F67 safeguard: rollback material must never depend on a host TEMP sandbox that
    # portable cleanup is expected to erase. During a portable session, retain any
    # manual-recovery transaction on the USB-authoritative Street state instead.
    $transactionParent=''
    $portableTransaction=$false
    $portableRoot=if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_ROOT)){[System.IO.Path]::GetFullPath([string]$env:STREET_ADVISORY_PORTABLE_ROOT)}else{''}
    if(-not[string]::IsNullOrWhiteSpace($portableRoot)){
        $homePath=if([string]::IsNullOrWhiteSpace($HomeRoot)){[System.IO.Path]::GetFullPath((Get-StreetAdvisoryHome))}else{[System.IO.Path]::GetFullPath($HomeRoot)}
        if(Get-Command Assert-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPathWithinRoot -Root $portableRoot -Path $homePath -Description 'portable restore-state root')}
        $transactionParent=[System.IO.Path]::GetFullPath((Join-Path $homePath 'restore-recovery-transactions'))
        if(Get-Command Assert-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPathWithinRoot -Root $portableRoot -Path $transactionParent -Description 'portable restore-recovery root')}
        New-Item -ItemType Directory -Path $transactionParent -Force -ErrorAction Stop|Out-Null
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $transactionParent -Description 'portable restore-recovery root')}
        $portableTransaction=$true
    }else{
        $transactionParent=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    }
    $transactionId=[guid]::NewGuid().ToString('N')
    $transactionDir=[System.IO.Path]::GetFullPath((Join-Path $transactionParent ('StreetAdvisory-Restore-'+$transactionId)))
    if(Test-Path -LiteralPath $transactionDir){throw ('RESTORE_TRANSACTION_SLOT_OCCUPIED: '+$transactionDir)}
    New-Item -ItemType Directory -Path $transactionDir -ErrorAction Stop|Out-Null
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $transactionDir -Description 'restore transaction directory')}
    $before=New-Object 'System.Collections.Generic.List[object]'
    $preserveTransaction=$false
    try{
        foreach($item in @($validated|ForEach-Object{$_})){
            $existed=Test-Path -LiteralPath $item.Destination -PathType Leaf
            $backup='';$backupSha=''
            if($existed){
                $liveSha=([string](Get-FileHash -LiteralPath $item.Destination -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
                $backup=Join-Path $transactionDir $item.Name
                Copy-Item -LiteralPath $item.Destination -Destination $backup -Force -ErrorAction Stop
                $backupSha=([string](Get-FileHash -LiteralPath $backup -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
                if($backupSha -cne $liveSha){throw ('RESTORE_BACKUP_HASH_MISMATCH: transaction backup differs from live state: '+[string]$item.Destination)}
            }
            $before.Add([pscustomobject]@{Destination=$item.Destination;Existed=$existed;Backup=$backup;Sha256=$backupSha})
        }
        foreach($item in @($validated|ForEach-Object{$_})){
            [void](Invoke-StreetAdvisoryAtomicFileCopy -SourcePath $item.Source -DestinationPath $item.Destination -ExpectedSha256 ([string]$item.Sha256))
        }
    }catch{
        $restoreError=$_.Exception.Message
        $rollbackErrors=New-Object 'System.Collections.Generic.List[string]'
        foreach($prior in @($before|ForEach-Object{$_})){
            try{
                if([bool]$prior.Existed -and -not[string]::IsNullOrWhiteSpace([string]$prior.Backup)){[void](Invoke-StreetAdvisoryAtomicFileCopy -SourcePath $prior.Backup -DestinationPath $prior.Destination -ExpectedSha256 ([string]$prior.Sha256))}
                elseif(-not[bool]$prior.Existed -and (Test-Path -LiteralPath $prior.Destination -PathType Leaf)){Remove-Item -LiteralPath $prior.Destination -Force -ErrorAction Stop}
            }catch{$rollbackErrors.Add(([string]$prior.Destination+': '+$_.Exception.Message))}
        }
        if($rollbackErrors.Count -gt 0){
            $preserveTransaction=$true
            # Safeguard: make retained rollback material self-describing. In portable
            # mode this evidence is on the USB, so host TEMP cleanup cannot erase it.
            $recoveryRecord=[pscustomobject][ordered]@{schemaVersion=1;transactionId=$transactionId;portable=[bool]$portableTransaction;restorePointId=$Id;failedAt=(Get-Date).ToString('o');restoreError=$restoreError;rollbackErrors=@($rollbackErrors|ForEach-Object{$_});files=@($before|ForEach-Object{[pscustomobject]@{destination=[string]$_.Destination;existed=[bool]$_.Existed;backup=[string]$_.Backup;sha256=[string]$_.Sha256}})}
            $recoveryPath=Join-Path $transactionDir 'RECOVERY.json'
            if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'RESTORE_RECOVERY_EVIDENCE_ATOMIC_PERSISTENCE_UNAVAILABLE: refusing to retain rollback evidence non-atomically.'}
            Write-StreetJsonAtomic -Path $recoveryPath -Object $recoveryRecord -Depth 8 -Durable
            throw ('Restore failed: '+$restoreError+'. Rollback also failed for: '+(@($rollbackErrors|ForEach-Object{$_}) -join '; ')+'. Manual recovery material was retained at '+$transactionDir)
        }
        throw ('Restore failed and the prior live files were restored: '+$restoreError)
    }finally{
        if(-not $preserveTransaction){
            if(Test-Path -LiteralPath $transactionDir -PathType Container){
                if(Get-Command Remove-StreetDirectoryTreeLongPathSafe -CommandType Function -ErrorAction SilentlyContinue){[void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $transactionParent -Target $transactionDir -Description 'restore transaction cleanup')}else{Remove-Item -LiteralPath $transactionDir -Recurse -Force -ErrorAction Stop}
            }
            if(Test-Path -LiteralPath $transactionDir){throw ('RESTORE_TRANSACTION_CLEANUP_FAILED: '+$transactionDir)}
        }
    }
    return [pscustomobject]@{Success=$true;RestoredId=$Id;SafetyRestorePoint=[string]$safety.Id;FileCount=$validated.Count}
}
