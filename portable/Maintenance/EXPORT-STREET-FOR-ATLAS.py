"""Export what Street Advisory learned, for Atlas to import.

Read-only on the drive: it copies files into one new zip and changes nothing else. Atlas opens the zip on a subject's
Teach AI screen ("Bring in Street Advisory"). Only these are copied:
  - accepted knowledge capsules, the lifecycle index, report feedback and the governed question ledger
    (from every learner scope under StreetAdvisoryData)
  - the reference school data, the methodology and the role guides (from Application)
Never copied: models, runtimes, OpenClaw state, settings, logs, API keys or anything whose name suggests a secret.

Usage: EXPORT-STREET-FOR-ATLAS.py [street_root] [output_folder]
"""
import hashlib
import json
import os
import re
import sys
import zipfile
from datetime import datetime, timezone
from pathlib import Path

WANTED = re.compile(
    r"(knowledge/records/[0-9a-f]{64}\.json|knowledge/lifecycle-index\.json|feedback/outcomes\.jsonl|"
    r"evolution/ledger\.json|data/street-school\.json|data/methodology\.default\.json|agent-guides/[^/]+\.md)$",
    re.IGNORECASE)
SECRET = re.compile(r"(secret|token|credential|api[-_]?key|password|\.env$|openclaw)", re.IGNORECASE)
MAX_FILE = 8 * 1024 * 1024
MAX_FILES = 20000


def wanted(rel: str) -> bool:
    return bool(WANTED.search(rel)) and not SECRET.search(rel)


def collect(root: Path):
    out = []
    for base in ("StreetAdvisoryData", "Application"):
        top = root / base
        if not top.is_dir():
            continue
        for dirpath, dirnames, filenames in os.walk(top, followlinks=False):
            # Skip linked folders and anything that looks private.
            dirnames[:] = [d for d in dirnames if not (Path(dirpath) / d).is_symlink() and not SECRET.search(d)]
            for name in filenames:
                path = Path(dirpath) / name
                rel = path.relative_to(root).as_posix()
                if path.is_symlink() or not wanted(rel):
                    continue
                if path.stat().st_size > MAX_FILE:
                    print("  skipped (too large): " + rel)
                    continue
                out.append((path, rel))
                if len(out) > MAX_FILES:
                    raise SystemExit("Too many files to export; nothing was written.")
    return sorted(out, key=lambda x: x[1])


def main() -> int:
    root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
    out_dir = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else root / "Exports"
    if not (root / "Application").is_dir() and not (root / "StreetAdvisoryData").is_dir():
        print("[ERROR] No Application or StreetAdvisoryData folder under " + str(root))
        return 2
    files = collect(root)
    if not files:
        print("[ERROR] Nothing to export was found under " + str(root))
        return 2
    out_dir.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
    target = out_dir / ("Street-for-Atlas-" + stamp + ".zip")
    partial = target.with_suffix(".zip.partial")
    counts = {"capsules": 0, "lifecycleIndexes": 0, "feedbackFiles": 0, "questionLedgers": 0, "schoolAndMethod": 0, "guides": 0}
    manifest_files = []
    try:
        with zipfile.ZipFile(partial, "w", compression=zipfile.ZIP_DEFLATED) as z:
            for path, rel in files:
                data = path.read_bytes()
                z.writestr(rel, data)
                manifest_files.append({"path": rel, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()})
                if "/records/" in rel:
                    counts["capsules"] += 1
                elif rel.endswith("lifecycle-index.json"):
                    counts["lifecycleIndexes"] += 1
                elif rel.endswith("outcomes.jsonl"):
                    counts["feedbackFiles"] += 1
                elif rel.endswith("ledger.json"):
                    counts["questionLedgers"] += 1
                elif "/agent-guides/" in rel:
                    counts["guides"] += 1
                else:
                    counts["schoolAndMethod"] += 1
            manifest = {
                "format": "street-advisory-export-for-atlas", "schemaVersion": 1,
                "exportedAt": datetime.now(timezone.utc).isoformat(), "counts": counts, "files": manifest_files,
                "note": "Read by Atlas's Street Advisory import. Atlas brings findings in as unverified, for review on that device.",
            }
            z.writestr("street-export.json", json.dumps(manifest, indent=1))
        os.replace(partial, target)
    finally:
        if partial.exists():
            partial.unlink()
    print("Exported " + str(len(files)) + " files: " + ", ".join(k + " " + str(v) for k, v in counts.items()))
    print("Zip: " + str(target))
    return 0


if __name__ == "__main__":
    sys.exit(main())
