from pathlib import Path
import re, sys
ROOT=Path(__file__).resolve().parents[1]
rows=[]
def ck(name, cond, detail=''):
    ok=bool(cond); rows.append((name,ok,detail)); print(f"[{'PASS' if ok else 'FAIL'}] {name}"+(f" :: {detail}" if detail else ''))

def text(rel): return (ROOT/rel).read_text('utf-8')
selft=text('RUN-STREET-SELF-TEST.ps1')
dash=text('Street-Advisory-Dashboard.ps1')
system_tools=text('Street-System-Tools.ps1')
runtime=text('lib/RuntimeTelemetry.ps1')
history=text('lib/WebSourceHistory.ps1')
web=text('RUN-STREET-WEB-RESEARCH.ps1')
legacy=text('lib/LegacyReview.ps1')
qualify=text('tools/QUALIFY-STREET-MODEL.ps1')
readme=text('README.md')
release_profile=text('lib/ReleaseProfile.ps1')
release_match=re.search(r"\$script:StreetAdvisoryReleaseVersion\s*=\s*'([^']+)'",release_profile)
current_release=release_match.group(1) if release_match else ''

# Old in-tests focused harnesses are gone; the temporary root focused hardening BAT is intentional. T is broad/cache-aware and overnight is final exhaustive certification.
for rel in ['tests/RUN-STREET-v20.4-CERTIFICATION.bat','tests/RUN-STREET-v20.4-CERTIFICATION.ps1','tests/RUN-STREET-v20.4-KNOWN-ERRORS-RETEST.ps1','tests/RUN-STREET-v19.0-R18-FOCUSED-CERTIFICATION.bat','tests/RUN-STREET-v19.0-R18-FOCUSED-CERTIFICATION.ps1']:
    ck('temporary focused file removed: '+rel, not (ROOT/rel).exists())
ck('self-test has no FocusedRepairOnly mode', 'FocusedRepairOnly' not in selft)
ck('dashboard T is broad cache-aware', "[ST] Full system test" in system_tools and "'ST'{Invoke-ToolScript 'RUN-STREET-SELF-TEST.ps1' @('-NoPause')}" in system_tools)
ck('direct self-test does not force fresh live by default', "if(-not $PSBoundParameters.ContainsKey('SkipLiveChecks') -and -not $PSBoundParameters.ContainsKey('ForceLiveChecks')){$ForceLiveChecks=$true}" not in selft)

# Windows failures from the user report.
ck('R/Z/Q uses Console and real $Host.RawUI fallback', '[Console]::KeyAvailable' in runtime and '$Host.UI.RawUI' in runtime and all(x in runtime for x in ["return 'RESTART'","return 'DASHBOARD'","return 'QUIT'"]))
ck('comprehensive test validates evidence URL filter behavior', 'Evidence URL eligibility filter' in selft and 'Test-StreetWebEvidenceUrlEligible' in selft)
ck('self-test does not raw-scan question-mark strings as PS7 operators', "-match '\\?\\?'" not in selft and "-match '\\?\\.'" not in selft)
ck('native redirected model-qualification text reads declare Default encoding', 'ReadAllText($out,[System.Text.Encoding]::Default)' in qualify and 'ReadAllText($err,[System.Text.Encoding]::Default)' in qualify)
ck('v20 identity test is not pinned to obsolete 20.3', "StreetAdvisoryReleaseVersion\\s*=\\s*''20\\.3''" not in selft and 'v20 curiosity + multi-engine search resilience contract' in selft)
ck('multi-engine test matches actual Parallel/DDG portfolio implementation', "Id='parallel-free'" in selft and "Id='duckduckgo'" in selft and "$v20WebSource -notmatch \"'--provider','codex'\"" in selft)
ck('three-gate test matches current backlog rubric wording', 'ROUTINE QUICK REVIEW RUBRIC' in selft)
ck('web efficiency test recognizes three-engine search-plan wording', 'Three-engine discovery:' in selft or "minimum/target/max" in selft)
ck('README identifies current cumulative release without obsolete focused-test directions', bool(current_release) and re.search(r'^# Street Advisory(?: Windows| Core)? v'+re.escape(current_release)+r'\b',readme,re.M) and 'RUN-STREET-v20.4-CERTIFICATION' not in readme and 'focused certification' not in readme.lower())
ck('README separates current focused changes retest, T, and overnight', 'RUN-STREET-v21.0-CHANGES-RETEST.bat' in readme and 'Dashboard `T`' in readme and 'final exhaustive certification' in readme.lower())
ck('comprehensive live-role subtests are not mislabeled as a separate focused certification', 'Five focused base certifications' not in selft and 'This is a focused Street Advisory' not in selft and 'This is a focused learner PDF' not in selft and 'This is a focused independence certification' not in selft and 'This is a focused manager-gate certification' not in selft and 'This is a focused adversarial manager certification' not in selft)
ck('supervisor-race self-test covers both safe repair directions', 'STOP_DESKTOP_SIDE' in selft and 'STOP_STANDALONE_SIDE' in selft)
ck('dashboard coverage expects current 37 choices', all(q in selft for q in ["'X'","'AR'","'MQ'","'RP'","'PV'","'HW'"]) and 'Dashboard interaction coverage matrix' in selft)

# Comprehensive T must own all current contracts and live checks once.
for label in ['v20.1 knowledge intelligence contract','v20.2 runtime safety contract','v20.3 portable runtime contract','v20.4 cumulative reliability contract']:
    ck('comprehensive retains '+label, label in selft)
for label in ['Live OpenClaw web_search smoke','Live DuckDuckGo discovery canary','Live Quick Caine smoke','Runtime/model command execution','CERT Street web analyst job','CERT Street PDF-study job','CERT Louis independent judgment job','CERT Caine good-chain manager job','CERT Caine catches bad Louis review']:
    ck('comprehensive includes '+label, label in selft)

failed=[r for r in rows if not r[1]]
print(f'SUMMARY: PASS={len(rows)-len(failed)} FAIL={len(failed)}')
sys.exit(1 if failed else 0)
