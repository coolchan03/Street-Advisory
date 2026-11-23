# Street Advisory guided model manager.
# Front-end for Street's transactional qualification/rollback machinery.
[CmdletBinding()]
param(
    [ValidateSet('Wizard','List','Tier','Preview','Qualify','Apply','Rollback','Install','Primary')][string]$Action='Wizard',
    [string]$Model='',
    [ValidateRange(0,262144)][int]$ContextTokens=0,
    [ValidateSet('','A','AUTO','1','2','3','4','T1','T2','T3','T4')][string]$TierChoice='',
    [switch]$ValidateOnly,
    [switch]$Yes,
    [switch]$NoPause
)
Set-StrictMode -Version 2
$ErrorActionPreference='Stop'

$ScriptRoot=[IO.Path]::GetFullPath($PSScriptRoot)
$Root=[IO.Path]::GetFullPath((Join-Path $ScriptRoot '..')).TrimEnd('\')
$ApplicationRoot=Join-Path $Root 'Application'
$StateRoot=Join-Path $Root 'StreetAdvisoryData'
$ModelsRoot=Join-Path $Root 'OllamaModels'
$OllamaExe=Join-Path $Root 'Runtime\Ollama\ollama.exe'
$RuntimeRoot=Join-Path $StateRoot 'runtime\model-wizard'
$StopStreetScript=Join-Path $Root 'ENSURE-STREET-STOPPED.ps1'
$SetTierScript=Join-Path $ScriptRoot 'SET-STREET-MODEL-TIER.ps1'
$InstallTierScript=Join-Path $ScriptRoot 'GET-STREET-MODEL-TIERS.ps1'
$QualifyScript=Join-Path $ApplicationRoot 'tools\QUALIFY-STREET-MODEL.ps1'
$RollbackScript=Join-Path $ApplicationRoot 'tools\ROLLBACK-STREET-MODEL.ps1'
$AtomicFiles=Join-Path $ApplicationRoot 'lib\AtomicFiles.ps1'
$ReleaseProfile=Join-Path $ApplicationRoot 'lib\ReleaseProfile.ps1'

foreach($requiredPath in @($OllamaExe,$StopStreetScript,$SetTierScript,$InstallTierScript,$QualifyScript,$RollbackScript,$AtomicFiles,$ReleaseProfile)){
    if(-not(Test-Path -LiteralPath $requiredPath -PathType Leaf)){throw ('Required Street component is missing: '+$requiredPath)}
}
if(-not(Test-Path -LiteralPath $ModelsRoot -PathType Container)){throw ('Portable Ollama model store is missing: '+$ModelsRoot)}

. $AtomicFiles
. $ReleaseProfile

$oldHome=$env:STREET_ADVISORY_HOME
$oldPortableRoot=$env:STREET_ADVISORY_PORTABLE_ROOT
$oldTier=$env:STREET_ADVISORY_MODEL_TIER
$env:STREET_ADVISORY_HOME=$StateRoot
$env:STREET_ADVISORY_PORTABLE_ROOT=$Root
$env:STREET_ADVISORY_MODEL_TIER='T1'

function Read-StreetModelManagerChoice {
    param([Parameter(Mandatory=$true)][string]$Prompt)
    return ([string](Read-Host $Prompt)).Trim()
}

function Confirm-StreetModelManagerAction {
    param([Parameter(Mandatory=$true)][string]$Prompt)
    if($Yes){return $true}
    return ((Read-StreetModelManagerChoice ($Prompt+' Type Y to continue')).ToUpperInvariant() -eq 'Y')
}

function Get-FreeStreetModelManagerPort {
    $listeners=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners())
    foreach($port in 11446..11455){if(@($listeners|Where-Object Port -eq $port).Count -eq 0){return $port}}
    throw 'No free temporary Ollama port is available in 11446-11455.'
}

function Start-StreetModelManagerOllama {
    param([Parameter(Mandatory=$true)][int]$Port)
    New-Item -ItemType Directory -Path $RuntimeRoot -Force|Out-Null
    $stdout=Join-Path $RuntimeRoot ('ollama-'+$Port+'.out.txt')
    $stderr=Join-Path $RuntimeRoot ('ollama-'+$Port+'.err.txt')
    Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue
    $oldHost=$env:OLLAMA_HOST
    $oldModels=$env:OLLAMA_MODELS
    $oldKeep=$env:OLLAMA_KEEP_ALIVE
    $oldPath=$env:PATH
    $env:OLLAMA_HOST=('127.0.0.1:'+$Port)
    $env:OLLAMA_MODELS=$ModelsRoot
    $env:OLLAMA_KEEP_ALIVE='0'
    $env:PATH=((Split-Path -Parent $OllamaExe)+';'+$oldPath)
    try{
        $proc=Start-Process -FilePath $OllamaExe -ArgumentList @('serve') -WorkingDirectory (Split-Path -Parent $OllamaExe) -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        $ready=$false
        for($i=0;$i -lt 90;$i++){
            if($proc.HasExited){break}
            try{if($null -ne (Invoke-RestMethod -Uri ('http://127.0.0.1:'+$Port+'/api/version') -TimeoutSec 2 -ErrorAction Stop)){$ready=$true;break}}catch{Start-Sleep -Seconds 1}
        }
        if(-not $ready){
            if(-not $proc.HasExited){Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue}
            $tail=if(Test-Path $stderr){(Get-Content -LiteralPath $stderr -Tail 20 -ErrorAction SilentlyContinue)-join ' '}else{''}
            throw ('Temporary portable Ollama did not become ready on port '+$Port+'. '+$tail)
        }
        $listeners=@(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
        if($listeners.Count -lt 1 -or @($listeners|Where-Object{$_.OwningProcess -ne $proc.Id}).Count -gt 0){
            if(-not $proc.HasExited){Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue}
            throw ('Temporary Ollama ownership proof failed on port '+$Port+'.')
        }
        return [pscustomobject]@{Process=$proc;Port=$Port;BaseUrl=('http://127.0.0.1:'+$Port);OldHost=$oldHost;OldModels=$oldModels;OldKeep=$oldKeep;OldPath=$oldPath}
    }catch{
        if($null -eq $oldHost){Remove-Item Env:OLLAMA_HOST -ErrorAction SilentlyContinue}else{$env:OLLAMA_HOST=$oldHost}
        if($null -eq $oldModels){Remove-Item Env:OLLAMA_MODELS -ErrorAction SilentlyContinue}else{$env:OLLAMA_MODELS=$oldModels}
        if($null -eq $oldKeep){Remove-Item Env:OLLAMA_KEEP_ALIVE -ErrorAction SilentlyContinue}else{$env:OLLAMA_KEEP_ALIVE=$oldKeep}
        $env:PATH=$oldPath
        throw
    }
}

function Stop-StreetModelManagerOllama {
    param($Session)
    if($null -eq $Session){return}
    try{
        $proc=$Session.Process
        if($null -ne $proc -and -not $proc.HasExited){Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue;try{$proc.WaitForExit(10000)|Out-Null}catch{}}
        for($i=0;$i -lt 20;$i++){if(@(Get-NetTCPConnection -LocalPort ([int]$Session.Port) -State Listen -ErrorAction SilentlyContinue).Count -eq 0){break};Start-Sleep -Milliseconds 250}
        if(@(Get-NetTCPConnection -LocalPort ([int]$Session.Port) -State Listen -ErrorAction SilentlyContinue).Count -gt 0){throw ('Temporary Ollama port '+[string]$Session.Port+' remained occupied after shutdown.')}
    }finally{
        if($null -eq $Session.OldHost){Remove-Item Env:OLLAMA_HOST -ErrorAction SilentlyContinue}else{$env:OLLAMA_HOST=$Session.OldHost}
        if($null -eq $Session.OldModels){Remove-Item Env:OLLAMA_MODELS -ErrorAction SilentlyContinue}else{$env:OLLAMA_MODELS=$Session.OldModels}
        if($null -eq $Session.OldKeep){Remove-Item Env:OLLAMA_KEEP_ALIVE -ErrorAction SilentlyContinue}else{$env:OLLAMA_KEEP_ALIVE=$Session.OldKeep}
        $env:PATH=$Session.OldPath
    }
}

function Get-StreetInstalledPortableModels {
    param([Parameter(Mandatory=$true)]$Session)
    $tags=Invoke-RestMethod -Uri ($Session.BaseUrl+'/api/tags') -TimeoutSec 20 -ErrorAction Stop
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($entry in @($tags.models)){
        $name=([string]$entry.name).Trim()
        if([string]::IsNullOrWhiteSpace($name)){continue}
        $size=0L;try{$size=[int64]$entry.size}catch{}
        $rows.Add([pscustomobject]@{Name=$name;SizeBytes=$size;Digest=[string]$entry.digest})
    }
    return @($rows.ToArray()|Sort-Object Name)
}

function Show-StreetInstalledModels {
    param([Parameter(Mandatory=$true)][object[]]$Models)
    $active=Get-StreetAdvisoryModelProfile -Initialize
    Write-Host ''
    Write-Host ('Managed T1 runtime alias : '+[string]$active.RuntimeModel) -ForegroundColor Cyan
    Write-Host ('Current T1 source model  : '+[string]$active.SourceModel) -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'Installed portable Ollama models:' -ForegroundColor Cyan
    for($i=0;$i -lt $Models.Count;$i++){
        $gb=if([int64]$Models[$i].SizeBytes -gt 0){[Math]::Round(([double]$Models[$i].SizeBytes/1GB),2)}else{0}
        $note=''
        if([string]$Models[$i].Name -ceq 'deepseek:latest'){$note='  [managed T1 runtime alias]'}
        elseif([string]$Models[$i].Name -ceq [string]$active.SourceModel){$note='  [current T1 source]'}
        elseif([string]$Models[$i].Name -ceq 'street-t4:latest'){$note='  [T4 emergency/no learning]'}
        Write-Host ('  ['+($i+1)+'] '+[string]$Models[$i].Name+$(if($gb -gt 0){'  ~'+$gb+' GB'}else{''})+$note)
    }
}

function Select-StreetCandidateModel {
    param([Parameter(Mandatory=$true)][object[]]$Models,[string]$RequestedModel='')
    $selected=([string]$RequestedModel).Trim()
    if([string]::IsNullOrWhiteSpace($selected)){
        $pick=Read-StreetModelManagerChoice 'Choose the number of the candidate/source model'
        $index=0
        if(-not[int]::TryParse($pick,[ref]$index) -or $index -lt 1 -or $index -gt $Models.Count){throw 'Invalid model selection.'}
        $selected=[string]$Models[$index-1].Name
    }
    if(@($Models|Where-Object{[string]$_.Name -ceq $selected}).Count -ne 1){throw ('Requested model is not installed in the portable Ollama store: '+$selected)}
    if($selected -ceq 'deepseek:latest'){throw 'deepseek:latest is Street''s managed T1 runtime alias. Choose the installed source model/tag you want Street to qualify instead.'}
    if($selected -ceq 'street-t4:latest'){throw 'The certified T4 emergency model is intentionally no-learning and cannot become the learning-capable T1 model.'}
    return $selected
}

function Invoke-StreetCandidateOperation {
    param([Parameter(Mandatory=$true)][ValidateSet('Preview','Qualify','Apply')][string]$Mode,[string]$RequestedModel='')
    & $StopStreetScript -CleanupWaitSeconds 60 | Out-Host
    $session=$null
    try{
        $session=Start-StreetModelManagerOllama -Port (Get-FreeStreetModelManagerPort)
        $models=@(Get-StreetInstalledPortableModels -Session $session)
        if($models.Count -eq 0){throw 'No portable Ollama models are installed on the drive.'}
        Show-StreetInstalledModels -Models $models
        $selected=Select-StreetCandidateModel -Models $models -RequestedModel $RequestedModel
        $active=Get-StreetAdvisoryModelProfile -Initialize
        $requiredContext=if($ContextTokens -gt 0){$ContextTokens}else{[int]$active.ContextTokens}
        if($requiredContext -ne [int]$active.ContextTokens){throw ('Primary qualification must use the current production context of '+[string]$active.ContextTokens+' tokens. Use a lower Street tier instead of silently reducing T1 context.')}

        if($Mode -eq 'Preview'){
            & $QualifyScript -CandidateModel $selected -ContextTokens $requiredContext -PreviewOnly
            return
        }

        Write-Host ''
        Write-Host ('Street will compare '+$selected+' against the current T1 runtime with three semantic probes at '+$requiredContext+' context tokens.') -ForegroundColor Cyan
        if($Mode -eq 'Apply'){
            if(-not(Confirm-StreetModelManagerAction -Prompt ('Qualify and transactionally switch T1 to source model '+$selected+' if it passes?'))){Write-Host 'No model change made.';return}
            & $QualifyScript -CandidateModel $selected -ContextTokens $requiredContext -ApplyOnPass
        }else{
            & $QualifyScript -CandidateModel $selected -ContextTokens $requiredContext
        }
    }finally{Stop-StreetModelManagerOllama -Session $session}
}

function Invoke-StreetModelRollback {
    & $StopStreetScript -CleanupWaitSeconds 60 | Out-Host
    $session=$null
    try{
        $session=Start-StreetModelManagerOllama -Port (Get-FreeStreetModelManagerPort)
        & $RollbackScript -PreviewOnly
        if(-not(Confirm-StreetModelManagerAction -Prompt 'Restore the previous T1 model and exact prior profile from the model-switch journal?')){Write-Host 'No rollback performed.';return}
        & $RollbackScript
    }finally{Stop-StreetModelManagerOllama -Session $session}
}

try{
    if($Action -eq 'Primary'){$Action=if($ValidateOnly){'Qualify'}else{'Apply'}}

    if($Action -eq 'Wizard'){
        Write-Host '=============================================================================='
        Write-Host '  STREET ADVISORY - ADD OR CHANGE MODEL' -ForegroundColor Cyan
        Write-Host '=============================================================================='
        Write-Host '  [1] Show installed portable models'
        Write-Host '  [2] Preview a candidate (capabilities/context only; zero model calls)'
        Write-Host '  [3] Qualify a candidate (real semantic comparison; no changes)'
        Write-Host '  [4] Qualify + switch primary T1 transactionally'
        Write-Host '  [5] Roll back the last committed/interrupted T1 switch'
        Write-Host '  [6] Choose existing Street tier (Automatic / T1 / T2 / T3 / T4)'
        Write-Host '  [7] Install standard Street backup models (T2/T3/T4)'
        Write-Host '  [Enter] Exit'
        $menu=Read-StreetModelManagerChoice 'Choice'
        switch($menu){
            '1'{$Action='List'}
            '2'{$Action='Preview'}
            '3'{$Action='Qualify'}
            '4'{$Action='Apply'}
            '5'{$Action='Rollback'}
            '6'{$Action='Tier'}
            '7'{$Action='Install'}
            default{Write-Host 'No changes made.';return}
        }
    }

    switch($Action){
        'Tier'{
            & $SetTierScript -Choice $TierChoice
            if($LASTEXITCODE -ne 0){throw 'Street model-tier selector reported failure.'}
        }
        'Install'{
            & $InstallTierScript
            if($LASTEXITCODE -ne 0){throw 'Street standard model-tier installer reported failure.'}
        }
        'List'{
            $session=$null
            try{
                $session=Start-StreetModelManagerOllama -Port (Get-FreeStreetModelManagerPort)
                $models=@(Get-StreetInstalledPortableModels -Session $session)
                Show-StreetInstalledModels -Models $models
                Write-Host ('Total installed models: '+$models.Count)
            }finally{Stop-StreetModelManagerOllama -Session $session}
        }
        'Preview'{Invoke-StreetCandidateOperation -Mode Preview -RequestedModel $Model}
        'Qualify'{Invoke-StreetCandidateOperation -Mode Qualify -RequestedModel $Model}
        'Apply'{Invoke-StreetCandidateOperation -Mode Apply -RequestedModel $Model}
        'Rollback'{Invoke-StreetModelRollback}
    }
}finally{
    if($null -eq $oldHome){Remove-Item Env:STREET_ADVISORY_HOME -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_HOME=$oldHome}
    if($null -eq $oldPortableRoot){Remove-Item Env:STREET_ADVISORY_PORTABLE_ROOT -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_PORTABLE_ROOT=$oldPortableRoot}
    if($null -eq $oldTier){Remove-Item Env:STREET_ADVISORY_MODEL_TIER -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_MODEL_TIER=$oldTier}
}
