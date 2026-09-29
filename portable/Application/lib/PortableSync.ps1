# A profile mismatch must be detected BEFORE any raw state is copied. Profiles
# and credentials are intentionally not synchronized or silently replaced.
if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'PathCompat.ps1')}
if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'AtomicFiles.ps1')}

function Remove-StreetPortableSyncOwnedTempTree {
    param([Parameter(Mandatory=$true)][string]$Path)
    $tempRoot=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $full=[System.IO.Path]::GetFullPath($Path)
    $leaf=Split-Path -Leaf $full
    # Safeguard: only the two exact Street-created sync transaction namespaces may be recursively deleted.
    if($leaf -cnotmatch '^StreetPortable(?:Sync|Knowledge)-[0-9a-fA-F]{32}$'){throw ('Refusing portable-sync temp cleanup with unexpected transaction identity: '+$leaf)}
    [void](Assert-StreetPathWithinRoot -Root $tempRoot -Path $full -Description 'portable sync temp cleanup')
    [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $tempRoot -Target $full -Description 'portable sync temp cleanup')
    Remove-Item -LiteralPath $full -Recurse -Force -ErrorAction Stop
}

function Assert-StreetPortableLearnerIdentity {
    param([Parameter(Mandatory=$true)][string]$HostStreetRoot,[Parameter(Mandatory=$true)][string]$PortableStreetRoot,[switch]$AllowBothMissing)
    $left=Join-Path $HostStreetRoot 'config/learner-profile.json'
    $right=Join-Path $PortableStreetRoot 'config/learner-profile.json'
    $hasLeft=Test-Path -LiteralPath $left -PathType Leaf;$hasRight=Test-Path -LiteralPath $right -PathType Leaf
    if(-not $hasLeft -and -not $hasRight -and $AllowBothMissing){return}
    if(-not $hasLeft -or -not $hasRight){throw 'Sync requires learner profiles on BOTH sides. No state was merged; export the configured learner first.'}
    $a=Get-StreetAdvisoryLearnerProfile -ConfigPath $left;$b=Get-StreetAdvisoryLearnerProfile -ConfigPath $right
    if([string]$a.AgentId -cne [string]$b.AgentId -or [string]$a.ObjectiveId -cne [string]$b.ObjectiveId){
        throw 'Learner/objective identities differ. No state was merged. Restore the matching learner or explicitly export/import reviewed knowledge into the intended scope.'
    }
}

function Get-StreetPortableSyncPreview {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)][string]$HostStreetRoot,[Parameter(Mandatory=$true)][string]$HostOpenClawRoot,[switch]$SkipKnowledgeMerge)
    foreach($hostRoot in @($HostStreetRoot,$HostOpenClawRoot)){if(Test-StreetPortableSyncRootOverlap -RootA $hostRoot -RootB $PortableRoot){throw 'Preview refuses overlapping host/portable roots.'}}
    Assert-StreetPortableLearnerIdentity -HostStreetRoot $HostStreetRoot -PortableStreetRoot (Join-Path $PortableRoot 'StreetAdvisoryData') -AllowBothMissing:$SkipKnowledgeMerge
    $baseline=Read-StreetPortableSyncBaseline -Path (Join-Path $PortableRoot 'sync-baseline.json')
    foreach($pair in @(@('hostStreetRoot',$HostStreetRoot),@('hostOpenClawRoot',$HostOpenClawRoot))){
        if($null -ne $baseline.PSObject.Properties[$pair[0]] -and -not[string]::IsNullOrWhiteSpace([string]$baseline.($pair[0])) -and
            -not ([IO.Path]::GetFullPath([string]$baseline.($pair[0]))).Equals([IO.Path]::GetFullPath([string]$pair[1]),(Get-StreetPathComparison))){throw 'Preview baseline belongs to different host roots.'}
    }
    $actions=New-Object 'System.Collections.Generic.List[object]'
    foreach($pair in @(
        [pscustomobject]@{Scope='street';Host=$HostStreetRoot;Portable=(Join-Path $PortableRoot 'StreetAdvisoryData')},
        [pscustomobject]@{Scope='openclaw';Host=$HostOpenClawRoot;Portable=(Join-Path $PortableRoot 'OpenClawState')}
    )){
        $hi=Get-StreetPortableSyncInventory -Root $pair.Host -Scope $pair.Scope
        $pi=Get-StreetPortableSyncInventory -Root $pair.Portable -Scope $pair.Scope
        foreach($row in @(Compare-StreetPortableSyncSides -HostInventory $hi -PortableInventory $pi -Baseline $baseline -Scope $pair.Scope)){
            $actions.Add([pscustomobject]@{scope=$row.scope;relativePath=$row.relativePath;action=$row.action})
        }
    }
    return [pscustomobject]@{Mode='PREVIEW';WritesPerformed=$false;Actions=@($actions|ForEach-Object{$_});
        Conflicts=@($actions|Where-Object action -eq 'conflict').Count;
        PlannedCopies=@($actions|Where-Object action -in @('host-to-portable','portable-to-host')).Count;
        Knowledge='Dedicated validated capsule merge will run during apply; this preview does not import or certify its outcome.'}
}

function Get-StreetPortableSyncRelativePath {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)][string]$Path)
    $rootFull=[System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $pathFull=[System.IO.Path]::GetFullPath($Path)
    $prefix=$rootFull+[System.IO.Path]::DirectorySeparatorChar
    if(-not $pathFull.StartsWith($prefix,(Get-StreetPathComparison))){throw ('Sync path escaped root: '+$pathFull)}
    return $pathFull.Substring($rootFull.Length).TrimStart([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)).Replace('\','/')
}

function Test-StreetPortableSyncTransientRelativePath {
    param([Parameter(Mandatory=$true)][string]$RelativePath,[Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Scope)
    $normalized=([string]$RelativePath).Replace('\','/').Trim('/')
    if([string]::IsNullOrWhiteSpace($normalized)){return $true}
    $segments=@($normalized -split '/')
    $blockedCommon=@('runtime','tmp','temp','cache','caches','logs','log','diagnostics','syncconflicts','sync-reports')
    foreach($segment in $segments){
        $name=([string]$segment).ToLowerInvariant()
        if($name -in $blockedCommon){return $true}
        if($Scope -eq 'street' -and $name -in @('dashboard','restore-points','learner-migrations','runs')){return $true}
        if($Scope -eq 'openclaw' -and $name -in @('sessions')){return $true}
    }
    $leaf=([string]$segments[$segments.Count-1]).ToLowerInvariant()
    # These are per-host identities/settings, never knowledge-sync payloads.
    if($Scope -eq 'street' -and $segments[0] -ieq 'config'){return $true}
    if($leaf -in @('model-profile-r3.json','learner-profile.json','openclaw.json','auth-profiles.json','auth.json','credentials.json','.env')){return $true}
    if($leaf -match '(?i)\.(pem|key|pfx|p12)$' -or $leaf -match '(?i)(^|[-_.])(token|secret|credential|credentials)([-_.]|$)'){return $true}
    if($segments -contains 'credentials' -or $segments -contains 'browser' -or $segments -contains 'devices'){return $true}
    # Raw OpenClaw sync is limited to workspace trees, not provider/auth state.
    if($Scope -eq 'openclaw' -and $segments[0] -notmatch '^(?i:workspace)(?:[-_][a-zA-Z0-9_-]+)?$'){return $true}
    if($leaf -match '\.(pid|lock|sock)$' -or $leaf -match '(^|\.)lock(\.json)?$' -or $leaf -match '^stop-.*\.txt$'){return $true}
    if($Scope -eq 'street'){
        # Dual-reviewed curriculum has its own conflict-aware scoped merge.
        if($normalized -match '(?i)(^|/)learning/evolution(?:/|$)'){return $true}
        # Knowledge is merged through KnowledgeTransfer.ps1 rather than raw file replacement.
        if($normalized -match '(?i)(^|/)learning/knowledge(?:/|$)'){return $true}
        if($leaf -eq 'unattended.lock.json'){return $true}
    }
    return $false
}


function Test-StreetPortableSyncRootOverlap {
    param([Parameter(Mandatory=$true)][string]$RootA,[Parameter(Mandatory=$true)][string]$RootB)
    $a=[System.IO.Path]::GetFullPath($RootA).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $b=[System.IO.Path]::GetFullPath($RootB).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    if($a.Equals($b,(Get-StreetPathComparison))){return $true}
    $aPrefix=$a+[System.IO.Path]::DirectorySeparatorChar
    $bPrefix=$b+[System.IO.Path]::DirectorySeparatorChar
    return $a.StartsWith($bPrefix,(Get-StreetPathComparison)) -or $b.StartsWith($aPrefix,(Get-StreetPathComparison))
}

function Get-StreetPortableSyncInventory {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Scope)
    $rootFull=[System.IO.Path]::GetFullPath($Root)
    $rows=New-Object 'System.Collections.Generic.List[object]';$map=@{}
    [void](Assert-StreetNoReparsePointAncestors -Path $rootFull -AllowMissingLeaf -Description 'sync root')
    if(-not(Test-Path -LiteralPath $rootFull -PathType Container)){return [pscustomobject]@{Root=$rootFull;Scope=$Scope;Entries=@();Map=$map}}
    $pending=New-Object 'System.Collections.Generic.Stack[string]';$pending.Push($rootFull)
    # One walk, pruning excluded trees before hashing. No full-tree double scan.
    while($pending.Count -gt 0){
        foreach($item in @(Get-ChildItem -LiteralPath $pending.Pop() -Force -ErrorAction Stop)){
            $relative=Get-StreetPortableSyncRelativePath -Root $rootFull -Path $item.FullName
            if(Test-StreetPortableSyncTransientRelativePath -RelativePath $relative -Scope $Scope){continue}
            if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Sync source contains a reparse point: '+$item.FullName)}
            if($item.PSIsContainer){$pending.Push($item.FullName);continue}
            if($map.ContainsKey($relative)){throw ('Portable sync cannot represent case-colliding paths: '+$relative)}
            $sha=([string](Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
            $row=[pscustomobject][ordered]@{scope=$Scope;relativePath=$relative;length=[int64]$item.Length;sha256=$sha}
            $rows.Add($row);$map[$relative]=$row
        }
    }
    return [pscustomobject]@{Root=$rootFull;Scope=$Scope;Entries=@($rows | Sort-Object relativePath);Map=$map}
}

function Read-StreetPortableSyncBaseline {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return [pscustomobject]@{schemaVersion=3;updatedAt='';entries=@()}}
    try{$obj=Read-StreetJsonBounded -Path $Path -MaximumBytes 67108864 -Description 'portable sync baseline'}catch{throw ('Portable sync baseline is invalid or exceeds its safety bound: '+$Path+' | '+$_.Exception.Message)}
    if([int]$obj.schemaVersion -notin @(1,2,3)){throw ('Unsupported portable sync baseline schema: '+[string]$obj.schemaVersion)}
    if($null -eq $obj.PSObject.Properties['entries']){$obj|Add-Member -NotePropertyName entries -NotePropertyValue @() -Force}
    return $obj
}

function Write-StreetPortableSyncBaseline {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [string]$HostStreetRoot='',
        [string]$HostOpenClawRoot='',
        [object[]]$UnresolvedEntries=@()
    )
    $portable=[System.IO.Path]::GetFullPath($PortableRoot)
    $unresolved=@{};foreach($row in @($UnresolvedEntries)){if([string]$row.action -eq 'conflict'){$unresolved[([string]$row.scope+'/'+[string]$row.relativePath)]=$true}}
    if(-not $PSBoundParameters.ContainsKey('UnresolvedEntries')){
        $prior=Read-StreetPortableSyncBaseline -Path (Join-Path $portable 'sync-baseline.json')
        foreach($row in @($prior.entries)){
            if($null -ne $row.PSObject.Properties['unresolvedConflict'] -and [bool]$row.unresolvedConflict){$unresolved[([string]$row.scope+'/'+[string]$row.relativePath)]=$true}
        }
    }

    $entries=New-Object 'System.Collections.Generic.List[object]'
    foreach($scopeDef in @(
        [pscustomobject]@{Scope='street';Host=$HostStreetRoot;Portable=(Join-Path $portable 'StreetAdvisoryData')},
        [pscustomobject]@{Scope='openclaw';Host=$HostOpenClawRoot;Portable=(Join-Path $portable 'OpenClawState')}
    )){
        $pi=Get-StreetPortableSyncInventory -Root ([string]$scopeDef.Portable) -Scope ([string]$scopeDef.Scope)
        $hi=if(-not[string]::IsNullOrWhiteSpace([string]$scopeDef.Host)){Get-StreetPortableSyncInventory -Root ([string]$scopeDef.Host) -Scope ([string]$scopeDef.Scope)}else{$null}
        $keys=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
        foreach($k in @($pi.Map.Keys)){[void]$keys.Add([string]$k)}
        if($null -ne $hi){foreach($k in @($hi.Map.Keys)){[void]$keys.Add([string]$k)}}
        foreach($key in @($keys|Sort-Object)){
            $pRow=if($pi.Map.ContainsKey($key)){$pi.Map[$key]}else{$null}
            $hRow=if($null -ne $hi -and $hi.Map.ContainsKey($key)){$hi.Map[$key]}else{$null}
            $entries.Add([pscustomobject][ordered]@{
                scope=[string]$scopeDef.Scope
                relativePath=[string]$key
                unresolvedConflict=($unresolved.ContainsKey(([string]$scopeDef.Scope+'/'+[string]$key)) -and -not($null -ne $hRow -and $null -ne $pRow -and [string]$hRow.sha256 -eq [string]$pRow.sha256))
                hostSha256=$(if($null -ne $hRow){[string]$hRow.sha256}else{''})
                portableSha256=$(if($null -ne $pRow){[string]$pRow.sha256}else{''})
                hostLength=$(if($null -ne $hRow){[int64]$hRow.length}else{0})
                portableLength=$(if($null -ne $pRow){[int64]$pRow.length}else{0})
            })
        }
    }
    $baseline=[pscustomobject][ordered]@{schemaVersion=3;updatedAt=(Get-Date).ToString('o');hostStreetRoot=$HostStreetRoot;hostOpenClawRoot=$HostOpenClawRoot;NoDeletionPropagation=$true;entries=@($entries|Sort-Object scope,relativePath)}
    $path=Join-Path $portable 'sync-baseline.json'
    if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'PORTABLE_SYNC_ATOMIC_PERSISTENCE_UNAVAILABLE: refusing to write sync-baseline.json non-atomically.'}
    Write-StreetJsonAtomic -Path $path -Object $baseline -Depth 8 -Durable
    return $baseline
}

function Compare-StreetPortableSyncSides {
    param([Parameter(Mandatory=$true)]$HostInventory,[Parameter(Mandatory=$true)]$PortableInventory,[Parameter(Mandatory=$true)]$Baseline,[Parameter(Mandatory=$true)][string]$Scope)
    $baseMap=@{};foreach($row in @($Baseline.entries)){if([string]$row.scope -eq $Scope){$baseMap[[string]$row.relativePath]=$row}}
    $keys=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach($k in @($HostInventory.Map.Keys)){[void]$keys.Add([string]$k)};foreach($k in @($PortableInventory.Map.Keys)){[void]$keys.Add([string]$k)};foreach($k in @($baseMap.Keys)){[void]$keys.Add([string]$k)}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($key in @($keys|Sort-Object)){
        $h=if($HostInventory.Map.ContainsKey($key)){$HostInventory.Map[$key]}else{$null}
        $p=if($PortableInventory.Map.ContainsKey($key)){$PortableInventory.Map[$key]}else{$null}
        if($null -ne $h -and $null -ne $p -and -not ([string]$h.relativePath).Equals([string]$p.relativePath,[System.StringComparison]::Ordinal)){throw ('Portable sync found case-colliding host/portable paths: '+$key)}
        $b=if($baseMap.ContainsKey($key)){$baseMap[$key]}else{$null}
        $hh=if($null -ne $h){[string]$h.sha256}else{''};$ph=if($null -ne $p){[string]$p.sha256}else{''}
        $hostBaseHash='';$portableBaseHash=''
        if($null -ne $b){
            if($null -ne $b.PSObject.Properties['hostSha256']){$hostBaseHash=[string]$b.hostSha256}elseif($null -ne $b.PSObject.Properties['sha256']){$hostBaseHash=[string]$b.sha256}
            if($null -ne $b.PSObject.Properties['portableSha256']){$portableBaseHash=[string]$b.portableSha256}elseif($null -ne $b.PSObject.Properties['sha256']){$portableBaseHash=[string]$b.sha256}
        }
        $action='none'
        if(-not[string]::IsNullOrWhiteSpace($hh) -and $hh -eq $ph){$action='same'}
        # Missing sides never propagate deletion, even with a previous baseline.
        elseif([string]::IsNullOrWhiteSpace($hh) -and -not[string]::IsNullOrWhiteSpace($ph)){$action='portable-to-host'}
        elseif(-not[string]::IsNullOrWhiteSpace($hh) -and [string]::IsNullOrWhiteSpace($ph)){$action='host-to-portable'}
        elseif([string]::IsNullOrWhiteSpace($hh) -and [string]::IsNullOrWhiteSpace($ph)){$action='none'}
        elseif($null -ne $b -and $null -ne $b.PSObject.Properties['unresolvedConflict'] -and [bool]$b.unresolvedConflict){$action='conflict'}
        elseif($null -eq $b){
            if([string]::IsNullOrWhiteSpace($hh) -and -not[string]::IsNullOrWhiteSpace($ph)){$action='portable-to-host'}
            elseif(-not[string]::IsNullOrWhiteSpace($hh) -and [string]::IsNullOrWhiteSpace($ph)){$action='host-to-portable'}
            elseif(-not[string]::IsNullOrWhiteSpace($hh) -and -not[string]::IsNullOrWhiteSpace($ph)){$action='conflict'}
        }else{
            $hostChanged=($hh -ne $hostBaseHash);$portableChanged=($ph -ne $portableBaseHash)
            if(-not $hostChanged -and $portableChanged){$action='portable-to-host'}
            elseif($hostChanged -and -not $portableChanged){$action='host-to-portable'}
            elseif($hostChanged -and $portableChanged){
                if(-not[string]::IsNullOrWhiteSpace($hh) -and $hh -eq $ph){$action='same'}
                elseif([string]::IsNullOrWhiteSpace($hh) -and -not[string]::IsNullOrWhiteSpace($ph)){$action='portable-to-host'} # deletions are not propagated
                elseif(-not[string]::IsNullOrWhiteSpace($hh) -and [string]::IsNullOrWhiteSpace($ph)){$action='host-to-portable'} # deletions are not propagated
                else{$action='conflict'}
            }
        }
        $rows.Add([pscustomobject]@{scope=$Scope;relativePath=$key;action=$action;host=$h;portable=$p;baseline=$b})
    }
    return @($rows | ForEach-Object { $_ })
}

function Convert-StreetPortableSyncObjectPaths {
    param($Value,[Parameter(Mandatory=$true)][string]$SourceRoot,[Parameter(Mandatory=$true)][string]$DestinationRoot)
    if($null -eq $Value){return $null}
    if($Value -is [string]){
        $text=[string]$Value
        # Source may be a Windows path read on Linux; native GetFullPath would corrupt it.
        $source=$SourceRoot.Replace('\','/').TrimEnd('/')
        $candidate=$text.Replace('\','/')
        $comparison=if($source -match '^(?:[A-Za-z]:/|//)'){[System.StringComparison]::OrdinalIgnoreCase}else{[System.StringComparison]::Ordinal}
        $destination=[System.IO.Path]::GetFullPath($DestinationRoot).TrimEnd([char[]]@('\','/'))
        if($candidate.Equals($source,$comparison)){return $destination}
        if($candidate.StartsWith($source+'/',$comparison)){
            $rebased=$destination
            foreach($segment in @($candidate.Substring($source.Length+1) -split '/')){
                if($segment -eq '..' -or $segment -eq '.'){throw 'Cannot rebase a path containing dot segments.'}
                if(-not[string]::IsNullOrWhiteSpace($segment)){$rebased=Join-Path $rebased $segment}
            }
            return $rebased
        }
        return $text
    }
    if($Value -is [System.Collections.IDictionary]){
        $map=[ordered]@{};foreach($key in @($Value.Keys)){$map[$key]=Convert-StreetPortableSyncObjectPaths -Value $Value[$key] -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot};return $map
    }
    if($Value -is [System.Collections.IEnumerable] -and -not($Value -is [string])){
        $list=New-Object 'System.Collections.Generic.List[object]'
        foreach($item in $Value){$list.Add((Convert-StreetPortableSyncObjectPaths -Value $item -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot))}
        $array=New-Object object[] $list.Count
        $list.CopyTo($array)
        return ,$array
    }
    if($Value -is [pscustomobject]){
        $obj=[ordered]@{};foreach($prop in @($Value.PSObject.Properties)){$obj[[string]$prop.Name]=Convert-StreetPortableSyncObjectPaths -Value $prop.Value -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot};return [pscustomobject]$obj
    }
    return $Value
}

function Test-StreetPortableJsonContainsSourceRoot {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$SourceRoot
    )
    if([System.IO.Path]::GetExtension($Path) -ine '.json'){return $false}
    $raw=[System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)
    $windowsSeparator=[string][char]92
    $forward=([string]$SourceRoot).Replace($windowsSeparator,'/').TrimEnd('/')
    if([string]::IsNullOrWhiteSpace($forward)){return $false}
    $back=$forward.Replace('/',$windowsSeparator)
    $jsonBack=$back.Replace($windowsSeparator,($windowsSeparator+$windowsSeparator))
    foreach($needle in @($forward,$back,$jsonBack)){
        if(-not[string]::IsNullOrWhiteSpace($needle) -and $raw.IndexOf($needle,[System.StringComparison]::OrdinalIgnoreCase) -ge 0){return $true}
    }
    return $false
}


function Initialize-StreetPortableNativeFileCopy {
    # Compatibility wrapper: the shared AtomicFiles primitive owns native long-path I/O.
    Initialize-StreetNativeLongPathFileIO
}

function Copy-StreetPortableFileBytesExact {
    param(
        [Parameter(Mandatory=$true)][string]$SourcePath,
        [Parameter(Mandatory=$true)][string]$DestinationPath
    )
    # Safeguard: preserve exact bytes while allowing an existing USB source beyond classic MAX_PATH.
    Copy-StreetFileBytesLongPathSafe -SourcePath $SourcePath -DestinationPath $DestinationPath
}

function Convert-StreetPortableSyncFileForDestination {
    param([Parameter(Mandatory=$true)][string]$SourcePath,[Parameter(Mandatory=$true)][string]$DestinationTempPath,[Parameter(Mandatory=$true)][string]$SourceRoot,[Parameter(Mandatory=$true)][string]$DestinationRoot)
    # Copy first through the native long-source-safe path. Any JSON transformation then reads
    # the short destination temp rather than reopening a potentially >MAX_PATH USB source.
    Copy-StreetPortableFileBytesExact -SourcePath $SourcePath -DestinationPath $DestinationTempPath
    if([System.IO.Path]::GetExtension($SourcePath) -ine '.json'){return}
    # Journals and governance use relative paths and checksums; never rewrite their bytes.
    # SourceRoot is the old mount during relocation; the file can already be at
    # DestinationRoot. Classify its path without incorrectly requiring the old root.
    $portableRelative=([IO.Path]::GetFullPath($SourcePath)).Replace('\','/')
    if($portableRelative -match '(?i)(^|/)learning/(?:work-journal|evolution)/') {return}
    try{
        $raw=[System.IO.File]::ReadAllText($DestinationTempPath,[System.Text.Encoding]::UTF8)
        # Wrapping prevents ConvertFrom-Json pipeline enumeration of root arrays.
        $wrapped=ConvertFrom-Json -InputObject ('{"value":'+$raw+'}') -ErrorAction Stop
        $obj=$wrapped.value
    }catch{return}
    $converted=Convert-StreetPortableSyncObjectPaths -Value $obj -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot
    $before=ConvertTo-Json -InputObject $obj -Depth 64 -WarningAction Stop
    $after=ConvertTo-Json -InputObject $converted -Depth 64 -WarningAction Stop
    if($before -ceq $after){return}
    [System.IO.File]::WriteAllText($DestinationTempPath,($after+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
}

function Copy-StreetPortableSyncFileAtomic {
    param([Parameter(Mandatory=$true)][string]$SourceRoot,[Parameter(Mandatory=$true)][string]$DestinationRoot,[Parameter(Mandatory=$true)][string]$RelativePath,[string]$ExpectedSourceHash='',[AllowEmptyString()][string]$ExpectedDestinationHash='')
    $relative=$RelativePath.Replace('\','/').Replace('/',[System.IO.Path]::DirectorySeparatorChar)
    if([System.IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\/])\.{1,2}([\/]|$)|:'){throw ('Unsafe sync relative path: '+$RelativePath)}
    $source=[System.IO.Path]::GetFullPath((Join-Path $SourceRoot $relative));$destination=[System.IO.Path]::GetFullPath((Join-Path $DestinationRoot $relative))
    [void](Assert-StreetPathWithinRoot -Root $SourceRoot -Path $source)
    [void](Assert-StreetPathWithinRoot -Root $DestinationRoot -Path $destination)
    [void](Assert-StreetNoReparsePointAncestors -Path $source -Description 'sync source')
    [void](Assert-StreetNoReparsePointAncestors -Path $destination -AllowMissingLeaf -Description 'sync destination')
    if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ('Sync source file disappeared: '+$source)}
    $parent=Split-Path -Parent $destination;New-Item -ItemType Directory -Path $parent -Force|Out-Null
    $temp=Join-Path $parent ('.sync-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try{
        Convert-StreetPortableSyncFileForDestination -SourcePath $source -DestinationTempPath $temp -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot
        if($PSBoundParameters.ContainsKey('ExpectedSourceHash') -and ([string](Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash) -ine $ExpectedSourceHash){throw 'Sync source changed after inventory; retry with both workflows stopped.'}
        if($PSBoundParameters.ContainsKey('ExpectedDestinationHash')){
            $actual=if(Test-Path -LiteralPath $destination -PathType Leaf){[string](Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash}else{''}
            if($actual -ine $ExpectedDestinationHash){throw 'Sync destination changed after inventory; refusing overwrite.'}
        }
        [void](Assert-StreetNoReparsePointAncestors -Path $destination -AllowMissingLeaf -Description 'sync commit')
        Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $destination
    }finally{Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
}

function Rebase-StreetPortableSyncTreeForDestination {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$SourceRoot,
        [Parameter(Mandatory=$true)][string]$DestinationRoot,
        [Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Scope,
        [switch]$ShowProgress
    )
    $rootFull=[System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@('\','/'))
    if(-not[System.IO.Directory]::Exists($rootFull)){return 0}
    [void](Assert-StreetNoReparsePointAncestors -Path $rootFull -Description 'portable rebase root')
    $rootAttributes=[System.IO.File]::GetAttributes($rootFull)
    if(($rootAttributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('PORTABLE_REBASE_REPARSE_POINT_REFUSED: '+$rootFull)}
    $queue=New-Object 'System.Collections.Generic.Queue[string]'
    $queue.Enqueue($rootFull)
    $scanned=0
    $jsonCandidates=0
    $changed=0
    $stopwatch=[System.Diagnostics.Stopwatch]::StartNew()
    $lastReport=[timespan]::Zero
    if($ShowProgress){Write-Host ('Portable relocation: scanning '+$Scope+' state with direct filesystem traversal...') -ForegroundColor Cyan}
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        $directory=[System.IO.DirectoryInfo]::new($current)
        foreach($item in $directory.GetFileSystemInfos()){
            $relative=$item.FullName.Substring($rootFull.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
            if(Test-StreetPortableSyncTransientRelativePath -RelativePath $relative -Scope $Scope){
                continue
            }
            if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('PORTABLE_REBASE_REPARSE_POINT_REFUSED: '+$item.FullName)}
            if($item -is [System.IO.DirectoryInfo]){
                $queue.Enqueue([string]$item.FullName)
                continue
            }
            $scanned++
            if([System.IO.Path]::GetExtension($item.FullName) -ieq '.json'){
                if(Test-StreetPortableJsonContainsSourceRoot -Path $item.FullName -SourceRoot $SourceRoot){
                    $jsonCandidates++
                    $temp=Join-Path $item.DirectoryName ('.rebase-'+[guid]::NewGuid().ToString('N')+'.tmp')
                    try{
                        Convert-StreetPortableSyncFileForDestination -SourcePath $item.FullName -DestinationTempPath $temp -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot
                        $oldHash=([string](Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash).ToLowerInvariant()
                        $newHash=([string](Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash).ToLowerInvariant()
                        if($oldHash -ne $newHash){
                            if(-not(Get-Command Replace-StreetFileAtomically -CommandType Function -ErrorAction SilentlyContinue)){throw 'PORTABLE_REBASE_ATOMIC_PERSISTENCE_UNAVAILABLE: refusing to rewrite mutable JSON non-atomically.'}
                            Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $item.FullName
                            $changed++
                        }
                    }finally{Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
                }
            }
            if($ShowProgress -and (($scanned % 1000) -eq 0 -or ($stopwatch.Elapsed-$lastReport).TotalSeconds -ge 15)){
                Write-Host ('Portable relocation: '+$Scope+' | '+$scanned+' files scanned | candidates='+$jsonCandidates+' | changed='+$changed+' | elapsed '+$stopwatch.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor DarkGray
                $lastReport=$stopwatch.Elapsed
            }
        }
    }
    if($ShowProgress){Write-Host ('Portable relocation: '+$Scope+' complete | files='+$scanned+' | candidates='+$jsonCandidates+' | changed='+$changed+' | elapsed '+$stopwatch.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor Green}
    return $changed
}

function Merge-StreetPortableKnowledgeBothWays {
    param([Parameter(Mandatory=$true)][string]$HostStreetRoot,[Parameter(Mandatory=$true)][string]$PortableStreetRoot,[Parameter(Mandatory=$true)][string]$TempRoot)
    foreach($fn in @('Export-StreetKnowledgeBundle','Import-StreetKnowledgeBundle','Get-StreetAdvisoryLearnerProfile')){if(-not(Get-Command $fn -CommandType Function -ErrorAction SilentlyContinue)){return [pscustomobject]@{Success=$false;Skipped=$true;Detail=('Knowledge merge helper unavailable: '+$fn)}}}
    $hostConfig=Join-Path $HostStreetRoot 'config\learner-profile.json';$portableConfig=Join-Path $PortableStreetRoot 'config\learner-profile.json'
    if(-not(Test-Path -LiteralPath $hostConfig -PathType Leaf) -or -not(Test-Path -LiteralPath $portableConfig -PathType Leaf)){return [pscustomobject]@{Success=$false;Skipped=$true;Detail='Learner profile missing on one side; generic sync excludes knowledge rather than guessing identity.'}}
    $hostProfile=Get-StreetAdvisoryLearnerProfile -ConfigPath $hostConfig;$portableProfile=Get-StreetAdvisoryLearnerProfile -ConfigPath $portableConfig
    if([string]$hostProfile.AgentId -ne [string]$portableProfile.AgentId -or [string]$hostProfile.ObjectiveId -ne [string]$portableProfile.ObjectiveId){return [pscustomobject]@{Success=$false;Skipped=$true;Detail='Learner/objective identities differ; knowledge was not cross-imported.'}}
    New-Item -ItemType Directory -Path $TempRoot -Force|Out-Null
    $hostBundle=Join-Path $TempRoot 'host-knowledge.zip';$portableBundle=Join-Path $TempRoot 'portable-knowledge.zip'
    $hostExport=Export-StreetKnowledgeBundle -DestinationPath $hostBundle -LearnerProfile $hostProfile -HomeRoot $HostStreetRoot -Force
    $portableExport=Export-StreetKnowledgeBundle -DestinationPath $portableBundle -LearnerProfile $portableProfile -HomeRoot $PortableStreetRoot -Force
    $toPortable=Import-StreetKnowledgeBundle -BundlePath ([string]$hostExport.BundlePath) -LearnerProfile $portableProfile -HomeRoot $PortableStreetRoot
    $toHost=Import-StreetKnowledgeBundle -BundlePath ([string]$portableExport.BundlePath) -LearnerProfile $hostProfile -HomeRoot $HostStreetRoot
    if(-not(Get-Command Invoke-StreetEvolutionRequest -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'LearningEvolution.ps1')}
    $hostRoots=Get-StreetKnowledgeTransferRoots -LearnerProfile $hostProfile -HomeRoot $HostStreetRoot
    $portableRoots=Get-StreetKnowledgeTransferRoots -LearnerProfile $portableProfile -HomeRoot $PortableStreetRoot
    $hostEvolution=Join-Path $hostRoots.LearnerRoot 'learning/evolution';$portableEvolution=Join-Path $portableRoots.LearnerRoot 'learning/evolution'
    $evolutionConflicts=0
    if(Test-Path -LiteralPath (Join-Path $hostEvolution 'ledger.json') -PathType Leaf){
        $governance=Invoke-StreetEvolutionRequest -Root $portableEvolution -Scope ([string]$hostRoots.Identity.LearnerScope) -Action merge_from -Arguments @{other_root=$hostEvolution}
        $evolutionConflicts+=[int]$governance.conflicts
    }
    if(Test-Path -LiteralPath (Join-Path $portableEvolution 'ledger.json') -PathType Leaf){
        $governance=Invoke-StreetEvolutionRequest -Root $hostEvolution -Scope ([string]$hostRoots.Identity.LearnerScope) -Action merge_from -Arguments @{other_root=$portableEvolution}
        $evolutionConflicts+=[int]$governance.conflicts
    }
    $preservedConflicts=([int]$toPortable.Conflicts+[int]$toHost.Conflicts+[int]$toPortable.LifecycleConflicts+[int]$toHost.LifecycleConflicts)
    # Content/lifecycle conflicts are an expected governed outcome: Import-StreetKnowledgeBundle
    # preserves both immutable variants for later Judge/Manager review. Treat that as a
    # successful synchronization when both imports completed; only unresolved evolution
    # governance conflicts keep the merge incomplete.
    $mergeOk=($evolutionConflicts -eq 0 -and [bool]$toPortable.Success -and [bool]$toHost.Success)
    $detail=if($preservedConflicts -gt 0){'Knowledge merged both directions; '+[string]$preservedConflicts+' content/lifecycle conflict occurrence(s) were preserved for governed review.'}else{'Knowledge merged both directions with existing immutable-capsule/conflict semantics.'}
    return [pscustomobject]@{Success=$mergeOk;Skipped=$false;EvolutionConflicts=$evolutionConflicts;PreservedConflicts=$preservedConflicts;HasPreservedConflicts=($preservedConflicts -gt 0);HostToPortable=$toPortable;PortableToHost=$toHost;Detail=$detail}
}

function Invoke-StreetPortableBidirectionalSyncCore {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$HostStreetRoot,
        [Parameter(Mandatory=$true)][string]$HostOpenClawRoot,
        [switch]$SkipKnowledgeMerge
    )
    $portable=[System.IO.Path]::GetFullPath($PortableRoot);$hostStreet=[System.IO.Path]::GetFullPath($HostStreetRoot);$hostOpenClaw=[System.IO.Path]::GetFullPath($HostOpenClawRoot)
    foreach($hostRoot in @($hostStreet,$hostOpenClaw)){if(Test-StreetPortableSyncRootOverlap -RootA $hostRoot -RootB $portable){throw ('Portable sync roots overlap; refusing self-sync or recursive sync. host='+$hostRoot+'; portable='+$portable)}}
    Assert-StreetPortableLearnerIdentity -HostStreetRoot $hostStreet -PortableStreetRoot (Join-Path $portable 'StreetAdvisoryData') -AllowBothMissing:$SkipKnowledgeMerge
    $baselinePath=Join-Path $portable 'sync-baseline.json';$baseline=Read-StreetPortableSyncBaseline -Path $baselinePath
    foreach($pair in @(@('hostStreetRoot',$hostStreet),@('hostOpenClawRoot',$hostOpenClaw))){
        if($null -ne $baseline.PSObject.Properties[$pair[0]] -and -not[string]::IsNullOrWhiteSpace([string]$baseline.($pair[0])) -and -not ([string]$baseline.($pair[0])).Equals([string]$pair[1],(Get-StreetPathComparison))){
            throw 'Sync baseline belongs to different host roots. Use a new portable export rather than applying another host baseline.'
        }
    }
    $conflictRoot=Join-Path $portable ('SyncConflicts'+[System.IO.Path]::DirectorySeparatorChar+(Get-Date -Format 'yyyyMMdd-HHmmssfff'))
    $actions=New-Object 'System.Collections.Generic.List[object]';$conflicts=0;$copied=0
    foreach($scopeDef in @(
        [pscustomobject]@{Scope='street';Host=$hostStreet;Portable=(Join-Path $portable 'StreetAdvisoryData')},
        [pscustomobject]@{Scope='openclaw';Host=$hostOpenClaw;Portable=(Join-Path $portable 'OpenClawState')}
    )){
        $hi=Get-StreetPortableSyncInventory -Root ([string]$scopeDef.Host) -Scope ([string]$scopeDef.Scope);$pi=Get-StreetPortableSyncInventory -Root ([string]$scopeDef.Portable) -Scope ([string]$scopeDef.Scope)
        foreach($row in @(Compare-StreetPortableSyncSides -HostInventory $hi -PortableInventory $pi -Baseline $baseline -Scope ([string]$scopeDef.Scope))){
            $actions.Add($row)
            if([string]$row.action -eq 'host-to-portable'){Copy-StreetPortableSyncFileAtomic -SourceRoot ([string]$scopeDef.Host) -DestinationRoot ([string]$scopeDef.Portable) -RelativePath ([string]$row.relativePath) -ExpectedSourceHash ([string]$row.host.sha256) -ExpectedDestinationHash $(if($null -ne $row.portable){[string]$row.portable.sha256}else{''});$copied++}
            elseif([string]$row.action -eq 'portable-to-host'){Copy-StreetPortableSyncFileAtomic -SourceRoot ([string]$scopeDef.Portable) -DestinationRoot ([string]$scopeDef.Host) -RelativePath ([string]$row.relativePath) -ExpectedSourceHash ([string]$row.portable.sha256) -ExpectedDestinationHash $(if($null -ne $row.host){[string]$row.host.sha256}else{''});$copied++}
            elseif([string]$row.action -eq 'conflict'){
                $conflicts++;$safe=([string]$row.relativePath).Replace('/',[System.IO.Path]::DirectorySeparatorChar);$base=Join-Path (Join-Path $conflictRoot ([string]$scopeDef.Scope)) $safe;$dir=Split-Path -Parent $base;New-Item -ItemType Directory -Path $dir -Force|Out-Null
                if($null -ne $row.host){Copy-Item -LiteralPath (Join-Path ([string]$scopeDef.Host) $safe) -Destination ($base+'.host-version') -Force}
                if($null -ne $row.portable){Copy-Item -LiteralPath (Join-Path ([string]$scopeDef.Portable) $safe) -Destination ($base+'.portable-version') -Force}
            }
        }
    }
    $knowledge=[pscustomobject]@{Success=$true;Skipped=$true;Detail='Knowledge merge skipped by switch.'}
    $temp=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetPortableSync-'+[guid]::NewGuid().ToString('N'))
    try{if(-not $SkipKnowledgeMerge){$knowledge=Merge-StreetPortableKnowledgeBothWays -HostStreetRoot $hostStreet -PortableStreetRoot (Join-Path $portable 'StreetAdvisoryData') -TempRoot $temp}}finally{if(Test-Path -LiteralPath $temp -PathType Container){Remove-StreetPortableSyncOwnedTempTree -Path $temp}}
    $newBaseline=Write-StreetPortableSyncBaseline -PortableRoot $portable -HostStreetRoot $hostStreet -HostOpenClawRoot $hostOpenClaw -UnresolvedEntries @($actions | ForEach-Object { $_ })
    $report=[pscustomobject][ordered]@{schemaVersion=1;completedAt=(Get-Date).ToString('o');copied=$copied;conflicts=$conflicts;NoDeletionPropagation=$true;knowledge=$knowledge;conflictRoot=$(if($conflicts -gt 0){$conflictRoot}else{''});actions=@($actions|ForEach-Object{[pscustomobject]@{scope=$_.scope;relativePath=$_.relativePath;action=$_.action}})}
    $reportRoot=Join-Path $portable 'sync-reports';New-Item -ItemType Directory -Path $reportRoot -Force|Out-Null;$reportPath=Join-Path $reportRoot ('SYNC-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')+'.json')
    $reportText=($report|ConvertTo-Json -Depth 12)+[Environment]::NewLine
    Write-StreetUtf8NoBom -Path $reportPath -Text $reportText
    Write-StreetUtf8NoBom -Path (Join-Path $reportRoot 'LATEST.json') -Text $reportText
    return [pscustomobject]@{Success=($conflicts -eq 0 -and [bool]$knowledge.Success);Copied=$copied;Conflicts=$conflicts;ConflictRoot=$(if($conflicts -gt 0){$conflictRoot}else{''});Knowledge=$knowledge;ReportPath=$reportPath;Baseline=$newBaseline}
}

function Invoke-StreetPortableBidirectionalSync {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)][string]$HostStreetRoot,[Parameter(Mandatory=$true)][string]$HostOpenClawRoot,[switch]$SkipKnowledgeMerge)
    foreach($hostRoot in @($HostStreetRoot,$HostOpenClawRoot)){if(Test-StreetPortableSyncRootOverlap -RootA $hostRoot -RootB $PortableRoot){throw 'Portable sync roots overlap; no locks or state were created.'}}
    Assert-StreetPortableLearnerIdentity -HostStreetRoot $HostStreetRoot -PortableStreetRoot (Join-Path $PortableRoot 'StreetAdvisoryData') -AllowBothMissing:$SkipKnowledgeMerge
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $launcherPath=Join-Path $portable '.portable-runtime/portable-launcher.lock.json'
    if(Test-Path -LiteralPath $launcherPath -PathType Leaf){
        $launcherOwner=Get-StreetControllerLockOwner -LockPath $launcherPath
        if($null -eq $launcherOwner -or -not(Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $launcherOwner)){throw 'Close the portable launcher before syncing its state.'}
    }
    $locks=New-Object 'System.Collections.Generic.List[object]'
    # Locks coordinate Street controllers, not arbitrary external OpenClaw writers.
    # Stop both gateways as well before whole-state sync.
    try{
        foreach($root in @(@($HostStreetRoot,(Join-Path $PortableRoot 'StreetAdvisoryData')) | Sort-Object -Unique)){
            $path=Join-Path $root 'runtime/workflow.lock.json'
            $record=Enter-StreetControllerLock -LockPath $path -ControllerName 'Street portable sync' -Mode 'portable-sync'
            $locks.Add([pscustomobject]@{Path=$path;Record=$record})
        }
        return (Invoke-StreetPortableBidirectionalSyncCore -PortableRoot $PortableRoot -HostStreetRoot $HostStreetRoot -HostOpenClawRoot $HostOpenClawRoot -SkipKnowledgeMerge:$SkipKnowledgeMerge)
    }finally{
        for($i=$locks.Count-1;$i -ge 0;$i--){Exit-StreetControllerLock -LockPath $locks[$i].Path -LockRecord $locks[$i].Record}
    }
}

# F4 routine portable synchronization is deliberately knowledge-only. The older
# whole-state functions remain for historical compatibility/recovery tooling but
# are not used by the F4 Portable dashboard.
function Get-StreetPortableKnowledgeOnlyPreview {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)][string]$HostStreetRoot)
    $portable=[IO.Path]::GetFullPath($PortableRoot);$hostStreetRootResolved=[IO.Path]::GetFullPath($HostStreetRoot)
    if(Test-StreetPortableSyncRootOverlap -RootA $hostStreetRootResolved -RootB $portable){throw 'Knowledge sync refuses overlapping host/portable roots.'}
    $portableStreet=Join-Path $portable 'StreetAdvisoryData'
    Assert-StreetPortableLearnerIdentity -HostStreetRoot $hostStreetRootResolved -PortableStreetRoot $portableStreet
    return [pscustomobject][ordered]@{
        Mode='KNOWLEDGE_ONLY_PREVIEW';WritesPerformed=$false;HostStreetRoot=$hostStreetRootResolved;PortableStreetRoot=$portableStreet;
        Direction='bidirectional-governed-merge';DeletionPropagation=$false;
        Detail='Apply will exchange only governed knowledge bundles/evolution ledgers using existing learner identity and conflict rules. Models, runtimes, credentials and raw OpenClaw databases are not synchronized.'
    }
}

function Invoke-StreetPortableKnowledgeOnlySync {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)][string]$HostStreetRoot)
    $portable=[IO.Path]::GetFullPath($PortableRoot);$hostStreetRootResolved=[IO.Path]::GetFullPath($HostStreetRoot)
    if(Test-StreetPortableSyncRootOverlap -RootA $hostStreetRootResolved -RootB $portable){throw 'Knowledge sync refuses overlapping host/portable roots.'}
    $portableStreet=Join-Path $portable 'StreetAdvisoryData'
    Assert-StreetPortableLearnerIdentity -HostStreetRoot $hostStreetRootResolved -PortableStreetRoot $portableStreet
    $launcherPath=Join-Path $portable '.portable-runtime/portable-launcher.lock.json'
    if(Test-Path -LiteralPath $launcherPath -PathType Leaf){
        $launcherOwner=Get-StreetControllerLockOwner -LockPath $launcherPath
        if($null -eq $launcherOwner -or -not(Test-StreetControllerOwnerDefinitelyStale -OwnerRecord $launcherOwner)){throw 'Close the portable launcher before syncing knowledge.'}
    }
    $locks=New-Object 'System.Collections.Generic.List[object]'
    $temp=Join-Path ([IO.Path]::GetTempPath()) ('StreetPortableKnowledge-'+[guid]::NewGuid().ToString('N'))
    try{
        foreach($root in @(@($hostStreetRootResolved,$portableStreet)|Sort-Object -Unique)){
            $lockPath=Join-Path $root 'runtime/workflow.lock.json'
            $record=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'Street portable knowledge sync' -Mode 'portable-knowledge-sync'
            $locks.Add([pscustomobject]@{Path=$lockPath;Record=$record})
        }
        $merge=Merge-StreetPortableKnowledgeBothWays -HostStreetRoot $hostStreetRootResolved -PortableStreetRoot $portableStreet -TempRoot $temp
        $report=[pscustomobject][ordered]@{schemaVersion=1;mode='knowledge-only';completedAt=(Get-Date).ToString('o');success=[bool]$merge.Success;deletionPropagation=$false;rawOpenClawSync=$false;runtimeOrModelSync=$false;knowledge=$merge}
        $reportRoot=Join-Path $portable 'sync-reports';New-Item -ItemType Directory -Path $reportRoot -Force|Out-Null
        $reportPath=Join-Path $reportRoot ('KNOWLEDGE-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')+'.json')
        $reportText=($report|ConvertTo-Json -Depth 14)+[Environment]::NewLine
        Write-StreetUtf8NoBom -Path $reportPath -Text $reportText
        Write-StreetUtf8NoBom -Path (Join-Path $reportRoot 'LATEST-KNOWLEDGE.json') -Text $reportText
        return [pscustomobject]@{Success=[bool]$merge.Success;Knowledge=$merge;ReportPath=$reportPath}
    }finally{
        if(Test-Path -LiteralPath $temp -PathType Container){Remove-StreetPortableSyncOwnedTempTree -Path $temp}
        for($i=$locks.Count-1;$i -ge 0;$i--){Exit-StreetControllerLock -LockPath $locks[$i].Path -LockRecord $locks[$i].Record}
    }
}
