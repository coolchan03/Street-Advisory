[CmdletBinding()]
param(
    [switch]$PreviewOnly,
    [switch]$Yes,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
$PackRoot = $PSScriptRoot
foreach ($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1')) {
    $path = Join-Path $PackRoot $relative
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw ('Missing cleanup component: ' + $relative) }
    . $path
}

$StateBase = Get-StreetAdvisoryHome
$StreetRoot = Get-StreetAdvisoryHome
$ReportRoot = Join-Path $StreetRoot 'cleanup-reports'
$BackupRoot = Join-Path (Join-Path $StreetRoot 'cleanup-backups') (Get-Date -Format 'yyyyMMdd-HHmmssfff')
$Rows = @()
$Candidates = New-Object 'System.Collections.Generic.List[object]'
$CandidatePathSet = New-Object 'System.Collections.Generic.HashSet[string]'
$Warnings = @()
$OpenClawRoot = ''
$KnowledgeManifest = ''
$LegacyCleanupReady = $false
$LegacyAffectedEntries = @()
$LegacyControllerRoots = @()
$deleteFailures = New-Object 'System.Collections.Generic.List[object]'

function Write-Status {
    param([string]$Status,[string]$Text)
    $line = '[' + $Status + '] ' + $Text
    if ($Status -eq 'PASS') { Write-Host $line -ForegroundColor Green }
    elseif ($Status -eq 'WARN') { Write-Host $line -ForegroundColor Yellow }
    elseif ($Status -eq 'FAIL') { Write-Host $line -ForegroundColor Red }
    else { Write-Host $line }
}

function Get-FullPathSafe {
    param([Parameter(Mandatory=$true)][string]$Path)
    try { return [System.IO.Path]::GetFullPath($Path) } catch { return '' }
}

function Test-IsUnderRoot {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Root)
    $fullPath = Get-FullPathSafe -Path $Path
    $fullRoot = Get-FullPathSafe -Path $Root
    if ([string]::IsNullOrWhiteSpace($fullPath) -or [string]::IsNullOrWhiteSpace($fullRoot)) { return $false }
    $prefix = $fullRoot.TrimEnd([char[]]@('\','/')) + [System.IO.Path]::DirectorySeparatorChar
    return $fullPath.StartsWith($prefix,(Get-StreetPathComparison))
}

function Test-TreeHasReparsePoint {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    $rootItem = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (($rootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { return $true }
    if (-not $rootItem.PSIsContainer) { return $false }
    foreach ($item in @(Get-ChildItem -LiteralPath $Path -Force -Recurse -ErrorAction Stop)) {
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { return $true }
    }
    return $false
}

function Get-PathBytes {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return [int64]0 }
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (-not $item.PSIsContainer) { return [int64]$item.Length }
    $sum = [int64]0
    foreach ($file in @(Get-ChildItem -LiteralPath $Path -File -Force -Recurse -ErrorAction Stop)) { $sum += [int64]$file.Length }
    return $sum
}

function Get-StreetCleanupPolicy {
    $path=Join-Path $PackRoot 'data\cleanup-policy.json'
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Cleanup policy is missing: '+$path)}
    try{$policy=Read-StreetJsonBounded -Path $path -MaximumBytes 262144 -Description 'cleanup policy'}catch{throw ('Cleanup policy is invalid or exceeds 256 KiB: '+$_.Exception.Message)}
    if([int]$policy.schemaVersion -ne 1 -or [int]$policy.retainNewestMatchingVersions -lt 1){throw 'Cleanup policy schema/retention is invalid.'}
    return $policy
}

function Get-StreetDynamicLegacyDirectories {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)][string]$Pattern,[int]$RetainNewest=2)
    if(-not(Test-Path -LiteralPath $Root -PathType Container)){return @()}
    if($RetainNewest -lt 1){$RetainNewest=1}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($dir in @(Get-ChildItem -LiteralPath $Root -Directory -Force -ErrorAction SilentlyContinue)){
        $m=[regex]::Match([string]$dir.Name,$Pattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if(-not $m.Success){continue}
        $version=$null
        try{$version=[version]([string]$m.Groups['version'].Value)}catch{continue}
        $rows.Add([pscustomobject]@{Path=[string]$dir.FullName;Name=[string]$dir.Name;Version=$version})
    }
    return @($rows|Sort-Object Version -Descending|Select-Object -Skip $RetainNewest)
}

function Format-Bytes {
    param([int64]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N2} KB' -f ($Bytes / 1KB)) }
    return ($Bytes.ToString() + ' B')
}

function Add-CleanupCandidate {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Reason,[string]$Kind='obsolete')
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $allowed = (Test-IsUnderRoot -Path $Path -Root $StreetRoot)
    if (-not $allowed -and -not [string]::IsNullOrWhiteSpace($OpenClawRoot)) { $allowed = Test-IsUnderRoot -Path $Path -Root $OpenClawRoot }
    if (-not $allowed) { throw ('Cleanup candidate escaped protected roots: ' + $Path) }
    if (Test-TreeHasReparsePoint -Path $Path) {
        $script:Warnings += ('Skipped reparse-point tree: ' + $Path)
        return
    }
    $fullPath=Get-FullPathSafe -Path $Path
    $candidateKey=$fullPath.ToLowerInvariant()
    if(-not $script:CandidatePathSet.Add($candidateKey)){return}
    $script:Candidates.Add([pscustomobject]@{ Path=$fullPath; Reason=$Reason; Kind=$Kind; Bytes=(Get-PathBytes -Path $Path) })
}

function Get-OpenClawRoot {
    if (Get-Command openclaw -ErrorAction SilentlyContinue) {
        $capture=Invoke-StreetOpenClawCapture -Arguments @('config','file') -Activity 'Locating OpenClaw configuration'
        if ($capture.Success) {
            $lines = @(([string]$capture.Output -split '\r?\n') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            if ($lines.Count -gt 0) {
                $configPath = $lines[$lines.Count - 1].Trim('"')
                if (Test-Path -LiteralPath $configPath -PathType Leaf) { return (Split-Path -Parent ([System.IO.Path]::GetFullPath($configPath))) }
            }
        } else {
            $script:Warnings += ('Bounded OpenClaw config-file lookup failed: '+[string]$capture.Output)
        }
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$env:USERPROFILE)) {
        $fallback = Join-Path $env:USERPROFILE '.openclaw\openclaw.json'
        if (Test-Path -LiteralPath $fallback -PathType Leaf) { return (Split-Path -Parent ([System.IO.Path]::GetFullPath($fallback))) }
    }
    return ''
}

function Test-LegacyKnowledgeArchiveReady {
    if ([string]::IsNullOrWhiteSpace($OpenClawRoot)) { return $false }
    $script:KnowledgeManifest = Join-Path $OpenClawRoot 'workspace-street\knowledge-archive\manifest.json'
    if (-not (Test-Path -LiteralPath $script:KnowledgeManifest -PathType Leaf)) {
        $script:Warnings += 'Dynamic legacy controller folders were NOT selected because Street knowledge-archive\manifest.json is missing.'
        return $false
    }
    try { $manifest = Read-StreetJsonBounded -Path $script:KnowledgeManifest -MaximumBytes 16777216 -Description 'legacy knowledge manifest' }
    catch {
        $script:Warnings += ('Dynamic legacy controller folders were NOT selected because the knowledge manifest is invalid: ' + $_.Exception.Message)
        return $false
    }
    if ($null -eq $manifest.entries) {
        $script:Warnings += 'Dynamic legacy controller folders were NOT selected because the knowledge manifest has no entries.'
        return $false
    }
    $legacyRoots = @($script:LegacyControllerRoots)
    $affected = New-Object 'System.Collections.Generic.List[object]'
    foreach ($entry in @($manifest.entries)) {
        $paths = @()
        if ($null -ne $entry.PSObject.Properties['preferredSource']) { $paths += [string]$entry.preferredSource }
        if ($null -ne $entry.PSObject.Properties['sourcePaths']) { $paths += @($entry.sourcePaths | ForEach-Object { [string]$_ }) }
        $usesLegacy = $false
        foreach ($source in $paths) {
            foreach ($legacyRoot in $legacyRoots) {
                if (-not [string]::IsNullOrWhiteSpace($source) -and $source.StartsWith($legacyRoot,[System.StringComparison]::OrdinalIgnoreCase)) { $usesLegacy = $true; break }
            }
            if ($usesLegacy) { break }
        }
        if (-not $usesLegacy) { continue }
        $archivePath = [string]$entry.archivePath
        $contentHash = ([string]$entry.contentHash).Trim().ToLowerInvariant()
        if ($contentHash -notmatch '^[0-9a-f]{64}$' -or -not (Test-Path -LiteralPath $archivePath -PathType Leaf)) {
            $script:Warnings += ('Legacy controller folders were NOT selected because an archived knowledge record is missing: ' + $archivePath)
            return $false
        }
        $actualHash = ((Get-FileHash -Algorithm SHA256 -LiteralPath $archivePath -ErrorAction Stop).Hash).ToLowerInvariant()
        if ($actualHash -ne $contentHash) {
            $script:Warnings += ('Legacy controller folders were NOT selected because archived knowledge hash verification failed: ' + $archivePath)
            return $false
        }
        $affected.Add($entry)
    }
    $script:LegacyAffectedEntries = $affected.ToArray()
    return $true
}

function Repair-LegacyKnowledgeManifest {
    if (-not $LegacyCleanupReady -or $LegacyAffectedEntries.Count -eq 0) { return }
    $manifest = Read-StreetJsonBounded -Path $KnowledgeManifest -MaximumBytes 16777216 -Description 'legacy knowledge manifest'
    New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null
    $backup = Join-Path $BackupRoot 'knowledge-archive-manifest-before-cleanup.json'
    Copy-Item -LiteralPath $KnowledgeManifest -Destination $backup -Force -ErrorAction Stop
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $KnowledgeManifest).Hash -ne (Get-FileHash -Algorithm SHA256 -LiteralPath $backup).Hash) { throw 'Knowledge manifest backup hash verification failed.' }
    $legacyRoots = @($script:LegacyControllerRoots)
    $preferredChanged = 0
    $sourcePathsRemoved = 0
    foreach ($entry in @($manifest.entries)) {
        $preferred = [string]$entry.preferredSource
        $legacyPreferred = $false
        foreach ($legacyRoot in $legacyRoots) {
            if (-not [string]::IsNullOrWhiteSpace($preferred) -and $preferred.StartsWith($legacyRoot,[System.StringComparison]::OrdinalIgnoreCase)) { $legacyPreferred = $true; break }
        }
        if ($legacyPreferred) {
            $entry.preferredSource = [string]$entry.archivePath
            $preferredChanged++
        }
        if ($null -ne $entry.PSObject.Properties['sourcePaths']) {
            $kept = @()
            $seen = @{}
            foreach ($sourceValue in @($entry.sourcePaths)) {
                $source = [string]$sourceValue
                if ([string]::IsNullOrWhiteSpace($source)) { continue }
                $legacySource = $false
                foreach ($legacyRoot in $legacyRoots) {
                    if ($source.StartsWith($legacyRoot,[System.StringComparison]::OrdinalIgnoreCase)) { $legacySource = $true; break }
                }
                if ($legacySource) { $sourcePathsRemoved++; continue }
                $key = $source.ToLowerInvariant()
                if (-not $seen.ContainsKey($key)) { $seen[$key] = $true; $kept += $source }
            }
            $entry.sourcePaths = @($kept)
        }
    }
    if ($null -ne $manifest.PSObject.Properties['updatedAt']) { $manifest.updatedAt = (Get-Date).ToString('o') }
    Write-StreetUtf8NoBom -Path $KnowledgeManifest -Text (($manifest | ConvertTo-Json -Depth 12) + [Environment]::NewLine)

    # Fail closed before deletion unless every legacy pointer was removed. The archivePath
    # remains the durable preserved copy and preferredSource now points to it when needed.
    $verify = Read-StreetJsonBounded -Path $KnowledgeManifest -MaximumBytes 16777216 -Description 'repaired legacy knowledge manifest'
    foreach ($entry in @($verify.entries)) {
        $verifyPaths = @()
        if ($null -ne $entry.PSObject.Properties['preferredSource']) { $verifyPaths += [string]$entry.preferredSource }
        if ($null -ne $entry.PSObject.Properties['sourcePaths']) { $verifyPaths += @($entry.sourcePaths | ForEach-Object { [string]$_ }) }
        foreach ($source in $verifyPaths) {
            foreach ($legacyRoot in $legacyRoots) {
                if (-not [string]::IsNullOrWhiteSpace($source) -and $source.StartsWith($legacyRoot,[System.StringComparison]::OrdinalIgnoreCase)) {
                    throw ('Knowledge manifest still references a legacy controller path after repair: ' + $source)
                }
            }
        }
    }
    Write-Status 'PASS' ('Knowledge manifest repaired before legacy controller deletion; preferredSource repointed=' + $preferredChanged + '; stale sourcePaths removed=' + $sourcePathsRemoved + '; backup=' + $backup)
}


function Refresh-LegacyKnowledgeManifestCounts {
    if (-not $LegacyCleanupReady -or -not (Test-Path -LiteralPath $KnowledgeManifest -PathType Leaf)) { return }
    $manifest = Read-StreetJsonBounded -Path $KnowledgeManifest -MaximumBytes 16777216 -Description 'legacy knowledge manifest'
    $liveSources = 0
    $archived = 0
    foreach ($entry in @($manifest.entries)) {
        foreach ($source in @($entry.sourcePaths)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$source) -and (Test-Path -LiteralPath ([string]$source) -PathType Leaf)) { $liveSources++ }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$entry.archivePath) -and (Test-Path -LiteralPath ([string]$entry.archivePath) -PathType Leaf)) { $archived++ }
    }
    if ($null -ne $manifest.PSObject.Properties['liveSourceCount']) { $manifest.liveSourceCount = $liveSources }
    if ($null -ne $manifest.PSObject.Properties['uniqueKnowledgeRecords']) { $manifest.uniqueKnowledgeRecords = @($manifest.entries).Count }
    if ($null -ne $manifest.PSObject.Properties['archivedRecordCount']) { $manifest.archivedRecordCount = $archived }
    if ($null -ne $manifest.PSObject.Properties['updatedAt']) { $manifest.updatedAt = (Get-Date).ToString('o') }
    Write-StreetUtf8NoBom -Path $KnowledgeManifest -Text (($manifest | ConvertTo-Json -Depth 12) + [Environment]::NewLine)
    Write-Status 'PASS' ('Knowledge manifest summary refreshed: liveSourceCount=' + $liveSources + '; archivedRecordCount=' + $archived + '.')
}

$cleanupLock=$null
try {
    $cleanupLock=Enter-StreetWorkflowLock -Mode 'cleanup' -ControllerName 'Street safe cleanup'
    Write-Host ('=' * 100)
    Write-Host 'STREET ADVISORY - SAFE OLD/JUNK FILE CLEANUP'
    Write-Host ('=' * 100)
    Write-Host 'This tool deletes only known obsolete/test/recovery paths. It does not use broad wildcard deletion of workspaces or plugins.'
    Write-Host ''

    $OpenClawRoot = Get-OpenClawRoot
    if (Test-Path -LiteralPath $StreetRoot -PathType Container) {
        $streetRootItem = Get-Item -LiteralPath $StreetRoot -Force -ErrorAction Stop
        if (($streetRootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { throw ('Refusing cleanup because the Street Advisory state root is a reparse point: ' + $StreetRoot) }
    }
    if (-not [string]::IsNullOrWhiteSpace($OpenClawRoot) -and (Test-Path -LiteralPath $OpenClawRoot -PathType Container)) {
        $openClawRootItem = Get-Item -LiteralPath $OpenClawRoot -Force -ErrorAction Stop
        if (($openClawRootItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { throw ('Refusing cleanup because the OpenClaw root is a reparse point: ' + $OpenClawRoot) }
    }
    Write-Status 'INFO' ('Street Advisory state root: ' + $StreetRoot)
    if ([string]::IsNullOrWhiteSpace($OpenClawRoot)) { Write-Status 'WARN' 'OpenClaw root could not be resolved; only StreetAdvisoryAI cleanup will be offered.' }
    else { Write-Status 'INFO' ('OpenClaw root: ' + $OpenClawRoot) }

    $cleanupPolicy=Get-StreetCleanupPolicy
    foreach($oldVersion in @(Get-StreetDynamicLegacyDirectories -Root $StreetRoot -Pattern ([string]$cleanupPolicy.streetVersionDirectoryRegex) -RetainNewest ([int]$cleanupPolicy.retainNewestMatchingVersions))){
        Add-CleanupCandidate -Path ([string]$oldVersion.Path) -Reason ('older Street dashboard version; newest '+[string]$cleanupPolicy.retainNewestMatchingVersions+' matching versions retained') -Kind 'legacy-dashboard'
    }
    foreach ($relative in @(
        'dashboard\full-acceptance','dashboard\functional-tests','dashboard\known-problems','dashboard\minimal-benchmarks',
        'dashboard\recovery','dashboard\resume-runtime-warmup','dashboard\run-logs',
        'dashboard\textbook-section-acceptance','dashboard\web-acceptance','dashboard\web-repair-only',
        'dashboard\config-backups','dashboard\context-backups','scheduler-backups',
        'launcher-logs','runtime-work'
    )) { Add-CleanupCandidate -Path (Join-Path $StreetRoot $relative) -Reason 'obsolete development/test/recovery runtime history' }
    foreach ($relative in @('dashboard\.legacy-dashboard-state-imported.json','dashboard\KNOWN-PROBLEMS-LATEST.txt','dashboard\curated-pdf-startup-LATEST.txt')) {
        Add-CleanupCandidate -Path (Join-Path $StreetRoot $relative) -Reason 'obsolete legacy marker/status file'
    }

    # Self-test is a permanent maintenance function, so keep its current LATEST
    # file and the three newest timestamped reports instead of deleting the
    # entire active self-test directory.
    $selfTestRoot = Join-Path $StreetRoot 'dashboard\self-tests'
    if (Test-Path -LiteralPath $selfTestRoot -PathType Container) {
        foreach ($old in @(Get-ChildItem -LiteralPath $selfTestRoot -File -Filter 'Street-Advisory-Self-Test-*.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip 3)) {
            Add-CleanupCandidate -Path $old.FullName -Reason 'older self-test history; LATEST plus three newest timestamped reports retained'
        }
    }

    # Long unattended use creates disposable operator run logs and diagnostic
    # snapshots. Keep recent evidence generously; only files older than 30 days and
    # outside the newest 40 are candidates. Authoritative learning state, accepted
    # knowledge, source history, retirement ledger, checkpoints, and reliability
    # state are never targeted here.
    $runLogRoot=Join-Path $StreetRoot 'learning\runs'
    if(Test-Path -LiteralPath $runLogRoot -PathType Container){
        $cutoff=(Get-Date).ToUniversalTime().AddDays(-30)
        foreach($old in @(Get-ChildItem -LiteralPath $runLogRoot -File -Filter 'Unattended-*.txt' -ErrorAction SilentlyContinue|Sort-Object LastWriteTimeUtc -Descending|Select-Object -Skip 40|Where-Object{$_.LastWriteTimeUtc -lt $cutoff})){
            Add-CleanupCandidate -Path $old.FullName -Reason 'older disposable learning run log; newest 40 and all files from the last 30 days retained'
        }
    }
    $diagnosticsRoot=Join-Path $StreetRoot 'dashboard\diagnostics'
    if(Test-Path -LiteralPath $diagnosticsRoot -PathType Container){
        $cutoff=(Get-Date).ToUniversalTime().AddDays(-30)
        foreach($old in @(Get-ChildItem -LiteralPath $diagnosticsRoot -File -Filter 'Street-Advisory-Diagnostics-*' -ErrorAction SilentlyContinue|Sort-Object LastWriteTimeUtc -Descending|Select-Object -Skip 40|Where-Object{$_.LastWriteTimeUtc -lt $cutoff})){
            Add-CleanupCandidate -Path $old.FullName -Reason 'older disposable diagnostics report; newest 40 and all files from the last 30 days retained'
        }
    }

    # Keep cleanup's own history bounded so the maintenance tool does not become
    # another source of clutter. The report created by this run is written after
    # candidate discovery, so five previous reports are retained here.
    if (Test-Path -LiteralPath $ReportRoot -PathType Container) {
        foreach ($old in @(Get-ChildItem -LiteralPath $ReportRoot -File -Filter 'Cleanup-*.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip 5)) {
            Add-CleanupCandidate -Path $old.FullName -Reason 'older cleanup report; five previous reports retained'
        }
    }
    $cleanupBackupsRoot = Join-Path $StreetRoot 'cleanup-backups'
    if (Test-Path -LiteralPath $cleanupBackupsRoot -PathType Container) {
        foreach ($old in @(Get-ChildItem -LiteralPath $cleanupBackupsRoot -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip 2)) {
            Add-CleanupCandidate -Path $old.FullName -Reason 'older cleanup transaction backup; two newest backup sets retained'
        }
    }

    # Retain the one-time baseline and the two newest migration attempts. Older
    # attempt backups are useful during active debugging but become pure clutter.
    $migrationRoot = Join-Path $StreetRoot 'model-migration'
    if (Test-Path -LiteralPath $migrationRoot -PathType Container) {
        foreach ($old in @(Get-ChildItem -LiteralPath $migrationRoot -Directory -Filter 'attempt-*' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip 2)) {
            Add-CleanupCandidate -Path $old.FullName -Reason 'older model-migration transaction backup; two newest attempts retained'
        }
        foreach ($old in @(Get-ChildItem -LiteralPath $migrationRoot -File -Filter 'openclaw-before-change-*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip 2)) {
            Add-CleanupCandidate -Path $old.FullName -Reason 'older pre-DeepSeek migration backup; baseline and two newest files retained'
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($OpenClawRoot)) {
        foreach ($workspaceName in @('workspace-street','workspace-louis','workspace-caine')) {
            Add-CleanupCandidate -Path (Join-Path $OpenClawRoot ($workspaceName + '\.street-advisory-functional-test')) -Reason 'obsolete synthetic functional-test workspace'
        }
        foreach ($backupName in @('openclaw.json.bak.1','openclaw.json.bak.2','openclaw.json.bak.3','openclaw.json.bak.4')) {
            Add-CleanupCandidate -Path (Join-Path $OpenClawRoot $backupName) -Reason 'older rolling OpenClaw backup; openclaw.json.bak and openclaw.json.last-good are retained'
        }
        $script:LegacyControllerRoots=@(Get-StreetDynamicLegacyDirectories -Root $OpenClawRoot -Pattern ([string]$cleanupPolicy.openClawVersionDirectoryRegex) -RetainNewest ([int]$cleanupPolicy.retainNewestMatchingVersions)|ForEach-Object{[string]$_.Path})
        if($script:LegacyControllerRoots.Count -gt 0){
            $LegacyCleanupReady = Test-LegacyKnowledgeArchiveReady
            if ($LegacyCleanupReady) {
                foreach($legacyRoot in $script:LegacyControllerRoots){Add-CleanupCandidate -Path $legacyRoot -Reason ('older Street controller version; archive references verified; newest '+[string]$cleanupPolicy.retainNewestMatchingVersions+' matching versions retained') -Kind 'legacy-controller'}
            }
        }
    }

    # Candidates are de-duplicated at insertion with an ordinal-ignore-case key.
    $Candidates = @($Candidates | Sort-Object Path)
    $totalBytes = [int64]0
    foreach ($candidate in $Candidates) { $totalBytes += [int64]$candidate.Bytes }

    Write-Host ''
    if ($Candidates.Count -eq 0) { Write-Status 'PASS' 'No known obsolete/junk paths were found. Nothing needs removal.' }
    else {
        Write-Host ('Cleanup candidates: ' + $Candidates.Count + ' | estimated space: ' + (Format-Bytes -Bytes $totalBytes)) -ForegroundColor Cyan
        foreach ($candidate in $Candidates) { Write-Host ('  - ' + $candidate.Path + '  [' + (Format-Bytes -Bytes $candidate.Bytes) + ']  ' + $candidate.Reason) }
    }
    foreach ($warning in $Warnings) { Write-Status 'WARN' $warning }
    Write-Host ''
    Write-Host 'PROTECTED: openclaw.json, openclaw.json.last-good, current agent workspaces, workspace-attestations, active/ambiguous lock files, knowledge-archive, npm/projects, plugins, current dashboard config/context, web research, learning store, and BASELINE-BEFORE-DEEPSEEK.openclaw.json.' -ForegroundColor Green

    New-Item -ItemType Directory -Path $ReportRoot -Force | Out-Null
    $reportStamp=(Get-Date -Format 'yyyyMMdd-HHmmssfff')
    $reportPath = Join-Path $ReportRoot ('Cleanup-' + $reportStamp + '.txt')
    $reportJsonPath = Join-Path $ReportRoot ('Cleanup-' + $reportStamp + '.json')
    $reportMarkdownPath = Join-Path $ReportRoot ('Cleanup-' + $reportStamp + '.md')
    $previewLines = @('STREET ADVISORY CLEANUP REPORT','Created: ' + (Get-Date).ToString('o'),'Mode: ' + $(if($PreviewOnly){'PREVIEW'}else{'INTERACTIVE'}),'Candidates: ' + $Candidates.Count,'EstimatedBytes: ' + $totalBytes,'')
    foreach ($candidate in $Candidates) { $previewLines += ('CANDIDATE | ' + $candidate.Bytes + ' | ' + $candidate.Path + ' | ' + $candidate.Reason) }
    foreach ($warning in $Warnings) { $previewLines += ('WARNING | ' + $warning) }
    Write-StreetUtf8NoBom -Path $reportPath -Text (($previewLines -join [Environment]::NewLine) + [Environment]::NewLine)
    $previewObject=[pscustomobject][ordered]@{schemaVersion=1;createdAt=(Get-Date).ToString('o');mode=$(if($PreviewOnly){'PREVIEW'}else{'INTERACTIVE'});candidateCount=$Candidates.Count;estimatedBytes=$totalBytes;candidates=$Candidates;warnings=@($Warnings);deleted=@();deleteFailures=@()}
    Write-StreetUtf8NoBom -Path $reportJsonPath -Text (($previewObject|ConvertTo-Json -Depth 10)+[Environment]::NewLine)
    Write-StreetUtf8NoBom -Path $reportMarkdownPath -Text ((@('# Street Advisory cleanup report','','Mode: '+$previewObject.mode,'Candidates: '+[string]$Candidates.Count,'Estimated bytes: '+[string]$totalBytes,'')+@($Candidates|ForEach-Object{'- '+[string]$_.Path+' - '+[string]$_.Reason}) -join [Environment]::NewLine)+[Environment]::NewLine)

    if ($PreviewOnly -or $Candidates.Count -eq 0) {
        Write-Status 'PASS' ('Preview report: ' + $reportPath)
        if (-not $NoPause) { [void](Read-Host 'Press Enter to close') }
        exit 0
    }

    if (-not $Yes) {
        $answer = Read-Host 'Type CLEAN to delete exactly the candidates listed above (anything else cancels)'
        if ($answer -ine 'CLEAN') {
            Write-Status 'INFO' 'Cleanup cancelled; nothing was deleted.'
            if (-not $NoPause) { [void](Read-Host 'Press Enter to close') }
            exit 2
        }
    }

    if (@($Candidates | Where-Object { $_.Kind -eq 'legacy-controller' }).Count -gt 0) { Repair-LegacyKnowledgeManifest }

    $deletedBytes = [int64]0
    $deleted = 0
    foreach ($candidate in $Candidates) {
        if (-not (Test-Path -LiteralPath $candidate.Path)) { continue }
        $allowed = Test-IsUnderRoot -Path $candidate.Path -Root $StreetRoot
        if (-not $allowed -and -not [string]::IsNullOrWhiteSpace($OpenClawRoot)) { $allowed = Test-IsUnderRoot -Path $candidate.Path -Root $OpenClawRoot }
        if (-not $allowed) { throw ('Refusing deletion outside protected roots: ' + $candidate.Path) }
        if (Test-TreeHasReparsePoint -Path $candidate.Path) { throw ('Refusing deletion after reparse-point recheck: ' + $candidate.Path) }
        try{
            Remove-Item -LiteralPath $candidate.Path -Force -Recurse -ErrorAction Stop
            $deletedBytes += [int64]$candidate.Bytes
            $deleted++
            Write-Status 'PASS' ('Removed: ' + $candidate.Path)
        }catch{
            $failure=[pscustomobject]@{Path=[string]$candidate.Path;Reason=[string]$_.Exception.Message;Bytes=[int64]$candidate.Bytes}
            $script:deleteFailures.Add($failure)
            Write-Status 'WARN' ('Remove failed (locked/in use or access denied); continuing: '+[string]$candidate.Path+' | '+[string]$_.Exception.Message)
        }
    }
    if (@($Candidates | Where-Object { $_.Kind -eq 'legacy-controller' }).Count -gt 0) { Refresh-LegacyKnowledgeManifestCounts }

    $resultStatus=if($deleteFailures.Count -gt 0){'PASS_WITH_WARNINGS'}else{'PASS'}
    $finalLines = @('','RESULT: '+$resultStatus,'DeletedPaths: ' + $deleted,'FailedPaths: '+[string]$deleteFailures.Count,'EstimatedBytesFreed: ' + $deletedBytes,'Finished: ' + (Get-Date).ToString('o'))
    [System.IO.File]::AppendAllText($reportPath,($finalLines -join [Environment]::NewLine) + [Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    $finalObject=[pscustomobject][ordered]@{schemaVersion=1;createdAt=(Get-Date).ToString('o');result=$resultStatus;candidateCount=$Candidates.Count;deletedCount=$deleted;failedCount=$deleteFailures.Count;estimatedBytes=$totalBytes;estimatedBytesFreed=$deletedBytes;candidates=$Candidates;deleteFailures=$deleteFailures.ToArray();warnings=@($Warnings)}
    Write-StreetUtf8NoBom -Path $reportJsonPath -Text (($finalObject|ConvertTo-Json -Depth 10)+[Environment]::NewLine)
    $mdLines=@('# Street Advisory cleanup report','','Result: '+$resultStatus,'Deleted: '+[string]$deleted,'Failed: '+[string]$deleteFailures.Count,'Estimated bytes freed: '+[string]$deletedBytes,'')
    foreach($failure in $deleteFailures.ToArray()){$mdLines+=('- FAILED '+[string]$failure.Path+' - '+[string]$failure.Reason)}
    Write-StreetUtf8NoBom -Path $reportMarkdownPath -Text (($mdLines -join [Environment]::NewLine)+[Environment]::NewLine)
    Write-Status $(if($deleteFailures.Count -gt 0){'WARN'}else{'PASS'}) ('Cleanup complete. Removed ' + $deleted + ' path(s), approximately ' + (Format-Bytes -Bytes $deletedBytes) + '; failed locked/access paths=' + [string]$deleteFailures.Count + '.')
    Write-Host ('Cleanup report: ' + $reportPath);Write-Host ('Cleanup JSON: '+$reportJsonPath);Write-Host ('Cleanup Markdown: '+$reportMarkdownPath)
    if (-not $NoPause) { [void](Read-Host 'Press Enter to close') }
    exit 0
} catch {
    Write-Status 'FAIL' $_.Exception.Message
    if (-not $NoPause) { [void](Read-Host 'Press Enter to close') }
    exit 1
} finally {
    if($null -ne $cleanupLock){Exit-StreetWorkflowLock -WorkflowLock $cleanupLock}
}
