from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding='utf-8-sig')


def test_host_profile_no_longer_hard_fails_warning_level_low_memory():
    host = read('lib/HostProfile.ps1')
    assert "if($availableRamGB -lt 2.0){$contextCap=0;$admissionStatus='FAIL'" not in host
    assert "MemoryPressureClass=$memoryPressureClass" in host
    assert "$memoryPressureClass='LOW'" in host
    assert "$contextCap=[Math]::Min($contextCap,16000)" in host
    assert "$admissionStatus='PASS'" in host
    assert 'low available-memory warning' in host.lower()


def test_host_profile_keeps_extreme_memory_fail_closed_using_adaptive_critical_floor():
    host = read('lib/HostProfile.ps1')
    assert '$availableMemoryCriticalBytes' in host
    assert '256MB' in host and '64MB' in host
    assert "$memoryPressureClass='CRITICAL'" in host
    assert "$contextCap=0;$admissionStatus='FAIL'" in host


def test_startup_waits_briefly_only_for_critical_memory_and_reports_low_memory():
    start = read('tools/START-STREET-PORTABLE.ps1')
    assert 'Wait-StreetHostCapabilityAdmission' in start
    assert 'MemoryPressureClass' in start
    assert 'LOW MEMORY ADVISORY' in start
    assert 'critical memory pressure' in start.lower()


def test_f128_control_identity_is_consistent():
    start = read('tools/START-STREET-PORTABLE.ps1')
    quick = read('RUN-STREET-QUICK-CERTIFICATION.ps1')
    ephemeral = read('lib/PortableEphemeralOpenClaw.ps1')
    prod = read('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    assert "v25.9-F128" in start
    assert "v25.9-F128" in quick
    assert "return 'v25.9-F128'" in ephemeral
    assert "PORTABLE_CONTROL_BUILD: v25.9-F128" in prod


def test_private_ollama_child_uses_the_enforced_portable_context_and_single_model_limits():
    lifecycle = read('lib/PortableOllamaLifecycle.ps1')
    assert 'STREET_ADVISORY_HOST_CONTEXT_CAP' in lifecycle
    assert 'OLLAMA_CONTEXT_LENGTH=$portableContextCap' in lifecycle
    assert "OLLAMA_NUM_PARALLEL='1'" in lifecycle
    assert "OLLAMA_MAX_LOADED_MODELS='1'" in lifecycle


def test_focused_stage8_installer_copies_the_f128_host_profile_fix_to_usb():
    prod = read('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    assert "Source=(Join-Path $PackRoot 'lib\\HostProfile.ps1')" in prod
    assert "Destination=(Join-Path $root 'Application\\lib\\HostProfile.ps1')" in prod
    assert "Name='Application/lib/HostProfile.ps1'" in prod
