# F71 Fast Iteration + Core-Only Retry Cache Audit

## Physical evidence
The F70 hardware run proved package/U5/U4, >5,000-file OpenClaw staging, private Ollama real generation, managed context, and mandatory OpenClaw policy validation. Gateway attempt 1 then degraded because plugin verification had no reliable plugin id; the subsequent core-only fallback repeated `openclaw config validate` and timed out after 240 seconds. Cleanup then spent about fifteen minutes copying the failed cache back to USB.

## F71 repair
1. `Disable-StreetPortableOpenClawAllPluginsForSession` no longer repeats the full OpenClaw validator. The active isolated config already passed mandatory validation; F71 changes exactly `plugins.enabled=false`, writes and re-reads the isolated JSON, proves that value is false, and proves the authoritative config hash did not change. Runtime acceptance remains bounded and fail-closed through the existing gateway `/startupz` readiness proof.
2. Failed launches no longer perform the routine full `RecoveryOffline` copy. After owned Gateway/Ollama processes are stopped and runtime quiescence is proven, the exact owner/session/host-bound local cache is durably marked `retryable-failure`. The next run on the same host resumes that cache before any USB recopy.
3. Cross-host authority is unchanged. If the USB moves to another host, the old host-local cache is superseded and USB `OpenClawState` remains authoritative. When the appliance returns to the old host without a matching active marker, owner-aware scavenging removes the stale cache before restaging.
4. Successful sessions are unchanged: create the normal recovery snapshot, transactionally stage/activate USB OpenClaw state, verify the commit, delete the host cache, delete TEMP/TMP, and only then allow clean completion.

## Testing policy change
Development releases now use one focused regression pass, one full historical-suite pass, and one final package/seal verification. The exact same 1,500+ tests are not rerun multiple times after every packaging step. A duplicate fresh-extraction full-suite certification is reserved for the eventual end-to-end successful/final release.

## Audit findings
- Same-host failed retry: no full USB→PC recopy.
- Failed cleanup: no routine 400-500 MB PC→USB recovery copy.
- Successful shutdown: USB commit + host cache deletion preserved.
- Host TEMP/TMP sandbox deletion remains independent and mandatory once runtime quiescence is proven.
- Full offline recovery functions remain available for manual/certification recovery paths; they are no longer the routine startup-failure path.
- Core-only degraded mode cannot mutate authoritative `openclaw.json`; its hash is checked before/after session-config creation.
