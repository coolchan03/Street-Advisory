# Portable sessions own foreground processes, never installed host services.

function Read-StreetPortableJsonBounded {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [ValidateRange(1,10485760)][int64]$MaximumBytes=262144,
        [string]$Description='portable JSON record'
    )
    # Safeguard: this helper also protects early bootstrap reads before every shared library is guaranteed loaded.
    if(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue){
        return (Read-StreetJsonBounded -Path $Path -MaximumBytes $MaximumBytes -Description $Description)
    }
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ($Description+' does not exist: '+$Path)}
    $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if([int64]$item.Length -gt [int64]$MaximumBytes){throw ($Description+' exceeds '+[string]$MaximumBytes+' bytes: '+$Path)}
    try{return ([IO.File]::ReadAllText($Path,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop)}
    catch{throw ($Description+' is invalid JSON: '+$Path+' | '+$_.Exception.Message)}
}

# F145: transient removable-volume enumeration and Win32 handle exhaustion must
# not appear as permanent device removal. Read actual bytes again after a bounded
# delay; never trust old identity bytes or bypass any token/PID comparison.
function Read-StreetPortableIdentityJsonRetried {
    param([Parameter(Mandatory=$true)][string]$Path,[int64]$MaximumBytes=262144,[string]$Description='portable identity')
    for($attempt=1;$attempt -le 10;$attempt++){
        try{return (Read-StreetPortableJsonBounded -Path $Path -MaximumBytes $MaximumBytes -Description $Description)}
        catch{
            $detail=[string]$_.Exception.Message
            if($detail -match '(?i)invalid JSON|exceeds [0-9]+ bytes'){throw}
            if($attempt -ge 10){throw}
            Start-Sleep -Milliseconds ([Math]::Min(3500,250*$attempt*$attempt))
        }
    }
}

function Assert-StreetPortableMediaIdentity {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$PortableInstanceId
    )
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $manifestPath=Join-Path $root 'portable-runtime.json'
    try{$manifest=Read-StreetPortableIdentityJsonRetried -Path $manifestPath -MaximumBytes 262144 -Description 'portable runtime identity manifest'}
    catch{throw ('PORTABLE_MEDIA_DISCONNECTED_OR_CHANGED: portable identity manifest could not be read after bounded retries at '+$root+'. '+$_.Exception.Message)}
    $currentId=[string]$manifest.portableInstanceId
    if([string]::IsNullOrWhiteSpace($currentId) -or $currentId -cne $PortableInstanceId){
        throw ('PORTABLE_MEDIA_DISCONNECTED_OR_CHANGED: expected portableInstanceId '+$PortableInstanceId+' but found '+$currentId+'.')
    }
    # F111: portableInstanceId alone is copyable. During an active launcher, also
    # require the exact per-launch controller token that was durably written on this
    # mounted appliance. Workers inherit the expected token via the environment.
    $expectedLaunchToken=[string]$env:STREET_ADVISORY_PORTABLE_LAUNCH_TOKEN
    if(-not[string]::IsNullOrWhiteSpace($expectedLaunchToken)){
        $lockPath=Join-Path $root '.portable-runtime\portable-launcher.lock.json'
        try{$lock=Read-StreetPortableIdentityJsonRetried -Path $lockPath -MaximumBytes 65536 -Description 'portable launcher continuity lock'}
        catch{throw ('PORTABLE_MEDIA_SESSION_CONTINUITY_LOST: launcher continuity lock could not be read after bounded retries. '+$_.Exception.Message)}
        if([int]$lock.schemaVersion -ne 2 -or [string]$lock.mode -cne 'portable-launcher' -or [string]$lock.token -cne $expectedLaunchToken){
            throw 'PORTABLE_MEDIA_SESSION_CONTINUITY_LOST: launcher lock token no longer matches this running portable session.'
        }
        $expectedLaunchPid=0
        if([int]::TryParse([string]$env:STREET_ADVISORY_PORTABLE_LAUNCH_PID,[ref]$expectedLaunchPid) -and $expectedLaunchPid -gt 0 -and [int]$lock.pid -ne $expectedLaunchPid){
            throw 'PORTABLE_MEDIA_SESSION_CONTINUITY_LOST: launcher lock PID no longer matches this running portable session.'
        }
    }
    return $true
}

function Invoke-StreetPortableTaskkillBounded {
    param(
        [Parameter(Mandatory=$true)][int]$ProcessId,
        [int]$TimeoutMilliseconds=5000
    )
    $taskkill=Join-Path $env:SystemRoot 'System32\taskkill.exe'
    if(-not(Test-Path -LiteralPath $taskkill -PathType Leaf)){return $false}
    $proc=$null
    try{
        $proc=Start-Process -FilePath $taskkill -ArgumentList ('/PID '+[string]$ProcessId+' /T /F') -PassThru -WindowStyle Hidden -ErrorAction Stop
        if(-not $proc.WaitForExit($TimeoutMilliseconds)){
            try{$proc.Kill()}catch{}
            return $false
        }
        return ([int]$proc.ExitCode -eq 0)
    }catch{
        return $false
    }finally{
        if($null -ne $proc){try{$proc.Dispose()}catch{}}
    }
}

function Stop-StreetPortableOwnedProcess {
    param([Parameter(Mandatory=$true)]$Record)
    $ownedPid=[int]$Record.pid
    if($ownedPid -le 0 -or $ownedPid -eq $PID){throw 'Invalid owned process identity.'}
    $identity=Get-StreetProcessIdentitySnapshot -ProcessId $ownedPid
    if(-not [bool]$identity.Alive){return}
    $actualTicks=[int64]$identity.StartTicks
    if($actualTicks -ne [int64]$Record.startTicks){throw 'PID was reused; refusing to terminate a different process.'}
    if(-not(Get-Command Stop-StreetOwnedProcessTree -CommandType Function -ErrorAction SilentlyContinue)){throw 'Identity-safe owned process tree cleanup helper is unavailable.'}
    $stopped=Stop-StreetOwnedProcessTree -ProcessId $ownedPid -ProcessStartUtc ([string]$identity.StartUtc) -GraceMilliseconds 1500
    # Preserve the older 10-second verified-identity observation window after the
    # hardened shared tree terminator. Some Windows processes release their final
    # handles slightly after the root disappears; PID reuse still counts as success
    # for the original owned identity and never authorizes killing the replacement.
    $deadline=(Get-Date).AddSeconds(10)
    do{
        $after=Get-StreetProcessIdentitySnapshot -ProcessId $ownedPid
        if(-not[bool]$after.Alive){return}
        if([int64]$after.StartTicks -ne [int64]$Record.startTicks){return}
        Start-Sleep -Milliseconds 250
    }while((Get-Date) -lt $deadline)
    throw ('Owned process remains alive after identity-safe cleanup. '+[string]$stopped.Detail)
}

function Test-StreetPortableSessionTransientRelativePath {
    param([Parameter(Mandatory=$true)][string]$RelativePath,[Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Kind)
    $normalized=([string]$RelativePath).Replace('\','/').Trim('/')
    if([string]::IsNullOrWhiteSpace($normalized)){return $true}
    $segments=@($normalized -split '/')
    foreach($segment in $segments){
        $name=([string]$segment).ToLowerInvariant()
        if($Kind -eq 'street' -and $name -in @('dashboard','runtime','tmp','temp')){return $true}
        if($Kind -eq 'openclaw' -and $name -in @('logs','log','tmp','temp','cache','caches','runtime','sessions','node_modules','npm','plugin-skills')){return $true}
    }
    $leaf=([string]$segments[$segments.Count-1]).ToLowerInvariant()
    if($Kind -eq 'street' -and $leaf -in @('unattended.lock.json','stop-unattended.txt')){return $true}
    if($leaf -match '(?i)\.(pid|lock|sock)$' -or $leaf -match '(^|\.)lock(\.json)?$'){return $true}
    return $false
}

function Test-StreetPortableSessionNoRebaseRelativePath {
    param([Parameter(Mandatory=$true)][string]$RelativePath,[Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Kind)
    $normalized=([string]$RelativePath).Replace('\','/').Trim('/').ToLowerInvariant()
    if($Kind -eq 'street' -and ($normalized -eq 'learning/knowledge/imports' -or $normalized.StartsWith('learning/knowledge/imports/'))){return $true}
    return $false
}

function Copy-StreetPortableSessionTree {
    param(
        [Parameter(Mandatory=$true)][string]$Source,
        [Parameter(Mandatory=$true)][string]$Destination,
        [Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Kind,
        [switch]$ShowProgress
    )
    $sourceFull=[IO.Path]::GetFullPath($Source).TrimEnd([char[]]@('\','/'))
    $destinationFull=[IO.Path]::GetFullPath($Destination).TrimEnd([char[]]@('\','/'))
    if(-not(Test-Path -LiteralPath $sourceFull -PathType Container)){throw ('Portable mutable-state source is missing: '+$sourceFull)}
    [void](Assert-StreetNoReparsePointAncestors -Path $sourceFull -Description 'portable mutable-state source')
    if(Test-Path -LiteralPath $destinationFull){$existing=@(Get-ChildItem -LiteralPath $destinationFull -Force -ErrorAction Stop);if($existing.Count -gt 0){throw ('Portable mutable-state destination is not empty: '+$destinationFull)}}
    New-Item -ItemType Directory -Path $destinationFull -Force|Out-Null
    $label=if($Kind -eq 'street'){'Street state'}else{'OpenClaw state'}
    $clock=[Diagnostics.Stopwatch]::StartNew();$lastProgressSeconds=0.0;$copied=0
    if($ShowProgress){Write-Host ('Portable startup: staging '+$label+' from USB to local working state...') -ForegroundColor Cyan}
    $queue=New-Object 'System.Collections.Generic.Queue[string]';$queue.Enqueue($sourceFull)
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        foreach($item in @(Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)){
            $relative=$item.FullName.Substring($sourceFull.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
            if(Test-StreetPortableSessionTransientRelativePath -RelativePath $relative -Kind $Kind){continue}
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Portable mutable state contains a reparse point: '+$item.FullName)}
            if($item.PSIsContainer){$queue.Enqueue([string]$item.FullName);continue}
            $target=Join-Path $destinationFull ($relative.Replace('/',[IO.Path]::DirectorySeparatorChar))
            $parent=Split-Path -Parent $target;if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
            Copy-Item -LiteralPath $item.FullName -Destination $target -Force
            $copied++
            if($ShowProgress -and (($copied % 250) -eq 0 -or ($clock.Elapsed.TotalSeconds-$lastProgressSeconds) -ge 15)){
                $lastProgressSeconds=$clock.Elapsed.TotalSeconds
                Write-Host ('Portable startup: staging '+$label+' | '+[string]$copied+' files copied | Elapsed '+$clock.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor DarkCyan
            }
        }
    }
    $clock.Stop()
    if($ShowProgress){Write-Host ('Portable startup: staging '+$label+' complete | '+[string]$copied+' files copied | Elapsed '+$clock.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor Green}
}

function Rebase-StreetPortableSessionTree {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$SourceRoot,
        [Parameter(Mandatory=$true)][string]$DestinationRoot,
        [Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Kind,
        [switch]$ShowProgress
    )
    $rootFull=[IO.Path]::GetFullPath($Root)
    if(-not(Test-Path -LiteralPath $rootFull -PathType Container)){return 0}
    $label=if($Kind -eq 'street'){'Street state'}else{'OpenClaw state'}
    $clock=[Diagnostics.Stopwatch]::StartNew();$lastProgressSeconds=0.0;$scanned=0;$changed=0
    if($ShowProgress){Write-Host ('Portable startup: rebasing '+$label+' paths for local working state...') -ForegroundColor Cyan}
    foreach($file in @(Get-ChildItem -LiteralPath $rootFull -File -Force -Recurse -ErrorAction Stop)){
        $scanned++
        if($ShowProgress -and (($scanned % 250) -eq 0 -or ($clock.Elapsed.TotalSeconds-$lastProgressSeconds) -ge 15)){
            $lastProgressSeconds=$clock.Elapsed.TotalSeconds
            Write-Host ('Portable startup: rebasing '+$label+' | '+[string]$scanned+' files scanned | '+[string]$changed+' changed | Elapsed '+$clock.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor DarkCyan
        }
        $relative=$file.FullName.Substring($rootFull.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
        if(Test-StreetPortableSessionTransientRelativePath -RelativePath $relative -Kind $Kind){continue}
        if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Portable mutable state contains a reparse point: '+$file.FullName)}
        # Knowledge-transfer import archives are validated historical bundles. Preserve
        # them byte-for-byte in the local session and commit, but never path-rebase
        # their archived JSON. Besides protecting bundle integrity, this avoids creating
        # long atomic temp siblings under hash-heavy imports/<bundle>/artifacts paths.
        if(Test-StreetPortableSessionNoRebaseRelativePath -RelativePath $relative -Kind $Kind){continue}
        if([IO.Path]::GetExtension($file.FullName) -ine '.json'){continue}
        $temp=New-StreetAtomicSiblingPath -TargetPath $file.FullName
        try{
            Convert-StreetPortableSyncFileForDestination -SourcePath $file.FullName -DestinationTempPath $temp -SourceRoot $SourceRoot -DestinationRoot $DestinationRoot
            $oldHash=([string](Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash).ToLowerInvariant()
            $newHash=([string](Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash).ToLowerInvariant()
            if($oldHash -ne $newHash){Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $file.FullName;$changed++}
        }finally{Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
    }
    $clock.Stop()
    if($ShowProgress){Write-Host ('Portable startup: rebasing '+$label+' complete | '+[string]$scanned+' files scanned | '+[string]$changed+' changed | Elapsed '+$clock.Elapsed.ToString('hh\:mm\:ss')) -ForegroundColor Green}
    return $changed
}

function Get-StreetPortableHybridCoordinationRoot {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath([IO.Path]::Combine([IO.Path]::GetFullPath($PortableRoot),'.portable-runtime'))
    New-Item -ItemType Directory -Path $root -Force|Out-Null
    [void](Assert-StreetNoReparsePointAncestors -Path $root -Description 'portable coordination root')
    return $root
}

function Get-StreetPortableHostTempOwnerPath {
    param([Parameter(Mandatory=$true)][string]$Root)
    return [IO.Path]::GetFullPath([IO.Path]::Combine([IO.Path]::GetFullPath($Root),'.street-portable-temp.json'))
}


function Remove-StreetPortableAbandonedOneClickTempSessions {
    param([Parameter(Mandatory=$true)][string]$BaseTempPath)
    $base=[IO.Path]::GetFullPath($BaseTempPath)
    if(-not(Test-Path -LiteralPath $base -PathType Container)){return 0}
    [void](Assert-StreetNoReparsePointAncestors -Path $base -Description 'one-click host temp parent')
    $cutoff=[DateTime]::UtcNow.AddHours(-2)
    $removed=0
    foreach($dir in @(Get-ChildItem -LiteralPath $base -Directory -Filter 'StreetAdvisory-OneClick-*' -Force -ErrorAction SilentlyContinue)){
        $candidate=[IO.Path]::GetFullPath([string]$dir.FullName)
        $leaf=Split-Path -Leaf $candidate
        if($leaf -notmatch '^StreetAdvisory-OneClick-[0-9]+-[0-9]+$'){continue}
        # A live concurrent one-click launcher may legitimately own a fresh directory.
        # Only stale exact-marker directories are eligible for next-launch scavenging.
        if($dir.LastWriteTimeUtc -gt $cutoff){continue}
        [void](Assert-StreetPathWithinRoot -Root $base -Path $candidate -Description 'abandoned one-click temp directory')
        [void](Assert-StreetNoReparsePointAncestors -Path $candidate -Description 'abandoned one-click temp directory')
        $marker=Join-Path $candidate '.street-oneclick-temp'
        if(-not(Test-Path -LiteralPath $marker -PathType Leaf)){continue}
        try{$markerText=[System.IO.File]::ReadAllText($marker,[System.Text.Encoding]::UTF8).Trim()}catch{continue}
        if($markerText -cne 'Street Advisory one-click owned scratch'){continue}
        [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $base -Target $candidate -Description 'abandoned one-click temp directory')
        if(Test-Path -LiteralPath $candidate){throw ('PORTABLE_ONECLICK_TEMP_DELETE_FAILED: '+$candidate)}
        $removed++
    }
    return $removed
}

function Remove-StreetPortableAbandonedHostTempSessions {
    param(
        [Parameter(Mandatory=$true)]$Manifest,
        [string]$BaseTempPath=''
    )
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest has an invalid portableInstanceId.'}
    $base=if(-not[string]::IsNullOrWhiteSpace($BaseTempPath)){[IO.Path]::GetFullPath($BaseTempPath)}else{[IO.Path]::GetFullPath([IO.Path]::GetTempPath())}
    if(-not(Test-Path -LiteralPath $base -PathType Container)){return 0}
    [void](Assert-StreetNoReparsePointAncestors -Path $base -Description 'portable host temp parent')
    $removed=0
    foreach($dir in @(Get-ChildItem -LiteralPath $base -Directory -Filter 'StreetAdvisoryPortable-*' -Force -ErrorAction SilentlyContinue)){
        $candidate=[IO.Path]::GetFullPath([string]$dir.FullName)
        $leaf=Split-Path -Leaf $candidate
        if($leaf -notmatch '^StreetAdvisoryPortable-[0-9a-fA-F]{32}$'){continue}
        [void](Assert-StreetPathWithinRoot -Root $base -Path $candidate -Description 'abandoned portable host temp session')
        [void](Assert-StreetNoReparsePointAncestors -Path $candidate -Description 'abandoned portable host temp session')
        $ownerPath=Get-StreetPortableHostTempOwnerPath -Root $candidate
        if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){
            # Safeguard: an ownerless exact-name directory may be removed only when it is empty.
            # Non-empty ownerless state is ambiguous and is retained rather than guessed.
            if(@(Get-ChildItem -LiteralPath $candidate -Force -ErrorAction Stop).Count -eq 0){[IO.Directory]::Delete($candidate,$false);$removed++}
            continue
        }
        try{$owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'portable host temp owner record'}catch{continue}
        $sid=[string]$owner.sessionId
        if([string]$owner.portableInstanceId -cne $instanceId -or [string]$owner.hostName -cne [Environment]::MachineName -or $sid -notmatch '^[0-9a-fA-F]{32}$'){continue}
        if($leaf.ToLowerInvariant() -cne ('streetadvisoryportable-'+$sid.ToLowerInvariant())){continue}
        # Safeguard: corrupt or partial owner metadata is ambiguous recovery evidence.
        # Never coerce a missing/non-numeric PID or start tick into a process identity.
        if($null -eq $owner.PSObject.Properties['ownerPid'] -or $null -eq $owner.PSObject.Properties['ownerStartTicks']){continue}
        $ownerPid=0;$ownerStartTicks=[int64]0
        if(-not[int]::TryParse([string]$owner.ownerPid,[ref]$ownerPid) -or $ownerPid -le 0){continue}
        if(-not[int64]::TryParse([string]$owner.ownerStartTicks,[ref]$ownerStartTicks) -or $ownerStartTicks -le 0){continue}
        $live=Get-StreetProcessIdentitySnapshot -ProcessId $ownerPid
        if([bool]$live.Alive -and [int64]$live.StartTicks -eq $ownerStartTicks){continue}
        [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $base -Target $candidate -Description 'abandoned portable host temp session')
        if(Test-Path -LiteralPath $candidate){throw ('PORTABLE_HOST_TEMP_DELETE_FAILED: abandoned temp session remains: '+$candidate)}
        $removed++
    }
    return $removed
}

function Remove-StreetPortableAbandonedShortHostTempSessions {
    param([Parameter(Mandatory=$true)]$Manifest)
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest has an invalid portableInstanceId.'}
    $removed=0;$preserved=0;$active=0
    $localApp=[string]$env:LOCALAPPDATA
    if([string]::IsNullOrWhiteSpace($localApp)){$localApp=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)}
    if(-not[string]::IsNullOrWhiteSpace($localApp)){
        $base=[IO.Path]::GetFullPath((Join-Path $localApp 'StreetAdvisoryAI\work\T'))
        if(Test-Path -LiteralPath $base -PathType Container){
            [void](Assert-StreetNoReparsePointAncestors -Path $base -Description 'portable current host temp base')
            foreach($dir in @(Get-ChildItem -LiteralPath $base -Directory -Force -ErrorAction SilentlyContinue)){
                $candidate=[IO.Path]::GetFullPath([string]$dir.FullName);$leaf=Split-Path -Leaf $candidate
                if($leaf -notmatch '^t-[0-9a-fA-F]{8}$'){continue}
                $ownerPath=Get-StreetPortableHostTempOwnerPath -Root $candidate
                if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){
                    if(@(Get-ChildItem -LiteralPath $candidate -Force -ErrorAction Stop).Count -eq 0){[IO.Directory]::Delete($candidate,$false);$removed++}else{$preserved++}
                    continue
                }
                $owner=$null
                try{$owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'current portable host temp owner record'}catch{$preserved++;continue}
                $pidValue=0;$ticks=[int64]0
                if([string]$owner.portableInstanceId -cne $instanceId -or [string]$owner.hostName -cne [Environment]::MachineName -or -not[int]::TryParse([string]$owner.ownerPid,[ref]$pidValue) -or -not[int64]::TryParse([string]$owner.ownerStartTicks,[ref]$ticks)){$preserved++;continue}
                $live=Get-StreetProcessIdentitySnapshot -ProcessId $pidValue
                if([bool]$live.Alive -and [int64]$live.StartTicks -eq $ticks){$active++;continue}
                [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $base -Target $candidate -Description 'abandoned current portable host temp session');$removed++
            }
        }
    }
    # P-only mode must never inspect legacy locations on the Windows host drive.
    # Current owned P: temp leaves were already checked above.
    if([string]$env:STREET_ADVISORY_P_ONLY -ceq '1'){return [pscustomobject]@{Removed=$removed;Active=$active;Preserved=$preserved}}
    # v25.3-v25.9 fixed slot compatibility. It is cleanup-only in v25.9.
    $userProfileRoot=[Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
    if(-not[string]::IsNullOrWhiteSpace($userProfileRoot)){
        $legacyBase=[IO.Path]::GetFullPath((Join-Path $userProfileRoot 'ST'))
        $legacyRoot=[IO.Path]::GetFullPath((Join-Path $legacyBase 'T'))
        if(Test-Path -LiteralPath $legacyRoot -PathType Container){
            [void](Assert-StreetNoReparsePointAncestors -Path $legacyRoot -Description 'legacy short portable host temp session')
            $ownerPath=Get-StreetPortableHostTempOwnerPath -Root $legacyRoot
            $canRemove=$false
            if(Test-Path -LiteralPath $ownerPath -PathType Leaf){
                try{
                    $owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'legacy short portable host temp owner record'
                    $pidValue=0;$ticks=[int64]0
                    if([string]$owner.portableInstanceId -ceq $instanceId -and [string]$owner.hostName -ceq [Environment]::MachineName -and [int]::TryParse([string]$owner.ownerPid,[ref]$pidValue) -and [int64]::TryParse([string]$owner.ownerStartTicks,[ref]$ticks)){
                        $live=Get-StreetProcessIdentitySnapshot -ProcessId $pidValue
                        if(-not([bool]$live.Alive -and [int64]$live.StartTicks -eq $ticks)){$canRemove=$true}else{$active++}
                    }
                }catch{$preserved++}
            }elseif(@(Get-ChildItem -LiteralPath $legacyRoot -Force -ErrorAction Stop).Count -eq 0){$canRemove=$true}else{$preserved++}
            if($canRemove){[void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $legacyBase -Target $legacyRoot -Description 'legacy short portable host temp cleanup');$removed++}
            if(Test-Path -LiteralPath $legacyBase -PathType Container){$remaining=@(Get-ChildItem -LiteralPath $legacyBase -Force -ErrorAction Stop);if($remaining.Count -eq 0){[IO.Directory]::Delete($legacyBase,$false)}}
        }
    }
    return [pscustomobject]@{Removed=$removed;Active=$active;Preserved=$preserved}
}

function Start-StreetPortableHostTempSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest has an invalid portableInstanceId.'}
    $originalTempWasSet=Test-Path Env:TEMP;$originalTmpWasSet=Test-Path Env:TMP
    $originalTemp=if($originalTempWasSet){[string]$env:TEMP}else{''};$originalTmp=if($originalTmpWasSet){[string]$env:TMP}else{''}
    $legacyBase=[IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    [void](Assert-StreetNoReparsePointAncestors -Path $legacyBase -Description 'legacy portable host temp parent')
    [void](Remove-StreetPortableAbandonedOneClickTempSessions -BaseTempPath $legacyBase)
    [void](Remove-StreetPortableAbandonedHostTempSessions -Manifest $Manifest -BaseTempPath $legacyBase)
    [void](Remove-StreetPortableAbandonedShortHostTempSessions -Manifest $Manifest)

    $localApp=[string]$env:LOCALAPPDATA
    if([string]::IsNullOrWhiteSpace($localApp)){$localApp=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)}
    if([string]::IsNullOrWhiteSpace($localApp)){throw 'PORTABLE_HOST_TEMP_LOCALAPPDATA_UNAVAILABLE'}
    $base=[IO.Path]::GetFullPath((Join-Path $localApp 'StreetAdvisoryAI\work\T'))
    # F111: the disposable OpenClaw/TEMP design depends on host-local scratch. Prove
    # that the host volume is local, ready, has path headroom, and has enough reserve
    # before a session is created so a full C: drive cannot fail halfway through boot.
    $hostScratchDriveRoot=[IO.Path]::GetPathRoot($base)
    $hostScratchDrive=$null
    try{$hostScratchDrive=New-Object IO.DriveInfo($hostScratchDriveRoot)}catch{throw ('PORTABLE_HOST_SCRATCH_UNAVAILABLE: '+$_.Exception.Message)}
    if(-not $hostScratchDrive.IsReady){throw 'PORTABLE_HOST_SCRATCH_UNAVAILABLE: LocalAppData drive is not ready.'}
    if($hostScratchDrive.DriveType -eq [IO.DriveType]::Network){throw 'PORTABLE_HOST_SCRATCH_NETWORK_UNSUPPORTED: LocalAppData must be on local storage for disposable OpenClaw/TEMP state.'}
    if($hostScratchDrive.DriveType -notin @([IO.DriveType]::Fixed,[IO.DriveType]::Removable)){throw ('PORTABLE_HOST_SCRATCH_DRIVE_UNSUPPORTED: '+[string]$hostScratchDrive.DriveType)}
    [int64]$hostScratchMinimumFreeBytes=1073741824
    [int64]$hostScratchWarningFreeBytes=4294967296
    if([int64]$hostScratchDrive.AvailableFreeSpace -lt $hostScratchMinimumFreeBytes){throw ('PORTABLE_HOST_SCRATCH_INSUFFICIENT_SPACE: required at least '+[string]$hostScratchMinimumFreeBytes+' bytes free on '+$hostScratchDriveRoot+'; available '+[string]$hostScratchDrive.AvailableFreeSpace+'.')}
    if($base.Length -gt 140){throw ('PORTABLE_HOST_SCRATCH_PATH_TOO_DEEP: '+$base+'. Use a Windows account with a shorter LocalAppData path for portable OpenClaw execution.')}
    if([int64]$hostScratchDrive.AvailableFreeSpace -lt $hostScratchWarningFreeBytes){Write-Warning ('HOST COMPATIBILITY: host scratch free space is low ('+('{0:N2}' -f ([double]$hostScratchDrive.AvailableFreeSpace/1GB))+' GiB). Portable local AI can start, but long sessions may exhaust C: scratch space.')}
    if(-not(Test-Path -LiteralPath $base -PathType Container)){New-Item -ItemType Directory -Path $base -Force -ErrorAction Stop|Out-Null}
    [void](Assert-StreetNoReparsePointAncestors -Path $base -Description 'portable current host temp parent')
    $sessionId='';$sessionRoot=''
    foreach($attempt in 1..8){
        $sessionId=[guid]::NewGuid().ToString('N');$sessionRoot=[IO.Path]::GetFullPath((Join-Path $base ('t-'+$sessionId.Substring(0,8))))
        if(-not(Test-Path -LiteralPath $sessionRoot)){break};$sessionId='';$sessionRoot=''
    }
    if([string]::IsNullOrWhiteSpace($sessionId)){throw 'PORTABLE_HOST_TEMP_SESSION_NAME_EXHAUSTED'}
    try{
        New-Item -ItemType Directory -Path $sessionRoot -ErrorAction Stop|Out-Null
        [void](Assert-StreetNoReparsePointAncestors -Path $sessionRoot -Description 'portable host temp session')
        $process=Get-StreetProcessIdentitySnapshot -ProcessId $PID
        if(-not[bool]$process.Alive){throw 'Could not establish launcher identity for portable host temp session.'}
        $record=[pscustomobject][ordered]@{schemaVersion=2;portableInstanceId=$instanceId;sessionId=$sessionId;hostName=[Environment]::MachineName;ownerPid=$PID;ownerStartTicks=[int64]$process.StartTicks;portableRoot=[IO.Path]::GetFullPath($PortableRoot);createdAt=(Get-Date).ToString('o')}
        Write-StreetJsonAtomic -Path (Get-StreetPortableHostTempOwnerPath -Root $sessionRoot) -Object $record -Depth 6 -Durable
        $env:TEMP=$sessionRoot;$env:TMP=$sessionRoot
        return [pscustomobject][ordered]@{SessionId=$sessionId;Root=$sessionRoot;Base=$base;OriginalTempWasSet=[bool]$originalTempWasSet;OriginalTemp=$originalTemp;OriginalTmpWasSet=[bool]$originalTmpWasSet;OriginalTmp=$originalTmp;PortableInstanceId=$instanceId}
    }catch{
        if(Test-Path -LiteralPath $sessionRoot -PathType Container){try{[void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $base -Target $sessionRoot -Description 'failed portable host temp setup')}catch{}}
        throw
    }
}

function Restore-StreetPortableHostTempEnvironment {
    param([Parameter(Mandatory=$true)]$Session)
    if([bool]$Session.OriginalTempWasSet){$env:TEMP=[string]$Session.OriginalTemp}else{Remove-Item Env:TEMP -ErrorAction SilentlyContinue}
    if([bool]$Session.OriginalTmpWasSet){$env:TMP=[string]$Session.OriginalTmp}else{Remove-Item Env:TMP -ErrorAction SilentlyContinue}
}

function Complete-StreetPortableHostTempSession {
    param([Parameter(Mandatory=$true)]$Manifest,[Parameter(Mandatory=$true)]$Session)
    $root=[IO.Path]::GetFullPath([string]$Session.Root);$base=[IO.Path]::GetFullPath([string]$Session.Base);$sid=[string]$Session.SessionId
    try{
        if($sid -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_HOST_TEMP_IDENTITY_MISMATCH: invalid session id.'}
        [void](Assert-StreetPathWithinRoot -Root $base -Path $root -Description 'portable host temp session cleanup')
        $leaf=(Split-Path -Leaf $root).ToLowerInvariant()
        if($leaf -notmatch '^t-[0-9a-f]{8}$'){throw 'PORTABLE_HOST_TEMP_IDENTITY_MISMATCH: temp leaf is not a v25.9 per-run session.'}
        if(Test-Path -LiteralPath $root -PathType Container){
            $ownerPath=Get-StreetPortableHostTempOwnerPath -Root $root
            if(-not(Test-Path -LiteralPath $ownerPath -PathType Leaf)){throw 'PORTABLE_HOST_TEMP_OWNER_MISSING: refusing ambiguous temp cleanup.'}
            $owner=Read-StreetJsonBounded -Path $ownerPath -MaximumBytes 65536 -Description 'portable host temp owner record'
            if([string]$owner.portableInstanceId -cne [string]$Manifest.portableInstanceId -or [string]$owner.sessionId -cne $sid -or [string]$owner.hostName -cne [Environment]::MachineName){throw 'PORTABLE_HOST_TEMP_IDENTITY_MISMATCH: owner record does not match this portable session.'}
            [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $base -Target $root -Description 'portable host temp session cleanup')
        }
        if(Test-Path -LiteralPath $root){throw ('PORTABLE_HOST_TEMP_DELETE_FAILED: '+$root)}
        return [pscustomobject]@{Completed=$true;Root=$root}
    }finally{Restore-StreetPortableHostTempEnvironment -Session $Session}
}

function Get-StreetPortableLocalSessionBase {
    param([Parameter(Mandatory=$true)]$Manifest,[switch]$Create)
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest has an invalid portableInstanceId.'}
    # F58 safeguard: use the writable user-profile root rather than AppData\Local and
    # a compact non-authoritative instance token. This removes path expansion from
    # deep OpenClaw archive names while the full portableInstanceId remains authoritative
    # in USB markers/owner records and all pre-existing roots remain recovery-compatible.
    $hostBase=''
    if(-not[string]::IsNullOrWhiteSpace([string]$env:USERPROFILE) -and [IO.Directory]::Exists([string]$env:USERPROFILE)){$hostBase=[string]$env:USERPROFILE}
    elseif(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){$hostBase=[string]$env:LOCALAPPDATA}
    else{$hostBase=[IO.Path]::GetTempPath()}
    $instanceToken=('i-'+$instanceId.ToLowerInvariant().Substring(0,8))
    $base=[IO.Path]::GetFullPath((Join-Path (Join-Path $hostBase 'SA') $instanceToken))
    # Safeguard: identity/path validation is read-only. F66 could create an empty SA\i-* host
    # directory merely by checking a compatibility root. Only the legacy hybrid session path
    # that truly needs this directory may request creation explicitly.
    if($Create){New-Item -ItemType Directory -Path $base -Force|Out-Null;[void](Assert-StreetNoReparsePointAncestors -Path $base -Description 'portable local session base')}
    return $base
}

function Get-StreetPortableF59OpenClawLocalSessionBase {
    param([Parameter(Mandatory=$true)]$Manifest)
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest has an invalid portableInstanceId.'}
    $hostBase=''
    if(-not[string]::IsNullOrWhiteSpace([string]$env:USERPROFILE) -and [IO.Directory]::Exists([string]$env:USERPROFILE)){$hostBase=[string]$env:USERPROFILE}
    elseif(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){$hostBase=[string]$env:LOCALAPPDATA}
    else{$hostBase=[IO.Path]::GetTempPath()}
    # Safeguard: F59+ OpenClaw uses one short per-user cache root. The path itself is
    # never ownership authority; Get-StreetPortableSession separately binds it to the
    # USB portableInstanceId, session record, launcher PID/start time, and recorded root.
    return [IO.Path]::GetFullPath([IO.Path]::Combine($hostBase,'SO'))
}

function Get-StreetPortableF57LocalSessionBase {
    param([Parameter(Mandatory=$true)]$Manifest)
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest has an invalid portableInstanceId.'}
    $hostBase=if(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[string]$env:LOCALAPPDATA}else{[IO.Path]::GetTempPath()}
    return [IO.Path]::GetFullPath((Join-Path (Join-Path $hostBase 'SA') $instanceId.ToLowerInvariant()))
}

function Get-StreetPortableLegacyLocalSessionBase {
    param([Parameter(Mandatory=$true)]$Manifest)
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Portable manifest has an invalid portableInstanceId.'}
    $hostBase=if(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[string]$env:LOCALAPPDATA}else{[IO.Path]::GetTempPath()}
    return [IO.Path]::GetFullPath((Join-Path (Join-Path $hostBase 'StreetAdvisoryPortableSessions') $instanceId.ToLowerInvariant()))
}

function Remove-StreetPortableAbandonedHybridStateSessions {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $protected=''
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $activePath=Join-Path $coord 'portable-session-active.json'
    if(Test-Path -LiteralPath $activePath -PathType Leaf){
        try{
            $active=Read-StreetPortableJsonBounded -Path $activePath -MaximumBytes 65536 -Description 'portable active hybrid session marker'
            if([string]$active.hostName -ceq [Environment]::MachineName -and -not[string]::IsNullOrWhiteSpace([string]$active.localRoot)){$protected=[IO.Path]::GetFullPath([string]$active.localRoot)}
        }catch{throw ('PORTABLE_ABANDONED_HYBRID_MARKER_INVALID: '+$_.Exception.Message)}
    }
    # F97: quarantine abandoned hybrid sessions under a deliberately compact
    # recovery path. The older descriptive path could push an isolated upgrade
    # rehearsal above the Windows 259-character file ceiling after the complete
    # StreetAdvisoryData tree was moved beneath it.
    $recoveryHost=if(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[IO.Path]::GetFullPath([string]$env:LOCALAPPDATA)}else{[IO.Path]::GetFullPath([IO.Path]::GetTempPath())}
    $recoveryBase=Join-Path $recoveryHost 'SA-RH'
    $instanceRecovery=Join-Path $recoveryBase ([string]$Manifest.portableInstanceId).ToLowerInvariant()
    $moved=0
    foreach($base in @((Get-StreetPortableLocalSessionBase -Manifest $Manifest),(Get-StreetPortableF57LocalSessionBase -Manifest $Manifest),(Get-StreetPortableLegacyLocalSessionBase -Manifest $Manifest))){
        if(-not(Test-Path -LiteralPath $base -PathType Container)){continue}
        [void](Assert-StreetNoReparsePointAncestors -Path $base -Description 'portable hybrid compatibility scratch root')
        foreach($dir in @(Get-ChildItem -LiteralPath $base -Directory -Force -ErrorAction Stop)){
            $sessionId=''
            if([string]$dir.Name -match '^s-([0-9a-fA-F]{32})$'){$sessionId=[string]$Matches[1]}
            elseif([string]$dir.Name -match '^session-([0-9a-fA-F]{32})$'){$sessionId=[string]$Matches[1]}
            else{continue}
            $candidate=[IO.Path]::GetFullPath([string]$dir.FullName)
            [void](Assert-StreetPathWithinRoot -Root $base -Path $candidate -Description 'portable abandoned hybrid session')
            if(-not[string]::IsNullOrWhiteSpace($protected) -and $candidate.Equals($protected,(Get-StreetPathComparison))){continue}
            if(($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('PORTABLE_ABANDONED_HYBRID_REPARSE_REFUSED: '+$candidate)}
            if(-not(Test-Path -LiteralPath $instanceRecovery -PathType Container)){New-Item -ItemType Directory -Path $instanceRecovery -Force -ErrorAction Stop|Out-Null}
            $destination=Join-Path $instanceRecovery ('h-'+$sessionId.Substring(0,16)+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
            Move-Item -LiteralPath $candidate -Destination $destination -Force -ErrorAction Stop
            $moved++
        }
        if(Test-Path -LiteralPath $base -PathType Container){
            $remaining=@(Get-ChildItem -LiteralPath $base -Force -ErrorAction Stop)
            if($remaining.Count -eq 0){Remove-Item -LiteralPath $base -Force -ErrorAction Stop}
        }
    }
    return $moved
}

function Assert-StreetPortableLocalSessionPath {
    param([Parameter(Mandatory=$true)]$Manifest,[Parameter(Mandatory=$true)][string]$Path)
    $candidate=[IO.Path]::GetFullPath($Path)
    # F59+ current OpenClaw cache root. This must be accepted by the gateway/dashboard
    # validator or Street rejects the exact cache path that its own cache module created.
    $f59OpenClawBase=Get-StreetPortableF59OpenClawLocalSessionBase -Manifest $Manifest
    try{[void](Assert-StreetPathWithinRoot -Root $f59OpenClawBase -Path $candidate);return $candidate}catch{}
    $currentBase=Get-StreetPortableLocalSessionBase -Manifest $Manifest
    try{[void](Assert-StreetPathWithinRoot -Root $currentBase -Path $candidate);return $candidate}catch{}
    # F58 compatibility: F12-F57 used AppData\Local\SA\<full instance id>.
    $f57Base=Get-StreetPortableF57LocalSessionBase -Manifest $Manifest
    try{[void](Assert-StreetPathWithinRoot -Root $f57Base -Path $candidate);return $candidate}catch{}
    $legacyBase=Get-StreetPortableLegacyLocalSessionBase -Manifest $Manifest
    try{[void](Assert-StreetPathWithinRoot -Root $legacyBase -Path $candidate);return $candidate}catch{}
    throw ('Portable local session path escaped the F59+ OpenClaw, F58 hybrid, F57-compatible, and legacy session roots: '+$candidate)
}

function Assert-StreetPortableHybridLocalSessionIdentity {
    param([Parameter(Mandatory=$true)]$Manifest,[Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$SessionId)
    if($SessionId -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_SESSION_LOCAL_PATH_IDENTITY_MISMATCH: invalid session id.'}
    $candidate=Assert-StreetPortableLocalSessionPath -Manifest $Manifest -Path $Path
    $expected=('s-'+$SessionId.ToLowerInvariant())
    $leaf=(Split-Path -Leaf $candidate).ToLowerInvariant()
    if($leaf -cne $expected){throw ('PORTABLE_SESSION_LOCAL_PATH_IDENTITY_MISMATCH: expected '+$expected+' but found '+$leaf+'.')}
    return $candidate
}

function Assert-StreetPortableUsbRuntimeSessionIdentity {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$SessionId
    )
    if($SessionId -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_USB_SESSION_IDENTITY_MISMATCH: invalid session id.'}
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $coord=Join-Path $portable '.portable-runtime'
    $candidate=[IO.Path]::GetFullPath($Path)
    [void](Assert-StreetPathWithinRoot -Root $coord -Path $candidate)
    [void](Assert-StreetNoReparsePointAncestors -Path $candidate -Description 'portable USB runtime session')
    $expected=('session-'+$SessionId.ToLowerInvariant())
    $leaf=(Split-Path -Leaf $candidate).ToLowerInvariant()
    if($leaf -cne $expected){throw ('PORTABLE_USB_SESSION_IDENTITY_MISMATCH: expected '+$expected+' but found '+$leaf+'.')}
    return $candidate
}

function Repair-StreetPortableInterruptedStateCommit {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $journalPath=Join-Path $coord 'portable-state-commit.json'
    if(-not(Test-Path -LiteralPath $journalPath -PathType Leaf)){return [pscustomobject]@{Recovered=$false}}
    $journal=Read-StreetPortableJsonBounded -Path $journalPath -MaximumBytes 262144 -Description 'portable state commit journal'
    if([int]$journal.schemaVersion -ne 1){throw 'PORTABLE_STATE_COMMIT_IDENTITY_MISMATCH: unsupported commit journal schema.'}
    if([string]$journal.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'Interrupted portable-state commit belongs to a different portable instance.'}
    $sessionId=[string]$journal.sessionId
    if($sessionId -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_STATE_COMMIT_IDENTITY_MISMATCH: invalid commit session id.'}
    $commitRoot=[IO.Path]::GetFullPath([string]$journal.commitRoot)
    [void](Assert-StreetPathWithinRoot -Root $coord -Path $commitRoot)
    $commitLeaf=Split-Path -Leaf $commitRoot
    if($commitLeaf -notmatch '^commit-[0-9a-fA-F]{32}$' -or $commitLeaf.ToLowerInvariant() -cne ('commit-'+$sessionId.ToLowerInvariant())){throw 'PORTABLE_STATE_COMMIT_IDENTITY_MISMATCH: commit directory does not match the journal session id.'}
    if(-not(Test-Path -LiteralPath $commitRoot -PathType Container)){throw 'Interrupted portable-state commit staging directory is missing; preserved master state was not guessed or overwritten.'}
    $pairs=@(
        [pscustomobject]@{Name='StreetAdvisoryData';Target=(Join-Path $portable 'StreetAdvisoryData');Next=(Join-Path $commitRoot 'next-StreetAdvisoryData');Previous=(Join-Path $commitRoot 'previous-StreetAdvisoryData')},
        [pscustomobject]@{Name='OpenClawState';Target=(Join-Path $portable 'OpenClawState');Next=(Join-Path $commitRoot 'next-OpenClawState');Previous=(Join-Path $commitRoot 'previous-OpenClawState')}
    )
    foreach($pair in $pairs){
        $targetExists=Test-Path -LiteralPath $pair.Target -PathType Container
        $nextExists=Test-Path -LiteralPath $pair.Next -PathType Container
        $previousExists=Test-Path -LiteralPath $pair.Previous -PathType Container
        if($targetExists -and $nextExists -and $previousExists){throw ('Ambiguous interrupted portable-state commit for '+$pair.Name+'; refusing to guess.')}
        if($targetExists -and $nextExists -and -not $previousExists){[IO.Directory]::Move($pair.Target,$pair.Previous);$targetExists=$false;$previousExists=$true}
        if(-not $targetExists -and $nextExists){[IO.Directory]::Move($pair.Next,$pair.Target);$targetExists=$true;$nextExists=$false}
        if(-not $targetExists){
            if($previousExists -and -not $nextExists){[IO.Directory]::Move($pair.Previous,$pair.Target);throw ('Portable-state commit could not activate new '+$pair.Name+'; previous state was restored.')}
            throw ('Portable-state commit cannot recover '+$pair.Name+'; required directories are missing.')
        }
        $journal.phase=('activated-'+$pair.Name);Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8
    }
    foreach($pair in $pairs){if(Test-Path -LiteralPath $pair.Previous -PathType Container){Remove-Item -LiteralPath $pair.Previous -Recurse -Force -ErrorAction Stop}}
    $activeMarker=Join-Path $coord 'portable-session-active.json'
    if(Test-Path -LiteralPath $activeMarker -PathType Leaf){
        try{$active=Read-StreetPortableJsonBounded -Path $activeMarker -MaximumBytes 65536 -Description 'portable active-session marker';if([string]$active.sessionId -ceq [string]$journal.sessionId){Remove-Item -LiteralPath $activeMarker -Force -ErrorAction Stop}}catch{throw ('Portable-state commit completed but active-session cleanup failed: '+$_.Exception.Message)}
    }
    $localRoot=[string]$journal.localRoot
    # A recovery completed on another computer must never delete a coincidentally
    # matching local path on that computer. Only the host that created the local
    # stage may remove it, and only after proving containment under its instance base.
    if([string]$journal.hostName -ceq [Environment]::MachineName -and -not[string]::IsNullOrWhiteSpace($localRoot) -and (Test-Path -LiteralPath $localRoot -PathType Container)){
        $localRoot=[IO.Path]::GetFullPath($localRoot);[void](Assert-StreetPortableHybridLocalSessionIdentity -Manifest $Manifest -Path $localRoot -SessionId $sessionId)
        Remove-Item -LiteralPath $localRoot -Recurse -Force -ErrorAction Stop
    }
    Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
    if(Test-Path -LiteralPath $commitRoot -PathType Container){Remove-Item -LiteralPath $commitRoot -Recurse -Force -ErrorAction Stop}
    return [pscustomobject]@{Recovered=$true;SessionId=[string]$journal.sessionId}
}

function Start-StreetPortableHybridStateSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest,[switch]$ShowProgress)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    [void](Repair-StreetPortableInterruptedStateCommit -PortableRoot $portable -Manifest $Manifest)
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $activePath=Join-Path $coord 'portable-session-active.json'
    $localBase=Get-StreetPortableLocalSessionBase -Manifest $Manifest -Create
    $resumed=$false;$localRoot='';$sessionId='';$freshStageCreated=$false
    try{
        if(Test-Path -LiteralPath $activePath -PathType Leaf){
            $active=Read-StreetPortableJsonBounded -Path $activePath -MaximumBytes 65536 -Description 'portable active-session marker'
            if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'Portable active-session marker belongs to a different portable instance.'}
            if([string]$active.hostName -cne [Environment]::MachineName){throw 'A portable session from another host is still pending. Return this drive to that host and launch it once to recover/commit its local state before using another computer.'}
            $localRoot=[IO.Path]::GetFullPath([string]$active.localRoot);[void](Assert-StreetPortableHybridLocalSessionIdentity -Manifest $Manifest -Path $localRoot -SessionId ([string]$active.sessionId))
            if(-not(Test-Path -LiteralPath $localRoot -PathType Container)){throw 'The pending portable session references local state that is missing; refusing to overwrite the USB master.'}
            $owner=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$active.ownerPid)
            if([bool]$owner.Alive){$ticks=[int64]$owner.StartTicks;if($ticks -eq [int64]$active.ownerStartTicks){throw 'This portable drive already has an active launcher on this host.'}}
            $sessionId=[string]$active.sessionId;$resumed=$true
        }else{
            $sessionId=[guid]::NewGuid().ToString('N');$localRoot=Join-Path $localBase ('s-'+$sessionId)
            New-Item -ItemType Directory -Path $localRoot -Force|Out-Null;$freshStageCreated=$true
            $streetLocal=Join-Path $localRoot 'StreetAdvisoryData';$openClawLocal=Join-Path $localRoot 'OpenClawState'
            Copy-StreetPortableSessionTree -Source (Join-Path $portable 'StreetAdvisoryData') -Destination $streetLocal -Kind street -ShowProgress:$ShowProgress
            Copy-StreetPortableSessionTree -Source (Join-Path $portable 'OpenClawState') -Destination $openClawLocal -Kind openclaw -ShowProgress:$ShowProgress
            [void](Rebase-StreetPortableSessionTree -Root $streetLocal -SourceRoot $portable -DestinationRoot $localRoot -Kind street -ShowProgress:$ShowProgress)
            [void](Rebase-StreetPortableSessionTree -Root $openClawLocal -SourceRoot $portable -DestinationRoot $localRoot -Kind openclaw -ShowProgress:$ShowProgress)
        }
        $streetRoot=Join-Path $localRoot 'StreetAdvisoryData';$openClawRoot=Join-Path $localRoot 'OpenClawState'
        if(-not(Test-Path -LiteralPath (Join-Path $openClawRoot 'openclaw.json') -PathType Leaf)){throw 'Local portable OpenClaw staging is missing openclaw.json.'}
        $owner=Get-StreetProcessIdentitySnapshot -ProcessId $PID;if(-not[bool]$owner.Alive){throw 'Could not establish portable launcher identity.'}
        $marker=[pscustomobject][ordered]@{schemaVersion=1;portableInstanceId=[string]$Manifest.portableInstanceId;sessionId=$sessionId;hostName=[Environment]::MachineName;ownerPid=$PID;ownerStartTicks=[int64]$owner.StartTicks;localRoot=$localRoot;startedAt=(Get-Date).ToString('o');resumed=[bool]$resumed}
        Write-StreetJsonAtomic -Path $activePath -Object $marker -Depth 8
        return [pscustomobject][ordered]@{SessionId=$sessionId;LocalRoot=$localRoot;StreetRoot=$streetRoot;OpenClawRoot=$openClawRoot;ActiveMarker=$activePath;Resumed=[bool]$resumed}
    }catch{
        if($freshStageCreated -and -not $resumed -and -not[string]::IsNullOrWhiteSpace($localRoot) -and -not(Test-Path -LiteralPath $activePath -PathType Leaf)){
            try{[void](Assert-StreetPortableHybridLocalSessionIdentity -Manifest $Manifest -Path $localRoot -SessionId $sessionId);Remove-Item -LiteralPath $localRoot -Recurse -Force -ErrorAction Stop}catch{Write-Verbose ('Fresh portable session cleanup preserved ambiguous local state: '+$_.Exception.Message)}
        }
        throw
    }
}

function Complete-StreetPortableHybridStateSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest,[Parameter(Mandatory=$true)]$Session,[switch]$ShowProgress)
    $portable=[IO.Path]::GetFullPath($PortableRoot);$coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $localRoot=[IO.Path]::GetFullPath([string]$Session.LocalRoot)
    [void](Assert-StreetPortableHybridLocalSessionIdentity -Manifest $Manifest -Path $localRoot -SessionId ([string]$Session.SessionId))
    $commitRoot=Join-Path $coord ('commit-'+[string]$Session.SessionId)
    if(Test-Path -LiteralPath $commitRoot){Remove-Item -LiteralPath $commitRoot -Recurse -Force -ErrorAction Stop}
    New-Item -ItemType Directory -Path $commitRoot -Force|Out-Null
    $nextStreet=Join-Path $commitRoot 'next-StreetAdvisoryData';$nextOpenClaw=Join-Path $commitRoot 'next-OpenClawState'
    Copy-StreetPortableSessionTree -Source ([string]$Session.StreetRoot) -Destination $nextStreet -Kind street -ShowProgress:$ShowProgress
    Copy-StreetPortableSessionTree -Source ([string]$Session.OpenClawRoot) -Destination $nextOpenClaw -Kind openclaw -ShowProgress:$ShowProgress
    [void](Rebase-StreetPortableSessionTree -Root $nextStreet -SourceRoot $localRoot -DestinationRoot $portable -Kind street -ShowProgress:$ShowProgress)
    [void](Rebase-StreetPortableSessionTree -Root $nextOpenClaw -SourceRoot $localRoot -DestinationRoot $portable -Kind openclaw -ShowProgress:$ShowProgress)
    if(-not(Test-Path -LiteralPath (Join-Path $nextOpenClaw 'openclaw.json') -PathType Leaf)){throw 'Prepared portable-state commit is missing OpenClaw config.'}
    $journalPath=Join-Path $coord 'portable-state-commit.json'
    $journal=[pscustomobject][ordered]@{schemaVersion=1;portableInstanceId=[string]$Manifest.portableInstanceId;sessionId=[string]$Session.SessionId;hostName=[Environment]::MachineName;localRoot=$localRoot;commitRoot=$commitRoot;phase='prepared';createdAt=(Get-Date).ToString('o')}
    Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8
    return Repair-StreetPortableInterruptedStateCommit -PortableRoot $portable -Manifest $Manifest
}

function Abort-StreetPortableHybridStateSession {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)]$Session
    )
    if ([bool]$Session.Resumed) { throw 'Refusing to discard a recovered prior portable session; it may contain uncommitted operator changes.' }
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $activePath=Join-Path $coord 'portable-session-active.json'
    $localRoot=[IO.Path]::GetFullPath([string]$Session.LocalRoot)
    [void](Assert-StreetPortableHybridLocalSessionIdentity -Manifest $Manifest -Path $localRoot -SessionId ([string]$Session.SessionId))
    if (-not (Test-Path -LiteralPath $activePath -PathType Leaf)) { throw 'Portable fresh-session abort cannot prove the active-session marker.' }
    $active=Read-StreetPortableJsonBounded -Path $activePath -MaximumBytes 65536 -Description 'portable active-session marker'
    if ([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId) { throw 'Portable fresh-session abort marker belongs to another portable instance.' }
    if ([string]$active.sessionId -cne [string]$Session.SessionId) { throw 'Portable fresh-session abort marker belongs to another session.' }
    if ([string]$active.hostName -cne [Environment]::MachineName) { throw 'Portable fresh-session abort marker belongs to another host.' }
    if ([IO.Path]::GetFullPath([string]$active.localRoot) -cne $localRoot) { throw 'Portable fresh-session abort marker local path mismatch.' }
    if (Test-Path -LiteralPath $localRoot -PathType Container) { Remove-Item -LiteralPath $localRoot -Recurse -Force -ErrorAction Stop }
    Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
    return [pscustomobject]@{Aborted=$true;SessionId=[string]$Session.SessionId}
}

function Repair-StreetPortableLegacyHybridStateIfNeeded {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [switch]$ShowProgress
    )
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    # Finish any already-prepared F27 commit before inspecting the older active-stage marker.
    [void](Repair-StreetPortableInterruptedStateCommit -PortableRoot $portable -Manifest $Manifest)
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $activePath=Join-Path $coord 'portable-session-active.json'
    if(-not(Test-Path -LiteralPath $activePath -PathType Leaf)){return [pscustomobject]@{Migrated=$false;Detail='No legacy hybrid session is pending.'}}
    $active=Read-StreetPortableJsonBounded -Path $activePath -MaximumBytes 65536 -Description 'portable active-session marker'
    if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'Legacy portable active-session marker belongs to a different portable instance.'}
    if([string]$active.hostName -cne [Environment]::MachineName){throw 'A legacy F27 portable session from another host may contain uncommitted learning. Return this USB to that host once for F32 migration, or explicitly recover/discard that old staged session before using another host.'}
    $localRoot=[IO.Path]::GetFullPath([string]$active.localRoot)
    [void](Assert-StreetPortableLocalSessionPath -Manifest $Manifest -Path $localRoot)
    if(-not(Test-Path -LiteralPath $localRoot -PathType Container)){throw 'Legacy F27 portable session references host-local staged state that is missing. F32 will not silently discard potentially uncommitted learning.'}
    $owner=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$active.ownerPid)
    if([bool]$owner.Alive -and [int64]$owner.StartTicks -eq [int64]$active.ownerStartTicks){throw 'The legacy F27 portable launcher is still running on this host. Close it before starting F32.'}
    $legacySession=[pscustomobject][ordered]@{
        SessionId=[string]$active.sessionId
        LocalRoot=$localRoot
        StreetRoot=(Join-Path $localRoot 'StreetAdvisoryData')
        OpenClawRoot=(Join-Path $localRoot 'OpenClawState')
        ActiveMarker=$activePath
        Resumed=$true
    }
    if($ShowProgress){Write-Host 'Portable startup: one-time F27 recovery migration detected. Committing the prior host-local staged state to the USB before USB-native operation begins.' -ForegroundColor Yellow}
    [void](Complete-StreetPortableHybridStateSession -PortableRoot $portable -Manifest $Manifest -Session $legacySession -ShowProgress:$ShowProgress)
    return [pscustomobject]@{Migrated=$true;Detail='Legacy F27 staged state was transactionally committed to the USB.'}
}

function Start-StreetPortableUsbStateSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $coord=Join-Path $portable '.portable-runtime'
    New-Item -ItemType Directory -Path $coord -Force|Out-Null
    [void](Assert-StreetPathWithinRoot -Root $portable -Path $coord)
    $streetRoot=Join-Path $portable 'StreetAdvisoryData'
    $openClawRoot=Join-Path $portable 'OpenClawState'
    foreach($pair in @(
        [pscustomobject]@{Path=$streetRoot;Description='portable Street state'},
        [pscustomobject]@{Path=$openClawRoot;Description='portable OpenClaw state'}
    )){
        if(-not(Test-Path -LiteralPath $pair.Path -PathType Container)){throw ($pair.Description+' is missing: '+$pair.Path)}
        [void](Assert-StreetPathWithinRoot -Root $portable -Path $pair.Path)
        [void](Assert-StreetNoReparsePointAncestors -Path $pair.Path -Description $pair.Description)
    }
    $activeConfig=Join-Path $openClawRoot 'openclaw.active.json'
    $legacyConfig=Join-Path $openClawRoot 'openclaw.json'
    $config=if(Test-Path -LiteralPath $activeConfig -PathType Leaf){$activeConfig}else{$legacyConfig}
    if(-not(Test-Path -LiteralPath $config -PathType Leaf)){throw ('Portable OpenClaw state is missing both openclaw.active.json and openclaw.json: '+$openClawRoot)}
    $sessionId=[guid]::NewGuid().ToString('N')
    $runtimeRoot=Join-Path $coord ('session-'+$sessionId)
    New-Item -ItemType Directory -Path $runtimeRoot -Force -ErrorAction Stop|Out-Null
    [void](Assert-StreetPathWithinRoot -Root $portable -Path $runtimeRoot)
    $owner=Get-StreetProcessIdentitySnapshot -ProcessId $PID
    if(-not[bool]$owner.Alive){throw 'Could not establish portable launcher identity.'}
    return [pscustomobject][ordered]@{
        SessionId=$sessionId
        PortableRoot=$portable
        RuntimeRoot=$runtimeRoot
        StreetRoot=$streetRoot
        OpenClawRoot=$openClawRoot
        ConfigPath=$config
        OwnerPid=$PID
        OwnerStartTicks=[int64]$owner.StartTicks
    }
}

function Complete-StreetPortableUsbStateSession {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Session)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $portable
    $runtimeRoot=[IO.Path]::GetFullPath([string]$Session.RuntimeRoot)
    [void](Assert-StreetPortableUsbRuntimeSessionIdentity -PortableRoot $portable -Path $runtimeRoot -SessionId ([string]$Session.SessionId))
    if(Test-Path -LiteralPath $runtimeRoot -PathType Container){
        [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $coord -Target $runtimeRoot -Description 'portable per-launch runtime cleanup')
        Remove-Item -LiteralPath $runtimeRoot -Recurse -Force -ErrorAction Stop
    }
    return [pscustomobject]@{Completed=$true;SessionId=[string]$Session.SessionId}
}

function Get-StreetPortableSession {
    if([string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_ROOT)){throw 'Portable root environment is missing.'}
    if([string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_SESSION)){throw 'Portable session environment is missing.'}
    $session=[IO.Path]::GetFullPath([string]$env:STREET_ADVISORY_PORTABLE_SESSION)
    $portableRoot=[IO.Path]::GetFullPath([string]$env:STREET_ADVISORY_PORTABLE_ROOT)
    $coord=Join-Path $portableRoot '.portable-runtime'
    [void](Assert-StreetPathWithinRoot -Root $coord -Path $session)
    [void](Assert-StreetNoReparsePointAncestors -Path $session -Description 'portable session')
    $sessionLeaf=Split-Path -Leaf $session
    if($sessionLeaf -notmatch '^session-[0-9a-fA-F]{32}$'){throw ('PORTABLE_SESSION_IDENTITY_MISMATCH: invalid runtime session directory: '+$sessionLeaf)}
    $recordPath=Join-Path $session 'session.json'
    if(-not(Test-Path -LiteralPath $recordPath -PathType Leaf)){throw 'Portable session ownership record is missing.'}
    $record=Read-StreetPortableJsonBounded -Path $recordPath -MaximumBytes 65536 -Description 'portable dashboard-ready record'
    $recordInstanceId=[string]$record.portableInstanceId
    if($recordInstanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'PORTABLE_SESSION_IDENTITY_MISMATCH: session record has an invalid portable instance id.'}
    [void](Assert-StreetPortableMediaIdentity -PortableRoot $portableRoot -PortableInstanceId $recordInstanceId)
    $owner=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$record.ownerPid)
    if(-not [bool]$owner.Alive){throw 'Portable launcher owner is no longer running.'}
    $ownerTicks=[int64]$owner.StartTicks
    if($ownerTicks -ne [int64]$record.ownerStartTicks){throw 'Portable launcher identity no longer matches.'}
    $streetState=[IO.Path]::GetFullPath([string]$env:STREET_ADVISORY_HOME)
    $openClawState=[IO.Path]::GetFullPath([string]$env:OPENCLAW_STATE_DIR)
    [void](Assert-StreetPathWithinRoot -Root $portableRoot -Path $streetState)
    $expectedStreet=Join-Path $portableRoot 'StreetAdvisoryData'
    if(-not $streetState.Equals([IO.Path]::GetFullPath($expectedStreet),(Get-StreetPathComparison))){throw 'Portable Street state must be the authoritative StreetAdvisoryData directory on the USB.'}
    $openClawMode=if($null -ne $record.PSObject.Properties['openClawMode']){[string]$record.openClawMode}else{'legacy-local-cache'}
    if($openClawMode -eq 'upstream-usb-portable'){
        $expectedOpenClaw=[IO.Path]::GetFullPath((Join-Path $portableRoot 'OpenClawState'))
        [void](Assert-StreetPathWithinRoot -Root $portableRoot -Path $openClawState -Description 'USB-resident OpenClaw state')
        [void](Assert-StreetNoReparsePointAncestors -Path $openClawState -Description 'USB-resident OpenClaw state')
        if(-not $openClawState.Equals($expectedOpenClaw,(Get-StreetPathComparison))){throw 'Portable OpenClaw state must be the authoritative OpenClawState directory on the USB in upstream direct mode.'}
    }elseif($openClawMode -eq 'disposable-host-session'){
        $localApp=[string]$env:LOCALAPPDATA
        if([string]::IsNullOrWhiteSpace($localApp)){$localApp=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)}
        if([string]::IsNullOrWhiteSpace($localApp)){throw 'PORTABLE_DISPOSABLE_OPENCLAW_LOCALAPPDATA_UNAVAILABLE'}
        $workBase=[IO.Path]::GetFullPath((Join-Path $localApp 'StreetAdvisoryAI\work\O'))
        $declaredLocal=[string]$env:STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT
        if([string]::IsNullOrWhiteSpace($declaredLocal)){throw 'PORTABLE_DISPOSABLE_OPENCLAW_ROOT_MISSING'}
        $declaredLocal=[IO.Path]::GetFullPath($declaredLocal)
        [void](Assert-StreetNoReparsePointAncestors -Path $workBase -Description 'portable disposable OpenClaw work base')
        [void](Assert-StreetPathWithinRoot -Root $workBase -Path $declaredLocal -Description 'portable disposable OpenClaw session')
        if((Split-Path -Leaf $declaredLocal) -notmatch '^s-[0-9a-fA-F]{8}$'){throw ('PORTABLE_DISPOSABLE_OPENCLAW_ROOT_MISMATCH: '+$declaredLocal)}
        $expectedState=[IO.Path]::GetFullPath((Join-Path $declaredLocal 'S'))
        [void](Assert-StreetPathWithinRoot -Root $declaredLocal -Path $openClawState -Description 'portable disposable OpenClaw state')
        if(-not $openClawState.Equals($expectedState,(Get-StreetPathComparison))){throw ('PORTABLE_DISPOSABLE_OPENCLAW_STATE_MISMATCH: expected '+$expectedState+' but found '+$openClawState)}
        $sessionOwnerPath=Join-Path $declaredLocal 'owner.json'
        if(-not(Test-Path -LiteralPath $sessionOwnerPath -PathType Leaf)){throw 'PORTABLE_DISPOSABLE_OPENCLAW_OWNER_RECORD_MISSING'}
        $sessionOwner=Read-StreetPortableJsonBounded -Path $sessionOwnerPath -MaximumBytes 65536 -Description 'portable disposable OpenClaw session owner'
        if([int]$sessionOwner.schemaVersion -notin @(2,3) -or [string]$sessionOwner.purpose -cne 'street-disposable-openclaw' -or [string]$sessionOwner.portableInstanceId -cne $recordInstanceId){throw 'PORTABLE_DISPOSABLE_OPENCLAW_OWNER_INVALID'}
        if([int]$sessionOwner.ownerPid -ne [int]$record.ownerPid -or [int64]$sessionOwner.ownerStartTicks -ne [int64]$record.ownerStartTicks){throw 'PORTABLE_DISPOSABLE_OPENCLAW_OWNER_PROCESS_MISMATCH'}
        $recordedEphemeralId=if($null -ne $record.PSObject.Properties['openClawEphemeralSessionId']){[string]$record.openClawEphemeralSessionId}else{''}
        if([string]::IsNullOrWhiteSpace($recordedEphemeralId) -or [string]$sessionOwner.sessionId -cne $recordedEphemeralId){throw 'PORTABLE_DISPOSABLE_OPENCLAW_SESSION_ID_MISMATCH'}
    }elseif($openClawMode -in @('legacy-local-cache','legacy-hybrid-cache')){
        $localManifest=[pscustomobject]@{portableInstanceId=[string]$record.portableInstanceId}
        [void](Assert-StreetPortableLocalSessionPath -Manifest $localManifest -Path $openClawState)
        $openClawStateLeaf=[IO.Path]::GetFileName($openClawState)
        # F56-F71 compatibility: compact O and legacy OpenClawState local-cache leaves.
        if($openClawStateLeaf -cne 'O' -and $openClawStateLeaf -cne 'OpenClawState'){throw 'Portable OpenClaw local cache must end in O (or legacy OpenClawState).'}
    }else{
        throw ('PORTABLE_OPENCLAW_MODE_UNSUPPORTED: '+$openClawMode)
    }
    $recordedOpenClaw=[IO.Path]::GetFullPath([string]$record.openClawStateRoot)
    if(-not $openClawState.Equals($recordedOpenClaw,(Get-StreetPathComparison))){throw 'Portable OpenClaw state must match the state root recorded for this launcher session.'}
    $config=Join-Path $openClawState 'openclaw.json'
    $activeConfig=[IO.Path]::GetFullPath([string]$env:OPENCLAW_CONFIG_PATH)
    $baseConfig=[IO.Path]::GetFullPath($config)
    $baseConfigActive=$activeConfig.Equals($baseConfig,(Get-StreetPathComparison))
    $sessionConfigActive=$false
    if(-not $baseConfigActive){
        $sessionConfigActive=(Test-StreetPathWithinRoot -Root $session -Path $activeConfig) -and ([IO.Path]::GetFileName($activeConfig) -like 'openclaw-session-*.json')
        if($sessionConfigActive){[void](Assert-StreetPathWithinRoot -Root $session -Path $activeConfig -Description 'portable session OpenClaw config')}
    }
    if(-not $baseConfigActive -and -not $sessionConfigActive){throw 'Portable Gateway may only use the Street-owned local OpenClaw base config or an isolated openclaw-session-*.json config inside the active portable session.'}
    return [pscustomobject]@{Directory=$session;Root=$portableRoot;PortableStateRoot=$portableRoot;Record=$record;ConfigPath=$activeConfig;BaseConfigPath=$baseConfig;StreetState=$streetState;OpenClawState=$openClawState;OpenClawMode=$openClawMode}
}


function Get-StreetPortablePortOwnerDiagnostic {
    param([Parameter(Mandatory=$true)][int]$Port)
    $pidValue=0;$name='unknown';$path='unknown'
    try{
        if(Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue){
            $c=@(Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue|Select-Object -First 1)
            if($c.Count -gt 0){$pidValue=[int]$c[0].OwningProcess}
        }
        if($pidValue -gt 0){$p=Get-Process -Id $pidValue -ErrorAction Stop;$name=[string]$p.ProcessName;try{$path=[string]$p.Path}catch{}}
    }catch{}
    return ('ownerPid='+$(if($pidValue -gt 0){[string]$pidValue}else{'unknown'})+'; ownerName='+$name+'; ownerPath='+$path)
}

function Get-StreetPortableGatewayDiagnosticTail {
    param(
        [Parameter(Mandatory=$true)][string]$SessionDirectory,
        [int]$Port=18790,
        $Process=$null,
        [ValidateRange(1,40)][int]$TailLines=12
    )
    $stdoutPath=Join-Path $SessionDirectory 'gateway.stdout.txt'
    $stderrPath=Join-Path $SessionDirectory 'gateway.stderr.txt'
    $stdoutTail='';$stderrTail=''
    try{if(Test-Path -LiteralPath $stdoutPath -PathType Leaf){$stdoutTail=(@(Get-Content -LiteralPath $stdoutPath -Tail $TailLines -Encoding UTF8 -ErrorAction Stop) -join ' | ')}}catch{$stdoutTail='<unreadable: '+$_.Exception.Message+'>'}
    try{if(Test-Path -LiteralPath $stderrPath -PathType Leaf){$stderrTail=(@(Get-Content -LiteralPath $stderrPath -Tail $TailLines -Encoding UTF8 -ErrorAction Stop) -join ' | ')}}catch{$stderrTail='<unreadable: '+$_.Exception.Message+'>'}
    $processAlive=$false
    if($null -ne $Process){try{$processAlive=(-not [bool]$Process.HasExited)}catch{$processAlive=$false}}
    $portListening=$false
    try{$portListening=(@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()|Where-Object Port -eq $Port).Count -gt 0)}catch{}
    if([string]::IsNullOrWhiteSpace($stdoutTail)){$stdoutTail='<empty>'}
    if([string]::IsNullOrWhiteSpace($stderrTail)){$stderrTail='<empty>'}
    return ('processAlive='+[string]$processAlive+'; portListening='+[string]$portListening+'; stdoutTail='+$stdoutTail+'; stderrTail='+$stderrTail)
}


function Save-StreetPortableGatewayFailureEvidence {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$SessionDirectory,
        [string]$ActiveConfigPath='',
        [Parameter(Mandatory=$true)][string]$Detail,
        [int]$Port=18790,
        $Process=$null
    )
    try{
        $root=[IO.Path]::GetFullPath($PortableRoot)
        $session=[IO.Path]::GetFullPath($SessionDirectory)
        [void](Assert-StreetPathWithinRoot -Root $root -Path $session -Description 'portable Gateway diagnostic session')
        $diagRoot=Join-Path $root 'PortableDiagnostics\startup'
        New-Item -ItemType Directory -Path $diagRoot -Force|Out-Null
        $stdoutPath=Join-Path $session 'gateway.stdout.txt'
        $stderrPath=Join-Path $session 'gateway.stderr.txt'
        $readTail={param([string]$Path) if(Test-Path -LiteralPath $Path -PathType Leaf){return (@(Get-Content -LiteralPath $Path -Tail 120 -Encoding UTF8 -ErrorAction Stop) -join [Environment]::NewLine)} return ''}
        $stdoutTail='';$stderrTail=''
        try{$stdoutTail=& $readTail $stdoutPath}catch{$stdoutTail='<unreadable: '+$_.Exception.Message+'>'}
        try{$stderrTail=& $readTail $stderrPath}catch{$stderrTail='<unreadable: '+$_.Exception.Message+'>'}
        $alive=$false;$exitCode=$null
        if($null -ne $Process){try{$alive=(-not[bool]$Process.HasExited);if(-not $alive){$exitCode=[int]$Process.ExitCode}}catch{}}
        $configPath='';$configSha=''
        if(-not[string]::IsNullOrWhiteSpace($ActiveConfigPath)){
            try{$configPath=[IO.Path]::GetFullPath($ActiveConfigPath);if(Test-Path -LiteralPath $configPath -PathType Leaf){$configSha=Get-StreetFileSha256Atomic -Path $configPath}}catch{}
        }
        $stamp=(Get-Date).ToString('yyyyMMdd-HHmmss-fff')
        $id=[guid]::NewGuid().ToString('N').Substring(0,8)
        $record=[pscustomobject][ordered]@{
            schemaVersion=1;createdAt=(Get-Date).ToString('o');status='FAIL';port=$Port;processAlive=$alive;exitCode=$exitCode
            detail=$Detail;activeConfigPath=$configPath;activeConfigSha256=$configSha;sessionDirectory=$session
            stdoutTail=$stdoutTail;stderrTail=$stderrTail
        }
        $history=Join-Path $diagRoot ('GATEWAY-FAILURE-'+$stamp+'-'+$id+'.json')
        $latest=Join-Path $diagRoot 'GATEWAY-FAILURE-LATEST.json'
        Write-StreetJsonAtomic -Path $history -Object $record -Depth 8
        Write-StreetJsonAtomic -Path $latest -Object $record -Depth 8
        $text=@(
            'STREET ADVISORY PORTABLE GATEWAY FAILURE',
            ('Time: '+[string]$record.createdAt),('Port: '+[string]$Port),('Process alive: '+[string]$alive),('Exit code: '+$(if($null -eq $exitCode){'<unknown>'}else{[string]$exitCode})),
            ('Active config: '+$(if([string]::IsNullOrWhiteSpace($configPath)){'<unknown>'}else{$configPath})),('Active config SHA256: '+$(if([string]::IsNullOrWhiteSpace($configSha)){'<unknown>'}else{$configSha})),
            ('Detail: '+$Detail),'','STDOUT TAIL',$stdoutTail,'','STDERR TAIL',$stderrTail,''
        ) -join [Environment]::NewLine
        Write-StreetUtf8NoBom -Path (Join-Path $diagRoot 'GATEWAY-FAILURE-LATEST.txt') -Text $text
        return $latest
    }catch{return ''}
}

# The portable Gateway intentionally binds only loopback. Never replace this
# browser URL with a LAN address unless a separately authenticated remote mode
# is implemented and verified. This URL is safe to print (no bootstrap token).
function Get-StreetPortableOpenClawDashboardUrl {
    param([ValidateRange(1,65535)][int]$Port=18790)
    return ('http://127.0.0.1:'+[string]$Port+'/')
}

function Invoke-StreetPortableGatewayHttpProbe {
    param(
        [int]$Port=18790,
        [ValidateSet('startup','liveness')][string]$Mode='startup',
        [ValidateRange(1,10)][int]$TimeoutSeconds=2
    )
    $path=if($Mode -eq 'startup'){'/startupz'}else{'/healthz'}
    $uri=('http://127.0.0.1:'+[string]$Port+$path)
    $response=$null;$statusCode=0;$body='';$errorText=''
    try{
        $request=[System.Net.HttpWebRequest]::Create($uri)
        $request.Method='GET';$request.Proxy=$null;$request.KeepAlive=$false;$request.AllowAutoRedirect=$false
        $request.Timeout=([int]$TimeoutSeconds*1000);$request.ReadWriteTimeout=([int]$TimeoutSeconds*1000)
        try{$response=[System.Net.HttpWebResponse]$request.GetResponse()}
        catch [System.Net.WebException]{
            if($null -ne $_.Exception.Response){$response=[System.Net.HttpWebResponse]$_.Exception.Response}
            else{throw}
        }
        $statusCode=[int]$response.StatusCode
        $stream=$response.GetResponseStream()
        if($null -ne $stream){
            $reader=New-Object System.IO.StreamReader($stream)
            try{
                $maximumCharacters=65536;$buffer=New-Object 'char[]' 4096;$builder=New-Object System.Text.StringBuilder
                while(($count=$reader.Read($buffer,0,$buffer.Length)) -gt 0){
                    if(($builder.Length+$count) -gt $maximumCharacters){throw ('OPENCLAW_GATEWAY_PROBE_RESPONSE_TOO_LARGE: '+$path+' exceeded 64 KiB.')}
                    [void]$builder.Append($buffer,0,$count)
                }
                $body=$builder.ToString()
            }finally{$reader.Dispose()}
        }
    }catch{$errorText=$_.Exception.Message}
    finally{if($null -ne $response){try{$response.Dispose()}catch{}}}
    $json=$null
    if(-not[string]::IsNullOrWhiteSpace($body)){
        try{$json=$body|ConvertFrom-Json}catch{$json=$null}
    }
    $ready=$false;$live=$false;$status=''
    if($null -ne $json){
        if($null -ne $json.PSObject.Properties['status']){$status=([string]$json.status).ToLowerInvariant()}
        $ok=($null -ne $json.PSObject.Properties['ok'] -and [bool]$json.ok)
        if($Mode -eq 'startup'){$ready=($statusCode -eq 200 -and $ok -and $status -eq 'started');$live=($ready -or $status -in @('starting','started','draining'))}
        else{$ready=($statusCode -eq 200 -and $ok -and $status -eq 'live');$live=$ready}
    }
    $detail=('path='+$path+'; statusCode='+[string]$statusCode+'; status='+$(if([string]::IsNullOrWhiteSpace($status)){'<none>'}else{$status})+'; error='+$(if([string]::IsNullOrWhiteSpace($errorText)){'<none>'}else{$errorText}))
    return [pscustomobject][ordered]@{Ready=[bool]$ready;Live=[bool]$live;StatusCode=$statusCode;Status=$status;Path=$path;Detail=$detail}
}

function Test-StreetPortableRuntimeHandoff {
    param(
        [Parameter(Mandatory=$true)][string]$OllamaBaseUrl,
        [Parameter(Mandatory=$true)][string]$RequiredTag,
        [int]$GatewayPort=18790,
        [ValidateRange(1,10)][int]$ProbeTimeoutSeconds=3,
        [int]$Attempt=1
    )
    $modelReady=$false;$gatewayReady=$false;$detailParts=New-Object 'System.Collections.Generic.List[string]'
    try{
        $versionProbe=Invoke-StreetPortableOllamaHttpJsonProbe -OllamaBaseUrl $OllamaBaseUrl -Mode version -TimeoutSeconds $ProbeTimeoutSeconds
        if(-not[bool]$versionProbe.Success){$detailParts.Add('Ollama: '+[string]$versionProbe.Detail)}
        else{
            $modelsRoot=[string]$env:OLLAMA_MODELS
            if(-not[string]::IsNullOrWhiteSpace($modelsRoot) -and (Test-StreetPortableOllamaRequiredTag -ModelsRoot $modelsRoot -ModelTag $RequiredTag)){$modelReady=$true}
            else{
                $tagsProbe=Invoke-StreetPortableOllamaHttpJsonProbe -OllamaBaseUrl $OllamaBaseUrl -Mode tags -TimeoutSeconds $ProbeTimeoutSeconds
                if([bool]$tagsProbe.Success){$names=@($tagsProbe.Json.models|ForEach-Object{[string]$_.name});$modelReady=($names -contains $RequiredTag)}
                if(-not $modelReady){$detailParts.Add('Ollama: live server did not prove required model '+$RequiredTag)}
            }
        }
    }catch{$detailParts.Add('Ollama: '+$_.Exception.Message)}
    try{
        $gatewayProbe=Invoke-StreetPortableGatewayHttpProbe -Port $GatewayPort -Mode startup -TimeoutSeconds $ProbeTimeoutSeconds
        $gatewayReady=[bool]$gatewayProbe.Ready
        if(-not $gatewayReady){$detailParts.Add('OpenClaw: '+[string]$gatewayProbe.Detail)}
    }catch{$detailParts.Add('OpenClaw: '+$_.Exception.Message)}
    $success=($modelReady -and $gatewayReady)
    $detail=if($success){'ready'}elseif($detailParts.Count -gt 0){$detailParts.ToArray() -join ' | '}else{'not ready'}
    return [pscustomobject][ordered]@{Success=$success;ModelReady=$modelReady;GatewayReady=$gatewayReady;Detail=('HANDOFF_ATTEMPT '+[string]$Attempt+': '+$detail)}
}

function Test-StreetPortableDashboardReadyHandshake {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Nonce,
        [Parameter(Mandatory=$true)][int]$ProcessId,
        [AllowEmptyString()][string]$ProcessStartUtc=''
    )
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return $false}
    try{$record=Read-StreetPortableJsonBounded -Path $Path -MaximumBytes 65536 -Description 'portable process identity record'}
    catch{throw ('DASHBOARD_READY_HANDSHAKE_INVALID: ready record is not valid JSON. '+$_.Exception.Message)}
    if([int]$record.schemaVersion -ne 1){throw 'DASHBOARD_READY_HANDSHAKE_INVALID: unsupported ready-record schema.'}
    if([string]$record.nonce -cne $Nonce){throw 'DASHBOARD_READY_HANDSHAKE_INVALID: nonce mismatch; refusing stale dashboard readiness evidence.'}
    if([int]$record.processId -ne $ProcessId){throw 'DASHBOARD_READY_HANDSHAKE_INVALID: PID mismatch; refusing readiness from another process.'}
    if(-not[string]::IsNullOrWhiteSpace($ProcessStartUtc)){
        $expectedStart=[datetime]::MinValue;$actualStart=[datetime]::MinValue
        if(-not[datetime]::TryParse($ProcessStartUtc,[ref]$expectedStart) -or -not[datetime]::TryParse([string]$record.processStartUtc,[ref]$actualStart)){throw 'DASHBOARD_READY_HANDSHAKE_INVALID: process-start identity is not a valid timestamp.'}
        if([math]::Abs(($actualStart.ToUniversalTime()-$expectedStart.ToUniversalTime()).TotalSeconds) -gt 2){throw 'DASHBOARD_READY_HANDSHAKE_INVALID: process-start identity mismatch.'}
    }
    $created=[datetime]::MinValue
    if(-not[datetime]::TryParse([string]$record.createdAtUtc,[ref]$created)){throw 'DASHBOARD_READY_HANDSHAKE_INVALID: createdAtUtc is invalid.'}
    if(([datetime]::UtcNow-$created.ToUniversalTime()).TotalMinutes -gt 10){throw 'DASHBOARD_READY_HANDSHAKE_INVALID: ready record is stale.'}
    return $true
}

function Assert-StreetPortableRuntimeQuiescent {
    param(
        $GatewayRecord=$null,
        $OllamaRecord=$null,
        [int[]]$Ports=@(11435,18790)
    )
    $problems=New-Object 'System.Collections.Generic.List[string]'
    foreach($entry in @([pscustomobject]@{Name='Gateway';Record=$GatewayRecord},[pscustomobject]@{Name='Ollama';Record=$OllamaRecord})){
        if($null -eq $entry.Record){continue}
        try{
            $pidValue=[int]$entry.Record.pid
            if($pidValue -le 0){continue}
            $snapshot=Get-StreetProcessIdentitySnapshot -ProcessId $pidValue
            if([bool]$snapshot.Alive -and [int64]$snapshot.StartTicks -eq [int64]$entry.Record.startTicks){$problems.Add($entry.Name+' PID '+[string]$pidValue+' is still alive')}
        }catch{$problems.Add($entry.Name+' quiescence check failed: '+$_.Exception.Message)}
    }
    try{
        $listeners=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners())
        foreach($port in @($Ports)){if(@($listeners|Where-Object Port -eq $port).Count -gt 0){$problems.Add('private port '+[string]$port+' is still listening')}}
    }catch{$problems.Add('private-port quiescence check failed: '+$_.Exception.Message)}
    if($problems.Count -gt 0){throw ('PORTABLE_RUNTIME_NOT_QUIESCENT: '+($problems.ToArray() -join ' | '))}
    return $true
}

function Test-StreetOpenClawGatewayPluginRepairableFailure {
    param([AllowEmptyString()][string]$Detail)
    if([string]::IsNullOrWhiteSpace($Detail)){return $false}
    # OpenClaw emits these signatures when a managed plugin payload has not
    # converged with the active host package or when startup Doctor installs a
    # configured plugin and requires one clean restart against the final inventory.
    return ([bool]($Detail -match '(?i)missing-openclaw-peer-link|configured plugin payload verification failed|peer link audit failed|plugin migration inputs changed during startup convergence|installed missing configured plugin|plugin not installed'))
}

function Test-StreetOpenClawGatewayPluginConvergenceRestart {
    param([AllowEmptyString()][string]$Detail)
    if([string]::IsNullOrWhiteSpace($Detail)){return $false}
    return ([bool]($Detail -match '(?i)plugin migration inputs changed during startup convergence|installed missing configured plugin'))
}

function Get-StreetOpenClawGatewayPluginIdsFromFailure {
    param([AllowEmptyString()][string]$Detail)
    $ids=New-Object 'System.Collections.Generic.List[string]'
    if([string]::IsNullOrWhiteSpace($Detail)){return @()}
    foreach($pattern in @(
        '(?im)Plugin\s+"(?<id>[A-Za-z0-9][A-Za-z0-9._-]*)"',
        '(?im)plugins inspect\s+(?<id>[A-Za-z0-9][A-Za-z0-9._-]*)\b',
        '(?im)Installed missing configured plugin\s+"(?<id>[A-Za-z0-9][A-Za-z0-9._-]*)"',
        '(?im)plugins\.entries\.(?<id>[A-Za-z0-9][A-Za-z0-9._-]*):\s*plugin not installed',
        '(?im)configured plugin\s+"(?<id>[A-Za-z0-9][A-Za-z0-9._-]*)"\s+is unavailable'
    )){
        foreach($capture in @([regex]::Matches($Detail,$pattern))){
            $id=[string]$capture.Groups['id'].Value
            if([string]::IsNullOrWhiteSpace($id)){continue}
            if(-not($ids.ToArray() -contains $id)){$ids.Add($id)}
        }
    }
    return @($ids.ToArray())
}

function Test-StreetPortableOllamaInferenceSmoke {
    param(
        [Parameter(Mandatory=$true)][string]$OllamaBaseUrl,
        [Parameter(Mandatory=$true)][string]$RequiredTag,
        [ValidateRange(5,600)][int]$TimeoutSeconds=120
    )
    $body=[pscustomobject][ordered]@{
        model=$RequiredTag
        prompt='Reply with one short token: OK'
        stream=$false
        keep_alive='30m'
        options=[pscustomobject][ordered]@{num_predict=1;num_ctx=4096;temperature=0}
    }
    try{
        $response=Invoke-RestMethod -Uri ($OllamaBaseUrl.TrimEnd('/')+'/api/generate') -Method Post -ContentType 'application/json' -Body ($body|ConvertTo-Json -Depth 8 -Compress) -TimeoutSec $TimeoutSeconds -ErrorAction Stop
        $text=''
        if($null -ne $response -and $null -ne $response.PSObject.Properties['response']){$text=[string]$response.response}
        return [pscustomobject]@{Success=$true;Detail=('bounded inference completed; responseChars='+[string]$text.Length)}
    }catch{
        return [pscustomobject]@{Success=$false;Detail=$_.Exception.Message}
    }
}

function Disable-StreetPortableOpenClawPluginForSession {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$RuntimeDirectory,
        [Parameter(Mandatory=$true)][string]$OpenClawPath,
        [Parameter(Mandatory=$true)][string[]]$PluginIds,
        [string]$Reason='Gateway managed-plugin payload/peer-link failure',
        [ValidateRange(30,300)][int]$ValidationTimeoutSeconds=240
    )
    if(-not(Test-Path -LiteralPath $OpenClawPath -PathType Leaf)){throw ('OPENCLAW_PLUGIN_QUARANTINE_FAILED: portable OpenClaw executable is missing: '+$OpenClawPath)}
    $runtime=[IO.Path]::GetFullPath($RuntimeDirectory)
    [void](Assert-StreetPathWithinRoot -Root (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) '.portable-runtime') -Path $runtime -Description 'portable runtime session')
    $activeConfig=[IO.Path]::GetFullPath([string]$env:OPENCLAW_CONFIG_PATH)
    $config=Read-StreetOpenClawConfigObject -Path $activeConfig
    if($null -eq $config.plugins){Set-StreetObjectProperty -Object $config -Name 'plugins' -Value ([pscustomobject]@{})|Out-Null}
    $plugins=$config.plugins
    if($null -eq $plugins.entries){Set-StreetObjectProperty -Object $plugins -Name 'entries' -Value ([pscustomobject]@{})|Out-Null}
    $entries=$plugins.entries
    $critical=New-Object 'System.Collections.Generic.List[string]'
    $disabled=New-Object 'System.Collections.Generic.List[string]'
    $slotValues=@()
    if($null -ne $plugins.PSObject.Properties['slots'] -and $null -ne $plugins.slots){foreach($slot in @('memory','contextEngine')){if($null -ne $plugins.slots.PSObject.Properties[$slot]){$slotValues += [string]$plugins.slots.$slot}}}
    foreach($pluginId in @($PluginIds|Where-Object{-not[string]::IsNullOrWhiteSpace([string]$_)}|Select-Object -Unique)){
        if($pluginId -in @('memory-core','memory-lancedb') -or $slotValues -contains $pluginId){$critical.Add($pluginId);continue}
        $entry=$null
        if($null -ne $entries.PSObject.Properties[$pluginId]){$entry=$entries.PSObject.Properties[$pluginId].Value}
        if($null -eq $entry -or -not($entry -is [pscustomobject])){$entry=[pscustomobject]@{};Set-StreetObjectProperty -Object $entries -Name $pluginId -Value $entry|Out-Null}
        Set-StreetObjectProperty -Object $entry -Name 'enabled' -Value $false|Out-Null
        $disabled.Add($pluginId)
    }
    if($critical.Count -gt 0){throw ('OPENCLAW_PLUGIN_CRITICAL_UNAVAILABLE: refusing to quarantine critical plugin(s): '+($critical.ToArray() -join ', '))}
    if($disabled.Count -eq 0){throw 'OPENCLAW_PLUGIN_QUARANTINE_FAILED: no optional plugin ids were available to quarantine.'}
    $deny=@()
    if($null -ne $plugins.PSObject.Properties['deny'] -and $null -ne $plugins.deny){$deny=@($plugins.deny|ForEach-Object{[string]$_}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})}
    foreach($id in $disabled.ToArray()){if($deny -notcontains $id){$deny += $id}}
    Set-StreetObjectProperty -Object $plugins -Name 'deny' -Value ([object[]]@($deny))|Out-Null
    # Defense in depth for older bundled OpenClaw builds: in addition to the
    # denylist/entry disable, disable a same-id channel and a same-provider web
    # search surface in the isolated session config. The authoritative config is
    # never rewritten, and OpenClaw's machine-state plugin registry is untouched.
    if($null -ne $config.PSObject.Properties['channels'] -and $null -ne $config.channels){
        foreach($pluginId in @($disabled.ToArray())){
            if($null -ne $config.channels.PSObject.Properties[$pluginId]){
                $channelEntry=$config.channels.PSObject.Properties[$pluginId].Value
                if($null -ne $channelEntry -and $channelEntry -is [pscustomobject]){Set-StreetObjectProperty -Object $channelEntry -Name 'enabled' -Value $false|Out-Null}
            }
        }
    }
    if($null -ne $config.PSObject.Properties['tools'] -and $null -ne $config.tools -and $null -ne $config.tools.PSObject.Properties['web'] -and $null -ne $config.tools.web -and $null -ne $config.tools.web.PSObject.Properties['search'] -and $null -ne $config.tools.web.search){
        $search=$config.tools.web.search
        if($null -ne $search.PSObject.Properties['provider']){
            $provider=[string]$search.provider
            foreach($pluginId in @($disabled.ToArray())){if($provider -ieq $pluginId -or $provider -ilike ($pluginId+'-*')){Set-StreetObjectProperty -Object $search -Name 'enabled' -Value $false|Out-Null}}
        }
    }
    $sessionConfig=Join-Path $runtime ('openclaw-session-quarantine-'+[guid]::NewGuid().ToString('N')+'.json')
    Write-StreetJsonAtomic -Path $sessionConfig -Object $config -Depth 100
    $authoritativeConfigHash=Get-StreetFileSha256Atomic -Path $activeConfig
    $verify=Read-StreetOpenClawConfigObject -Path $sessionConfig
    foreach($id in @($disabled.ToArray())){
        $entry=$null
        if($null -ne $verify.plugins -and $null -ne $verify.plugins.entries -and $null -ne $verify.plugins.entries.PSObject.Properties[$id]){$entry=$verify.plugins.entries.PSObject.Properties[$id].Value}
        if($null -eq $entry -or $null -eq $entry.PSObject.Properties['enabled'] -or [bool]$entry.enabled){Remove-Item -LiteralPath $sessionConfig -Force -ErrorAction SilentlyContinue;throw ('OPENCLAW_PLUGIN_QUARANTINE_FAILED: isolated config did not preserve disabled plugin '+$id+'.')}
    }
    if((Get-StreetFileSha256Atomic -Path $activeConfig) -cne $authoritativeConfigHash){Remove-Item -LiteralPath $sessionConfig -Force -ErrorAction SilentlyContinue;throw 'OPENCLAW_PLUGIN_QUARANTINE_FAILED: authoritative OpenClaw config changed while preparing targeted quarantine.'}
    $env:OPENCLAW_CONFIG_PATH=$sessionConfig
    $diagnosticRoot=Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'PortableDiagnostics\startup'
    New-Item -ItemType Directory -Path $diagnosticRoot -Force|Out-Null
    $record=[pscustomobject][ordered]@{schemaVersion=2;createdAt=(Get-Date).ToString('o');status='DEGRADED';capability='OPENCLAW_PLUGIN';plugins=@($disabled.ToArray());reason=$Reason;authoritativeConfigUnchanged=$true;sessionConfig=$sessionConfig;validationMode='structural-delta-plus-gateway-startupz'}
    Write-StreetJsonAtomic -Path (Join-Path $diagnosticRoot 'DEGRADED-CAPABILITIES-LATEST.json') -Object $record -Depth 8
    return [pscustomobject]@{Success=$true;Plugins=@($disabled.ToArray());ConfigPath=$sessionConfig;Diagnostic=(Join-Path $diagnosticRoot 'DEGRADED-CAPABILITIES-LATEST.json')}
}

function Disable-StreetPortableOpenClawAllPluginsForSession {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$RuntimeDirectory,
        [Parameter(Mandatory=$true)][string]$OpenClawPath,
        [string]$Reason='Gateway remained blocked by managed-plugin discovery/verification after targeted quarantine',
        [ValidateRange(30,300)][int]$ValidationTimeoutSeconds=240
    )
    if(-not(Test-Path -LiteralPath $OpenClawPath -PathType Leaf)){throw ('OPENCLAW_PLUGIN_CORE_ONLY_FAILED: portable OpenClaw executable is missing: '+$OpenClawPath)}
    $runtime=[IO.Path]::GetFullPath($RuntimeDirectory)
    [void](Assert-StreetPathWithinRoot -Root (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) '.portable-runtime') -Path $runtime -Description 'portable runtime session')
    $activeConfig=[IO.Path]::GetFullPath([string]$env:OPENCLAW_CONFIG_PATH)
    $config=Read-StreetOpenClawConfigObject -Path $activeConfig
    if($null -eq $config.plugins){Set-StreetObjectProperty -Object $config -Name 'plugins' -Value ([pscustomobject]@{})|Out-Null}
    $plugins=$config.plugins
    # OpenClaw documents plugins.enabled=false as a global discovery/load off switch.
    # Use it only in the isolated per-launch config. F103 also strips the retired
    # plugins.installs compatibility surface from this isolated copy so OpenClaw
    # 2026.9.2 cannot repopulate a stale host-bound install record while core-only
    # containment is active. The authoritative config is never rewritten.
    Set-StreetObjectProperty -Object $plugins -Name 'enabled' -Value $false|Out-Null
    # Core-only means the session must stop *requesting* external plugins as well as
    # stop loading them. OpenClaw 2026.9.2 startup convergence may auto-install missing configured
    # plugins before the Gateway listener starts, then intentionally exit because the
    # migration inputs changed. An empty session-local entries map plus no slots/allow/
    # deny/load/install metadata prevents that convergence loop without touching USB
    # authoritative configuration.
    $removedPluginEntryIds=@()
    if($null -ne $plugins.PSObject.Properties['entries'] -and $null -ne $plugins.entries){$removedPluginEntryIds=@($plugins.entries.PSObject.Properties|ForEach-Object{[string]$_.Name}|Where-Object{-not[string]::IsNullOrWhiteSpace($_)})}
    Set-StreetObjectProperty -Object $plugins -Name 'entries' -Value ([pscustomobject]@{})|Out-Null
    $removedPluginConfigFields=New-Object 'System.Collections.Generic.List[string]'
    foreach($pluginField in @('installs','allow','deny','load','slots')){
        if($null -ne $plugins.PSObject.Properties[$pluginField]){$plugins.PSObject.Properties.Remove($pluginField);$removedPluginConfigFields.Add($pluginField)}
    }
    $retiredInstallMetadataRemoved=($removedPluginConfigFields.ToArray() -contains 'installs')
    $webSearchDisabled=$false
    if($null -ne $config.PSObject.Properties['tools'] -and $null -ne $config.tools -and $null -ne $config.tools.PSObject.Properties['web'] -and $null -ne $config.tools.web -and $null -ne $config.tools.web.PSObject.Properties['search'] -and $null -ne $config.tools.web.search){
        Set-StreetObjectProperty -Object $config.tools.web.search -Name 'enabled' -Value $false|Out-Null
        if($null -ne $config.tools.web.search.PSObject.Properties['provider']){$config.tools.web.search.PSObject.Properties.Remove('provider')}
        $webSearchDisabled=$true
    }
    if($null -ne $config.PSObject.Properties['channels']){Set-StreetObjectProperty -Object $config -Name 'channels' -Value ([pscustomobject]@{})|Out-Null}
    $authoritativeConfigHash=Get-StreetFileSha256Atomic -Path $activeConfig
    $sessionConfig=Join-Path $runtime ('openclaw-session-core-only-'+[guid]::NewGuid().ToString('N')+'.json')
    Write-StreetJsonAtomic -Path $sessionConfig -Object $config -Depth 100
    # F71: the active config already passed the mandatory full OpenClaw validator before
    # gateway startup. Core-only fallback changes exactly one documented session-local
    # boolean (plugins.enabled=false). Re-running the full plugin/schema validator here
    # can spend another 240 seconds loading the same broken plugin graph and was proven
    # by the F70 hardware run to time out. Validate the delta structurally, prove the
    # authoritative config did not change, then let the bounded gateway /startupz proof
    # be the runtime validator for this degraded session.
    $verify=Read-StreetOpenClawConfigObject -Path $sessionConfig
    if($null -eq $verify.plugins -or $null -eq $verify.plugins.PSObject.Properties['enabled'] -or [bool]$verify.plugins.enabled){
        Remove-Item -LiteralPath $sessionConfig -Force -ErrorAction SilentlyContinue
        throw 'OPENCLAW_PLUGIN_CORE_ONLY_FAILED: isolated core-only config did not preserve plugins.enabled=false.'
    }
    if($null -eq $verify.plugins.PSObject.Properties['entries'] -or $null -eq $verify.plugins.entries -or @($verify.plugins.entries.PSObject.Properties).Count -ne 0){
        Remove-Item -LiteralPath $sessionConfig -Force -ErrorAction SilentlyContinue
        throw 'OPENCLAW_PLUGIN_CORE_ONLY_FAILED: isolated core-only config still requests plugin entries.'
    }
    if((Get-StreetFileSha256Atomic -Path $activeConfig) -cne $authoritativeConfigHash){
        Remove-Item -LiteralPath $sessionConfig -Force -ErrorAction SilentlyContinue
        throw 'OPENCLAW_PLUGIN_CORE_ONLY_FAILED: authoritative OpenClaw config changed while preparing core-only session.'
    }
    $pluginIndexGuard=$null
    $localCacheRoot=[string]$env:STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT
    if(-not[string]::IsNullOrWhiteSpace($localCacheRoot)){
        if(-not(Get-Command Enter-StreetPortableOpenClawCoreOnlyPluginIndexGuard -CommandType Function -ErrorAction SilentlyContinue)){
            Remove-Item -LiteralPath $sessionConfig -Force -ErrorAction SilentlyContinue
            throw 'OPENCLAW_PLUGIN_CORE_ONLY_FAILED: local-cache plugin-index guard is unavailable.'
        }
        $portablePython=Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'Runtime\Python\python.exe'
        try{
            $pluginIndexGuard=Enter-StreetPortableOpenClawCoreOnlyPluginIndexGuard -PortableRoot $PortableRoot -LocalRoot $localCacheRoot -OpenClawStateRoot ([string]$env:OPENCLAW_STATE_DIR) -RuntimeDirectory $runtime -PythonPath $portablePython
        }catch{
            Remove-Item -LiteralPath $sessionConfig -Force -ErrorAction SilentlyContinue
            throw ('OPENCLAW_PLUGIN_CORE_ONLY_FAILED: reversible local plugin-index containment could not be established. '+$_.Exception.Message)
        }
    }
    $env:OPENCLAW_CONFIG_PATH=$sessionConfig
    $diagnosticRoot=Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'PortableDiagnostics\startup'
    New-Item -ItemType Directory -Path $diagnosticRoot -Force|Out-Null
    $guardActive=($null -ne $pluginIndexGuard -and $null -ne $pluginIndexGuard.PSObject.Properties['guarded'] -and [bool]$pluginIndexGuard.guarded)
    $record=[pscustomobject][ordered]@{schemaVersion=4;createdAt=(Get-Date).ToString('o');status='DEGRADED';capability='OPENCLAW_PLUGINS';mode='CORE-ONLY';reason=$Reason;authoritativeConfigUnchanged=$true;sessionConfig=$sessionConfig;validationMode='structural-delta-plus-gateway-startupz';retiredInstallMetadataRemoved=[bool]$retiredInstallMetadataRemoved;removedPluginEntryIds=@($removedPluginEntryIds);removedPluginConfigFields=@($removedPluginConfigFields.ToArray());webSearchDisabled=[bool]$webSearchDisabled;channelsCleared=$true;localPluginIndexGuardActive=[bool]$guardActive;localPluginIndexGuardDetail=$(if($null -ne $pluginIndexGuard){[string]$pluginIndexGuard.detail}else{'not-applicable-direct-usb'})}
    Write-StreetJsonAtomic -Path (Join-Path $diagnosticRoot 'DEGRADED-CAPABILITIES-LATEST.json') -Object $record -Depth 8
    return [pscustomobject]@{Success=$true;Mode='CORE-ONLY';ConfigPath=$sessionConfig;Diagnostic=(Join-Path $diagnosticRoot 'DEGRADED-CAPABILITIES-LATEST.json');PluginIndexGuardActive=[bool]$guardActive}
}


function Invoke-StreetPortableGatewayControl {
    param([Parameter(Mandatory=$true)][string]$Action,[int]$TimeoutSeconds=240,[string]$ProgressPath='')
    $proc=$null;$lock=$null;$session=$null
    try{
        if($Action -notin @('start','restart','stop')){throw 'Portable mode refuses installed Gateway service operations.'}
        $session=Get-StreetPortableSession
        $lockPath=Join-Path $session.Directory 'gateway-control.lock.json'
        $lock=Enter-StreetControllerLock -LockPath $lockPath -ControllerName 'Private portable Gateway control' -Mode 'portable-gateway'
        $pidPath=Join-Path $session.Directory 'gateway-process.json'
        if(Test-Path -LiteralPath $pidPath -PathType Leaf){
            $owned=Read-StreetPortableJsonBounded -Path $pidPath -MaximumBytes 65536 -Description 'portable gateway process identity'
            Stop-StreetPortableOwnedProcess -Record $owned
            Remove-Item -LiteralPath $pidPath -Force
        }
        if($Action -eq 'stop'){return [pscustomobject]@{Success=$true;ExitCode=0;Output='Private Gateway stopped.';TimedOut=$false;Cancelled=$false;ForcedCleanup=$false}}
        $port=[int]$session.Record.gatewayPort
        if($port -ne 18790){throw 'Unexpected private Gateway port.'}
        $listeners=@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()|Where-Object Port -eq $port)
        if($listeners.Count -gt 0){$ownerDiag=Get-StreetPortablePortOwnerDiagnostic -Port $port;throw ('Private Gateway port 18790 is already in use; no existing process was adopted or killed. '+$ownerDiag)}
        $runner=Join-Path $session.Root 'Application/tools/RUN-STREET-PORTABLE-GATEWAY.ps1'
        $processArguments=Get-StreetPowerShellFileArguments -ScriptPath $runner -Arguments @('-OpenClawPath',[string]$session.Record.openclawPath,'-Port',[string]$port)
        $params=@{FilePath=(Get-StreetPowerShellExecutable);ArgumentList=(@($processArguments|ForEach-Object{ConvertTo-StreetNativeArgument $_}) -join ' ');PassThru=$true;WorkingDirectory=$session.Directory;RedirectStandardOutput=(Join-Path $session.Directory 'gateway.stdout.txt');RedirectStandardError=(Join-Path $session.Directory 'gateway.stderr.txt');ErrorAction='Stop'}
        if(Test-StreetHostWindows){$params.WindowStyle='Hidden'}
        $proc=Start-Process @params
        $gatewayIdentity=Get-StreetProcessIdentitySnapshot -ProcessId ([int]$proc.Id)
        if(-not [bool]$gatewayIdentity.Alive){try{$proc.Kill()}catch{};throw 'Could not establish private Gateway process identity.'}
        $identity=[pscustomobject]@{pid=$proc.Id;startTicks=[int64]$gatewayIdentity.StartTicks}
        Write-StreetJsonAtomic -Path $pidPath -Object $identity
        $gatewayLimit=[math]::Min(600,[math]::Max(10,$TimeoutSeconds))
        Write-Host ('Portable startup: waiting for private OpenClaw gateway readiness ('+[string]$gatewayLimit+'s max)...') -ForegroundColor Cyan
        $clock=[Diagnostics.Stopwatch]::StartNew();$ready=$false;$lastGatewayNotice=-1;$lastGatewayProbe=$null
        while($clock.Elapsed.TotalSeconds -lt $gatewayLimit){
            if($proc.HasExited){$diag=Get-StreetPortableGatewayDiagnosticTail -SessionDirectory $session.Directory -Port $port -Process $proc;throw ('Private Gateway exited before becoming ready. '+$diag)}
            $lastGatewayProbe=Invoke-StreetPortableGatewayHttpProbe -Port $port -Mode startup -TimeoutSeconds 2
            if([bool]$lastGatewayProbe.Ready){$ready=$true;break}
            $elapsed=[int][Math]::Floor($clock.Elapsed.TotalSeconds)
            # A fatal OpenClaw exit can leave its PowerShell bridge alive. Detect an
            # explicit terminal error in this owned session instead of spending 20m polling /startupz.
            if($elapsed -ge 10 -and ($elapsed % 10) -le 2){
                $fatalTail=Get-StreetPortableGatewayDiagnosticTail -SessionDirectory $session.Directory -Port $port -Process $proc -TailLines 8
                if([string]$fatalTail -match '(?i)Gateway failed to start:'){throw ('OPENCLAW_GATEWAY_TERMINAL_START_FAILURE: '+[string]$fatalTail)}
            }
            if($elapsed -ge 5 -and ($lastGatewayNotice -lt 0 -or ($elapsed-$lastGatewayNotice) -ge 5)){
                $waitDetail=('elapsed '+$elapsed+'s / '+[int]$gatewayLimit+'s | '+[string]$lastGatewayProbe.Detail+' | '+(Get-StreetPortableGatewayDiagnosticTail -SessionDirectory $session.Directory -Port $port -Process $proc -TailLines 4))
                Write-Host ('Portable startup: OpenClaw gateway still starting | '+$waitDetail) -ForegroundColor DarkCyan
                if(-not[string]::IsNullOrWhiteSpace($ProgressPath) -and (Get-Command Write-StreetPortableWorkerProgress -CommandType Function -ErrorAction SilentlyContinue)){try{Write-StreetPortableWorkerProgress -Path $ProgressPath -Phase 'gateway-readiness-wait' -Detail $waitDetail}catch{}}
                $lastGatewayNotice=$elapsed
            }
            Start-Sleep -Milliseconds 500
        }
        if(-not $ready){$diag=Get-StreetPortableGatewayDiagnosticTail -SessionDirectory $session.Directory -Port $port -Process $proc;$probeDetail=if($null -ne $lastGatewayProbe){[string]$lastGatewayProbe.Detail}else{'startup probe unavailable'};throw ('Private Gateway did not become startup-ready within '+[string]$gatewayLimit+' seconds. '+$probeDetail+'; '+$diag)}
        return [pscustomobject]@{Success=$true;ExitCode=0;Output='Private foreground Gateway ready on loopback:18790; installed host services untouched.';TimedOut=$false;Cancelled=$false;ForcedCleanup=$false}
    }catch{
        $message=$_.Exception.Message
        $gatewayEvidence=''
        if($null -ne $session){
            $activeConfig=if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_CONFIG_PATH)){[string]$env:OPENCLAW_CONFIG_PATH}else{''}
            $gatewayEvidence=Save-StreetPortableGatewayFailureEvidence -PortableRoot ([string]$session.Root) -SessionDirectory ([string]$session.Directory) -ActiveConfigPath $activeConfig -Detail $message -Port $(if($null -ne $session.Record){[int]$session.Record.gatewayPort}else{18790}) -Process $proc
            if(-not[string]::IsNullOrWhiteSpace($gatewayEvidence)){$message+=' GatewayEvidence='+$gatewayEvidence}
        }
        if($null -ne $proc){try{if($null -ne $identity){Stop-StreetPortableOwnedProcess -Record $identity}else{$proc.Kill()}}catch{$message+=' Cleanup: '+$_.Exception.Message}}
        return [pscustomobject]@{Success=$false;ExitCode=1;Output=$message;TimedOut=$false;Cancelled=$false;ForcedCleanup=$false}
    }finally{if($null -ne $lock){Exit-StreetControllerLock -LockPath $lockPath -LockRecord $lock}}
}

function Repair-StreetPortableInterruptedOpenClawConfigCommit {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot);$coord=Join-Path $root '.portable-runtime';$journalPath=Join-Path $coord 'openclaw-config-commit.json'
    if(-not(Test-Path -LiteralPath $journalPath -PathType Leaf)){return [pscustomobject]@{Recovered=$false}}
    $journal=Read-StreetPortableJsonBounded -Path $journalPath -MaximumBytes 131072 -Description 'OpenClaw config commit journal'
    if([int]$journal.schemaVersion -ne 2){throw 'OPENCLAW_CONFIG_COMMIT_RECOVERY_UNTRUSTED: legacy or unknown journal schema lacks independently recorded rollback identity; evidence was preserved.'}
    $target=Join-Path $root 'OpenClawState/openclaw.json'
    if([string]$journal.target -cne [IO.Path]::GetFullPath($target)){throw 'OpenClaw config commit journal target does not match this portable root.'}
    if([string]$journal.originalSha256 -notmatch '^[0-9a-f]{64}$' -or [string]$journal.candidateSha256 -notmatch '^[0-9a-f]{64}$'){throw 'OPENCLAW_CONFIG_COMMIT_IDENTITY_MISMATCH: journal SHA identities are invalid.'}
    $backup=[IO.Path]::GetFullPath([string]$journal.backup)
    [void](Assert-StreetPathWithinRoot -Root $coord -Path $backup -Description 'OpenClaw config commit backup')
    [void](Assert-StreetNoReparsePointAncestors -Path $backup -AllowMissingLeaf -Description 'OpenClaw config commit backup')
    if((Split-Path -Leaf $backup) -notmatch '^openclaw-config-backup-[0-9a-fA-F]{32}\.json$'){throw 'OPENCLAW_CONFIG_COMMIT_IDENTITY_MISMATCH: recovery backup is not an owned OpenClaw config backup.'}
    if(-not(Test-Path -LiteralPath $backup -PathType Leaf)){throw 'Interrupted OpenClaw config commit has no recovery backup; authoritative config cannot be repaired automatically.'}
    $backupSha=Get-StreetPortableFileSha256 -Path $backup
    if($backupSha -cne [string]$journal.originalSha256){throw 'OPENCLAW_CONFIG_COMMIT_BACKUP_HASH_MISMATCH: rollback backup was preserved and no mutation was attempted.'}
    $actual='';if(Test-Path -LiteralPath $target -PathType Leaf){$actual=Get-StreetPortableFileSha256 -Path $target}
    if($actual -ceq [string]$journal.candidateSha256){
        Remove-Item -LiteralPath $backup -Force -ErrorAction Stop;Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
        Write-Host 'Portable OpenClaw config recovery: validated candidate had already committed; journal cleanup completed.' -ForegroundColor Green
        return [pscustomobject]@{Recovered=$true;Committed=$true}
    }
    $temp=New-StreetAtomicSiblingPath -TargetPath $target
    try{
        Copy-Item -LiteralPath $backup -Destination $temp -Force -ErrorAction Stop
        if((Get-StreetPortableFileSha256 -Path $temp) -cne [string]$journal.originalSha256){throw 'OpenClaw rollback staging hash mismatch.'}
        Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $target
        if((Get-StreetPortableFileSha256 -Path $target) -cne [string]$journal.originalSha256){throw 'OpenClaw config rollback read-back hash mismatch; recovery evidence retained.'}
    }finally{if(Test-Path -LiteralPath $temp -PathType Leaf){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
    Remove-Item -LiteralPath $backup -Force -ErrorAction Stop;Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
    Write-Host 'Portable OpenClaw config recovery: interrupted commit rolled back to the verified prior authoritative config.' -ForegroundColor Yellow
    return [pscustomobject]@{Recovered=$true;Committed=$false}
}

function Commit-StreetPortableValidatedOpenClawConfig {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)][string]$ValidatedConfigPath)
    $root=[IO.Path]::GetFullPath($PortableRoot);$usbTarget=Join-Path $root 'OpenClawState/openclaw.json';$coord=Join-Path $root '.portable-runtime'
    $activeStateRoot=if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_STATE_DIR)){[IO.Path]::GetFullPath([string]$env:OPENCLAW_STATE_DIR)}else{Join-Path $root 'OpenClawState'}
    $target=Join-Path $activeStateRoot 'openclaw.json'
    if(-not(Test-Path -LiteralPath $ValidatedConfigPath -PathType Leaf)){throw 'Validated OpenClaw candidate is missing.'}
    if(-not(Test-Path -LiteralPath $target -PathType Leaf)){throw 'Active portable OpenClaw config is missing.'}
    $usingUsbTarget=([IO.Path]::GetFullPath($target)).Equals([IO.Path]::GetFullPath($usbTarget),(Get-StreetPathComparison))
    if(-not $usingUsbTarget){
        $temp=New-StreetAtomicSiblingPath -TargetPath $target
        try{
            Copy-Item -LiteralPath $ValidatedConfigPath -Destination $temp -Force -ErrorAction Stop
            $candidateSha=Get-StreetPortableFileSha256 -Path $ValidatedConfigPath
            Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $target
            if((Get-StreetPortableFileSha256 -Path $target) -cne $candidateSha){throw 'Local OpenClaw config hash does not match the validated candidate after atomic commit.'}
            return [pscustomobject]@{Success=$true;Sha256=$candidateSha;Target=$target;LocalCache=$true}
        }finally{Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
    }
    New-Item -ItemType Directory -Path $coord -Force|Out-Null
    [void](Repair-StreetPortableInterruptedOpenClawConfigCommit -PortableRoot $root)
    $candidateSha=Get-StreetPortableFileSha256 -Path $ValidatedConfigPath
    $originalSha=Get-StreetPortableFileSha256 -Path $target
    $backup=Join-Path $coord ('openclaw-config-backup-'+[guid]::NewGuid().ToString('N')+'.json')
    Copy-Item -LiteralPath $target -Destination $backup -Force -ErrorAction Stop
    if((Get-StreetPortableFileSha256 -Path $backup) -cne $originalSha){throw 'OPENCLAW_CONFIG_BACKUP_VERIFY_FAILED: authoritative config was not changed.'}
    $journalPath=Join-Path $coord 'openclaw-config-commit.json'
    $journal=[pscustomobject][ordered]@{schemaVersion=2;target=[IO.Path]::GetFullPath($target);backup=[IO.Path]::GetFullPath($backup);originalSha256=$originalSha;candidateSha256=$candidateSha;phase='prepared';createdAt=(Get-Date).ToString('o')}
    Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 6
    try{
        $temp=New-StreetAtomicSiblingPath -TargetPath $target
        try{Copy-Item -LiteralPath $ValidatedConfigPath -Destination $temp -Force;Replace-StreetFileAtomically -SourceTempPath $temp -DestinationPath $target}finally{Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
        if((Get-StreetPortableFileSha256 -Path $target) -cne $candidateSha){throw 'Authoritative OpenClaw config hash does not match the validated candidate after atomic commit.'}
        $journal.phase='committed';Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 6
        Remove-Item -LiteralPath $backup -Force -ErrorAction Stop;Remove-Item -LiteralPath $journalPath -Force -ErrorAction Stop
        return [pscustomobject]@{Success=$true;Sha256=$candidateSha;Target=$target}
    }catch{
        $message=$_.Exception.Message
        try{[void](Repair-StreetPortableInterruptedOpenClawConfigCommit -PortableRoot $root)}catch{$message+=' | config rollback error: '+$_.Exception.Message}
        throw $message
    }
}
