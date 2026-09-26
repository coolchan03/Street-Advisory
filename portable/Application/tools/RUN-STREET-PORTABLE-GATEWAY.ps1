[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$OpenClawPath,[ValidateSet(18790)][int]$Port=18790)
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_SESSION)){throw 'This internal runner requires an owned portable session.'}
if(-not(Test-Path -LiteralPath $OpenClawPath -PathType Leaf)){throw 'Portable OpenClaw executable is missing.'}
& $OpenClawPath gateway run --port $Port --bind loopback --auth none --verbose --ws-log compact
exit $(if($null -eq $LASTEXITCODE){1}else{[int]$LASTEXITCODE})
