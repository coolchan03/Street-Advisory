"""Keep packaged regression runs from mutating the release tree with test caches."""

import os
import shutil
import sys
from pathlib import Path

# Test modules import after conftest, so disabling bytecode here prevents their
# imports from creating .pyc files inside a portable release extraction.
sys.dont_write_bytecode = True
os.environ["PYTHONDONTWRITEBYTECODE"] = "1"
CORE_ROOT = Path(__file__).resolve().parents[1]
PACKAGE_ROOT = CORE_ROOT.parents[1]


def _remove_test_caches():
    # The packaged suite may be invoked from either the core folder or the
    # release root, so remove test-run artifacts across the entire release.
    for cache_dir in list(PACKAGE_ROOT.rglob("__pycache__")):
        shutil.rmtree(cache_dir, ignore_errors=True)
    for cache_dir in list(PACKAGE_ROOT.rglob(".pytest_cache")):
        shutil.rmtree(cache_dir, ignore_errors=True)
    for pyc in list(PACKAGE_ROOT.rglob("*.pyc")):
        try:
            pyc.unlink()
        except OSError:
            pass


def pytest_sessionstart(session):
    """Start package-integrity tests from a cache-free release tree."""
    _remove_test_caches()


def pytest_sessionfinish(session, exitstatus):
    """Leave the portable release tree as clean as it was before testing."""
    _remove_test_caches()
