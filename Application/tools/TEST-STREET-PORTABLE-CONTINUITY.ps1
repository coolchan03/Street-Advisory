[CmdletBinding()]
param(
    [string]$PortableRoot='',
    [Parameter(Mandatory=$true)][ValidateSet('Record','Verify')][string]$Action,
    [string]$HostLabel=$env:COMPUTERNAME,
    [string]$Label='accepted-learning-continuity',
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$applicationRoot=Split-Path -Parent $PSScriptRoot
if([string]::IsNullOrWhiteSpace($PortableRoot)){$PortableRoot=Split-Path -Parent $applicationRoot}
$PortableRoot=[IO.Path]::GetFullPath($PortableRoot)
$library=Join-Path $applicationRoot 'lib\PortableContinuity.ps1'
if(-not(Test-Path -LiteralPath $library -PathType Leaf)){throw ('Portable continuity library missing: '+$library)}
. $library

Write-Host ('='*78) -ForegroundColor Cyan
Write-Host ' STREET ADVISORY - PHYSICAL A -> B -> A CONTINUITY PROOF' -ForegroundColor Cyan
Write-Host ('='*78) -ForegroundColor Cyan
Write-Host 'Computer A: complete one accepted learning event, then run Record -HostLabel Computer-A.'
Write-Host 'Safely shut down/eject, move the USB to Computer B, verify, learn again, then Record -HostLabel Computer-B.'
Write-Host 'Return to Computer A and run Verify. Both accepted-learning hashes must still validate.'
Write-Host ''

try{
    if($Action -eq 'Record'){
        if([string]::IsNullOrWhiteSpace($HostLabel)){throw 'HostLabel cannot be empty when recording continuity.'}
        $record=Add-StreetPortableContinuityRecord -PortableRoot $PortableRoot -HostLabel $HostLabel -Label $Label
        Write-Host ('[PASS] Continuity record '+[string]$record.sequence+' committed for '+[string]$record.hostLabel+'.') -ForegroundColor Green
        Write-Host ('       learning SHA256: '+[string]$record.learningRecordSha256)
        Write-Host ('       chain SHA256   : '+[string]$record.recordHash)
    }else{
        $result=Test-StreetPortableContinuityChain -PortableRoot $PortableRoot
        if(-not[bool]$result.Success){throw ('Continuity verification failed: '+(@($result.Errors)-join ' | '))}
        Write-Host ('[PASS] Continuity chain verified: '+[string]$result.RecordCount+' record(s).') -ForegroundColor Green
        Write-Host ('       ledger: '+[string]$result.LedgerPath)
    }
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 0
}catch{
    Write-Host ('[FAIL] '+$_.Exception.Message) -ForegroundColor Red
    if(-not $NoPause){Read-Host 'Press Enter to close'|Out-Null}
    exit 1
}
