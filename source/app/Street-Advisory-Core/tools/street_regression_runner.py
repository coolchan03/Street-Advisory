#!/usr/bin/env python3
"""Dependency-free runner for Street Advisory module-style Python regressions."""
from __future__ import annotations

import argparse
import importlib.util
import inspect
import sys
import traceback
import unittest
from pathlib import Path


def load_target(path: Path, source_selector: str = ""):
    path = path.resolve(strict=True)
    if path.suffix.lower() != ".py" or not path.name.startswith("test_"):
        raise ValueError("Module-test runner accepts only packaged test_*.py files.")
    tests_dir = str(path.parent)
    if tests_dir not in sys.path:
        sys.path.insert(0, tests_dir)
    name = "_street_regression_" + path.stem.replace("-", "_")
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Could not construct import spec for {path}")
    module = importlib.util.module_from_spec(spec)
    module.__street_source_selector__ = source_selector
    sys.modules[name] = module
    try:
        spec.loader.exec_module(module)
    except BaseException:
        sys.modules.pop(name, None)
        raise
    return module


def _selector_prefix(selector: str) -> str:
    return selector.replace("-", "_").replace(".", "_")


def iter_unittest_cases(module, selector: str = ""):
    prefix = _selector_prefix(selector)
    for attr_name, obj in inspect.getmembers(module, inspect.isclass):
        try:
            is_case = issubclass(obj, unittest.TestCase)
        except TypeError:
            is_case = False
        if not is_case:
            continue
        source = getattr(obj, "__street_source_file__", "")
        if selector and source != selector and not attr_name.startswith(f"Test__{prefix}__"):
            continue
        yield obj


def iter_top_level_tests(module, selector: str = ""):
    prefix = _selector_prefix(selector)
    for attr_name, func in inspect.getmembers(module, inspect.isfunction):
        if not attr_name.startswith("test_"):
            continue
        source = getattr(func, "__street_source_file__", "")
        if selector:
            if source != selector and not attr_name.startswith(f"test__{prefix}__"):
                continue
        elif getattr(func, "__module__", None) != module.__name__:
            continue
        signature = inspect.signature(func)
        required = [
            parameter
            for parameter in signature.parameters.values()
            if parameter.default is inspect.Parameter.empty
            and parameter.kind
            in (inspect.Parameter.POSITIONAL_ONLY, inspect.Parameter.POSITIONAL_OR_KEYWORD, inspect.Parameter.KEYWORD_ONLY)
        ]
        if required:
            raise RuntimeError(
                f"Top-level regression {attr_name} requires unsupported fixture parameters: "
                + ", ".join(parameter.name for parameter in required)
            )
        yield attr_name, func


def run_file(path: Path, selector: str = "") -> tuple[int, int, int]:
    module = load_target(path, selector)
    passed = 0
    failed = 0
    skipped = 0

    suite = unittest.TestSuite()
    loader = unittest.defaultTestLoader
    for case in iter_unittest_cases(module, selector):
        suite.addTests(loader.loadTestsFromTestCase(case))
    if suite.countTestCases():
        result = unittest.TestResult()
        suite.run(result)
        skipped += len(result.skipped)
        failed += len(result.failures) + len(result.errors) + len(result.unexpectedSuccesses)
        passed += result.testsRun - len(result.skipped) - len(result.failures) - len(result.errors) - len(result.unexpectedSuccesses)
        for test, detail in list(result.failures) + list(result.errors):
            print(f"[FAIL] {test}", file=sys.stderr)
            print(detail, file=sys.stderr)
        for test in result.unexpectedSuccesses:
            print(f"[FAIL] unexpected success: {test}", file=sys.stderr)
        for test, reason in result.skipped:
            print(f"[SKIP] {test}: {reason}")

    for name, func in iter_top_level_tests(module, selector):
        try:
            func()
            passed += 1
            print(f"[PASS] {name}")
        except unittest.SkipTest as exc:
            skipped += 1
            print(f"[SKIP] {name}: {exc}")
        except BaseException:
            failed += 1
            print(f"[FAIL] {name}", file=sys.stderr)
            traceback.print_exc(file=sys.stderr)

    if passed + failed < 1:
        suffix = f" for selector {selector}" if selector else ""
        raise RuntimeError("Module regression executed zero non-skipped tests" + suffix + ".")
    return passed, failed, skipped


def main(argv=None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--test-file", required=True, type=Path)
    parser.add_argument("--source-selector", default="")
    args = parser.parse_args(argv)
    try:
        passed, failed, skipped = run_file(args.test_file, args.source_selector)
    except BaseException:
        traceback.print_exc(file=sys.stderr)
        print("FINAL SUMMARY: PASS=0 FAIL=1")
        return 1
    print(f"SKIPPED: {skipped}")
    print(f"FINAL SUMMARY: PASS={passed} FAIL={failed}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
