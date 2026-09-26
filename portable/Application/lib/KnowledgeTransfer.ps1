if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'AtomicFiles.ps1')}
if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Assert-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'PathCompat.ps1')}
if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'KNOWLEDGE_TRANSFER_ATOMIC_PERSISTENCE_UNAVAILABLE'}
if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Assert-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue)){throw 'KNOWLEDGE_TRANSFER_PATH_GUARD_UNAVAILABLE'}

function Remove-StreetKnowledgeTransferTempTree {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Container)){return}
    $tempRoot=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $candidate=[System.IO.Path]::GetFullPath($Path)
    [void](Assert-StreetPathWithinRoot -Root $tempRoot -Path $candidate -Description 'knowledge-transfer temp cleanup')
    $leaf=Split-Path -Leaf $candidate
    if($leaf -notmatch '^StreetKnowledge(Export|Import)-[0-9a-fA-F]{32}$'){throw ('KNOWLEDGE_TRANSFER_TEMP_OWNERSHIP_AMBIGUOUS: '+$candidate)}
    [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $tempRoot -Target $candidate -Description 'knowledge-transfer temp cleanup')
    Remove-Item -LiteralPath $candidate -Recurse -Force -ErrorAction Stop
}

function Remove-StreetKnowledgeTransferOwnedArchive {
    param(
        [Parameter(Mandatory=$true)][string]$ImportsRoot,
        [Parameter(Mandatory=$true)][string]$ArchiveRoot
    )
    if(-not(Test-Path -LiteralPath $ArchiveRoot -PathType Container)){return}
    $root=[System.IO.Path]::GetFullPath($ImportsRoot)
    $candidate=[System.IO.Path]::GetFullPath($ArchiveRoot)
    [void](Assert-StreetPathWithinRoot -Root $root -Path $candidate -Description 'knowledge-transfer import archive cleanup')
    $leaf=Split-Path -Leaf $candidate
    if($leaf -notmatch '^[0-9a-f]{64}$'){throw ('KNOWLEDGE_TRANSFER_ARCHIVE_OWNERSHIP_AMBIGUOUS: '+$candidate)}
    # Safeguard: prevents recursive traversal through a reparse point or foreign archive path.
    [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $root -Target $candidate -Description 'knowledge-transfer import archive cleanup')
    Remove-Item -LiteralPath $candidate -Recurse -Force -ErrorAction Stop
}

function Get-StreetKnowledgeTransferSha256Text {
    param([AllowEmptyString()][string]$Text='')
    $bytes=[System.Text.Encoding]::UTF8.GetBytes([string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$digest=$sha.ComputeHash($bytes)}finally{$sha.Dispose()}
    return ([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant()
}

function Get-StreetKnowledgeTransferFileSha256 {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Knowledge-transfer file is missing: '+$Path)}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-StreetKnowledgeTransferProfileIdentity {
    param($LearnerProfile=$null)
    $learner=if($null -ne $LearnerProfile){$LearnerProfile}elseif(Get-Command Get-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerProfile}else{throw 'Learner profile is required for knowledge transfer.'}
    $learnerId=([string]$learner.AgentId).Trim().ToLowerInvariant()
    $objectiveId=([string]$learner.ObjectiveId).Trim().ToLowerInvariant()
    if($learnerId -notmatch '^[a-z0-9][a-z0-9_-]{0,47}$'){throw 'Knowledge-transfer learnerId is invalid.'}
    if($objectiveId -notmatch '^[a-z0-9][a-z0-9-]{2,79}$'){throw 'Knowledge-transfer objectiveId is invalid.'}
    $scope=if(Get-Command Get-StreetAdvisoryLearnerStateScopeKey -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerStateScopeKey -LearnerProfile $learner}else{$learnerId+'--'+$objectiveId}
    return [pscustomobject]@{Learner=$learner;LearnerId=$learnerId;ObjectiveId=$objectiveId;LearnerScope=[string]$scope}
}

function Get-StreetKnowledgeTransferRoots {
    param(
        $LearnerProfile=$null,
        [AllowEmptyString()][string]$HomeRoot='',
        [AllowEmptyString()][string]$RecordsRoot=''
    )
    $identity=Get-StreetKnowledgeTransferProfileIdentity -LearnerProfile $LearnerProfile
    $portableRoot=([string]$HomeRoot).Trim()
    if([string]::IsNullOrWhiteSpace($portableRoot)){
        if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){$portableRoot=Get-StreetAdvisoryHome}else{throw 'HomeRoot is required when Get-StreetAdvisoryHome is unavailable.'}
    }
    $portableRoot=[System.IO.Path]::GetFullPath($portableRoot)
    $learnerRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){
        if([string]::IsNullOrWhiteSpace([string]$HomeRoot)){Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $identity.Learner}
        else{
            $usesLegacy=if(Get-Command Test-StreetAdvisoryLearnerUsesLegacyState -CommandType Function -ErrorAction SilentlyContinue){Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $identity.Learner}else{([string]$identity.LearnerId -eq 'street' -and [string]$identity.ObjectiveId -eq 'law-firm-pricing-profitability')}
            if($usesLegacy){$portableRoot}else{Join-Path (Join-Path $portableRoot 'learner-scopes') ([string]$identity.LearnerScope)}
        }
    }else{$portableRoot}
    $learnerRoot=[System.IO.Path]::GetFullPath($learnerRoot)
    $expectedRecords=[System.IO.Path]::GetFullPath((Join-Path $learnerRoot 'learning\knowledge\records'))
    $records=([string]$RecordsRoot).Trim()
    if([string]::IsNullOrWhiteSpace($records)){$records=$expectedRecords}else{$records=[System.IO.Path]::GetFullPath($records)}
    if(-not $records.Equals($expectedRecords,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Knowledge-transfer RecordsRoot does not match the active learner/objective store. Expected '+$expectedRecords+' but received '+$records)}
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){
        [void](Assert-StreetNoReparsePointAncestors -Path $portableRoot -AllowMissingLeaf -Description 'knowledge-transfer home root')
        [void](Assert-StreetNoReparsePointAncestors -Path $records -AllowMissingLeaf -Description 'knowledge-transfer records root')
    }
    return [pscustomobject]@{
        Identity=$identity
        HomeRoot=$portableRoot
        LearnerRoot=$learnerRoot
        RecordsRoot=$records
        KnowledgeRoot=(Join-Path $learnerRoot 'learning\knowledge')
        LifecycleIndex=(Join-Path $learnerRoot 'learning\knowledge\lifecycle-index.json')
        ImportsRoot=(Join-Path $learnerRoot 'learning\knowledge\imports')
        ConflictsRoot=(Join-Path $learnerRoot 'learning\knowledge\merge-conflicts')
        LearningRoot=(Join-Path $learnerRoot 'learning')
        DropboxRoot=(Join-Path $learnerRoot 'document-dropbox')
    }
}

function Assert-StreetKnowledgeTransferSafeEntryPath {
    param([Parameter(Mandatory=$true)][string]$RelativePath)
    $value=([string]$RelativePath).Trim().Replace('\','/')
    if([string]::IsNullOrWhiteSpace($value) -or $value.StartsWith('/') -or $value -match '^[A-Za-z]:' -or $value -match '(^|/)\.\.(/|$)'){throw ('Unsafe knowledge-transfer path: '+$RelativePath)}
    if($value -eq 'manifest.json'){return $value}
    if($value -match '^records/[0-9a-f]{64}\.json$'){return $value}
    if($value -match '^artifacts/[0-9a-f]{64}/[A-Za-z0-9._-]{1,120}$'){return $value}
    throw ('Unexpected knowledge-transfer path: '+$RelativePath)
}

function Get-StreetKnowledgeTransferSafeFileName {
    param([Parameter(Mandatory=$true)][string]$Name)
    $safe=[regex]::Replace(([System.IO.Path]::GetFileName($Name)),'[^A-Za-z0-9._-]','_').Trim([char[]]@(' ','.','_'))
    if([string]::IsNullOrWhiteSpace($safe)){$safe='artifact.bin'}
    if($safe.Length -gt 120){$safe=$safe.Substring($safe.Length-120)}
    return $safe
}

function Resolve-StreetKnowledgeHomeReference {
    param([Parameter(Mandatory=$true)][string]$Reference,[Parameter(Mandatory=$true)][string]$HomeRoot)
    $value=([string]$Reference).Trim()
    if($value -notmatch '^(?i)home:/'){return ''}
    $relative=$value.Substring(6).TrimStart('/').Replace('/',[System.IO.Path]::DirectorySeparatorChar)
    if([string]::IsNullOrWhiteSpace($relative)){return ''}
    if($relative -match '(^|[\\/])\.\.([\\/]|$)' -or [System.IO.Path]::IsPathRooted($relative)){throw ('Unsafe home reference in knowledge capsule: '+$Reference)}
    $homeFull=[System.IO.Path]::GetFullPath($HomeRoot)
    $candidate=[System.IO.Path]::GetFullPath((Join-Path $homeFull $relative))
    $prefix=$homeFull.TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))+[System.IO.Path]::DirectorySeparatorChar
    if(-not $candidate.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Knowledge home reference escaped STREET_ADVISORY_HOME: '+$Reference)}
    return $candidate
}

function Test-StreetKnowledgeTransferRuntimeStateName {
    param([Parameter(Mandatory=$true)][string]$Path)
    $name=[System.IO.Path]::GetFileName($Path)
    if($name -ieq 'state.json' -or $name -ieq 'unattended.lock.json' -or $name -ieq 'STOP-UNATTENDED.txt'){return $true}
    if($name -match '(?i)(^|\.)lock(\.json)?$' -or $name -match '(?i)^STOP-.*\.txt$'){return $true}
    return $false
}

function Test-StreetKnowledgeTransferDurableHomePath {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Roots)
    $full=[System.IO.Path]::GetFullPath($Path)
    if(Test-StreetKnowledgeTransferRuntimeStateName -Path $full){return $false}
    foreach($blocked in @($Roots.ImportsRoot,$Roots.ConflictsRoot)){
        $blockedFull=[System.IO.Path]::GetFullPath($blocked).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
        if($full.Equals($blockedFull,[System.StringComparison]::OrdinalIgnoreCase) -or $full.StartsWith($blockedFull+[System.IO.Path]::DirectorySeparatorChar,[System.StringComparison]::OrdinalIgnoreCase)){return $false}
    }
    foreach($allowed in @($Roots.LearningRoot,$Roots.DropboxRoot)){
        $allowedFull=[System.IO.Path]::GetFullPath($allowed).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
        if($full.Equals($allowedFull,[System.StringComparison]::OrdinalIgnoreCase) -or $full.StartsWith($allowedFull+[System.IO.Path]::DirectorySeparatorChar,[System.StringComparison]::OrdinalIgnoreCase)){return $true}
    }
    return $false
}

function Get-StreetKnowledgeTransferArtifactReferences {
    param([Parameter(Mandatory=$true)]$Capsule)
    $refs=New-Object 'System.Collections.Generic.List[string]'
    if($null -ne $Capsule.core -and $null -ne $Capsule.core.PSObject.Properties['evidence']){
        foreach($item in @($Capsule.core.evidence)){$value=([string]$item).Trim();if($value -match '^(?i)home:/' -and -not $refs.Contains($value)){$refs.Add($value)}}
    }
    if($null -ne $Capsule.provenance){
        foreach($name in @('normalizedRecordPath','rawArtifactPath')){
            if($null -ne $Capsule.provenance.PSObject.Properties[$name]){$value=([string]$Capsule.provenance.$name).Trim();if($value -match '^(?i)home:/' -and -not $refs.Contains($value)){$refs.Add($value)}}
        }
    }
    return @($refs|ForEach-Object{$_})
}

function Get-StreetKnowledgeTransferBundleId {
    param([Parameter(Mandatory=$true)]$Identity,[Parameter(Mandatory=$true)]$RecordEntries,[Parameter(Mandatory=$true)]$ArtifactEntries,[object[]]$LifecycleEntries=@())
    $recordHashes=@($RecordEntries|ForEach-Object{[string]$_.contentHash}|Sort-Object)
    $artifactRows=@($ArtifactEntries|ForEach-Object{([string]$_.sha256+'|'+[string]$_.sourceRef)}|Sort-Object)
    $seed=([string]$Identity.LearnerId)+"`n"+([string]$Identity.ObjectiveId)+"`n"+([string]$Identity.LearnerScope)+"`nRECORDS`n"+($recordHashes -join "`n")+"`nARTIFACTS`n"+($artifactRows -join "`n")
    $lifeRows=@($LifecycleEntries|ForEach-Object{([string]$_.capsuleId+'|'+[string]$_.classification+'|'+[string]$_.retrievalState+'|'+[string]$_.supersededBy)}|Sort-Object)
    if($lifeRows.Count -gt 0){$seed += "`nLIFECYCLE`n"+($lifeRows -join "`n")}
    return Get-StreetKnowledgeTransferSha256Text -Text $seed
}

function Export-StreetKnowledgeBundle {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$DestinationPath,
        $LearnerProfile=$null,
        [AllowEmptyString()][string]$HomeRoot='',
        [AllowEmptyString()][string]$RecordsRoot='',
        [switch]$Force
    )
    foreach($fn in @('Read-StreetKnowledgeCapsule','Test-StreetKnowledgeCapsule')){if(-not(Get-Command $fn -CommandType Function -ErrorAction SilentlyContinue)){throw 'ArtifactRecord.ps1 must be loaded before knowledge export.'}}
    $roots=Get-StreetKnowledgeTransferRoots -LearnerProfile $LearnerProfile -HomeRoot $HomeRoot -RecordsRoot $RecordsRoot
    $destination=[System.IO.Path]::GetFullPath($DestinationPath)
    if([System.IO.Path]::GetExtension($destination) -ine '.zip'){$destination=$destination+'.zip'}
    $parent=Split-Path -Parent $destination;if([string]::IsNullOrWhiteSpace($parent)){$parent=(Get-Location).Path}
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description 'knowledge export destination')}
    New-Item -ItemType Directory -Path $parent -Force|Out-Null
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -Description 'knowledge export destination')}
    if(Test-Path -LiteralPath $destination){if(-not $Force){throw ('Knowledge export already exists: '+$destination)}}
    # Build and validate the replacement first; an existing export is left untouched until replacement bundle is fully built.
    $stageRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetKnowledgeExport-'+[guid]::NewGuid().ToString('N'))
    $recordStage=Join-Path $stageRoot 'records';$artifactStage=Join-Path $stageRoot 'artifacts'
    New-Item -ItemType Directory -Path $recordStage,$artifactStage -Force|Out-Null
    try{
        $recordEntries=New-Object 'System.Collections.Generic.List[object]'
        $artifactMap=@{}
        if(Test-Path -LiteralPath $roots.RecordsRoot -PathType Container){
            foreach($file in @(Get-ChildItem -LiteralPath $roots.RecordsRoot -File -Filter '*.json' -ErrorAction Stop|Sort-Object Name)){
                if($file.Name -notmatch '^[0-9a-f]{64}\.json$'){continue}
                $capsule=Read-StreetKnowledgeCapsule -Path $file.FullName
                if([string]$capsule.capsuleId -ne [System.IO.Path]::GetFileNameWithoutExtension($file.Name).ToLowerInvariant()){throw ('Knowledge capsule filename does not match capsuleId: '+$file.FullName)}
                if([string]$capsule.learnerId -ne [string]$roots.Identity.LearnerId -or [string]$capsule.objectiveId -ne [string]$roots.Identity.ObjectiveId -or [string]$capsule.learnerScope -ne [string]$roots.Identity.LearnerScope){throw ('Foreign learner/objective capsule found in active records root: '+$file.FullName)}
                $relative='records/'+$file.Name;[void](Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath $relative)
                $target=Join-Path $recordStage $file.Name;Copy-Item -LiteralPath $file.FullName -Destination $target -Force
                $recordEntries.Add([pscustomobject][ordered]@{path=$relative;capsuleId=[string]$capsule.capsuleId;contentHash=[string]$capsule.contentHash;integrityHash=[string]$capsule.integrityHash;sha256=(Get-StreetKnowledgeTransferFileSha256 -Path $target)})
                foreach($sourceRef in @(Get-StreetKnowledgeTransferArtifactReferences -Capsule $capsule)){
                    $sourcePath=Resolve-StreetKnowledgeHomeReference -Reference $sourceRef -HomeRoot $roots.HomeRoot
                    if([string]::IsNullOrWhiteSpace($sourcePath) -or -not(Test-Path -LiteralPath $sourcePath -PathType Leaf)){continue}
                    if(-not(Test-StreetKnowledgeTransferDurableHomePath -Path $sourcePath -Roots $roots)){continue}
                    if(Get-Command Assert-StreetNoReparsePointPath -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointPath -Root $roots.HomeRoot -Path $sourcePath -Description 'knowledge transfer artifact')}
                    $sha=Get-StreetKnowledgeTransferFileSha256 -Path $sourcePath
                    $key=$sha+'|'+$sourceRef.ToLowerInvariant();if($artifactMap.ContainsKey($key)){continue}
                    $safeName=Get-StreetKnowledgeTransferSafeFileName -Name ([System.IO.Path]::GetFileName($sourcePath))
                    $relativeArtifact='artifacts/'+$sha+'/'+$safeName;[void](Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath $relativeArtifact)
                    $artifactDir=Join-Path $artifactStage $sha;New-Item -ItemType Directory -Path $artifactDir -Force|Out-Null
                    $artifactTarget=Join-Path $artifactDir $safeName
                    if(-not(Test-Path -LiteralPath $artifactTarget -PathType Leaf)){Copy-Item -LiteralPath $sourcePath -Destination $artifactTarget -Force}
                    $entry=[pscustomobject][ordered]@{sourceRef=$sourceRef;path=$relativeArtifact;sha256=$sha;size=[int64](Get-Item -LiteralPath $sourcePath).Length}
                    $artifactMap[$key]=$entry
                }
            }
        }
        $artifactEntries=@($artifactMap.Values|Sort-Object -Property path,sourceRef)
        $recordIds=@($recordEntries|ForEach-Object{[string]$_.capsuleId})
        $lifecycleEntries=@()
        if(Get-Command Get-StreetKnowledgeLifecycleTransferEntries -CommandType Function -ErrorAction SilentlyContinue){
            try{$lifecycleEntries=@(Get-StreetKnowledgeLifecycleTransferEntries -CapsuleIds $recordIds -LearnerProfile $roots.Identity.Learner)}catch{throw ('Knowledge lifecycle metadata could not be exported safely: '+$_.Exception.Message)}
        }
        $bundleId=Get-StreetKnowledgeTransferBundleId -Identity $roots.Identity -RecordEntries @($recordEntries|ForEach-Object{$_}) -ArtifactEntries $artifactEntries -LifecycleEntries $lifecycleEntries
        $manifest=[pscustomobject][ordered]@{
            schemaVersion=2
            bundleType='street-advisory-knowledge-bundle'
            bundleId=$bundleId
            createdAt=(Get-Date).ToString('o')
            learnerId=[string]$roots.Identity.LearnerId
            objectiveId=[string]$roots.Identity.ObjectiveId
            learnerScope=[string]$roots.Identity.LearnerScope
            recordCount=[int]$recordEntries.Count
            artifactCount=[int]$artifactEntries.Count
            lifecycleEntryCount=[int]$lifecycleEntries.Count
            records=@($recordEntries|ForEach-Object{$_})
            artifacts=$artifactEntries
            lifecycleEntries=$lifecycleEntries
        }
        $manifestPath=Join-Path $stageRoot 'manifest.json';[System.IO.File]::WriteAllText($manifestPath,(($manifest|ConvertTo-Json -Depth 16)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $tempZip=Join-Path $parent ('.'+[System.IO.Path]::GetFileName($destination)+'.'+[guid]::NewGuid().ToString('N')+'.tmp')
        try{
            [System.IO.Compression.ZipFile]::CreateFromDirectory($stageRoot,$tempZip,[System.IO.Compression.CompressionLevel]::Optimal,$false)
            if(Get-Command Replace-StreetFileAtomically -CommandType Function -ErrorAction SilentlyContinue){
                Replace-StreetFileAtomically -SourceTempPath $tempZip -DestinationPath $destination
            }elseif(Test-Path -LiteralPath $destination -PathType Leaf){
                [System.IO.File]::Copy($tempZip,$destination,$true);Remove-Item -LiteralPath $tempZip -Force
            }else{[System.IO.File]::Move($tempZip,$destination)}
        }finally{Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue}
        return [pscustomobject]@{Success=$true;BundlePath=$destination;BundleId=$bundleId;RecordCount=[int]$recordEntries.Count;ArtifactCount=[int]$artifactEntries.Count;LifecycleEntryCount=[int]$lifecycleEntries.Count}
    }finally{try{Remove-StreetKnowledgeTransferTempTree -Path $stageRoot}catch{Write-Warning ('Knowledge export temp cleanup retained for inspection: '+$_.Exception.Message)}}
}

function Expand-StreetKnowledgeBundleValidated {
    param([Parameter(Mandatory=$true)][string]$BundlePath,$LearnerProfile=$null)
    foreach($fn in @('Read-StreetKnowledgeCapsule','Test-StreetKnowledgeCapsule')){if(-not(Get-Command $fn -CommandType Function -ErrorAction SilentlyContinue)){throw 'ArtifactRecord.ps1 must be loaded before knowledge bundle validation.'}}
    $identity=Get-StreetKnowledgeTransferProfileIdentity -LearnerProfile $LearnerProfile
    $bundle=[System.IO.Path]::GetFullPath($BundlePath)
    if(-not(Test-Path -LiteralPath $bundle -PathType Leaf)){throw ('Knowledge bundle is missing: '+$bundle)}
    $bundleItem=Get-Item -LiteralPath $bundle -Force -ErrorAction Stop;if(($bundleItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Knowledge bundle cannot be a reparse point/symlink.'}
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $tempRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetKnowledgeImport-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $tempRoot -Force|Out-Null
    try{
        $archive=[System.IO.Compression.ZipFile]::OpenRead($bundle)
        try{
            $seen=@{};$total=[int64]0
            foreach($entry in @($archive.Entries)){
                $name=[string]$entry.FullName
                if($name.EndsWith('/')){continue}
                $relative=Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath $name
                $caseKey=$relative.ToLowerInvariant();if($seen.ContainsKey($caseKey)){throw ('Duplicate/case-colliding bundle path: '+$relative)};$seen[$caseKey]=$true
                $total += [int64]$entry.Length;if($total -gt 68719476736){throw 'Knowledge bundle exceeds the 64 GiB uncompressed safety ceiling.'}
                $destination=[System.IO.Path]::GetFullPath((Join-Path $tempRoot ($relative.Replace('/',[System.IO.Path]::DirectorySeparatorChar))))
                $prefix=$tempRoot.TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))+[System.IO.Path]::DirectorySeparatorChar
                if(-not $destination.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ('Bundle entry escaped extraction root: '+$relative)}
                $dir=Split-Path -Parent $destination;if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
                $inStream=$entry.Open();try{$outStream=New-Object System.IO.FileStream($destination,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::None);try{$inStream.CopyTo($outStream)}finally{$outStream.Dispose()}}finally{$inStream.Dispose()}
            }
        }finally{$archive.Dispose()}
        $manifestPath=Join-Path $tempRoot 'manifest.json';if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'Knowledge bundle manifest.json is missing.'}
        try{$manifest=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 33554432 -Description 'knowledge-transfer bundle manifest'}catch{throw ('Knowledge bundle manifest is invalid JSON: '+$_.Exception.Message)}
        if([int]$manifest.schemaVersion -notin @(1,2) -or [string]$manifest.bundleType -ne 'street-advisory-knowledge-bundle'){throw 'Knowledge bundle type/schema is unsupported.'}
        if([string]$manifest.bundleId -notmatch '^[0-9a-f]{64}$'){throw 'Knowledge bundleId is invalid.'}
        if([string]$manifest.learnerId -ne [string]$identity.LearnerId -or [string]$manifest.objectiveId -ne [string]$identity.ObjectiveId -or [string]$manifest.learnerScope -ne [string]$identity.LearnerScope){throw ('Knowledge bundle learner/objective identity does not match the target learner. Bundle='+[string]$manifest.learnerId+'/'+[string]$manifest.objectiveId+' target='+[string]$identity.LearnerId+'/'+[string]$identity.ObjectiveId)}
        $recordEntries=@($manifest.records);$artifactEntries=@($manifest.artifacts);$lifecycleEntries=@()
        if([int]$manifest.schemaVersion -ge 2){$lifecycleEntries=@($manifest.lifecycleEntries);if([int]$manifest.lifecycleEntryCount -ne $lifecycleEntries.Count){throw 'Knowledge bundle lifecycle count does not match the lifecycle entry list.'}}
        if([int]$manifest.recordCount -ne $recordEntries.Count -or [int]$manifest.artifactCount -ne $artifactEntries.Count){throw 'Knowledge bundle manifest counts do not match the entry lists.'}
        $expectedPaths=@{'manifest.json'=$true}
        foreach($row in $recordEntries){
            $relative=Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath ([string]$row.path)
            $key=$relative.ToLowerInvariant()
            if($expectedPaths.ContainsKey($key)){throw ('Knowledge bundle manifest contains duplicate/case-colliding paths: '+$relative)}
            $expectedPaths[$key]=$true
        }
        foreach($row in $artifactEntries){
            $relative=Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath ([string]$row.path)
            $key=$relative.ToLowerInvariant()
            if($expectedPaths.ContainsKey($key)){throw ('Knowledge bundle manifest contains duplicate/case-colliding paths: '+$relative)}
            $expectedPaths[$key]=$true
        }
        foreach($key in @($seen.Keys)){if(-not $expectedPaths.ContainsKey([string]$key)){throw ('Knowledge bundle contains an unmanifested entry: '+[string]$key)}}
        foreach($key in @($expectedPaths.Keys)){if(-not $seen.ContainsKey([string]$key)){throw ('Knowledge bundle manifest references a missing entry: '+[string]$key)}}
        $validated=New-Object 'System.Collections.Generic.List[object]'
        foreach($row in $recordEntries){
            $relative=Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath ([string]$row.path)
            $full=Join-Path $tempRoot ($relative.Replace('/',[System.IO.Path]::DirectorySeparatorChar))
            if((Get-StreetKnowledgeTransferFileSha256 -Path $full) -ne ([string]$row.sha256).ToLowerInvariant()){throw ('Knowledge bundle record file hash mismatch: '+$relative)}
            $capsule=Read-StreetKnowledgeCapsule -Path $full
            if([string]$capsule.capsuleId -ne [string]$row.capsuleId -or [string]$capsule.contentHash -ne [string]$row.contentHash -or [string]$capsule.integrityHash -ne [string]$row.integrityHash){throw ('Knowledge bundle record manifest mismatch: '+$relative)}
            if([string]$capsule.learnerId -ne [string]$identity.LearnerId -or [string]$capsule.objectiveId -ne [string]$identity.ObjectiveId -or [string]$capsule.learnerScope -ne [string]$identity.LearnerScope){throw ('Foreign learner/objective capsule inside bundle: '+$relative)}
            $validated.Add([pscustomobject]@{Path=$full;Capsule=$capsule})
        }
        foreach($row in $artifactEntries){
            $relative=Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath ([string]$row.path)
            $full=Join-Path $tempRoot ($relative.Replace('/',[System.IO.Path]::DirectorySeparatorChar))
            if((Get-StreetKnowledgeTransferFileSha256 -Path $full) -ne ([string]$row.sha256).ToLowerInvariant()){throw ('Knowledge bundle artifact hash mismatch: '+$relative)}
            if([int64](Get-Item -LiteralPath $full).Length -ne [int64]$row.size){throw ('Knowledge bundle artifact size mismatch: '+$relative)}
        }
        $recordIdSet=@{};foreach($row in $recordEntries){$recordIdSet[([string]$row.capsuleId).ToLowerInvariant()]=$true}
        foreach($life in $lifecycleEntries){
            $id=([string]$life.capsuleId).Trim().ToLowerInvariant()
            if($id -notmatch '^[0-9a-f]{64}$' -or -not $recordIdSet.ContainsKey($id)){throw ('Knowledge bundle lifecycle metadata references a record outside the bundle: '+$id)}
            if([string]$life.classification -notin @('FOUNDATIONAL','CURRENT','TIME_SENSITIVE','HYPOTHESIS')){throw ('Knowledge bundle lifecycle classification is invalid: '+$id)}
            if([string]$life.retrievalState -notin @('ACTIVE','CAUTION','SUPERSEDED','RETIRED')){throw ('Knowledge bundle lifecycle retrieval state is invalid: '+$id)}
            $sup=([string]$life.supersededBy).Trim().ToLowerInvariant()
            if([string]$life.retrievalState -eq 'SUPERSEDED' -and ($sup -notmatch '^[0-9a-f]{64}$' -or -not $recordIdSet.ContainsKey($sup))){throw ('Knowledge bundle SUPERSEDED lifecycle metadata lacks its replacement record: '+$id)}
        }
        $recomputedId=Get-StreetKnowledgeTransferBundleId -Identity $identity -RecordEntries $recordEntries -ArtifactEntries $artifactEntries -LifecycleEntries $lifecycleEntries
        if([string]$manifest.bundleId -ne $recomputedId){throw 'Knowledge bundleId does not match bundle semantic contents.'}
        return [pscustomobject]@{TempRoot=$tempRoot;Manifest=$manifest;Records=@($validated|ForEach-Object{$_});Artifacts=$artifactEntries;LifecycleEntries=$lifecycleEntries;Identity=$identity}
    }catch{try{Remove-StreetKnowledgeTransferTempTree -Path $tempRoot}catch{Write-Warning ('Knowledge import temp cleanup retained for inspection: '+$_.Exception.Message)};throw}
}

function Test-StreetKnowledgeBundle {
    param([Parameter(Mandatory=$true)][string]$BundlePath,$LearnerProfile=$null)
    $expanded=$null
    try{$expanded=Expand-StreetKnowledgeBundleValidated -BundlePath $BundlePath -LearnerProfile $LearnerProfile;return [pscustomobject]@{Success=$true;BundleId=[string]$expanded.Manifest.bundleId;RecordCount=@($expanded.Records).Count;ArtifactCount=@($expanded.Artifacts).Count;LifecycleEntryCount=@($expanded.LifecycleEntries).Count;Errors=@()}}
    catch{return [pscustomobject]@{Success=$false;BundleId='';RecordCount=0;ArtifactCount=0;Errors=@($_.Exception.Message)}}
    finally{if($null -ne $expanded){try{Remove-StreetKnowledgeTransferTempTree -Path ([string]$expanded.TempRoot)}catch{Write-Warning ('Knowledge transfer temp cleanup retained for inspection: '+$_.Exception.Message)}}}
}

function Get-StreetKnowledgeConflictKey {
    param([Parameter(Mandatory=$true)]$Capsule)
    $question=[regex]::Replace(([string]$Capsule.core.question).Trim().ToLowerInvariant(),'\s+',' ')
    return Get-StreetKnowledgeTransferSha256Text -Text (([string]$Capsule.learnerId)+"`n"+([string]$Capsule.objectiveId)+"`n"+([string]$Capsule.artifactType)+"`n"+$question)
}

function Write-StreetKnowledgeMergeConflict {
    param([Parameter(Mandatory=$true)][string]$ConflictRoot,[Parameter(Mandatory=$true)][string]$BundleId,[Parameter(Mandatory=$true)]$Capsule,[Parameter(Mandatory=$true)][string[]]$CapsuleIds)
    New-Item -ItemType Directory -Path $ConflictRoot -Force|Out-Null
    $key=Get-StreetKnowledgeConflictKey -Capsule $Capsule;$path=Join-Path $ConflictRoot ($key+'.json')
    $ids=New-Object 'System.Collections.Generic.List[string]'
    if(Test-Path -LiteralPath $path -PathType Leaf){try{$old=Read-StreetJsonBounded -Path $path -MaximumBytes 16777216 -Description 'knowledge-transfer import index';foreach($id in @($old.capsuleIds)){if([string]$id -match '^[0-9a-f]{64}$' -and -not $ids.Contains([string]$id)){$ids.Add([string]$id)}}}catch{}}
    foreach($id in @($CapsuleIds)){if([string]$id -match '^[0-9a-f]{64}$' -and -not $ids.Contains([string]$id)){$ids.Add([string]$id)}}
    $record=[pscustomobject][ordered]@{schemaVersion=1;status='pending-review';conflictKey=$key;learnerId=[string]$Capsule.learnerId;objectiveId=[string]$Capsule.objectiveId;artifactType=[string]$Capsule.artifactType;question=[string]$Capsule.core.question;capsuleIds=@($ids|Sort-Object);sourceBundleId=$BundleId;updatedAt=(Get-Date).ToString('o');note='Different accepted content for the same learner/objective/artifact/question is preserved side-by-side. Louis/Caine review is required before any future supersession decision.'}
    Write-StreetJsonAtomic -Path $path -Object $record -Depth 12
    return $path
}

function Test-StreetKnowledgeTransferArchiveMatches {
    param([Parameter(Mandatory=$true)][string]$ArchiveRoot,[Parameter(Mandatory=$true)]$Manifest)
    try{
        if(-not(Test-Path -LiteralPath $ArchiveRoot -PathType Container)){return $false}
        $manifestPath=Join-Path $ArchiveRoot 'manifest.json';if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){return $false}
        $existing=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 33554432 -Description 'knowledge-transfer destination manifest'
        if([string]$existing.bundleId -ne [string]$Manifest.bundleId -or [string]$existing.learnerId -ne [string]$Manifest.learnerId -or [string]$existing.objectiveId -ne [string]$Manifest.objectiveId){return $false}
        $existingLife=if([int]$existing.schemaVersion -ge 2){@($existing.lifecycleEntries)}else{@()}
        if([int]$existing.schemaVersion -ge 2 -and [int]$existing.lifecycleEntryCount -ne $existingLife.Count){return $false}
        $existingIdentity=[pscustomobject]@{LearnerId=[string]$existing.learnerId;ObjectiveId=[string]$existing.objectiveId;LearnerScope=[string]$existing.learnerScope}
        $existingComputed=Get-StreetKnowledgeTransferBundleId -Identity $existingIdentity -RecordEntries @($existing.records) -ArtifactEntries @($existing.artifacts) -LifecycleEntries $existingLife
        if([string]$existingComputed -ne [string]$existing.bundleId){return $false}
        foreach($row in @($Manifest.records)){
            $relative=Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath ([string]$row.path)
            $full=Join-Path $ArchiveRoot ($relative.Replace('/',[System.IO.Path]::DirectorySeparatorChar))
            if(-not(Test-Path -LiteralPath $full -PathType Leaf)){return $false}
            if((Get-StreetKnowledgeTransferFileSha256 -Path $full) -ne ([string]$row.sha256).ToLowerInvariant()){return $false}
        }
        foreach($row in @($Manifest.artifacts)){
            $relative=Assert-StreetKnowledgeTransferSafeEntryPath -RelativePath ([string]$row.path)
            $full=Join-Path $ArchiveRoot ($relative.Replace('/',[System.IO.Path]::DirectorySeparatorChar))
            if(-not(Test-Path -LiteralPath $full -PathType Leaf)){return $false}
            if((Get-StreetKnowledgeTransferFileSha256 -Path $full) -ne ([string]$row.sha256).ToLowerInvariant()){return $false}
            if([int64](Get-Item -LiteralPath $full).Length -ne [int64]$row.size){return $false}
        }
        return $true
    }catch{return $false}
}

function Import-StreetKnowledgeBundle {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$BundlePath,
        $LearnerProfile=$null,
        [AllowEmptyString()][string]$HomeRoot='',
        [AllowEmptyString()][string]$RecordsRoot=''
    )
    foreach($fn in @('Read-StreetKnowledgeCapsule','Write-StreetKnowledgeCapsule')){if(-not(Get-Command $fn -CommandType Function -ErrorAction SilentlyContinue)){throw 'ArtifactRecord.ps1 must be loaded before knowledge import.'}}
    $roots=Get-StreetKnowledgeTransferRoots -LearnerProfile $LearnerProfile -HomeRoot $HomeRoot -RecordsRoot $RecordsRoot
    $expanded=$null
    try{
        $expanded=Expand-StreetKnowledgeBundleValidated -BundlePath $BundlePath -LearnerProfile $roots.Identity.Learner
        if(Get-Command New-StreetAdvisoryRestorePoint -CommandType Function -ErrorAction SilentlyContinue){[void](New-StreetAdvisoryRestorePoint -Reason ('knowledge import '+[System.IO.Path]::GetFileName($BundlePath)) -HomeRoot $roots.HomeRoot)}
        # All validation and identity checks are complete before any target record/archive is changed.
        New-Item -ItemType Directory -Path $roots.RecordsRoot,$roots.ImportsRoot,$roots.ConflictsRoot -Force|Out-Null
        $bundleId=[string]$expanded.Manifest.bundleId
        $archiveRoot=Join-Path $roots.ImportsRoot $bundleId
        if(Test-Path -LiteralPath $archiveRoot -PathType Container){
            if(-not(Test-StreetKnowledgeTransferArchiveMatches -ArchiveRoot $archiveRoot -Manifest $expanded.Manifest)){Remove-StreetKnowledgeTransferOwnedArchive -ImportsRoot $roots.ImportsRoot -ArchiveRoot $archiveRoot}
        }
        if(-not(Test-Path -LiteralPath $archiveRoot -PathType Container)){
            New-Item -ItemType Directory -Path $archiveRoot -Force|Out-Null
            foreach($name in @('manifest.json','records','artifacts')){$source=Join-Path $expanded.TempRoot $name;if(Test-Path -LiteralPath $source){Copy-Item -LiteralPath $source -Destination $archiveRoot -Recurse -Force}}
        }
        $existingRows=New-Object 'System.Collections.Generic.List[object]'
        foreach($file in @(Get-ChildItem -LiteralPath $roots.RecordsRoot -File -Filter '*.json' -ErrorAction SilentlyContinue)){
            try{$capsule=Read-StreetKnowledgeCapsule -Path $file.FullName;if([string]$capsule.learnerId -eq [string]$roots.Identity.LearnerId -and [string]$capsule.objectiveId -eq [string]$roots.Identity.ObjectiveId){$existingRows.Add([pscustomobject]@{Key=(Get-StreetKnowledgeConflictKey -Capsule $capsule);Capsule=$capsule})}}catch{}
        }
        $added=0;$duplicates=0;$conflictKeys=@{}
        foreach($row in @($expanded.Records)){
            $capsule=$row.Capsule;$key=Get-StreetKnowledgeConflictKey -Capsule $capsule
            $sameKey=@($existingRows|Where-Object{[string]$_.Key -eq $key}|ForEach-Object{$_.Capsule})
            $different=@($sameKey|Where-Object{[string]$_.contentHash -ne [string]$capsule.contentHash})
            $write=Write-StreetKnowledgeCapsule -RecordsRoot $roots.RecordsRoot -Capsule $capsule
            if([bool]$write.Created){$added++}else{$duplicates++}
            if($different.Count -gt 0){
                $ids=@($different|ForEach-Object{[string]$_.capsuleId})+[string]$capsule.capsuleId
                [void](Write-StreetKnowledgeMergeConflict -ConflictRoot $roots.ConflictsRoot -BundleId $bundleId -Capsule $capsule -CapsuleIds $ids)
                $conflictKeys[$key]=$true
            }
            if(@($sameKey|Where-Object{[string]$_.contentHash -eq [string]$capsule.contentHash}).Count -eq 0){$existingRows.Add([pscustomobject]@{Key=$key;Capsule=$capsule})}
        }
        $lifecycleMerge=[pscustomobject]@{Added=0;Duplicates=0;Conflicts=0}
        if(@($expanded.LifecycleEntries).Count -gt 0){
            if(-not(Get-Command Merge-StreetKnowledgeLifecycleTransferEntries -CommandType Function -ErrorAction SilentlyContinue)){throw 'Knowledge bundle contains lifecycle metadata but KnowledgeLifecycle.ps1 is not loaded.'}
            $lifecycleMerge=Merge-StreetKnowledgeLifecycleTransferEntries -Entries @($expanded.LifecycleEntries) -BundleId $bundleId -LearnerProfile $roots.Identity.Learner -ConflictRoot $roots.ConflictsRoot
        }
        # Pre-lifecycle bundles contain valid accepted capsules but no lifecycle metadata.
        # Register every imported accepted capsule conservatively after the content write so
        # old backups cannot bypass the current retrieval lifecycle. This never promotes
        # anything to FOUNDATIONAL and does not rewrite immutable capsule bytes.
        if(Get-Command Sync-StreetKnowledgeLifecycleIndex -CommandType Function -ErrorAction SilentlyContinue){
            $lifecycleSync=Sync-StreetKnowledgeLifecycleIndex -StateRoot $roots.LearnerRoot -LearnerProfile $roots.Identity.Learner -Force
            $lifecycleMerge=[pscustomobject]@{Added=([int]$lifecycleMerge.Added+[int]$lifecycleSync.Added);Duplicates=[int]$lifecycleMerge.Duplicates;Conflicts=[int]$lifecycleMerge.Conflicts}
        }
        $report=[pscustomobject][ordered]@{schemaVersion=2;bundleId=$bundleId;completedAt=(Get-Date).ToString('o');learnerId=[string]$roots.Identity.LearnerId;objectiveId=[string]$roots.Identity.ObjectiveId;validated=@($expanded.Records).Count;added=$added;duplicates=$duplicates;conflicts=[int]$conflictKeys.Count;artifactsArchived=@($expanded.Artifacts).Count;lifecycleAdded=[int]$lifecycleMerge.Added;lifecycleDuplicates=[int]$lifecycleMerge.Duplicates;lifecycleConflicts=[int]$lifecycleMerge.Conflicts;archiveRoot=$archiveRoot}
        $reportPath=Join-Path $archiveRoot 'import-report.json';Write-StreetJsonAtomic -Path $reportPath -Object $report -Depth 12
        return [pscustomobject]@{Success=$true;BundleId=$bundleId;Validated=@($expanded.Records).Count;Added=$added;Duplicates=$duplicates;Conflicts=[int]$conflictKeys.Count;ArtifactsArchived=@($expanded.Artifacts).Count;LifecycleAdded=[int]$lifecycleMerge.Added;LifecycleDuplicates=[int]$lifecycleMerge.Duplicates;LifecycleConflicts=[int]$lifecycleMerge.Conflicts;ArchiveRoot=$archiveRoot;ReportPath=$reportPath}
    }finally{if($null -ne $expanded){try{Remove-StreetKnowledgeTransferTempTree -Path ([string]$expanded.TempRoot)}catch{Write-Warning ('Knowledge transfer temp cleanup retained for inspection: '+$_.Exception.Message)}}}
}
