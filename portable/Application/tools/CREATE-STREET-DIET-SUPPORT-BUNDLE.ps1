[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RunRoot,
    [Parameter(Mandatory=$true)][string]$DestinationPath,
    [ValidateRange(1048576,1073741824)][long]$MaxInputBytes=268435456
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$coreRoot=Split-Path -Parent $PSScriptRoot
. (Join-Path $coreRoot 'lib\AtomicFiles.ps1')
. (Join-Path $coreRoot 'lib\PathCompat.ps1')
. (Join-Path $coreRoot 'lib\DiagnosticReports.ps1')

$root=[IO.Path]::GetFullPath($RunRoot)
$dest=[IO.Path]::GetFullPath($DestinationPath)
if(-not(Test-Path -LiteralPath $root -PathType Container)){throw ('Diet support RunRoot missing: '+$root)}
$rootPrefix=$root.TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar))+[IO.Path]::DirectorySeparatorChar
$parent=Split-Path -Parent $dest
if([string]::IsNullOrWhiteSpace($parent)){$parent=(Get-Location).Path}
New-Item -ItemType Directory -Path $parent -Force|Out-Null
$stage=Join-Path $parent ('.diet-support-stage-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage -Force|Out-Null
$allowed=@('.txt','.log','.json','.jsonl','.md','.csv','.yaml','.yml','.xml','.html','.htm')
$skipped=New-Object 'System.Collections.Generic.List[string]'
$manifestRows=New-Object 'System.Collections.Generic.List[object]'
[long]$total=0
[long]$sanitizedBytes=0
$tempZip=$dest+'.partial-'+[guid]::NewGuid().ToString('N')+'.zip'
$zipStream=$null
$archive=$null
try{
    foreach($file in @(Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction Stop)){
        $full=[IO.Path]::GetFullPath($file.FullName)
        if(-not $full.StartsWith($rootPrefix,[StringComparison]::OrdinalIgnoreCase)){continue}
        $relative=$full.Substring($rootPrefix.Length).Replace([IO.Path]::DirectorySeparatorChar,'/')
        if($relative -match '^(?i:stages/D98-SUPPORT-BUNDLE)(?:/|$)'){$skipped.Add($relative+' :: live support-bundle control/log file');continue}
        if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){$skipped.Add($relative+' :: reparse-point file excluded');continue}
        [long]$length=[long]$file.Length
        $total+=$length
        if($total -gt $MaxInputBytes){throw ('DIET_SUPPORT_BUNDLE_INPUT_TOO_LARGE: bytes='+[string]$total+' max='+[string]$MaxInputBytes)}
        $ext=[IO.Path]::GetExtension($file.Name).ToLowerInvariant()
        if($ext -notin $allowed){$skipped.Add($relative+' :: non-text file excluded from shareable support bundle');continue}
        if($length -gt 33554432){$skipped.Add($relative+' :: text file exceeds 32 MiB shareable redaction bound');continue}
        $raw=[IO.File]::ReadAllText($full,[Text.Encoding]::UTF8)
        $safe=ConvertTo-StreetShareableDiagnosticText -Text $raw
        $stagePath=Join-Path $stage $relative
        [void](Assert-StreetPathWithinRoot -Root $stage -Path $stagePath -Description 'Diet support staging file')
        $stageParent=Split-Path -Parent $stagePath
        if(-not(Test-Path -LiteralPath $stageParent -PathType Container)){New-Item -ItemType Directory -Path $stageParent -Force|Out-Null}
        Write-StreetUtf8NoBomDurable -Path $stagePath -Text $safe
        $staged=Get-Item -LiteralPath $stagePath -Force
        $sanitizedBytes+=[int64]$staged.Length
        $manifestRows.Add([pscustomobject]@{path=$relative;size=[int64]$staged.Length;sha256=(Get-StreetFileSha256Atomic -Path $stagePath)})
    }

    $manifest=[pscustomobject][ordered]@{
        schemaVersion=1
        kind='street-advisory-diet-shareable-support-bundle'
        createdAt=(Get-Date).ToString('o')
        sourceRoot=(ConvertTo-StreetShareableDiagnosticText -Text $root)
        credentialsRedacted=$true
        userProfilePathsRedacted=$true
        nonTextFilesExcluded=$true
        sourceBytesInspected=$total
        sanitizedBytes=$sanitizedBytes
        fileCount=$manifestRows.Count
        files=@($manifestRows.ToArray())
        skipped=@($skipped.ToArray())
    }
    $manifestPath=Join-Path $stage 'BUNDLE-MANIFEST.json'
    Write-StreetJsonAtomic -Path $manifestPath -Object $manifest -Depth 10 -Durable
    $manifestCheck=Read-StreetJsonBounded -Path $manifestPath -MaximumBytes 16777216 -Description 'Diet shareable bundle manifest'
    if([int]$manifestCheck.fileCount -ne $manifestRows.Count){throw 'DIET_SUPPORT_BUNDLE_MANIFEST_COUNT_MISMATCH'}

    if($skipped.Count -gt 0){
        $skipPath=Join-Path $stage 'SUPPORT-BUNDLE-SKIPPED-FILES.txt'
        $skipText=@('Street Advisory Diet support bundle skipped files','time='+(Get-Date).ToString('o'))+@($skipped.ToArray())
        Write-StreetUtf8NoBomDurable -Path $skipPath -Text (($skipText -join [Environment]::NewLine)+[Environment]::NewLine)
    }

    if(Test-Path -LiteralPath $dest -PathType Leaf){Remove-Item -LiteralPath $dest -Force -ErrorAction Stop}
    if(Test-Path -LiteralPath $tempZip -PathType Leaf){Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue}
    Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $zipStream=New-Object IO.FileStream($tempZip,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    $archive=New-Object IO.Compression.ZipArchive($zipStream,[IO.Compression.ZipArchiveMode]::Create,$true)
    foreach($file in @(Get-ChildItem -LiteralPath $stage -Recurse -File -Force -ErrorAction Stop|Sort-Object FullName)){
        $relative=$file.FullName.Substring($stage.Length).TrimStart([char]92,[char]47).Replace([IO.Path]::DirectorySeparatorChar,'/')
        $source=$null;$entryStream=$null
        try{
            $source=New-Object IO.FileStream($file.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
            $entry=$archive.CreateEntry($relative,[IO.Compression.CompressionLevel]::Optimal)
            $entryStream=$entry.Open();$source.CopyTo($entryStream)
        }finally{
            if($null -ne $entryStream){$entryStream.Dispose()}
            if($null -ne $source){$source.Dispose()}
        }
    }
    $archive.Dispose();$archive=$null
    $zipStream.Flush($true);$zipStream.Dispose();$zipStream=$null
    if(-not(Test-Path -LiteralPath $tempZip -PathType Leaf)){throw 'Diet support bundle temporary ZIP was not created.'}
    [IO.File]::Move($tempZip,$dest)

    # Re-open the exact final ZIP and verify that every manifest-listed sanitized file
    # exists once and has the byte hash recorded before packaging.
    $verifyStream=New-Object IO.FileStream($dest,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try{
        $verify=New-Object IO.Compression.ZipArchive($verifyStream,[IO.Compression.ZipArchiveMode]::Read,$false)
        try{
            $entryNames=@($verify.Entries|ForEach-Object{$_.FullName})
            if(@($entryNames|Group-Object|Where-Object{$_.Count -ne 1}).Count -gt 0){throw 'DIET_SUPPORT_BUNDLE_DUPLICATE_ZIP_ENTRY'}
            foreach($row in $manifestRows.ToArray()){
                $entry=$verify.GetEntry([string]$row.path)
                if($null -eq $entry){throw ('DIET_SUPPORT_BUNDLE_MISSING_ENTRY: '+[string]$row.path)}
                $entryStream=$entry.Open()
                try{
                    $sha=[Security.Cryptography.SHA256]::Create()
                    try{$hash=([BitConverter]::ToString($sha.ComputeHash($entryStream))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
                }finally{$entryStream.Dispose()}
                if($hash -cne [string]$row.sha256){throw ('DIET_SUPPORT_BUNDLE_HASH_MISMATCH: '+[string]$row.path)}
            }
            if($null -eq $verify.GetEntry('BUNDLE-MANIFEST.json')){throw 'DIET_SUPPORT_BUNDLE_MANIFEST_MISSING_FROM_ZIP'}
        }finally{$verify.Dispose()}
    }finally{$verifyStream.Dispose()}
}finally{
    if($null -ne $archive){$archive.Dispose()}
    if($null -ne $zipStream){$zipStream.Dispose()}
    if(Test-Path -LiteralPath $tempZip -PathType Leaf){Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue}
    if(Test-Path -LiteralPath $stage -PathType Container){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}
}
if(-not(Test-Path -LiteralPath $dest -PathType Leaf)){throw 'Diet support bundle was not created.'}
Write-Host ('DIET_SUPPORT_BUNDLE_OK path='+$dest+' inputBytes='+[string]$total+' sanitizedBytes='+[string]$sanitizedBytes+' skipped='+[string]$skipped.Count+' redacted=True manifestVerified=True engine=System.IO.Compression.ZipArchive')
exit 0
