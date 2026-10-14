$compiledIntegrityHelper=Join-Path $PSScriptRoot 'PortableIntegrityCompiled.ps1'
if(Test-Path -LiteralPath $compiledIntegrityHelper -PathType Leaf){. $compiledIntegrityHelper}

function Read-StreetPortableRuntimeJsonBounded {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(1,134217728)][int]$MaximumBytes=67108864,
        [string]$Description='portable JSON'
    )
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ($Description+' is missing: '+$Path)}
    $stream=$null
    try{
        $stream=[System.IO.File]::Open($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,[System.IO.FileShare]::ReadWrite)
        $length=[int64]$stream.Length
        if($length -gt [int64]$MaximumBytes){throw ('PORTABLE_JSON_TOO_LARGE: '+$Description+' is '+[string]$length+' bytes; maximum is '+[string]$MaximumBytes+'. Path='+$Path)}
        if($length -gt [int64][int]::MaxValue){throw ('PORTABLE_JSON_TOO_LARGE: '+$Description+' exceeds the process byte-array limit. Path='+$Path)}
        $bytes=[byte[]]::new([int]$length)
        $offset=0
        while($offset -lt $bytes.Length){
            $read=$stream.Read($bytes,$offset,$bytes.Length-$offset)
            if($read -le 0){break}
            $offset+=$read
        }
        if($offset -ne $bytes.Length){throw ('PORTABLE_JSON_SHORT_READ: '+$Description+' changed or became unreadable while being read. Path='+$Path)}
        $text=[System.Text.Encoding]::UTF8.GetString($bytes)
        if([string]::IsNullOrWhiteSpace($text)){throw ($Description+' is empty: '+$Path)}
        return ($text|ConvertFrom-Json -ErrorAction Stop)
    }finally{
        if($null -ne $stream){$stream.Dispose()}
    }
}

function Get-StreetPortableRelativePath {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$Path
    )
    $rootFull=[System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $pathFull=[System.IO.Path]::GetFullPath($Path)
    if(Get-Command Test-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue){
        if(-not(Test-StreetPathWithinRoot -Root $rootFull -Path $pathFull)){throw ('Portable payload path escaped root: '+$pathFull)}
    }else{
        $prefix=$rootFull+[System.IO.Path]::DirectorySeparatorChar
        if(-not $pathFull.StartsWith($prefix,(Get-StreetPathComparison))){throw ('Portable payload path escaped root: '+$pathFull)}
    }
    return $pathFull.Substring($rootFull.Length).TrimStart([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)).Replace('\','/')
}

function Resolve-StreetPortableRelativePath {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$RelativePath
    )
    $relative=([string]$RelativePath).Trim().Replace('\','/').Replace('/',[System.IO.Path]::DirectorySeparatorChar)
    if([string]::IsNullOrWhiteSpace($relative) -or [System.IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)'){throw ('Unsafe portable relative path: '+$RelativePath)}
    # Safeguard: inventory structure validation is lexical and must not query the PowerShell
    # FileSystem provider once per record. Use System.IO so a stale/transient PSDrive view cannot
    # turn a mounted USB into thousands of false "Cannot find drive" validation failures.
    $candidate=[System.IO.Path]::GetFullPath([System.IO.Path]::Combine([System.IO.Path]::GetFullPath($Root),$relative))
    if(Get-Command Test-StreetPathWithinRoot -CommandType Function -ErrorAction SilentlyContinue){
        if(-not(Test-StreetPathWithinRoot -Root $Root -Path $candidate)){throw ('Portable relative path escaped root: '+$RelativePath)}
    }
    return $candidate
}

function Get-StreetPortableFileSha256 {
    param([Parameter(Mandatory=$true)][string]$Path)
    return ([string](Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
}

function Test-StreetPortableAtomicTransactionDebris {
    param([Parameter(Mandatory=$true)][string]$RelativePath)
    $normalized=([string]$RelativePath).Replace('\','/')
    return [bool]($normalized -match '(?i)(^|/)\.sa-(?:(?:tmp|fix)-[^/]*\.tmp|rb-[^/]*\.bak|rollback-[^/]*\.tmp|failed-destination-[^/]*\.bak)$')
}

function Get-StreetPortableImmutableFiles {
    param([Parameter(Mandatory=$true)][string]$Root)
    $rootFull=[IO.Path]::GetFullPath($Root)
    $pending=New-Object 'System.Collections.Generic.Stack[string]';$pending.Push($rootFull)
    while($pending.Count -gt 0){
        foreach($item in @(Get-ChildItem -LiteralPath $pending.Pop() -Force -ErrorAction Stop)){
            $relative=Get-StreetPortableRelativePath -Root $rootFull -Path $item.FullName
            if($relative -match '(?i)(^|/)\.sa-(?:(?:tmp|fix)-[^/]*\.tmp|rb-[^/]*\.bak|rollback-[^/]*\.tmp|failed-destination-[^/]*\.bak)$'){continue}
            if($relative -match '^(?i)(?:StreetAdvisoryData|OpenClawState|PortableDiagnostics|SyncConflicts|sync-reports|HostArchive|Shortcuts|OpenClawManual|\.portable-runtime)(?:/|$)'){continue}
            if(Test-StreetPortableAtomicTransactionDebris -RelativePath $relative){continue}
            if($relative -in @('sync-baseline.json','portable-integrity.sha256','portable-integrity.json','EXPORT-COMPLETE.txt')){continue}
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Immutable payload contains a reparse point: '+$relative)}
            if($item.PSIsContainer){$pending.Push($item.FullName)}else{Write-Output $item}
        }
    }
}

function Test-StreetPortableRootOnline {
    param([Parameter(Mandatory=$true)][string]$Root)
    try{
        $full=[IO.Path]::GetFullPath($Root);$pathRoot=[IO.Path]::GetPathRoot($full)
        return (-not[string]::IsNullOrWhiteSpace($pathRoot) -and [IO.Directory]::Exists($pathRoot) -and [IO.Directory]::Exists($full))
    }catch{return $false}
}

function Assert-StreetPortableRootOnline {
    param([Parameter(Mandatory=$true)][string]$Root)
    if(-not(Test-StreetPortableRootOnline -Root $Root)){throw ('PORTABLE_DRIVE_OFFLINE: portable root is no longer available: '+$Root+'. Stop verification immediately; reconnect the same drive before retrying.')}
    return $true
}

function Get-StreetPortableIntegrityMutexName {
    param([Parameter(Mandatory=$true)][string]$Root)
    $full=[IO.Path]::GetFullPath($Root).TrimEnd('\','/').ToUpperInvariant()
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$hex=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($full))).Replace('-','').ToLowerInvariant()).Substring(0,24)}finally{$sha.Dispose()}
    return ('Local\StreetAdvisoryPortableIntegrity_'+$hex)
}

function Enter-StreetPortableIntegrityMutex {
    param([Parameter(Mandatory=$true)][string]$Root,[ValidateRange(100,600000)][int]$TimeoutMilliseconds=5000)
    $name=Get-StreetPortableIntegrityMutexName -Root $Root;$created=$false;$mutex=New-Object Threading.Mutex($false,$name,[ref]$created);$acquired=$false
    try{
        try{$acquired=$mutex.WaitOne($TimeoutMilliseconds)}catch [Threading.AbandonedMutexException]{$acquired=$true}
        if(-not $acquired){$mutex.Dispose();throw ('PORTABLE_INTEGRITY_BUSY: another inventory/seal/U3 operation owns '+$name)}
        return [pscustomobject]@{Name=$name;Mutex=$mutex;Acquired=$true}
    }catch{if(-not $acquired){try{$mutex.Dispose()}catch{}};throw}
}

function Exit-StreetPortableIntegrityMutex {
    param($Lease)
    if($null -eq $Lease){return}
    try{if([bool]$Lease.Acquired){$Lease.Mutex.ReleaseMutex()}}catch{}finally{try{$Lease.Mutex.Dispose()}catch{}}
}

function New-StreetPortableIntegrityInventory {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$OutputPath,
        [switch]$ShowProgress
    )
    $rootFull=[System.IO.Path]::GetFullPath($Root)
    $outputFull=[System.IO.Path]::GetFullPath($OutputPath)
    $integrityLease=Enter-StreetPortableIntegrityMutex -Root $rootFull
    try{
        [void](Assert-StreetPortableRootOnline -Root $rootFull)
    if($ShowProgress){Write-Host 'Portable integrity: enumerating immutable payload...' -ForegroundColor Cyan}
    $files=@(Get-StreetPortableImmutableFiles -Root $rootFull | Sort-Object FullName)
    $totalCount=$files.Count
    [int64]$totalBytes=0
    foreach($entry in $files){$totalBytes+=[int64]$entry.Length}
    if($ShowProgress){Write-Host ('Portable integrity: hashing '+[string]$totalCount+' files | '+('{0:N2}' -f ($totalBytes/1GB))+' GB total') -ForegroundColor Cyan}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    $hashedCount=0;[int64]$hashedBytes=0;$lastProgress=[DateTime]::UtcNow;$started=[DateTime]::UtcNow
    foreach($file in $files){
        $full=[System.IO.Path]::GetFullPath($file.FullName)
        if($full.Equals($outputFull,(Get-StreetPathComparison))){continue}
        $relative=Get-StreetPortableRelativePath -Root $rootFull -Path $full
        if($relative -match '^(?i)\.portable-runtime/'){continue}
        if($relative -match '^(?i)(?:StreetAdvisoryData|OpenClawState|PortableDiagnostics|SyncConflicts|sync-reports|HostArchive|Shortcuts|OpenClawManual)/'){continue}
        if($relative -ieq 'sync-baseline.json'){continue}
        if($relative -ieq 'portable-integrity.sha256'){continue}
        $length=[int64]$file.Length
        try{$fileSha=Get-StreetPortableFileSha256 -Path $full}catch{if(-not(Test-StreetPortableRootOnline -Root $rootFull)){throw ('PORTABLE_DRIVE_OFFLINE: portable root vanished while hashing '+$relative)};throw}
        $rows.Add([pscustomobject][ordered]@{relativePath=$relative;length=$length;sha256=$fileSha})
        $hashedCount++;$hashedBytes+=$length
        if($ShowProgress){
            $now=[DateTime]::UtcNow
            if($hashedCount -eq $totalCount -or ($hashedCount % 500) -eq 0 -or ($now-$lastProgress).TotalSeconds -ge 15){
                $pct=if($totalBytes -gt 0){[math]::Min(100.0,(100.0*$hashedBytes/$totalBytes))}elseif($totalCount -gt 0){100.0*$hashedCount/$totalCount}else{100.0}
                $elapsed=$now-$started
                Write-Host ('Portable integrity: '+[string]$hashedCount+'/'+[string]$totalCount+' files hashed | '+('{0:N2}' -f ($hashedBytes/1GB))+'/'+('{0:N2}' -f ($totalBytes/1GB))+' GB | '+('{0:N1}' -f $pct)+'% | elapsed '+('{0:hh\:mm\:ss}' -f $elapsed)) -ForegroundColor DarkCyan
                $lastProgress=$now
            }
        }
    }
    $inventory=[pscustomobject][ordered]@{schemaVersion=2;algorithm='SHA256';scope='immutable-runtime-payload';createdAt=(Get-Date).ToString('o');fileCount=$rows.Count;files=@($rows | ForEach-Object { $_ })}
    [void](Assert-StreetPortableRootOnline -Root $rootFull)
    [System.IO.File]::WriteAllText($outputFull,($inventory|ConvertTo-Json -Depth 8)+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    if($ShowProgress){Write-Host ('Portable integrity: inventory written | files='+[string]$rows.Count+' | '+('{0:N2}' -f ($hashedBytes/1GB))+' GB hashed') -ForegroundColor Green}
    return $inventory
    }catch{if(-not(Test-StreetPortableRootOnline -Root $rootFull)){throw ('PORTABLE_DRIVE_OFFLINE: portable root disappeared during inventory build: '+$rootFull)};throw}
    finally{Exit-StreetPortableIntegrityMutex -Lease $integrityLease}
}

function Test-StreetPortableIntegrityInventoryStructure {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$InventoryPath
    )
    $rootFull=[System.IO.Path]::GetFullPath($Root)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    if(-not(Test-Path -LiteralPath $InventoryPath -PathType Leaf)){return [pscustomobject]@{Success=$false;FileCount=0;Errors=@('portable-integrity.json is missing.')}}
    try{$inventory=Read-StreetPortableRuntimeJsonBounded -Path $InventoryPath -MaximumBytes 67108864 -Description 'portable integrity inventory'}catch{return [pscustomobject]@{Success=$false;FileCount=0;Errors=@('portable-integrity.json is not valid/bounded JSON: '+$_.Exception.Message)}}
    if([int]$inventory.schemaVersion -notin @(1,2)){$errors.Add('Unsupported portable integrity schema.')}
    if([string]$inventory.algorithm -ne 'SHA256'){$errors.Add('Portable integrity algorithm must be SHA256.')}
    $records=@($inventory.files)
    if([int]$inventory.fileCount -ne $records.Count){$errors.Add('Portable inventory fileCount does not match its records.')}
    $seen=@{}
    foreach($record in $records){
        $key=[string]$record.relativePath
        if([string]::IsNullOrWhiteSpace($key)){$errors.Add('Portable inventory contains an empty relative path.');continue}
        if($seen.ContainsKey($key)){$errors.Add('Duplicate/case-colliding portable inventory record: '+$key);continue};$seen[$key]=$true
        if([int64]$record.length -lt 0){$errors.Add('Invalid portable length: '+$key)}
        if([string]$record.sha256 -notmatch '^[0-9a-fA-F]{64}$'){$errors.Add('Invalid portable SHA256: '+$key)}
        try{[void](Resolve-StreetPortableRelativePath -Root $rootFull -RelativePath $key)}catch{$errors.Add($_.Exception.Message)}
    }
    return [pscustomobject][ordered]@{Success=($errors.Count -eq 0);FileCount=$records.Count;Errors=@($errors|ForEach-Object{$_})}
}

function Test-StreetPortableIntegrityInventory {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [string]$InventoryPath='',
        [switch]$ShowProgress
    )
    $rootFull=[System.IO.Path]::GetFullPath($Root)
    [void](Assert-StreetPortableRootOnline -Root $rootFull)
    if([string]::IsNullOrWhiteSpace($InventoryPath)){$InventoryPath=Join-Path $rootFull 'portable-integrity.json'}
    if(Get-Command Test-StreetPortableIntegrityInventoryCompiled -CommandType Function -ErrorAction SilentlyContinue){
        return Test-StreetPortableIntegrityInventoryCompiled -Root $rootFull -InventoryPath $InventoryPath -ShowProgress:$ShowProgress
    }
    $errors=New-Object 'System.Collections.Generic.List[string]'
    if(-not(Test-Path -LiteralPath $InventoryPath -PathType Leaf)){return [pscustomobject]@{Success=$false;FileCount=0;Errors=@('portable-integrity.json is missing.')}}
    try{$inventory=Read-StreetPortableRuntimeJsonBounded -Path $InventoryPath -MaximumBytes 67108864 -Description 'portable integrity inventory'}catch{return [pscustomobject]@{Success=$false;FileCount=0;Errors=@('portable-integrity.json is not valid/bounded JSON: '+$_.Exception.Message)}}
    if([int]$inventory.schemaVersion -notin @(1,2)){$errors.Add('Unsupported portable integrity schema.')}
    if([string]$inventory.algorithm -ne 'SHA256'){$errors.Add('Portable integrity algorithm must be SHA256.')}
    $records=@($inventory.files);$count=0;$seen=@{};[int64]$totalBytes=0
    foreach($record in $records){$totalBytes+=[int64]$record.length}
    [int64]$checkedBytes=0;$lastProgress=[DateTime]::UtcNow;$started=[DateTime]::UtcNow
    if($ShowProgress){Write-Host ('Portable verification: hashing '+[string]$records.Count+' inventoried files | '+('{0:N2}' -f ($totalBytes/1GB))+' GB total') -ForegroundColor Cyan}
    if([int]$inventory.fileCount -ne $records.Count){$errors.Add('Portable inventory fileCount does not match its records.')}
    foreach($record in $records){
        $count++
        $key=[string]$record.relativePath
        if($seen.ContainsKey($key)){$errors.Add('Duplicate/case-colliding portable inventory record: '+$key);continue};$seen[$key]=$true
        if([string]$record.sha256 -notmatch '^[0-9a-fA-F]{64}$'){$errors.Add('Invalid portable SHA256: '+$key);continue}
        try{$path=Resolve-StreetPortableRelativePath -Root $rootFull -RelativePath ([string]$record.relativePath)}catch{$errors.Add($_.Exception.Message);continue}
        if(-not(Test-Path -LiteralPath $path -PathType Leaf)){if(-not(Test-StreetPortableRootOnline -Root $rootFull)){throw ('PORTABLE_DRIVE_OFFLINE: portable root disappeared while verifying '+[string]$record.relativePath)};$errors.Add('Missing portable payload file: '+[string]$record.relativePath);continue}
        try{[void](Assert-StreetNoReparsePointAncestors -Path $path -Description 'portable inventory payload')}catch{$errors.Add($_.Exception.Message);continue}
        $item=Get-Item -LiteralPath $path -Force -ErrorAction Stop
        if([int64]$item.Length -ne [int64]$record.length){$errors.Add('Length mismatch: '+[string]$record.relativePath);continue}
        $actual=Get-StreetPortableFileSha256 -Path $path
        if($actual -ne ([string]$record.sha256).ToLowerInvariant()){$errors.Add('SHA256 mismatch: '+[string]$record.relativePath)}
        $checkedBytes+=[int64]$item.Length
        if($ShowProgress){
            $now=[DateTime]::UtcNow
            if($count -eq $records.Count -or ($count % 500) -eq 0 -or ($now-$lastProgress).TotalSeconds -ge 15){
                $pct=if($totalBytes -gt 0){[math]::Min(100.0,(100.0*$checkedBytes/$totalBytes))}elseif($records.Count -gt 0){100.0*$count/$records.Count}else{100.0}
                Write-Host ('Portable verification: '+[string]$count+'/'+[string]$records.Count+' files | '+('{0:N2}' -f ($checkedBytes/1GB))+'/'+('{0:N2}' -f ($totalBytes/1GB))+' GB | '+('{0:N1}' -f $pct)+'% | elapsed '+('{0:hh\:mm\:ss}' -f ($now-$started))) -ForegroundColor DarkCyan
                $lastProgress=$now
            }
        }
    }
    if($ShowProgress){Write-Host 'Portable verification: checking inventory completeness...' -ForegroundColor Cyan}
    try{
        foreach($file in @(Get-StreetPortableImmutableFiles -Root $rootFull)){
            $key=Get-StreetPortableRelativePath -Root $rootFull -Path $file.FullName
            if(-not $seen.ContainsKey($key)){$errors.Add('Uninventoried immutable payload: '+$key)}
        }
    }catch{$errors.Add($_.Exception.Message)}
    if($ShowProgress){Write-Host ('Portable verification: '+$(if($errors.Count -eq 0){'PASS'}else{'FAIL'})+' | files='+[string]$count) -ForegroundColor $(if($errors.Count -eq 0){'Green'}else{'Red'})}
    return [pscustomobject][ordered]@{Success=($errors.Count -eq 0);FileCount=$count;Errors=@($errors | ForEach-Object { $_ })}
}

function Test-StreetPortableKnowledgeSyncPreflight {
    param([Parameter(Mandatory=$true)][string]$Root)
    $rootFull=[IO.Path]::GetFullPath($Root)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    $integrityPath=Join-Path $rootFull 'portable-integrity.json'
    $checksumPath=Join-Path $rootFull 'portable-integrity.sha256'
    if(-not(Test-Path -LiteralPath (Join-Path $rootFull 'EXPORT-COMPLETE.txt') -PathType Leaf)){$errors.Add('EXPORT-COMPLETE.txt is missing.')}
    if(-not(Test-Path -LiteralPath $integrityPath -PathType Leaf)){$errors.Add('portable-integrity.json is missing.')}
    if(-not(Test-Path -LiteralPath $checksumPath -PathType Leaf)){$errors.Add('portable-integrity.sha256 is missing.')}
    if($errors.Count -gt 0){return [pscustomobject]@{Success=$false;CheckedFiles=0;Errors=@($errors|ForEach-Object{$_})}}
    $expected=([IO.File]::ReadAllText($checksumPath,[Text.Encoding]::UTF8)).Trim().ToLowerInvariant()
    if($expected -notmatch '^[0-9a-f]{64}$'){$errors.Add('portable-integrity.sha256 is invalid.')}
    elseif($expected -cne (Get-StreetPortableFileSha256 -Path $integrityPath)){$errors.Add('portable-integrity.json SHA256 does not match portable-integrity.sha256.')}
    try{$inventory=Read-StreetPortableRuntimeJsonBounded -Path $integrityPath -MaximumBytes 67108864 -Description 'portable integrity inventory'}catch{$errors.Add('portable-integrity.json is invalid/bounded JSON: '+$_.Exception.Message);$inventory=$null}
    $critical=@(
        'portable-runtime.json',
        'Application/lib/KnowledgeTransfer.ps1',
        'Application/lib/PortableSync.ps1',
        'Application/tools/SYNC-STREET-PORTABLE.ps1'
    )
    $checked=0
    if($null -ne $inventory){
        $records=@{};foreach($row in @($inventory.files)){$records[[string]$row.relativePath]=$row}
        foreach($relative in $critical){
            if(-not $records.ContainsKey($relative)){$errors.Add('Critical sync payload is absent from the immutable inventory: '+$relative);continue}
            try{$path=Resolve-StreetPortableRelativePath -Root $rootFull -RelativePath $relative}catch{$errors.Add($_.Exception.Message);continue}
            if(-not(Test-Path -LiteralPath $path -PathType Leaf)){$errors.Add('Critical sync payload is missing: '+$relative);continue}
            $item=Get-Item -LiteralPath $path -Force -ErrorAction Stop
            $record=$records[$relative]
            if([int64]$item.Length -ne [int64]$record.length){$errors.Add('Critical sync payload length mismatch: '+$relative);continue}
            $actual=Get-StreetPortableFileSha256 -Path $path
            if($actual -ne ([string]$record.sha256).ToLowerInvariant()){$errors.Add('Critical sync payload SHA256 mismatch: '+$relative);continue}
            $checked++
        }
    }
    return [pscustomobject][ordered]@{Success=($errors.Count -eq 0);CheckedFiles=$checked;Errors=@($errors|ForEach-Object{$_})}
}

function Test-StreetPortableOllamaModelStore {
    param([Parameter(Mandatory=$true)][string]$ModelsRoot)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    $root=[System.IO.Path]::GetFullPath($ModelsRoot)
    $manifestRoot=Join-Path $root 'manifests';$blobRoot=Join-Path $root 'blobs'
    if(-not(Test-Path -LiteralPath $manifestRoot -PathType Container)){$errors.Add('Ollama manifests directory is missing.')}
    if(-not(Test-Path -LiteralPath $blobRoot -PathType Container)){$errors.Add('Ollama blobs directory is missing.')}
    $manifestCount=0;$blobRefs=0
    if($errors.Count -eq 0){
        foreach($manifestFile in @(Get-ChildItem -LiteralPath $manifestRoot -File -Recurse -Force -ErrorAction Stop)){
            $manifestCount++
            try{$manifest=Read-StreetPortableRuntimeJsonBounded -Path $manifestFile.FullName -MaximumBytes 16777216 -Description 'Ollama model manifest'}catch{$errors.Add('Invalid or oversized Ollama manifest JSON: '+$manifestFile.FullName);continue}
            $digests=New-Object 'System.Collections.Generic.List[string]'
            if($null -ne $manifest.config -and -not[string]::IsNullOrWhiteSpace([string]$manifest.config.digest)){$digests.Add([string]$manifest.config.digest)}
            foreach($layer in @($manifest.layers)){if($null -ne $layer -and -not[string]::IsNullOrWhiteSpace([string]$layer.digest)){$digests.Add([string]$layer.digest)}}
            foreach($digest in $digests){
                $blobRefs++
                if($digest -notmatch '^sha256:([0-9a-fA-F]{64})$'){$errors.Add('Unsupported Ollama blob digest in '+$manifestFile.FullName+': '+$digest);continue}
                $blob=Join-Path $blobRoot ('sha256-'+$Matches[1].ToLowerInvariant())
                if(-not(Test-Path -LiteralPath $blob -PathType Leaf)){$errors.Add('Ollama manifest references missing blob: '+$digest)}
            }
        }
    }
    if($manifestCount -eq 0){$errors.Add('Ollama model store contains no manifests.')}
    return [pscustomobject][ordered]@{Success=($errors.Count -eq 0);ManifestCount=$manifestCount;BlobReferenceCount=$blobRefs;Errors=@($errors | ForEach-Object { $_ })}
}

function Copy-StreetPortableRuntimeDirectory {
    param(
        [Parameter(Mandatory=$true)][string]$Source,
        [Parameter(Mandatory=$true)][string]$Destination
    )
    $sourceFull=[System.IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Source))
    if(-not(Test-Path -LiteralPath $sourceFull -PathType Container)){throw ('Portable runtime directory not found: '+$sourceFull)}
    $rootItem=Get-Item -LiteralPath $sourceFull -Force -ErrorAction Stop
    if(($rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Portable runtime source cannot be a reparse point: '+$sourceFull)}
    foreach($item in @(Get-ChildItem -LiteralPath $sourceFull -Force -Recurse -ErrorAction Stop)){
        if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Portable runtime source contains a reparse point: '+$item.FullName)}
    }
    New-Item -ItemType Directory -Path $Destination -Force|Out-Null
    foreach($item in @(Get-ChildItem -LiteralPath $sourceFull -Force -ErrorAction Stop)){Copy-Item -LiteralPath $item.FullName -Destination $Destination -Recurse -Force}
}

function Find-StreetPortableRuntimeCommand {
    param(
        [Parameter(Mandatory=$true)][string]$RuntimeRoot,
        [Parameter(Mandatory=$true)][ValidateSet('ollama','openclaw')][string]$CommandName
    )
    if(-not(Test-Path -LiteralPath $RuntimeRoot -PathType Container)){throw ('Declared portable '+$CommandName+' runtime directory is missing: '+$RuntimeRoot)}
    $windows=if(Get-Command Test-StreetHostWindows -CommandType Function -ErrorAction SilentlyContinue){Test-StreetHostWindows}else{([System.IO.Path]::DirectorySeparatorChar -eq '\')}
    if($CommandName -eq 'ollama'){$allowed=if($windows){@('ollama.exe','ollama')}else{@('ollama','ollama.sh')}}
    else{$allowed=if($windows){@('openclaw.exe','openclaw.cmd','openclaw.bat','openclaw.ps1','openclaw')}else{@('openclaw','openclaw.sh','openclaw.ps1')}}
    $ranked=New-Object 'System.Collections.Generic.List[object]'
    foreach($item in @(Get-ChildItem -LiteralPath $RuntimeRoot -File -Recurse -Force -ErrorAction Stop|Sort-Object FullName)){
        $name=$item.Name.ToLowerInvariant();$priority=[array]::IndexOf($allowed,$name)
        if($priority -ge 0){$ranked.Add([pscustomobject]@{Item=$item;Priority=$priority})}
    }
    if($ranked.Count -eq 0){throw ('Declared portable '+$CommandName+' runtime does not contain a supported command.')}
    $bestPriority=[int](($ranked|Measure-Object -Property Priority -Minimum).Minimum)
    $best=@($ranked|Where-Object{[int]$_.Priority -eq $bestPriority})
    if($best.Count -gt 1){throw ('Declared portable '+$CommandName+' runtime is ambiguous at the preferred wrapper priority; found '+[string]$best.Count+' candidates.')}
    return [System.IO.Path]::GetFullPath($best[0].Item.FullName)
}

function Resolve-StreetPortableRuntimeCommand {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][ValidateSet('ollama','openclaw')][string]$CommandName,
        [bool]$PortableEnabled=$false,
        [AllowEmptyString()][string]$PortableCommandRelativePath=''
    )
    if($PortableEnabled){
        if([string]::IsNullOrWhiteSpace($PortableCommandRelativePath)){throw ('Portable '+$CommandName+' runtime is declared but its command path is missing from the manifest.')}
        $path=Resolve-StreetPortableRelativePath -Root $PortableRoot -RelativePath $PortableCommandRelativePath
        if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Portable '+$CommandName+' command is missing: '+$PortableCommandRelativePath)}
        return [pscustomobject][ordered]@{Name=$CommandName;Source='portable';Path=$path;Directory=(Split-Path -Parent $path)}
    }
    $commands=@(Get-Command $CommandName -CommandType Application,ExternalScript -All -ErrorAction SilentlyContinue)
    if($commands.Count -eq 0){throw ($CommandName+' is not available on this host and no portable runtime was bundled.')}
    $command=$commands[0]
    $commandPath=if($null -ne $command.PSObject.Properties['Path'] -and -not[string]::IsNullOrWhiteSpace([string]$command.Path)){[string]$command.Path}else{[string]$command.Source}
    if([string]::IsNullOrWhiteSpace($commandPath)){throw ('Resolved host '+$CommandName+' command has no executable/script path.')}
    return [pscustomobject][ordered]@{Name=$CommandName;Source='host';Path=$commandPath;Directory=(Split-Path -Parent $commandPath)}
}

function Add-StreetPortableRuntimeDirectoryToPath {
    param([Parameter(Mandatory=$true)][string]$Directory)
    $full=[System.IO.Path]::GetFullPath($Directory)
    $separator=[System.IO.Path]::PathSeparator
    $parts=@(([string]$env:PATH) -split [regex]::Escape([string]$separator)|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
    $present=$false
    foreach($part in $parts){try{if(([System.IO.Path]::GetFullPath([string]$part)).Equals($full,(Get-StreetPathComparison))){$present=$true;break}}catch{}}
    if(-not $present){$env:PATH=$full+[string]$separator+[string]$env:PATH}
}

function Convert-StreetPortableOpenClawWorkspacePath {
    param([AllowEmptyString()][string]$Value='',[Parameter(Mandatory=$true)][string]$SourceStateRoot,[Parameter(Mandatory=$true)][string]$PortableStateRoot)
    if([string]::IsNullOrWhiteSpace($Value)){return $Value}
    $normalized=$Value.Replace('\','/')
    if($normalized -eq '~/.openclaw' -or $normalized.StartsWith('~/.openclaw/',[System.StringComparison]::Ordinal)){
        $normalized=$SourceStateRoot.TrimEnd([char[]]@('\','/'))+$normalized.Substring(11)
    }
    return (Convert-StreetPortableSyncObjectPaths -Value $normalized -SourceRoot $SourceStateRoot -DestinationRoot $PortableStateRoot)
}

function Update-StreetPortableOpenClawConfigPaths {
    param([Parameter(Mandatory=$true)]$Config,[Parameter(Mandatory=$true)][string]$SourceStateRoot,[Parameter(Mandatory=$true)][string]$PortableStateRoot,[string]$SourceStreetRoot='',[string]$PortableStreetRoot='',[switch]$RequireContainedPaths)
    if($null -eq $Config -or $null -eq $Config.PSObject.Properties['agents'] -or $null -eq $Config.agents){return $Config}
    $nodes=New-Object 'System.Collections.Generic.List[object]'
    if($null -ne $Config.agents.PSObject.Properties['defaults'] -and $null -ne $Config.agents.defaults){$nodes.Add($Config.agents.defaults)}
    if($null -ne $Config.agents.PSObject.Properties['list']){foreach($agent in @($Config.agents.list)){if($null -ne $agent){$nodes.Add($agent)}}}
    if($null -ne $Config.agents.PSObject.Properties['entries'] -and $null -ne $Config.agents.entries){foreach($property in @($Config.agents.entries.PSObject.Properties)){if($null -ne $property.Value){$nodes.Add($property.Value)}}}
    foreach($node in $nodes){
        foreach($field in @('workspace','agentDir')){
            if($null -ne $node.PSObject.Properties[$field] -and -not[string]::IsNullOrWhiteSpace([string]$node.$field)){
                $value=Convert-StreetPortableOpenClawWorkspacePath -Value ([string]$node.$field) -SourceStateRoot $SourceStateRoot -PortableStateRoot $PortableStateRoot
                # Replacement learners have their own workspace inside Street's
                # data home, not necessarily inside .openclaw. Only this known
                # managed subtree is another allowed root; arbitrary externals fail.
                $managedLearner=$false
                if($SourceStreetRoot -and $PortableStreetRoot){
                    $sourceManaged=[System.IO.Path]::Combine($SourceStreetRoot,'learner-workspaces')
                    $destManaged=Join-Path $PortableStreetRoot 'learner-workspaces'
                    $mapped=Convert-StreetPortableSyncObjectPaths -Value $value -SourceRoot $sourceManaged -DestinationRoot $destManaged
                    if([string]$mapped -cne [string]$value){$managedLearner=$true;$value=[string]$mapped}
                    else{try{[void](Assert-StreetPathWithinRoot -Root $destManaged -Path $value);$managedLearner=$true}catch{}}
                    if($managedLearner){[void](Assert-StreetPathWithinRoot -Root $destManaged -Path $value)}
                }
                if($RequireContainedPaths -and -not $managedLearner){[void](Assert-StreetPathWithinRoot -Root $PortableStateRoot -Path $value)}
                $node.$field=$value
            }
        }
    }
    return $Config
}


function Update-StreetPortableOpenClawConfigPathsForDisposableSession {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$UsbOpenClawStateRoot,
        [Parameter(Mandatory=$true)][string]$DisposableOpenClawStateRoot,
        [Parameter(Mandatory=$true)][string]$StreetStateRoot
    )
    # v25.9: the portable openclaw.json is only a config seed. Any documented path
    # that still points into USB OpenClawState must be rebound into the disposable
    # host-local state before containment validation. Street learner-workspaces
    # remain on USB because StreetAdvisoryData is the durable intelligence authority.
    $Config=Update-StreetPortableOpenClawConfigPaths -Config $Config `
        -SourceStateRoot $UsbOpenClawStateRoot -PortableStateRoot $DisposableOpenClawStateRoot `
        -SourceStreetRoot $StreetStateRoot -PortableStreetRoot $StreetStateRoot
    if($null -ne $Config.PSObject.Properties['worktreeRoot'] -and -not[string]::IsNullOrWhiteSpace([string]$Config.worktreeRoot)){
        $Config.worktreeRoot=Convert-StreetPortableSyncObjectPaths -Value ([string]$Config.worktreeRoot) -SourceRoot $UsbOpenClawStateRoot -DestinationRoot $DisposableOpenClawStateRoot
    }
    $nodes=New-Object 'System.Collections.Generic.List[object]'
    if($null -ne $Config.PSObject.Properties['agents'] -and $null -ne $Config.agents){
        if($null -ne $Config.agents.PSObject.Properties['defaults'] -and $null -ne $Config.agents.defaults){$nodes.Add($Config.agents.defaults)}
        if($null -ne $Config.agents.PSObject.Properties['list']){foreach($agent in @($Config.agents.list)){if($null -ne $agent){$nodes.Add($agent)}}}
        if($null -ne $Config.agents.PSObject.Properties['entries'] -and $null -ne $Config.agents.entries){foreach($property in @($Config.agents.entries.PSObject.Properties)){if($null -ne $property.Value){$nodes.Add($property.Value)}}}
    }
    foreach($node in $nodes){
        foreach($field in @('cwd','repoRoot')){
            if($null -ne $node.PSObject.Properties[$field] -and -not[string]::IsNullOrWhiteSpace([string]$node.$field)){
                $node.$field=Convert-StreetPortableSyncObjectPaths -Value ([string]$node.$field) -SourceRoot $UsbOpenClawStateRoot -DestinationRoot $DisposableOpenClawStateRoot
            }
        }
        if($null -ne $node.PSObject.Properties['sandbox'] -and $null -ne $node.sandbox -and $null -ne $node.sandbox.PSObject.Properties['workspaceRoot'] -and -not[string]::IsNullOrWhiteSpace([string]$node.sandbox.workspaceRoot)){
            $node.sandbox.workspaceRoot=Convert-StreetPortableSyncObjectPaths -Value ([string]$node.sandbox.workspaceRoot) -SourceRoot $UsbOpenClawStateRoot -DestinationRoot $DisposableOpenClawStateRoot
        }
        if($null -ne $node.PSObject.Properties['runtime'] -and $null -ne $node.runtime -and $null -ne $node.runtime.PSObject.Properties['acp'] -and $null -ne $node.runtime.acp -and $null -ne $node.runtime.acp.PSObject.Properties['cwd'] -and -not[string]::IsNullOrWhiteSpace([string]$node.runtime.acp.cwd)){
            $node.runtime.acp.cwd=Convert-StreetPortableSyncObjectPaths -Value ([string]$node.runtime.acp.cwd) -SourceRoot $UsbOpenClawStateRoot -DestinationRoot $DisposableOpenClawStateRoot
        }
    }
    # Final fail-closed validation is intentionally limited to OpenClaw-owned
    # documented paths. Street learner-workspaces are validated by the existing
    # Street root allowance in Update-StreetPortableOpenClawConfigPaths.
    [void](Update-StreetPortableOpenClawConfigPaths -Config $Config -SourceStateRoot $DisposableOpenClawStateRoot -PortableStateRoot $DisposableOpenClawStateRoot -SourceStreetRoot $StreetStateRoot -PortableStreetRoot $StreetStateRoot -RequireContainedPaths)
    return $Config
}


function Update-StreetPortableOpenClawConfigPathsFromKnownPortableRoots {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [string[]]$KnownPortableRoots=@()
    )
    $destinationPortableRoot=[System.IO.Path]::GetFullPath($PortableRoot)
    $destinationStateRoot=Join-Path $destinationPortableRoot 'OpenClawState'
    $destinationStreetRoot=Join-Path $destinationPortableRoot 'StreetAdvisoryData'
    foreach($candidateRoot in @($KnownPortableRoots)){
        if([string]::IsNullOrWhiteSpace([string]$candidateRoot)){continue}
        try{$sourcePortableRoot=[System.IO.Path]::GetFullPath([string]$candidateRoot)}catch{throw ('Invalid known historical portable root: '+[string]$candidateRoot+'. '+$_.Exception.Message)}
        if($sourcePortableRoot.Equals($destinationPortableRoot,(Get-StreetPathComparison))){continue}
        $Config=Update-StreetPortableOpenClawConfigPaths -Config $Config `
            -SourceStateRoot ([System.IO.Path]::Combine($sourcePortableRoot,'OpenClawState')) `
            -PortableStateRoot $destinationStateRoot `
            -SourceStreetRoot ([System.IO.Path]::Combine($sourcePortableRoot,'StreetAdvisoryData')) `
            -PortableStreetRoot $destinationStreetRoot

        # F40: current OpenClaw schemas also expose host filesystem paths that
        # are not workspace/agentDir. Rebase only these documented path fields
        # when their value is actually rooted under a proven prior portable root.
        # Never recurse through arbitrary strings in openclaw.json: provider
        # credentials, tokens, URLs, and plugin data remain untouched.
        if($null -ne $Config.PSObject.Properties['worktreeRoot'] -and -not[string]::IsNullOrWhiteSpace([string]$Config.worktreeRoot)){
            $Config.worktreeRoot=Convert-StreetPortableSyncObjectPaths -Value ([string]$Config.worktreeRoot) -SourceRoot $sourcePortableRoot -DestinationRoot $destinationPortableRoot
        }
        # F49 portable plugins: the seed config references plugin package roots
        # under OpenClawState\npm\projects. Rebase those load paths exactly like
        # the other documented path fields so the payloads remain reachable after
        # a drive-letter move (for example E: -> F: on a new host).
        try{
            if($null -ne $Config.plugins -and $null -ne $Config.plugins.PSObject.Properties['load'] -and $null -ne $Config.plugins.load -and $null -ne $Config.plugins.load.PSObject.Properties['paths'] -and $null -ne $Config.plugins.load.paths){
                $rebaseLoadPaths=New-Object 'System.Collections.Generic.List[string]'
                foreach($loadPath in @($Config.plugins.load.paths)){
                    if($null -eq $loadPath -or [string]::IsNullOrWhiteSpace([string]$loadPath)){continue}
                    $rebaseLoadPaths.Add([string](Convert-StreetPortableSyncObjectPaths -Value ([string]$loadPath) -SourceRoot $sourcePortableRoot -DestinationRoot $destinationPortableRoot))
                }
                if($rebaseLoadPaths.Count -gt 0){$Config.plugins.load.paths=@($rebaseLoadPaths.ToArray())}
            }
        }catch{throw ('Could not rebase portable plugin load paths from '+$sourcePortableRoot+'. '+$_.Exception.Message)}
        $documentedNodes=New-Object 'System.Collections.Generic.List[object]'
        if($null -ne $Config.PSObject.Properties['agents'] -and $null -ne $Config.agents){
            if($null -ne $Config.agents.PSObject.Properties['defaults'] -and $null -ne $Config.agents.defaults){$documentedNodes.Add($Config.agents.defaults)}
            if($null -ne $Config.agents.PSObject.Properties['list']){foreach($agent in @($Config.agents.list)){if($null -ne $agent){$documentedNodes.Add($agent)}}}
            if($null -ne $Config.agents.PSObject.Properties['entries'] -and $null -ne $Config.agents.entries){foreach($property in @($Config.agents.entries.PSObject.Properties)){if($null -ne $property.Value){$documentedNodes.Add($property.Value)}}}
        }
        foreach($node in $documentedNodes){
            foreach($field in @('cwd','repoRoot')){
                if($null -ne $node.PSObject.Properties[$field] -and -not[string]::IsNullOrWhiteSpace([string]$node.$field)){
                    $node.$field=Convert-StreetPortableSyncObjectPaths -Value ([string]$node.$field) -SourceRoot $sourcePortableRoot -DestinationRoot $destinationPortableRoot
                }
            }
            if($null -ne $node.PSObject.Properties['sandbox'] -and $null -ne $node.sandbox -and $null -ne $node.sandbox.PSObject.Properties['workspaceRoot'] -and -not[string]::IsNullOrWhiteSpace([string]$node.sandbox.workspaceRoot)){
                $node.sandbox.workspaceRoot=Convert-StreetPortableSyncObjectPaths -Value ([string]$node.sandbox.workspaceRoot) -SourceRoot $sourcePortableRoot -DestinationRoot $destinationPortableRoot
            }
            if($null -ne $node.PSObject.Properties['runtime'] -and $null -ne $node.runtime -and $null -ne $node.runtime.PSObject.Properties['acp'] -and $null -ne $node.runtime.acp -and $null -ne $node.runtime.acp.PSObject.Properties['cwd'] -and -not[string]::IsNullOrWhiteSpace([string]$node.runtime.acp.cwd)){
                $node.runtime.acp.cwd=Convert-StreetPortableSyncObjectPaths -Value ([string]$node.runtime.acp.cwd) -SourceRoot $sourcePortableRoot -DestinationRoot $destinationPortableRoot
            }
        }
    }
    return $Config
}


function Update-StreetPortableLocation {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [switch]$ShowProgress
    )
    $root=[System.IO.Path]::GetFullPath($PortableRoot)
    $dataRoot=Join-Path $root 'StreetAdvisoryData'
    $locationPath=Join-Path $dataRoot 'config/portable-location.json'
    $lockPath=Join-Path $dataRoot 'runtime/workflow.lock.json'
    $lock=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'Street portable relocation' -Mode 'portable-relocation'
    try{
        $previous=''
        $location=$null
        if(Test-Path -LiteralPath $locationPath -PathType Leaf){
            [void](Assert-StreetNoReparsePointAncestors -Path $locationPath -Description 'portable location metadata')
            $location=Read-StreetPortableRuntimeJsonBounded -Path $locationPath -MaximumBytes 262144 -Description 'portable location metadata'
            if([int]$location.schemaVersion -ne 1){throw 'Invalid portable location metadata schema.'}
            $previous=[string]$location.root
        }elseif($null -ne $Manifest.PSObject.Properties['exportedPortableRoot']){$previous=[string]$Manifest.exportedPortableRoot}
        if([string]::IsNullOrWhiteSpace($previous)){throw 'Portable copy has no reliable prior location. Re-export it using the current Street Advisory release rather than guessing old drive paths.'}

        # Keep a bounded history of proven portable roots. Generic state relocation
        # deliberately excludes openclaw.json because it can contain credentials.
        # The isolated OpenClaw config phase uses this history to migrate only the
        # Street-owned workspace/agentDir fields before containment is enforced.
        $historyCandidates=@($previous)
        if($null -ne $location -and $null -ne $location.PSObject.Properties['priorRoots']){$historyCandidates+=@($location.priorRoots)}
        if($null -ne $Manifest.PSObject.Properties['exportedPortableRoot']){$historyCandidates+=@([string]$Manifest.exportedPortableRoot)}
        $priorRoots=@()
        foreach($candidate in @($historyCandidates)){
            if([string]::IsNullOrWhiteSpace([string]$candidate)){continue}
            try{$candidateFull=[System.IO.Path]::GetFullPath([string]$candidate)}catch{throw ('Invalid portable location history path: '+[string]$candidate+'. '+$_.Exception.Message)}
            if($candidateFull.Equals($root,(Get-StreetPathComparison))){continue}
            $alreadyPresent=$false
            foreach($existing in @($priorRoots)){if($candidateFull.Equals([string]$existing,(Get-StreetPathComparison))){$alreadyPresent=$true;break}}
            if(-not $alreadyPresent){$priorRoots+=@($candidateFull)}
            if($priorRoots.Count -ge 8){break}
        }

        $relocated=$false
        if(-not $root.Equals($previous,(Get-StreetPathComparison))){
            $relocated=$true
            if($ShowProgress){Write-Host ('Portable relocation: drive/root changed | from='+$previous+' | to='+$root) -ForegroundColor Cyan}
            # Each file is atomic, and the location marker commits LAST. An interrupted
            # relocation can retry the same old-to-new mapping without double rebasing.
            [void](Rebase-StreetPortableSyncTreeForDestination -Root $dataRoot -SourceRoot $previous -DestinationRoot $root -Scope street -ShowProgress:$ShowProgress)
            $openclawRoot=Join-Path $root 'OpenClawState'
            [void](Rebase-StreetPortableSyncTreeForDestination -Root $openclawRoot -SourceRoot $previous -DestinationRoot $root -Scope openclaw -ShowProgress:$ShowProgress)
            if($ShowProgress){Write-Host 'Portable relocation: state rebasing complete; committing portable location marker last.' -ForegroundColor Green}
        }elseif($ShowProgress){
            Write-Host ('Portable relocation: current root already matches saved location | '+$root) -ForegroundColor DarkGray
        }
        [void](Write-StreetJsonAtomic -Path $locationPath -Object ([pscustomobject]@{schemaVersion=1;root=$root;priorRoots=@($priorRoots)}) -Depth 5)
        return [pscustomobject]@{CurrentRoot=$root;PreviousRoot=$previous;Relocated=$relocated;KnownPriorRoots=@($priorRoots)}
    }finally{Exit-StreetControllerLock -LockPath $lockPath -LockRecord $lock}
}

# Capacity preflight deliberately runs before creating the destination payload.
# DriveInfo covers ordinary Windows drive-letter USB destinations; a mounted or
# network filesystem that cannot report capacity is refused rather than guessed.
function Assert-StreetPortableDestinationCapacity {
    param([Parameter(Mandatory=$true)][string]$Destination,[Parameter(Mandatory=$true)][int64]$RequiredBytes,[int64]$LargestFileBytes=0)
    $root=[IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Destination))
    $drive=New-Object System.IO.DriveInfo($root)
    if(-not $drive.IsReady){throw 'Destination drive is not ready.'}
    if($drive.DriveFormat -eq 'FAT32' -and $LargestFileBytes -gt 4294967295){throw 'FAT32 cannot hold a model blob this large. Use NTFS or exFAT; the exporter will not format or erase the drive.'}
    $reserve=[math]::Max([int64]67108864,[int64][math]::Ceiling($RequiredBytes*0.05))
    if([int64]$drive.AvailableFreeSpace -lt ($RequiredBytes+$reserve)){throw ('Insufficient free space. Need payload '+$RequiredBytes+' bytes plus '+$reserve+' bytes reserve; available '+$drive.AvailableFreeSpace+'.')}
    return [pscustomobject]@{RequiredBytes=$RequiredBytes;ReserveBytes=$reserve;AvailableBytes=[int64]$drive.AvailableFreeSpace;FileSystem=[string]$drive.DriveFormat}
}


function Get-StreetPortableLaunchControlClosure {
    [CmdletBinding()]
    param([switch]$OperationalOnly)
    # The full portable software upgrade/certification boundary is derived from the
    # package layout instead of a hand-maintained list. New operational code or
    # managed context assets automatically join normal U5/U4 on the release that
    # ships them, preventing mixed-version application code on the USB.
    #
    # Quick production-startup certification needs a narrower boundary: the quick
    # certification harness itself runs from the trusted extracted package and is
    # never part of the USB production runtime. A harness-only revision therefore
    # must not make an otherwise-current USB runtime fail U4 before startup. Keep
    # the files in the full closure for normal U5/U4, but omit them from the
    # operational handoff/quick-U4 scope.
    $packageCertificationOnly=@(
        'Application/RUN-STREET-QUICK-CERTIFICATION.ps1',
        'Application/RUN-STREET-QUICK-CERTIFICATION.bat',
        'Application/tools/street_regression_runner.py'
    )
    $paths=@(
        'START-STREET-PORTABLE.ps1',
        'START-STREET-PORTABLE.bat',
        'VERIFY-STREET-PORTABLE.ps1',
        'TEST-STREET-PORTABLE.ps1',
        'SYNC-STREET-PORTABLE.ps1',
        'Application/README.md',
        'Application/requirements-core.txt',
        'Application/PACKAGE-MANIFEST.json',
        'Application/SHA256SUMS.txt'
    )
    $applicationRoot=[System.IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
    if(-not(Test-Path -LiteralPath $applicationRoot -PathType Container)){throw ('Portable Application root is missing: '+$applicationRoot)}

    foreach($file in @(Get-ChildItem -LiteralPath $applicationRoot -File -Force -ErrorAction Stop)){
        if($file.Extension -notin @('.ps1','.bat')){continue}
        $relative=('Application/'+$file.Name)
        if($OperationalOnly -and $relative -in $packageCertificationOnly){continue}
        $paths += ('Application/'+$file.Name)
    }

    foreach($folderName in @('lib','tools','tests','agent-guides','agent-skills','data','third_party')){
        if($OperationalOnly -and $folderName -eq 'tests'){continue}
        $folder=Join-Path $applicationRoot $folderName
        if(-not(Test-Path -LiteralPath $folder -PathType Container)){throw ('Portable application dependency folder is missing: '+$folder)}
        foreach($file in @(Get-ChildItem -LiteralPath $folder -File -Force -Recurse -ErrorAction Stop)){
            if($folderName -eq 'lib' -and $file.Extension -notin @('.ps1','.bat')){continue}
            if($folderName -eq 'tools' -and $file.Extension -notin @('.ps1','.bat','.py','.sh')){continue}
            if($folderName -eq 'tests' -and $file.Extension -notin @('.py','.json')){continue}
            $relative=$file.FullName.Substring($applicationRoot.Length).TrimStart([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar)
            $portableRelative='Application/'+$relative.Replace('\','/')
            if($OperationalOnly -and $portableRelative -in $packageCertificationOnly){continue}
            $paths += $portableRelative
        }
    }
    return @($paths | Sort-Object -Unique)
}

function Assert-StreetPortableAuthoritativeStateRoots {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [string]$StreetRoot='',
        [string]$OpenClawRoot=''
    )
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    [void](Assert-StreetNoReparsePointAncestors -Path $portable -Description 'portable root')
    if([string]::IsNullOrWhiteSpace($StreetRoot)){$StreetRoot=Join-Path $portable 'StreetAdvisoryData'}
    if([string]::IsNullOrWhiteSpace($OpenClawRoot)){$OpenClawRoot=Join-Path $portable 'OpenClawState'}
    $street=[IO.Path]::GetFullPath($StreetRoot);$openclaw=[IO.Path]::GetFullPath($OpenClawRoot)
    foreach($pair in @(
        [pscustomobject]@{Name='StreetAdvisoryData';Path=$street},
        [pscustomobject]@{Name='OpenClawState';Path=$openclaw}
    )){
        [void](Assert-StreetNoReparsePointPath -Root $portable -Path ([string]$pair.Path) -Description ([string]$pair.Name))
        if(-not(Test-Path -LiteralPath ([string]$pair.Path) -PathType Container)){throw ('Authoritative portable state root is missing: '+[string]$pair.Path)}
    }
    foreach($relative in @('PortableDiagnostics','.portable-runtime')){
        $mutable=Join-Path $portable $relative
        if(Test-Path -LiteralPath $mutable){[void](Assert-StreetNoReparsePointPath -Root $portable -Path $mutable -Description ('portable mutable root '+$relative))}
    }
    return [pscustomobject]@{PortableRoot=$portable;StreetRoot=$street;OpenClawRoot=$openclaw}
}

function Get-StreetPortableObjectStringValues {
    param($Value,[int]$Depth=0)
    if($Depth -gt 32 -or $null -eq $Value){return @()}
    if($Value -is [string]){return ,([string]$Value)}
    if($Value -is [System.Collections.IDictionary]){
        $values=@()
        foreach($key in @($Value.Keys)){$values += @(Get-StreetPortableObjectStringValues -Value $Value[$key] -Depth ($Depth+1))}
        return @($values)
    }
    if($Value -is [System.Collections.IEnumerable]){
        $values=@()
        foreach($item in @($Value)){$values += @(Get-StreetPortableObjectStringValues -Value $item -Depth ($Depth+1))}
        return @($values)
    }
    if($Value -is [pscustomobject]){
        $values=@()
        foreach($property in @($Value.PSObject.Properties)){$values += @(Get-StreetPortableObjectStringValues -Value $property.Value -Depth ($Depth+1))}
        return @($values)
    }
    return @()
}

function Find-StreetPortableHistoricRootReferences {
    param(
        $Value,
        [Parameter(Mandatory=$true)][string[]]$KnownPortableRoots
    )
    $historicReferences=@()
    $roots=@($KnownPortableRoots|ForEach-Object{if(-not[string]::IsNullOrWhiteSpace([string]$_)){[IO.Path]::GetFullPath([string]$_).TrimEnd([char[]]@('\','/'))}}|Sort-Object -Unique)
    if($roots.Count -eq 0){return @()}
    foreach($text in @(Get-StreetPortableObjectStringValues -Value $Value)){
        $candidate=([string]$text).Trim()
        if([string]::IsNullOrWhiteSpace($candidate)){continue}
        foreach($historicRoot in $roots){
            if($candidate.Equals($historicRoot,[StringComparison]::OrdinalIgnoreCase) -or
               $candidate.StartsWith(($historicRoot+'\'),[StringComparison]::OrdinalIgnoreCase) -or
               $candidate.StartsWith(($historicRoot+'/'),[StringComparison]::OrdinalIgnoreCase)){
                $historicReferences += $historicRoot
                break
            }
        }
    }
    return @($historicReferences|Sort-Object -Unique)
}

function Assert-StreetPortableRuntimeFreeSpace {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[int64]$MinimumFreeBytes=2147483648)
    if($MinimumFreeBytes -lt 268435456){$MinimumFreeBytes=268435456}
    $root=[IO.Path]::GetPathRoot([IO.Path]::GetFullPath($PortableRoot))
    $drive=New-Object System.IO.DriveInfo($root)
    if(-not $drive.IsReady){throw 'Portable drive is not ready.'}
    $available=[int64]$drive.AvailableFreeSpace
    if($available -lt $MinimumFreeBytes){throw ('Portable drive free-space reserve is too low. Required at least '+[string]$MinimumFreeBytes+' bytes free; available '+[string]$available+' bytes. Free space before launching so learning/OpenClaw writes cannot exhaust the USB.')}
    return [pscustomobject]@{AvailableBytes=$available;MinimumFreeBytes=$MinimumFreeBytes;FileSystem=[string]$drive.DriveFormat}
}

function Test-StreetPortableGeneratedOpenClawRuntimeSurfaceRelativePath {
    param([Parameter(Mandatory=$true)][string]$RelativePath)
    $normalized=([string]$RelativePath).Replace('\','/').Trim('/')
    if([string]::IsNullOrWhiteSpace($normalized)){return $false}
    $segments=@($normalized -split '/')
    # Callers sometimes classify paths relative to the exact OpenClaw state root
    # (plugin-skills/...) and sometimes relative to its owned outer cache root
    # (O/plugin-skills/... or legacy OpenClawState/plugin-skills/...). Normalize
    # only that one proven state-root leaf; arbitrary deeper prefixes remain denied.
    if($segments.Count -gt 1 -and ([string]$segments[0]).ToLowerInvariant() -in @('o','openclawstate')){$segments=@($segments|Select-Object -Skip 1)}
    $first=([string]$segments[0]).ToLowerInvariant()
    # OpenClaw generates these from installed runtime/plugin state. They are not
    # authoritative user/agent state and may contain NTFS junctions/symlinks that
    # cannot be represented on exFAT. Never follow them during snapshot/commit.
    if($first -in @('plugin-skills','npm')){return $true}
    foreach($segment in $segments){if(([string]$segment).ToLowerInvariant() -eq 'node_modules'){return $true}}
    return $false
}

function Test-StreetPortableGeneratedOpenClawReparseRelativePath {
    param([Parameter(Mandatory=$true)][string]$RelativePath)
    return [bool](Test-StreetPortableGeneratedOpenClawRuntimeSurfaceRelativePath -RelativePath $RelativePath)
}

function Get-StreetPortableRegularFiles {
    param([Parameter(Mandatory=$true)][string]$Root)
    [void](Assert-StreetNoReparsePointAncestors -Path $Root -Description 'prepared runtime root')
    $queue=New-Object 'System.Collections.Generic.Stack[string]';$queue.Push([IO.Path]::GetFullPath($Root))
    while($queue.Count -gt 0){
        foreach($item in @(Get-ChildItem -LiteralPath $queue.Pop() -Force -ErrorAction Stop)){
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Prepared runtime contains a link: '+$item.FullName)}
            if($item.PSIsContainer){$queue.Push($item.FullName)}else{Write-Output $item}
        }
    }
}


function Test-StreetPortableDestinationWriteSafety {
    param([Parameter(Mandatory=$true)][string]$Destination)
    $probe=Join-Path $Destination ('.sa-fs-probe-'+[guid]::NewGuid().ToString('N')+'.txt')
    if(Test-Path -LiteralPath $probe){throw 'Unexpected filesystem probe collision.'}
    try{
        Write-StreetUtf8NoBom -Path $probe -Text 'first'
        Write-StreetUtf8NoBom -Path $probe -Text 'replacement'
        if([IO.File]::ReadAllText($probe,[Text.Encoding]::UTF8) -cne 'replacement'){throw 'Atomic replacement did not preserve the expected contents.'}
    }catch{throw ('Destination failed its create/atomic-replace test. No application payload was copied. '+$_.Exception.Message)}
    finally{if(Test-Path -LiteralPath $probe){Remove-Item -LiteralPath $probe -Force -ErrorAction Stop}}
    return [pscustomobject]@{Success=$true;Root=$Destination}
}

# F4 portable-finalization helpers. These discover only already-installed local
# runtimes; portable creation never downloads or installs a dependency.
function Invoke-StreetPortableCommandCapture {
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [string[]]$Arguments=@(),
        [ValidateRange(5,14400)][int]$TimeoutSeconds=120,
        [hashtable]$Environment=@{},
        [ValidateRange(0,300)][int]$ProgressIntervalSeconds=0,
        [string]$ProgressMessage='',
        [switch]$NonInteractive
    )
    if(-not(Test-Path -LiteralPath $FilePath -PathType Leaf)){throw ('Portable command is missing: '+$FilePath)}
    if(-not(Get-Command Get-StreetPowerShellExecutable -CommandType Function -ErrorAction SilentlyContinue)){throw 'HostAdapter must be loaded before portable command capture.'}
    $shell=Get-StreetPowerShellExecutable
    $quote={param([string]$Value) if(Get-Command ConvertTo-StreetNativeArgument -CommandType Function -ErrorAction SilentlyContinue){ConvertTo-StreetNativeArgument -Argument $Value}else{'"'+($Value -replace '"','\"')+'"'}}
    $start=New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName=$shell
    if([IO.Path]::GetExtension($FilePath).ToLowerInvariant() -eq '.ps1'){
        # F75: preserve each portable PowerShell script argv element separately. In
        # particular, never reconstruct E:\Street Advisory\... into a -Command
        # string where a second parser could split the path at the embedded space.
        if(-not(Get-Command Get-StreetPowerShellFileArguments -CommandType Function -ErrorAction SilentlyContinue)){throw 'HOST_ADAPTER_POWERSHELL_FILE_ARGUMENTS_UNAVAILABLE'}
        $processArgs=Get-StreetPowerShellFileArguments -ScriptPath $FilePath -Arguments $Arguments
        $processArgs=@($processArgs)
        if($NonInteractive){
            $nonInteractiveArgs=New-Object 'System.Collections.Generic.List[string]'
            $inserted=$false
            foreach($processArg in @($processArgs)){
                if(-not $inserted -and [string]$processArg -ceq '-File'){$nonInteractiveArgs.Add('-NonInteractive');$inserted=$true}
                $nonInteractiveArgs.Add([string]$processArg)
            }
            if(-not $inserted){$nonInteractiveArgs.Add('-NonInteractive')}
            $processArgs=@($nonInteractiveArgs.ToArray())
        }
        $start.Arguments=(@($processArgs|ForEach-Object{& $quote ([string]$_)}) -join ' ') # portable PowerShell script argv
    }else{
        $payload='& '+(& $quote $FilePath)
        foreach($argument in @($Arguments)){$payload+=' '+(& $quote ([string]$argument))}
        $shellArgs=@('-NoLogo','-NoProfile')
        if($NonInteractive){$shellArgs+=@('-NonInteractive')}
        if(Get-Command Test-StreetHostWindows -CommandType Function -ErrorAction SilentlyContinue){if(Test-StreetHostWindows){$shellArgs+=@('-ExecutionPolicy','Bypass')}}
        $shellArgs+=@('-Command',$payload)
        $start.Arguments=(@($shellArgs|ForEach-Object{& $quote ([string]$_)}) -join ' ')
    }
    $start.UseShellExecute=$false;$start.CreateNoWindow=$true;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
    foreach($key in @($Environment.Keys)){$start.EnvironmentVariables[[string]$key]=[string]$Environment[$key]}
    $process=New-Object System.Diagnostics.Process;$process.StartInfo=$start
    try{
        if(-not $process.Start()){throw 'Portable command process did not start.'}
        $processStartUtc=''
        try{$processStartUtc=$process.StartTime.ToUniversalTime().ToString('o')}catch{}
        if(Get-Command Register-StreetOwnedChildWithJobObject -CommandType Function -ErrorAction SilentlyContinue){[void](Register-StreetOwnedChildWithJobObject -Process $process)}
        $stdoutTask=$process.StandardOutput.ReadToEndAsync();$stderrTask=$process.StandardError.ReadToEndAsync()
        $waitClock=[Diagnostics.Stopwatch]::StartNew();$lastProgressSeconds=0.0;$timedOut=$false
        while(-not $process.WaitForExit(1000)){
            if($waitClock.Elapsed.TotalSeconds -ge $TimeoutSeconds){$timedOut=$true;break}
            if($ProgressIntervalSeconds -gt 0 -and ($waitClock.Elapsed.TotalSeconds-$lastProgressSeconds) -ge $ProgressIntervalSeconds){
                $lastProgressSeconds=$waitClock.Elapsed.TotalSeconds
                $message=if([string]::IsNullOrWhiteSpace($ProgressMessage)){'Portable command still running'}else{$ProgressMessage}
                Write-Host ($message+' | elapsed '+$waitClock.Elapsed.ToString('hh\:mm\:ss')+' / timeout '+[string]$TimeoutSeconds+'s') -ForegroundColor DarkCyan
            }
        }
        $waitClock.Stop()
        if($timedOut){
            $capturedDescendants=@()
            try{
                if((Get-Command Get-StreetProcessSnapshot -CommandType Function -ErrorAction SilentlyContinue) -and (Get-Command Get-StreetProcessDescendants -CommandType Function -ErrorAction SilentlyContinue)){
                    $capturedDescendants=@(Get-StreetProcessDescendants -RootProcessId ([int]$process.Id) -ProcessTable (Get-StreetProcessSnapshot))
                }
            }catch{$capturedDescendants=@()}
            $treeCleanupFailed=$false
            try{
                if(Get-Command Stop-StreetOwnedProcessTree -CommandType Function -ErrorAction SilentlyContinue){[void](Stop-StreetOwnedProcessTree -ProcessId ([int]$process.Id) -ProcessStartUtc $processStartUtc -GraceMilliseconds 500)}
                else{$process.Kill()}
            }catch{
                $treeCleanupFailed=$true
                try{$process.Kill()}catch{}
            }
            try{[void]$process.WaitForExit(5000)}catch{}
            $containmentUnresolved=$false
            try{$process.Refresh();$containmentUnresolved=(-not $process.HasExited)}catch{$containmentUnresolved=$true}
            if($treeCleanupFailed){$containmentUnresolved=$true}
            $remainingDescendants=New-Object 'System.Collections.Generic.List[int]'
            if(Get-Command Get-StreetProcessIdentity -CommandType Function -ErrorAction SilentlyContinue){
                foreach($descendant in @($capturedDescendants)){
                    if([string]::IsNullOrWhiteSpace([string]$descendant.ProcessStartUtc)){$remainingDescendants.Add([int]$descendant.ProcessId);continue}
                    try{
                        $identity=Get-StreetProcessIdentity -ProcessId ([int]$descendant.ProcessId) -ExpectedStartUtc ([string]$descendant.ProcessStartUtc)
                        if([bool]$identity.Alive -and [bool]$identity.MatchesExpected){$remainingDescendants.Add([int]$descendant.ProcessId)}
                    }catch{$remainingDescendants.Add([int]$descendant.ProcessId)}
                }
            }
            if($remainingDescendants.Count -gt 0){$containmentUnresolved=$true}
            try{[void]$stdoutTask.Wait(5000)}catch{}
            try{[void]$stderrTask.Wait(5000)}catch{}
            $stdout=if($stdoutTask.Status -eq [Threading.Tasks.TaskStatus]::RanToCompletion){[string]$stdoutTask.Result}else{''}
            $stderr=if($stderrTask.Status -eq [Threading.Tasks.TaskStatus]::RanToCompletion){[string]$stderrTask.Result}else{''}
            $timeoutMessage='Timed out after '+$TimeoutSeconds+' seconds.'
            if($containmentUnresolved){$timeoutMessage+=' RUNTIME_CONTAINMENT_UNRESOLVED: owned child or captured descendant did not confirm exit after identity-safe cleanup and the bounded post-cleanup wait.';if($remainingDescendants.Count -gt 0){$timeoutMessage+=' remainingDescendants='+($remainingDescendants.ToArray() -join ',')+'.'}}
            if([string]::IsNullOrWhiteSpace($stderr)){$stderr=$timeoutMessage}else{$stderr=($stderr.TrimEnd()+[Environment]::NewLine+$timeoutMessage)}
            $combined=($stdout+[Environment]::NewLine+$stderr).Trim()
            return [pscustomobject]@{Success=$false;ExitCode=124;StdOut=$stdout;StdErr=$stderr;Output=$combined;TimedOut=$true;ContainmentUnresolved=$containmentUnresolved;ProcessStartUtc=$processStartUtc}
        }
        $stdout=[string]$stdoutTask.Result;$stderr=[string]$stderrTask.Result;$exit=[int]$process.ExitCode
        $combined=($stdout+[Environment]::NewLine+$stderr).Trim()
        return [pscustomobject]@{Success=($exit -eq 0);ExitCode=$exit;StdOut=$stdout;StdErr=$stderr;Output=$combined;TimedOut=$false;ContainmentUnresolved=$false;ProcessStartUtc=$processStartUtc}
    }finally{$process.Dispose()}
}

function Get-StreetPortableInstalledOllamaRuntimeRoot {
    if(Get-Command Test-StreetHostWindows -CommandType Function -ErrorAction SilentlyContinue){if(-not(Test-StreetHostWindows)){throw 'Automatic Ollama runtime bundling is currently certified for Windows only.'}}
    $command=Get-Command ollama -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    if($null -eq $command){throw 'Installed Ollama executable was not found on PATH.'}
    $path=if($command.Source){[string]$command.Source}else{[string]$command.Path}
    if([string]::IsNullOrWhiteSpace($path)){throw 'Installed Ollama command has no executable path.'}
    $root=[IO.Path]::GetFullPath((Split-Path -Parent $path))
    if(-not(Test-Path -LiteralPath (Join-Path $root 'ollama.exe') -PathType Leaf)){throw ('Ollama installation root does not contain ollama.exe: '+$root)}
    return $root
}

function Get-StreetPortableInstalledNodeRuntimeRoot {
    if(Get-Command Test-StreetHostWindows -CommandType Function -ErrorAction SilentlyContinue){if(-not(Test-StreetHostWindows)){throw 'Automatic Node runtime bundling is currently certified for Windows only.'}}
    $command=Get-Command node -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    if($null -eq $command){throw 'Installed Node executable was not found on PATH.'}
    $path=if($command.Source){[string]$command.Source}else{[string]$command.Path}
    $root=[IO.Path]::GetFullPath((Split-Path -Parent $path))
    if(-not(Test-Path -LiteralPath (Join-Path $root 'node.exe') -PathType Leaf)){throw ('Node runtime root does not contain node.exe: '+$root)}
    return $root
}

function Get-StreetPortableInstalledPythonRuntimeRoot {
    if(-not(Get-Command Get-StreetPythonCommand -CommandType Function -ErrorAction SilentlyContinue)){throw 'HostAdapter Python discovery is unavailable.'}
    $python=Get-StreetPythonCommand
    $probeArgs=@($python.Prefix)+@('-c','import sys; print(sys.executable)')
    $probe=Invoke-StreetPortableCommandCapture -FilePath ([string]$python.Path) -Arguments $probeArgs -TimeoutSeconds 30
    if(-not $probe.Success){throw ('Could not resolve Street Python interpreter: '+[string]$probe.Output)}
    $lines=@(([string]$probe.StdOut) -split '[\r\n]+'|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
    if($lines.Count -eq 0){throw 'Street Python did not report sys.executable.'}
    $exe=[IO.Path]::GetFullPath(([string]$lines[$lines.Count-1]).Trim())
    if(-not(Test-Path -LiteralPath $exe -PathType Leaf)){throw ('Resolved Python executable does not exist: '+$exe)}
    $root=Split-Path -Parent $exe
    if(Test-Path -LiteralPath (Join-Path $root 'pyvenv.cfg') -PathType Leaf){throw 'Street Python resolves to a virtual environment, which is not safely relocatable. Use a normal installed Python runtime before creating the portable copy.'}
    if(-not(Test-Path -LiteralPath (Join-Path $root 'python.exe') -PathType Leaf)){throw ('Resolved Python runtime root does not contain python.exe: '+$root)}
    return [IO.Path]::GetFullPath($root)
}

function New-StreetPortableOpenClawRuntimeStage {
    param([Parameter(Mandatory=$true)][string]$StageRoot)
    if(Get-Command Test-StreetHostWindows -CommandType Function -ErrorAction SilentlyContinue){if(-not(Test-StreetHostWindows)){throw 'Automatic OpenClaw runtime bundling is currently certified for Windows only.'}}
    $command=Get-Command openclaw -CommandType Application,ExternalScript -ErrorAction SilentlyContinue|Select-Object -First 1
    if($null -eq $command){throw 'Installed OpenClaw command was not found on PATH.'}
    $path=if($null -ne $command.PSObject.Properties['Path'] -and -not[string]::IsNullOrWhiteSpace([string]$command.Path)){[string]$command.Path}else{[string]$command.Source}
    if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Installed OpenClaw command path could not be resolved.'}
    $sourceDir=[IO.Path]::GetFullPath((Split-Path -Parent $path));$stage=[IO.Path]::GetFullPath($StageRoot)
    if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Stop}
    New-Item -ItemType Directory -Path $stage -Force|Out-Null
    if([IO.Path]::GetExtension($path).ToLowerInvariant() -eq '.exe'){
        Copy-StreetPortableRuntimeDirectory -Source $sourceDir -Destination $stage
        return [pscustomobject]@{Root=$stage;SourceRoot=$sourceDir;Mode='standalone-executable'}
    }
    $npmPrefix=$sourceDir
    $packageRoot=Join-Path (Join-Path $npmPrefix 'node_modules') 'openclaw'
    if(-not(Test-Path -LiteralPath $packageRoot -PathType Container)){
        $npm=Get-Command npm -CommandType Application,ExternalScript -ErrorAction SilentlyContinue|Select-Object -First 1
        if($null -ne $npm){
            $npmPath=if($null -ne $npm.PSObject.Properties['Path'] -and $npm.Path){[string]$npm.Path}else{[string]$npm.Source}
            $prefixProbe=Invoke-StreetPortableCommandCapture -FilePath $npmPath -Arguments @('prefix','-g') -TimeoutSeconds 30
            if($prefixProbe.Success){$candidate=([string]$prefixProbe.StdOut).Trim();if(-not[string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath (Join-Path (Join-Path $candidate 'node_modules') 'openclaw') -PathType Container)){$npmPrefix=[IO.Path]::GetFullPath($candidate);$packageRoot=Join-Path (Join-Path $npmPrefix 'node_modules') 'openclaw'}}
        }
    }
    if(-not(Test-Path -LiteralPath $packageRoot -PathType Container)){throw ('OpenClaw appears to be script-based, but its npm package root was not found beside the command: '+$path)}
    foreach($name in @('openclaw.cmd','openclaw.ps1','openclaw.bat','openclaw')){ $wrapper=Join-Path $npmPrefix $name;if(Test-Path -LiteralPath $wrapper -PathType Leaf){Copy-Item -LiteralPath $wrapper -Destination (Join-Path $stage $name) -Force} }
    if(-not(Test-Path -LiteralPath (Join-Path $stage 'openclaw.cmd') -PathType Leaf) -and -not(Test-Path -LiteralPath (Join-Path $stage 'openclaw.ps1') -PathType Leaf)){throw 'OpenClaw npm runtime did not expose a portable command wrapper.'}
    Copy-StreetPortableRuntimeDirectory -Source (Join-Path $npmPrefix 'node_modules') -Destination (Join-Path $stage 'node_modules')
    return [pscustomobject]@{Root=$stage;SourceRoot=$npmPrefix;Mode='npm-prefix-node-modules'}
}

function Test-StreetPortableOllamaRequiredTag {
    param([Parameter(Mandatory=$true)][string]$ModelsRoot,[Parameter(Mandatory=$true)][string]$ModelTag)
    $parts=([string]$ModelTag).Split(':',2);$name=[string]$parts[0];$tag=if($parts.Count -gt 1){[string]$parts[1]}else{'latest'}
    $modelLeaf=($name -split '/')[-1]
    $manifestRoot=Join-Path $ModelsRoot 'manifests'
    if(-not(Test-Path -LiteralPath $manifestRoot -PathType Container)){return $false}
    foreach($file in @(Get-ChildItem -LiteralPath $manifestRoot -File -Recurse -ErrorAction SilentlyContinue)){
        if($file.Name -ceq $tag -and (Split-Path -Leaf $file.DirectoryName) -ceq $modelLeaf){return $true}
    }
    return $false
}
