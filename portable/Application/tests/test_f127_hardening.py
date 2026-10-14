from pathlib import Path
CORE=Path(__file__).resolve().parents[1]
def text(rel): return (CORE/rel).read_text(encoding='utf-8-sig')

def test_f127_identity_and_dashboard_smoke_contract():
    start=text('tools/START-STREET-PORTABLE.ps1'); dash=text('Street-Advisory-Dashboard.ps1'); quick=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert "v25.9-F130" in start and "-F130" in quick
    assert 'STREET_ADVISORY_PORTABLE_DASHBOARD_SMOKE_MODE' in start
    assert 'DASHBOARD_FIRST_MENU_SMOKE_PASS' in dash
    assert 'dashboard first-menu smoke PASS' in start

def test_f127_retest_history_is_bound_to_portable_identity_with_legacy_same_root_fallback():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert 'portableInstanceId' in q
    assert 'QUICK_CERT_HISTORY_NO_MATCHING_PORTABLE_INSTANCE' in q
    assert 'legacy same-root' in q
    assert 'controlBuild' in q

def test_f127_focused_gateway_has_one_transient_only_retry_and_progress():
    start=text('tools/START-STREET-PORTABLE.ps1'); worker=text('tools/workers/INVOKE-STREET-PORTABLE-GATEWAY-WORKER.ps1'); sess=text('lib/PortableSession.ps1')
    assert 'Test-StreetPortableGatewayFocusedRetryableFailure' in start
    assert '$gatewayAttemptLimit=if($FocusedGatewayStreetCertification){2}else{3}' in start
    assert 'FOCUSED RETEST: transient Gateway startup failure' in start
    assert '-ProgressPath $ProgressPath' in worker
    assert 'gateway-readiness-wait' in sess

def test_f127_port_owner_and_resource_diagnostics_are_explicit():
    sess=text('lib/PortableSession.ps1'); start=text('tools/START-STREET-PORTABLE.ps1')
    assert 'Get-StreetPortablePortOwnerDiagnostic' in sess
    assert 'ownerPid=' in sess and 'ownerPath=' in sess
    assert 'Portable resource preflight:' in start
    assert 'AvailableRamGB' in start


def test_f127_operator_and_verification_surfaces_are_current():
    # The portable build ships the Application README (no docs/VERIFICATION json); the repo-root README is a generic overview.
    root=CORE.parents[1]
    root_readme=(root/'README.md').read_text(encoding='utf-8-sig')
    core_readme=text('README.md')
    assert 'portable' in root_readme.lower() and 'dashboard' in core_readme.lower()
    assert 'F127' in core_readme and 'Gateway' in core_readme and 'dashboard' in core_readme.lower()
    assert 'first-menu' in core_readme.lower()


def test_f127_normal_launch_scrubs_dashboard_smoke_flag_and_ollama_reports_port_owner():
    start=text('tools/START-STREET-PORTABLE.ps1')
    ollama=text('lib/PortableOllamaLifecycle.ps1')
    assert 'Remove-Item Env:STREET_ADVISORY_PORTABLE_DASHBOARD_SMOKE_MODE' in start
    assert 'Get-StreetPortableOllamaPortOwnerDiagnostic' in ollama
    assert 'STREET_PORTABLE_OLLAMA_ALREADY_RUNNING' in ollama
    assert 'ownerPid=' in ollama and 'ownerPath=' in ollama


def test_f127_runtime_control_closure_and_focused_installer_are_coherent():
    ephemeral=text('lib/PortableEphemeralOpenClaw.ps1')
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    assert "return 'v25.9-F130'" in ephemeral
    assert "-RequiredOutputToken 'PORTABLE_CONTROL_BUILD: v25.9-F130'" in prod
    fn_start=prod.index('function Install-FocusedGatewayStreetFix')
    block=prod[fn_start:prod.index('if($FocusedGatewayStreet){',fn_start)]
    for required in (r'tools\START-STREET-PORTABLE.ps1',r'lib\RuntimeTelemetry.ps1',r'lib\OpenClawAgentJson.ps1',r'lib\PortableEphemeralOpenClaw.ps1',r'lib\PortableSession.ps1',r'tools\workers\INVOKE-STREET-PORTABLE-GATEWAY-WORKER.ps1',r'lib\PortableOllamaLifecycle.ps1'):
        assert required in block


def test_f127_dashboard_smoke_exit_is_bounded_after_first_menu_handshake():
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert 'DASHBOARD_SMOKE_EXIT_TIMEOUT' in start
    assert '$dashboardSmokeExitTimeoutSeconds=' in start
    assert '$CertificationMode -and -not [bool]$dashboardProc.HasExited' in start
