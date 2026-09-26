# Street Advisory F38 Portable Transaction-Resilience Audit

## Scope

F38 preserves the F37 parser gate, F36 host-resilience layer, and F35 USB-authoritative state architecture. It changes the U5 repair transaction and one-click recovery behavior only; governed learning, Learner/Judge/Manager roles, OpenClaw policy semantics, evidence admission, and model routing are unchanged.

## Real F37 failure reproduced from the operator log

The F37 one-click package verification passed, U5 loaded the prior U3 inventory, validated all 151 operational control files, backed up the closure, and patched 10 files. Windows then stopped exposing the entire `E:` volume. The next atomic replacement reported that its sibling temp source was gone, and rollback immediately failed with `Cannot find drive. A drive with the name 'E' does not exist.`

No F37 code path intentionally dismounted, formatted, or reassigned the USB. The primary event was a removable-volume disappearance. The software defect was that the transaction assumed the original drive letter remained continuously usable for both forward patching and rollback.

## F38 transaction repair

### Delta-only writes

U5 still validates every file in the layout-derived operational closure against the prior U3/U5 inventory and the new package. It now builds a separate change set and backs up/rewrites only files whose bytes differ. An already-current file is verified but not rewritten. This substantially reduces small-file writes and the duration of the vulnerable mutation window on removable media.

### Durable verified copies

U5 backup, patch, and restore copies use same-volume sibling temporary files, write-through file streams, durable flush, atomic promotion, and post-write length/SHA-256 verification. Metadata/journal writes retain the durable atomic helpers.

### Drive-letter-independent transaction journal

New journals use schema 2 and store `portableInstanceId` plus a relative backup location rather than treating the original `E:\...` path as identity. Recovery proves the current `portable-runtime.json` instance ID before touching recovery files.

### Backward recovery of the interrupted F37 transaction

F38 accepts the F37 schema-1 U5 journal. It extracts only the validated `launcher-repair-<guid>` backup leaf from the historical absolute backup path, relocates that backup under the currently proven portable root, verifies the same `portableInstanceId`, restores the pre-transaction files/metadata, and verifies the restored portable inventory hash. This means an F37 transaction that began on E: can be recovered after the same USB remounts as F: or another letter.

### Bounded same-appliance remount recovery

`ATOMIC_TARGET_VOLUME_UNAVAILABLE` explicitly distinguishes a missing target volume from an ordinary missing temp file. U5 also checks whether the proven portable root has disappeared.

If the USB disappears before mutation while backup staging is in progress, F38 waits up to the bounded recovery window for the same `portableInstanceId`, discards any partial backup staging after remount, and returns the dedicated retry code 85.

If the USB disappears after mutation begins, F38 waits for the same `portableInstanceId`, rolls the interrupted transaction back to the prior verified bytes, verifies the restored inventory, and only then returns code 85.

The one-click launcher reacts to code 85 by resolving the same instance ID at its current drive letter and retrying U5 exactly once. A second disappearance fails closed. Unknown/different Street USBs cannot satisfy the retry filter.

### Journal write amplification removed

F38 does not rewrite the U5 journal after every individual control file. The durable journal records the transaction before mutation and is updated at the commit boundary. This reduces unnecessary metadata churn on flash media while preserving recoverability.

## Existing protections retained

- F37 native Windows PowerShell parse gate before U5.
- F36 ownership-aware Ollama cleanup and unknown-owner refusal.
- Enforced RAM/context tiers and independent RAM-detection fallback.
- NTFS preference, exFAT warning, FAT32 full-appliance rejection.
- LOCAL AI vs INTERNET RESEARCH readiness separation.
- Named Ollama/OpenClaw/Node/Python executable-policy diagnostics.
- Rotating verified OpenClaw recovery snapshots and interrupted-session marker.
- Clean shutdown sequencing before SAFE-TO-REMOVE.
- D: -> E: relocation progress-format regression fix.
- Hash-chained accepted-learning Computer A -> B -> A continuity proof.

## Retained host-compatibility matrix

F38 keeps the full F36/F37 host boundary: NTFS is preferred, exFAT is allowed with a durability warning, and FAT32 is rejected for the full mutable appliance. The RAM/context admission ceiling remains enforced. AppLocker, WDAC, SmartScreen, Defender/antivirus, BitLocker, and corporate removable-media policy are diagnosed but never bypassed. `LOCAL AI` readiness and `INTERNET RESEARCH` readiness remain independent, so loss of network access does not masquerade as a broken local model. OpenClaw recovery remains a separate verified rotating ring, and clean shutdown still gates `SAFE-TO-REMOVE`.

The physical acceptance sequence remains Computer A -> Computer B -> Computer A using `TEST-STREET-PORTABLE-CONTINUITY.ps1`; F38 transaction hardening does not replace that proof.

## Physical boundary

Software can detect, stop, recover, and reduce writes around a disappearing drive, but it cannot supply electrical power to an unplugged/unstable USB device. If the same device repeatedly vanishes from Windows, test a direct USB port (no hub), another port/controller, another cable/enclosure if applicable, disable problematic selective-suspend behavior manually if appropriate for the machine, and strongly prefer a high-endurance USB 3.x SSD/flash device. F38 deliberately does not alter Windows power/security policy automatically.

## F38 offline verification evidence

- Full packaged Python regression suite: **1,094 / 1,094 PASS** across **118** `test_*.py` files.
- F38 disconnect/remount/rollback regression cases: **9**.
- Current-release core payload before `PACKAGE-MANIFEST.json` / `SHA256SUMS.txt`: **357 files**.
- PowerShell files covered by the delimiter-aware offline structural scan: **120**.
- The F37 native Windows parser gate remains in the package verifier and executes before U5 on Windows.
- Development-only plan/spec files and Python cache artifacts shipped: **0**.
- `Street-Advisory-F38-FULL-SOURCE.txt` is plain UTF-8 text, not Base64, and indexes/reproduces every other shipped file.

## Offline audit boundary

The build environment cannot emulate a physical Windows USB controller dropping and remounting the drive, nor can it execute Windows PowerShell 5.1 here. F38 therefore distinguishes offline code/package certification from the next target-Windows run. The one-click native parser, actual F37 interrupted-journal recovery, USB remount behavior, bundled runtime startup, and Computer A -> Computer B -> Computer A continuity remain real-host evidence.
