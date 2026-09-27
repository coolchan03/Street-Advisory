# Call only while holding the same cross-process writer lock as the append.
# Only generated archives are pruned; reports, evidence and knowledge are untouched.
function Invoke-StreetTextLogRollover {
    param([Parameter(Mandatory=$true)][string]$Path,[string]$Prefix='operator',
          [ValidateRange(1048576,1073741824)][long]$MaximumBytes=10485760,
          [ValidateRange(1,200)][int]$KeepArchives=30,[ValidateRange(1,3650)][int]$MaximumAgeDays=30)
    if($Prefix -notmatch '^[a-z][a-z0-9-]{0,30}$'){throw 'Invalid generated-log archive prefix.'}
    [void](Assert-StreetNoReparsePointAncestors -Path $Path -AllowMissingLeaf -Description 'log retention target')
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return}
    $source=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if($source.Length -lt $MaximumBytes){return}
    $extension=[IO.Path]::GetExtension($Path)
    if($extension -notin @('.txt','.jsonl')){throw 'Only operator text and prompt JSONL logs may roll over.'}
    $archive=Join-Path (Split-Path -Parent $Path) 'archive'
    [void](Assert-StreetNoReparsePointAncestors -Path $archive -AllowMissingLeaf -Description 'log archive directory')
    New-Item -ItemType Directory -Path $archive -Force|Out-Null
    $name=$Prefix+'-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')+'-'+[guid]::NewGuid().ToString('N')+$extension
    $destination=Join-Path $archive $name
    [IO.File]::Move($Path,$destination)
    # The caller's next append creates LATEST again. Open handles may prevent a move;
    # that failure is surfaced, never worked around by truncating the live log.
    $pattern='^'+[regex]::Escape($Prefix)+'-\d{8}-\d{9}-[a-f0-9]{32}'+[regex]::Escape($extension)+'$'
    $old=@(Get-ChildItem -LiteralPath $archive -File -Force|Where-Object{$_.Name -cmatch $pattern}|Sort-Object LastWriteTimeUtc -Descending)
    for($i=0;$i -lt $old.Count;$i++){
        if($i -lt $KeepArchives -and $old[$i].LastWriteTimeUtc -ge [datetime]::UtcNow.AddDays(-$MaximumAgeDays)){continue}
        [void](Assert-StreetNoReparsePointAncestors -Path $old[$i].FullName -Description 'generated old log archive')
        Remove-Item -LiteralPath $old[$i].FullName -Force -ErrorAction Stop
    }
}

function Get-StreetOperatorRetentionOptions {
    # Environment settings belong to the machine, not synced learner knowledge.
    $size=10;$keep=30;$age=30;$value=0
    if([int]::TryParse([string]$env:STREET_ADVISORY_LOG_MAX_MB,[ref]$value)){$size=[Math]::Max(1,[Math]::Min(1024,$value))}
    if([int]::TryParse([string]$env:STREET_ADVISORY_LOG_ARCHIVES,[ref]$value)){$keep=[Math]::Max(1,[Math]::Min(200,$value))}
    if([int]::TryParse([string]$env:STREET_ADVISORY_LOG_DAYS,[ref]$value)){$age=[Math]::Max(1,[Math]::Min(3650,$value))}
    return @{MaximumBytes=([long]$size*1048576);KeepArchives=$keep;MaximumAgeDays=$age}
}

function Invoke-StreetDiagnosticRetention {
    param(
        [Parameter(Mandatory=$true)][string]$Directory,
        [ValidateRange(20,2000)][int]$KeepFiles=200,
        [ValidateRange(1,3650)][int]$MaximumAgeDays=30
    )
    if(-not(Test-Path -LiteralPath $Directory -PathType Container)){return [pscustomobject]@{Removed=0;Kept=0}}
    [void](Assert-StreetNoReparsePointAncestors -Path $Directory -Description 'diagnostic retention directory')
    $files=@(
        Get-ChildItem -LiteralPath $Directory -File -Force -ErrorAction Stop |
            Where-Object { $_.Name -cmatch '^Street-Advisory-Diagnostics-\d{8}-\d{6}(?:-SHAREABLE)?\.(?:txt|json|md)$' } |
            Sort-Object LastWriteTimeUtc -Descending
    )
    $removed=0
    $cutoff=[datetime]::UtcNow.AddDays(-$MaximumAgeDays)
    for($i=0;$i -lt $files.Count;$i++){
        $file=$files[$i]
        if($i -lt $KeepFiles -and $file.LastWriteTimeUtc -ge $cutoff){continue}
        [void](Assert-StreetNoReparsePointAncestors -Path $file.FullName -Description 'generated diagnostic retention file')
        Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
        $removed++
    }
    return [pscustomobject]@{Removed=$removed;Kept=([Math]::Max(0,$files.Count-$removed))}
}

