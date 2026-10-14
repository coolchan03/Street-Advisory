"""What the portable build itself must ship: a coherent manifest and package metadata (sealed-release docs live in source/)."""
import json
from pathlib import Path

CORE = Path(__file__).resolve().parents[1]


def test_manifest_identity_and_files_are_coherent():
    manifest = json.loads((CORE / "PACKAGE-MANIFEST.json").read_text(encoding="utf-8-sig"))
    assert manifest["version"] == "25.9"
    assert manifest["packageName"].startswith("Street-Advisory-Windows-v25.9")
    assert manifest["revision"] == manifest["certificationPackageRevision"] == "AUTO-REMEDIATED-F83-PORTABLE"
    assert "PORTABLE" in manifest["auditStatus"]
    assert manifest["files"], "manifest must enumerate its payload"


def test_release_profile_version_matches_manifest():
    profile = (CORE / "lib" / "ReleaseProfile.ps1").read_text(encoding="utf-8-sig")
    assert "StreetAdvisoryReleaseVersion = '25.9'" in profile
