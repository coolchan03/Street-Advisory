from pathlib import Path
import json,re,sys
ROOT=Path(__file__).resolve().parents[1]
rows=[]
def ck(n,c,d=''):
    rows.append((n,bool(c),d)); print(f"[{'PASS' if c else 'FAIL'}] {n}"+(f" :: {d}" if d else ''))
release=(ROOT/'lib/ReleaseProfile.ps1').read_text('utf-8')
profile=json.loads((ROOT/'data/model-profile.default.json').read_text('utf-8'))
web=(ROOT/'RUN-STREET-WEB-RESEARCH.ps1').read_text('utf-8')
provider_portfolio=(ROOT/'lib/PortableOpenClawPluginPortfolio.ps1').read_text('utf-8')
legacy=(ROOT/'RUN-STREET-LEGACY-REVIEW.ps1').read_text('utf-8')
runtime=(ROOT/'lib/RuntimeTelemetry.ps1').read_text('utf-8')
selftest=(ROOT/'RUN-STREET-SELF-TEST.ps1').read_text('utf-8')
dash=(ROOT/'Street-Advisory-Dashboard.ps1').read_text('utf-8')
system_tools=(ROOT/'Street-System-Tools.ps1').read_text('utf-8')
ck('current cumulative release identity', "StreetAdvisoryReleaseVersion = '25.9'" in release)
ck('Q5 default source', profile.get('sourceModel')=='deepseek-q5:latest')
for prop,val in [('WebResearchNoFirstChunkSeconds',420),('LegacyLouisNoFirstChunkSeconds',420),('LegacyCaineNoFirstChunkSeconds',420),('WebEvidenceSourceMinimum',3),('WebEvidenceSourceTarget',4),('WebEvidenceSourceMaximum',5)]:
    ck(prop, bool(re.search(rf'{prop}\s*=\s*{val}\b',release)))
ck('mixed GPU accepted; CPU-only warned', 'Get-StreetProcessorGpuPercent' in web and 'Ollama reports CPU-only allocation' in web and 'processor allocation is not 100% GPU' not in web)
ck('R/Z/Q RawUI fallback', 'RawUI' in runtime and "return 'RESTART'" in runtime and "return 'DASHBOARD'" in runtime and "return 'QUIT'" in runtime)
ck('workflow descendant ownership', 'Test-StreetCurrentProcessBelongsToWorkflow' in runtime and 'Test-StreetProcessDescendsFrom' in runtime)
ck('repair mutex nested-safe', 'RepairMutexAlreadyHeld' in runtime and 'ownsRepairMutex' in runtime)
ck('selftest Host automatic-variable detector intact', r'\$host\s*=' in selftest and "$host/$Host" in selftest and "$hostProfileText/$hostProfileText" not in selftest)
ck('stall batch shrink', all(x in legacy for x in ['TOTAL_BUDGET','NO_FIRST_CHUNK','CHUNK_STALL','single-recovery']))
ck('unified backlog/current-maintenance dashboard', ('BACKLOG' in dash or 'MAINT' in dash))
for provider in ['parallel-free','duckduckgo']: ck('provider '+provider, provider in (web+'\n'+provider_portfolio).lower())
for label in ['v20.1 knowledge intelligence contract','v20.2 runtime safety contract','v20.3 portable runtime contract','v20.4 cumulative reliability contract']:
    ck('selftest '+label,label in selftest)
ck('temporary current focused certification removed', not (ROOT/'tests/RUN-STREET-v20.4-CERTIFICATION.bat').exists() and not (ROOT/'tests/RUN-STREET-v20.4-CERTIFICATION.ps1').exists() and not (ROOT/'tests/RUN-STREET-v20.4-KNOWN-ERRORS-RETEST.ps1').exists())
ck('T is broad cache-aware route', "[ST] Full system test" in system_tools and "'ST'{Invoke-ToolScript 'RUN-STREET-SELF-TEST.ps1' @('-NoPause')}" in system_tools)
f=[r for r in rows if not r[1]]
print(f'SUMMARY: PASS={len(rows)-len(f)} FAIL={len(f)}')
sys.exit(1 if f else 0)
