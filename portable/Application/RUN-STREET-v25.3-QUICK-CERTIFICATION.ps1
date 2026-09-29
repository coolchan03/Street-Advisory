[CmdletBinding()]
param([string]$PortableRoot='', [switch]$SkipInternet, [ValidateRange(10,120)][int]$MaxMinutes=45, [switch]$NoPause)
$target=Join-Path $PSScriptRoot 'RUN-STREET-v25.5-QUICK-CERTIFICATION.ps1'
$arguments=@('-PortableRoot',$PortableRoot,'-MaxMinutes',[string]$MaxMinutes)
if($SkipInternet){$arguments+='-SkipInternet'}
if($NoPause){$arguments+='-NoPause'}
& $target @arguments
exit $LASTEXITCODE
