# Street Advisory F34 portable OpenClaw wrapper compatibility repair

F34 is a narrow compatibility repair built on the F33 USB-authoritative portable lifecycle. The target F33 Windows run proved package closure, unique USB identity, U5, U4 (`PASS=13 FAIL=0`), direct USB state binding, private Ollama readiness, and managed-context refresh. Runtime-policy preparation then stopped before Gateway launch because persisted OpenClaw state represented `agents.defaults.imageModel.fallbacks` as a legacy PowerShell wrapper object with keys `value` and `Count`.

F34 extends the existing fail-closed string-array canonicalizer to recognize only the exact `{ value, Count }` wrapper shape. `Count` must parse as a non-negative integer, the nested `value` must itself pass the existing string-array canonicalization rules, and the normalized item count must exactly match `Count`. Unknown wrapper keys, invalid counts, count/value mismatches, blank/non-string items, and all other ambiguous objects remain rejected.

Because the repair lives in the shared OpenClaw string-array canonicalizer, the same deterministic wrapper can be migrated safely anywhere F30-F33 already allow array-valued OpenClaw schema fields. The repair does not bypass validation: Street still builds an isolated candidate, applies deterministic migration and Street's required local-model policy, invokes the bundled OpenClaw validator, and commits authoritative USB configuration only after validation passes.

F33's U5 one-pass inventory index and visible progress remain unchanged. F31's USB-authoritative state model and 19-stage lifecycle remain unchanged. The Learner/Judge/Manager learning core is intentionally unchanged.

Native Windows acceptance remains staged: F34 must first prove runtime-policy validation on the target USB; only then can Gateway startup, dashboard handoff, a learning cycle, shutdown, and computer-A to computer-B continuity be certified.
