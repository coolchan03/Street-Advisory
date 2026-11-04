[CmdletBinding()]
param(
    [switch]$Apply,
    [ValidateRange(1,720)][int]$MinimumSessionAgeHours=4,
    [ValidateRange(24,1440)][int]$UnownedSessionAgeHours=72,
    [ValidateRange(1,5)][int]$MaximumSessionDeletes=1,
    [ValidateRange(100,10000)][int]$MaximumSessionFiles=3500,
    [ValidateRange(1,250)][int]$MaximumDeleteMiB=120,
    [ValidateRange(1,500)][int]$MaximumTempFiles=120,
    [switch]$NoPause,
    [string]$PortableRootOverride=''
)
$ErrorActionPreference='Stop'
# This helper lives at Application/tools and resolves only its own P-drive tree.
$scriptRoot=if([string]::IsNullOrWhiteSpace($PortableRootOverride)){[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))}else{[IO.Path]::GetFullPath($PortableRootOverride)}
if(-not(Test-Path -LiteralPath (Join-Path $scriptRoot 'Application\lib\PortableEphemeralOpenClaw.ps1') -PathType Leaf)){throw 'CACHE_GC_WRONG_APPLICATION_ROOT'}
$drive=[IO.Path]::GetPathRoot($scriptRoot)
if($drive -ine 'P:\'){throw 'CACHE_GC_P_ONLY: refuse cleanup when program is not on P drive.'}
$cacheRoot=Join-Path $scriptRoot 'PortableDiagnostics\exam-temp\p-only'
$sessionBase=Join-Path $cacheRoot 'L\StreetAdvisoryAI\work\O'
$tempRoot=Join-Path $cacheRoot 'T'
$npmLogs=Join-Path $cacheRoot 'npm-cache\_logs'
$reportRoot=Join-Path $scriptRoot 'StreetAdvisoryData\maintenance\cache'
$reportPath=Join-Path $reportRoot 'LATEST.json'
if(-not(Test-Path -LiteralPath $cacheRoot -PathType Container)){throw 'P-only cache root is missing.'}
[IO.Directory]::CreateDirectory($reportRoot)|Out-Null
$lockFile=Join-Path $reportRoot 'cache-housekeeping.lock'
$lock=[IO.File]::Open($lockFile,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
$now=Get-Date
$sessionRemoved=0;$tempRemoved=0
$bytesRemoved=[long]0
$warnings=New-Object 'System.Collections.Generic.List[string]'
$rows=New-Object 'System.Collections.Generic.List[object]'
function Test-StreetCacheSubpath {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Ancestor)
    $full=[IO.Path]::GetFullPath($Path)
    $prefix=[IO.Path]::GetFullPath($Ancestor).TrimEnd('\')+'\'
    return $full.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)
}
function Test-StreetNoReparseTree {
    param([Parameter(Mandatory=$true)][string]$Root,[int]$MaxFiles=3500)
    $seen=0
    $queue=New-Object 'System.Collections.Generic.Queue[string]'
    $queue.Enqueue($Root)
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        $item=Get-Item -LiteralPath $current -Force -ErrorAction Stop
        if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){return [pscustomobject]@{Safe=$false;Files=$seen;Bytes=0;Reason='reparse point'}}
        $children=@(Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)
        foreach($child in $children){
            if(($child.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){return [pscustomobject]@{Safe=$false;Files=$seen;Bytes=0;Reason='reparse point child'}}
            $seen++
            if($seen -gt $MaxFiles){return [pscustomobject]@{Safe=$false;Files=$seen;Bytes=0;Reason='too many entries'}}
            if($child.PSIsContainer){$queue.Enqueue([string]$child.FullName)}
        }
    }
    return [pscustomobject]@{Safe=$true;Files=$seen;Reason=''}
}
try{
    if(Test-Path -LiteralPath $sessionBase -PathType Container){
        $candidates=@(Get-ChildItem -LiteralPath $sessionBase -Directory -Force |Sort-Object CreationTime)
        foreach($candidate in $candidates){
            if($sessionRemoved -ge $MaximumSessionDeletes -or $bytesRemoved -ge ([long]$MaximumDeleteMiB*1MB)){break}
            $leaf=[string]$candidate.Name
            if($leaf -cnotmatch '^s-[0-9a-f]{8}$'){continue}
            $folder=[string]$candidate.FullName
            if(-not(Test-StreetCacheSubpath -Path $folder -Ancestor $sessionBase)){throw 'Unsafe cache candidate path.'}
            $hours=($now-$candidate.CreationTime).TotalHours
            $ownerFile=Join-Path $folder 'owner.json'
            $ownerPresent=Test-Path -LiteralPath $ownerFile -PathType Leaf
            $minimumHours=if($ownerPresent){$MinimumSessionAgeHours}else{$UnownedSessionAgeHours}
            if($hours -lt $minimumHours){continue}
            $record=$null
            if($ownerPresent){
                try{$record=Get-Content -LiteralPath $ownerFile -Raw -ErrorAction Stop|ConvertFrom-Json -ErrorAction Stop}
                catch{$warnings.Add('Invalid owner file, skipped '+$leaf);continue}
                if([string]$record.purpose -cne 'street-disposable-openclaw'){ $warnings.Add('Unexpected owner purpose, skipped '+$leaf);continue }
                if([string]$record.sessionId -notmatch '^[0-9a-f]{32}$' -or -not ([string]$record.sessionId).StartsWith($leaf.Substring(2),[StringComparison]::Ordinal)){
                    $warnings.Add('Owner session identity mismatch, skipped '+$leaf);continue
                }
                $ownerProcessId=0
                try{$ownerProcessId=[int]$record.ownerPid}catch{}
                if($ownerProcessId -lt 1){$warnings.Add('No valid owner PID, skipped '+$leaf);continue}
                # Do not delete anything with a live owner. Skipping PID reuse
                # is conservative and safer than assuming a process is unrelated.
                if(Get-Process -Id $ownerProcessId -ErrorAction SilentlyContinue){continue}
            }
            # Never remove a session referenced by an active process command.
            $active=@(Get-CimInstance Win32_Process -ErrorAction Stop|Where-Object{
                $_.Name -match 'powershell.exe|node.exe|cmd.exe|python.exe' -and ([string]$_.CommandLine).IndexOf($folder,[StringComparison]::OrdinalIgnoreCase) -ge 0
            })
            if($active.Count -gt 0){continue}
            $safe=Test-StreetNoReparseTree -Root $folder -MaxFiles $MaximumSessionFiles
            if(-not $safe.Safe){$warnings.Add('Skipped '+$leaf+': '+$safe.Reason);continue}
            $size=[long]0
            foreach($file in @(Get-ChildItem -LiteralPath $folder -File -Recurse -Force -ErrorAction Stop)){$size += [long]$file.Length}
            if(($size+$bytesRemoved) -gt ([long]$MaximumDeleteMiB*1MB)){continue}
            $rows.Add([pscustomobject]@{kind='session';path=$folder;ageHours=[math]::Round($hours,1);bytes=$size;action=$(if($Apply){'delete'}else{'preview'})})
            if($Apply){
                try{
                    Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction Stop
                    if(Test-Path -LiteralPath $folder){throw 'Directory still present after cleanup'}
                    $sessionRemoved++;$bytesRemoved+=$size
                }catch{$warnings.Add('Deletion incomplete for '+$leaf+': '+$_.Exception.Message)}
            }
        }
    }
    foreach($spec in @(
        [pscustomobject]@{Path=(Join-Path $tempRoot 'node-compile-cache');AgeHours=48;Filter='*'},
        [pscustomobject]@{Path=(Join-Path $tempRoot 'openclaw');AgeHours=48;Filter='*'},
        [pscustomobject]@{Path=$npmLogs;AgeHours=168;Filter='*.log'}
    )){
        if($tempRemoved -ge $MaximumTempFiles){break}
        if(-not(Test-Path -LiteralPath $spec.Path -PathType Container)){continue}
        if(-not(Test-StreetCacheSubpath -Path $spec.Path -Ancestor $cacheRoot)){throw 'Temporary cache target escaped P drive.'}
        foreach($file in @(Get-ChildItem -LiteralPath $spec.Path -File -Force -Filter $spec.Filter -ErrorAction Stop|Sort-Object LastWriteTime)){
            if($tempRemoved -ge $MaximumTempFiles){break}
            if(($now-$file.LastWriteTime).TotalHours -lt $spec.AgeHours){continue}
            if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){continue}
            if(($bytesRemoved+[long]$file.Length) -gt ([long]$MaximumDeleteMiB*1MB)){break}
            $rows.Add([pscustomobject]@{kind='temp-file';path=[string]$file.FullName;ageHours=[math]::Round(($now-$file.LastWriteTime).TotalHours,1);bytes=[long]$file.Length;action=$(if($Apply){'delete'}else{'preview'})})
            if($Apply){
                try{Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop;$tempRemoved++;$bytesRemoved+=[long]$file.Length}
                catch{$warnings.Add('Temp-file cleanup skipped: '+$file.Name)}
            }
        }
    }
}finally{
    $summary=[pscustomobject][ordered]@{
        schemaVersion=1;scannedAt=(Get-Date).ToString('o');applied=[bool]$Apply
        sessionDirectoriesDeleted=$sessionRemoved;tempFilesDeleted=$tempRemoved;bytesReclaimed=$bytesRemoved
        warnings=@($warnings.ToArray());entries=@($rows.ToArray())
        protected=@('OllamaModels','OpenClawState','StreetAdvisoryData/learning','StreetAdvisoryData/dashboard/web-research','currently owned disposable sessions')
    }
    $tmpPath=Join-Path $reportRoot ('cache-run-'+[guid]::NewGuid().ToString('N')+'.json')
    [IO.File]::WriteAllText($tmpPath,($summary|ConvertTo-Json -Depth 7),[Text.UTF8Encoding]::new($false))
    try{Move-Item -LiteralPath $tmpPath -Destination $reportPath -Force -ErrorAction Stop}catch{Copy-Item $tmpPath $reportPath -Force;Remove-Item $tmpPath -Force -ErrorAction SilentlyContinue}
    $lock.Dispose()
}
$summary|Select-Object applied,sessionDirectoriesDeleted,tempFilesDeleted,bytesReclaimed|Format-List|Out-String|Write-Output
if($warnings.Count){foreach($warning in $warnings){Write-Warning $warning}}
