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
    if(-not(Test-Path -LiteralPath $normalizedInputPath -PathType Leaf)){throw ('Normalized JSON record not found: '+$normalizedInputPath)}
    if([System.IO.Path]::GetExtension($normalizedInputPath) -ine '.json'){throw 'Advisory report input must be a normalized JSON record.'}
    if([string]::IsNullOrWhiteSpace($OutputDirectory)){$OutputDirectory=Join-Path (Get-StreetAdvisoryHome) ('reports\executive\'+(Get-Date -Format 'yyyyMMdd-HHmmssfff'))}
    $output=[System.IO.Path]::GetFullPath($OutputDirectory);New-Item -ItemType Directory -Path $output -Force|Out-Null
    $python=Get-StreetPythonCommand;$tool=Join-Path $PackRoot 'tools\advisory_renderer.py'
    if(-not(Test-Path -LiteralPath $tool -PathType Leaf)){throw ('Advisory renderer is missing: '+$tool)}
    $argv=@($python.Prefix)+@($tool,'--input',$normalizedInputPath,'--output-dir',$output)
    & ([string]$python.Path) @argv
    if($LASTEXITCODE -ne 0){throw ('Advisory renderer exited with code '+[string]$LASTEXITCODE+'.')}
    Write-Host ('Executive brief: '+(Join-Path $output 'executive-brief.md')) -ForegroundColor Green
    Write-Host ('Structured brief: '+(Join-Path $output 'executive-brief.json')) -ForegroundColor Green
}catch{Write-Host ('[FAIL] '+$_.Exception.Message) -ForegroundColor Red;if(-not $NoPause){[void](Read-Host 'Press Enter')};exit 1}
if(-not $NoPause){[void](Read-Host 'Press Enter')};exit 0
