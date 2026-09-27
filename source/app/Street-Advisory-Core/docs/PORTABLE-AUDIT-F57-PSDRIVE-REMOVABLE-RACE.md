# Street Advisory F57 - Removable-Drive Provider / False-Disconnect Repair

Revision: `AUTO-REMEDIATED-F57-PORTABLE`

## Physical evidence

The F56 one-click run first proved the intended appliance at `E:\Street Advisory` and recorded portable instance `0123456789abcdef0123456789abcdef`. U5 then loaded 72,888 inventory records, patched nine control files transactionally, and entered updated-inventory validation. During that structure-only pass, PowerShell emitted repeated `Cannot find drive. A drive with the name 'E' does not exist.` errors. The same U5 process then successfully used the portable root to roll the repair back to the prior verified bytes.

That evidence is inconsistent with treating the error alone as proof of physical USB removal. The vulnerable structure validator called `Join-Path` once for every inventory record even though it needed only lexical path normalization/containment. On removable media, that unnecessarily couples pure validation to the PowerShell FileSystem/PSDrive provider view.

## F57 remediation

1. `PathCompat.ps1 / Join-StreetRelativePath` now composes relative path segments with `System.IO.Path.Combine` and then performs the existing containment assertion. Traversal rejection remains unchanged.
2. `PortableRuntime.ps1 / Resolve-StreetPortableRelativePath` now performs provider-independent `System.IO.Path` composition. `Test-StreetPortableIntegrityInventoryStructure` can therefore validate tens of thousands of records without tens of thousands of drive-provider lookups.
3. `REPAIR-STREET-PORTABLE-LAUNCH.ps1` uses the provider-independent helper for portable-root-relative metadata/control paths.
4. U5 now has `Test-StreetPortableRepairRootIdentityDotNet`, which verifies directory existence, manifest existence, non-reparse identity surfaces, schema-shaped 128-bit `portableInstanceId`, and exact instance equality using `System.IO` rather than PSDrive state.
5. U5 disconnect classification consults that identity proof before treating `Test-Path`/provider failure as physical media loss. If the same instance is still mounted, the original operation is treated as an ordinary transaction failure and rolls back; it is not mislabeled as a disconnect.
6. Portable reacquisition enumerates `System.IO.DriveInfo`, uses provider-independent path construction and existence checks, rejects reparse root/manifest surfaces, requires the exact instance id, and fails closed if more than one mounted root claims that id.
7. Genuine disconnect behavior remains bounded: the U5 journal and verified backups are retained, reacquisition waits only for the configured window, and the one-click launcher retries U5 at most once after exact-instance recovery.

## Three-layer mitigation

| Failure vector | Prevention | Independent check | Safe fallback |
| --- | --- | --- | --- |
| PSDrive/provider false negative during structure validation | No provider lookup for lexical joins | Root containment validation | Reject malformed paths without mutating state |
| Provider says drive missing while volume is mounted | `System.IO` exact-instance identity probe | Manifest id + reparse rejection | Roll back as ordinary U5 failure; do not claim disconnect |
| Genuine USB removal | Durable U5 journal + verified backups | `DriveInfo` reacquisition by exact instance id | Bounded wait, verified rollback, single launcher retry |
| Wrong/remapped USB | Never trust drive letter as identity | Exact 128-bit `portableInstanceId`; ambiguity rejection | Fail closed without continuing mutation |

## Verification boundary

The Linux build host can statically and behaviorally test the shipped source/package but cannot emulate the exact Windows removable-media provider behavior that produced the field failure. F57 therefore remains subject to the real Windows/USB Stage 5, Stage 6, and final certification gates.
