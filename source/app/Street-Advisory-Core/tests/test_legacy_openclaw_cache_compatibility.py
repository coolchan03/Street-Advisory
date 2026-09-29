from __future__ import annotations

import json
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

CORE = Path(__file__).resolve().parents[1]
CACHE = (CORE / 'lib' / 'PortableOpenClawCache.ps1').read_text(encoding='utf-8')
SESSION = (CORE / 'lib' / 'PortableSession.ps1').read_text(encoding='utf-8')
START = (CORE / 'tools' / 'START-STREET-PORTABLE.ps1').read_text(encoding='utf-8')
UPSTREAM = (CORE / 'lib' / 'PortableOpenClawUpstream.ps1').read_text(encoding='utf-8')
RUNTIME = (CORE / 'lib' / 'PortableRuntime.ps1').read_text(encoding='utf-8')
DIET = (CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1').read_text(encoding='utf-8')
SUPER = (CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1').read_text(encoding='utf-8')


def _embedded_guard() -> str:
    start = CACHE.index("$helperSource=@'") + len("$helperSource=@'\n")
    end = CACHE.index("\n'@", start)
    return CACHE[start:end] + '\n'


def test_runtime_is_usb_bundled_openclaw_while_github_portable_repo_is_only_vendored_environment_model():
    assert "runtimeRole='Street certified bundled Node/OpenClaw runtime; upstream install/update path is not invoked'" in UPSTREAM
    assert "openClawUsbPortableRepository='https://github.com/techjarves/OpenClaw-USB-Portable'" in UPSTREAM
    assert "openClawUsbPortableCommit='8c8d1e09db616bb82604401d90185f930e097353'" in UPSTREAM
    assert "New-StreetPortableOpenClawRuntimeStage" in RUNTIME
    assert "$packageRoot=Join-Path (Join-Path $npmPrefix 'node_modules') 'openclaw'" in RUNTIME
    assert "Copy-StreetPortableRuntimeDirectory -Source (Join-Path $npmPrefix 'node_modules') -Destination (Join-Path $stage 'node_modules')" in RUNTIME


def test_core_only_isolation_strips_retired_install_config_and_uses_reversible_local_cache_guard():
    block = SESSION[SESSION.index('function Disable-StreetPortableOpenClawAllPluginsForSession'):SESSION.index('function Invoke-StreetPortableGatewayControl')]
    assert "Set-StreetObjectProperty -Object $plugins -Name 'enabled' -Value $false" in block
    assert "foreach($pluginField in @('installs','allow','deny','load','slots'))" in block
    assert '$plugins.PSObject.Properties.Remove($pluginField)' in block
    assert "Set-StreetObjectProperty -Object $plugins -Name 'entries' -Value ([pscustomobject]@{})" in block
    assert 'STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT' in block
    assert 'Enter-StreetPortableOpenClawCoreOnlyPluginIndexGuard' in block
    assert "Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'Runtime\\Python\\python.exe'" in block
    assert 'openclaw update repair' not in block.lower()
    assert 'plugins update' not in block.lower()


def test_startup_recovers_interrupted_guard_and_cleanup_restores_before_cache_commit():
    recovery = START.index('recovered an interrupted core-only plugin-index guard')
    preflight = START.index("Set-StreetPortableStartupPhase -Phase 'openclaw-plugin-preflight'")
    assert recovery < preflight
    restore = START.index('temporary core-only OpenClaw plugin-index containment restored exactly before USB state handling')
    commit = START.index('Complete-StreetPortableOpenClawLocalSession -PortableRoot $Root -Manifest $manifest -Session $openClawLocalSession')
    assert restore < commit
    assert 'Restore-StreetPortableOpenClawCoreOnlyPluginIndexGuard' in START


def test_guard_is_explicitly_confined_to_host_local_cache_and_portable_python():
    assert "Assert-StreetPathWithinRoot -Root $local -Path $state -Description 'OpenClaw core-only guarded state'" in CACHE
    assert "Assert-StreetPathWithinRoot -Root ([IO.Path]::Combine($portable,'Runtime','Python')) -Path $python" in CACHE
    assert 'The USB-authoritative database is never' in CACHE
    assert "MARKER_NAME = '.street-core-only-plugin-index-guard.json'" in CACHE


def test_embedded_guard_round_trips_2026_9_2_machine_state_and_newer_direct_index():
    with tempfile.TemporaryDirectory(prefix="street-openclaw-cache-roundtrip-") as temp_dir:
        tmp_path = Path(temp_dir)
        helper = tmp_path / 'guard.py'
        helper.write_text(_embedded_guard(), encoding='utf-8')
        state = tmp_path / 'O'
        (state / 'state').mkdir(parents=True)
        (state / 'plugins').mkdir()
        db_path = state / 'state' / 'openclaw.sqlite'
        con = sqlite3.connect(db_path)
        con.execute('CREATE TABLE config_machine_state (state_key TEXT NOT NULL PRIMARY KEY, value_json TEXT NOT NULL, updated_at_ms INTEGER NOT NULL) STRICT')
        old_path = r'C:\\Users\\portable-owner\\.openclaw\\npm\\projects\\searxng'
        old_json = json.dumps({'installRecords': {'searxng': {'installPath': old_path}}}, separators=(',', ':'))
        con.execute('INSERT INTO config_machine_state VALUES (?,?,?)', ('plugins.installedIndex', old_json, 123456))
        con.execute('''CREATE TABLE installed_plugin_index (
            index_key TEXT NOT NULL PRIMARY KEY, version INTEGER NOT NULL,
            host_contract_version TEXT NOT NULL, compat_registry_version TEXT NOT NULL,
            migration_version INTEGER NOT NULL, policy_hash TEXT NOT NULL,
            generated_at_ms INTEGER NOT NULL, workspace_dir TEXT, refresh_reason TEXT,
            install_records_json TEXT NOT NULL, plugins_json TEXT NOT NULL,
            diagnostics_json TEXT NOT NULL, warning TEXT, updated_at_ms INTEGER NOT NULL
        ) STRICT''')
        direct = ('installed-plugin-index', 1, 'host', 'compat', 1, 'policy', 10, None, None, '{}', '[]', '[]', None, 11)
        con.execute('INSERT INTO installed_plugin_index VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)', direct)
        con.commit(); con.close()
        legacy = state / 'plugins' / 'installs.json'
        legacy.write_text('{"version":1}\n', encoding='utf-8')
        legacy_bytes = legacy.read_bytes()
        npm_probe = state / 'npm' / 'projects' / 'searxng' / 'package.json'
        npm_probe.parent.mkdir(parents=True)
        npm_probe.write_text('{"name":"searxng"}\n', encoding='utf-8')
        npm_bytes = npm_probe.read_bytes()

        enter_result = tmp_path / 'enter.json'
        subprocess.run([sys.executable, str(helper), 'enter', str(state), str(enter_result)], check=True, timeout=90)
        entered = json.loads(enter_result.read_text(encoding='utf-8'))
        assert entered['guarded'] is True
        assert entered['recordsSuppressed'] == 2
        assert entered['legacyFilesSuppressed'] == 1
        assert entered['generatedDirectoriesSuppressed'] == 1
        assert not legacy.exists()
        assert not (state / 'npm').exists()
        assert (state / '.street-core-only-plugin-index-guard.json').exists()
        con = sqlite3.connect(db_path)
        assert con.execute("SELECT COUNT(*) FROM config_machine_state WHERE state_key='plugins.installedIndex'").fetchone()[0] == 0
        assert con.execute("SELECT COUNT(*) FROM installed_plugin_index WHERE index_key='installed-plugin-index'").fetchone()[0] == 0
        con.close()

        restore_result = tmp_path / 'restore.json'
        subprocess.run([sys.executable, str(helper), 'restore', str(state), str(restore_result)], check=True, timeout=90)
        restored = json.loads(restore_result.read_text(encoding='utf-8'))
        assert restored['restored'] is True
        assert legacy.read_bytes() == legacy_bytes
        assert npm_probe.read_bytes() == npm_bytes
        assert not (state / '.street-core-only-plugin-index-guard.json').exists()
        con = sqlite3.connect(db_path)
        assert con.execute("SELECT value_json,updated_at_ms FROM config_machine_state WHERE state_key='plugins.installedIndex'").fetchone() == (old_json, 123456)
        assert con.execute("SELECT * FROM installed_plugin_index WHERE index_key='installed-plugin-index'").fetchone() == direct
        con.close()

def test_guard_refuses_to_overwrite_plugin_index_changes_made_while_guarded():
    with tempfile.TemporaryDirectory(prefix="street-openclaw-cache-conflict-") as temp_dir:
        tmp_path = Path(temp_dir)
        helper = tmp_path / 'guard.py'
        helper.write_text(_embedded_guard(), encoding='utf-8')
        state = tmp_path / 'O'
        (state / 'state').mkdir(parents=True)
        db_path = state / 'state' / 'openclaw.sqlite'
        con = sqlite3.connect(db_path)
        con.execute('CREATE TABLE config_machine_state (state_key TEXT NOT NULL PRIMARY KEY, value_json TEXT NOT NULL, updated_at_ms INTEGER NOT NULL) STRICT')
        con.execute('INSERT INTO config_machine_state VALUES (?,?,?)', ('plugins.installedIndex', '{"old":true}', 1))
        con.commit(); con.close()
        subprocess.run([sys.executable, str(helper), 'enter', str(state), str(tmp_path / 'enter.json')], check=True, timeout=90)
        con = sqlite3.connect(db_path)
        con.execute('INSERT INTO config_machine_state VALUES (?,?,?)', ('plugins.installedIndex', '{"new":true}', 2))
        con.commit(); con.close()
        proc = subprocess.run([sys.executable, str(helper), 'restore', str(state), str(tmp_path / 'restore.json')], capture_output=True, text=True, timeout=90)
        assert proc.returncode != 0
        assert 'PLUGIN_INDEX_CHANGED_DURING_CORE_ONLY_GUARD' in proc.stderr
        assert (state / '.street-core-only-plugin-index-guard.json').exists()

def test_f103_regression_is_registered_in_diet_and_super_gates():
    name = 'test_legacy_openclaw_cache_compatibility.py'
    assert name in DIET
    assert name in SUPER
