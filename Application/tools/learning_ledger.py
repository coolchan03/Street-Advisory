#!/usr/bin/env python3
"""Local, scope-bound curriculum and peer-review state.

Only the trusted controller calls this module. Model/peer text is data, never code.
Question approval is permission to investigate, NOT acceptance of an answer.
Checksums detect accidental corruption; they are not signatures against a hostile
local administrator. Own USB replicas may merge the same authority; an unrelated
peer can contribute proposals, never approval credentials.
"""
from __future__ import annotations

import argparse
from contextlib import contextmanager
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys
import tempfile
import time
import unicodedata
import uuid

MAX_STATE = 32 * 1024 * 1024
MAX_NOTE = 1024 * 1024
SCHEMA = 1
ROLES = {'judge', 'manager'}
DECISIONS = {'APPROVE', 'REVISE', 'REJECT', 'DEFER'}
STATUS = {'awaiting-judge', 'awaiting-manager', 'approved', 'revision-needed', 'rejected', 'disabled', 'conflict'}

class LedgerError(ValueError):
    """Invalid data, unsafe paths, stale approvals, or incompatible identity."""

def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()

def canonical(value) -> bytes:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False).encode('utf-8')

def utc_now() -> str:
    return time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())

def safe_path(path: Path | str) -> Path:
    path = Path(os.path.abspath(os.fspath(path)))
    for part in [*reversed(path.parents), path]:
        try:
            attrs = part.lstat()
        except FileNotFoundError:
            continue
        if stat.S_ISLNK(attrs.st_mode) or getattr(attrs, 'st_file_attributes', 0) & 0x400:
            raise LedgerError(f'Reparse/symlink path refused: {part}')
    return path

def read_json(path: Path, maximum=MAX_STATE):
    path = safe_path(path)
    if not path.is_file() or path.stat().st_size > maximum:
        raise LedgerError(f'Missing, oversized, or non-regular JSON file: {path}')
    with path.open('rb') as stream:
        raw = stream.read(maximum + 1)
    if len(raw) > maximum:
        raise LedgerError('JSON byte budget exceeded')
    try:
        return json.loads(raw.decode('utf-8-sig'))
    except (UnicodeError, json.JSONDecodeError) as exc:
        raise LedgerError(f'Unreadable JSON: {path}: {exc}') from exc

def atomic_json(path: Path, value):
    """Commit a whole new snapshot; failed replacement leaves old bytes intact."""
    path = safe_path(path)
    data = canonical(value) + b'\n'
    if len(data) > MAX_STATE:
        raise LedgerError('State limit reached; archive deliberately, never discard history silently')
    path.parent.mkdir(parents=True, exist_ok=True)
    safe_path(path.parent)
    fd, temp_name = tempfile.mkstemp(prefix='.evolution-', suffix='.tmp', dir=path.parent)
    try:
        with os.fdopen(fd, 'wb') as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        safe_path(path)
        os.replace(temp_name, path)
        if os.name != 'nt':
            directory = os.open(path.parent, os.O_RDONLY)
            try: os.fsync(directory)
            finally: os.close(directory)
    finally:
        try: os.unlink(temp_name)
        except FileNotFoundError: pass

@contextmanager
def store_lock(root: Path, timeout=10):
    """OS-held lock releases on process death; no stale PID/lock stealing."""
    safe_path(root).mkdir(parents=True, exist_ok=True)
    lock_path = safe_path(root / '.evolution.lock')
    with lock_path.open('a+b') as handle:
        handle.seek(0, os.SEEK_END)
        if handle.tell() == 0:
            handle.write(b'0'); handle.flush()
        deadline = time.monotonic() + timeout
        acquired = False
        while not acquired:
            try:
                if os.name == 'nt':
                    import msvcrt
                    handle.seek(0); msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                acquired = True
            except OSError:
                if time.monotonic() >= deadline:
                    raise LedgerError('Timed out acquiring governed-learning store lock')
                time.sleep(.05)
        try: yield
        finally:
            if os.name == 'nt':
                import msvcrt
                handle.seek(0); msvcrt.locking(handle.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                import fcntl
                fcntl.flock(handle.fileno(), fcntl.LOCK_UN)

def clean_text(value, name, minimum=1, maximum=2000):
    if not isinstance(value, str):
        raise LedgerError(f'{name} must be text')
    value = unicodedata.normalize('NFC', value).strip()
    if not minimum <= len(value) <= maximum or re.search(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]', value):
        raise LedgerError(f'{name} has invalid length or control characters')
    return value

def question_key(text):
    text = unicodedata.normalize('NFKC', text).casefold()
    return re.sub(r'[^\w]+', ' ', text, flags=re.UNICODE).strip()

def payload(row):
    return {key: row[key] for key in ('question', 'purpose', 'evidenceAngles')}

def payload_hash(row):
    return sha(canonical(payload(row)))

def approved(row):
    if row['status'] != 'approved': return False
    for role in ROLES:
        decision = row.get('reviews', {}).get(role, {})
        if (decision.get('decision') != 'APPROVE' or decision.get('version') != row['version']
                or decision.get('payloadHash') != row['payloadHash']):
            return False
    return True

class LearningLedger:
    def __init__(self, root: Path | str, scope: str):
        if not isinstance(scope, str) or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.-]{0,159}', scope):
            raise LedgerError('Invalid learner/objective scope')
        self.root = safe_path(root)
        self.path = self.root / 'ledger.json'
        self.scope = scope

    def _new(self):
        return {'schemaVersion': SCHEMA, 'scope': self.scope, 'authorityId': uuid.uuid4().hex,
                'revision': 0, 'updatedAt': utc_now(), 'questions': [], 'peerNotes': [], 'schedule': {}}

    def _read(self):
        safe_path(self.path)
        if not self.path.exists(): return self._new()
        data = read_json(self.path)
        if not isinstance(data, dict) or data.get('schemaVersion') != SCHEMA or data.get('scope') != self.scope:
            raise LedgerError('Store schema or learner/objective scope mismatch')
        checksum = data.get('integrityHash')
        body = {k: v for k, v in data.items() if k != 'integrityHash'}
        if checksum != sha(canonical(body)):
            raise LedgerError('Governed-learning store integrity mismatch; original file preserved')
        if not isinstance(data.get('questions'), list) or not isinstance(data.get('peerNotes'), list):
            raise LedgerError('Invalid store collections')
        if len(data['questions']) > 10000 or len(data['peerNotes']) > 5000:
            raise LedgerError('Store item budget exceeded')
        seen = set()
        for row in data['questions']:
            if not isinstance(row, dict) or row.get('id') in seen: raise LedgerError('Duplicate/invalid question record')
            seen.add(row['id'])
            if row.get('status') not in STATUS or type(row.get('version')) is not int or row['version'] < 1:
                raise LedgerError('Invalid question status/version')
            if row.get('payloadHash') != payload_hash(row): raise LedgerError('Question payload integrity mismatch')
            if row['status'] == 'approved' and not approved(row): raise LedgerError('Question has no matching dual approval')
        for note in data['peerNotes']:
            if note.get('sha256') != sha(note.get('text', '').encode('utf-8')):
                raise LedgerError('Peer note content mismatch')
        return data

    def _save(self, data):
        data['revision'] += 1
        data['updatedAt'] = utc_now()
        data.pop('integrityHash', None)
        data['integrityHash'] = sha(canonical(data))
        atomic_json(self.path, data)

    @staticmethod
    def _id(value):
        if not isinstance(value, str) or not re.fullmatch(r'[a-f0-9]{32}', value):
            raise LedgerError('Invalid record ID')
        return value

    def _find(self, data, record_id):
        record_id = self._id(record_id)
        for row in data['questions']:
            if row['id'] == record_id: return row
        raise LedgerError('Question record not found')

    def get(self, record_id):
        record_id = self._id(record_id)
        data = self._read()
        for collection in ('questions', 'peerNotes'):
            for row in data[collection]:
                if row['id'] == record_id: return deepcopy(row)
        raise LedgerError('Record not found')

    @staticmethod
    def _question_fields(question, purpose, angles):
        question = clean_text(question, 'question', 25, 650)
        if not question.endswith('?'): question += '?'
        purpose = clean_text(purpose, 'practical purpose', 12, 1200)
        if not isinstance(angles, list) or len(angles) > 8: raise LedgerError('At most eight evidence angles are permitted')
        return question, purpose, [clean_text(a, 'evidence angle', 2, 300) for a in angles]

    def propose(self, question, purpose, evidence_angles, builtins=None, origin='learner'):
        question, purpose, angles = self._question_fields(question, purpose, evidence_angles)
        if origin not in ('learner', 'operator', 'peer-proposal'): raise LedgerError('Invalid proposal origin')
        key = question_key(question)
        if builtins is not None:
            if not isinstance(builtins, list) or len(builtins) > 20000: raise LedgerError('Invalid built-in question list')
            if key in {question_key(q) for q in builtins}: raise LedgerError('Question duplicates the immutable built-in bank')
        with store_lock(self.root):
            data = self._read()
            for row in data['questions']:
                if question_key(row['question']) == key: return deepcopy(row)
            if len(data['questions']) >= 10000: raise LedgerError('Question extension limit reached')
            row = {'id': uuid.uuid4().hex, 'version': 1, 'question': question, 'purpose': purpose,
                   'evidenceAngles': angles, 'origin': origin, 'createdAt': utc_now(),
                   'status': 'awaiting-judge', 'reviews': {}, 'history': []}
            row['payloadHash'] = payload_hash(row)
            data['questions'].append(row)
            self._save(data)
            return deepcopy(row)

    def revise(self, record_id, expected_version, question, purpose, evidence_angles):
        question, purpose, angles = self._question_fields(question, purpose, evidence_angles)
        with store_lock(self.root):
            data = self._read(); row = self._find(data, record_id)
            if row['version'] != expected_version: raise LedgerError('Stale revision request')
            if len(row['history']) >= 64: raise LedgerError('Revision history limit reached; preserve and inspect this proposal')
            if any(r['id'] != row['id'] and question_key(r['question']) == question_key(question) for r in data['questions']):
                raise LedgerError('Revision duplicates another proposal')
            row['history'].append({k: deepcopy(v) for k, v in row.items() if k != 'history'})
            row.update(question=question, purpose=purpose, evidenceAngles=angles, version=row['version']+1,
                       status='awaiting-judge', reviews={}, reviewHistory=[])
            row['payloadHash'] = payload_hash(row)
            self._save(data); return deepcopy(row)

    def review(self, record_id, expected_version, expected_hash, role, decision, reason, raw_review):
        if role not in ROLES or decision not in DECISIONS: raise LedgerError('Unknown reviewer or decision; nothing approved')
        reason = clean_text(reason, 'review rationale', 5, 4000)
        raw_review = clean_text(raw_review, 'raw review', 5, 20000)
        with store_lock(self.root):
            data = self._read(); row = self._find(data, record_id)
            if row['version'] != expected_version or row['payloadHash'] != expected_hash: raise LedgerError('Stale review: question version or hash changed')
            if row['status'] in ('disabled', 'conflict'): raise LedgerError('Disabled/conflicted proposal needs an explicit revision')
            if role == 'manager' and row['reviews'].get('judge', {}).get('decision') != 'APPROVE':
                raise LedgerError('Manager approval requires Judge approval of this exact version')
            record = {'decision': decision, 'reason': reason, 'raw': raw_review, 'rawSha256': sha(raw_review.encode('utf-8')),
                      'version': expected_version, 'payloadHash': expected_hash, 'at': utc_now()}
            previous = row['reviews'].get(role)
            if previous and previous['decision'] == decision and previous['rawSha256'] == record['rawSha256']:
                return deepcopy(row)
            # Preserve changed decisions; they must never look as though both approved a rewrite.
            if previous:
                if len(row.get('reviewHistory', []))>=64: raise LedgerError('Review history limit reached; revise explicitly before reviewing again')
                row.setdefault('reviewHistory', []).append({'role': role, **previous})
            row['reviews'][role] = record
            if role == 'judge': row['reviews'].pop('manager', None)
            if decision == 'REJECT': row['status'] = 'rejected'
            elif decision == 'REVISE': row['status'] = 'revision-needed'
            elif decision == 'DEFER': row['status'] = 'awaiting-'+role
            elif role == 'judge': row['status'] = 'awaiting-manager'
            else: row['status'] = 'approved'
            self._save(data); return deepcopy(row)

    def disable(self, record_id, reason):
        reason = clean_text(reason, 'disable reason', 5, 2000)
        with store_lock(self.root):
            data = self._read(); row = self._find(data, record_id)
            row['status'] = 'disabled'; row['disabledAt'] = utc_now(); row['disabledReason'] = reason
            self._save(data); return deepcopy(row)

    def receive_note(self, peer_id, source_name, text, digest):
        if not isinstance(peer_id, str) or not re.fullmatch(r'[a-z0-9][a-z0-9_-]{0,47}', peer_id): raise LedgerError('Invalid peer ID')
        source_name = clean_text(source_name, 'source name', 1, 255)
        if not isinstance(text, str) or not text.strip() or len(text.encode('utf-8')) > MAX_NOTE: raise LedgerError('Peer note is empty or exceeds 1 MiB')
        if not re.fullmatch(r'[0-9a-f]{64}', str(digest)) or sha(text.encode('utf-8')) != digest: raise LedgerError('Peer digest mismatch')
        record_id = sha((self.scope+'\n'+peer_id+'\n'+digest).encode('utf-8'))[:32]
        with store_lock(self.root):
            data = self._read()
            for row in data['peerNotes']:
                if row['id'] == record_id: return deepcopy(row)
            if len(data['peerNotes']) >= 5000: raise LedgerError('Peer note budget reached')
            row = {'id': record_id, 'peerId': peer_id, 'sourceName': source_name, 'text': text,
                   'sha256': digest, 'status': 'unreviewed', 'receivedAt': utc_now(), 'nextAttemptAt': 0,
                   'provenance': 'Untrusted peer research lead; local evidence and both reviews required.'}
            data['peerNotes'].append(row); self._save(data); return deepcopy(row)

    def finish_note(self, record_id, status, chain, retry_hours=6):
        if status not in ('promoted', 'deferred', 'rejected'): raise LedgerError('Invalid peer review outcome')
        if not isinstance(chain, dict): raise LedgerError('Invalid local review chain')
        if status == 'promoted':
            if (chain.get('judgeDecision') not in ('ACCEPT', 'ACCEPT_WITH_CAUTION')
                    or chain.get('managerGate') not in ('PASS', 'PASS WITH CAUTION')
                    or not re.fullmatch('[a-f0-9]{64}', str(chain.get('capsuleId', '')))
                    or type(chain.get('evidenceHosts')) is not int or chain['evidenceHosts'] < 3
                    or not chain.get('workId')):
                raise LedgerError('Peer promotion requires a local three-host evidence chain, Judge, Manager and capsule')
        with store_lock(self.root):
            data = self._read()
            for row in data['peerNotes']:
                if row['id'] == self._id(record_id):
                    if row['status'] in ('promoted', 'rejected'): return deepcopy(row)
                    row.update(status=status, localChain=chain, reviewedAt=utc_now(),
                               nextAttemptAt=time.time()+max(1,min(168,float(retry_hours)))*3600)
                    self._save(data); return deepcopy(row)
            raise LedgerError('Peer note not found')

    def claim(self, task, interval_hours=24, now=None):
        if task not in ('questions', 'question-review', 'peer-review', 'retention'): raise LedgerError('Unknown scheduled task')
        now = time.time() if now is None else float(now)
        hours = max(1, min(168, float(interval_hours)))
        with store_lock(self.root):
            data = self._read(); previous = data['schedule'].get(task, {})
            if float(previous.get('nextAt', 0)) > now: return False
            data['schedule'][task] = {'lastStartedAt': now, 'nextAt': now+hours*3600}
            self._save(data); return True

    def retry_later(self, task, hours=6, now=None):
        if task not in ('questions', 'question-review', 'peer-review', 'retention'): raise LedgerError('Unknown scheduled task')
        now = time.time() if now is None else float(now)
        with store_lock(self.root):
            data = self._read()
            data['schedule'][task] = {'lastFailedAt': now, 'nextAt': now+max(1,min(168,float(hours)))*3600}
            self._save(data)

    def snapshot(self):
        data = self._read()
        def public_question(row):
            result = {k: deepcopy(row[k]) for k in ('id','version','payloadHash','question','purpose','evidenceAngles','origin','status','createdAt')}
            result['reviews'] = {role: {k:v for k,v in review.items() if k != 'raw'} for role,review in row['reviews'].items()}
            return result
        questions = [public_question(row) for row in data['questions']]
        notes = [{k:deepcopy(v) for k,v in row.items() if k != 'text'} for row in data['peerNotes']]
        return {'scope': self.scope, 'revision': data['revision'], 'questions': questions,
                'approvedQuestions': [public_question(row) for row in data['questions'] if approved(row)],
                'peerNotes': notes, 'schedule': deepcopy(data['schedule']),
                'counts': {s:sum(r['status']==s for r in data['questions']) for s in sorted(STATUS)}}

    def merge_from(self, other_root):
        """Merge an own portable replica; unrelated authorities contribute proposals only.

        Conflicting reviews/edits are preserved for explicit revision, not silently
        treated as approval. This operation is atomic on one side, not distributed.
        """
        other = LearningLedger(other_root, self.scope)
        if other.root == self.root: raise LedgerError('Cannot merge a store with itself')
        if not other.path.exists(): raise LedgerError('Replica store is missing; no merge was performed')
        incoming = other._read()
        with store_lock(self.root):
            exists = self.path.exists(); local = self._read()
            if not exists:
                # Deliberate own-store transfer invoked by the controller, not the Pi outbox.
                local = deepcopy(incoming); local.pop('integrityHash',None)
                self._save(local); return {'added':len(local['questions']), 'conflicts':0}
            same_authority = incoming['authorityId'] == local['authorityId']
            added=conflicts=0
            indexed={r['id']:r for r in local['questions']}
            for foreign in incoming['questions']:
                current=indexed.get(foreign['id'])
                if current is None:
                    if any(question_key(r['question'])==question_key(foreign['question']) for r in local['questions']): continue
                    row=deepcopy(foreign)
                    if not same_authority:
                        row.update(origin='peer-proposal',status='awaiting-judge',reviews={},history=[])
                    local['questions'].append(row); indexed[row['id']]=row; added+=1; continue
                if canonical(current)==canonical(foreign): continue
                if not same_authority: continue
                if 'conflict' in (current['status'],foreign['status']):
                    current['status']='conflict'; conflicts+=1; continue
                if (current['version']==foreign['version'] and current['payloadHash']==foreign['payloadHash']):
                    if 'disabled' in (current['status'],foreign['status']):
                        current['status']='disabled'; continue
                    reviews=current['reviews']; incoming_reviews=foreign['reviews']
                    if all(k not in reviews or canonical(reviews[k])==canonical(v) for k,v in incoming_reviews.items()):
                        # Never infer approval from status alone. Merge exact compatible evidence.
                        reviews.update(deepcopy(incoming_reviews))
                        decisions=[v['decision'] for v in reviews.values()]
                        if 'REJECT' in decisions: current['status']='rejected'
                        elif 'REVISE' in decisions: current['status']='revision-needed'
                        elif all(reviews.get(r,{}).get('decision')=='APPROVE' for r in ROLES): current['status']='approved'
                        elif reviews.get('judge',{}).get('decision')=='APPROVE': current['status']='awaiting-manager'
                        else: current['status']='awaiting-judge'
                        continue
                if foreign['version'] > current['version'] and any(h.get('version')==current['version'] and h.get('payloadHash')==current['payloadHash'] and h.get('reviews')==current['reviews'] for h in foreign.get('history',[])):
                    replacement=deepcopy(foreign);local['questions'][local['questions'].index(current)]=replacement;indexed[replacement['id']]=replacement;continue
                if current['version'] > foreign['version'] and any(h.get('version')==foreign['version'] and h.get('payloadHash')==foreign['payloadHash'] and h.get('reviews')==foreign['reviews'] for h in current.get('history',[])): continue
                archive=safe_path(self.root/'merge-conflicts'/(foreign['id']+'-'+sha(canonical(foreign))[:16]+'.json'))
                atomic_json(archive,foreign);current['status']='conflict';conflicts+=1
            note_index={r['id']:r for r in local['peerNotes']}
            for note in incoming['peerNotes']:
                if note['id'] not in note_index:
                    copy=deepcopy(note)
                    if not same_authority: copy.update(status='unreviewed',localChain={},nextAttemptAt=0)
                    local['peerNotes'].append(copy);note_index[copy['id']]=copy
                elif same_authority:
                    current=note_index[note['id']]
                    terminal={'promoted','rejected'}
                    if note['status'] in terminal and current['status'] in terminal:
                        if note['status']!=current['status'] or note.get('localChain')!=current.get('localChain'):
                            archive=safe_path(self.root/'merge-conflicts'/('peer-'+note['id']+'-'+sha(canonical(note))[:16]+'.json'))
                            atomic_json(archive,note);conflicts+=1
                    elif note['status'] in terminal:
                        current.update(deepcopy(note))
                    elif current['status'] not in terminal and note.get('nextAttemptAt',0)>current.get('nextAttemptAt',0):
                        current.update(deepcopy(note))
            if same_authority:
                for task, timer in incoming['schedule'].items():
                    if timer.get('nextAt',0)>local['schedule'].get(task,{}).get('nextAt',0): local['schedule'][task]=deepcopy(timer)
            self._save(local);return {'added':added,'conflicts':conflicts}


def dispatch(request):
    if not isinstance(request,dict) or request.get('schemaVersion') != 1 or not re.fullmatch('[a-f0-9]{32}', str(request.get('requestId',''))):
        raise LedgerError('Invalid request envelope')
    db=LearningLedger(request['root'],request['scope']);action=request.get('action');args=request.get('arguments',{})
    if not isinstance(args,dict): raise LedgerError('Arguments must be an object')
    if isinstance(action,str) and action.startswith('work/'):
        from work_journal import WorkJournal
        journal=WorkJournal(db.root.parent,db.scope)
        operations={'work/create':journal.create,'work/get':journal.get,'work/pending':journal.pending,
                    'work/transition':journal.transition,'work/status':journal.status}
        if action not in operations: raise LedgerError('Unknown work action')
        return operations[action](**args)
    methods={'snapshot':db.snapshot,'get':db.get,'propose':db.propose,'revise':db.revise,'review':db.review,
             'disable':db.disable,'receive_note':db.receive_note,'finish_note':db.finish_note,
             'claim':db.claim,'retry_later':db.retry_later,'merge_from':db.merge_from}
    if action not in methods: raise LedgerError('Unknown governed-learning action')
    return methods[action](**args)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--request',required=True);parser.add_argument('--response',required=True)
    args=parser.parse_args();request={}
    try:
        request=read_json(Path(args.request),16*1024*1024)
        result=dispatch(request)
        atomic_json(Path(args.response),{'schemaVersion':1,'requestId':request['requestId'],'success':True,'result':result})
        return 0
    except Exception as exc:
        atomic_json(Path(args.response),{'schemaVersion':1,'requestId':request.get('requestId','') if isinstance(request,dict) else '','success':False,'error':str(exc)})
        print('Governed learning: '+str(exc),file=sys.stderr)
        return 1

if __name__=='__main__': raise SystemExit(main())
