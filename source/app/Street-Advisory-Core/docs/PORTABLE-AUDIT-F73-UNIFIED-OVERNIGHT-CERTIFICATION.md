# Street Advisory v25.2 F73 - Unified Overnight Portability Certification Audit

Revision: `AUTO-REMEDIATED-F73-PORTABLE`

## Scope

F73 does not replace the F72 portability foundation. The normal OpenClaw architecture remains the operator-selected, vendored `techjarves/OpenClaw-USB-Portable` child environment with authoritative OpenClaw state directly on the Street USB. F73 changes the certification architecture so one overnight controller can prove regular Street operation, portable operation, or both without maintaining two drifting test frameworks.

The implementation is intentionally optimized for the faster development loop established after F70/F71: a portability failure class is exercised at a meaningful boundary, then lightweight soak checks watch that boundary rather than rerunning the same expensive Stage 2/3/4/6 work every cycle.

## Unified modes

`RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1` accepts:

- `-Mode Regular` - historical Street overnight examination only.
- `-Mode Portable` - portable appliance certification only.
- `-Mode Both` - regular and portable lanes in one run. This is the default.
- `-PortableRoot <path>` - optional explicit portable root. The exact `portableInstanceId`, not a drive letter, remains the identity authority.

Regular and portable lane status are reported separately. Overall PASS requires every requested lane to satisfy its required stages and coverage contract.

## Portable lane lifecycle

### Initial phase

The initial portable phase proves the expensive/high-value boundaries once:

1. exact removable-appliance identity and media identity;
2. free-space reserve and critical portable integrity;
3. existing U4 portable certification;
4. existing Stage 2 portable Ollama lifecycle;
5. existing Stage 3 upstream USB-direct OpenClaw proof;
6. existing Stage 4 core boot proof;
7. post-component owned-runtime quiescence;
8. canonical upstream integration proof (`mode=upstream-usb-portable`, exact USB `stateRoot`);
9. Stage 6 software-only failure/recovery matrix;
10. host-scratch cleanliness;
11. explicit disclosure that Computer A -> B -> A Stage 5 is `NOT_TESTED_EXTERNAL` unless it is physically run.

### Soak phase

Portable soak deliberately avoids Stage 2/3/4/6 repetition. Each cycle checks only:

- same exact `portableInstanceId` / media identity;
- critical portable integrity;
- free-space reserve;
- upstream USB-direct layout/provenance and empty governed USB temp;
- portable private runtime quiescence;
- absence of Street portable host scratch.

This is the important anti-redundancy change: the overnight run can observe stability repeatedly without redoing multi-minute component certifications on every cycle.

### Final phase

Finalization repeats the lightweight safety checks, performs one final `VERIFY-STREET-PORTABLE.ps1 -Quick` USB integrity pass, re-proves the exact appliance identity, and records Stage 5 as external unless real cross-host evidence exists. It does not rerun the entire Initial component suite.

## Recovery and resume hardening

Portable Initial and Final are fresh safety stages. On `-Resume`, their old PASS rows are not reused as authority.

An incomplete portable run may resume only when its `requestedMode` matches and the exact `portableInstanceId` is re-proven. A drive-letter relocation is accepted only after that identity proof; the resumed state's `portableRoot` is then rebound to the current proven root.

The combined portable failure-class ledger retains the worst status ever observed for each class. A later PASS cannot overwrite or hide an earlier WARN/FAIL. Evidence keeps the set of contributing stage names.

## Stage 6 software-only isolation

Overnight portability uses Stage 6's synthetic/software-only failure matrix instead of pretending to execute a physical Stage 5 continuity transfer.

Software-only Stage 6:

- keeps authoritative USB corruption out of the test design;
- writes `LATEST-SOFTWARE-ONLY.json` rather than overwriting the physical Stage 6 `LATEST.json` receipt;
- excludes tests that require an actual cross-host SAFE-TO-REMOVE continuity chain;
- cleans its empty `%LOCALAPPDATA%\SA-Stage6\<portableInstanceId>` scratch parents after test completion;
- is still represented in the portable failure-class ledger.

## Host-cleanliness consolidation

Host portable residue detection is centralized in `lib/PortableFinalCertification.ps1` through `Get-StreetPortableHostScratchResidue`. Final certification and the portable overnight lane consume the same detector instead of maintaining duplicate cleanup definitions.

The detector covers the legacy/compatibility local OpenClaw cache roots, Street portable host temp/scratch families, and Stage 6 scratch roots. F73 does not restore the old normal `%USERPROFILE%\SO\O` runtime architecture.

## Upstream provenance correction discovered by the audit

The F73 downstream trace found a real F72 integration metadata inconsistency: `UPSTREAM-INTEGRATION.json` had a descriptive sentence in the `mode` field while Stage 6 expected the canonical value `upstream-usb-portable`. F73 fixes the source record to use:

- `mode = upstream-usb-portable`
- separate human-readable `description`
- existing `stateRoot` as the exact authoritative USB OpenClaw state path

The overnight validator now checks the actual `stateRoot` schema field. This is a fail-closed provenance correction, not a relaxation of the validator.

## Failure-class coverage model

| Failure class | Prevention | Independent overnight check | Safe fallback / recovery evidence |
| --- | --- | --- | --- |
| Wrong USB / drive-letter change | `portableInstanceId` and media identity | Initial/soak/final identity proof | stop or resume only after exact instance reappears |
| Corrupt/stale portable payload | manifest/U4 integrity model | Initial U4 + soak critical preflight + final quick verify | fail closed; retain existing certified state/evidence |
| Portable disk pressure | reserve enforcement | initial/soak/final free-space checks | stop before unsafe mutation |
| Ollama lifecycle failure | owned private runtime/model store | existing Stage 2 once in Initial | bounded failure; no repeated soak cold-load certification |
| OpenClaw portability drift | vendored upstream environment + USB-direct state | Stage 3/4 plus canonical provenance | fail closed; no host mirror fallback |
| Generated/temporary residue | shared cleanup ownership rules | every soak + final host/USB temp checks | retain only specifically justified recovery evidence |
| Runtime process conflict | private ports and owned process identity | quiescence after component tests and every soak | bounded owned shutdown / fail closed |
| Crash/recovery state errors | journaled recovery mechanisms | software-only Stage 6 matrix once | deterministic repair/rollback without pretending Stage 5 ran |
| Stale resumed certification | mode + instance binding | fresh Initial/Final on resume | re-run safety gate rather than trust old PASS |
| Hidden intermittent failure | per-class worst-status aggregation | failure-class ledger across all portable stages | earlier FAIL/WARN remains visible even after later PASS |
| Cross-host continuity | physical Stage 5 protocol | explicitly not simulated | `NOT_TESTED_EXTERNAL` until a second Windows host is actually used |

## Testing policy

F73 follows the development policy requested after the earlier over-testing problem:

1. TDD focused current/downstream tests;
2. one full historical suite on the sealed candidate;
3. targeted corrections only if that suite exposes stale assertions or defects;
4. one package/integrity verification;
5. real Windows/USB overnight execution by the operator.

The dedicated F73 contract contains 20 tests and passed 20/20 before release sealing. The complete historical pytest inventory contains 1,604 cases. To avoid the monolithic runner's host execution-window stall, the exact file inventory was divided into eight non-overlapping shards with bytecode/cache writes disabled; every collected test file was assigned to exactly one shard. Initial result: 1,602 PASS / 2 FAIL. Both failures were obsolete static-location assertions in the v24.8 coverage-contract test: they looked only inside `Get-OvernightCoverageRequirements` after F73 moved the unchanged regular definitions into `Get-OvernightRegularCoverageRequirements`. No runtime logic failed. The assertions were updated to inspect the complete coverage implementation, and the affected file then passed 8/8.

The ten independent historical regression programs also passed 10/10; the terminal cumulative v21 program ended at 101 PASS / 0 FAIL. Earlier downstream compatibility grouping caught one additional stale F67 assertion and corrected it to require the shared host-cleanup helper rather than duplicated implementation.

## Remaining physical boundary

This build/audit host is not Windows PowerShell 5.1 and does not possess the user's physical USB/second Windows computer. The code can establish software/package contracts offline, but it cannot honestly certify:

- Windows USB-controller disconnect/remount behavior;
- Windows AV/file-lock behavior;
- live bundled Ollama/OpenClaw performance on the operator machine;
- exFAT behavior under real hardware interruption;
- physical Computer A -> B -> A Stage 5 continuity.

Those remain real-hardware gates. The unified overnight output is designed to say exactly which requested lane passed and which physical boundary remains external rather than converting absence of evidence into PASS.
