[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$PortableRoot,
    [switch]$Quick,
    [switch]$FocusedGatewayStreet,
    [switch]$NoPause
)
$ErrorActionPreference='Stop'
$PackRoot=[IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
foreach($name in @('SourceValidation','PathCompat','AtomicFiles','HostAdapter','PortableRuntime','PortableSession')){
    $lib=Join-Path $PackRoot ('lib\'+$name+'.ps1')
    if(-not(Test-Path -LiteralPath $lib -PathType Leaf)){throw ('PORTABLE_PRODUCTION_CERT_LIB_MISSING: '+$lib)}
    . $lib
}
if($FocusedGatewayStreet){Write-Host '[FOCUSED] Skipping full source-tree parse; focused execution is the targeted proof.' -ForegroundColor DarkCyan}else{[void](Assert-StreetPowerShellSourceTree -Root $PackRoot)}
$PowerShellExe=Get-StreetPowerShellExecutable
$root=[IO.Path]::GetFullPath($PortableRoot)
[void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'portable production certification root')
$manifestPath=Join-Path $root 'portable-runtime.json'
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw 'PORTABLE_PRODUCTION_CERT_IDENTITY_MISSING: portable-runtime.json is missing.'}
$manifestItem=Get-Item -LiteralPath $manifestPath -Force -ErrorAction Stop
if([int64]$manifestItem.Length -gt 262144){throw 'PORTABLE_PRODUCTION_CERT_IDENTITY_OVERSIZED: portable-runtime.json exceeds 256 KiB.'}
$manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
$portableInstanceId=[string]$manifest.portableInstanceId
if($portableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_PRODUCTION_CERT_INVALID_INSTANCE_ID'}
[void](Assert-StreetPortableMediaIdentity -PortableRoot $root -PortableInstanceId $portableInstanceId)

$script:PassCount=0
$script:FailCount=0
function Add-ProductionStartupResult {
    param([Parameter(Mandatory=$true)][string]$Name,[Parameter(Mandatory=$true)][bool]$Success,[string]$Detail='')
    if($Success){$script:PassCount++;Write-Host ('[PASS] '+$Name+' :: '+$Detail) -ForegroundColor Green}
    else{$script:FailCount++;Write-Host ('[FAIL] '+$Name+' :: '+$Detail) -ForegroundColor Red}
}

function Invoke-ExactChild {
    param(
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$ScriptPath,
        [string[]]$Arguments=@(),
        [string]$RequiredOutputToken='',
        [switch]$DeferResult
    )
    if(-not(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){
        Add-ProductionStartupResult -Name $Name -Success $false -Detail ('script missing: '+$ScriptPath)
        return [bool]$false
    }
    $invokeArgs=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',[IO.Path]::GetFullPath($ScriptPath))+@($Arguments)
    Write-Host ('[RUNNING] '+$Name+' :: '+$ScriptPath) -ForegroundColor Cyan
    $runId=[guid]::NewGuid().ToString('N')
    $stdout=Join-Path ([IO.Path]::GetTempPath()) ('street-exact-child-'+$runId+'.out.txt')
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-exact-child-'+$runId+'.err.txt')
    $proc=$null
    try{
        $argumentText=@($invokeArgs|ForEach-Object{ConvertTo-StreetNativeArgument -Argument ([string]$_)}) -join ' '
        $proc=Start-Process -FilePath $PowerShellExe -ArgumentList $argumentText -WorkingDirectory $PackRoot -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden -PassThru -ErrorAction Stop
        $null=$proc.Handle  # Cache the native handle: Windows PowerShell may otherwise report a misleading default exit=0.
        [void](Register-StreetOwnedChildWithJobObject -Process $proc)
        $started=Get-Date
        $nextHeartbeat=$started.AddSeconds(15)
        while(-not $proc.WaitForExit(1000)){
            if((Get-Date) -ge $nextHeartbeat){
                $tail=''
                try{$tail=Read-StreetUtf8SharedTail -Path $stdout -MaximumBytes 32768 -MaximumCharacters 8192}catch{}
                $last=@(([string]$tail -split '
?
')|Where-Object{-not[string]::IsNullOrWhiteSpace([string]$_)}|Select-Object -Last 1)
                Write-Host ('[RUNNING] '+$Name+' | elapsed='+[math]::Round(((Get-Date)-$started).TotalSeconds,0)+'s'+$(if($last.Count -gt 0){' | last: '+[string]$last[-1]}else{''})) -ForegroundColor DarkCyan
                $nextHeartbeat=(Get-Date).AddSeconds(15)
            }
        }
        $proc.WaitForExit();$proc.Refresh();$exitCode=[int]$proc.ExitCode
        $allLines=New-Object 'System.Collections.Generic.List[string]'
        foreach($path in @($stdout,$stderr)){
            if(Test-Path -LiteralPath $path -PathType Leaf){
                foreach($line in @(Get-Content -LiteralPath $path -Encoding UTF8 -ErrorAction SilentlyContinue)){
                    if(-not[string]::IsNullOrWhiteSpace([string]$line)){$allLines.Add(([string]$line).Trim())}
                }
            }
        }
        $requiredOutputSeen=[string]::IsNullOrWhiteSpace($RequiredOutputToken)
        if(-not $requiredOutputSeen){$requiredOutputSeen=(@($allLines|Where-Object{$_ -like ('*'+$RequiredOutputToken+'*')}).Count -gt 0)}
        foreach($line in @($allLines|Select-Object -Last 40)){Write-Host $line}
        $tailLines=@($allLines|Select-Object -Last 8)
        $detail='exit='+[string]$exitCode
        if($tailLines.Count -gt 0){$detail+='; '+($tailLines -join ' | ')}
        if(-not $requiredOutputSeen){$detail+='; required output token missing: '+$RequiredOutputToken}
        $success=($exitCode -eq 0 -and $requiredOutputSeen)
        $script:LastExactChildDetail=$detail
        $script:LastExactChildExitCode=$exitCode
        if(-not $DeferResult){Add-ProductionStartupResult -Name $Name -Success $success -Detail $detail}
        return [bool]$success
    }finally{
        if($null -ne $proc){
            try{
                if(-not $proc.HasExited){
                    $startUtc='';try{$startUtc=$proc.StartTime.ToUniversalTime().ToString('o')}catch{}
                    [void](Stop-StreetOwnedProcessTree -ProcessId ([int]$proc.Id) -ProcessStartUtc $startUtc -GraceMilliseconds 500)
                }
            }catch{}
            try{$proc.Dispose()}catch{}
        }
        Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue
    }
}

function Get-FocusedRememberedModelTier {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $path=Join-Path $PortableRoot 'StreetAdvisoryData\config\model-tier-hosts.json'
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return 'T1'}
    try{
        $obj=[IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
        $hostKey=([string]$env:COMPUTERNAME).ToUpperInvariant()
        $entry=@($obj.hosts|Where-Object{([string]$_.host).ToUpperInvariant() -ceq $hostKey})|Select-Object -First 1
        $tier=if($null -ne $entry){([string]$entry.currentTier).Trim().ToUpperInvariant()}else{'T1'}
        if($tier -match '^T[1-4]$'){return $tier}
    }catch{}
    return 'T1'
}
function Test-FocusedModelTierSteppedDown {
    param([string]$Before,[string]$After)
    $rank=@{T1=1;T2=2;T3=3;T4=4}
    return ($rank.ContainsKey($Before) -and $rank.ContainsKey($After) -and [int]$rank[$After] -gt [int]$rank[$Before])
}

function Invoke-ExactProbe {
    param(
        [Parameter(Mandatory=$true)][string]$ScriptPath,
        [string[]]$Arguments=@(),
        [int]$TimeoutSeconds=90,
        [string]$RequiredOutputToken=''
    )
    if(-not(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){return [pscustomobject]@{Success=$false;ExitCode=-1;Detail=('script missing: '+$ScriptPath);RequiredOutputSeen=$false}}
    $probeId=[guid]::NewGuid().ToString('N')
    $stdout=Join-Path ([IO.Path]::GetTempPath()) ('street-handoff-probe-'+$probeId+'.out.txt')
    $stderr=Join-Path ([IO.Path]::GetTempPath()) ('street-handoff-probe-'+$probeId+'.err.txt')
    try{
        $invokeArgs=@('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',[IO.Path]::GetFullPath($ScriptPath))+@($Arguments)
        $argText=(@($invokeArgs|ForEach-Object{if($_ -notmatch '[\s"]'){[string]$_}else{'"'+(([string]$_).Replace('"','\"'))+'"'}}) -join ' ')
        $proc=Start-Process -FilePath $PowerShellExe -ArgumentList $argText -WorkingDirectory $PackRoot -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden -PassThru -ErrorAction Stop
        if(-not $proc.WaitForExit([Math]::Max(1,$TimeoutSeconds)*1000)){
            try{$proc.Kill()}catch{};try{[void]$proc.WaitForExit(5000)}catch{}
            return [pscustomobject]@{Success=$false;ExitCode=124;Detail=('probe timeout after '+[string]$TimeoutSeconds+'s');RequiredOutputSeen=$false}
        }
        $proc.WaitForExit();$proc.Refresh();$exitCode=[int]$proc.ExitCode
        $lines=New-Object 'System.Collections.Generic.List[string]'
        $requiredOutputSeen=[string]::IsNullOrWhiteSpace($RequiredOutputToken)
        foreach($path in @($stdout,$stderr)){
            if(Test-Path -LiteralPath $path -PathType Leaf){
                if(-not $requiredOutputSeen){
                    $hit=Select-String -LiteralPath $path -SimpleMatch -Pattern $RequiredOutputToken -Quiet -ErrorAction SilentlyContinue
                    if($hit){$requiredOutputSeen=$true}
                }
                $tailText=''
                try{$tailText=Read-StreetUtf8SharedTail -Path $path -MaximumBytes 65536 -MaximumCharacters 32768}catch{$tailText=''}
                $tailLines=@(([string]$tailText -split '\r?\n')|Where-Object{-not[string]::IsNullOrWhiteSpace([string]$_)}|Select-Object -Last 8)
                foreach($line in $tailLines){$lines.Add(([string]$line).Trim())}
            }
        }
        $detail='exit='+[string]$exitCode;if($lines.Count -gt 0){$detail+='; '+(@($lines.ToArray()) -join ' | ')}
        if(-not $requiredOutputSeen){$detail+='; required output token missing: '+$RequiredOutputToken}
        return [pscustomobject]@{Success=($exitCode -eq 0 -and $requiredOutputSeen);ExitCode=$exitCode;Detail=$detail;RequiredOutputSeen=$requiredOutputSeen}
    }catch{return [pscustomobject]@{Success=$false;ExitCode=-1;Detail=('probe launch failure: '+$_.Exception.Message);RequiredOutputSeen=$false}}
    finally{Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue}
}

function Test-QuickOperationalControlFreshness {
    # F112: freshness must use the same package bytes and layout-derived operational
    # closure that U4 verifies. Do this comparison in-process so a child PowerShell
    # exit-code quirk can never turn a hash mismatch into a false "current" result.
    try{
        $checked=0
        foreach($relative in @(Get-StreetPortableLaunchControlClosure -OperationalOnly)){
            $normalized=([string]$relative).Replace([string][char]92,'/')
            if($normalized -in @('START-STREET-PORTABLE.ps1','START-STREET-PORTABLE.bat','VERIFY-STREET-PORTABLE.ps1','TEST-STREET-PORTABLE.ps1','SYNC-STREET-PORTABLE.ps1')){
                $expected=Join-Path $PackRoot ('tools\'+$normalized.Replace('/','\'))
            }elseif($normalized.StartsWith('Application/tools/',[StringComparison]::OrdinalIgnoreCase)){
                $expected=Join-Path $PackRoot ('tools\'+$normalized.Substring('Application/tools/'.Length).Replace('/','\'))
            }elseif($normalized.StartsWith('Application/lib/',[StringComparison]::OrdinalIgnoreCase)){
                $expected=Join-Path $PackRoot ('lib\'+$normalized.Substring('Application/lib/'.Length).Replace('/','\'))
            }elseif($normalized.StartsWith('Application/',[StringComparison]::OrdinalIgnoreCase)){
                $expected=Join-Path $PackRoot $normalized.Substring('Application/'.Length).Replace('/','\')
            }else{
                return [pscustomobject]@{Success=$false;Checked=$checked;Detail=('unmapped operational control path: '+$normalized)}
            }
            $installed=Join-StreetRelativePath -Root $root -RelativePath $normalized
            if(-not(Test-Path -LiteralPath $expected -PathType Leaf)){return [pscustomobject]@{Success=$false;Checked=$checked;Detail=('package control missing: '+$normalized)}}
            if(-not(Test-Path -LiteralPath $installed -PathType Leaf)){return [pscustomobject]@{Success=$false;Checked=$checked;Detail=('USB control missing: '+$normalized)}}
            $expectedItem=Get-Item -LiteralPath $expected -Force -ErrorAction Stop
            $installedItem=Get-Item -LiteralPath $installed -Force -ErrorAction Stop
            if([int64]$expectedItem.Length -ne [int64]$installedItem.Length){return [pscustomobject]@{Success=$false;Checked=$checked;Detail=('length mismatch: '+$normalized)}}
            $expectedHash=Get-StreetPortableFileSha256 -Path $expected
            $installedHash=Get-StreetPortableFileSha256 -Path $installed
            if($expectedHash -cne $installedHash){return [pscustomobject]@{Success=$false;Checked=$checked;Detail=('hash mismatch: '+$normalized)}}
            $checked++
        }
        return [pscustomobject]@{Success=$true;Checked=$checked;Detail=('exact operational closure hash match; files='+[string]$checked)}
    }catch{
        return [pscustomobject]@{Success=$false;Checked=0;Detail=('freshness comparison failed: '+$_.Exception.Message)}
    }
}


function Install-FocusedGatewayStreetFix {
    # Install only the focused production/control files required by F128. This deliberately
    # avoids U5/U4 and the 72k-file payload walk during failure iteration.
    $pairs=@(
        [pscustomobject]@{Source=(Join-Path $PackRoot 'tools\START-STREET-PORTABLE.ps1');Destination=(Join-Path $root 'START-STREET-PORTABLE.ps1');Name='START-STREET-PORTABLE.ps1'},
        [pscustomobject]@{Source=(Join-Path $PackRoot 'lib\RuntimeTelemetry.ps1');Destination=(Join-Path $root 'Application\lib\RuntimeTelemetry.ps1');Name='Application/lib/RuntimeTelemetry.ps1'},
        [pscustomobject]@{Source=(Join-Path $PackRoot 'lib\OpenClawAgentJson.ps1');Destination=(Join-Path $root 'Application\lib\OpenClawAgentJson.ps1');Name='Application/lib/OpenClawAgentJson.ps1'},
        [pscustomobject]@{Source=(Join-Path $PackRoot 'lib\PortableEphemeralOpenClaw.ps1');Destination=(Join-Path $root 'Application\lib\PortableEphemeralOpenClaw.ps1');Name='Application/lib/PortableEphemeralOpenClaw.ps1'},
        [pscustomobject]@{Source=(Join-Path $PackRoot 'lib\PortableSession.ps1');Destination=(Join-Path $root 'Application\lib\PortableSession.ps1');Name='Application/lib/PortableSession.ps1'},
        [pscustomobject]@{Source=(Join-Path $PackRoot 'tools\workers\INVOKE-STREET-PORTABLE-GATEWAY-WORKER.ps1');Destination=(Join-Path $root 'Application\tools\workers\INVOKE-STREET-PORTABLE-GATEWAY-WORKER.ps1');Name='Application/tools/workers/INVOKE-STREET-PORTABLE-GATEWAY-WORKER.ps1'},
        [pscustomobject]@{Source=(Join-Path $PackRoot 'lib\PortableOllamaLifecycle.ps1');Destination=(Join-Path $root 'Application\lib\PortableOllamaLifecycle.ps1');Name='Application/lib/PortableOllamaLifecycle.ps1'},
        [pscustomobject]@{Source=(Join-Path $PackRoot 'lib\HostProfile.ps1');Destination=(Join-Path $root 'Application\lib\HostProfile.ps1');Name='Application/lib/HostProfile.ps1'}
    )
    foreach($pair in $pairs){
        if(-not(Test-Path -LiteralPath $pair.Source -PathType Leaf)){throw ('FOCUSED_FIX_SOURCE_MISSING: '+$pair.Source)}
        [void](Assert-StreetPathWithinRoot -Root $root -Path $pair.Destination -Description ('focused repair '+$pair.Name))
        [void](Assert-StreetNoReparsePointAncestors -Path $pair.Destination -AllowMissingLeaf -Description ('focused repair '+$pair.Name))
        $parent=Split-Path -Parent $pair.Destination;if(-not(Test-Path -LiteralPath $parent -PathType Container)){throw ('FOCUSED_FIX_DESTINATION_PARENT_MISSING: '+$parent)}
        $bytes=[IO.File]::ReadAllBytes($pair.Source)
        Write-StreetBytesAtomic -Path $pair.Destination -Bytes $bytes
        $sourceHash=Get-StreetPortableFileSha256 -Path $pair.Source
        $destHash=Get-StreetPortableFileSha256 -Path $pair.Destination
        if($sourceHash -cne $destHash){throw ('FOCUSED_FIX_HASH_MISMATCH: '+$pair.Name)}
        Write-Host ('[PASS] Focused repair installed '+$pair.Name+' | sha256='+$destHash) -ForegroundColor Green
    }
}

if($FocusedGatewayStreet){
    $focusedOk=$true
    try{
        Write-Host '[FOCUSED] Retesting only the failed private Gateway + Street production turn.' -ForegroundColor Yellow
        Write-Host '[FOCUSED] Includes bounded model prewarm and one clean lower-tier relaunch if the selected model cold-loads too slowly. Skipped: U5, U4/72k-file verification, handoff attestation, context refresh, plugin inventory, web canary, Louis, Caine, and post-start U4.' -ForegroundColor DarkYellow
        Install-FocusedGatewayStreetFix
        [void](Assert-StreetPortableMediaIdentity -PortableRoot $root -PortableInstanceId $portableInstanceId)
        $usbStartup=Join-Path $root 'START-STREET-PORTABLE.ps1'
        $priorFocusedDeadline=[string]$env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC
        try{
            # F129: honor the outer controller's anchored deadline (stage start + budget
            # minus a 60s cleanup reserve) verbatim. Only when no valid anchor was
            # received fall back to a local 840s budget, so nested phases still fail
            # fast with FOCUSED_RETEST_BUDGET_EXHAUSTED instead of overrunning the
            # outer stage budget and being hard-killed with leftover lock residue.
            $anchoredFocusedDeadline=[DateTime]::MinValue
            if([string]::IsNullOrWhiteSpace($priorFocusedDeadline) -or -not[DateTime]::TryParse($priorFocusedDeadline,[ref]$anchoredFocusedDeadline)){
                $env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC=[DateTime]::UtcNow.AddSeconds(2340).ToString('o')
                $focusedDeadlineOrigin='local fallback; no outer controller anchor was received'
            }else{
                $env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC=$anchoredFocusedDeadline.ToUniversalTime().ToString('o')
                $focusedDeadlineOrigin='anchored by the outer certification controller'
            }
            Write-Host ('[FOCUSED] Shared nested deadline: '+$env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC+' UTC; '+$focusedDeadlineOrigin+'; 60s remains reserved under the 2400s outer controller for cleanup/reporting.') -ForegroundColor DarkCyan
            $beforeTier=Get-FocusedRememberedModelTier -PortableRoot $root
            $firstFocusedOk=Invoke-ExactChild -Name 'Focused private Gateway + Street agent turn' -ScriptPath $usbStartup -Arguments @('-CertificationMode','-FocusedGatewayStreetCertification') -RequiredOutputToken 'FOCUSED_GATEWAY_STREET_CERTIFICATION: PASS' -DeferResult
            if($firstFocusedOk){
                Add-ProductionStartupResult -Name 'Focused private Gateway + Street agent turn' -Success $true -Detail ([string]$script:LastExactChildDetail)
            }else{
                $firstFocusedDetail=[string]$script:LastExactChildDetail
                $afterTier=Get-FocusedRememberedModelTier -PortableRoot $root
                if(Test-FocusedModelTierSteppedDown -Before $beforeTier -After $afterTier){
                    Write-Warning ('FOCUSED MODEL FALLBACK: '+$beforeTier+' was too slow/failed during prewarm; relaunching once with '+$afterTier+' after the child completed normal cleanup.')
                    if(-not(Invoke-ExactChild -Name ('Focused private Gateway + Street agent turn fallback '+$afterTier) -ScriptPath $usbStartup -Arguments @('-CertificationMode','-FocusedGatewayStreetCertification') -RequiredOutputToken 'FOCUSED_GATEWAY_STREET_CERTIFICATION: PASS')){$focusedOk=$false}
                }else{
                    Add-ProductionStartupResult -Name 'Focused private Gateway + Street agent turn' -Success $false -Detail $firstFocusedDetail
                    $focusedOk=$false
                }
            }
        }finally{
            if([string]::IsNullOrWhiteSpace($priorFocusedDeadline)){Remove-Item Env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC -ErrorAction SilentlyContinue}else{$env:STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC=$priorFocusedDeadline}
        }
        $latest=Join-Path $root 'PortableDiagnostics\startup\LATEST.json'
        if($focusedOk){
            if(-not(Test-Path -LiteralPath $latest -PathType Leaf)){throw 'Focused startup diagnostic is missing.'}
            $proof=[IO.File]::ReadAllText($latest,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$proof.status -ne 'PASS' -or -not[bool]$proof.certificationMode){throw 'Focused startup diagnostic did not record PASS certification mode.'}
            Add-ProductionStartupResult -Name 'Focused startup diagnostic' -Success $true -Detail $latest
        }
    }catch{
        Add-ProductionStartupResult -Name 'Focused Gateway/Street certification controller' -Success $false -Detail $_.Exception.Message
        $focusedOk=$false
    }
    Write-Host ''
    Write-Host ('FOCUSED FINAL SUMMARY: PASS='+[string]$script:PassCount+' | WARN=0 | FAIL='+[string]$script:FailCount) -ForegroundColor $(if($focusedOk -and $script:FailCount -eq 0){'Green'}else{'Red'})
    if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
    if($focusedOk -and $script:FailCount -eq 0){exit 0}
    exit 1
}

$allOk=$true
try{
    $repair=Join-Path $PackRoot 'tools\REPAIR-STREET-PORTABLE-LAUNCH.ps1'
    $u4=Join-Path $PackRoot 'tools\TEST-STREET-PORTABLE.ps1'
    $handoff=Join-Path $PackRoot 'tools\ASSERT-STREET-PORTABLE-HANDOFF.ps1'
    $handoffReceipt=Join-Path $root 'PortableDiagnostics\startup\handoff-attestation-latest.json'
    $controlFresh=$false
    if($Quick){
        Write-Host '[RUNNING] Quick in-process operational-control hash comparison before conditional repair...' -ForegroundColor Cyan
        $freshProbe=Test-QuickOperationalControlFreshness
        if([bool]$freshProbe.Success){
            $controlFresh=$true
            Write-Host ('[PASS] USB operational control closure already hash-matches the verified package; skipping redundant write-heavy U5 rewrite. '+[string]$freshProbe.Detail) -ForegroundColor Green
        }else{
            Write-Host ('[INFO] USB control layer is not current; authoritative U5 repair is required. '+[string]$freshProbe.Detail) -ForegroundColor Yellow
        }
        if(-not $controlFresh){
            if(-not(Invoke-ExactChild -Name 'U5 authoritative startup-critical rewrite' -ScriptPath $repair -Arguments @('-PortableRoot',$root,'-ExpectedPortableInstanceId',$portableInstanceId,'-ForceCriticalRewrite','-NoPause'))){$allOk=$false}
            if($allOk){
                $afterRepair=Test-QuickOperationalControlFreshness
                if(-not[bool]$afterRepair.Success){
                    Add-ProductionStartupResult -Name 'Post-U5 operational control hash agreement' -Success $false -Detail ([string]$afterRepair.Detail)
                    $allOk=$false
                }else{
                    Write-Host ('[PASS] Post-U5 operational control hash agreement :: '+[string]$afterRepair.Detail) -ForegroundColor Green
                }
            }
        }
        if($allOk -and -not(Invoke-ExactChild -Name 'U4 exact portable verification before startup' -ScriptPath $u4 -Arguments @('-PortableRoot',$root,'-OperationalOnly','-NoPause'))){$allOk=$false}
    }else{
        if(-not(Invoke-ExactChild -Name 'U5 current portable control-layer repair' -ScriptPath $repair -Arguments @('-PortableRoot',$root,'-ExpectedPortableInstanceId',$portableInstanceId,'-NoPause'))){$allOk=$false}
        if($allOk -and -not(Invoke-ExactChild -Name 'U4 exact portable verification' -ScriptPath $u4 -Arguments @('-PortableRoot',$root,'-NoPause'))){$allOk=$false}
    }

    if($allOk){
        $prepare=Join-Path $PackRoot 'tools\PREPARE-STREET-PORTABLE-HOST.ps1'
        if(-not(Invoke-ExactChild -Name 'Host readiness preparation' -ScriptPath $prepare -Arguments @('-PortableRoot',$root,'-NoPause'))){$allOk=$false}
    }

    if($allOk){
        $handoffArguments=@('-PortableRoot',$root,'-PackageCoreRoot',$PackRoot,'-ExpectedPortableInstanceId',$portableInstanceId)
        if($Quick){$handoffArguments+=@('-OperationalOnly')}
        if(-not(Invoke-ExactChild -Name 'Exact package-to-USB handoff attestation' -ScriptPath $handoff -Arguments $handoffArguments -RequiredOutputToken 'PORTABLE_HANDOFF_ATTESTATION: PASS')){$allOk=$false}
        if($allOk -and -not(Test-Path -LiteralPath $handoffReceipt -PathType Leaf)){Add-ProductionStartupResult -Name 'Handoff receipt exists' -Success $false -Detail $handoffReceipt;$allOk=$false}
        elseif($allOk){Add-ProductionStartupResult -Name 'Handoff receipt exists' -Success $true -Detail $handoffReceipt}
    }

    if($allOk){
        $usbStartup=Join-Path $root 'START-STREET-PORTABLE.ps1'
        $previousHandoff=[string]$env:STREET_ADVISORY_HANDOFF_ATTESTATION
        try{
            $env:STREET_ADVISORY_HANDOFF_ATTESTATION=$handoffReceipt
            if(-not(Invoke-ExactChild -Name 'Exact production portable startup certification' -ScriptPath $usbStartup -Arguments @('-CertificationMode') -RequiredOutputToken 'PORTABLE_CONTROL_BUILD: v25.9-F130')){$allOk=$false}
        }finally{
            if([string]::IsNullOrWhiteSpace($previousHandoff)){Remove-Item Env:STREET_ADVISORY_HANDOFF_ATTESTATION -ErrorAction SilentlyContinue}
            else{$env:STREET_ADVISORY_HANDOFF_ATTESTATION=$previousHandoff}
        }
    }

    if($allOk){
        if($Quick){
            $postProbe=Invoke-ExactProbe -ScriptPath $handoff -Arguments @('-PortableRoot',$root,'-PackageCoreRoot',$PackRoot,'-ExpectedPortableInstanceId',$portableInstanceId,'-OperationalOnly') -RequiredOutputToken 'PORTABLE_HANDOFF_ATTESTATION: PASS'
            $postStartVerified=[bool]$postProbe.Success
            Add-ProductionStartupResult -Name 'Post-start critical control-layer verification' -Success $postStartVerified -Detail ([string]$postProbe.Detail)
        }else{
            $postStartVerified=Invoke-ExactChild -Name 'Post-start portable control-layer verification' -ScriptPath $u4 -Arguments @('-PortableRoot',$root,'-NoPause')
        }
        if(-not $postStartVerified){
            Add-ProductionStartupResult -Name 'PORTABLE_PRODUCTION_CONTROL_DRIFT' -Success $false -Detail 'The real production startup changed or exposed drift in the verified USB control layer. Repairing the exact control closure so later independent certification can continue.'
            [void](Invoke-ExactChild -Name 'Post-start control-layer recovery repair' -ScriptPath $repair -Arguments @('-PortableRoot',$root,'-ExpectedPortableInstanceId',$portableInstanceId,'-NoPause'))
            if(-not $Quick){[void](Invoke-ExactChild -Name 'Post-start recovered control-layer verification' -ScriptPath $u4 -Arguments @('-PortableRoot',$root,'-NoPause'))}
            $allOk=$false
        }else{
            Add-ProductionStartupResult -Name 'Post-start control-layer recovery repair' -Success $true -Detail 'Not required; production startup preserved the verified control closure.'
        }
    }

    $latest=Join-Path $root 'PortableDiagnostics\startup\LATEST.json'
    if($allOk){
        try{
            if(-not(Test-Path -LiteralPath $latest -PathType Leaf)){throw 'LATEST.json is missing.'}
            $item=Get-Item -LiteralPath $latest -Force -ErrorAction Stop
            if([int64]$item.Length -gt 1048576){throw 'LATEST.json exceeds 1 MiB.'}
            $proof=[IO.File]::ReadAllText($latest,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if(-not[bool]$proof.certificationMode){throw 'certificationMode is not true.'}
            if([string]$proof.status -ne 'PASS'){throw ('status is '+[string]$proof.status+' rather than PASS.')}
            if([string]$proof.portableRoot -and [IO.Path]::GetFullPath([string]$proof.portableRoot) -cne $root){throw 'portableRoot in LATEST.json does not match the certified root.'}
            Add-ProductionStartupResult -Name 'Trusted production startup diagnostic' -Success $true -Detail ('certificationMode=true; status=PASS; '+$latest)
        }catch{
            Add-ProductionStartupResult -Name 'Trusted production startup diagnostic' -Success $false -Detail $_.Exception.Message
            $allOk=$false
        }
    }
}catch{
    Add-ProductionStartupResult -Name 'Production startup certification controller' -Success $false -Detail $_.Exception.Message
    $allOk=$false
}

Write-Host ''
Write-Host ('FINAL SUMMARY: PASS='+[string]$script:PassCount+' | WARN=0 | FAIL='+[string]$script:FailCount) -ForegroundColor $(if($allOk -and $script:FailCount -eq 0){'Green'}else{'Red'})
if(-not $NoPause -and -not[Console]::IsInputRedirected){[void](Read-Host 'Press Enter to close')}
if($allOk -and $script:FailCount -eq 0){exit 0}
exit 1
