from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8-sig")


def test_explicit_multi_agent_policy_assigns_ambient_owner_to_learner():
    text = read("lib/OpenClawConfigMutation.ps1")
    assert "agents.defaults.systemAgent" in text
    assert "Set-StreetObjectProperty -Object $systemAgent -Name 'agentId' -Value $ambientOwnerId" in text
    assert "Get-StreetAdvisoryRoleForAgentId -AgentId $candidateId" in text
    assert "agents.defaults.systemAgent.agentId mismatch" in text


def test_portable_overnight_stop_request_interrupts_soak_wait():
    text = read("RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1")
    assert "function Test-ExamOperatorStopRequested" in text
    assert "function Wait-ExamSoakSeconds" in text
    assert "Get-StreetGlobalStopRequestSince" in text
    assert "Wait-ExamSoakSeconds ([int]($sleepMinutes*60))" in text
    soak = text[text.index("# Phase 4 - soak until the end time"):]
    assert "Start-Sleep -Seconds ([int]($sleepMinutes*60))" not in soak
    assert "$script:State.status=if($operatorStop){'STOPPED'}else{'COMPLETE'}" in text
    assert "$lines.Add('Run status : '+[string]$script:State.status)" in text


def test_portable_overnight_deduplicates_disk_critical_learning_failures():
    text = read("RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1")
    assert "ReliabilityDiskCriticalBytes" in text
    assert "learning skipped because the production disk-critical guard would block it" in text
    assert "return @{Status='SKIP'" in text


def test_portable_overnight_gateway_agent_probe_is_transport_not_role_certification():
    text = read("RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1")
    assert "named Gateway route returned non-empty assistant content" in text
    assert "exact marker not required" in text
    assert "separate compact role certification owns semantic-role" in text


def test_portable_overnight_web_search_reports_owner_misconfiguration_precisely():
    text = read("RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1")
    assert "no explicit owner|Multiple agents are configured" in text
    assert "web search agent ownership is not configured correctly" in text
    assert "internet or provider outage - not a Street fault" not in text


def test_optional_backup_model_tiers_do_not_warn_when_primary_t1_is_complete():
    text = read("RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1")
    assert "optional backup tiers" in text
    assert "none installed (optional; run Maintenance\\GET-STREET-MODEL-TIERS.bat to add them)" in text
    block = text[text.index("function Invoke-ExamModelStoreCheck"):text.index("function Invoke-ExamOllamaCheck")]
    assert "$status=if($installed.Count -gt 0){'PASS'}else{'WARN'}" not in block
    assert "return @{Status='PASS'" in block


def test_overnight_web_search_uses_production_searxng_first():
    text = read("RUN-STREET-PORTABLE-OVERNIGHT-EXAM.ps1")
    block = text[text.index("function Invoke-ExamWebSearch"):text.index("function Invoke-ExamWebFetch")]
    assert "Invoke-StreetSearXNGSearchCapture" in block
    assert "Get-StreetPortableWebProviderPortfolio" in block
    assert "--provider',$slug" in block
    assert "@('infer','web','search','--query'" not in block


def test_web_provider_portfolio_is_capability_driven():
    text = read("lib/PortableOpenClawPluginPortfolio.ps1")
    assert "Id='searxng-local'" in text
    assert "Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'parallel'" in text
    assert "Test-StreetPortableOpenClawPluginReady -Status $status -PluginId 'duckduckgo'" in text
    assert "does not provide" in text and "built-ins" in text


def test_production_web_research_uses_openclaw_provider_slug_not_internal_id():
    text = read("RUN-STREET-WEB-RESEARCH.ps1")
    assert "--provider',$providerSlug" in text
    assert "--provider',$providerId" not in text
    assert "capability-verified provider portfolio" in text
