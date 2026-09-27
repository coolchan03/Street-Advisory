# F136: Windows PowerShell 5.1 ships an extended-type 'Count' property for System.Array.
# Any array that has been wrapped in a PSObject (returned from a function, stored in a
# property, piped) then serializes through ConvertTo-Json as {"value":[...],"Count":n}
# instead of [...]. That silently corrupted Street's JSON state files. Removing that one
# type-data entry is the standard fix; .Count keeps working through PowerShell's intrinsic
# Count member. PowerShell 6+ never had the problem.
if($PSVersionTable.PSVersion.Major -lt 6){try{Remove-TypeData -TypeName System.Array -ErrorAction Stop}catch{}}

function Get-StreetPathComparison {
    # Linux paths are case-sensitive; do not accept a differently cased sibling.
    if([System.IO.Path]::DirectorySeparatorChar -eq '\'){return [System.StringComparison]::OrdinalIgnoreCase}
    return [System.StringComparison]::Ordinal
}

function Join-StreetRelativePath {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$RelativePath
    )
    if([string]::IsNullOrWhiteSpace($RelativePath)){throw 'Relative path cannot be empty.'}
    if([System.IO.Path]::IsPathRooted($RelativePath)){throw ('Relative path must not be rooted: '+$RelativePath)}
    $rootFull=[System.IO.Path]::GetFullPath($Root)
    $current=$rootFull
    foreach($segment in @($RelativePath -split '[\/]')){
        if([string]::IsNullOrWhiteSpace([string]$segment) -or [string]$segment -eq '.'){continue}
        if([string]$segment -eq '..'){throw ('Relative path traversal is not allowed: '+$RelativePath)}
        # Safeguard: lexical path construction must not depend on PowerShell's PSDrive cache.
        # A mounted removable volume can remain available to System.IO while Join-Path transiently
        # reports "Cannot find drive". Path.Combine performs no provider/drive lookup.
        $current=[System.IO.Path]::Combine($current,([string]$segment))
    }
    return (Assert-StreetPathWithinRoot -Root $rootFull -Path $current -Description 'relative path')
}

function Test-StreetPathWithinRoot {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$Path,
        [switch]$AllowRoot
    )
    try{
        $rootFull=[System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
        $pathFull=[System.IO.Path]::GetFullPath($Path).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    }catch{return $false}
    if($pathFull.Equals($rootFull,(Get-StreetPathComparison))){return [bool]$AllowRoot}
    $prefix=$rootFull+[System.IO.Path]::DirectorySeparatorChar
    return $pathFull.StartsWith($prefix,(Get-StreetPathComparison))
}

function Assert-StreetPathWithinRoot {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$Path,
        [switch]$AllowRoot,
        [string]$Description='path'
    )
    if(-not(Test-StreetPathWithinRoot -Root $Root -Path $Path -AllowRoot:$AllowRoot)){
        throw ('Refusing '+$Description+' outside protected root. root='+[System.IO.Path]::GetFullPath($Root)+'; path='+[System.IO.Path]::GetFullPath($Path))
    }
    return [System.IO.Path]::GetFullPath($Path)
}

function Assert-StreetNoReparsePointPath {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$Path,
        [switch]$AllowRoot,
        [switch]$AllowMissingLeaf,
        [string]$Description='path'
    )
    $rootFull=[System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $pathFull=Assert-StreetPathWithinRoot -Root $rootFull -Path $Path -AllowRoot:$AllowRoot -Description $Description

    $current=$rootFull
    if(Test-Path -LiteralPath $current){
        $item=Get-Item -LiteralPath $current -Force -ErrorAction Stop
        if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Refusing '+$Description+' through reparse-point root: '+$current)}
    }
    if($pathFull.Equals($rootFull,(Get-StreetPathComparison))){return $pathFull}

    $relative=$pathFull.Substring($rootFull.Length).TrimStart([char[]]@([System.IO.Path]::DirectorySeparatorChar,[System.IO.Path]::AltDirectorySeparatorChar))
    $segments=@($relative -split '[\\/]')
    for($i=0;$i -lt $segments.Count;$i++){
        if([string]::IsNullOrWhiteSpace([string]$segments[$i])){continue}
        $current=Join-Path $current ([string]$segments[$i])
        if(Test-Path -LiteralPath $current){
            $item=Get-Item -LiteralPath $current -Force -ErrorAction Stop
            if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Refusing '+$Description+' through reparse point: '+$current)}
        }else{
            if(-not $AllowMissingLeaf -or $i -lt ($segments.Count-1)){throw ('Expected '+$Description+' path component does not exist: '+$current)}
        }
    }
    return $pathFull
}

function Assert-StreetSafeRecursiveDeleteTarget {
    param(
        [Parameter(Mandatory=$true)][string]$ProtectedRoot,
        [Parameter(Mandatory=$true)][string]$Target,
        [string]$Description='recursive delete target'
    )
    $full=Assert-StreetNoReparsePointPath -Root $ProtectedRoot -Path $Target -Description $Description
    if(-not(Test-Path -LiteralPath $full -PathType Container)){throw ('Refusing recursive delete because target is not a directory: '+$full)}
    foreach($child in @(Get-ChildItem -LiteralPath $full -Force -Recurse -ErrorAction Stop)){
        if(($child.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Refusing recursive delete because the tree contains a reparse point: '+$child.FullName)}
    }
    return $full
}

function Assert-StreetNoReparsePointAncestors {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [switch]$AllowMissingLeaf,
        [string]$Description='path'
    )
    $full=[System.IO.Path]::GetFullPath($Path)
    $probe=$full
    if(-not(Test-Path -LiteralPath $probe)){
        if(-not $AllowMissingLeaf){throw ('Expected '+$Description+' does not exist: '+$full)}
        $probe=Split-Path -Parent $probe
        while(-not [string]::IsNullOrWhiteSpace($probe) -and -not(Test-Path -LiteralPath $probe)){$probe=Split-Path -Parent $probe}
    }
    if([string]::IsNullOrWhiteSpace($probe)){throw ('Could not find an existing ancestor for '+$Description+': '+$full)}
    while(-not [string]::IsNullOrWhiteSpace($probe)){
        $item=Get-Item -LiteralPath $probe -Force -ErrorAction Stop
        if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Refusing '+$Description+' through reparse point: '+$probe)}
        $parent=Split-Path -Parent $probe
        if([string]::IsNullOrWhiteSpace($parent) -or $parent.Equals($probe,(Get-StreetPathComparison))){break}
        $probe=$parent
    }
    return $full
}


function Assert-StreetPortableFilePathLength {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [int]$MaximumCharacters=0,
        [string]$Description='file path'
    )
    if($MaximumCharacters -lt 1){
        # Classic MAX_PATH is 260 including the terminating NUL, so a normal fully-qualified
        # file path may contain at most 259 visible characters. Directory creation keeps the
        # existing 248-character MAX_PATH-12 guard in Assert-StreetPortablePathLength.
        $MaximumCharacters=259
        if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){
            try{
                $pathProfile=Get-StreetAdvisoryReleaseProfile
                if($null -ne $pathProfile.PSObject.Properties['PortableFilePathMaxChars']){$MaximumCharacters=[int]$pathProfile.PortableFilePathMaxChars}
            }catch{}
        }
    }
    if($MaximumCharacters -lt 64){$MaximumCharacters=64}
    $full=[System.IO.Path]::GetFullPath($Path)
    if($full.Length -gt $MaximumCharacters){
        throw ('Refusing '+$Description+' because its full Windows file path is '+[string]$full.Length+' characters (portable file limit '+[string]$MaximumCharacters+'). The parent directory must also satisfy the stricter directory limit. Path: '+$full)
    }
    return $full
}

function Assert-StreetPortableExtendedFilePathLength {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [int]$MaximumCharacters=0,
        [string]$Description='extended file path'
    )
    if($MaximumCharacters -lt 1){
        # Safeguard: this budget is ONLY for file leaves handled by explicit Unicode
        # extended-length Win32 I/O. Directory creation remains capped at 248 and
        # ordinary atomic file APIs remain capped at 259. With a <=248 parent and a
        # <=255 filesystem leaf, 512 is a tight deterministic upper bound.
        $MaximumCharacters=512
        if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){
            try{
                $pathProfile=Get-StreetAdvisoryReleaseProfile
                if($null -ne $pathProfile.PSObject.Properties['PortableExtendedFilePathMaxChars']){$MaximumCharacters=[int]$pathProfile.PortableExtendedFilePathMaxChars}
            }catch{}
        }
    }
    if($MaximumCharacters -lt 260){$MaximumCharacters=260}
    $full=[System.IO.Path]::GetFullPath($Path)
    $leaf=[System.IO.Path]::GetFileName($full)
    if([string]::IsNullOrWhiteSpace($leaf)){throw ('Refusing '+$Description+' because it does not identify a file leaf: '+$full)}
    if($leaf.Length -gt 255){throw ('Refusing '+$Description+' because its filename component is '+[string]$leaf.Length+' characters (filesystem component limit 255): '+$full)}
    if($full.Length -gt $MaximumCharacters){
        throw ('Refusing '+$Description+' because its full extended Windows file path is '+[string]$full.Length+' characters (Street extended-file limit '+[string]$MaximumCharacters+'): '+$full)
    }
    return $full
}

function ConvertTo-StreetNativeExtendedFilePath {
    param([Parameter(Mandatory=$true)][string]$Path)
    $full=[System.IO.Path]::GetFullPath($Path)
    # Non-Windows build/test hosts keep their native path unchanged.
    if([System.IO.Path]::DirectorySeparatorChar -ne '\'){return $full}
    # Build device/UNC prefixes from explicit separator characters. PowerShell does not
    # treat backslash as an escape in single-quoted strings, so this also avoids the
    # historical two-backslash-as-one-separator source hazard.
    $slash=[string][char]92
    $doubleSlash=$slash+$slash
    $devicePrefix=$doubleSlash+'?'+$slash
    if($full.StartsWith($devicePrefix,[System.StringComparison]::Ordinal)){return $full}
    if($full.StartsWith($doubleSlash,[System.StringComparison]::Ordinal)){
        return ($devicePrefix+'UNC'+$slash+$full.Substring(2))
    }
    return ($devicePrefix+$full)
}

function Assert-StreetPortablePathLength {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [int]$MaximumCharacters=0,
        [string]$Description='path'
    )
    if($MaximumCharacters -lt 1){
        $MaximumCharacters=248
        if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){
            try{
                $pathProfile=Get-StreetAdvisoryReleaseProfile
                if($null -ne $pathProfile.PSObject.Properties['PortablePathMaxChars']){$MaximumCharacters=[int]$pathProfile.PortablePathMaxChars}
            }catch{}
        }
    }
    if($MaximumCharacters -lt 64){$MaximumCharacters=64}
    $full=[System.IO.Path]::GetFullPath($Path)
    if($full.Length -gt $MaximumCharacters){
        throw ('Refusing '+$Description+' because its full Windows path is '+[string]$full.Length+' characters (portable limit '+[string]$MaximumCharacters+'). Move Street Advisory/OpenClaw data closer to the drive root or shorten the source filename. Path: '+$full)
    }
    return $full
}
