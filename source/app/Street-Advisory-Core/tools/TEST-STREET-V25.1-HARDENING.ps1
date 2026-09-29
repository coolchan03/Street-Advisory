[CmdletBinding()]
param([string]$JsonReportPath='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
$sourceGate=Join-Path $PackRoot 'lib/SourceValidation.ps1';. $sourceGate
$gate=Assert-StreetPowerShellSourceTree -Root $PackRoot
foreach($name in @('ReleaseProfile','AtomicFiles','HostAdapter','PathCompat','ReliabilityGuard','LogRetention','AcceptedWorkStore','WebSourceHistory','StorageDomains','ControllerLock','RuntimeTelemetry')){
    $path=Join-Path $PackRoot ('lib/'+$name+'.ps1');if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('HARDENING_DEPENDENCY_MISSING: '+$path)};. $path
}
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('StreetV251Hardening-'+[Guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $scratch -Force|Out-Null
$originalHome=[string]$env:STREET_ADVISORY_HOME;$env:STREET_ADVISORY_HOME=$scratch
$results=New-Object 'System.Collections.Generic.List[object]'
function Invoke-V251Case([string]$Name,[scriptblock]$Body){try{& $Body|Out-Null;$results.Add([pscustomobject]@{name=$Name;status='PASS';detail=''});Write-Host ('[PASS] '+$Name) -ForegroundColor Green}catch{$results.Add([pscustomobject]@{name=$Name;status='FAIL';detail=[string]$_.Exception.Message});Write-Host ('[FAIL] '+$Name+' :: '+$_.Exception.Message) -ForegroundColor Red}}
function Assert-V251([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Test-SoloTransientBranchBeforeFailureIncrement {
    param([Parameter(Mandatory=$true)][string]$Source,[Parameter(Mandatory=$true)][string]$Classifier,[int]$Minimum=2)
    $classifierMatches=[regex]::Matches($Source,[regex]::Escape($Classifier))
    if($classifierMatches.Count -lt $Minimum){return $false}
    $verified=0
    foreach($match in $classifierMatches){
        $tail=$Source.Substring($match.Index)
        $continueAt=$tail.IndexOf('continue',[StringComparison]::Ordinal)
        $failureAt=$tail.IndexOf('$failures++',[StringComparison]::Ordinal)
        if($continueAt -lt 0 -or $failureAt -lt 0 -or $continueAt -gt $failureAt){continue}
        $verified++
        if($verified -ge $Minimum){return $true}
    }
    return $false
}
try{
    Invoke-V251Case 'release-identity' {Assert-V251 ([string](Get-StreetAdvisoryReleaseProfile).Version -eq '25.9') 'Release profile is not v25.9.'}
    Invoke-V251Case 'source-contract-gate' {Assert-V251 ([bool]$gate.Success) 'Source parser/contract gate did not pass.'}
    Invoke-V251Case 'source-contract-inline-parameter-fixture' {
        $validFixture="function InlineParameterFixture([string]`$Message,[switch]`$Enabled){ return `$Message }`nInlineParameterFixture -Message 'ok' -Enabled"
        $fixtureTokens=$null;$fixtureErrors=$null
        $validAst=[System.Management.Automation.Language.Parser]::ParseInput($validFixture,[ref]$fixtureTokens,[ref]$fixtureErrors)
        Assert-V251 (@($fixtureErrors).Count -eq 0) 'Inline-parameter fixture did not parse.'
        $validContracts=Get-StreetFunctionParameterContracts -Asts @($validAst)
        $validHazards=Get-StreetInvalidInternalNamedParameterHazards -Ast $validAst -Contracts $validContracts -Path '<inline-valid-fixture>'
        Assert-V251 (@($validHazards).Count -eq 0) 'Valid inline function parameters were incorrectly rejected by the source contract gate.'

        $invalidFixture="function InlineParameterFixture([string]`$Message){ return `$Message }`nInlineParameterFixture -ProgressAction 'bad'"
        $invalidTokens=$null;$invalidErrors=$null
        $invalidAst=[System.Management.Automation.Language.Parser]::ParseInput($invalidFixture,[ref]$invalidTokens,[ref]$invalidErrors)
        Assert-V251 (@($invalidErrors).Count -eq 0) 'Invalid-named-parameter fixture did not parse syntactically.'
        $invalidContracts=Get-StreetFunctionParameterContracts -Asts @($invalidAst)
        $invalidHazards=Get-StreetInvalidInternalNamedParameterHazards -Ast $invalidAst -Contracts $invalidContracts -Path '<inline-invalid-fixture>'
        Assert-V251 (@($invalidHazards|Where-Object{[string]$_.Code -eq 'SOURCE_INVALID_NAMED_PARAMETER'}).Count -eq 1) 'Deliberately invalid named parameter was not rejected by the source contract gate.'
    }
    Invoke-V251Case 'source-contract-indexed-generic-list-fixture' {
        $indexedFixture="`$children=@{};`$children[1]=New-Object 'System.Collections.Generic.List[object]';foreach(`$row in @(`$children[1])){[void]`$row}"
        $fixtureTokens=$null;$fixtureErrors=$null
        $indexedAst=[System.Management.Automation.Language.Parser]::ParseInput($indexedFixture,[ref]$fixtureTokens,[ref]$fixtureErrors)
        Assert-V251 (@($fixtureErrors).Count -eq 0) 'Indexed generic-list fixture did not parse.'
        $indexedHazards=@(Get-StreetGenericListArraySubexpressionHazards -Ast $indexedAst -Path '<indexed-generic-list-fixture>')
        Assert-V251 (@($indexedHazards|Where-Object{[string]$_.Code -eq 'DLR_GENERIC_LIST_INDEX_ARRAY_SUBEXPRESSION'}).Count -eq 1) 'Indexed generic-list array-subexpression hazard was not detected.'
    }
    Invoke-V251Case 'process-descendant-indexed-list-enumeration' {
        $table=@{}
        $table[100]=[pscustomobject]@{ProcessId=100;ParentProcessId=1;ProcessStartUtc=''}
        $table[101]=[pscustomobject]@{ProcessId=101;ParentProcessId=100;ProcessStartUtc=''}
        $table[102]=[pscustomobject]@{ProcessId=102;ParentProcessId=101;ProcessStartUtc=''}
        $descendants=@(Get-StreetProcessDescendants -RootProcessId 100 -ProcessTable $table)
        Assert-V251 ($descendants.Count -eq 2) 'Synthetic process tree did not return both descendants.'
        Assert-V251 (@($descendants|ForEach-Object{[int]$_.ProcessId}) -contains 101) 'Synthetic process tree omitted first-level child.'
        Assert-V251 (@($descendants|ForEach-Object{[int]$_.ProcessId}) -contains 102) 'Synthetic process tree omitted nested child.'
    }
    Invoke-V251Case 'controller-lock-nonreentrant' {
        $lockPath=Join-Path $scratch 'controller-lock/nonreentrant.lock.json';New-Item -ItemType Directory -Path (Split-Path -Parent $lockPath) -Force|Out-Null
        $first=$null;$duplicate=$null;$second=$null;$duplicateRejected=$false
        try{
            $first=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'v25.1 lock fixture' -Mode 'FIRST' -GuardTimeoutSeconds 1
            try{$duplicate=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'v25.1 duplicate fixture' -Mode 'DUPLICATE' -GuardTimeoutSeconds 1}catch{$duplicateRejected=([string]$_.Exception.Message -match 'already owned|pre-existing owner|duplicate')}
            finally{if($null -ne $duplicate){Exit-StreetControllerLock -LockPath $lockPath -LockRecord $duplicate;$duplicate=$null}}
            Assert-V251 $duplicateRejected 'Same-process re-entrant controller acquisition was not rejected.'
        }finally{if($null -ne $first){Exit-StreetControllerLock -LockPath $lockPath -LockRecord $first;$first=$null}}
        try{
            $second=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'v25.1 reacquire fixture' -Mode 'SECOND' -GuardTimeoutSeconds 1
            Assert-V251 ($null -ne $second) 'Controller mutex was not released after the first owner exited.'
        }finally{if($null -ne $second){Exit-StreetControllerLock -LockPath $lockPath -LockRecord $second}}
    }
    Invoke-V251Case 'resource-admission-low-memory-continues' {
        $storageProbe={return [pscustomobject]@{Classification='HEALTHY';AvailableBytes=20GB;TotalBytes=100GB;LowBytes=2GB;CriticalBytes=512MB}}
        foreach($available in @([long](1GB),[long](1536MB),[long]2100000000)){
            $health=Get-StreetMemoryHealth -AvailableMemoryBytes $available -TotalMemoryBytes 16GB
            Assert-V251 ([string]$health.Classification -eq 'LOW') ('Expected advisory LOW memory classification for availableBytes='+[string]$available+'.')
            $memoryProbe={return (Get-StreetMemoryHealth -AvailableMemoryBytes $available -TotalMemoryBytes 16GB)}.GetNewClosure()
            foreach($i in 1..12){
                $admission=Wait-StreetModelResourceAdmission -StateBase $scratch -MaxWaitSeconds 1 -SampleSeconds 1 -MemoryProbe $memoryProbe -StorageProbe $storageProbe
                Assert-V251 ([bool]$admission.Admitted -and [string]$admission.Classification -eq 'MEMORY_LOW_WARNING') 'Warning-level low memory blocked a healthy model turn.'
            }
        }
    }
    Invoke-V251Case 'resource-admission-extreme-memory-pauses' {
        $health=Get-StreetMemoryHealth -AvailableMemoryBytes 128MB -TotalMemoryBytes 16GB
        Assert-V251 ([string]$health.Classification -eq 'CRITICAL') '128MB available memory was not classified as the extreme emergency tier.'
        $memoryProbe={return [pscustomobject]@{Classification='CRITICAL';AvailableBytes=128MB;TotalBytes=16GB;LowBytes=2GB;CriticalBytes=256MB}}
        $storageProbe={return [pscustomobject]@{Classification='HEALTHY';AvailableBytes=20GB;TotalBytes=100GB;LowBytes=2GB;CriticalBytes=512MB}}
        $threw=$false;try{[void](Wait-StreetModelResourceAdmission -StateBase $scratch -MaxWaitSeconds 1 -MemoryProbe $memoryProbe -StorageProbe $storageProbe)}catch{$threw=([string]$_.Exception.Message -match '^RESOURCE_PRESSURE_MEMORY_CRITICAL:')}
        Assert-V251 $threw 'Extreme memory pressure did not pause a new model turn.'
    }
    Invoke-V251Case 'solo-resource-pressure-does-not-poison-failure-streak' {
        $solo=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SOLO-LOOP.ps1'),[Text.Encoding]::UTF8)
        Assert-V251 (Test-SoloTransientBranchBeforeFailureIncrement -Source $solo -Classifier 'Test-StreetTransientResourcePressureMessage' -Minimum 2) 'Street-only web/PDF loops do not both bypass failure-streak increments for transient resource pressure.'
        foreach($message in @('RESOURCE_PRESSURE_MEMORY_CRITICAL: fixture','RESOURCE_PRESSURE_MEMORY_DEFERRED: legacy fixture','RESOURCE_PRESSURE_DISK_CRITICAL: fixture','RESOURCE_PRESSURE_DISK_DEFERRED: fixture')){
            Assert-V251 (Test-StreetTransientResourcePressureMessage -Message $message) ('Transient resource-pressure classifier missed: '+$message)
        }
    }
    Invoke-V251Case 'low-memory-context-downshift-contract' {
        $role=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/RoleRunner.ps1'),[Text.Encoding]::UTF8)
        Assert-V251 ($role -match 'MEMORY_LOW_CONTEXT_DOWNSHIFT') 'Role runner has no low-memory 50K-to-standard context downshift marker.'
        Assert-V251 ($role -match 'EstimatedRequiredTokens\s*-le\s*\$standardContext') 'Context downshift is not guarded by packet-fit evidence.'
        Assert-V251 ($role -match 'MEMORY_LOW_EXTENDED_REQUIRED_CONTINUE') 'Large packets are not explicitly permitted to retain required extended context under advisory low memory.'
    }
    Invoke-V251Case 'resource-admission-low-disk-deferred' {
        $memoryProbe={return [pscustomobject]@{Classification='HEALTHY';AvailableBytes=8GB;TotalBytes=16GB;LowBytes=2GB;CriticalBytes=768MB}}
        $storageProbe={return [pscustomobject]@{Classification='LOW';AvailableBytes=1GB;TotalBytes=100GB;LowBytes=2GB;CriticalBytes=512MB}}
        $threw=$false;try{[void](Wait-StreetModelResourceAdmission -StateBase $scratch -MaxWaitSeconds 1 -SampleSeconds 1 -MemoryProbe $memoryProbe -StorageProbe $storageProbe)}catch{$threw=([string]$_.Exception.Message -match '^RESOURCE_PRESSURE_DISK_DEFERRED:')}
        Assert-V251 $threw 'LOW disk did not defer a new model turn.'
    }
    Invoke-V251Case 'openclaw-utility-cim-fallback-contract' {
        $hostAdapter=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/HostAdapter.ps1'),[Text.Encoding]::UTF8)
        Assert-V251 ($hostAdapter -match 'Invoke-StreetIdentityCheckedCimTerminate' -and $hostAdapter -match 'Win32_Process' -and $hostAdapter -match 'Invoke-CimMethod' -and $hostAdapter -match "MethodName 'Terminate'" -and $hostAdapter -match 'PROCESS_IDENTITY_MISMATCH') 'Identity-checked CIM fallback contract is incomplete.'
    }
    Invoke-V251Case 'openclaw-utility-quarantine-self-clears' {
        $runtime=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/RuntimeTelemetry.ps1'),[Text.Encoding]::UTF8)
        Assert-V251 ($runtime -match 'cleanupAttemptCount' -and $runtime -match 'lastCleanupAttemptUtc' -and $runtime -match 'ProcessName' -and $runtime -match 'ParentProcessId' -and $runtime -match 'stillPending.Count -eq 0') 'Utility quarantine does not retain diagnostics and self-clear contract.'
    }
    Invoke-V251Case 'openclaw-dll-init-transient-classification' {
        foreach($message in @('OPENCLAW_UTILITY_CLEANUP_PENDING: fixture','taskkill exit=-1073741502','0xC0000142','STATUS_DLL_INIT_FAILED')){Assert-V251 (Test-StreetTransientHostRuntimeMessage -Message $message) ('Transient host/runtime classifier missed: '+$message)}
    }
    Invoke-V251Case 'solo-openclaw-cleanup-pending-does-not-poison-failure-streak' {
        $solo=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-SOLO-LOOP.ps1'),[Text.Encoding]::UTF8)
        Assert-V251 (Test-SoloTransientBranchBeforeFailureIncrement -Source $solo -Classifier 'Test-StreetTransientHostRuntimeMessage' -Minimum 2) 'Street-only Web/PDF loops do not both bypass failure-streak increments for transient OpenClaw/Windows host conditions.'
        Assert-V251 ($solo -match 'Sync-StreetSoloContextWithRecovery') 'Street-only startup context synchronization does not retry transient cleanup/runtime failures.'
    }
    Invoke-V251Case 'openclaw-utility-r4-containment-and-native-fallback' {
        $runtime=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/RuntimeTelemetry.ps1'),[Text.Encoding]::UTF8)
        $hostAdapter=[IO.File]::ReadAllText((Join-Path $PackRoot 'lib/HostAdapter.ps1'),[Text.Encoding]::UTF8)
        Assert-V251 ($hostAdapter -match '(?s)function\s+Start-StreetPowerShellFile.*?Start-StreetHostProcess[^\r\n]*-ContainToParent') 'Start-StreetPowerShellFile does not assign its child to the kill-on-close owned-child Job Object.'
        Assert-V251 ($runtime -notmatch 'Start-StreetPowerShellFile[^\r\n]*-ContainToParent') 'RuntimeTelemetry passes undeclared -ContainToParent to Start-StreetPowerShellFile.'
        Assert-V251 ($hostAdapter -match 'Invoke-StreetIdentityCheckedNativeTerminate' -and $hostAdapter -match 'TerminateProcessById' -and $hostAdapter -match 'Reset-StreetOwnedChildJobObject') 'R4 native termination / Job Object recycle fallback contract is incomplete.'
    }
    Invoke-V251Case 'openclaw-cleanup-100-pending-checks-bounded' {
        $phases=New-Object 'System.Collections.Generic.List[string]';$maxFastRetry=0;$degradedSeen=$false;$jobRecycleSeen=$false
        foreach($i in 1..100){
            $policy=Get-StreetOpenClawCleanupRecoveryPolicy -AttemptCount $i
            $phases.Add([string]$policy.Phase)
            if([string]$policy.Phase -eq 'FAST'){$maxFastRetry=[Math]::Max($maxFastRetry,[int]$policy.NextRetrySeconds)}
            if([string]$policy.Phase -eq 'JOB_RECYCLE'){$jobRecycleSeen=$true}
            if([string]$policy.Phase -eq 'DEGRADED'){$degradedSeen=$true;Assert-V251 ([int]$policy.NextRetrySeconds -ge 60) ('Degraded cleanup retry remained too aggressive at attempt '+[string]$i+'.')}
        }
        Assert-V251 $jobRecycleSeen '100-check simulation never reached bounded Job Object recycle escalation.'
        Assert-V251 $degradedSeen '100-check simulation never entered DEGRADED recovery.'
        Assert-V251 (@($phases|Where-Object{$_ -in @('FAST','JOB_RECYCLE')}).Count -le 3) 'Cleanup remained in fast retry phases beyond the configured bounded window.'
        Assert-V251 ($maxFastRetry -le 30) 'Fast cleanup retry interval is unexpectedly long.'
    }
    Invoke-V251Case 'retirement-complete-marker-recovery' {
        $history=Join-Path $scratch 'retirement-recovery/web-source-history.json';New-Item -ItemType Directory -Path (Split-Path -Parent $history) -Force|Out-Null
        foreach($i in 1..2){$url=('https://example.invalid/recovery-'+$i);[void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.invalid' -RunId ('recovery-'+$i) -Outcome 'report-completed' -ResearchQuestion 'q')}
        $ledger=Get-StreetWebRetirementLedgerPath -HistoryPath $history;Remove-Item -LiteralPath $ledger -Force
        $head=Initialize-StreetWebRetirementIndex -HistoryPath $history
        Assert-V251 ([int]$head.sequence -eq 2 -and (Test-Path -LiteralPath $ledger -PathType Leaf)) 'Complete marker chain did not restore a missing retirement ledger.'
    }
    Invoke-V251Case 'retirement-incomplete-marker-fails-closed' {
        $history=Join-Path $scratch 'retirement-failclosed/web-source-history.json';New-Item -ItemType Directory -Path (Split-Path -Parent $history) -Force|Out-Null
        foreach($i in 1..3){$url=('https://example.invalid/failclosed-'+$i);[void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.invalid' -RunId ('failclosed-'+$i) -Outcome 'report-completed' -ResearchQuestion 'q')}
        Remove-Item -LiteralPath (Get-StreetWebRetirementMarkerPath -HistoryPath $history -CanonicalUrl 'https://example.invalid/failclosed-2') -Force
        Remove-Item -LiteralPath (Get-StreetWebRetirementLedgerPath -HistoryPath $history) -Force
        $threw=$false;try{[void](Initialize-StreetWebRetirementIndex -HistoryPath $history)}catch{$threw=([string]$_.Exception.Message -match 'STATE_UNRECOVERABLE|RETIREMENT_LEDGER_LOSS')}
        Assert-V251 $threw 'Incomplete retirement markers did not fail closed.'
    }
    Invoke-V251Case 'owned-child-process-containment' {
        $child=$null
        try{
            $child=Start-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'tools/TEST-STREET-DETACHED-CHILD.ps1') -Arguments @('-Seconds','3') -Hidden
            Start-Sleep -Milliseconds 250
            $identity=Get-StreetProcessScalarSnapshot -ProcessId ([int]$child.Id)
            Assert-V251 ([bool]$identity.Alive) 'Contained Street-owned child did not start.'
            Stop-StreetOwnedProcessTree -ProcessId ([int]$child.Id) -ProcessStartUtc ([string]$identity.StartUtc)
        }finally{if($null -ne $child){try{$child.Dispose()}catch{}}}
    }
    Invoke-V251Case 'exact-focused-certification-contract' {
        $focused=[IO.File]::ReadAllText((Join-Path $PackRoot 'tools/TEST-STREET-FOCUSED.ps1'),[Text.Encoding]::UTF8)
        Assert-V251 ($focused -match 'Assert-StreetExactCertificationResultSet' -and $focused -notmatch 'passCount\s*-ne\s*19') 'Focused certification still relies on stale magic-count bookkeeping.'
    }
    Invoke-V251Case 'structured-failure-taxonomy' {
        $controller=[IO.File]::ReadAllText((Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1'),[Text.Encoding]::UTF8)
        Assert-V251 ($controller -match "return 'RESOURCE_PRESSURE'" -and $controller -match "return 'STATE_CORRUPTION'" -and $controller -match 'resource pressure did not increment the learning failure streak') 'Unattended failure taxonomy does not preserve resource pressure without poisoning the failure streak.'
    }
    Invoke-V251Case 'read-only-retirement-status' {
        $history=Join-Path $scratch 'read-only-status/web-source-history.json';New-Item -ItemType Directory -Path (Split-Path -Parent $history) -Force|Out-Null
        $beforeFiles=@(Get-ChildItem -LiteralPath (Split-Path -Parent $history) -File -Recurse -ErrorAction SilentlyContinue).Count
        $status=Get-StreetWebSourceHistoryStatus -Path $history
        $afterFiles=@(Get-ChildItem -LiteralPath (Split-Path -Parent $history) -File -Recurse -ErrorAction SilentlyContinue).Count
        Assert-V251 ($beforeFiles -eq $afterFiles -and [string]$status.RetirementState -in @('CONSISTENT','INCONSISTENT','LEDGER_MISSING')) 'Read-only retirement status mutated durable state.'
    }
}finally{$env:STREET_ADVISORY_HOME=$originalHome}
$pass=@($results|Where-Object status -eq 'PASS').Count;$fail=@($results|Where-Object status -eq 'FAIL').Count
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) 'Street-v25.1-runtime-hardening.json'}
$report=[pscustomobject]@{schemaVersion=1;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;scope='V25.2_RELIABILITY_KERNEL_HARDENING';sourceFiles=[int]$gate.FileCount;sourceWarnings=[int]$gate.WarningCount;passCount=$pass;warnCount=0;failCount=$fail;skipCount=0;results=$results.ToArray();productionStateMutated=$false}
Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 12 -Durable
try{if(Test-Path -LiteralPath $scratch -PathType Container){Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction Stop}}catch{Write-Warning ('Hardening scratch cleanup failed: '+$_.Exception.Message)}
Write-Host ('SUMMARY: PASS='+$pass+' WARN=0 FAIL='+$fail);Write-Host ('Report: '+$JsonReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
if($fail -gt 0){exit 1};exit 0
