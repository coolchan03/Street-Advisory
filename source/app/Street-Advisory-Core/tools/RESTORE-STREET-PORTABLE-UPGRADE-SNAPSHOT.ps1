[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$SnapshotId,[string]$PortableRoot='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$coreRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$resolver=Join-Path $coreRoot 'tools\RESOLVE-STREET-PORTABLE-ROOT.ps1'
function Get-UpgradeRestorePortableRoot {
    if(-not[string]::IsNullOrWhiteSpace($PortableRoot)){return [IO.Path]::GetFullPath($PortableRoot)}
    $rows=@(& (Join-Path $PSHOME 'powershell.exe') -NoLogo -NoProfile -ExecutionPolicy Bypass -File $resolver | ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})
    if($LASTEXITCODE -ne 0 -or $rows.Count -ne 1){throw 'UPGRADE_RESTORE_PORTABLE_ROOT_FAILED'}
    return [IO.Path]::GetFullPath($rows[0])
}
try{
    foreach($lib in @('PathCompat.ps1','AtomicFiles.ps1','HostAdapter.ps1','PortableRuntime.ps1','PortableSession.ps1','PortableOpenClawCache.ps1','PortableUpgradeProtection.ps1')){. (Join-Path $coreRoot ('lib\'+$lib))}
    $root=Get-UpgradeRestorePortableRoot
    $safe=Join-Path $root 'PortableDiagnostics\SAFE-TO-REMOVE.txt'
    if(-not(Test-Path -LiteralPath $safe -PathType Leaf)){throw 'UPGRADE_RESTORE_REQUIRES_CLEAN_SHUTDOWN: SAFE-TO-REMOVE.txt is missing.'}
    $result=Restore-StreetPortableUpgradeStateSnapshot -PortableRoot $root -SnapshotId $SnapshotId
    Write-Host ('Upgrade snapshot restored and verified: '+[string]$result.RestoredSnapshotId) -ForegroundColor Green
    Write-Host ('Safety snapshot of pre-restore state: '+[string]$result.SafetySnapshotId) -ForegroundColor DarkCyan
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 0
}catch{
    Write-Host ('Upgrade snapshot restore failed: '+$_.Exception.Message) -ForegroundColor Red
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 1
}
