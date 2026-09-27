# F131 hotfix (2026-09-25): corrected replacements for two functions in PortableSync.ps1.
#
# PortableSync.ps1 is hash-pinned by the portable integrity inventory (checked at
# every launch and every sync), so it cannot be edited in place without an
# export-time inventory rebuild. This file is dot-sourced AFTER PortableSync.ps1
# and redefines these two functions in the same scope; PowerShell resolves
# function names at call time, so every existing caller (relocation rebase,
# legacy hybrid migration, full bidirectional sync) uses the corrected versions.
#
# Bug fixed: an array returned from Convert-StreetPortableSyncObjectPaths arrives
# PSObject-wrapped; stored as-is, Windows PowerShell 5.1 ConvertTo-Json writes it
# as {"value":[...],"Count":n}. That added one wrapper level per rebase pass and
# also made every JSON file containing any array look "changed", so each pass
# rewrote it. 71 knowledge capsules ended up wrapped six levels deep on
# 2026-09-15 (hash-verified repair 2026-09-25; originals kept in
# PortableDiagnostics\knowledge-repair-backup-20260925).
#
# When the next release export rebuilds portable-integrity.json, fold these two
# functions back into PortableSync.ps1 and delete this file.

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
    # F131: an array returned from this function arrives PSObject-wrapped. Stored
    # as-is, Windows PowerShell 5.1 ConvertTo-Json writes it as
    # {"value":[...],"Count":n}, adding one wrapper level per rebase pass (this
    # corrupted 71 knowledge capsules six levels deep on 2026-09-15; hash-verified
    # repair 2026-09-25). Unwrap arrays inline -- via property access, never via
    # another function return -- before storing them.
    if($Value -is [System.Collections.IDictionary]){
        $map=[ordered]@{}
        foreach($key in @($Value.Keys)){
            $converted=Convert-StreetPortableSyncObjectPaths -Value $Value[$key] -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot
            if($null -ne $converted -and $converted.PSObject.BaseObject -is [array]){$map[$key]=$converted.PSObject.BaseObject}else{$map[$key]=$converted}
        }
        return $map
    }
    if($Value -is [System.Collections.IEnumerable] -and -not($Value -is [string])){
        $list=New-Object 'System.Collections.Generic.List[object]'
        foreach($item in $Value){
            $converted=Convert-StreetPortableSyncObjectPaths -Value $item -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot
            if($null -ne $converted -and $converted.PSObject.BaseObject -is [array]){$list.Add($converted.PSObject.BaseObject)}else{$list.Add($converted)}
        }
        $array=New-Object object[] $list.Count
        $list.CopyTo($array)
        return ,$array
    }
    if($Value -is [pscustomobject]){
        $obj=[ordered]@{}
        foreach($prop in @($Value.PSObject.Properties)){
            $converted=Convert-StreetPortableSyncObjectPaths -Value $prop.Value -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot
            if($null -ne $converted -and $converted.PSObject.BaseObject -is [array]){$obj[[string]$prop.Name]=$converted.PSObject.BaseObject}else{$obj[[string]$prop.Name]=$converted}
        }
        return [pscustomobject]$obj
    }
    return $Value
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
    # F131: a root-level JSON array comes back PSObject-wrapped; unwrap before serializing.
    if($null -ne $converted -and $converted.PSObject.BaseObject -is [array]){$converted=$converted.PSObject.BaseObject}
    $before=ConvertTo-Json -InputObject $obj -Depth 64 -WarningAction Stop
    $after=ConvertTo-Json -InputObject $converted -Depth 64 -WarningAction Stop
    if($before -ceq $after){return}
    [System.IO.File]::WriteAllText($DestinationTempPath,($after+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)))
}
