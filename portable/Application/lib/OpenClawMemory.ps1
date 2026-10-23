if(-not(Get-Command Start-StreetPowerShellFile -CommandType Function -ErrorAction SilentlyContinue)){
    . (Join-Path $PSScriptRoot 'HostAdapter.ps1')
}
if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'AtomicFiles.ps1')}
if(-not(Get-Command Assert-StreetSafeRecursiveDeleteTarget -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'PathCompat.ps1')}

function Remove-StreetOpenClawOwnedTempTree {
    param([Parameter(Mandatory=$true)][string]$Path)
    $tempRoot=[System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    $full=[System.IO.Path]::GetFullPath($Path)
    $leaf=Split-Path -Leaf $full
    # Safeguard: only exact Street-created SA-OC transaction directories are recursively removable.
    if($leaf -cnotmatch '^SA-OC-[0-9a-fA-F]{8}$'){throw ('Refusing OpenClaw temp cleanup with unexpected transaction identity: '+$leaf)}
    [void](Assert-StreetPathWithinRoot -Root $tempRoot -Path $full -Description 'OpenClaw temp cleanup')
    [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $tempRoot -Target $full -Description 'OpenClaw temp cleanup')
    Remove-Item -LiteralPath $full -Recurse -Force -ErrorAction Stop
}

function Invoke-StreetOpenClawCapture {
    param(
        [Parameter(Mandatory=$true)][string[]]$Arguments,
        [int]$TimeoutSeconds=0,
        [string]$Activity=''
    )
    if($env:STREET_ADVISORY_PORTABLE_SESSION -and $Arguments.Count -ge 2 -and $Arguments[0] -eq 'gateway' -and $Arguments[1] -in @('start','stop','restart','install','uninstall')){
        if(-not(Get-Command Invoke-StreetPortableGatewayControl -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'PortableSession.ps1')}
        return (Invoke-StreetPortableGatewayControl -Action $Arguments[1] -TimeoutSeconds $TimeoutSeconds)
    }
    if(Get-Command Invoke-StreetOpenClawUtilityCaptureMonitored -CommandType Function -ErrorAction SilentlyContinue){
        return (Invoke-StreetOpenClawUtilityCaptureMonitored -Arguments $Arguments -TimeoutSeconds $TimeoutSeconds -Activity $Activity)
    }
    # Fail-safe fallback for unusual callers that loaded this module without RuntimeTelemetry.
    # Keep the command bounded rather than returning to the old unbounded synchronous capture.
    $openClawPath=if(Get-Command Get-StreetBoundOpenClawExecutablePath -CommandType Function -ErrorAction SilentlyContinue){Get-StreetBoundOpenClawExecutablePath}else{''}
    if([string]::IsNullOrWhiteSpace($openClawPath)){return [pscustomobject]@{Success=$false;ExitCode=127;Output='OpenClaw command not found at the certified portable path or PATH fallback.';TimedOut=$false;Cancelled=$false;ForcedCleanup=$false}}
    if($TimeoutSeconds -le 0){$TimeoutSeconds=60};if($TimeoutSeconds -lt 10){$TimeoutSeconds=10}
    $temp=Join-Path ([System.IO.Path]::GetTempPath()) ('SA-OC-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
    if(Get-Command Assert-StreetPortablePathLength -CommandType Function -ErrorAction SilentlyContinue){[void](Assert-StreetPortablePathLength -Path (Join-Path $temp 'result.json') -Description 'bounded OpenClaw temp artifact')}
    New-Item -ItemType Directory -Path $temp -Force|Out-Null
    $argsPath=Join-Path $temp 'args.json';$resultPath=Join-Path $temp 'result.json';$runnerPath=Join-Path $temp 'runner.ps1';$gatePath=Join-Path $temp 'start-gate.flag'
    $argsText=((@($Arguments)|ConvertTo-Json -Depth 4)+[Environment]::NewLine)
    if(([System.Text.Encoding]::UTF8.GetByteCount($argsText)) -gt 1048576){throw 'OpenClaw fallback argument payload exceeds 1 MiB.'}
    [System.IO.File]::WriteAllText($argsPath,$argsText,(New-Object System.Text.UTF8Encoding($false)))
    $runner=@'
param([string]$ArgsPath,[string]$ResultPath,[string]$OpenClawPath,[string]$GatePath)
$ErrorActionPreference='Continue'
try{$utf8Console=New-Object System.Text.UTF8Encoding($false);[Console]::InputEncoding=$utf8Console;[Console]::OutputEncoding=$utf8Console;$global:OutputEncoding=$utf8Console}catch{};$out=@();$ec=125
try{
    # Portable USB/Tiny11 process startup may exceed 15 seconds before the
    # parent can assign this runner to a dedicated Job Object. Remain gated.
    $gateDeadline=[DateTime]::UtcNow.AddSeconds(90)
    while(-not(Test-Path -LiteralPath $GatePath -PathType Leaf)){
        if([DateTime]::UtcNow -ge $gateDeadline){throw 'OPENCLAW_FALLBACK_START_GATE_NOT_RELEASED'}
        Start-Sleep -Milliseconds 25
    }
    $a=Get-Content -LiteralPath $ArgsPath -Raw -Encoding UTF8|ConvertFrom-Json
    $commandArguments=@($a|ForEach-Object{[string]$_})
    # Keep OpenClaw's packaged module cache from stalling bounded USB-backed CLI calls.
    $env:NODE_DISABLE_COMPILE_CACHE='1'
    $out=@(& $OpenClawPath @commandArguments 2>&1|ForEach-Object{[string]$_})
    $ec=if($null -eq $LASTEXITCODE){0}else{[int]$LASTEXITCODE}
}catch{$out+=([string]$_.Exception.Message);$ec=125}
$r=[pscustomobject]@{exitCode=$ec;output=(($out -join [Environment]::NewLine).Trim())};[System.IO.File]::WriteAllText($ResultPath,(($r|ConvertTo-Json -Depth 4)+[Environment]::NewLine),(New-Object System.Text.UTF8Encoding($false)));exit $ec
'@
    [System.IO.File]::WriteAllText($runnerPath,$runner,(New-Object System.Text.UTF8Encoding($false)))
    $proc=$null
    $dedicatedJob=[IntPtr]::Zero
    $procStartUtc=''
    try{
        # The child starts behind a file gate and cannot invoke OpenClaw until
        # the entire process tree belongs to its own kill-on-close Windows job.
        $proc=Start-StreetPowerShellFile -ScriptPath $runnerPath -Arguments @('-ArgsPath',$argsPath,'-ResultPath',$resultPath,'-OpenClawPath',$openClawPath,'-GatePath',$gatePath) -WorkingDirectory ([System.IO.Path]::GetTempPath()) -Hidden -NoParentContainment
        $procStartUtc=$proc.StartTime.ToUniversalTime().ToString('o')
        if(Test-StreetHostWindows){
            $dedicatedJob=New-StreetDedicatedKillJob
            if($dedicatedJob -eq [IntPtr]::Zero -or -not(Add-StreetProcessToDedicatedKillJob -JobHandle $dedicatedJob -Process $proc)){
                throw 'OPENCLAW_FALLBACK_CONTAINMENT_REQUIRED: cannot safely start without a dedicated kill-on-close Job Object.'
            }
        }
        [System.IO.File]::WriteAllText($gatePath,'ready',(New-Object System.Text.UTF8Encoding($false)))
        if(-not $proc.WaitForExit($TimeoutSeconds*1000)){
            if(Test-StreetHostWindows){
                if(-not(Close-StreetDedicatedKillJob -JobHandle $dedicatedJob)){throw 'OPENCLAW_FALLBACK_CLEANUP_FAILED: Job Object close failed.'}
                $dedicatedJob=[IntPtr]::Zero
            }else{
                $stopped=Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $procStartUtc
                if(-not [bool]$stopped.Stopped){throw ('OPENCLAW_FALLBACK_CLEANUP_FAILED: '+[string]$stopped.Detail)}
            }
            return [pscustomobject]@{Success=$false;ExitCode=124;Output=('OpenClaw command exceeded '+[string]$TimeoutSeconds+' seconds.');TimedOut=$true;Cancelled=$false;ForcedCleanup=$true}
        }
        if(-not(Test-Path -LiteralPath $resultPath -PathType Leaf)){return [pscustomobject]@{Success=$false;ExitCode=125;Output='OpenClaw command exited without a result file.';TimedOut=$false;Cancelled=$false;ForcedCleanup=$false}}
        # Safeguard: bound the fallback result before allocation/parsing.
        $r=Read-StreetJsonBounded -Path $resultPath -MaximumBytes 67108864 -Description 'OpenClaw fallback result'
        return [pscustomobject]@{Success=([int]$r.exitCode -eq 0);ExitCode=[int]$r.exitCode;Output=[string]$r.output;TimedOut=$false;Cancelled=$false;ForcedCleanup=$false}
    }finally{
        # Close the dedicated job on success too: a CLI that forks a detached
        # child must not leave it running after the fallback command returns.
        $jobCloseFailed=$false
        if($dedicatedJob -ne [IntPtr]::Zero){$jobCloseFailed=(-not(Close-StreetDedicatedKillJob -JobHandle $dedicatedJob))}
        if($null -ne $proc){
            try{
                if(-not $proc.HasExited){
                    if($jobCloseFailed -and (Test-Path -LiteralPath $gatePath -PathType Leaf)){
                        [void](Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $procStartUtc)
                    }else{$proc.Kill()}
                    [void]$proc.WaitForExit(2000)
                }
            }finally{$proc.Dispose()}
        }
        if(Test-Path -LiteralPath $temp -PathType Container){Remove-StreetOpenClawOwnedTempTree -Path $temp}
        if($jobCloseFailed){throw 'OPENCLAW_FALLBACK_CLEANUP_FAILED: dedicated Job Object could not be closed.'}
    }
}


function Invoke-StreetOpenClawGatewayReload {
    param(
        [int]$TimeoutSeconds=300,
        [string]$Activity='Reloading OpenClaw Gateway'
    )
    if($TimeoutSeconds -lt 30){$TimeoutSeconds=30}
    if($env:STREET_ADVISORY_PORTABLE_SESSION){
        return (Invoke-StreetOpenClawCapture -Arguments @('gateway','restart','--json') -TimeoutSeconds $TimeoutSeconds -Activity $Activity)
    }

    # OpenClaw documents that --safe is a request to a reachable Gateway. It cannot
    # recover an already-down Gateway. Probe RPC first; if it is down, use the native
    # service-manager restart path and then start as a final non-installing fallback.
    $probe=Invoke-StreetOpenClawCapture -Arguments @('gateway','status','--json','--require-rpc') -TimeoutSeconds 30 -Activity ($Activity+': checking Gateway RPC')
    $action=$null
    if([bool]$probe.Success){
        $action=Invoke-StreetOpenClawCapture -Arguments @('gateway','restart','--safe','--json') -TimeoutSeconds $TimeoutSeconds -Activity ($Activity+': safe restart')
        if(-not [bool]$action.Success -and [string]$action.Output -notmatch '(?i)ECONNREFUSED|Gateway not reachable|not reachable'){
            return $action
        }
    }
    if($null -eq $action -or -not [bool]$action.Success){
        $action=Invoke-StreetOpenClawCapture -Arguments @('gateway','restart','--json') -TimeoutSeconds $TimeoutSeconds -Activity ($Activity+': managed-service restart')
        if(-not [bool]$action.Success){
            $start=Invoke-StreetOpenClawCapture -Arguments @('gateway','start','--json') -TimeoutSeconds $TimeoutSeconds -Activity ($Activity+': managed-service start')
            if(-not [bool]$start.Success){
                return [pscustomobject]@{Success=$false;ExitCode=[int]$start.ExitCode;Output=('Gateway was not reachable and neither managed restart nor managed start succeeded. Restart: '+[string]$action.Output+' Start: '+[string]$start.Output);TimedOut=([bool]$action.TimedOut -or [bool]$start.TimedOut);Cancelled=([bool]$action.Cancelled -or [bool]$start.Cancelled);ForcedCleanup=([bool]$action.ForcedCleanup -or [bool]$start.ForcedCleanup)}
            }
            $action=$start
        }
    }

    $deadline=(Get-Date).AddSeconds([Math]::Min(90,$TimeoutSeconds))
    $last=''
    do{
        $ready=Invoke-StreetOpenClawCapture -Arguments @('gateway','status','--json','--require-rpc') -TimeoutSeconds 30 -Activity ($Activity+': verifying Gateway RPC')
        if([bool]$ready.Success){
            return [pscustomobject]@{Success=$true;ExitCode=0;Output=('Gateway reload completed and RPC is reachable. '+[string]$action.Output);TimedOut=$false;Cancelled=$false;ForcedCleanup=$false}
        }
        $last=[string]$ready.Output
        Start-Sleep -Seconds 2
    }while((Get-Date) -lt $deadline)
    return [pscustomobject]@{Success=$false;ExitCode=124;Output=('Gateway lifecycle command completed, but RPC did not become reachable before the bounded readiness deadline. Last status: '+$last);TimedOut=$true;Cancelled=$false;ForcedCleanup=$false}
}

function ConvertFrom-StreetLooseJson {
    param([AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $trimmed = $Text.Trim()
    try { return ($trimmed | ConvertFrom-Json -ErrorAction Stop) } catch {}

    # OpenClaw can successfully fall back from the Gateway to its embedded runner while
    # printing physical diagnostic lines before or even immediately before the final JSON
    # closing brace, for example [agents/agent-command] .... Those lines are transport
    # diagnostics, not assistant content. Remove only physical bracketed component-log
    # lines, then parse the JSON envelope normally. Escaped text inside JSON strings is not
    # affected because it is not a physical line beginning with '['.
    $cleanLines = New-Object 'System.Collections.Generic.List[string]'
    foreach($line in @($trimmed -split '\r?\n')){
        if([string]$line -match '^\s*\[[A-Za-z0-9_.-]+/[^\]]+\]\s+'){ continue }
        $cleanLines.Add([string]$line)
    }
    $cleaned=($cleanLines -join [Environment]::NewLine).Trim()
    if(-not [string]::IsNullOrWhiteSpace($cleaned)){
        try { return ($cleaned | ConvertFrom-Json -ErrorAction Stop) } catch {}
    }

    foreach($candidate in @($cleaned,$trimmed)){
        if([string]::IsNullOrWhiteSpace($candidate)){continue}
        $starts = @($candidate.IndexOf('{'),$candidate.IndexOf('[')) | Where-Object { $_ -ge 0 } | Sort-Object
        foreach ($start in $starts) {
            $end = if ($candidate[$start] -eq '{') { $candidate.LastIndexOf('}') } else { $candidate.LastIndexOf(']') }
            if ($end -gt $start) {
                try { return ($candidate.Substring($start,$end-$start+1) | ConvertFrom-Json -ErrorAction Stop) } catch {}
            }
        }
    }
    return $null
}

function Resolve-StreetOpenClawHomeForRead {
    foreach($candidate in @([string]$env:OPENCLAW_HOME,[string]$env:HOME,[string]$env:USERPROFILE)){
        if([string]::IsNullOrWhiteSpace($candidate)){continue}
        $expanded=[Environment]::ExpandEnvironmentVariables($candidate.Trim())
        if($expanded.StartsWith('~\\') -or $expanded.StartsWith('~/')){
            $base=if(-not[string]::IsNullOrWhiteSpace([string]$env:USERPROFILE)){[string]$env:USERPROFILE}else{[string]$env:HOME}
            if([string]::IsNullOrWhiteSpace($base)){continue}
            $expanded=Join-Path $base $expanded.Substring(2)
        }
        try{return [System.IO.Path]::GetFullPath($expanded)}catch{}
    }
    return ''
}

function ConvertTo-StreetOpenClawReadPath {
    param([AllowEmptyString()][string]$Path,[string]$Base='')
    if([string]::IsNullOrWhiteSpace($Path)){return ''}
    $value=$Path.Trim().Trim('"')
    # OpenClaw supports ${UPPER_CASE_ENV} substitution inside config strings.
    # Resolve that syntax locally for workspace/config paths so the fast direct
    # reader matches OpenClaw semantics. Missing/empty variables are unavailable
    # to OpenClaw too, so fail closed rather than manufacturing a literal path.
    foreach($match in @([regex]::Matches($value,'\$\{([A-Z_][A-Z0-9_]*)\}'))){
        $name=[string]$match.Groups[1].Value
        $replacement=[Environment]::GetEnvironmentVariable($name)
        if([string]::IsNullOrEmpty([string]$replacement)){return ''}
        $value=$value.Replace([string]$match.Value,[string]$replacement)
    }
    $value=[Environment]::ExpandEnvironmentVariables($value)
    if($value.StartsWith('~\\') -or $value.StartsWith('~/')){
        $homePath=Resolve-StreetOpenClawHomeForRead
        if([string]::IsNullOrWhiteSpace($homePath)){return ''}
        $value=Join-Path $homePath $value.Substring(2)
    }elseif(-not [System.IO.Path]::IsPathRooted($value)){
        if([string]::IsNullOrWhiteSpace($Base)){try{return [System.IO.Path]::GetFullPath($value)}catch{return ''}}
        $value=Join-Path $Base $value
    }
    try{return [System.IO.Path]::GetFullPath($value)}catch{return ''}
}

function Get-StreetOpenClawStateDirForRead {
    if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_STATE_DIR)){
        return (ConvertTo-StreetOpenClawReadPath -Path ([string]$env:OPENCLAW_STATE_DIR))
    }
    # Direct maintenance/certification scripts may load this library without the
    # launcher-provided environment. Prefer the package-local portable state when
    # it exists before falling back to the user's default OpenClaw profile.
    try{
        $packageRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
        $portableState=Join-Path $packageRoot 'OpenClawState'
        if(Test-Path -LiteralPath $portableState -PathType Container){return $portableState}
    }catch{}
    $homePath=Resolve-StreetOpenClawHomeForRead
    if([string]::IsNullOrWhiteSpace($homePath)){return ''}
    $profileName=([string]$env:OPENCLAW_PROFILE).Trim()
    if(-not[string]::IsNullOrWhiteSpace($profileName) -and $profileName -ine 'default'){
        if($profileName -notmatch '^[A-Za-z0-9._-]+$'){return ''}
        return (Join-Path $homePath ('.openclaw-'+$profileName))
    }
    return (Join-Path $homePath '.openclaw')
}

function Get-StreetOpenClawConfigPathForRead {
    # Do not shell out to `openclaw config file` on the hot path. The OpenClaw
    # operator contract exposes OPENCLAW_CONFIG_PATH / OPENCLAW_STATE_DIR and the
    # canonical default is <stateDir>\\openclaw.json. Reading that file is enough
    # to resolve the named Street/Louis/Caine registry without waiting on Gateway.
    if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_CONFIG_PATH)){
        $candidate=ConvertTo-StreetOpenClawReadPath -Path ([string]$env:OPENCLAW_CONFIG_PATH)
        if(-not[string]::IsNullOrWhiteSpace($candidate)){
            try{$full=[System.IO.Path]::GetFullPath($candidate);if(Test-Path -LiteralPath $full -PathType Leaf){return $full}}catch{}
        }
        return ''
    }
    $stateDir=Get-StreetOpenClawStateDirForRead
    if([string]::IsNullOrWhiteSpace($stateDir)){return ''}
    foreach($name in @('openclaw.active.json','openclaw.json')){
        try{
            $full=[System.IO.Path]::GetFullPath((Join-Path $stateDir $name))
            if(Test-Path -LiteralPath $full -PathType Leaf){return $full}
        }catch{}
    }
    return ''
}

function Get-StreetOpenClawEffectiveWorkspaceFromConfig {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)]$Agent,
        [Parameter(Mandatory=$true)][string]$AgentId,
        [Parameter(Mandatory=$true)][string]$StateDir,
        [bool]$IsDefault=$false
    )
    $workspace=''
    if($null -ne $Agent.PSObject -and $null -ne $Agent.PSObject.Properties['workspace']){$workspace=[string]$Agent.workspace}
    if(-not[string]::IsNullOrWhiteSpace($workspace)){
        return (ConvertTo-StreetOpenClawReadPath -Path $workspace -Base $StateDir)
    }
    $defaultWorkspace=''
    try{
        if($null -ne $Config.PSObject.Properties['agents'] -and $null -ne $Config.agents -and $null -ne $Config.agents.PSObject.Properties['defaults'] -and $null -ne $Config.agents.defaults -and $null -ne $Config.agents.defaults.PSObject.Properties['workspace']){
            $defaultWorkspace=[string]$Config.agents.defaults.workspace
        }
    }catch{}
    if(-not[string]::IsNullOrWhiteSpace($defaultWorkspace)){
        $base=ConvertTo-StreetOpenClawReadPath -Path $defaultWorkspace -Base $StateDir
        if(-not[string]::IsNullOrWhiteSpace($base)){
            # OpenClaw's default agent uses agents.defaults.workspace itself;
            # secondary agents use a child directory under that shared base.
            if($IsDefault){return $base}
            return (Join-Path $base $AgentId)
        }
    }
    if([string]::IsNullOrWhiteSpace($StateDir)){return ''}
    if($IsDefault){
        if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_WORKSPACE_DIR)){
            $override=ConvertTo-StreetOpenClawReadPath -Path ([string]$env:OPENCLAW_WORKSPACE_DIR) -Base $StateDir
            if(-not[string]::IsNullOrWhiteSpace($override)){return $override}
        }
        # Named OpenClaw profiles isolate the state directory itself
        # (~/.openclaw-<profile>), so the default workspace remains the plain
        # <stateDir>\workspace leaf rather than appending the profile twice.
        return (Join-Path $StateDir 'workspace')
    }
    # Non-default named agents use <stateDir>\\workspace-<agentId>.
    return (Join-Path $StateDir ('workspace-'+$AgentId))
}

function ConvertTo-StreetOpenClawAgentRowsFromConfig {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$StateDir,
        [string]$ConfigPath='',
        [string]$DiscoverySource='config'
    )
    if($null -eq $Config -or $null -eq $Config.PSObject.Properties['agents'] -or $null -eq $Config.agents){return @()}
    $defaultModel=$null
    try{if($null -ne $Config.agents.PSObject.Properties['defaults'] -and $null -ne $Config.agents.defaults -and $null -ne $Config.agents.defaults.PSObject.Properties['model']){$defaultModel=$Config.agents.defaults.model}}catch{}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    $collectionKind=''
    $defaultAgentId=''
    if($null -ne $Config.agents.PSObject.Properties['list'] -and $null -ne $Config.agents.list){
        $collectionKind='list'
        $listRows=@($Config.agents.list)
        foreach($candidate in $listRows){
            if($null -eq $candidate -or $null -eq $candidate.PSObject){throw 'OpenClaw agents.list contains a null/non-object record; refusing to hide an invalid fourth/blank registry row.'}
            $candidateId='';if($null -ne $candidate.PSObject.Properties['id']){$candidateId=([string]$candidate.id).Trim()}elseif($null -ne $candidate.PSObject.Properties['agentId']){$candidateId=([string]$candidate.agentId).Trim()}
            if([string]::IsNullOrWhiteSpace($candidateId)){throw 'OpenClaw agents.list contains a blank/missing agent id; refusing to silently omit it.'}
            if(-not[string]::IsNullOrWhiteSpace($candidateId) -and $null -ne $candidate.PSObject.Properties['default'] -and [bool]$candidate.default){$defaultAgentId=$candidateId;break}
        }
        if([string]::IsNullOrWhiteSpace($defaultAgentId)){
            foreach($candidate in $listRows){
                if($null -eq $candidate -or $null -eq $candidate.PSObject){throw 'OpenClaw agents.list contains a null/non-object record.'}
                if($null -ne $candidate.PSObject.Properties['id']){$defaultAgentId=([string]$candidate.id).Trim()}elseif($null -ne $candidate.PSObject.Properties['agentId']){$defaultAgentId=([string]$candidate.agentId).Trim()}
                if(-not[string]::IsNullOrWhiteSpace($defaultAgentId)){break}
            }
        }
        foreach($source in $listRows){
            if($null -eq $source -or $null -eq $source.PSObject){throw 'OpenClaw agents.list contains a null/non-object record.'}
            $id='';if($null -ne $source.PSObject.Properties['id']){$id=([string]$source.id).Trim()}elseif($null -ne $source.PSObject.Properties['agentId']){$id=([string]$source.agentId).Trim()}
            if([string]::IsNullOrWhiteSpace($id)){throw 'OpenClaw agents.list contains a blank/missing agent id.'}
            $workspace=Get-StreetOpenClawEffectiveWorkspaceFromConfig -Config $Config -Agent $source -AgentId $id -StateDir $StateDir -IsDefault ($id -ieq $defaultAgentId)
            $model=if($null -ne $source.PSObject.Properties['model']){$source.model}else{$defaultModel}
            $rows.Add([pscustomobject]@{id=$id;workspace=$workspace;model=$model;discoverySource=$DiscoverySource;configPath=$ConfigPath})
        }
    }elseif($null -ne $Config.agents.PSObject.Properties['entries'] -and $null -ne $Config.agents.entries){
        $collectionKind='entries'
        $entryProperties=@($Config.agents.entries.PSObject.Properties)
        foreach($property in $entryProperties){
            $candidate=$property.Value
            if($null -ne $candidate -and $null -ne $candidate.PSObject.Properties['default'] -and [bool]$candidate.default){$defaultAgentId=([string]$property.Name).Trim();break}
        }
        if([string]::IsNullOrWhiteSpace($defaultAgentId) -and $entryProperties.Count -gt 0){$defaultAgentId=([string]$entryProperties[0].Name).Trim()}
        foreach($property in $entryProperties){
            $id=([string]$property.Name).Trim();$source=$property.Value
            if([string]::IsNullOrWhiteSpace($id) -or $null -eq $source){throw 'OpenClaw agents.entries contains a blank id or null agent record.'}
            $workspace=Get-StreetOpenClawEffectiveWorkspaceFromConfig -Config $Config -Agent $source -AgentId $id -StateDir $StateDir -IsDefault ($id -ieq $defaultAgentId)
            $model=if($null -ne $source.PSObject.Properties['model']){$source.model}else{$defaultModel}
            $rows.Add([pscustomobject]@{id=$id;workspace=$workspace;model=$model;discoverySource=$DiscoverySource;configPath=$ConfigPath})
        }
    }
    if($rows.Count -gt 0){
        $script:StreetOpenClawAgentDiscoveryStatus=[pscustomobject]@{Source=$DiscoverySource;ConfigPath=$ConfigPath;Collection=$collectionKind;Count=$rows.Count;UsedCli=($DiscoverySource -ne 'config');Detail=$(if($DiscoverySource -eq 'config'){'Read registered agents directly from OpenClaw config; no OpenClaw CLI command was required.'}else{'Read the redacted agents configuration with bounded local `openclaw config get agents --json`; Gateway/agents-list was not required.'})}
    }
    return @($rows|ForEach-Object{$_})
}

function Get-StreetOpenClawAgentsFromConfig {
    $configPath=Get-StreetOpenClawConfigPathForRead
    if([string]::IsNullOrWhiteSpace($configPath)){return @()}
    $raw=[System.IO.File]::ReadAllText($configPath,[System.Text.Encoding]::UTF8)
    if([string]::IsNullOrWhiteSpace($raw)){return @()}
    try{$config=$raw|ConvertFrom-Json -ErrorAction Stop}catch{return @()}
    $stateDir=Get-StreetOpenClawStateDirForRead
    if([string]::IsNullOrWhiteSpace($stateDir)){try{$stateDir=Split-Path -Parent $configPath}catch{}}
    return @(ConvertTo-StreetOpenClawAgentRowsFromConfig -Config $config -StateDir $stateDir -ConfigPath $configPath -DiscoverySource 'config')
}

function Get-StreetOpenClawAgentDiscoveryStatus {
    if($null -ne $script:StreetOpenClawAgentDiscoveryStatus){return $script:StreetOpenClawAgentDiscoveryStatus}
    return [pscustomobject]@{Source='unknown';ConfigPath='';Collection='';Count=0;UsedCli=$false;Detail='Agent registry has not been resolved in this process yet.'}
}

function Get-StreetOpenClawAgents {
    # Fast path: strict JSON generated by ordinary OpenClaw installs can be read
    # directly with no CLI startup at all.
    $direct=@(Get-StreetOpenClawAgentsFromConfig)
    if($direct.Count -gt 0){return @($direct)}

    # OpenClaw configuration is JSON5-capable. Windows PowerShell 5.1's
    # ConvertFrom-Json cannot parse all legal JSON5 constructs, so use OpenClaw's
    # *local config parser* as the compatibility path. `config get` is a config
    # command, not a Gateway agent operation, and returns ordinary JSON for safe
    # PowerShell consumption. Deliberately do NOT fall back to `agents list`: that
    # utility previously blocked startup on this machine.
    $capture=Invoke-StreetOpenClawCapture -Arguments @('config','get','agents','--json') -TimeoutSeconds 15 -Activity 'Reading registered OpenClaw agents from local config parser'
    if(-not $capture.Success){throw ('OpenClaw agent registry could not be read directly and local config-get fallback failed: '+[string]$capture.Output)}
    $agentsConfig=ConvertFrom-StreetLooseJson -Text ([string]$capture.Output)
    if($null -eq $agentsConfig){throw 'OpenClaw config-get returned no parseable agents configuration.'}
    if($null -ne $agentsConfig.PSObject.Properties['error']){throw ('OpenClaw config-get could not read agents: '+[string]$agentsConfig.error)}
    $config=[pscustomobject]@{agents=$agentsConfig}
    $configPath=Get-StreetOpenClawConfigPathForRead
    $stateDir=Get-StreetOpenClawStateDirForRead
    if([string]::IsNullOrWhiteSpace($stateDir) -and -not[string]::IsNullOrWhiteSpace($configPath)){try{$stateDir=Split-Path -Parent $configPath}catch{}}
    $agentRows=@(ConvertTo-StreetOpenClawAgentRowsFromConfig -Config $config -StateDir $stateDir -ConfigPath $configPath -DiscoverySource 'config-cli')
    if($agentRows.Count -eq 0){throw 'OpenClaw agents configuration contained no registered agents.'}
    return @($agentRows)
}

function Get-StreetOpenClawAgentIdValue {
    param($Agent)
    if ($null -eq $Agent) { return '' }
    if ($null -ne $Agent.PSObject.Properties['id']) { return ([string]$Agent.id).Trim() }
    if ($null -ne $Agent.PSObject.Properties['agentId']) { return ([string]$Agent.agentId).Trim() }
    return ''
}


function Get-StreetOpenClawAgentTopology {
    param([object[]]$Agents=$null,[string[]]$ExpectedAgentIds=$null)
    $rows=if($null -eq $Agents){@(Get-StreetOpenClawAgents)}else{@($Agents)}
    $ids=@();$invalidRows=0
    foreach($agent in $rows){
        $id=(Get-StreetOpenClawAgentIdValue -Agent $agent).ToLowerInvariant()
        if([string]::IsNullOrWhiteSpace($id)){$invalidRows++;continue}
        $ids += $id
    }
    $unique=@($ids|Sort-Object -Unique)
    if($null -eq $ExpectedAgentIds -or @($ExpectedAgentIds).Count -eq 0){
        $ExpectedAgentIds=if(Get-Command Get-StreetAdvisoryRequiredAgentIds -CommandType Function -ErrorAction SilentlyContinue){@(Get-StreetAdvisoryRequiredAgentIds)}else{@('street','louis','caine')}
    }
    $expected=@($ExpectedAgentIds|ForEach-Object{([string]$_).Trim().ToLowerInvariant()}|Where-Object{$_}|Sort-Object -Unique)
    $missing=@($expected|Where-Object{$_ -notin $unique})
    $extra=@($unique|Where-Object{$_ -notin $expected})
    $duplicates=@($ids|Group-Object|Where-Object{$_.Count -gt 1}|ForEach-Object{[string]$_.Name})
    return [pscustomobject]@{
        Exact=($rows.Count -eq 3 -and $invalidRows -eq 0 -and $unique.Count -eq 3 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $duplicates.Count -eq 0)
        Ids=@($unique);Missing=@($missing);Extra=@($extra);Duplicates=@($duplicates);InvalidRows=$invalidRows;RawCount=$rows.Count
        Detail=('registered='+($unique -join ',')+' | rawCount='+[string]$rows.Count+' | invalid='+[string]$invalidRows+' | missing='+$(if($missing.Count -gt 0){$missing -join ','}else{'none'})+' | extra='+$(if($extra.Count -gt 0){$extra -join ','}else{'none'})+' | duplicates='+$(if($duplicates.Count -gt 0){$duplicates -join ','}else{'none'}))
    }
}

function Resolve-StreetOpenClawAgentId {
    param(
        [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_-]+$')][string]$AgentId,
        [object[]]$Agents = $null
    )
    $available = if ($null -eq $Agents) { @(Get-StreetOpenClawAgents) } else { @($Agents) }
    foreach ($agent in $available) {
        $id = Get-StreetOpenClawAgentIdValue -Agent $agent
        if ($id -ieq $AgentId) { return $id }
    }
    # The current release is intentionally strict: Street Advisory has exactly three
    # configured occupants - the active learner plus permanent Louis and Caine.
    # Historical/default `main` is no longer treated as Caine because that can hide a
    # stale fourth-agent registry and send manager work to the wrong workspace.
    return ''
}

function Get-StreetOpenClawAgentWorkspace {
    param([Parameter(Mandatory=$true)][string]$AgentId,[object[]]$Agents=$null)
    $agents = if($null -eq $Agents){@(Get-StreetOpenClawAgents)}else{@($Agents)}
    $resolvedAgentId = Resolve-StreetOpenClawAgentId -AgentId $AgentId -Agents $agents
    if ([string]::IsNullOrWhiteSpace($resolvedAgentId)) { return '' }
    foreach ($agent in $agents) {
        $id = Get-StreetOpenClawAgentIdValue -Agent $agent
        if ($id -ieq $resolvedAgentId) {
            $workspace = if ($null -ne $agent.PSObject.Properties['workspace']) { [string]$agent.workspace } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($workspace)) {
                if ($workspace.StartsWith('~\') -or $workspace.StartsWith('~/')) {
                    if ([string]::IsNullOrWhiteSpace([string]$env:USERPROFILE)) { return '' }
                    $workspace = Join-Path $env:USERPROFILE $workspace.Substring(2)
                }
                if (-not [System.IO.Path]::IsPathRooted($workspace)) { return '' }
                try { return [System.IO.Path]::GetFullPath($workspace) } catch { return '' }
            }
        }
    }
    # Do not guess a workspace from USERPROFILE. OpenClaw can use profiles and
    # alternate state directories; a guessed path risks writing managed files into
    # the wrong profile. Callers must fail closed when the requested agent is absent
    # or OpenClaw did not return a workspace.
    return ''
}
