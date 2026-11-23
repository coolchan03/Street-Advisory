# Increase the user-visible program release by exactly +0.1; keep v25.9 data compatibility.
# Example: 25.9-F147 => 26.0-F148. -Apply is required to modify files.
[CmdletBinding()]param([switch]$Apply)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
if([IO.Path]::GetPathRoot($root) -ine 'P:\'){throw 'VERSION_BUMP_REFUSED_NON_P_ROOT'}
$profile=Join-Path $root 'Application\lib\ReleaseProfile.ps1'
$test=Join-Path $root 'Application\tests\test_f144_capacity_preflights.py'
$readme=Join-Path $root 'README-PORTABLE.txt'
$examReadme=Join-Path $root 'Exams\README.txt'
$source=[IO.File]::ReadAllText($profile,[Text.Encoding]::UTF8)
$match=[regex]::Match($source,"DisplayVersion\s*=\s*'v(?<major>\d+)\.(?<minor>\d)-F(?<revision>\d+)'")
if(-not $match.Success){throw 'DISPLAY_VERSION_NOT_IN_EXPECTED_RELEASE_FORMAT'}
$major=[int]$match.Groups['major'].Value
$minor=[int]$match.Groups['minor'].Value
$revision=[int]$match.Groups['revision'].Value
$newMajor=if($minor -eq 9){$major+1}else{$major}
$newMinor=if($minor -eq 9){0}else{$minor+1}
$oldVersion=$major.ToString()+'.'+$minor.ToString()
$newVersion=$newMajor.ToString()+'.'+$newMinor.ToString()
$oldBuild='F'+$revision
$newBuild='F'+($revision+1)
$oldDisplay='v'+$oldVersion+'-'+$oldBuild
$newDisplay='v'+$newVersion+'-'+$newBuild
Write-Output ('CURRENT_PRODUCT_VERSION='+$oldDisplay)
Write-Output ('NEXT_PRODUCT_VERSION='+$newDisplay)
Write-Output 'COMPATIBILITY_SCHEMA_VERSION=25.9 (unchanged)'
if(-not $Apply){Write-Output 'PREVIEW_ONLY: run with -Apply after staging a new release';exit 0}
$running=@(Get-CimInstance Win32_Process |Where-Object{$_.ProcessId -ne $PID -and $_.Name -in @('powershell.exe','pwsh.exe') -and [string]$_.CommandLine -match 'START-STREET-PORTABLE\.ps1|RUN-STREET-PORTABLE-OVERNIGHT-EXAM\.ps1|RUN-STREET-UNATTENDED\.ps1'})
if($running.Count){throw ('REFUSED_VERSION_EDIT_DURING_ACTIVE_STREET_SESSION: '+(@($running|ForEach-Object{$_.ProcessId}) -join ','))}
$changes=@{}
$oldBuildLine="BuildRevision = '$oldBuild'"
$oldDisplayLine="DisplayVersion = '$oldDisplay'"
if(([regex]::Matches($source,[regex]::Escape($oldBuildLine))).Count -ne 1){throw 'BUILD_REVISION_LINE_NOT_UNIQUE'}
if(([regex]::Matches($source,[regex]::Escape($oldDisplayLine))).Count -ne 1){throw 'DISPLAY_VERSION_LINE_NOT_UNIQUE'}
$revised=$source.Replace($oldBuildLine,"BuildRevision = '$newBuild'").Replace($oldDisplayLine,"DisplayVersion = '$newDisplay'")
if($revised -match "ProductVersion\s*=\s*'[^']+'"){
    $revised=[regex]::Replace($revised,"ProductVersion\s*=\s*'[^']+'","ProductVersion = '$newVersion'",1)
}else{
    $revised=$revised.Replace("DisplayVersion = '$newDisplay'","DisplayVersion = '$newDisplay'"+[Environment]::NewLine+"        ProductVersion = '$newVersion'")
}
$changes[$profile]=$revised
$testSource=[IO.File]::ReadAllText($test,[Text.Encoding]::UTF8)
foreach($pair in @(@("BuildRevision = '$oldBuild'","BuildRevision = '$newBuild'"),@("DisplayVersion = '$oldDisplay'","DisplayVersion = '$newDisplay'"))){
    if(-not $testSource.Contains($pair[0])){throw ('RELEASE_TEST_EXPECTATION_NOT_FOUND '+$pair[0])}
    $testSource=$testSource.Replace($pair[0],$pair[1])
}
$changes[$test]=$testSource
foreach($document in @($readme,$examReadme)){
    $text=[IO.File]::ReadAllText($document,[Text.Encoding]::UTF8)
    if($text.Contains($oldDisplay)){$text=$text.Replace($oldDisplay,$newDisplay)}
    elseif(-not $text.Contains($newDisplay)){throw ('RELEASE_DOCUMENT_VERSION_MISMATCH '+$document)}
    $changes[$document]=$text
}
$backup=Join-Path $root ('PortableDiagnostics\versions\'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+$oldBuild+'-to-'+$newBuild)
[void](New-Item -ItemType Directory -Path $backup -Force)
foreach($file in $changes.Keys){
    $rel=$file.Substring($root.Length).TrimStart('\')
    Copy-Item -LiteralPath $file -Destination (Join-Path $backup (($rel -replace '\\','_')+'.before')) -ErrorAction Stop
}
$utf8=New-Object Text.UTF8Encoding($false)
foreach($file in $changes.Keys){[IO.File]::WriteAllText($file,$changes[$file],$utf8)}
Write-Output ('UPDATED_PRODUCT_RELEASE='+$newDisplay+' backup='+$backup)
Write-Output 'NEXT: run full regressions, SEAL-STREET-DRIVE and trusted U3; never modify sealed sources during an exam.'
