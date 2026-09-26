#!/usr/bin/env python3
"""Opt-in knowledge-only exchange. Python 3.10+, standard library only.

This is a command-line client, NOT a network service. SSH executes this trusted
helper in the selected account. Research text is never executed. Only an owned
snapshot under memory/street-advisory/<peer>/ is managed remotely; incoming
outbox notes remain unreviewed files locally. Neither endpoint's configuration,
credentials, personality, original notes nor accepted capsules are overwritten.
"""
from __future__ import annotations

import argparse
from contextlib import contextmanager
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import stat
import subprocess
import sys
import tempfile
import threading
import uuid

MAX_SNAPSHOT = 8 * 1024 * 1024
MAX_DOCUMENT = 1024 * 1024
MAX_INCOMING = 8 * 1024 * 1024
MAX_FILES = 250
MAX_WIRE = 24 * 1024 * 1024
PEER = re.compile(r'[a-z0-9][a-z0-9_-]{0,47}\Z')
NOTE_NAME = re.compile(r'[A-Za-z0-9][A-Za-z0-9._-]{0,119}\.md\Z', re.I)
SHA = re.compile(r'[0-9a-f]{64}\Z')
UNSPECIFIED = object()


class BridgeError(RuntimeError):
    """A fail-closed validation, concurrency, transport or filesystem error."""


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def check_peer(peer: str) -> str:
    if not isinstance(peer, str) or not PEER.fullmatch(peer):
        raise BridgeError('peerId must contain 1-48 lowercase letters, digits, underscores or hyphens.')
    return peer


def safe_path(value: str | Path) -> Path:
    """Lexical absolute path, checking every existing ancestor without resolving links."""
    path = Path(value)
    if not path.is_absolute() or '..' in path.parts or '\x00' in str(path):
        raise BridgeError('An absolute path without parent traversal is required.')
    path = Path(os.path.abspath(path))
    for part in [*reversed(path.parents), path]:
        try:
            info = part.lstat()
        except FileNotFoundError:
            continue
        except OSError as exc:
            raise BridgeError(f'Cannot inspect path {part}: {exc}') from exc
        if stat.S_ISLNK(info.st_mode) or getattr(info, 'st_file_attributes', 0) & 0x400:
            raise BridgeError(f'Symbolic links and Windows reparse points are not allowed: {part}')
        if part != path and not stat.S_ISDIR(info.st_mode):
            raise BridgeError(f'Path ancestor is not a directory: {part}')
    return path


def read_bytes(path: Path, limit: int) -> bytes:
    safe_path(path)
    flags = os.O_RDONLY | getattr(os, 'O_BINARY', 0) | getattr(os, 'O_NOFOLLOW', 0)
    try:
        descriptor = os.open(path, flags)
        with os.fdopen(descriptor, 'rb') as stream:
            before = os.fstat(stream.fileno())
            if not stat.S_ISREG(before.st_mode) or before.st_size > limit:
                raise BridgeError(f'Not a regular file or size limit exceeded: {path}')
            data = stream.read(limit + 1)
            after = os.fstat(stream.fileno())
        if len(data) > limit or (before.st_size, before.st_mtime_ns) != (after.st_size, after.st_mtime_ns):
            raise BridgeError(f'File is oversized or changed while being read: {path}')
        return data
    except OSError as exc:
        raise BridgeError(f'Cannot safely read {path}: {exc}') from exc


def no_duplicate_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise BridgeError(f'Duplicate JSON property: {key}')
        result[key] = value
    return result


def load_json(data: bytes):
    if len(data) > MAX_WIRE:
        raise BridgeError('JSON transport size limit exceeded.')
    try:
        return json.loads(data.decode('utf-8-sig'), object_pairs_hook=no_duplicate_keys,
                          parse_constant=lambda value: (_ for _ in ()).throw(BridgeError('Non-finite JSON number.')))
    except (UnicodeError, ValueError, RecursionError) as exc:
        raise BridgeError(f'Invalid UTF-8 JSON: {exc}') from exc


def json_bytes(value) -> bytes:
    return (json.dumps(value, ensure_ascii=False, separators=(',', ':'), allow_nan=False) + '\n').encode('utf-8')


def current_hash(path: Path, limit: int = MAX_SNAPSHOT) -> str:
    safe_path(path)
    return sha256(read_bytes(path, limit)) if path.exists() else ''


def atomic_write(path: Path, data: bytes, expected=UNSPECIFIED) -> None:
    safe_path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    safe_path(path)
    descriptor, name = tempfile.mkstemp(prefix='.bridge-', suffix='.tmp', dir=path.parent)
    temporary = Path(name)
    try:
        with os.fdopen(descriptor, 'wb') as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        safe_path(path)
        if expected is not UNSPECIFIED and current_hash(path) != expected:
            raise BridgeError(f'Destination changed before commit; refusing overwrite: {path}')
        os.replace(temporary, path)
        # Best-effort directory durability; some USB filesystems do not support fsync on directories.
        if os.name != 'nt':
            try:
                directory = os.open(path.parent, os.O_RDONLY | getattr(os, 'O_DIRECTORY', 0))
                try:
                    os.fsync(directory)
                finally:
                    os.close(directory)
            except OSError:
                pass
    finally:
        temporary.unlink(missing_ok=True)


def preserve_blob(path: Path, data: bytes) -> None:
    if path.exists():
        if read_bytes(path, MAX_SNAPSHOT) != data:
            raise BridgeError(f'Content-addressed archive collision/corruption: {path}')
    else:
        atomic_write(path, data, expected='')


@contextmanager
def exchange_lock(path: Path):
    safe_path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    safe_path(path)
    token = uuid.uuid4().hex
    payload = json_bytes({'pid': os.getpid(), 'startedAt': utc_now(), 'token': token})
    try:
        descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, 'O_NOFOLLOW', 0), 0o600)
    except FileExistsError as exc:
        raise BridgeError(f'Exchange lock exists; do not remove it until its owner is confirmed stopped: {path}') from exc
    try:
        with os.fdopen(descriptor, 'wb') as stream:
            stream.write(payload)
            stream.flush()
            os.fsync(stream.fileno())
        yield
    finally:
        # Never remove another owner's replacement lock.
        try:
            if read_bytes(path, 4096) == payload:
                path.unlink()
        except (OSError, BridgeError):
            pass


def validate_text_blob(blob, limit: int) -> bytes:
    if not isinstance(blob, dict) or not isinstance(blob.get('text'), str) or not isinstance(blob.get('sha256'), str):
        raise BridgeError('A text record and its SHA-256 are required.')
    try:
        data = blob['text'].encode('utf-8')
    except UnicodeError as exc:
        raise BridgeError('Invalid Unicode in text record.') from exc
    if len(data) > limit or not SHA.fullmatch(blob['sha256']) or sha256(data) != blob['sha256']:
        raise BridgeError('Text record exceeds its size limit or fails its SHA-256 check.')
    if b'\x00' in data:
        raise BridgeError('NUL bytes are not allowed in Markdown reference text.')
    return data


def make_request(workspace: str, peer: str, snapshot: str, apply: bool = False) -> dict:
    check_peer(peer)
    if not isinstance(snapshot, str) or type(apply) is not bool:
        raise BridgeError('snapshot must be text and apply must be boolean.')
    blob = {'text': snapshot, 'sha256': sha256(snapshot.encode('utf-8'))}
    validate_text_blob(blob, MAX_SNAPSHOT)
    return {'schemaVersion': 1, 'workspace': workspace, 'peerId': peer, 'apply': apply, 'snapshot': blob}


def read_outbox(workspace: Path) -> list[dict]:
    root = safe_path(workspace / 'street-advisory-outbox')
    if not root.exists():
        return []
    if not root.is_dir():
        raise BridgeError('street-advisory-outbox must be a directory.')
    records = []
    seen = set()
    size = 0
    for path in sorted(root.iterdir(), key=lambda p: p.name):
        if path.suffix.lower() != '.md':
            continue
        if not NOTE_NAME.fullmatch(path.name) or path.name.casefold() in seen:
            raise BridgeError('Outbox Markdown names must be portable and unique ignoring case.')
        seen.add(path.name.casefold())
        if len(seen) > MAX_FILES:
            raise BridgeError(f'Outbox exceeds {MAX_FILES} Markdown files; publish a smaller batch.')
        data = read_bytes(path, MAX_DOCUMENT)
        size += len(data)
        if size > MAX_INCOMING:
            raise BridgeError('Outbox total size limit exceeded.')
        try:
            text = data.decode('utf-8')
        except UnicodeError as exc:
            raise BridgeError(f'Outbox note is not UTF-8: {path.name}') from exc
        # Canonicalize Markdown line endings at the transport boundary. Windows
        # text writers commonly persist CRLF while Linux/Pi uses LF; treating
        # that as different knowledge creates false digest changes and made the
        # same Unicode note fail the cross-platform regression on Windows.
        text = text.replace('\r\n', '\n').replace('\r', '\n')
        canonical = text.encode('utf-8')
        record = {'name': path.name, 'text': text, 'sha256': sha256(canonical)}
        validate_text_blob(record, MAX_DOCUMENT)
        records.append(record)
    return records


def read_state(path: Path, peer: str) -> dict:
    safe_path(path)
    if not path.exists():
        return {'schemaVersion': 1, 'peerId': peer, 'managedHash': ''}
    value = load_json(read_bytes(path, 16384))
    if not isinstance(value, dict) or value.get('schemaVersion') != 1 or value.get('peerId') != peer:
        raise BridgeError('Snapshot ownership state is invalid or belongs to another peer.')
    for key in ('managedHash', 'nextHash'):
        item = value.get(key, '')
        if not isinstance(item, str) or (item and not SHA.fullmatch(item)):
            raise BridgeError('Snapshot ownership state contains an invalid hash.')
    return value


def serve_request(request: dict) -> dict:
    if not isinstance(request, dict) or set(request) != {'schemaVersion', 'workspace', 'peerId', 'apply', 'snapshot'}:
        raise BridgeError('Unsupported knowledge exchange request fields.')
    if request['schemaVersion'] != 1 or type(request['apply']) is not bool or not isinstance(request['workspace'], str):
        raise BridgeError('Unsupported request schema or types.')
    peer = check_peer(request['peerId'])
    data = validate_text_blob(request['snapshot'], MAX_SNAPSHOT)
    workspace = safe_path(request['workspace'])
    if not workspace.is_dir():
        raise BridgeError('The configured OpenClaw workspace must already exist.')
    target = safe_path(workspace / 'memory' / 'street-advisory' / peer / 'snapshot.md')
    metadata = safe_path(workspace / '.street-advisory-bridge' / peer)
    state_path = safe_path(metadata / 'state.json')
    incoming = read_outbox(workspace)  # Validate ALL inputs before updating active memory.

    def perform() -> dict:
        state = read_state(state_path, peer)
        old_hash = current_hash(target)
        new_hash = sha256(data)
        if old_hash == new_hash:
            status = 'unchanged'
        elif not old_hash:
            status = 'create'
        elif old_hash in {state.get('managedHash'), state.get('nextHash')}:
            status = 'update'
        else:
            status = 'conflict'
        if request['apply']:
            if status == 'conflict':
                preserve_blob(safe_path(metadata / 'conflicts' / (new_hash + '.md')), data)
            elif status != 'unchanged':
                if old_hash:
                    previous = read_bytes(target, MAX_SNAPSHOT)
                    if sha256(previous) != old_hash:
                        raise BridgeError('Snapshot changed during backup; retry after writers stop.')
                    preserve_blob(safe_path(metadata / 'archive' / (old_hash + '.md')), previous)
                # A recoverable journal authorizes only the old and intended new byte hashes.
                journal = {'schemaVersion': 1, 'peerId': peer, 'managedHash': old_hash, 'nextHash': new_hash}
                atomic_write(state_path, json_bytes(journal))
                atomic_write(target, data, expected=old_hash)
                atomic_write(state_path, json_bytes({'schemaVersion': 1, 'peerId': peer, 'managedHash': new_hash}))
            elif state.get('managedHash') != new_hash or state.get('nextHash'):
                atomic_write(state_path, json_bytes({'schemaVersion': 1, 'peerId': peer, 'managedHash': new_hash}))
        return {'schemaVersion': 1, 'peerId': peer, 'success': status != 'conflict',
                'applied': request['apply'] and status != 'conflict', 'snapshotStatus': status,
                'snapshotSha256': new_hash, 'incoming': incoming}

    if request['apply']:
        with exchange_lock(metadata / 'exchange.lock'):
            return perform()
    return perform()  # Preview performs no directory creation, writes or lock acquisition.


def validate_response(response: dict, expected_peer: str) -> list[tuple[dict, bytes]]:
    if not isinstance(response, dict) or response.get('schemaVersion') != 1 or response.get('peerId') != check_peer(expected_peer):
        raise BridgeError('Response schema/peer does not match the requested exchange.')
    if type(response.get('success')) is not bool or type(response.get('applied')) is not bool:
        raise BridgeError('Response status fields must be booleans.')
    if response.get('snapshotStatus') not in {'create', 'unchanged', 'update', 'conflict'}:
        raise BridgeError('Unknown snapshot outcome.')
    if response['success'] != (response['snapshotStatus'] != 'conflict'):
        raise BridgeError('Contradictory response status.')
    rows = response.get('incoming')
    if not isinstance(rows, list) or len(rows) > MAX_FILES:
        raise BridgeError('Invalid or oversized incoming list.')
    records = []
    seen = set()
    total = 0
    for row in rows:
        if not isinstance(row, dict) or not isinstance(row.get('name'), str) or not NOTE_NAME.fullmatch(row['name']):
            raise BridgeError('Invalid incoming Markdown filename.')
        if row['name'].casefold() in seen:
            raise BridgeError('Duplicate incoming Markdown filename.')
        seen.add(row['name'].casefold())
        data = validate_text_blob(row, MAX_DOCUMENT)
        total += len(data)
        if total > MAX_INCOMING:
            raise BridgeError('Incoming total size limit exceeded.')
        records.append((row, data))
    return records


def check_response_receipt(response: dict, request: dict) -> None:
    validate_response(response, request['peerId'])
    if response.get('snapshotSha256') != request['snapshot']['sha256']:
        raise BridgeError('Remote receipt does not match the requested snapshot.')
    if response['applied'] != (request['apply'] and response['success']):
        raise BridgeError('Remote receipt does not match the requested apply mode.')


def validate_learner_scope(config: dict, expected_scope: str | None) -> None:
    """Bind transport to the selected learner, before either endpoint is contacted.

    Unscoped direct CLI calls remain supported for old standalone clients/test
    fixtures; the Street UI always supplies --expected-scope.
    """
    if expected_scope is None:
        return
    if not isinstance(expected_scope, str) or not re.fullmatch(r'[a-z0-9][a-z0-9_-]{0,95}', expected_scope):
        raise BridgeError('Invalid expected learner scope.')
    if config.get('learnerScope') != expected_scope:
        raise BridgeError('Peer configuration does not belong to the active learner. Reconfigure it explicitly.')


def receive_response(response: dict, expected_peer: str, inbox: str, apply: bool = False,
                     learner_scope: str | None = None) -> dict:
    records = validate_response(response, expected_peer)  # Validate everything before creating any local file.
    root = safe_path(inbox)
    if not response['success']:
        return {'added': 0, 'duplicates': 0, 'pending': len(records), 'status': 'remote-conflict'}

    def perform() -> dict:
        added = duplicates = 0
        pending = []
        seen_hashes = set()
        for row, data in records:
            digest = row['sha256']
            if digest in seen_hashes:
                duplicates += 1
                continue
            seen_hashes.add(digest)
            document = safe_path(root / (digest + '.md'))
            metadata = safe_path(root / (digest + '.json'))
            if document.exists():
                if read_bytes(document, MAX_DOCUMENT) != data:
                    raise BridgeError('Local inbox content-hash mismatch; no overwrite was attempted.')
                duplicates += 1
            else:
                added += 1
            if metadata.exists():
                saved = load_json(read_bytes(metadata, 16384))
                if (not isinstance(saved, dict) or saved.get('sha256') != digest or saved.get('peerId') != expected_peer
                        or (learner_scope is not None and saved.get('learnerScope') != learner_scope)):
                    raise BridgeError('Local inbox provenance metadata is inconsistent.')
            pending.append((row, data, document, metadata))
        if apply:
            for row, data, document, metadata in pending:
                preserve_blob(document, data)
                if not metadata.exists():
                    atomic_write(metadata, json_bytes({'schemaVersion': 1, 'status': 'unreviewed',
                        'peerId': expected_peer, 'learnerScope': learner_scope, 'sourceName': row['name'], 'sha256': row['sha256'],
                        'receivedAt': utc_now(), 'promotion': 'Requires independent evidence review; not an accepted Street capsule.'}), expected='')
        return {'added': added, 'duplicates': duplicates, 'pending': len(records), 'status': 'unreviewed'}

    if apply:
        with exchange_lock(root / 'exchange.lock'):
            return perform()
    return perform()


# No knowledge text is interpolated into Python/shell code. The envelope carries
# the trusted local helper source separately from its JSON data request.
BOOTSTRAP = '''import sys,json,hashlib
raw=sys.stdin.buffer.read(25165825)
if len(raw)>25165824: raise SystemExit("Knowledge envelope too large")
e=json.loads(raw)
s=e["program"]
if hashlib.sha256(s.encode("utf-8")).hexdigest()!=e["programSha256"]: raise SystemExit("Helper integrity mismatch")
n={"__name__":"_street_knowledge_remote"}
exec(compile(s,"street_knowledge_bridge.py","exec"),n)
try:
 r=n["serve_request"](e["request"])
 sys.stdout.write(json.dumps(r,ensure_ascii=False))
except Exception as exc:
 print("Knowledge exchange failed: "+str(exc),file=sys.stderr)
 sys.exit(1)
'''


def remote_envelope(request: dict, source: Path) -> bytes:
    program = read_bytes(safe_path(source), MAX_DOCUMENT).decode('utf-8')
    result = json_bytes({'program': program, 'programSha256': sha256(program.encode('utf-8')), 'request': request})
    if len(result) > MAX_WIRE:
        raise BridgeError('Exchange envelope exceeds its size limit.')
    return result


def ssh_command(target: str) -> list[str]:
    if not isinstance(target, str) or len(target) > 253 or not re.fullmatch(r'(?:[A-Za-z0-9_][A-Za-z0-9_.-]*@)?[A-Za-z0-9][A-Za-z0-9_.-]*', target):
        raise BridgeError('SSH target must be a user@hostname or SSH config alias, without shell syntax or options.')
    return ['ssh', '-T', '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=yes',
            '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=2',
            target, 'python3 -c ' + shlex.quote(BOOTSTRAP)]


def run_bounded(argv: list[str], data: bytes, timeout: float = 120, max_output: int = MAX_WIRE) -> bytes:
    """Bound wall time and stdout/stderr while draining both pipes concurrently."""
    try:
        process = subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, shell=False)
    except OSError as exc:
        raise BridgeError(f'Could not start required executable {argv[0]}: {exc}') from exc
    output, error = bytearray(), bytearray()
    overflow = threading.Event()

    def drain(stream, destination, limit):
        try:
            while True:
                chunk = stream.read(65536)
                if not chunk:
                    break
                if len(destination) + len(chunk) > limit:
                    overflow.set()
                    process.kill()
                    break
                destination.extend(chunk)
        finally:
            stream.close()

    def send():
        try:
            process.stdin.write(data)
            process.stdin.flush()
        except (BrokenPipeError, OSError):
            pass
        finally:
            process.stdin.close()

    workers = [threading.Thread(target=drain, args=(process.stdout, output, max_output), daemon=True),
               threading.Thread(target=drain, args=(process.stderr, error, min(max_output, 65536)), daemon=True),
               threading.Thread(target=send, daemon=True)]
    for worker in workers:
        worker.start()
    timed_out = False
    try:
        process.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        timed_out = True
        process.kill()
        process.wait()
    finally:
        for worker in workers:
            worker.join(timeout=2)
    if timed_out:
        raise BridgeError('Exchange process exceeded its wall-clock deadline.')
    if overflow.is_set() or any(worker.is_alive() for worker in workers):
        raise BridgeError('Exchange process exceeded its output/pipe limits.')
    if process.returncode:
        raise BridgeError(f'Exchange process failed ({process.returncode}): '+bytes(error[:4096]).decode('utf-8', 'replace'))
    return bytes(output)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--config', required=True, type=Path)
    parser.add_argument('--snapshot', required=True, type=Path, help='Validated reference snapshot produced by SYNC-STREET-KNOWLEDGE.ps1')
    parser.add_argument('--expected-scope', help='Active learner scope; mismatch is refused before network or writes.')
    parser.add_argument('--apply', action='store_true', help='Without this flag, preview only; no knowledge files are written.')
    args = parser.parse_args(argv)
    try:
        config = load_json(read_bytes(safe_path(args.config.absolute()), 16384))
        if not isinstance(config, dict) or config.get('schemaVersion') != 1 or config.get('transport') not in {'local', 'ssh'}:
            raise BridgeError('Configuration schemaVersion=1 and transport local/ssh are required.')
        if not all(isinstance(config.get(key), str) and config[key] for key in ('peerId', 'workspace', 'inbox')):
            raise BridgeError('Configuration requires peerId, workspace and inbox.')
        validate_learner_scope(config, args.expected_scope)
        # Validate local destination before making any remote changes.
        safe_path(config['inbox'])
        snapshot = read_bytes(safe_path(args.snapshot.absolute()), MAX_SNAPSHOT).decode('utf-8')
        request = make_request(config['workspace'], config['peerId'], snapshot, args.apply)
        if config['transport'] == 'local':
            response = serve_request(request)
        else:
            response = load_json(run_bounded(ssh_command(config.get('target')), remote_envelope(request, Path(__file__).absolute())))
        check_response_receipt(response, request)
        receipt = receive_response(response, config['peerId'], config['inbox'], args.apply, learner_scope=args.expected_scope)
        print(json.dumps({'success': response['success'], 'applied': response['applied'],
            'snapshotStatus': response['snapshotStatus'], 'incoming': receipt,
            'inbox': config['inbox'], 'note': 'Incoming research remains unreviewed. Configuration and credentials are not exchanged.'}))
        return 0 if response['success'] else 2
    except (BridgeError, OSError, UnicodeError, ValueError, KeyError) as exc:
        print('Knowledge exchange failed: '+str(exc), file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
