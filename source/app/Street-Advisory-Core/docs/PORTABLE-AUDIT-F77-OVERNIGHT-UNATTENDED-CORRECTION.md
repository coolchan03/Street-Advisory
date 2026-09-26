# Street Advisory F77 Overnight Unattended Correction Audit

## Scope

F77 is a narrow correction on F76/F75. It does not redesign the application, agents, OpenClaw/Ollama topology, USB state authority, or the Regular/Portable/Both overnight architecture.

## Real Windows failure reproduced from operator evidence

During `10P-PORTABLE-INITIAL`, Stage 4 called `Disable-StreetPortableOpenClawAllPluginsForSession` without the mandatory `RuntimeDirectory` argument. Windows PowerShell therefore entered its interactive mandatory-parameter prompt:

`Supply values for the following parameters: RuntimeDirectory:`

The outer overnight controller monitored only whether the child process had exited, so it continued printing a 30-second `still active` heartbeat even though useful progress had stopped.

## Root cause

`tools/TEST-STREET-STAGE4-CORE-BOOT.ps1` created a real USB state session and already had the authoritative runtime path in `$usbSession.RuntimeRoot`, but omitted `-RuntimeDirectory $usbSession.RuntimeRoot` from the core-only plugin fallback call. The other production callers passed the parameter correctly.

## F77 corrections

1. Stage 4 now passes `-RuntimeDirectory $usbSession.RuntimeRoot`.
2. `TEST-STREET-PORTABLE-OVERNIGHT.ps1` launches child PowerShell processes with `-NonInteractive`.
3. The top-level overnight controller also launches its PowerShell child stages with `-NonInteractive`. A future missing mandatory parameter therefore fails closed rather than prompting unattended.
4. Portable child tests emit `[PORTABLE-SUBTEST] START/PASS/FAIL` activity markers.
5. The outer overnight 30-second heartbeat reads only those bounded markers and displays the current inner portable activity, instead of reporting only elapsed time.
6. A regression scans every call to `Disable-StreetPortableOpenClawAllPluginsForSession`; all executable callers now supply `RuntimeDirectory`.

## Old exam versus current exam

The operator-provided old comprehensive exam is not the F76/F77 controller. The older reference lacks `-Mode Regular|Portable|Both` and the `10P-PORTABLE-INITIAL` / portable soak / `89P-PORTABLE-FINAL` lane. Seeing `10P-PORTABLE-INITIAL` in a live run is evidence that the newer unified exam is executing.

## Remaining physical boundary

The build environment cannot execute Windows PowerShell 5.1 or the physical USB. Native Windows execution remains authoritative for host policy, removable-media controller behavior, and real cross-host/power-loss gates. F77 specifically removes the known unattended prompt path and makes similar PowerShell binding failures fail fast.
