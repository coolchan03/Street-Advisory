import pathlib, re, sys
root=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else pathlib.Path(__file__).resolve().parents[1])
checks=[]
def chk(name, cond):
    checks.append((name,bool(cond)))
    print(('PASS' if cond else 'FAIL')+': '+name)
def txt(rel):
    p=root/rel
    return p.read_text(encoding='utf-8',errors='replace') if p.exists() else ''

release=txt('lib/ReleaseProfile.ps1')
learning=txt('lib/LearningLoop.ps1')
regular=txt('RUN-STREET-REGULAR-CYCLE.ps1')
solo=txt('RUN-STREET-SOLO-LOOP.ps1')
webresearch=txt('RUN-STREET-WEB-RESEARCH.ps1')
sync=txt('lib/PortableSync.ps1')
sync_tool=txt('tools/SYNC-STREET-PORTABLE.ps1')
portable=txt('lib/PortableRuntime.ps1')
host=txt('lib/HostAdapter.ps1')
launcher=txt('tools/START-STREET-PORTABLE.ps1')
linux_launcher=txt('tools/START-STREET-PORTABLE.sh')
exporter=txt('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
readme=txt('README.md')
dashboard=txt('Street-Advisory-Dashboard.ps1')
portable_dashboard=txt('Street-Portable-Dashboard.ps1')
openclaw_memory=txt('lib/OpenClawMemory.ps1')
caine_bridge=txt('lib/CaineCommandBridge.ps1')
runtime_telemetry=txt('lib/RuntimeTelemetry.ps1')
unattended=txt('RUN-STREET-UNATTENDED.ps1')
root_linux_launcher=txt('START-STREET-ADVISORY.sh')
selftest=txt('RUN-STREET-SELF-TEST.ps1')
v21_retest=txt('RUN-STREET-v21.0-CHANGES-RETEST.ps1')
v21_bat=txt('RUN-STREET-v21.0-CHANGES-RETEST.bat')
v21_sh=txt('RUN-STREET-v21.0-CHANGES-RETEST.sh')

# Task 1: SOURCE_POOL_EXHAUSTED is a nonfatal scheduling outcome.
chk('release identifies v25.9', re.search(r"Version\s*=\s*'25\.9'", release) is not None)
chk('managed loop has nonfatal source-limited outcome marker', 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' in learning)
chk('managed loop source exhaustion does not throw after fixed topic skip count', 'Fresh-source exhaustion persisted across' not in learning)
chk('managed loop cools down exhausted question', 'Add-StreetSourceLimitedQuestion' in learning and 'SOURCE_POOL_EXHAUSTED:' in learning)
chk('regular loop treats source exhaustion as nonfatal topic rotation', 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' in regular)
chk('solo loop treats source exhaustion as nonfatal topic rotation', 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' in solo)
chk('web child reports source exhaustion as source-limited rather than FAIL', "$script:Overall='SOURCE_LIMITED'" in webresearch and "Stage 'SOURCE LIMITED'" in webresearch and "$script:Overall -eq 'SOURCE_LIMITED'" in webresearch)
chk('three-source evidence minimum remains', re.search(r'WebEvidenceSourceMinimum\s*=\s*3', release) is not None)
chk('strict completed URL block remains', 'report-completed' in txt('lib/WebSourceHistory.ps1') and 'Get-StreetWebSourceBlockMap' in txt('RUN-STREET-WEB-RESEARCH.ps1'))

# Task 1b: curiosity seed bank is a launchpad, not a fixed curriculum.
objective_text=txt('data/objectives/law-firm-pricing-profitability/objective.json')
try:
    import json
    objective=json.loads(objective_text)
    seed_bank=[str(x).strip() for x in objective.get('researchQuestionBank',[])]
except Exception:
    seed_bank=[]
native=txt('lib/NativeStreetResearch.ps1')
chk('default Street curiosity seed bank has at least 150 seeds', len(seed_bank) >= 150)
chk('curiosity seed bank remains bounded to 1500 seeds', len(seed_bank) <= 1500 and re.search(r'questions\.Count -gt 1500', release) is not None)
chk('curiosity seed bank entries are unique questions', len(seed_bank) == len({q.casefold() for q in seed_bank}) and all(q.endswith('?') for q in seed_bank))
chk('curiosity scheduler exposes shared weighted selection mode', 'function Get-StreetLearningQuestionSelectionMode' in native and "return 'seed'" in native and "return 'followup'" in native and "return 'underexplored'" in native)
chk('curiosity scheduler implements 60/30/10 weights', re.search(r'roll\s*-le\s*60', native, re.I) is not None and re.search(r'roll\s*-le\s*90', native, re.I) is not None)
chk('seed selection is randomized and novelty-aware', 'function Select-StreetCuriositySeedQuestion' in native and 'Get-Random' in native and 'Test-StreetResearchQuestionNovelty' in native)
chk('underexplored seed selection uses configured topic areas', 'SelectionMode' in native and 'underexplored' in native.lower() and 'Get-StreetMissionTopicAreas' in native)
chk('follow-up curiosity still derives from accepted knowledge', 'Get-StreetAcceptedKnowledgePlanningSummary' in native and 'Get-StreetCuriosityNextResearchQuestion' in learning)
chk('learning loop never hard-codes first seed', '$questionBank[0]' not in learning)
chk('source-limited recovery advances to a different seed without another curiosity model turn', 'SOURCE_LIMITED_NO_FRESH_EVIDENCE' in learning and '-SkipCuriosity' in learning and 'Select-StreetCuriositySeedQuestion' in learning)
chk('regular loop uses shared curiosity scheduler and randomized seed bootstrap', '$bank[0]' not in regular and 'Get-StreetLearningQuestionSelectionMode' in regular and 'Select-StreetCuriositySeedQuestion' in regular and 'Get-StreetCuriosityNextResearchQuestion' in regular)
chk('regular loop cools source-limited questions and skips curiosity model on exhaustion', 'sourceLimitedResearchQuestions' in regular and 'Add-RegularSourceLimited' in regular and '-SkipCuriosity' in regular)
chk('solo loop uses shared curiosity scheduler and randomized seed bootstrap', '$bank[0]' not in solo and 'Get-StreetLearningQuestionSelectionMode' in solo and 'Select-StreetCuriositySeedQuestion' in solo and 'Get-StreetCuriosityNextResearchQuestion' in solo)
chk('solo source-exhaustion recovery uses randomized seed selector', 'seed-source-recovery' in solo and 'Select-StreetCuriositySeedQuestion' in solo)

# Task 2: sync foundation.
chk('portable sync library exists', bool(sync))
for fn in ['Get-StreetPortableSyncInventory','Read-StreetPortableSyncBaseline','Write-StreetPortableSyncBaseline','Compare-StreetPortableSyncSides','Invoke-StreetPortableBidirectionalSync']:
    chk('portable sync helper '+fn, ('function '+fn) in sync)
chk('sync tool exists', bool(sync_tool))
chk('sync preserves conflicts side by side', 'SyncConflicts' in sync and 'host-version' in sync and 'portable-version' in sync)
chk('sync does not propagate deletions automatically', 'deletions are not propagated' in sync.lower() or 'NoDeletionPropagation' in sync)
chk('sync excludes transient state', 'dashboard' in sync and 'runtime' in sync and re.search(r'\.\(pid\|lock\|sock\)', sync) is not None)
chk('sync uses knowledge transfer import/export path', 'Export-StreetKnowledgeBundle' in sync and 'Import-StreetKnowledgeBundle' in sync)
chk('portable exporter writes sync baseline', 'sync-baseline.json' in exporter and 'Write-StreetPortableSyncBaseline' in exporter)
chk('portable exporter rebases syncable mutable JSON paths', 'Rebase-StreetPortableSyncTreeForDestination' in exporter)
chk('sync tool loads workflow lock guard', 'ControllerLock.ps1' in sync_tool and 'Get-StreetWorkflowLockOwner' in sync_tool)
chk('sync tool verifies immutable portable payload before state merge', 'Test-StreetPortableIntegrityInventory' in sync_tool)
chk('sync rebases rooted state paths when copying between hosts', 'Convert-StreetPortableSyncFileForDestination' in sync and 'Convert-StreetPortableSyncObjectPaths' in sync)
chk('sync baseline records per-side hashes for rebased state', 'hostSha256' in sync and 'portableSha256' in sync and re.search(r'schemaVersion\s*=\s*3', sync) is not None)
chk('sync comparison uses host and portable baseline hashes independently', 'hostBaseHash' in sync and 'portableBaseHash' in sync)
chk('sync copy applies state rebase before atomic commit', 'Convert-StreetPortableSyncFileForDestination' in sync and re.search(r'Copy-StreetPortableSyncFileAtomic[\s\S]{0,2200}Convert-StreetPortableSyncFileForDestination', sync) is not None)
chk('portable integrity inventory excludes mutable synchronized state', 'immutable-runtime-payload' in portable and re.search(r'StreetAdvisoryData\|OpenClawState', portable) is not None)

# Task 3: host adapter + Linux/Pi portable launch.
chk('host adapter exists', bool(host))
for fn in ['Get-StreetHostPlatform','Get-StreetPowerShellExecutable','Invoke-StreetPowerShellFile','Start-StreetHostProcess']:
    chk('host adapter helper '+fn, ('function '+fn) in host)
chk('host adapter resolves pwsh on non-Windows', 'pwsh' in host and 'powershell.exe' in host)
chk('portable runtime accepts Linux ollama command', re.search(r"@\('ollama\.exe','ollama'\)", portable) is not None)
chk('portable runtime accepts Linux openclaw command', "'openclaw'" in portable)
chk('portable PowerShell launcher loads HostAdapter', 'HostAdapter.ps1' in launcher)
chk('portable launcher uses host-adapter PowerShell invocation', ('Start-StreetPowerShellFile' in launcher) or ('Invoke-StreetPowerShellFile' in launcher) or ('Get-StreetPowerShellExecutable' in launcher and 'Get-StreetPowerShellFileArguments' in launcher))
chk('portable Linux shell launcher exists', linux_launcher.startswith('#!/usr/bin/env sh') and 'pwsh' in linux_launcher)
chk('README documents Linux Raspberry Pi Stage 3 portability', 'Raspberry Pi' in readme and 'Stage 3' in readme)
chk('core unattended path loads host adapter', 'lib\\HostAdapter.ps1' in unattended or 'lib/HostAdapter.ps1' in unattended)
chk('learning loop no longer hard-codes powershell executable', "-Executable 'powershell.exe'" not in learning and 'Get-StreetPowerShellExecutable' in learning)
chk('regular loop no longer invokes powershell.exe directly', '& powershell.exe' not in regular and ('Invoke-StreetPowerShellFile' in regular or 'Get-StreetPowerShellExecutable' in regular))
chk('solo loop no longer invokes powershell.exe directly', '& powershell.exe' not in solo and ('Invoke-StreetPowerShellFile' in solo or 'Get-StreetPowerShellExecutable' in solo))
chk('dashboard child PowerShell path uses host adapter', "Start-Process -FilePath 'powershell.exe'" not in dashboard and '& powershell.exe' not in dashboard and 'Invoke-StreetPowerShellFile' in dashboard)
chk('Caine bridge child PowerShell path uses host adapter', '& powershell.exe' not in caine_bridge and 'Invoke-StreetPowerShellFile' in caine_bridge)
chk('OpenClaw fallback child PowerShell uses host adapter', 'Start-Process powershell.exe' not in openclaw_memory and 'Start-StreetPowerShellFile' in openclaw_memory)
chk('runtime telemetry child PowerShell uses host adapter', "-FilePath 'powershell.exe'" not in runtime_telemetry and 'Start-StreetPowerShellFile' in runtime_telemetry)
chk('package Linux dashboard launcher exists', root_linux_launcher.startswith('#!/usr/bin/env sh') and 'pwsh' in root_linux_launcher and 'Street-Advisory-Dashboard.ps1' in root_linux_launcher)
chk('portable dashboard exposes governed portable sync action', ('[U2] Sync portable <-> host' in portable_dashboard or '[U2] Sync governed knowledge' in portable_dashboard) and "'U2'" in portable_dashboard and 'SYNC-STREET-PORTABLE.ps1' in portable_dashboard)
chk('v21 changes/errors retest PowerShell exists', 'STREET ADVISORY v21.0 CHANGES / ERRORS RETEST' in v21_retest and 'SOURCE_POOL_EXHAUSTED' in v21_retest and 'curiosity' in v21_retest.lower() and 'Invoke-StreetPortableBidirectionalSync' in v21_retest)
chk('v21 changes retest has Windows launcher', 'RUN-STREET-v21.0-CHANGES-RETEST.ps1' in v21_bat)
chk('v21 changes retest has Linux launcher', v21_sh.startswith('#!/usr/bin/env sh') and 'pwsh' in v21_sh and 'RUN-STREET-v21.0-CHANGES-RETEST.ps1' in v21_sh)
chk('obsolete v20.9 focused retest removed', not (root/'RUN-STREET-v20.9-PORTABILITY-RETEST.ps1').exists() and not (root/'RUN-STREET-v20.9-PORTABILITY-RETEST.bat').exists())
chk('broad self-test pins v21 cumulative changes surface', 'RUN-STREET-v21.0-CHANGES-RETEST.bat' in selftest and 'v21 cumulative changes' in selftest)
chk('broad self-test validates curiosity launchpad contract', 'researchQuestionBank' in selftest and 'Get-StreetLearningQuestionSelectionMode' in selftest and 'curiosity seed' in selftest.lower())

# Final Stage-3 hardening: PowerShell 5.1 collection safety and self-sync refusal.
chk('portable sync avoids Generic.List direct array-binding hazard', 'Entries=@($rows)' not in sync and 'return @($rows)' not in sync and 'return @($list)' not in sync)
chk('host adapter avoids Generic.List direct array-binding hazard', 'return @($args)' not in host)
chk('curiosity selector avoids Generic.List direct array-binding hazard', '$pool=@($eligible)' not in native)
chk('sync core explicitly rejects overlapping host and portable roots', 'Test-StreetPortableSyncRootOverlap' in sync and 'Portable sync roots overlap' in sync)
chk('portable-root sync tool restores original host roots from baseline when omitted', 'hostStreetRoot' in sync_tool and 'hostOpenClawRoot' in sync_tool and 'sync-baseline.json' in sync_tool)
chk('portable-root sync tool refuses ambiguous self-sync without baseline roots', 'explicit -HostStreetHome and -HostOpenClawState' in sync_tool)
chk('specialized v21 retest exercises overlap self-sync refusal', 'overlapping host/portable roots are refused' in v21_retest and 'Test-StreetPortableSyncRootOverlap' in sync)
chk('specialized v21 retest uses changes naming instead of stale Stage3 helper label', 'Test-Stage3' not in v21_retest and 'Street-v21-Stage3-' not in v21_retest)
chk('specialized v21 retest uses cross-platform component path separators', "'lib\\ReleaseProfile.ps1'" not in v21_retest and "'lib/ReleaseProfile.ps1'" in v21_retest)
chk('portable integrity helpers avoid Generic.List direct array-binding hazards', 'files=@($rows)' not in portable and 'Errors=@($errors)' not in portable)
chk('host adapter exposes cross-platform path opener', 'function Open-StreetHostPath' in host and 'xdg-open' in host and "'open'" in host)
chk('dashboard no longer hard-codes explorer or notepad', 'explorer.exe' not in dashboard and 'notepad.exe' not in dashboard and 'Open-StreetHostPath' in dashboard)
chk('new host adapter does not assign PowerShell automatic args variable', re.search(r'\$args\s*=', host, re.I) is None)
chk('Raspberry Pi model probe uses explicit UTF8 decoding', 'ReadAllText($path,[System.Text.Encoding]::UTF8)' in host)

# Late v21 cleanup: retire routine legacy backlog work in favor of current knowledge maintenance.
reviewcal=txt('lib/ReviewCalibration.ps1')
maintenance=txt('RUN-STREET-KNOWLEDGE-MAINTENANCE.ps1')
caine_skill=txt('agent-skills/caine/street-advisory-proactive/SKILL.md')
runtime_check=txt('CHECK-STREET-RUNTIME.ps1')
openclaw_mutation=txt('lib/OpenClawConfigMutation.ps1')
caine_bridge_text=txt('lib/CaineCommandBridge.ps1')

chk('current knowledge maintenance runner exists', bool(maintenance) and 'CURRENT KNOWLEDGE MAINTENANCE' in maintenance)
chk('current knowledge maintenance reuses time-based Louis/Caine audit stack', 'Invoke-StreetReviewCalibrationIfDue' in maintenance and 'CurrentKnowledgeOnly' in maintenance)
chk('review calibration supports forced current-knowledge Louis and Caine maintenance', 'ForceLouis' in reviewcal and 'ForceCaine' in reviewcal and 'CurrentKnowledgeOnly' in reviewcal)
chk('current knowledge candidate priority favors lifecycle risk states', 'Get-StreetCurrentKnowledgeMaintenancePriority' in reviewcal and 'TIME_SENSITIVE' in reviewcal and 'CAUTION' in reviewcal and 'HYPOTHESIS' in reviewcal)
chk('current knowledge maintenance excludes retired/superseded retrieval entries', 'CurrentKnowledgeOnly' in reviewcal and 'SUPERSEDED' in reviewcal and 'RETIRED' in reviewcal)
chk('current knowledge empty selection returns explicit zero candidate count', 'CandidateCount=0' in reviewcal)
chk('learning dashboard keeps current knowledge maintenance with generic roles', '[3] Current knowledge maintenance' in dashboard and '[LO] Review current knowledge' in dashboard and '[CO] Final current knowledge' in dashboard and "RUN-STREET-KNOWLEDGE-MAINTENANCE.ps1" in dashboard)
chk('dashboard no longer invokes legacy review for routine 3 LO CO actions', not re.search(r"'3'\{[^\n]*RUN-STREET-LEGACY-REVIEW", dashboard) and not re.search(r"'LO'\{[^\n]*RUN-STREET-LEGACY-REVIEW", dashboard) and not re.search(r"'CO'\{[^\n]*RUN-STREET-LEGACY-REVIEW", dashboard))
chk('Caine bridge exposes current knowledge maintenance instead of old batch', 'RUN_KNOWLEDGE_MAINTENANCE' in caine_bridge_text and 'RUN_OLD_BATCH' not in re.search(r'function Get-StreetCaineAllowedCommands[\s\S]{0,300}',caine_bridge_text).group(0) if re.search(r'function Get-StreetCaineAllowedCommands[\s\S]{0,300}',caine_bridge_text) else False)
chk('Caine proactive skill names current knowledge maintenance command', 'RUN_KNOWLEDGE_MAINTENANCE' in caine_skill)
chk('README marks legacy backlog as historical compatibility only', 'historical compatibility' in readme.lower() and 'current knowledge maintenance' in readme.lower())

# OpenClaw latest-line compatibility: prefer modern entries schema, preserve modern active-input caps, never pin exact runtime version.
collection_block=re.search(r'function Get-StreetOpenClawAgentCollection[\s\S]*?function Get-StreetOpenClawConfiguredAgentRecordId',openclaw_mutation)
collection_text=collection_block.group(0) if collection_block else ''
chk('OpenClaw agent collection prefers modern agents.entries when present', collection_text.find("-Name 'entries'") >= 0 and (collection_text.find("-Name 'list'") < 0 or collection_text.find("-Name 'entries'") < collection_text.find("-Name 'list'")))
chk('OpenClaw model catalog preserves modern contextTokens cap when present', "Set-StreetObjectProperty -Object $entry -Name 'contextTokens' -Value $ContextTokens" in openclaw_mutation and "Remove-StreetObjectProperty -Object $entry -Name 'contextTokens'" not in openclaw_mutation)
chk('runtime check reports OpenClaw version but does not hard-pin one release', "@('--version')" in runtime_check and re.search(r'2026\.7\.1|2026\.9\.1', runtime_check) is None)
chk('README documents modern OpenClaw entries compatibility without exact-version lock', 'agents.entries' in readme and 'OpenClaw v2026.9.1' in readme and 'not pinned' in readme.lower())
chk('v21 specialized retest covers current knowledge maintenance and modern OpenClaw schema', 'current knowledge maintenance' in v21_retest.lower() and 'agents.entries' in v21_retest and 'ownership' in v21_retest)

failed=[n for n,ok in checks if not ok]
print(f'FINAL SUMMARY: PASS={len(checks)-len(failed)} FAIL={len(failed)}')
if failed:
    for n in failed: print('FAILED: '+n)
    sys.exit(1)
