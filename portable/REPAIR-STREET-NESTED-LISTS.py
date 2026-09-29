"""Street Advisory: finish the value/Count repair by flattening nested lists.

The earlier REPAIR-STREET-WRAPPED-JSON tool replaced every
{"value": [...], "Count": n} wrapper with its inner list. When that wrapper
sat INSIDE another list (for example the learning state's webReports held
[ {"value": [79 old reports], "Count": 79}, newReport, newReport ]), the
result was a list nested inside a list. PowerShell then read the inner list
as one "report" and joined all of its file paths into a single string,
which crashed the Manager review with "The given path's format is not
supported."

This tool fixes exactly those spots and nothing else:
  * it reads the ORIGINAL files kept in PortableDiagnostics/json-unwrap-backup-*
    to find every wrapper that was an element of a list;
  * at the same position in the live file, if there is now a nested list,
    its items are spliced into the parent list (the intended shape);
  * files that carry integrity hashes (contentHash / integrityHash) are never
    rewritten, only reported, so knowledge capsules keep validating;
  * every rewritten file is backed up first under
    PortableDiagnostics/nested-list-backup-<timestamp>/ and re-read after
    writing; on any mismatch the original is restored.

Default is a read-only scan. Pass --apply to repair.
Standard library only; runs with the drive's bundled Runtime/Python.
"""
import json, os, sys, shutil, time, glob

MAX_BYTES = 16 * 1024 * 1024


def is_wrapper(o):
    if not (isinstance(o, dict) and set(o.keys()) == {"value", "Count"}):
        return False
    count = o["Count"]
    if isinstance(count, bool) or not isinstance(count, int):
        return False
    inner = o["value"]
    if isinstance(inner, list):
        return count == len(inner)
    return is_wrapper(inner) and inner["Count"] == count


def unwrap_chain(o):
    while is_wrapper(o):
        o = o["value"]
    return o


def list_element_wrapper_paths(o, path=()):
    """Paths (tuples of keys/indices) of wrappers that are direct list elements,
    expressed in the coordinates of the UNWRAPPED document."""
    found = []
    o = unwrap_chain(o)
    if isinstance(o, dict):
        for k, v in o.items():
            found += list_element_wrapper_paths(v, path + (k,))
    elif isinstance(o, list):
        for i, v in enumerate(o):
            if is_wrapper(v):
                found.append(path + (i,))
            found += list_element_wrapper_paths(v, path + (i,))
    return found


def has_integrity_hash(o):
    if isinstance(o, dict):
        if "contentHash" in o or "integrityHash" in o:
            return True
        return any(has_integrity_hash(v) for v in o.values())
    if isinstance(o, list):
        return any(has_integrity_hash(v) for v in o)
    return False


def get_node(doc, path):
    node = doc
    for step in path:
        if isinstance(step, int):
            if not isinstance(node, list) or step >= len(node):
                return None, False
        else:
            if not isinstance(node, dict) or step not in node:
                return None, False
        node = node[step]
    return node, True


def splice(doc, paths):
    """Splice nested lists found at the given element paths into their parents.
    Deepest paths first, and within one parent highest index first, so earlier
    splices never shift positions that are still to be processed."""
    done = 0
    for path in sorted(set(paths), key=lambda p: (len(p), p[-1]), reverse=True):
        parent, ok = get_node(doc, path[:-1])
        if not ok or not isinstance(parent, list):
            continue
        idx = path[-1]
        if idx >= len(parent) or not isinstance(parent[idx], list):
            continue
        parent[idx:idx + 1] = parent[idx]
        done += 1
    return done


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
    tmp = path + ".nested-tmp"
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
    diag = os.path.join(root, "PortableDiagnostics")
    backup_root = os.path.join(diag, "nested-list-backup-" + stamp)
    report_path = os.path.join(diag, "nested-list-" + ("apply" if apply else "scan") + "-" + stamp + ".txt")
    sources = sorted(glob.glob(os.path.join(diag, "json-unwrap-backup-*")))
    if not sources:
        print("No json-unwrap-backup folders found -- nothing to do.")
        return 0
    targets = {}
    for src in sources:
        for dirpath, _, filenames in os.walk(src):
            for name in filenames:
                if not name.lower().endswith(".json"):
                    continue
                original = os.path.join(dirpath, name)
                rel = os.path.relpath(original, src)
                try:
                    if os.path.getsize(original) > MAX_BYTES:
                        continue
                    obj, _, _ = read_json(original)
                except Exception:
                    continue
                paths = list_element_wrapper_paths(obj)
                if paths:
                    targets.setdefault(rel, set()).update(paths)
    fixed = skipped_hash = failed = nothing = 0
    lines = []
    for rel, paths in sorted(targets.items()):
        live = os.path.join(root, rel)
        if not os.path.isfile(live):
            continue
        try:
            doc, bom, crlf = read_json(live)
        except Exception as e:
            lines.append("UNREADABLE %s (%s)" % (rel, e))
            continue
        probe = json.loads(json.dumps(doc))
        n = splice(probe, paths)
        if n == 0:
            nothing += 1
            continue
        if has_integrity_hash(doc):
            skipped_hash += 1
            lines.append("HASHED-SKIP nested=%-3d %s" % (n, rel))
            continue
        if not apply:
            lines.append("NESTED      nested=%-3d %s" % (n, rel))
            continue
        dest = os.path.join(backup_root, rel)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.copy2(live, dest)
        try:
            write_json(live, probe, bom, crlf)
            check, _, _ = read_json(live)
            if check != probe:
                raise ValueError("post-write verification failed")
            fixed += 1
            lines.append("FIXED       nested=%-3d %s" % (n, rel))
        except Exception as e:
            shutil.copy2(dest, live)
            failed += 1
            lines.append("FAILED      (original restored: %s) %s" % (e, rel))
    summary = [
        "Street Advisory nested-list " + ("REPAIR" if apply else "SCAN (read-only)"),
        "files with list-element wrappers in the originals: %d   already fine: %d" % (len(targets), nothing),
        "hash-protected files left unchanged: %d" % skipped_hash,
    ]
    if apply:
        summary.append("fixed: %d   failed (originals restored): %d" % (fixed, failed))
        summary.append("backups: " + backup_root)
    else:
        summary.append("files to fix: %d" % sum(1 for l in lines if l.startswith("NESTED")))
    os.makedirs(diag, exist_ok=True)
    with open(report_path, "w", encoding="utf-8") as f:
        f.write("\n".join(summary + [""] + lines) + "\n")
    print("\n".join(summary))
    for l in lines[:40]:
        print("  " + l)
    print("full list: " + report_path)
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
