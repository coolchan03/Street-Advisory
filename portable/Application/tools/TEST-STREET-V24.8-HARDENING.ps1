[CmdletBinding()]
param([string]$JsonReportPath='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
$sourceGate=Join-Path $PackRoot 'lib/SourceValidation.ps1';. $sourceGate
$gate=Assert-StreetPowerShellSourceTree -Root $PackRoot
foreach($name in @('ReleaseProfile','AtomicFiles','HostAdapter','PathCompat','ReliabilityGuard','LogRetention','AcceptedWorkStore','WebSourceHistory','StorageDomains','RuntimeTelemetry')){
    $path=Join-Path $PackRoot ('lib/'+$name+'.ps1');if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('HARDENING_DEPENDENCY_MISSING: '+$path)};. $path
}
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('StreetV248Hardening-'+[Guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $scratch -Force|Out-Null
$originalHome=[string]$env:STREET_ADVISORY_HOME;$env:STREET_ADVISORY_HOME=$scratch
$results=New-Object 'System.Collections.Generic.List[object]'
function Invoke-V248Case([string]$Name,[scriptblock]$Body){try{& $Body|Out-Null;$results.Add([pscustomobject]@{name=$Name;status='PASS';detail=''});Write-Host ('[PASS] '+$Name) -ForegroundColor Green}catch{$results.Add([pscustomobject]@{name=$Name;status='FAIL';detail=[string]$_.Exception.Message});Write-Host ('[FAIL] '+$Name+' :: '+$_.Exception.Message) -ForegroundColor Red}}
function Assert-V248([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
try{
    Invoke-V248Case 'source-parse-gate' {Assert-V248 ([bool]$gate.Success) 'Source parser gate did not pass.'}
    Invoke-V248Case 'bounded-shared-tail' {
        $path=Join-Path $scratch 'large.log';$chunk=('x'*4095)+"`n";$writer=[IO.StreamWriter]::new($path,$false,(New-Object Text.UTF8Encoding($false)));try{for($i=0;$i -lt 1400;$i++){$writer.Write($chunk)}}finally{$writer.Dispose()}
        $tail=Read-StreetUtf8SharedTail -Path $path -MaximumBytes 65536 -MaximumCharacters 30000
        Assert-V248 ($tail.Length -le 30000) 'Tail reader exceeded character bound.'
    }
    Invoke-V248Case 'hot-state-bounds-and-immutable-store' {
        $learning=Join-Path $scratch 'learning';New-Item -ItemType Directory -Path $learning -Force|Out-Null;$paths=[pscustomobject]@{LearningRoot=$learning;AcceptedWork=(Join-Path $learning 'accepted-work')};$state=[pscustomobject]@{webReports=@()};$limit=[int](Get-StreetAdvisoryReleaseProfile).HotWebReportLimit
        for($i=1;$i -le ($limit+40);$i++){$entry=[pscustomobject]@{workId=('w'+$i);commitId=('c'+$i);capsuleId=('k'+$i);completedAt=[datetime]::UtcNow.ToString('o')};[void](Write-StreetAcceptedWorkRecord -Paths $paths -Entry $entry);$state.webReports=@($state.webReports)+@($entry);[void](Limit-StreetHotWebReports -State $state -Limit $limit)}
        Assert-V248 (@($state.webReports).Count -eq $limit) 'Hot state did not stop at configured limit.';Assert-V248 ($null -ne (Get-StreetAcceptedWorkRecord -Paths $paths -WorkId 'w1')) 'Old accepted-work metadata was not preserved externally.'
    }
    Invoke-V248Case 'retirement-index-idempotency-and-strict-reuse' {
        $history=Join-Path $scratch 'retirement/web-source-history.json';New-Item -ItemType Directory -Path (Split-Path -Parent $history) -Force|Out-Null;$url='https://example.invalid/certification'
        $a=Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.invalid' -RunId 'r1' -Outcome 'report-completed' -ResearchQuestion 'q';$b=Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.invalid' -RunId 'r1' -Outcome 'report-completed' -ResearchQuestion 'q'
        Assert-V248 ([string]$a.recordHash -ceq [string]$b.recordHash) 'Same retirement replay was not idempotent.';$rejected=$false;try{[void](Append-StreetWebRetirementLedgerRecord -HistoryPath $history -CanonicalUrl $url -SourceUrl $url -HostName 'example.invalid' -RunId 'r2' -Outcome 'report-completed' -ResearchQuestion 'q')}catch{$rejected=$true};Assert-V248 $rejected 'Cross-run reuse was not rejected by index.'
    }
    Invoke-V248Case 'adaptive-edge-memory-thresholds' {$t=Get-StreetAdaptiveMemoryThresholds -TotalMemoryBytes 2GB;Assert-V248 ($t.CriticalBytes -lt $t.LowBytes -and $t.LowBytes -lt 2GB) 'Adaptive thresholds are invalid for a 2 GiB Pi-class host.'}
    Invoke-V248Case 'detached-process-handle-lifecycle' {
        $child=Start-StreetDetachedPowerShellFile -ScriptPath (Join-Path $PackRoot 'tools/TEST-STREET-DETACHED-CHILD.ps1') -Arguments @('-Seconds','5') -Hidden
        Start-Sleep -Milliseconds 300;$identity=Get-StreetProcessIdentity -ProcessId ([int]$child.Pid) -ExpectedStartUtc ([string]$child.ProcessStartUtc);Assert-V248 ([bool]$identity.MatchesExpected) 'Detached child identity did not survive Process-object disposal.';Stop-StreetOwnedProcessTree -ProcessId ([int]$child.Pid) -ProcessStartUtc ([string]$child.ProcessStartUtc)
    }
    Invoke-V248Case 'structured-telemetry-output' {$snap=Get-StreetTelemetrySnapshot -StateBase $scratch -OllamaTimeoutSeconds 1;$written=Write-StreetTelemetrySnapshot -StateBase $scratch -Snapshot $snap;Assert-V248 ((Test-Path -LiteralPath $written.JsonPath -PathType Leaf) -and (Test-Path -LiteralPath $written.MetricsPath -PathType Leaf)) 'Telemetry JSON/Prometheus outputs missing.'}
    Invoke-V248Case 'diagnostic-retention-bound' {$dir=Join-Path $scratch 'diagnostics';New-Item -ItemType Directory -Path $dir -Force|Out-Null;for($i=0;$i -lt 80;$i++){$p=Join-Path $dir ('Street-Advisory-Diagnostics-20260908-'+$i.ToString('000000')+'.json');[IO.File]::WriteAllText($p,'{}',[Text.Encoding]::UTF8)};[void](Invoke-StreetDiagnosticRetention -Directory $dir -KeepFiles 20 -MaximumAgeDays 9999);Assert-V248 (@(Get-ChildItem -LiteralPath $dir -File).Count -le 20) 'Diagnostic history was not bounded.'}
}finally{$env:STREET_ADVISORY_HOME=$originalHome}
$pass=@($results|Where-Object status -eq 'PASS').Count;$fail=@($results|Where-Object status -eq 'FAIL').Count
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) 'Street-v24.8-runtime-hardening.json'}
$report=[pscustomobject]@{schemaVersion=1;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;scope='V24.8_RUNTIME_HARDENING';sourceFiles=[int]$gate.FileCount;sourceWarnings=[int]$gate.WarningCount;passCount=$pass;warnCount=0;failCount=$fail;skipCount=0;results=$results.ToArray();productionStateMutated=$false}
Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 12 -Durable
try{if(Test-Path -LiteralPath $scratch -PathType Container){Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction Stop}}catch{Write-Warning ('Hardening scratch cleanup failed: '+$_.Exception.Message)}
Write-Host ('SUMMARY: PASS='+$pass+' WARN=0 FAIL='+$fail);Write-Host ('Report: '+$JsonReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
if($fail -gt 0){exit 1};exit 0
