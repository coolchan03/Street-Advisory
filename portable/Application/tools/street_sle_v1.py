#!/usr/bin/env python3
"""SLE v1 opt-in, one-way Street -> Pi candidate-record exporter.

No network transport, automatic sharing, imports, or trust promotion. Exports
only the explicitly named immutable Street capsules. Full source documents
stay local until individually authorized by a future evidence-export adapter.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import stat
import sys
import zipfile

SHA = re.compile(r"[0-9a-f]{64}\Z")
MAX_FILE = 16 * 1024 * 1024
MAX_TOTAL = 128 * 1024 * 1024
MAX_ENTRIES = 5000


class ExchangeError(ValueError):
    pass


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def strict_json(data: bytes) -> dict:
    def unique(pairs):
        out = {}
        for key, value in pairs:
            if key in out:
                raise ExchangeError("duplicate JSON key: " + key)
            out[key] = value
        return out
    obj = json.loads(data.decode("utf-8"), object_pairs_hook=unique)
    if not isinstance(obj, dict):
        raise ExchangeError("expected JSON object")
    return obj


def safe_member(info: zipfile.ZipInfo) -> str:
    name = info.filename
    parts = PurePosixPath(name).parts
    mode = (info.external_attr >> 16) & 0o170000
    if (not name or name.startswith("/") or "\\" in name or
            any(part in (".", "..") for part in name.split("/")) or
            "//" in name or ":" in name or name.endswith("/") or
            mode == stat.S_IFLNK or info.is_dir()):
        raise ExchangeError("unsafe ZIP entry")
    if info.file_size > MAX_FILE:
        raise ExchangeError("ZIP member exceeds size limit")
    return name


def members(z: zipfile.ZipFile) -> dict:
    index = {}
    total = 0
    if len(z.infolist()) > MAX_ENTRIES:
        raise ExchangeError("too many ZIP entries")
    for info in z.infolist():
        key = safe_member(info)
        if key in index:
            raise ExchangeError("duplicate ZIP entry")
        index[key] = info
        total += info.file_size
    if total > MAX_TOTAL:
        raise ExchangeError("ZIP uncompressed size limit exceeded")
    return index


def data_at(z: zipfile.ZipFile, index: dict, path: str) -> bytes:
    if path not in index:
        raise ExchangeError("missing ZIP member: " + path)
    with z.open(index[path]) as stream:
        data = stream.read(MAX_FILE + 1)
    if len(data) > MAX_FILE:
        raise ExchangeError("oversized or forged ZIP member")
    return data


def verify(bundle: Path) -> dict:
    with zipfile.ZipFile(bundle) as z:
        idx = members(z)
        manifest = strict_json(data_at(z, idx, "manifest.json"))
        if manifest.get("format") != "street-learning-exchange" or manifest.get("schemaVersion") != 1:
            raise ExchangeError("unsupported exchange version")
        if manifest.get("direction") != "client-to-pi" or manifest.get("target") != "pi":
            raise ExchangeError("unsupported exchange direction")
        records = manifest.get("records")
        if not isinstance(records, list) or len(records) > MAX_ENTRIES:
            raise ExchangeError("invalid records index")
        expected = {"manifest.json"}
        for row in records:
            if not isinstance(row, dict):
                raise ExchangeError("invalid record")
            cid, path, digest = row.get("capsuleId"), row.get("path"), row.get("sha256")
            if not isinstance(cid, str) or not SHA.fullmatch(cid):
                raise ExchangeError("invalid capsule id")
            if path != "records/" + cid + ".json" or not isinstance(digest, str) or not SHA.fullmatch(digest):
                raise ExchangeError("invalid record path/hash")
            if path in expected or sha(data_at(z, idx, path)) != digest:
                raise ExchangeError("duplicate record or SHA256 mismatch")
            expected.add(path)
        if set(idx) != expected:
            raise ExchangeError("unexpected extra ZIP entries")
        if manifest.get("recordCount") != len(records):
            raise ExchangeError("record count mismatch")
        expected_id = sha("\n".join(
            row["capsuleId"] + ":" + row["sha256"] for row in sorted(records, key=lambda r: r["capsuleId"])
        ).encode())
        if manifest.get("bundleId") != expected_id:
            raise ExchangeError("bundle ID mismatch")
        return {"ok": True, "recordCount": len(records), "bundleId": expected_id}


def export(source: Path, destination: Path, capsule_ids: list[str]) -> dict:
    selected = set(capsule_ids)
    if not selected or len(selected) != len(capsule_ids) or any(not SHA.fullmatch(i) for i in selected):
        raise ExchangeError("specify unique, valid --capsule-id values")
    if source.resolve() == destination.resolve() or destination.exists():
        raise ExchangeError("destination must be a new path distinct from source")
    with zipfile.ZipFile(source) as src:
        idx = members(src)
        manifest = strict_json(data_at(src, idx, "manifest.json"))
        if manifest.get("bundleType") != "street-advisory-knowledge-bundle" or manifest.get("schemaVersion") != 2:
            raise ExchangeError("source is not a Street knowledge bundle v2")
        rows = manifest.get("records")
        if not isinstance(rows, list):
            raise ExchangeError("source has no record index")
        outputs = []
        for row in rows:
            if not isinstance(row, dict):
                raise ExchangeError("malformed source index")
            cid = row.get("capsuleId")
            if cid not in selected:
                continue
            path = "records/" + cid + ".json"
            if row.get("path") != path or not isinstance(row.get("sha256"), str):
                raise ExchangeError("source record path is invalid")
            raw = data_at(src, idx, path)
            if sha(raw) != row["sha256"].lower():
                raise ExchangeError("source record hash mismatch")
            record = strict_json(raw)
            if record.get("capsuleId") != cid:
                raise ExchangeError("source capsule identity mismatch")
            outputs.append((cid, raw))
        if {cid for cid, _ in outputs} != selected:
            raise ExchangeError("one or more requested capsules are missing")
        outputs.sort()
        records = [{"capsuleId": cid, "path": "records/" + cid + ".json",
                    "sha256": sha(raw), "trust": "candidate-unreviewed-by-pi"}
                   for cid, raw in outputs]
        identifier = sha("\n".join(cid + ":" + sha(raw) for cid, raw in outputs).encode())
        target_manifest = {
            "format": "street-learning-exchange", "schemaVersion": 1,
            "bundleId": identifier, "direction": "client-to-pi", "origin": "street-advisory",
            "target": "pi", "recordCount": len(records), "records": records,
            "reviewPolicy": "quarantine-imported-candidates",
            "privacyPolicy": "explicit-opt-in", "evidenceIncluded": False,
            "warning": "Original source documents are NOT included. Never promote without checking evidence."
        }
        destination.parent.mkdir(parents=True, exist_ok=True)
        temporary = destination.with_name(destination.name + ".partial")
        if temporary.exists():
            raise ExchangeError("partial export exists; investigate before retry")
        try:
            with zipfile.ZipFile(temporary, "x", compression=zipfile.ZIP_DEFLATED) as out:
                out.writestr("manifest.json", json.dumps(target_manifest, indent=2, sort_keys=True) + "\n")
                for cid, raw in outputs:
                    out.writestr("records/" + cid + ".json", raw)
            verify(temporary)
            temporary.rename(destination)
        finally:
            if temporary.exists():
                temporary.unlink()
        return {"ok": True, "recordCount": len(records), "bundleId": identifier, "path": str(destination)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest="command", required=True)
    maker = subs.add_parser("export")
    maker.add_argument("--source-bundle", required=True, type=Path)
    maker.add_argument("--destination", required=True, type=Path)
    maker.add_argument("--capsule-id", action="append", required=True)
    maker.add_argument("--confirm-approved-for-transfer", action="store_true", required=True)
    checker = subs.add_parser("verify")
    checker.add_argument("--bundle", required=True, type=Path)
    args = parser.parse_args()
    try:
        result = export(args.source_bundle, args.destination, args.capsule_id) if args.command == "export" else verify(args.bundle)
        print(json.dumps(result, sort_keys=True))
        return 0
    except (ExchangeError, OSError, zipfile.BadZipFile, UnicodeError, ValueError) as exc:
        print(json.dumps({"ok": False, "error": str(exc)}), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
