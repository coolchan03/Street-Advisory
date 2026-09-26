[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$PortableRoot,[switch]$NoPause)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($PortableRoot)
# The shared helper deliberately enumerates once with [Diagnostics.Process]::GetProcesses() and fails with UNKNOWN_OLLAMA_PROCESS for any unrecognized owner.
$lib=Join-Path (Split-Path -Parent $PSScriptRoot) 'lib\PortableHostReadiness.ps1'
if(-not(Test-Path -LiteralPath $lib -PathType Leaf)){throw ('PortableHostReadiness.ps1 is missing: '+$lib)}
. $lib
$result=Invoke-StreetPortableSafeHostPreparation -PortableRoot $root
Write-Host ('[PASS] Known Ollama conflicts cleared and required ports are free. stopped='+[string]$result.StoppedKnownOllamaProcesses) -ForegroundColor Green
if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
