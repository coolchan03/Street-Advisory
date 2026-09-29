#!/usr/bin/env python3
"""Copy selected Ollama manifests and their referenced SHA-256 blobs, never delete source data."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import tempfile


class SubsetError(RuntimeError):
    pass


def safe_path(path: Path) -> Path:
    path=Path(path)
    if not path.is_absolute() or '..' in path.parts:
        raise SubsetError('Use an absolute path without parent traversal.')
    path=Path(os.path.abspath(path))
    for parent in [*reversed(path.parents),path]:
        try: info=parent.lstat()
        except FileNotFoundError: continue
        if stat.S_ISLNK(info.st_mode) or getattr(info,'st_file_attributes',0)&0x400:
            raise SubsetError(f'Reparse points/symlinks are not supported: {parent}')
        if parent!=path and not stat.S_ISDIR(info.st_mode):
            raise SubsetError(f'Ancestor is not a directory: {parent}')
    return path


def manifest_relative(model: str) -> Path:
    if not isinstance(model,str) or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._/-]*(?::[A-Za-z0-9][A-Za-z0-9._-]*)?',model):
        raise SubsetError('Unsupported model identifier; provide a model/tag, not options or a filesystem path.')
    name,tag=model.rsplit(':',1) if ':' in model else (model,'latest')
    parts=name.split('/')
    if any(p in ('','.','..') or p.endswith('.') for p in parts):
        raise SubsetError('Unsafe model name component.')
    registry='registry.ollama.ai'
    if len(parts)>1 and '.' in parts[0]:registry=parts.pop(0)
    if len(parts)==1:parts.insert(0,'library')
    if len(parts)!=2:
        raise SubsetError('This compact exporter supports registry/namespace/model:tag identifiers without registry ports.')
    return Path('manifests',registry,*parts,tag)


def copy_verified(source: Path, destination: Path, expected_sha: str) -> int:
    safe_path(source);safe_path(destination)
    destination.parent.mkdir(parents=True,exist_ok=True);safe_path(destination)
    if destination.exists():raise SubsetError(f'Refusing to overwrite destination: {destination}')
    descriptor,name=tempfile.mkstemp(prefix='.model-copy-',suffix='.tmp',dir=destination.parent)
    temporary=Path(name);count=0;digest=hashlib.sha256()
    try:
        with os.fdopen(descriptor,'wb') as output:
            flags=os.O_RDONLY|getattr(os,'O_BINARY',0)|getattr(os,'O_NOFOLLOW',0)
            with os.fdopen(os.open(source,flags),'rb') as incoming:
                before=os.fstat(incoming.fileno())
                if not stat.S_ISREG(before.st_mode):raise SubsetError('Source is not a regular file.')
                while True:
                    chunk=incoming.read(1024*1024)
                    if not chunk:break
                    output.write(chunk);digest.update(chunk);count+=len(chunk)
                after=os.fstat(incoming.fileno())
            output.flush();os.fsync(output.fileno())
        if (before.st_size,before.st_mtime_ns)!=(after.st_size,after.st_mtime_ns) or count!=before.st_size:
            raise SubsetError(f'Source changed while copying: {source}')
        if digest.hexdigest()!=expected_sha:
            raise SubsetError(f'Ollama SHA-256 content verification failed: {source}')
        safe_path(destination)
        if destination.exists():raise SubsetError('Destination appeared while copying; refusing overwrite.')
        os.replace(temporary,destination)
        return count
    finally:
        temporary.unlink(missing_ok=True)


def paths_overlap(source, destination) -> bool:
    # Parent comparison is valid across Windows drives; commonpath raises there.
    return source == destination or source in destination.parents or destination in source.parents


def copy_subset(source: Path, destination: Path, models: list[str], preview: bool=False) -> dict:
    source=safe_path(source);destination=safe_path(destination)
    if not source.is_dir():raise SubsetError('Source model store is missing.')
    if paths_overlap(source,destination):raise SubsetError('Source and destination trees must not overlap.')
    if destination.exists() and (not destination.is_dir() or any(destination.iterdir())):
        raise SubsetError('Destination must be absent or empty.')
    if not isinstance(models,(list,tuple)) or not 1<=len(models)<=32:
        raise SubsetError('Select between 1 and 32 model names.')
    manifests={};blobs={}
    for model in models:
        relative=manifest_relative(model)
        path=safe_path(source/relative)
        if not path.is_file() or path.stat().st_size>1024*1024:
            raise SubsetError(f'Model manifest missing or oversized: {model}')
        raw=path.read_bytes()
        try:value=json.loads(raw)
        except (ValueError,UnicodeError) as exc:raise SubsetError(f'Invalid model manifest: {model}') from exc
        if not isinstance(value,dict) or value.get('schemaVersion')!=2 or not isinstance(value.get('config'),dict) or not isinstance(value.get('layers'),list) or len(value['layers'])>256:
            raise SubsetError(f'Unsupported Ollama manifest structure: {model}')
        for layer in [value['config'],*value['layers']]:
            digest=layer.get('digest') if isinstance(layer,dict) else None
            if not isinstance(digest,str) or not re.fullmatch(r'sha256:[0-9a-f]{64}',digest):
                raise SubsetError(f'Invalid content-addressed blob digest in {model}')
            hexadecimal=digest[7:];blob=safe_path(source/'blobs'/('sha256-'+hexadecimal))
            if not blob.is_file():raise SubsetError(f'Missing referenced model blob: {digest}')
            blobs[hexadecimal]=blob
        manifests[relative]=(path,hashlib.sha256(raw).hexdigest())
    report={'preview':preview,'manifestCount':len(manifests),'blobCount':len(blobs),
            'selectedModels':list(models),'bytes':sum(p.stat().st_size for p in blobs.values())+sum(p.stat().st_size for p,_ in manifests.values()),
            'largestFileBytes':max([p.stat().st_size for p in blobs.values()]+[p.stat().st_size for p,_ in manifests.values()],default=0),
            'sourceUntouched':True,'note':'Only selected aliases and shared referenced blobs are copied; unselected models remain installed at the source.'}
    if preview:return report
    destination.mkdir(parents=True,exist_ok=True);safe_path(destination)
    lock=destination/'.subset-export.lock'
    try:descriptor=os.open(lock,os.O_WRONLY|os.O_CREAT|os.O_EXCL|getattr(os,'O_NOFOLLOW',0),0o600)
    except FileExistsError as exc:raise SubsetError('Another export owns this destination.') from exc
    try:
        with os.fdopen(descriptor,'w') as stream:stream.write(str(os.getpid()))
        for digest,path in sorted(blobs.items()):
            copy_verified(path,destination/'blobs'/('sha256-'+digest),digest)
        for relative,(path,digest) in sorted(manifests.items()):
            copy_verified(path,destination/relative,digest)
    finally:
        lock.unlink(missing_ok=True)
    return report


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path,required=True)
    parser.add_argument('--destination',type=Path,required=True)
    parser.add_argument('--model',action='append',required=True)
    parser.add_argument('--preview',action='store_true')
    args=parser.parse_args()
    try:
        print(json.dumps(copy_subset(args.source.absolute(),args.destination.absolute(),args.model,args.preview)))
        return 0
    except (SubsetError,OSError,ValueError) as exc:
        parser.exit(1,'Compact model export failed: '+str(exc)+'\n')


if __name__=='__main__':raise SystemExit(main())
