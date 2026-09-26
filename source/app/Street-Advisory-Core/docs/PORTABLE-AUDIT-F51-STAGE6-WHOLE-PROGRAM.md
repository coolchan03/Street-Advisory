# Street Advisory v25.2-RC2 F51 Stage 6 Whole-Program Audit

Status: **PASS - SOFTWARE/PACKAGE; NATIVE WINDOWS/USB STAGE 6 PENDING**

F51 adds Stage 6 controlled failure/recovery torture certification. Destructive faults are injected only into scratch state or temporary Street-owned resources; authoritative USB state is fingerprinted before and after. Stage 5 A -> B -> A certification remains a prerequisite for the physical Stage 6 run.

## Whole-program evidence

- F50 baseline before Stage 6: **1273/1273 pytest PASS**.
- Stage 6 contract tests: **17/17 PASS**.
- Controlled Stage 6 scenarios: **8**.
- Audit-pending sealed F51 tree: **1298/1298 pytest PASS**.
- Historical standalone regression programs: **10/10 PASS**.
- PowerShell parser/recovery guards: **3/3 PASS**.
- Core manifest payload: **432 files**.
- Human-readable source bundle indexes/reproduces **447 other shipped files**.
- PowerShell files: **140**. JSON files: **24**. Windows BAT files: **22**.

## Stage 6 safety boundaries

Stage 6 never deliberately corrupts the authoritative USB. Interrupted commit forward-recovery, rollback, ambiguous commit fail-closed behavior, foreign-instance ownership, abandoned local-cache scavenging, private-port quiescence blocking/recovery, SAFE-TO-REMOVE immutability, and continuity-chain integrity are exercised using scratch clones or temporary Street-owned resources. Protected USB directories use recursive tree fingerprints. Protected single files are hashed from their real bytes and size. A software PASS requires the protected authoritative state to be unchanged.

The Stage 6 verifier itself is exported onto the portable appliance. The Stage 5 verifier was also corrected to resolve both its release-package location and its exported USB-root location.

## Physical certification boundary

This build environment cannot execute Windows PowerShell 5.1, bundled Windows Ollama/OpenClaw, or physically remove/reinsert the USB. Native Windows/USB Stage 6 certification is therefore **PENDING_OPERATOR_RUN**. Run Stage 6 only after a real Stage 5 PASS and a clean Street shutdown that produced `PortableDiagnostics\SAFE-TO-REMOVE.txt`.

Fresh-public-ZIP verification is recorded in the external F51 audit report generated after the immutable archive is built.
