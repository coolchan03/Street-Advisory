# Street Advisory: choose which model tier THIS computer uses (takes effect at the next start).
#   A = automatic (default): Street picks by memory and measured speed, and steps down by
#       itself on a slow computer. Choosing A also clears any earlier automatic step-down.
#   1-4 = always use that tier on this computer (if it is installed on the drive).
[CmdletBinding()]
param([ValidateSet('','A','AUTO','1','2','3','4','T1','T2','T3','T4')][string]$Choice='')
$ErrorActionPreference='Stop'
$Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
$path=Join-Path $Root 'StreetAdvisoryData\config\model-tier-hosts.json'
$catalog=[IO.File]::ReadAllText((Join-Path $Root 'Application\data\model-tiers.json'))|ConvertFrom-Json
$t1RuntimeModel='deepseek:latest'
try{$modelSettings=[IO.File]::ReadAllText((Join-Path $Root 'StreetAdvisoryData\config\model-profile-r3.json'))|ConvertFrom-Json;$candidateT1=([string]$modelSettings.runtimeModel).Trim();if(-not[string]::IsNullOrWhiteSpace($candidateT1) -and $candidateT1 -match '^[A-Za-z0-9][A-Za-z0-9._/-]*(?::[A-Za-z0-9][A-Za-z0-9._-]*)?$'){$t1RuntimeModel=$candidateT1}}catch{}
$computer=([string]$env:COMPUTERNAME).ToUpperInvariant();if(-not $computer){$computer='UNKNOWN'}
function Test-Installed([string]$Model){
    $name=$Model;$tag='latest';if($Model -match '^(?<n>[^:]+):(?<t>[^:]+)$'){$name=$Matches['n'];$tag=$Matches['t']}
    return (Test-Path -LiteralPath (Join-Path $Root ('OllamaModels\manifests\registry.ollama.ai\library\'+$name+'\'+$tag)) -PathType Leaf)
}
$hosts=New-Object 'System.Collections.Generic.List[object]'
if(Test-Path -LiteralPath $path -PathType Leaf){try{foreach($h in @(([IO.File]::ReadAllText($path)|ConvertFrom-Json).hosts)){if($null -ne $h){$hosts.Add($h)}}}catch{Write-Host 'The saved tier file was unreadable; starting a fresh one.' -ForegroundColor Yellow}}
$entry=$null;foreach($h in $hosts){if(([string]$h.host).ToUpperInvariant() -eq $computer){$entry=$h}}
if($null -eq $entry){$entry=[pscustomobject][ordered]@{host=$computer;mode='auto';currentTier='T1';slowStreak=0;lastTokensPerSecond=0;lastMeasuredTier='';lastMeasuredAt='';lastFailure='';history=@()};$hosts.Add($entry)}
Write-Host '==============================================================================='
Write-Host ('  Street Advisory model tier for this computer: '+$computer) -ForegroundColor Cyan
Write-Host '==============================================================================='
Write-Host ('  Current setting : '+$(if(([string]$entry.mode) -match '^(?i)auto$'){'automatic (now using '+[string]$entry.currentTier+')'}else{'always '+[string]$entry.mode}))
if([double]$entry.lastTokensPerSecond -gt 0){Write-Host ('  Last speed check: '+[string]$entry.lastTokensPerSecond+' tokens/s on '+[string]$entry.lastMeasuredTier)}
if(-not[string]::IsNullOrWhiteSpace([string]$entry.lastFailure)){Write-Host ('  Last step-down  : '+[string]$entry.lastFailure) -ForegroundColor DarkGray}
Write-Host ''
foreach($t in @($catalog.tiers)){
    $model=if([string]$t.id -eq 'T1'){$t1RuntimeModel}else{[string]$t.profile.runtimeModel}
    $label=if([string]$t.id -eq 'T1'){('Primary - configured model ('+$model+')')}else{[string]$t.label}
    Write-Host ('  ['+([string]$t.id).Substring(1)+'] '+[string]$t.id+'  '+$label+'  -> '+$(if(Test-Installed $model){'installed'}else{'NOT installed (run Maintenance\GET-STREET-MODEL-TIERS.bat)'}))
}
Write-Host '  [A] Automatic (recommended)'
Write-Host ''
if([string]::IsNullOrWhiteSpace($Choice)){$Choice=(Read-Host 'Choose A, 1, 2, 3 or 4 (Enter = no change)').Trim().ToUpperInvariant()}
if([string]::IsNullOrWhiteSpace($Choice)){Write-Host 'No change.';exit 0}
$Choice=$Choice.ToUpperInvariant()
if($Choice -in @('A','AUTO')){$entry.mode='auto';$entry.currentTier='T1';$entry.slowStreak=0;$entry.lastFailure=''}
else{
    $id='T'+$Choice.TrimStart('T')
    $def=@($catalog.tiers|Where-Object{[string]$_.id -eq $id})|Select-Object -First 1
    $model=if($id -eq 'T1'){$t1RuntimeModel}else{[string]$def.profile.runtimeModel}
    if(-not(Test-Installed $model)){Write-Host ($id+' is not installed on the drive yet. Run Maintenance\GET-STREET-MODEL-TIERS.bat first.') -ForegroundColor Red;exit 1}
    $entry.mode=$id
}
$dir=Split-Path -Parent $path;if(-not(Test-Path -LiteralPath $dir)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
$out=[pscustomobject][ordered]@{schemaVersion=1;note='Per-computer model tier for Street Advisory. mode=auto lets Street choose; T1-T4 forces a tier. Delete a computer entry to reset it.';updatedAt=(Get-Date).ToString('o');hosts=$hosts.ToArray()}
$tmp=$path+'.tmp';[IO.File]::WriteAllText($tmp,($out|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding($false)));Move-Item -LiteralPath $tmp -Destination $path -Force
Write-Host ('Saved: this computer will use '+$(if($entry.mode -eq 'auto'){'automatic selection'}else{'tier '+$entry.mode})+' from the next Street start.') -ForegroundColor Green
exit 0
