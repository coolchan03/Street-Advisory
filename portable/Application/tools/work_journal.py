"""Resumable web work, with relative artifact paths and explicit stage gates.

The compatibility learning state remains the commit index. A ready-to-commit job
may be replayed after a crash; the controller checks workId before incrementing
counts. No stage may fabricate a reviewer decision or replace preserved evidence.
"""
from __future__ import annotations
from copy import deepcopy
import os
from pathlib import Path, PurePosixPath
import re
import uuid
from learning_ledger import LedgerError, atomic_json, canonical, clean_text, read_json, safe_path, sha, store_lock, utc_now

JournalError=LedgerError
TERMINAL={'committed','provisional','source-limited','rejected','cancelled'}
NEXT={
    'reserved':{'learner-complete','source-limited','rejected','cancelled'},
    'learner-complete':{'judge-complete','revision-needed','rejected'},
    'revision-needed':{'learner-complete','rejected'},
    'judge-complete':{'manager-complete','ready-to-commit','provisional','rejected'},
    'manager-complete':{'ready-to-commit','provisional','rejected'},
    'ready-to-commit':{'committed'},
}

class WorkJournal:
    def __init__(self, learning_root, scope):
        self.learning=safe_path(learning_root)
        self.root=self.learning/'work-journal'
        if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.-]{0,159}',str(scope)):raise JournalError('Invalid scope')
        self.scope=scope

    def _id(self, record_id):
        if not re.fullmatch('[a-f0-9]{32}',str(record_id)):raise JournalError('Invalid work ID')
        return record_id

    def _paths(self, record_id):
        record_id=self._id(record_id)
        return self.root/'pending'/(record_id+'.json'),self.root/'completed'/(record_id+'.json')

    def _artifact(self, relative):
        if not isinstance(relative,str) or '\\' in relative or ':' in relative or not relative:
            raise JournalError('Invalid relative artifact path')
        pieces=PurePosixPath(relative)
        if pieces.is_absolute() or any(p in ('..','.') for p in pieces.parts):raise JournalError('Artifact traversal refused')
        target=safe_path(self.learning.joinpath(*pieces.parts))
        if not target.is_file() or target.stat().st_size>16*1024*1024:raise JournalError('Missing or oversized work artifact: '+relative)
        return target

    def _load(self,record_id,verify=True):
        pending,completed=self._paths(record_id)
        candidates=[]
        for path in (pending,completed):
            if not path.exists(): continue
            item=read_json(path,2*1024*1024)
            body={k:v for k,v in item.items() if k!='integrityHash'}
            if item.get('schemaVersion')!=1 or item.get('scope')!=self.scope or item.get('id')!=record_id or item.get('integrityHash')!=sha(canonical(body)):
                raise JournalError('Work identity/checksum mismatch')
            if item.get('status') not in set(NEXT)|TERMINAL:raise JournalError('Unknown work stage')
            candidates.append(item)
        if not candidates:raise JournalError('Work record is missing')
        candidates.sort(key=lambda r:r['revision'])
        row=candidates[-1]
        if len(candidates)>1:
            older=candidates[0]
            # No-deletion sync can restore an old pending file beside its completed
            # descendant. It must not resurrect work; a divergent history fails closed.
            if older['question']!=row['question'] or older['origin']!=row['origin'] or row['history'][:len(older['history'])]!=older['history']:
                raise JournalError('Divergent work history after sync')
            if older['revision']==row['revision'] and canonical(older)!=canonical(row):raise JournalError('Conflicting work revision')
        if verify:
            for rel,digest in row.get('artifactHashes',{}).items():
                if sha(self._artifact(rel).read_bytes())!=digest:raise JournalError('Preserved work artifact changed: '+rel)
        return row

    def _save(self,row):
        row.pop('integrityHash',None);row['integrityHash']=sha(canonical(row))
        pending,completed=self._paths(row['id'])
        atomic_json(pending,row)
        if row['status'] in TERMINAL:
            safe_path(completed.parent).mkdir(parents=True,exist_ok=True)
            safe_path(completed)
            os.replace(pending,completed)

    def create(self,question,origin,peer_note_id=''):
        question=clean_text(question,'work question',20,650)
        if not isinstance(origin,dict) or len(canonical(origin))>4096:raise JournalError('Invalid question origin')
        if peer_note_id:self._id(peer_note_id)
        with store_lock(self.root):
            # At most one outstanding item per question. Resuming never queues duplicates.
            for row in self.pending():
                if row['question']==question and row['peerNoteId']==peer_note_id:return row
            record_id=uuid.uuid4().hex
            row={'schemaVersion':1,'id':record_id,'scope':self.scope,'revision':1,'question':question,
                 'origin':deepcopy(origin),'peerNoteId':peer_note_id,'status':'reserved','createdAt':utc_now(),
                 'updatedAt':utc_now(),'pointerRelativePath':'web-child-results/web-child-'+record_id+'.json',
                 'cycleRelativePath':'web/Web-'+record_id,'artifactHashes':{},'details':{},'history':[],
                 'learnerRevisionCount':0}
            self._save(row);return deepcopy(row)

    def get(self,record_id):return deepcopy(self._load(record_id))

    def pending(self):
        root=safe_path(self.root/'pending')
        if not root.exists():return []
        files=sorted(root.glob('*.json'))
        if len(files)>1000:raise JournalError('Pending work limit reached; inspect before continuing')
        rows=[]
        for file in files:
            row=self._load(file.stem)
            if row['status'] not in TERMINAL:rows.append(row)
        # Earlier work first. Finishing saved output always precedes new discovery.
        order={'ready-to-commit':0,'manager-complete':1,'judge-complete':2,'learner-complete':3,'revision-needed':4,'reserved':5}
        return sorted(rows,key=lambda r:(order.get(r['status'],6),r['createdAt'],r['id']))

    def transition(self,record_id,expected_revision,status,details=None,files=None):
        details={} if details is None else details;files=[] if files is None else files
        if not isinstance(details,dict) or len(canonical(details))>256*1024:raise JournalError('Invalid stage metadata')
        if not isinstance(files,list) or len(files)>32:raise JournalError('Invalid artifact list')
        with store_lock(self.root):
            row=self._load(record_id)
            if type(expected_revision) is not int or row['revision']!=expected_revision:raise JournalError('Stale work-stage update')
            if status not in NEXT.get(row['status'],set()):raise JournalError('Invalid work transition '+row['status']+' -> '+str(status))
            if status=='judge-complete' and details.get('judgeDecision') not in ('ACCEPT','ACCEPT_WITH_CAUTION'):
                raise JournalError('Judge completion needs an explicit acceptance decision')
            if status=='manager-complete' and details.get('managerGate') not in ('PASS','PASS WITH CAUTION'):
                raise JournalError('Manager completion needs an explicit approval gate')
            if status=='provisional':
                # Single-source learning is a terminal reviewed note, never a
                # published/accepted capsule. The immutable journal hashes it.
                if row['details'].get('judgeDecision') not in ('ACCEPT','ACCEPT_WITH_CAUTION'):
                    raise JournalError('Provisional learning requires an explicit Louis acceptance')
                if row['peerNoteId'] and row['details'].get('managerGate') not in ('PASS','PASS WITH CAUTION'):
                    raise JournalError('Peer-derived provisional notes require Caine approval')
                relative='provisional-web/'+row['id']+'.json'
                if files!=[relative] or details.get('provisionalRecord')!=relative:
                    raise JournalError('Provisional note must have an explicitly preserved independent artifact')
                note=read_json(self._artifact(relative),512*1024)
                if (note.get('workId')!=row['id'] or note.get('reviewStatus')!='NEEDS_FURTHER_REVIEW'
                        or note.get('sourceCount')!=1 or note.get('assurance')!='PROVISIONAL_SINGLE_SOURCE'):
                    raise JournalError('Unreviewed or multi-source provisional note does not match the journal')
            if status=='ready-to-commit':
                if row['peerNoteId'] and row['details'].get('managerGate') not in ('PASS','PASS WITH CAUTION'):
                    raise JournalError('Peer-derived work cannot bypass Manager review')
                if not re.fullmatch('[a-f0-9]{64}',str(details.get('capsuleId',''))):raise JournalError('A preserved accepted capsule is required')
            if status=='revision-needed' and row['learnerRevisionCount']>=1:raise JournalError('Bounded learner revision already used')
            if row['status']=='revision-needed' and status=='learner-complete':
                revised=row['cycleRelativePath']+'/street-report-revision-1.md'
                if details.get('activeLearnerFile')!=revised or files!=[revised]:
                    raise JournalError('Revision requires an explicit new preserved artifact')
                row['learnerRevisionCount']+=1
                # The previous review is retained by the controller's preserved-write
                # history, but is no longer an approval for the revised report.
                row['artifactHashes']={k:v for k,v in row['artifactHashes'].items() if '/louis-review.' not in k}
                row['details'].pop('judgeDecision',None)
            if status=='learner-complete' and not files:raise JournalError('Learner completion needs preserved artifacts')
            if status=='committed' and details.get('stateEntry',{}).get('workId')!=row['id']:raise JournalError('Commit identity missing')
            for relative in files:
                row['artifactHashes'][relative]=sha(self._artifact(relative).read_bytes())
            row['history'].append({'from':row['status'],'to':status,'at':utc_now()})
            row.update(status=status,revision=row['revision']+1,updatedAt=utc_now())
            row['details'].update(deepcopy(details));self._save(row);return deepcopy(row)

    def status(self):
        rows=self.pending()
        return {'pending':rows,'counts':{state:sum(r['status']==state for r in rows) for state in NEXT},
                'root':str(self.root),'scope':self.scope}
