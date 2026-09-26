# Street Advisory Test Organization

Street Advisory v25.9 retains the historical one-file-per-release regression layout with purpose-based active suites. Historical regression source is retained as ordinary UTF-8 Python source strings inside regression bundle modules so every unique assertion can still execute without shipping hundreds of `test_v*.py` files.

## Active suites

- `test_quick_certification.py` — current pre-overnight launcher/lifecycle/portable closure
- `test_release_regressions.py` — current release/package invariants
- `test_upgrade_rehearsal.py` — upgrade/recovery rehearsal
- `test_legacy_openclaw_cache_compatibility.py` — retired F103 cache compatibility only
- `test_regression_core.py` — historical core/controller regressions
- `test_regression_runtime.py` — historical runtime/process/web regressions
- `test_regression_portability.py` — historical USB/portable regressions
- `test_regression_certification.py` — historical release/certification regressions
- remaining stable domain suites cover knowledge, learning ledger, Ollama subset, peer scope, pricing exam, and work journal.

## Backward compatibility

`tests/regression-index.json` maps historical logical filenames to the active bundle and source selector that contains them. `tools/TEST-STREET-PYTHON.ps1` resolves old requested filenames through that index. Evidence continues to report the requested logical filename while also recording the physical bundle file and selector.

## Retired duplicate quick-cert suites

The release-specific v25.3/v25.4/v25.5/v25.6/v25.7 quick-cert test modules were superseded by `test_quick_certification.py`. Their current unique requirements were merged into the stable suite rather than retaining four increasingly stale copies.

The package must not add a new `test_v25_*.py` file for each release. New regression coverage should be added to the appropriate stable purpose suite or historical bundle.
