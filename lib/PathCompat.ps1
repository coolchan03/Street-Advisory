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
    if($pathFull.Equals($rootFull,[System.StringComparison]::OrdinalIgnoreCase)){return [bool]$AllowRoot}
    $prefix=$rootFull+[System.IO.Path]::DirectorySeparatorChar
    return $pathFull.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)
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
    if($pathFull.Equals($rootFull,[System.StringComparison]::OrdinalIgnoreCase)){return $pathFull}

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
        if([string]::IsNullOrWhiteSpace($parent) -or $parent.Equals($probe,[System.StringComparison]::OrdinalIgnoreCase)){break}
        $probe=$parent
    }
    return $full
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
