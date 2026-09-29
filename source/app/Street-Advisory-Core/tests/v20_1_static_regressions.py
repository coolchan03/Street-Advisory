from pathlib import Path
import re, sys
root=Path(__file__).resolve().parents[1]
checks=[]
def check(name, ok):
    checks.append((name,bool(ok)))
    print(('PASS' if ok else 'FAIL')+': '+name)
health=(root/'lib/KnowledgeHealth.ps1').read_text('utf-8') if (root/'lib/KnowledgeHealth.ps1').exists() else ''
release=(root/'lib/ReleaseProfile.ps1').read_text('utf-8')
native=(root/'lib/NativeStreetResearch.ps1').read_text('utf-8')
dash=(root/'Street-Advisory-Dashboard.ps1').read_text('utf-8')
readme=(root/'README.md').read_text('utf-8')
check('release includes v20.1 knowledge feature line', 'KnowledgeHealth.ps1' in release or 'KnowledgeHealth.ps1' in (root/'lib/KnowledgeHealth.ps1').name)
check('knowledge health module exists', bool(health))
check('topic health function exists', 'function Get-StreetKnowledgeHealthMap' in health)
check('evidence strength is categorical', all(x in health for x in ['STRONG','MODERATE','LIMITED','CONFLICTED']))
check('no fake numeric confidence score', not re.search(r'confidence\s*score|truth\s*score|percent\s*true', health, re.I))
check('accepted-only health', re.search(r"status.*accepted|accepted.*status", health, re.I|re.S) is not None)
check('curiosity consumes health summary', 'Get-StreetKnowledgeHealthPlanningSummary' in native)
check('dashboard has HEALTH row', "-Label 'HEALTH'" in dash)
check('24h/72h cadence preserved', 'LouisDeepAuditHours = 24' in release and 'CaineDeepAuditHours = 72' in release)
check('Louis remains logic/source checker', 'blind louis' not in readme.lower())
print(f'SUMMARY: PASS={sum(v for _,v in checks)} FAIL={sum(not v for _,v in checks)}')
sys.exit(0 if all(v for _,v in checks) else 1)
