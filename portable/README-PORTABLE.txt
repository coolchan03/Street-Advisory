STREET ADVISORY PORTABLE RUNTIME - v25.1 F5

1. Windows: run START-STREET-PORTABLE.bat. Linux launchers are provided but full controller operation on Linux/Pi is NOT CERTIFIED.
2. The launcher verifies the immutable application/runtime/model payload before starting anything. Mutable Street/OpenClaw state is synchronized separately and is not treated as tampering when it legitimately changes.
3. F5 fully portable exports bundle Runtime/Ollama, Runtime/OpenClaw, Runtime/Node, and Runtime/Python and do not require installed host runtimes for Windows x64 operation.
4. When OllamaModels is included, Street Advisory owns an isolated Ollama server on 127.0.0.1:11435 and never rewrites the host OpenClaw config.
5. Routine sync is knowledge-only and uses Street Advisory's governed capsule merge semantics. Runtime/model payloads and raw OpenClaw databases are not copied by normal U2/K sync.
6. Deletions, locks, PIDs, active runtime files, caches, dashboards/logs, and machine-specific runtime state are not propagated by sync.
7. Close installed Ollama before portable launch. The release default remains 50K; existing profiles remain authoritative. Host recommendations are advisory only.
8. A fully portable F5 export requires private OpenClaw state, a verified OpenClaw backup, selected models, and bundled Ollama/OpenClaw/Node/Python runtimes. External workspace/agent paths must be inside the cloned OpenClaw tree or the explicitly managed Street learner-workspaces tree.

Run VERIFY-STREET-PORTABLE.ps1 manually for an integrity-only check.