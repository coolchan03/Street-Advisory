# Street Advisory F30 USB-Authoritative Portable Boot

F30 changes portable storage architecture: the USB is the authoritative Street Advisory installation. Street learning, OpenClaw persistent state, configuration, bundled runtimes, model data, recovery metadata, and the data required for continuity on another compatible Windows computer remain with the portable drive.

## What runs from the USB

A fully self-contained Windows portable root contains `Application`, `Runtime`, `OllamaModels`, `StreetAdvisoryData`, `OpenClawState`, `OpenClawBackup`, portable verification metadata, and `.portable-runtime` control data. `STREET_ADVISORY_HOME` binds directly to `<USB>\StreetAdvisoryData`; `OPENCLAW_STATE_DIR` and `OPENCLAW_CONFIG_PATH` bind directly to `<USB>\OpenClawState` and its `openclaw.json`.

F30 does not copy the Street or OpenClaw persistent trees to `%LOCALAPPDATA%` for an ordinary session and does not perform a full-tree copy-back during shutdown. Per-launch worker files, PID/ownership records, gateway stdout/stderr, and bounded progress records live under `<USB>\.portable-runtime\session-<id>` and are removed after owned services stop cleanly.

Windows may still create operating-system-managed caches, Defender history, event logs, or similar metadata. Those are not Street application state and are not required when the USB moves to another computer.

## Learning continuity test

The decisive portability behavior is:

1. Plug the portable drive into compatible Windows computer A.
2. Start Street from the portable launcher.
3. Let Street perform governed learning so accepted knowledge changes `StreetAdvisoryData` on the USB.
4. Exit Street normally and allow owned Ollama/OpenClaw processes to stop.
5. Move the USB to compatible Windows computer B.
6. Start Street from the USB. The accepted knowledge from computer A must already be present without needing any file from computer A.

That is the F30 source-of-truth contract.

## Existing F27 USBs

U5 promotes a verified schema-5 full portable manifest from `hybrid-local-mutable-state` to `usb-authoritative-mutable-state` while updating only the portable control/inventory metadata. Models, runtimes, knowledge, and OpenClaw state are not recopied.

If an F27 crash left `portable-session-active.json`, F30 protects possible uncommitted learning. On the same host, with the old launcher no longer alive and its staged state still present, F30 performs one visible one-time transactional commit of that old F27 staged state to the USB. After that migration, F30 operates USB-native. If that legacy marker points to another host or missing staged data, F30 stops with an explicit recovery message rather than silently abandoning possible learning.

## Startup sequence

1. Quick immutable/package verification.
2. Write/read/delete preflight on the USB root, `StreetAdvisoryData`, and `OpenClawState`.
3. Portable launcher ownership lock.
4. Drive-letter relocation/rebase when the USB moved from (for example) D: to F:.
5. One-time legacy F27 recovery check.
6. Direct binding to USB-authoritative Street/OpenClaw state.
7. Bundled Ollama/OpenClaw/Node/Python runtime checks.
8. Destination-host advisory profile.
9. Private Ollama on `127.0.0.1:11435`.
10. Managed-agent context refresh under a bounded parent.
11. OpenClaw policy normalization plus bundled CLI validation (shared 120-second validator budget inside a 150-second parent).
12. Private OpenClaw gateway on `127.0.0.1:18790` with progress/PID/phase/deadline supervision.
13. Runtime handoff checks.
14. Dashboard first-menu handshake.
15. Normal dashboard operation and governed learning directly against USB state.
16. Owned-service shutdown and removal of per-launch `.portable-runtime` worker/session files only.

## Failure behavior

F30 writes startup diagnostics to `PortableDiagnostics\startup\LATEST.txt` and `LATEST.json` on the USB, outside both mutable Street knowledge and OpenClaw state. Child stages report phase, PID, elapsed time, progress, and a hard deadline rather than appearing frozen indefinitely. The launcher only prints the diagnostic path after confirming the file exists.

A fresh F30 startup failure does not need to copy Street/OpenClaw state back from a host because persistent state was never staged there. Cleanup stops only processes Street owns and removes only proven per-launch control files. Authoritative state remains on the USB.

## U1-U5 meaning in F30

- **U1** creates or refreshes the self-contained portable installation and marks it `usb-authoritative-mutable-state`.
- **U2 / K** explicitly previews and merges governed knowledge between the laptop installation and portable Street. Normal startup never invokes this automatically.
- **U3** performs the full immutable payload verification and records its receipt.
- **U4** certifies the actual USB, including direct write/read/delete persistence in both Street and OpenClaw state roots.
- **U5** installs the current portable control layer and promotes an existing verified F27 full-portable state policy without recopying large data.

## Moving between computers

The drive letter is not authoritative. The launcher derives its root from its own location, and `Update-StreetPortableLocation` rebases portable-owned paths when the root changes. A compatible Windows x64 host still needs enough hardware resources and permission to execute the bundled programs. Corporate AppLocker/WDAC, antivirus quarantine, inadequate RAM, occupied required ports, or hardware/runtime incompatibility can prevent launch; these are reported as host constraints rather than silently using host Street data.

## Knowledge back to the laptop

Portable learning remains on the USB automatically. When desired, use U2/K to preview and merge portable knowledge into the normal laptop Street installation. That operation is explicit and separate from portable boot/shutdown.


## F30 observed Windows startup repair

F30 corrects two defects proven by the F27 target-host log. First, portable policy validation no longer hard-codes a 30-second `openclaw config validate` budget. It consumes the shared `OpenClawConfigValidationTimeoutSeconds` release value (120 seconds) and gives the parent worker 30 additional seconds for normalization, process startup, serialization, and commit. Progress/liveness output remains visible every five seconds and the stage still fails closed if the bounded validator cannot finish.

Second, startup diagnostics no longer live under the mutable `StreetAdvisoryData` tree. The fixed operator path is `<USB>\PortableDiagnostics\startup\LATEST.txt` with JSON alongside it. The one-click BAT and PowerShell launcher verify that the report file exists before printing a report path; otherwise they explicitly report that no diagnostic file was created. This prevents a state replacement, recovery, or knowledge operation from erasing the diagnostic that the launcher just told the operator to open.


## F30 observed Windows OpenClaw schema-shape repair

The first native F29 USB-authoritative launch proved that storage, diagnostics, Ollama startup, and the longer validation budget were working, but the bundled OpenClaw 2026.9.2 validator rejected six persisted legacy config shapes before Gateway launch: `agents.defaults.imageModel`, `tools.deny`, `tools.byProvider.ollama.allow`, `gateway.nodes.commands.deny`, `plugins.allow`, and `plugins.load.paths`. Five were object-shaped values where the OpenClaw schema requires string arrays; `imageModel` was not a valid model selector.

F30 adds a portable-only, schema-aware compatibility repair before Street applies its normal model/runtime policy. Known string-array fields accept only deterministic legacy representations: a real array, one nonblank string, an empty object, an object with numeric array indexes and string values, or a boolean-set object whose true keys become the array. Arbitrary objects and mixed/ambiguous values still fail closed. `imageModel` preserves a valid scalar or `{primary,fallbacks}` selector, can recover deterministic legacy list/set forms into primary plus fallbacks, and removes an empty optional selector rather than inventing a model.

The repair covers global tools, `tools.byProvider`, per-agent tool policy for both `agents.list` and `agents.entries`, Gateway node-command allow/deny lists, plugin allow/deny lists, and plugin load paths. It does not run `openclaw doctor --fix`, does not weaken validation, and does not alter the USB-authoritative storage contract. The repaired candidate must still pass the bundled `openclaw config validate` command before it can replace the portable config or start Gateway.
