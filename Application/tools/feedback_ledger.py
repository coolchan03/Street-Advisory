#!/usr/bin/env python3
"""Controller-owned Street Advisory report outcome/client-feedback ledger."""
from __future__ import annotations
import argparse, json, os, re, sys, tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

ALLOWED_SOURCE_TYPES = {'client-feedback', 'firm-outcome', 'operator-feedback'}
ALLOWED_OUTCOMES = {'positive', 'mixed', 'negative', 'unknown'}
REPORT_ID = re.compile(r'^[A-Za-z0-9._:-]{1,128}$')
MAX_TEXT = 4000


def atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temp = tempfile.mkstemp(prefix='.street-feedback-', suffix='.tmp', dir=str(path.parent))
    try:
        with os.fdopen(fd, 'w', encoding='utf-8', newline='\n') as f:
            f.write(text); f.flush(); os.fsync(f.fileno())
        os.replace(temp, path)
    finally:
        if os.path.exists(temp): os.unlink(temp)


def clean_text(value: str, name: str, required: bool = False) -> str:
    text = ' '.join((value or '').split()).strip()
    if required and not text:
        raise ValueError(f'{name} is required')
    if len(text) > MAX_TEXT:
        raise ValueError(f'{name} exceeds {MAX_TEXT} characters')
    return text


def load_existing(path: Path) -> list[dict[str, Any]]:
    if not path.exists(): return []
    if not path.is_file(): raise ValueError('ledger path is not a file')
    rows = []
    for line_no, line in enumerate(path.read_text(encoding='utf-8-sig').splitlines(), 1):
        if not line.strip(): continue
        try: row = json.loads(line)
        except Exception as exc: raise ValueError(f'existing ledger line {line_no} is invalid JSON') from exc
        if not isinstance(row, dict) or not row.get('reportId'):
            raise ValueError(f'existing ledger line {line_no} is not a valid feedback record')
        rows.append(row)
    return rows


def build_summary(rows: list[dict[str, Any]]) -> dict[str, Any]:
    outcomes = {key: 0 for key in sorted(ALLOWED_OUTCOMES)}
    ratings = []
    for row in rows:
        outcome = str(row.get('outcome') or 'unknown')
        if outcome in outcomes: outcomes[outcome] += 1
        rating = row.get('rating')
        if isinstance(rating, (int, float)): ratings.append(float(rating))
    recent = []
    for row in reversed(rows[-10:]):
        recent.append({key: row.get(key) for key in ('recordedAt','reportId','sourceType','outcome','rating','feedback','impact')})
    return {
        'schemaVersion': 1,
        'kind': 'street-advisory-feedback-summary',
        'count': len(rows),
        'outcomes': outcomes,
        'averageRating': round(sum(ratings) / len(ratings), 3) if ratings else None,
        'recent': recent,
        'truthBoundary': 'Feedback/outcomes are local evidence for review and coaching; never direct knowledge promotion or proof of an external factual claim.'
    }


def run(ns: argparse.Namespace) -> dict[str, Any]:
    ledger = Path(ns.ledger).expanduser().resolve()
    report_id = clean_text(ns.report_id, 'report ID', required=True)
    if not REPORT_ID.fullmatch(report_id): raise ValueError('report ID contains unsupported characters')
    source_type = clean_text(ns.source_type, 'source type', required=True).lower()
    if source_type not in ALLOWED_SOURCE_TYPES: raise ValueError('source type must be one of: ' + ', '.join(sorted(ALLOWED_SOURCE_TYPES)))
    outcome = clean_text(ns.outcome, 'outcome', required=True).lower()
    if outcome not in ALLOWED_OUTCOMES: raise ValueError('outcome must be one of: ' + ', '.join(sorted(ALLOWED_OUTCOMES)))
    feedback = clean_text(ns.feedback, 'feedback', required=(source_type != 'firm-outcome'))
    impact = clean_text(ns.impact, 'impact')
    rating = None
    if ns.rating not in (None, ''):
        try: rating = int(ns.rating)
        except Exception as exc: raise ValueError('rating must be an integer from 1 to 5') from exc
        if rating < 1 or rating > 5: raise ValueError('rating must be an integer from 1 to 5')
    rows = load_existing(ledger)
    row = {
        'schemaVersion': 1,
        'kind': 'street-advisory-report-feedback',
        'recordedAt': datetime.now(timezone.utc).isoformat(),
        'reportId': report_id,
        'sourceType': source_type,
        'outcome': outcome,
        'rating': rating,
        'feedback': feedback or None,
        'impact': impact or None,
        'eligibleForDirectKnowledgePromotion': False,
        'reviewRoute': 'Manager coaching/calibration only until separately reviewed and promoted through governed learning.'
    }
    rows.append(row)
    text = ''.join(json.dumps(x, ensure_ascii=False, separators=(',', ':')) + '\n' for x in rows)
    atomic_write(ledger, text)
    summary_path = ledger.parent / 'feedback-summary.json'
    atomic_write(summary_path, json.dumps(build_summary(rows), ensure_ascii=False, indent=2) + '\n')
    return {'ok': True, 'ledger': str(ledger), 'summary': str(summary_path), 'count': len(rows), 'reportId': report_id}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--ledger', required=True)
    ap.add_argument('--report-id', required=True)
    ap.add_argument('--source-type', required=True)
    ap.add_argument('--outcome', required=True)
    ap.add_argument('--rating', default='')
    ap.add_argument('--feedback', default='')
    ap.add_argument('--impact', default='')
    ns = ap.parse_args()
    try:
        print(json.dumps(run(ns), ensure_ascii=False))
        return 0
    except Exception as exc:
        print('Feedback ledger failed: ' + str(exc), file=sys.stderr)
        return 2

if __name__ == '__main__':
    raise SystemExit(main())
