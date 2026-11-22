"""Bounded portable JSON integrity scan. No network or writes; Python stdlib only."""
import json
import os
import sys
from pathlib import Path

def wrapper_count(value):
    if isinstance(value, dict):
        inner = value.get("value")
        count = value.get("Count")
        direct = (len(value) == 2 and isinstance(count, int)
                  and not isinstance(count, bool)
                  and isinstance(inner, list) and count == len(inner))
        return int(direct) + sum(wrapper_count(x) for x in value.values())
    if isinstance(value, list):
        return sum(wrapper_count(x) for x in value)
    return 0

def scan(root):
    scanned = wrappers = nested = unreadable = 0
    examples = []
    exclusions = {"node_modules", "npm", "cache", "tmp"}
    bases = ("config", "learning", "runtime", "openclaw-plugins")
    for base in bases:
        start = root / "StreetAdvisoryData" / base
        if not start.is_dir():
            continue
        queue = [start]
        while queue:
            folder = queue.pop()
            with os.scandir(folder) as entries:
                for child in entries:
                    rel = os.path.relpath(child.path, root)
                    if child.is_symlink():
                        unreadable += 1
                        if len(examples) < 10:
                            examples.append(f"{rel} symlink refused")
                        continue
                    if child.is_dir(follow_symlinks=False):
                        if child.name.lower() not in exclusions:
                            queue.append(Path(child.path))
                        continue
                    if (not child.is_file(follow_symlinks=False)
                            or not child.name.lower().endswith(".json")
                            or child.name.lower() in ("openclaw.json", "openclaw.active.json")
                            or child.stat(follow_symlinks=False).st_size > 16 * 1024 * 1024):
                        continue
                    try:
                        with open(child.path, "rb") as stream:
                            doc = json.load(stream)
                        scanned += 1
                        amount = wrapper_count(doc)
                        wrappers += amount
                        if amount and len(examples) < 10:
                            examples.append(f"{rel} wrappers={amount}")
                    except (OSError, ValueError, RecursionError) as exc:
                        unreadable += 1
                        if len(examples) < 10:
                            examples.append(f"{rel} unreadable={str(exc)[:180]}")
    state_path = root / "StreetAdvisoryData" / "learning" / "state.json"
    if state_path.is_file():
        try:
            with open(state_path, "rb") as stream:
                state = json.load(stream)
            for label in ("documents", "webReports"):
                items = state.get(label, []) if isinstance(state, dict) else []
                if isinstance(items, list):
                    for item in items:
                        if isinstance(item, list):
                            nested += 1
                            if len(examples) < 10:
                                examples.append(f"learning/state.json {label} contains nested list")
        except (OSError, ValueError, RecursionError) as exc:
            unreadable += 1
            if len(examples) < 10:
                examples.append(f"learning/state.json unreadable={str(exc)[:180]}")
    failures = wrappers + nested + unreadable
    status = "FAIL" if failures else "PASS"
    print(f"JSON_HEALTH_{status} scanned={scanned} wrappers={wrappers} nested={nested} unreadable={unreadable}", flush=True)
    for item in examples:
        print("  " + item, flush=True)
    return int(bool(failures))

if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: street_json_health.py <P-drive root>")
    root = Path(sys.argv[1]).resolve()
    if root.drive.upper() != "P:" or not root.is_dir():
        sys.exit("JSON_HEALTH_REFUSED_NON_P_ROOT")
    sys.exit(scan(root))
