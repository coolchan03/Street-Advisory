function Assert-StreetAtomicFileTarget {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path $Path -Description 'atomic file target')}
    $existing=$null
    try{$existing=Get-Item -LiteralPath $Path -Force -ErrorAction Stop}
    catch [System.Management.Automation.ItemNotFoundException]{return}
    catch [System.IO.FileNotFoundException]{return}
    catch [System.IO.DirectoryNotFoundException]{return}
    if($null -eq $existing){return}
    if(($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Refusing to atomically write through a reparse-point target: '+$Path)}
    if($existing.PSIsContainer){throw ('Atomic file target is a directory, not a file: '+$Path)}
}

function Get-StreetUtf8NoBomEncoding {
    if($null -eq $script:StreetUtf8NoBomEncoding){$script:StreetUtf8NoBomEncoding=New-Object System.Text.UTF8Encoding($false)}
    return $script:StreetUtf8NoBomEncoding
}

function Read-StreetUtf8Text {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('UTF-8 text file does not exist: '+$Path)}
    return [System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)
}

function New-StreetAtomicSiblingPath {
    param([Parameter(Mandatory=$true)][string]$TargetPath,[string]$Prefix='.sa-tmp-',[string]$Extension='.tmp')
    $parent=Split-Path -Parent $TargetPath
    if([string]::IsNullOrWhiteSpace($parent)){$parent=(Get-Location).Path}
    $candidate=Join-Path $parent ($Prefix+[Guid]::NewGuid().ToString('N').Substring(0,10)+$Extension)
    if(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path $candidate -Description 'atomic sibling file')}
    return $candidate
}

function Replace-StreetFileAtomically {
    param(
        [Parameter(Mandatory=$true)][string]$SourceTempPath,
        [Parameter(Mandatory=$true)][string]$DestinationPath,
        [int]$Attempts=4
    )
    if($Attempts -lt 1){$Attempts=1}
    if(-not(Test-Path -LiteralPath $SourceTempPath -PathType Leaf)){throw ('Atomic replacement source does not exist: '+$SourceTempPath)}
    Assert-StreetAtomicFileTarget -Path $DestinationPath

    for($attempt=1;$attempt -le $Attempts;$attempt++){
        if(-not(Test-Path -LiteralPath $SourceTempPath -PathType Leaf)){throw ('Atomic replacement source disappeared before commit: '+$SourceTempPath)}
        Assert-StreetAtomicFileTarget -Path $DestinationPath
        $replaceBackup=$null
        try{
            if([System.IO.File]::Exists($DestinationPath)){
                # .NET Framework File.Replace requires a real backup path. Keep that
                # scratch file in the same directory, but do not lengthen the target name.
                $replaceBackup=New-StreetAtomicSiblingPath -TargetPath $DestinationPath -Prefix '.sa-rb-' -Extension '.bak'
                [System.IO.File]::Replace($SourceTempPath,$DestinationPath,$replaceBackup,$true)
            }else{
                [System.IO.File]::Move($SourceTempPath,$DestinationPath)
            }
            return
        }catch [System.IO.FileNotFoundException]{
            if($attempt -ge $Attempts){throw}
            Start-Sleep -Milliseconds ([Math]::Min(250,[int](40*[Math]::Pow(2,($attempt-1)))))
        }catch [System.IO.IOException]{
            # Destination creation/deletion, short antivirus locks, and concurrent
            # replacement can race the existence check. Re-evaluate instead of
            # crashing the controller on the first transient filesystem event.
            if($attempt -ge $Attempts){throw}
            Start-Sleep -Milliseconds ([Math]::Min(250,[int](40*[Math]::Pow(2,($attempt-1)))))
        }finally{
            if($null -ne $replaceBackup -and (Test-Path -LiteralPath $replaceBackup -PathType Leaf)){Remove-Item -LiteralPath $replaceBackup -Force -ErrorAction SilentlyContinue}
        }
    }
}

function Write-StreetUtf8NoBom {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [AllowEmptyString()][string]$Text
    )
    $parent=Split-Path -Parent $Path
    if(-not [string]::IsNullOrWhiteSpace($parent)){
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description 'atomic file parent')}
        New-Item -ItemType Directory -Path $parent -Force|Out-Null
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -Description 'atomic file parent')}
    }
    Assert-StreetAtomicFileTarget -Path $Path
    $tmp=New-StreetAtomicSiblingPath -TargetPath $Path -Prefix '.sa-tmp-' -Extension '.tmp'
    try{
        [System.IO.File]::WriteAllText($tmp,$Text,(Get-StreetUtf8NoBomEncoding))
        Replace-StreetFileAtomically -SourceTempPath $tmp -DestinationPath $Path
    }finally{
        if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}
    }
}

function Initialize-StreetUtf8NoBomLog {
    param([Parameter(Mandatory=$true)][string]$Path)
    # Logs are diagnostic streams rather than transactional state. Initialize once
    # per controller run, then append individual lines instead of rewriting the
    # complete accumulated history on every message.
    Write-StreetUtf8NoBom -Path $Path -Text ''
}

function Add-StreetUtf8NoBomLine {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [AllowEmptyString()][string]$Text
    )
    $parent=Split-Path -Parent $Path
    if(-not [string]::IsNullOrWhiteSpace($parent)){
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description 'append log parent')}
        New-Item -ItemType Directory -Path $parent -Force|Out-Null
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -Description 'append log parent')}
    }
    Assert-StreetAtomicFileTarget -Path $Path
    [System.IO.File]::AppendAllText($Path,([string]$Text)+[Environment]::NewLine,(Get-StreetUtf8NoBomEncoding))
}

function Write-StreetJsonAtomic {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)]$Object,
        [int]$Depth=16,
        [string]$BackupPath=''
    )
    if($Depth -lt 2){$Depth=2}
    if(-not [string]::IsNullOrWhiteSpace($BackupPath) -and (Test-Path -LiteralPath $Path -PathType Leaf)){
        $backupParent=Split-Path -Parent $BackupPath
        if(-not [string]::IsNullOrWhiteSpace($backupParent)){
            if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $backupParent -AllowMissingLeaf -Description 'atomic backup parent')}
            New-Item -ItemType Directory -Path $backupParent -Force|Out-Null
            if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $backupParent -Description 'atomic backup parent')}
        }
        $backupTemp=New-StreetAtomicSiblingPath -TargetPath $BackupPath -Prefix '.sa-bak-' -Extension '.tmp'
        try{
            Copy-Item -LiteralPath $Path -Destination $backupTemp -Force -ErrorAction Stop
            Replace-StreetFileAtomically -SourceTempPath $backupTemp -DestinationPath $BackupPath
        }finally{
            if(Test-Path -LiteralPath $backupTemp -PathType Leaf){Remove-Item -LiteralPath $backupTemp -Force -ErrorAction SilentlyContinue}
        }
    }
    $json=($Object|ConvertTo-Json -Depth $Depth)+[Environment]::NewLine
    Write-StreetUtf8NoBom -Path $Path -Text $json
}

function Write-StreetPreservedUtf8NoBom {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [AllowEmptyString()][string]$Text
    )
    if(Test-Path -LiteralPath $Path -PathType Leaf){
        $parent=Split-Path -Parent $Path
        $leaf=[System.IO.Path]::GetFileNameWithoutExtension($Path)
        if($leaf.Length -gt 48){$leaf=$leaf.Substring(0,48).TrimEnd(' ','.','-')}
        $ext=[System.IO.Path]::GetExtension($Path)
        $backup=Join-Path $parent ($leaf+'.previous-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,6)+$ext)
        if(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path $backup -Description 'preserved backup file')}
        Copy-Item -LiteralPath $Path -Destination $backup -ErrorAction Stop
    }
    Write-StreetUtf8NoBom -Path $Path -Text $Text
}
