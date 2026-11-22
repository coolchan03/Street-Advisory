from pathlib import Path
import hashlib
import json

CORE = Path(__file__).resolve().parents[1]
PACKAGE = CORE.parent

def text(rel):
    return (CORE / rel).read_text(encoding="utf-8-sig")

def package_text(rel):
    return (PACKAGE / rel).read_text(encoding="utf-8-sig")

def test_current_release_and_stable_quick_launcher():
    assert "StreetAdvisoryReleaseVersion = '25.9'" in text('lib/ReleaseProfile.ps1')
    q = text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert "$release=[string]$releaseProfile.Version" in q
    assert "$script:QuickHistoryDir=('v'+$release+'-quick-certification')" in q
    assert (CORE / 'RUN-STREET-QUICK-CERTIFICATION.bat').is_file()
    assert not (PACKAGE / 'RUN-STREET-QUICK-CERTIFICATION.bat').exists()
    assert "$script:QuickControlBuild=('v'+$release+'-F130')" in q
    assert "$script:QuickHistoryDir=('v'+$release+'-quick-certification')" in q

def test_package_root_launcher_targets_real_core_controller_not_missing_root_ps1():
    # The installed portable root is intentionally operator-minimal; quick certification lives in Application.
    assert not (PACKAGE / 'RUN-STREET-QUICK-CERTIFICATION.bat').exists()
    bat = text('RUN-STREET-QUICK-CERTIFICATION.bat')
    assert 'RUN-STREET-QUICK-CERTIFICATION.ps1' in bat

def test_versioned_quick_launchers_are_retired():
    for ver in ('25.3','25.4','25.5','25.6','25.7','25.9'):
        assert not (PACKAGE / f'RUN-STREET-v{ver}-QUICK-CERTIFICATION.bat').exists()
        assert not (CORE / f'RUN-STREET-v{ver}-QUICK-CERTIFICATION.bat').exists()
        assert not (CORE / f'RUN-STREET-v{ver}-QUICK-CERTIFICATION.ps1').exists()

def test_quick_controller_streams_logs_and_emits_heartbeats():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert 'Write-QuickHeartbeat' in q
    assert '[RUNNING]' in q
    assert 'hard-left=' in q
    assert 'stdout=' in q and 'stderr=' in q
    assert 'RedirectStandardOutput' in q and 'RedirectStandardError' in q

def test_quick_controller_continues_after_ordinary_failure_but_quarantines_unresolved_containment():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert 'QuickContainmentUnsafe' in q
    assert 'quick-containment-quarantine' in q
    assert '01-PACKAGE-AND-SOURCE-GATE' in q
    assert '99-OWNED-PROCESS-CLEANUP' in q

def test_quick_controller_uses_small_stable_regression_suites():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert 'test_quick_certification.py' in q
    assert 'test_upgrade_rehearsal.py' in q
    assert 'test_legacy_openclaw_cache_compatibility.py' not in q
    assert 'test_v25_3_quick_failure_closure.py' not in q

def test_f122_quick_can_retest_only_the_latest_failed_stage():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert '[string]$OnlyStage' in q
    assert '[switch]$RetestLastFailure' in q
    assert 'function Get-QuickLastFailedStage' in q
    assert 'function Resolve-QuickStageSelector' in q
    assert 'function Test-QuickStageSelected' in q
    assert "FOCUSED RETEST: '+$script:SelectedQuickStage" in q
    assert "focusedRetest=[bool]$script:QuickFocusedRetest" in q
    assert "selectedStage=[string]$script:SelectedQuickStage" in q
    assert (CORE / 'RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat').is_file()
    assert not (PACKAGE / 'RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat').exists()
    core=text('RUN-STREET-QUICK-RETEST-LAST-FAILURE.bat')
    assert '-RetestLastFailure' in core


def test_f122_full_quick_fails_fast_after_production_startup_failure():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert '$stage08Ok=Invoke-QuickChild' in q
    assert "Blocked because 08-PRODUCTION-PORTABLE-STARTUP failed; fail-fast avoids redundant runtime work." in q
    block=q[q.index("$stage08Ok=$true"):q.index("}elseif(-not $script:QuickFocusedRetest){", q.index("$stage08Ok=$true"))]
    assert "if(-not $script:QuickFocusedRetest -and -not $stage08Ok)" in block
    assert "09-DISPOSABLE-OPENCLAW-BRIDGE" in block
    assert "10-OLLAMA-RECOVERY-CORE-BOOT" in block
    assert "11-PORTABLE-CLEANLINESS-CHECKPOINT" in block

def test_disposable_openclaw_rebases_usb_workspace_into_host_session():
    runtime=text('lib/PortableRuntime.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert 'function Update-StreetPortableOpenClawConfigPathsForDisposableSession' in runtime
    assert "-UsbOpenClawStateRoot (Join-Path $Root 'OpenClawState')" in start
    assert 'Update-StreetPortableOpenClawConfigPathsForDisposableSession -Config $configObject' in start

def test_current_disposable_openclaw_uses_localappdata_session_owner_not_shared_sadv_marker():
    src=text('lib/PortableEphemeralOpenClaw.ps1')
    assert "Join-Path $localApp 'StreetAdvisoryAI\\work'" in src
    assert "GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)" in src
    assert "schemaVersion=3;purpose='street-disposable-openclaw'" in src
    assert "'s-'+$sessionId.Substring(0,8)" in src
    assert "Remove-StreetPortableAbandonedEphemeralOpenClawSessions" in src
    assert "Join-Path $userHome 'SADV'" not in src[src.index('function Get-StreetPortableShortHostRoot'):src.index('function Clear-StreetPortableLegacyOpenClawTransientState')]
    assert 'Owner-first creation closes the mkdir/content-before-owner crash window' in src

def test_truth_guard_catches_last_night_natural_falsehoods():
    src=text('lib/EvidenceLedger.ps1')
    assert r'cash\s+(?:was|were)\s+collected' in src
    assert 'establish(?:es|ed)?' in src

def test_production_startup_imports_portable_session_media_identity_contract():
    src=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    assert "'PortableSession'" in src
    assert 'Assert-StreetPortableMediaIdentity' in src

def test_legacy_f103_retry_budget_is_bounded_for_windows():
    src=text('tests/test_legacy_openclaw_cache_compatibility.py')
    assert 'timeout=20' not in src
    assert 'timeout=90' in src

def test_cleanliness_targets_current_localappdata_session_and_only_owned_legacy_sadv():
    src=text('lib/PortableFinalCertification.ps1')
    assert "StreetAdvisoryAI\\work\\T" in text('lib/PortableSession.ps1')
    assert "Get-StreetPortableOwnedEphemeralOpenClawSessionRoots" in src
    assert "foreach($legacyName in @('SA','SADV'))" in src
    assert "Test-Path -LiteralPath $legacyMarker" in src
    assert "Test-Path -LiteralPath $legacyOwner" in src


def test_retired_unowned_sadv_cannot_block_current_runtime():
    src=text('lib/PortableEphemeralOpenClaw.ps1')
    assert 'Remove-StreetPortableV256SadvResidue' in src
    assert 'retired SADV exists without provable Street ownership; preserved and ignored by current runtime' in src
    resolve=src[src.index('function Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode'):]
    assert 'Remove-StreetPortableV256SadvResidue -Manifest $Manifest' in resolve


def test_quick_production_startup_repairs_stale_controls_then_full_attestation():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    handoff=text('tools/ASSERT-STREET-PORTABLE-HANDOFF.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert "'-Quick','-NoPause'" in q
    assert '[switch]$Quick' in prod
    assert 'Quick in-process operational-control hash comparison before conditional repair' in prod
    assert 'U5 authoritative startup-critical rewrite' in prod
    assert "'-ForceCriticalRewrite'" in prod
    assert 'Post-start critical control-layer verification' in prod
    assert 'Get-StreetPortableLaunchControlClosure' in handoff
    assert 'HANDOFF_CONTROL_CLOSURE_UNEXPECTEDLY_SMALL' in handoff
    assert 'foreach($relative in @($byRelative.Keys))' in start
    for required in ('PortableSession.ps1','PortableEphemeralOpenClaw.ps1','PortableOllamaLifecycle.ps1','ReleaseProfile.ps1'):
        assert required in start


def test_v259_freshness_probe_nonzero_is_repair_signal_not_terminating_native_error():
    src=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    probe=src[src.index('function Invoke-ExactProbe'):src.index('$allOk=$true')]
    assert 'Start-Process' in probe
    assert 'RedirectStandardOutput' in probe and 'RedirectStandardError' in probe
    assert 'Success=($exitCode -eq 0 -and $requiredOutputSeen)' in probe
    flow=src[src.index("Quick in-process operational-control hash comparison before conditional repair"):src.index("Host readiness preparation")]
    assert 'U5 authoritative startup-critical rewrite' in flow
    assert 'U4 exact portable verification before startup' in flow

def test_v259_current_openclaw_and_temp_use_unique_per_run_leaves():
    oc=text('lib/PortableEphemeralOpenClaw.ps1')
    sess=text('lib/PortableSession.ps1')
    assert "^s-[0-9a-fA-F]{8}$" in oc
    assert "^t-[0-9a-fA-F]{8}$" in sess
    assert "[IO.Path]::Combine($base,'T')" not in sess[sess.index('function Start-StreetPortableHostTempSession'):sess.index('function Get-StreetPortableLocalSessionBase')]
    assert "Join-Path $userProfileRoot 'ST'" not in sess[sess.index('function Start-StreetPortableHostTempSession'):sess.index('function Get-StreetPortableLocalSessionBase')]
    assert 'Remove-StreetPortableAbandonedShortHostTempSessions' in sess

def test_quick_controller_can_recover_only_the_missing_release_verifier_from_redundant_release_material():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    for token in (
        'Repair-QuickReleaseVerifierIfMissing',
        'Restore-QuickReleaseVerifierFromAdjacentArchive',
        'Restore-QuickReleaseVerifierFromSourceBundle',
        'Write-QuickRecoveredVerifier',
        'Get-QuickByteSha256',
        'Write-StreetBytesAtomic',
        'Street-Advisory-v',
        '-FULL-SOURCE.txt',
        '00-EXTRACTION-RECOVERY',
    ):
        assert token in q


def test_quick_extraction_recovery_is_hash_and_size_gated_before_write():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    writer=q[q.index('function Write-QuickRecoveredVerifier'):q.index('function Restore-QuickReleaseVerifierFromAdjacentArchive')]
    assert 'Bytes.LongLength -ne' in writer
    assert 'Get-QuickByteSha256 -Bytes $Bytes' in writer
    assert 'QUICK_CERT_RECOVERY_HASH_MISMATCH' in writer
    assert writer.index('QUICK_CERT_RECOVERY_HASH_MISMATCH') < writer.index('Write-StreetBytesAtomic')
    assert 'Get-StreetFileSha256Atomic' in writer


def test_quick_extraction_recovery_never_overwrites_an_existing_verifier():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    repair=q[q.index('function Repair-QuickReleaseVerifierIfMissing'):q.index('function Invoke-QuickChild')]
    assert "if(Test-Path -LiteralPath ([string]$expectation.Target) -PathType Leaf)" in repair
    assert "Repaired=$false" in repair
    # Existing-but-corrupt content must be left for the full package verifier to reject.
    assert repair.index('Repaired=$false') < repair.index('Restore-QuickReleaseVerifierFromAdjacentArchive')


def test_quick_package_gate_runs_full_verifier_after_any_bootstrap_recovery():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    flow=q[q.index('# Package integrity is a hard prerequisite.'):q.index("if($packageOk){", q.index('# Package integrity is a hard prerequisite.'))+20]
    assert flow.index('Repair-QuickReleaseVerifierIfMissing') < flow.index("'01-PACKAGE-AND-SOURCE-GATE'")
    assert "'tools\\VERIFY-STREET-RELEASE-PACKAGE.ps1'" in flow

def test_plain_text_source_bundle_has_hash_exact_verifier_recovery_candidate():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert 'Restore-QuickReleaseVerifierFromSourceBundle' in q
    assert 'plain-text source bundle' in q
    # Installed portable roots intentionally omit the bulky full-source bundle.
    assert not (PACKAGE/'Street-Advisory-v25.9-FULL-SOURCE.txt').exists()

def test_v259_soak_cleanliness_allows_stable_session_base_but_rejects_owned_session_leaves():
    src=text('tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1')
    block=src[src.index('function Test-PortableOvernightUpstreamState'):src.index('function Assert-PortableOvernightHostClean')]
    assert 'Get-StreetPortableEphemeralOpenClawSessionRoot' in block
    assert 'Get-StreetPortableOwnedEphemeralOpenClawSessionRoots -Manifest $manifest' in block
    assert '$activeDisposable.Count -gt 0' in block
    assert 'Test-Path -LiteralPath $activeDisposable' not in block
    assert 'stableSessionBase=' in block

def test_portable_overview_prints_each_failure_detail_before_summary():
    src=text('tools/TEST-STREET-PORTABLE-OVERNIGHT.ps1')
    assert "foreach($failedResult in @($results.ToArray() | Where-Object Status -eq 'FAIL'))" in src
    assert "'[FAIL] '+[string]$failedResult.Name+' :: '+[string]$failedResult.Detail" in src

def test_f108_production_startup_rebinds_and_attests_ephemeral_runtime_at_point_of_use():
    src=text('tools/START-STREET-PORTABLE.ps1')
    assert 'function Assert-StreetPortableEphemeralRuntimeProvenance' in src
    assert 'PORTABLE_EPHEMERAL_RUNTIME_PROVENANCE_MISMATCH' in src
    assert 'PORTABLE_EPHEMERAL_RUNTIME_SOURCE_MISMATCH' in src
    assert "Assert-StreetPortableEphemeralRuntimeProvenance -Rebind" in src
    assert "Join-Path $localApp 'StreetAdvisoryAI\\work'" in src
    flow=src[src.index("Set-StreetPortableStartupPhase -Phase 'usb-authoritative-state'"):src.index('$activeOpenClawStateRoot=[string]$openClawEphemeralSession.StateRoot')]
    assert flow.index('Assert-StreetPortableEphemeralRuntimeProvenance -Rebind') < flow.index('Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode')
    assert flow.index('Assert-StreetPortableEphemeralRuntimeProvenance -Rebind') < flow.index('Start-StreetPortableEphemeralOpenClawSession')


def test_f108_session_validator_accepts_current_schema3_disposable_owner():
    src=text('lib/PortableSession.ps1')
    line=next(line for line in src.splitlines() if 'PORTABLE_DISPOSABLE_OPENCLAW_OWNER_INVALID' in line)
    assert 'schemaVersion -notin @(2,3)' in line
    assert 'schemaVersion -notin @(1,2)' not in line

def test_f109_physical_quick_forces_durable_rewrite_and_requires_runtime_build_echo():
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    repair=text('tools/REPAIR-STREET-PORTABLE-LAUNCH.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    ephemeral=text('lib/PortableEphemeralOpenClaw.ps1')
    assert '[switch]$ForceCriticalRewrite' in repair
    for required in ('START-STREET-PORTABLE.ps1','Application/tools/START-STREET-PORTABLE.ps1','Application/lib/PortableEphemeralOpenClaw.ps1','Application/lib/PortableRuntime.ps1','Application/lib/PortableSession.ps1'):
        assert required in repair
    assert '$forcedRewrite=($ForceCriticalRewrite' in repair
    assert 'Copy-StreetPortableRepairFileDurably' in repair
    assert "PORTABLE_CONTROL_BUILD: '+$script:StreetPortableControlBuild" in start
    assert "$script:StreetPortableControlBuild='v25.9-F130'" in start
    assert "return 'v25.9-F130'" in ephemeral
    assert 'PORTABLE_EPHEMERAL_RUNTIME_BUILD_MISMATCH' in start
    assert "-RequiredOutputToken 'PORTABLE_CONTROL_BUILD: v25.9-F130'" in prod
    assert 'required output token missing:' in prod


def test_f111_quick_skips_redundant_u5_only_after_exact_handoff_hash_match():
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    flow=prod[prod.index('Quick in-process operational-control hash comparison before conditional repair'):prod.index('Host readiness preparation')]
    assert '$controlFresh=$true' in flow
    assert 'skipping redundant write-heavy U5 rewrite' in flow
    assert 'if(-not $controlFresh)' in flow
    assert 'U5 authoritative startup-critical rewrite' in flow
    assert 'U4 exact portable verification before startup' in flow
    assert "-RequiredOutputToken 'PORTABLE_CONTROL_BUILD: v25.9-F130'" in prod


def test_f111_extreme_usb_outer_stage_budget_exceeds_old_720_second_ceiling():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    stage_lines=[line for line in q.splitlines() if "-Name '08-PRODUCTION-PORTABLE-STARTUP'" in line]
    assert any('-TimeoutSeconds 1800' in line for line in stage_lines)
    assert any("'-FocusedGatewayStreet'" in line and '-TimeoutSeconds 2400' in line for line in stage_lines)
    assert '-TimeoutSeconds 720' not in '\n'.join(stage_lines)
    assert '[ValidateRange(10,120)][int]$MaxMinutes=45' in q



def test_f111_quick_runtime_scope_excludes_only_package_quick_harness_self_drift():
    runtime=text('lib/PortableRuntime.ps1')
    handoff=text('tools/ASSERT-STREET-PORTABLE-HANDOFF.ps1')
    u4=text('tools/TEST-STREET-PORTABLE.ps1')
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    assert 'param([switch]$OperationalOnly)' in runtime
    assert "'Application/RUN-STREET-QUICK-CERTIFICATION.ps1'" in runtime
    assert "'Application/RUN-STREET-QUICK-CERTIFICATION.bat'" in runtime
    assert 'if($OperationalOnly -and $relative -in $packageCertificationOnly){continue}' in runtime
    assert '[switch]$OperationalOnly' in handoff
    assert 'Get-StreetPortableLaunchControlClosure -OperationalOnly:$OperationalOnly' in handoff
    assert '[switch]$OperationalOnly' in u4
    assert 'Get-StreetPortableLaunchControlClosure -OperationalOnly:$OperationalOnly' in u4
    quick=prod[prod.index('Quick in-process operational-control hash comparison before conditional repair'):prod.index('Host readiness preparation')]
    assert "'-OperationalOnly'" in quick
    assert "U4 exact portable verification before startup" in quick
    assert "@('-PortableRoot',$root,'-OperationalOnly','-NoPause')" in quick
    assert "$handoffArguments+=@('-OperationalOnly')" in prod
    assert "'-OperationalOnly'" in prod[prod.index('$postProbe='):]


def test_f111_normal_u5_u4_still_use_full_software_closure():
    runtime=text('lib/PortableRuntime.ps1')
    repair=text('tools/REPAIR-STREET-PORTABLE-LAUNCH.ps1')
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    assert "$paths += ('Application/'+$file.Name)" in runtime
    # U5 remains intentionally full: when repair is actually required it updates
    # maintenance/certification files too. Only the quick acceptance comparison is narrower.
    assert 'Get-StreetPortableLaunchControlClosure -OperationalOnly' not in repair
    normal_start=prod.index("U5 current portable control-layer repair")
    normal=prod[normal_start:prod.index('Host readiness preparation')]
    assert "U5 current portable control-layer repair" in normal
    assert "U4 exact portable verification" in normal
    assert "'-OperationalOnly'" not in normal

def test_f111_safe_remove_marker_is_final_successful_usb_write_before_mutex_release():
    start=text('tools/START-STREET-PORTABLE.ps1')
    marker="Write-StreetUtf8NoBomDurable -Path $safeToRemoveMarker -Text $safeToRemoveText"
    marker_at=start.index(marker)
    assert start.index("Write-StreetPortableStartupDiagnosticSummary -Status 'PASS'") < marker_at
    assert start.index('Remove-Item -LiteralPath $launcherLockPath -Force -ErrorAction Stop') < marker_at
    tail=start[marker_at:start.index('}catch{', marker_at)]
    assert 'Write-StreetPortableStartupDiagnostic' not in tail
    assert 'Write-StreetJsonAtomic' not in tail
    assert 'SAFE-TO-REMOVE is the final durable USB write' in start


def test_f111_media_identity_is_bound_to_exact_launcher_token():
    session=text('lib/PortableSession.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert 'STREET_ADVISORY_PORTABLE_LAUNCH_TOKEN' in session
    assert 'PORTABLE_MEDIA_SESSION_CONTINUITY_LOST' in session
    assert r"Join-Path $root '.portable-runtime\portable-launcher.lock.json'" in session
    assert '$env:STREET_ADVISORY_PORTABLE_LAUNCH_TOKEN=[string]$launcherLock.token' in start
    assert '$env:STREET_ADVISORY_PORTABLE_LAUNCH_PID=[string]$launcherLock.pid' in start


def test_f111_host_scratch_has_local_space_and_path_admission():
    session=text('lib/PortableSession.ps1')
    assert 'PORTABLE_HOST_SCRATCH_INSUFFICIENT_SPACE' in session
    assert '$hostScratchMinimumFreeBytes=1073741824' in session
    assert '$hostScratchWarningFreeBytes=4294967296' in session
    assert 'PORTABLE_HOST_SCRATCH_NETWORK_UNSUPPORTED' in session
    assert 'PORTABLE_HOST_SCRATCH_PATH_TOO_DEEP' in session


def test_f111_usb_probe_verifies_content_and_delete_not_only_length():
    host=text('lib/PortableHostReadiness.ps1')
    assert 'Small-file USB readiness probe content mismatch at byte' in host
    assert 'Small-file USB readiness probe delete verification failed.' in host
    assert '$bytes[$j]=[byte](($j+($i*37))%251)' in host


def test_f111_bootstrap_rejects_reparse_indirection_before_dot_sourcing():
    start=text('tools/START-STREET-PORTABLE.ps1')
    manifest_guard=start.index('PORTABLE_BOOTSTRAP_REPARSE_REFUSED: portable-runtime.json')
    first_dot=start.index(". (Join-Path $libRoot 'PathCompat.ps1')")
    assert manifest_guard < first_dot
    assert 'PORTABLE_BOOTSTRAP_LIBRARY_MISSING' in start
    assert 'PORTABLE_BOOTSTRAP_LIBRARY_OVERSIZED' in start
    assert 'PORTABLE_BOOTSTRAP_DIRECTORY_MISSING' in start

def test_f111_failed_final_marker_cannot_leave_false_safe_eject_signal():
    start=text('tools/START-STREET-PORTABLE.ps1')
    marker="Write-StreetUtf8NoBomDurable -Path $safeToRemoveMarker -Text $safeToRemoveText"
    marker_at=start.index(marker)
    catch_at=start.index('}catch{', marker_at)
    catch=start[catch_at:start.index('}finally{', catch_at)]
    assert '$script:PortableSafeRemoveCommitted=$true' in start[marker_at:catch_at]
    assert '-not[bool]$script:PortableSafeRemoveCommitted' in catch
    assert 'Remove-Item -LiteralPath $safeToRemoveMarker -Force -ErrorAction Stop' in catch
    assert '$script:PortableStartupDiagnosticEnabled=$true' in catch



def test_f112_freshness_is_in_process_and_uses_same_operational_closure_as_u4():
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    u4=text('tools/TEST-STREET-PORTABLE.ps1')
    assert 'function Test-QuickOperationalControlFreshness' in prod
    helper=prod[prod.index('function Test-QuickOperationalControlFreshness'):prod.index('$allOk=$true')]
    assert 'Get-StreetPortableLaunchControlClosure -OperationalOnly' in helper
    assert 'Get-StreetPortableFileSha256 -Path $expected' in helper
    assert 'Get-StreetPortableFileSha256 -Path $installed' in helper
    assert 'hash mismatch:' in helper and '$normalized' in helper
    flow=prod[prod.index('Quick in-process operational-control hash comparison before conditional repair'):prod.index('Host readiness preparation')]
    assert '$freshProbe=Test-QuickOperationalControlFreshness' in flow
    assert '$afterRepair=Test-QuickOperationalControlFreshness' in flow
    assert 'Post-U5 operational control hash agreement' in flow
    assert 'Invoke-ExactProbe -ScriptPath $handoff' not in flow
    assert 'Get-StreetPortableLaunchControlClosure -OperationalOnly:$OperationalOnly' in u4


def test_f112_handoff_success_requires_explicit_attestation_token_not_exit_code_alone():
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    probe=prod[prod.index('function Invoke-ExactProbe'):prod.index('function Test-QuickOperationalControlFreshness')]
    assert "[string]$RequiredOutputToken=''" in probe
    assert 'required output token missing:' in probe
    assert 'Success=($exitCode -eq 0 -and $requiredOutputSeen)' in probe
    assert "-RequiredOutputToken 'PORTABLE_HANDOFF_ATTESTATION: PASS'" in prod



def test_f113_package_gate_attests_root_quick_launcher_and_all_root_bats():
    manifest=json.loads(text('PACKAGE-MANIFEST.json'))
    assert manifest['version']=='25.9'
    assert (PACKAGE/'START-STREET-PORTABLE.bat').is_file()
    assert not (PACKAGE/'RUN-STREET-QUICK-CERTIFICATION.bat').exists()
    verifier=text('tools/VERIFY-STREET-RELEASE-PACKAGE.ps1')
    assert 'rootLaunchers' in verifier

def test_f114_owned_ollama_uses_child_only_disposable_profile_and_loopback_only_network():
    ollama=text('lib/PortableOllamaLifecycle.ps1')
    host=text('lib/HostAdapter.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    function=ollama[ollama.index('function Start-StreetPortableOwnedOllama'):ollama.index('function Invoke-StreetPortableOllamaHttpJsonProbe')]
    assert '[Parameter(Mandatory=$true)][string]$ProfileRoot' in function
    assert '-EnvironmentOverrides $ollamaEnvironment' in function
    assert "-EnvironmentRemovals @('OLLAMA_ORIGINS')" in function
    assert '$env:USERPROFILE=' not in function and '$env:LOCALAPPDATA=' not in function
    assert 'STREET_PORTABLE_OLLAMA_NON_LOOPBACK_REFUSED' in function
    assert "@('127.0.0.1','localhost','::1')" in function
    assert "$baseHost=(([string]$baseUri.Host) -replace '^\\[|\\]$','').ToLowerInvariant()" in function
    assert "$bindingHost=if($baseHost -eq '::1'){'[::1]'}else{$baseHost}" in function
    assert 'profileRoot=$profileRootFull' in function
    assert '[hashtable]$EnvironmentOverrides=@{}' in host
    assert '[string[]]$EnvironmentRemovals=@()' in host
    assert 'ProcessStartInfo' in host and 'UseShellExecute=$false' in host
    assert "$ollamaProfileRoot=[IO.Path]::GetFullPath((Join-Path ([string]$hostTempSession.Root) 'ollama-profile'))" in start
    assert '-ProfileRoot $ollamaProfileRoot' in start
    assert 'OLLAMA_HOST=0.0.0.0' not in ollama
    assert 'OLLAMA_ORIGINS=*' not in ollama


def test_f114_bounded_probes_and_pdf_checks_do_not_assume_single_read_fills_buffer():
    ollama=text('lib/PortableOllamaLifecycle.ps1')
    session=text('lib/PortableSession.ps1')
    learning=text('lib/LearningLoop.ps1')
    history=text('lib/WebSourceHistory.ps1')
    assert 'while(($count=$reader.Read($buffer,0,$buffer.Length)) -gt 0)' in ollama
    assert 'OLLAMA_PROBE_RESPONSE_TOO_LARGE' in ollama
    assert 'while(($count=$reader.Read($buffer,0,$buffer.Length)) -gt 0)' in session
    assert 'OPENCLAW_GATEWAY_PROBE_RESPONSE_TOO_LARGE' in session
    assert 'while($headOffset -lt $head.Length)' in learning
    assert 'while($tailOffset -lt $tail.Length)' in learning
    assert 'while($actual -lt $readLength)' in history


def test_f114_source_gate_rejects_common_automatic_variable_bindings():
    source=text('lib/SourceValidation.ps1').replace(' ','').lower()
    for name in ('home','host','pid','profile','pshome','pwd','matches','args','input','error','foreach','myinvocation','psboundparameters','psscriptroot'):
        assert "'%s'" % name in source
    for token in ('SOURCE_AUTOMATIC_VARIABLE_ASSIGNMENT','SOURCE_AUTOMATIC_VARIABLE_PARAMETER','SOURCE_AUTOMATIC_VARIABLE_FOREACH','ParameterAst','ForEachStatementAst'):
        assert token.lower() in source
    for rel in ('RUN-STREET-ADVISORY-REPORT.ps1','RUN-STREET-STRUCTURED-DATA.ps1','lib/RuntimeTelemetry.ps1','tools/RUN-STREET-PORTABLE-DIAGNOSTIC.ps1','tools/TEST-STREET-NATIVE.ps1'):
        candidate=text(rel)
        assert not __import__('re').search(r'(?im)^\s*\$(args|input)\s*=', candidate)
    assert '[string[]]$ToolArguments=@()' in text('Street-System-Tools.ps1')
    assert 'param([object]$HostProfile)' in text('lib/HostProfile.ps1')
    assert 'foreach ($parseError in [array]$parseErrors)' in text('lib/SourceValidation.ps1')


def test_f113_runtime_readiness_receipt_requires_identity_output_and_hashes_executed_bytes():
    host=text('lib/PortableHostReadiness.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert 'version/readiness command exited 0 but returned no identifying output.' in host
    assert 'Sha256=$sha' in host and 'Length=[int64]$item.Length' in host
    assert 'OriginalRuntimePath' in start
    assert 'OriginalRuntimeLength' in start
    assert 'OriginalRuntimeSha256' in start
    assert 'EXECUTABLE-READINESS-LATEST.json' in start


def test_f113_upstream_review_keeps_single_executed_portability_foundation():
    third=text('third_party/README.md')
    upstream=text('lib/PortableOpenClawUpstream.ps1')
    assert 'TaishoVault/ollama-portable' in third
    assert 'AnCoSONG/portableclaw' in third
    assert 'Deliberately not adopted: `OLLAMA_HOST=0.0.0.0` and `OLLAMA_ORIGINS=*`' in third
    assert 'No PortableClaw source file is executed or vendored by Street.' in third
    assert 'OpenClaw-USB-Portable' in upstream
    assert 'portable-env.ps1' in upstream


def test_f114_portable_agent_certification_uses_fresh_sessions_exact_assistant_marker_and_one_bounded_retry():
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert 'function Get-StreetPortableCertificationAssistantTexts' in start
    assert 'function Get-StreetPortableCertificationFailureSummary' in start
    assert 'function Test-StreetPortableCertificationRetryableFailure' in start
    assert 'function Invoke-StreetPortableCertificationAgentTurn' in start
    helper=start[start.index('function Invoke-StreetPortableCertificationAgentTurn'):start.index("Set-StreetPortableStartupPhase -Phase 'bootstrap'")]
    assert '$maxAttempts=2' in helper
    assert 'Get-StreetFocusedRetestTimeoutSeconds' in helper
    assert "'--session-key',$sessionId" in helper
    assert "'--message-file',$promptPath" in helper
    assert "'--thinking','off'" in helper
    assert "'--timeout',[string]$openClawTurnTimeoutSeconds" in helper
    assert '$openClawTurnTimeoutSeconds=360' in helper
    assert 'Invoke-StreetOpenClawCaptureMonitored' in helper
    assert "$normalizedReply -ceq $Marker" in helper
    assert 'ConvertFrom-StreetOpenClawAgentJson' in helper
    assert 'retrying once' in helper
    assert 'model idle timeout' in start
    assert 'gateway request timeout for agent' in start
    assert 'rate_limit_exceeded' in start
    cert=start[start.index("if($CertificationMode){"):start.index("    if(-not $CertificationMode -or ($CertificationMode -and -not $FocusedGatewayStreetCertification)){")]
    assert 'Invoke-StreetPortableCertificationAgentTurn' in cert
    assert '[string]$certTurn.Output -notmatch' not in cert
    assert 'PORTABLE_CERTIFICATION_AGENT_TURN_FAILED' in cert


def test_f115_active_gateway_config_obeys_owned_session_config_contract():
    start=text('tools/START-STREET-PORTABLE.ps1')
    session=text('lib/PortableSession.ps1')
    assert "'openclaw-session-prepolicy-candidate.json'" in start
    assert "'openclaw-session-policy-output.json'" in start
    assert "'openclaw-prepolicy-candidate.json'" not in start
    assert "'policy-output-openclaw.json'" not in start
    assert "[IO.Path]::GetFileName($activeConfig) -like 'openclaw-session-*.json'" in session
    assert '$env:OPENCLAW_CONFIG_PATH=$policyOutputPath' in start



def test_f119_overnight_reserve_validator_accepts_both_mode_budget():
    overnight=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
    assert '[ValidateRange(0,1440)][int]$FinalReserveMinutes=5' in overnight
    assert "if($script:RequestedMode -eq 'Both'){return 90}" in overnight
    assert "if($script:RequestedMode -eq 'Portable'){return 75}" in overnight
    assert "return 100" in overnight
    assert '$script:PhaseDeadline=$endTime' in overnight


def test_f119_production_cert_uses_bounded_explicit_utf8_tail_reader():
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    assert 'Read-StreetUtf8SharedTail -Path $path -MaximumBytes 65536' in prod
    assert 'Get-Content -LiteralPath $path -Tail 8' not in prod


def test_f119_gateway_core_only_removes_plugin_requests_and_detects_convergence_restart():
    session=text('lib/PortableSession.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert 'Test-StreetOpenClawGatewayPluginConvergenceRestart' in session
    assert 'plugin migration inputs changed during startup convergence' in session
    assert "Set-StreetObjectProperty -Object $plugins -Name 'entries' -Value ([pscustomobject]@{})" in session
    assert "foreach($pluginField in @('installs','allow','deny','load','slots'))" in session
    assert "Set-StreetObjectProperty -Object $config.tools.web.search -Name 'enabled' -Value $false" in session
    assert "Set-StreetObjectProperty -Object $config -Name 'channels' -Value ([pscustomobject]@{})" in session
    assert 'plugin inventory changed again after the exact restart' in start


def test_f119_long_context_prewarm_forces_extended_context_and_slow_host_budget():
    long_context=text('RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1')
    assert '-ContextHint extended' in long_context
    assert '$prewarmTimeoutSeconds=[Math]::Max(420' in long_context
    assert '-AllowCertificationVisibilityRetry' in long_context


def test_f119_upgrade_rehearsal_uses_short_clone_roots_for_classic_windows_path_budget():
    upgrade=text('tools/RUN-STREET-UPGRADE-REHEARSAL.ps1')
    for marker in ("$CloneLocalAppData=Join-Path $ScratchRoot 'L'", "$CloneStreet=Join-Path $CloneLocalAppData 'S'", "$CloneOpenClaw=Join-Path $ScratchRoot 'O'", "$CloneRuntime=Join-Path $ScratchRoot 'R'", "$PortableRoot=Join-Path $ScratchRoot 'P'"):
        assert marker in upgrade


def test_f119_legacy_cache_regression_is_dependency_free_runner_compatible():
    regression=text('tests/test_legacy_openclaw_cache_compatibility.py')
    assert 'import tempfile' in regression
    assert 'tmp_path: Path' not in regression
    assert 'tempfile.TemporaryDirectory' in regression


def test_f120_overnight_cycle_budget_uses_real_child_watchdog_ceilings_and_protected_final_reserve():
    overnight=text('RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1')
    assert 'function Get-OvernightSoakCycleBudgetMinutes' in overnight
    for marker in ('$minutes+=120', '$minutes+=10  # runtime readiness', '$minutes+=10  # diagnostics', '$minutes+=45', '$minutes+=60', '$minutes+=30', '$minutes+=90'):
        assert marker in overnight
    assert '$dietBlockEstimatedMinutes=Get-OvernightDietAndPostBudgetMinutes' in overnight
    assert 'function Get-OvernightDietAndPostBudgetMinutes' in overnight
    assert '$script:PhaseDeadline=$endTime.AddMinutes(-((Get-OvernightFirstSoakBudgetMinutes)+(Get-OvernightFinalReserveMinutes)))' in overnight
    assert '-EstimatedMinutes ($dietBlockEstimatedMinutes+(Get-OvernightFirstSoakBudgetMinutes)) -FinalReserveMinutes (Get-OvernightFinalReserveMinutes)' in overnight
    assert 'return [Math]::Min((Get-OvernightFirstSoakBudgetMinutes),$minutes)' in overnight
    soak_start=overnight.index('while($endTime -gt [datetime]::Now)')
    soak_end=overnight.index("if($script:RequestedMode -in @('Portable','Both')){", soak_start)
    soak=overnight[soak_start:soak_end]
    assert '-FinalReserveMinutes 5' not in soak
    assert '$estimatedCycleMinutes=Get-OvernightSoakCycleBudgetMinutes' in soak


def test_f120_unavailable_plugin_inventory_does_not_preempt_normal_gateway_convergence():
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert '$pluginPreflightPositivelyBroken=' in start
    assert 'elseif(-not[bool]$pluginPreflight.Success)' in start
    assert 'continuing with the exact validated session so OpenClaw can perform its own bounded startup convergence' in start
    preflight=start[start.index("Set-StreetPortableStartupPhase -Phase 'openclaw-plugin-preflight'"):start.index('$gatewayAttemptLimit=if($FocusedGatewayStreetCertification){2}else{3}')]
    assert '$pluginPreflightBroken=(-not[bool]$pluginPreflight.Success)' not in preflight
    assert 'if($pluginPreflightPositivelyBroken)' in preflight
    unavailable=preflight[preflight.index('elseif(-not[bool]$pluginPreflight.Success)'):]
    assert 'Disable-StreetPortableOpenClawAllPluginsForSession' not in unavailable


def test_f121_portable_policy_timeout_contract_closes_physical_quick_360_over_300_failure():
    start=text('tools/START-STREET-PORTABLE.ps1')
    worker=text('tools/workers/INVOKE-STREET-PORTABLE-POLICY-WORKER.ps1')
    capabilities=text('lib/OpenClawCapabilities.ps1')
    assert '$policyValidationTimeoutSeconds=Get-StreetPortableAdaptiveTimeoutSeconds -BaseSeconds $policyValidationBaseSeconds -TimingScale $hostTimingScale -MaximumSeconds 300' in start
    assert '[ValidateRange(30,300)][int]$TimeoutSeconds=120' in capabilities
    assert '$boundedValidationTimeoutSeconds=[Math]::Min(300,[Math]::Max(30,$ValidationTimeoutSeconds))' in worker
    assert 'Get-StreetOpenClawRuntimeCapabilities -TimeoutSeconds $boundedValidationTimeoutSeconds' in worker
    candidate=next(line for line in worker.splitlines() if '$structural=Test-StreetOpenClawCandidateConfig' in line)
    assert '-TimeoutSeconds $boundedValidationTimeoutSeconds' in candidate
    assert '-TimeoutSeconds $ValidationTimeoutSeconds' not in candidate


def test_f123_portable_gateway_agent_transport_uses_private_http_without_device_identity():
    start=text('tools/START-STREET-PORTABLE.ps1')
    telemetry=text('lib/RuntimeTelemetry.ps1')
    parser=text('lib/OpenClawAgentJson.ps1')
    assert "chatCompletions -Value ([pscustomobject]@{})" in start or "-Name chatCompletions -Value ([pscustomobject]@{})" in start
    assert "STREET_ADVISORY_PORTABLE_GATEWAY_HTTP='1'" in start
    assert "http://127.0.0.1:18790/v1/chat/completions" in start
    assert "$usePortableHttp=([string]$env:STREET_ADVISORY_PORTABLE_GATEWAY_HTTP -eq '1'" in telemetry
    assert "x-openclaw-session-key" in telemetry
    assert "model=('openclaw/'+$agent)" in telemetry
    assert "$request.Proxy=$null" in telemetry
    assert "$request.ServicePoint.Expect100Continue=$false" in telemetry
    assert "choices.message.content" in parser
    assert "source disconnect is the Gateway cancellation boundary" in telemetry


def test_f123_stage08_retest_last_failure_is_true_gateway_street_subtest():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert "if($RetestLastFailure)" in q
    assert "'-FocusedGatewayStreet'" in q
    assert "-TimeoutSeconds 2400" in q
    assert 'function Install-FocusedGatewayStreetFix' in prod
    assert 'FOCUSED RETEST: skipping full portable payload hash verification' in start
    assert 'FOCUSED_GATEWAY_STREET_CERTIFICATION: PASS' in start
    assert "$gatewayAttemptLimit=if($FocusedGatewayStreetCertification){2}else{3}" in start
    assert "FOCUSED_GATEWAY_STREET_CERTIFICATION: PASS" in start

    assert "FOCUSED RETEST: skipping full portable payload hash verification" in start
    assert "Application/lib/PortableEphemeralOpenClaw.ps1" in prod
    assert "Agent='street';Marker='STREET_PORTABLE_CERT_OK'" in start


def test_f124_portable_agent_turn_uses_exact_owned_private_ollama_identity_not_machine_global_topology():
    start = text('tools/START-STREET-PORTABLE.ps1')
    telemetry = text('lib/RuntimeTelemetry.ps1')
    assert "STREET_ADVISORY_PORTABLE_OLLAMA_PID" in start
    assert "STREET_ADVISORY_PORTABLE_OLLAMA_START_UTC" in start
    assert "STREET_ADVISORY_PORTABLE_OLLAMA_BINDING" in start
    assert 'function Get-StreetPortableOwnedOllamaGuard' in telemetry
    assert 'expected private http loopback:11435' in telemetry
    assert '$usePortableOwnedOllama=[bool]$portableOllamaGuard.Active' in telemetry
    assert "if($runningState.Success -and -not $usePortableOwnedOllama -and -not(Test-StreetOllamaTopologySafeForNewTurn" in telemetry
    assert "$healthyBusyTopology=if($usePortableOwnedOllama){[bool]$portableOllamaGuard.Safe}" in telemetry


def test_f124_exit_126_preserves_street_preflight_reason_instead_of_fake_openclaw_exit():
    parser = text('lib/OpenClawAgentJson.ps1')
    start = text('tools/START-STREET-PORTABLE.ps1')
    assert "if($null -eq $json -and -not[string]::IsNullOrWhiteSpace($rawFailure)){$summary=$rawFailure}" in parser
    assert "else{$summary='OpenClaw exited ' + [string]$ExitCode}" in parser
    assert "Invoke-StreetOpenClawCaptureMonitored" in start


def test_f125_focused_retest_has_one_shared_deadline_and_fails_fast_on_busy_inference_lane():
    start=text('tools/START-STREET-PORTABLE.ps1')
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    quick=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    assert 'STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC' in start
    assert 'FOCUSED_RETEST_BUDGET_EXHAUSTED' in start
    assert "AddSeconds(2340)" in prod
    # F129: the outer controller must publish the anchored deadline and the child
    # must honor the incoming value instead of recomputing from local start time.
    assert 'STREET_ADVISORY_FOCUSED_RETEST_DEADLINE_UTC' in quick
    assert 'priorFocusedDeadline' in prod
    assert 'FOCUSED_INFERENCE_LANE_BUSY' in start
    assert "Assert-StreetPortableCertificationInferenceLaneReady -Phase 'early focused preflight'" in start
    cert=start[start.index('function Invoke-StreetPortableCertificationAgentTurn'):start.index("Set-StreetPortableStartupPhase -Phase 'bootstrap'")]
    assert '-RefuseIfInferenceBusy' in cert
    assert 'ReserveSeconds 60' in cert


def test_f129_quick_certification_refuses_concurrent_controller_and_exact_child_survives_child_error_stream():
    quick=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    # F129a: one certification controller at a time, crash-safe via a held named mutex.
    assert 'QUICK_CERT_ALREADY_RUNNING' in quick
    assert 'Local\\StreetAdvisoryQuickCertification' in quick
    assert 'AbandonedMutexException' in quick
    # F129b: a child's uncaught error stream must not abort Invoke-ExactChild with a
    # truncated first line; it must flow into the normal exit-code + tail report.
    exact=prod[prod.index('function Invoke-ExactChild'):prod.index('function Invoke-ExactProbe')]
    assert 'RedirectStandardOutput' in exact and 'RedirectStandardError' in exact
    assert 'required output token missing:' in exact


def test_f125_gateway_route_and_cross_agent_quiescence_are_proven_before_certification_progresses():
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert 'function Test-StreetPortableGatewayAgentRoutes' in start
    assert "http://127.0.0.1:18790/v1/models" in start
    assert "$request.Proxy=$null" in start
    assert "@('street','louis','caine')" in start
    assert 'PORTABLE_GATEWAY_AGENT_ROUTE_UNAVAILABLE' in start
    assert 'function Wait-StreetPortableCertificationInferenceLaneQuiescent' in start
    assert 'PORTABLE_CERTIFICATION_INFERENCE_LANE_NOT_QUIESCENT' in start
    loop=start[start.index('foreach($probe in @($certificationProbes))'):start.index("Write-Host 'FOCUSED_GATEWAY_STREET_CERTIFICATION: PASS", start.index('foreach($probe in @($certificationProbes))'))]
    assert 'Assert-StreetPortableCertificationInferenceLaneReady' in loop
    assert 'Wait-StreetPortableCertificationInferenceLaneQuiescent' in loop


def test_f126_portable_ollama_guard_does_not_shadow_powershell_host_automatic_variable():
    telemetry = text('lib/RuntimeTelemetry.ps1')
    block = telemetry[telemetry.index('function Get-StreetPortableOwnedOllamaGuard'):telemetry.index('function Get-StreetOllamaRunningModels')]
    assert '$host=' not in block.lower(), 'Portable Ollama guard must not assign PowerShell automatic variable $Host.'
    assert '$endpointHost=' in block or '$loopbackHost=' in block or '$ollamaHost=' in block


def test_f127_release_identity_and_focused_production_token_are_current():
    q=text('RUN-STREET-QUICK-CERTIFICATION.ps1')
    start=text('tools/START-STREET-PORTABLE.ps1')
    prod=text('tools/TEST-STREET-PORTABLE-PRODUCTION-STARTUP.ps1')
    ephemeral=text('lib/PortableEphemeralOpenClaw.ps1')
    assert "$script:QuickControlBuild=('v'+$release+'-F130')" in q
    assert "$script:QuickHistoryDir=('v'+$release+'-quick-certification')" in q
    assert "$script:StreetPortableControlBuild='v25.9-F130'" in start
    assert "return 'v25.9-F130'" in ephemeral
    assert "-RequiredOutputToken 'PORTABLE_CONTROL_BUILD: v25.9-F130'" in prod


def test_f127_gateway_retry_contract_is_bounded_and_uses_adaptive_deadlines():
    start=text('tools/START-STREET-PORTABLE.ps1')
    assert '$gatewayAttemptLimit=if($FocusedGatewayStreetCertification){2}else{3}' in start
    assert 'while($gatewayAttempt -lt $gatewayAttemptLimit -and -not $gatewayReady)' in start
    assert "-TimeoutSeconds $activeGatewayParentTimeoutSeconds -Description 'gateway worker'" in start
    assert "'-GatewayTimeoutSeconds',[string]$activeGatewayControlTimeoutSeconds" in start
    assert 'Disable-StreetPortableOpenClawPluginForSession' in start
    assert '-Reason $gatewayFailureDetail' in start
    assert 'Disable-StreetPortableOpenClawAllPluginsForSession' in start
    assert 'Retrying once in session-only core mode' in start


def test_f127_operator_readme_is_short_and_names_current_start_retest_and_three_agents():
    root=(PACKAGE/'README-PORTABLE.txt').read_text(encoding='utf-8')
    assert 'STREET ADVISORY PORTABLE - CURRENT PRODUCT VERSION v26.0-F148' in root
    assert 'START-STREET-PORTABLE.bat' in root
    assert 'Exams\\RUN-EXAMS.bat' in root
    assert 'Maintenance\\' in root
    assert len(root.splitlines()) <= 60


def test_f142_openclaw_dashboard_prints_url_and_login_help_without_logging_secret():
    host=text('lib/HostAdapter.ps1')
    block=host[host.index('function Show-StreetOpenClawDashboardAccess'):host.index('function Open-StreetOpenClawDashboard')]
    assert 'OpenClaw URL      :' in block
    assert 'OpenClaw password : NOT REQUIRED' in block
    assert "OpenClaw '+$label.PadRight(8)+' : '+$credential" in block
    assert 'console-only' in block
    assert 'operator log' in block and 'diagnostics' in block and 'browser command line' in block
