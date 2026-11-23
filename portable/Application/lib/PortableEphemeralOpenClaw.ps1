# v25.3: OpenClaw is a disposable execution engine. StreetAdvisoryData remains
# the durable intelligence/memory authority. The USB OpenClawState tree is used
# only as a tiny configuration seed/legacy recovery source; live sessions run
# from a short host-local directory and are deleted after owned services stop.

function Get-StreetPortableEphemeralControlBuild {
    return 'v25.9-F130'
}

function Get-StreetPortableShortHostRoot {
    # v25.9: the stable work base is application-owned, but no single shared
    # disposable session slot exists. Each launch gets its own short child leaf.
    $localApp=[string]$env:LOCALAPPDATA
    if([string]::IsNullOrWhiteSpace($localApp)){$localApp=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)}
    if([string]::IsNullOrWhiteSpace($localApp) -or -not(Test-Path -LiteralPath $localApp -PathType Container)){
        throw 'PORTABLE_SHORT_HOST_ROOT_UNAVAILABLE: writable LocalAppData is required for disposable OpenClaw state.'
    }
    return [IO.Path]::GetFullPath((Join-Path $localApp 'StreetAdvisoryAI\work'))
}

function Get-StreetPortableEphemeralOpenClawSessionRoot {
    # This is now a session *base*, not the active session itself.
    return [IO.Path]::GetFullPath((Join-Path (Get-StreetPortableShortHostRoot) 'O'))
}

function Initialize-StreetPortableShortHostRoot {
    $root=Get-StreetPortableShortHostRoot
    if(-not(Test-Path -LiteralPath $root -PathType Container)){New-Item -ItemType Directory -Path $root -Force -ErrorAction Stop|Out-Null}
    [void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'Street disposable OpenClaw work base')
    $sessionBase=Get-StreetPortableEphemeralOpenClawSessionRoot
    if(Test-Path -LiteralPath $sessionBase -PathType Leaf){throw ('EPHEMERAL_OPENCLAW_SESSION_BASE_IS_FILE: '+$sessionBase)}
    if(-not(Test-Path -LiteralPath $sessionBase -PathType Container)){New-Item -ItemType Directory -Path $sessionBase -Force -ErrorAction Stop|Out-Null}
    [void](Assert-StreetNoReparsePointAncestors -Path $sessionBase -Description 'Street disposable OpenClaw session base')
    return $root
}

function Test-StreetPortableEphemeralSessionLeaf {
    param([Parameter(Mandatory=$true)][string]$Path)
    $leaf=Split-Path -Leaf ([IO.Path]::GetFullPath($Path))
    return ($leaf -match '^s-[0-9a-fA-F]{8}$')
}

function Remove-StreetPortableEphemeralOpenClawTree {
    param([Parameter(Mandatory=$true)][string]$LocalRoot)
    $sessionBase=Get-StreetPortableEphemeralOpenClawSessionRoot
    $candidate=[IO.Path]::GetFullPath($LocalRoot)
    [void](Assert-StreetPathWithinRoot -Root $sessionBase -Path $candidate -Description 'disposable OpenClaw session')
    if(-not(Test-StreetPortableEphemeralSessionLeaf -Path $candidate)){throw ('EPHEMERAL_OPENCLAW_PATH_IDENTITY_MISMATCH: '+$candidate)}
    [void](Assert-StreetNoReparsePointPath -Root $sessionBase -Path $candidate -Description 'disposable OpenClaw session')
    if(-not(Test-Path -LiteralPath $candidate -PathType Container)){return}

    # OpenClaw/npm legitimately creates directory junctions/symlinks under generated
    # npm, plugin-skills, and node_modules surfaces. The disposable session is an
    # explicitly Street-owned throwaway tree, so delete those link objects without
    # following them. Unknown links remain a hard failure. Validation of the complete
    # no-follow traversal finishes before the first delete.
    $queue=New-Object 'System.Collections.Generic.Queue[string]'
    $queue.Enqueue($candidate)
    $directories=New-Object 'System.Collections.Generic.List[string]'
    $files=New-Object 'System.Collections.Generic.List[string]'
    $links=New-Object 'System.Collections.Generic.List[object]'
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        foreach($item in @(Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)){
            $relative=([string]$item.FullName).Substring($candidate.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){
                $generatedRelative=$relative
                if($generatedRelative.StartsWith('S/',[StringComparison]::OrdinalIgnoreCase)){$generatedRelative=$generatedRelative.Substring(2)}
                # F138: Windows itself creates compatibility junctions (for example
                # INetCache\Content.IE5) inside the throwaway home folder that OpenClaw's
                # child processes use. They are deleted as links, never followed.
                $windowsGeneratedLink=($relative -match '(?i)(^|/)AppData/(Local|LocalLow|Roaming)/Microsoft/')
                if(-not $windowsGeneratedLink -and -not(Test-StreetPortableGeneratedOpenClawReparseRelativePath -RelativePath $generatedRelative)){
                    throw ('EPHEMERAL_OPENCLAW_UNEXPECTED_REPARSE: '+$item.FullName)
                }
                $links.Add($item)
                continue
            }
            if($item.PSIsContainer){$directories.Add([string]$item.FullName);$queue.Enqueue([string]$item.FullName)}else{$files.Add([string]$item.FullName)}
        }
    }

    foreach($link in @($links.ToArray())){
        if([bool]$link.PSIsContainer){
            if([IO.Directory]::Exists([string]$link.FullName)){
                # This path is a validated generated reparse point. Remove the link object itself;
                # do not call the ordinary-directory helper, which deliberately refuses reparses.
                $linkAttributes=[IO.File]::GetAttributes([string]$link.FullName)
                $linkSafeAttributes=$linkAttributes -band (-bnot ([IO.FileAttributes]::ReadOnly -bor [IO.FileAttributes]::System))
                if($linkSafeAttributes -ne $linkAttributes){[IO.File]::SetAttributes([string]$link.FullName,$linkSafeAttributes)}
                [IO.Directory]::Delete([string]$link.FullName,$false)
            }
        }else{
            [void](Remove-StreetFileLongPathSafe -Path ([string]$link.FullName) -AllowMissing)
        }
    }
    foreach($file in @($files.ToArray())){[void](Remove-StreetFileLongPathSafe -Path $file -AllowMissing)}
    foreach($directory in @($directories.ToArray()|Sort-Object {$_.Length} -Descending)){
        if([IO.Directory]::Exists($directory)){[void](Remove-StreetDirectoryLongPathSafe -Path $directory)}
    }
    if([IO.Directory]::Exists($candidate)){[void](Remove-StreetDirectoryLongPathSafe -Path $candidate)}
    if(Test-Path -LiteralPath $candidate){throw ('EPHEMERAL_OPENCLAW_DELETE_FAILED: '+$candidate)}
}

function Get-StreetPortableOwnedEphemeralOpenClawSessionRoots {
    param([Parameter(Mandatory=$true)]$Manifest)
    $sessionBase=Get-StreetPortableEphemeralOpenClawSessionRoot
    if(-not(Test-Path -LiteralPath $sessionBase -PathType Container)){return @()}
    $roots=New-Object 'System.Collections.Generic.List[string]'
    foreach($dir in @(Get-ChildItem -LiteralPath $sessionBase -Directory -Force -ErrorAction SilentlyContinue)){
        $candidate=[IO.Path]::GetFullPath([string]$dir.FullName)
        if(-not(Test-StreetPortableEphemeralSessionLeaf -Path $candidate)){continue}
        $ownerPath=Join-Path $candidate 'owner.json'
        if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){continue}
        try{
            $owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'disposable OpenClaw owner record'
            if([int]$owner.schemaVersion -in @(2,3) -and [string]$owner.purpose -ceq 'street-disposable-openclaw' -and [string]$owner.portableInstanceId -ceq [string]$Manifest.portableInstanceId){$roots.Add($candidate)}
        }catch{}
    }
    return @($roots.ToArray())
}

function Remove-StreetPortableAbandonedEphemeralOpenClawSessions {
    param([Parameter(Mandatory=$true)]$Manifest,[switch]$DeferDeletion,[switch]$FastStartup)
    [void](Initialize-StreetPortableShortHostRoot)
    $sessionBase=Get-StreetPortableEphemeralOpenClawSessionRoot
    # F150: startup defers deletion; skip expensive old-owner scans only in this path.
    # The guarded portable launcher enforces exclusive ownership before here.
    if($FastStartup){
        if(-not $DeferDeletion){throw 'FAST_STARTUP_CANNOT_DELETE_SESSIONS'}
        return [pscustomobject]@{Removed=0;Active=0;Preserved=0;SessionBase=$sessionBase;ScanDeferred=$true;ActiveCountKnown=$false}
    }
    $removed=0;$active=0;$preserved=0
    foreach($dir in @(Get-ChildItem -LiteralPath $sessionBase -Directory -Force -ErrorAction SilentlyContinue)){
        $candidate=[IO.Path]::GetFullPath([string]$dir.FullName)
        if(-not(Test-StreetPortableEphemeralSessionLeaf -Path $candidate)){continue}
        [void](Assert-StreetPathWithinRoot -Root $sessionBase -Path $candidate -Description 'current disposable OpenClaw session')
        [void](Assert-StreetNoReparsePointAncestors -Path $candidate -Description 'current disposable OpenClaw session')
        $ownerPath=Join-Path $candidate 'owner.json'
        if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){
            $items=@(Get-ChildItem -LiteralPath $candidate -Force -ErrorAction Stop)
            if($items.Count -eq 0){[IO.Directory]::Delete($candidate,$false);$removed++}else{$preserved++}
            continue
        }
        $owner=$null
        try{$owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'current disposable OpenClaw owner record'}catch{$preserved++;continue}
        if([int]$owner.schemaVersion -notin @(2,3) -or [string]$owner.purpose -cne 'street-disposable-openclaw' -or [string]$owner.portableInstanceId -cne [string]$Manifest.portableInstanceId){$preserved++;continue}
        $pidValue=0;$ticks=[int64]0
        if(-not[int]::TryParse([string]$owner.ownerPid,[ref]$pidValue) -or -not[int64]::TryParse([string]$owner.ownerStartTicks,[ref]$ticks)){$preserved++;continue}
        $snap=Get-StreetProcessIdentitySnapshot -ProcessId $pidValue
        if([bool]$snap.Alive -and [int64]$snap.StartTicks -eq $ticks){$active++;continue}
        # Startup is latency-critical. On slow portable flash drives an old
        # OpenClaw session can contain tens of thousands of disposable files:
        # recursively deleting it before launch previously stalled learning for
        # over 45 minutes. Preserve proven stale sessions for separate,
        # explicitly requested offline maintenance; never treat them as active.
        if($DeferDeletion){$preserved++;continue}
        [void](Remove-StreetPortableEphemeralOpenClawTree -LocalRoot $candidate);$removed++
    }
    return [pscustomobject]@{Removed=$removed;Active=$active;Preserved=$preserved;SessionBase=$sessionBase}
}

# OpenClaw publishes missing workspace bootstrap files via fs.linkSync. exFAT
# cannot support hard links, and upstream fails before routing any agent reply.
# Provision upstream's public templates into the NEW disposable session before
# the Gateway exists; never modify persisted role/workspace authoring.
function Initialize-StreetPortableDisposableBootstrapTemplates {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$DisposableStateRoot
    )
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $state=[IO.Path]::GetFullPath($DisposableStateRoot)
    [void](Assert-StreetPathWithinRoot -Root $portable -Path $state -Description 'P-only disposable bootstrap target')
    [void](Assert-StreetNoReparsePointAncestors -Path $state -Description 'P-only disposable bootstrap target')
    $templateRoot=Join-Path $portable 'Runtime\OpenClaw\node_modules\openclaw\docs\reference\templates'
    [void](Assert-StreetPathWithinRoot -Root $portable -Path $templateRoot -Description 'OpenClaw published workspace templates')
    [void](Assert-StreetNoReparsePointAncestors -Path $templateRoot -Description 'OpenClaw published workspace templates')
    $generated=0
    foreach($workspace in @('workspace','workspace-street','workspace-louis','workspace-caine')){
        $destination=Join-Path $state $workspace
        if(-not(Test-Path -LiteralPath $destination -PathType Container)){throw ('BOOTSTRAP_WORKSPACE_NOT_SEEDED: '+$workspace)}
        [void](Assert-StreetNoReparsePointAncestors -Path $destination -Description ('disposable workspace '+$workspace))
        foreach($filename in @('SOUL.md','USER.md')){
            $target=Join-Path $destination $filename
            if(Test-Path -LiteralPath $target){
                $existing=Get-Item -LiteralPath $target -Force -ErrorAction Stop
                if($existing.PSIsContainer -or (($existing.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw ('BOOTSTRAP_DEFAULT_TARGET_NOT_REGULAR_FILE: '+$target)}
                continue
            }
            $templatePath=Join-Path $templateRoot $filename
            if(-not(Test-Path -LiteralPath $templatePath -PathType Leaf)){throw ('BOOTSTRAP_UPSTREAM_TEMPLATE_MISSING: '+$filename)}
            $templateFile=Get-Item -LiteralPath $templatePath -Force -ErrorAction Stop
            if(($templateFile.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('BOOTSTRAP_TEMPLATE_REPARSE_REFUSED: '+$filename)}
            $raw=[IO.File]::ReadAllText($templatePath,[Text.Encoding]::UTF8)
            $body=[regex]::Replace($raw,'\A(?:\uFEFF)?---\r?\n[\s\S]*?\r?\n---\r?\n(?:\r?\n)?','')
            if([string]::IsNullOrWhiteSpace($body) -or $body.Length -gt 2097152){throw ('BOOTSTRAP_TEMPLATE_INVALID: '+$filename)}
            $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($body)
            $created=$false;$stream=$null
            try{
                # CreateNew is exclusive. Never overwrite a customized role file.
                $stream=[IO.FileStream]::new($target,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                $created=$true
                $stream.Write($bytes,0,$bytes.Length)
                $stream.Flush($true)
            }catch{
                if($null -ne $stream){$stream.Dispose();$stream=$null}
                if($created){Remove-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue}
                throw ('BOOTSTRAP_EXCLUSIVE_TEMPLATE_SEED_FAILED: '+$filename+' | '+$_.Exception.Message)
            }finally{if($null -ne $stream){$stream.Dispose()}}
            $written=[IO.File]::ReadAllBytes($target)
            if($written.Length -ne $bytes.Length -or [Convert]::ToBase64String([Security.Cryptography.SHA256]::Create().ComputeHash($written)) -cne [Convert]::ToBase64String([Security.Cryptography.SHA256]::Create().ComputeHash($bytes))){throw ('BOOTSTRAP_TEMPLATE_WRITE_MISMATCH: '+$target)}
            $generated++
        }
    }
    return [pscustomobject]@{Verified=$true;Created=$generated;Mode='disposable-upstream-template-preseed'}
}

function Copy-StreetPortableEphemeralWorkspaceSeed {
    param(
        [Parameter(Mandatory=$true)][string]$UsbOpenClawRoot,
        [Parameter(Mandatory=$true)][string]$DisposableStateRoot
    )
    $usb=[IO.Path]::GetFullPath($UsbOpenClawRoot)
    $state=[IO.Path]::GetFullPath($DisposableStateRoot)
    [void](Assert-StreetNoReparsePointAncestors -Path $usb -Description 'USB OpenClaw workspace seed root')
    [void](Assert-StreetNoReparsePointAncestors -Path $state -Description 'disposable OpenClaw workspace seed root')

    $plans=@(
        [pscustomobject]@{Leaf='workspace';Agent='';Files=@('AGENTS.md','HEARTBEAT.md','IDENTITY.md','SOUL.md','TOOLS.md','USER.md');Dirs=@()},
        [pscustomobject]@{Leaf='workspace-street';Agent='street';Files=@('AGENTS.md','CHAT_CONTEXT.md','HEARTBEAT.md','IDENTITY.md','MEMORY.md','SOUL.md','USER.md');Dirs=@('skills','.street-advisory-guides','.street-advisory-maintenance','law-pricing','library')},
        [pscustomobject]@{Leaf='workspace-louis';Agent='louis';Files=@('AGENTS.md','CURRENT_TASK.md','HEARTBEAT.md','IDENTITY.md','SOUL.md','USER.md');Dirs=@('skills','.street-advisory-guides','.street-advisory-maintenance','law-pricing','reasoning','benchmarks')},
        [pscustomobject]@{Leaf='workspace-caine';Agent='caine';Files=@('AGENTS.md','CHAT_CONTEXT.md','IDENTITY.md','SOUL.md','USER.md');Dirs=@('skills','.street-advisory-guides','.street-advisory-manager-loop','management')}
    )
    $copiedFiles=0
    foreach($plan in $plans){
        $source=Join-Path $usb ([string]$plan.Leaf)
        $destination=Join-Path $state ([string]$plan.Leaf)
        if(-not(Test-Path -LiteralPath $source -PathType Container)){throw ('EPHEMERAL_OPENCLAW_WORKSPACE_SEED_MISSING: '+$source)}
        [void](Assert-StreetPathWithinRoot -Root $usb -Path $source -Description ('USB '+[string]$plan.Leaf+' workspace seed'))
        $sourceItem=Get-Item -LiteralPath $source -Force -ErrorAction Stop
        if(($sourceItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('EPHEMERAL_OPENCLAW_WORKSPACE_SEED_REPARSE_REFUSED: '+$source)}
        New-Item -ItemType Directory -Path $destination -Force -ErrorAction Stop|Out-Null
        foreach($fileName in @($plan.Files)){
            $sourceFile=Join-Path $source ([string]$fileName)
            if(-not(Test-Path -LiteralPath $sourceFile -PathType Leaf)){continue}
            $item=Get-Item -LiteralPath $sourceFile -Force -ErrorAction Stop
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('EPHEMERAL_OPENCLAW_WORKSPACE_FILE_REPARSE_REFUSED: '+$sourceFile)}
            Copy-Item -LiteralPath $sourceFile -Destination (Join-Path $destination ([string]$fileName)) -Force -ErrorAction Stop
            $copiedFiles++
        }
        foreach($dirName in @($plan.Dirs)){
            $sourceDir=Join-Path $source ([string]$dirName)
            if(-not(Test-Path -LiteralPath $sourceDir -PathType Container)){continue}
            $dirItem=Get-Item -LiteralPath $sourceDir -Force -ErrorAction Stop
            if(($dirItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('EPHEMERAL_OPENCLAW_WORKSPACE_DIR_REPARSE_REFUSED: '+$sourceDir)}
            foreach($child in @(Get-ChildItem -LiteralPath $sourceDir -Recurse -Force -ErrorAction Stop)){
                if(($child.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('EPHEMERAL_OPENCLAW_WORKSPACE_DESCENDANT_REPARSE_REFUSED: '+$child.FullName)}
            }
            Copy-Item -LiteralPath $sourceDir -Destination $destination -Recurse -Force -ErrorAction Stop
            $copiedFiles+=@(Get-ChildItem -LiteralPath (Join-Path $destination ([string]$dirName)) -Recurse -Force -File -ErrorAction SilentlyContinue).Count
        }
        if(-not[string]::IsNullOrWhiteSpace([string]$plan.Agent)){
            $agentDestination=Join-Path $state ('agents\'+[string]$plan.Agent+'\agent')
            New-Item -ItemType Directory -Path $agentDestination -Force -ErrorAction Stop|Out-Null
            $modelsSource=Join-Path $usb ('agents\'+[string]$plan.Agent+'\agent\models.json')
            if(Test-Path -LiteralPath $modelsSource -PathType Leaf){
                Copy-Item -LiteralPath $modelsSource -Destination (Join-Path $agentDestination 'models.json') -Force -ErrorAction Stop
                $copiedFiles++
            }
        }
    }
    return [pscustomobject]@{Success=$true;CopiedFiles=$copiedFiles;Mode='current-context-and-active-capabilities-only'}
}

function Copy-StreetPortableEphemeralSecretStoreSeed {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$DisposableStateRoot,
        [Parameter(Mandatory=$true)][string]$EnvironmentRoot
    )
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $sourceDb=Join-Path $portable 'OpenClawState\state\openclaw.sqlite'
    if(-not(Test-Path -LiteralPath $sourceDb -PathType Leaf)){return [pscustomobject]@{Copied=0;Names=@()}}
    $python=Join-Path $portable 'Runtime\Python\python.exe'
    if(-not(Test-Path -LiteralPath $python -PathType Leaf)){throw ('EPHEMERAL_OPENCLAW_SECRET_SEED_PYTHON_MISSING: '+$python)}
    $destState=Join-Path ([IO.Path]::GetFullPath($DisposableStateRoot)) 'state'
    New-Item -ItemType Directory -Path $destState -Force -ErrorAction Stop|Out-Null
    $destDb=Join-Path $destState 'openclaw.sqlite'
    $helper=Join-Path ([IO.Path]::GetFullPath($EnvironmentRoot)) 'seed-portable-search-secrets.py'
    $code=@'
import os, sqlite3, sys
src_path, dst_path = sys.argv[1], sys.argv[2]
names = ("BRAVE_API_KEY", "TAVILY_API_KEY")
src = sqlite3.connect(src_path)
try:
    user_version = int(src.execute("pragma user_version").fetchone()[0])
    schema_objects = src.execute(
        "select type,name,sql from sqlite_master "
        "where sql is not null and name not like 'sqlite_%' "
        "and type in ('table','index') order by case type when 'table' then 0 else 1 end,name"
    ).fetchall()
    schema_meta_rows = src.execute("select * from schema_meta").fetchall()
    schema_meta_cols = tuple(row[1] for row in src.execute("pragma table_info(schema_meta)").fetchall())
    secret_cols = ("scope_kind","scope_id","name","value","kind","created_at_ms","updated_at_ms","updated_by","deleted_at_ms","allowed_hosts")
    secret_rows = src.execute(
        "select "+",".join(secret_cols)+" from secret_store_entries "
        "where scope_kind='team' and scope_id='' and deleted_at_ms is null and name in (?,?)",
        names,
    ).fetchall()
finally:
    src.close()

os.makedirs(os.path.dirname(dst_path), exist_ok=True)
if os.path.exists(dst_path):
    os.remove(dst_path)
dst = sqlite3.connect(":memory:")
try:
    for obj_type, obj_name, sql in schema_objects:
        dst.execute(sql)
    dst.execute("pragma user_version="+str(user_version))
    if schema_meta_rows:
        placeholders = ",".join("?" for _ in schema_meta_cols)
        dst.executemany(
            "insert into schema_meta ("+",".join(schema_meta_cols)+") values ("+placeholders+")",
            schema_meta_rows,
        )
    if secret_rows:
        placeholders = ",".join("?" for _ in secret_cols)
        dst.executemany(
            "insert into secret_store_entries ("+",".join(secret_cols)+") values ("+placeholders+")",
            secret_rows,
        )
    dst.commit()
    # Construct the disposable SQLite seed in RAM: USB/exFAT per-statement
    # journal writes were taking tens of minutes during every startup.
    serialized = dst.serialize()
finally:
    dst.close()
# One bounded write to the disposable P: session; never modify the USB source.
with open(dst_path, "wb") as output:
    output.write(serialized)
    output.flush()
    os.fsync(output.fileno())
print("SECRET_ROWS="+str(len(secret_rows)))
print("SCHEMA_VERSION="+str(user_version))
'@
    [IO.File]::WriteAllText($helper,$code,(New-Object Text.UTF8Encoding($false)))
    try{
        $output=@(& $python $helper $sourceDb $destDb 2>&1|ForEach-Object{[string]$_})
        $exit=$LASTEXITCODE
        if($exit -ne 0){throw ('EPHEMERAL_OPENCLAW_SECRET_SEED_FAILED: exit='+$exit+' | '+($output -join ' '))}
        $count=0
        foreach($line in $output){if($line -match '^SECRET_ROWS=(\d+)$'){$count=[int]$Matches[1]}}
        return [pscustomobject]@{Copied=$count;Names=@('BRAVE_API_KEY','TAVILY_API_KEY')}
    }finally{
        Remove-Item -LiteralPath $helper -Force -ErrorAction SilentlyContinue
    }
}

function Start-StreetPortableEphemeralOpenClawSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $initTimer=[Diagnostics.Stopwatch]::StartNew()
    $initLog=Join-Path $portable 'PortableDiagnostics\startup\DISPOSABLE-SESSION-LATEST.txt'
    $checkpoint={param([string]$phase) try{[IO.File]::AppendAllText($initLog,((Get-Date -Format o)+' elapsed='+[math]::Round($initTimer.Elapsed.TotalSeconds,1)+'s '+$phase+[Environment]::NewLine))}catch{}}
    try{[IO.File]::WriteAllText($initLog,(Get-Date -Format o)+' F150 OpenClaw disposable session'+[Environment]::NewLine)}catch{}
    [void](Initialize-StreetPortableShortHostRoot)
    & $checkpoint 'host-root-ready'
    # Never make normal startup wait for USB-scale stale-session deletion.
    [void](Remove-StreetPortableAbandonedEphemeralOpenClawSessions -Manifest $Manifest -DeferDeletion -FastStartup)
    $sessionBase=Get-StreetPortableEphemeralOpenClawSessionRoot
    & $checkpoint 'stale-scan-deferred'
    $launcher=Get-StreetProcessIdentitySnapshot -ProcessId $PID
    if(-not[bool]$launcher.Alive){throw 'EPHEMERAL_OPENCLAW_OWNER_IDENTITY_UNAVAILABLE'}

    $sessionId='';$localRoot=''
    foreach($attempt in 1..8){
        $sessionId=[guid]::NewGuid().ToString('N')
        $localRoot=[IO.Path]::GetFullPath((Join-Path $sessionBase ('s-'+$sessionId.Substring(0,8))))
        if(-not(Test-Path -LiteralPath $localRoot)){break}
        $sessionId='';$localRoot=''
    }
    if([string]::IsNullOrWhiteSpace($sessionId)){throw 'EPHEMERAL_OPENCLAW_SESSION_NAME_EXHAUSTED'}
    New-Item -ItemType Directory -Path $localRoot -ErrorAction Stop|Out-Null
    [void](Assert-StreetNoReparsePointAncestors -Path $localRoot -Description 'disposable OpenClaw session root')
    $ownerPath=Join-Path $localRoot 'owner.json'
    $stateRoot=Join-Path $localRoot 'S'
    $environmentRoot=Join-Path $localRoot 'E'

    # Owner-first creation closes the mkdir/content-before-owner crash window.
    Write-StreetJsonAtomic -Path $ownerPath -Object ([pscustomobject][ordered]@{
        schemaVersion=3;purpose='street-disposable-openclaw';createdAt=(Get-Date).ToString('o');sessionId=$sessionId
        portableInstanceId=[string]$Manifest.portableInstanceId;ownerPid=$PID;ownerStartTicks=[int64]$launcher.StartTicks
        localRoot=$localRoot;stateRoot=$stateRoot;environmentRoot=$environmentRoot;sessionBase=$sessionBase;durableStateAuthority='StreetAdvisoryData'
    }) -Depth 6 -Durable

    try{
        New-Item -ItemType Directory -Path $stateRoot -ErrorAction Stop|Out-Null
        New-Item -ItemType Directory -Path $environmentRoot -ErrorAction Stop|Out-Null
        $usbState=Join-Path $portable 'OpenClawState'
        # Prefer the validated active seed when present. This gives exFAT recovery a
        # clean filename without mutating or deleting a locked legacy openclaw.json.
        $activeSeed=Join-Path $usbState 'openclaw.active.json'
        $legacySeed=Join-Path $usbState 'openclaw.json'
        $sourceConfig=if(Test-Path -LiteralPath $activeSeed -PathType Leaf){$activeSeed}else{$legacySeed}
        if(-not(Test-Path -LiteralPath $sourceConfig -PathType Leaf)){throw ('EPHEMERAL_OPENCLAW_CONFIG_SEED_MISSING: active='+$activeSeed+' legacy='+$legacySeed)}
        $destinationConfig=Join-Path $stateRoot 'openclaw.json'
        $bytes=[IO.File]::ReadAllBytes($sourceConfig)
        Write-StreetBytesAtomic -Path $destinationConfig -Bytes $bytes
        $expectedHash=Get-StreetPortableFileSha256 -Path $sourceConfig
        $actualHash=Get-StreetPortableFileSha256 -Path $destinationConfig
        if($expectedHash -cne $actualHash){throw 'EPHEMERAL_OPENCLAW_CONFIG_SEED_HASH_MISMATCH'}
        # Seed only the optional search-provider secrets needed by this disposable
        # runtime. Chat/session/plugin registry state remains disposable and is not copied.
        $secretSeed=Copy-StreetPortableEphemeralSecretStoreSeed -PortableRoot $portable -DisposableStateRoot $stateRoot -EnvironmentRoot $environmentRoot
        & $checkpoint 'secret-seed-complete'
        # The config is rebased from USB paths into this disposable S root later in
        # startup. Seed the current role workspaces now so OpenClaw's agent loader
        # sees real Street/Louis/Caine context instead of skipping nonexistent paths.
        # Historical git/bootstrap/memory archives are intentionally not copied.
        $workspaceSeed=Copy-StreetPortableEphemeralWorkspaceSeed -UsbOpenClawRoot $usbState -DisposableStateRoot $stateRoot
        & $checkpoint 'workspace-seed-complete'
        $bootstrapDefaults=Initialize-StreetPortableDisposableBootstrapTemplates -PortableRoot $portable -DisposableStateRoot $stateRoot
        & $checkpoint 'bootstrap-complete'
        return [pscustomobject][ordered]@{
            SessionId=$sessionId;LocalRoot=$localRoot;StateRoot=$stateRoot;EnvironmentRoot=$environmentRoot
            ConfigPath=$destinationConfig;UsbOpenClawRoot=$usbState;DurableStateAuthority='StreetAdvisoryData'
            WorkspaceSeed=$workspaceSeed;BootstrapDefaults=$bootstrapDefaults;SecretStoreSeed=$secretSeed
        }
    }catch{
        $message=$_.Exception.Message
        try{
            if(Test-Path -LiteralPath $ownerPath -PathType Leaf){
                $owned=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'failed disposable OpenClaw owner record'
                if([string]$owned.sessionId -ceq $sessionId -and [int]$owned.ownerPid -eq $PID){[void](Remove-StreetPortableEphemeralOpenClawTree -LocalRoot $localRoot)}
            }
        }catch{}
        throw $message
    }
}

function Complete-StreetPortableEphemeralOpenClawSession {
    param([Parameter(Mandatory=$true)]$Session,[Parameter(Mandatory=$true)]$Manifest)
    $localRoot=[IO.Path]::GetFullPath([string]$Session.LocalRoot)
    $ownerPath=Join-Path $localRoot 'owner.json'
    if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){throw 'EPHEMERAL_OPENCLAW_OWNER_RECORD_MISSING'}
    $owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'disposable OpenClaw owner record'
    if([int]$owner.schemaVersion -notin @(2,3) -or [string]$owner.purpose -cne 'street-disposable-openclaw' -or [string]$owner.portableInstanceId -cne [string]$Manifest.portableInstanceId -or [string]$owner.sessionId -cne [string]$Session.SessionId){throw 'EPHEMERAL_OPENCLAW_COMPLETION_IDENTITY_MISMATCH'}
    [void](Remove-StreetPortableEphemeralOpenClawTree -LocalRoot $localRoot)
    return [pscustomobject]@{Completed=$true;SessionId=[string]$Session.SessionId;HostScratchRemoved=(-not (Test-Path -LiteralPath $localRoot));WorkBaseRetained=$true}
}

# Backward-compatible singular entrypoint used by older callers. It now scavenges
# all provably abandoned per-run leaves instead of inspecting one shared slot.
function Remove-StreetPortableAbandonedEphemeralOpenClawSession {
    param([Parameter(Mandatory=$true)]$Manifest,[switch]$DeferDeletion)
    $result=Remove-StreetPortableAbandonedEphemeralOpenClawSessions -Manifest $Manifest -DeferDeletion:$DeferDeletion
    return [pscustomobject]@{Removed=([int]$result.Removed -gt 0);Active=([int]$result.Active -gt 0);Detail=('removed='+[string]$result.Removed+'; active='+[string]$result.Active+'; preserved='+[string]$result.Preserved)}
}

function Clear-StreetPortableLegacyOpenClawTransientState {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    # v25.3 no longer executes OpenClaw with its environment rooted on the USB,
    # but older releases may have left transient files under OpenClawPortable.
    # Remove only the exact legacy temp directory contents; config, runtime,
    # provenance and any operator files elsewhere are never touched here.
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $environmentRoot=[IO.Path]::GetFullPath((Join-Path $portable 'OpenClawPortable'))
    $temp=[IO.Path]::GetFullPath((Join-Path $environmentRoot 'data\temp'))
    [void](Assert-StreetPathWithinRoot -Root $portable -Path $environmentRoot -Description 'legacy OpenClaw portable environment')
    [void](Assert-StreetPathWithinRoot -Root $environmentRoot -Path $temp -Description 'legacy OpenClaw portable temp')
    if(-not(Test-Path -LiteralPath $temp -PathType Container)){return [pscustomobject]@{Cleaned=$true;Removed=0;Temp=$temp}}
    [void](Assert-StreetNoReparsePointAncestors -Path $temp -Description 'legacy OpenClaw portable temp')
    $removed=0
    foreach($item in @(Get-ChildItem -LiteralPath $temp -Force -ErrorAction Stop)){
        if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('LEGACY_OPENCLAW_TEMP_REPARSE_REFUSED: '+$item.FullName)}
        if($item.PSIsContainer){
            [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $temp -Target $item.FullName -Description 'legacy OpenClaw temp cleanup')
            [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $temp -Target $item.FullName -Description 'legacy OpenClaw temp cleanup')
        }else{
            [void](Remove-StreetFileLongPathSafe -Path $item.FullName)
        }
        $removed++
    }
    if(@(Get-ChildItem -LiteralPath $temp -Force -ErrorAction Stop).Count -ne 0){throw ('LEGACY_OPENCLAW_TEMP_CLEANUP_FAILED: '+$temp)}
    return [pscustomobject]@{Cleaned=$true;Removed=$removed;Temp=$temp}
}

function Remove-StreetPortableLegacyShortHostRootIfEmpty {
    param([Parameter(Mandatory=$true)]$Manifest)
    $legacyRoot=Get-StreetPortableOpenClawF59LocalRoot -Manifest $Manifest
    if(Test-Path -LiteralPath $legacyRoot -PathType Container){
        [void](Assert-StreetNoReparsePointAncestors -Path $legacyRoot -Description 'legacy short OpenClaw host root')
        if(@(Get-ChildItem -LiteralPath $legacyRoot -Force -ErrorAction Stop).Count -eq 0){[IO.Directory]::Delete($legacyRoot,$false)}
    }
    return (-not(Test-Path -LiteralPath $legacyRoot))
}

function Remove-StreetPortableV254DisposableOpenClawResidue {
    param([Parameter(Mandatory=$true)]$Manifest)
    $userHome=[string]$env:USERPROFILE
    if([string]::IsNullOrWhiteSpace($userHome)){$userHome=[Environment]::GetFolderPath('UserProfile')}
    if([string]::IsNullOrWhiteSpace($userHome)){return [pscustomobject]@{Removed=$false;Detail='user profile unavailable'}}
    $legacyRoot=[IO.Path]::GetFullPath((Join-Path $userHome 'SA'))
    $legacyMarker=Join-Path $legacyRoot '.street-owned.json'
    $legacyLocal=Join-Path $legacyRoot 'O'
    $legacyOwnerPath=Join-Path $legacyLocal 'owner.json'
    if(-not(Test-Path -LiteralPath $legacyRoot -PathType Container)){return [pscustomobject]@{Removed=$false;Detail='legacy v25.4 short root absent'}}
    [void](Assert-StreetNoReparsePointAncestors -Path $legacyRoot -Description 'legacy v25.4 disposable OpenClaw root')
    $rootOwned=$false
    if(Test-Path -LiteralPath $legacyMarker -PathType Leaf){
        try{
            $rootOwner=Read-StreetJsonBounded -Path $legacyMarker -MaximumBytes 65536 -Description 'legacy v25.4 short-root owner marker'
            $rootOwned=([int]$rootOwner.schemaVersion -eq 1 -and [string]$rootOwner.purpose -ceq 'street-portable-short-host-root')
        }catch{$rootOwned=$false}
    }
    $sessionOwned=$false;$sessionOwner=$null
    if(Test-Path -LiteralPath $legacyOwnerPath -PathType Leaf){
        try{
            $sessionOwner=Read-StreetJsonBounded -Path $legacyOwnerPath -MaximumBytes 65536 -Description 'legacy v25.4 disposable OpenClaw owner record'
            $sessionOwned=([int]$sessionOwner.schemaVersion -eq 1 -and [string]$sessionOwner.purpose -ceq 'street-disposable-openclaw' -and [string]$sessionOwner.portableInstanceId -ceq [string]$Manifest.portableInstanceId)
        }catch{$sessionOwned=$false}
    }
    if(Test-Path -LiteralPath $legacyLocal -PathType Container){
        if(-not($rootOwned -or $sessionOwned)){return [pscustomobject]@{Removed=$false;Detail='legacy SA\\O exists without provable Street ownership; preserved'}}
        if($sessionOwned -and $null -ne $sessionOwner -and $null -ne $sessionOwner.PSObject.Properties['ownerPid'] -and $null -ne $sessionOwner.PSObject.Properties['ownerStartTicks']){
            $snap=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$sessionOwner.ownerPid)
            if([bool]$snap.Alive -and [int64]$snap.StartTicks -eq [int64]$sessionOwner.ownerStartTicks){throw 'LEGACY_V254_DISPOSABLE_OPENCLAW_STILL_ACTIVE'}
        }
        [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $legacyRoot -Target $legacyLocal -Description 'legacy v25.4 disposable OpenClaw cleanup')
        [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $legacyRoot -Target $legacyLocal -Description 'legacy v25.4 disposable OpenClaw cleanup')
        if(Test-Path -LiteralPath $legacyLocal){throw ('LEGACY_V254_DISPOSABLE_OPENCLAW_DELETE_FAILED: '+$legacyLocal)}
    }
    if($rootOwned -and (Test-Path -LiteralPath $legacyMarker -PathType Leaf)){Remove-Item -LiteralPath $legacyMarker -Force -ErrorAction Stop}
    if(Test-Path -LiteralPath $legacyRoot -PathType Container){
        $remaining=@(Get-ChildItem -LiteralPath $legacyRoot -Force -ErrorAction Stop)
        if($remaining.Count -eq 0){[IO.Directory]::Delete($legacyRoot,$false)}
    }
    return [pscustomobject]@{Removed=$true;Detail='retired v25.4 SA\\O disposable state cleaned when Street ownership was proven'}
}

function Remove-StreetPortableV256SadvResidue {
    param([Parameter(Mandatory=$true)]$Manifest)
    $userHome=[string]$env:USERPROFILE
    if([string]::IsNullOrWhiteSpace($userHome)){$userHome=[Environment]::GetFolderPath('UserProfile')}
    if([string]::IsNullOrWhiteSpace($userHome)){return [pscustomobject]@{Removed=$false;Owned=$false;Detail='user profile unavailable'}}
    $legacyRoot=[IO.Path]::GetFullPath((Join-Path $userHome 'SADV'))
    $legacyMarker=Join-Path $legacyRoot '.street-owned.json'
    $legacyLocal=Join-Path $legacyRoot 'O'
    $legacyOwnerPath=Join-Path $legacyLocal 'owner.json'
    if(-not(Test-Path -LiteralPath $legacyRoot -PathType Container)){return [pscustomobject]@{Removed=$false;Owned=$false;Detail='retired SADV root absent'}}
    [void](Assert-StreetNoReparsePointAncestors -Path $legacyRoot -Description 'retired SADV disposable OpenClaw root')
    $rootOwned=$false;$sessionOwned=$false;$sessionOwner=$null
    if(Test-Path -LiteralPath $legacyMarker -PathType Leaf){
        try{$rootOwner=Read-StreetJsonBounded -Path $legacyMarker -MaximumBytes 65536 -Description 'retired SADV root owner';$rootOwned=([int]$rootOwner.schemaVersion -eq 1 -and [string]$rootOwner.purpose -ceq 'street-portable-short-host-root')}catch{}
    }
    if(Test-Path -LiteralPath $legacyOwnerPath -PathType Leaf){
        try{$sessionOwner=Read-StreetJsonBounded -Path $legacyOwnerPath -MaximumBytes 65536 -Description 'retired SADV session owner';$sessionOwned=([int]$sessionOwner.schemaVersion -in @(1,2) -and [string]$sessionOwner.purpose -ceq 'street-disposable-openclaw' -and [string]$sessionOwner.portableInstanceId -ceq [string]$Manifest.portableInstanceId)}catch{}
    }
    if(-not($rootOwned -or $sessionOwned)){return [pscustomobject]@{Removed=$false;Owned=$false;Detail='retired SADV exists without provable Street ownership; preserved and ignored by current runtime'}}
    if($sessionOwned -and $null -ne $sessionOwner -and $null -ne $sessionOwner.PSObject.Properties['ownerPid'] -and $null -ne $sessionOwner.PSObject.Properties['ownerStartTicks']){
        $snap=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$sessionOwner.ownerPid)
        if([bool]$snap.Alive -and [int64]$snap.StartTicks -eq [int64]$sessionOwner.ownerStartTicks){throw 'RETIRED_SADV_DISPOSABLE_OPENCLAW_STILL_ACTIVE'}
    }
    if(Test-Path -LiteralPath $legacyLocal -PathType Container){
        [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $legacyRoot -Target $legacyLocal -Description 'retired SADV disposable OpenClaw cleanup')
        [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $legacyRoot -Target $legacyLocal -Description 'retired SADV disposable OpenClaw cleanup')
    }
    if($rootOwned -and (Test-Path -LiteralPath $legacyMarker -PathType Leaf)){Remove-Item -LiteralPath $legacyMarker -Force -ErrorAction Stop}
    if(Test-Path -LiteralPath $legacyRoot -PathType Container){
        $remaining=@(Get-ChildItem -LiteralPath $legacyRoot -Force -ErrorAction Stop)
        if($remaining.Count -eq 0){[IO.Directory]::Delete($legacyRoot,$false)}
    }
    return [pscustomobject]@{Removed=$true;Owned=$true;Detail='retired SADV state cleaned after Street ownership was proven'}
}

function Resolve-StreetPortableLegacyOpenClawCacheForDisposableMode {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    # v25.3+ supersedes legacy whole-state OpenClaw caches. Preserve only their config
    # seed for forensic/manual recovery, then remove the dead same-host cache. Street
    # knowledge is not stored here and is therefore never discarded by this migration.
    # v25.9 uses LocalAppData\StreetAdvisoryAI\work\O for current disposable
    # state. Retired SA/SADV roots are cleanup-only and can never block current startup.
    [void](Remove-StreetPortableAbandonedEphemeralOpenClawSession -Manifest $Manifest -DeferDeletion)
    [void](Remove-StreetPortableV254DisposableOpenClawResidue -Manifest $Manifest)
    [void](Remove-StreetPortableV256SadvResidue -Manifest $Manifest)
    [void](Clear-StreetPortableLegacyOpenClawTransientState -PortableRoot $PortableRoot)
    [void](Remove-StreetPortableLegacyShortHostRootIfEmpty -Manifest $Manifest)
    $active=Read-StreetPortableOpenClawLocalActiveMarker -PortableRoot $PortableRoot
    if($null -eq $active){
        [void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $PortableRoot -Manifest $Manifest)
        [void](Remove-StreetPortableAbandonedOpenClawCaches -PortableRoot $PortableRoot -Manifest $Manifest)
        [void](Remove-StreetPortableLegacyShortHostRootIfEmpty -Manifest $Manifest)
        return [pscustomobject]@{Resolved=$true;LegacyCachePresent=$false;Detail='No legacy whole-state OpenClaw cache marker exists.'}
    }
    if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'LEGACY_OPENCLAW_CACHE_IDENTITY_MISMATCH'}
    $activePath=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $PortableRoot
    if([string]$active.hostName -cne [Environment]::MachineName){
        # A cache on another computer is no longer authority in v25.3. Remove only the
        # USB marker; that other computer can scavenge its own host-local cache later.
        Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
        [void](Remove-StreetPortableLegacyShortHostRootIfEmpty -Manifest $Manifest)
        return [pscustomobject]@{Resolved=$true;LegacyCachePresent=$true;Detail=('Superseded legacy cache marker from prior host '+[string]$active.hostName+'; no host data was copied.')}
    }
    $owner=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$active.ownerPid)
    if([bool]$owner.Alive -and [int64]$owner.StartTicks -eq [int64]$active.ownerStartTicks){throw 'LEGACY_OPENCLAW_CACHE_STILL_ACTIVE'}
    $localRoot=[IO.Path]::GetFullPath([string]$active.localRoot)
    [void](Assert-StreetPortableOpenClawLocalCacheIdentity -Manifest $Manifest -LocalRoot $localRoot -SessionId ([string]$active.sessionId) -RequireOwnerRecord)
    $stateRoot=[IO.Path]::GetFullPath([string]$active.openClawRoot)
    [void](Assert-StreetPathWithinRoot -Root $localRoot -Path $stateRoot -Description 'legacy OpenClaw state')

    $backupRoot=Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'OpenClawBackup\LegacyConfig'
    New-Item -ItemType Directory -Path $backupRoot -Force -ErrorAction Stop|Out-Null
    $leaf=(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+([string]$active.sessionId).Substring(0,[Math]::Min(8,([string]$active.sessionId).Length))
    $backupDir=Join-Path $backupRoot $leaf;New-Item -ItemType Directory -Path $backupDir -ErrorAction Stop|Out-Null
    $sourceConfig=Join-Path $stateRoot 'openclaw.json'
    $backupConfig=Join-Path $backupDir 'openclaw.json'
    if(Test-Path -LiteralPath $sourceConfig -PathType Leaf){
        Write-StreetBytesAtomic -Path $backupConfig -Bytes ([IO.File]::ReadAllBytes($sourceConfig))
        if((Get-StreetPortableFileSha256 -Path $backupConfig) -cne (Get-StreetPortableFileSha256 -Path $sourceConfig)){throw 'LEGACY_OPENCLAW_CONFIG_BACKUP_HASH_MISMATCH'}
    }
    Write-StreetJsonAtomic -Path (Join-Path $backupDir 'MIGRATION.json') -Object ([pscustomobject][ordered]@{schemaVersion=1;migratedAt=(Get-Date).ToString('o');portableInstanceId=[string]$Manifest.portableInstanceId;sessionId=[string]$active.sessionId;policy='v25.3-disposable-openclaw';streetMemoryPreserved=$true;legacyOpenClawStateDiscarded=$true}) -Depth 6 -Durable
    [void](Remove-StreetPortableOpenClawLocalCacheTreeNoFollow -LocalRoot $localRoot -Description 'v25.3 superseded legacy OpenClaw cache')
    if(Test-Path -LiteralPath $localRoot){throw 'LEGACY_OPENCLAW_CACHE_DELETE_FAILED'}
    Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
    [void](Remove-StreetPortableLegacyShortHostRootIfEmpty -Manifest $Manifest)
    return [pscustomobject]@{Resolved=$true;LegacyCachePresent=$true;Backup=$backupDir;Detail='Legacy whole-state OpenClaw cache superseded; config-only recovery copy preserved, cache deleted, Street memory untouched.'}
}
