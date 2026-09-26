if(-not (Get-Command Write-StreetPreservedUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue)){
    $atomicPath=Join-Path $PSScriptRoot 'AtomicFiles.ps1'
    if(Test-Path -LiteralPath $atomicPath -PathType Leaf){. $atomicPath}
}
if(-not (Get-Command Write-StreetPreservedUtf8NoBom -CommandType Function -ErrorAction SilentlyContinue)){
    throw 'CAINE_COMMAND_ATOMIC_PERSISTENCE_UNAVAILABLE: AtomicFiles.ps1 is required for command-result persistence.'
}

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
    return @('STATUS','RUN_KNOWLEDGE_MAINTENANCE','RUN_REGULAR_UNIT','SAFE_STOP')
}

function Read-StreetCaineCommandRequest {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return $null}
    $file=Get-Item -LiteralPath $Path -ErrorAction Stop
    if([int64]$file.Length -gt 65536){throw 'Caine command request exceeds the 64 KiB input limit.'}
    $raw=[System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)
    try{$obj=$raw|ConvertFrom-Json -ErrorAction Stop}catch{throw ('Caine command request is not valid JSON: '+$_.Exception.Message)}
    $command=([string]$obj.command).Trim().ToUpperInvariant()
    if($command -notin @(Get-StreetCaineAllowedCommands)){throw ('Caine command is not allow-listed: '+$command)}
    $allowedProperties=@('schemaVersion','command','requestedBy','note')
    foreach($prop in @($obj.PSObject.Properties)){if([string]$prop.Name -notin $allowedProperties){throw ('Caine command request contains unsupported property: '+[string]$prop.Name)}}
    if($null -ne $obj.PSObject.Properties['schemaVersion'] -and [int]$obj.schemaVersion -ne 1){throw 'Caine command schemaVersion must be 1.'}
    $requestedBy=[string]$obj.requestedBy;$note=[string]$obj.note
    if($requestedBy.Length -gt 256){throw 'Caine command requestedBy exceeds 256 characters.'}
    if($note.Length -gt 4096){throw 'Caine command note exceeds 4096 characters.'}
    return [pscustomobject]@{SchemaVersion=1;Command=$command;RequestedBy=$requestedBy;Note=$note;Raw=$raw}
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
    # Preserve the prior result and replace atomically; command results must not tear across a host crash.
    Write-StreetPreservedUtf8NoBom -Path $Path -Text ($text.Trim()+[Environment]::NewLine)
}

function Get-StreetCaineBridgeStatusText {
    param([Parameter(Mandatory=$true)][string]$PackRoot)
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $releaseProfile=Get-StreetAdvisoryReleaseProfile
    $lines.Add('Street Advisory v'+[string]$releaseProfile.Version)
    try{
        if(Get-Command Get-StreetKnowledgeLifecycleIndex -CommandType Function -ErrorAction SilentlyContinue){
            $life=Get-StreetKnowledgeLifecycleIndex
            $active=0;$caution=0;$time=0;$hyp=0;$current=0;$pending=0
            foreach($entry in @($life.entries)){
                if([string]$entry.retrievalState -eq 'ACTIVE'){$active++};if([string]$entry.retrievalState -eq 'CAUTION'){$caution++}
                if([string]$entry.classification -eq 'TIME_SENSITIVE'){$time++};if([string]$entry.classification -eq 'HYPOTHESIS'){$hyp++};if([string]$entry.classification -eq 'CURRENT'){$current++}
                if($null -ne $entry.pendingProposal){$pending++}
            }
            $lines.Add('Current knowledge: CURRENT '+[string]$current+' | TIME '+[string]$time+' | HYPOTHESIS '+[string]$hyp+' | CAUTION '+[string]$caution+' | pending Caine '+[string]$pending)
        }
    }catch{$lines.Add('Current knowledge status unavailable: '+$_.Exception.Message)}
    $homeRoot=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path ([System.IO.Path]::GetTempPath()) 'StreetAdvisoryAI'}
    $activeRoot=if(Get-Command Get-StreetAdvisoryLearnerScopedStateRoot -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryLearnerScopedStateRoot}else{$homeRoot}
    $regularState=Join-Path $activeRoot 'regular-research\state.json'
    if(Test-Path -LiteralPath $regularState -PathType Leaf){
        try{$r=[System.IO.File]::ReadAllText($regularState,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop;$lines.Add('Regular: Learner '+[string]$r.streetReportCount+' | Louis batches '+[string]$r.louisBatchCount+' | Caine '+[string]$r.caineReviewCount+' | queued '+[string]@($r.batchesSinceCaine).Count)}catch{$lines.Add('Regular status unavailable: '+$_.Exception.Message)}
    }else{$lines.Add('Regular: no state yet')}
    return ($lines -join [Environment]::NewLine)
}

function Invoke-StreetCaineBridgeChild {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    $result=Invoke-StreetPowerShellFile -ScriptPath $ScriptPath -Arguments $Arguments -Capture
    return [pscustomobject]@{ExitCode=[int]$result.ExitCode;Output=([string]$result.Output).Trim()}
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
            'RUN_KNOWLEDGE_MAINTENANCE'{
                $child=Invoke-StreetCaineBridgeChild -ScriptPath (Join-Path $PackRoot 'RUN-STREET-KNOWLEDGE-MAINTENANCE.ps1') -Arguments @('-Mode','Combined','-Compact','-NoPause')
                $status=if($child.ExitCode -eq 0){'PASS'}else{'FAIL'};$detail='Current knowledge maintenance exit='+[string]$child.ExitCode+[Environment]::NewLine+[string]$child.Output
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
