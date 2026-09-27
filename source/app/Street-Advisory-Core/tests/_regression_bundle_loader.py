from __future__ import annotations

import inspect
import unittest
from pathlib import Path


def expose_regression_sources(target_globals, sources, superseded_tests=None, direct_current_only=False):
    """Expose historical tests from plain-text bundles under stable module names.

    The original filename is retained as synthetic ``__file__`` so legacy tests
    continue resolving the Street core root exactly as they did before cleanup.
    Exact historical assertions that have been replaced by newer regressions can
    be omitted with ``superseded_tests`` while their source text remains retained
    in the bundle for traceability.
    """
    core = Path(target_globals["__file__"]).resolve().parents[1]
    target_module = target_globals.get("__name__", "")
    bundle_file = str(Path(target_globals["__file__"]).resolve())
    superseded = set(superseded_tests or ())
    selector = str(target_globals.get("__street_source_selector__", "") or "").strip()
    # Some consolidated bundles retain obsolete package-layout history that
    # is meaningful only when selected through its stable alias. Those bundles
    # may opt into current-only direct execution without changing other bundles.
    if direct_current_only and not selector:
        return
    selector_stem = Path(selector).stem.replace("-", "_").replace(".", "_")
    for filename, source in sources.items():
        stem = Path(filename).stem.replace("-", "_").replace(".", "_")
        if selector and stem != selector_stem:
            continue
        ns = {
            "__name__": f"_street_history_{stem}",
            "__file__": str(core / "tests" / filename),
            "__package__": None,
        }
        exec(compile(source, bundle_file, "exec"), ns, ns)
        for name, obj in list(ns.items()):
            if inspect.isfunction(obj) and name.startswith("test_"):
                if f"{filename}::{name}" in superseded:
                    continue
                unique = f"test__{stem}__{name[5:]}"
                obj.__name__ = unique
                obj.__module__ = target_module
                setattr(obj, "__street_source_file__", filename)
                target_globals[unique] = obj
            elif inspect.isclass(obj):
                try:
                    is_case = issubclass(obj, unittest.TestCase)
                except TypeError:
                    is_case = False
                if is_case:
                    for method_name in list(vars(obj)):
                        if method_name.startswith("test_") and f"{filename}::{name}::{method_name}" in superseded:
                            delattr(obj, method_name)
                    if not any(method_name.startswith("test_") for method_name in vars(obj)):
                        continue
                    unique = f"Test__{stem}__{name}"
                    obj.__name__ = unique
                    obj.__qualname__ = unique
                    obj.__module__ = target_module
                    setattr(obj, "__street_source_file__", filename)
                    target_globals[unique] = obj
