# F136: Windows PowerShell 5.1 ships an extended-type 'Count' property for System.Array.
# Any array that has been wrapped in a PSObject (returned from a function, stored in a
# property, piped) then serializes through ConvertTo-Json as {"value":[...],"Count":n}
# instead of [...]. That silently corrupted Street's JSON state files. Removing that one
# type-data entry is the standard fix; .Count keeps working through PowerShell's intrinsic
# Count member. PowerShell 6+ never had the problem.
if($PSVersionTable.PSVersion.Major -lt 6){try{Remove-TypeData -TypeName System.Array -ErrorAction Stop}catch{}}

function Assert-StreetAtomicFileTarget {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(Get-Command Assert-StreetPortableFilePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortableFilePathLength -Path $Path -Description 'atomic file target')}elseif(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path $Path -Description 'atomic file target')}
    try{$attributes=[System.IO.File]::GetAttributes($Path)}
    catch [System.IO.FileNotFoundException]{return}
    catch [System.IO.DirectoryNotFoundException]{return}
    if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Refusing to atomically write through a reparse-point target: '+$Path)}
    if(($attributes -band [System.IO.FileAttributes]::Directory) -ne 0){throw ('Atomic file target is a directory, not a file: '+$Path)}
}

function Get-StreetUtf8NoBomEncoding {
    if($null -eq $script:StreetUtf8NoBomEncoding){$script:StreetUtf8NoBomEncoding=New-Object System.Text.UTF8Encoding($false)}
    return $script:StreetUtf8NoBomEncoding
}

function Initialize-StreetNativeLongPathFileIO {
    if([System.IO.Path]::DirectorySeparatorChar -ne '\'){return}
    if($null -ne ('StreetAdvisory.NativeLongPathFileIO' -as [type])){return}
    $source=@'
using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace StreetAdvisory {
    public static class NativeLongPathFileIO {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "CopyFileW")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool CopyFile(string existingFileName, string newFileName, bool failIfExists);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "DeleteFileW")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool DeleteFile(string fileName);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "SetFileAttributesW")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool SetFileAttributes(string fileName, uint fileAttributes);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "CreateFileW")]
        public static extern SafeFileHandle CreateFile(
            string fileName,
            uint desiredAccess,
            uint shareMode,
            IntPtr securityAttributes,
            uint creationDisposition,
            uint flagsAndAttributes,
            IntPtr templateFile);

        // Safeguard: Windows PowerShell 5.1 New-Object can stringify enum expressions
        // when binding the SafeFileHandle/FileAccess FileStream overload. Keep the
        // typed constructor inside C# so the PowerShell binder is never involved.
        public static FileStream OpenReadStream(SafeFileHandle handle)
        {
            if (handle == null) throw new ArgumentNullException("handle");
            return new FileStream(handle, FileAccess.Read);
        }
    }
}
'@
    Add-Type -TypeDefinition $source -Language CSharp -ErrorAction Stop
}

function ConvertTo-StreetNativeLongPathForIO {
    param([Parameter(Mandatory=$true)][string]$Path)
    if([System.IO.Path]::DirectorySeparatorChar -ne '\'){return [System.IO.Path]::GetFullPath($Path)}
    if(Get-Command ConvertTo-StreetNativeExtendedFilePath -CommandType Function -ErrorAction SilentlyContinue){return (ConvertTo-StreetNativeExtendedFilePath -Path $Path)}
    $full=[System.IO.Path]::GetFullPath($Path)
    $slash=[string][char]92;$doubleSlash=$slash+$slash;$devicePrefix=$doubleSlash+'?'+$slash
    if($full.StartsWith($devicePrefix,[System.StringComparison]::Ordinal)){return $full}
    if($full.StartsWith($doubleSlash,[System.StringComparison]::Ordinal)){return ($devicePrefix+'UNC'+$slash+$full.Substring(2))}
    return ($devicePrefix+$full)
}

function Copy-StreetFileBytesLongPathSafe {
    param(
        [Parameter(Mandatory=$true)][string]$SourcePath,
        [Parameter(Mandatory=$true)][string]$DestinationPath,
        [switch]$FailIfExists
    )
    if([System.IO.Path]::DirectorySeparatorChar -eq '\'){
        Initialize-StreetNativeLongPathFileIO
        $nativeSource=ConvertTo-StreetNativeLongPathForIO -Path $SourcePath
        $nativeDestination=ConvertTo-StreetNativeLongPathForIO -Path $DestinationPath
        $ok=[StreetAdvisory.NativeLongPathFileIO]::CopyFile($nativeSource,$nativeDestination,[bool]$FailIfExists)
        if(-not $ok){
            $code=[Runtime.InteropServices.Marshal]::GetLastWin32Error()
            $detail=(New-Object System.ComponentModel.Win32Exception -ArgumentList $code).Message
            throw ('STREET_NATIVE_FILE_COPY_FAILED: win32='+[string]$code+'; '+$detail+'; source='+[System.IO.Path]::GetFullPath($SourcePath)+'; destination='+[System.IO.Path]::GetFullPath($DestinationPath))
        }
        return
    }
    if($FailIfExists -and (Test-Path -LiteralPath $DestinationPath)){throw ('STREET_FILE_COPY_DESTINATION_EXISTS: '+[System.IO.Path]::GetFullPath($DestinationPath))}
    Copy-Item -LiteralPath $SourcePath -Destination $DestinationPath -Force -ErrorAction Stop
}

function Remove-StreetFileLongPathSafe {
    param([Parameter(Mandatory=$true)][string]$Path,[switch]$AllowMissing)
    $full=[System.IO.Path]::GetFullPath($Path)
    if([System.IO.Path]::DirectorySeparatorChar -eq '\'){
        Initialize-StreetNativeLongPathFileIO
        $native=ConvertTo-StreetNativeLongPathForIO -Path $full
        # Safeguard: disposable cache/transaction files may carry read-only attributes.
        # Normalize the file attribute before DeleteFileW, then delete through the
        # same extended-length Unicode path family used for copy/hash.
        [void][StreetAdvisory.NativeLongPathFileIO]::SetFileAttributes($native,[uint32]128)
        if([StreetAdvisory.NativeLongPathFileIO]::DeleteFile($native)){return $true}
        $code=[Runtime.InteropServices.Marshal]::GetLastWin32Error()
        if($AllowMissing -and ($code -eq 2 -or $code -eq 3)){return $false}
        $detail=(New-Object System.ComponentModel.Win32Exception -ArgumentList $code).Message
        throw ('STREET_NATIVE_FILE_DELETE_FAILED: win32='+[string]$code+'; '+$detail+'; path='+$full)
    }
    if(-not(Test-Path -LiteralPath $full -PathType Leaf)){if($AllowMissing){return $false};throw ('File does not exist: '+$full)}
    Remove-Item -LiteralPath $full -Force -ErrorAction Stop
    return $true
}

function Remove-StreetDirectoryLongPathSafe {
    param([Parameter(Mandatory=$true)][string]$Path,[switch]$AllowMissing)
    $full=[System.IO.Path]::GetFullPath($Path)
    if(-not[System.IO.Directory]::Exists($full)){if($AllowMissing){return $false};throw ('Directory does not exist: '+$full)}
    $attributes=[System.IO.File]::GetAttributes($full)
    if(($attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('STREET_DIRECTORY_DELETE_REPARSE_REFUSED: '+$full)}
    $safeAttributes=$attributes -band (-bnot ([System.IO.FileAttributes]::ReadOnly -bor [System.IO.FileAttributes]::System))
    if($safeAttributes -ne $attributes){[System.IO.File]::SetAttributes($full,$safeAttributes)}
    [System.IO.Directory]::Delete($full,$false)
    if([System.IO.Directory]::Exists($full)){throw ('STREET_DIRECTORY_DELETE_FAILED: '+$full)}
    return $true
}

function Remove-StreetDirectoryTreeLongPathSafe {
    param(
        [Parameter(Mandatory=$true)][string]$ProtectedRoot,
        [Parameter(Mandatory=$true)][string]$Target,
        [string]$Description='long-path-safe recursive delete target'
    )
    $full=Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $ProtectedRoot -Target $Target -Description $Description
    # Safeguard: validate the complete tree before the first deletion. Long file leaves
    # are removed with DeleteFileW; validated directories stay within the portable
    # directory budget and are then removed deepest-first with ordinary Directory.Delete.
    $items=@(Get-ChildItem -LiteralPath $full -Force -Recurse -ErrorAction Stop)
    foreach($file in @($items | Where-Object { -not $_.PSIsContainer }))
    {
        [void](Remove-StreetFileLongPathSafe -Path ([string]$file.FullName) -AllowMissing)
    }
    foreach($dir in @($items | Where-Object { $_.PSIsContainer } | Sort-Object { ([string]$_.FullName).Length } -Descending))
    {
        if([System.IO.Directory]::Exists([string]$dir.FullName)){[void](Remove-StreetDirectoryLongPathSafe -Path ([string]$dir.FullName))}
    }
    if([System.IO.Directory]::Exists($full)){[void](Remove-StreetDirectoryLongPathSafe -Path $full)}
    if([System.IO.Directory]::Exists($full)){throw ('STREET_LONG_PATH_TREE_DELETE_FAILED: '+$full)}
    return $true
}

function Get-StreetFileSha256Atomic {
    param([Parameter(Mandatory=$true)][string]$Path)
    $full=[System.IO.Path]::GetFullPath($Path)
    # Safeguard: Windows PowerShell 5.1 Get-FileHash can inherit classic MAX_PATH behavior.
    # Stream paths >=260 through CreateFileW with an explicit extended-length path instead.
    if([System.IO.Path]::DirectorySeparatorChar -eq '\' -and $full.Length -ge 260){
        Initialize-StreetNativeLongPathFileIO
        $native=ConvertTo-StreetNativeLongPathForIO -Path $full
        $handle=[StreetAdvisory.NativeLongPathFileIO]::CreateFile($native,[uint32]2147483648,[uint32]7,[IntPtr]::Zero,[uint32]3,[uint32]128,[IntPtr]::Zero)
        if($null -eq $handle -or $handle.IsInvalid){
            $code=[Runtime.InteropServices.Marshal]::GetLastWin32Error()
            if($null -ne $handle){$handle.Dispose()}
            $detail=(New-Object System.ComponentModel.Win32Exception -ArgumentList $code).Message
            throw ('SHA256 source file cannot be opened through long-path-safe Win32 I/O: win32='+[string]$code+'; '+$detail+'; '+$full)
        }
        $stream=$null;$sha=$null
        try{
            # Safeguard: typed C# construction avoids Windows PowerShell 5.1 New-Object enum-string binding.
            $stream=[StreetAdvisory.NativeLongPathFileIO]::OpenReadStream($handle)
            $sha=[System.Security.Cryptography.SHA256]::Create()
            $bytes=$sha.ComputeHash($stream)
            return ([BitConverter]::ToString($bytes)).Replace('-','').ToLowerInvariant()
        }finally{
            if($null -ne $sha){$sha.Dispose()}
            if($null -ne $stream){$stream.Dispose()}elseif($null -ne $handle){$handle.Dispose()}
        }
    }
    if(-not(Test-Path -LiteralPath $full -PathType Leaf)){throw ('SHA256 source file does not exist: '+$full)}
    return ([string](Get-FileHash -LiteralPath $full -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
}

function Read-StreetUtf8TextBounded {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(1,1073741824)][int64]$MaximumBytes=1048576,
        [string]$Description='UTF-8 input'
    )
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ($Description+' file does not exist: '+$Path)}
    $stream=$null;$reader=$null
    try{
        # Safeguard: size is checked on the opened handle before text allocation; atomic replacement is still allowed.
        $share=[System.IO.FileShare]::Read -bor [System.IO.FileShare]::Delete
        $stream=[System.IO.File]::Open($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,$share)
        if([int64]$stream.Length -gt [int64]$MaximumBytes){throw ($Description+' exceeds the '+[string]$MaximumBytes+' byte safety limit: '+$Path)}
        $reader=New-Object System.IO.StreamReader($stream,[System.Text.Encoding]::UTF8,$true,4096,$true)
        $text=$reader.ReadToEnd()
        if([int64][System.Text.Encoding]::UTF8.GetByteCount($text) -gt [int64]$MaximumBytes){throw ($Description+' grew beyond the '+[string]$MaximumBytes+' byte safety limit while being read: '+$Path)}
        return $text
    }finally{
        if($null -ne $reader){$reader.Dispose()}
        if($null -ne $stream){$stream.Dispose()}
    }
}

function Read-StreetJsonBounded {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(2,64)][int]$Depth=16,
        [ValidateRange(1,1073741824)][int64]$MaximumBytes=1048576,
        [string]$Description='JSON input'
    )
    $text=Read-StreetUtf8TextBounded -Path $Path -MaximumBytes $MaximumBytes -Description $Description
    try{return (ConvertFrom-Json -InputObject $text -ErrorAction Stop)}
    catch{throw ($Description+' is invalid JSON at '+$Path+': '+$_.Exception.Message)}
}

function Read-StreetUtf8Text {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('UTF-8 text file does not exist: '+$Path)}
    return [System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)
}

function Read-StreetUtf8SharedText {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('UTF-8 text file does not exist: '+$Path)}
    $stream=$null;$reader=$null
    try{
        $share=[System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
        $stream=[System.IO.File]::Open($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,$share)
        $reader=New-Object System.IO.StreamReader($stream,[System.Text.Encoding]::UTF8,$true,4096,$true)
        return $reader.ReadToEnd()
    }finally{
        if($null -ne $reader){$reader.Dispose()}
        if($null -ne $stream){$stream.Dispose()}
    }
}

function Read-StreetUtf8SharedTail {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(4096,4194304)][int]$MaximumBytes=131072,
        [ValidateRange(1000,1000000)][int]$MaximumCharacters=30000
    )
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('UTF-8 text file does not exist: '+$Path)}
    $stream=$null;$reader=$null
    try{
        $share=[System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
        $stream=[System.IO.File]::Open($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,$share)
        $offset=[Math]::Max([int64]0,([int64]$stream.Length-[int64]$MaximumBytes))
        if($offset -gt 0){[void]$stream.Seek($offset,[System.IO.SeekOrigin]::Begin)}
        $reader=New-Object System.IO.StreamReader($stream,[System.Text.Encoding]::UTF8,$true,4096,$true)
        $text=$reader.ReadToEnd()
        if($offset -gt 0){
            $firstNewline=$text.IndexOf("`n")
            if($firstNewline -ge 0){$text=$text.Substring($firstNewline+1)}
        }
        if($text.Length -gt $MaximumCharacters){$text=$text.Substring($text.Length-$MaximumCharacters)}
        return $text
    }finally{
        if($null -ne $reader){$reader.Dispose()}
        if($null -ne $stream){$stream.Dispose()}
    }
}

function New-StreetAtomicSiblingPath {
    param([Parameter(Mandatory=$true)][string]$TargetPath,[string]$Prefix='.sa-tmp-',[string]$Extension='.tmp')
    $targetFull=[System.IO.Path]::GetFullPath($TargetPath)
    $parent=[System.IO.Path]::GetDirectoryName($targetFull)
    if([string]::IsNullOrWhiteSpace($parent)){$parent=(Get-Location).Path}
    # Safeguard: lexical sibling construction must not depend on PowerShell PSDrive state.
    $candidate=[System.IO.Path]::Combine($parent,($Prefix+[Guid]::NewGuid().ToString('N').Substring(0,10)+$Extension))
    if(Get-Command Assert-StreetPortableFilePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortableFilePathLength -Path $candidate -Description 'atomic sibling file')}elseif(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path $candidate -Description 'atomic sibling file')}
    return $candidate
}

function Replace-StreetFileAtomically {
    param(
        [Parameter(Mandatory=$true)][string]$SourceTempPath,
        [Parameter(Mandatory=$true)][string]$DestinationPath,
        [int]$Attempts=8
    )
    if($Attempts -lt 1){$Attempts=1}
    if(-not(Test-Path -LiteralPath $SourceTempPath -PathType Leaf)){
        $targetVolume=''
        try{$targetVolume=[System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($DestinationPath))}catch{}
        if(-not[string]::IsNullOrWhiteSpace($targetVolume) -and -not[System.IO.Directory]::Exists($targetVolume)){throw ('ATOMIC_TARGET_VOLUME_UNAVAILABLE: '+$targetVolume+' | source='+$SourceTempPath+' | destination='+$DestinationPath)}
        throw ('Atomic replacement source does not exist: '+$SourceTempPath)
    }
    $destinationParent=Split-Path -Parent $DestinationPath
    if(-not[string]::IsNullOrWhiteSpace($destinationParent) -and (Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue)){
        [void](Assert-StreetNoReparsePointAncestors -Path $destinationParent -AllowMissingLeaf -Description 'atomic replacement parent')
    }
    Assert-StreetAtomicFileTarget -Path $DestinationPath
    $sourceSha=Get-StreetFileSha256Atomic -Path $SourceTempPath

    for($attempt=1;$attempt -le $Attempts;$attempt++){
        if(-not(Test-Path -LiteralPath $SourceTempPath -PathType Leaf)){
            $targetVolume=''
            try{$targetVolume=[System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($DestinationPath))}catch{}
            if(-not[string]::IsNullOrWhiteSpace($targetVolume) -and -not[System.IO.Directory]::Exists($targetVolume)){throw ('ATOMIC_TARGET_VOLUME_UNAVAILABLE: '+$targetVolume+' | source='+$SourceTempPath+' | destination='+$DestinationPath)}
            throw ('Atomic replacement source disappeared before commit: '+$SourceTempPath)
        }
        Assert-StreetAtomicFileTarget -Path $DestinationPath
        $replaceBackup=$null;$originalSha='';$committed=$false
        try{
            if([System.IO.File]::Exists($DestinationPath)){
                $originalSha=Get-StreetFileSha256Atomic -Path $DestinationPath
                # Safeguard: File.Replace rollback bytes remain until destination SHA verifies.
                $replaceBackup=New-StreetAtomicSiblingPath -TargetPath $DestinationPath -Prefix '.sa-rb-' -Extension '.bak'
                [System.IO.File]::Replace($SourceTempPath,$DestinationPath,$replaceBackup,$true)
            }else{
                [System.IO.File]::Move($SourceTempPath,$DestinationPath)
            }
            $destinationSha=Get-StreetFileSha256Atomic -Path $DestinationPath
            if($destinationSha -cne $sourceSha){
                if($null -ne $replaceBackup -and (Test-Path -LiteralPath $replaceBackup -PathType Leaf)){
                    $backupSha=Get-StreetFileSha256Atomic -Path $replaceBackup
                    if(-not[string]::IsNullOrWhiteSpace($originalSha) -and $backupSha -cne $originalSha){throw ('ATOMIC_REPLACE_BACKUP_HASH_MISMATCH: rollback retained at '+$replaceBackup)}
                    $rollbackTemp=New-StreetAtomicSiblingPath -TargetPath $DestinationPath -Prefix '.sa-rollback-' -Extension '.tmp'
                    $failedDestinationBackup=New-StreetAtomicSiblingPath -TargetPath $DestinationPath -Prefix '.sa-failed-destination-' -Extension '.bak'
                    try{
                        Copy-Item -LiteralPath $replaceBackup -Destination $rollbackTemp -Force -ErrorAction Stop
                        if((Get-StreetFileSha256Atomic -Path $rollbackTemp) -cne $backupSha){throw ('ATOMIC_REPLACE_ROLLBACK_SOURCE_VERIFY_FAILED: recovery backup retained at '+$replaceBackup)}
                        # Windows PowerShell/.NET Framework File.Replace requires a real backup path.
                        [System.IO.File]::Replace($rollbackTemp,$DestinationPath,$failedDestinationBackup,$true)
                        if((Get-StreetFileSha256Atomic -Path $DestinationPath) -cne $backupSha){throw ('ATOMIC_REPLACE_ROLLBACK_VERIFY_FAILED: recovery backup retained at '+$replaceBackup)}
                        if(Test-Path -LiteralPath $failedDestinationBackup -PathType Leaf){Remove-Item -LiteralPath $failedDestinationBackup -Force -ErrorAction Stop}
                    }finally{
                        if(Test-Path -LiteralPath $rollbackTemp -PathType Leaf){Remove-Item -LiteralPath $rollbackTemp -Force -ErrorAction SilentlyContinue}
                        # Safeguard: a failed-destination backup is retained unless rollback was fully verified and cleanup succeeded.
                    }
                }
                throw ('ATOMIC_REPLACE_COMMIT_VERIFY_FAILED: destination SHA does not match source; recovery evidence retained where available. destination='+$DestinationPath)
            }
            $committed=$true
            if($null -ne $replaceBackup -and (Test-Path -LiteralPath $replaceBackup -PathType Leaf)){Remove-Item -LiteralPath $replaceBackup -Force -ErrorAction SilentlyContinue}
            return
        }catch [System.IO.FileNotFoundException]{
            # A created rollback file makes the result ambiguous; preserve it and fail closed instead of retrying over evidence.
            if($null -ne $replaceBackup -and (Test-Path -LiteralPath $replaceBackup -PathType Leaf)){throw ('ATOMIC_REPLACE_AMBIGUOUS: replacement failed after rollback material was created; retained at '+$replaceBackup+'. '+$_.Exception.Message)}
            if($attempt -ge $Attempts){throw}
            Start-Sleep -Milliseconds ([Math]::Min(1000,[int](40*[Math]::Pow(2,($attempt-1)))))
        }catch [System.IO.IOException]{
            if($null -ne $replaceBackup -and (Test-Path -LiteralPath $replaceBackup -PathType Leaf)){
                # If the replacement actually committed but the API surfaced an I/O error, SHA verification can resolve it safely.
                try{if((Get-StreetFileSha256Atomic -Path $DestinationPath) -ceq $sourceSha){Remove-Item -LiteralPath $replaceBackup -Force -ErrorAction SilentlyContinue;return}}catch{}
                throw ('ATOMIC_REPLACE_AMBIGUOUS: replacement failed with recovery backup retained at '+$replaceBackup+'. '+$_.Exception.Message)
            }
            if($attempt -ge $Attempts){throw}
            Start-Sleep -Milliseconds ([Math]::Min(1000,[int](40*[Math]::Pow(2,($attempt-1)))))
        }catch [System.UnauthorizedAccessException]{
            # Windows reports a delete-pending or AV/indexer-held target as access denied; it is transient, so retry like a sharing violation unless rollback material exists.
            if($null -ne $replaceBackup -and (Test-Path -LiteralPath $replaceBackup -PathType Leaf)){
                throw ('ATOMIC_REPLACE_FAILED_RECOVERY_RETAINED: '+$replaceBackup+' | '+$_.Exception.Message)
            }
            if($attempt -ge $Attempts){throw}
            Start-Sleep -Milliseconds ([Math]::Min(1000,[int](40*[Math]::Pow(2,($attempt-1)))))
        }catch{
            if($null -ne $replaceBackup -and (Test-Path -LiteralPath $replaceBackup -PathType Leaf)){
                throw ('ATOMIC_REPLACE_FAILED_RECOVERY_RETAINED: '+$replaceBackup+' | '+$_.Exception.Message)
            }
            throw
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

function Write-StreetUtf8NoBomDurable {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [AllowEmptyString()][string]$Text
    )
    $parent=Split-Path -Parent $Path
    if(-not [string]::IsNullOrWhiteSpace($parent)){
        # Safeguard: durable authoritative writes must not traverse ancestor reparses.
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description 'durable atomic file parent')}
        New-Item -ItemType Directory -Path $parent -Force|Out-Null
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -Description 'durable atomic file parent')}
    }
    Assert-StreetAtomicFileTarget -Path $Path
    $tmp=New-StreetAtomicSiblingPath -TargetPath $Path -Prefix '.sa-durable-' -Extension '.tmp'
    $stream=$null
    try{
        $bytes=(Get-StreetUtf8NoBomEncoding).GetBytes([string]$Text)
        $stream=New-Object System.IO.FileStream($tmp,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::None,4096,[System.IO.FileOptions]::WriteThrough)
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush($true)
        $stream.Dispose();$stream=$null
        Replace-StreetFileAtomically -SourceTempPath $tmp -DestinationPath $Path
        $readBack=[System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)
        if($readBack -cne [string]$Text){throw ('Durable atomic write read-back verification failed: '+$Path)}
    }finally{
        if($null -ne $stream){$stream.Dispose()}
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
        [Parameter(Mandatory=$true)][AllowEmptyCollection()]$Object,
        [int]$Depth=16,
        [string]$BackupPath='',
        [switch]$Durable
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
            # Safeguard: recovery backups are trusted only after independent source/temp/final SHA agreement.
            $sourceBackupSha=Get-StreetFileSha256Atomic -Path $Path
            Copy-Item -LiteralPath $Path -Destination $backupTemp -Force -ErrorAction Stop
            if((Get-StreetFileSha256Atomic -Path $backupTemp) -cne $sourceBackupSha){throw ('ATOMIC_BACKUP_COPY_VERIFY_FAILED: '+$BackupPath)}
            Replace-StreetFileAtomically -SourceTempPath $backupTemp -DestinationPath $BackupPath
            if((Get-StreetFileSha256Atomic -Path $BackupPath) -cne $sourceBackupSha){throw ('ATOMIC_BACKUP_COMMIT_VERIFY_FAILED: '+$BackupPath)}
        }finally{
            if(Test-Path -LiteralPath $backupTemp -PathType Leaf){Remove-Item -LiteralPath $backupTemp -Force -ErrorAction SilentlyContinue}
        }
    }
    # Windows PowerShell 5.1 can collapse an empty root collection when it is
    # supplied through a loosely typed function parameter. Preserve the JSON
    # type explicitly so [] never becomes an empty file or null-like value.
    $isEmptyRootCollection=$false
    if($null -ne $Object -and $Object -is [System.Collections.IList]){
        try{$isEmptyRootCollection=([int]$Object.Count -eq 0)}catch{$isEmptyRootCollection=$false}
    }
    $json=if($isEmptyRootCollection){'[]'+[Environment]::NewLine}else{(ConvertTo-Json -InputObject $Object -Depth $Depth)+[Environment]::NewLine}
    if($Durable){Write-StreetUtf8NoBomDurable -Path $Path -Text $json}else{Write-StreetUtf8NoBom -Path $Path -Text $json}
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
        if(Get-Command Assert-StreetPortableFilePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortableFilePathLength -Path $backup -Description 'preserved backup file')}elseif(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path $backup -Description 'preserved backup file')}
        $sourceSha=Get-StreetFileSha256Atomic -Path $Path
        Copy-Item -LiteralPath $Path -Destination $backup -ErrorAction Stop
        if((Get-StreetFileSha256Atomic -Path $backup) -cne $sourceSha){throw ('PRESERVED_BACKUP_VERIFY_FAILED: '+$backup)}
    }
    Write-StreetUtf8NoBom -Path $Path -Text $Text
}

function Write-StreetBytesAtomic {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][byte[]]$Bytes)
    $parent=Split-Path -Parent $Path
    if(-not[string]::IsNullOrWhiteSpace($parent)){
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -AllowMissingLeaf -Description 'binary atomic file parent')}
        New-Item -ItemType Directory -Path $parent -Force|Out-Null
        if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $parent -Description 'binary atomic file parent')}
    }
    Assert-StreetAtomicFileTarget -Path $Path
    $temp=New-StreetAtomicSiblingPath -TargetPath $Path
    try{
        [IO.File]::WriteAllBytes($temp,$Bytes)
        $tempSha=Get-StreetFileSha256Atomic -Path $temp
        Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $Path
        if((Get-StreetFileSha256Atomic -Path $Path) -cne $tempSha){throw ('BINARY_ATOMIC_COMMIT_VERIFY_FAILED: '+$Path)}
    }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
}

