# Street Advisory F79 Overnight Self-Consistency Audit

## Scope

F79 is a direct remediation of the real F78 Windows `Both`-mode overnight report supplied on 2026-09-19. It does not replace the F72 USB-direct OpenClaw foundation or the F75 whole-program architecture. It repairs places where the certification environment, fixtures, diagnostics, or current-release assertions no longer matched the program they were testing.

## Root causes from the Windows report

1. **Certification began while Street was already working.** The report identified a live `Unattended-WebOnly` workflow owner that predated the overnight run. Later tests that require an idle/exclusive system then failed on active-owner, cleanup, schema, and mutex conditions.
2. **Portable cleanup evidence was not self-contained.** Portable Initial could leave/encounter known Street host scratch without a single ownership-aware pre/final cleanup boundary.
3. **Stage 6 used an obsolete synthetic owner record.** Production cleanup had been hardened to require session/host identity, but the Stage 6 abandoned-cache fixture still used the older partial schema.
4. **Several broad self-tests tested retired architecture.** Dashboard labels/routes, portable host-cache/export shapes, direct web interface assumptions, and corrupt coordination fixtures had drifted from the current USB-direct/fail-closed implementation.
5. **Some product edge cases were real.** OpenClaw config arrays were checked after the generic PSCustomObject branch; cross-process synthetic inference IDs used invalid descriptive values; post-`taskkill` process exit was checked too aggressively; Caine could misread “Louis completed the review and found no error” as a missing review; the evidence hedge did not recognize ordinary `investigate/investigation` inflections.
6. **Failure evidence was too vague.** The overnight child parser recognized `::` rows but not older `|` rows, and a nonzero child with no parsed row could collapse to `exit=1` without a useful diagnostic tail.
7. **Coverage could overstate failed evidence.** A required stage that was exercised but failed could still be presented too much like successful coverage.
8. **F78 release seal was internally stale.** `VERIFICATION-v25.2.json` recorded 518 pre-manifest payloads while the sealed manifest contained 520, and the F78 source bundle did not reflect the later current-tree bytes seen by the Windows Python audit.

## F79 changes

### Exclusive admission

`RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1` now runs `Assert-OvernightCertificationAdmission` before portable Initial or regular schema/static/live stages. A legitimate workflow owner or active inference fails immediately with owner evidence and a `STOP-STREET-ADVISORY.bat` instruction. F79 never silently kills legitimate work to make certification pass.

### Portable ownership and cleanup

`TEST-STREET-PORTABLE-OVERNIGHT.ps1` performs ownership-aware abandoned Street/OpenClaw scratch cleanup before portable Initial and again in `finally`. Ambiguous/live ownership remains fail-closed. Stage 6 synthetic abandoned/foreign cache records now use current `sessionId`, derived OpenClaw session ID, `portableInstanceId`, and `hostName` fields.

### Current self-test architecture

The broad self-test now validates current System Tools dashboard routing, the current dashboard grid, current provider portfolios, USB-direct OpenClaw, current fail-closed workflow/inference/stop schemas, and current portability behavior. Corrupt synthetic records are expected to be rejected; tests no longer weaken production validators to accept obsolete fixture shapes.

### Product edge fixes

- OpenClaw model-policy arrays are handled before legacy PSCustomObject-map shapes.
- Synthetic cross-process inference run IDs are valid GUID-N identifiers.
- Owned Windows process cleanup waits through a bounded 10-second post-taskkill termination window while rechecking start-ticks to distinguish exit/PID reuse from the originally owned process.
- Caine’s missing-Louis-review detector accepts completed-review/no-finding language.
- Evidence causality hedging recognizes `investigate`, `investigates`, `investigated`, `investigating`, `investigation`, and `investigations`.

### Diagnostics and coverage truth

- Child failure detail parsing accepts both `[FAIL] name :: detail` and historical `[FAIL] name | detail` forms.
- A nonzero child with no parsed failure row gets a bounded `Child process diagnostic tail` containing stdout/stderr tails.
- Package immutability checks report exact changed/untracked files.
- Three-gate review and research UX self-tests emit constituent booleans on failure.
- Coverage records a required stage with failed evidence as `EXERCISED_FAILED`, not clean `COVERED`.

## Verification before final seal

- Dedicated F79 known-issue contracts: 31/31 PASS.
- Whole packaged module-test inventory: 1,713 cases exercised; 1,710 behavioral passes and exactly 3 expected pre-seal release-inventory failures (old F78 verification count/manifest/source bundle).
- Independent historical regression programs: 10/10 PASS, terminal aggregate `PASS=101 FAIL=0`.

Final sealed counts and fresh-ZIP verification are recorded in `docs/VERIFICATION-v25.2.json` and the external F79 final verification receipt.

## Physical boundary

The build environment does not provide Windows PowerShell 5.1, the user’s exFAT USB controller, Defender/AppLocker/WDAC state, or a second Windows host. F79 therefore treats the next native Windows/USB overnight run as the authority for those physical boundaries. The key behavioral change is that the run must now fail immediately if Street is already busy, instead of spending an hour generating cascading false failures.
