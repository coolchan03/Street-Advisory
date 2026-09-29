# RESOURCE-ADMISSION evidence is certified by 04P-V25.9-RUNTIME-HARDENING and copied into SUPPORT-BUNDLE.zip.
# Post-exam handoff only. Does not change research, model selection, or review gates.
# Both the final summary and the handoff use the same required-stage inventory.
function Get-StreetOvernightRequiredStages {
    param([ValidateSet('Regular','Portable','Both')][string]$Mode='Regular')
    $required=New-Object 'System.Collections.Generic.List[string]'
    foreach($name in @('00A-PACKAGE-IMMUTABILITY-PREFLIGHT','09D-DIET-COMPREHENSIVE','93-FINAL-PACKAGE-IMMUTABILITY')){$required.Add($name)}
    if($Mode -in @('Regular','Both')){
        foreach($name in @(
            '00-V25.9-SOURCE-GATE','01-STATIC-PREFLIGHT','02-LEARNER-PROFILE-COMPAT','03-MODEL-PROFILE-COMPAT',
            '04-CONTROLLER-RELIABILITY','04A-NATIVE-HARDENING','04B-PORTABLE-SYNC-LEARNER-REHEARSAL',
            '04C-INSTALLED-SCHEMA-POLICY','04F-MODEL-METADATA','04G0-PACKAGE-IMMUTABILITY-BEFORE-PYTHON','04G-PYTHON-REGRESSIONS','04G1-PACKAGE-IMMUTABILITY-AFTER-PYTHON',
            '04H-WEB-SEARCH-DEPENDENCY','04I-DISCOVERY-CURRICULUM','04I-V22-OPERATOR-PDF-RUNTIME',
            '04J-POST-EXAM-HANDOFF','04K-RELEASE-AUDIT','04L-EVOLUTION-RESUME','04M-V24.5-WEB-STABILITY','04N-V25.9-RELIABILITY-CHAOS','04O-V25.9-ACCELERATED-ENDURANCE','04P-V25.9-RUNTIME-HARDENING','04Q-RECENT-WINDOWS-FAILURE-REGRESSIONS','05-FULL-LIVE-SELF-TEST','05B-MANAGED-WEBONLY-END-TO-END','06-OPENCLAW-LIVE-CHAT',
            '07-LONG-CONTEXT','08-RUNTIME-READINESS','09-DIAGNOSTICS-INITIAL','09E-POST-DIET-RUNTIME-READINESS',
            '90-FINAL-SOURCE-GATE','90B-FINAL-STATIC-RECHECK','91-FINAL-RUNTIME-READINESS','92-DIAGNOSTICS-FINAL'
        )){$required.Add($name)}
    }
    if($Mode -in @('Portable','Both')){
        foreach($name in @('10Y-PORTABLE-PREPARATION','10Z-PORTABLE-IDENTITY-ADMISSION','10A-PORTABLE-PRODUCTION-STARTUP','10P-PORTABLE-INITIAL','09F-POST-DIET-PORTABLE-CHECKPOINT','89A-PORTABLE-PRODUCTION-STARTUP-FINAL','89P-PORTABLE-FINAL')){$required.Add($name)}
    }
    return @($required.ToArray())
}

function Get-StreetOvernightHandoffDecision {
    param(
        [AllowNull()]$Summary,
        [Parameter(Mandatory=$true)][string]$ExpectedRunId,
        [Parameter(Mandatory=$true)][string]$ExpectedRelease,
        [bool]$Requested=$true
    )
    if(-not $Requested){return [pscustomobject]@{Allowed=$false;Reason='NOT_REQUESTED'}}
    try{
        if($null -eq $Summary){throw 'MISSING_REPORT'}
        foreach($field in @('runId','releaseVersion','requestedMode','finalStatus','completedAt','stageCount',
                'failedStageCount','warningStageCount','skippedStageCount','missingRequiredStages','missingRequiredCoverage',
                'soakCycleCount','soakCycles','stages')){
            if($null -eq $Summary.PSObject.Properties[$field]){throw ('MISSING_FIELD: '+$field)}
        }
        if([string]$Summary.runId -cne $ExpectedRunId -or [string]$Summary.releaseVersion -cne $ExpectedRelease){throw 'STALE_OR_DIFFERENT_RUN'}
        if([string]$Summary.requestedMode -notin @('Regular','Portable','Both')){throw 'INVALID_REQUESTED_MODE'}
        $requestedMode=[string]$Summary.requestedMode
        if([string]$Summary.finalStatus -ne 'PASS'){throw ('EXAM_NOT_PASSED: '+[string]$Summary.finalStatus)}
        $completed=[datetimeoffset]::MinValue
        if(-not [datetimeoffset]::TryParse([string]$Summary.completedAt,[ref]$completed)){throw 'EXAM_NOT_COMPLETE'}
        if($completed -gt [datetimeoffset]::Now.AddMinutes(5)){throw 'FUTURE_COMPLETION_TIME'}
        foreach($field in @('stageCount','failedStageCount','warningStageCount','skippedStageCount','soakCycleCount')){
            $number=[long]0
            if($null -eq $Summary.$field -or -not [long]::TryParse([string]$Summary.$field,[ref]$number) -or $number -lt 0){throw ('INVALID_COUNT: '+$field)}
        }
        if([int]$Summary.failedStageCount -ne 0 -or [int]$Summary.skippedStageCount -ne 0 -or @($Summary.missingRequiredStages).Count -ne 0 -or @($Summary.missingRequiredCoverage).Count -ne 0){throw 'FAILED_SKIPPED_OR_MISSING_STAGE_OR_COVERAGE'}
        $rows=@($Summary.stages)
        if($rows.Count -eq 0 -or $rows.Count -ne [int]$Summary.stageCount){throw 'EMPTY_OR_INCONSISTENT_STAGE_LIST'}
        $seen=@{};$warningStages=0
        foreach($row in $rows){
            if($null -eq $row){throw 'NULL_STAGE'}
            foreach($field in @('stage','status','exitCode','timedOut','failCount','warnCount','failureRows')){
                if($null -eq $row.PSObject.Properties[$field]){throw ('MISSING_STAGE_FIELD: '+$field)}
            }
            $name=[string]$row.stage
            if([string]::IsNullOrWhiteSpace($name)){throw 'UNNAMED_STAGE'}
            if($seen.ContainsKey($name)){throw ('DUPLICATE_STAGE: '+$name)}
            $seen[$name]=$row
            if([string]$row.status -notin @('PASS','WARN')){throw ('UNKNOWN_STAGE_STATUS_OR_UNSUCCESSFUL: '+$name+'='+[string]$row.status)}
            foreach($field in @('exitCode','failCount','warnCount')){
                $number=[long]0
                if($null -eq $row.$field -or -not [long]::TryParse([string]$row.$field,[ref]$number)){throw ('INVALID_STAGE_NUMBER: '+$name+'/'+$field)}
            }
            if([long]$row.exitCode -ne 0 -or [long]$row.failCount -ne 0 -or [long]$row.warnCount -lt 0 -or @($row.failureRows).Count -gt 0){throw ('FAILED_CHILD_EVIDENCE: '+$name)}
            if($row.timedOut -isnot [bool] -or [bool]$row.timedOut){throw ('TIMEOUT_OR_INVALID_TIMEOUT_EVIDENCE: '+$name)}
            if([long]$row.warnCount -gt 0 -or [string]$row.status -eq 'WARN'){$warningStages++}
        }
        if($warningStages -ne [int]$Summary.warningStageCount){throw 'INCONSISTENT_WARNING_COUNT'}
        foreach($required in @(Get-StreetOvernightRequiredStages -Mode $requestedMode)){
            if(-not $seen.ContainsKey($required)){throw ('MISSING_REQUIRED_STAGE: '+$required)}
        }
        if($requestedMode -in @('Portable','Both')){
            $portableProductionRestarts=@($rows|Where-Object{[string]$_.stage -match '^SOAK-PORTABLE-PRODUCTION-\d+$' -and [string]$_.status -in @('PASS','WARN')})
            if($portableProductionRestarts.Count -lt 1){throw 'NO_PORTABLE_PRODUCTION_RESTART_SOAK_EVIDENCE'}
        }
        $cycles=@($Summary.soakCycles)
        if([int]$Summary.soakCycleCount -lt 1 -or $cycles.Count -ne [int]$Summary.soakCycleCount){throw 'NO_COMPLETE_SOAK_CYCLE'}
        foreach($cycle in $cycles){
            if($null -eq $cycle -or [string]$cycle.status -notin @('PASS','WARN')){throw 'FAILED_SOAK_CYCLE'}
            $names=@($cycle.stageNames)
            foreach($name in $names){if(-not $seen.ContainsKey([string]$name)){throw ('MISSING_SOAK_EVIDENCE: '+$name)}}
            if($requestedMode -in @('Regular','Both')){
                $liveNames=@($names|Where-Object{[string]$_ -match '^SOAK-\d+-LIVE-SELF-TEST$'})
                if($liveNames.Count -ne 1){throw 'INCOMPLETE_SOAK_STAGE_GROUP'}
                $prefix=([string]$liveNames[0]).Replace('LIVE-SELF-TEST','')
                if(($prefix+'RUNTIME') -notin $names -or ($prefix+'DIAGNOSTICS') -notin $names){throw 'INCOMPLETE_SOAK_STAGE_GROUP'}
            }
            if($requestedMode -in @('Portable','Both')){
                $portableNames=@($names|Where-Object{[string]$_ -match '^SOAK-PORTABLE-\d+$'})
                if($portableNames.Count -ne 1){throw 'INCOMPLETE_PORTABLE_SOAK_STAGE_GROUP'}
            }
        }
        return [pscustomobject]@{Allowed=$true;Reason='CURRENT_EXAM_PASS_WITH_COMPLETE_EVIDENCE'}
    }catch{
        return [pscustomobject]@{Allowed=$false;Reason=[string]$_.Exception.Message}
    }
}

function Open-StreetOvernightReport {
    param([Parameter(Mandatory=$true)][string]$ReportPath)
    try{
        $path=[IO.Path]::GetFullPath($ReportPath)
        if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Current exam summary does not exist.'}
        Write-Host ('Exam results: '+$path)
        Write-Host ('Open: '+([uri]$path).AbsoluteUri)
        if(Test-StreetHostWindows){
            $editor=Join-Path $env:SystemRoot 'System32/notepad.exe'
            if(-not(Test-Path -LiteralPath $editor -PathType Leaf)){throw 'Notepad was not found; the exam summary is still saved.'}
            $editorProcess=Start-StreetHostProcess -FilePath $editor -ArgumentList @($path)
            if($null -eq $editorProcess){throw 'Notepad launch returned no process.'}
            # Do not wait for or terminate Notepad. Closing it is never required to learn.
            $editorProcess.Dispose()
        }else{
            if(-not(Open-StreetHostPath -Path $path)){throw 'No desktop text viewer is available; read the saved summary path.'}
        }
        return [pscustomobject]@{Opened=$true;Path=$path;Detail='Report viewer launch requested.'}
    }catch{
        return [pscustomobject]@{Opened=$false;Path=$ReportPath;Detail=[string]$_.Exception.Message}
    }
}

function Start-StreetOvernightConsoleChild {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@(),[Parameter(Mandatory=$true)][string]$WorkingDirectory)
    if(-not(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){throw ('Worker script missing: '+$ScriptPath)}
    if(-not(Test-Path -LiteralPath $WorkingDirectory -PathType Container)){throw 'Worker directory does not exist.'}
    $psi=New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName=Get-StreetPowerShellExecutable
    $argv=Get-StreetPowerShellFileArguments -ScriptPath $ScriptPath -Arguments $Arguments
    $psi.Arguments=(@($argv|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' ')
    $psi.WorkingDirectory=$WorkingDirectory
    $psi.UseShellExecute=$false
    $psi.CreateNoWindow=$false
    # No redirection: only the worker reads keys; the parent waits, avoiding two
    # competing R/Z/Q readers and avoiding another visible PowerShell window.
    $child=New-Object System.Diagnostics.Process
    $child.StartInfo=$psi
    try{if(-not $child.Start()){throw 'Worker process did not start.'};return $child}
    catch{$child.Dispose();throw}
}
