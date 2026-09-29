"""Street Advisory: repair JSON lists damaged by the Windows PowerShell 5.1
"value/Count" wrapping bug (see Application/lib/PortableSyncArrayFix.ps1).

The bug turned every JSON list  [a, b]  into  {"value": [a, b], "Count": 2},
once per path-rebase pass, so affected files hold lists wrapped several levels
deep. This tool reverses exactly that and nothing else:

  * an object is unwrapped ONLY if its keys are exactly {"value", "Count"},
    "value" is a list, and "Count" equals that list's length;
  * a file is rewritten ONLY if it contained at least one such wrapper;
  * every rewritten file is backed up first (same relative path) under
    PortableDiagnostics/json-unwrap-backup-<timestamp>/;
  * after writing, the file is re-read and must contain zero wrappers and
    parse to exactly the in-memory repaired data, or the original is restored.

Default is a read-only scan. Pass --apply to repair.
Standard library only; runs with the drive's bundled Runtime/Python.
"""
import json, os, sys, shutil, time

SCAN_DIRS = ["StreetAdvisoryData", "OpenClawState"]
SKIP_DIR_NAMES = {"node_modules", "npm", ".git", "cache", "tmp"}
MAX_BYTES = 16 * 1024 * 1024


def is_wrapper(o):
    """True for {"value": <list of length Count>, "Count": n} and for a chain of
    such objects nested inside each other's "value" (every layer carrying the
    same Count), which is what repeated rebase passes produced."""
    if not (isinstance(o, dict) and set(o.keys()) == {"value", "Count"}):
        return False
    count = o["Count"]
    if isinstance(count, bool) or not isinstance(count, int):
        return False
    inner = o["value"]
    if isinstance(inner, list):
        return count == len(inner)
    return is_wrapper(inner) and inner["Count"] == count


def unwrap(o):
    """Return (repaired, wrappers_removed)."""
    n = 0
    while is_wrapper(o):
        o = o["value"]
        n += 1
    if isinstance(o, dict):
        out = {}
        for k, v in o.items():
            out[k], c = unwrap(v)
            n += c
        return out, n
    if isinstance(o, list):
        out = []
        for v in o:
            r, c = unwrap(v)
            out.append(r)
            n += c
        return out, n
    return o, n


def count_wrappers(o):
    n = 1 if is_wrapper(o) else 0
    if isinstance(o, dict):
        n += sum(count_wrappers(v) for v in o.values())
    elif isinstance(o, list):
        n += sum(count_wrappers(v) for v in o)
    return n


def read_json(path):
    raw = open(path, "rb").read()
    bom = raw.startswith(b"\xef\xbb\xbf")
    text = raw.decode("utf-8-sig")
    crlf = "\r\n" in text
    return json.loads(text), bom, crlf


def write_json(path, obj, bom, crlf):
    text = json.dumps(obj, indent=2, ensure_ascii=True)
    if crlf:
        text = text.replace("\n", "\r\n")
    data = text.encode("utf-8")
    if bom:
        data = b"\xef\xbb\xbf" + data
    tmp = path + ".unwrap-tmp"
    with open(tmp, "wb") as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def main():
    apply = "--apply" in sys.argv
    root = os.path.dirname(os.path.abspath(__file__))
    if not os.path.isfile(os.path.join(root, "portable-runtime.json")):
        print("ERROR: run this from the Street Advisory drive root.")
        return 2
    stamp = time.strftime("%Y%m%d-%H%M%S")
    backup_root = os.path.join(root, "PortableDiagnostics", "json-unwrap-backup-" + stamp)
    report_path = os.path.join(root, "PortableDiagnostics", "json-unwrap-" + ("apply" if apply else "scan") + "-" + stamp + ".txt")
    scanned = damaged = repaired = failed = unreadable = 0
    lines = []
    for top in SCAN_DIRS:
        base = os.path.join(root, top)
        if not os.path.isdir(base):
            continue
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames[:] = [d for d in dirnames if d not in SKIP_DIR_NAMES]
            for name in filenames:
                if not name.lower().endswith(".json"):
                    continue
                if name.lower().startswith("openclaw.json"):
                    continue  # guarded by OpenClaw's own config protection; never rewrite here
                path = os.path.join(dirpath, name)
                rel = os.path.relpath(path, root)
                try:
                    if os.path.getsize(path) > MAX_BYTES:
                        continue
                    obj, bom, crlf = read_json(path)
                except Exception:
                    unreadable += 1
                    continue
                scanned += 1
                n = count_wrappers(obj)
                if n == 0:
                    continue
                damaged += 1
                if not apply:
                    lines.append("DAMAGED  wrappers=%-4d %s" % (n, rel))
                    continue
                fixed, removed = unwrap(obj)
                dest = os.path.join(backup_root, rel)
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                shutil.copy2(path, dest)
                try:
                    write_json(path, fixed, bom, crlf)
                    check, _, _ = read_json(path)
                    if count_wrappers(check) != 0 or check != fixed:
                        raise ValueError("post-write verification failed")
                    repaired += 1
                    lines.append("REPAIRED wrappers=%-4d %s" % (removed, rel))
                except Exception as e:
                    shutil.copy2(dest, path)
                    failed += 1
                    lines.append("FAILED   (original restored: %s) %s" % (e, rel))
    summary = [
        "Street Advisory wrapped-JSON " + ("REPAIR" if apply else "SCAN (read-only)"),
        "JSON files scanned: %d   damaged: %d   unreadable/skipped: %d" % (scanned, damaged, unreadable),
    ]
    if apply:
        summary.append("repaired: %d   failed (originals restored): %d" % (repaired, failed))
        summary.append("backups: " + backup_root)
    os.makedirs(os.path.dirname(report_path), exist_ok=True)
    with open(report_path, "w", encoding="utf-8") as f:
        f.write("\n".join(summary + [""] + lines) + "\n")
    print("\n".join(summary))
    print("full list: " + report_path)
    if apply:
        return 0 if failed == 0 else 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
