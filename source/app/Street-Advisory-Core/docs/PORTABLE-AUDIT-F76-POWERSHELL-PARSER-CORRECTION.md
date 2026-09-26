# Street Advisory F76 PowerShell Parser Correction Audit

## Scope

F76 is a narrow corrective release on the sealed F75 comprehensive whole-program baseline. It does not change the F75 portability architecture, learning/Judge/Manager design, OpenClaw/Ollama topology, recovery model, or overnight coverage model.

## Physical F75 failure

Windows PowerShell rejected `lib/ReviewCalibration.ps1` before dashboard startup:

`Unexpected token '`n' in expression or statement.`

The exact F75 source line contained the literal characters backtick + `n` between two executable statements:

`...MaximumCharacters*4+4096))`n    $text=Read-StreetUtf8TextBounded ...`

That token was intended to be a physical newline. F74 had separate physical lines; the defect was introduced while F75 changed the helper to use a bounded UTF-8 reader.

## Root cause

The F75 edit serialized a newline escape token into PowerShell source code rather than writing an actual line break. Windows PowerShell's AST parser therefore failed closed in `SourceValidation.ps1`. This was a software packaging/source-generation regression, not a user-machine, USB, antivirus, or configuration problem.

## F76 corrections

1. `ReviewCalibration.ps1` now has a physical newline between the `$maxBytes` calculation and `Read-StreetUtf8TextBounded` invocation.
2. `tests/test_f76_powershell_literal_newline_regression.py` reproduces the exact F75 defect and scans every packaged `.ps1` for the same parser-hostile between-statements pattern. The test was observed RED on the F75 bytes and GREEN after the correction.
3. F76 retains the target-Windows source gate, which uses the real Windows PowerShell parser when run on Windows.
4. Because the Linux build host has neither Windows PowerShell 5.1 nor `pwsh`, F76 does not falsely claim native PowerShell parse certification on the build host. The new offline regression closes the exact escaping class that escaped F75; the Windows package/source gate remains the authoritative native parser check.
5. `RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat` is now present at the package root and forwards arguments to the existing core overnight launcher using a quoted `%~dp0` path. This corrects the F75 packaging usability issue without duplicating the overnight controller.

## Preserved F75 protections

F76 retains F75's comprehensive whole-program hardening, including the USB-direct upstream OpenClaw foundation, no normal multi-thousand-file legacy cache migration, typed PowerShell OpenClaw bridge, bounded authoritative readers, long-path-safe portable cleanup, unified Regular/Portable/Both overnight certification, full executable Python regression inventory, atomic authoritative state, fail-closed recovery, process ownership checks, and explicit external-only treatment of Computer A -> B -> A and destructive power-loss certification.

## Physical boundary

The build environment cannot run Windows PowerShell 5.1 or the physical USB appliance. On Windows, the package verifier/source gate must parse every PowerShell file before the portable one-click path writes to the USB. A successful Windows package verification is therefore the first native confirmation of this correction.
