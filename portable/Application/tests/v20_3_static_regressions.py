from pathlib import Path
import sys,re
root=Path(__file__).resolve().parents[1]
def t(p): return (root/p).read_text('utf-8') if (root/p).exists() else ''
C=[]
def ck(n,v): C.append(bool(v)); print(('PASS' if v else 'FAIL')+': '+n)
release=t('lib/ReleaseProfile.ps1'); host=t('lib/HostProfile.ps1'); exp=t('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1'); start=t('tools/START-STREET-PORTABLE.ps1'); portable=t('lib/PortableRuntime.ps1'); lifecycle=t('lib/PortableOllamaLifecycle.ps1'); dash=t('Street-Advisory-Dashboard.ps1')
ck('release retains v20.3 portable layer in current cumulative release', re.search(r"StreetAdvisoryReleaseVersion = '(?:2[1-9]|[3-9][0-9])\.", release) is not None)
ck('host profile module exists', bool(host))
ck('host profile is recommendation-only', 'RecommendedProfile' in host and 'Set-StreetAdvisoryModel' not in host and 'WriteAllText' not in host)
ck('host tiers exist', all(x in host for x in ['DESKTOP-Q5-50K','BALANCED-32K','LOW-RESOURCE-16K']))
ck('portable exporter exists', bool(exp))
for env in ['STREET_ADVISORY_HOME','OPENCLAW_STATE_DIR','OPENCLAW_CONFIG_PATH','OLLAMA_MODELS']:
    ck('portable launcher sets '+env, env in start)
ck('exporter copies application/state/openclaw/models', all(x in exp for x in ['Application','StreetAdvisoryData','OpenClawState','OllamaModels']))
ck('transient state exclusions exist', all(x in exp for x in ['unattended.lock.json','STOP-UNATTENDED.txt','dashboard','runtime','tmp','temp']))
ck('launcher resolves host commands only as fallback', "Source='host'" in portable and 'Get-Command $CommandName' in portable and 'PortableEnabled' in portable)
ck('portable launcher owns Ollama server only for portable model store', "if([bool]$manifest.includedOllamaModels)" in start and 'Start-StreetPortableOwnedOllama' in start and 'Stop-StreetPortableOwnedOllama' in start and 'Start-StreetHostProcess' in lifecycle and "@('serve')" in lifecycle)
ck('portable launcher checks direct Application launcher', "Join-Path $appRoot 'Street-Advisory-Dashboard.ps1'" in start and ('Start-StreetPowerShellFile' in start or 'Invoke-StreetPowerShellFile' in start or ('dashboardPsi' in start and 'dashboardProc.Start()' in start)))
ck('runtime bundling is explicit or governed F4 auto-bundle', 'PortableOllamaRuntime' in exp and 'PortableOpenClawRuntime' in exp and 'Copy-StreetPortableRuntimeDirectory' in exp and (('Get-Command ollama' not in exp and 'Get-Command openclaw' not in exp) or ('AutoBundleHostRuntimes' in exp and 'Get-StreetPortableInstalledOllamaRuntimeRoot' in exp and 'New-StreetPortableOpenClawRuntimeStage' in exp)))
ck('dashboard exposes host recommendation', "-Label 'HOST'" in dash)
print(f'SUMMARY: PASS={sum(C)} FAIL={len(C)-sum(C)}')
sys.exit(0 if all(C) else 1)
