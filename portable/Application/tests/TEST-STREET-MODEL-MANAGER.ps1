[CmdletBinding()]
param([switch]$LiveValidation,[switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
$PortableRoot=Split-Path -Parent $PackRoot
$Wizard=Join-Path $PortableRoot 'Maintenance\ADD-OR-CHANGE-STREET-MODEL.ps1'
$Launcher=Join-Path $PortableRoot 'Maintenance\ADD-OR-CHANGE-STREET-MODEL.bat'
$TierSetter=Join-Path $PortableRoot 'Maintenance\SET-STREET-MODEL-TIER.ps1'
$Qualify=Join-Path $PackRoot 'tools\QUALIFY-STREET-MODEL.ps1'
$Rollback=Join-Path $PackRoot 'tools\ROLLBACK-STREET-MODEL.ps1'
$ModelProfilePath=Join-Path $PortableRoot 'StreetAdvisoryData\config\model-profile-r3.json'
$ReleaseProfile=Join-Path $PackRoot 'lib\ReleaseProfile.ps1'
$pass=0;$fail=0
function Add-Check([bool]$Ok,[string]$Name,[string]$Detail=''){
    if($Ok){$script:pass++;Write-Host ('[PASS] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor Green}
    else{$script:fail++;Write-Host ('[FAIL] '+$Name+$(if($Detail){' :: '+$Detail}else{''})) -ForegroundColor Red}
}
try{
    foreach($pair in @(
        @($Wizard,'Model manager PowerShell exists'),
        @($Launcher,'Model manager BAT exists'),
        @($Qualify,'Transactional qualification tool exists'),
        @($Rollback,'Transactional rollback tool exists')
    )){Add-Check (Test-Path -LiteralPath $pair[0] -PathType Leaf) $pair[1]}

    foreach($file in @($Wizard,$TierSetter,$Qualify,$Rollback)){
        $tokens=$null;$errors=$null
        [System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)|Out-Null
        Add-Check ($errors.Count -eq 0) ('Parses: '+[IO.Path]::GetFileName($file)) ($(if($errors.Count){($errors|ForEach-Object{$_.Message}) -join ' | '}else{''}))
    }

    $wizardRaw=[IO.File]::ReadAllText($Wizard,[Text.Encoding]::UTF8)
    foreach($required in @(
        'QUALIFY-STREET-MODEL.ps1','ROLLBACK-STREET-MODEL.ps1','PreviewOnly','ApplyOnPass',
        'street-t4:latest','OLLAMA_HOST','OLLAMA_MODELS','Get-NetTCPConnection',
        'ENSURE-STREET-STOPPED.ps1','managed T1 runtime alias'
    )){Add-Check ($wizardRaw.IndexOf($required,[StringComparison]::OrdinalIgnoreCase) -ge 0) ('Wizard guard/delegation present: '+$required)}
    Add-Check ($wizardRaw -notmatch '(?i)model-profile-r3\.json|PRIMARY_MODEL_ROLLED_BACK|Commit-StreetPrimaryProfile') 'Wizard does not implement a competing direct profile-commit path'
    Add-Check ($wizardRaw -notmatch '(?i)\$(profile|host|args|input)\s*=') 'Wizard has no high-risk automatic-variable assignment'

    $qualifyRaw=[IO.File]::ReadAllText($Qualify,[Text.Encoding]::UTF8)
    foreach($required in @('New-StreetAdvisoryRestorePoint','model-switch.json','deepseek-rollback-','profileBeforeBase64','candidateDigest','previousDigest','ROLLED_BACK','COMMITTED')){
        Add-Check ($qualifyRaw.IndexOf($required,[StringComparison]::OrdinalIgnoreCase) -ge 0) ('Qualification transaction guard: '+$required)
    }
    $rollbackRaw=[IO.File]::ReadAllText($Rollback,[Text.Encoding]::UTF8)
    foreach($required in @('previousDigest','profileBeforeBase64','Write-StreetBytesAtomic','ROLLBACK','deepseek:latest')){
        Add-Check ($rollbackRaw.IndexOf($required,[StringComparison]::OrdinalIgnoreCase) -ge 0) ('Rollback guard: '+$required)
    }

    $tierRaw=[IO.File]::ReadAllText($TierSetter,[Text.Encoding]::UTF8)
    Add-Check ($tierRaw.IndexOf('$t1RuntimeModel',[StringComparison]::Ordinal) -ge 0) 'Tier selector resolves configured T1 runtime model'

    . $ReleaseProfile
    $env:STREET_ADVISORY_HOME=Join-Path $PortableRoot 'StreetAdvisoryData'
    $env:STREET_ADVISORY_PORTABLE_ROOT=$PortableRoot
    $env:STREET_ADVISORY_MODEL_TIER='T1'
    $active=Get-StreetAdvisoryActiveModelProfile -ConfigPath $ModelProfilePath
    Add-Check (-not[string]::IsNullOrWhiteSpace([string]$active.RuntimeModel)) 'Current primary runtime profile resolves' ([string]$active.RuntimeModel)
    Add-Check (-not[string]::IsNullOrWhiteSpace([string]$active.SourceModel)) 'Current primary source model resolves' ([string]$active.SourceModel)

    if($LiveValidation -and $fail -eq 0){
        $before=(Get-FileHash -LiteralPath $ModelProfilePath -Algorithm SHA256).Hash
        & $Wizard -Action Preview -Model ([string]$active.SourceModel) -ContextTokens ([int]$active.ContextTokens) -Yes -NoPause
        $wizardExit=$LASTEXITCODE
        $after=(Get-FileHash -LiteralPath $ModelProfilePath -Algorithm SHA256).Hash
        Add-Check ($wizardExit -eq 0) 'Live candidate preview exits cleanly'
        Add-Check ($before -ceq $after) 'Live preview leaves the model profile unchanged'
        $listeners=@(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue|Where-Object{$_.LocalPort -ge 11446 -and $_.LocalPort -le 11455})
        Add-Check ($listeners.Count -eq 0) 'Live preview releases temporary Ollama port'
    }
}catch{
    $fail++;Write-Host ('[FAIL] Model manager audit threw: '+$_.Exception.Message) -ForegroundColor Red
}finally{
    Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue
    Remove-Item Env:STREET_ADVISORY_PORTABLE_ROOT -ErrorAction SilentlyContinue
    Remove-Item Env:STREET_ADVISORY_MODEL_TIER -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host ('MODEL MANAGER AUDIT: PASS='+$pass+' FAIL='+$fail)
if(-not $NoPause){Write-Host 'Press Enter to close.';[void](Read-Host)}
if($fail -gt 0){exit 1}else{exit 0}
