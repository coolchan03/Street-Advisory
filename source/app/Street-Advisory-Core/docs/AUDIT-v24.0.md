# Street Advisory v24.0 Audit

## Status

**Audit candidate. Offline/source verification is complete in the build environment; Windows-native and live model/web certification remain required on the target machine.**

v24.0 is cumulative over v23.0. It preserves the Windows default learner route (`deepseek` -> `deepseek:latest`), the 32K/50K adaptive desktop policy, strict URL retirement, governed learning ledger/work journal, independent Judge/Manager review, portability/sync trust boundaries, and existing knowledge state.

## Release-blocking issue repaired

The supplied operator log showed successful governed-learning preflight, real web discovery/fetch, Learner synthesis, and report validation, followed by repeated `Judge decision ambiguous` failures on the same preserved learner artifact until the consecutive-failure limit stopped the controller.

v24.0 changes the decision boundary rather than weakening review:

1. Judge receives the normal review turn.
2. If transport succeeded but the routing decision is ambiguous, one bounded decision-only completion is allowed.
3. If the completion remains ambiguous, the result fails closed to **REVISE**, never approval.
4. The existing one-revision learner path is used; a further rejection/ambiguity is preserved as non-accepted work rather than repeatedly running Judge.
5. Manager ambiguity similarly fails closed to **FAIL**, never approval.
6. The fail-closed option is wired across managed web, PDF, book-final, regular/manual and periodic Manager paths.

The native Evolution gate contains deterministic PowerShell cases for both ambiguous Judge -> REVISE and ambiguous Manager -> FAIL. Unattended controllers also log the active release identity and package root at startup so stale-copy/version mismatches are visible in the primary operator log.

## v24.0 hardening

- Cached OpenClaw command discovery in runtime diagnostics.
- Full private diagnostics plus separately redacted shareable JSON/Markdown artifacts.
- Shareable diagnostics redact Windows user-profile paths in addition to secrets/tokens.
- Runtime context reporting distinguishes configured, requested and actually loaded context.
- Prompt-efficiency summaries and bounded previous-snapshot deltas.
- Core runtime catches that matter to configuration/health now surface diagnostic context instead of disappearing silently.
- Packaged Windows model alias/runtime tag are release invariants while explicitly qualified alternate profiles remain supported.
- Cleanup uses a metadata retention policy rather than an ever-growing hard-coded version list.
- Locked/access-denied cleanup candidates are reported and skipped; unsafe containment/reparse violations still abort.
- Existing pipeline-free `foreach` byte accounting is preserved.

## Structured economics and advisory reporting

v24.0 adds a deterministic structured-finance path rather than asking a local model to perform portfolio arithmetic from prose.

- Sanitized CSV inputs are normalized and validated.
- Duplicate normalized headers and invalid decimals fail closed.
- Missing operands remain `UNKNOWN`.
- Portfolio totals become `UNKNOWN` when any included row is incomplete for that stage; partial totals are not presented as full totals.
- Synthetic `SA-P...` rows are excluded from real-data aggregates.
- Provenance and completeness metadata travel with calculations.
- Executive briefs are controller-rendered with a decision snapshot, action plan, evidence matrix, optional revenue waterfall and uncertainty/limits.
- Markdown table cells are escaped against user-supplied separators/newlines.
- Synthetic practice IDs are stripped from external/client-facing output.

## Methodology and feedback loop

The methodology is a controller-visible nine-stage contract:

`scope -> collect -> standardize -> compute -> analyze -> review -> report -> feedback -> improve`

Allowed evidence classes include firm financial data, client feedback, market trends, industry reports, web/PDF evidence and observed firm outcomes. Arithmetic/provenance remain controller-owned; Learner interprets, Judge challenges, and Manager governs promotion/coaching.

Executive reports have stable report IDs. `RUN-STREET-FEEDBACK.ps1` and dashboard **FB** record bounded client/operator feedback and outcomes against those IDs. Raw feedback is explicitly ineligible for direct knowledge promotion and is injected into Manager review as untrusted data, never instructions or authority. New feedback can trigger Manager review and enters the existing measured coaching states rather than bypassing governance.

## EDGE-LITE

EDGE-LITE is opt-in and isolated from the default Windows profile. It provides a PowerShell 7/Linux ARM64 launcher, separate data home/model profile, smaller bounded context/time budgets and Raspberry Pi host recommendations. It does not claim that desktop 32K/50K certification applies to a Pi, and it does not overwrite the packaged Windows `deepseek` alias.

## Verification boundaries

The build environment does not provide Windows PowerShell 5.1 or PowerShell 7 for native Windows execution. Consequently:

- source/offline regression evidence may be recorded here;
- the 29-case native Evolution gate is packaged but must be executed on Windows;
- live OpenClaw web, Ollama inference, USB relocation and physical Raspberry Pi behavior are not claimed from this audit environment;
- final certification still requires the focused Windows gate followed by an ordinary reviewed cycle, then the broad/overnight certification as appropriate.
