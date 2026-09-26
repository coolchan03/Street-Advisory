[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$InputPath,
    [string]$OutputDirectory='',
    [switch]$NoPause
)
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\PathCompat.ps1','lib\HostAdapter.ps1')){. (Join-Path $PackRoot $relative)}
try{
    $normalizedInputPath=[System.IO.Path]::GetFullPath($InputPath)
    if(-not(Test-Path -LiteralPath $normalizedInputPath -PathType Leaf)){throw ('Structured-data CSV not found: '+$normalizedInputPath)}
    if([System.IO.Path]::GetExtension($normalizedInputPath) -ine '.csv'){throw 'Structured-data input must be a CSV file.'}
    if([string]::IsNullOrWhiteSpace($OutputDirectory)){$OutputDirectory=Join-Path (Get-StreetAdvisoryHome) ('structured-data\'+(Get-Date -Format 'yyyyMMdd-HHmmssfff'))}
    $output=[System.IO.Path]::GetFullPath($OutputDirectory);New-Item -ItemType Directory -Path $output -Force|Out-Null
    $python=Get-StreetPythonCommand;$tool=Join-Path $PackRoot 'tools\structured_finance.py'
    if(-not(Test-Path -LiteralPath $tool -PathType Leaf)){throw ('Structured finance utility is missing: '+$tool)}
    $argv=@($python.Prefix)+@($tool,'--input',$normalizedInputPath,'--output-dir',$output)
    & ([string]$python.Path) @argv
    if($LASTEXITCODE -ne 0){throw ('Structured finance utility exited with code '+[string]$LASTEXITCODE+'.')}
    Write-Host ('Structured financial record: '+(Join-Path $output 'structured-finance.json')) -ForegroundColor Green
    Write-Host ('Human-readable analysis: '+(Join-Path $output 'structured-finance.md')) -ForegroundColor Green
}catch{Write-Host ('[FAIL] '+$_.Exception.Message) -ForegroundColor Red;if(-not $NoPause){[void](Read-Host 'Press Enter')};exit 1}
if(-not $NoPause){[void](Read-Host 'Press Enter')};exit 0
