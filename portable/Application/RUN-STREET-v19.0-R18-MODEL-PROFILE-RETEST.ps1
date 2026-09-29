[CmdletBinding()]
param([switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
$Pass=0
$Fail=0
function Add-ModelProfileResult { param([bool]$Ok,[string]$Name,[string]$Detail='') if($Ok){$script:Pass++;Write-Host ('[PASS] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor Green}else{$script:Fail++;Write-Host ('[FAIL] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor Red} }
try{
    . (Join-Path $PackRoot 'lib\ReleaseProfile.ps1')
    Add-ModelProfileResult ([bool](Get-Command ConvertTo-StreetAdvisoryModelProfile -CommandType Function -ErrorAction SilentlyContinue)) 'Model profile converter loads'
    $deep=[pscustomobject]@{schemaVersion=1;provider='ollama';alias='deepseek';runtimeModel='deepseek:latest';sourceModel='huihui_ai/deepseek-r1-abliterated:8b-llama-distill';providerModel='ollama/deepseek';contextTokens=50000;thinkingDefault='off';keepAlive='15m'}
    $deepProfile=ConvertTo-StreetAdvisoryModelProfile -Config $deep -ProfileSource 'candidate'
    Add-ModelProfileResult ([string]$deepProfile.SourceModel -eq 'huihui_ai/deepseek-r1-abliterated:8b-llama-distill') 'Original v19.9-R2 failure value accepted as model source' ([string]$deepProfile.SourceModel)
    Add-ModelProfileResult ([string]$deepProfile.ProfileSource -eq 'candidate') 'Profile provenance remains independently validated' ([string]$deepProfile.ProfileSource)
    $alt=[pscustomobject]@{schemaVersion=1;provider='ollama';alias='alternate-model';runtimeModel='alternate-family/alternate-model:latest';sourceModel='alternate-family/alternate-model:latest';providerModel='ollama/alternate-family/alternate-model:latest';contextTokens=32768;thinkingDefault='off';keepAlive='10m'}
    $altProfile=ConvertTo-StreetAdvisoryModelProfile -Config $alt -ProfileSource 'candidate'
    Add-ModelProfileResult ([string]$altProfile.RuntimeModel -eq 'alternate-family/alternate-model:latest') 'Alternate valid Ollama model accepted without controller rewrite'
    $active=Get-StreetAdvisoryActiveModelProfile
    Add-ModelProfileResult (-not [string]::IsNullOrWhiteSpace([string]$active.SourceModel)) 'Get-StreetAdvisoryActiveModelProfile resolves'
    $effective=Get-StreetAdvisoryReleaseProfile
    Add-ModelProfileResult ([string]$effective.CertificationModel -eq [string]$active.Alias -and [string]$effective.OllamaRuntimeTag -eq [string]$active.RuntimeModel -and [string]$effective.DeepSeekSourceModel -eq [string]$active.SourceModel) 'Legacy release-profile model fields project active model profile'
}catch{
    $Fail++
    Write-Host ('[FAIL] Model profile retest threw: '+$_.Exception.Message) -ForegroundColor Red
}
Write-Host ''
Write-Host ('MODEL PROFILE RETEST: PASS='+$Pass+' FAIL='+$Fail)
if(-not $NoPause){Write-Host 'Press Enter to close.';[void](Read-Host)}
if($Fail -gt 0){exit 1}else{exit 0}
