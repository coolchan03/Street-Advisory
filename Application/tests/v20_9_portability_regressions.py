from pathlib import Path
import sys,re
root=Path(__file__).resolve().parents[1]
def t(p):
    p=root/p
    return p.read_text('utf-8') if p.exists() else ''
C=[]
def ck(name, value):
    ok=bool(value); C.append(ok); print(('PASS' if ok else 'FAIL')+': '+name)
release=t('lib/ReleaseProfile.ps1')
portable=t('lib/PortableRuntime.ps1')
export=t('tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1')
start=t('tools/START-STREET-PORTABLE.ps1')
verify=t('tools/VERIFY-STREET-PORTABLE.ps1')
dash=t('Street-Advisory-Dashboard.ps1')
selftest=t('RUN-STREET-SELF-TEST.ps1')
readme=t('README.md')
focused=t('RUN-STREET-v21.0-CHANGES-RETEST.ps1')
focused_bat=t('RUN-STREET-v21.0-CHANGES-RETEST.bat')

ck('portable runtime library exists', bool(portable))
for fn in ['New-StreetPortableIntegrityInventory','Test-StreetPortableIntegrityInventory','Test-StreetPortableOllamaModelStore','Resolve-StreetPortableRuntimeCommand']:
    ck('portable helper '+fn, ('function '+fn) in portable)
ck('integrity inventory uses SHA256 and relative containment', 'SHA256' in portable and 'Test-StreetPathWithinRoot' in portable and 'relativePath' in portable)
ck('ollama model closure checks manifest digests against blobs', 'manifests' in portable.lower() and 'blobs' in portable.lower() and 'sha256-' in portable)
ck('portable runtime resolution prefers declared portable runtime', 'Source=\'portable\'' in portable and 'Source=\'host\'' in portable)
ck('OpenClaw runtime wrapper priority tolerates cmd plus ps1 siblings', "@('openclaw.exe','openclaw.cmd','openclaw.bat','openclaw.ps1','openclaw')" in portable and 'bestPriority' in portable)
ck('host runtime fallback is executable or external script only', 'CommandType Application,ExternalScript' in portable)
ck('export supports optional portable Ollama runtime directory', 'PortableOllamaRuntime' in export and "Join-Path $runtimeRoot 'Ollama'" in export)
ck('export supports optional portable OpenClaw runtime directory', 'PortableOpenClawRuntime' in export and "Join-Path $runtimeRoot 'OpenClaw'" in export)
ck('export honors custom OPENCLAW_CONFIG_PATH outside state root', 'OPENCLAW_CONFIG_PATH' in export and 'sourceOpenClawConfig' in export and "Join-Path $oc 'openclaw.json'" in export)
ck('export writes cumulative schema-4-or-newer portable manifest', ('schemaVersion=4' in export or 'schemaVersion=5' in export) and 'syncBaseline' in export)
ck('export writes host profile and integrity inventory', 'HostProfile.json' in export and 'portable-integrity.json' in export and 'New-StreetPortableIntegrityInventory' in export)
ck('export copies shipped portable start/verify scripts', 'START-STREET-PORTABLE.ps1' in export and 'VERIFY-STREET-PORTABLE.ps1' in export)
ck('export excludes active transient state', all(x in export for x in ['unattended.lock.json','STOP-UNATTENDED.txt','dashboard','runtime','tmp','temp']))
ck('filtered state copy rejects reparse-point directories', 'Portable export refuses reparse-point source item' in export)
ck('export refuses destination overlap with every copied source tree', 'Test-PortablePathOverlap' in export and all(x in export for x in ['$PackRoot','$streetHome','$openclawSource','$ollamaSource','$PortableOllamaRuntime','$PortableOpenClawRuntime']) and 'Portable export destination overlaps source tree' in export)
ck('portable start verifies integrity before runtime selection', '& $verifyScript' in start and start.find('& $verifyScript') < start.find('Resolve-StreetPortableRuntimeCommand'))
ck('portable start resolves both runtimes portable-first', start.count('Resolve-StreetPortableRuntimeCommand') >= 2)
ck('portable start preserves dedicated portable Ollama port', '127.0.0.1:11435' in start and 'Start-StreetHostProcess' in start)
ck('portable start validates required deepseek tag', 'deepseek:latest' in start and '/api/tags' in start)
ck('portable start uses isolated OpenClaw session config', '$sessionConfig=$baseOpenClawConfig' in start and 'OPENCLAW_CONFIG_PATH' in start and 'baseUrl' in start)
ck('portable start runs runtime readiness before dashboard', 'CHECK-STREET-RUNTIME.ps1' in start and 'Street-Advisory-Dashboard.ps1' in start and start.find('CHECK-STREET-RUNTIME.ps1') < start.find('Street-Advisory-Dashboard.ps1'))
ck('portable verifier checks integrity and model store', 'Test-StreetPortableIntegrityInventory' in verify and 'Test-StreetPortableOllamaModelStore' in verify)
ck('dashboard PV can receive optional portable runtime directories', 'Portable Ollama runtime directory' in dash and 'Portable OpenClaw runtime directory' in dash and 'PortableOllamaRuntime' in dash and 'PortableOpenClawRuntime' in dash)
ck('broad self-test names v20.9 full Windows portable runtime contract', 'v20.9 Windows portable runtime contract' in selftest)
ck('v20.9 Stage-2 guarantees remain covered by cumulative v21 focused PS1', bool(focused) and 'CHANGES / ERRORS RETEST' in focused)
ck('cumulative v21 focused BAT exists', bool(focused_bat))
ck('focused retest remains portability/sync-only and synthetic', 'CHANGES / ERRORS RETEST' in focused and 'Synthetic/offline' in focused and 'RUN-STREET-SELF-TEST' not in focused and 'CHECK-STREET-RUNTIME' not in focused)
ck('cumulative exporter still covers custom OpenClaw config outside state root', 'OPENCLAW_CONFIG_PATH' in export and 'sourceOpenClawConfig' in export)
ck('README identifies v20.9 and portable-first runtimes', 'v20.9' in readme and 'portable-first' in readme.lower() and 'Runtime\\Ollama' in readme and 'Runtime\\OpenClaw' in readme)
ck('release is cumulative v25.1', "StreetAdvisoryReleaseVersion = '25.1'" in release)
print(f'SUMMARY: PASS={sum(C)} FAIL={len(C)-sum(C)}')
sys.exit(0 if all(C) else 1)
