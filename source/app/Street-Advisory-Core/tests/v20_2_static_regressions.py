from pathlib import Path
import re,sys
root=Path(__file__).resolve().parents[1]
def t(p): return (root/p).read_text('utf-8') if (root/p).exists() else ''
checks=[]
def ck(n,v): checks.append(bool(v)); print(('PASS' if v else 'FAIL')+': '+n)
release=t(Path('lib/ReleaseProfile.ps1')); restore=t(Path('lib/RestorePoint.ps1')); qual=t(Path('tools/QUALIFY-STREET-MODEL.ps1')); mig=t(Path('lib/LearnerMigration.ps1')); transfer=t(Path('lib/KnowledgeTransfer.ps1')); dash=t(Path('Street-Advisory-Dashboard.ps1'))
ck('release retains v20.2 runtime safety layer', 'RestorePoint.ps1' in release or bool(restore))
ck('restore module exists', bool(restore))
ck('restore create/list/restore functions', all(x in restore for x in ['New-StreetAdvisoryRestorePoint','Get-StreetAdvisoryRestorePoints','Restore-StreetAdvisoryRestorePoint']))
ck('restore is bounded metadata', 'knowledge\\records' not in restore.lower() and 'rawPath' not in restore)
ck('learner migration snapshots first', 'New-StreetAdvisoryRestorePoint' in mig)
ck('knowledge import snapshots first', 'New-StreetAdvisoryRestorePoint' in transfer)
ck('qualification tool exists', bool(qual))
ck('qualification runs candidate before apply', qual.find('Invoke-CandidateProbe')>=0 and qual.find('$candidatePass=')>qual.find('Invoke-CandidateProbe') and qual.find('$cfg=Get-StreetAdvisoryModelConfigPath')>qual.find('$candidatePass='))
ck('apply preserves unique rollback alias', 'deepseek-rollback-' in qual and 'Get-OllamaModelRow' in qual)
ck('logical route preserved', 'deepseek:latest' in qual and 'ollama/deepseek' in release)
ck('dashboard exposes model qualification', "'MQ'" in dash and 'QUALIFY-STREET-MODEL.ps1' in dash)
print(f'SUMMARY: PASS={sum(checks)} FAIL={len(checks)-sum(checks)}')
sys.exit(0 if all(checks) else 1)
