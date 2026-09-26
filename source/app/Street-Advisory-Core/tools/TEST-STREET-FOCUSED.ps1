[CmdletBinding()]
param(
    [ValidateSet('Operator','Evolution','Audit','RoutingRepair','ManagerRoutingRepair','SlProcessConsoleRepair','EnduranceRepair','OvernightRepair','FinalCandidateFast','V251OvernightRepair','OvernightAbortRepair','AfterExam','Discovery','Native','Schema','Portability','ModelPreview','PiPreview')][string[]]$Stage=@('FinalCandidateFast'),
    [switch]$FailedOnly,[switch]$Force,[switch]$NoPause,[switch]$RepairInstalledPolicy,[string]$JsonReportPath=''
)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','HostAdapter','ControllerLock','OpenClawConfigMutation','OpenClawMemory','OpenClawCapabilities','OpenClawAgentJson','AgentContextProfile','RuntimeTelemetry','Certification')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
$reportRoot=Join-Path (Get-StreetAdvisoryHome) 'dashboard/focused-tests'
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path $reportRoot 'LATEST.json'}
$previous=$null
if(Test-Path -LiteralPath $JsonReportPath -PathType Leaf){try{$previous=[IO.File]::ReadAllText($JsonReportPath)|ConvertFrom-Json}catch{}}
if($null -ne $previous -and [string]$previous.releaseVersion -ne [string](Get-StreetAdvisoryReleaseProfile).Version){$previous=$null}
# FailedOnly means exactly failed/incomplete stages recorded by this scoped
# runner, not a re-run of every historical v20.7 test. Changed payloads invalidate
# successful evidence only for stages the operator selected.
if($FailedOnly -and $null -ne $previous){
    $failedNames=@($previous.results|Where-Object{[string]$_.status -notin @('PASS','WARN','REUSED')}|ForEach-Object{[string]$_.name})
    if($failedNames.Count -gt 0){$Stage=$failedNames}
    else{Write-Host 'No failed stages in the last focused report. Select -Stage explicitly to test another domain.';exit 0}
}
$rows=New-Object 'System.Collections.Generic.List[object]'
$focusedStarted=Get-Date
$requestedStages=@($Stage|ForEach-Object{[string]$_})
$testMode=if(@($requestedStages|Where-Object{$_ -eq 'V251OvernightRepair'}).Count -gt 0){'LIVE'}elseif(@($requestedStages|Where-Object{$_ -eq 'FinalCandidateFast'}).Count -gt 0){'FAST'}else{'CUSTOM'}
function Assert-StreetExactCertificationResultSet {
    param(
        [Parameter(Mandatory=$true)][string[]]$ExpectedNames,
        [Parameter(Mandatory=$true)]$Report,
        [string]$Label='Certification'
    )
    $expected=@($ExpectedNames|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})
    $actual=@($Report.results|ForEach-Object{([string]$_.name).Trim()}|Where-Object{$_})
    $duplicateExpected=@($expected|Group-Object|Where-Object Count -gt 1|ForEach-Object{$_.Name})
    $duplicateActual=@($actual|Group-Object|Where-Object Count -gt 1|ForEach-Object{$_.Name})
    $missing=@($expected|Where-Object{$_ -notin $actual})
    $unexpected=@($actual|Where-Object{$_ -notin $expected})
    $badStatus=@($Report.results|Where-Object{[string]$_.status -ne 'PASS'}|ForEach-Object{[string]$_.name+':'+[string]$_.status})
    if($duplicateExpected.Count -gt 0 -or $duplicateActual.Count -gt 0 -or $missing.Count -gt 0 -or $unexpected.Count -gt 0 -or $badStatus.Count -gt 0){
        throw ($Label+' result-set mismatch. missing='+($missing -join ',')+'; unexpected='+($unexpected -join ',')+'; duplicateExpected='+($duplicateExpected -join ',')+'; duplicateActual='+($duplicateActual -join ',')+'; nonPass='+($badStatus -join ','))
    }
    if([int]$Report.passCount -ne $expected.Count -or [int]$Report.failCount -ne 0){
        throw ($Label+' summary counts disagree with the exact result identities. expectedPass='+[string]$expected.Count+'; pass='+[string]$Report.passCount+'; fail='+[string]$Report.failCount)
    }
    return $true
}

foreach($name in $Stage){
    $fingerprint=Get-StreetCertificationFingerprint -PackRoot $PackRoot -PayloadOnly:($name -in @('Native','Audit'))
    $saved=if($null -ne $previous){@($previous.results|Where-Object name -eq $name)|Select-Object -First 1}else{$null}
    if($name -eq 'Native' -and -not $Force -and (Test-StreetReusableCertificationResult -Result $saved -Fingerprint $fingerprint)){
        $rows.Add($saved);Write-Host ('[REUSED] '+$name+' - matching prior successful evidence; not executed again.') -ForegroundColor Cyan;continue
    }
    $status='FAIL';$detail='';$started=Get-Date
    try{
        switch($name){
            'Operator' {
                $nativeReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-operator-'+[guid]::NewGuid().ToString('N')+'.json')
                $nativeCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-OPERATOR.ps1') -Arguments @('-NoPause','-JsonReportPath',$nativeReport)
                if(-not(Test-Path -LiteralPath $nativeReport -PathType Leaf)){throw ('Operator native report missing; exit='+$nativeCode)}
                $native=[IO.File]::ReadAllText($nativeReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($nativeCode -ne 0 -or [int]$native.failCount -ne 0 -or [int]$native.passCount -lt 5){throw ('Operator native checks failed; inspect '+$nativeReport)}
                $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-operator-python-'+[guid]::NewGuid().ToString('N')+'.json')
                $operatorPythonFiles=@('test_v22_8_windows_evolution_fix.py','test_v22_9_operator_chat_workload.py','test_v23_0_runtime_hardening.py','test_v24_0_review_routing.py','test_v24_0_runtime_diagnostics.py','test_v24_0_cleanup.py','test_v24_0_structured_finance.py','test_v24_0_advisory_reports.py','test_v24_0_methodology.py','test_v24_0_edge_lite.py','test_v24_0_dashboard_release.py','test_v24_1_audit_hardening.py','test_v24_2_stability.py','test_v24_3_overnight_windows_repair.py','test_v24_4_web_loop_repair.py','test_v24_5_web_stability.py','test_v24_6_reliability_kernel.py','test_v24_7_reliability_hardening.py','test_v24_8_dlr_reliability.py','test_v24_8_web_retirement_consistency.py','test_v24_9_reliability_kernel.py','test_v24_9_overnight_exam_repair.py','test_v25_0_release_promotion.py','test_v25_0_live_status_console_repair.py','test_v25_0_r8_web_live_screen_and_fresh_source_rescue.py','test_v25_1_overnight_reliability_repair.py','test_v25_1_r2_memory_continuity.py','test_v25_1_r3_openclaw_cleanup_recovery.py','test_v25_1_r4_cleanup_escape.py','test_v25_1_r5_startup_parameter_binding.py','test_v25_1_r6_semantic_rejection_continuity.py','test_v25_1_r7_dashboard_report_counts.py')
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',($operatorPythonFiles -join ';'),'-JsonReportPath',$pythonReport)
                if(-not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('Operator Python report missing; exit='+$code)}
                $py=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($code -ne 0 -or [int]$py.failCount -ne 0){throw ('Operator Python regressions failed; inspect '+$pythonReport)}
                [void](Assert-StreetExactCertificationResultSet -ExpectedNames $operatorPythonFiles -Report $py -Label 'Operator Python regressions')
                $chaosReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-reliability-chaos-'+[guid]::NewGuid().ToString('N')+'.json')
                $chaosCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-RELIABILITY-CHAOS.ps1') -Arguments @('-NoPause','-JsonReportPath',$chaosReport)
                if(-not(Test-Path -LiteralPath $chaosReport -PathType Leaf)){throw ('Reliability chaos report missing; exit='+$chaosCode)}
                $chaos=[IO.File]::ReadAllText($chaosReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($chaosCode -ne 0 -or [int]$chaos.failCount -ne 0 -or [int]$chaos.passCount -lt 20){throw ('Reliability chaos checks failed; inspect '+$chaosReport)}
                $detail='Offline operator workload/chat checks passed, including the retained Windows transport regression and v25.0 reliability kernel/chaos guards. No browser, Gateway, web, or model call was made by the Python regressions or isolated chaos cases. Native='+$nativeReport+' | Python='+$pythonReport+' | ReliabilityChaos='+$chaosReport
            }
            'Evolution' {
                $nativePath=Join-Path ([IO.Path]::GetTempPath()) ('Street-evolution-'+[guid]::NewGuid().ToString('N')+'.json')
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-EVOLUTION.ps1') -Arguments @('-NoPause','-JsonReportPath',$nativePath)
                if(-not(Test-Path -LiteralPath $nativePath -PathType Leaf)){throw ('Evolution native results missing; exit='+$code)}
                $result=[IO.File]::ReadAllText($nativePath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($code -ne 0 -or $null -eq $result.PSObject.Properties['failCount'] -or $null -eq $result.PSObject.Properties['passCount'] -or [int]$result.failCount -ne 0 -or [int]$result.passCount -ne 31){
                    throw ('Evolution native checks failed/incomplete: '+(@($result.results|Where-Object status -eq FAIL|ForEach-Object{$_.name+': '+$_.detail}) -join ' | ')+' | '+$nativePath)
                }
                $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-evolution-python-'+[guid]::NewGuid().ToString('N')+'.json')
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv','test_learning_ledger.py;test_work_journal.py;test_synthetic_pricing_exam.py','-JsonReportPath',$pythonReport)
                if(-not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('Evolution Python report missing; exit='+$code)}
                $result=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($code -ne 0 -or $null -eq $result.PSObject.Properties['failCount'] -or [int]$result.failCount -ne 0 -or [int]$result.passCount -ne 3){throw ('Governed-learning Python tests failed; inspect '+$pythonReport)}
                $detail='31 native cases and 3 Python behavior suites passed. No real model, web, Gateway or Pi calls. Native='+$nativePath+' | Python='+$pythonReport
            }
            'Audit' {
                $auditReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-audit-'+[guid]::NewGuid().ToString('N')+'.json')
                $auditCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-AUDIT.ps1') -Arguments @('-NoPause','-JsonReportPath',$auditReport)
                if(-not(Test-Path -LiteralPath $auditReport -PathType Leaf)){throw ('Native audit produced no structured evidence; exit='+$auditCode)}
                $auditResult=[IO.File]::ReadAllText($auditReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($auditCode -ne 0 -or $null -eq $auditResult.PSObject.Properties['failCount'] -or $null -eq $auditResult.PSObject.Properties['passCount'] -or [int]$auditResult.failCount -ne 0 -or [int]$auditResult.passCount -ne 29){
                    $failed=@($auditResult.results|Where-Object status -eq 'FAIL'|ForEach-Object{$_.name+': '+$_.detail}) -join ' | '
                    throw ('Native audit incomplete or failed: '+$failed+' | '+$auditReport)
                }
                $transportReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-audit-python-'+[guid]::NewGuid().ToString('N')+'.json')
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv','test_v22_6_audit.py;v21_stage3_regressions.py','-JsonReportPath',$transportReport)
                if(-not(Test-Path -LiteralPath $transportReport -PathType Leaf)){throw ('Python transport did not write evidence; exit='+$code)}
                $transport=[IO.File]::ReadAllText($transportReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($code -ne 0 -or $null -eq $transport.PSObject.Properties['failCount'] -or $null -eq $transport.PSObject.Properties['passCount'] -or [int]$transport.failCount -ne 0 -or [int]$transport.passCount -ne 2){
                    $failed=@($transport.results|Where-Object status -eq 'FAIL'|ForEach-Object{$_.name+': '+$_.detail}) -join ' | '
                    throw ('Python result transport failed: '+$failed+' | '+$transportReport)
                }
                $detail='29 native audit cases and two Python summary formats passed; no model, web, Gateway or Pi calls. Native='+$auditReport+' | Python='+$transportReport
            }
            'RoutingRepair' {
                $sourceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-source-gate-'+[guid]::NewGuid().ToString('N')+'.json')
                $sourceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause','-JsonReportPath',$sourceReport)
                if($sourceCode -ne 0 -or -not(Test-Path -LiteralPath $sourceReport -PathType Leaf)){throw ('routing-repair source gate failed; exit='+$sourceCode+'; report='+$sourceReport)}
                $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-routing-repair-'+[guid]::NewGuid().ToString('N')+'.json')
                $pythonFiles=@('test_v25_0_routing_visibility_repair.py','test_v24_0_review_routing.py','test_v24_9_overnight_exam_repair.py')
                $pythonCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',($pythonFiles -join ';'),'-JsonReportPath',$pythonReport)
                if($pythonCode -ne 0 -or -not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('routing-repair regressions failed; exit='+$pythonCode+'; report='+$pythonReport)}
                $pythonObj=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                [void](Assert-StreetExactCertificationResultSet -ExpectedNames $pythonFiles -Report $pythonObj -Label 'Routing repair Python regressions')
                $detail='Routing repair retest passed: source gate + production decision/gate visibility and fail-closed routing contracts. It does not make live model calls and does not bypass a genuine Caine systemic FAIL. Source='+$sourceReport+' | Python='+$pythonReport
            }
            'ManagerRoutingRepair' {
                $sourceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-r5-source-gate-'+[guid]::NewGuid().ToString('N')+'.json')
                $sourceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause','-JsonReportPath',$sourceReport)
                if($sourceCode -ne 0 -or -not(Test-Path -LiteralPath $sourceReport -PathType Leaf)){throw ('manager-routing source gate failed; exit='+$sourceCode+'; report='+$sourceReport)}
                $sourceObj=[IO.File]::ReadAllText($sourceReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if([int]$sourceObj.failCount -ne 0){throw ('manager-routing source gate still reports failure: '+$sourceReport)}
                $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-r5-manager-routing-'+[guid]::NewGuid().ToString('N')+'.json')
                $pythonFiles=@('test_v25_0_manager_routing_recovery.py','test_v25_0_routing_visibility_repair.py','test_v24_6_reliability_kernel.py')
                $pythonCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',($pythonFiles -join ';'),'-JsonReportPath',$pythonReport)
                if($pythonCode -ne 0 -or -not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('manager-routing regressions failed; exit='+$pythonCode+'; report='+$pythonReport)}
                $pythonObj=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                [void](Assert-StreetExactCertificationResultSet -ExpectedNames $pythonFiles -Report $pythonObj -Label 'Manager routing repair Python regressions')
                $detail='Manager routing repair retest passed: source gate + 1024-token routing visibility + deterministic/Caine/Louis layered extraction + preserved routing-only retry + nonterminal ambiguity classification. Genuine Caine substantive FAIL remains terminal. No live model, web, Gateway, or soak call was made. Source='+$sourceReport+' | Python='+$pythonReport
            }
            'SlProcessConsoleRepair' {
                $sourceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-r8-source-gate-'+[guid]::NewGuid().ToString('N')+'.json')
                $sourceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause','-JsonReportPath',$sourceReport)
                if($sourceCode -ne 0 -or -not(Test-Path -LiteralPath $sourceReport -PathType Leaf)){throw ('SL/process-console source gate failed; exit='+$sourceCode+'; report='+$sourceReport)}
                $sourceObj=[IO.File]::ReadAllText($sourceReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if([int]$sourceObj.failCount -ne 0){throw ('SL/process-console source gate still reports failure: '+$sourceReport)}
                $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-r8-sl-process-console-'+[guid]::NewGuid().ToString('N')+'.json')
                $pythonFiles=@('test_v25_0_sl_process_console_recovery.py','test_v25_0_live_status_console_repair.py','test_v25_0_r8_web_live_screen_and_fresh_source_rescue.py')
                $pythonCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',($pythonFiles -join ';'),'-JsonReportPath',$pythonReport)
                if($pythonCode -ne 0 -or -not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('SL/process-console regression failed; exit='+$pythonCode+'; report='+$pythonReport)}
                $pythonObj=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                [void](Assert-StreetExactCertificationResultSet -ExpectedNames $pythonFiles -Report $pythonObj -Label 'SL/process-console repair regression')
                $detail='SL/process-console repair retest passed: source gate + identity-safe taskkill fallback + cleanup quarantine/retry + no utility-tree stacking + durable-log-first best-effort console output + interactive inherited-console live-screen restoration plus single-screen OpenClaw utility/web phases and question-specific fresh-source rescue. URL-once retirement and the three-host evidence minimum remain strict. No live web, model, Gateway, or soak call was made. Source='+$sourceReport+' | Python='+$pythonReport
            }
            'EnduranceRepair' {
                $sourceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-source-gate-'+[guid]::NewGuid().ToString('N')+'.json')
                $sourceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause','-JsonReportPath',$sourceReport)
                if($sourceCode -ne 0 -or -not(Test-Path -LiteralPath $sourceReport -PathType Leaf)){throw ('endurance-repair source gate failed; exit='+$sourceCode+'; report='+$sourceReport)}
                $enduranceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-endurance-'+[guid]::NewGuid().ToString('N')+'.json')
                $enduranceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-ENDURANCE.ps1') -Arguments @('-NoPause','-JsonReportPath',$enduranceReport)
                if($enduranceCode -ne 0 -or -not(Test-Path -LiteralPath $enduranceReport -PathType Leaf)){throw ('accelerated endurance failed; exit='+$enduranceCode+'; report='+$enduranceReport)}
                $enduranceObj=[IO.File]::ReadAllText($enduranceReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($null -eq $enduranceObj.PSObject.Properties['failCount'] -or [int]$enduranceObj.failCount -ne 0){throw ('accelerated endurance still reports failure: '+$enduranceReport)}
                $detail='Endurance repair retest passed: source gate + accelerated endurance plateau only. Previously passed static/schema/Python/discovery/chaos/runtime-hardening domains were not rerun. Source='+$sourceReport+' | Endurance='+$enduranceReport
            }
            'OvernightRepair' {
                $artifacts=New-Object 'System.Collections.Generic.List[string]'
                $overnightRepairFailures=New-Object 'System.Collections.Generic.List[string]'

                try{
                    $sourceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-source-gate-'+[guid]::NewGuid().ToString('N')+'.json')
                    $sourceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause','-JsonReportPath',$sourceReport)
                    if($sourceCode -ne 0 -or -not(Test-Path -LiteralPath $sourceReport -PathType Leaf)){throw ('source gate failed; exit='+$sourceCode+'; report='+$sourceReport)}
                    $artifacts.Add($sourceReport)
                }catch{$overnightRepairFailures.Add('source-gate :: '+$_.Exception.Message)}

                try{
                    $staticReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-static-'+[guid]::NewGuid().ToString('N')+'.txt')
                    $staticJson=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-static-'+[guid]::NewGuid().ToString('N')+'.json')
                    $staticCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1') -Arguments @('-NoPause','-SkipLiveChecks','-ReportPath',$staticReport,'-JsonReportPath',$staticJson)
                    if(-not(Test-Path -LiteralPath $staticJson -PathType Leaf)){throw ('static preflight report missing; exit='+$staticCode+'; report='+$staticJson)}
                    $staticObj=[IO.File]::ReadAllText($staticJson,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if($staticCode -ne 0 -or [int]$staticObj.failCount -ne 0){
                        $failedStatic=@($staticObj.results|Where-Object status -eq 'FAIL'|ForEach-Object{[string]$_.name+': '+[string]$_.detail}) -join ' | '
                        throw ('static preflight failed; exit='+$staticCode+'; failures='+$failedStatic+'; report='+$staticJson)
                    }
                    $artifacts.Add($staticJson)
                }catch{$overnightRepairFailures.Add('static-preflight :: '+$_.Exception.Message)}

                try{
                    $schemaReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-schema-'+[guid]::NewGuid().ToString('N')+'.json')
                    $schemaCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-FOCUSED.ps1') -Arguments @('-Stage','Schema','-NoPause','-Force','-JsonReportPath',$schemaReport)
                    if($schemaCode -ne 0 -or -not(Test-Path -LiteralPath $schemaReport -PathType Leaf)){throw ('installed-schema policy failed; exit='+$schemaCode+'; report='+$schemaReport)}
                    $schemaObj=[IO.File]::ReadAllText($schemaReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$schemaObj.failCount -ne 0){throw ('installed-schema policy still reports failure: '+$schemaReport)}
                    $artifacts.Add($schemaReport)
                }catch{$overnightRepairFailures.Add('schema-provider :: '+$_.Exception.Message)}

                try{
                    $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-overnight-python-'+[guid]::NewGuid().ToString('N')+'.json')
                    $pythonFiles=@('v20_4_comprehensive_regressions.py','test_v24_9_overnight_exam_repair.py','test_v25_0_release_promotion.py','test_v25_0_focused_static_repair.py')
                    $pythonCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',($pythonFiles -join ';'),'-JsonReportPath',$pythonReport)
                    if($pythonCode -ne 0 -or -not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('Python regressions failed; exit='+$pythonCode+'; report='+$pythonReport)}
                    $pythonObj=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    [void](Assert-StreetExactCertificationResultSet -ExpectedNames $pythonFiles -Report $pythonObj -Label 'Overnight repair Python regressions')
                    $artifacts.Add($pythonReport)
                }catch{$overnightRepairFailures.Add('python-runtime :: '+$_.Exception.Message)}

                try{
                    $discoveryReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-discovery-'+[guid]::NewGuid().ToString('N')+'.json')
                    $discoveryCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-DISCOVERY.ps1') -Arguments @('-NoPause','-JsonReportPath',$discoveryReport)
                    if($discoveryCode -ne 0 -or -not(Test-Path -LiteralPath $discoveryReport -PathType Leaf)){throw ('discovery/curriculum failed; exit='+$discoveryCode+'; report='+$discoveryReport)}
                    $discoveryObj=[IO.File]::ReadAllText($discoveryReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$discoveryObj.failCount -ne 0){throw ('discovery/curriculum still reports failure: '+$discoveryReport)}
                    $artifacts.Add($discoveryReport)
                }catch{$overnightRepairFailures.Add('discovery-curriculum :: '+$_.Exception.Message)}

                try{
                    $chaosReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-chaos-'+[guid]::NewGuid().ToString('N')+'.json')
                    $chaosCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-RELIABILITY-CHAOS.ps1') -Arguments @('-NoPause','-JsonReportPath',$chaosReport)
                    if($chaosCode -ne 0 -or -not(Test-Path -LiteralPath $chaosReport -PathType Leaf)){throw ('reliability chaos failed; exit='+$chaosCode+'; report='+$chaosReport)}
                    $chaosObj=[IO.File]::ReadAllText($chaosReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$chaosObj.failCount -ne 0){throw ('reliability chaos still reports failure: '+$chaosReport)}
                    $artifacts.Add($chaosReport)
                }catch{$overnightRepairFailures.Add('reliability-chaos :: '+$_.Exception.Message)}

                try{
                    $enduranceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-endurance-'+[guid]::NewGuid().ToString('N')+'.json')
                    $enduranceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-ENDURANCE.ps1') -Arguments @('-NoPause','-JsonReportPath',$enduranceReport)
                    if($enduranceCode -ne 0 -or -not(Test-Path -LiteralPath $enduranceReport -PathType Leaf)){throw ('accelerated endurance failed; exit='+$enduranceCode+'; report='+$enduranceReport)}
                    $enduranceObj=[IO.File]::ReadAllText($enduranceReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$enduranceObj.failCount -ne 0){throw ('accelerated endurance still reports failure: '+$enduranceReport)}
                    $artifacts.Add($enduranceReport)
                }catch{$overnightRepairFailures.Add('accelerated-endurance :: '+$_.Exception.Message)}

                try{
                    $hardeningReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-hardening-'+[guid]::NewGuid().ToString('N')+'.json')
                    $hardeningCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-V25.0-HARDENING.ps1') -Arguments @('-NoPause','-JsonReportPath',$hardeningReport)
                    if($hardeningCode -ne 0 -or -not(Test-Path -LiteralPath $hardeningReport -PathType Leaf)){throw ('v25.0 runtime hardening failed; exit='+$hardeningCode+'; report='+$hardeningReport)}
                    $hardeningObj=[IO.File]::ReadAllText($hardeningReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$hardeningObj.failCount -ne 0){throw ('v25.0 runtime hardening still reports failure: '+$hardeningReport)}
                    $artifacts.Add($hardeningReport)
                }catch{$overnightRepairFailures.Add('runtime-hardening :: '+$_.Exception.Message)}

                if($overnightRepairFailures.Count -gt 0){throw ('OVERNIGHT_REPAIR failed domain(s): '+($overnightRepairFailures.ToArray() -join ' || '))}
                $detail='Overnight failed-domain retest passed: source/static, installed schema, failed Python regression set, discovery URL-once guard, reliability chaos, accelerated endurance, and v25.0 runtime hardening. No live WebOnly, live chat, long-context, or full overnight soak was run. Artifacts='+($artifacts.ToArray() -join ' | ')
            }
            'FinalCandidateFast' {
                # Final candidate default gate: intentionally non-live and bounded.
                # It exercises operator-shell regressions plus native reliability/hardening
                # without launching model turns, live chat, Managed Web, long-context, or a full self-test.
                $artifacts=New-Object 'System.Collections.Generic.List[string]'
                $failures=New-Object 'System.Collections.Generic.List[string]'
                try{
                    $sourceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-final-source-'+[guid]::NewGuid().ToString('N')+'.json')
                    $sourceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause','-JsonReportPath',$sourceReport)
                    if($sourceCode -ne 0 -or -not(Test-Path -LiteralPath $sourceReport -PathType Leaf)){throw ('source gate failed; exit='+$sourceCode+'; report='+$sourceReport)}
                    $sourceObj=[IO.File]::ReadAllText($sourceReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$sourceObj.failCount -ne 0){throw ('source gate reports failure: '+$sourceReport)}
                    $artifacts.Add($sourceReport)
                }catch{$failures.Add('source-gate :: '+$_.Exception.Message)}
                try{
                    $operatorReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-final-operator-'+[guid]::NewGuid().ToString('N')+'.json')
                    $operatorCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-OPERATOR.ps1') -Arguments @('-NoPause','-JsonReportPath',$operatorReport)
                    if($operatorCode -ne 0 -or -not(Test-Path -LiteralPath $operatorReport -PathType Leaf)){throw ('operator shell checks failed; exit='+$operatorCode+'; report='+$operatorReport)}
                    $operatorObj=[IO.File]::ReadAllText($operatorReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$operatorObj.failCount -ne 0 -or [int]$operatorObj.passCount -lt 5){throw ('operator shell checks report failure: '+$operatorReport)}
                    $artifacts.Add($operatorReport)
                }catch{$failures.Add('operator-shell :: '+$_.Exception.Message)}
                try{
                    $evolutionReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-final-evolution-'+[guid]::NewGuid().ToString('N')+'.json')
                    $evolutionCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-EVOLUTION.ps1') -Arguments @('-NoPause','-JsonReportPath',$evolutionReport)
                    if($evolutionCode -ne 0 -or -not(Test-Path -LiteralPath $evolutionReport -PathType Leaf)){throw ('evolution/resume checks failed; exit='+$evolutionCode+'; report='+$evolutionReport)}
                    $evolutionObj=[IO.File]::ReadAllText($evolutionReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$evolutionObj.failCount -ne 0 -or [int]$evolutionObj.passCount -ne 31){throw ('evolution/resume checks incomplete: '+$evolutionReport)}
                    $artifacts.Add($evolutionReport)
                }catch{$failures.Add('evolution-resume :: '+$_.Exception.Message)}
                try{
                    $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-final-python-'+[guid]::NewGuid().ToString('N')+'.json')
                    $pythonFiles=@('test_v22_8_windows_evolution_fix.py','test_v22_9_operator_chat_workload.py','test_v23_0_runtime_hardening.py','test_v24_0_review_routing.py','test_v24_0_runtime_diagnostics.py','test_v24_0_cleanup.py','test_v24_0_structured_finance.py','test_v24_0_advisory_reports.py','test_v24_0_methodology.py','test_v24_0_edge_lite.py','test_v24_0_dashboard_release.py','test_v24_1_audit_hardening.py','test_v24_2_stability.py','test_v24_3_overnight_windows_repair.py','test_v24_4_web_loop_repair.py','test_v24_5_web_stability.py','test_v24_6_reliability_kernel.py','test_v24_7_reliability_hardening.py','test_v24_8_dlr_reliability.py','test_v24_8_web_retirement_consistency.py','test_v24_9_reliability_kernel.py','test_v24_9_overnight_exam_repair.py','test_v25_0_release_promotion.py','test_v25_0_live_status_console_repair.py','test_v25_0_r8_web_live_screen_and_fresh_source_rescue.py','test_v25_1_overnight_reliability_repair.py','test_v25_1_r2_memory_continuity.py','test_v25_1_r3_openclaw_cleanup_recovery.py','test_v25_1_r4_cleanup_escape.py','test_v25_1_r5_startup_parameter_binding.py','test_v25_1_r6_semantic_rejection_continuity.py','test_v25_1_r7_dashboard_report_counts.py','test_v25_1_final_candidate_operator_shell.py','test_v25_1_final_candidate_f2_reporting.py','test_v25_1_final_candidate_f3_focused_native_repair.py','test_v25_1_final_candidate_f4_portable.py')
                    $pythonCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',($pythonFiles -join ';'),'-JsonReportPath',$pythonReport)
                    if($pythonCode -ne 0 -or -not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('final-candidate Python gate failed; exit='+$pythonCode+'; report='+$pythonReport)}
                    $pythonObj=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    [void](Assert-StreetExactCertificationResultSet -ExpectedNames $pythonFiles -Report $pythonObj -Label 'Final candidate Python regressions')
                    $artifacts.Add($pythonReport)
                }catch{$failures.Add('final-candidate-python :: '+$_.Exception.Message)}
                try{
                    $chaosReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-final-chaos-'+[guid]::NewGuid().ToString('N')+'.json')
                    $chaosCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-RELIABILITY-CHAOS.ps1') -Arguments @('-NoPause','-JsonReportPath',$chaosReport)
                    if($chaosCode -ne 0 -or -not(Test-Path -LiteralPath $chaosReport -PathType Leaf)){throw ('reliability chaos failed; exit='+$chaosCode+'; report='+$chaosReport)}
                    $chaosObj=[IO.File]::ReadAllText($chaosReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$chaosObj.failCount -ne 0){throw ('reliability chaos reports failure: '+$chaosReport)}
                    $artifacts.Add($chaosReport)
                }catch{$failures.Add('reliability-chaos :: '+$_.Exception.Message)}
                try{
                    $hardeningReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-final-hardening-'+[guid]::NewGuid().ToString('N')+'.json')
                    $hardeningCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-V25.2-HARDENING.ps1') -Arguments @('-NoPause','-JsonReportPath',$hardeningReport)
                    if($hardeningCode -ne 0 -or -not(Test-Path -LiteralPath $hardeningReport -PathType Leaf)){throw ('v25.1 runtime hardening failed; exit='+$hardeningCode+'; report='+$hardeningReport)}
                    $hardeningObj=[IO.File]::ReadAllText($hardeningReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$hardeningObj.failCount -ne 0){throw ('v25.1 runtime hardening reports failure: '+$hardeningReport)}
                    $artifacts.Add($hardeningReport)
                }catch{$failures.Add('v25.1-runtime-hardening :: '+$_.Exception.Message)}
                if($failures.Count -gt 0){throw ('FINAL_CANDIDATE_FAST failed domain(s): '+($failures.ToArray() -join ' || '))}
                $detail='Final candidate fast gate passed: source parse/integrity, offline operator shell, native evolution/resume, broad non-live Python regressions, retained R2-R7 repairs, final operator-shell contract, F4 static portability contract, reliability chaos, and v25.1 runtime hardening. No live model/chat/WebOnly/long-context/full-self-test work was run. Target operator duration is a few minutes, with 10 minutes treated as abnormally slow. Artifacts='+($artifacts.ToArray() -join ' | ')
            }
            'V251OvernightRepair' {
                # v25.1 focused gate: every failure family observed in the R8 overnight
                # exam is exercised here before another long soak is attempted.
                $artifacts=New-Object 'System.Collections.Generic.List[string]'
                $failures=New-Object 'System.Collections.Generic.List[string]'

                try{
                    $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v251-repair-python-'+[guid]::NewGuid().ToString('N')+'.json')
                    $pythonFiles=@('test_v25_1_overnight_reliability_repair.py','test_v25_1_r2_memory_continuity.py','test_v25_1_r3_openclaw_cleanup_recovery.py','test_v25_1_r4_cleanup_escape.py','test_v25_1_r5_startup_parameter_binding.py','test_v25_1_r6_semantic_rejection_continuity.py','test_v25_1_r7_dashboard_report_counts.py')
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',($pythonFiles -join ';'),'-JsonReportPath',$pythonReport)
                    if($code -ne 0 -or -not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('v25.1 regression gate failed; exit='+$code+'; report='+$pythonReport)}
                    $py=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    [void](Assert-StreetExactCertificationResultSet -ExpectedNames $pythonFiles -Report $py -Label 'v25.1 overnight reliability regression')
                    $artifacts.Add($pythonReport)
                }catch{$failures.Add('v25.1-python-regression :: '+$_.Exception.Message)}

                try{
                    $chaosReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v251-chaos-'+[guid]::NewGuid().ToString('N')+'.json')
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-RELIABILITY-CHAOS.ps1') -Arguments @('-NoPause','-JsonReportPath',$chaosReport)
                    if($code -ne 0 -or -not(Test-Path -LiteralPath $chaosReport -PathType Leaf)){throw ('reliability chaos failed; exit='+$code+'; report='+$chaosReport)}
                    $obj=[IO.File]::ReadAllText($chaosReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$obj.failCount -ne 0){throw ('reliability chaos reports '+[string]$obj.failCount+' failure(s): '+$chaosReport)}
                    $artifacts.Add($chaosReport)
                }catch{$failures.Add('manager-routing/reliability-chaos :: '+$_.Exception.Message)}

                try{
                    $hardeningReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v252-runtime-hardening-'+[guid]::NewGuid().ToString('N')+'.json')
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-V25.2-HARDENING.ps1') -Arguments @('-NoPause','-JsonReportPath',$hardeningReport)
                    if($code -ne 0 -or -not(Test-Path -LiteralPath $hardeningReport -PathType Leaf)){throw ('v25.1 runtime-hardening failed; exit='+$code+'; report='+$hardeningReport)}
                    $obj=[IO.File]::ReadAllText($hardeningReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$obj.failCount -ne 0){throw ('v25.1 runtime-hardening reports '+[string]$obj.failCount+' failure(s): '+$hardeningReport)}
                    $artifacts.Add($hardeningReport)
                }catch{$failures.Add('v25.1-runtime-hardening :: '+$_.Exception.Message)}

                try{
                    $staticTxt=Join-Path ([IO.Path]::GetTempPath()) ('Street-v251-static-'+[guid]::NewGuid().ToString('N')+'.txt')
                    $staticJson=Join-Path ([IO.Path]::GetTempPath()) ('Street-v251-static-'+[guid]::NewGuid().ToString('N')+'.json')
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1') -Arguments @('-NoPause','-SkipLiveChecks','-ReportPath',$staticTxt,'-JsonReportPath',$staticJson)
                    if($code -ne 0 -or -not(Test-Path -LiteralPath $staticJson -PathType Leaf)){throw ('static self-test failed; exit='+$code+'; report='+$staticJson)}
                    $obj=[IO.File]::ReadAllText($staticJson,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$obj.failCount -ne 0){throw ('static self-test still reports failure(s): '+(@($obj.results|Where-Object status -eq 'FAIL'|ForEach-Object{[string]$_.name}) -join ', ')+' | '+$staticJson)}
                    $artifacts.Add($staticJson)
                }catch{$failures.Add('static-caine-contracts :: '+$_.Exception.Message)}

                try{
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'CHECK-STREET-RUNTIME.ps1') -Arguments @('-NoPause')
                    if($code -ne 0){throw ('pre-live runtime/model check exited '+[string]$code)}
                }catch{$failures.Add('pre-live-runtime/topology :: '+$_.Exception.Message)}

                try{
                    $liveTxt=Join-Path ([IO.Path]::GetTempPath()) ('Street-v251-live-'+[guid]::NewGuid().ToString('N')+'.txt')
                    $liveJson=Join-Path ([IO.Path]::GetTempPath()) ('Street-v251-live-'+[guid]::NewGuid().ToString('N')+'.json')
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1') -Arguments @('-NoPause','-ForceLiveChecks','-ReportPath',$liveTxt,'-JsonReportPath',$liveJson)
                    if(-not(Test-Path -LiteralPath $liveJson -PathType Leaf)){throw ('full live self-test produced no structured result; exit='+$code+'; report='+$liveJson)}
                    $obj=[IO.File]::ReadAllText($liveJson,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if($code -ne 0 -or [int]$obj.failCount -ne 0){throw ('live role/Quick Caine/teardown test still has hard failure(s): '+(@($obj.results|Where-Object status -eq 'FAIL'|ForEach-Object{[string]$_.name+': '+[string]$_.detail}) -join ' | ')+' | '+$liveJson)}
                    $artifacts.Add($liveJson)
                }catch{$failures.Add('live-self-test/slot-quality-safety :: '+$_.Exception.Message)}

                try{
                    $chatJson=Join-Path ([IO.Path]::GetTempPath()) ('Street-v251-chat-'+[guid]::NewGuid().ToString('N')+'.json')
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1') -Arguments @('-NoPause','-JsonReportPath',$chatJson)
                    if(-not(Test-Path -LiteralPath $chatJson -PathType Leaf)){throw ('OpenClaw live-chat retest produced no structured report; exit='+$code+'; report='+$chatJson)}
                    $obj=[IO.File]::ReadAllText($chatJson,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    $childFailures=@($obj.results|Where-Object status -eq 'FAIL'|ForEach-Object{[string]$_.name+': '+[string]$_.detail}) -join ' | '
                    if([string]::IsNullOrWhiteSpace($childFailures)){$childFailures='none recorded'}
                    if($code -ne 0 -or [int]$obj.failCount -ne 0){throw ('OpenClaw live-chat retest failed; exit='+$code+'; child failures='+$childFailures+'; report='+$chatJson)}
                    $artifacts.Add($chatJson)
                }catch{$failures.Add('openclaw-live-chat :: '+$_.Exception.Message)}

                try{
                    $managedHome=Join-Path ([IO.Path]::GetTempPath()) ('Street-v251-managed-web-'+[guid]::NewGuid().ToString('N'))
                    $managedJson=Join-Path $managedHome 'managed-web-certification.json'
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-MANAGED-WEB.ps1') -Arguments @('-NoPause','-CertificationHome',$managedHome,'-JsonReportPath',$managedJson)
                    if(-not(Test-Path -LiteralPath $managedJson -PathType Leaf)){throw ('Managed WebOnly produced no structured evidence; exit='+$code+'; report='+$managedJson)}
                    $obj=[IO.File]::ReadAllText($managedJson,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if($code -ne 0 -or [int]$obj.failCount -ne 0){throw ('Managed WebOnly/artifact durability still reports hard failure(s): '+(@($obj.results|Where-Object status -eq 'FAIL'|ForEach-Object{[string]$_.name+': '+[string]$_.detail}) -join ' | ')+' | '+$managedJson)}
                    $artifacts.Add($managedJson)
                }catch{$failures.Add('managed-webonly/artifact-durability :: '+$_.Exception.Message)}

                try{
                    $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'CHECK-STREET-RUNTIME.ps1') -Arguments @('-NoPause')
                    if($code -ne 0){throw ('post-live runtime/model check exited '+[string]$code+'. A focused repair run is not clean until slot/process teardown is proven after the live checks.')}
                }catch{$failures.Add('post-live-runtime/teardown :: '+$_.Exception.Message)}

                if($failures.Count -gt 0){throw ('V25.1_FAILED_DOMAIN_GATE failed domain(s): '+($failures.ToArray() -join ' || '))}
                $detail='v25.1 failed-domain gate passed: Manager routing/chaos, Caine static contracts, runtime topology, live Street/PDF/Louis/Caine safety semantics, Quick Caine slot teardown, OpenClaw dashboard chat, exact Managed WebOnly/artifact durability, and post-live runtime isolation. This is the required focused gate before another overnight soak. Artifacts='+($artifacts.ToArray() -join ' | ')
            }
            'OvernightAbortRepair' {
                $artifacts=New-Object 'System.Collections.Generic.List[string]'
                $failures=New-Object 'System.Collections.Generic.List[string]'
                try{
                    $sourceReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-r4-source-'+[guid]::NewGuid().ToString('N')+'.json')
                    $sourceCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-SOURCE-GATE.ps1') -Arguments @('-NoPause','-JsonReportPath',$sourceReport)
                    if($sourceCode -ne 0 -or -not(Test-Path -LiteralPath $sourceReport -PathType Leaf)){throw ('source gate failed; exit='+$sourceCode+'; report='+$sourceReport)}
                    $sourceObj=[IO.File]::ReadAllText($sourceReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$sourceObj.failCount -ne 0){throw ('source gate still reports failure: '+$sourceReport)}
                    $artifacts.Add($sourceReport)
                }catch{$failures.Add('source-gate :: '+$_.Exception.Message)}
                try{
                    $staticText=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-r4-static-'+[guid]::NewGuid().ToString('N')+'.txt')
                    $staticJson=[IO.Path]::ChangeExtension($staticText,'.json')
                    $staticCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-SELF-TEST.ps1') -Arguments @('-NoPause','-SkipLiveChecks','-ReportPath',$staticText,'-JsonReportPath',$staticJson)
                    if($staticCode -ne 0 -or -not(Test-Path -LiteralPath $staticJson -PathType Leaf)){throw ('static preflight failed; exit='+$staticCode+'; report='+$staticJson)}
                    $staticObj=[IO.File]::ReadAllText($staticJson,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$staticObj.failCount -ne 0){throw ('static preflight still reports failure: '+$staticJson)}
                    $artifacts.Add($staticJson)
                }catch{$failures.Add('static-preflight :: '+$_.Exception.Message)}
                try{
                    $evolutionReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-r4-evolution-'+[guid]::NewGuid().ToString('N')+'.json')
                    $evolutionCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-EVOLUTION.ps1') -Arguments @('-NoPause','-JsonReportPath',$evolutionReport)
                    if($evolutionCode -ne 0 -or -not(Test-Path -LiteralPath $evolutionReport -PathType Leaf)){throw ('evolution retest failed; exit='+$evolutionCode+'; report='+$evolutionReport)}
                    $evolutionObj=[IO.File]::ReadAllText($evolutionReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    if([int]$evolutionObj.failCount -ne 0 -or [int]$evolutionObj.passCount -ne 31){throw ('evolution retest still reports failure/incomplete results: '+$evolutionReport)}
                    $artifacts.Add($evolutionReport)
                }catch{$failures.Add('evolution-resume :: '+$_.Exception.Message)}
                try{
                    $pythonReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-v250-r4-python-'+[guid]::NewGuid().ToString('N')+'.json')
                    $pythonFiles=@('test_v25_0_overnight_abort_repair.py')
                    $pythonCode=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-PYTHON.ps1') -Arguments @('-NoPause','-FileNamesCsv',($pythonFiles -join ';'),'-JsonReportPath',$pythonReport)
                    if($pythonCode -ne 0 -or -not(Test-Path -LiteralPath $pythonReport -PathType Leaf)){throw ('overnight abort regression failed; exit='+$pythonCode+'; report='+$pythonReport)}
                    $pythonObj=[IO.File]::ReadAllText($pythonReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                    [void](Assert-StreetExactCertificationResultSet -ExpectedNames $pythonFiles -Report $pythonObj -Label 'Overnight abort repair regression')
                    $artifacts.Add($pythonReport)
                }catch{$failures.Add('console-persistence :: '+$_.Exception.Message)}
                if($failures.Count -gt 0){throw ('OVERNIGHT_ABORT_REPAIR failed domain(s): '+($failures.ToArray() -join ' || '))}
                $detail='Overnight abort repair retest passed: source gate, static/sandbox preflight, evolution transport fixture, and console/persistence resilience contracts. No live model calls or 8-hour soak were run. Artifacts='+($artifacts.ToArray() -join ' | ')
            }
            'AfterExam' {
                $childReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-after-exam-'+[guid]::NewGuid().ToString('N')+'.json')
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-POST-EXAM.ps1') -Arguments @('-NoPause','-JsonReportPath',$childReport)
                if(-not(Test-Path -LiteralPath $childReport -PathType Leaf)){throw ('Post-exam runner produced no report; exit='+$code+'. See child output above.')}
                $child=[IO.File]::ReadAllText($childReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($code -ne 0 -or $null -eq $child.PSObject.Properties['passCount'] -or $null -eq $child.PSObject.Properties['failCount'] -or [int]$child.failCount -gt 0 -or [int]$child.passCount -lt 18){
                    $failed=@($child.results|Where-Object status -eq 'FAIL'|ForEach-Object{$_.name+': '+$_.detail}) -join ' | '
                    throw ('Post-exam checks failed; exit='+$code+'; '+$failed+' | '+$childReport)
                }
                $detail=([string]$child.passCount+' offline post-exam checks passed. No actual exam, Notepad UI, web learning or model inference was run. '+$childReport)
            }
            'Discovery' {
                $childReport=Join-Path ([IO.Path]::GetTempPath()) ('Street-discovery-'+[guid]::NewGuid().ToString('N')+'.json')
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-DISCOVERY.ps1') -Arguments @('-NoPause','-JsonReportPath',$childReport)
                if(-not(Test-Path -LiteralPath $childReport -PathType Leaf)){throw ('Discovery runner produced no report; exit='+$code+'. See child output above.')}
                $child=[IO.File]::ReadAllText($childReport,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
                if($code -ne 0 -or $null -eq $child.PSObject.Properties['passCount'] -or $null -eq $child.PSObject.Properties['failCount'] -or [int]$child.failCount -gt 0 -or [int]$child.passCount -lt 10){
                    $failed=@($child.results|Where-Object status -eq 'FAIL'|ForEach-Object{$_.name+': '+$_.detail}) -join ' | '
                    throw ('Discovery checks failed; exit='+$code+'; '+$failed+' | '+$childReport)
                }
                $detail=([string]$child.passCount+' offline discovery/curriculum checks passed. No live source-quality or overnight certification claimed. '+$childReport)
            }
            'Native' {
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'TEST-STREET-HARDENING.ps1') -Arguments @('-NoPause')
                if($code -ne 0){throw ('Targeted native regressions exited '+$code)}
                $detail='Targeted native behavior checks passed.'
            }
            'Schema' {
                # Certification is deliberately read-only. The old implementation
                # called the full context-sync/mutation path, which can restart or
                # wait on OpenClaw and allowed a read-only policy check to consume
                # the entire outer overnight ceiling.
                $owner=Get-StreetWorkflowLockOwner;if($null -ne $owner){throw 'Close active Street work before testing runtime policy.'}
                $release=Get-StreetAdvisoryReleaseProfile
                $model=Get-StreetAdvisoryActiveModelProfile
                $timeout=[Math]::Max(30,[Math]::Min(300,[int]$release.OpenClawConfigValidationTimeoutSeconds))
                $schemaTimeout=[Math]::Min(45,$timeout)
                $configPath=Get-StreetOpenClawConfigFilePath
                if($RepairInstalledPolicy){
                    $repair=Sync-StreetAdvisoryLocalModelEfficiencyPolicy -PackRoot $PackRoot -DeferGatewayReload
                    if(-not[bool]$repair.Applied){throw ('Installed runtime policy repair failed: '+[string]$repair.Detail)}
                }
                $config=Read-StreetOpenClawConfigObject -Path $configPath
                $agentIds=@(Get-StreetAdvisoryRequiredAgentIds)
                $capabilities=Get-StreetOpenClawRuntimeCapabilities -TimeoutSeconds $schemaTimeout
                $route=Test-StreetConfigModelRoute -Config $config -ExpectedProviderModel ([string]$model.ProviderModel) -AgentIds $agentIds -ExpectedContextTokens ([int]$model.ContextTokens) -ExpectedThinkingDefault ([string]$model.ThinkingDefault) -ExpectedLocalModelLean ([bool]$release.LocalModelLeanPreferred)
                if(-not [bool]$route.Success){throw ('Installed model route policy mismatch: '+(@($route.Errors)-join '; '))}
                $efficiency=Test-StreetConfigAgentEfficiencyPolicy -Config $config -AgentIds $agentIds
                if(-not [bool]$efficiency.Success){throw ('Installed agent efficiency policy mismatch: '+(@($efficiency.Errors)-join '; '))}
                $timeouts=Test-StreetConfigRuntimeTimeoutPolicy -Config $config -ProviderTimeoutSeconds ([int]$release.OpenClawProviderTimeoutSeconds) -AgentTimeoutSeconds ([int]$release.OpenClawDefaultAgentTimeoutSeconds) -StuckSessionWarnMs ([int]$release.OpenClawStuckSessionWarnMs) -StuckSessionAbortMs ([int]$release.OpenClawStuckSessionAbortMs) -SupportsStuckSessionThresholds ([bool]$capabilities.SupportsStuckSessionThresholds)
                if(-not [bool]$timeouts.Success){throw ('Installed timeout policy mismatch: '+(@($timeouts.Errors)-join '; '))}
                $detail='Installed-schema/runtime policy is structurally verified. Any requested deterministic repair was committed without starting/restarting Gateway; later live/runtime-readiness stages own runtime activation. '+[string]$capabilities.Detail
            }
            'Portability' {
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'RUN-STREET-UPGRADE-REHEARSAL.ps1') -Arguments @('-NonInteractive','-SkipBaselineChecks','-SkipLiveChecks')
                if($code -ne 0){throw ('Isolated portability/learner/sync rehearsal exited '+$code)}
                $detail='Scoped offline clone rehearsal passed; no physical USB, second PC, or live Pi certified.'
            }
            'ModelPreview' {
                # This stage is intentionally offline. Live Ollama identity/context/model
                # availability is certified by the later live/runtime-readiness stages.
                # Requiring /api/tags here made a clean stopped runtime look like a model
                # metadata defect after portable certification had correctly shut Ollama down.
                $model=Get-StreetAdvisoryModelProfile
                if([string]::IsNullOrWhiteSpace([string]$model.SourceModel)){throw 'Model profile sourceModel is empty.'}
                if([string]::IsNullOrWhiteSpace([string]$model.RuntimeModel)){throw 'Model profile runtimeModel is empty.'}
                if([string]$model.ProviderModel -cne 'ollama/deepseek'){throw ('Unexpected provider model route: '+[string]$model.ProviderModel)}
                if([int]$model.ContextTokens -lt 1024){throw ('Invalid model profile context: '+[string]$model.ContextTokens)}
                $detail=('Offline model metadata/profile verification passed; source='+[string]$model.SourceModel+'; runtime='+[string]$model.RuntimeModel+'; context='+[string]$model.ContextTokens+'. Digest/capability proof is deferred to live runtime and long-context stages.')
            }
            'PiPreview' {
                $code=Invoke-StreetPowerShellFile -ScriptPath (Join-Path $PSScriptRoot 'SYNC-STREET-KNOWLEDGE.ps1') -Arguments @('-NonInteractive')
                if($code -eq 3){$status='SKIP';$detail='NOT_CONFIGURED: use KS to configure the active learner peer.'}
                elseif($code -ne 0){throw ('Peer read-only preview exited '+$code)}
                else{$detail='Read-only transport preview. No remote writes or recall certification.'}
            }
        }
        if($status -ne 'SKIP'){$status='PASS'}
    }catch{$status='FAIL';$detail=$_.Exception.Message}
    $rows.Add([pscustomobject]@{name=$name;status=$status;detail=$detail;startedAt=$started.ToString('o');endedAt=(Get-Date).ToString('o');fingerprint=(Get-StreetCertificationFingerprint -PackRoot $PackRoot -PayloadOnly:($name -in @('Native','Audit')))})
    Write-Host ('['+$status+'] '+$name+' :: '+$detail) -ForegroundColor $(if($status -eq 'FAIL'){'Red'}elseif($status -eq 'SKIP'){'Yellow'}else{'Green'})
}
$pass=@($rows|Where-Object status -eq 'PASS').Count;$fail=@($rows|Where-Object status -eq 'FAIL').Count;$skip=@($rows|Where-Object status -eq 'SKIP').Count
$focusedCompleted=Get-Date
$durationSeconds=[Math]::Round(($focusedCompleted-$focusedStarted).TotalSeconds,3)
$report=[pscustomobject]@{schemaVersion=2;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;scope='FOCUSED_ONLY';testMode=$testMode;requestedStages=@($requestedStages);startedAt=$focusedStarted.ToString('o');completedAt=$focusedCompleted.ToString('o');durationSeconds=$durationSeconds;passCount=$pass;warnCount=0;failCount=$fail;skipCount=$skip;results=@($rows|ForEach-Object{$_});fullCertification=$false}
Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 12
$txt=[IO.Path]::ChangeExtension($JsonReportPath,'.txt')
$primaryFailure=@($rows|Where-Object status -eq 'FAIL'|Select-Object -First 1)
$nextAction=if($fail -eq 0){'No repair action is required for this focused mode.'}elseif($testMode -eq 'LIVE'){'Do not rerun the overnight exam. Fix the PRIMARY FAILURE first, then rerun only the LIVE focused test.'}else{'Fix the PRIMARY FAILURE first, then rerun only the FAST focused test.'}
$lines=New-Object 'System.Collections.Generic.List[string]'
$lines.Add('===========================================================================')
$lines.Add('                 STREET ADVISORY FOCUSED TEST REPORT')
$lines.Add('===========================================================================')
$lines.Add('Mode: '+$testMode+$(if($testMode -eq 'FAST'){' (non-live; no model/chat/web certification)'}elseif($testMode -eq 'LIVE'){' (expensive; model/chat/managed-web certification)'}else{''}))
$lines.Add('Stage: '+($requestedStages -join ', '))
$lines.Add('Started: '+$focusedStarted.ToString('yyyy-MM-dd HH:mm:ss zzz'))
$lines.Add('Completed: '+$focusedCompleted.ToString('yyyy-MM-dd HH:mm:ss zzz'))
$lines.Add('Duration: '+[string]$durationSeconds+' seconds')
$lines.Add('Result: PASS='+[string]$pass+' WARN=0 FAIL='+[string]$fail+' SKIP='+[string]$skip)
$lines.Add('')
foreach($row in $rows){$lines.Add('['+[string]$row.status+'] '+[string]$row.name);$lines.Add('  '+[string]$row.detail);$lines.Add('')}
$lines.Add('PRIMARY FAILURE')
if($primaryFailure.Count -gt 0){$lines.Add('Stage: '+[string]$primaryFailure[0].name);$lines.Add('Detail: '+[string]$primaryFailure[0].detail)}else{$lines.Add('None.')}
$lines.Add('')
$lines.Add('NEXT ACTION')
$lines.Add($nextAction)
$lines.Add('')
$lines.Add('Structured JSON: '+$JsonReportPath)
Write-StreetUtf8NoBom -Path $txt -Text ($lines.ToArray() -join [Environment]::NewLine)
# A stable TEMP link makes the BAT's terminal report viewer independent of data-home settings.
Write-StreetUtf8NoBom -Path (Join-Path ([IO.Path]::GetTempPath()) 'Street-focused-report-path.txt') -Text $txt
Write-Host ('SUMMARY: PASS='+$pass+' WARN=0 FAIL='+$fail+' SKIP='+$skip)
Write-Host ('Mode: '+$testMode+' | Duration: '+[string]$durationSeconds+'s')
Write-Host ('Report: '+$txt)
if(-not $NoPause){[void](Read-Host 'Press Enter')}
if($fail -gt 0){exit 1};if($skip -gt 0){exit 3};exit 0
