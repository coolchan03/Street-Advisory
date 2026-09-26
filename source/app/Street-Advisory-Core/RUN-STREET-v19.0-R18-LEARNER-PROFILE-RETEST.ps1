[CmdletBinding()]
param([switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
$Pass=0
$Fail=0
function Add-LearnerProfileResult {
    param([bool]$Ok,[string]$Name,[string]$Detail='')
    if($Ok){$script:Pass++;Write-Host ('[PASS] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor Green}
    else{$script:Fail++;Write-Host ('[FAIL] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor Red}
}
$tempRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('StreetAdvisory-R7-Learner-'+[Guid]::NewGuid().ToString('N'))
$oldLocalAppData=[string]$env:LOCALAPPDATA
$oldStreetAdvisoryHome=[string]$env:STREET_ADVISORY_HOME
try{
    . (Join-Path $PackRoot 'lib\ReleaseProfile.ps1')
    . (Join-Path $PackRoot 'lib\AgentContextProfile.ps1')
    Add-LearnerProfileResult ([bool](Get-Command ConvertTo-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue)) 'Learner profile converter loads'

    $legacy=[pscustomobject]@{schemaVersion=1;agentId='street';displayName='Street';objectiveId='law-firm-pricing-profitability';compatibilityRoleKey='street'}
    $legacyResolved=ConvertTo-StreetAdvisoryLearnerProfile -Config $legacy -Source 'candidate'
    Add-LearnerProfileResult ([string]$legacyResolved.AgentId -eq 'street' -and [string]::IsNullOrWhiteSpace([string]$legacyResolved.ChatPersonality)) 'Legacy five-field learner profile remains accepted'

    $later=[pscustomobject]@{schemaVersion=1;agentId='street';displayName='Street';objectiveId='law-firm-pricing-profitability';compatibilityRoleKey='street';chatPersonality='Energetic, curious, candid, and practical.'}
    $laterResolved=ConvertTo-StreetAdvisoryLearnerProfile -Config $later -Source 'candidate'
    Add-LearnerProfileResult ([string]$laterResolved.ChatPersonality -eq 'Energetic, curious, candid, and practical.') 'Forward-compatible chatPersonality field is accepted' ([string]$laterResolved.ChatPersonality)

    $unknown=[pscustomobject]@{schemaVersion=1;agentId='street';displayName='Street';objectiveId='law-firm-pricing-profitability';compatibilityRoleKey='street';chatPersonality='ok';unknownFutureField='must-fail-closed'}
    $unknownRejected=$false
    try{[void](ConvertTo-StreetAdvisoryLearnerProfile -Config $unknown -Source 'candidate')}catch{$unknownRejected=($_.Exception.Message -like 'Learner profile contains unsupported field(s):*unknownFutureField*')}
    Add-LearnerProfileResult $unknownRejected 'Arbitrary unknown learner fields still fail closed' 'Expected: Learner profile contains unsupported field(s): unknownFutureField'

    $tooLong=[pscustomobject]@{schemaVersion=1;agentId='street';displayName='Street';objectiveId='law-firm-pricing-profitability';compatibilityRoleKey='street';chatPersonality=('x'*4097)}
    $longRejected=$false
    try{[void](ConvertTo-StreetAdvisoryLearnerProfile -Config $tooLong -Source 'candidate')}catch{$longRejected=($_.Exception.Message -match '4096')}
    Add-LearnerProfileResult $longRejected 'Oversized chatPersonality fails closed'

    $env:LOCALAPPDATA=$tempRoot
    Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue
    $configPath=Get-StreetAdvisoryLearnerConfigPath
    New-Item -ItemType Directory -Path (Split-Path -Parent $configPath) -Force|Out-Null
    $laterJson=($later|ConvertTo-Json -Depth 6)+[Environment]::NewLine
    [System.IO.File]::WriteAllText($configPath,$laterJson,(New-Object System.Text.UTF8Encoding($false)))
    $active=Get-StreetAdvisoryLearnerProfile
    Add-LearnerProfileResult ([string]$active.ChatPersonality -eq [string]$later.chatPersonality) 'Get-StreetAdvisoryLearnerProfile reads later-compatible profile from disk' ([string]$active.ConfigPath)
    $chatPrompt=Get-StreetAdvisoryChatPersonalityPrompt -Role street
    Add-LearnerProfileResult ($chatPrompt -match [regex]::Escape([string]$later.chatPersonality) -and $chatPrompt -match '(?i)truth' -and $chatPrompt -match '(?i)uncertainty') 'Direct Street chat consumes configured style while preserving truth/uncertainty priority'
    $workPrompt=Get-StreetAdvisoryWorkModePrompt -Role street
    Add-LearnerProfileResult ($workPrompt -match '(?i)CONTROLLER WORK MODE' -and $workPrompt -match '(?i)do not spend tokens performing .*personality') 'Automated controller work remains personality-free'
}catch{
    $Fail++
    Write-Host ('[FAIL] Learner profile retest threw: '+$_.Exception.Message) -ForegroundColor Red
}finally{
    $env:LOCALAPPDATA=$oldLocalAppData
    if([string]::IsNullOrWhiteSpace($oldStreetAdvisoryHome)){Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_HOME=$oldStreetAdvisoryHome}
    if(Test-Path -LiteralPath $tempRoot){Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue}
}
Write-Host ''
Write-Host ('LEARNER PROFILE RETEST: PASS='+$Pass+' FAIL='+$Fail)
if(-not $NoPause){Write-Host 'Press Enter to close.';[void](Read-Host)}
if($Fail -gt 0){exit 1}else{exit 0}
