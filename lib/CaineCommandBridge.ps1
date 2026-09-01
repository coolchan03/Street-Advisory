function Get-StreetCaineCommandBridgePaths {
    param([Parameter(Mandatory=$true)][string]$CaineWorkspace)
    if(Get-Command Assert-StreetNoReparsePointAncestors -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetNoReparsePointAncestors -Path $CaineWorkspace -Description 'Caine command-bridge workspace')}
    $history=Join-Path $CaineWorkspace '.street-advisory-command-history'
    return [pscustomobject]@{
        Request=Join-Path $CaineWorkspace 'STREET-ADVISORY-COMMAND.json'
        Result=Join-Path $CaineWorkspace 'STREET-ADVISORY-COMMAND-RESULT.md'
        History=$history
    }
}

function Get-StreetCaineAllowedCommands {
    return @('STATUS','RUN_OLD_BATCH','RUN_REGULAR_UNIT','SAFE_STOP')
}

function Read-StreetCaineCommandRequest {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return $null}
    $raw=[System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)
    try{$obj=$raw|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Caine command request is not valid JSON: '+$_.Exception.Message)}
    $command=([string]$obj.command).Trim().ToUpperInvariant()
    if($command -notin @(Get-StreetCaineAllowedCommands)){throw ('Caine command is not allow-listed: '+$command)}
    $allowedProperties=@('schemaVersion','command','requestedBy','note')
    foreach($prop in @($obj.PSObject.Properties)){if([string]$prop.Name -notin $allowedProperties){throw ('Caine command request contains unsupported property: '+[string]$prop.Name)}}
    if($null -ne $obj.PSObject.Properties['schemaVersion'] -and [int]$obj.schemaVersion -ne 1){throw 'Caine command schemaVersion must be 1.'}
    return [pscustomobject]@{SchemaVersion=1;Command=$command;RequestedBy=[string]$obj.requestedBy;Note=[string]$obj.note;Raw=$raw}
}

function Write-StreetCaineCommandResult {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Command,[Parameter(Mandatory=$true)][string]$Status,[Parameter(Mandatory=$true)][string]$Detail)
    $text=@"
# Street Advisory Caine command result

Time: $((Get-Date).ToString('o'))
Command: $Command
Status: $Status

$Detail
"@
    if(Get-Command Write-StreetPreservedUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue){Write-StreetPreservedUtf8NoBom -Path $Path -Text ($text.Trim()+[Environment]::NewLine)}
    elseif(Get-Command Write-StreetUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue){Write-StreetUtf8NoBom -Path $Path -Text ($text.Trim()+[Environment]::NewLine)}
    else{[System.IO.File]::WriteAllText($Path,$text.Trim()+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))}
}

function Get-StreetCaineBridgeStatusText {
    param([Parameter(Mandatory=$true)][string]$PackRoot)
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $releaseProfile=Get-StreetAdvisoryReleaseProfile
    $lines.Add('Street Advisory v'+[string]$releaseProfile.Version)
    try{
        $learnerProfile=if(Get-Command Get-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerProfile}else{[pscustomobject]@{AgentId='street';DisplayName='Street'}}
        if((Get-Command Test-StreetAdvisoryLearnerUsesLegacyState -CommandType Function -ErrorAction SilentlyContinue) -and -not(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learnerProfile)){
            $lines.Add('Legacy: historical Street archive disabled while replacement learner '+[string]$learnerProfile.AgentId+' is active; rollback to Street to resume it.')
        }else{
            $learnerWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId ([string]$learnerProfile.AgentId)
            if(-not[string]::IsNullOrWhiteSpace($learnerWorkspace) -and (Get-Command Get-StreetLegacyReviewStatus -CommandType Function -ErrorAction SilentlyContinue)){
                $legacy=Get-StreetLegacyReviewStatus -StreetWorkspace $learnerWorkspace
                $lines.Add('Legacy: Louis pending '+[string]$legacy.LouisPending+' | Caine ready '+[string]$legacy.CaineReady+' | finalized '+[string]$legacy.CaineDone+' | retired '+[string]$legacy.Retired)
            }
        }
    }catch{$lines.Add('Legacy status unavailable: '+$_.Exception.Message)}
    $stateBase=if([string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[System.IO.Path]::GetTempPath()}else{[string]$env:LOCALAPPDATA}
    $activeRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot -BasePath $stateBase}else{Join-Path $stateBase 'StreetAdvisoryAI'}
    $regularState=Join-Path $activeRoot 'regular-research\state.json'
    if(Test-Path -LiteralPath $regularState -PathType Leaf){
        try{$r=[System.IO.File]::ReadAllText($regularState,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop;$lines.Add('Regular: Learner '+[string]$r.streetReportCount+' | Louis batches '+[string]$r.louisBatchCount+' | Caine '+[string]$r.caineReviewCount+' | queued '+[string]@($r.batchesSinceCaine).Count)}catch{$lines.Add('Regular status unavailable: '+$_.Exception.Message)}
    }else{$lines.Add('Regular: no state yet')}
    return ($lines -join [Environment]::NewLine)
}

function Invoke-StreetCaineBridgeChild {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $argList=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$ScriptPath)+@($Arguments)
    $output=& powershell.exe @argList 2>&1 | Out-String
    $code=if($null -eq $LASTEXITCODE){0}else{[int]$LASTEXITCODE}
    return [pscustomobject]@{ExitCode=$code;Output=$output.Trim()}
}

function Invoke-StreetCaineCommandBridgeOnce {
    param([Parameter(Mandatory=$true)][string]$PackRoot,[Parameter(Mandatory=$true)][string]$CaineWorkspace)
    $paths=Get-StreetCaineCommandBridgePaths -CaineWorkspace $CaineWorkspace
    if(-not(Test-Path -LiteralPath $paths.Request -PathType Leaf)){return [pscustomobject]@{Processed=$false;Command='';Status='IDLE';Detail='No request file.'}}
    $request=$null;$command='UNKNOWN';$status='ERROR';$detail=''
    try{
        $request=Read-StreetCaineCommandRequest -Path $paths.Request;$command=[string]$request.Command
        switch($command){
            'STATUS'{$status='PASS';$detail=Get-StreetCaineBridgeStatusText -PackRoot $PackRoot}
            'RUN_OLD_BATCH'{
                $learner=if(Get-Command Get-StreetAdvisoryLearnerProfile -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerProfile}else{$null}
                if($null -ne $learner -and (Get-Command Test-StreetAdvisoryLearnerUsesLegacyState -CommandType Function -ErrorAction SilentlyContinue) -and -not(Test-StreetAdvisoryLearnerUsesLegacyState -LearnerProfile $learner)){throw 'RUN_OLD_BATCH is disabled while a replacement learner is active; historical Street archive state is preserved, not reassigned.'}
                $child=Invoke-StreetCaineBridgeChild -ScriptPath (Join-Path $PackRoot 'RUN-STREET-LEGACY-REVIEW.ps1') -Arguments @('-Mode','Louis3Caine1','-Once','-Compact','-NoPause')
                $status=if($child.ExitCode -eq 0){'PASS'}else{'FAIL'};$detail='Legacy one-batch exit='+[string]$child.ExitCode+[Environment]::NewLine+[string]$child.Output
            }
            'RUN_REGULAR_UNIT'{
                $child=Invoke-StreetCaineBridgeChild -ScriptPath (Join-Path $PackRoot 'RUN-STREET-REGULAR-CYCLE.ps1') -Arguments @('-Once','-Compact','-NoPause')
                $status=if($child.ExitCode -eq 0){'PASS'}else{'FAIL'};$detail='Regular one-unit exit='+[string]$child.ExitCode+[Environment]::NewLine+[string]$child.Output
            }
            'SAFE_STOP'{
                $child=Invoke-StreetCaineBridgeChild -ScriptPath (Join-Path $PackRoot 'REQUEST-STREET-STOP.ps1') -Arguments @('-NoPause')
                $status=if($child.ExitCode -eq 0){'PASS'}else{'FAIL'};$detail='Safe-stop exit='+[string]$child.ExitCode+[Environment]::NewLine+[string]$child.Output
            }
        }
    }catch{$status='FAIL';$detail=$_.Exception.Message}
    try{
        if(-not(Test-Path -LiteralPath $paths.History -PathType Container)){New-Item -ItemType Directory -Path $paths.History -Force|Out-Null}
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmssfff';$historyPath=Join-Path $paths.History ($stamp+'-'+$command+'.json')
        Move-Item -LiteralPath $paths.Request -Destination $historyPath -Force -ErrorAction Stop
    }catch{try{Remove-Item -LiteralPath $paths.Request -Force -ErrorAction SilentlyContinue}catch{}}
    Write-StreetCaineCommandResult -Path $paths.Result -Command $command -Status $status -Detail $detail
    return [pscustomobject]@{Processed=$true;Command=$command;Status=$status;Detail=$detail}
}
