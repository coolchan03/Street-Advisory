from pathlib import Path
import json, re, sys

ROOT = Path(__file__).resolve().parents[1]
failures=[]
passes=[]

def check(name, cond, detail=''):
    (passes if cond else failures).append((name, detail))
    print(f"[{'PASS' if cond else 'FAIL'}] {name}" + (f" :: {detail}" if detail else ''))

release=(ROOT/'lib/ReleaseProfile.ps1').read_text(encoding='utf-8')
native=(ROOT/'lib/NativeStreetResearch.ps1').read_text(encoding='utf-8')
web=(ROOT/'RUN-STREET-WEB-RESEARCH.ps1').read_text(encoding='utf-8')
provider_portfolio=(ROOT/'lib/PortableOpenClawPluginPortfolio.ps1').read_text(encoding='utf-8')
loop=(ROOT/'lib/LearningLoop.ps1').read_text(encoding='utf-8')
solo=(ROOT/'RUN-STREET-SOLO-LOOP.ps1').read_text(encoding='utf-8')
selftest=(ROOT/'RUN-STREET-SELF-TEST.ps1').read_text(encoding='utf-8')
role=(ROOT/'lib/RoleRunner.ps1').read_text(encoding='utf-8')
objective=json.loads((ROOT/'data/objectives/law-firm-pricing-profitability/objective.json').read_text(encoding='utf-8'))
model=json.loads((ROOT/'data/model-profile.default.json').read_text(encoding='utf-8'))

check('v20 cumulative release identity', "$script:StreetAdvisoryReleaseVersion = '25.9'" in release)
check('Q5 packaged source metadata', model.get('sourceModel') == 'deepseek-q5:latest')

hard_gpu = re.findall(r"if\s*\([^\n]{0,300}GpuOnly[^\n]{0,300}\)\s*\{\s*throw\s*\('\s*Street synthesis", web, re.I)
check('mixed CPU/GPU is not a hard Street synthesis failure', len(hard_gpu)==0, f'hardGpuConditions={len(hard_gpu)}')
check('mixed CPU/GPU runtime warning exists', bool(re.search(r"processor allocation|mixed CPU|not 100% GPU|GpuOnly.*WARN|WARN.*GpuOnly", web, re.I)))

check('topicAreas schema extension exists', "'topicAreas'" in release or 'TopicAreas' in release)
topics=objective.get('topicAreas') or []
check('law-firm objective has broad topic areas', len(topics)>=8, f'topicAreas={len(topics)}')
check('topic-area validator exists', 'function Test-StreetResearchQuestionTopicArea' in native)
check('unsupported-premise validator exists', 'function Test-StreetResearchQuestionUnsupportedPremise' in native)
check('accepted knowledge planning summary exists', 'function Get-StreetAcceptedKnowledgePlanningSummary' in native)
check('curiosity next-question helper exists', 'function Get-StreetCuriosityNextResearchQuestion' in native)
check('curiosity calls existing learner turn', 'Invoke-StreetAdvisoryAgentTurn' in native and 'curiosity' in native.lower())
check('curiosity uses dedicated quick session label', "curiosity-question-quick" in native and "curiosity-question-routing" not in native)
check('curiosity quick turn receives 512-token controller budget', bool(re.search(r"curiosity-question-quick[^\n]*512|curiosity-question-quick.*?Min\(\$maxTokens,512\)", role, re.I|re.S)))

check('question-derived search helper exists', 'function Get-StreetQuestionDerivedSearchQuery' in native)
portfolio_match=re.search(r'function Get-StreetWebSearchPortfolio\s*\{(?P<body>.*?)(?=\nfunction )', native, re.S)
portfolio=portfolio_match.group('body') if portfolio_match else ''
check('question-derived query leads portfolio', bool(re.search(r'Get-StreetQuestionDerivedSearchQuery.*Add-StreetSearchPortfolioQuery\s+-List\s+\$final', portfolio, re.S)))

check('Parallel Free explicit provider exists', "id='parallel-free'" in provider_portfolio.replace(' ', '').lower() and "slug='parallel'" in provider_portfolio.replace(' ', '').lower())
check('DuckDuckGo explicit provider exists', "id='duckduckgo'" in provider_portfolio.replace(' ', '').lower() and "slug='ddg'" in provider_portfolio.replace(' ', '').lower())
check('unsupported Codex provider removed', "'--provider','codex'" not in web.replace(' ', ''))
check('three-engine search diversity telemetry exists', 'Search diversity' in web)
check('strict SOURCE_POOL_EXHAUSTED remains', 'SOURCE_POOL_EXHAUSTED:' in web)
check('permanent URL retirement index remains in search path', 'Initialize-StreetWebRetirementIndex' in web and 'Test-StreetWebRetirementIndexed' in web and 'retirementHead' in web)
check('distinct-host guard remains in search path', 'seenSearchHosts.ContainsKey' in web)

check('managed learning uses curiosity helper', 'Get-StreetCuriosityNextResearchQuestion' in loop)
cap_pos=loop.find('Write-StreetAcceptedKnowledgeCapsule')
cur_pos=loop.find('Get-StreetCuriosityNextResearchQuestion', cap_pos if cap_pos>=0 else 0)
check('managed curiosity can run after accepted capsule commit', cap_pos>=0 and cur_pos>cap_pos, f'capsulePos={cap_pos} curiosityPos={cur_pos}')
check('managed source-limited cooldown exists', 'sourcelimited' in loop.lower())
check('SL uses curiosity helper', 'Get-StreetCuriosityNextResearchQuestion' in solo)
check('SL loads RoleRunner for bounded curiosity turn', 'lib\\RoleRunner.ps1' in solo)
check('SL planning references accepted knowledge records', 'knowledge\\records' in solo.lower() or 'KnowledgeRecords' in solo)

check('v20 self-test contract added', 'v20' in selftest.lower() and 'curiosity' in selftest.lower() and 'duckduckgo' in selftest.lower() and 'parallel' in selftest.lower())

print(f"SUMMARY: PASS={len(passes)} FAIL={len(failures)}")
if failures:
    sys.exit(1)
