# F82 Diet Native Windows Closure Audit

## Trigger

A native Windows F81 Diet run correctly rejected an already-active `Unattended-WebOnly` workflow owner, but its own finalization then failed with `Argument types do not match`; support-bundle creation failed because `Compress-Archive` was unavailable; and the BAT incorrectly reported that no crash receipt existed.

## Root causes and corrections

1. **PowerShell 5.1 DLR collection binding.** `Write-DietSummary` crossed the script-scoped `System.Collections.Generic.List[object]` Diet stage ledger directly through `@(...)`/pipeline/foreach array binding. The summary now snapshots the list with `[object[]]$stageRows=$script:DietStages.ToArray()` and only filters/enumerates that CLR array. The emergency-receipt target list also crosses its generic-list boundary with `.ToArray()`.
2. **Source-gate blind spot.** The existing DLR hazard detector understood same-scope generic-list declarations but did not track an explicitly `script:` scoped generic list into a function scope. It now records script-scoped generic lists and rejects direct `@($script:list)` use across function boundaries.
3. **Optional archive module treated as mandatory.** `CREATE-STREET-DIET-SUPPORT-BUNDLE.ps1` required `Compress-Archive`. F82 instead uses .NET Framework `System.IO.Compression.FileSystem` / `System.IO.Compression.ZipFile.CreateFromDirectory`, preserving the existing size cap and outer two-minute child timeout without depending on Microsoft.PowerShell.Archive.
4. **BAT crash-receipt display bug.** F81 assigned `%DIET_CRASH%` and expanded it inside the same parenthesized `IF` block with delayed expansion disabled, so the expansion could be stale/empty. F82 uses the LOCALAPPDATA/TEMP receipt paths directly inside the failure block.

## Expected admission behavior

An active legitimate Street workflow remains a fail-fast admission result. F82 does not kill it. The operator should use `STOP-STREET-ADVISORY.bat`, verify Street is idle, and rerun the Diet exam. The correction is that this expected failure must now produce a valid summary/failure ledger and, when a controller-level failure receipt exists, display it correctly.

## Verification boundary

The build host does not provide Windows PowerShell 5.1, so native execution of the exact Microsoft DLR and .NET Framework ZIP path remains a Windows-host gate. Offline regression specifically pins the three observed F81 failures and the existing Diet/source-validation lineage.
