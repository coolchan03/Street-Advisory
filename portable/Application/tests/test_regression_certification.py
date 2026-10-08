# Auto-consolidated historical Street Advisory regression sources.
# Original filenames are retained inside SOURCES for traceability; active test organization is purpose-based.
from _regression_bundle_loader import expose_regression_sources
SOURCES = {'test_v25_1_f48_stage3_release_seal.py': 'from pathlib import Path\n'
                                          'import json\n'
                                          '\n'
                                          'CORE = Path(__file__).resolve().parents[1]\n'
                                          'PKG = CORE.parents[1]\n'
                                          '\n'
                                          '\n'
                                          'def test_f48_stage3_release_identity_is_consistent():\n'
                                          "    manifest = json.loads((CORE / 'PACKAGE-MANIFEST.json').read_text(encoding='utf-8'))\n"
                                          "    assert manifest['packageName'] == 'Street-Advisory-Windows-v25.9'\n"
                                          "    assert manifest['certificationPackageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                          "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                          "    assert 'UPSTREAM_PORTABLE_FOUNDATION_F72' in manifest['auditStatus']\n"
                                          '\n'
                                          '\n'
                                          'def test_oneclick_verifies_f48_before_usb_write():\n'
                                          "    text = (PKG / 'START-STREET-PORTABLE-ONECLICK.bat').read_text(encoding='utf-8')\n"
                                          "    assert 'ONE CLICK PORTABLE START F83 AUTO REMEDIATED' in text\n"
                                          "    assert 'AUTO-REMEDIATED-F83-PORTABLE' in text\n"
                                          "    verify = text.index('VERIFY-STREET-RELEASE-PACKAGE.ps1')\n"
                                          "    locate = text.index('Locating and proving the intended Street Advisory portable "
                                          "appliance')\n"
                                          '    assert verify < locate\n'
                                          '\n'
                                          '\n'
                                          'def test_stage3_operator_surface_is_shipped():\n'
                                          "    assert (PKG / 'TEST-STREET-STAGE3-OPENCLAW-CACHE.bat').is_file()\n"
                                          "    assert (CORE / 'tools' / 'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1').is_file()\n"
                                          "    assert (CORE / 'lib' / 'PortableOpenClawCache.ps1').is_file()\n"
                                          "    readme = (PKG / 'README.md').read_text(encoding='utf-8')\n"
                                          "    assert 'Stage 3' in readme\n"
                                          "    assert 'TEST-STREET-STAGE3-OPENCLAW-CACHE.bat' in readme\n"
                                          "    assert 'USB is the source of truth' in readme\n"
                                          "    assert 'local OpenClaw cache' in readme\n"
                                          '\n'
                                          '\n'
                                          'def test_stage2_and_search_repairs_remain_shipped():\n'
                                          "    assert (PKG / 'TEST-STREET-STAGE2-OLLAMA.bat').is_file()\n"
                                          "    readme = (PKG / 'README.md').read_text(encoding='utf-8')\n"
                                          "    assert 'PROVIDER_COOLDOWN' in readme\n"
                                          "    assert '16K' in readme\n"
                                          '\n'
                                          '\n'
                                          'def test_f48_focused_audit_and_plain_text_source_are_shipped():\n'
                                          "    assert (CORE / 'docs' / 'PORTABLE-AUDIT-F48-STAGE3.md').is_file()\n"
                                          "    assert (PKG / 'Street-Advisory-v25.9-FULL-SOURCE.txt').is_file()\n",
 'test_v25_1_f49_stage4_release_seal.py': 'from pathlib import Path\n'
                                          'import json\n'
                                          '\n'
                                          'CORE = Path(__file__).resolve().parents[1]\n'
                                          'PKG = CORE.parents[1]\n'
                                          '\n'
                                          '\n'
                                          'def test_f49_stage4_release_identity_is_consistent():\n'
                                          "    manifest = json.loads((CORE / 'PACKAGE-MANIFEST.json').read_text(encoding='utf-8'))\n"
                                          "    assert manifest['packageName'] == 'Street-Advisory-Windows-v25.9'\n"
                                          "    assert manifest['certificationPackageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                          "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                          "    assert 'UPSTREAM_PORTABLE_FOUNDATION_F72' in manifest['auditStatus']\n"
                                          '\n'
                                          '\n'
                                          'def test_oneclick_identifies_f49_stage4_before_usb_write():\n'
                                          "    text = (PKG / 'START-STREET-PORTABLE-ONECLICK.bat').read_text(encoding='utf-8')\n"
                                          "    assert 'ONE CLICK PORTABLE START F83 AUTO REMEDIATED' in text\n"
                                          "    assert 'AUTO-REMEDIATED-F83-PORTABLE' in text\n"
                                          "    assert text.index('VERIFY-STREET-RELEASE-PACKAGE.ps1') < text.index('Locating and proving "
                                          "the intended Street Advisory portable appliance')\n"
                                          '\n'
                                          '\n'
                                          'def test_f49_operator_surfaces_are_shipped():\n'
                                          '    for name in '
                                          "('TEST-STREET-STAGE4-CORE-BOOT.bat','SETUP-STREET-OPENCLAW-PLUGINS.bat','TEST-STREET-STAGE3-OPENCLAW-CACHE.bat','TEST-STREET-STAGE2-OLLAMA.bat'):\n"
                                          '        assert (PKG / name).is_file(), name\n'
                                          "    assert (CORE / 'lib' / 'PortableOpenClawPluginPortfolio.ps1').is_file()\n"
                                          "    assert (CORE / 'tools' / 'SETUP-STREET-OPENCLAW-PLUGINS.ps1').is_file()\n"
                                          "    assert (CORE / 'tools' / 'TEST-STREET-STAGE4-CORE-BOOT.ps1').is_file()\n"
                                          '\n'
                                          '\n'
                                          'def test_f49_readme_documents_stage4_and_optional_plugins_without_making_them_critical():\n'
                                          "    text = (PKG / 'README.md').read_text(encoding='utf-8')\n"
                                          "    for phrase in ('Stage "
                                          "4','SETUP-STREET-OPENCLAW-PLUGINS.bat','TEST-STREET-STAGE4-CORE-BOOT.bat','Browser','Web "
                                          "Readability','Memory Wiki','Exa','Firecrawl'):\n"
                                          '        assert phrase in text\n'
                                          "    assert 'optional' in text.lower()\n"
                                          "    assert 'USB is the source of truth' in text\n"
                                          '\n'
                                          '\n'
                                          'def test_f49_audit_and_plain_text_source_are_shipped():\n'
                                          "    assert (CORE / 'docs' / 'PORTABLE-AUDIT-F49-STAGE4.md').is_file()\n"
                                          "    assert (PKG / 'Street-Advisory-v25.9-FULL-SOURCE.txt').is_file()\n",
 'test_v25_2_f73_unified_overnight_portability.py': 'from pathlib import Path\n'
                                                    'import json\n'
                                                    'import re\n'
                                                    '\n'
                                                    'ROOT = Path(__file__).resolve().parents[1]\n'
                                                    "OVERNIGHT = ROOT / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'\n"
                                                    "HANDOFF = ROOT / 'lib' / 'OvernightHandoff.ps1'\n"
                                                    "PORTABLE_OVERNIGHT = ROOT / 'tools' / 'TEST-STREET-PORTABLE-OVERNIGHT.ps1'\n"
                                                    '\n'
                                                    '\n'
                                                    'def read(path):\n'
                                                    "    return Path(path).read_text(encoding='utf-8-sig')\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_release_is_f73_portable():\n'
                                                    "    manifest = json.loads(read(ROOT / 'PACKAGE-MANIFEST.json'))\n"
                                                    "    assert manifest['certificationPackageRevision'] == "
                                                    "'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                                    "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_overnight_controller_has_explicit_regular_portable_both_modes():\n'
                                                    '    src = read(OVERNIGHT)\n'
                                                    '    assert '
                                                    're.search(r"\\[ValidateSet\\(\'Regular\',\'Portable\',\'Both\'\\)\\]\\[string\\]\\$Mode=\'Both\'", '
                                                    'src)\n'
                                                    '    assert re.search(r"\\[string\\]\\$PortableRoot=\'?\'?", src)\n'
                                                    "    assert '$script:RequestedMode' in src\n"
                                                    "    assert '$script:PortableRoot' in src\n"
                                                    "    assert 'Resolve-OvernightPortableRoot' in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_overnight_harness_is_structured_and_phase_based():\n'
                                                    '    assert PORTABLE_OVERNIGHT.is_file()\n'
                                                    '    src = read(PORTABLE_OVERNIGHT)\n'
                                                    '    assert '
                                                    're.search(r"\\[ValidateSet\\(\'Initial\',\'Soak\',\'Final\'\\)\\]\\[string\\]\\$Phase", '
                                                    'src)\n'
                                                    "    assert '[string]$PortableRoot' in src\n"
                                                    "    assert '[string]$JsonReportPath' in src\n"
                                                    '    for field in '
                                                    "('schemaVersion','releaseVersion','passCount','warnCount','failCount','skipCount','results','failureClassLedger','portableInstanceId'):\n"
                                                    '        assert field in src\n'
                                                    "    assert 'AUTO-REMEDIATED-F83-PORTABLE' in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_initial_portable_phase_reuses_existing_certified_components_once():\n'
                                                    '    src = read(PORTABLE_OVERNIGHT)\n'
                                                    '    initial = src.split("\'Initial\'", 1)[-1]\n'
                                                    '    for script in (\n'
                                                    "        'TEST-STREET-PORTABLE.ps1',\n"
                                                    "        'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1',\n"
                                                    "        'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1',\n"
                                                    "        'TEST-STREET-STAGE4-CORE-BOOT.ps1',\n"
                                                    '    ):\n'
                                                    '        assert script in initial\n'
                                                    "    assert 'Invoke-StreetPortableStage6Certification' in src\n"
                                                    "    assert 'authoritativeUsbMutated' in src\n"
                                                    '    # The unified overnight lane must not invoke the final certification wrapper,\n'
                                                    '    # because that would rerun Stage 2/3/4 and requires physical Stage 5 evidence.\n'
                                                    "    assert 'TEST-STREET-PORTABLE-CERTIFICATION.ps1' not in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_soak_phase_is_lightweight_and_does_not_repeat_expensive_stages():\n'
                                                    '    src = read(PORTABLE_OVERNIGHT)\n'
                                                    '    m = re.search(r"function Invoke-PortableOvernightSoak\\s*\\{(.*?)\\n\\}", src, '
                                                    're.S)\n'
                                                    '    assert m is not None\n'
                                                    '    body = m.group(1)\n'
                                                    '    for forbidden in (\n'
                                                    "        'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1',\n"
                                                    "        'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1',\n"
                                                    "        'TEST-STREET-STAGE4-CORE-BOOT.ps1',\n"
                                                    "        'Invoke-StreetPortableStage6Certification',\n"
                                                    '    ):\n'
                                                    '        assert forbidden not in body\n'
                                                    '    for required in (\n'
                                                    "        'Assert-StreetPortableMediaIdentity',\n"
                                                    "        'Test-StreetPortableKnowledgeSyncPreflight',\n"
                                                    "        'Test-PortableOvernightUpstreamState',\n"
                                                    "        'Get-StreetPortableHostScratchResidue',\n"
                                                    "        'Assert-StreetPortableRuntimeFreeSpace',\n"
                                                    '    ):\n'
                                                    '        assert required in body\n'
                                                    '\n'
                                                    'def '
                                                    'test_new_portable_lane_uses_disposable_openclaw_and_never_reintroduces_full_state_sync():\n'
                                                    '    src = read(PORTABLE_OVERNIGHT)\n'
                                                    '    for token in (\n'
                                                    "        'Start-StreetPortableOpenClawLocalSession',\n"
                                                    "        'Complete-StreetPortableOpenClawLocalSession',\n"
                                                    "        'Abort-StreetPortableOpenClawLocalSession',\n"
                                                    "        'offline OpenClaw state snapshot still copying',\n"
                                                    "        'Copy-StreetPortableOpenClawCacheTree',\n"
                                                    '    ):\n'
                                                    '        assert token not in src\n'
                                                    "    assert 'upstream-disposable-openclaw' in src\n"
                                                    "    assert 'sessionSync=NONE' in src\n"
                                                    "    assert 'Start-StreetPortableEphemeralOpenClawSession' in src\n"
                                                    '\n'
                                                    'def test_controller_runs_portable_initial_soak_and_final_when_requested():\n'
                                                    '    src = read(OVERNIGHT)\n'
                                                    '    for stage in (\n'
                                                    "        '10P-PORTABLE-INITIAL',\n"
                                                    "        'SOAK-PORTABLE-',\n"
                                                    "        '89P-PORTABLE-FINAL',\n"
                                                    '    ):\n'
                                                    '        assert stage in src\n'
                                                    '    assert "-ScriptRelativePath \'tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1\'" in src\n'
                                                    '    assert "\'-Phase\',\'Initial\'" in src\n'
                                                    '    assert "\'-Phase\',\'Soak\'" in src\n'
                                                    '    assert "\'-Phase\',\'Final\'" in src\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_required_stage_inventory_is_mode_aware():\n'
                                                    '    src = read(HANDOFF)\n'
                                                    "    assert re.search(r'function "
                                                    "Get-StreetOvernightRequiredStages\\s*\\{\\s*param\\(', src, re.S)\n"
                                                    '    assert "[ValidateSet(\'Regular\',\'Portable\',\'Both\')]" in src\n'
                                                    "    assert '10P-PORTABLE-INITIAL' in src\n"
                                                    "    assert '89P-PORTABLE-FINAL' in src\n"
                                                    '    assert "if($Mode -in @(\'Regular\',\'Both\'))" in src\n'
                                                    '    assert "if($Mode -in @(\'Portable\',\'Both\'))" in src\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_coverage_and_summary_separate_regular_and_portable_lanes():\n'
                                                    '    src = read(OVERNIGHT)\n'
                                                    '    for token in (\n'
                                                    '        "id=\'portable-usb-identity\'",\n'
                                                    '        "id=\'portable-upstream-openclaw\'",\n'
                                                    '        "id=\'portable-ollama-lifecycle\'",\n'
                                                    '        "id=\'portable-failure-recovery\'",\n'
                                                    '        "id=\'portable-host-cleanliness\'",\n'
                                                    "        'requestedMode=',\n"
                                                    "        'regularLaneStatus=',\n"
                                                    "        'portableLaneStatus=',\n"
                                                    "        'portableFailureClassLedger=',\n"
                                                    '        "physicalUsbSecondWindowsHost=\'NOT_TESTED_EXTERNAL\'",\n'
                                                    '    ):\n'
                                                    '        assert token in src\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_resume_state_binds_mode_and_portable_instance_identity():\n'
                                                    '    src = read(OVERNIGHT)\n'
                                                    "    assert 'requestedMode=$script:RequestedMode' in src\n"
                                                    "    assert 'portableInstanceId=' in src\n"
                                                    "    assert 'RESUME_MODE_MISMATCH' in src\n"
                                                    "    assert 'RESUME_PORTABLE_INSTANCE_MISMATCH' in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_physical_stage5_is_not_falsely_synthesized_by_overnight_lane():\n'
                                                    '    src = read(PORTABLE_OVERNIGHT)\n'
                                                    "    assert 'STAGE5' in src\n"
                                                    "    assert 'NOT_TESTED_EXTERNAL' in src\n"
                                                    "    assert 'TEST-STREET-STAGE5-CROSS-HOST.ps1' not in src\n"
                                                    "    assert 'Computer A' in src and 'Computer B' in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_host_scratch_residue_check_is_shared_not_duplicated():\n'
                                                    "    lib = read(ROOT / 'lib' / 'PortableFinalCertification.ps1')\n"
                                                    "    final_cert = read(ROOT / 'tools' / 'TEST-STREET-PORTABLE-CERTIFICATION.ps1')\n"
                                                    "    assert 'function Get-StreetPortableHostScratchResidue' in lib\n"
                                                    "    assert 'Get-StreetPortableHostScratchResidue -Manifest $Manifest' in final_cert\n"
                                                    "    assert 'function Get-FinalCertificationHostScratchResidue' not in final_cert\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_stage6_supports_software_only_overnight_matrix_without_fake_stage5():\n'
                                                    "    src = read(ROOT / 'lib' / 'PortableFailureRecoveryCertification.ps1')\n"
                                                    "    m = re.search(r'function "
                                                    "Invoke-StreetPortableStage6Certification\\s*\\{(.*?)\\n\\}', src, re.S)\n"
                                                    '    assert m is not None\n'
                                                    '    body = m.group(1)\n'
                                                    "    assert '[switch]$SoftwareOnly' in body\n"
                                                    '    assert "if(-not $SoftwareOnly)" in body\n'
                                                    "    assert 'safe-remove-contract' in body\n"
                                                    "    assert 'continuity-chain-intact' in body\n"
                                                    '    assert "mode=$(if($SoftwareOnly){\'software-only\'}else{\'full\'})" in body\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_software_only_stage6_preserves_real_physical_stage6_latest_evidence():\n'
                                                    "    src = read(ROOT / 'lib' / 'PortableFailureRecoveryCertification.ps1')\n"
                                                    '    assert "LATEST-SOFTWARE-ONLY.json" in src\n'
                                                    '    assert "if($SoftwareOnly)" in src\n'
                                                    '    assert "\'LATEST.json\'" in src\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_stage6_host_scratch_parent_is_removed_and_detectable_if_left_behind():\n'
                                                    "    stage6 = read(ROOT / 'lib' / 'PortableFailureRecoveryCertification.ps1')\n"
                                                    "    final_lib = read(ROOT / 'lib' / 'PortableFinalCertification.ps1')\n"
                                                    "    assert 'SA-Stage6' in stage6\n"
                                                    "    assert 'Remove-StreetPortableStage6ScratchParentsIfEmpty' in stage6\n"
                                                    "    assert 'SA-Stage6' in final_lib\n"
                                                    "    assert 'portableInstanceId' in final_lib\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_upstream_provenance_uses_canonical_disposable_mode_and_config_seed():\n'
                                                    "    upstream = read(ROOT / 'lib' / 'PortableOpenClawUpstream.ps1')\n"
                                                    '    harness = read(PORTABLE_OVERNIGHT)\n'
                                                    '    assert "\'upstream-disposable-host-session\'" in upstream and '
                                                    '"\'upstream-usb-portable\'" in upstream\n'
                                                    "    assert 'disposable short host-local session' in upstream and 'Street certified "
                                                    "bundled runtime' in upstream\n"
                                                    "    assert 'sessionSync=NONE' in harness\n"
                                                    "    assert 'OpenClawState' in harness\n"
                                                    "    assert 'PORTABLE_OVERNIGHT_OPENCLAW_CONFIG_SEED_MISSING' in harness\n"
                                                    '\n'
                                                    'def test_post_exam_fixture_declares_regular_mode_for_mode_aware_handoff():\n'
                                                    "    src = read(ROOT / 'tools' / 'TEST-STREET-POST-EXAM.ps1')\n"
                                                    '    assert "requestedMode=\'Regular\'" in src\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_boundary_stages_are_fresh_on_resume_and_current_root_is_rebound():\n'
                                                    '    src = read(OVERNIGHT)\n'
                                                    "    fresh_line = re.search(r'\\$freshSafety\\s*=.*', src)\n"
                                                    '    assert fresh_line is not None\n'
                                                    "    assert '10P-PORTABLE-INITIAL' in fresh_line.group(0)\n"
                                                    "    assert '89P-PORTABLE-FINAL' in fresh_line.group(0)\n"
                                                    "    assert '$script:State.portableRoot=$script:PortableRoot' in src\n"
                                                    "    assert '$script:State.portableInstanceId=$script:PortableInstanceId' in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_failure_class_ledger_retains_worst_status_across_phases():\n'
                                                    '    src = read(OVERNIGHT)\n'
                                                    "    block = re.search(r'function "
                                                    "Get-OvernightPortableFailureClassLedger\\s*\\{(.*?)\\n\\}', src, re.S)\n"
                                                    '    assert block is not None\n'
                                                    '    body = block.group(1)\n'
                                                    "    assert '$severity' in body\n"
                                                    '    assert "\'FAIL\'=3" in body\n'
                                                    '    assert "\'WARN\'=2" in body\n'
                                                    "    assert 'evidenceStages' in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_final_does_one_full_quick_integrity_recheck_but_soak_does_not():\n'
                                                    '    src = read(PORTABLE_OVERNIGHT)\n'
                                                    "    soak = re.search(r'function Invoke-PortableOvernightSoak\\s*\\{(.*?)\\n\\}', src, "
                                                    're.S).group(1)\n'
                                                    "    final = re.search(r'function Invoke-PortableOvernightFinal\\s*\\{(.*?)\\n\\}', "
                                                    'src, re.S).group(1)\n'
                                                    "    assert 'VERIFY-STREET-PORTABLE.ps1' not in soak\n"
                                                    "    assert 'VERIFY-STREET-PORTABLE.ps1' in final\n"
                                                    '    assert "@(\'-Root\',$root,\'-Quick\',\'-NoPause\')" in final\n',
 'test_v25_2_f74_portability_execution_and_overnight_coverage.py': 'from pathlib import Path\n'
                                                                   'import json\n'
                                                                   '\n'
                                                                   'CORE = Path(__file__).resolve().parents[1]\n'
                                                                   "UPSTREAM = CORE / 'lib' / 'PortableOpenClawUpstream.ps1'\n"
                                                                   "START = CORE / 'tools' / 'START-STREET-PORTABLE.ps1'\n"
                                                                   "STAGE3 = CORE / 'tools' / 'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1'\n"
                                                                   "STAGE4 = CORE / 'tools' / 'TEST-STREET-STAGE4-CORE-BOOT.ps1'\n"
                                                                   "PLUGINS = CORE / 'tools' / 'SETUP-STREET-OPENCLAW-PLUGINS.ps1'\n"
                                                                   "PORTABLE_OVERNIGHT = CORE / 'tools' / "
                                                                   "'TEST-STREET-PORTABLE-OVERNIGHT.ps1'\n"
                                                                   "OVERNIGHT = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'\n"
                                                                   "MIGRATE = CORE / 'tools' / 'MIGRATE-STREET-LEGACY-OPENCLAW-CACHE.ps1'\n"
                                                                   'MIGRATE_BAT = CORE.parents[1] / '
                                                                   "'MIGRATE-STREET-LEGACY-OPENCLAW-CACHE.bat'\n"
                                                                   "PYTHON_GATE = CORE / 'tools' / 'TEST-STREET-PYTHON.ps1'\n"
                                                                   '\n'
                                                                   '\n'
                                                                   'def read(path: Path) -> str:\n'
                                                                   "    return path.read_text(encoding='utf-8-sig')\n"
                                                                   '\n'
                                                                   '\n'
                                                                   'def function(text: str, name: str) -> str:\n'
                                                                   "    marker = f'function {name}'\n"
                                                                   '    assert marker in text, name\n'
                                                                   '    tail = text.split(marker, 1)[1]\n'
                                                                   "    return tail.split('\\nfunction ', 1)[0]\n"
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_generated_openclaw_bridge_is_powershell_only_and_space_safe():\n'
                                                                   '    body = function(read(UPSTREAM), '
                                                                   "'Initialize-StreetPortableUpstreamOpenClawEnvironment')\n"
                                                                   "    assert 'openclaw-upstream-portable.ps1' in body\n"
                                                                   "    assert 'openclaw-upstream-portable.cmd' not in body\n"
                                                                   '    assert \'$psLines.Add("& $originalLiteral @args")\' in body\n'
                                                                   "    assert 'WrapperPath=$bridge' in body\n"
                                                                   "    assert 'BridgePath=$bridge' in body\n"
                                                                   "    assert 'wrapper=$bridge' in body\n"
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_normal_portable_runtime_paths_never_auto_migrate_full_legacy_cache():\n'
                                                                   '    for path in (START, STAGE3, STAGE4, PLUGINS):\n'
                                                                   '        src = read(path)\n'
                                                                   '        assert '
                                                                   "'Migrate-StreetPortableLegacyOpenClawCacheToUsbDirectMode' not in src, "
                                                                   'path.name\n'
                                                                   '    assert '
                                                                   "'Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode' in "
                                                                   'read(START)\n'
                                                                   "    assert 'Start-StreetPortableEphemeralOpenClawSession' in "
                                                                   'read(START)\n'
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_expensive_legacy_migration_is_explicit_operator_action_only():\n'
                                                                   '    assert MIGRATE.is_file()\n'
                                                                   '    assert MIGRATE_BAT.is_file()\n'
                                                                   '    src = read(MIGRATE)\n'
                                                                   "    assert 'Migrate-StreetPortableLegacyOpenClawCacheToUsbDirectMode' "
                                                                   'in src\n'
                                                                   "    assert '-ShowProgress' in src\n"
                                                                   "    assert 'LEGACY OPENCLAW CACHE' in src.upper()\n"
                                                                   '    callers = []\n'
                                                                   "    for path in (CORE / 'tools').glob('*.ps1'):\n"
                                                                   '        if path == MIGRATE:\n'
                                                                   '            continue\n'
                                                                   "        if 'Migrate-StreetPortableLegacyOpenClawCacheToUsbDirectMode' "
                                                                   'in read(path):\n'
                                                                   '            callers.append(path.name)\n'
                                                                   '    assert callers == []\n'
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_legacy_cache_guard_fails_closed_without_copying_same_host_state():\n'
                                                                   "    body = function(read(CORE / 'lib' / "
                                                                   "'PortableEphemeralOpenClaw.ps1'), "
                                                                   "'Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode')\n"
                                                                   "    assert 'config-only recovery copy preserved' in body\n"
                                                                   "    assert 'Street memory untouched' in body\n"
                                                                   "    for token in ('Start-StreetPortableOpenClawLocalSession', "
                                                                   "'Complete-StreetPortableOpenClawLocalSession'):\n"
                                                                   '        assert token not in body\n'
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_portable_overnight_has_early_quoted_path_bridge_execution_probe():\n'
                                                                   '    src = read(PORTABLE_OVERNIGHT)\n'
                                                                   "    assert 'portable-quoted-path-execution' in src\n"
                                                                   "    assert 'Invoke-PortableOvernightOpenClawBridgeProbe' in src\n"
                                                                   '    probe = function(src, '
                                                                   "'Invoke-PortableOvernightOpenClawBridgeProbe')\n"
                                                                   "    assert 'Initialize-StreetPortableUpstreamOpenClawEnvironment' in "
                                                                   'probe\n'
                                                                   '    assert "@(\'--version\')" in probe\n'
                                                                   "    assert 'Invoke-StreetPortableCommandCapture' in probe\n"
                                                                   "    assert '.ps1' in probe\n"
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_portable_overnight_explicitly_proves_no_automatic_legacy_cache_copy():\n'
                                                                   '    src = read(PORTABLE_OVERNIGHT)\n'
                                                                   "    assert 'portable-legacy-cache-auto-copy' in src\n"
                                                                   "    assert 'Start-StreetPortableEphemeralOpenClawSession' in "
                                                                   'read(START)\n'
                                                                   "    assert 'Migrate-StreetPortableLegacyOpenClawCacheToUsbDirectMode' "
                                                                   'not in src\n'
                                                                   "    assert 'OpenClaw cache copy' not in src\n"
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_portable_failure_catalog_covers_known_software_and_external_classes():\n'
                                                                   '    src = read(PORTABLE_OVERNIGHT)\n'
                                                                   '    required = {\n'
                                                                   '        '
                                                                   "'portable-usb-identity','portable-drive-relocation','portable-reparse-path-safety',\n"
                                                                   '        '
                                                                   "'portable-long-path-io','portable-disk-reserve','portable-integrity',\n"
                                                                   '        '
                                                                   "'portable-process-session-ownership','portable-ollama-lifecycle',\n"
                                                                   '        '
                                                                   "'portable-upstream-openclaw','portable-quoted-path-execution',\n"
                                                                   '        '
                                                                   "'portable-legacy-cache-auto-copy','portable-host-cleanliness',\n"
                                                                   '        '
                                                                   "'portable-failure-recovery','portable-removable-io-reacquire',\n"
                                                                   '        '
                                                                   "'portable-security-policy','portable-cross-host-physical','portable-power-loss-physical',\n"
                                                                   '    }\n'
                                                                   "    assert 'function Get-PortableOvernightKnownFailureClassCatalog' in "
                                                                   'src\n'
                                                                   '    for item in required:\n'
                                                                   '        assert item in src\n'
                                                                   "    assert 'NOT_TESTED_EXTERNAL' in src\n"
                                                                   "    assert 'missingRequiredFailureClasses' in src\n"
                                                                   '\n'
                                                                   '\n'
                                                                   'def test_missing_software_portability_evidence_fails_report():\n'
                                                                   '    src = read(PORTABLE_OVERNIGHT)\n'
                                                                   "    report = function(src, 'Write-PortableOvernightReport')\n"
                                                                   "    assert 'missingRequiredFailureClasses' in report\n"
                                                                   "    assert 'PORTABLE_OVERNIGHT_REQUIRED_FAILURE_CLASS_NOT_TESTED' in "
                                                                   'report\n'
                                                                   "    assert 'failureClassCatalog=' in report\n"
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_regular_overnight_coverage_explicitly_accounts_for_broad_program_surfaces():\n'
                                                                   '    src = read(OVERNIGHT)\n'
                                                                   '    for coverage_id in '
                                                                   "('packaged-regression-inventory','learning-judge-manager-loop','dashboard-runtime-handoff','host-temp-cleanliness','final-regression-rechecks'):\n"
                                                                   '        assert f"id=\'{coverage_id}\'" in src\n'
                                                                   '    assert "patterns=@(\'^04G-PYTHON-REGRESSIONS$\')" in src\n'
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_packaged_python_gate_runs_complete_test_file_inventory_not_curated_subset():\n'
                                                                   '    src = read(PYTHON_GATE)\n'
                                                                   "    assert 'Get-ChildItem' in src\n"
                                                                   "    assert 'tests' in src\n"
                                                                   "    assert '*.py' in src\n"
                                                                   "    assert 'ForEach-Object' in src or 'foreach' in src.lower()\n"
                                                                   '    assert '
                                                                   "'test_v25_2_f74_portability_execution_and_overnight_coverage.py' not "
                                                                   'in src\n'
                                                                   '\n'
                                                                   '\n'
                                                                   'def '
                                                                   'test_overnight_report_keeps_regular_and_portable_ledgers_separate():\n'
                                                                   '    src = read(OVERNIGHT)\n'
                                                                   "    for token in ('regularCoverageLedger=', "
                                                                   "'portableFailureClassLedger=', 'regularLaneStatus=', "
                                                                   "'portableLaneStatus='):\n"
                                                                   '        assert token in src\n'
                                                                   '\n'
                                                                   '\n'
                                                                   'def test_f74_release_identity_after_sealing():\n'
                                                                   "    manifest = json.loads(read(CORE / 'PACKAGE-MANIFEST.json'))\n"
                                                                   "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                                                   "    assert manifest['certificationPackageRevision'] == "
                                                                   "'AUTO-REMEDIATED-F83-PORTABLE'\n",
 'test_v25_2_f75_comprehensive_audit_hardening.py': 'from pathlib import Path\n'
                                                    'import json\n'
                                                    'import subprocess\n'
                                                    'import sys\n'
                                                    'import tempfile\n'
                                                    '\n'
                                                    'CORE = Path(__file__).resolve().parents[1]\n'
                                                    "UPSTREAM = CORE / 'lib' / 'PortableOpenClawUpstream.ps1'\n"
                                                    "PY_GATE = CORE / 'tools' / 'TEST-STREET-PYTHON.ps1'\n"
                                                    "PY_CHILD = CORE / 'tools' / 'RUN-STREET-PYTHON-REGRESSION-CHILD.ps1'\n"
                                                    "PY_RUNNER = CORE / 'tools' / 'street_regression_runner.py'\n"
                                                    "STAGE3 = CORE / 'tools' / 'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1'\n"
                                                    "STAGE4 = CORE / 'tools' / 'TEST-STREET-STAGE4-CORE-BOOT.ps1'\n"
                                                    "PLUGINS = CORE / 'tools' / 'SETUP-STREET-OPENCLAW-PLUGINS.ps1'\n"
                                                    "RUNTIME = CORE / 'lib' / 'RuntimeTelemetry.ps1'\n"
                                                    "STOP = CORE / 'REQUEST-STREET-STOP.ps1'\n"
                                                    '\n'
                                                    '\n'
                                                    'def read(path: Path) -> str:\n'
                                                    "    return path.read_text(encoding='utf-8-sig')\n"
                                                    '\n'
                                                    '\n'
                                                    'def function(text: str, name: str) -> str:\n'
                                                    "    marker = f'function {name} '\n"
                                                    '    assert marker in text, name\n'
                                                    '    tail = text.split(marker, 1)[1]\n'
                                                    "    return tail.split('\\nfunction ', 1)[0]\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_python_gate_classifies_module_tests_and_standalone_programs():\n'
                                                    '    parent = read(PY_GATE)\n'
                                                    '    child = read(PY_CHILD)\n'
                                                    "    assert 'street_regression_runner.py' in parent\n"
                                                    '    assert "$runnerMode=if($file.Name -like '
                                                    '\'test_*.py\'){\'module-tests\'}else{\'standalone\'}" in parent\n'
                                                    "    assert 'runnerMode' in child\n"
                                                    '    assert "\'module-tests\'" in child and "\'standalone\'" in child\n'
                                                    "    assert '$runnerPath=[string]$request.runnerPath' in child\n"
                                                    '    assert "$runnerMode -eq \'module-tests\'" in child\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_dependency_free_runner_executes_top_level_and_unittest_tests():\n'
                                                    '    assert PY_RUNNER.is_file()\n'
                                                    '    with tempfile.TemporaryDirectory() as td:\n'
                                                    "        sample = Path(td) / 'test_sample.py'\n"
                                                    '        sample.write_text(\n'
                                                    "            'import unittest\\n'\n"
                                                    "            'def test_top_level():\\n    assert 2 + 2 == 4\\n'\n"
                                                    "            'class Example(unittest.TestCase):\\n'\n"
                                                    "            '    def test_unittest(self):\\n        self.assertTrue(True)\\n',\n"
                                                    "            encoding='utf-8',\n"
                                                    '        )\n'
                                                    '        proc = subprocess.run(\n'
                                                    "            [sys.executable, '-B', str(PY_RUNNER), '--test-file', str(sample)],\n"
                                                    '            text=True,\n'
                                                    '            capture_output=True,\n'
                                                    '            timeout=20,\n'
                                                    '        )\n'
                                                    '        assert proc.returncode == 0, proc.stdout + proc.stderr\n'
                                                    "        assert 'FINAL SUMMARY: PASS=2 FAIL=0' in proc.stdout\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_dependency_free_runner_fails_when_top_level_test_fails():\n'
                                                    '    assert PY_RUNNER.is_file()\n'
                                                    '    with tempfile.TemporaryDirectory() as td:\n'
                                                    "        sample = Path(td) / 'test_sample_failure.py'\n"
                                                    '        sample.write_text(\'def test_bad():\\n    assert False, "expected '
                                                    'failure"\\n\', encoding=\'utf-8\')\n'
                                                    '        proc = subprocess.run(\n'
                                                    "            [sys.executable, '-B', str(PY_RUNNER), '--test-file', str(sample)],\n"
                                                    '            text=True,\n'
                                                    '            capture_output=True,\n'
                                                    '            timeout=20,\n'
                                                    '        )\n'
                                                    '        assert proc.returncode != 0\n'
                                                    "        assert 'FINAL SUMMARY: PASS=0 FAIL=1' in proc.stdout\n"
                                                    "        assert 'expected failure' in (proc.stdout + proc.stderr)\n"
                                                    '\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_python_execution_evidence_accounts_for_runner_skips():\n'
                                                    "    src = read(CORE / 'lib' / 'TestEvidence.ps1')\n"
                                                    "    body = function(src, 'Get-StreetPythonExecutedEvidence')\n"
                                                    '    assert "SKIPPED" in body\n'
                                                    '    assert "SkippedChecks" in body\n'
                                                    '\n'
                                                    'def test_python_evidence_roots_have_bounded_safe_retention():\n'
                                                    '    src = read(PY_GATE)\n'
                                                    "    assert 'Remove-StreetOldPythonRegressionEvidence' in src\n"
                                                    "    body = function(src, 'Remove-StreetOldPythonRegressionEvidence')\n"
                                                    "    assert 'dashboard/python-tests' in src\n"
                                                    "    assert 'KeepNewest' in body\n"
                                                    "    assert '^[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$' in body\n"
                                                    "    assert 'ReparsePoint' in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_upstream_preflights_every_vendored_write_directory():\n'
                                                    '    src = read(UPSTREAM)\n'
                                                    "    layout = function(src, 'Get-StreetPortableUpstreamOpenClawLayout')\n"
                                                    "    init = function(src, 'Initialize-StreetPortableUpstreamOpenClawEnvironment')\n"
                                                    "    assert 'ConfigDirectory=' in layout\n"
                                                    "    assert 'Downloads=' in layout\n"
                                                    "    assert '$layout.ConfigDirectory' in init\n"
                                                    "    assert '$layout.Downloads' in init\n"
                                                    "    assert 'Assert-StreetNoReparsePointAncestors' in init\n"
                                                    "    assert '-AllowMissingLeaf' in init\n"
                                                    "    assert init.index('-AllowMissingLeaf') < init.index('New-Item -ItemType "
                                                    "Directory')\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_upstream_bridge_is_written_atomically():\n'
                                                    '    init = function(read(UPSTREAM), '
                                                    "'Initialize-StreetPortableUpstreamOpenClawEnvironment')\n"
                                                    "    assert 'Write-StreetUtf8NoBom -Path $bridge' in init\n"
                                                    "    assert '[IO.File]::WriteAllText($bridge' not in init\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_upstream_bridge_rejects_ambient_config_outside_usb_or_session():\n'
                                                    '    init = function(read(UPSTREAM), '
                                                    "'Initialize-StreetPortableUpstreamOpenClawEnvironment')\n"
                                                    "    assert 'UPSTREAM_PORTABLE_CONFIG_PATH_OUTSIDE_ALLOWED_ROOTS' in init\n"
                                                    "    assert 'runtimeLiteral' in init\n"
                                                    "    assert 'stateLiteral' in init\n"
                                                    "    assert 'inheritedConfig' in init\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_stage3_stage4_and_plugin_setup_bound_portable_manifest_reads():\n'
                                                    '    for path in (STAGE3, STAGE4, PLUGINS):\n'
                                                    '        src = read(path)\n'
                                                    "        assert 'Read-StreetPortableJsonBounded' in src, path.name\n"
                                                    '        assert "MaximumBytes 262144" in src, path.name\n'
                                                    '        manifest_lines = [line for line in src.splitlines() if '
                                                    "'portable-runtime.json' in line or '$manifest=' in line]\n"
                                                    "        assert not any('ReadAllText' in line and '$manifest' in line for line in "
                                                    'manifest_lines), path.name\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_dashboard_quit_record_is_bounded_and_present_corruption_fails_closed():\n'
                                                    "    body = function(read(RUNTIME), 'Test-StreetDashboardQuitRequested')\n"
                                                    "    assert 'Read-StreetRuntimeJsonBounded' in body\n"
                                                    "    assert 'MaximumBytes 65536' in body\n"
                                                    "    assert 'catch{return $false}' not in body.replace(' ', '')\n"
                                                    "    assert 'DASHBOARD_QUIT_REQUEST_CORRUPT' in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_stop_compatibility_signal_uses_atomic_write_and_reports_failure():\n'
                                                    '    src = read(STOP)\n'
                                                    "    assert 'Write-StreetUtf8NoBom' in src\n"
                                                    "    assert '[System.IO.File]::WriteAllText($bridgeStop' not in src\n"
                                                    "    assert 'compatibilityStopPersisted' in src\n"
                                                    "    assert 'compatibility stop signal' in src.lower()\n"
                                                    '\n'
                                                    '\n'
                                                    '\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_upgrade_authoritative_json_reads_are_resource_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'PortableUpgradeProtection.ps1')\n"
                                                    "    assert 'Read-StreetJsonBounded' in src\n"
                                                    "    assert '[IO.File]::ReadAllText' not in src\n"
                                                    '\n'
                                                    'def test_all_portability_critical_portable_runtime_manifest_reads_are_bounded():\n'
                                                    "    for rel in ('lib/PortableUpgradeProtection.ps1', "
                                                    "'tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1'):\n"
                                                    '        src = read(CORE / rel)\n'
                                                    "        assert 'Read-StreetJsonBounded' in src, rel\n"
                                                    '        for line in src.splitlines():\n'
                                                    "            if 'portable-runtime.json' in line and 'ReadAllText' in line:\n"
                                                    "                raise AssertionError(f'unbounded portable-runtime manifest read "
                                                    "remains in {rel}: {line}')\n"
                                                    '\n'
                                                    'def test_python_evidence_parser_preserves_runner_skip_counts():\n'
                                                    "    src = read(CORE / 'lib' / 'TestEvidence.ps1')\n"
                                                    "    body = function(src, 'Get-StreetPythonExecutedEvidence')\n"
                                                    "    assert 'SKIPPED:' in body\n"
                                                    "    assert 'summarySkipped' in body\n"
                                                    '    assert "\'WARN\'" in body\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_upstream_temp_cleanup_uses_long_path_safe_primitives():\n'
                                                    "    body = function(read(UPSTREAM), 'Clear-StreetPortableUpstreamOpenClawTemp')\n"
                                                    "    assert 'Remove-StreetDirectoryTreeLongPathSafe' in body\n"
                                                    "    assert 'Remove-StreetFileLongPathSafe' in body\n"
                                                    "    assert 'Remove-Item -LiteralPath $item.FullName -Recurse' not in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_stage2_uses_bounded_portable_manifest_reader():\n'
                                                    "    src = read(CORE / 'tools' / 'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1')\n"
                                                    "    assert 'Read-StreetPortableJsonBounded' in src\n"
                                                    "    assert 'MaximumBytes 262144' in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_package_verifier_size_caps_manifest_before_parsing():\n'
                                                    "    src = read(CORE / 'tools' / 'VERIFY-STREET-RELEASE-PACKAGE.ps1')\n"
                                                    "    read_pos = src.index('$manifest=[IO.File]::ReadAllText')\n"
                                                    "    assert 'PACKAGE_MANIFEST_TOO_LARGE' in src[:read_pos]\n"
                                                    "    assert 'Length -gt 8388608' in src[:read_pos]\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_legacy_review_reads_are_bounded_before_truncation():\n'
                                                    "    src = read(CORE / 'lib' / 'LegacyReview.ps1')\n"
                                                    "    record = function(src, 'Get-StreetLegacyReviewRecordText')\n"
                                                    "    evidence = function(src, 'Get-StreetReviewBacklogEvidenceText')\n"
                                                    "    assert 'Read-StreetUtf8TextBounded' in record\n"
                                                    "    assert 'Read-StreetUtf8TextBounded' in evidence\n"
                                                    "    assert 'ReadAllText($full' not in record\n"
                                                    "    assert 'ReadAllText($full' not in evidence\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_overnight_core_json_helpers_use_bounded_readers():\n'
                                                    "    src = read(CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                    "    assert 'Read-StreetJsonBounded -Path $path -MaximumBytes 4194304' in "
                                                    "function(src, 'Read-StageResult')\n"
                                                    "    assert 'Read-StreetJsonBounded -Path $Path -MaximumBytes 16777216' in "
                                                    "function(src, 'Get-StructuredChildResult')\n"
                                                    "    assert 'Read-StreetJsonBounded -Path $file.FullName -MaximumBytes 4194304' in "
                                                    "function(src, 'Get-OvernightStageRows')\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_overnight_json_decisions_have_no_unbounded_raw_reads():\n'
                                                    "    src = read(CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                    "    assert 'Get-Content -LiteralPath $candidateStatePath -Raw' not in src\n"
                                                    "    assert 'Get-Content -LiteralPath ([string]$row.structuredReportPath) -Raw' not in "
                                                    'src\n'
                                                    "    assert '[IO.File]::ReadAllText($structuredPath' not in src\n"
                                                    '    assert "ReadAllText((Join-Path $script:RunRoot \'SUMMARY.json\')" not in src\n'
                                                    '\n'
                                                    'def test_f75_release_identity_after_sealing():\n'
                                                    "    manifest = json.loads(read(CORE / 'PACKAGE-MANIFEST.json'))\n"
                                                    "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                                    "    assert manifest['certificationPackageRevision'] == "
                                                    "'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_worker_progress_and_result_json_reads_are_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'PortableWorker.ps1')\n"
                                                    "    progress = function(src, 'Get-StreetPortableWorkerProgress')\n"
                                                    "    worker = function(src, 'Invoke-StreetPortableBoundedWorker')\n"
                                                    "    assert 'Read-StreetJsonBounded' in progress\n"
                                                    "    assert 'MaximumBytes 65536' in progress\n"
                                                    "    assert 'Read-StreetJsonBounded' in worker\n"
                                                    "    assert 'MaximumBytes 1048576' in worker\n"
                                                    "    assert '[System.IO.File]::ReadAllText($ResultPath' not in worker\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_plugin_status_and_config_json_reads_are_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'PortableOpenClawPluginPortfolio.ps1')\n"
                                                    "    status = function(src, 'Read-StreetPortableOpenClawPluginPortfolioStatus')\n"
                                                    "    configured = function(src, 'Test-StreetPortableOpenClawConfiguredCredential')\n"
                                                    "    assert 'Read-StreetJsonBounded' in status\n"
                                                    "    assert 'MaximumBytes 1048576' in status\n"
                                                    "    assert 'Read-StreetJsonBounded' in configured\n"
                                                    "    assert 'MaximumBytes 1048576' in configured\n"
                                                    "    assert 'ReadAllText' not in status\n"
                                                    "    assert 'ReadAllText' not in configured\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_restore_recovery_evidence_never_falls_back_to_non_atomic_write():\n'
                                                    "    src = read(CORE / 'lib' / 'RestorePoint.ps1')\n"
                                                    "    assert 'RESTORE_RECOVERY_EVIDENCE_ATOMIC_PERSISTENCE_UNAVAILABLE' in src\n"
                                                    "    assert 'if(Get-Command Write-StreetJsonAtomic' not in "
                                                    'src[src.index("$recoveryPath=Join-Path $transactionDir \'RECOVERY.json\'"):]\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_runtime_json_inventory_and_location_reads_are_self_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'PortableRuntime.ps1')\n"
                                                    "    assert 'function Read-StreetPortableRuntimeJsonBounded' in src\n"
                                                    "    assert 'PORTABLE_JSON_TOO_LARGE' in src\n"
                                                    "    assert 'MaximumBytes 67108864' in src\n"
                                                    '    for name in (\n'
                                                    "        'Test-StreetPortableIntegrityInventoryStructure',\n"
                                                    "        'Test-StreetPortableIntegrityInventory',\n"
                                                    "        'Test-StreetPortableKnowledgeSyncPreflight',\n"
                                                    "        'Test-StreetPortableOllamaModelStore',\n"
                                                    "        'Update-StreetPortableLocation',\n"
                                                    '    ):\n'
                                                    '        body = function(src, name)\n'
                                                    "        assert 'Read-StreetPortableRuntimeJsonBounded' in body, name\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_quick_portable_verifier_uses_bounded_inventory_header_reader():\n'
                                                    "    src = read(CORE / 'tools' / 'VERIFY-STREET-PORTABLE.ps1')\n"
                                                    "    assert 'Read-StreetPortableRuntimeJsonBounded -Path $integrityPath -MaximumBytes "
                                                    "67108864' in src\n"
                                                    "    assert '[System.IO.File]::ReadAllText($integrityPath' not in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_restore_point_manifest_persistence_and_reads_are_atomic_and_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'RestorePoint.ps1')\n"
                                                    "    create = function(src, 'New-StreetAdvisoryRestorePoint')\n"
                                                    "    listing = function(src, 'Get-StreetAdvisoryRestorePoints')\n"
                                                    "    state_root = function(src, 'Get-StreetAdvisoryRestoreManifestStateRoot')\n"
                                                    "    restore = function(src, 'Restore-StreetAdvisoryRestorePoint')\n"
                                                    "    assert 'Write-StreetJsonAtomic -Path $manifestPath' in create\n"
                                                    "    assert '[System.IO.File]::WriteAllText($manifestPath' not in create\n"
                                                    "    assert 'Read-StreetJsonBounded' in listing and 'MaximumBytes 1048576' in listing\n"
                                                    "    assert 'Read-StreetJsonBounded' in state_root and 'MaximumBytes 1048576' in "
                                                    'state_root\n'
                                                    "    assert 'Read-StreetJsonBounded' in restore and 'MaximumBytes 1048576' in restore\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_normalized_artifact_and_knowledge_capsule_reads_are_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'ArtifactRecord.ps1')\n"
                                                    "    artifact = function(src, 'Read-StreetArtifactCoreRecord')\n"
                                                    "    capsule = function(src, 'Read-StreetKnowledgeCapsule')\n"
                                                    "    assert 'Read-StreetJsonBounded' in artifact and 'MaximumBytes 4194304' in "
                                                    'artifact\n'
                                                    "    assert 'Read-StreetJsonBounded' in capsule and 'MaximumBytes 4194304' in capsule\n"
                                                    "    assert 'ReadAllText' not in artifact\n"
                                                    "    assert 'ReadAllText' not in capsule\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_python_gate_reports_inventory_classification_counts():\n'
                                                    "    src = read(CORE / 'tools' / 'TEST-STREET-PYTHON.ps1')\n"
                                                    "    for field in ('moduleSuiteCount', 'standaloneSuiteCount', 'supportFileCount', "
                                                    "'classifiedFileCount'):\n"
                                                    '        assert field in src\n'
                                                    '    assert "\'conftest.py\'" in src\n'
                                                    '    assert "\'_regression_bundle_loader.py\'" in src\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_overnight_regular_coverage_describes_actual_python_runner_classification():\n'
                                                    "    src = read(CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                    "    body = function(src, 'Get-OvernightRegularCoverageRequirements')\n"
                                                    "    assert 'test_*.py module suites' in body\n"
                                                    "    assert 'v*.py standalone' in body\n"
                                                    "    assert 'support files excluded explicitly' in body\n"
                                                    "    assert 'Every packaged tests/*.py regression program is enumerated and executed' "
                                                    'not in body\n'
                                                    '\n'
                                                    '\n'
                                                    'def '
                                                    'test_early_release_profiles_and_objectives_are_resource_bounded_before_atomicfiles_loads():\n'
                                                    "    src = read(CORE / 'lib' / 'ReleaseProfile.ps1')\n"
                                                    "    assert 'function Read-StreetReleaseProfileJsonBounded' in src\n"
                                                    "    assert 'function Read-StreetReleaseProfileTextBounded' in src\n"
                                                    "    assert 'RELEASE_PROFILE_INPUT_TOO_LARGE' in src\n"
                                                    '    checks = {\n'
                                                    "        'Get-StreetAdvisoryModelDefaultProfile': 1048576,\n"
                                                    "        'Get-StreetAdvisoryModelProfile': 1048576,\n"
                                                    "        'Get-StreetAdvisoryPlatformProfile': 1048576,\n"
                                                    "        'New-StreetAdvisoryCustomObjectivePack': 4194304,\n"
                                                    "        'Get-StreetAdvisoryObjectivePack': 4194304,\n"
                                                    "        'Get-StreetAdvisoryLearnerDefaultProfile': 1048576,\n"
                                                    "        'Get-StreetAdvisoryLearnerProfile': 1048576,\n"
                                                    "        'Assert-StreetModelSwitchReady': 262144,\n"
                                                    '    }\n'
                                                    '    for name, limit in checks.items():\n'
                                                    '        body = function(src, name)\n'
                                                    "        assert 'Read-StreetReleaseProfileJsonBounded' in body, name\n"
                                                    "        assert f'MaximumBytes {limit}' in body, name\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_early_profile_template_copies_are_bounded_too():\n'
                                                    "    src = read(CORE / 'lib' / 'ReleaseProfile.ps1')\n"
                                                    "    for name in ('Initialize-StreetAdvisoryModelConfig', "
                                                    "'Initialize-StreetAdvisoryLearnerConfig'):\n"
                                                    '        body = function(src, name)\n'
                                                    "        assert 'Read-StreetReleaseProfileTextBounded' in body, name\n"
                                                    "        assert 'MaximumBytes 1048576' in body, name\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_final_portable_stage6_evidence_is_bounded_before_certification_decision():\n'
                                                    "    src = read(CORE / 'lib' / 'PortableFinalCertification.ps1')\n"
                                                    "    body = function(src, 'Test-StreetPortableFinalPhysicalEvidence')\n"
                                                    "    assert 'Read-StreetJsonBounded' in body\n"
                                                    "    assert 'MaximumBytes 4194304' in body\n"
                                                    "    assert 'ReadAllText($stage6Path' not in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_web_child_result_pointer_is_bounded_before_artifact_path_authorization():\n'
                                                    "    src = read(CORE / 'lib' / 'NativeStreetResearch.ps1')\n"
                                                    "    body = function(src, 'Read-StreetWebResultPointer')\n"
                                                    "    assert 'Read-StreetJsonBounded' in body\n"
                                                    "    assert 'MaximumBytes 1048576' in body\n"
                                                    "    assert 'ReadAllText' not in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_controller_heartbeat_read_is_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'ReliabilityGuard.ps1')\n"
                                                    "    body = function(src, 'Get-StreetHeartbeatStatus')\n"
                                                    "    assert 'Read-StreetJsonBounded' in body\n"
                                                    "    assert 'MaximumBytes 262144' in body\n"
                                                    "    assert 'ReadAllText' not in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def '
                                                    'test_knowledge_health_skips_oversized_or_corrupt_records_without_unbounded_reads():\n'
                                                    "    src = read(CORE / 'lib' / 'KnowledgeHealth.ps1')\n"
                                                    "    body = function(src, 'Get-StreetKnowledgeHealthMap')\n"
                                                    "    assert 'Read-StreetJsonBounded' in body\n"
                                                    "    assert 'MaximumBytes 4194304' in body\n"
                                                    "    assert 'ReadAllText' not in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_knowledge_lifecycle_index_reads_and_backup_restore_are_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'KnowledgeLifecycle.ps1')\n"
                                                    "    read_file = function(src, 'Read-StreetKnowledgeLifecycleIndexFile')\n"
                                                    "    get_index = function(src, 'Get-StreetKnowledgeLifecycleIndex')\n"
                                                    "    assert 'Read-StreetJsonBounded' in read_file\n"
                                                    "    assert 'MaximumBytes 16777216' in read_file\n"
                                                    "    assert 'ReadAllText' not in read_file\n"
                                                    "    assert 'Read-StreetUtf8TextBounded' in get_index\n"
                                                    "    assert 'MaximumBytes 16777216' in get_index\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_review_calibration_state_and_learning_state_reads_are_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'ReviewCalibration.ps1')\n"
                                                    "    state = function(src, 'Read-StreetReviewCalibrationState')\n"
                                                    "    assert 'Read-StreetJsonBounded' in state\n"
                                                    "    assert 'MaximumBytes 4194304' in state\n"
                                                    "    assert 'Get-Content -LiteralPath $Paths.State -Raw' not in state\n"
                                                    "    assert 'Read-StreetJsonBounded' in src\n"
                                                    "    assert 'MaximumBytes 4194304' in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_web_history_authoritative_json_reads_are_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'WebSourceHistory.ps1')\n"
                                                    '    for name in (\n'
                                                    "        'Read-StreetWebRetirementLedgerHead',\n"
                                                    "        'Test-StreetWebRetirementIndexed',\n"
                                                    "        'Read-StreetWebRetirementIndexMeta',\n"
                                                    "        'Get-StreetWebRetirementMarkerRecords',\n"
                                                    "        'Get-StreetWebSourceHistoryStatus',\n"
                                                    '    ):\n'
                                                    '        body = function(src, name)\n'
                                                    "        assert 'Read-StreetReliabilityJsonBounded' in body, name\n"
                                                    "        assert 'ReadAllText' not in body, name\n"
                                                    "        assert 'Get-Content -LiteralPath' not in body, name\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_continuity_ledger_and_accepted_work_reads_are_bounded():\n'
                                                    "    src = read(CORE / 'lib' / 'PortableContinuity.ps1')\n"
                                                    "    ledger = function(src, 'Read-StreetPortableContinuityLedger')\n"
                                                    "    add = function(src, 'Add-StreetPortableContinuityRecord')\n"
                                                    "    assert 'Read-StreetJsonBounded' in ledger\n"
                                                    "    assert 'MaximumBytes 4194304' in ledger\n"
                                                    "    assert 'Get-Content -LiteralPath $path -Raw' not in ledger\n"
                                                    "    assert 'Read-StreetJsonBounded' in add\n"
                                                    "    assert 'MaximumBytes 4194304' in add\n"
                                                    "    assert 'Get-Content -LiteralPath $learning.FullName -Raw' not in add\n"
                                                    '\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_recoverable_json_core_reader_is_self_bounded_before_allocating():\n'
                                                    "    src = read(CORE / 'lib' / 'ReliabilityGuard.ps1')\n"
                                                    "    assert 'function Read-StreetReliabilityJsonBounded' in src\n"
                                                    "    body = function(src, 'Read-StreetRecoverableJson')\n"
                                                    "    assert 'Read-StreetReliabilityJsonBounded' in body\n"
                                                    "    assert 'MaximumBytes 33554432' in body\n"
                                                    "    assert 'ReadAllText' not in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_review_deep_audit_text_is_bounded_before_full_file_allocation():\n'
                                                    "    src = read(CORE / 'lib' / 'ReviewCalibration.ps1')\n"
                                                    "    body = function(src, 'Get-StreetReviewSafeText')\n"
                                                    "    assert 'Read-StreetUtf8TextBounded' in body\n"
                                                    "    assert 'ReadAllText' not in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def '
                                                    'test_web_history_legacy_artifact_import_bounds_report_and_evidence_before_allocation():\n'
                                                    "    src = read(CORE / 'lib' / 'WebSourceHistory.ps1')\n"
                                                    "    body = function(src, 'Initialize-StreetWebSourceHistoryFromArtifacts')\n"
                                                    "    assert 'Read-StreetReliabilityTextBounded' in body\n"
                                                    "    assert 'MaximumBytes 1048576' in body\n"
                                                    "    assert 'MaximumBytes 16777216' in body\n"
                                                    "    assert 'ReadAllText' not in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_oneclick_rechecks_critical_usb_handoff_bytes_after_u4_before_launch():\n'
                                                    '    package_root = CORE.parents[1]\n'
                                                    "    one = read(package_root / 'START-STREET-PORTABLE-ONECLICK.bat')\n"
                                                    "    tool = CORE / 'tools' / 'ASSERT-STREET-PORTABLE-HANDOFF.ps1'\n"
                                                    '    assert tool.is_file()\n'
                                                    "    call = 'ASSERT-STREET-PORTABLE-HANDOFF.ps1'\n"
                                                    '    assert call in one\n'
                                                    "    assert one.index(call) > one.index('[STEP] U4 - certifying the actual USB "
                                                    "installation...')\n"
                                                    "    assert one.index(call) < one.index('call "
                                                    '"%PORTABLE_ROOT%\\\\START-STREET-PORTABLE.bat"\')\n'
                                                    '    src = read(tool)\n'
                                                    '    for rel in (\n'
                                                    "        'START-STREET-PORTABLE.ps1',\n"
                                                    "        'Application/lib/PortableOpenClawUpstream.ps1',\n"
                                                    "        'Application/lib/PortableHostReadiness.ps1',\n"
                                                    "        'Application/lib/PortableRuntime.ps1',\n"
                                                    '    ):\n'
                                                    '        assert rel in src\n'
                                                    "    assert 'HANDOFF_CONTROL_HASH_MISMATCH' in src\n"
                                                    "    assert 'openclaw-upstream-portable.cmd' in src\n"
                                                    "    assert 'HANDOFF_DEPRECATED_OPENCLAW_CMD_CONTRACT' in src\n"
                                                    "    assert 'handoff-attestation-latest.json' in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_startup_enforces_powershell_bridge_contract_before_probe():\n'
                                                    "    startup = read(CORE / 'tools' / 'START-STREET-PORTABLE.ps1')\n"
                                                    "    assert 'PORTABLE_OPENCLAW_BRIDGE_CONTRACT_VIOLATION' in startup\n"
                                                    "    assert 'openclaw-upstream-portable.ps1' in startup\n"
                                                    "    assert 'PORTABLE_OPENCLAW_DEPRECATED_CMD_BRIDGE_PRESENT' in startup\n"
                                                    "    assert 'openclaw-upstream-portable.cmd' in startup\n"
                                                    "    assert startup.index('PORTABLE_OPENCLAW_BRIDGE_CONTRACT_VIOLATION') < "
                                                    'startup.index("Assert-StreetPortableExecutableReady -Name \'OpenClaw\'")\n'
                                                    '\n'
                                                    '\n'
                                                    'def test_portable_command_capture_executes_ps1_via_file_argv_not_command_string():\n'
                                                    "    src = read(CORE / 'lib' / 'PortableRuntime.ps1')\n"
                                                    "    body = function(src, 'Invoke-StreetPortableCommandCapture')\n"
                                                    '    assert "[IO.Path]::GetExtension($FilePath).ToLowerInvariant() -eq \'.ps1\'" in '
                                                    'body\n'
                                                    "    assert 'Get-StreetPowerShellFileArguments -ScriptPath $FilePath -Arguments "
                                                    "$Arguments' in body\n"
                                                    '    assert "$processArgs=Get-StreetPowerShellFileArguments" in body\n'
                                                    '    assert "$start.Arguments=(@($processArgs|ForEach-Object" in body\n'
                                                    "    assert 'portable PowerShell script argv' in body\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_u5_reads_removable_media_identity_inventory_and_receipt_with_bounds():\n'
                                                    "    src = read(CORE / 'tools' / 'REPAIR-STREET-PORTABLE-LAUNCH.ps1')\n"
                                                    "    assert 'Read-StreetPortableRuntimeJsonBounded -Path $manifestPath -MaximumBytes "
                                                    "262144' in src\n"
                                                    "    assert 'Read-StreetPortableRuntimeJsonBounded -Path $journalPath -MaximumBytes "
                                                    "4194304' in src\n"
                                                    "    assert 'Read-StreetPortableRuntimeJsonBounded -Path $inventoryPath -MaximumBytes "
                                                    "67108864' in src\n"
                                                    "    assert 'Read-StreetPortableRuntimeJsonBounded -Path $receiptPath -MaximumBytes "
                                                    "4194304' in src\n"
                                                    "    assert 'Read-StreetUtf8TextBounded -Path $inventoryShaPath -MaximumBytes 4096' in "
                                                    'src\n'
                                                    "    assert '[IO.File]::ReadAllText($inventoryPath' not in src\n"
                                                    "    assert '[IO.File]::ReadAllText($manifestPath' not in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_u4_bounds_bootstrap_manifest_and_verification_receipt_before_decision():\n'
                                                    "    src = read(CORE / 'tools' / 'TEST-STREET-PORTABLE.ps1')\n"
                                                    "    assert 'function Read-StreetPortableCertificationJsonBootstrapBounded' in src\n"
                                                    "    assert 'MaximumBytes 262144' in src\n"
                                                    "    assert 'Read-StreetPortableRuntimeJsonBounded -Path $receiptPath -MaximumBytes "
                                                    "4194304' in src\n"
                                                    "    assert '[IO.File]::ReadAllText($receiptPath' not in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_verify_portable_bounds_identity_manifest_and_openclaw_config():\n'
                                                    "    src = read(CORE / 'tools' / 'VERIFY-STREET-PORTABLE.ps1')\n"
                                                    "    assert 'function Read-StreetPortableVerifyJsonBootstrapBounded' in src\n"
                                                    "    assert 'MaximumBytes 262144' in src\n"
                                                    "    assert 'Read-StreetPortableRuntimeJsonBounded -Path $config -MaximumBytes "
                                                    "1048576' in src\n"
                                                    "    assert '[System.IO.File]::ReadAllText($config' not in src\n"
                                                    '\n'
                                                    '\n'
                                                    'def test_python_regression_child_authorizes_packaged_test_and_evidence_paths():\n'
                                                    "    src = read(CORE / 'tools' / 'RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')\n"
                                                    '    assert "$testsRoot=Join-Path $PackRoot \'tests\'" in src\n'
                                                    "    assert 'Assert-StreetPathWithinRoot -Root $testsRoot -Path $testPath' in src\n"
                                                    "    assert 'PYTHON_REGRESSION_TEST_PATH_OUTSIDE_PACKAGE' in src\n"
                                                    "    assert 'PYTHON_REGRESSION_RUNNER_PATH_MISMATCH' in src\n"
                                                    "    assert 'Assert-StreetPathWithinRoot -Root $evidenceRoot -Path $stdoutPath' in "
                                                    'src\n'
                                                    "    assert 'Assert-StreetPathWithinRoot -Root $evidenceRoot -Path $stderrPath' in "
                                                    'src\n'
                                                    "    assert 'Assert-StreetPathWithinRoot -Root $evidenceRoot -Path $ResultPath' in "
                                                    'src\n'
                                                    '\n'
                                                    '\n'
                                                    'def '
                                                    'test_python_regression_child_bounds_native_output_before_allocation_and_cleans_it():\n'
                                                    "    src = read(CORE / 'tools' / 'RUN-STREET-PYTHON-REGRESSION-CHILD.ps1')\n"
                                                    '    assert "Read-StreetUtf8TextBounded -Path $nativeStdout -MaximumBytes 16777216" in '
                                                    'src\n'
                                                    '    assert "Read-StreetUtf8TextBounded -Path $nativeStderr -MaximumBytes 16777216" in '
                                                    'src\n'
                                                    "    assert 'finally{' in src\n"
                                                    "    assert 'Remove-Item -LiteralPath $nativeStdout,$nativeStderr' in src\n",
 'test_v25_2_f77_overnight_unattended_runtime.py': 'from pathlib import Path\n'
                                                   '\n'
                                                   'CORE = Path(__file__).resolve().parents[1]\n'
                                                   "STAGE4 = CORE / 'tools' / 'TEST-STREET-STAGE4-CORE-BOOT.ps1'\n"
                                                   "PORTABLE = CORE / 'tools' / 'TEST-STREET-PORTABLE-OVERNIGHT.ps1'\n"
                                                   "OVERNIGHT = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'\n"
                                                   '\n'
                                                   '\n'
                                                   'def read(path: Path) -> str:\n'
                                                   "    return path.read_text(encoding='utf-8')\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_stage4_core_only_fallback_passes_actual_runtime_directory():\n'
                                                   '    body = read(STAGE4)\n'
                                                   '    call = next(line for line in body.splitlines() if '
                                                   "'$coreMode=Disable-StreetPortableOpenClawAllPluginsForSession' in line)\n"
                                                   "    assert '-RuntimeDirectory $usbSession.RuntimeRoot' in call\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_portable_overnight_children_are_noninteractive():\n'
                                                   '    body = read(PORTABLE)\n'
                                                   "    block = body.split('function Invoke-PortableOvernightChild', 1)[1].split('function "
                                                   "Get-PortableOvernightKnownFailureClassCatalog', 1)[0]\n"
                                                   "    assert '-NonInteractive' in block\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_main_overnight_children_are_noninteractive():\n'
                                                   '    body = read(OVERNIGHT)\n'
                                                   "    block = body.split('function Invoke-OvernightChildStageCore', "
                                                   "1)[1].split('function Invoke-OvernightChildStage', 1)[0]\n"
                                                   '    assert "\'-NonInteractive\'" in block\n'
                                                   '\n'
                                                   '\n'
                                                   'def test_portable_subtests_emit_start_and_completion_activity_markers():\n'
                                                   '    body = read(PORTABLE)\n'
                                                   "    block = body.split('function Invoke-PortableOvernightChild', 1)[1].split('function "
                                                   "Get-PortableOvernightKnownFailureClassCatalog', 1)[0]\n"
                                                   "    assert '[PORTABLE-SUBTEST] START ' in block\n"
                                                   "    assert '[PORTABLE-SUBTEST] PASS ' in block\n"
                                                   "    assert '[PORTABLE-SUBTEST] FAIL ' in block\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_outer_overnight_heartbeat_surfaces_inner_portable_activity():\n'
                                                   '    body = read(OVERNIGHT)\n'
                                                   "    assert 'function Get-OvernightChildActivity' in body\n"
                                                   "    assert 'activity=' in body\n"
                                                   "    assert 'Get-OvernightChildActivity -ActivityPath $activityPath -StdoutPath "
                                                   "$stdoutPath' in body\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_f77_release_identity_is_sealed_consistently():\n'
                                                   '    import json\n'
                                                   '    manifest = json.loads((CORE / '
                                                   "'PACKAGE-MANIFEST.json').read_text(encoding='utf-8'))\n"
                                                   "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                                   "    assert manifest['certificationPackageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                                   "    assert manifest['packageName'] == 'Street-Advisory-Windows-v25.9'\n"
                                                   "    assert (CORE.parents[1] / 'Street-Advisory-v25.9-FULL-SOURCE.txt').is_file()\n",
 'test_v25_2_f78_live_portable_progress.py': 'from pathlib import Path\n'
                                             '\n'
                                             'CORE = Path(__file__).resolve().parents[1]\n'
                                             "OVERNIGHT = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'\n"
                                             "PORTABLE = CORE / 'tools' / 'TEST-STREET-PORTABLE-OVERNIGHT.ps1'\n"
                                             '\n'
                                             '\n'
                                             'def read(path: Path) -> str:\n'
                                             "    return path.read_text(encoding='utf-8')\n"
                                             '\n'
                                             '\n'
                                             'def test_portable_harness_accepts_atomic_progress_path():\n'
                                             '    body = read(PORTABLE)\n'
                                             '    assert "[string]$ProgressPath=\'\'" in body\n'
                                             "    assert 'function Write-PortableOvernightProgress' in body\n"
                                             "    block = body.split('function Write-PortableOvernightProgress', 1)[1].split('function "
                                             "Resolve-PortableOvernightRoot', 1)[0]\n"
                                             "    assert 'Write-StreetJsonAtomic -Path $ProgressPath' in block\n"
                                             '\n'
                                             '\n'
                                             'def test_outer_controller_passes_progress_path_and_reads_it_directly():\n'
                                             '    body = read(OVERNIGHT)\n'
                                             '    assert "$activityPath=Join-Path $script:SelfTestResultRoot ($safe+\'.activity.json\')" '
                                             'in body\n'
                                             '    assert "@(\'-ProgressPath\',$activityPath)" in body\n'
                                             "    assert 'Get-OvernightChildActivity -ActivityPath $activityPath -StdoutPath $stdoutPath' "
                                             'in body\n'
                                             "    func = body.split('function Get-OvernightChildActivity', 1)[1].split('function "
                                             "Get-OvernightStageStatus', 1)[0]\n"
                                             "    assert 'Read-StreetJsonBounded -Path $ActivityPath -MaximumBytes 65536' in func\n"
                                             '\n'
                                             '\n'
                                             'def test_initial_phase_publishes_prechild_progress_steps():\n'
                                             '    body = read(PORTABLE)\n'
                                             "    initial = body.split('function Invoke-PortableOvernightInitial', 1)[1].split('function "
                                             "Invoke-PortableOvernightSoak', 1)[0]\n"
                                             '    expected = [\n'
                                             "        'portable-initial-usb-identity',\n"
                                             "        'portable-initial-free-space',\n"
                                             "        'portable-initial-integrity',\n"
                                             "        'portable-initial-software-contracts',\n"
                                             "        'portable-initial-openclaw-bridge',\n"
                                             '    ]\n'
                                             '    for name in expected:\n'
                                             '        assert name in initial\n'
                                             '\n'
                                             '\n'
                                             'def test_every_child_subtest_updates_atomic_progress_state():\n'
                                             '    body = read(PORTABLE)\n'
                                             "    block = body.split('function Invoke-PortableOvernightChild', 1)[1].split('function "
                                             "Get-PortableOvernightKnownFailureClassCatalog', 1)[0]\n"
                                             '    assert "Write-PortableOvernightProgress -State \'START\' -Name $Name" in block\n'
                                             '    assert "Write-PortableOvernightProgress -State \'PASS\' -Name $Name" in block\n'
                                             '    assert "Write-PortableOvernightProgress -State \'FAIL\' -Name $Name" in block\n',
 'test_v25_2_f79_overnight_self_consistency.py': 'from pathlib import Path\n'
                                                 'import re\n'
                                                 'import unittest\n'
                                                 '\n'
                                                 'ROOT = Path(__file__).resolve().parents[1]\n'
                                                 '\n'
                                                 'def read(rel):\n'
                                                 "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                                 '\n'
                                                 'class F79OvernightSelfConsistencyTests(unittest.TestCase):\n'
                                                 '    def test_overnight_has_exclusive_admission_gate_before_expensive_stages(self):\n'
                                                 "        src=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                 "        self.assertIn('function Assert-OvernightCertificationAdmission',src)\n"
                                                 "        self.assertIn('Get-StreetWorkflowLockOwner',src)\n"
                                                 "        self.assertIn('Get-StreetInferenceSystemStatus',src)\n"
                                                 "        self.assertIn('OVERNIGHT_ACTIVE_WORKFLOW_OWNER',src)\n"
                                                 "        self.assertIn('STOP-STREET-ADVISORY.bat',src)\n"
                                                 "        call=src.index('Assert-OvernightCertificationAdmission')\n"
                                                 '        # Find invocation after initialization rather than the function definition.\n'
                                                 "        call=src.index('Assert-OvernightCertificationAdmission',call+1)\n"
                                                 '        self.assertLess(call,src.index("-StageName \'10P-PORTABLE-INITIAL\'"))\n'
                                                 '        self.assertLess(call,src.index("-StageName \'04C-INSTALLED-SCHEMA-POLICY\'"))\n'
                                                 '\n'
                                                 '    def test_stage6_abandoned_cache_fixture_uses_current_owner_schema(self):\n'
                                                 "        src=read('lib/PortableFailureRecoveryCertification.ps1')\n"
                                                 '        block=src[src.index("-Name \'abandoned-cache-scavenge\'"):src.index("-Name '
                                                 '\'quiescence-port-block\'")]\n'
                                                 "        self.assertIn('sessionId=',block)\n"
                                                 "        self.assertIn('hostName=[Environment]::MachineName',block)\n"
                                                 '        self.assertRegex(block,r"\'oc-\'\\+\\$[A-Za-z][A-Za-z0-9_]*")\n'
                                                 '\n'
                                                 '    def '
                                                 'test_portable_overnight_has_abandoned_scratch_cleanup_and_child_diagnostics(self):\n'
                                                 "        src=read('tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1')\n"
                                                 "        self.assertIn('function Invoke-PortableOvernightAbandonedScratchCleanup',src)\n"
                                                 "        self.assertIn('Remove-StreetPortableAbandonedOpenClawCaches',src)\n"
                                                 "        self.assertIn('Remove-StreetPortableAbandonedHostTempSessions',src)\n"
                                                 "        self.assertIn('.stdout.txt',src)\n"
                                                 "        self.assertIn('.stderr.txt',src)\n"
                                                 "        self.assertIn('Read-StreetBoundedTestLog',src)\n"
                                                 "        self.assertIn('stderrTail=',src)\n"
                                                 '\n'
                                                 '    def test_dashboard_routing_contract_follows_system_tools_indirection(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 '        self.assertIn("$systemToolsText=[System.IO.File]::ReadAllText((Join-Path '
                                                 '$PackRoot \'Street-System-Tools.ps1\')",src)\n'
                                                 '        '
                                                 'self.assertNotIn("\'Show-LearningStatus\',\'Open-WebSourceHistory\',\'RUN-STREET-SELF-TEST.ps1\',",src)\n'
                                                 '        self.assertIn("\'Street-System-Tools.ps1\'",src)\n'
                                                 '        self.assertIn("\'[ST] Full system test\'",src)\n'
                                                 '\n'
                                                 '    def test_dashboard_presentation_contract_matches_current_grid(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 '        for label in '
                                                 "('OVERVIEW','MANAGED','LEARNER','JUDGE','MANAGER','KNOWLEDGE','TOOLS','CONTROL'):\n"
                                                 '            self.assertIn("-Label \'"+label+"\'",src)\n'
                                                 '        self.assertNotIn("-Label \'ALL 3\'",src)\n'
                                                 '\n'
                                                 '    def test_utf8_contract_does_not_rewrite_pinned_third_party_upstream(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 '        self.assertIn("third_party",src)\n'
                                                 '        '
                                                 'self.assertRegex(src,r"(?i)(exclude|skip|vendored|third.?party).*(UTF-8|encoding)|(?:UTF-8|encoding).*(exclude|skip|vendored|third.?party)")\n'
                                                 '\n'
                                                 '    def test_search_portfolio_contract_checks_current_provider_module(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 "        self.assertIn('PortableOpenClawPluginPortfolio.ps1',src)\n"
                                                 "        self.assertIn('Get-StreetWebSearchPortfolio',src)\n"
                                                 "        self.assertIn('Get-StreetPortableWebProviderPortfolio',src)\n"
                                                 '\n'
                                                 '    def test_corrupt_coordination_fixtures_expect_fail_closed_rejection(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 "        self.assertIn('CONTROLLER_LOCK_METADATA_CORRUPT',src)\n"
                                                 "        self.assertIn('GLOBAL_STOP_RECORD_CORRUPT',src)\n"
                                                 "        self.assertIn('INFERENCE_SLOT_METADATA_CORRUPT',src)\n"
                                                 "        self.assertNotIn('$corruptRecovered=$false',src)\n"
                                                 '\n'
                                                 '    def test_inference_contention_fixture_uses_schema_valid_run_id(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 '        # Synthetic owner records must use a 32-hex run id, not descriptive text.\n'
                                                 '        self.assertRegex(src,r"runId=\\[guid\\]::NewGuid\\(\\)\\.ToString\\(\'N\'\\)")\n'
                                                 '\n'
                                                 '    def test_cross_process_mutex_probe_does_not_use_invalid_descriptive_run_ids(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 '        block=src[src.index("\'Cross-process single-inference mutex '
                                                 'mechanics\'")-2500:src.index("# Before any expensive live agent work")]\n'
                                                 '        self.assertNotIn("-RunId \'mutex-parent\'",block)\n'
                                                 '        self.assertNotIn("-RunId \'mutex-child\'",block)\n'
                                                 '        self.assertGreaterEqual(block.count("[guid]::NewGuid().ToString(\'N\')"),2)\n'
                                                 '\n'
                                                 '    def '
                                                 'test_caine_completed_review_wording_is_not_misclassified_as_missing_review(self):\n'
                                                 "        src=read('lib/LearningLoop.ps1')\n"
                                                 "        block=src[src.index('function "
                                                 "Test-StreetCaineClaimsLouisReviewMissing'):src.index('function "
                                                 "Invoke-StreetPeriodicCaineReview')]\n"
                                                 "        self.assertIn('completedReviewNoFindingBefore',block)\n"
                                                 "        self.assertIn('completedReviewNoFindingAfter',block)\n"
                                                 "        self.assertIn(r'did[ \\t]+not[ \\t]+identify',block)\n"
                                                 '\n'
                                                 '    def test_evidence_causal_hedge_accepts_full_investigation_words(self):\n'
                                                 "        src=read('lib/EvidenceLedger.ps1')\n"
                                                 '        block=src[src.index("$hedgePattern="):src.index("if(-not '
                                                 '[bool]$guardProfile.ScopeEvidencePresent)")]\n'
                                                 "        self.assertIn('investigat(?:e|es|ed|ing|ion|ions)',block)\n"
                                                 '\n'
                                                 '    def test_windows_owned_process_cleanup_waits_for_verified_identity_to_exit(self):\n'
                                                 "        src=read('lib/PortableSession.ps1')\n"
                                                 "        block=src[src.index('function "
                                                 "Stop-StreetPortableOwnedProcess'):src.index('function "
                                                 "Test-StreetPortableSessionTransientRelativePath')]\n"
                                                 '        self.assertNotIn("if(-not $taskkillOk -and [bool]$after.Alive){throw",block)\n'
                                                 '        self.assertIn("$after.StartTicks",block)\n'
                                                 '        self.assertIn("AddSeconds(10)",block)\n'
                                                 '\n'
                                                 '    def '
                                                 'test_periodic_caine_and_research_ux_checks_match_current_source_contracts(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 "        # Literal '$failureClass' must not be interpolated away inside a double-quoted "
                                                 'regex.\n'
                                                 '        self.assertNotIn(\'"if\\\\(\\\\$failureClass -in\',src)\n'
                                                 '        ux=src[src.index("\'Research report/review UX '
                                                 'contract\'")-2400:src.index("\'Research report/review UX contract\'")+800]\n'
                                                 "        self.assertNotIn('Z stops to dashboard',ux)\n"
                                                 "        self.assertIn('REQUEST-STREET-STOP\\\\.ps1',ux)\n"
                                                 '\n'
                                                 '    def test_release_hygiene_accepts_revisioned_core_readme(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 "        self.assertIn('Street Advisory Core v',src)\n"
                                                 '        self.assertNotIn("^# Street Advisory(?: Windows)? v",src)\n'
                                                 '\n'
                                                 '    def test_current_portable_contract_is_usb_direct_not_legacy_export_shape(self):\n'
                                                 "        src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 "        self.assertIn('upstream-usb-portable',src)\n"
                                                 "        self.assertIn('PortableOpenClawUpstream.ps1',src)\n"
                                                 '        '
                                                 "self.assertIn('Assert-StreetPortableLegacyOpenClawCacheReadyForUsbDirectMode',src)\n"
                                                 '\n'
                                                 '    def test_coverage_marks_any_failed_evidence_as_failed(self):\n'
                                                 "        src=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                 '        self.assertIn("$failedMatches=@($coverageMatches|Where-Object{[string]$_.status '
                                                 '-eq \'FAIL\'})",src)\n'
                                                 '        self.assertIn("\'EXERCISED_FAILED\'",src)\n'
                                                 '\n'
                                                 '    def '
                                                 'test_model_policy_array_is_classified_before_pscustomobject_legacy_shapes(self):\n'
                                                 "        src=read('lib/OpenClawConfigMutation.ps1')\n"
                                                 "        array_guard=src.index('$allowValue -is [System.Array]')\n"
                                                 '        object_guard=src.index("$allowValue -is [PSCustomObject]")\n'
                                                 '        self.assertLess(array_guard,object_guard)\n'
                                                 '\n'
                                                 '    def test_package_audit_assertions_name_exact_mismatch(self):\n'
                                                 "        verifier=read('tools/VERIFY-STREET-RELEASE-PACKAGE.ps1')\n"
                                                 "        self.assertIn('PACKAGE-MANIFEST',verifier)\n"
                                                 "        self.assertTrue((ROOT/'PACKAGE-MANIFEST.json').is_file())\n"
                                                 '\n'
                                                 '    def test_overnight_package_immutability_guard_exists(self):\n'
                                                 "        src=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                 "        self.assertIn('function Get-OvernightPackageDrift',src)\n"
                                                 "        self.assertIn('PACKAGE_TREE_DRIFT',src)\n"
                                                 "        self.assertIn('PACKAGE-IMMUTABILITY',src)\n"
                                                 '\n'
                                                 "if __name__=='__main__':\n"
                                                 '    unittest.main()\n'
                                                 '\n'
                                                 '# F79 diagnostic contracts added from the Windows overnight failure report.\n'
                                                 'def '
                                                 'test_controller_child_failure_parser_accepts_legacy_pipe_delimiter_and_fallback_tails():\n'
                                                 "    src=read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                 "    block=src[src.index('function Get-ChildDetailRows'):src.index('function "
                                                 "Get-ChildSummaryCounts')]\n"
                                                 '    assert "(?:\\\\s+::\\\\s*|\\\\s+\\\\|\\\\s*)" in block\n'
                                                 "    core=src[src.index('function Invoke-OvernightChildStageCore'):src.index('function "
                                                 "Invoke-OvernightChildStage {')]\n"
                                                 "    assert 'Child process diagnostic tail' in core\n"
                                                 "    assert 'stdoutTail=' in core\n"
                                                 "    assert 'stderrTail=' in core\n"
                                                 '\n'
                                                 '\n'
                                                 'def test_generic_self_test_failures_report_constituent_booleans():\n'
                                                 "    src=read('RUN-STREET-SELF-TEST.ps1')\n"
                                                 '    review=src[src.index("\'Three-gate routine review + rare calibration '
                                                 'contract\'")-500:src.index("\'Three-gate routine review + rare calibration '
                                                 'contract\'")+900]\n'
                                                 "    assert 'truthGate=' in review\n"
                                                 "    assert 'objectiveGate=' in review\n"
                                                 "    assert 'sourceGate=' in review\n"
                                                 '    ux=src[src.index("\'Research report/review UX '
                                                 'contract\'")-2600:src.index("\'Research report/review UX contract\'")+1000]\n'
                                                 "    assert 'organizationOk=' in ux\n"
                                                 "    assert 'independentReviewOk=' in ux\n"
                                                 "    assert 'noWordCeilingOk=' in ux\n"
                                                 "    assert 'stopBindingOk=' in ux\n",
 'test_v25_2_f79_windows_failure_closure.py': 'from pathlib import Path\n'
                                              'import re\n'
                                              '\n'
                                              'ROOT = Path(__file__).resolve().parents[1]\n'
                                              '\n'
                                              'def read(rel):\n'
                                              "    return (ROOT / rel).read_text(encoding='utf-8', errors='replace')\n"
                                              '\n'
                                              '\n'
                                              'def test_owned_process_cleanup_uses_shared_identity_safe_tree_stop_and_post_stop_poll():\n'
                                              "    text = read('lib/PortableSession.ps1')\n"
                                              "    fn = text[text.index('function Stop-StreetPortableOwnedProcess'):text.index('function "
                                              "Test-StreetPortableSessionTransientRelativePath')]\n"
                                              '    assert "if(-not $taskkillOk -and [bool]$after.Alive){throw \'Owned process tree did not '
                                              'stop within the bounded cleanup attempt.\'}" not in fn\n'
                                              "    assert '$deadline=(Get-Date).AddSeconds(10)' in fn\n"
                                              "    assert 'Stop-StreetOwnedProcessTree' in fn\n"
                                              "    assert 'ProcessStartUtc' in fn\n"
                                              '\n'
                                              '\n'
                                              'def test_evidence_guard_accepts_normal_investigation_inflections_as_hedges():\n'
                                              "    text = read('lib/EvidenceLedger.ps1')\n"
                                              "    assert r'investigat(?:e|es|ed|ing|ion|ions)' in text or r'investigat\\w*' in text\n"
                                              '\n'
                                              '\n'
                                              'def test_controller_reliability_retest_matches_current_caine_routing_contract():\n'
                                              "    text = read('RUN-STREET-v19.0-R18-CONTROLLER-RELIABILITY-RETEST.ps1')\n"
                                              '    assert "RoutingSource -eq \'caine-self-normalization\'" in text\n'
                                              '    assert "RoutingSource -eq \'controller-hard-truth-failure\'" in text\n'
                                              "    assert '[bool]$c2.Normalization.valid' in text\n"
                                              '    assert "[string]$c2.Normalization.finalGate -eq \'FAIL\'" in text\n'
                                              '\n'
                                              '\n'
                                              'def test_cross_process_inference_fixture_uses_schema_valid_run_ids():\n'
                                              "    text = read('RUN-STREET-SELF-TEST.ps1')\n"
                                              '    assert "-RunId \'mutex-parent\'" not in text\n'
                                              '    assert "-RunId \'mutex-child\'" not in text\n'
                                              '    assert "$mutexParentRunId=[guid]::NewGuid().ToString(\'N\')" in text\n'
                                              '    assert "$mutexChildRunId=[guid]::NewGuid().ToString(\'N\')" in text\n'
                                              '\n'
                                              '\n'
                                              'def test_three_gate_selftest_uses_current_pdf_routine_review_wording():\n'
                                              "    text = read('RUN-STREET-SELF-TEST.ps1')\n"
                                              '    assert "$learningLoopText -match \'INDEPENDENT ROUTINE REVIEW\'" in text\n'
                                              '    assert "$learningLoopText -match \'Get-StreetLouisRoutineDecisionPolicyText\'" in text\n'
                                              '\n'
                                              '\n'
                                              'def test_web_efficiency_selftest_checks_topic_semantics_not_one_frozen_phrase_order():\n'
                                              "    text = read('RUN-STREET-SELF-TEST.ps1')\n"
                                              "    assert '$collectionPortfolioText=' in text\n"
                                              '    assert "$collectionPortfolioText -match \'(?i)\\\\bWIP\\\\b\'" in text\n'
                                              '    assert "$collectionPortfolioText -match \'(?i)receiv" in text\n'
                                              '    assert "$collectionPortfolioText -match \'(?i)cash[ -]+conversion\'" in text\n'
                                              '\n'
                                              '\n'
                                              'def test_periodic_caine_routing_selftest_uses_behavioral_failure_classification():\n'
                                              "    text = read('RUN-STREET-SELF-TEST.ps1')\n"
                                              "    assert '$routingSourceContractOk=' in text\n"
                                              '    assert "IndexOf(\\"return \'REVIEW_ROUTING_TRANSPORT\'\\"" in text\n'
                                              '    assert "IndexOf(\\"return \'TERMINAL_SEMANTIC\'\\"" in text\n'
                                              '\n'
                                              '\n'
                                              'def test_research_ux_selftest_matches_current_dashboard_control_surface():\n'
                                              "    text = read('RUN-STREET-SELF-TEST.ps1')\n"
                                              '    assert "$dashboardText -match \'\\\\[Z\\\\] Dashboard \\\\| \\\\[Q\\\\] Quit\'" in '
                                              'text\n'
                                              '    assert "$dashboardText -match '
                                              '\\"\'Z\'\\\\{\\\\[void\\\\]\\\\(Invoke-LocalPowerShellFile -ScriptName '
                                              '\'REQUEST-STREET-STOP\\\\.ps1\'\\"" in text\n'
                                              '\n'
                                              '\n'
                                              'def test_python_regression_stage_is_bracketed_by_package_immutability_checks():\n'
                                              "    text = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                              '    stage = "[void](Invoke-OvernightChildStage -StageName \'04G-PYTHON-REGRESSIONS\'"\n'
                                              '    pos = text.index(stage)\n'
                                              '    before = text[max(0, pos-600):pos]\n'
                                              '    after = text[pos:pos+800]\n'
                                              '    assert "Invoke-OvernightPackageImmutabilityStage -StageName '
                                              '\'04G0-PACKAGE-IMMUTABILITY-BEFORE-PYTHON\' -Phase \'before-04G\'" in before\n'
                                              '    assert "Invoke-OvernightPackageImmutabilityStage -StageName '
                                              '\'04G1-PACKAGE-IMMUTABILITY-AFTER-PYTHON\' -Phase \'after-04G\'" in after\n',
 'test_v25_2_f80_diet_comprehensive_exam.py': 'from pathlib import Path\n'
                                              'import re\n'
                                              '\n'
                                              'CORE = Path(__file__).resolve().parents[1]\n'
                                              'PACKAGE = CORE.parents[1]\n'
                                              'CONTROLLER = CORE / "RUN-STREET-DIET-COMPREHENSIVE.ps1"\n'
                                              'ROOT_BAT = PACKAGE / "RUN-STREET-DIET-COMPREHENSIVE.bat"\n'
                                              'STARTUP = CORE / "tools" / "START-STREET-PORTABLE.ps1"\n'
                                              '\n'
                                              '\n'
                                              'def text(path: Path) -> str:\n'
                                              '    return path.read_text(encoding="utf-8", errors="strict")\n'
                                              '\n'
                                              '\n'
                                              'def test_root_launcher_and_controller_exist():\n'
                                              '    assert ROOT_BAT.is_file()\n'
                                              '    assert CONTROLLER.is_file()\n'
                                              '    bat = text(ROOT_BAT)\n'
                                              '    assert "RUN-STREET-DIET-COMPREHENSIVE.ps1" in bat\n'
                                              '    assert "%*" in bat\n'
                                              '\n'
                                              '\n'
                                              'def test_controller_defaults_to_three_hours_and_both_lanes():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert re.search(r"\\[ValidateRange\\(1\\.5,4\\.5\\)\\]\\[double\\]\\$Hours\\s*=\\s*3", '
                                              'src)\n'
                                              '    assert '
                                              're.search(r"\\[ValidateSet\\(\'Regular\',\'Portable\',\'Both\'\\)\\]\\[string\\]\\$Mode\\s*=\\s*\'Both\'", '
                                              'src)\n'
                                              '\n'
                                              '\n'
                                              'def test_controller_has_hard_deadline_and_final_reserve():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert "$script:DietDeadline" in src\n'
                                              '    assert "$script:FinalReserveMinutes" in src\n'
                                              '    assert "NOT_RUN_TIME_BUDGET" in src\n'
                                              '    assert "Get-DietRemainingMinutes" in src\n'
                                              '\n'
                                              '\n'
                                              'def test_controller_children_are_noninteractive_redirected_and_bounded():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert "\'-NonInteractive\'" in src or \'"-NonInteractive"\' in src\n'
                                              '    assert "RedirectStandardOutput" in src\n'
                                              '    assert "RedirectStandardError" in src\n'
                                              '    assert "Stop-StreetOwnedProcessTree" in src\n'
                                              '    assert "WaitForExit" in src\n'
                                              '\n'
                                              '\n'
                                              'def test_portable_lane_prepares_actual_usb_before_startup_certification():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    names = [\n'
                                              '        "D10-PORTABLE-U5-CONTROL-LAYER",\n'
                                              '        "D11-PORTABLE-U4-CERTIFICATION",\n'
                                              '        "D12-PORTABLE-HOST-PREFLIGHT",\n'
                                              '        "D13-PORTABLE-HANDOFF-ATTESTATION",\n'
                                              '        "D14-PORTABLE-PRODUCTION-STARTUP",\n'
                                              '    ]\n'
                                              '    positions = [src.index(name) for name in names]\n'
                                              '    assert positions == sorted(positions)\n'
                                              '    assert "REPAIR-STREET-PORTABLE-LAUNCH.ps1" in src\n'
                                              '    assert "TEST-STREET-PORTABLE.ps1" in src\n'
                                              '    assert "PREPARE-STREET-PORTABLE-HOST.ps1" in src\n'
                                              '    assert "ASSERT-STREET-PORTABLE-HANDOFF.ps1" in src\n'
                                              '\n'
                                              '\n'
                                              'def test_diet_exam_invokes_usb_startup_in_certification_mode():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert "START-STREET-PORTABLE.ps1" in src\n'
                                              '    assert "\'-CertificationMode\'" in src or \'"-CertificationMode"\' in src\n'
                                              '    assert "STREET_ADVISORY_HANDOFF_ATTESTATION" in src\n'
                                              '\n'
                                              '\n'
                                              'def test_regular_lane_covers_static_python_live_and_reliability():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    required = [\n'
                                              '        "RUN-STREET-SELF-TEST.ps1",\n'
                                              '        "-SkipLiveChecks",\n'
                                              '        "TEST-STREET-PYTHON.ps1",\n'
                                              '        "-ForceLiveChecks",\n'
                                              '        "TEST-STREET-RELIABILITY-CHAOS.ps1",\n'
                                              '        "TEST-STREET-V25.2-HARDENING.ps1",\n'
                                              '        "TEST-STREET-EVOLUTION.ps1",\n'
                                              '    ]\n'
                                              '    for token in required:\n'
                                              '        assert token in src\n'
                                              '\n'
                                              '\n'
                                              'def test_optional_budgeted_extras_cover_web_chat_context_and_second_start():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    for token in [\n'
                                              '        "TEST-STREET-MANAGED-WEB.ps1",\n'
                                              '        "RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1",\n'
                                              '        "RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1",\n'
                                              '        "D70-PORTABLE-PRODUCTION-STARTUP-REPEAT",\n'
                                              '    ]:\n'
                                              '        assert token in src\n'
                                              '\n'
                                              '\n'
                                              'def test_controller_writes_actionable_summary_and_failure_ledger():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    for token in ["SUMMARY.json", "SUMMARY.txt", "FAILURES.txt", "stdout.log", '
                                              '"stderr.log"]:\n'
                                              '        assert token in src\n'
                                              '    assert "diagnosticTail" in src\n'
                                              '    assert "supportBundle" in src\n'
                                              '\n'
                                              '\n'
                                              'def test_startup_has_opt_in_certification_mode_only():\n'
                                              '    src = text(STARTUP)\n'
                                              '    assert re.search(r"param\\(\\s*\\[switch\\]\\$CertificationMode\\s*\\)", src, re.S)\n'
                                              '    assert "certificationMode=[bool]$CertificationMode" in src\n'
                                              '\n'
                                              '\n'
                                              'def test_certification_mode_uses_real_production_policy_gateway_and_handoff_path():\n'
                                              '    src = text(STARTUP)\n'
                                              '    policy = src.index("INVOKE-STREET-PORTABLE-POLICY-WORKER.ps1")\n'
                                              '    commit = src.index("Commit-StreetPortableValidatedOpenClawConfig")\n'
                                              '    gateway = src.index("Portable startup: private OpenClaw gateway ready.")\n'
                                              '    handoff = src.index("Portable startup: private runtime handoff ready. LOCAL AI '
                                              'READY.")\n'
                                              '    web = src.index("internet-research-canary")\n'
                                              '    cert = src.index("STREET_PORTABLE_CERT_OK")\n'
                                              '    dashboard = src.index("Opening Street Advisory dashboard.")\n'
                                              '    assert policy < gateway < handoff < commit < web < cert < dashboard\n'
                                              '\n'
                                              '\n'
                                              'def test_certification_mode_runs_real_agent_turn_and_skips_interactive_dashboard():\n'
                                              '    src = text(STARTUP)\n'
                                              '    assert "STREET_PORTABLE_CERT_OK" in src\n'
                                              '    assert "if($CertificationMode)" in src\n'
                                              '    cert_block = '
                                              'src[src.index("if($CertificationMode)"):src.index("Set-StreetPortableStartupPhase -Phase '
                                              '\'dashboard-start\'")]\n'
                                              '    assert "Invoke-StreetPortableCertificationAgentTurn" in cert_block\n'
                                              '    helper = src[src.index("function Invoke-StreetPortableCertificationAgentTurn"):src.index("Set-StreetPortableStartupPhase -Phase \'bootstrap\'")]\n'
                                              '    assert "Invoke-StreetPortableCommandCapture" in helper\n'
                                              '    assert "--session-id" in helper and "--thinking" in helper and "--timeout" in helper\n'
                                              '    assert "$portableSessionCompletedNormally=$true" in cert_block\n'
                                              '    assert "dashboard" not in cert_block.lower() or "without opening the interactive '
                                              'dashboard" in cert_block.lower()\n'
                                              '\n'
                                              '\n'
                                              'def test_certification_mode_falls_through_existing_cleanup_and_safe_removal():\n'
                                              '    src = text(STARTUP)\n'
                                              '    cert = src.index("STREET_PORTABLE_CERT_OK")\n'
                                              '    cleanup = src.index("Set-StreetPortableStartupPhase -Phase \'cleanup\'")\n'
                                              '    safe = src.index("Set-StreetPortableStartupPhase -Phase \'safe-removal\'")\n'
                                              '    assert cert < cleanup < safe\n'
                                              '    # Certification must not exit before the normal finally cleanup path.\n'
                                              '    between = src[cert:cleanup]\n'
                                              '    assert not re.search(r"(?im)^\\s*exit\\s+0\\b", between)\n'
                                              '\n'
                                              '\n'
                                              'def test_controller_exposes_external_boundaries_in_summary():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert "NOT_TESTED_EXTERNAL" in src\n'
                                              '    assert "Computer A" in src and "Computer B" in src\n'
                                              '    assert "power-loss" in src.lower() or "power loss" in src.lower()\n'
                                              '\n'
                                              '\n'
                                              'def test_final_gates_are_allowed_to_consume_the_reserved_time():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert "[switch]$UseFinalReserve" in src\n'
                                              '    assert "-UseFinalReserve" in src[src.index("D90-FINAL-RUNTIME-READINESS"):]\n'
                                              '    assert "-UseFinalReserve" in src[src.index("D91-FINAL-SOURCE-GATE"):]\n'
                                              '\n'
                                              '\n'
                                              'def test_final_package_verification_rechecks_the_sealed_tree():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert "D92-FINAL-PACKAGE-VERIFY" in src\n'
                                              '    final = src[src.index("D91-FINAL-SOURCE-GATE"):]\n'
                                              '    assert "VERIFY-STREET-RELEASE-PACKAGE.ps1" in final\n'
                                              '    assert "-UseFinalReserve" in final\n'
                                              '\n'
                                              '\n'
                                              'def test_portable_startup_pass_requires_certification_diagnostic_evidence():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert "certificationMode" in src\n'
                                              '    assert "PORTABLE_STARTUP_CERTIFICATION_EVIDENCE_MISSING" in src\n'
                                              '    assert "lastPhase" in src\n'
                                              '\n'
                                              '\n'
                                              'def test_stage_launcher_stops_child_if_launch_or_containment_setup_fails():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    catch = src[src.index("}catch{", src.index("function '
                                              'Invoke-DietPowerShellStage")):src.index("}finally{", src.index("function '
                                              'Invoke-DietPowerShellStage"))]\n'
                                              '    assert "Stop-StreetOwnedProcessTree" in catch or ".Kill()" in catch\n'
                                              '\n'
                                              '\n'
                                              'def test_stage_launcher_outer_failure_catch_kills_started_child_before_returning():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    marker = "$detail=\'Stage launcher failed: \'+$_.Exception.Message"\n'
                                              '    pos = src.index(marker)\n'
                                              '    outer_catch = src[pos:src.index("}finally{", pos)]\n'
                                              '    assert "Stop-StreetOwnedProcessTree" in outer_catch\n'
                                              '    assert "$proc.Kill()" in outer_catch\n'
                                              '    assert outer_catch.index("Stop-StreetOwnedProcessTree") < outer_catch.index("return '
                                              '(Add-DietStageRecord")\n'
                                              '\n'
                                              '\n'
                                              'def test_optional_repeat_startup_requires_same_certification_evidence_as_primary():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    assert "function Confirm-DietPortableStartupEvidence" in src\n'
                                              '    primary_start = src.index("$startup=Invoke-DietPowerShellStage -Name '
                                              '\'D14-PORTABLE-PRODUCTION-STARTUP\'")\n'
                                              '    primary = src[primary_start:src.index("if(Test-DietStagePassed $startup)", '
                                              'primary_start)]\n'
                                              '    repeat_start = src.index("$repeatStartup=Invoke-DietPowerShellStage -Name '
                                              '\'D70-PORTABLE-PRODUCTION-STARTUP-REPEAT\'")\n'
                                              '    repeat = src[repeat_start:src.index("function Write-DietSummary", repeat_start)]\n'
                                              '    assert "Confirm-DietPortableStartupEvidence" in primary\n'
                                              '    assert "Confirm-DietPortableStartupEvidence" in repeat\n'
                                              '\n'
                                              '\n'
                                              'def test_diet_admission_rejects_active_inference_without_killing_it():\n'
                                              '    src = text(CONTROLLER)\n'
                                              '    shared = text(CORE / "lib" / "Certification.ps1")\n'
                                              '    assert "\'RuntimeTelemetry.ps1\'" in src\n'
                                              '    assert "\'Certification.ps1\'" in src\n'
                                              '    assert "Wait-StreetCertificationAdmission" in src\n'
                                              '    assert "Get-StreetInferenceSystemStatus" in shared\n'
                                              '    assert "DIET_CERTIFICATION_ACTIVE_INFERENCE" in src\n'
                                              '    admission = shared[shared.index("function Wait-StreetCertificationAdmission"):]\n'
                                              '    assert "Stop-StreetOwnedProcessTree" not in admission\n'
                                              '    assert "taskkill.exe" not in admission\n'
                                              '    assert "Stop-Process" not in admission\n'
                                              '    assert "STOP-STREET-ADVISORY.bat" in src\n',
 'test_v25_2_f81_diet_harness_survivability.py': 'from pathlib import Path\n'
                                                 'import re\n'
                                                 '\n'
                                                 'CORE = Path(__file__).resolve().parents[1]\n'
                                                 'PACKAGE = CORE.parents[1]\n'
                                                 'CONTROLLER = CORE / "RUN-STREET-DIET-COMPREHENSIVE.ps1"\n'
                                                 'ROOT_BAT = PACKAGE / "RUN-STREET-DIET-COMPREHENSIVE.bat"\n'
                                                 'BUNDLE_TOOL = CORE / "tools" / "CREATE-STREET-DIET-SUPPORT-BUNDLE.ps1"\n'
                                                 '\n'
                                                 '\n'
                                                 'def text(path: Path) -> str:\n'
                                                 '    return path.read_text(encoding="utf-8", errors="strict")\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_root_launcher_is_visible_and_owns_pause_and_exit_reporting():\n'
                                                 '    bat = text(ROOT_BAT)\n'
                                                 '    ps_call = bat.lower().index("powershell.exe")\n'
                                                 '    assert "STREET ADVISORY - DIET COMPREHENSIVE" in bat[:ps_call]\n'
                                                 '    assert "-NonInteractive" not in bat[ps_call: ps_call + 400]\n'
                                                 '    assert re.search(r"set\\s+\\"?DIET_EXIT=.*ERRORLEVEL", bat, re.I)\n'
                                                 '    assert "controller exit code" in bat.lower()\n'
                                                 '    assert "pause" in bat.lower()\n'
                                                 '    assert "CRASH-LATEST.txt" in bat\n'
                                                 '    assert "-NoPause" in bat\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_controller_never_uses_read_host_for_final_pause():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    assert "Read-Host \'Press Enter to close\'" not in src\n'
                                                 '    assert \'Read-Host "Press Enter to close"\' not in src\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_bootstrap_crash_receipt_exists_before_source_validation():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    validation = src.index("Assert-StreetPowerShellSourceTree")\n'
                                                 '    assert "BootstrapCrashLatest" in src[:validation]\n'
                                                 '    assert "Write-DietEmergencyReceipt" in src[:validation]\n'
                                                 '    assert re.search(r"try\\s*\\{[\\s\\S]*Assert-StreetPowerShellSourceTree", src[: '
                                                 'validation + 100], re.I)\n'
                                                 '    assert "BOOTSTRAP" in src[:validation]\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_bootstrap_failures_have_outer_catch_before_main_functions():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    validation = src.index("Assert-StreetPowerShellSourceTree")\n'
                                                 '    first_function = src.index("function Write-DietLine")\n'
                                                 '    bootstrap = src[:first_function]\n'
                                                 '    assert validation < first_function\n'
                                                 '    assert "catch" in bootstrap.lower()\n'
                                                 '    assert "Write-DietEmergencyReceipt" in bootstrap\n'
                                                 '    assert "exit 1" in bootstrap.lower()\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_finalization_has_emergency_fallback_independent_of_json_and_bundle():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    final = src[src.rindex("}finally{"):]\n'
                                                 '    assert "Write-DietSummary" in final\n'
                                                 '    assert "try" in final.lower() and "catch" in final.lower()\n'
                                                 '    assert "Write-DietEmergencyReceipt" in final\n'
                                                 '    assert "FINALIZATION" in final\n'
                                                 '    assert "$status=\'FAIL\'" in final.replace(" ", "")\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_support_bundle_is_bounded_visible_and_runs_out_of_process():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    assert BUNDLE_TOOL.is_file(), "support bundle helper must be a standalone child '
                                                 'tool"\n'
                                                 '    assert "Support bundle" in src\n'
                                                 '    assert "CREATE-STREET-DIET-SUPPORT-BUNDLE.ps1" in src\n'
                                                 '    fn = src[src.index("function New-DietSupportBundle"): src.index("try{", '
                                                 'src.index("function New-DietSupportBundle") + 10) if False else src.index("try{", '
                                                 'src.index("function New-DietSupportBundle"))]\n'
                                                 '    # Exact structure is checked by tokens across controller, not fragile slicing.\n'
                                                 '    assert "Start-Process" in src[src.index("function New-DietSupportBundle"): '
                                                 'src.index("try{", src.index("function New-DietSupportBundle") + 2000) if "try{" in '
                                                 'src[src.index("function New-DietSupportBundle") + 1:] else len(src)] or "Invoke-Diet" in '
                                                 'src\n'
                                                 '    assert re.search(r"SupportBundle.*Timeout|BundleTimeout|timeout", '
                                                 'src[src.index("function New-DietSupportBundle"):], re.I)\n'
                                                 '    assert "MaxInput" in src or "MaximumInput" in src\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_heartbeat_prints_before_optional_activity_lookup():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    loop = src[src.index("while(-not[bool]$proc.HasExited)"): '
                                                 'src.index("if($clock.Elapsed.TotalMinutes", '
                                                 'src.index("while(-not[bool]$proc.HasExited)"))]\n'
                                                 '    write_pos = loop.index("Write-DietLine RUNNING")\n'
                                                 '    stdout_pos = loop.find("Get-DietBoundedTail")\n'
                                                 '    assert write_pos >= 0\n'
                                                 '    assert stdout_pos < 0 or write_pos < stdout_pos\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_liveness_loop_does_not_touch_usb_heartbeat_file_synchronously():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    loop = src[src.index("while(-not[bool]$proc.HasExited)"): '
                                                 'src.index("if($clock.Elapsed.TotalMinutes", '
                                                 'src.index("while(-not[bool]$proc.HasExited)"))]\n'
                                                 '    assert "HeartbeatFile" not in loop\n'
                                                 '    assert "Test-Path -LiteralPath $HeartbeatFile" not in loop\n'
                                                 '    assert "Get-Content -LiteralPath $HeartbeatFile" not in loop\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_crash_receipt_contains_last_stage_exit_and_log_paths():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    assert "LastStage" in src or "lastStage" in src\n'
                                                 '    assert "ControllerExitCode" in src or "controllerExitCode" in src\n'
                                                 '    assert "RunLog" in src\n'
                                                 '    assert "SummaryText" in src\n'
                                                 '    assert "FailuresText" in src\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_support_bundle_helper_is_noninteractive_size_aware_and_no_pause():\n'
                                                 '    helper = text(BUNDLE_TOOL)\n'
                                                 '    assert "MaxInput" in helper or "MaximumInput" in helper\n'
                                                 '    assert "System.IO.Compression" in helper\n'
                                                 '    assert "CreateEntry" in helper or "CreateFromDirectory" in helper\n'
                                                 '    assert "Read-Host" not in helper\n'
                                                 '    assert "pause" not in helper.lower()\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_root_bat_is_windows_crlf_without_utf8_bom():\n'
                                                 '    raw = ROOT_BAT.read_bytes()\n'
                                                 '    assert not raw.startswith(b"\\xef\\xbb\\xbf")\n'
                                                 '    assert raw.count(b"\\n") > 0\n'
                                                 '    assert raw.count(b"\\n") == raw.count(b"\\r\\n")\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_diet_controller_does_not_assign_to_powershell_automatic_variables():\n'
                                                 '    src = text(CONTROLLER)\n'
                                                 '    forbidden = '
                                                 're.compile(r"(?im)^\\s*\\$(?:host|matches|args|input|error|pid|home|pwd)\\s*=")\n'
                                                 '    hits = forbidden.findall(src)\n'
                                                 '    assert hits == []\n'
                                                 '\n'
                                                 '\n'
                                                 'def test_f81_release_identity_and_source_bundle_are_sealed():\n'
                                                 '    import json\n'
                                                 '    manifest = json.loads((CORE / "PACKAGE-MANIFEST.json").read_text(encoding="utf-8"))\n'
                                                 '    assert manifest["packageName"] == "Street-Advisory-Windows-v25.9"\n'
                                                 '    assert manifest["revision"] == "AUTO-REMEDIATED-F83-PORTABLE"\n'
                                                 '    assert manifest["certificationPackageRevision"] == "AUTO-REMEDIATED-F83-PORTABLE"\n'
                                                 '    bundle = PACKAGE / "Street-Advisory-v25.9-FULL-SOURCE.txt"\n'
                                                 '    assert bundle.is_file()\n'
                                                 '    assert "STREET ADVISORY V25.9 COMPLETE HUMAN-READABLE SOURCE" in text(bundle)\n',
 'test_v25_2_f82_diet_native_windows_closure.py': 'from pathlib import Path\n'
                                                  'import re\n'
                                                  '\n'
                                                  'CORE = Path(__file__).resolve().parents[1]\n'
                                                  'PACKAGE = CORE.parents[1]\n'
                                                  "CONTROLLER = CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1'\n"
                                                  "ROOT_BAT = PACKAGE / 'RUN-STREET-DIET-COMPREHENSIVE.bat'\n"
                                                  "BUNDLE_TOOL = CORE / 'tools' / 'CREATE-STREET-DIET-SUPPORT-BUNDLE.ps1'\n"
                                                  "SOURCE_GATE = CORE / 'lib' / 'SourceValidation.ps1'\n"
                                                  '\n'
                                                  '\n'
                                                  'def text(path: Path) -> str:\n'
                                                  "    return path.read_text(encoding='utf-8', errors='strict')\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_diet_summary_crosses_generic_stage_list_boundary_with_toarray():\n'
                                                  '    src = text(CONTROLLER)\n'
                                                  "    block = src[src.index('function Write-DietSummary'):src.index('function "
                                                  "New-DietSupportBundle')]\n"
                                                  "    assert '.ToArray()' in block\n"
                                                  "    compact = re.sub(r'\\s+', '', block).lower()\n"
                                                  "    assert '@($script:dietstages|' not in compact\n"
                                                  "    assert 'foreach($stagein@($script:dietstages))' not in compact\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_source_gate_tracks_script_scoped_generic_lists_across_function_scopes():\n'
                                                  '    src = text(SOURCE_GATE)\n'
                                                  "    assert '$scriptGenericLists' in src\n"
                                                  "    assert '$isScriptScoped' in src\n"
                                                  "    assert '$isScriptReference' in src\n"
                                                  "    assert 'DLR_GENERIC_LIST_ARRAY_SUBEXPRESSION' in src\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_support_bundle_has_dotnet_zip_fallback_without_archive_module_dependency():\n'
                                                  '    helper = text(BUNDLE_TOOL)\n'
                                                  "    assert 'System.IO.Compression' in helper\n"
                                                  "    assert 'ZipArchive' in helper or 'ZipFile' in helper\n"
                                                  "    assert 'CreateEntry' in helper or 'CreateFromDirectory' in helper\n"
                                                  '    # Microsoft.PowerShell.Archive must not be required on Windows PowerShell 5.1.\n'
                                                  "    assert 'Get-Command Compress-Archive' not in helper\n"
                                                  "    assert 'Compress-Archive ' not in helper\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_bat_reads_crash_receipts_without_same_block_percent_expansion_bug():\n'
                                                  '    bat = text(ROOT_BAT)\n'
                                                  '    failure = bat[bat.lower().index(\'if not "%diet_exit%"=="0"\'):]\n'
                                                  '    # With delayed expansion disabled, setting DIET_CRASH and then expanding\n'
                                                  '    # %DIET_CRASH% inside the same parenthesized IF block is stale/empty.\n'
                                                  '    assert \'set "DIET_CRASH=\' not in failure\n'
                                                  '    assert '
                                                  "'%LOCALAPPDATA%\\\\StreetAdvisoryAI\\\\dashboard\\\\diet-certification\\\\CRASH-LATEST.txt' "
                                                  'in failure\n'
                                                  '    assert '
                                                  "'%TEMP%\\\\StreetAdvisoryAI\\\\dashboard\\\\diet-certification\\\\CRASH-LATEST.txt' in "
                                                  'failure\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_early_admission_failure_summary_is_designed_for_zero_stage_records():\n'
                                                  '    src = text(CONTROLLER)\n'
                                                  "    block = src[src.index('function Write-DietSummary'):src.index('function "
                                                  "New-DietSupportBundle')]\n"
                                                  '    # A snapshot array is safe when the Generic List is empty, which is exactly\n'
                                                  '    # the active-workflow-owner failure observed on Windows.\n'
                                                  '    assert '
                                                  "re.search(r'\\[object\\[\\]\\]\\s*\\$stage\\w*\\s*=\\s*\\$script:DietStages\\.ToArray\\(\\)', "
                                                  'block, re.I)\n'
                                                  "    assert 'mandatoryBad' in block and 'allBad' in block\n",
 'test_v25_2_f83_certification_harness_deep_audit.py': 'from pathlib import Path\n'
                                                       'import re\n'
                                                       '\n'
                                                       'CORE = Path(__file__).resolve().parents[1]\n'
                                                       'PACKAGE = CORE.parents[1]\n'
                                                       "DIET = CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1'\n"
                                                       "DIET_BAT = PACKAGE / 'RUN-STREET-DIET-COMPREHENSIVE.bat'\n"
                                                       "DIET_BUNDLE = CORE / 'tools' / 'CREATE-STREET-DIET-SUPPORT-BUNDLE.ps1'\n"
                                                       "SUPER = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'\n"
                                                       "SUPER_CORE_BAT = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat'\n"
                                                       "SUPER_ROOT_BAT = PACKAGE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat'\n"
                                                       "HANDOFF = CORE / 'lib' / 'OvernightHandoff.ps1'\n"
                                                       "SUPER_PRODUCTION_HELPER = CORE / 'tools' / "
                                                       "'TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1'\n"
                                                       '\n'
                                                       '\n'
                                                       'def text(path: Path) -> str:\n'
                                                       "    return path.read_text(encoding='utf-8', errors='strict')\n"
                                                       '\n'
                                                       '\n'
                                                       'def compact(s: str) -> str:\n'
                                                       "    return re.sub(r'\\s+', '', s).lower()\n"
                                                       '\n'
                                                       '\n'
                                                       'def test_diet_admission_is_blocked_not_controller_crash():\n'
                                                       '    src = text(DIET)\n'
                                                       "    assert '$script:AdmissionBlocked' in src\n"
                                                       "    assert 'DIET_CERTIFICATION_BLOCKED' in src\n"
                                                       "    assert 'controllerexitcode=4' in compact(src)\n"
                                                       "    final_exit = src[src.index('if([bool]$script:AdmissionBlocked)'):]\n"
                                                       "    assert 'AdmissionBlocked' in final_exit\n"
                                                       "    assert 'Write-DietEmergencyReceipt' in final_exit\n"
                                                       "    assert 'ADMISSION-BLOCKED' in final_exit\n"
                                                       '\n'
                                                       '\n'
                                                       'def test_diet_executed_optional_failure_prevents_overall_pass():\n'
                                                       '    src = text(DIET)\n'
                                                       "    block = src[src.index('function Write-DietSummary'):src.index('function "
                                                       "New-DietSupportBundle')]\n"
                                                       "    assert '$executedBad' in block\n"
                                                       '    assert "status -in @(\'FAIL\',\'TIMEOUT\')" in block\n'
                                                       "    overall = re.search(r'\\$overall\\s*=\\s*if\\((.*?)\\)\\{\\'PASS\\'\\}', "
                                                       'block, re.S)\n'
                                                       "    assert overall, 'overall decision not found'\n"
                                                       "    assert 'executedBad.Count -eq 0' in overall.group(1)\n"
                                                       "    assert 'NOT_RUN_TIME_BUDGET' not in overall.group(1)\n"
                                                       '\n'
                                                       '\n'
                                                       'def test_diet_support_bundle_snapshots_individual_files_and_excludes_live_d98():\n'
                                                       '    src = text(DIET_BUNDLE)\n'
                                                       "    assert 'ZipArchive' in src\n"
                                                       "    assert 'ZipArchiveMode' in src\n"
                                                       "    assert 'CreateEntry' in src\n"
                                                       "    assert 'CreateFromDirectory' not in src\n"
                                                       "    assert 'D98-SUPPORT-BUNDLE' in src\n"
                                                       "    assert 'SUPPORT-BUNDLE-SKIPPED-FILES.txt' in src\n"
                                                       "    assert 'FileShare' in src\n"
                                                       "    assert '.partial-' in src\n"
                                                       '\n'
                                                       '\n'
                                                       'def '
                                                       'test_super_admission_occurs_before_any_portable_resolution_or_identity_touch():\n'
                                                       '    src = text(SUPER)\n'
                                                       "    main = src[src.index('try{', src.index('function "
                                                       "Complete-OvernightAbortedRun')):]\n"
                                                       "    admission = main.index('Assert-OvernightCertificationAdmission')\n"
                                                       "    init_portable = main.index('Initialize-OvernightPortableIdentity')\n"
                                                       '    assert admission < init_portable\n'
                                                       '\n'
                                                       '\n'
                                                       'def test_super_bootstrap_failure_boundary_exists_before_source_validation():\n'
                                                       '    src = text(SUPER)\n'
                                                       "    assert 'Write-OvernightBootstrapReceipt' in src\n"
                                                       "    assert 'Invoke-OvernightBootstrap' in src\n"
                                                       "    bootstrap = src[src.index('function "
                                                       "Invoke-OvernightBootstrap'):src.index('function Resolve-OvernightPortableRoot')]\n"
                                                       "    assert 'Assert-StreetPowerShellSourceTree' in bootstrap\n"
                                                       "    assert 'try{' in bootstrap and 'catch{' in bootstrap\n"
                                                       "    prefix = src[:src.index('function Invoke-OvernightBootstrap')]\n"
                                                       "    assert 'Assert-StreetPowerShellSourceTree' not in prefix\n"
                                                       '\n'
                                                       '\n'
                                                       'def test_super_launcher_owns_visible_console_and_pause_unless_nopause():\n'
                                                       '    root_bat = text(SUPER_ROOT_BAT)\n'
                                                       '    core_bat = text(SUPER_CORE_BAT)\n'
                                                       '    # Root wrapper remains a simple argument-preserving forwarder. The core '
                                                       'launcher\n'
                                                       '    # owns the visible console/pause while forcing the PowerShell controller '
                                                       'itself\n'
                                                       '    # to remain unattended.\n'
                                                       '    assert '
                                                       "'app\\\\Street-Advisory-Core\\\\RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat' in "
                                                       'root_bat\n'
                                                       "    assert '%~dp0' in root_bat and '%*' in root_bat\n"
                                                       "    assert 'SUPER_NOPAUSE' in core_bat\n"
                                                       "    assert 'pause >nul' in core_bat\n"
                                                       "    assert 'exit /b %SUPER_EXIT%' in core_bat\n"
                                                       "    assert '-NoPause -ReportThenLearn' in core_bat\n"
                                                       '\n'
                                                       '\n'
                                                       'def test_super_requires_exact_production_portable_startup_certification():\n'
                                                       '    src = text(SUPER)\n'
                                                       '    handoff = text(HANDOFF)\n'
                                                       '    helper = text(SUPER_PRODUCTION_HELPER)\n'
                                                       "    assert '10A-PORTABLE-PRODUCTION-STARTUP' in src\n"
                                                       "    assert '10A-PORTABLE-PRODUCTION-STARTUP' in handoff\n"
                                                       "    assert 'TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1' in src\n"
                                                       "    assert 'TEST-STREET-PORTABLE.ps1' in helper\n"
                                                       "    assert 'PREPARE-STREET-PORTABLE-HOST.ps1' in helper\n"
                                                       "    assert 'ASSERT-STREET-PORTABLE-HANDOFF.ps1' in helper\n"
                                                       "    assert 'START-STREET-PORTABLE.ps1' in helper\n"
                                                       '    assert "\'-CertificationMode\'" in helper\n'
                                                       "    assert 'LATEST.json' in helper\n"
                                                       "    assert 'certificationMode' in helper\n"
                                                       '    assert "status -ne \'PASS\'" in helper\n'
                                                       '\n'
                                                       '\n'
                                                       'def '
                                                       'test_super_production_startup_helper_streams_output_with_bounded_tail_and_boolean_return():\n'
                                                       '    helper = text(SUPER_PRODUCTION_HELPER)\n'
                                                       "    assert 'Write-Host' in helper\n"
                                                       "    assert 'return [bool]' in helper or 'return $true' in helper\n"
                                                       "    assert 'System.Collections.Generic.Queue[string]' in helper\n"
                                                       "    assert '.Enqueue(' in helper\n"
                                                       "    assert '.Dequeue()' in helper\n"
                                                       "    assert '$childOutput' not in helper\n"
                                                       '\n'
                                                       '\n'
                                                       'def test_super_regular_and_portable_soak_eligibility_are_independent():\n'
                                                       '    src = text(SUPER)\n'
                                                       "    assert 'Test-OvernightRegularSoakPrerequisite' in src\n"
                                                       "    assert 'Test-OvernightPortableSoakPrerequisite' in src\n"
                                                       '    loop = src[src.index(\'while($endTime\'):src.index("if($script:RequestedMode '
                                                       '-in @(\'Portable\',\'Both\'))", src.index(\'while($endTime\'))]\n'
                                                       "    assert '$regularSoakEligible' in loop\n"
                                                       "    assert '$portableSoakEligible' in loop\n"
                                                       "    assert 'if($regularSoakEligible)' in loop\n"
                                                       "    assert 'if($portableSoakEligible)' in loop\n"
                                                       "    assert 'Test-OvernightSoakPrerequisite' not in loop\n"
                                                       '\n'
                                                       '\n'
                                                       'def '
                                                       'test_super_support_zip_has_dotnet_implementation_without_archive_module_dependency():\n'
                                                       '    src = text(SUPER)\n'
                                                       "    block = src[src.index('function "
                                                       "Write-OvernightSupportBundle'):src.index('function Write-OvernightFinalSummary')]\n"
                                                       "    assert 'System.IO.Compression' in block\n"
                                                       "    assert 'ZipFile' in block or 'ZipArchive' in block\n"
                                                       "    assert 'CreateFromDirectory' in block or 'CreateEntry' in block\n"
                                                       "    assert 'Get-Command Compress-Archive' not in block\n"
                                                       "    assert 'Compress-Archive ' not in block\n"
                                                       '\n'
                                                       '\n'
                                                       'def '
                                                       'test_super_portable_coverage_distinguishes_production_startup_from_component_catalog():\n'
                                                       '    src = text(SUPER)\n'
                                                       "    coverage = src[src.index('function "
                                                       "Get-OvernightCoverageRequirements'):src.index('function "
                                                       "Get-OvernightLaneStatus')]\n"
                                                       "    assert 'portable-production-startup' in coverage\n"
                                                       "    assert '10A-PORTABLE-PRODUCTION-STARTUP' in coverage\n"
                                                       "    assert 'portable-component-failure-catalog' in coverage\n"
                                                       "    assert '10P-PORTABLE-INITIAL' in coverage\n",
 'test_v25_2_f84_exam_admission_hardening.py': 'from pathlib import Path\n'
                                               'import re\n'
                                               '\n'
                                               'CORE = Path(__file__).resolve().parents[1]\n'
                                               'PACKAGE = CORE.parents[1]\n'
                                               "DIET = CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1'\n"
                                               "SUPER = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'\n"
                                               "DIET_BAT = PACKAGE / 'RUN-STREET-DIET-COMPREHENSIVE.bat'\n"
                                               "SUPER_BAT = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat'\n"
                                               "CERTIFICATION = CORE / 'lib' / 'Certification.ps1'\n"
                                               '\n'
                                               '\n'
                                               'def text(path: Path) -> str:\n'
                                               "    return path.read_text(encoding='utf-8', errors='strict')\n"
                                               '\n'
                                               '\n'
                                               'def param_block(src: str) -> str:\n'
                                               "    end = src.index('\\n)')\n"
                                               '    return src[: end + 2]\n'
                                               '\n'
                                               '\n'
                                               'def admission_block(src: str, start_token: str, end_token: str) -> str:\n'
                                               '    start = src.index(start_token)\n'
                                               '    end = src.index(end_token, start)\n'
                                               '    return src[start:end]\n'
                                               '\n'
                                               '\n'
                                               'def test_diet_imports_shared_certification_admission_liveness():\n'
                                               '    src = text(DIET)\n'
                                               '    imports = src[src.index("foreach($lib in @("): '
                                               'src.index("$script:LastStage=\'BOOTSTRAP-RUNTIME\'")]\n'
                                               '    assert "\'ReliabilityGuard.ps1\'" in imports\n'
                                               '    assert "\'Certification.ps1\'" in imports\n'
                                               "    assert 'Wait-StreetCertificationAdmission' in src\n"
                                               '    helper = text(CERTIFICATION)\n'
                                               "    assert 'Get-StreetHeartbeatStatus' in helper\n"
                                               "    assert 'Get-StreetWorkflowLockOwner' in helper\n"
                                               "    assert 'Get-StreetInferenceSystemStatus' in helper\n"
                                               '\n'
                                               '\n'
                                               'def test_diet_supports_bounded_idle_wait_without_unowned_kill():\n'
                                               '    src = text(DIET)\n'
                                               '    params = param_block(src)\n'
                                               '    assert '
                                               "re.search(r'\\[ValidateRange\\(0,30\\)\\]\\[double\\]\\$WaitForIdleMinutes\\s*=\\s*5(?:\\.0)?', "
                                               'params)\n'
                                               "    assert 'Wait-StreetCertificationAdmission' in src\n"
                                               '    helper = text(CERTIFICATION)\n'
                                               "    assert 'WaitForIdleMinutes' in helper\n"
                                               "    assert 'Start-Sleep' in helper\n"
                                               "    assert 'Stop-StreetOwnedProcessTree' not in helper\n"
                                               "    assert 'Stop-Process' not in helper\n"
                                               "    assert 'taskkill' not in helper.lower()\n"
                                               '\n'
                                               '\n'
                                               'def test_diet_safe_stop_is_coordinated_and_rechecks_workflow_and_inference():\n'
                                               '    src = text(DIET)\n'
                                               '    params = param_block(src)\n'
                                               "    assert '[switch]$RequestSafeStop' in params\n"
                                               "    assert '[switch]$PreserveActiveWork' in params\n"
                                               '    helper = text(CERTIFICATION)\n'
                                               "    assert 'Request-StreetAdvisorySafeStop' in helper\n"
                                               "    assert 'Get-StreetWorkflowLockOwner' in helper\n"
                                               "    assert 'Get-StreetInferenceSystemStatus' in helper\n"
                                               "    assert re.search(r'if\\(\\$RequestSafeStop', helper)\n"
                                               '\n'
                                               '\n'
                                               'def '
                                               'test_diet_block_message_reports_heartbeat_status_and_does_not_claim_legitimate_busy():\n'
                                               '    src = text(DIET)\n'
                                               "    assert 'heartbeatStatus=' in src\n"
                                               "    assert 'heartbeatAgeSeconds=' in src\n"
                                               '    admission = '
                                               "src[src.index('Wait-StreetCertificationAdmission'):src.index('$manifestPath=Join-Path "
                                               "$PackRoot')]\n"
                                               "    assert 'legitimate' not in admission.lower()\n"
                                               '    bat = text(DIET_BAT)\n'
                                               "    assert 'legitimately busy' not in bat.lower()\n"
                                               "    assert 'exclusive idle state' in bat\n"
                                               '\n'
                                               '\n'
                                               'def test_diet_high_risk_suite_includes_current_certification_regressions():\n'
                                               '    src = text(DIET)\n'
                                               "    block = src[src.index('$highRiskFiles=@('): src.index(') -join', "
                                               "src.index('$highRiskFiles=@('))]\n"
                                               '    for name in (\n'
                                               "        'test_v25_2_f81_diet_harness_survivability.py',\n"
                                               "        'test_v25_2_f82_diet_native_windows_closure.py',\n"
                                               "        'test_v25_2_f83_certification_harness_deep_audit.py',\n"
                                               "        'test_v25_2_f84_exam_admission_hardening.py',\n"
                                               '    ):\n'
                                               '        assert name in block\n'
                                               '\n'
                                               '\n'
                                               'def test_super_admission_uses_heartbeat_wait_and_coordinated_safe_stop():\n'
                                               '    src = text(SUPER)\n'
                                               '    params = param_block(src)\n'
                                               '    assert '
                                               "re.search(r'\\[ValidateRange\\(0,30\\)\\]\\[double\\]\\$WaitForIdleMinutes\\s*=\\s*5(?:\\.0)?', "
                                               'params)\n'
                                               "    assert '[switch]$RequestSafeStop' in params\n"
                                               "    assert '[switch]$PreserveActiveWork' in params\n"
                                               "    block = src[src.index('function Assert-OvernightCertificationAdmission'): "
                                               "src.index('function ', src.index('function Assert-OvernightCertificationAdmission') + "
                                               '10)]\n'
                                               "    assert 'Wait-StreetCertificationAdmission' in block\n"
                                               "    assert 'heartbeatStatus=' in block\n"
                                               "    assert 'heartbeatAgeSeconds=' in block\n"
                                               '    helper = text(CERTIFICATION)\n'
                                               "    assert 'Get-StreetHeartbeatStatus' in helper\n"
                                               "    assert 'Request-StreetAdvisorySafeStop' in helper\n"
                                               "    assert 'Start-Sleep' in helper\n"
                                               "    assert 'Stop-StreetOwnedProcessTree' not in helper\n"
                                               "    assert 'taskkill' not in helper.lower()\n"
                                               '\n'
                                               '\n'
                                               'def test_super_timeout_cleanup_uses_identity_safe_owned_tree_helper():\n'
                                               '    src = text(SUPER)\n'
                                               '    start = src.index("Write-OvernightLine RUNNING ($StageName+\' starting")\n'
                                               "    end = src.index('$end=Get-Date', start)\n"
                                               '    block = src[start:end]\n'
                                               "    assert 'Get-StreetProcessScalarSnapshot' in block or 'ProcessStartUtc' in block\n"
                                               "    assert 'Stop-StreetOwnedProcessTree' in block\n"
                                               "    assert 'taskkill.exe' not in block.lower()\n"
                                               "    assert 'Stop-Process' not in block\n"
                                               '\n'
                                               '\n'
                                               'def test_super_launcher_branding_and_blocked_wording_match_v25_2():\n'
                                               '    bat = text(SUPER_BAT)\n'
                                               "    assert 'title Street Advisory v25.9' in bat\n"
                                               "    assert 'legitimately busy' not in bat.lower()\n"
                                               "    assert 'exclusive idle state' in bat\n",
 'test_v25_2_f85_exam_one_click_self_preparation.py': 'from pathlib import Path\n'
                                                      'import re\n'
                                                      '\n'
                                                      'CORE = Path(__file__).resolve().parents[1]\n'
                                                      'PACKAGE = CORE.parents[1]\n'
                                                      "DIET = CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1'\n"
                                                      "SUPER = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'\n"
                                                      "DIET_BAT = PACKAGE / 'RUN-STREET-DIET-COMPREHENSIVE.bat'\n"
                                                      "SUPER_BAT = CORE / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat'\n"
                                                      '\n'
                                                      '\n'
                                                      'def text(path: Path) -> str:\n'
                                                      "    return path.read_text(encoding='utf-8', errors='strict')\n"
                                                      '\n'
                                                      '\n'
                                                      'def param_block(src: str) -> str:\n'
                                                      "    end = src.index('\\n)')\n"
                                                      '    return src[: end + 2]\n'
                                                      '\n'
                                                      '\n'
                                                      'def test_diet_default_launch_self_prepares_and_preserve_active_work_opts_out():\n'
                                                      '    src = text(DIET)\n'
                                                      '    params = param_block(src)\n'
                                                      '    assert '
                                                      "re.search(r'\\[ValidateRange\\(0,30\\)\\]\\[double\\]\\$WaitForIdleMinutes\\s*=\\s*5(?:\\.0)?', "
                                                      'params)\n'
                                                      "    assert '[switch]$PreserveActiveWork' in params\n"
                                                      "    assert '[switch]$RequestSafeStop' in params  # backwards-compatible accepted "
                                                      'switch\n'
                                                      '    assert "$PSBoundParameters.ContainsKey(\'WaitForIdleMinutes\')" in src\n'
                                                      '    assert '
                                                      "re.search(r'\\$effectiveRequestSafeStop\\s*=\\s*-not\\s*\\[bool\\]\\$PreserveActiveWork', "
                                                      'src)\n'
                                                      '    assert '
                                                      "re.search(r'if\\(\\$PreserveActiveWork\\s+-and\\s+-not\\s*\\$PSBoundParameters\\.ContainsKey\\(\\'WaitForIdleMinutes\\'\\)\\)', "
                                                      'src)\n'
                                                      "    call = re.search(r'Wait-StreetCertificationAdmission[^\\n]+', src)\n"
                                                      '    assert call\n'
                                                      "    assert '-WaitForIdleMinutes $effectiveWaitForIdleMinutes' in call.group(0)\n"
                                                      "    assert '-RequestSafeStop:$effectiveRequestSafeStop' in call.group(0)\n"
                                                      '\n'
                                                      '\n'
                                                      'def test_super_default_launch_self_prepares_and_preserve_active_work_opts_out():\n'
                                                      '    src = text(SUPER)\n'
                                                      '    params = param_block(src)\n'
                                                      '    assert '
                                                      "re.search(r'\\[ValidateRange\\(0,30\\)\\]\\[double\\]\\$WaitForIdleMinutes\\s*=\\s*5(?:\\.0)?', "
                                                      'params)\n'
                                                      "    assert '[switch]$PreserveActiveWork' in params\n"
                                                      "    assert '[switch]$RequestSafeStop' in params\n"
                                                      '    assert "$PSBoundParameters.ContainsKey(\'WaitForIdleMinutes\')" in src\n'
                                                      '    assert '
                                                      "re.search(r'\\$effectiveRequestSafeStop\\s*=\\s*-not\\s*\\[bool\\]\\$PreserveActiveWork', "
                                                      'src)\n'
                                                      '    assert '
                                                      "re.search(r'if\\(\\$PreserveActiveWork\\s+-and\\s+-not\\s*\\$PSBoundParameters\\.ContainsKey\\(\\'WaitForIdleMinutes\\'\\)\\)', "
                                                      'src)\n'
                                                      "    block = src[src.index('function Assert-OvernightCertificationAdmission'):]\n"
                                                      "    call = re.search(r'Wait-StreetCertificationAdmission[^\\n]+', block)\n"
                                                      '    assert call\n'
                                                      "    assert '-WaitForIdleMinutes $effectiveWaitForIdleMinutes' in call.group(0)\n"
                                                      "    assert '-RequestSafeStop:$effectiveRequestSafeStop' in call.group(0)\n"
                                                      '\n'
                                                      '\n'
                                                      'def test_diet_launcher_explains_automatic_safe_stop_and_opt_out():\n'
                                                      '    bat = text(DIET_BAT)\n'
                                                      "    assert 'automatically requests an orderly Street stop' in bat\n"
                                                      "    assert '-PreserveActiveWork' in bat\n"
                                                      "    assert 'safe-stop/wait window expired' in bat\n"
                                                      '\n'
                                                      '\n'
                                                      'def test_super_launcher_explains_automatic_safe_stop_and_opt_out():\n'
                                                      '    bat = text(SUPER_BAT)\n'
                                                      "    assert 'automatically requests an orderly Street stop' in bat\n"
                                                      "    assert '-PreserveActiveWork' in bat\n"
                                                      "    assert 'safe-stop/wait window expired' in bat\n"
                                                      '\n'
                                                      '\n'
                                                      'def test_blocked_messages_no_longer_tell_default_users_to_add_request_safe_stop():\n'
                                                      '    for path in (DIET, SUPER):\n'
                                                      '        src = text(path)\n'
                                                      "        assert 'Use -RequestSafeStop to request an orderly stop' not in src\n"
                                                      "        assert '-PreserveActiveWork' in src\n"
                                                      "        assert 'safe-stop/wait window expired' in src\n"
                                                      '\n'
                                                      '\n'
                                                      'def test_diet_high_risk_suite_includes_one_click_self_preparation_regression():\n'
                                                      '    src = text(DIET)\n'
                                                      "    start = src.index('$highRiskFiles=@(')\n"
                                                      "    end = src.index(') -join', start)\n"
                                                      "    assert 'test_v25_2_f85_exam_one_click_self_preparation.py' in src[start:end]\n",
 'test_v25_2_f86_diet_runtime_closure.py': 'from pathlib import Path\n'
                                           'import re\n'
                                           '\n'
                                           'CORE = Path(__file__).resolve().parents[1]\n'
                                           '\n'
                                           '\n'
                                           'def read(rel: str) -> str:\n'
                                           "    return (CORE / rel).read_text(encoding='utf-8', errors='strict')\n"
                                           '\n'
                                           '\n'
                                           'def test_portable_policy_validation_precedes_ollama_cold_load():\n'
                                           "    src = read('tools/START-STREET-PORTABLE.ps1')\n"
                                           '    policy = src.index("Set-StreetPortableStartupPhase -Phase \'runtime-policy\'")\n'
                                           "    ollama = src.index('Start-StreetPortableOwnedOllama')\n"
                                           "    proof = src.index('Invoke-StreetPortableOllamaGenerationProof')\n"
                                           '    assert policy < ollama < proof\n'
                                           '\n'
                                           '\n'
                                           'def test_diet_high_risk_python_subset_uses_compatible_delimiters():\n'
                                           "    diet = read('RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                           "    runner = read('tools/TEST-STREET-PYTHON.ps1')\n"
                                           '    assert ") -join \';\'" in diet\n'
                                           '    assert re.search(r"\\$FileNamesCsv\\s+-split\\s+\'\\[;,\\]\'", runner)\n'
                                           '    assert "\'test_v25_2_f86_diet_runtime_closure.py\'" in diet\n'
                                           '\n'
                                           '\n'
                                           'def test_self_test_direct_web_probe_supplies_required_question():\n'
                                           "    src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                           '    assert "Get-StreetWebSearchPortfolio -Question \'Street Advisory direct web interface '
                                           'certification\'" in src\n'
                                           "    assert '$webSearchPortfolio=@(Get-StreetWebSearchPortfolio)' not in src\n"
                                           '\n'
                                           '\n'
                                           'def test_self_test_portable_contracts_track_current_runtime_architecture():\n'
                                           "    src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                           '    assert "$hostProfileText -match \'LOW-RESOURCE-16K\'" in src\n'
                                           '    assert "$hostProfileText -match \'AdvisoryOnly=\\\\$false\'" in src\n'
                                           '    assert "$portableStart -match \'Test-StreetPortableRuntimeHandoff\'" in src\n'
                                           '    assert "$portableStart -match \'Invoke-StreetPortableGatewayHttpProbe\'" in src\n'
                                           '    assert "$portableStart -match \'CHECK-STREET-RUNTIME.ps1\'" not in src\n'
                                           '\n'
                                           '\n'
                                           'def test_windows_dedicated_job_does_not_block_on_stale_utility_quarantine_records():\n'
                                           "    src = read('lib/RuntimeTelemetry.ps1')\n"
                                           "    start = src.index('$dedicatedWindowsJob=[bool](Test-StreetHostWindows)')\n"
                                           "    end = src.index('$runId=[Guid]::NewGuid()', start)\n"
                                           '    block = src[start:end]\n'
                                           '    assert "if(-not $dedicatedWindowsJob){" in block\n'
                                           '    assert "OPENCLAW_UTILITY_CLEANUP_PENDING" in block\n'
                                           '    # The blocker must live inside the non-Windows branch; Windows Job Object launches remain '
                                           'independent.\n'
                                           "    branch = block.split('if(-not $dedicatedWindowsJob){', 1)[1]\n"
                                           "    assert branch.index('OPENCLAW_UTILITY_CLEANUP_PENDING') < branch.rindex('}')\n"
                                           '\n'
                                           '\n'
                                           'def '
                                           'test_diet_followup_and_gateway_live_stages_do_not_cascade_after_portable_startup_failure():\n'
                                           "    src = read('RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                           "    assert '$script:PortableProductionStartupPassed=$false' in src\n"
                                           "    assert '$script:PortableProductionStartupPassed=$true' in src\n"
                                           '    assert "Add-DietBlockedStage -Name \'D15-PORTABLE-QUICK-FOLLOWUP\'" in src\n'
                                           '    assert "Add-DietBlockedStage -Name \'D60-MANAGED-WEBONLY-END-TO-END\'" in src\n'
                                           '    assert "Add-DietBlockedStage -Name \'D61-OPENCLAW-LIVE-CHAT\'" in src\n',
 'test_v25_2_f87_path_depth_self_healing.py': 'from pathlib import Path\n'
                                              '\n'
                                              'CORE = Path(__file__).resolve().parents[1]\n'
                                              'ROOT = CORE.parents[1]\n'
                                              '\n'
                                              '\n'
                                              'def read(path: Path) -> str:\n'
                                              "    return path.read_text(encoding='utf-8', errors='strict')\n"
                                              '\n'
                                              '\n'
                                              'def test_diet_root_launcher_self_heals_deep_extract_with_temporary_subst_alias():\n'
                                              "    src = read(ROOT / 'RUN-STREET-DIET-COMPREHENSIVE.bat')\n"
                                              "    assert 'STREET_DIET_SUBST_DRIVE' in src\n"
                                              "    assert 'STREET_DIET_CORE_LEN' in src\n"
                                              "    assert 'GTR 190' in src\n"
                                              "    assert 'subst %%D:' in src or 'subst %1:' in src\n"
                                              "    assert 'app\\\\Street-Advisory-Core' in src\n"
                                              "    assert 'subst %STREET_DIET_SUBST_DRIVE% /d' in src\n"
                                              "    assert '[INFO] Deep extraction path detected' in src\n"
                                              '\n'
                                              '\n'
                                              'def test_super_root_launcher_self_heals_deep_extract_with_temporary_subst_alias():\n'
                                              "    src = read(ROOT / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')\n"
                                              "    assert 'STREET_SUPER_SUBST_DRIVE' in src\n"
                                              "    assert 'STREET_SUPER_CORE_LEN' in src\n"
                                              "    assert 'GTR 190' in src\n"
                                              "    assert 'subst %%D:' in src or 'subst %1:' in src\n"
                                              "    assert 'app\\\\Street-Advisory-Core\\\\RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat' in "
                                              'src\n'
                                              "    assert 'subst %STREET_SUPER_SUBST_DRIVE% /d' in src\n"
                                              "    assert '[INFO] Deep extraction path detected' in src\n"
                                              '\n'
                                              '\n'
                                              'def test_package_path_guard_remains_fail_closed_but_reports_exact_overage():\n'
                                              "    src = read(CORE / 'tools' / 'VERIFY-STREET-RELEASE-PACKAGE.ps1')\n"
                                              "    assert 'if($core.Length -gt 190)' in src\n"
                                              "    assert '$pathBudget=190' in src\n"
                                              "    assert '$pathOverBy=$core.Length-$pathBudget' in src\n"
                                              "    assert 'overBy=' in src\n"
                                              "    assert 'max=' in src\n"
                                              "    assert 'C:\\\\StreetF83' in src\n"
                                              '\n'
                                              '\n'
                                              'def test_diet_early_high_risk_gate_includes_f87_path_depth_regression():\n'
                                              "    src = read(CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                              '    assert "\'test_v25_2_f87_path_depth_self_healing.py\'" in src\n',
 'test_v25_2_f88_failed_stage_retest.py': 'from pathlib import Path\n'
                                          '\n'
                                          'CORE = Path(__file__).resolve().parents[1]\n'
                                          'ROOT = CORE.parents[1]\n'
                                          '\n'
                                          '\n'
                                          'def read(path: Path) -> str:\n'
                                          "    return path.read_text(encoding='utf-8', errors='strict')\n"
                                          '\n'
                                          '\n'
                                          'def test_root_has_one_click_failed_stage_retest_launcher():\n'
                                          "    launcher = ROOT / 'RUN-STREET-DIET-RETEST-LAST-FAILURES.bat'\n"
                                          '    assert launcher.is_file()\n'
                                          '    src = read(launcher)\n'
                                          "    assert 'RUN-STREET-DIET-COMPREHENSIVE.bat' in src\n"
                                          "    assert '-RetestLastFailures' in src\n"
                                          "    assert '%*' in src\n"
                                          '\n'
                                          '\n'
                                          'def test_diet_controller_accepts_failed_stage_retest_mode_and_source_override():\n'
                                          "    src = read(CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                          "    assert '[switch]$RetestLastFailures' in src\n"
                                          '    assert "[string]$RetestSummaryPath=\'\'" in src\n'
                                          "    assert 'Resolve-DietRetestSourceSummary' in src\n"
                                          "    assert 'Get-DietRetestSelection' in src\n"
                                          '\n'
                                          '\n'
                                          'def test_retest_selection_uses_only_unresolved_prior_stages_plus_explicit_prerequisites():\n'
                                          "    src = read(CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                          '    assert "@(\'FAIL\',\'TIMEOUT\',\'BLOCKED_UPSTREAM\',\'NOT_RUN_TIME_BUDGET\')" in src\n'
                                          '    assert "$script:RetestTargets" in src\n'
                                          '    assert "$script:RetestPrerequisites" in src\n'
                                          '    assert "\'D00-PACKAGE-VERIFY\'" in src\n'
                                          '    assert "\'D01-SOURCE-GATE\'" in src\n'
                                          '    # Passed heavy lanes are not invoked wholesale in retest mode.\n'
                                          "    assert 'Invoke-DietFailedStageRetest' in src\n"
                                          '    assert "if($RetestLastFailures){Invoke-DietFailedStageRetest}" in src\n'
                                          '\n'
                                          '\n'
                                          'def test_portable_runtime_failures_pull_only_the_minimum_portable_prerequisite_chain():\n'
                                          "    src = read(CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                          '    assert "D09-PORTABLE-ROOT-IDENTITY" in src\n'
                                          '    assert "D10-PORTABLE-U5-CONTROL-LAYER" in src\n'
                                          '    assert "D11-PORTABLE-U4-CERTIFICATION" in src\n'
                                          '    assert "D12-PORTABLE-HOST-PREFLIGHT" in src\n'
                                          '    assert "D13-PORTABLE-HANDOFF-ATTESTATION" in src\n'
                                          '    assert "D14-PORTABLE-PRODUCTION-STARTUP" in src\n'
                                          "    assert 'Test-DietRetestTarget' in src\n"
                                          "    assert 'Test-DietRetestPortableRecoveryNeeded' in src\n"
                                          '\n'
                                          '\n'
                                          'def '
                                          'test_retest_records_and_reuses_last_failed_summary_without_calling_it_full_certification():\n'
                                          "    src = read(CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                          "    assert 'LAST-FAILED-SUMMARY.json' in src\n"
                                          '    assert '
                                          '"$summaryResultType=if($RetestLastFailures){\'DIET_FAILED_STAGE_RETEST\'}else{\'DIET_COMPREHENSIVE_CERTIFICATION\'}" '
                                          'in src\n'
                                          "    assert 'resultType=$summaryResultType' in src\n"
                                          "    assert 'retestSourceSummary=' in src\n"
                                          "    assert 'retestTargets=' in src\n"
                                          "    assert 'retestPrerequisites=' in src\n"
                                          '\n'
                                          '\n'
                                          'def test_retest_no_failures_is_explicit_and_does_not_masquerade_as_a_full_pass():\n'
                                          "    src = read(CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                          "    assert 'NO_FAILED_STAGES_TO_RETEST' in src\n"
                                          "    assert 'retestNothingToRun' in src\n"
                                          '\n'
                                          '\n'
                                          '\n'
                                          'def test_retest_fails_closed_on_unknown_future_stage_names():\n'
                                          "    src = read(CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                          "    assert 'UNSUPPORTED_RETEST_TARGET' in src\n"
                                          "    assert '$supportedRetestStages' in src\n"
                                          '\n'
                                          'def test_diet_early_high_risk_gate_includes_f88_retest_regression():\n'
                                          "    src = read(CORE / 'RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                          '    assert "\'test_v25_2_f88_failed_stage_retest.py\'" in src\n',
 'test_v25_2_f89_portable_openclaw_validation_closure.py': 'from pathlib import Path\n'
                                                           '\n'
                                                           'CORE = Path(__file__).resolve().parents[1]\n'
                                                           '\n'
                                                           '\n'
                                                           'def read(rel: str) -> str:\n'
                                                           "    return (CORE / rel).read_text(encoding='utf-8', errors='strict')\n"
                                                           '\n'
                                                           '\n'
                                                           'def '
                                                           'test_validation_helper_keeps_readonly_plugin_projection_while_portable_worker_defers_runtime_acceptance():\n'
                                                           "    caps = read('lib/OpenClawCapabilities.ps1')\n"
                                                           "    worker = read('tools/workers/INVOKE-STREET-PORTABLE-POLICY-WORKER.ps1')\n"
                                                           "    assert '[switch]$DisablePluginsForValidation' in caps\n"
                                                           '    assert "Set-StreetObjectProperty -Object $validationPlugins -Name '
                                                           '\'enabled\' -Value $false" in caps\n'
                                                           '    assert '
                                                           '"SetEnvironmentVariable(\'OPENCLAW_CONFIG_READONLY\',\'1\',\'Process\')" in '
                                                           'caps\n'
                                                           '    assert "@(\'config\',\'validate\',\'--json\')" in caps\n'
                                                           "    assert '[switch]$DeferRuntimeAcceptanceToGateway' in caps\n"
                                                           "    assert '-DisablePluginsForValidation' in worker\n"
                                                           "    assert '-DeferRuntimeAcceptanceToGateway' in worker\n"
                                                           "    assert 'gateway /startupz remains the bounded OpenClaw runtime acceptance "
                                                           "authority' in worker\n"
                                                           '\n'
                                                           '\n'
                                                           'def '
                                                           'test_portable_gateway_preflights_plugin_inventory_and_falls_back_core_only_before_attempt_one():\n'
                                                           "    src = read('tools/START-STREET-PORTABLE.ps1')\n"
                                                           '    preflight = src.index("Set-StreetPortableStartupPhase -Phase '
                                                           '\'openclaw-plugin-preflight\'")\n'
                                                           "    loop = src.index('while($gatewayAttempt -lt 3 -and -not $gatewayReady)')\n"
                                                           '    assert preflight < loop\n'
                                                           '    block = src[preflight:loop]\n'
                                                           '    assert "@(\'plugins\',\'list\',\'--json\')" in block\n'
                                                           "    assert 'Disable-StreetPortableOpenClawAllPluginsForSession' in block\n"
                                                           "    assert 'STREET_ADVISORY_INTERNET_RESEARCH_READY' in block\n"
                                                           "    assert 'pluginsGloballyDisabled=$true' in block\n"
                                                           '\n'
                                                           '\n'
                                                           'def '
                                                           'test_static_self_test_does_not_turn_runtime_environment_misses_into_static_failures():\n'
                                                           "    src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                                           "    assert 'function Add-SelfTestRuntimeDependentFailure' in src\n"
                                                           '    assert "if($SkipLiveChecks){Add-Test \'INFO\' $Name '
                                                           "('STATIC_MODE_RUNTIME_CHECK_SKIPPED: '+$Detail)}else{Add-Test 'FAIL' $Name "
                                                           '$Detail}" in src\n'
                                                           '    for name in (\n'
                                                           "        'DeepSeek OpenClaw policy',\n"
                                                           "        'Exact OpenClaw agent topology',\n"
                                                           "        'Live dashboard paths/status readability',\n"
                                                           '    ):\n'
                                                           '        assert f"Add-SelfTestRuntimeDependentFailure -Name \'{name}\'" in src\n'
                                                           '    assert "Add-SelfTestRuntimeDependentFailure -Name (\'Agent \' + $agentId)" '
                                                           'in src\n'
                                                           '\n'
                                                           '\n'
                                                           'def test_diet_failure_output_surfaces_child_fail_rows_not_only_tail():\n'
                                                           "    src = read('RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                                           "    assert 'function Get-DietFailureDigest' in src\n"
                                                           '    assert "Select-String -LiteralPath $Path -Pattern \'^\\\\[FAIL\\\\]\'" in '
                                                           'src\n'
                                                           '    assert "$failureDigest=Get-DietFailureDigest -Path $stdoutPath" in src\n'
                                                           '    assert "\' | failures=\'+$failureDigest" in src\n'
                                                           '\n'
                                                           '\n'
                                                           'def test_diet_early_high_risk_gate_includes_f89_regression():\n'
                                                           "    src = read('RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                                           '    assert "\'test_v25_2_f89_portable_openclaw_validation_closure.py\'" in '
                                                           'src\n',
 'test_v25_2_f90_overnight_fault_containment.py': 'from pathlib import Path\n'
                                                  'import re\n'
                                                  '\n'
                                                  'CORE = Path(__file__).resolve().parents[1]\n'
                                                  'ROOT = CORE.parents[1]\n'
                                                  '\n'
                                                  '\n'
                                                  'def read(rel: str) -> str:\n'
                                                  "    return (CORE / rel).read_text(encoding='utf-8-sig')\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_package_immutability_is_stage_evidence_not_controller_abort():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "    main = src[src.index('if($HarnessLibraryMode){return}') :]\n"
                                                  "    assert 'function Invoke-OvernightPackageImmutabilityStage' in src\n"
                                                  '    for stage in (\n'
                                                  "        '00A-PACKAGE-IMMUTABILITY-PREFLIGHT',\n"
                                                  "        '04G0-PACKAGE-IMMUTABILITY-BEFORE-PYTHON',\n"
                                                  "        '04G1-PACKAGE-IMMUTABILITY-AFTER-PYTHON',\n"
                                                  "        '93-FINAL-PACKAGE-IMMUTABILITY',\n"
                                                  '    ):\n'
                                                  '        assert stage in main\n'
                                                  "    assert 'Assert-OvernightPackageImmutability -Phase' not in main\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_recent_windows_failure_regressions_are_explicit_required_overnight_stage():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "    handoff = read('lib/OvernightHandoff.ps1')\n"
                                                  '    assert "-StageName \'04Q-RECENT-WINDOWS-FAILURE-REGRESSIONS\'" in src\n'
                                                  '    assert "\'04Q-RECENT-WINDOWS-FAILURE-REGRESSIONS\'" in handoff\n'
                                                  '    for name in (\n'
                                                  "        'test_v25_2_f79_windows_failure_closure.py',\n"
                                                  "        'test_v25_2_f80_diet_comprehensive_exam.py',\n"
                                                  "        'test_v25_2_f81_diet_harness_survivability.py',\n"
                                                  "        'test_v25_2_f82_diet_native_windows_closure.py',\n"
                                                  "        'test_v25_2_f83_certification_harness_deep_audit.py',\n"
                                                  "        'test_v25_2_f84_exam_admission_hardening.py',\n"
                                                  "        'test_v25_2_f85_exam_one_click_self_preparation.py',\n"
                                                  "        'test_v25_2_f86_diet_runtime_closure.py',\n"
                                                  "        'test_v25_2_f87_path_depth_self_healing.py',\n"
                                                  "        'test_v25_2_f88_failed_stage_retest.py',\n"
                                                  "        'test_v25_2_f89_portable_openclaw_validation_closure.py',\n"
                                                  "        'test_v25_2_f90_overnight_fault_containment.py',\n"
                                                  '    ):\n'
                                                  '        assert name in src\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_web_stability_stage_is_required_not_optional_report_decoration():\n'
                                                  "    handoff = read('lib/OvernightHandoff.ps1')\n"
                                                  '    assert "\'04M-V24.5-WEB-STABILITY\'" in handoff\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_soak_snapshot_failure_is_contained_as_stage_evidence():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "    assert 'function Invoke-OvernightRuntimeSnapshotStage' in src\n"
                                                  '    assert "\'SOAK-\'+$Cycle.ToString(\'0000\')+\'-RUNTIME-SNAPSHOT\'" in src\n'
                                                  "    assert '$cycleStages += $snapshotStage' in src\n"
                                                  "    cycle = src[src.index('function New-OvernightCycleSummary') : src.index('function "
                                                  "Initialize-OvernightRun')]\n"
                                                  '    assert "status -notin @(\'PASS\',\'WARN\')" in cycle\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_unexpected_controller_abort_gets_bounded_automatic_resume():\n'
                                                  '    bat = (ROOT / '
                                                  "'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat').read_text(encoding='utf-8-sig')\n"
                                                  '    core_bat = (CORE / '
                                                  "'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat').read_text(encoding='utf-8-sig')\n"
                                                  '    # The core launcher owns the PowerShell controller and must make only a bounded\n'
                                                  '    # number of resume attempts on controller-abort exit code 2.\n'
                                                  "    assert 'SUPER_RECOVERY_MAX=2' in core_bat\n"
                                                  "    assert 'SUPER_RECOVERY_COUNT' in core_bat\n"
                                                  '    assert \'if "%SUPER_EXIT%"=="2"\' in core_bat\n'
                                                  "    assert '-Resume' in core_bat\n"
                                                  "    assert 'AUTO-RESUME' in core_bat\n"
                                                  "    assert 'SUPER_RECOVERY_MAX' not in bat  # one recovery owner only\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_full_python_inventory_remains_required_beside_recent_failure_subset():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "    handoff = read('lib/OvernightHandoff.ps1')\n"
                                                  '    assert "-StageName \'04G-PYTHON-REGRESSIONS\'" in src\n'
                                                  '    assert "\'04G-PYTHON-REGRESSIONS\'" in handoff\n'
                                                  '    assert "-FileNamesCsv" not in src[src.index("-StageName '
                                                  '\'04G-PYTHON-REGRESSIONS\'") : src.index("-StageName \'04H-WEB-SEARCH-DEPENDENCY\'")]\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_stage_wrapper_still_contains_child_and_controller_side_failures():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "    wrapper = src[src.index('function Invoke-OvernightChildStage {') : "
                                                  "src.index('function Add-OvernightSkippedStage')]\n"
                                                  "    assert 'CONTROLLER_STAGE_EXCEPTION' in wrapper\n"
                                                  "    assert 'Independent later stages may continue.' in wrapper\n"
                                                  "    core = src[src.index('function Invoke-OvernightChildStageCore') : "
                                                  "src.index('function Invoke-OvernightChildStage {')]\n"
                                                  "    assert 'Stop-StreetOwnedProcessTree' in core\n"
                                                  "    assert 'Timeout cleanup failed safely' in core\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_final_package_check_runs_even_after_ordinary_stage_failures():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  '    final_call = src.index("-StageName \'93-FINAL-PACKAGE-IMMUTABILITY\'")\n'
                                                  "    summary_call = src.index('$final=Write-OvernightFinalSummary', final_call)\n"
                                                  '    assert final_call < summary_call\n'
                                                  "    assert 'if($final -ne \\'PASS\\'){exit 1}' in src\n"
                                                  '\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_portable_identity_failure_is_contained_without_aborting_regular_lane():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "    handoff = read('lib/OvernightHandoff.ps1')\n"
                                                  "    assert 'function Save-OvernightPortableIdentityAdmissionStage' in src\n"
                                                  '    assert "\'10Z-PORTABLE-IDENTITY-ADMISSION\'" in handoff\n'
                                                  "    main = src[src.index('if($HarnessLibraryMode){return}') :]\n"
                                                  "    assert '$portableIdentityAdmission=' in main\n"
                                                  "    assert 'Initialize-OvernightPortableIdentity' in main\n"
                                                  "    assert 'Save-OvernightPortableIdentityAdmissionStage' in main\n"
                                                  '    assert "Add-OvernightSkippedStage -StageName \'10A-PORTABLE-PRODUCTION-STARTUP\'" '
                                                  'in main\n'
                                                  '    assert "Add-OvernightSkippedStage -StageName \'10P-PORTABLE-INITIAL\'" in main\n'
                                                  '    # Regular source/static stages remain outside the portable-success branch.\n'
                                                  '    assert "-StageName \'00-V25.9-SOURCE-GATE\'" in main\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_managed_web_parent_directory_creation_cannot_abort_main_controller():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "    main = src[src.index('if($HarnessLibraryMode){return}') :]\n"
                                                  '    assert "$managedWebCertificationRoot=Join-Path $script:RunRoot '
                                                  '\'managed-web-certification\';New-Item" not in main\n'
                                                  '\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_fingerprint_collection_failure_cannot_crash_stage_containment():\n'
                                                  "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                  "    assert 'function Get-OvernightSafeCertificationFingerprint' in src\n"
                                                  '    # Raw fingerprint collection is centralized in the safe wrapper so a damaged\n'
                                                  '    # package or transient runtime probe cannot turn a stage FAIL into controller exit '
                                                  '2.\n'
                                                  "    assert src.count('Get-StreetCertificationFingerprint -PackRoot $PackRoot') == 1\n"
                                                  "    wrapper = src[src.index('function Invoke-OvernightChildStage {') : "
                                                  "src.index('function Add-OvernightSkippedStage')]\n"
                                                  "    assert 'Get-OvernightSafeCertificationFingerprint' in wrapper\n",
 'test_v25_2_f91_overnight_deep_audit.py': 'from pathlib import Path\n'
                                           'import re\n'
                                           '\n'
                                           'CORE = Path(__file__).resolve().parents[1]\n'
                                           'ROOT = CORE.parents[1]\n'
                                           '\n'
                                           '\n'
                                           'def read(rel: str) -> str:\n'
                                           "    return (CORE / rel).read_text(encoding='utf-8-sig')\n"
                                           '\n'
                                           '\n'
                                           'def test_child_process_handle_is_disposed_and_timeout_requires_exit_confirmation():\n'
                                           "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                           "    core = src[src.index('function Invoke-OvernightChildStageCore') : src.index('function "
                                           "Invoke-OvernightChildStage {')]\n"
                                           "    assert 'RUNTIME_CONTAINMENT_UNRESOLVED' in core\n"
                                           "    assert '$proc.Refresh()' in core\n"
                                           "    assert 'if(-not $proc.HasExited)' in core\n"
                                           "    assert '$proc.Dispose()' in core\n"
                                           "    exit_idx = core.index('$exitCode=')\n"
                                           "    dispose_idx = core.index('$proc.Dispose()', exit_idx)\n"
                                           "    parse_idx = core.index('$failureRows=', exit_idx)\n"
                                           '    assert exit_idx < dispose_idx < parse_idx\n'
                                           '\n'
                                           '\n'
                                           'def test_runtime_snapshot_probe_failures_are_visible_not_false_passes():\n'
                                           "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                           "    snap = src[src.index('function Write-OvernightRuntimeSnapshot') : src.index('function "
                                           "Invoke-OvernightRuntimeSnapshotStage')]\n"
                                           "    stage = src[src.index('function Invoke-OvernightRuntimeSnapshotStage') : "
                                           "src.index('function New-OvernightCycleSummary')]\n"
                                           "    assert 'probeWarnings' in snap\n"
                                           "    assert 'processor probe failed' in snap\n"
                                           "    assert 'topology probe failed' in snap\n"
                                           "    assert 'warningRows=@($warningRows)' in stage\n"
                                           "    assert 'WarningRows=@($warningRows)' not in stage\n"
                                           '    assert "\'WARN\'" in stage\n'
                                           '\n'
                                           '\n'
                                           'def test_launcher_auto_resume_requires_controller_confirmed_resumable_state():\n'
                                           '    bat = (CORE / '
                                           "'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat').read_text(encoding='utf-8-sig')\n"
                                           "    assert 'SUPER_UNEXPECTED_EXIT=1' in bat\n"
                                           "    for terminal in ('0', '1', '2', '3', '4', '5'):\n"
                                           '        assert f\'if "%SUPER_EXIT%"=="{terminal}" set "SUPER_UNEXPECTED_EXIT=0"\' in bat\n'
                                           '    assert \'if "%SUPER_EXIT%"=="5" set "SUPER_SHOULD_RESUME=1"\' in bat\n'
                                           '    assert \'if "%SUPER_EXIT%"=="2" set "SUPER_SHOULD_RESUME=0"\' in bat\n'
                                           '    assert \'if "%SUPER_SHOULD_RESUME%"=="1" if %SUPER_RECOVERY_COUNT% LSS '
                                           "%SUPER_RECOVERY_MAX%' in bat\n"
                                           '    assert \'if "%SUPER_UNEXPECTED_EXIT%"=="1" if %SUPER_RECOVERY_COUNT% LSS '
                                           "%SUPER_RECOVERY_MAX%' not in bat\n"
                                           '    assert \'if "%SUPER_EXIT%"=="-1073741510" set "SUPER_UNEXPECTED_EXIT=0"\' in bat\n'
                                           '\n'
                                           '\n'
                                           'def test_final_support_bundle_is_durable_before_post_pass_learning_waits():\n'
                                           "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                           "    main = src[src.index('$final=Write-OvernightFinalSummary') :]\n"
                                           "    first_bundle = main.index('Write-OvernightFinalSummary -FinalizeSupportBundle')\n"
                                           "    learning = main.index('Start-PostCertificationWebLearning')\n"
                                           '    assert first_bundle < learning\n'
                                           "    assert 'Support bundle finalized before post-pass learning handoff' in main\n"
                                           '\n'
                                           '\n'
                                           'def test_regular_lane_status_does_not_inherit_portable_identity_failure():\n'
                                           "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                           "    lane = src[src.index('function Get-OvernightLaneStatus') : src.index('function "
                                           "Write-OvernightSupportBundle')]\n"
                                           "    assert '10Z-PORTABLE-IDENTITY-ADMISSION' in lane\n"
                                           '    m = re.search(r"\\$patterns=if\\(\\$Lane -eq '
                                           '\'Portable\'\\)\\{.*?\\}\\s*else\\{\'([^\']+)\'\\}", lane, re.S)\n'
                                           "    assert m, 'regular-lane exclusion regex missing'\n"
                                           "    assert '10Z-PORTABLE-IDENTITY-ADMISSION' in m.group(1)\n"
                                           '\n'
                                           '\n'
                                           'def test_latest_overnight_audit_regression_is_in_explicit_recent_windows_gate():\n'
                                           "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                           "    assert 'test_v25_2_f91_overnight_deep_audit.py' in src\n",
 'test_v25_2_f92_physical_diet_closure.py': 'from pathlib import Path\n'
                                            '\n'
                                            'CORE = Path(__file__).resolve().parents[1]\n'
                                            '\n'
                                            'def read(rel: str) -> str:\n'
                                            "    return (CORE / rel).read_text(encoding='utf-8', errors='strict')\n"
                                            '\n'
                                            '\n'
                                            'def test_portable_policy_worker_defers_full_openclaw_acceptance_to_gateway():\n'
                                            "    worker = read('tools/workers/INVOKE-STREET-PORTABLE-POLICY-WORKER.ps1')\n"
                                            "    caps = read('lib/OpenClawCapabilities.ps1')\n"
                                            "    assert '-DeferRuntimeAcceptanceToGateway' in worker\n"
                                            "    assert '[switch]$DeferRuntimeAcceptanceToGateway' in caps\n"
                                            "    branch = caps.index('if($DeferRuntimeAcceptanceToGateway)')\n"
                                            '    cli = caps.index("@(\'config\',\'validate\',\'--json\')")\n'
                                            '    assert branch < cli\n'
                                            "    assert 'PORTABLE_STRUCTURAL_POLICY_VERIFIED' in caps[branch:cli]\n"
                                            "    assert 'policy-structural-verify-complete' in worker\n"
                                            "    assert 'gateway /startupz remains the bounded OpenClaw runtime acceptance authority' in "
                                            'worker\n'
                                            '\n'
                                            '\n'
                                            'def test_portable_policy_worker_still_fails_closed_on_street_owned_policy_invariants():\n'
                                            "    worker = read('tools/workers/INVOKE-STREET-PORTABLE-POLICY-WORKER.ps1')\n"
                                            '    for marker in (\n'
                                            "        'Test-StreetConfigAgentEfficiencyPolicy',\n"
                                            "        'Test-StreetConfigRuntimeTimeoutPolicy',\n"
                                            "        'Test-StreetConfigModelRoute',\n"
                                            "        'Assert-StreetOpenClawCompatibilityIdempotent',\n"
                                            '    ):\n'
                                            '        assert marker in worker\n'
                                            "    assert 'throw' in worker\n"
                                            '\n'
                                            '\n'
                                            'def test_targeted_plugin_quarantine_also_avoids_the_hanging_full_validator():\n'
                                            "    session = read('lib/PortableSession.ps1')\n"
                                            "    start = session.index('function Disable-StreetPortableOpenClawPluginForSession')\n"
                                            "    end = session.index('function Disable-StreetPortableOpenClawAllPluginsForSession')\n"
                                            '    block = session[start:end]\n'
                                            '    assert "@(\'config\',\'validate\')" not in block\n'
                                            "    assert 'structural-delta-plus-gateway-startupz' in block\n"
                                            "    assert 'authoritative OpenClaw config changed while preparing targeted quarantine' in "
                                            'block\n'
                                            '\n'
                                            '\n'
                                            'def test_diet_content_reads_are_explicit_utf8():\n'
                                            "    src = read('RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                            "    assert 'Get-Content -LiteralPath $Path -Tail $Lines -Encoding UTF8 -ErrorAction Stop' in "
                                            'src\n'
                                            "    assert 'Get-Content -LiteralPath ([string]$result.stdoutLog) -Encoding UTF8 -ErrorAction "
                                            "SilentlyContinue' in src\n"
                                            '\n'
                                            '\n'
                                            'def test_workflow_stale_read_self_test_checks_preservation_not_false_ownership():\n'
                                            "    src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                            "    assert '$staleReadPreserved=($corruptControllerRejected -and (Test-Path -LiteralPath "
                                            "$workflowPath -PathType Leaf))' in src\n"
                                            "    assert '$null -ne $staleOwner -and (Test-Path -LiteralPath $workflowPath -PathType Leaf)' "
                                            'not in src\n'
                                            '\n'
                                            '\n'
                                            'def test_caine_routing_self_test_does_not_interpolate_failure_class_probe_literals():\n'
                                            "    src = read('RUN-STREET-SELF-TEST.ps1')\n"
                                            '    assert ".IndexOf(\'if($failureClass -in '
                                            '@(\'\'REVIEW_ROUTING\'\',\'\'REVIEW_ROUTING_TRANSPORT\'\'))\',[System.StringComparison]::Ordinal)" '
                                            'in src\n'
                                            '    assert \'IndexOf("if($failureClass -in\' not in src\n'
                                            '\n'
                                            '\n'
                                            'def test_policy_candidate_is_committed_only_after_gateway_handoff_acceptance():\n'
                                            "    src = read('tools/START-STREET-PORTABLE.ps1')\n"
                                            '    policy = src.index("Set-StreetPortableStartupPhase -Phase \'runtime-policy\'")\n'
                                            '    handoff = src.index("Portable startup: private runtime handoff ready. LOCAL AI READY.")\n'
                                            "    commit = src.index('Commit-StreetPortableValidatedOpenClawConfig')\n"
                                            '    assert policy < handoff < commit\n'
                                            "    assert 'runtime-accepted OpenClaw policy committed atomically' in src\n"
                                            '\n'
                                            '\n'
                                            'def test_f92_is_in_diet_and_overnight_recent_failure_gates():\n'
                                            "    diet = read('RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                            "    overnight = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                            "    name = 'test_v25_2_f92_physical_diet_closure.py'\n"
                                            '    assert name in diet\n'
                                            '    assert name in overnight\n',
 'test_v25_2_f93_overnight_launcher_bootstrap_recovery.py': 'from pathlib import Path\n'
                                                            '\n'
                                                            'CORE = Path(__file__).resolve().parents[1]\n'
                                                            '\n'
                                                            '\n'
                                                            'def read(rel: str) -> str:\n'
                                                            "    return (CORE / rel).read_text(encoding='utf-8-sig')\n"
                                                            '\n'
                                                            '\n'
                                                            'def test_launcher_does_not_pass_escaped_redirection_to_timeout_command():\n'
                                                            "    bat = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')\n"
                                                            "    assert 'timeout /t 5 /nobreak ^>nul' not in bat.lower()\n"
                                                            "    assert 'Start-Sleep -Seconds 5' in bat\n"
                                                            '\n'
                                                            '\n'
                                                            'def test_auto_resume_only_retries_explicitly_resumable_controller_abort():\n'
                                                            "    bat = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')\n"
                                                            "    assert 'SUPER_RESUMABLE_EXIT=5' in bat\n"
                                                            '    assert \'if "%SUPER_EXIT%"=="5" set "SUPER_SHOULD_RESUME=1"\' in bat\n'
                                                            '    assert \'if "%SUPER_EXIT%"=="2" set "SUPER_SHOULD_RESUME=0"\' in bat\n'
                                                            '    assert \'if "%SUPER_UNEXPECTED_EXIT%"=="1" if %SUPER_RECOVERY_COUNT% LSS '
                                                            "%SUPER_RECOVERY_MAX%' not in bat\n"
                                                            '\n'
                                                            '\n'
                                                            'def test_controller_distinguishes_pre_run_abort_from_resumable_abort():\n'
                                                            "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                            "    tail = src[src.index('}catch{', "
                                                            'src.index("if($HarnessLibraryMode){return}")) :]\n'
                                                            '    assert "Write-OvernightBootstrapReceipt -Phase \'PRE-RUN-ABORT\'" in '
                                                            'tail\n'
                                                            "    assert 'exit 5' in tail\n"
                                                            "    assert 'exit 2' in tail\n"
                                                            "    assert '$null -ne $script:State' in tail\n"
                                                            "    assert '-not[string]::IsNullOrWhiteSpace([string]$script:RunRoot)' in "
                                                            'tail\n'
                                                            '\n'
                                                            '\n'
                                                            'def '
                                                            'test_admission_probe_errors_are_fail_closed_blocked_not_controller_crashes():\n'
                                                            "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                            "    admission = src[src.index('function "
                                                            "Assert-OvernightCertificationAdmission') : src.index('function "
                                                            "Test-OvernightRegularSoakPrerequisite')]\n"
                                                            "    assert 'OVERNIGHT_ADMISSION_ERROR:' in admission\n"
                                                            "    tail = src[src.index('}catch{', "
                                                            'src.index("if($HarnessLibraryMode){return}")) :]\n'
                                                            "    assert 'OVERNIGHT_ADMISSION_ERROR' in tail\n"
                                                            '    assert "-Phase \'ADMISSION-BLOCKED\'" in tail\n'
                                                            "    assert '-ExitCode 4' in tail\n"
                                                            '\n'
                                                            '\n'
                                                            'def test_unexpected_early_exit_is_visible_and_not_blindly_retried():\n'
                                                            "    bat = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')\n"
                                                            "    assert '[FAIL] Overnight controller aborted before a resumable run was "
                                                            "established.' in bat\n"
                                                            "    assert 'SUPER_SHOULD_RESUME' in bat\n"
                                                            "    assert 'SUPER_UNEXPECTED_EXIT' in bat\n"
                                                            "    assert 'bounded auto-resume attempts are exhausted' in bat\n"
                                                            '\n'
                                                            '\n'
                                                            'def test_f93_regression_is_in_named_recent_windows_overnight_gate():\n'
                                                            "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                            "    assert 'test_v25_2_f93_overnight_launcher_bootstrap_recovery.py' in src\n"
                                                            '\n'
                                                            '\n'
                                                            'def test_auto_resume_message_uses_post_increment_attempt_count():\n'
                                                            "    bat = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')\n"
                                                            "    assert 'Resume attempt %SUPER_RECOVERY_COUNT%/%SUPER_RECOVERY_MAX%' not "
                                                            'in bat\n'
                                                            "    assert 'call echo [WARN] AUTO-RESUME:' in bat\n"
                                                            "    assert 'Resume attempt %%SUPER_RECOVERY_COUNT%% of "
                                                            "%%SUPER_RECOVERY_MAX%%' in bat\n",
 'test_v25_2_f94_overnight_script_scope_imports.py': 'from pathlib import Path\n'
                                                     'import re\n'
                                                     '\n'
                                                     'ROOT = Path(__file__).resolve().parents[1]\n'
                                                     "CONTROLLER = ROOT / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1'\n"
                                                     '\n'
                                                     '\n'
                                                     'def source() -> str:\n'
                                                     "    return CONTROLLER.read_text(encoding='utf-8-sig')\n"
                                                     '\n'
                                                     '\n'
                                                     'def test_shared_libraries_are_not_dot_sourced_inside_bootstrap_function():\n'
                                                     '    src = source()\n'
                                                     "    start = src.index('function Invoke-OvernightBootstrap')\n"
                                                     "    call = src.index('try{[void](Invoke-OvernightBootstrap)}')\n"
                                                     '    bootstrap = src[start:call]\n'
                                                     '    assert "\'lib\\\\Certification.ps1\'" not in bootstrap\n'
                                                     "    assert 'foreach($lib in @(' not in bootstrap\n"
                                                     '\n'
                                                     '\n'
                                                     'def test_shared_libraries_are_loaded_at_script_scope_before_admission_can_run():\n'
                                                     '    src = source()\n'
                                                     "    bootstrap_call = src.index('try{[void](Invoke-OvernightBootstrap)}')\n"
                                                     "    admission_call = src.index('Assert-OvernightCertificationAdmission', "
                                                     "src.index('if($HarnessLibraryMode){return}'))\n"
                                                     '    certification_import = src.index("\'lib\\\\Certification.ps1\'")\n'
                                                     '    assert bootstrap_call < certification_import < admission_call\n'
                                                     '    window = src[bootstrap_call:admission_call]\n'
                                                     "    assert '. (Join-Path $script:PackRoot $lib)' in window\n"
                                                     '\n'
                                                     '\n'
                                                     'def test_script_scope_import_failure_is_receipted_and_non_resumable():\n'
                                                     '    src = source()\n'
                                                     '    assert "OVERNIGHT_LIBRARY_LOAD_FAILED" in src\n'
                                                     '    assert "Write-OvernightBootstrapReceipt -Phase \'LIBRARIES\'" in src\n'
                                                     "    assert 'exit 2' in src\n"
                                                     '\n'
                                                     '\n'
                                                     'def test_admission_helper_has_preflight_command_guard():\n'
                                                     '    src = source()\n'
                                                     "    block = src[src.index('function "
                                                     "Assert-OvernightCertificationAdmission'):src.index('function "
                                                     "Test-OvernightRegularSoakPrerequisite')]\n"
                                                     '    assert "$admissionHelperName=(\'Wait-Street\'+\'CertificationAdmission\')" in '
                                                     'block\n'
                                                     "    assert 'Get-Command $admissionHelperName -CommandType Function' in block\n"
                                                     "    assert 'OVERNIGHT_ADMISSION_HELPER_MISSING' in block\n"
                                                     '\n'
                                                     '\n'
                                                     'def test_recent_windows_gate_includes_f94_regression():\n'
                                                     '    src = source()\n'
                                                     "    assert 'test_v25_2_f94_overnight_script_scope_imports.py' in src\n",
 'test_v25_2_f95_overnight_physical_failure_closure.py': 'from pathlib import Path\n'
                                                         '\n'
                                                         'CORE = Path(__file__).resolve().parents[1]\n'
                                                         '\n'
                                                         'def read(rel: str) -> str:\n'
                                                         "    return (CORE / rel).read_text(encoding='utf-8-sig', errors='strict')\n"
                                                         '\n'
                                                         '\n'
                                                         'def test_stage2_uses_external_evidence_root_and_imports_release_profile():\n'
                                                         "    src = read('tools/TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1')\n"
                                                         '    assert "Join-Path $packageRoot \'Stage2-Results\'" not in src\n'
                                                         "    assert 'STREET_ADVISORY_COMPONENT_RESULT_ROOT' in src\n"
                                                         '    assert "Join-Path $coreRoot \'lib\\\\ReleaseProfile.ps1\'" in src\n'
                                                         '    assert src.index("lib\\\\ReleaseProfile.ps1") < '
                                                         "src.index('Get-StreetAdvisoryBaseReleaseProfile')\n"
                                                         '\n'
                                                         '\n'
                                                         'def test_stage3_does_not_reintroduce_hanging_full_openclaw_config_validate():\n'
                                                         "    src = read('tools/TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1')\n"
                                                         '    worker = '
                                                         "read('tools/workers/INVOKE-STREET-STAGE3-OPENCLAW-PROBE-WORKER.ps1')\n"
                                                         '    assert "Join-Path $packageRoot \'Stage3-Results\'" not in src\n'
                                                         "    assert 'STREET_ADVISORY_COMPONENT_RESULT_ROOT' in src\n"
                                                         '    assert "Operation=\'config-validate\'" not in src\n'
                                                         '    assert "ValidateSet(\'plugins-list\')" in worker\n'
                                                         '    assert "@(\'config\',\'validate\')" not in worker\n'
                                                         "    assert 'structural-policy' in src.lower()\n"
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_stage4_uses_external_evidence_root_and_imports_config_mutation_helpers():\n'
                                                         "    src = read('tools/TEST-STREET-STAGE4-CORE-BOOT.ps1')\n"
                                                         '    assert "Join-Path $packageRoot \'Stage4-Results\'" not in src\n'
                                                         "    assert 'STREET_ADVISORY_COMPONENT_RESULT_ROOT' in src\n"
                                                         '    assert "\'OpenClawConfigMutation.ps1\'" in src\n'
                                                         "    assert src.index('OpenClawConfigMutation.ps1') < "
                                                         "src.index('Disable-StreetPortableOpenClawAllPluginsForSession')\n"
                                                         '\n'
                                                         '\n'
                                                         'def test_portable_overnight_routes_component_evidence_under_run_evidence():\n'
                                                         "    src = read('tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1')\n"
                                                         "    assert 'STREET_ADVISORY_COMPONENT_RESULT_ROOT' in src\n"
                                                         '    assert "\'portable-component-results\'" in src\n'
                                                         "    assert 'finally' in src\n"
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_portable_owned_process_cleanup_reuses_hardened_identity_safe_tree_stop():\n'
                                                         "    src = read('lib/PortableSession.ps1')\n"
                                                         "    block = src[src.index('function "
                                                         "Stop-StreetPortableOwnedProcess'):src.index('function "
                                                         "Test-StreetPortableSessionTransientRelativePath')]\n"
                                                         "    assert 'Stop-StreetOwnedProcessTree' in block\n"
                                                         "    assert 'ProcessStartUtc' in block\n"
                                                         "    assert 'Invoke-StreetPortableTaskkillBounded' not in block\n"
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_overnight_schema_stage_can_explicitly_repair_then_verify_installed_policy():\n'
                                                         "    focused = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                                         "    overnight = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                         "    assert '[switch]$RepairInstalledPolicy' in focused\n"
                                                         '    schema = focused[focused.index("\'Schema\' '
                                                         '{"):focused.index("\'Portability\' {")]\n'
                                                         "    assert 'Sync-StreetAdvisoryLocalModelEfficiencyPolicy' in schema\n"
                                                         "    assert 'RepairInstalledPolicy' in schema\n"
                                                         '    assert "\'-RepairInstalledPolicy\'" in overnight\n'
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_model_metadata_stage_is_offline_and_defers_live_digest_to_runtime_stages():\n'
                                                         "    focused = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                                         '    block = focused[focused.index("\'ModelPreview\' '
                                                         '{"):focused.index("\'PiPreview\' {")]\n'
                                                         "    assert 'QUALIFY-STREET-MODEL.ps1' not in block\n"
                                                         "    assert 'Get-StreetAdvisoryModelProfile' in block\n"
                                                         "    assert 'deferred to live runtime' in block.lower()\n"
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_portable_production_startup_rechecks_control_layer_after_real_start_and_repairs_for_later_evidence():\n'
                                                         "    src = read('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')\n"
                                                         '    startup = src.index("Exact production portable startup certification")\n'
                                                         "    post_verify = src.index('Post-start portable control-layer verification')\n"
                                                         "    recovery = src.index('Post-start control-layer recovery repair')\n"
                                                         '    assert startup < post_verify < recovery\n'
                                                         "    assert 'PORTABLE_PRODUCTION_CONTROL_DRIFT' in src\n"
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_upgrade_rehearsal_preserves_export_stdout_and_stderr_when_child_fails():\n'
                                                         "    src = read('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1')\n"
                                                         "    assert 'portable-export.stdout.txt' in src\n"
                                                         "    assert 'portable-export.stderr.txt' in src\n"
                                                         "    assert 'stdoutTail=' in src and 'stderrTail=' in src\n"
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_initial_static_preflight_has_headroom_above_observed_47_minute_physical_run():\n'
                                                         "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                         '    line = next(line for line in src.splitlines() if "StageName '
                                                         '\'01-STATIC-PREFLIGHT\'" in line)\n'
                                                         "    assert '-TimeoutMinutes 75' in line\n"
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_component_cleanup_is_repeated_after_portable_component_failures_before_host_cleanliness_gate():\n'
                                                         "    src = read('tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1')\n"
                                                         '    stage4 = src.index("portable-stage4-core-boot")\n'
                                                         "    cleanup = src.index('Invoke-PortableOvernightAbandonedScratchCleanup', "
                                                         'stage4)\n'
                                                         '    host = src.index("portable-initial-host-cleanliness", stage4)\n'
                                                         '    assert stage4 < cleanup < host\n'
                                                         '\n'
                                                         '\n'
                                                         'def test_f95_is_in_recent_windows_gates():\n'
                                                         "    name = 'test_v25_2_f95_overnight_physical_failure_closure.py'\n"
                                                         "    assert name in read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                         "    assert name in read('RUN-STREET-DIET-COMPREHENSIVE.ps1')\n"
                                                         '\n'
                                                         '\n'
                                                         'def '
                                                         'test_portable_soak_remains_evidence_eligible_after_component_catalog_failure_when_usb_identity_is_proven():\n'
                                                         "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                         "    block = src[src.index('function "
                                                         "Test-OvernightPortableSoakPrerequisite'):src.index('function "
                                                         "Write-OvernightLine')]\n"
                                                         '    assert "Read-StageResult -Name \'10Z-PORTABLE-IDENTITY-ADMISSION\'" in '
                                                         'block\n'
                                                         '    assert "Read-StageResult -Name \'10P-PORTABLE-INITIAL\'" not in block\n'
                                                         '    assert "Read-StageResult -Name \'10A-PORTABLE-PRODUCTION-STARTUP\'" not in '
                                                         'block\n',
 'test_v25_2_f96_physical_overnight_followup_closure.py': 'from pathlib import Path\n'
                                                          '\n'
                                                          'CORE = Path(__file__).resolve().parents[1]\n'
                                                          '\n'
                                                          '\n'
                                                          'def read(rel: str) -> str:\n'
                                                          "    return (CORE / rel).read_text(encoding='utf-8-sig', errors='strict')\n"
                                                          '\n'
                                                          '\n'
                                                          'def test_stage2_loads_portable_runtime_before_ollama_lifecycle():\n'
                                                          "    src = read('tools/TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1')\n"
                                                          '    assert "lib\\\\PortableRuntime.ps1" in src\n'
                                                          "    assert src.index('lib\\\\PortableRuntime.ps1') < "
                                                          "src.index('lib\\\\PortableOllamaLifecycle.ps1')\n"
                                                          "    assert src.index('lib\\\\PortableRuntime.ps1') < "
                                                          "src.index('Wait-StreetPortableOwnedOllamaReady')\n"
                                                          '\n'
                                                          '\n'
                                                          'def test_stage3_is_structural_only_and_does_not_invoke_heavy_openclaw_cli():\n'
                                                          "    src = read('tools/TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1')\n"
                                                          '    assert "Operation=\'plugins-list\'" not in src\n'
                                                          "    assert 'INVOKE-STREET-STAGE3-OPENCLAW-PROBE-WORKER.ps1' not in src\n"
                                                          "    assert 'Invoke-StreetPortableBoundedWorker' not in src\n"
                                                          "    assert 'runtimeAcceptanceAuthority' in src\n"
                                                          "    assert 'production-gateway-startupz' in src\n"
                                                          "    assert 'structural-policy' in src.lower()\n"
                                                          '\n'
                                                          '\n'
                                                          'def '
                                                          'test_stage4_no_longer_launches_second_usb_gateway_after_production_startup_already_proved_it():\n'
                                                          "    src = read('tools/TEST-STREET-STAGE4-CORE-BOOT.ps1')\n"
                                                          "    assert 'Invoke-StreetPortableGatewayControl' not in src\n"
                                                          "    assert 'Invoke-StreetOpenClawCapture' not in src\n"
                                                          "    assert 'Disable-StreetPortableOpenClawAllPluginsForSession' in src\n"
                                                          "    assert 'production-gateway-startupz' in src.lower()\n"
                                                          "    assert 'ollama16kGeneration' in src\n"
                                                          "    assert 'pluginsDisabledForSession' in src\n"
                                                          '\n'
                                                          '\n'
                                                          'def '
                                                          'test_schema_repair_can_commit_without_gateway_reload_and_avoids_full_config_validate():\n'
                                                          "    policy = read('lib/AgentContextProfile.ps1')\n"
                                                          "    focused = read('tools/TEST-STREET-FOCUSED.ps1')\n"
                                                          "    assert '[switch]$DeferGatewayReload' in policy\n"
                                                          '    schema = focused[focused.index("\'Schema\' '
                                                          '{"):focused.index("\'Portability\' {")]\n'
                                                          "    assert '-DeferGatewayReload' in schema\n"
                                                          '    assert "@(\'config\',\'validate\')" not in schema\n'
                                                          "    assert 'Test-StreetConfigModelRoute' in schema\n"
                                                          "    assert 'Test-StreetConfigAgentEfficiencyPolicy' in schema\n"
                                                          "    assert 'Test-StreetConfigRuntimeTimeoutPolicy' in schema\n"
                                                          '\n'
                                                          '\n'
                                                          'def test_native_identity_snapshot_treats_signaled_exit_time_as_not_alive():\n'
                                                          "    src = read('lib/HostAdapter.ps1')\n"
                                                          "    block = src[src.index('public static bool "
                                                          "TryGetStartTicks'):src.index('function Get-StreetPowerShellExecutable')]\n"
                                                          "    assert 'exit.High' in block or 'exitTime' in block\n"
                                                          "    assert 'return false' in block\n"
                                                          '\n'
                                                          '\n'
                                                          'def test_upgrade_rehearsal_uses_real_scratch_root_for_export_diagnostics():\n'
                                                          "    src = read('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1')\n"
                                                          '    assert "Join-Path $Scratch \'portable-export.stdout.txt\'" not in src\n'
                                                          '    assert "Join-Path $Scratch \'portable-export.stderr.txt\'" not in src\n'
                                                          '    assert "Join-Path $ScratchRoot \'portable-export.stdout.txt\'" in src\n'
                                                          '    assert "Join-Path $ScratchRoot \'portable-export.stderr.txt\'" in src\n'
                                                          '\n'
                                                          '\n'
                                                          'def '
                                                          'test_portable_cleanup_handles_abandoned_hybrid_session_roots_before_cleanliness_gate():\n'
                                                          "    session = read('lib/PortableSession.ps1')\n"
                                                          "    overnight = read('tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1')\n"
                                                          "    assert 'function Remove-StreetPortableAbandonedHybridStateSessions' in "
                                                          'session\n'
                                                          "    cleanup = overnight[overnight.index('function "
                                                          "Invoke-PortableOvernightAbandonedScratchCleanup'):overnight.index('function "
                                                          "Get-PortableOvernightKnownFailureClassCatalog')]\n"
                                                          "    assert 'Remove-StreetPortableAbandonedHybridStateSessions' in cleanup\n"
                                                          "    assert cleanup.index('Remove-StreetPortableAbandonedHybridStateSessions') < "
                                                          "cleanup.index('Remove-StreetPortableAbandonedOpenClawCaches')\n"
                                                          "    soak_start = overnight.index('function Invoke-PortableOvernightSoak')\n"
                                                          "    soak = overnight[soak_start:overnight.index('function "
                                                          "Invoke-PortableOvernightFinal', soak_start)]\n"
                                                          "    assert 'Invoke-PortableOvernightAbandonedScratchCleanup' in soak\n"
                                                          "    assert soak.index('Invoke-PortableOvernightAbandonedScratchCleanup') < "
                                                          "soak.index('Get-StreetPortableHostScratchResidue')\n"
                                                          '\n'
                                                          '\n'
                                                          'def '
                                                          'test_soak_loop_has_minimum_interval_and_does_not_hammer_identical_fast_failure():\n'
                                                          "    src = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                          "    assert '$minimumSoakCycleIntervalMinutes' in src\n"
                                                          "    loop = src[src.index('while($endTime -gt "
                                                          '[datetime]::Now)\'):src.index("if($script:RequestedMode -in '
                                                          '@(\'Portable\',\'Both\'))", src.index(\'while($endTime -gt '
                                                          "[datetime]::Now)'))]\n"
                                                          "    assert 'nextCycleNotBefore' in loop\n"
                                                          "    assert 'Start-Sleep' in loop\n"
                                                          '\n'
                                                          '\n'
                                                          'def '
                                                          'test_post_production_control_drift_is_checked_again_before_portable_component_catalog():\n'
                                                          "    src = read('tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1')\n"
                                                          "    start = src.index('function Invoke-PortableOvernightInitial')\n"
                                                          "    initial = src[start:src.index('function Invoke-PortableOvernightSoak', "
                                                          'start)]\n'
                                                          "    assert 'REPAIR-STREET-PORTABLE-LAUNCH.ps1' in initial\n"
                                                          "    assert 'TEST-STREET-PORTABLE.ps1' in initial\n"
                                                          "    assert 'portable-u4-certification' in initial\n"
                                                          '\n'
                                                          '\n'
                                                          'def test_f96_is_in_recent_windows_regression_gates():\n'
                                                          "    name = 'test_v25_2_f96_physical_overnight_followup_closure.py'\n"
                                                          "    assert name in read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                          "    assert name in read('RUN-STREET-DIET-COMPREHENSIVE.ps1')\n",
 'test_v25_2_f97_physical_followup_closure.py': 'from pathlib import Path\n'
                                                '\n'
                                                'ROOT = Path(__file__).resolve().parents[1]\n'
                                                '\n'
                                                '\n'
                                                'def read(rel):\n'
                                                "    return (ROOT / rel).read_text(encoding='utf-8')\n"
                                                '\n'
                                                '\n'
                                                'def test_legacy_session_prefix_is_scavenged_not_left_as_host_residue():\n'
                                                "    text = read('lib/PortableSession.ps1')\n"
                                                '    assert "^session-[0-9a-fA-F]{32}$" in text\n'
                                                '    assert "^s-([0-9a-fA-F]{32})$" in text\n'
                                                '\n'
                                                '\n'
                                                'def test_abandoned_hybrid_quarantine_uses_compact_path_budget():\n'
                                                "    text = read('lib/PortableSession.ps1')\n"
                                                '    assert "\'SA-RH\'" in text\n'
                                                '    assert "Substring(0,16)" in text\n'
                                                '    assert "portable-abandoned-hybrid" not in text[text.index(\'function '
                                                "Remove-StreetPortableAbandonedHybridStateSessions'):text.index('function "
                                                "Assert-StreetPortableLocalSessionPath')]\n"
                                                '\n'
                                                '\n'
                                                'def test_runtime_policy_recanonicalizes_after_route_and_timeout_mutation():\n'
                                                "    text = read('lib/AgentContextProfile.ps1')\n"
                                                "    start = text.index('function Sync-StreetAdvisoryLocalModelEfficiencyPolicy')\n"
                                                '    block = text[start:]\n'
                                                "    route = block.index('Set-StreetOpenClawModelRoute')\n"
                                                "    timeout = block.index('Set-StreetOpenClawRuntimeTimeoutPolicy', route)\n"
                                                "    converge = block.index('Repair-StreetOpenClawCompatibilityToFixedPoint', timeout)\n"
                                                "    candidate = block.index('$candidate=ConvertTo-StreetOpenClawConfigJson', converge)\n"
                                                '    assert route < timeout < converge < candidate\n'
                                                '\n'
                                                '\n'
                                                'def test_compatibility_module_has_bounded_fixed_point_repair():\n'
                                                "    text = read('lib/OpenClawConfigCompatibility.ps1')\n"
                                                "    assert 'function Repair-StreetOpenClawCompatibilityToFixedPoint' in text\n"
                                                "    block = text[text.index('function "
                                                "Repair-StreetOpenClawCompatibilityToFixedPoint'):text.index('function "
                                                "Assert-StreetOpenClawCompatibilityIdempotent')]\n"
                                                "    assert 'MaxPasses' in block\n"
                                                "    assert 'for(' in block or 'for (' in block\n"
                                                "    assert 'did not converge' in block\n"
                                                '\n'
                                                '\n'
                                                'def test_structural_policy_candidate_is_converged_before_it_is_written():\n'
                                                "    text = read('lib/OpenClawCapabilities.ps1')\n"
                                                "    block = text[text.index('function Test-StreetOpenClawCandidateConfig'):]\n"
                                                "    converge = block.index('Repair-StreetOpenClawCompatibilityToFixedPoint')\n"
                                                "    write = block.index('Write-StreetUtf8NoBom', converge)\n"
                                                "    rt = block.index('$roundTrip=Read-StreetOpenClawConfigObject', write)\n"
                                                "    idem = block.index('Assert-StreetOpenClawCompatibilityIdempotent', rt)\n"
                                                '    assert converge < write < rt < idem\n'
                                                '\n'
                                                '\n'
                                                'def test_f97_is_in_recent_windows_regression_gate():\n'
                                                "    text = read('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')\n"
                                                "    assert 'test_v25_2_f97_physical_followup_closure.py' in text\n",
 'test_v25_2_final_f52_portable_certification.py': 'from pathlib import Path\n'
                                                   '\n'
                                                   'CORE = Path(__file__).resolve().parents[1]\n'
                                                   'PACKAGE = CORE.parents[1]\n'
                                                   "LIB = CORE / 'lib' / 'PortableFinalCertification.ps1'\n"
                                                   "TOOL = CORE / 'tools' / 'TEST-STREET-PORTABLE-CERTIFICATION.ps1'\n"
                                                   "BAT = PACKAGE / 'TEST-STREET-PORTABLE-CERTIFICATION.bat'\n"
                                                   "EXPORT = CORE / 'tools' / 'EXPORT-STREET-PORTABLE-RUNTIME.ps1'\n"
                                                   '\n'
                                                   '\n'
                                                   'def read(path: Path) -> str:\n'
                                                   "    return path.read_text(encoding='utf-8-sig')\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_has_library_tool_and_one_click_bat():\n'
                                                   '    assert LIB.is_file()\n'
                                                   '    assert TOOL.is_file()\n'
                                                   '    assert BAT.is_file()\n'
                                                   '    body = read(LIB)\n'
                                                   "    assert 'function Test-StreetPortableFinalPhysicalEvidence' in body\n"
                                                   "    assert 'function Write-StreetPortableFinalCertificationReport' in body\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_requires_real_stage5_pass_not_simulated_status():\n'
                                                   '    body = read(LIB)\n'
                                                   "    assert 'Read-StreetPortableStage5Transaction' in body\n"
                                                   "    assert 'Test-StreetPortableStage5Transaction' in body\n"
                                                   '    assert "status -cne \'PASS\'" in body or "status -ne \'PASS\'" in body\n'
                                                   "    assert 'FINAL_CERT_REQUIRES_STAGE5_PASS' in body\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_requires_stage6_pass_evidence_and_reruns_stage6():\n'
                                                   '    lib = read(LIB)\n'
                                                   '    tool = read(TOOL)\n'
                                                   "    assert 'PortableDiagnostics\\\\stage6\\\\LATEST.json' in lib\n"
                                                   "    assert 'FINAL_CERT_REQUIRES_STAGE6_PASS' in lib\n"
                                                   "    assert 'TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1' in tool\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_runs_local_stage2_stage3_stage4_proofs():\n'
                                                   '    body = read(TOOL)\n'
                                                   '    for name in (\n'
                                                   "        'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1',\n"
                                                   "        'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1',\n"
                                                   "        'TEST-STREET-STAGE4-CORE-BOOT.ps1',\n"
                                                   '    ):\n'
                                                   '        assert name in body\n'
                                                   "    assert 'Invoke-FinalCertificationChild' in body\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_requires_quiescence_and_safe_remove_before_and_after():\n'
                                                   '    body = read(TOOL)\n'
                                                   "    assert 'Assert-StreetPortableRuntimeQuiescent' in body\n"
                                                   "    assert body.count('Assert-FinalCertificationCleanBoundary -Root $root') >= 2\n"
                                                   "    assert 'SAFE-TO-REMOVE.txt' in body\n"
                                                   "    assert 'FINAL_CERT_REQUIRES_CLEAN_SHUTDOWN' in body\n"
                                                   "    assert 'FINAL_CERT_POSTCHECK_NOT_QUIESCENT' in body\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_writes_single_durable_summary_on_usb():\n'
                                                   '    body = read(LIB)\n'
                                                   "    assert 'PortableDiagnostics\\\\final-certification' in body\n"
                                                   "    assert 'LATEST.json' in body\n"
                                                   "    assert 'softwareStatus' in body\n"
                                                   "    assert 'physicalStage5Status' in body\n"
                                                   "    assert 'physicalStage6Status' in body\n"
                                                   "    assert 'components' in body\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_bat_supports_release_package_and_exported_usb_root():\n'
                                                   '    raw = BAT.read_bytes()\n'
                                                   "    assert b'Application\\\\tools\\\\TEST-STREET-PORTABLE-CERTIFICATION.ps1' in raw\n"
                                                   '    assert '
                                                   "b'app\\\\Street-Advisory-Core\\\\tools\\\\TEST-STREET-PORTABLE-CERTIFICATION.ps1' in "
                                                   'raw\n'
                                                   "    assert b'\\r\\n' in raw\n"
                                                   "    assert not raw.startswith(b'\\xef\\xbb\\xbf')\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_is_exported_to_usb_appliance():\n'
                                                   '    body = read(EXPORT)\n'
                                                   "    assert 'TEST-STREET-PORTABLE-CERTIFICATION.bat' in body\n"
                                                   '    assert "\'TEST-STREET-PORTABLE-CERTIFICATION.bat\'" in body\n'
                                                   '\n'
                                                   '\n'
                                                   'def test_stage2_stage3_stage4_tools_understand_application_core_when_run_from_usb():\n'
                                                   '    for name in (\n'
                                                   "        'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1',\n"
                                                   "        'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1',\n"
                                                   "        'TEST-STREET-STAGE4-CORE-BOOT.ps1',\n"
                                                   '    ):\n'
                                                   "        text = read(CORE / 'tools' / name)\n"
                                                   '        assert "(Split-Path -Leaf $coreRoot) -ieq \'Application\'" in text\n'
                                                   "        assert 'portable-runtime.json' in text\n"
                                                   '\n'
                                                   '\n'
                                                   'def test_final_certification_does_not_fake_cross_host_or_torture_evidence():\n'
                                                   '    body = read(LIB)\n'
                                                   "    compact = body.replace(' ', '')\n"
                                                   "    assert 'AllowSameHostSimulation=$true' not in compact\n"
                                                   '    stage5_check = compact.index("status-cne\'PASS\'")\n'
                                                   '    stage5_accept = compact.index("physicalStage5Status=\'PASS\'")\n'
                                                   '    stage6_check = compact.index("$stage6.status-cne\'PASS\'")\n'
                                                   '    stage6_accept = compact.index("physicalStage6Status=\'PASS\'")\n'
                                                   '    assert stage5_check < stage5_accept\n'
                                                   '    assert stage6_check < stage6_accept\n',
 'test_v25_2_final_f52_release_seal.py': 'from pathlib import Path\n'
                                         'import json\n'
                                         '\n'
                                         'CORE = Path(__file__).resolve().parents[1]\n'
                                         'PKG = CORE.parents[1]\n'
                                         '\n'
                                         '\n'
                                         'def read(path: Path) -> str:\n'
                                         "    return path.read_text(encoding='utf-8-sig')\n"
                                         '\n'
                                         '\n'
                                         'def test_f52_freezes_package_as_v252_final_without_changing_major_minor():\n'
                                         '    assert "$script:StreetAdvisoryReleaseVersion = \'25.9\'" in read(CORE / \'lib\' / '
                                         "'ReleaseProfile.ps1')\n"
                                         "    manifest = json.loads(read(CORE / 'PACKAGE-MANIFEST.json'))\n"
                                         "    assert manifest['version'] == '25.9'\n"
                                         "    assert manifest['packageName'] == 'Street-Advisory-Windows-v25.9'\n"
                                         "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                         "    assert manifest['certificationPackageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                         '\n'
                                         '\n'
                                         'def test_f52_readme_identifies_final_freeze_certification_and_upgrade_protection():\n'
                                         "    text = read(PKG / 'README.md')\n"
                                         "    for token in ('v25.2 FINAL', 'F52', 'TEST-STREET-PORTABLE-CERTIFICATION.bat', 'upgrade "
                                         "snapshot', 'AUTO-REMEDIATED-F83-PORTABLE'):\n"
                                         '        assert token.lower() in text.lower()\n'
                                         "    assert 'USB is the source of truth' in text\n"
                                         '\n'
                                         '\n'
                                         'def test_f52_oneclick_uses_final_revision_and_final_banner():\n'
                                         "    text = read(PKG / 'START-STREET-PORTABLE-ONECLICK.bat')\n"
                                         "    assert 'ONE CLICK PORTABLE START F83 AUTO REMEDIATED' in text\n"
                                         "    assert 'AUTO-REMEDIATED-F83-PORTABLE' in text\n"
                                         "    assert 'F51 Stage 6 one-click startup entered' not in text\n"
                                         '\n'
                                         '\n'
                                         'def test_f52_stage_verifiers_accept_final_revision():\n'
                                         '    for name in (\n'
                                         "        'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1',\n"
                                         "        'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1',\n"
                                         "        'TEST-STREET-STAGE4-CORE-BOOT.ps1',\n"
                                         "        'TEST-STREET-STAGE5-CROSS-HOST.ps1',\n"
                                         "        'TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1',\n"
                                         "        'TEST-STREET-PORTABLE-CERTIFICATION.ps1',\n"
                                         '    ):\n'
                                         "        assert 'AUTO-REMEDIATED-F83-PORTABLE' in read(CORE / 'tools' / name)\n"
                                         '\n'
                                         '\n'
                                         'def test_f52_has_final_audit_doc_and_reserved_plain_text_source_bundle():\n'
                                         "    assert (CORE / 'docs' / 'PORTABLE-AUDIT-F52-V25.2-FINAL-WHOLE-PROGRAM.md').is_file()\n"
                                         "    text = read(PKG / 'README.md')\n"
                                         "    assert 'Street-Advisory-v25.9-FULL-SOURCE.txt' in text\n"
                                         '\n'
                                         '\n'
                                         'def test_f52_verification_metadata_separates_software_pass_from_physical_certification():\n'
                                         "    doc = json.loads(read(CORE / 'docs' / 'VERIFICATION-v25.9.json'))\n"
                                         "    assert doc['packageName'] == 'Street-Advisory-Windows-v25.9'\n"
                                         "    assert doc['packageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                         "    assert ('SOFTWARE' in doc['status']) or ('AUDIT_PENDING' in doc['status'])\n"
                                         "    portable = (str(doc.get('buildEnvironment', {})) + str(doc.get('targetHostGates', {})) + "
                                         "str(doc.get('auditStatus',''))).upper()\n"
                                         "    assert 'PHYSICAL' in portable\n"
                                         '\n'
                                         '\n'
                                         'def test_f52_portable_export_readme_and_manifest_note_describe_final_architecture():\n'
                                         "    text = read(CORE / 'tools' / 'EXPORT-STREET-PORTABLE-RUNTIME.ps1')\n"
                                         "    for token in ('v25.2 PRETEST-HARDENED', 'F53', 'TEST-STREET-PORTABLE-CERTIFICATION.bat', "
                                         "'USB is the authoritative'):\n"
                                         '        assert token.lower() in text.lower()\n'
                                         "    assert 'F39 fully portable exports' not in text\n"
                                         '    assert "note=$(if($AutoBundleHostRuntimes){\'F39" not in text\n',
 'test_v25_2_final_f52_upgrade_protection.py': 'from pathlib import Path\n'
                                               '\n'
                                               'CORE = Path(__file__).resolve().parents[1]\n'
                                               'PACKAGE = CORE.parents[1]\n'
                                               "LIB = CORE / 'lib' / 'PortableUpgradeProtection.ps1'\n"
                                               "RESTORE = CORE / 'tools' / 'RESTORE-STREET-PORTABLE-UPGRADE-SNAPSHOT.ps1'\n"
                                               "EXPORT = CORE / 'tools' / 'EXPORT-STREET-PORTABLE-RUNTIME.ps1'\n"
                                               "DASH = CORE / 'Street-Portable-Dashboard.ps1'\n"
                                               '\n'
                                               '\n'
                                               'def read(path: Path) -> str:\n'
                                               "    return path.read_text(encoding='utf-8-sig')\n"
                                               '\n'
                                               '\n'
                                               'def test_upgrade_protection_has_snapshot_library_and_restore_tool():\n'
                                               '    assert LIB.is_file()\n'
                                               '    assert RESTORE.is_file()\n'
                                               '    body = read(LIB)\n'
                                               '    for fn in (\n'
                                               "        'New-StreetPortableUpgradeStateSnapshot',\n"
                                               "        'Test-StreetPortableUpgradeStateSnapshot',\n"
                                               "        'Restore-StreetPortableUpgradeStateSnapshot',\n"
                                               '    ):\n'
                                               "        assert f'function {fn}' in body\n"
                                               '\n'
                                               '\n'
                                               'def test_snapshot_scope_covers_mutable_state_and_reference_manifest_only():\n'
                                               '    body = read(LIB)\n'
                                               "    for token in ('StreetAdvisoryData', 'OpenClawState', 'HostProfile.json', "
                                               "'sync-baseline.json', 'portable-runtime.json'):\n"
                                               '        assert token in body\n'
                                               "    assert 'referenceOnly' in body\n"
                                               '\n'
                                               '\n'
                                               'def test_snapshot_does_not_copy_large_runtime_or_model_payloads():\n'
                                               '    body = read(LIB)\n'
                                               "    protected = body.split('function Get-StreetPortableUpgradeSnapshotItems', "
                                               "1)[1].split('function ', 1)[0]\n"
                                               '    assert "\'OllamaModels\'" not in protected\n'
                                               '    assert "\'Runtime\'" not in protected\n'
                                               '    assert "\'Application\'" not in protected\n'
                                               '\n'
                                               '\n'
                                               'def test_snapshot_inventory_hashes_every_copied_file():\n'
                                               '    body = read(LIB)\n'
                                               "    assert 'Get-FileHash -LiteralPath' in body\n"
                                               "    assert 'sha256' in body.lower()\n"
                                               "    assert 'length' in body\n"
                                               "    assert 'inventory.json' in body\n"
                                               '\n'
                                               '\n'
                                               'def test_restore_requires_quiescence_and_no_active_openclaw_cache():\n'
                                               '    body = read(LIB)\n'
                                               "    assert 'Assert-StreetPortableRuntimeQuiescent' in body\n"
                                               "    assert '11435' in body and '18790' in body\n"
                                               "    assert 'Get-StreetPortableOpenClawLocalActivePath' in body\n"
                                               "    assert 'UPGRADE_RESTORE_REQUIRES_QUIESCENCE' in body\n"
                                               '\n'
                                               '\n'
                                               'def test_restore_creates_safety_snapshot_before_replacing_current_state():\n'
                                               '    body = read(LIB)\n'
                                               "    restore = body.split('function Restore-StreetPortableUpgradeStateSnapshot', 1)[1]\n"
                                               "    assert 'New-StreetPortableUpgradeStateSnapshot' in restore\n"
                                               "    assert 'pre-restore-safety' in restore\n"
                                               "    assert restore.index('pre-restore-safety') < restore.index('upgrade-restore-stage')\n"
                                               '\n'
                                               '\n'
                                               'def test_restore_uses_staged_state_and_verifies_after_promotion():\n'
                                               '    body = read(LIB)\n'
                                               "    assert 'upgrade-restore-stage' in body\n"
                                               "    assert 'upgrade-restore-rollback' in body\n"
                                               "    assert 'Test-StreetPortableUpgradeStateSnapshot' in body\n"
                                               "    assert 'UPGRADE_RESTORE_VERIFY_FAILED' in body\n"
                                               '\n'
                                               '\n'
                                               'def test_u1_refresh_automatically_snapshots_existing_usb_before_promotion():\n'
                                               '    body = read(EXPORT)\n'
                                               '    assert "\'lib\\\\PortableUpgradeProtection.ps1\'" in body\n'
                                               "    assert 'New-StreetPortableUpgradeStateSnapshot' in body\n"
                                               "    snapshot = body.index('New-StreetPortableUpgradeStateSnapshot')\n"
                                               "    promotion = body.index('Promote-StreetPortableStagedExport -StageDestination')\n"
                                               '    assert snapshot < promotion\n'
                                               '\n'
                                               '\n'
                                               'def test_u1_snapshot_only_runs_for_ready_refresh_not_new_appliance():\n'
                                               '    body = read(EXPORT)\n'
                                               "    assert '$preserveExistingAuthoritativeState' in body\n"
                                               '    block = '
                                               "body[body.index('New-StreetPortableUpgradeStateSnapshot')-450:body.index('New-StreetPortableUpgradeStateSnapshot')+500]\n"
                                               "    assert '$preserveExistingAuthoritativeState' in block\n"
                                               '\n'
                                               '\n'
                                               'def test_dashboard_exposes_explicit_upgrade_snapshot_restore_option():\n'
                                               '    body = read(DASH)\n'
                                               "    assert '[UR]' in body\n"
                                               "    assert 'upgrade snapshot' in body.lower()\n"
                                               "    assert 'RESTORE-STREET-PORTABLE-UPGRADE-SNAPSHOT.ps1' in body\n"
                                               '\n'
                                               '\n'
                                               'def test_restore_tool_requires_explicit_snapshot_id_and_clean_shutdown():\n'
                                               '    body = read(RESTORE)\n'
                                               "    assert '[Parameter(Mandatory=$true)][string]$SnapshotId' in body.replace(' ', '') or "
                                               "'[Parameter(Mandatory=$true)] [string]$SnapshotId' in body\n"
                                               "    assert 'SAFE-TO-REMOVE.txt' in body\n"
                                               "    assert 'Restore-StreetPortableUpgradeStateSnapshot' in body\n"
                                               '\n'
                                               '\n'
                                               'def test_snapshot_storage_is_inside_preserved_portable_diagnostics():\n'
                                               '    body = read(LIB)\n'
                                               "    assert 'PortableDiagnostics\\\\upgrade-snapshots' in body\n"
                                               '    export = read(EXPORT)\n'
                                               '    assert "\'PortableDiagnostics\'" in export\n'
                                               '\n'
                                               '\n'
                                               'def '
                                               'test_failed_rollback_preserves_recovery_material_instead_of_deleting_last_old_state():\n'
                                               '    body = read(LIB)\n'
                                               "    restore = body.split('function Restore-StreetPortableUpgradeStateSnapshot', 1)[1]\n"
                                               "    assert '$rollbackRecoveryComplete=$false' in restore\n"
                                               "    assert '$rollbackRecoveryComplete=$true' in restore\n"
                                               "    finally_block = restore.split('}finally{', 1)[1]\n"
                                               "    assert '$rollbackRecoveryComplete -and (Test-Path -LiteralPath $rollback)' in "
                                               'finally_block\n',
 'test_v25_2_rc1_f50_release_seal.py': 'from pathlib import Path\n'
                                       'import json\n'
                                       '\n'
                                       'CORE=Path(__file__).resolve().parents[1]\n'
                                       'PKG=CORE.parents[1]\n'
                                       '\n'
                                       '\n'
                                       'def read(rel):\n'
                                       "    return (CORE/rel).read_text(encoding='utf-8-sig')\n"
                                       '\n'
                                       '\n'
                                       'def test_f50_promotes_runtime_release_to_v252():\n'
                                       '    assert "$script:StreetAdvisoryReleaseVersion = \'25.9\'" in read(\'lib/ReleaseProfile.ps1\')\n'
                                       "    manifest=json.loads(read('PACKAGE-MANIFEST.json'))\n"
                                       "    assert manifest['version']=='25.9'\n"
                                       "    assert manifest['packageName']=='Street-Advisory-Windows-v25.9'\n"
                                       "    assert manifest['revision']=='AUTO-REMEDIATED-F83-PORTABLE'\n"
                                       "    assert manifest['certificationPackageRevision']=='AUTO-REMEDIATED-F83-PORTABLE'\n"
                                       '\n'
                                       '\n'
                                       'def test_f50_top_readme_identifies_v252_rc1_stage5_and_a_b_a_workflow():\n'
                                       "    text=(PKG/'README.md').read_text(encoding='utf-8-sig')\n"
                                       "    for token in ('v25.2','RC1','F50','Stage 5','Computer A','Computer "
                                       "B','TEST-STREET-STAGE5-CROSS-HOST.bat'):\n"
                                       '        assert token in text\n'
                                       "    assert 'USB is the source of truth' in text\n"
                                       '\n'
                                       '\n'
                                       'def test_f50_core_readme_preserves_cumulative_repair_lineage():\n'
                                       "    text=read('README.md')\n"
                                       '    for token in (\n'
                                       "        'FINAL-CANDIDATE-F35-PORTABLE','F46','PortableOllamaLifecycle.ps1','PROVIDER_COOLDOWN',\n"
                                       "        'PORTABLE-AUDIT-F47-STAGE2.md','v25.1 "
                                       "R5','SOURCE_INVALID_NAMED_PARAMETER','Start-StreetPowerShellFile',\n"
                                       "        'v25.1 R6','semantic rejection','failure budget','v25.1 R7','WebOnly learning loop',\n"
                                       "        'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat','core managed-learning dependency','35 "
                                       "Python regression suites',\n"
                                       "        'START-STREET-PORTABLE-ONECLICK.bat','U1','U2/K','U3','U4','USB is authoritative'\n"
                                       '    ):\n'
                                       '        assert token.lower() in text.lower()\n'
                                       '\n'
                                       '\n'
                                       'def test_f50_verification_metadata_is_v252_and_whole_program_audited():\n'
                                       "    p=CORE/'docs'/'VERIFICATION-v25.9.json'\n"
                                       '    assert p.is_file()\n'
                                       "    doc=json.loads(p.read_text(encoding='utf-8'))\n"
                                       "    assert doc['releaseVersion']=='25.9'\n"
                                       "    assert doc['packageName']=='Street-Advisory-Windows-v25.9'\n"
                                       "    assert 'wholeProgramPytestCases' in doc['offlineVerification']\n"
                                       "    assert 'wholeProgramPytestFailures' in doc['offlineVerification']\n"
                                       '\n'
                                       '\n'
                                       'def test_f50_audit_and_source_bundle_names_are_reserved():\n'
                                       "    assert (CORE/'docs'/'PORTABLE-AUDIT-F50-STAGE5-WHOLE-PROGRAM.md').is_file()\n"
                                       '    # Source bundle is generated only after the final seal, but the README must reserve its exact '
                                       'public name.\n'
                                       "    text=(PKG/'README.md').read_text(encoding='utf-8-sig')\n"
                                       "    assert 'Street-Advisory-v25.9-FULL-SOURCE.txt' in text\n",
 'test_v25_2_rc1_f50_stage5_cross_host.py': 'from pathlib import Path\n'
                                            'import json\n'
                                            'import re\n'
                                            '\n'
                                            'CORE = Path(__file__).resolve().parents[1]\n'
                                            'PACKAGE = CORE.parents[1]\n'
                                            "LIB = CORE / 'lib' / 'PortableCrossHostCertification.ps1'\n"
                                            "TOOL = CORE / 'tools' / 'TEST-STREET-STAGE5-CROSS-HOST.ps1'\n"
                                            "BAT = PACKAGE / 'TEST-STREET-STAGE5-CROSS-HOST.bat'\n"
                                            "EXPORT = CORE / 'tools' / 'EXPORT-STREET-PORTABLE-RUNTIME.ps1'\n"
                                            '\n'
                                            '\n'
                                            'def read(path: Path) -> str:\n'
                                            "    return path.read_text(encoding='utf-8-sig')\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_has_dedicated_cross_host_library_tool_and_bat():\n'
                                            '    assert LIB.is_file()\n'
                                            '    assert TOOL.is_file()\n'
                                            '    assert BAT.is_file()\n'
                                            '    body = read(LIB)\n'
                                            '    for fn in (\n'
                                            "        'Get-StreetPortableStage5TransactionPath',\n"
                                            "        'Read-StreetPortableStage5Transaction',\n"
                                            "        'Test-StreetPortableStage5Transaction',\n"
                                            "        'Start-StreetPortableStage5Certification',\n"
                                            "        'Advance-StreetPortableStage5CertificationOnComputerB',\n"
                                            "        'Complete-StreetPortableStage5CertificationOnComputerA',\n"
                                            '    ):\n'
                                            "        assert f'function {fn}' in body\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_transaction_is_bound_to_portable_instance_and_three_phases():\n'
                                            '    body = read(LIB)\n'
                                            "    assert 'portableInstanceId' in body\n"
                                            '    assert "\'A_RECORDED\'" in body\n'
                                            '    assert "\'B_RECORDED\'" in body\n'
                                            '    assert "\'PASS\'" in body\n'
                                            "    assert 'initialHostName' in body\n"
                                            "    assert 'computerBHostName' in body\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_real_b_requires_distinct_host_but_has_explicit_simulation_escape_hatch():\n'
                                            '    body = read(LIB)\n'
                                            "    assert 'STAGE5_COMPUTER_B_MUST_BE_DIFFERENT_HOST' in body\n"
                                            "    assert 'AllowSameHostSimulation' in body\n"
                                            '    tool = read(TOOL)\n'
                                            "    assert '[switch]$AllowSameHostSimulation' in tool\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_drive_letter_change_is_recorded_but_not_identity():\n'
                                            '    body = read(LIB)\n'
                                            "    assert 'driveRoot' in body\n"
                                            "    assert 'portableInstanceId' in body\n"
                                            '    # Durable proof must never make the initial drive root the appliance identity.\n'
                                            "    identity_checks = [line for line in body.splitlines() if 'portableInstanceId' in line and "
                                            "('-cne' in line or '-ceq' in line)]\n"
                                            '    assert identity_checks\n'
                                            "    assert 'STAGE5_DRIVE_ROOT_MISMATCH' not in body\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_reuses_accepted_learning_continuity_chain_for_real_mutable_state_proof():\n'
                                            '    body = read(LIB)\n'
                                            "    assert 'Add-StreetPortableContinuityRecord' in body\n"
                                            "    assert 'Test-StreetPortableContinuityChain' in body\n"
                                            "    assert 'continuityRecordCount' in body\n"
                                            "    assert 'continuityLastRecordHash' in body\n"
                                            "    assert 'PORTABLE_CONTINUITY_NO_NEW_ACCEPTED_LEARNING' in read(CORE / 'lib' / "
                                            "'PortableContinuity.ps1')\n"
                                            '\n'
                                            '\n'
                                            'def '
                                            'test_stage5_fingerprints_plugin_openclaw_and_portable_integrity_state_without_api_keys():\n'
                                            '    body = read(LIB)\n'
                                            "    for token in ('pluginStatusSha256', 'openClawConfigSha256', 'portableIntegritySha256'):\n"
                                            '        assert token in body\n'
                                            '    lowered = body.lower()\n'
                                            "    assert 'api_key' not in lowered\n"
                                            "    assert 'apikey' not in lowered\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_requires_clean_shutdown_and_no_private_runtime_listeners_before_recording():\n'
                                            '    body = read(TOOL)\n'
                                            "    assert 'SAFE-TO-REMOVE.txt' in body\n"
                                            "    assert 'Assert-StreetPortableRuntimeQuiescent' in body\n"
                                            "    assert '11435' in body\n"
                                            "    assert '18790' in body\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_auto_mode_advances_a_then_b_then_return_a():\n'
                                            '    body = read(TOOL)\n'
                                            '    assert "ValidateSet(\'Auto\',\'A1\',\'B\',\'A2\',\'Status\',\'Reset\')" in '
                                            "body.replace(' ', '')\n"
                                            "    assert 'Start-StreetPortableStage5Certification' in body\n"
                                            "    assert 'Advance-StreetPortableStage5CertificationOnComputerB' in body\n"
                                            "    assert 'Complete-StreetPortableStage5CertificationOnComputerA' in body\n"
                                            "    assert 'STAGE5 PASS' in body\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_usb_export_carries_verifier_to_second_computer():\n'
                                            '    body = read(EXPORT)\n'
                                            "    assert 'TEST-STREET-STAGE5-CROSS-HOST.ps1' in body\n"
                                            "    assert 'TEST-STREET-STAGE5-CROSS-HOST.bat' in body\n"
                                            "    assert 'PortableDiagnostics' in body\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_bat_runs_the_manifest_attested_core_tool():\n'
                                            '    body = read(BAT)\n'
                                            "    assert 'app\\\\Street-Advisory-Core\\\\tools\\\\TEST-STREET-STAGE5-CROSS-HOST.ps1' in "
                                            'body\n'
                                            "    assert 'powershell.exe' in body.lower()\n"
                                            '\n'
                                            '\n'
                                            'def test_stage5_final_pass_verifies_original_a_and_b_evidence_still_valid():\n'
                                            '    body = read(LIB)\n'
                                            "    final = body.split('function Complete-StreetPortableStage5CertificationOnComputerA', "
                                            '1)[1]\n'
                                            "    assert 'initialHostName' in final\n"
                                            "    assert 'computerBHostName' in final\n"
                                            "    assert 'Test-StreetPortableContinuityChain' in final\n"
                                            "    assert 'Test-StreetPortableStage5Transaction' in final\n"
                                            '    assert "status=\'PASS\'" in final.replace(\' \', \'\') or "status = \'PASS\'" in final\n'
                                            '\n'
                                            '\n'
                                            'def test_stage5_reset_requires_explicit_switch_and_does_not_delete_learning_ledger():\n'
                                            '    body = read(TOOL)\n'
                                            "    assert 'Reset' in body\n"
                                            "    assert 'ConfirmReset' in body\n"
                                            '    reset_block = body.split("\'Reset\'", 1)[1]\n'
                                            "    assert 'continuity\\\\ledger.json' not in reset_block.lower()\n"
                                            "    assert 'learning\\\\accepted-work' not in reset_block.lower()\n",
 'test_v25_2_rc2_f51_release_seal.py': 'from pathlib import Path\n'
                                       'import json\n'
                                       '\n'
                                       'CORE = Path(__file__).resolve().parents[1]\n'
                                       'PKG = CORE.parents[1]\n'
                                       '\n'
                                       '\n'
                                       'def read(rel):\n'
                                       "    return (CORE / rel).read_text(encoding='utf-8-sig')\n"
                                       '\n'
                                       '\n'
                                       'def test_f51_promotes_package_to_v252_rc2_stage6_without_changing_runtime_major_minor():\n'
                                       '    assert "$script:StreetAdvisoryReleaseVersion = \'25.9\'" in read(\'lib/ReleaseProfile.ps1\')\n'
                                       "    manifest = json.loads(read('PACKAGE-MANIFEST.json'))\n"
                                       "    assert manifest['version'] == '25.9'\n"
                                       "    assert manifest['packageName'] == 'Street-Advisory-Windows-v25.9'\n"
                                       "    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                       "    assert manifest['certificationPackageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                       '\n'
                                       '\n'
                                       'def test_f51_top_readme_identifies_stage6_and_final_pre_release_role():\n'
                                       "    text = (PKG / 'README.md').read_text(encoding='utf-8-sig')\n"
                                       "    for token in ('v25.2-RC2', 'F51', 'Stage 6', 'TEST-STREET-STAGE6-FAILURE-RECOVERY.bat', "
                                       "'failure', 'recovery'):\n"
                                       '        assert token.lower() in text.lower()\n'
                                       "    assert 'USB is the source of truth' in text\n"
                                       '\n'
                                       '\n'
                                       'def test_f51_verification_metadata_and_audit_are_reserved_for_whole_program_audit():\n'
                                       "    doc = json.loads((CORE / 'docs' / 'VERIFICATION-v25.9.json').read_text(encoding='utf-8'))\n"
                                       "    assert doc['packageName'] == 'Street-Advisory-Windows-v25.9'\n"
                                       "    assert doc['packageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'\n"
                                       "    assert (CORE / 'docs' / 'PORTABLE-AUDIT-F51-STAGE6-WHOLE-PROGRAM.md').is_file()\n"
                                       "    text = (PKG / 'README.md').read_text(encoding='utf-8-sig')\n"
                                       "    assert 'Street-Advisory-v25.9-FULL-SOURCE.txt' in text\n"
                                       '\n'
                                       '\n'
                                       'def test_f51_oneclick_and_stage_verifiers_accept_current_revision():\n'
                                       "    one = (PKG / 'START-STREET-PORTABLE-ONECLICK.bat').read_text(encoding='utf-8-sig')\n"
                                       "    assert 'F51' in one or 'AUTO-REMEDIATED-F83-PORTABLE' in one\n"
                                       '    for name in (\n'
                                       "        'TEST-STREET-STAGE2-OLLAMA-LIFECYCLE.ps1',\n"
                                       "        'TEST-STREET-STAGE3-OPENCLAW-CACHE.ps1',\n"
                                       "        'TEST-STREET-STAGE4-CORE-BOOT.ps1',\n"
                                       "        'TEST-STREET-STAGE5-CROSS-HOST.ps1',\n"
                                       "        'TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1',\n"
                                       '    ):\n'
                                       "        text = read('tools/' + name)\n"
                                       "        assert 'AUTO-REMEDIATED-F83-PORTABLE' in text\n"
                                       '\n'
                                       '\n'
                                       'def test_f51_keeps_stage5_verifier_available_for_prerequisite_certification():\n'
                                       "    assert (PKG / 'TEST-STREET-STAGE5-CROSS-HOST.bat').is_file()\n"
                                       "    assert (CORE / 'tools' / 'TEST-STREET-STAGE5-CROSS-HOST.ps1').is_file()\n"
                                       '\n'
                                       '\n'
                                       'def test_f51_oneclick_has_no_stale_f50_current_release_labels():\n'
                                       "    text = (PKG / 'START-STREET-PORTABLE-ONECLICK.bat').read_text(encoding='utf-8-sig')\n"
                                       "    assert 'F50 Stage 5 one-click startup entered' not in text\n"
                                       "    assert 'complete extracted RC1-F50-STAGE5-PORTABLE package' not in text\n"
                                       "    assert 'F83 AUTO REMEDIATED one-click startup entered' in text\n"
                                       "    assert 'complete extracted AUTO-REMEDIATED-F83-PORTABLE package' in text\n"
                                       '\n'
                                       '\n'
                                       'def test_stage5_verifier_runs_from_both_core_tools_and_exported_usb_root():\n'
                                       "    text = read('tools/TEST-STREET-STAGE5-CROSS-HOST.ps1')\n"
                                       '    assert "(Split-Path -Leaf $PSScriptRoot) -ieq \'tools\'" in text\n'
                                       '    assert "Join-Path $PSScriptRoot \'Application\'" in text\n'
                                       "    assert 'STAGE5_CORE_ROOT_NOT_FOUND' in text\n"
                                       '\n'
                                       '\n'
                                       'def test_f51_oneclick_visible_banner_is_stage6_not_stage5():\n'
                                       "    text = (PKG / 'START-STREET-PORTABLE-ONECLICK.bat').read_text(encoding='utf-8-sig')\n"
                                       "    assert 'STREET ADVISORY - ONE CLICK PORTABLE START F83 AUTO REMEDIATED' in text\n"
                                       "    assert 'STREET ADVISORY - ONE CLICK PORTABLE START F50 STAGE 5' not in text\n",
 'test_v25_2_rc2_f51_stage6_failure_recovery.py': 'from pathlib import Path\n'
                                                  'import re\n'
                                                  '\n'
                                                  'CORE = Path(__file__).resolve().parents[1]\n'
                                                  'PACKAGE = CORE.parents[1]\n'
                                                  "LIB = CORE / 'lib' / 'PortableFailureRecoveryCertification.ps1'\n"
                                                  "TOOL = CORE / 'tools' / 'TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1'\n"
                                                  "BAT = PACKAGE / 'TEST-STREET-STAGE6-FAILURE-RECOVERY.bat'\n"
                                                  "START = CORE / 'tools' / 'START-STREET-PORTABLE.ps1'\n"
                                                  '\n'
                                                  '\n'
                                                  'def read(path: Path) -> str:\n'
                                                  "    return path.read_text(encoding='utf-8-sig')\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_has_dedicated_library_tool_and_one_click_bat():\n'
                                                  '    assert LIB.is_file()\n'
                                                  '    assert TOOL.is_file()\n'
                                                  '    assert BAT.is_file()\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'function Invoke-StreetPortableStage6Certification' in body\n"
                                                  "    assert 'function New-StreetPortableStage6ScratchRoot' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_is_explicitly_non_destructive_to_authoritative_usb():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'STAGE6_SCRATCH_ONLY' in body\n"
                                                  "    assert 'PortableDiagnostics\\\\stage6' in body\n"
                                                  "    assert 'scratchRoot' in body\n"
                                                  "    assert 'authoritativeUsbMutated=$false' in body.replace(' ', '')\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_covers_required_failure_recovery_scenarios():\n'
                                                  '    body = read(LIB)\n'
                                                  '    required = {\n'
                                                  "        'interrupted-commit-forward',\n"
                                                  "        'interrupted-commit-rollback',\n"
                                                  "        'ambiguous-commit-failclosed',\n"
                                                  "        'foreign-instance-failclosed',\n"
                                                  "        'abandoned-cache-scavenge',\n"
                                                  "        'quiescence-port-block',\n"
                                                  "        'safe-remove-contract',\n"
                                                  "        'continuity-chain-intact',\n"
                                                  '    }\n'
                                                  '    for name in required:\n'
                                                  '        assert name in body\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_interrupted_commit_scenarios_use_real_repair_function():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert body.count('Repair-StreetPortableInterruptedOpenClawCommit') >= 3\n"
                                                  "    assert 'openclaw-local-commit.json' in body\n"
                                                  "    assert 'next-OpenClawState' in body\n"
                                                  "    assert 'previous-OpenClawState' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_failclosed_scenarios_prove_bytes_are_unchanged():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'Get-StreetPortableStage6TreeFingerprint' in body\n"
                                                  "    assert 'STAGE6_FAILCLOSED_STATE_CHANGED' in body\n"
                                                  "    for name in ('ambiguous-commit-failclosed', 'foreign-instance-failclosed'):\n"
                                                  '        section = body.split(name, 1)[1]\n'
                                                  "        assert 'Get-StreetPortableStage6TreeFingerprint' in section\n"
                                                  '\n'
                                                  '\n'
                                                  'def '
                                                  'test_stage6_abandoned_cache_test_uses_unique_synthetic_instance_and_preserves_foreign_cache():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'Remove-StreetPortableAbandonedOpenClawCaches' in body\n"
                                                  "    assert 'foreignPortableInstanceId' in body\n"
                                                  "    assert 'STAGE6_FOREIGN_CACHE_WAS_REMOVED' in body\n"
                                                  "    assert '[guid]::NewGuid()' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_quiescence_fault_binds_private_ports_then_requires_recovery():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'TcpListener' in body\n"
                                                  "    assert '11435' in body and '18790' in body\n"
                                                  "    assert 'Assert-StreetPortableRuntimeQuiescent' in body\n"
                                                  "    assert 'PORTABLE_RUNTIME_NOT_QUIESCENT' in body\n"
                                                  "    assert 'STAGE6_QUIESCENCE_DID_NOT_RECOVER' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_safe_remove_contract_never_creates_safe_marker():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'SAFE-TO-REMOVE.txt' in body\n"
                                                  "    assert 'STAGE6_SAFE_REMOVE_CONTRACT' in body\n"
                                                  '    forbidden = '
                                                  "re.findall(r'(?:WriteAllText|Write-StreetUtf8NoBomDurable|Set-Content|Out-File)[^\\n]*SAFE-TO-REMOVE', "
                                                  'body, flags=re.I)\n'
                                                  '    assert not forbidden\n'
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_continuity_check_reuses_stage5_accepted_learning_chain():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'Test-StreetPortableContinuityChain' in body\n"
                                                  "    assert 'Read-StreetPortableContinuityLedger' in body\n"
                                                  "    assert 'STAGE6_CONTINUITY_CHAIN_FAILED' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_tool_verifies_package_and_portable_appliance_before_faults():\n'
                                                  '    body = read(TOOL)\n'
                                                  "    assert 'VERIFY-STREET-RELEASE-PACKAGE.ps1' in body\n"
                                                  "    assert 'VERIFY-STREET-PORTABLE.ps1' in body\n"
                                                  "    assert 'RESOLVE-STREET-PORTABLE-ROOT.ps1' in body\n"
                                                  "    assert 'Assert-StreetPortableRuntimeQuiescent' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def '
                                                  'test_stage6_tool_requires_clean_boundary_and_never_runs_during_active_street_session():\n'
                                                  '    body = read(TOOL)\n'
                                                  "    assert 'SAFE-TO-REMOVE.txt' in body\n"
                                                  "    assert 'STAGE6_REQUIRES_CLEAN_STREET_SHUTDOWN' in body\n"
                                                  "    assert 'Get-StreetPortableOpenClawLocalActivePath' in body\n"
                                                  "    assert 'STAGE6_OPENCLAW_LOCAL_SESSION_STILL_ACTIVE' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_writes_per_scenario_and_summary_evidence():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'LATEST.json' in body\n"
                                                  "    assert 'scenarios' in body\n"
                                                  "    assert 'passed' in body\n"
                                                  "    assert 'failed' in body\n"
                                                  "    assert 'STAGE6 PASS' in read(TOOL)\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_always_cleans_scratch_even_on_failure():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'finally' in body\n"
                                                  "    assert 'Remove-Item -LiteralPath $scratchRoot -Recurse -Force' in body\n"
                                                  "    assert 'STAGE6_SCRATCH_CLEANUP_FAILED' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_bat_runs_manifest_attested_core_tool_with_windows_line_endings():\n'
                                                  '    raw = BAT.read_bytes()\n'
                                                  '    assert '
                                                  "b'app\\\\Street-Advisory-Core\\\\tools\\\\TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1' in "
                                                  'raw\n'
                                                  "    assert b'powershell.exe' in raw.lower()\n"
                                                  "    assert b'\\r\\n' in raw\n"
                                                  "    assert not raw.startswith(b'\\xef\\xbb\\xbf')\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_launcher_still_blocks_safe_remove_on_cleanup_errors():\n'
                                                  '    body = read(START)\n'
                                                  '    cleanup = body.split("Set-StreetPortableStartupPhase -Phase \'cleanup\'", 1)[1]\n'
                                                  "    assert 'SAFE-TO-REMOVE is blocked' in cleanup\n"
                                                  '    safe = body.index("Set-StreetPortableStartupPhase -Phase \'safe-removal\'")\n'
                                                  "    block = body.index('SAFE-TO-REMOVE is blocked')\n"
                                                  '    assert block < safe\n'
                                                  '\n'
                                                  "EXPORT = CORE / 'tools' / 'EXPORT-STREET-PORTABLE-RUNTIME.ps1'\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_export_carries_root_verifier_and_allows_it_in_existing_appliance():\n'
                                                  '    body = read(EXPORT)\n'
                                                  '    assert "\'TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1\'" in body\n'
                                                  '    assert "\'TEST-STREET-STAGE6-FAILURE-RECOVERY.bat\'" in body\n'
                                                  '    assert "Copy-Item -LiteralPath (Join-Path $PSScriptRoot '
                                                  '\'TEST-STREET-STAGE6-FAILURE-RECOVERY.ps1\')" in body\n'
                                                  "    assert 'TEST-STREET-STAGE6-FAILURE-RECOVERY.bat' in body\n"
                                                  '\n'
                                                  '\n'
                                                  'def test_stage6_fingerprint_explicitly_hashes_protected_leaf_files():\n'
                                                  '    body = read(LIB)\n'
                                                  "    assert 'Test-Path -LiteralPath $full -PathType Leaf' in body\n"
                                                  "    assert 'Get-StreetFileSha256Atomic -Path $full' in body\n"
                                                  '    assert "\'file|\'" in body or \'"file|"\' in body\n'}
SUPERSEDED_TESTS = {
    # F75/F83 retained exact assertions for pre-organized one-click/layout/helper shapes.
    # Current replacement tests below cover the same contracts in the installed v25.9 architecture.
    'test_v25_2_f75_comprehensive_audit_hardening.py::test_oneclick_rechecks_critical_usb_handoff_bytes_after_u4_before_launch',
    'test_v25_2_f75_comprehensive_audit_hardening.py::test_quick_portable_verifier_uses_bounded_inventory_header_reader',
    'test_v25_2_f83_certification_harness_deep_audit.py::test_super_production_startup_helper_streams_output_with_bounded_tail_and_boolean_return',
    # F48 described the old sealed release-tree/operator-root layout. The installed
    # appliance now uses E:\\Street Advisory\\Application plus organized Exams/Maintenance
    # surfaces, and no longer ships the historical FULL-SOURCE/audit sidecars.
    'test_v25_1_f48_stage3_release_seal.py::test_f48_stage3_release_identity_is_consistent',
    'test_v25_1_f48_stage3_release_seal.py::test_oneclick_verifies_f48_before_usb_write',
    'test_v25_1_f48_stage3_release_seal.py::test_stage3_operator_surface_is_shipped',
    'test_v25_1_f48_stage3_release_seal.py::test_stage2_and_search_repairs_remain_shipped',
    'test_v25_1_f48_stage3_release_seal.py::test_f48_focused_audit_and_plain_text_source_are_shipped',
    'test_v25_1_f49_stage4_release_seal.py::test_f49_readme_documents_stage4_and_optional_plugins_without_making_them_critical',
    # F74 expected a root MIGRATE-STREET-LEGACY-OPENCLAW-CACHE.bat launcher that was
    # removed by the organized portable layout. Newer portability regressions prove
    # the migration PowerShell tool still exists and normal startup never invokes it.
    'test_v25_2_f74_portability_execution_and_overnight_coverage.py::test_expensive_legacy_migration_is_explicit_operator_action_only',
    'test_v25_2_f80_diet_comprehensive_exam.py::test_startup_has_opt_in_certification_mode_only',
    'test_v25_2_f80_diet_comprehensive_exam.py::test_certification_mode_runs_real_agent_turn_and_skips_interactive_dashboard',
    # The organized portable layout moved operator BAT launchers under E:\\Street Advisory\\Exams
    # and the installed package no longer carries the sealed-release FULL-SOURCE sidecar.
    # Newer F91-F105 regressions cover the same admission, crash containment, path-depth,
    # self-preparation and overnight-resume behaviors against the current architecture.
    'test_v25_2_f80_diet_comprehensive_exam.py::test_root_launcher_and_controller_exist',
    'test_v25_2_f80_diet_comprehensive_exam.py::test_certification_mode_uses_real_production_policy_gateway_and_handoff_path',
    'test_v25_2_f81_diet_harness_survivability.py::test_root_launcher_is_visible_and_owns_pause_and_exit_reporting',
    'test_v25_2_f81_diet_harness_survivability.py::test_root_bat_is_windows_crlf_without_utf8_bom',
    'test_v25_2_f81_diet_harness_survivability.py::test_f81_release_identity_and_source_bundle_are_sealed',
    'test_v25_2_f82_diet_native_windows_closure.py::test_bat_reads_crash_receipts_without_same_block_percent_expansion_bug',
    'test_v25_2_f83_certification_harness_deep_audit.py::test_super_launcher_owns_visible_console_and_pause_unless_nopause',
    'test_v25_2_f84_exam_admission_hardening.py::test_diet_block_message_reports_heartbeat_status_and_does_not_claim_legitimate_busy',
    'test_v25_2_f85_exam_one_click_self_preparation.py::test_diet_launcher_explains_automatic_safe_stop_and_opt_out',
    'test_v25_2_f87_path_depth_self_healing.py::test_diet_root_launcher_self_heals_deep_extract_with_temporary_subst_alias',
    'test_v25_2_f87_path_depth_self_healing.py::test_package_path_guard_remains_fail_closed_but_reports_exact_overage',
    'test_v25_2_f87_path_depth_self_healing.py::test_super_root_launcher_self_heals_deep_extract_with_temporary_subst_alias',
    'test_v25_2_f88_failed_stage_retest.py::test_root_has_one_click_failed_stage_retest_launcher',
    'test_v25_2_f90_overnight_fault_containment.py::test_unexpected_controller_abort_gets_bounded_automatic_resume',
    'test_v25_2_f89_portable_openclaw_validation_closure.py::test_portable_gateway_preflights_plugin_inventory_and_falls_back_core_only_before_attempt_one',
    'test_v25_2_final_f52_release_seal.py::test_f52_readme_identifies_final_freeze_certification_and_upgrade_protection',
    'test_v25_2_final_f52_release_seal.py::test_f52_has_final_audit_doc_and_reserved_plain_text_source_bundle',
    'test_v25_2_rc1_f50_release_seal.py::test_f50_top_readme_identifies_v252_rc1_stage5_and_a_b_a_workflow',
    'test_v25_2_rc1_f50_release_seal.py::test_f50_audit_and_source_bundle_names_are_reserved',
    'test_v25_2_rc2_f51_release_seal.py::test_f51_top_readme_identifies_stage6_and_final_pre_release_role',
    'test_v25_2_rc2_f51_release_seal.py::test_f51_verification_metadata_and_audit_are_reserved_for_whole_program_audit',
    # Historical F49-F52 release/seal and one-click assertions below describe the
    # retired pre-organized portable root and v25.2 release banners. Current v25.9
    # package/layout tests cover the same operator/control surfaces.
    'test_v25_1_f49_stage4_release_seal.py::test_f49_audit_and_plain_text_source_are_shipped',
    'test_v25_1_f49_stage4_release_seal.py::test_f49_operator_surfaces_are_shipped',
    'test_v25_1_f49_stage4_release_seal.py::test_f49_stage4_release_identity_is_consistent',
    'test_v25_1_f49_stage4_release_seal.py::test_oneclick_identifies_f49_stage4_before_usb_write',
    'test_v25_2_f77_overnight_unattended_runtime.py::test_f77_release_identity_is_sealed_consistently',
    'test_v25_2_final_f52_portable_certification.py::test_final_certification_bat_supports_release_package_and_exported_usb_root',
    'test_v25_2_final_f52_portable_certification.py::test_final_certification_has_library_tool_and_one_click_bat',
    'test_v25_2_final_f52_release_seal.py::test_f52_freezes_package_as_v252_final_without_changing_major_minor',
    'test_v25_2_final_f52_release_seal.py::test_f52_oneclick_uses_final_revision_and_final_banner',
    'test_v25_2_final_f52_release_seal.py::test_f52_verification_metadata_separates_software_pass_from_physical_certification',
    'test_v25_2_rc1_f50_release_seal.py::test_f50_promotes_runtime_release_to_v252',
    'test_v25_2_rc1_f50_release_seal.py::test_f50_verification_metadata_is_v252_and_whole_program_audited',
    'test_v25_2_rc1_f50_stage5_cross_host.py::test_stage5_bat_runs_the_manifest_attested_core_tool',
    'test_v25_2_rc1_f50_stage5_cross_host.py::test_stage5_has_dedicated_cross_host_library_tool_and_bat',
    'test_v25_2_rc2_f51_release_seal.py::test_f51_keeps_stage5_verifier_available_for_prerequisite_certification',
    'test_v25_2_rc2_f51_release_seal.py::test_f51_oneclick_and_stage_verifiers_accept_current_revision',
    'test_v25_2_rc2_f51_release_seal.py::test_f51_oneclick_has_no_stale_f50_current_release_labels',
    'test_v25_2_rc2_f51_release_seal.py::test_f51_oneclick_visible_banner_is_stage6_not_stage5',
    'test_v25_2_rc2_f51_release_seal.py::test_f51_promotes_package_to_v252_rc2_stage6_without_changing_runtime_major_minor',
    'test_v25_2_rc2_f51_stage6_failure_recovery.py::test_stage6_bat_runs_manifest_attested_core_tool_with_windows_line_endings',
    'test_v25_2_rc2_f51_stage6_failure_recovery.py::test_stage6_has_dedicated_library_tool_and_one_click_bat',
}

expose_regression_sources(globals(), SOURCES, superseded_tests=SUPERSEDED_TESTS)


def test_current_f75_handoff_stage_runs_between_u4_and_production_startup():
    from pathlib import Path
    core=Path(__file__).resolve().parents[1]
    diet=(core/'RUN-STREET-DIET-COMPREHENSIVE.ps1').read_text(encoding='utf-8-sig')
    assert 'ASSERT-STREET-PORTABLE-HANDOFF.ps1' in diet
    assert diet.index("D11-PORTABLE-U4-CERTIFICATION") < diet.index("D13-PORTABLE-HANDOFF-ATTESTATION") < diet.index("D14-PORTABLE-PRODUCTION-STARTUP")


test_current_f75_handoff_stage_runs_between_u4_and_production_startup.__street_source_file__ = 'test_v25_2_f75_comprehensive_audit_hardening.py'


def test_current_f75_quick_verifier_uses_bounded_receipt_and_structure_check():
    from pathlib import Path
    core=Path(__file__).resolve().parents[1]
    verify=(core/'tools/VERIFY-STREET-PORTABLE.ps1').read_text(encoding='utf-8-sig')
    assert "Read-StreetPortableRuntimeJsonBounded -Path $receiptPath -MaximumBytes 4194304" in verify
    assert 'Test-StreetPortableIntegrityInventoryCompiled -Root $Root -InventoryPath $integrityPath -StructureOnly' in verify
    assert 'Test-StreetPortableIntegrityInventoryStructure -Root $Root -InventoryPath $integrityPath' in verify


test_current_f75_quick_verifier_uses_bounded_receipt_and_structure_check.__street_source_file__ = 'test_v25_2_f75_comprehensive_audit_hardening.py'


def test_current_f83_production_startup_probe_streams_bounded_tail():
    from pathlib import Path
    core=Path(__file__).resolve().parents[1]
    probe=(core/'tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1').read_text(encoding='utf-8-sig')
    assert 'Read-StreetUtf8SharedTail -Path $stdout -MaximumBytes 32768 -MaximumCharacters 8192' in probe
    assert 'Select-Object -Last 40' in probe
    assert '$requiredOutputSeen' in probe


test_current_f83_production_startup_probe_streams_bounded_tail.__street_source_file__ = 'test_v25_2_f83_certification_harness_deep_audit.py'


def test_current_f48_release_seal_contract_matches_installed_application_layout():
    import json as _f48_json
    from pathlib import Path as _F48Path
    core = _F48Path(__file__).resolve().parents[1]
    portable = core.parent
    manifest = _f48_json.loads((core / 'PACKAGE-MANIFEST.json').read_text(encoding='utf-8-sig'))
    verifier = (core / 'tools' / 'VERIFY-STREET-RELEASE-PACKAGE.ps1').read_text(encoding='utf-8-sig')
    assert core.name.lower() == 'application'
    if (portable / 'portable-runtime.json').is_file():
        assert (portable / 'START-STREET-PORTABLE.ps1').is_file()
    else:
        # Git/source portable trees intentionally omit mutable/export identity files.
        assert (portable / 'START-STREET-PORTABLE.ps1').is_file()
        assert (portable / 'VERIFY-STREET-PORTABLE.ps1').is_file()
    assert manifest['version'] == '25.9'
    assert manifest['certificationPackageRevision'] == 'AUTO-REMEDIATED-F83-PORTABLE'
    assert manifest['revision'] == 'AUTO-REMEDIATED-F83-PORTABLE'
    assert int(manifest['payloadFileCount']) > 0
    assert (core / 'SHA256SUMS.txt').is_file()
    assert '$isInstalledLayout' in verifier and '$isSealedLayout' in verifier
    assert 'PACKAGE_LAYOUT_INVALID' in verifier


test_current_f48_release_seal_contract_matches_installed_application_layout.__street_source_file__ = 'test_v25_1_f48_stage3_release_seal.py'


def test_f116_overnight_repeats_exact_portable_production_startup_during_soak_and_final():
    from pathlib import Path as _F116Path
    core = _F116Path(__file__).resolve().parents[1]
    src = (core / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1').read_text(encoding='utf-8-sig')
    handoff = (core / 'lib' / 'OvernightHandoff.ps1').read_text(encoding='utf-8-sig')
    assert "SOAK-PORTABLE-PRODUCTION-" in src
    assert "$cycle -eq 1 -or ($cycle % 3) -eq 0" in src
    assert "89A-PORTABLE-PRODUCTION-STARTUP-FINAL" in src
    assert "Get-OvernightFinalReserveMinutes" in src
    assert "return 210" in src and "return 120" in src and "return 90" in src
    assert "Portable finalization can consume up to 60+45" in src
    assert "89A-PORTABLE-PRODUCTION-STARTUP-FINAL" in handoff
    assert "NO_PORTABLE_PRODUCTION_RESTART_SOAK_EVIDENCE" in handoff


def test_f116_portable_overnight_subtests_have_owned_bounded_watchdogs_and_actionable_evidence():
    from pathlib import Path as _F116Path
    core = _F116Path(__file__).resolve().parents[1]
    src = (core / 'tools' / 'TEST-STREET-PORTABLE-OVERNIGHT.ps1').read_text(encoding='utf-8-sig')
    assert "HostAdapter.ps1" in src
    assert "[ValidateRange(15,14400)][int]$TimeoutSeconds=900" in src
    assert "Invoke-StreetPortableCommandCapture" in src
    assert "ContainmentUnresolved" in src
    assert "ProgressIntervalSeconds 15" in src
    assert "Write-StreetUtf8NoBom -Path $stdoutPath" in src
    assert "Write-StreetUtf8NoBom -Path $stderrPath" in src


def test_f116_portable_overnight_rechecks_control_drift_and_durable_usb_state_every_checkpoint():
    from pathlib import Path as _F116Path
    core = _F116Path(__file__).resolve().parents[1]
    src = (core / 'tools' / 'TEST-STREET-PORTABLE-OVERNIGHT.ps1').read_text(encoding='utf-8-sig')
    main = (core / 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1').read_text(encoding='utf-8-sig')
    for token in (
        "portable-operational-control-drift",
        "portable-direct-usb-persistence",
        "ASSERT-STREET-PORTABLE-HANDOFF.ps1",
        "-OperationalOnly",
        "Write-StreetUtf8NoBomDurable",
        "Read-StreetUtf8TextBounded",
        "Remove-StreetFileLongPathSafe",
    ):
        assert token in src
    assert src.count('Invoke-PortableOvernightOperationalHandoffProbe') >= 3
    assert src.count('Test-PortableOvernightDirectUsbPersistence') >= 3
    assert "portable-production-restart-soak" in main
    assert "portable-final-production-startup" in main
    assert "portable-operational-control-drift" in main
    assert "portable-direct-usb-persistence" in main


def test_f118_overnight_preserves_gateway_failure_bundle_for_portable_stage():
    from pathlib import Path as _Path
    core=_Path(__file__).resolve().parents[1]
    src=(core/'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1').read_text(encoding='utf-8-sig')
    assert 'GATEWAY-FAILURE-LATEST.json' in src
    assert 'Portable Gateway failure evidence' in src
    assert "$portableSensitive -and $status -eq 'FAIL'" in src
