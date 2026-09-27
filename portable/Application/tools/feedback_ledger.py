#!/usr/bin/env python3
"""Controller-owned Street Advisory report outcome/client-feedback ledger."""
from __future__ import annotations
import argparse, json, os, re, sys, tempfile, time
from contextlib import contextmanager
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
        last_exc: Exception | None = None
        for attempt in range(6):
            try:
                os.replace(temp, path)
                last_exc = None
                break
            except PermissionError as exc:
                last_exc = exc
                time.sleep(0.05 * (attempt + 1))
            except OSError as exc:
                if getattr(exc, 'winerror', None) == 5:
                    last_exc = exc
                    time.sleep(0.05 * (attempt + 1))
                else:
                    raise
        if last_exc is not None:
            raise last_exc
    finally:
        try:
            if os.path.exists(temp): os.unlink(temp)
        except OSError:
            pass


@contextmanager
def feedback_store_lock(root: Path, timeout: float = 60.0):
    """Serialize the complete read-modify-write transaction across processes.

    The lock is held by the operating system and is automatically released if the
    writer dies.  This prevents two successful feedback writers from replacing
    each other's ledger snapshots.
    """
    root.mkdir(parents=True, exist_ok=True)
    lock_path = root / '.feedback-ledger.lock'
    with lock_path.open('a+b') as handle:
        handle.seek(0, os.SEEK_END)
        if handle.tell() == 0:
            handle.write(b'0'); handle.flush()
        deadline = time.monotonic() + timeout
        while True:
            try:
                if os.name == 'nt':
                    import msvcrt
                    handle.seek(0)
                    msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() >= deadline:
                    raise TimeoutError('Timed out acquiring feedback ledger store lock')
                time.sleep(0.05)
        try:
            yield
        finally:
            if os.name == 'nt':
                import msvcrt
                handle.seek(0)
                msvcrt.locking(handle.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                import fcntl
                fcntl.flock(handle.fileno(), fcntl.LOCK_UN)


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
    # Atomic replacement alone prevents torn files but does not prevent lost
    # updates. Hold one OS-backed lock across read + append + ledger write +
    # summary write so every successful writer observes the previous commit.
    with feedback_store_lock(ledger.parent):
        rows = load_existing(ledger)
        rows.append(row)
        text = ''.join(json.dumps(x, ensure_ascii=False, separators=(',', ':')) + '\n' for x in rows)
        atomic_write(ledger, text)
        summary_path = ledger.parent / 'feedback-summary.json'
        atomic_write(summary_path, json.dumps(build_summary(rows), ensure_ascii=False, indent=2) + '\n')
        # Verify the durable view while the lock is still held. If this fails the
        # writer reports failure instead of claiming success for a lost record.
        committed = load_existing(ledger)
        if len(committed) != len(rows) or str(committed[-1].get('reportId')) != report_id:
            raise RuntimeError('feedback ledger read-back verification failed')
        summary = json.loads(summary_path.read_text(encoding='utf-8-sig'))
        if int(summary.get('count', -1)) != len(rows):
            raise RuntimeError('feedback summary read-back verification failed')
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
