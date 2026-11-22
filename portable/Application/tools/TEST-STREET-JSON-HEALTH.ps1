[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Root)
$ErrorActionPreference='Stop'
$Root=[IO.Path]::GetFullPath($Root).TrimEnd('\')
$python=Join-Path $PSScriptRoot '..\..\Runtime\Python\python.exe'
$scanner=Join-Path $PSScriptRoot 'street_json_health.py'
if(-not(Test-Path -LiteralPath $python -PathType Leaf)){throw 'JSON_HEALTH_PYTHON_MISSING: bundled P-drive Python is required.'}
if(-not(Test-Path -LiteralPath $scanner -PathType Leaf)){throw 'JSON_HEALTH_SCANNER_MISSING: source-backed JSON checker is required.'}
& $python -B $scanner $Root
$code=[int]$LASTEXITCODE
if($code -ne 0){exit $code}
exit 0
