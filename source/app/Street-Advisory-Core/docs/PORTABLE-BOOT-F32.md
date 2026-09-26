# Street Advisory F32 Portable Root Resolution Repair

## Observed native-Windows failure

F31 successfully verified its extracted 316-file package, then failed immediately at read-only USB discovery with:

`NO_STREET_PORTABLE_ROOT: No valid Street Advisory portable appliance was found on D: through Z:.`

The same physical appliance had previously passed U3/U4 and launched as `D:\Street Advisory` under earlier portable revisions.

## Root cause

`RESOLVE-STREET-PORTABLE-ROOT.ps1` ended a successful candidate probe with:

`$root.TrimEnd([char[]]@('\\','/'))`

In PowerShell a backslash is not a string escape character. The first element therefore represented two characters, while array conversion from an object array to `char[]` converts each source element to one `char`. That conversion can fail. The resolver wrapped the entire candidate probe in a broad catch and returned `$null`, so the real exception was hidden and every otherwise-valid candidate could collapse to “not found.”

## F32 repair

F32 uses `[IO.Path]::DirectorySeparatorChar` and `[IO.Path]::AltDirectorySeparatorChar` to construct the trim set; no multi-character string-to-char conversion is involved.

The resolver now returns a structured candidate result with `Valid`, `Root`, and `Reason`. Nonexistent drive candidates remain quiet. If an actual `X:\Street Advisory` directory exists but fails identity, the resolver prints a read-only diagnostic such as:

`CANDIDATE_REJECTED: D:\Street Advisory | Reason=MISSING_IDENTITY_COMPONENT: portable-integrity.sha256`

or:

`CANDIDATE_REJECTED: D:\Street Advisory | Reason=PROBE_EXCEPTION: <message>`

The one-click launcher still requires exactly one valid appliance and still performs no diagnostic/control write until identity has passed.

## Scope

F32 does not alter USB-authoritative persistence, learning/evidence semantics, OpenClaw schema repair, U1/U2/U3/U4/U5 architecture, model routing, Learner/Judge/Manager personalities, or accepted knowledge. It is a resolver correctness/observability repair around the F31 lifecycle.

## Verification

A dedicated F32 regression prevents reintroduction of the failing explicit `char[]` pattern, requires path-separator constants, requires visible candidate rejection reasons, and preserves acceptance of known schema-3/4/5 portable manifests including the F27 hybrid policy for one-time upgrade and the F28+ USB-authoritative policy.
