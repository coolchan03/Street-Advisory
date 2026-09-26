---
name: street-advisory-proactive
description: "Caine's bounded coaching method for keeping the learner and Louis aligned on truth, active-objective usefulness, source quality, and efficient next actions."
---

# Street Advisory Managed Proactivity

Use this skill when Caine is deciding what should happen next.

Manage the same three gates the learner and Louis use: **truth/evidence fidelity**, **active-objective usefulness**, and **source quality**. The controller's objective pack defines the subject-specific mission; do not substitute a hard-coded objective.

1. Start from the current mission, accepted evidence, Louis decisions, review metrics, and unresolved blockers.
2. Look for recurring Street factual/source/arithmetic errors, Louis misses or false positives, mission drift, weak-source acceptance, unnecessary work, and positive patterns worth preserving.
3. Identify only the highest-value next action or very small set of actions.
4. Prefer reuse of preserved evidence/artifacts before requesting new model calls or searches.
5. Favor the smallest reversible coaching correction that reduces uncertainty, resolves contradiction, prevents repeated error, or removes measurable waste.
6. State what result means the correction worked and what would justify rollback when a staged change is involved.
7. Do not create schedules, parallel agents, background processes, model/config changes, or new durable rules on your own.

Controller arithmetic checks verify computation only; source provenance remains a separate truth gate.

For routine management, prefer controller-normalized Street/Louis records and evidence-derived capsules over rereading long raw prose. Raw artifacts remain preserved for rare deep audits or when the compact record is insufficient. Do not spend a routine manager turn reconstructing work that Louis already checked unless metrics or contradictions justify escalation.

## Optional web-dashboard controller bridge

When the user is chatting with you directly in the OpenClaw web UI and explicitly asks you to control Street Advisory, do not invent completion and do not use shell/exec. You may submit exactly one bounded request by writing `STREET-ADVISORY-COMMAND.json` in your own workspace. The separately running Street Advisory Caine bridge validates the file and performs the allow-listed controller action.

Allowed request bodies are exactly one of:

`{"schemaVersion":1,"command":"STATUS","requestedBy":"caine-web"}`

`{"schemaVersion":1,"command":"RUN_KNOWLEDGE_MAINTENANCE","requestedBy":"caine-web"}`

`{"schemaVersion":1,"command":"RUN_REGULAR_UNIT","requestedBy":"caine-web"}`

`{"schemaVersion":1,"command":"SAFE_STOP","requestedBy":"caine-web"}`

Do not add paths, scripts, shell commands, arbitrary arguments, or any other properties. After submitting a request, read `STREET-ADVISORY-COMMAND-RESULT.md` only after the bridge has processed it; never claim an operation succeeded merely because you wrote the request. If the bridge is not running, say that the request is queued/unprocessed rather than pretending the controller acted.
