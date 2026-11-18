#!/usr/bin/env python3
"""Street Advisory local two-tier memory: compact hot index over immutable deep capsules.

No model calls, networking, automatic promotion or source rewriting. Historical
accepted records are topic context, never independent factual evidence.
Python 3.10+ standard library; all persistent state remains on the P drive.
"""
from __future__ import annotations

import argparse
from contextlib import closing
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import sys
import uuid

FIXED_ROOT = Path(r"P:\AI Projects\Street Advisory")
SHA = re.compile(r"[0-9a-f]{64}\Z")
TERMS = re.compile(r"[a-z][a-z0-9-]{2,}")
STOP = set(("about after again against also because been before being between could firm firms "
            "from have into legal more most other should than that their there these they this "
            "through using what when where which while with would client clients pricing "
            "matter matters".split()))
MAX_CAPSULE_BYTES = 4_194_304
MAX_LIFECYCLE_BYTES = 16_777_216
MAX_CARDS = 20_000


class MemoryErrorSafe(ValueError):
    pass


def local_paths(root: Path):
    learning = root / "StreetAdvisoryData" / "learning"
    return (learning / "knowledge" / "records",
            learning / "knowledge" / "lifecycle-index.json",
            learning / "memory-v2" / "hot-index.sqlite")


def require_local_root(root: Path):
    if root.resolve() != FIXED_ROOT.resolve() or not str(root).upper().startswith("P:\\"):
        raise MemoryErrorSafe("Only the P: Street Advisory root is authorized")
    if not (root / "Application" / "lib" / "LearningLoop.ps1").is_file():
        raise MemoryErrorSafe("Portable Street installation not found")
    for p in (root, root / "StreetAdvisoryData", root / "StreetAdvisoryData" / "learning"):
        if p.is_symlink():
            raise MemoryErrorSafe("Symlink/reparse state root refused")
    return root


def read_json(path: Path, limit: int):
    if not path.is_file() or path.is_symlink() or path.stat().st_size > limit:
        raise MemoryErrorSafe("Missing, linked, or oversized source: " + str(path))
    def unique(pairs):
        out = {}
        for k, v in pairs:
            if k in out:
                raise MemoryErrorSafe("Duplicate JSON property")
            out[k] = v
        return out
    obj = json.loads(path.read_text(encoding="utf-8-sig"), object_pairs_hook=unique)
    if not isinstance(obj, dict):
        raise MemoryErrorSafe("Expected JSON object")
    return obj


def clean_text(value, limit: int) -> str:
    if not isinstance(value, str):
        return ""
    text = re.sub(r"\s+", " ", value).strip()
    return text[:limit]


def words(text: str) -> set[str]:
    return {m.group() for m in TERMS.finditer(text.lower())
            if len(m.group()) >= 4 and m.group() not in STOP}


def signature(lifecycle: Path, records: Path) -> str:
    h = hashlib.sha256()
    with lifecycle.open("rb") as f:
        for b in iter(lambda: f.read(65536), b""):
            h.update(b)
    stat = records.stat()
    return h.hexdigest() + ":" + str(stat.st_mtime_ns)


def connection(path: Path, readonly: bool = False):
    if readonly:
        return sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, timeout=8)
    return sqlite3.connect(str(path), timeout=8)


def refresh(root: Path) -> dict:
    records, lifecycle, index = local_paths(root)
    if not records.is_dir() or records.is_symlink():
        raise MemoryErrorSafe("Canonical deep archive is missing or linked")
    if not lifecycle.is_file() or lifecycle.is_symlink():
        raise MemoryErrorSafe("Lifecycle ledger required for safe retrieval")
    sig = signature(lifecycle, records)
    if index.is_file() and not index.is_symlink():
        try:
            with closing(connection(index, readonly=True)) as c:
                metadata = dict(c.execute("SELECT key,value FROM metadata").fetchall())
            if metadata.get("schema") == "2" and metadata.get("sourceSignature") == sig:
                return {"ok": True, "reused": True, "cardCount": int(metadata["cards"]),
                        "database": str(index), "fts5": metadata.get("fts5") == "1"}
        except (sqlite3.Error, ValueError, KeyError):
            pass
    life = read_json(lifecycle, MAX_LIFECYCLE_BYTES)
    if life.get("schemaVersion") != 1:
        raise MemoryErrorSafe("Unsupported lifecycle schema")
    scope = life.get("learnerScope")
    objective = life.get("objectiveId")
    if not scope or not objective:
        raise MemoryErrorSafe("Lifecycle missing learner scope/objective")
    allowed = {}
    for row in life.get("entries", []):
        if not isinstance(row, dict):
            continue
        cid = row.get("capsuleId")
        if not isinstance(cid, str) or not SHA.fullmatch(cid):
            continue
        if row.get("retrievalState") not in ("ACTIVE", "CAUTION"):
            continue
        allowed[cid] = row
    if len(allowed) > MAX_CARDS:
        raise MemoryErrorSafe("Unbounded lifecycle index")
    index.parent.mkdir(parents=True, exist_ok=True)
    if index.parent.is_symlink() or index.is_symlink():
        raise MemoryErrorSafe("Linked destination refused")
    temp = index.with_name("." + index.stem + "." + uuid.uuid4().hex + ".sqlite")
    try:
        with closing(connection(temp)) as db:
            db.execute("PRAGMA journal_mode=DELETE")
            db.execute("CREATE TABLE metadata (key TEXT PRIMARY KEY,value TEXT NOT NULL)")
            db.execute("""CREATE TABLE cards (
                capsule_id TEXT PRIMARY KEY,question TEXT NOT NULL,
                finding TEXT NOT NULL,uncertainty TEXT NOT NULL,
                classification TEXT NOT NULL,retrieval_state TEXT NOT NULL,
                objective_id TEXT NOT NULL,learner_scope TEXT NOT NULL,
                record_path TEXT NOT NULL,created_at TEXT NOT NULL)""")
            fts = True
            try:
                db.execute("CREATE VIRTUAL TABLE cards_fts USING fts5(capsule_id UNINDEXED,question,finding)")
            except sqlite3.OperationalError:
                fts = False
            count = 0
            for cid, entry in sorted(allowed.items()):
                p = records / (cid + ".json")
                if not p.is_file() or p.is_symlink():
                    continue
                item = read_json(p, MAX_CAPSULE_BYTES)
                review = item.get("review") or {}
                core = item.get("core") or {}
                if (item.get("status") != "accepted" or item.get("capsuleId") != cid or
                        item.get("objectiveId") != objective or item.get("learnerScope") != scope or
                        review.get("louisDecision") not in ("ACCEPT", "ACCEPT_WITH_CAUTION")):
                    continue
                question = clean_text(core.get("question"), 900)
                finding = clean_text(core.get("finding"), 850)
                uncertainty = clean_text(core.get("uncertainty"), 320)
                if not question or not finding:
                    continue
                classification = clean_text(entry.get("classification"), 35)
                state = entry["retrievalState"]
                record_path = "StreetAdvisoryData/learning/knowledge/records/" + cid + ".json"
                db.execute("INSERT INTO cards VALUES(?,?,?,?,?,?,?,?,?,?)",
                           (cid, question, finding, uncertainty, classification, state,
                            objective, scope, record_path, clean_text(item.get("createdAt"), 45)))
                if fts:
                    db.execute("INSERT INTO cards_fts VALUES(?,?,?)", (cid, question, finding))
                count += 1
            metadata = {"schema": "2", "sourceSignature": sig,
                        "cards": str(count), "fts5": "1" if fts else "0"}
            db.executemany("INSERT INTO metadata VALUES(?,?)", list(metadata.items()))
            db.commit()
        os.replace(str(temp), str(index))
        return {"ok": True, "reused": False, "cardCount": count, "database": str(index), "fts5": fts}
    finally:
        if temp.exists():
            temp.unlink()


def search(root: Path, query: str, objective: str, scope: str, limit: int,
           purpose: str) -> dict:
    if not 1 <= limit <= 8 or not 1 <= len(query) <= 900:
        raise MemoryErrorSafe("Invalid bounded retrieval request")
    if purpose not in ("planning", "application"):
        raise MemoryErrorSafe("Unknown retrieval purpose")
    indexed = refresh(root)
    _, _, db_path = local_paths(root)
    tokens = words(query)
    if not tokens:
        return {"ok": True, "cards": [], "nearDuplicate": False,
                "purpose": purpose, "reason": "no_discriminating_query_terms", **indexed}
    with closing(connection(db_path, readonly=True)) as db:
        db.row_factory = sqlite3.Row
        required = " AND c.classification IN ('CURRENT','FOUNDATIONAL')" if purpose == "application" else ""
        query_tokens = sorted(tokens, key=lambda t: (-len(t), t))[:12]
        matches = []
        if indexed["fts5"]:
            fts_query = " OR ".join('"' + t + '"' for t in query_tokens)
            sql = ("""SELECT c.*, bm25(cards_fts,3.0,1.0) AS rank
                    FROM cards_fts JOIN cards c ON c.capsule_id=cards_fts.capsule_id
                    WHERE cards_fts MATCH ? AND c.objective_id=? AND c.learner_scope=?""" +
                   required + " ORDER BY rank LIMIT 80")
            matches = list(db.execute(sql, (fts_query, objective, scope)))
        else:
            sql = ("SELECT c.* FROM cards c WHERE c.objective_id=? AND c.learner_scope=?" +
                   required + " ORDER BY c.created_at DESC LIMIT 1000")
            matches = list(db.execute(sql, (objective, scope)))
        ranked = []
        for row in matches:
            title_terms = words(row["question"])
            all_terms = title_terms | words(row["finding"])
            matched = len(tokens & all_terms)
            if matched == 0:
                continue
            similarity = (2 * len(tokens & title_terms) / (len(tokens) + len(title_terms))
                          if title_terms else 0.0)
            overlap = matched / max(1, len(tokens))
            score = round(0.65 * similarity + 0.35 * overlap, 4)
            if row["retrieval_state"] == "CAUTION":
                score = round(score - 0.08, 4)
            ranked.append((score, similarity, row))
        ranked.sort(key=lambda x: (x[0], x[1]), reverse=True)
        cards = []
        for score, similarity, row in ranked[:limit]:
            cards.append({
                "capsuleId": row["capsule_id"], "question": row["question"],
                "finding": row["finding"][:600], "uncertainty": row["uncertainty"][:220],
                "classification": row["classification"],
                "retrievalState": row["retrieval_state"],
                "deepRecord": row["record_path"], "similarity": round(similarity, 3),
                "score": score, "trust": "historical_reviewed_not_independent_evidence",
            })
        near = bool(cards and len(tokens) >= 4 and
                    cards[0]["similarity"] >= 0.82 and
                    cards[0]["retrievalState"] == "ACTIVE")
    return {"ok": True, "cards": cards, "nearDuplicate": near, "purpose": purpose,
            "sourceEvidence": False, "loadedFullArchive": False, **indexed}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=("refresh", "search"))
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--query", default="")
    parser.add_argument("--objective", default="")
    parser.add_argument("--scope", default="")
    parser.add_argument("--limit", type=int, default=4)
    parser.add_argument("--purpose", choices=("planning", "application"), default="planning")
    opt = parser.parse_args()
    root = require_local_root(opt.root)
    if opt.command == "refresh":
        result = refresh(root)
    else:
        if not opt.objective or not opt.scope:
            raise MemoryErrorSafe("Objective and learner scope are required")
        result = search(root, opt.query, opt.objective, opt.scope, opt.limit, opt.purpose)
    print(json.dumps(result, ensure_ascii=False, separators=(",", ":")))


if __name__ == "__main__":
    try:
        main()
    except (MemoryErrorSafe, OSError, ValueError, sqlite3.Error, json.JSONDecodeError) as exc:
        print(json.dumps({"ok": False, "error": str(exc)[:400]}))
        sys.exit(2)
