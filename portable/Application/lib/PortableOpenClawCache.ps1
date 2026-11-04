# Stage 3: OpenClaw runs from a disposable host-local working cache while the
# portable USB remains the authoritative between-session master.


function Get-StreetPortableOpenClawCompactSessionLeaf {
    param([Parameter(Mandatory=$true)][string]$SessionId)
    if($SessionId -notmatch '^[0-9a-fA-F]{32}$'){throw 'OPENCLAW_LOCAL_CACHE_IDENTITY_MISMATCH: invalid session id.'}
    # Safeguard: Keep the host-local path short while the full 128-bit session identity remains in the owner record.
    return ('oc-'+$SessionId.ToLowerInvariant().Substring(0,16))
}

function Get-StreetPortableOpenClawCompactCommitName {
    param([Parameter(Mandatory=$true)][string]$SessionId)
    if($SessionId -notmatch '^[0-9a-fA-F]{32}$'){throw 'OPENCLAW_LOCAL_COMMIT_IDENTITY_MISMATCH: invalid session id.'}
    # Safeguard: Commit staging must not recreate the long-path failure that the local cache avoids.
    return ('oc-c-'+$SessionId.ToLowerInvariant().Substring(0,16))
}

function Get-StreetPortableOpenClawF59LocalRoot {
    param([Parameter(Mandatory=$true)]$Manifest)
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest has an invalid portableInstanceId.'}
    $hostBase=''
    if(-not[string]::IsNullOrWhiteSpace([string]$env:USERPROFILE) -and [IO.Directory]::Exists([string]$env:USERPROFILE)){$hostBase=[string]$env:USERPROFILE}
    elseif(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){$hostBase=[string]$env:LOCALAPPDATA}
    else{$hostBase=[IO.Path]::GetTempPath()}
    # Safeguard: F59 reserves one exact, short per-user OpenClaw cache slot. The path is
    # never an ownership authority; full portable/session identities live in the owner
    # record and USB marker. This preserves original OpenClaw filenames while maximizing
    # Windows path headroom.
    return [IO.Path]::GetFullPath([IO.Path]::Combine($hostBase,'SO'))
}

function Get-StreetPortableOpenClawF59CommitNextPath {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return [IO.Path]::GetFullPath([IO.Path]::Combine([IO.Path]::GetFullPath($PortableRoot),'.ocn'))
}

function Get-StreetPortableOpenClawF59CommitPreviousPath {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return [IO.Path]::GetFullPath([IO.Path]::Combine([IO.Path]::GetFullPath($PortableRoot),'.ocp'))
}

function Test-StreetPortableOpenClawCacheTransientPath {
    param([Parameter(Mandatory=$true)][string]$RelativePath)
    $normalized=([string]$RelativePath).Replace('\','/').Trim('/')
    if([string]::IsNullOrWhiteSpace($normalized)){return $true}
    $segments=@($normalized -split '/')
    foreach($segment in $segments){
        $name=([string]$segment).ToLowerInvariant()
        if($name -in @('logs','log','tmp','temp','cache','caches','runtime')){return $true}
    }
    $leaf=([string]$segments[$segments.Count-1]).ToLowerInvariant()
    if($leaf -match '(?i)\.(pid|lock|sock)$' -or $leaf -match '(?i)(^|\.)lock(\.json)?$'){return $true}
    return $false
}

function Get-StreetPortableOpenClawCacheRelativePath {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)][string]$Path)
    $rootFull=[IO.Path]::GetFullPath($Root).TrimEnd([char[]]@('\','/'))
    $pathFull=[IO.Path]::GetFullPath($Path)
    $prefix=$rootFull+[IO.Path]::DirectorySeparatorChar
    if(-not $pathFull.StartsWith($prefix,(Get-StreetPathComparison))){throw ('OpenClaw cache path escaped root: '+$pathFull)}
    return $pathFull.Substring($rootFull.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
}


function Assert-StreetPortableOpenClawCacheCopyPathBudget {
    param(
        [Parameter(Mandatory=$true)][string]$Source,
        [Parameter(Mandatory=$true)][string]$Destination,
        [switch]$ExcludeGeneratedRuntimeSurfaces
    )
    $sourceFull=[IO.Path]::GetFullPath($Source).TrimEnd([char[]]@('\','/'))
    $destinationFull=[IO.Path]::GetFullPath($Destination).TrimEnd([char[]]@('\','/'))
    [void](Assert-StreetPortablePathLength -Path $destinationFull -Description 'OpenClaw cache destination directory')
    $checked=0;$queue=New-Object 'System.Collections.Generic.Queue[string]';$queue.Enqueue($sourceFull)
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        foreach($item in @(Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)){
            $relative=Get-StreetPortableOpenClawCacheRelativePath -Root $sourceFull -Path $item.FullName
            if(Test-StreetPortableOpenClawCacheTransientPath -RelativePath $relative){continue}
            if($ExcludeGeneratedRuntimeSurfaces -and (Test-StreetPortableGeneratedOpenClawRuntimeSurfaceRelativePath -RelativePath $relative)){continue}
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('OpenClaw cache source contains a reparse point: '+$item.FullName)}
            $target=[IO.Path]::Combine($destinationFull,$relative.Replace('/',[IO.Path]::DirectorySeparatorChar))
            if($item.PSIsContainer){[void](Assert-StreetPortablePathLength -Path $target -Description 'OpenClaw cache destination directory');$queue.Enqueue([string]$item.FullName);continue}
            $parent=[IO.Path]::GetDirectoryName($target);[void](Assert-StreetPortablePathLength -Path $parent -Description 'OpenClaw cache destination parent directory')
            if($target.Length -le 259){[void](Assert-StreetPortableFilePathLength -Path $target -Description 'OpenClaw cache destination file')}else{[void](Assert-StreetPortableExtendedFilePathLength -Path $target -Description 'OpenClaw cache destination file')}
            foreach($leaf in @('.sa-tmp-0000000000.tmp','.sa-rb-0000000000.bak','.sa-rollback-0000000000.tmp','.sa-failed-destination-0000000000.bak')){[void](Assert-StreetPortableFilePathLength -Path ([IO.Path]::Combine($parent,$leaf)) -Description 'OpenClaw cache atomic sibling')}
            $checked++
        }
    }
    return $checked
}

function Copy-StreetPortableOpenClawCacheTree {
    param(
        [Parameter(Mandatory=$true)][string]$Source,
        [Parameter(Mandatory=$true)][string]$Destination,
        [Parameter(Mandatory=$true)][string]$SourceStateRoot,
        [Parameter(Mandatory=$true)][string]$DestinationStateRoot,
        [switch]$ShowProgress,
        [switch]$ExcludeGeneratedRuntimeSurfaces
    )
    $sourceFull=[IO.Path]::GetFullPath($Source).TrimEnd([char[]]@('\','/'))
    $destinationFull=[IO.Path]::GetFullPath($Destination).TrimEnd([char[]]@('\','/'))
    if(-not(Test-Path -LiteralPath $sourceFull -PathType Container)){throw ('OpenClaw cache source is missing: '+$sourceFull)}
    [void](Assert-StreetNoReparsePointAncestors -Path $sourceFull -Description 'OpenClaw cache source')
    # F59 safeguard: prove the entire staged tree fits the conservative Windows path
    # budget before copying any payload bytes.
    [void](Assert-StreetPortableOpenClawCacheCopyPathBudget -Source $sourceFull -Destination $destinationFull -ExcludeGeneratedRuntimeSurfaces:$ExcludeGeneratedRuntimeSurfaces)
    if(Test-Path -LiteralPath $destinationFull){
        $existing=@(Get-ChildItem -LiteralPath $destinationFull -Force -ErrorAction Stop)
        if($existing.Count -gt 0){throw ('OpenClaw cache destination is not empty: '+$destinationFull)}
    }
    New-Item -ItemType Directory -Path $destinationFull -Force -ErrorAction Stop|Out-Null
    [void](Assert-StreetNoReparsePointAncestors -Path $destinationFull -Description 'OpenClaw cache destination')
    $queue=New-Object 'System.Collections.Generic.Queue[string]'
    $queue.Enqueue($sourceFull)
    $copied=0
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $lastNotice=-1
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        foreach($item in @(Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)){
            $relative=Get-StreetPortableOpenClawCacheRelativePath -Root $sourceFull -Path $item.FullName
            if(Test-StreetPortableOpenClawCacheTransientPath -RelativePath $relative){continue}
            if($ExcludeGeneratedRuntimeSurfaces -and (Test-StreetPortableGeneratedOpenClawRuntimeSurfaceRelativePath -RelativePath $relative)){continue}
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('OpenClaw cache source contains a reparse point: '+$item.FullName)}
            $relativeNative=$relative.Replace('/',[IO.Path]::DirectorySeparatorChar)
            $target=[IO.Path]::Combine($destinationFull,$relativeNative)
            if($item.PSIsContainer){
                [void](Assert-StreetPortablePathLength -Path $target -Description 'OpenClaw cache destination directory')
                New-Item -ItemType Directory -Path $target -Force -ErrorAction Stop|Out-Null
                $queue.Enqueue([string]$item.FullName)
                continue
            }
            $parent=[IO.Path]::GetDirectoryName($target)
            [void](Assert-StreetPortablePathLength -Path $parent -Description 'OpenClaw cache destination parent directory')
            if($target.Length -le 259){[void](Assert-StreetPortableFilePathLength -Path $target -Description 'OpenClaw cache destination file')}
            else{[void](Assert-StreetPortableExtendedFilePathLength -Path $target -Description 'OpenClaw cache destination file')}
            if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop|Out-Null}
            $temp=New-StreetAtomicSiblingPath -TargetPath $target
            try{
                Convert-StreetPortableSyncFileForDestination -SourcePath $item.FullName -DestinationTempPath $temp -SourceRoot $SourceStateRoot -DestinationRoot $DestinationStateRoot
                $expected=Get-StreetFileSha256Atomic -Path $temp
                # Safeguard: cache/.ocn trees are newly created transaction staging. Copy the
                # verified scratch bytes directly with CopyFileW so >259 exact-tree leaves
                # never reach .NET File.Move/File.Replace. A crash leaves only disposable
                # staging, which is removed by the journaled long-path-safe recovery path.
                Copy-StreetFileBytesLongPathSafe -SourcePath $temp -DestinationPath $target -FailIfExists
                $actual=Get-StreetFileSha256Atomic -Path $target
                if($actual -cne $expected){throw ('OpenClaw cache copy verification failed: '+$relative)}
            }finally{Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
            $copied++
            if($ShowProgress){
                $elapsed=[int][Math]::Floor($clock.Elapsed.TotalSeconds)
                if(($copied % 250) -eq 0 -or ($elapsed -ge 15 -and ($lastNotice -lt 0 -or ($elapsed-$lastNotice) -ge 15))){
                    Write-Host ('OpenClaw cache copy | files='+[string]$copied+' | elapsed '+$clock.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor DarkCyan
                    $lastNotice=$elapsed
                }
            }
        }
    }
    $clock.Stop()
    return [pscustomobject]@{CopiedFiles=$copied;ElapsedSeconds=[math]::Round($clock.Elapsed.TotalSeconds,3)}
}

function Remove-StreetPortableOpenClawLocalCacheTreeNoFollow {
    param([Parameter(Mandatory=$true)][string]$LocalRoot,[string]$Description='owned OpenClaw local cache')
    $root=[IO.Path]::GetFullPath($LocalRoot)
    $protected=[IO.Path]::GetDirectoryName($root)
    [void](Assert-StreetNoReparsePointPath -Root $protected -Path $root -Description $Description)
    if(-not(Test-Path -LiteralPath $root -PathType Container)){return $false}
    $queue=New-Object 'System.Collections.Generic.Queue[string]';$queue.Enqueue($root)
    $dirs=New-Object 'System.Collections.Generic.List[string]';$files=New-Object 'System.Collections.Generic.List[string]';$links=New-Object 'System.Collections.Generic.List[object]'
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        foreach($item in @(Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)){
            $relative=$item.FullName.Substring($root.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){
                if(-not(Test-StreetPortableGeneratedOpenClawReparseRelativePath -RelativePath $relative)){throw ('OPENCLAW_LOCAL_CACHE_UNEXPECTED_REPARSE: '+$item.FullName)}
                $links.Add($item);continue
            }
            if($item.PSIsContainer){$dirs.Add([string]$item.FullName);$queue.Enqueue([string]$item.FullName)}else{$files.Add([string]$item.FullName)}
        }
    }
    # Validation is complete before the first delete. Reparse directories are removed
    # as link objects only and are never traversed/followed.
    foreach($link in @($links.ToArray())){
        if([bool]$link.PSIsContainer){[IO.Directory]::Delete([string]$link.FullName,$false)}else{[void](Remove-StreetFileLongPathSafe -Path ([string]$link.FullName) -AllowMissing)}
    }
    foreach($file in @($files.ToArray())){[void](Remove-StreetFileLongPathSafe -Path $file -AllowMissing)}
    foreach($dir in @($dirs.ToArray()|Sort-Object {$_.Length} -Descending)){if([IO.Directory]::Exists($dir)){[IO.Directory]::Delete($dir,$false)}}
    if([IO.Directory]::Exists($root)){[IO.Directory]::Delete($root,$false)}
    if(Test-Path -LiteralPath $root){throw ('OPENCLAW_LOCAL_CACHE_DELETE_FAILED: '+$root)}
    return $true
}

function Get-StreetPortableOpenClawLocalActivePath {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return [IO.Path]::GetFullPath([IO.Path]::Combine((Get-StreetPortableHybridCoordinationRoot -PortableRoot $PortableRoot),'openclaw-local-active.json'))
}

function Assert-StreetPortableOpenClawLocalCacheIdentity {
    param([Parameter(Mandatory=$true)]$Manifest,[Parameter(Mandatory=$true)][string]$LocalRoot,[Parameter(Mandatory=$true)][string]$SessionId,[switch]$RequireOwnerRecord)
    if($SessionId -notmatch '^[0-9a-fA-F]{32}$'){throw 'OPENCLAW_LOCAL_CACHE_IDENTITY_MISMATCH: invalid session id.'}
    $candidate=[IO.Path]::GetFullPath($LocalRoot)
    $f59Root=Get-StreetPortableOpenClawF59LocalRoot -Manifest $Manifest
    $isF59=$candidate.Equals($f59Root,(Get-StreetPathComparison))
    if($isF59){
        if(Test-Path -LiteralPath $candidate){[void](Assert-StreetNoReparsePointAncestors -Path $candidate -Description 'F59 OpenClaw local-cache root')}
    }else{
        [void](Assert-StreetPortableLocalSessionPath -Manifest $Manifest -Path $candidate)
        $compactExpected=(Get-StreetPortableOpenClawCompactSessionLeaf -SessionId $SessionId)
        # F55-F58 compatibility: older caches encoded the session token in the leaf.
        $legacyExpected=('oc-'+$SessionId.ToLowerInvariant())
        $leaf=(Split-Path -Leaf $candidate).ToLowerInvariant()
        if($leaf -cne $compactExpected -and $leaf -cne $legacyExpected){throw ('OPENCLAW_LOCAL_CACHE_IDENTITY_MISMATCH: expected F59 fixed cache root, '+$compactExpected+', or legacy '+$legacyExpected+' but found '+$leaf+'.')}
    }
    if($RequireOwnerRecord){
        $ownerPath=Join-Path $candidate '.street-openclaw-cache.json'
        if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){throw 'OPENCLAW_LOCAL_CACHE_OWNER_MISMATCH: owner record is missing.'}
        try{$owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'OpenClaw local-cache owner record'}catch{throw ('OPENCLAW_LOCAL_CACHE_OWNER_MISMATCH: owner record is unreadable. '+$_.Exception.Message)}
        # Safeguard: short/fixed filesystem names are never authoritative; bounded full ids are.
        if([string]$owner.portableInstanceId -cne [string]$Manifest.portableInstanceId -or [string]$owner.sessionId -cne $SessionId -or [string]$owner.hostName -cne [Environment]::MachineName){throw 'OPENCLAW_LOCAL_CACHE_OWNER_MISMATCH: owner record identity does not match this session.'}
    }
    return $candidate
}

function Read-StreetPortableOpenClawLocalActiveMarker {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $path=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $PortableRoot
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{return (Read-StreetJsonBounded -Path $path -MaximumBytes 65536 -Description 'OpenClaw local-cache active marker')}
    catch{throw ('OpenClaw local-cache active marker is invalid: '+$_.Exception.Message)}
}

function Remove-StreetPortableAbandonedOpenClawCaches {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    $active=Read-StreetPortableOpenClawLocalActiveMarker -PortableRoot $PortableRoot
    $protected=''
    if($null -ne $active -and [string]$active.hostName -ceq [Environment]::MachineName -and -not[string]::IsNullOrWhiteSpace([string]$active.localRoot)){
        try{$protected=[IO.Path]::GetFullPath([string]$active.localRoot)}catch{$protected=''}
    }
    $removed=0

    # F59 uses one exact short per-user slot. Delete it only when its bounded owner
    # record proves the full portable instance, full session id, and current host.
    $f59Root=Get-StreetPortableOpenClawF59LocalRoot -Manifest $Manifest
    if(Test-Path -LiteralPath $f59Root -PathType Container){
        $isProtected=(-not[string]::IsNullOrWhiteSpace($protected) -and $f59Root.Equals($protected,(Get-StreetPathComparison)))
        if(-not $isProtected){
            $ownerPath=Join-Path $f59Root '.street-openclaw-cache.json'
            if(Test-Path -LiteralPath $ownerPath -PathType Leaf){
                try{$owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'F59 OpenClaw abandoned-cache owner record'}catch{$owner=$null}
                if($null -ne $owner -and [string]$owner.portableInstanceId -ceq [string]$Manifest.portableInstanceId -and [string]$owner.sessionId -match '^[0-9a-fA-F]{32}$' -and [string]$owner.hostName -ceq [Environment]::MachineName){
                    if($null -ne $owner.PSObject.Properties['ownerPid'] -and $null -ne $owner.PSObject.Properties['ownerStartTicks']){
                        $liveOwner=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$owner.ownerPid)
                        if([bool]$liveOwner.Alive -and [int64]$liveOwner.StartTicks -eq [int64]$owner.ownerStartTicks){throw 'OPENCLAW_LOCAL_CACHE_SLOT_ACTIVE: the F59 cache slot is owned by a live Street process.'}
                    }
                    [void](Remove-StreetPortableOpenClawLocalCacheTreeNoFollow -LocalRoot $f59Root -Description 'F59 abandoned OpenClaw cache')
                    if(Test-Path -LiteralPath $f59Root){throw ('OPENCLAW_LOCAL_CACHE_DELETE_FAILED: abandoned F59 cache remains: '+$f59Root)}
                    $removed++
                }
            }
        }
    }

    # F58/F57/legacy session-specific roots remain recovery-compatible.
    $bases=New-Object 'System.Collections.Generic.List[string]'
    foreach($candidateBase in @(
        (Get-StreetPortableLocalSessionBase -Manifest $Manifest),
        (Get-StreetPortableF57LocalSessionBase -Manifest $Manifest),
        (Get-StreetPortableLegacyLocalSessionBase -Manifest $Manifest)
    )){
        $full=[IO.Path]::GetFullPath([string]$candidateBase)
        if(-not $bases.Contains($full)){$bases.Add($full)}
    }
    foreach($base in $bases){
        if(-not(Test-Path -LiteralPath $base -PathType Container)){continue}
        foreach($dir in @(Get-ChildItem -LiteralPath $base -Directory -Filter 'oc-*' -Force -ErrorAction SilentlyContinue)){
            $candidate=[IO.Path]::GetFullPath($dir.FullName)
            [void](Assert-StreetPortableLocalSessionPath -Manifest $Manifest -Path $candidate)
            if(-not[string]::IsNullOrWhiteSpace($protected) -and $candidate.Equals($protected,(Get-StreetPathComparison))){continue}
            $ownerPath=Join-Path $candidate '.street-openclaw-cache.json'
            if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){continue}
            try{$owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'OpenClaw abandoned-cache owner record'}catch{continue}
            if([string]$owner.portableInstanceId -cne [string]$Manifest.portableInstanceId){continue}
            if([string]$owner.sessionId -notmatch '^[0-9a-fA-F]{32}$'){continue}
            if([string]$owner.hostName -cne [Environment]::MachineName){continue}
            $expectedLeaf=(Get-StreetPortableOpenClawCompactSessionLeaf -SessionId ([string]$owner.sessionId))
            $legacyExpectedLeaf=('oc-'+([string]$owner.sessionId).ToLowerInvariant())
            $candidateLeaf=(Split-Path -Leaf $candidate).ToLowerInvariant()
            if($candidateLeaf -cne $expectedLeaf -and $candidateLeaf -cne $legacyExpectedLeaf){continue}
            [void](Remove-StreetPortableOpenClawLocalCacheTreeNoFollow -LocalRoot $candidate -Description 'legacy abandoned OpenClaw cache')
            if(Test-Path -LiteralPath $candidate){throw ('OPENCLAW_LOCAL_CACHE_DELETE_FAILED: abandoned cache remains: '+$candidate)}
            $removed++
        }
        # Safeguard: compatibility-root inspection is read-only and leaves no empty host
        # directory behind after its last owned cache is removed.
        if(Test-Path -LiteralPath $base -PathType Container){
            [void](Assert-StreetNoReparsePointAncestors -Path $base -Description 'empty portable compatibility cache base')
            if(@(Get-ChildItem -LiteralPath $base -Force -ErrorAction Stop).Count -eq 0){[IO.Directory]::Delete($base,$false)}
        }
    }
    # Prune only exact empty Street compatibility parents; never recurse or delete a
    # non-empty directory because it may contain retained recovery evidence.
    foreach($parent in @($bases|ForEach-Object{[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath([string]$_))}|Select-Object -Unique)){
        if([string]::IsNullOrWhiteSpace($parent) -or -not(Test-Path -LiteralPath $parent -PathType Container)){continue}
        $leaf=(Split-Path -Leaf $parent)
        if($leaf -notin @('SA','StreetAdvisoryPortableSessions')){continue}
        [void](Assert-StreetNoReparsePointAncestors -Path $parent -Description 'empty Street compatibility parent')
        if(@(Get-ChildItem -LiteralPath $parent -Force -ErrorAction Stop).Count -eq 0){[IO.Directory]::Delete($parent,$false)}
    }
    return $removed
}

function Repair-StreetPortableInterruptedOpenClawCommit {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $journalPath=[IO.Path]::GetFullPath([IO.Path]::Combine($coord,'openclaw-local-commit.json'))
    if(-not(Test-Path -LiteralPath $journalPath -PathType Leaf)){return [pscustomobject]@{Recovered=$false}}
    try{$journal=Read-StreetJsonBounded -Path $journalPath -MaximumBytes 65536 -Description 'OpenClaw local-cache commit journal'}catch{throw ('OpenClaw local-cache commit journal is invalid: '+$_.Exception.Message)}
    if([string]$journal.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'Interrupted OpenClaw local-cache commit belongs to a different portable instance.'}
    if([string]$journal.sessionId -notmatch '^[0-9a-fA-F]{32}$'){throw 'OPENCLAW_LOCAL_COMMIT_IDENTITY_MISMATCH: interrupted commit has an invalid session id.'}

    $schema=if($null -ne $journal.PSObject.Properties['schemaVersion']){[int]$journal.schemaVersion}else{1}
    $rootShort=($schema -ge 2 -and [string]$journal.stagingStyle -ceq 'portable-root-short')
    $commitRoot=''
    if($rootShort){
        if([string]$journal.nextDirectoryName -cne '.ocn' -or [string]$journal.previousDirectoryName -cne '.ocp'){throw 'OPENCLAW_LOCAL_COMMIT_IDENTITY_MISMATCH: F59 staging names are invalid.'}
        $next=Get-StreetPortableOpenClawF59CommitNextPath -PortableRoot $portable
        $previous=Get-StreetPortableOpenClawF59CommitPreviousPath -PortableRoot $portable
        [void](Assert-StreetPathWithinRoot -Root $portable -Path $next -Description 'F59 OpenClaw next staging')
        [void](Assert-StreetPathWithinRoot -Root $portable -Path $previous -Description 'F59 OpenClaw previous staging')
    }else{
        $commitName=[string]$journal.commitDirectoryName
        $expectedCommitName=(Get-StreetPortableOpenClawCompactCommitName -SessionId ([string]$journal.sessionId))
        $legacyExpectedCommitName=('openclaw-local-commit-'+([string]$journal.sessionId).ToLowerInvariant())
        $isCompact=($commitName -match '^oc-c-[0-9a-fA-F]{16}$' -and $commitName.ToLowerInvariant() -ceq $expectedCommitName)
        $isLegacy=($commitName -match '^openclaw-local-commit-[0-9a-fA-F]{32}$' -and $commitName.ToLowerInvariant() -ceq $legacyExpectedCommitName)
        if((-not $isCompact) -and (-not $isLegacy)){throw 'OPENCLAW_LOCAL_COMMIT_IDENTITY_MISMATCH: interrupted commit staging directory does not match its session id.'}
        $commitRoot=[IO.Path]::GetFullPath([IO.Path]::Combine($coord,$commitName))
        [void](Assert-StreetPathWithinRoot -Root $coord -Path $commitRoot -Description 'OpenClaw local-cache commit staging')
        if(-not(Test-Path -LiteralPath $commitRoot -PathType Container)){throw 'Interrupted OpenClaw local-cache commit staging directory is missing.'}
        if($isCompact){$next=[IO.Path]::Combine($commitRoot,'n');$previous=[IO.Path]::Combine($commitRoot,'p')}else{$next=[IO.Path]::Combine($commitRoot,'next-OpenClawState');$previous=[IO.Path]::Combine($commitRoot,'previous-OpenClawState')}
    }

    if($rootShort -and [string]$journal.phase -notin @('preparing','prepared','activated')){throw 'OPENCLAW_LOCAL_COMMIT_PHASE_INVALID: F59 journal phase is not recognized.'}
    $target=[IO.Path]::GetFullPath([IO.Path]::Combine($portable,'OpenClawState'))
    $targetExists=Test-Path -LiteralPath $target -PathType Container
    $nextExists=Test-Path -LiteralPath $next -PathType Container
    $previousExists=Test-Path -LiteralPath $previous -PathType Container

    # F59 journal is written before payload copy. If copy was interrupted while the
    # authoritative target still exists, discard only the exact journal-owned .ocn tree.
    if($rootShort -and [string]$journal.phase -ceq 'preparing'){
        if($previousExists -or (-not $targetExists)){throw 'Ambiguous interrupted F59 OpenClaw prepare; refusing to guess.'}
        if($nextExists){
            [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $portable -Target $next -Description 'F59 interrupted OpenClaw next staging')
            if(Test-Path -LiteralPath $next){throw 'F59 interrupted OpenClaw next staging could not be removed.'}
        }
        Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
        return [pscustomobject]@{Recovered=$true;Committed=$false;SessionId=[string]$journal.sessionId}
    }
    if($rootShort -and ([string]$journal.phase -ceq 'prepared') -and $targetExists -and (-not $nextExists) -and (-not $previousExists)){throw 'OPENCLAW_LOCAL_COMMIT_PREPARED_PAYLOAD_MISSING: F59 journal says prepared but .ocn is absent.'}
    if($rootShort -and ([string]$journal.phase -ceq 'activated') -and (-not $targetExists)){throw 'OPENCLAW_LOCAL_COMMIT_ACTIVATED_TARGET_MISSING: F59 journal says activated but OpenClawState is absent.'}

    if($targetExists -and $nextExists -and $previousExists){throw 'Ambiguous interrupted OpenClaw local-cache commit; refusing to guess.'}
    if($targetExists -and $nextExists -and (-not $previousExists)){[IO.Directory]::Move($target,$previous);$targetExists=$false;$previousExists=$true}
    if((-not $targetExists) -and $nextExists){[IO.Directory]::Move($next,$target);$targetExists=$true;$nextExists=$false}
    if(-not $targetExists){
        if($previousExists -and (-not $nextExists)){[IO.Directory]::Move($previous,$target);throw 'OpenClaw local-cache commit could not activate new state; the prior USB master was restored.'}
        throw 'OpenClaw local-cache commit cannot recover authoritative state; required directories are missing.'
    }
    if(-not(Test-Path -LiteralPath ([IO.Path]::Combine($target,'openclaw.json')) -PathType Leaf)){
        if($previousExists){
            [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $portable -Target $target -Description 'invalid activated OpenClaw state')
            [IO.Directory]::Move($previous,$target)
        }
        throw 'OpenClaw local-cache commit produced state without openclaw.json; prior USB master was restored when possible.'
    }
    $journal.phase='activated';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8
    if(Test-Path -LiteralPath $previous -PathType Container){
        $previousParent=if($rootShort){$portable}else{$commitRoot};[void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $previousParent -Target $previous -Description 'verified prior OpenClaw commit state')
    }
    Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
    # Safeguard: PowerShell boolean operators require command invocations to be grouped as expressions.
    # Keeping Test-Path parenthesized prevents a parser failure before the portable launcher can run.
    if((-not $rootShort) -and (Test-Path -LiteralPath $commitRoot -PathType Container)){
        [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $coord -Target $commitRoot -Description 'legacy OpenClaw commit staging')
    }
    return [pscustomobject]@{Recovered=$true;Committed=$true;SessionId=[string]$journal.sessionId}
}

function Start-StreetPortableOpenClawLocalSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest,[switch]$ShowProgress)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    [void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $portable -Manifest $Manifest)
    $activePath=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $portable
    $active=Read-StreetPortableOpenClawLocalActiveMarker -PortableRoot $portable
    if($null -ne $active -and [string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'OpenClaw local-cache active marker belongs to a different portable instance.'}
    if($null -ne $active -and [string]$active.hostName -cne [Environment]::MachineName){
        $diagRoot=[IO.Path]::GetFullPath([IO.Path]::Combine($portable,'PortableDiagnostics','startup'));New-Item -ItemType Directory -Path $diagRoot -Force|Out-Null
        $superseded=[pscustomobject][ordered]@{schemaVersion=1;createdAt=(Get-Date).ToString('o');portableInstanceId=[string]$Manifest.portableInstanceId;supersededSessionId=[string]$active.sessionId;priorHost=[string]$active.hostName;newHost=[Environment]::MachineName;detail='A prior host-local OpenClaw cache could not travel with the USB. The verified USB master remains authoritative; the prior host cache is superseded and will be scavenged if this appliance returns to that host.'}
        Write-StreetJsonAtomic -Path ([IO.Path]::Combine($diagRoot,'OPENCLAW-LOCAL-CACHE-SUPERSEDED-LATEST.json')) -Object $superseded -Depth 8
        Write-Warning ('OpenClaw local cache from another host was superseded by the USB master. Prior host='+[string]$active.hostName+'; session='+[string]$active.sessionId+'.')
        Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
        $active=$null
    }
    if($null -ne $active -and [string]$active.phase -ceq 'usb-committed'){
        # Safeguard: after USB commit, the durable USB marker is authoritative for cleanup.
        # A crash may have already removed the local owner record or the entire cache tree.
        # Validate the marker-bound path/session first, require the owner record only when
        # it still exists, then finish deletion idempotently.
        $committedLocal=[IO.Path]::GetFullPath([string]$active.localRoot)
        [void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $committedLocal -SessionId ([string]$active.sessionId))
        if(Test-Path -LiteralPath $committedLocal -PathType Container){
            $committedOwner=[IO.Path]::Combine($committedLocal,'.street-openclaw-cache.json')
            if(Test-Path -LiteralPath $committedOwner -PathType Leaf){[void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $committedLocal -SessionId ([string]$active.sessionId) -RequireOwnerRecord)}
            [void](Remove-StreetPortableOpenClawLocalCacheTreeNoFollow -LocalRoot $committedLocal -Description 'committed OpenClaw local cache')
        }
        if(Test-Path -LiteralPath $committedLocal){throw ('OPENCLAW_LOCAL_CACHE_DELETE_FAILED: committed cache remains: '+$committedLocal)}
        Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
        $active=$null
    }
    if($null -ne $active -and [string]$active.phase -ceq 'aborting'){
        # Safeguard: a fresh-session abort is journaled before recursive deletion so a
        # power loss cannot leave a half-deleted cache that blocks every later startup.
        if([bool]$active.resumed){throw 'OPENCLAW_LOCAL_CACHE_ABORT_RECOVERY_INVALID: resumed sessions may not enter aborting state.'}
        $abortingLocal=[IO.Path]::GetFullPath([string]$active.localRoot)
        [void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $abortingLocal -SessionId ([string]$active.sessionId))
        if(Test-Path -LiteralPath $abortingLocal -PathType Container){
            $abortingOwner=[IO.Path]::Combine($abortingLocal,'.street-openclaw-cache.json')
            if(Test-Path -LiteralPath $abortingOwner -PathType Leaf){[void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $abortingLocal -SessionId ([string]$active.sessionId) -RequireOwnerRecord)}
            [void](Remove-StreetPortableOpenClawLocalCacheTreeNoFollow -LocalRoot $abortingLocal -Description 'aborting OpenClaw local cache')
        }
        if(Test-Path -LiteralPath $abortingLocal){throw ('OPENCLAW_LOCAL_CACHE_DELETE_FAILED: aborting cache remains: '+$abortingLocal)}
        Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
        $active=$null
    }
    [void](Remove-StreetPortableAbandonedOpenClawCaches -PortableRoot $portable -Manifest $Manifest)
    $localRoot='';$openClawRoot='';$sessionId='';$resumed=$false;$fresh=$false
    if($null -ne $active){
        $localRoot=[IO.Path]::GetFullPath([string]$active.localRoot);[void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $localRoot -SessionId ([string]$active.sessionId) -RequireOwnerRecord)
        if(-not(Test-Path -LiteralPath $localRoot -PathType Container)){
            Write-Warning 'OpenClaw local-cache marker survived but its cache is missing. Continuing from the verified USB master; uncommitted OpenClaw changes from that interrupted session cannot be recovered.'
            Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
            $active=$null
        }else{
            $owner=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$active.ownerPid)
            if([bool]$owner.Alive -and [int64]$owner.StartTicks -eq [int64]$active.ownerStartTicks){throw 'This portable appliance already has an active OpenClaw local-cache session on the same host.'}
            $sessionId=[string]$active.sessionId
            $openClawRoot=[IO.Path]::GetFullPath([string]$active.openClawRoot)
            [void](Assert-StreetPathWithinRoot -Root $localRoot -Path $openClawRoot -Description 'resumed OpenClaw local state')
            $stateLeaf=(Split-Path -Leaf $openClawRoot)
            if($stateLeaf -cne 'O' -and $stateLeaf -cne 'OpenClawState'){throw 'OPENCLAW_LOCAL_CACHE_IDENTITY_MISMATCH: resumed OpenClaw state directory has an unexpected leaf.'}
            $resumed=$true
        }
    }
    if($null -eq $active){
        $sessionId=[guid]::NewGuid().ToString('N')
        $localRoot=Get-StreetPortableOpenClawF59LocalRoot -Manifest $Manifest
        # Safeguard: the fixed short slot is reusable only after exact owner-aware scavenging.
        if(Test-Path -LiteralPath $localRoot){throw ('OPENCLAW_LOCAL_CACHE_SLOT_OCCUPIED: refusing to reuse unverified path '+$localRoot)}
        New-Item -ItemType Directory -Path $localRoot -ErrorAction Stop|Out-Null
        [void](Assert-StreetNoReparsePointAncestors -Path $localRoot -Description 'F59 OpenClaw local-cache root')
        $launcherOwner=Get-StreetProcessIdentitySnapshot -ProcessId $PID
        if(-not[bool]$launcherOwner.Alive){throw 'Could not establish launcher identity for F59 OpenClaw local cache.'}
        $ownerRecord=[pscustomobject][ordered]@{schemaVersion=2;portableInstanceId=[string]$Manifest.portableInstanceId;sessionId=$sessionId;hostName=[Environment]::MachineName;ownerPid=$PID;ownerStartTicks=[int64]$launcherOwner.StartTicks;createdAt=(Get-Date).ToString('o');layout='F59-short-slot'}
        Write-StreetJsonAtomic -Path ([IO.Path]::Combine($localRoot,'.street-openclaw-cache.json')) -Object $ownerRecord -Depth 6
        $sourceRoot=[IO.Path]::GetFullPath([IO.Path]::Combine($portable,'OpenClawState'))
        $openClawRoot=[IO.Path]::GetFullPath([IO.Path]::Combine($localRoot,'O'))
        if($ShowProgress){Write-Host ('Portable startup: staging OpenClaw state to short local Windows cache: '+$openClawRoot) -ForegroundColor Cyan}
        [void](Copy-StreetPortableOpenClawCacheTree -Source $sourceRoot -Destination $openClawRoot -SourceStateRoot $sourceRoot -DestinationStateRoot $openClawRoot -ShowProgress:$ShowProgress)
        $fresh=$true
    }
    if([string]::IsNullOrWhiteSpace($openClawRoot)){
        $compactCandidate=[IO.Path]::GetFullPath([IO.Path]::Combine($localRoot,'O'))
        $legacyCandidate=[IO.Path]::GetFullPath([IO.Path]::Combine($localRoot,'OpenClawState'))
        if(Test-Path -LiteralPath $compactCandidate -PathType Container){$openClawRoot=$compactCandidate}else{$openClawRoot=$legacyCandidate}
    }
    if(-not(Test-Path -LiteralPath ([IO.Path]::Combine($openClawRoot,'openclaw.json')) -PathType Leaf)){throw 'Local OpenClaw cache is missing openclaw.json.'}
    $owner=Get-StreetProcessIdentitySnapshot -ProcessId $PID;if(-not[bool]$owner.Alive){throw 'Could not establish launcher identity for OpenClaw local cache.'}
    $layout=if($localRoot.Equals((Get-StreetPortableOpenClawF59LocalRoot -Manifest $Manifest),(Get-StreetPathComparison))){'F59-short-slot'}else{'legacy'}
    $marker=[pscustomobject][ordered]@{schemaVersion=2;portableInstanceId=[string]$Manifest.portableInstanceId;sessionId=$sessionId;hostName=[Environment]::MachineName;ownerPid=$PID;ownerStartTicks=[int64]$owner.StartTicks;localRoot=$localRoot;openClawRoot=$openClawRoot;phase='active';startedAt=(Get-Date).ToString('o');resumed=[bool]$resumed;layout=$layout}
    Write-StreetJsonAtomic -Path $activePath -Object $marker -Depth 8
    return [pscustomobject][ordered]@{SessionId=$sessionId;LocalRoot=$localRoot;OpenClawRoot=$openClawRoot;UsbOpenClawRoot=([IO.Path]::GetFullPath([IO.Path]::Combine($portable,'OpenClawState')));ActiveMarker=$activePath;Resumed=[bool]$resumed;Fresh=[bool]$fresh}
}

function Complete-StreetPortableOpenClawLocalSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest,[Parameter(Mandatory=$true)]$Session,[switch]$ShowProgress)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $activePath=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $portable
    if(-not(Test-Path -LiteralPath $activePath -PathType Leaf)){throw 'OpenClaw local-cache completion cannot prove the active-session marker.'}
    $active=Read-StreetJsonBounded -Path $activePath -MaximumBytes 65536 -Description 'OpenClaw local-cache active marker'
    if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId -or [string]$active.sessionId -cne [string]$Session.SessionId){throw 'OpenClaw local-cache completion marker identity mismatch.'}
    if([string]$active.hostName -cne [Environment]::MachineName){throw 'OpenClaw local-cache completion marker belongs to another host.'}
    $localRoot=[IO.Path]::GetFullPath([string]$Session.LocalRoot);[void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $localRoot -SessionId ([string]$Session.SessionId) -RequireOwnerRecord)
    $localState=[IO.Path]::GetFullPath([string]$Session.OpenClawRoot)
    if(-not(Test-Path -LiteralPath $localState -PathType Container)){throw 'OpenClaw local cache disappeared before commit.'}
    [void](Assert-StreetPathWithinRoot -Root $localRoot -Path $localState -Description 'OpenClaw local state')
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $next=Get-StreetPortableOpenClawF59CommitNextPath -PortableRoot $portable
    $previous=Get-StreetPortableOpenClawF59CommitPreviousPath -PortableRoot $portable
    foreach($stale in @($next,$previous)){if(Test-Path -LiteralPath $stale){throw ('OPENCLAW_LOCAL_COMMIT_SHORT_SLOT_OCCUPIED: refusing ambiguous staging path '+$stale)}}
    $usbState=[IO.Path]::GetFullPath([IO.Path]::Combine($portable,'OpenClawState'))
    $journalPath=[IO.Path]::GetFullPath([IO.Path]::Combine($coord,'openclaw-local-commit.json'))
    # Safeguard: journal exists before payload mutation so an interrupted prepare has
    # deterministic ownership and can delete only the exact .ocn tree on next start.
    $journal=[pscustomobject][ordered]@{schemaVersion=2;portableInstanceId=[string]$Manifest.portableInstanceId;sessionId=[string]$Session.SessionId;stagingStyle='portable-root-short';nextDirectoryName='.ocn';previousDirectoryName='.ocp';phase='preparing';createdAt=(Get-Date).ToString('o')}
    Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8
    New-Item -ItemType Directory -Path $next -ErrorAction Stop|Out-Null
    if($ShowProgress){Write-Host 'Portable cleanup: syncing quiescent local OpenClaw cache to short USB commit staging...' -ForegroundColor Cyan}
    [void](Copy-StreetPortableOpenClawCacheTree -Source $localState -Destination $next -SourceStateRoot $localState -DestinationStateRoot $usbState -ShowProgress:$ShowProgress -ExcludeGeneratedRuntimeSurfaces)
    if(-not(Test-Path -LiteralPath ([IO.Path]::Combine($next,'openclaw.json')) -PathType Leaf)){throw 'Prepared OpenClaw USB commit is missing openclaw.json.'}
    $journal.phase='prepared';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8
    [void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $portable -Manifest $Manifest)
    $active.phase='usb-committed';$active|Add-Member -NotePropertyName committedAt -NotePropertyValue ((Get-Date).ToString('o')) -Force
    Write-StreetJsonAtomic -Path $activePath -Object $active -Depth 8
    [void](Remove-StreetPortableOpenClawLocalCacheTreeNoFollow -LocalRoot $localRoot -Description 'verified local OpenClaw cache')
    if(Test-Path -LiteralPath $localRoot){throw ('OPENCLAW_LOCAL_CACHE_DELETE_FAILED: local OpenClaw cache remains after verified USB commit: '+$localRoot)}
    Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
    return [pscustomobject]@{Completed=$true;SessionId=[string]$Session.SessionId;UsbOpenClawRoot=$usbState;LocalCacheDeleted=$true}
}


function Retain-StreetPortableOpenClawLocalSessionForRetry {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)]$Session,
        [string]$FailureDetail='portable startup/session failed before normal completion'
    )
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $activePath=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $portable
    if(-not(Test-Path -LiteralPath $activePath -PathType Leaf)){throw 'OpenClaw retry-cache retention cannot prove the active-session marker.'}
    $active=Read-StreetJsonBounded -Path $activePath -MaximumBytes 65536 -Description 'OpenClaw retry-cache active marker'
    if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId -or [string]$active.sessionId -cne [string]$Session.SessionId -or [string]$active.hostName -cne [Environment]::MachineName){throw 'OpenClaw retry-cache retention marker identity mismatch.'}
    $localRoot=[IO.Path]::GetFullPath([string]$Session.LocalRoot)
    [void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $localRoot -SessionId ([string]$Session.SessionId) -RequireOwnerRecord)
    $stateRoot=[IO.Path]::GetFullPath([string]$Session.OpenClawRoot)
    [void](Assert-StreetPathWithinRoot -Root $localRoot -Path $stateRoot -Description 'retryable OpenClaw local state')
    if(-not(Test-Path -LiteralPath ([IO.Path]::Combine($stateRoot,'openclaw.json')) -PathType Leaf)){throw 'OPENCLAW_RETRY_CACHE_INVALID: retained cache is missing openclaw.json.'}
    $detail=[string]$FailureDetail
    if($detail.Length -gt 2048){$detail=$detail.Substring(0,2048)}
    $active.phase='retryable-failure'
    $active|Add-Member -NotePropertyName retryable -NotePropertyValue $true -Force
    $active|Add-Member -NotePropertyName retainedAt -NotePropertyValue ((Get-Date).ToString('o')) -Force
    $active|Add-Member -NotePropertyName failureDetail -NotePropertyValue $detail -Force
    Write-StreetJsonAtomic -Path $activePath -Object $active -Depth 8 -Durable
    return [pscustomobject]@{Retained=$true;SessionId=[string]$Session.SessionId;LocalRoot=$localRoot;OpenClawRoot=$stateRoot;ActiveMarker=$activePath}
}

function Discard-StreetPortableOpenClawLocalSessionAfterRecoverySnapshot {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)]$Session,
        [Parameter(Mandatory=$true)][string]$RecoveryArchive
    )
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $recoveryRoot=[IO.Path]::GetFullPath([IO.Path]::Combine($portable,'OpenClawBackup','RecoveryOffline'))
    $archive=[IO.Path]::GetFullPath($RecoveryArchive)
    [void](Assert-StreetPathWithinRoot -Root $recoveryRoot -Path $archive -Description 'failed-session OpenClaw recovery snapshot')
    if(-not(Test-Path -LiteralPath $archive -PathType Container)){throw 'OPENCLAW_FAILURE_RECOVERY_SNAPSHOT_MISSING: refusing to delete the host cache.'}
    if(-not(Test-StreetPortableRecoveryArchiveLeaf -Leaf (Split-Path -Leaf $archive) -Mode offline)){throw 'OPENCLAW_FAILURE_RECOVERY_SNAPSHOT_IDENTITY_MISMATCH: refusing to delete the host cache.'}
    $completePath=[IO.Path]::Combine($archive,'COMPLETE.json')
    $manifestPath=[IO.Path]::Combine($archive,'snapshot-manifest.json')
    if(-not(Test-Path -LiteralPath $completePath -PathType Leaf) -or -not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'OPENCLAW_FAILURE_RECOVERY_SNAPSHOT_INCOMPLETE: refusing to delete the host cache.'}
    $complete=Read-StreetJsonBounded -Path $completePath -MaximumBytes 131072 -Description 'failed-session recovery completion record'
    $snapshot=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 16777216 -Description 'failed-session recovery manifest'
    if([string]$snapshot.reason -cne 'failed-session'){throw 'OPENCLAW_FAILURE_RECOVERY_SNAPSHOT_REASON_MISMATCH: refusing to delete the host cache.'}
    if([int]$snapshot.schemaVersion -ge 2){
        $generatedCount=[int]$snapshot.excludedGeneratedSurfaceCount
        $generatedRows=@($snapshot.excludedGeneratedSurfaces)
        if($generatedCount -ne $generatedRows.Count){throw 'OPENCLAW_FAILURE_RECOVERY_SNAPSHOT_GENERATED_SURFACE_MISMATCH: refusing to delete the host cache.'}
        if($null -ne $complete.PSObject.Properties['excludedGeneratedSurfaceCount'] -and [int]$complete.excludedGeneratedSurfaceCount -ne $generatedCount){throw 'OPENCLAW_FAILURE_RECOVERY_SNAPSHOT_GENERATED_SURFACE_COMPLETION_MISMATCH: refusing to delete the host cache.'}
    }
    $manifestSha=Get-StreetFileSha256Atomic -Path $manifestPath
    if([string]$complete.manifestSha256 -cne $manifestSha){throw 'OPENCLAW_FAILURE_RECOVERY_SNAPSHOT_HASH_MISMATCH: refusing to delete the host cache.'}

    $activePath=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $portable
    if(-not(Test-Path -LiteralPath $activePath -PathType Leaf)){throw 'OpenClaw failed-session cleanup cannot prove the active-session marker.'}
    $active=Read-StreetJsonBounded -Path $activePath -MaximumBytes 65536 -Description 'OpenClaw local-cache active marker'
    if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId -or [string]$active.sessionId -cne [string]$Session.SessionId -or [string]$active.hostName -cne [Environment]::MachineName){throw 'OpenClaw failed-session cleanup marker identity mismatch.'}
    $localRoot=[IO.Path]::GetFullPath([string]$Session.LocalRoot)
    [void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $localRoot -SessionId ([string]$Session.SessionId) -RequireOwnerRecord)
    $active.phase='failure-recovery-captured'
    $active|Add-Member -NotePropertyName recoveryArchive -NotePropertyValue $archive -Force
    $active|Add-Member -NotePropertyName recoveryCapturedAt -NotePropertyValue ((Get-Date).ToString('o')) -Force
    Write-StreetJsonAtomic -Path $activePath -Object $active -Depth 8
    if(Test-Path -LiteralPath $localRoot -PathType Container){[void](Remove-StreetPortableOpenClawLocalCacheTreeNoFollow -LocalRoot $localRoot -Description 'failed-session OpenClaw local cache after verified USB recovery capture')}
    if(Test-Path -LiteralPath $localRoot){throw ('OPENCLAW_LOCAL_CACHE_DELETE_FAILED: failed-session cache remains after verified USB recovery capture: '+$localRoot)}
    Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
    return [pscustomobject]@{Discarded=$true;SessionId=[string]$Session.SessionId;LocalCacheDeleted=$true;RecoveryArchive=$archive}
}

function Abort-StreetPortableOpenClawLocalSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest,[Parameter(Mandatory=$true)]$Session)
    if([bool]$Session.Resumed){throw 'Refusing to discard a resumed OpenClaw local cache because it may contain uncommitted operator changes.'}
    $activePath=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $PortableRoot
    if(-not(Test-Path -LiteralPath $activePath -PathType Leaf)){throw 'OpenClaw local-cache abort cannot prove the active-session marker.'}
    $active=Read-StreetJsonBounded -Path $activePath -MaximumBytes 65536 -Description 'OpenClaw local-cache active marker'
    if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId -or [string]$active.sessionId -cne [string]$Session.SessionId -or [string]$active.hostName -cne [Environment]::MachineName){throw 'OpenClaw local-cache abort marker identity mismatch.'}
    $localRoot=[IO.Path]::GetFullPath([string]$Session.LocalRoot);[void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $localRoot -SessionId ([string]$Session.SessionId) -RequireOwnerRecord)
    # Safeguard: persist abort intent before destructive cleanup. Startup can then finish
    # an interrupted deletion even if the owner record was already removed by the crash.
    $active.phase='aborting';$active|Add-Member -NotePropertyName abortingAt -NotePropertyValue ((Get-Date).ToString('o')) -Force
    Write-StreetJsonAtomic -Path $activePath -Object $active -Depth 8
    if(Test-Path -LiteralPath $localRoot -PathType Container){[void](Remove-StreetPortableOpenClawLocalCacheTreeNoFollow -LocalRoot $localRoot -Description 'aborted OpenClaw local cache')}
    if(Test-Path -LiteralPath $localRoot){throw ('OPENCLAW_LOCAL_CACHE_DELETE_FAILED: aborted local OpenClaw cache remains: '+$localRoot)}
    Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
    return [pscustomobject]@{Aborted=$true;SessionId=[string]$Session.SessionId;LocalCacheDeleted=$true}
}



# F103: OpenClaw 2026.9.2 can inspect the persisted managed-plugin registry during
# Gateway startup even after plugins.enabled=false has been applied to the isolated
# launch config. On exFAT Street already runs OpenClaw from a disposable NTFS cache.
# These helpers temporarily suppress only that cache's plugin-index records while
# core-only mode is active, then restore the exact original records after Gateway
# quiescence and before any cache commit. The USB-authoritative database is never
# edited by this compatibility guard.
function Invoke-StreetPortableOpenClawCoreOnlyPluginIndexGuard {
    param(
        [Parameter(Mandatory=$true)][ValidateSet('enter','restore')][string]$Action,
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$LocalRoot,
        [Parameter(Mandatory=$true)][string]$OpenClawStateRoot,
        [Parameter(Mandatory=$true)][string]$RuntimeDirectory,
        [Parameter(Mandatory=$true)][string]$PythonPath
    )
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $local=[IO.Path]::GetFullPath($LocalRoot)
    $state=[IO.Path]::GetFullPath($OpenClawStateRoot)
    $runtime=[IO.Path]::GetFullPath($RuntimeDirectory)
    $python=[IO.Path]::GetFullPath($PythonPath)
    [void](Assert-StreetPathWithinRoot -Root $local -Path $state -Description 'OpenClaw core-only guarded state')
    [void](Assert-StreetPathWithinRoot -Root ([IO.Path]::Combine($portable,'.portable-runtime')) -Path $runtime -Description 'OpenClaw core-only guard runtime')
    [void](Assert-StreetPathWithinRoot -Root ([IO.Path]::Combine($portable,'Runtime','Python')) -Path $python -Description 'OpenClaw core-only guard Python')
    if(-not(Test-Path -LiteralPath $python -PathType Leaf)){throw ('OPENCLAW_CORE_ONLY_GUARD_PYTHON_MISSING: '+$python)}
    if(-not(Test-Path -LiteralPath $state -PathType Container)){throw ('OPENCLAW_CORE_ONLY_GUARD_STATE_MISSING: '+$state)}
    $helperPath=[IO.Path]::Combine($runtime,'openclaw-core-only-plugin-index-guard.py')
    $resultPath=[IO.Path]::Combine($runtime,('openclaw-core-only-plugin-index-guard-'+$Action+'.json'))
    $helperSource=@'
from __future__ import annotations
import argparse, hashlib, json, os, sqlite3, sys, time
from pathlib import Path

MARKER_NAME = '.street-core-only-plugin-index-guard.json'
LEGACY_RELATIVE_PATHS = ('plugins/installs.json', 'plugins/installed-index.json')
GENERATED_DIRECTORY_RELATIVE_PATHS = ('npm',)

def _retryable_windows_error(e: BaseException) -> bool:
    if isinstance(e, PermissionError):
        return True
    return isinstance(e, OSError) and getattr(e,'winerror',None) in (5,32,33)

def replace_with_retry(src: Path, dst: Path, attempts: int = 30) -> None:
    last=None
    for i in range(attempts):
        try:
            os.replace(src,dst); return
        except (PermissionError,OSError) as e:
            if not _retryable_windows_error(e): raise
            last=e; time.sleep(min(1.0,0.05*(i+1)))
    if last is not None: raise last

def move_directory_with_retry(src: Path, dst: Path, attempts: int = 30) -> None:
    if dst.exists():
        raise RuntimeError('CORE_ONLY_GUARD_DIRECTORY_DESTINATION_EXISTS:'+str(dst))
    last=None
    for i in range(attempts):
        try:
            # Windows is more reliable with a same-volume directory rename than with
            # replace semantics intended primarily for files. Destination must be absent.
            os.rename(src,dst); return
        except (PermissionError,OSError) as e:
            if not _retryable_windows_error(e): raise
            last=e; time.sleep(min(1.0,0.05*(i+1)))
    if last is not None: raise last

def unlink_with_retry(path: Path, attempts: int = 30) -> None:
    last=None
    for i in range(attempts):
        try:
            path.unlink(); return
        except FileNotFoundError:
            return
        except (PermissionError,OSError) as e:
            if not _retryable_windows_error(e): raise
            last=e; time.sleep(min(1.0,0.05*(i+1)))
    if last is not None: raise last

def connect_db(db: Path):
    last=None
    for i in range(20):
        try:
            conn=sqlite3.connect(str(db),timeout=30)
            conn.execute('PRAGMA busy_timeout=30000')
            return conn
        except sqlite3.OperationalError as e:
            if 'locked' not in str(e).lower() and 'busy' not in str(e).lower(): raise
            last=e; time.sleep(min(1.0,0.05*(i+1)))
    if last is not None: raise last

def atomic_json(path: Path, obj: dict) -> None:
    data=(json.dumps(obj, ensure_ascii=False, sort_keys=True, separators=(',', ':'))+'\n').encode('utf-8')
    tmp=path.with_name(path.name+'.tmp')
    with open(tmp,'wb') as f:
        f.write(data); f.flush(); os.fsync(f.fileno())
    replace_with_retry(tmp,path)

def sha256(path: Path) -> str:
    h=hashlib.sha256()
    with open(path,'rb') as f:
        while True:
            b=f.read(1024*1024)
            if not b: break
            h.update(b)
    return h.hexdigest()

def qident(name:str)->str:
    return '"'+name.replace('"','""')+'"'

def table_exists(conn, name):
    return conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",(name,)).fetchone() is not None

def read_direct_row(conn):
    if not table_exists(conn,'installed_plugin_index'):
        return {'kind':'installed_plugin_index','tableExists':False,'columns':[],'row':None}
    cols=[r[1] for r in conn.execute("PRAGMA table_info(installed_plugin_index)")]
    row=conn.execute('SELECT * FROM installed_plugin_index WHERE index_key=?',('installed-plugin-index',)).fetchone()
    return {'kind':'installed_plugin_index','tableExists':True,'columns':cols,'row':list(row) if row is not None else None}

def read_machine_row(conn):
    if not table_exists(conn,'config_machine_state'):
        return {'kind':'config_machine_state','tableExists':False,'columns':['state_key','value_json','updated_at_ms'],'row':None}
    row=conn.execute('SELECT state_key,value_json,updated_at_ms FROM config_machine_state WHERE state_key=?',('plugins.installedIndex',)).fetchone()
    return {'kind':'config_machine_state','tableExists':True,'columns':['state_key','value_json','updated_at_ms'],'row':list(row) if row is not None else None}

def current_row(conn, rec):
    if not rec.get('tableExists'): return None
    if rec['kind']=='config_machine_state':
        row=conn.execute('SELECT state_key,value_json,updated_at_ms FROM config_machine_state WHERE state_key=?',('plugins.installedIndex',)).fetchone()
        return list(row) if row is not None else None
    cols=rec['columns']
    if not table_exists(conn,'installed_plugin_index'): return None
    row=conn.execute('SELECT '+','.join(qident(c) for c in cols)+' FROM installed_plugin_index WHERE index_key=?',('installed-plugin-index',)).fetchone()
    return list(row) if row is not None else None

def delete_rows(conn, records):
    conn.execute('BEGIN IMMEDIATE')
    try:
        for rec in records:
            if rec.get('row') is None or not rec.get('tableExists'): continue
            if rec['kind']=='config_machine_state':
                conn.execute('DELETE FROM config_machine_state WHERE state_key=?',('plugins.installedIndex',))
            else:
                conn.execute('DELETE FROM installed_plugin_index WHERE index_key=?',('installed-plugin-index',))
        conn.commit()
    except Exception:
        conn.rollback(); raise

def restore_rows(conn, records):
    conn.execute('BEGIN IMMEDIATE')
    try:
        for rec in records:
            original=rec.get('row')
            if original is None or not rec.get('tableExists'): continue
            cur=current_row(conn,rec)
            if cur is not None and cur != original:
                raise RuntimeError('PLUGIN_INDEX_CHANGED_DURING_CORE_ONLY_GUARD:'+rec['kind'])
            if cur is None:
                cols=rec['columns']
                placeholders=','.join('?' for _ in cols)
                conn.execute('INSERT INTO '+qident(rec['kind'])+' ('+','.join(qident(c) for c in cols)+') VALUES ('+placeholders+')',tuple(original))
        conn.commit()
    except Exception:
        conn.rollback(); raise

def validate_paths(state_root: Path):
    state_root=state_root.resolve(strict=True)
    marker=(state_root/MARKER_NAME).resolve(strict=False)
    if marker.parent != state_root:
        raise RuntimeError('GUARD_MARKER_PATH_ESCAPE')
    db=(state_root/'state'/'openclaw.sqlite').resolve(strict=False)
    try: db.relative_to(state_root)
    except ValueError: raise RuntimeError('GUARD_DATABASE_PATH_ESCAPE')
    return state_root,marker,db

def restore(state_root:Path, require_marker=False):
    state_root,marker,db=validate_paths(state_root)
    if not marker.exists():
        if require_marker: raise RuntimeError('CORE_ONLY_GUARD_MARKER_MISSING')
        return {'success':True,'restored':False,'detail':'no guard marker'}
    if marker.stat().st_size>16*1024*1024: raise RuntimeError('CORE_ONLY_GUARD_MARKER_OVERSIZED')
    data=json.loads(marker.read_text(encoding='utf-8'))
    if data.get('schemaVersion')!=1: raise RuntimeError('CORE_ONLY_GUARD_MARKER_SCHEMA')
    if Path(data.get('stateRoot','')).resolve()!=state_root: raise RuntimeError('CORE_ONLY_GUARD_STATE_MISMATCH')
    if not db.exists(): raise RuntimeError('CORE_ONLY_GUARD_DATABASE_MISSING')
    conn=connect_db(db)
    try:
        restore_rows(conn,data.get('records',[]))
    finally: conn.close()
    for item in data.get('legacyFiles',[]):
        orig=(state_root/item['relative']).resolve(strict=False)
        quarantined=(state_root/item['quarantinedRelative']).resolve(strict=False)
        for p in (orig,quarantined):
            try:p.relative_to(state_root)
            except ValueError: raise RuntimeError('CORE_ONLY_GUARD_LEGACY_PATH_ESCAPE')
        if quarantined.exists():
            if sha256(quarantined)!=item['sha256']: raise RuntimeError('CORE_ONLY_GUARD_LEGACY_HASH_MISMATCH')
            if orig.exists():
                if sha256(orig)==item['sha256']:
                    unlink_with_retry(quarantined)
                else: raise RuntimeError('CORE_ONLY_GUARD_LEGACY_RESTORE_COLLISION')
            else:
                replace_with_retry(quarantined,orig)
        elif orig.exists():
            if sha256(orig)!=item['sha256']: raise RuntimeError('CORE_ONLY_GUARD_LEGACY_ORIGINAL_CHANGED')
        else: raise RuntimeError('CORE_ONLY_GUARD_LEGACY_FILE_LOST')
    for item in data.get('generatedDirectories',[]):
        orig=(state_root/item['relative']).resolve(strict=False)
        quarantined=(state_root/item['quarantinedRelative']).resolve(strict=False)
        for p in (orig,quarantined):
            try:p.relative_to(state_root)
            except ValueError: raise RuntimeError('CORE_ONLY_GUARD_GENERATED_PATH_ESCAPE')
        if quarantined.exists():
            if orig.exists(): raise RuntimeError('CORE_ONLY_GUARD_GENERATED_RESTORE_COLLISION')
            move_directory_with_retry(quarantined,orig)
        elif not orig.exists():
            raise RuntimeError('CORE_ONLY_GUARD_GENERATED_DIRECTORY_LOST')
    conn=connect_db(db)
    try:
        for rec in data.get('records',[]):
            if rec.get('row') is not None and current_row(conn,rec)!=rec['row']:
                raise RuntimeError('CORE_ONLY_GUARD_RESTORE_VERIFY_FAILED:'+rec['kind'])
    finally: conn.close()
    unlink_with_retry(marker)
    return {'success':True,'restored':True,'detail':'plugin index and legacy install metadata restored exactly'}

def enter(state_root:Path):
    state_root,marker,db=validate_paths(state_root)
    if marker.exists():
        raise RuntimeError('CORE_ONLY_GUARD_ALREADY_ACTIVE_OR_INTERRUPTED')
    if not db.exists():
        return {'success':True,'guarded':False,'detail':'shared OpenClaw SQLite database is absent'}
    conn=connect_db(db)
    try:
        records=[read_machine_row(conn),read_direct_row(conn)]
    finally: conn.close()
    legacy=[]
    token=('%x'%int(time.time()*1000))+'-'+os.urandom(4).hex()
    for rel in LEGACY_RELATIVE_PATHS:
        p=(state_root/rel).resolve(strict=False)
        try:p.relative_to(state_root)
        except ValueError: raise RuntimeError('CORE_ONLY_GUARD_LEGACY_PATH_ESCAPE')
        if p.is_file():
            q=p.with_name(p.name+'.street-core-only-'+token)
            legacy.append({'relative':p.relative_to(state_root).as_posix(),'quarantinedRelative':q.relative_to(state_root).as_posix(),'sha256':sha256(p)})
    generated=[]
    for rel in GENERATED_DIRECTORY_RELATIVE_PATHS:
        p=(state_root/rel).resolve(strict=False)
        try:p.relative_to(state_root)
        except ValueError: raise RuntimeError('CORE_ONLY_GUARD_GENERATED_PATH_ESCAPE')
        if p.is_dir():
            q=p.with_name(p.name+'.street-core-only-'+token)
            generated.append({'relative':p.relative_to(state_root).as_posix(),'quarantinedRelative':q.relative_to(state_root).as_posix()})
    if not any(r.get('row') is not None for r in records) and not legacy and not generated:
        return {'success':True,'guarded':False,'detail':'no managed-plugin index, legacy install metadata, or generated npm surface required containment'}
    payload={'schemaVersion':1,'stateRoot':str(state_root),'databaseRelative':'state/openclaw.sqlite','createdAtUnixMs':int(time.time()*1000),'records':records,'legacyFiles':legacy,'generatedDirectories':generated}
    atomic_json(marker,payload)
    try:
        for item in legacy:
            orig=state_root/item['relative']; q=state_root/item['quarantinedRelative']
            if q.exists(): raise RuntimeError('CORE_ONLY_GUARD_QUARANTINE_COLLISION')
            replace_with_retry(orig,q)
        for item in generated:
            orig=state_root/item['relative']; q=state_root/item['quarantinedRelative']
            if q.exists(): raise RuntimeError('CORE_ONLY_GUARD_QUARANTINE_COLLISION')
            move_directory_with_retry(orig,q)
        conn=connect_db(db)
        try:
            delete_rows(conn,records)
            for rec in records:
                if rec.get('row') is not None and current_row(conn,rec) is not None:
                    raise RuntimeError('CORE_ONLY_GUARD_DELETE_VERIFY_FAILED:'+rec['kind'])
        finally: conn.close()
    except Exception:
        try: restore(state_root,require_marker=True)
        except Exception as recovery_error:
            raise RuntimeError('CORE_ONLY_GUARD_ENTER_FAILED_AND_RESTORE_FAILED:'+str(recovery_error))
        raise
    return {'success':True,'guarded':True,'detail':'temporarily suppressed managed-plugin machine index in disposable local cache','marker':str(marker),'recordsSuppressed':sum(1 for r in records if r.get('row') is not None),'legacyFilesSuppressed':len(legacy),'generatedDirectoriesSuppressed':len(generated)}

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('action',choices=('enter','restore'))
    ap.add_argument('state_root')
    ap.add_argument('result_path')
    ns=ap.parse_args()
    result=enter(Path(ns.state_root)) if ns.action=='enter' else restore(Path(ns.state_root))
    rp=Path(ns.result_path)
    atomic_json(rp,result)

if __name__=='__main__':
    try: main()
    except Exception as e:
        print(type(e).__name__+': '+str(e),file=sys.stderr)
        sys.exit(2)
'@
    [IO.File]::WriteAllText($helperPath,$helperSource,(New-Object Text.UTF8Encoding($false)))
    Remove-Item -LiteralPath $resultPath -Force -ErrorAction SilentlyContinue
    $run=Invoke-StreetPortableCommandCapture -FilePath $python -Arguments @($helperPath,$Action,$state,$resultPath) -TimeoutSeconds 180
    if(-not[bool]$run.Success){
        $detail=([string]$run.Output).Trim()
        if([string]::IsNullOrWhiteSpace($detail)){$detail='exit code '+[string]$run.ExitCode}
        throw ('OPENCLAW_CORE_ONLY_PLUGIN_INDEX_GUARD_'+$Action.ToUpperInvariant()+'_FAILED: '+$detail)
    }
    if(-not(Test-Path -LiteralPath $resultPath -PathType Leaf)){throw ('OPENCLAW_CORE_ONLY_PLUGIN_INDEX_GUARD_'+$Action.ToUpperInvariant()+'_FAILED: helper did not write a result record.')}
    $result=Read-StreetPortableJsonBounded -Path $resultPath -MaximumBytes 131072 -Description ('OpenClaw core-only plugin-index guard '+$Action+' result')
    if($null -eq $result -or -not[bool]$result.success){throw ('OPENCLAW_CORE_ONLY_PLUGIN_INDEX_GUARD_'+$Action.ToUpperInvariant()+'_FAILED: helper result did not report success.')}
    return $result
}

function Enter-StreetPortableOpenClawCoreOnlyPluginIndexGuard {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$LocalRoot,
        [Parameter(Mandatory=$true)][string]$OpenClawStateRoot,
        [Parameter(Mandatory=$true)][string]$RuntimeDirectory,
        [Parameter(Mandatory=$true)][string]$PythonPath
    )
    return Invoke-StreetPortableOpenClawCoreOnlyPluginIndexGuard -Action enter -PortableRoot $PortableRoot -LocalRoot $LocalRoot -OpenClawStateRoot $OpenClawStateRoot -RuntimeDirectory $RuntimeDirectory -PythonPath $PythonPath
}

function Restore-StreetPortableOpenClawCoreOnlyPluginIndexGuard {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$LocalRoot,
        [Parameter(Mandatory=$true)][string]$OpenClawStateRoot,
        [Parameter(Mandatory=$true)][string]$RuntimeDirectory,
        [Parameter(Mandatory=$true)][string]$PythonPath
    )
    return Invoke-StreetPortableOpenClawCoreOnlyPluginIndexGuard -Action restore -PortableRoot $PortableRoot -LocalRoot $LocalRoot -OpenClawStateRoot $OpenClawStateRoot -RuntimeDirectory $RuntimeDirectory -PythonPath $PythonPath
}
