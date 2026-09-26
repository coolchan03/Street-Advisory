from pathlib import Path
import re, sys

ROOT = Path(__file__).resolve().parents[1]
checks=[]

def check(name, cond):
    checks.append((name, bool(cond)))
    print(("[PASS] " if cond else "[FAIL] ") + name)

release=(ROOT/'lib/ReleaseProfile.ps1').read_text(encoding='utf-8')
role=(ROOT/'lib/RoleRunner.ps1').read_text(encoding='utf-8')
ctx=(ROOT/'lib/AgentContextProfile.ps1').read_text(encoding='utf-8')
mutation=(ROOT/'lib/OpenClawConfigMutation.ps1').read_text(encoding='utf-8')
migration=(ROOT/'lib/LearnerMigration.ps1').read_text(encoding='utf-8')
selftest=(ROOT/'RUN-STREET-SELF-TEST.ps1').read_text(encoding='utf-8')
readme=(ROOT/'README.md').read_text(encoding='utf-8')

# Task 1: neutral semantic role + explicit compatibility boundary.
check('active learner semantic role is learner', "if($id -eq $learner){return 'learner'}" in release)
check('explicit compatibility role helper exists', re.search(r'(?im)^function\s+Get-StreetAdvisoryCompatibilityRoleForAgentId\b', release) is not None)
check('compatibility helper uses learner profile compatibilityRoleKey', 'CompatibilityRoleKey' in release and re.search(r"Get-StreetAdvisoryCompatibilityRoleForAgentId[\s\S]{0,1200}CompatibilityRoleKey", release) is not None)
check('required IDs remain learner profile plus Louis/Caine', "return @([string]$learner.AgentId,'louis','caine')" in release)

# Task 2: runtime policy consumers accept neutral learner role.
check('efficiency profile accepts learner role', "ValidateSet('learner','street','louis','caine')" in release or "ValidateSet('street','learner','louis','caine')" in release)
check('RoleRunner learner budget is profile driven', re.search(r"if\(\$role -eq 'learner'\).*LearnerMaxOutputTokens", role) is not None)
check('RoleRunner direct role gate accepts learner', re.search(r"\$role -notin @\('learner','louis','caine'\)", role) is not None)
check('OpenClaw efficiency policy accepts learner semantic role', mutation.count("@('learner','louis','caine')") >= 2)
check('OpenClaw policy has no literal Street fallback topology', "else{@('street','louis','caine')}" not in mutation)
check('OpenClaw policy has no raw agent-id role fallback', "else{([string]$agentId).ToLowerInvariant()}" not in mutation)
check('managed context sync uses learner semantic role', "Role = 'learner'" in ctx)
check('context helpers accept learner without changing compatibility markers', "ValidateSet('learner','street','louis','caine')" in ctx or "ValidateSet('street','learner','louis','caine')" in ctx)
check('context compatibility mapping preserves street-managed block key', re.search(r"semanticRole|compatibilityRole|roleCompat", ctx, re.I) is not None and 'street' in ctx)

# Task 3: migration builds required topology from learner profiles rather than literal Street identity.
check('migration current topology uses learner helper', re.search(r"Get-StreetAdvisoryRequiredAgentIds\s+-LearnerProfile\s+\$CurrentProfile", migration) is not None)
check('migration candidate topology uses learner helper', re.search(r"Get-StreetAdvisoryRequiredAgentIds\s+-LearnerProfile\s+\$CandidateProfile", migration) is not None or re.search(r"Get-StreetAdvisoryRequiredAgentIds\s+-LearnerProfile\s+\$plan\.Candidate", migration) is not None)
check('migration rollback topology uses learner-profile helper or reconstructed profile', 'Get-StreetAdvisoryRequiredAgentIds' in migration and 'restoredTopology' in migration)
check('legacy state compatibility remains explicit', 'Test-StreetAdvisoryLearnerUsesLegacyState' in release and "compatibilityRoleKey=street" in release)

# Task 4: v20.8 surface and focused test.
check('Stage-1 remains in cumulative v25.1 release', "$script:StreetAdvisoryReleaseVersion = '25.1'" in release)
check('README retains v20.8 Stage-1 history', '## v20.8' in readme and 'Stage 1 learner modularity' in readme)
check('obsolete v20.8 focused PS1 removed', not (ROOT/'RUN-STREET-v20.8-LEARNER-MODULARITY-RETEST.ps1').exists())
check('obsolete v20.8 focused BAT removed', not (ROOT/'RUN-STREET-v20.8-LEARNER-MODULARITY-RETEST.bat').exists())
check('obsolete v20.7 focused retest removed', not (ROOT/'RUN-STREET-v20.7-FAILED-AREAS-RETEST.ps1').exists() and not (ROOT/'RUN-STREET-v20.7-FAILED-AREAS-RETEST.bat').exists())
check('broad self-test names neutral learner boundary', 'v20.8 learner modularity boundary' in selftest)
check('broad certification treats CERT Street as learner semantic role', "$certRole=if($Name -match '^CERT Street '){'learner'}" in selftest)
check('broad efficiency regression exercises learner role', "Get-StreetAdvisoryAgentEfficiencyProfile -Role 'learner'" in selftest)

passed=sum(1 for _,ok in checks if ok)
failed=len(checks)-passed
print(f'SUMMARY: PASS={passed} FAIL={failed}')
sys.exit(1 if failed else 0)
