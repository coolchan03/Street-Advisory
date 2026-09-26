[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ReportId,
    [ValidateSet('client-feedback','firm-outcome','operator-feedback')][string]$SourceType='client-feedback',
    [ValidateSet('positive','mixed','negative','unknown')][string]$Outcome='unknown',
    [ValidateRange(0,5)][int]$Rating=0,
    [AllowEmptyString()][string]$Feedback='',
    [AllowEmptyString()][string]$Impact='',
    [switch]$NoPause
)
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\PathCompat.ps1','lib\HostAdapter.ps1','lib\AdvisoryMethodology.ps1')){. (Join-Path $PackRoot $relative)}
try{
    $stateRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot}else{Get-StreetAdvisoryHome}
    $feedbackRoot=Join-Path $stateRoot 'learning\feedback'
    [void](Assert-StreetNoReparsePointAncestors -Path $feedbackRoot -AllowMissingLeaf -Description 'Street Advisory feedback directory')
    New-Item -ItemType Directory -Path $feedbackRoot -Force|Out-Null
    [void](Assert-StreetNoReparsePointAncestors -Path $feedbackRoot -Description 'Street Advisory feedback directory')
    $ledger=Join-Path $feedbackRoot 'outcomes.jsonl'
    $tool=Join-Path $PackRoot 'tools\feedback_ledger.py';if(-not(Test-Path -LiteralPath $tool -PathType Leaf)){throw ('Feedback utility is missing: '+$tool)}
    $python=Get-StreetPythonCommand
    $argv=@($python.Prefix)+@($tool,'--ledger',$ledger,'--report-id',$ReportId,'--source-type',$SourceType,'--outcome',$Outcome)
    if($Rating -gt 0){$argv+=@('--rating',[string]$Rating)}
    if(-not[string]::IsNullOrWhiteSpace($Feedback)){$argv+=@('--feedback',$Feedback)}
    if(-not[string]::IsNullOrWhiteSpace($Impact)){$argv+=@('--impact',$Impact)}
    & ([string]$python.Path) @argv
    if($LASTEXITCODE -ne 0){throw ('Feedback utility exited with code '+[string]$LASTEXITCODE+'.')}
    Write-Host ('Feedback recorded locally for report '+$ReportId+'.') -ForegroundColor Green
    Write-Host 'It is evidence for the next Manager coaching/calibration review; it does not directly promote knowledge.' -ForegroundColor DarkGray
}catch{Write-Host ('[FAIL] '+$_.Exception.Message) -ForegroundColor Red;if(-not $NoPause){[void](Read-Host 'Press Enter')};exit 1}
if(-not $NoPause){[void](Read-Host 'Press Enter')};exit 0
