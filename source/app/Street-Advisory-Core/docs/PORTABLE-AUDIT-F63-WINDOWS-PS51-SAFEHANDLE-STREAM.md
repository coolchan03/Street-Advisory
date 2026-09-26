# Street Advisory F63 - Windows PowerShell 5.1 SafeHandle Stream Audit

## Trigger

The physical F62 Windows/USB run passed package PowerShell parsing, portable identity, U5, U4, host preparation, and copied more than 2,250 OpenClaw cache files through the extended-path copy layer. It then failed while hashing a long-path file in `Get-StreetFileSha256Atomic`. Windows PowerShell 5.1 bound `New-Object System.IO.FileStream -ArgumentList $handle,[System.IO.FileAccess]::Read` incorrectly and attempted to convert the literal text `[System.IO.FileAccess]::Read` to the enum.

## Root cause

The F61/F62 long-path SHA implementation correctly used `CreateFileW` to obtain a `SafeFileHandle`, but then crossed back through the PowerShell `New-Object` constructor binder for the `FileStream(SafeFileHandle, FileAccess)` overload. That binder behavior differs from the Python/static Linux release checks and failed on the actual Windows PowerShell 5.1 host.

## F63 remediation

1. `NativeLongPathFileIO` now imports `System.IO` and exposes a typed C# `OpenReadStream(SafeFileHandle)` method.
2. `Get-StreetFileSha256Atomic` calls that helper instead of constructing the stream through `New-Object -ArgumentList`.
3. A regression rejects the exact F62 failing expression.
4. A package-wide runtime regression rejects any `New-Object ... -ArgumentList` line that also contains a static/enum `]::` expression, preventing the same PowerShell-5.1 binding class from moving elsewhere.
5. Existing `CreateFileW`, `CopyFileW`, `DeleteFileW`, 512-character OpenClaw payload bound, 248-character directory bound, provider-independent `.ocn/.ocp` construction, and crash-recovery semantics are unchanged.

## Downstream lifecycle audit

The repair keeps the ownership model unchanged: the SafeFileHandle is created from the same verified extended path, the stream owns/disposes the handle after successful construction, and the fallback explicitly disposes the handle if construction fails. SHA-256 is still computed as a streaming hash. Cache copy verification, Stage 6 authoritative-tree fingerprinting, `.ocn/.ocp` commit/recovery, and post-commit cleanup all continue to call the common hash/delete primitives.

The F62 physical failure occurred before a local OpenClaw session could be committed back to the authoritative USB OpenClaw tree. F62 did install its verified control-layer delta through U5; F63 is designed to update that same existing portable installation transactionally.

## Release boundary

The release build host still cannot execute Windows PowerShell 5.1 itself. The F63 package therefore retains the pre-U5 Windows AST parse gate and adds a regression for the observed runtime binder defect. Real Windows/USB execution remains the final physical certification boundary.
