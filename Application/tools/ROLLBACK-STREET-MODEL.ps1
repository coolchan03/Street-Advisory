[CmdletBinding()]
param([switch]$PreviewOnly)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($relative in @('lib/ReleaseProfile.ps1','lib/PathCompat.ps1','lib/AtomicFiles.ps1','lib/ControllerLock.ps1','lib/RuntimeTelemetry.ps1')){. (Join-Path $PackRoot $relative)}
$journalPath=Join-Path (Get-StreetAdvisoryHome) 'config/model-switch.json'
$maintenanceMutex=$null;$maintenanceHeld=$false
$lock=Enter-StreetWorkflowLock -Mode 'model-rollback' -ControllerName 'Street model rollback'
try{
if(-not $PreviewOnly){
    $maintenanceMutex=New-Object Threading.Mutex -ArgumentList $false,(Get-StreetInferenceMutexName)
    try{$maintenanceHeld=$maintenanceMutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$maintenanceHeld=$true}
    if(-not $maintenanceHeld){throw 'Another inference owns the model slot; model maintenance did not start.'}
}

    [void](Assert-StreetNoReparsePointAncestors -Path $journalPath -Description 'model rollback journal')
    $record=[IO.File]::ReadAllText($journalPath,[Text.Encoding]::UTF8)|ConvertFrom-Json
    if([int]$record.schemaVersion -ne 1 -or [string]$record.status -notin @('COMMITTED','SWITCHING')){throw 'No recoverable model switch journal is available.'}
    $alias=[string]$record.rollbackAlias
    if($alias -notmatch '^deepseek-rollback-[a-zA-Z0-9-]+:latest$'){throw 'Invalid rollback alias in journal.'}
    $base=Get-StreetOllamaBaseUri
    $tags=Invoke-RestMethod -Uri ($base+'/api/tags') -TimeoutSec 30
    $old=@($tags.models|Where-Object{[string]$_.name -ceq $alias})
    $current=@($tags.models|Where-Object{[string]$_.name -ceq 'deepseek:latest'})
    if($old.Count -ne 1 -or [string]$old[0].digest -cne [string]$record.previousDigest){throw 'Rollback model digest does not match the journal. No alias was changed.'}
    if($current.Count -gt 0 -and [string]$current[0].digest -notin @([string]$record.candidateDigest,[string]$record.previousDigest)){throw 'The active model changed since this journal; refusing to overwrite it.'}
    $cfg=Get-StreetAdvisoryModelConfigPath
    $currentProfileHash=(Get-FileHash -LiteralPath $cfg -Algorithm SHA256).Hash.ToLowerInvariant()
    if([string]$record.status -eq 'COMMITTED' -and $currentProfileHash -cne [string]$record.profileAfterHash){throw 'Model profile changed since the switch; automatic rollback would overwrite newer settings.'}
    if([string]$record.status -eq 'SWITCHING' -and $currentProfileHash -notin @([string]$record.profileBeforeHash,[string]$record.profileAfterHash)){throw 'Interrupted switch profile does not match either recorded state; preserved it for manual resolution.'}
    $prior=([string]$record.profileBefore)|ConvertFrom-Json
    [void](ConvertTo-StreetAdvisoryModelProfile -Config $prior -ConfigPath $cfg -ProfileSource 'candidate')
    if($null -ne $record.PSObject.Properties['profileBeforeBase64']){
        $priorBytes=[Convert]::FromBase64String([string]$record.profileBeforeBase64)
        $decoded=([Text.Encoding]::UTF8.GetString($priorBytes)).TrimStart([char]0xFEFF)
        if($decoded -cne [string]$record.profileBefore){throw 'Rollback byte snapshot and parsed profile disagree.'}
    }
    if($PreviewOnly){Write-Host ('Would restore '+$alias+' -> deepseek:latest and the exact prior profile. No changes made.');return}
    $record.status='SWITCHING';Write-StreetJsonAtomic -Path $journalPath -Object $record -Depth 12
    # Explicit operator-requested rollback, never a broad Ollama shutdown.
    $stop=@{model='deepseek:latest';keep_alive=0}|ConvertTo-Json
    if($current.Count -gt 0){[void](Invoke-RestMethod -Uri ($base+'/api/generate') -Method Post -ContentType 'application/json' -Body $stop -TimeoutSec 60)}
    if($current.Count -gt 0){[void](Invoke-RestMethod -Uri ($base+'/api/delete') -Method Delete -ContentType 'application/json' -Body '{"model":"deepseek:latest"}' -TimeoutSec 30)}
    [void](Invoke-RestMethod -Uri ($base+'/api/copy') -Method Post -ContentType 'application/json' -Body (@{source=$alias;destination='deepseek:latest'}|ConvertTo-Json) -TimeoutSec 30)
    $after=Invoke-RestMethod -Uri ($base+'/api/tags') -TimeoutSec 30
    $restored=@($after.models|Where-Object{[string]$_.name -ceq 'deepseek:latest'})
    if($restored.Count -ne 1 -or [string]$restored[0].digest -cne [string]$record.previousDigest){throw 'Restored alias identity could not be proven. Rollback alias and journal were preserved.'}
    if((Get-FileHash -LiteralPath $cfg -Algorithm SHA256).Hash.ToLowerInvariant() -cne $currentProfileHash){throw 'Profile changed during rollback; model alias was restored but the newer profile and recovery journal were preserved.'}
    if($null -ne $record.PSObject.Properties['profileBeforeBase64']){
        $priorBytes=[Convert]::FromBase64String([string]$record.profileBeforeBase64)
        Write-StreetBytesAtomic -Path $cfg -Bytes $priorBytes
    }else{Write-StreetUtf8NoBom -Path $cfg -Text ([string]$record.profileBefore)}
    $record.status='ROLLED_BACK';Write-StreetJsonAtomic -Path $journalPath -Object $record -Depth 12
    Write-Host ('Restored previous model and profile. Rollback alias retained: '+$alias)
}finally{
    if($maintenanceHeld){try{$maintenanceMutex.ReleaseMutex()}catch{}}
    if($null -ne $maintenanceMutex){$maintenanceMutex.Dispose()}
    Exit-StreetWorkflowLock -WorkflowLock $lock
}
