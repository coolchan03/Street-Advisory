# Street Advisory F64 - Session Root and Bounded Reader Contract Audit

## Physical evidence that drove F64

The real F63 Windows run passed the package PowerShell parse gate, proved the USB and portableInstanceId, completed U5, completed U4 at 13/13, staged roughly 5,000 OpenClaw files into `C:\Users\<user>\SO\O`, proved the private Ollama model at 16K, refreshed managed context, and atomically committed validated runtime policy. Private OpenClaw gateway startup then failed because `PortableSession.ps1` rejected `C:\Users\<user>\SO\O` as outside the current/F57/legacy local-session roots.

A separate supplied dashboard log exposed ten `SOURCE_INVALID_NAMED_PARAMETER` findings. All ten called `Read-StreetJsonBounded` with `-MaxBytes`, while the function declares `-MaximumBytes`. PowerShell parameter abbreviation must be an unambiguous prefix; `MaxBytes` is not a prefix of `MaximumBytes`, so those calls were real latent binding defects and the source gate was correct to reject them.

## Root-cause repair

1. `PortableSession.ps1` now contains `Get-StreetPortableF59OpenClawLocalSessionBase`, deriving the same `%USERPROFILE%\SO` (with the same LOCALAPPDATA/TEMP fallbacks) used by `PortableOpenClawCache.ps1`.
2. `Assert-StreetPortableLocalSessionPath` checks the F59+ short OpenClaw root before the older F58, F57-compatible, and legacy roots.
3. This is containment only, not ownership authority. `Get-StreetPortableSession` still revalidates the live USB `portableInstanceId`, launcher PID/start ticks, requires the environment OpenClaw path to equal the exact path recorded in the USB session record, and the cache lifecycle continues to verify its bounded owner record.
4. The ten affected bounded JSON call sites now use the exact declared `-MaximumBytes` parameter name. `SourceValidation.ps1` was not weakened or given an exception.

## Downstream audit

The gateway worker loads `PortableSession.ps1`, so the shared F59+ root compatibility applies before gateway control. Dashboard startup reaches the same `Get-StreetPortableSession` identity checks. Stage 3/4/5/6 and final certification continue to load the same session/cache libraries. F56-F63 path, removable-media, parser, recovery, MAX_PATH, extended-file-I/O, and PowerShell-5.1 SafeHandle protections are retained.

F64 adds regression coverage that:

- reproduces the exact F63 `SO\O` authorization mismatch;
- requires the cache creator and session validator to derive the same short root;
- proves the short root is still subordinate to live USB/session/launcher identity;
- scans all PowerShell call sites for the invalid `Read-StreetJsonBounded -MaxBytes` spelling; and
- checks all ten physically reported source-gate call sites use `-MaximumBytes`.

## Verification boundary

The release build host cannot execute Windows PowerShell 5.1 or the physical USB/OpenClaw appliance. F64 therefore keeps the pre-U5 Windows PowerShell parse gate and fail-closed source gate. Real Windows startup remains the final authority for gateway handoff and subsequent Stage 5/6 physical certification.
