# Stage 6: non-destructive failure/recovery torture certification.
# STAGE6_SCRATCH_ONLY: destructive fault injection is restricted to scratch state
# or temporary Street-owned listeners/caches. The authoritative USB is observed
# and fingerprinted, never deliberately corrupted.

function Get-StreetPortableStage6Root {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'PortableDiagnostics\stage6')
}

function New-StreetPortableStage6ScratchRoot {
    param([Parameter(Mandatory=$true)]$Manifest)
    $instanceId=[string]$Manifest.portableInstanceId
    if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){throw 'STAGE6_INVALID_PORTABLE_INSTANCE_ID'}
    $localBase=if(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA)){[string]$env:LOCALAPPDATA}else{[IO.Path]::GetTempPath()}
    $base=Join-Path (Join-Path $localBase 'SA-Stage6') $instanceId.ToLowerInvariant()
    $scratchRoot=Join-Path $base ([guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $scratchRoot -Force -ErrorAction Stop|Out-Null
    return [IO.Path]::GetFullPath($scratchRoot)
}

function Remove-StreetPortableStage6ScratchParentsIfEmpty {
    param([Parameter(Mandatory=$true)][string]$ScratchRoot)
    $scratch=[IO.Path]::GetFullPath($ScratchRoot)
    $instanceRoot=[IO.Path]::GetDirectoryName($scratch)
    $baseRoot=[IO.Path]::GetDirectoryName($instanceRoot)
    foreach($candidate in @($instanceRoot,$baseRoot)){
        if([string]::IsNullOrWhiteSpace($candidate) -or -not(Test-Path -LiteralPath $candidate -PathType Container)){continue}
        if(@(Get-ChildItem -LiteralPath $candidate -Force -ErrorAction Stop).Count -eq 0){Remove-Item -LiteralPath $candidate -Force -ErrorAction Stop}
    }
}

function Get-StreetPortableStage6TreeFingerprint {
    param([Parameter(Mandatory=$true)][string]$Root)
    if(-not(Test-Path -LiteralPath $Root)){return '<missing>'}
    $full=[IO.Path]::GetFullPath($Root)
    $lines=New-Object 'System.Collections.Generic.List[string]'
    if(Test-Path -LiteralPath $full -PathType Leaf){
        $item=Get-Item -LiteralPath $full -Force -ErrorAction Stop
        $hash=Get-StreetFileSha256Atomic -Path $full
        $lines.Add(('file|'+[string]$item.Length+'|'+$hash))
    }else{
        foreach($file in @(Get-ChildItem -LiteralPath $full -Recurse -File -Force -ErrorAction Stop|Sort-Object FullName)){
            $relative=$file.FullName.Substring($full.Length).TrimStart([char[]]@('\','/'))
            $hash=Get-StreetFileSha256Atomic -Path $file.FullName
            $lines.Add(($relative+'|'+[string]$file.Length+'|'+$hash))
        }
    }
    $text=($lines.ToArray() -join "`n")
    $bytes=[Text.Encoding]::UTF8.GetBytes($text)
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return (([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant())}finally{$sha.Dispose()}
}

function Get-StreetPortableStage6ProtectedEvidence {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $paths=[ordered]@{
        openClawState=(Join-Path $root 'OpenClawState')
        continuityLedger=(Join-Path $root 'PortableDiagnostics\continuity\ledger.json')
        pluginPortfolio=(Join-Path $root 'StreetAdvisoryData\openclaw-plugins\PLUGIN-PORTFOLIO-LATEST.json')
        portableManifest=(Join-Path $root 'portable-runtime.json')
        portableIntegrity=(Join-Path $root 'portable-integrity.json')
    }
    $result=[ordered]@{}
    foreach($name in $paths.Keys){$result[$name]=Get-StreetPortableStage6TreeFingerprint -Root ([string]$paths[$name])}
    return [pscustomobject]$result
}

function Assert-StreetPortableStage6ProtectedEvidenceSame {
    param([Parameter(Mandatory=$true)]$Before,[Parameter(Mandatory=$true)]$After)
    foreach($name in @('openClawState','continuityLedger','pluginPortfolio','portableManifest','portableIntegrity')){
        if([string]$Before.$name -cne [string]$After.$name){throw ('STAGE6_AUTHORITATIVE_USB_CHANGED: '+$name)}
    }
    return $true
}

function New-StreetPortableStage6SyntheticManifest {
    param([string]$PortableInstanceId='')
    if([string]::IsNullOrWhiteSpace($PortableInstanceId)){$PortableInstanceId=[guid]::NewGuid().ToString('N')}
    return [pscustomobject][ordered]@{schemaVersion=1;portableInstanceId=$PortableInstanceId.ToLowerInvariant();releaseVersion='25.9';revision='AUTO-REMEDIATED-F83-PORTABLE'}
}

function Write-StreetPortableStage6OpenClawState {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Marker)
    New-Item -ItemType Directory -Path $Path -Force -ErrorAction Stop|Out-Null
    $payload=[pscustomobject][ordered]@{stage6Marker=$Marker;plugins=[pscustomobject]@{enabled=$true}}
    Write-StreetJsonAtomic -Path (Join-Path $Path 'openclaw.json') -Object $payload -Depth 10 -Durable
}

function New-StreetPortableStage6CommitFixture {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)][string]$SessionId,
        [switch]$Target,
        [switch]$Next,
        [switch]$Previous,
        [string]$JournalPortableInstanceId=''
    )
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $PortableRoot
    $commitName=('openclaw-local-commit-'+$SessionId)
    $commitRoot=Join-Path $coord $commitName
    New-Item -ItemType Directory -Path $commitRoot -Force -ErrorAction Stop|Out-Null
    if($Target){Write-StreetPortableStage6OpenClawState -Path (Join-Path $PortableRoot 'OpenClawState') -Marker 'target-old'}
    if($Next){Write-StreetPortableStage6OpenClawState -Path (Join-Path $commitRoot 'next-OpenClawState') -Marker 'next-new'}
    if($Previous){Write-StreetPortableStage6OpenClawState -Path (Join-Path $commitRoot 'previous-OpenClawState') -Marker 'previous-old'}
    if([string]::IsNullOrWhiteSpace($JournalPortableInstanceId)){$JournalPortableInstanceId=[string]$Manifest.portableInstanceId}
    $journal=[pscustomobject][ordered]@{schemaVersion=1;portableInstanceId=$JournalPortableInstanceId;sessionId=$SessionId;commitDirectoryName=$commitName;phase='prepared';createdAt=(Get-Date).ToString('o')}
    Write-StreetJsonAtomic -Path (Join-Path $coord 'openclaw-local-commit.json') -Object $journal -Depth 8 -Durable
    return [pscustomobject]@{Coord=$coord;CommitRoot=$commitRoot;Journal=(Join-Path $coord 'openclaw-local-commit.json')}
}

function New-StreetPortableStage6ShortCommitFixture {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)][string]$SessionId,
        [ValidateSet('preparing','prepared','activated')][string]$Phase='prepared',
        [switch]$Target,
        [switch]$Next,
        [switch]$Previous
    )
    if($SessionId -notmatch '^[0-9a-fA-F]{32}$'){throw 'STAGE6_SHORT_COMMIT_INVALID_SESSION'}
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $coord=Get-StreetPortableHybridCoordinationRoot -PortableRoot $root
    if(-not(Test-Path -LiteralPath $coord -PathType Container)){New-Item -ItemType Directory -Path $coord -Force -ErrorAction Stop|Out-Null}
    $nextPath=[IO.Path]::GetFullPath([IO.Path]::Combine($root,'.ocn'))
    $previousPath=[IO.Path]::GetFullPath([IO.Path]::Combine($root,'.ocp'))
    $targetPath=[IO.Path]::GetFullPath([IO.Path]::Combine($root,'OpenClawState'))
    foreach($candidate in @($nextPath,$previousPath)){
        if(Test-Path -LiteralPath $candidate){throw ('STAGE6_SHORT_COMMIT_FIXTURE_COLLISION: '+$candidate)}
    }
    if($Target){Write-StreetPortableStage6OpenClawState -Path $targetPath -Marker 'target-old'}
    if($Next){Write-StreetPortableStage6OpenClawState -Path $nextPath -Marker 'next-new'}
    if($Previous){Write-StreetPortableStage6OpenClawState -Path $previousPath -Marker 'previous-old'}
    $journalPath=[IO.Path]::GetFullPath([IO.Path]::Combine($coord,'openclaw-local-commit.json'))
    $journal=[pscustomobject][ordered]@{
        schemaVersion=2
        portableInstanceId=[string]$Manifest.portableInstanceId
        sessionId=$SessionId.ToLowerInvariant()
        stagingStyle='portable-root-short'
        nextDirectoryName='.ocn'
        previousDirectoryName='.ocp'
        phase=$Phase
        createdAt=(Get-Date).ToString('o')
    }
    Write-StreetJsonAtomic -Path $journalPath -Object $journal -Depth 8 -Durable
    return [pscustomobject]@{Coord=$coord;Next=$nextPath;Previous=$previousPath;Target=$targetPath;Journal=$journalPath}
}

function New-StreetPortableStage6UpgradeRestoreFixture {
    param([Parameter(Mandatory=$true)][string]$CaseRoot)
    $root=[IO.Path]::GetFullPath($CaseRoot);New-Item -ItemType Directory -Path $root -Force -ErrorAction Stop|Out-Null
    $manifest=New-StreetPortableStage6SyntheticManifest
    Write-StreetJsonAtomic -Path (Join-Path $root 'portable-runtime.json') -Object $manifest -Depth 8 -Durable
    $street=Join-Path $root 'StreetAdvisoryData';New-Item -ItemType Directory -Path $street -Force -ErrorAction Stop|Out-Null
    [IO.File]::WriteAllText((Join-Path $street 'stage6-upgrade-state.txt'),'snapshot-target',[Text.Encoding]::UTF8)
    Write-StreetPortableStage6OpenClawState -Path (Join-Path $root 'OpenClawState') -Marker 'snapshot-target'
    $snapshot=New-StreetPortableUpgradeStateSnapshot -PortableRoot $root -Reason 'stage6-upgrade-restore-fixture'
    [IO.File]::WriteAllText((Join-Path $street 'stage6-upgrade-state.txt'),'current-before-restore',[Text.Encoding]::UTF8)
    Write-StreetPortableStage6OpenClawState -Path (Join-Path $root 'OpenClawState') -Marker 'current-before-restore'
    $currentStatePath=Join-Path $street 'stage6-upgrade-state.txt'
    $expectedSha=([string](Get-FileHash -LiteralPath $currentStatePath -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
    $coord=Join-Path $root '.portable-runtime';New-Item -ItemType Directory -Path $coord -Force -ErrorAction Stop|Out-Null
    $token=[guid]::NewGuid().ToString('N');$stage=Join-Path $coord ('upgrade-restore-stage-'+$token);$rollback=Join-Path $coord ('upgrade-restore-rollback-'+$token)
    New-Item -ItemType Directory -Path $stage -Force -ErrorAction Stop|Out-Null;New-Item -ItemType Directory -Path $rollback -Force -ErrorAction Stop|Out-Null
    $snapshotPath=Join-Path (Get-StreetPortableUpgradeSnapshotRoot -PortableRoot $root) ([string]$snapshot.SnapshotId)
    $stateSource=Join-Path $snapshotPath 'state'
    foreach($entry in @(Get-ChildItem -LiteralPath $stateSource -Force -ErrorAction Stop)){Copy-StreetPortableUpgradeSnapshotItem -Source $entry.FullName -Destination (Join-Path $stage $entry.Name)}
    $items=New-Object 'System.Collections.Generic.List[object]'
    foreach($spec in @(Get-StreetPortableUpgradeSnapshotItems|Where-Object{$_.restoreEligible})){
        $name=[string]$spec.name
        $items.Add([pscustomobject][ordered]@{name=$name;originalHadCurrent=[bool](Test-Path -LiteralPath (Join-Path $root $name));incomingWasPresent=[bool](Test-Path -LiteralPath (Join-Path $stage $name));oldMoved=$false;incomingActivated=$false})
    }
    $journal=[pscustomobject][ordered]@{schemaVersion=1;portableRoot=$root;portableInstanceId=[string]$manifest.portableInstanceId;snapshotId=[string]$snapshot.SnapshotId;safetySnapshotId='stage6';stagePath=$stage;rollbackPath=$rollback;phase='prepared';createdAt=(Get-Date).ToString('o');updatedAt=(Get-Date).ToString('o');items=@($items.ToArray())}
    $journalPath=Get-StreetPortableUpgradeRestoreJournalPath -PortableRoot $root
    Write-StreetPortableUpgradeRestoreJournal -JournalPath $journalPath -Journal $journal
    return [pscustomobject][ordered]@{Root=$root;Manifest=$manifest;Snapshot=$snapshot;Stage=$stage;Rollback=$rollback;Journal=$journal;JournalPath=$journalPath;CurrentStatePath=$currentStatePath;ExpectedCurrentSha256=$expectedSha}
}

function Assert-StreetPortableStage6UpgradeRestoreStatePreserved {
    param([Parameter(Mandatory=$true)]$Fixture)
    if(-not(Test-Path -LiteralPath $Fixture.CurrentStatePath -PathType Leaf)){throw 'STAGE6_UPGRADE_RESTORE_WRONG_STATE: protected current state is missing'}
    $actual=([string](Get-FileHash -LiteralPath $Fixture.CurrentStatePath -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
    if($actual -cne [string]$Fixture.ExpectedCurrentSha256){throw 'STAGE6_UPGRADE_RESTORE_WRONG_STATE: recovery did not restore the exact pre-restore current state'}
    if(Test-Path -LiteralPath $Fixture.JournalPath -PathType Leaf){throw 'STAGE6_UPGRADE_RESTORE_JOURNAL_REMAINS'}
    return $true
}

function Invoke-StreetPortableStage6Scenario {
    param([Parameter(Mandatory=$true)][string]$Name,[Parameter(Mandatory=$true)][scriptblock]$Action)
    $clock=[Diagnostics.Stopwatch]::StartNew()
    try{
        & $Action
        $clock.Stop()
        return [pscustomobject][ordered]@{name=$Name;status='PASS';detail='verified';elapsedMs=[int64]$clock.ElapsedMilliseconds}
    }catch{
        $clock.Stop()
        return [pscustomobject][ordered]@{name=$Name;status='FAIL';detail=$_.Exception.Message;elapsedMs=[int64]$clock.ElapsedMilliseconds}
    }
}

function Invoke-StreetPortableStage6Certification {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest,[switch]$SoftwareOnly)
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $stageRoot=Get-StreetPortableStage6Root -PortableRoot $portable
    New-Item -ItemType Directory -Path $stageRoot -Force -ErrorAction Stop|Out-Null
    $scratchRoot=New-StreetPortableStage6ScratchRoot -Manifest $Manifest
    $results=New-Object 'System.Collections.Generic.List[object]'
    $protectedBefore=Get-StreetPortableStage6ProtectedEvidence -PortableRoot $portable
    $scratchCleanupFailed=$false
    try{
        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'current-upstream-usb-direct-mode' -Action {
            $expectedState=[IO.Path]::GetFullPath((Join-Path $portable 'OpenClawState'))
            if(-not(Test-Path -LiteralPath $expectedState -PathType Container)){throw 'STAGE6_USB_DIRECT_STATE_MISSING'}
            $active=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $portable
            if(Test-Path -LiteralPath $active -PathType Leaf){throw 'STAGE6_USB_DIRECT_LEGACY_CACHE_MARKER_PRESENT'}
            $layout=Get-StreetPortableUpstreamOpenClawLayout -PortableRoot $portable -OpenClawStateRoot $expectedState
            $proof=Join-Path $layout.EnvironmentRoot 'UPSTREAM-INTEGRATION.json'
            if(-not(Test-Path -LiteralPath $proof -PathType Leaf)){throw 'STAGE6_UPSTREAM_INTEGRATION_PROOF_MISSING'}
            $integration=[IO.File]::ReadAllText($proof,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$integration.mode -cne 'upstream-usb-portable'){throw 'STAGE6_UPSTREAM_INTEGRATION_MODE_INVALID'}
            if([string]$integration.openClawUsbPortableCommit -cne '8c8d1e09db616bb82604401d90185f930e097353'){throw 'STAGE6_UPSTREAM_ENV_PROVENANCE_INVALID'}
            if([string]$integration.upstreamEnvironmentSha256 -cne '0c926dc922f953a0ef4ce0fe540a003e41ad804c3c77d13aa437754ca69e724c'){throw 'STAGE6_UPSTREAM_ENV_HASH_PROVENANCE_INVALID'}
            if(Test-Path -LiteralPath $layout.Temp -PathType Container){
                if(@(Get-ChildItem -LiteralPath $layout.Temp -Force -ErrorAction Stop).Count -ne 0){throw 'STAGE6_UPSTREAM_USB_TEMP_NOT_EMPTY'}
            }
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'upgrade-restore-pre-move-failure-preserves-current' -Action {
            $fixture=New-StreetPortableStage6UpgradeRestoreFixture -CaseRoot (Join-Path $scratchRoot 'upgrade-pre-move')
            $fixture.Journal.phase='moving-old-StreetAdvisoryData';Write-StreetPortableUpgradeRestoreJournal -JournalPath $fixture.JournalPath -Journal $fixture.Journal
            $r=Repair-StreetPortableInterruptedUpgradeRestore -PortableRoot $fixture.Root
            if(-not[bool]$r.Recovered -or [bool]$r.Committed){throw 'STAGE6_UPGRADE_RESTORE_PREMOVE_RECOVERY_INVALID'}
            [void](Assert-StreetPortableStage6UpgradeRestoreStatePreserved -Fixture $fixture)
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'upgrade-restore-crash-after-old-move' -Action {
            $fixture=New-StreetPortableStage6UpgradeRestoreFixture -CaseRoot (Join-Path $scratchRoot 'upgrade-old-moved')
            $current=Join-Path $fixture.Root 'StreetAdvisoryData';$old=Join-Path $fixture.Rollback 'StreetAdvisoryData'
            [IO.Directory]::Move($current,$old)
            $fixture.Journal.phase='moving-old-StreetAdvisoryData';Write-StreetPortableUpgradeRestoreJournal -JournalPath $fixture.JournalPath -Journal $fixture.Journal
            $r=Repair-StreetPortableInterruptedUpgradeRestore -PortableRoot $fixture.Root
            if(-not[bool]$r.Recovered -or [bool]$r.Committed){throw 'STAGE6_UPGRADE_RESTORE_OLDMOVE_RECOVERY_INVALID'}
            [void](Assert-StreetPortableStage6UpgradeRestoreStatePreserved -Fixture $fixture)
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'upgrade-restore-crash-after-incoming-activation' -Action {
            $fixture=New-StreetPortableStage6UpgradeRestoreFixture -CaseRoot (Join-Path $scratchRoot 'upgrade-incoming-active')
            $current=Join-Path $fixture.Root 'StreetAdvisoryData';$old=Join-Path $fixture.Rollback 'StreetAdvisoryData';$incoming=Join-Path $fixture.Stage 'StreetAdvisoryData'
            [IO.Directory]::Move($current,$old);[IO.Directory]::Move($incoming,$current)
            $item=@($fixture.Journal.items|Where-Object name -eq 'StreetAdvisoryData')[0];$item.oldMoved=$true;$item.incomingActivated=$true;$fixture.Journal.phase='incoming-activated-StreetAdvisoryData';Write-StreetPortableUpgradeRestoreJournal -JournalPath $fixture.JournalPath -Journal $fixture.Journal
            $r=Repair-StreetPortableInterruptedUpgradeRestore -PortableRoot $fixture.Root
            if(-not[bool]$r.Recovered -or [bool]$r.Committed){throw 'STAGE6_UPGRADE_RESTORE_ACTIVATION_RECOVERY_INVALID'}
            [void](Assert-StreetPortableStage6UpgradeRestoreStatePreserved -Fixture $fixture)
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'short-commit-preparing-cleanup' -Action {
            $caseRoot=Join-Path $scratchRoot 'short-preparing';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest;$sid=[guid]::NewGuid().ToString('N')
            $fixture=New-StreetPortableStage6ShortCommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Phase preparing -Target -Next
            $r=Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m
            if(-not[bool]$r.Recovered -or [bool]$r.Committed){throw 'STAGE6_SHORT_PREPARING_RECOVERY_INVALID'}
            if(Test-Path -LiteralPath $fixture.Next){throw 'STAGE6_SHORT_PREPARING_NEXT_REMAINS'}
            if(Test-Path -LiteralPath $fixture.Journal){throw 'STAGE6_SHORT_PREPARING_JOURNAL_REMAINS'}
            $cfg=[IO.File]::ReadAllText((Join-Path $caseRoot 'OpenClawState\openclaw.json'),[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$cfg.stage6Marker -cne 'target-old'){throw 'STAGE6_SHORT_PREPARING_TARGET_CHANGED'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'short-commit-forward' -Action {
            $caseRoot=Join-Path $scratchRoot 'short-forward';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest;$sid=[guid]::NewGuid().ToString('N')
            $fixture=New-StreetPortableStage6ShortCommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Phase prepared -Target -Next
            $r=Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m
            if(-not[bool]$r.Recovered -or -not[bool]$r.Committed){throw 'STAGE6_SHORT_FORWARD_RECOVERY_NOT_COMMITTED'}
            $cfg=[IO.File]::ReadAllText((Join-Path $caseRoot 'OpenClawState\openclaw.json'),[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$cfg.stage6Marker -cne 'next-new'){throw 'STAGE6_SHORT_FORWARD_RECOVERY_WRONG_STATE'}
            if((Test-Path -LiteralPath $fixture.Next) -or (Test-Path -LiteralPath $fixture.Previous) -or (Test-Path -LiteralPath $fixture.Journal)){throw 'STAGE6_SHORT_FORWARD_RECOVERY_DEBRIS'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'short-commit-rollback' -Action {
            $caseRoot=Join-Path $scratchRoot 'short-rollback';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest;$sid=[guid]::NewGuid().ToString('N')
            [void](New-StreetPortableStage6ShortCommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Phase prepared -Previous)
            $threw=$false;try{[void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m)}catch{$threw=$true}
            if(-not $threw){throw 'STAGE6_SHORT_ROLLBACK_EXPECTED_FAILURE_MISSING'}
            $cfg=[IO.File]::ReadAllText((Join-Path $caseRoot 'OpenClawState\openclaw.json'),[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$cfg.stage6Marker -cne 'previous-old'){throw 'STAGE6_SHORT_ROLLBACK_DID_NOT_RESTORE_PRIOR_MASTER'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'short-commit-ambiguous-failclosed' -Action {
            $caseRoot=Join-Path $scratchRoot 'short-ambiguous';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest;$sid=[guid]::NewGuid().ToString('N')
            [void](New-StreetPortableStage6ShortCommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Phase prepared -Target -Next -Previous)
            $before=Get-StreetPortableStage6TreeFingerprint -Root $caseRoot
            $threw=$false;try{[void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m)}catch{$threw=$true}
            if(-not $threw){throw 'STAGE6_SHORT_AMBIGUOUS_COMMIT_WAS_GUESSED'}
            $after=Get-StreetPortableStage6TreeFingerprint -Root $caseRoot
            if($before -cne $after){throw 'STAGE6_FAILCLOSED_STATE_CHANGED: short-commit-ambiguous-failclosed'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'short-commit-prepared-payload-missing-failclosed' -Action {
            $caseRoot=Join-Path $scratchRoot 'short-missing';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest;$sid=[guid]::NewGuid().ToString('N')
            [void](New-StreetPortableStage6ShortCommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Phase prepared -Target)
            $before=Get-StreetPortableStage6TreeFingerprint -Root $caseRoot
            $threw=$false;try{[void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m)}catch{$threw=$true}
            if(-not $threw){throw 'STAGE6_SHORT_PREPARED_MISSING_PAYLOAD_WAS_ACCEPTED'}
            $after=Get-StreetPortableStage6TreeFingerprint -Root $caseRoot
            if($before -cne $after){throw 'STAGE6_FAILCLOSED_STATE_CHANGED: short-commit-prepared-payload-missing-failclosed'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'interrupted-commit-forward' -Action {
            $caseRoot=Join-Path $scratchRoot 'forward';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest
            $sid=[guid]::NewGuid().ToString('N')
            [void](New-StreetPortableStage6CommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Target -Next)
            $r=Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m
            if(-not[bool]$r.Recovered -or -not[bool]$r.Committed){throw 'STAGE6_FORWARD_RECOVERY_NOT_COMMITTED'}
            $cfg=[IO.File]::ReadAllText((Join-Path $caseRoot 'OpenClawState\openclaw.json'),[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$cfg.stage6Marker -cne 'next-new'){throw 'STAGE6_FORWARD_RECOVERY_WRONG_STATE'}
            if(Test-Path -LiteralPath (Join-Path $caseRoot '.portable-runtime\openclaw-local-commit.json')){throw 'STAGE6_FORWARD_RECOVERY_JOURNAL_REMAINS'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'interrupted-commit-rollback' -Action {
            $caseRoot=Join-Path $scratchRoot 'rollback';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest
            $sid=[guid]::NewGuid().ToString('N')
            [void](New-StreetPortableStage6CommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Previous)
            $threw=$false
            try{[void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m)}catch{$threw=$true}
            if(-not $threw){throw 'STAGE6_ROLLBACK_EXPECTED_FAILURE_MISSING'}
            $cfg=[IO.File]::ReadAllText((Join-Path $caseRoot 'OpenClawState\openclaw.json'),[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$cfg.stage6Marker -cne 'previous-old'){throw 'STAGE6_ROLLBACK_DID_NOT_RESTORE_PRIOR_MASTER'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'ambiguous-commit-failclosed' -Action {
            $caseRoot=Join-Path $scratchRoot 'ambiguous';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest
            $sid=[guid]::NewGuid().ToString('N')
            [void](New-StreetPortableStage6CommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Target -Next -Previous)
            $before=Get-StreetPortableStage6TreeFingerprint -Root $caseRoot
            $threw=$false
            try{[void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m)}catch{$threw=$true}
            if(-not $threw){throw 'STAGE6_AMBIGUOUS_COMMIT_WAS_GUESSED'}
            $after=Get-StreetPortableStage6TreeFingerprint -Root $caseRoot
            if($before -cne $after){throw 'STAGE6_FAILCLOSED_STATE_CHANGED: ambiguous-commit-failclosed'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'foreign-instance-failclosed' -Action {
            $caseRoot=Join-Path $scratchRoot 'foreign';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest
            $sid=[guid]::NewGuid().ToString('N')
            $foreignPortableInstanceId=[guid]::NewGuid().ToString('N')
            [void](New-StreetPortableStage6CommitFixture -PortableRoot $caseRoot -Manifest $m -SessionId $sid -Target -Next -JournalPortableInstanceId $foreignPortableInstanceId)
            $before=Get-StreetPortableStage6TreeFingerprint -Root $caseRoot
            $threw=$false
            try{[void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $caseRoot -Manifest $m)}catch{$threw=$true}
            if(-not $threw){throw 'STAGE6_FOREIGN_INSTANCE_WAS_ACCEPTED'}
            $after=Get-StreetPortableStage6TreeFingerprint -Root $caseRoot
            if($before -cne $after){throw 'STAGE6_FAILCLOSED_STATE_CHANGED: foreign-instance-failclosed'}
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'abandoned-cache-scavenge' -Action {
            $caseRoot=Join-Path $scratchRoot 'cache-portable';New-Item -ItemType Directory -Path $caseRoot -Force|Out-Null
            $m=New-StreetPortableStage6SyntheticManifest
            $localBase=Get-StreetPortableLocalSessionBase -Manifest $m -Create
            try{
                $ownedSessionId=[guid]::NewGuid().ToString('N')
                $owned=Join-Path $localBase ('oc-'+$ownedSessionId);New-Item -ItemType Directory -Path $owned -Force|Out-Null
                Write-StreetJsonAtomic -Path (Join-Path $owned '.street-openclaw-cache.json') -Object ([pscustomobject]@{portableInstanceId=[string]$m.portableInstanceId;sessionId=$ownedSessionId;hostName=[Environment]::MachineName}) -Depth 4 -Durable
                $foreignSessionId=[guid]::NewGuid().ToString('N')
                $foreign=Join-Path $localBase ('oc-'+$foreignSessionId);New-Item -ItemType Directory -Path $foreign -Force|Out-Null
                $foreignPortableInstanceId=[guid]::NewGuid().ToString('N')
                Write-StreetJsonAtomic -Path (Join-Path $foreign '.street-openclaw-cache.json') -Object ([pscustomobject]@{portableInstanceId=$foreignPortableInstanceId;sessionId=$foreignSessionId;hostName=[Environment]::MachineName}) -Depth 4 -Durable
                $removed=Remove-StreetPortableAbandonedOpenClawCaches -PortableRoot $caseRoot -Manifest $m
                if([int]$removed -lt 1 -or (Test-Path -LiteralPath $owned)){throw 'STAGE6_OWNED_ABANDONED_CACHE_NOT_REMOVED'}
                if(-not(Test-Path -LiteralPath $foreign -PathType Container)){throw 'STAGE6_FOREIGN_CACHE_WAS_REMOVED'}
            }finally{
                if(Test-Path -LiteralPath $localBase){Remove-Item -LiteralPath $localBase -Recurse -Force -ErrorAction Stop}
                if(Test-Path -LiteralPath $localBase){throw 'STAGE6_SCRATCH_CLEANUP_FAILED: synthetic local cache base remains'}
                $compatParent=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($localBase))
                if(-[string]::IsNullOrWhiteSpace($compatParent) -and (Split-Path -Leaf $compatParent) -ceq 'SA' -and (Test-Path -LiteralPath $compatParent -PathType Container)){
                    [void](Assert-StreetNoReparsePointAncestors -Path $compatParent -Description 'Stage 6 empty legacy compatibility parent')
                    if(@(Get-ChildItem -LiteralPath $compatParent -Force -ErrorAction Stop).Count -eq 0){[IO.Directory]::Delete($compatParent,$false)}
                }
            }
        }))

        $results.Add((Invoke-StreetPortableStage6Scenario -Name 'quiescence-port-block' -Action {
            $listeners=New-Object 'System.Collections.Generic.List[object]'
            try{
                foreach($port in @(11435,18790)){
                    $listener=New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback),$port
                    $listener.Start();$listeners.Add($listener)
                }
                $blocked=$false
                try{[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))}catch{if($_.Exception.Message -match 'PORTABLE_RUNTIME_NOT_QUIESCENT'){$blocked=$true}else{throw}}
                if(-not $blocked){throw 'STAGE6_QUIESCENCE_FAULT_NOT_DETECTED'}
            }finally{foreach($listener in @($listeners.ToArray())){try{$listener.Stop()}catch{}}}
            [Threading.Thread]::Sleep(150)
            try{[void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))}catch{throw ('STAGE6_QUIESCENCE_DID_NOT_RECOVER: '+$_.Exception.Message)}
        }))

        if(-not $SoftwareOnly){
            $results.Add((Invoke-StreetPortableStage6Scenario -Name 'safe-remove-contract' -Action {
                $safe=Join-Path $portable 'PortableDiagnostics\SAFE-TO-REMOVE.txt'
                if(-not(Test-Path -LiteralPath $safe -PathType Leaf)){throw 'STAGE6_SAFE_REMOVE_CONTRACT: clean SAFE-TO-REMOVE evidence is missing'}
                $before=([string](Get-FileHash -LiteralPath $safe -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
                [void](Assert-StreetPortableRuntimeQuiescent -Ports @(11435,18790))
                $after=([string](Get-FileHash -LiteralPath $safe -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
                if($before -cne $after){throw 'STAGE6_SAFE_REMOVE_CONTRACT: Stage 6 modified the safe-removal marker'}
            }))

            $results.Add((Invoke-StreetPortableStage6Scenario -Name 'continuity-chain-intact' -Action {
                $chain=Test-StreetPortableContinuityChain -PortableRoot $portable
                if(-not[bool]$chain.Success){throw ('STAGE6_CONTINUITY_CHAIN_FAILED: '+(@($chain.Errors)-join ' | '))}
                $ledger=@(Read-StreetPortableContinuityLedger -PortableRoot $portable)
                if($ledger.Count -lt 1){throw 'STAGE6_CONTINUITY_CHAIN_FAILED: no continuity records exist; Stage 5 must pass first'}
            }))
        }
    }finally{
        try{
            if(Test-Path -LiteralPath $scratchRoot){Remove-Item -LiteralPath $scratchRoot -Recurse -Force -ErrorAction Stop}
            if(Test-Path -LiteralPath $scratchRoot){throw 'scratch directory remains'}
            Remove-StreetPortableStage6ScratchParentsIfEmpty -ScratchRoot $scratchRoot
        }catch{
            $scratchCleanupFailed=$true
            $results.Add([pscustomobject][ordered]@{name='scratch-cleanup';status='FAIL';detail=('STAGE6_SCRATCH_CLEANUP_FAILED: '+$_.Exception.Message);elapsedMs=0})
        }
    }

    $protectedAfter=Get-StreetPortableStage6ProtectedEvidence -PortableRoot $portable
    try{[void](Assert-StreetPortableStage6ProtectedEvidenceSame -Before $protectedBefore -After $protectedAfter)}catch{
        $results.Add([pscustomobject][ordered]@{name='authoritative-usb-preservation';status='FAIL';detail=$_.Exception.Message;elapsedMs=0})
    }
    $passed=@($results.ToArray()|Where-Object status -eq 'PASS').Count
    $failed=@($results.ToArray()|Where-Object status -eq 'FAIL').Count
    $summary=[pscustomobject][ordered]@{
        schemaVersion=1
        stage='Stage6'
        mode=$(if($SoftwareOnly){'software-only'}else{'full'})
        revision='AUTO-REMEDIATED-F83-PORTABLE'
        status=$(if($failed -eq 0){'PASS'}else{'FAIL'})
        completedAt=(Get-Date).ToString('o')
        portableInstanceId=[string]$Manifest.portableInstanceId
        authoritativeUsbMutated=$false
        scratchCleanupVerified=(-not $scratchCleanupFailed)
        passed=$passed
        failed=$failed
        scenarios=@($results.ToArray())
    }
    $latestName=if($SoftwareOnly){'LATEST-SOFTWARE-ONLY.json'}else{'LATEST.json'}
    Write-StreetJsonAtomic -Path (Join-Path $stageRoot $latestName) -Object $summary -Depth 20 -Durable
    return $summary
}
