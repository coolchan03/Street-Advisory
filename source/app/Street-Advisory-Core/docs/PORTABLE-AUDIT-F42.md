# Street Advisory F42 Focused Gateway / Plugin Repair Audit

## Scope

F42 was intentionally audited only around the F41 failure boundary. Unrelated learning, knowledge, U1/U2/U3, overnight, and general reliability suites were not rerun.

Observed F41 failure: the private Gateway never became ready and diagnostics reported `missing-openclaw-peer-link` / configured plugin payload verification failure, including `searxng`, with OpenClaw guidance to run `openclaw update repair`.

## Repair

- Classify only the known peer-link/plugin-payload failure as repairable.
- Run the exact bundled portable OpenClaw command through Street's bounded command runner.
- Use `update repair --yes --json --no-restart` with an explicit bounded phase/parent timeout.
- Never pass `--accept-capabilities`; capability changes fail with `OPENCLAW_PLUGIN_CAPABILITY_REVIEW_REQUIRED`.
- If repair fails, report `OPENCLAW_PLUGIN_REPAIR_FAILED` plus OpenClaw output.
- Retry private Gateway exactly once after successful repair.
- Any unrelated Gateway failure is reported unchanged; no repair is attempted.
- Port remains 18790 and installed Gateway service install/uninstall/restart operations remain prohibited.

## Focused verification

111 targeted tests PASS. Coverage includes F21-F30 portable Gateway/policy startup contracts, F35 collection compatibility, F37 parser guard, F39 cleanup truth, F40 failure-matrix/path/worker contracts, F41 adaptive timing, and six new F42 plugin-repair cases.

This is not a claim that every unrelated Street Advisory subsystem was rerun for F42.
