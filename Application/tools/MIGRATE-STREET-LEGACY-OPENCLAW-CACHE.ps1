[CmdletBinding()]
param([string]$PortableRoot='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
foreach($lib in @('PathCompat.ps1','HostAdapter.ps1','AtomicFiles.ps1','PortableRuntime.ps1','PortableSession.ps1','PortableOpenClawCache.ps1','PortableOpenClawUpstream.ps1')){. (Join-Path $coreRoot ('lib\'+$lib))}
function Resolve-F74LegacyMigrationRoot {
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){return [IO.Path]::GetFullPath($PortableRoot)}
    $packageCandidate=[IO.Path]::GetFullPath((Join-Path $coreRoot '..\..'))
    if(Test-Path -LiteralPath (Join-Path $packageCandidate 'portable-runtime.json') -PathType Leaf){return $packageCandidate}
    $resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
    $rows=@(& (Get-StreetPowerShellExecutable) -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolver 2>$null | ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
    if($rows.Count -ne 1){throw 'LEGACY_OPENCLAW_CACHE_MIGRATION_ROOT_UNRESOLVED'}
    return [IO.Path]::GetFullPath($rows[0])
}
try{
    Write-Host 'STREET ADVISORY - EXPLICIT LEGACY OPENCLAW CACHE RECOVERY / MIGRATION' -ForegroundColor Cyan
    Write-Host 'This tool is intentionally separate from normal startup because migration may copy thousands of legacy files.' -ForegroundColor Yellow
    $root=Resolve-F74LegacyMigrationRoot
    $manifest=Read-StreetPortableJsonBounded -Path (Join-Path $root 'portable-runtime.json') -MaximumBytes 262144 -Description 'portable runtime manifest'
    [void](Assert-StreetPortableMediaIdentity -PortableRoot $root -PortableInstanceId ([string]$manifest.portableInstanceId))
    $result=Migrate-StreetPortableLegacyOpenClawCacheToUsbDirectMode -PortableRoot $root -Manifest $manifest -ShowProgress
    Write-Host ('LEGACY OPENCLAW CACHE MIGRATION COMPLETE: '+[string]$result.Detail) -ForegroundColor Green
}catch{
    Write-Host ('LEGACY OPENCLAW CACHE MIGRATION FAILED: '+$_.Exception.Message) -ForegroundColor Red
    if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
    exit 1
}
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
exit 0
