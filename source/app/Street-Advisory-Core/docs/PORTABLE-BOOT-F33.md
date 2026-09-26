# Street Advisory FINAL-CANDIDATE-F33-PORTABLE boot repair

## Native evidence that triggered F33

The first target-laptop F32 run passed package verification, portable-root identity, U5, U4 (`PASS=13 FAIL=0`), USB-authoritative state binding, private Ollama readiness, and managed-context refresh. Runtime-policy preparation then stopped before Gateway launch with:

`agents.defaults.imageModel has an invalid legacy model selector ... PSCustomObject with keys [fallbacks]`

That evidence isolates the remaining blocker to a deterministic persisted OpenClaw schema shape rather than USB identity, USB persistence, Ollama readiness, timeout supervision, or managed-context handoff.

## Root cause

F30/F32 already accepted a structured model selector with `primary` plus optional `fallbacks`, and already promoted the first fallback when `primary` existed but was blank. The structured-selector branch was entered only when the `primary` property existed. A legacy object containing only `fallbacks` therefore fell into the generic array-shape converter, where the named `fallbacks` property correctly failed the numeric-array/boolean-set rules and was reported as ambiguous.

## F33 repair

`Repair-StreetOpenClawModelSelector` now treats an object containing either recognized selector key (`primary` or `fallbacks`) as a structured selector. Only those two keys are allowed in that branch. Missing `primary` is treated as blank; valid deterministic fallback arrays/maps are normalized; the first fallback becomes `primary` and the remaining values stay `fallbacks`. Empty optional selectors are removed. Unknown keys, non-string primary values, or ambiguous fallback values still fail closed.

The repaired candidate is still not trusted merely because normalization succeeded. The exact bundled OpenClaw validator must accept the isolated candidate before F31's journaled atomic config commit can update authoritative USB OpenClaw state or allow Gateway launch.

## U5 visibility/performance repair

The target F32 U5 eventually passed, but it appeared frozen because the journaled repair loaded a ~72k-record U3 inventory and then used repeated `Where-Object` scans for each of 25 startup-control files with no intermediate console output. F33 builds one case-insensitive lookup index, rejects duplicate/blank inventory paths, and uses direct lookups. It reports inventory indexing every 10,000 records, control validation every five files, backup start, patch progress every five files, and final inventory/quick-preflight validation.

No hard kill timer is added to U5: it is a journaled USB mutation, so abrupt termination is less safe than visible progress plus the existing next-run recovery journal. F33 instead removes the avoidable repeated scans and makes forward progress observable.

## Unchanged contracts

F33 does not intentionally change USB-authoritative state, U1 state-preserving refresh, U2/K governed knowledge sync, U3 immutable verification, U4 trusted-package certification, F32 root resolution, F31 transaction/reparse/process safeguards, model routing, evidence admission, agent personalities, or Learner/Judge/Manager learning behavior.
