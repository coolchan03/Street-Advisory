# Street Advisory v25.7 Filesystem / Stable Launcher Audit

## Trigger
The physical v25.6 package-root quick-cert BAT attempted to execute a package-root `RUN-STREET-v25.6-QUICK-CERTIFICATION.ps1` that was never shipped. The actual controller lived under `app\Street-Advisory-Core`. The same package also accumulated hundreds of release-named Python regression files and multiple versioned quick-cert launchers.

## v25.7 corrections
- Replaces versioned quick-cert entrypoints with one stable root `RUN-STREET-QUICK-CERTIFICATION.bat`.
- Root BAT dispatches to the real core BAT; core BAT invokes the real core PS1.
- Removes versioned v25.3-v25.7 quick-cert launcher/controller names from the shipped surface.
- Consolidates the active Python test directory from 228 test modules to 14 purpose-named modules.
- Preserves unique historical regression source in four normal-text bundle modules and maps 220 historical logical filenames through `tests/regression-index.json`.
- Keeps old logical focused/Diet/overnight requests working through alias resolution.
- Replaces four superseded release-specific quick-cert suites with one stable current quick-cert suite.
- Updates the overnight current-release stage-name ledger to v25.7.

## Safety properties
Historical source is not dropped merely to reduce file count. Each bundled source executes in a distinct namespace with an emulated original `__file__`, preserving path-relative behavior. The current quick-cert gate does not execute the entire historical archive; the full regression/certification gate does.

## External boundary
Linux packaging can certify source/package/test behavior but cannot certify native Windows PowerShell 5.1, a physical exFAT USB device, or the bundled Windows Ollama/OpenClaw processes. The stable quick-cert launcher remains the physical pre-overnight gate.

## Offline audit result
- Active `test_*.py` modules: 14 (down from 228 in v25.6).
- Consolidated historical sources: 215 across four bundle modules.
- Historical logical filename aliases: 220.
- Superseded quick-cert suites: 4 / 37 cases, replaced by one stable 12-case current quick-cert suite. This exactly accounts for the full pytest total changing from 1,979 to 1,954; no non-quick historical regression source was dropped.
- Full consolidated pytest: 1,954 / 1,954 PASS.
- Warnings-as-errors pytest: 1,954 / 1,954 PASS.
- Historical standalone scripts: 10 / 10 PASS.
- Alias selector probe: historical F79 logical name resolved into `test_regression_certification.py` and executed 22 / 22 PASS.

Fresh-extraction verification is performed after the final archive is built and remains a separate release gate.

## Fresh extraction proof
The preliminary sealed ZIP was extracted into a separate directory: pytest 1,954/1,954 PASS; warnings-as-errors 1,954/1,954 PASS; standalone historical programs 10/10 PASS. The final archive is reverified again after this metadata is resealed.
