[CmdletBinding()]
param([string]$ScratchRoot='',[string]$ReportPath='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
. (Join-Path $PackRoot 'lib/ReleaseProfile.ps1')
$releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version
$results=New-Object 'System.Collections.Generic.List[object]'
function Assert-Audit([bool]$Condition,[string]$Detail){if(-not $Condition){throw $Detail}}
function Assert-AuditThrows([scriptblock]$Body){$thrown=$false;try{& $Body | Out-Null}catch{$thrown=$true};Assert-Audit $thrown 'Expected operation to refuse, but it succeeded.'}
function Run-Audit([string]$Name,[scriptblock]$Body){
    try{& $Body | Out-Null;$results.Add([pscustomobject]@{name=$Name;status='PASS';detail=''});Write-Host ('[PASS] '+$Name) -ForegroundColor Green}
    catch{$results.Add([pscustomobject]@{name=$Name;status='FAIL';detail=$_.Exception.Message});Write-Host ('[FAIL] '+$Name+' :: '+$_.Exception.Message) -ForegroundColor Red}
}
Write-Host ('Street Advisory v'+$releaseVersion+' native OFFLINE audit regressions')
Write-Host 'No model calls, gateway changes, user-knowledge changes, or certification promotion.'
Run-Audit 'Native PowerShell parser: every packaged PS1' {
    $parseFailures=New-Object 'System.Collections.Generic.List[string]'
    foreach($file in @(Get-ChildItem -LiteralPath $PackRoot -Recurse -Filter '*.ps1' -File)){
        $tokens=$null;$errors=$null
        [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
        foreach($errorRow in @($errors)){$parseFailures.Add($file.Name+':'+$errorRow.Extent.StartLineNumber+': '+$errorRow.Message)}
    }
    Assert-Audit ($parseFailures.Count -eq 0) ($parseFailures -join ' | ')
}
if([string]::IsNullOrWhiteSpace($ScratchRoot)){$ScratchRoot=[System.IO.Path]::GetTempPath()}
$base=[System.IO.Path]::GetFullPath($ScratchRoot)
if(-not(Test-Path -LiteralPath $base -PathType Container)){throw 'ScratchRoot must be an existing writable directory. A unique child will be created and removed.'}
foreach($name in @('ReleaseProfile','AdaptiveContext','PathCompat','AtomicFiles','HostAdapter','ControllerLock','ArtifactRecord','KnowledgeLifecycle','KnowledgeTransfer','PortableRuntime','PortableSync','RemoteKnowledge','NativeStreetResearch','LearningLoop')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
[void](Assert-StreetNoReparsePointAncestors -Path $base -Description 'audit scratch root')
$scratch=Join-Path $base ('StreetAudit-'+[guid]::NewGuid().ToString('N'))
$oldStreetHome=$env:STREET_ADVISORY_HOME
$env:STREET_ADVISORY_HOME=Join-Path $scratch 'isolated-home'
New-Item -ItemType Directory -Path $env:STREET_ADVISORY_HOME -Force | Out-Null
try{
    Run-Audit 'User HOME is not assigned by home resolution' {
        $before=$HOME;[void](Get-StreetHostHomeDirectory);[void](Get-StreetAdvisoryLegacyStateBase)
        Assert-Audit ($before -ceq $HOME) 'HOME changed.'
    }
    Run-Audit 'Platform detection agrees with native path separator' {
        Assert-Audit ((Test-StreetHostWindows) -eq ([System.IO.Path]::DirectorySeparatorChar -eq [char]92)) 'Platform was misdetected.'
    }
    Run-Audit 'Atomic replacement works on this actual scratch filesystem' {
        $path=Join-Path $scratch 'atomic/sample.json'
        Write-StreetJsonAtomic -Path $path -Object ([pscustomobject]@{value=1})
        Write-StreetJsonAtomic -Path $path -Object ([pscustomobject]@{value=2})
        Assert-Audit (([System.IO.File]::ReadAllText($path,[System.Text.Encoding]::UTF8)|ConvertFrom-Json).value -eq 2) 'Atomic replacement did not commit.'
    }
    Run-Audit 'Child output does not corrupt returned integer exit code' {
        $child=Join-Path $scratch 'child output.ps1';Write-StreetUtf8NoBom -Path $child -Text "Write-Output 'normal child output'`nexit 7"
        $code=Invoke-StreetPowerShellFile -ScriptPath $child
        Assert-Audit ($code -is [int] -and $code -eq 7) 'Expected one integer exit code of seven.'
    }
    Run-Audit 'Same-console learning child preserves nonzero exit code' {
        $child=Join-Path $scratch 'source limited child.ps1';Write-StreetUtf8NoBom -Path $child -Text 'exit 3'
        $childArgs=Get-StreetPowerShellFileArguments -ScriptPath $child -Arguments @()
        $run=Invoke-StreetLearningNative -Executable (Get-StreetPowerShellExecutable) -Arguments $childArgs -DirectConsole -Quiet
        Assert-Audit ([int]$run.ExitCode -eq 3 -and -not [bool]$run.Success) ('Expected exit=3/success=false, got exit='+[string]$run.ExitCode+' success='+[string]$run.Success)
    }
    Run-Audit 'Native argv preserves spaces, empty strings, quotes and backslashes' {
        $child=Join-Path $scratch 'argument test.ps1';$output=Join-Path $scratch 'args.json'
        Write-StreetUtf8NoBom -Path $child -Text 'param([string]$OutputPath) [System.IO.File]::WriteAllText($OutputPath,(ConvertTo-Json -InputObject @($args) -Compress))'
        $expected=@('two words','','quote"here','tail\','C:\path with spaces\')
        $proc=Start-StreetPowerShellFile -ScriptPath $child -Arguments (@($output)+$expected) -Wait
        try{Assert-Audit ($proc.ExitCode -eq 0) 'Child process failed.'}finally{$proc.Dispose()}
        $actual=ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($output,[System.Text.Encoding]::UTF8))
        Assert-Audit ($actual.Count -eq $expected.Count) 'Argument count changed.'
        for($i=0;$i -lt $expected.Count;$i++){Assert-Audit ([string]$actual[$i] -ceq $expected[$i]) ('Argument changed at index '+$i)}
    }
    Run-Audit 'Path containment refuses an adjacent directory' {
        Assert-AuditThrows {Assert-StreetPathWithinRoot -Root (Join-Path $scratch 'tree') -Path (Join-Path $scratch 'tree-other/file')}
        if(-not(Test-StreetHostWindows)){Assert-AuditThrows {Assert-StreetPathWithinRoot -Root (Join-Path $scratch 'Tree') -Path (Join-Path $scratch 'tree/file')}}
    }
    Run-Audit 'JSON shape preserved while rebasing a foreign Windows root' {
        $value=ConvertFrom-Json -InputObject '{"empty":[],"one":["C:\\old\\item"],"nested":[[]],"number":7,"nil":null}'
        $mapped=Convert-StreetPortableSyncObjectPaths -Value $value -SourceRoot 'C:\old' -DestinationRoot $scratch
        $json=ConvertTo-Json -InputObject $mapped -Depth 16 -Compress
        Assert-Audit ($json -match '"empty":\[\]' -and $json -match '"one":\[' -and $json -match '"nested":\[\[\]\]' -and $json -match '"number":7' -and $json -match '"nil":null') 'JSON collection/scalar shape changed.'
        Assert-Audit ([string]$mapped.one[0] -eq (Join-Path $scratch 'item')) 'Foreign root was not rebased.'
    }
    Run-Audit 'Unchanged JSON bytes are preserved, including root arrays' {
        $source=Join-Path $scratch 'unchanged.json';$dest=Join-Path $scratch 'unchanged-copy.json'
        foreach($text in @('[]','["one"]',' { "keep" : [1] } ')){
            Write-StreetUtf8NoBom -Path $source -Text $text
            Convert-StreetPortableSyncFileForDestination -SourcePath $source -DestinationTempPath $dest -SourceRoot 'C:\not-used' -DestinationRoot $scratch
            Assert-Audit ([System.IO.File]::ReadAllText($dest,[System.Text.Encoding]::UTF8) -ceq $text) 'Unchanged JSON was rewritten.'
        }
    }
    Run-Audit 'Copy rejects traversal and stale source expectations' {
        $source=Join-Path $scratch 'copy-source';$dest=Join-Path $scratch 'copy-dest'
        Write-StreetUtf8NoBom -Path (Join-Path $source 'file.txt') -Text 'keep'
        Assert-AuditThrows {Copy-StreetPortableSyncFileAtomic -SourceRoot $source -DestinationRoot $dest -RelativePath '../escape.txt'}
        Assert-AuditThrows {Copy-StreetPortableSyncFileAtomic -SourceRoot $source -DestinationRoot $dest -RelativePath 'file.txt' -ExpectedSourceHash ('0'*64)}
        Assert-Audit (-not(Test-Path -LiteralPath (Join-Path $dest 'file.txt'))) 'Rejected copy changed the target.'
    }
    Run-Audit 'Sync excludes machine profiles, credentials, and raw accepted knowledge' {
        foreach($path in @('config/model-profile-r3.json','config/learner-profile.json','learning/knowledge/records/a.json')){Assert-Audit (Test-StreetPortableSyncTransientRelativePath -RelativePath $path -Scope street) ('Not excluded: '+$path)}
        foreach($path in @('openclaw.json','credentials/token.json','workspace/auth-profiles.json','workspace/.env')){Assert-Audit (Test-StreetPortableSyncTransientRelativePath -RelativePath $path -Scope openclaw) ('Not excluded: '+$path)}
    }
    Run-Audit 'Sync restores a missing side and does not propagate deletion' {
        $hostRoot=Join-Path $scratch 'sync1/host';$portable=Join-Path $scratch 'sync1/portable';$oc=Join-Path $scratch 'sync1/oc'
        Write-StreetUtf8NoBom -Path (Join-Path $hostRoot 'durable.txt') -Text 'survivor'
        [void](Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot $oc -SkipKnowledgeMerge)
        Remove-Item -LiteralPath (Join-Path $hostRoot 'durable.txt')
        $result=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot $oc -SkipKnowledgeMerge
        Assert-Audit ($result.Success -and [System.IO.File]::ReadAllText((Join-Path $hostRoot 'durable.txt'),[System.Text.Encoding]::UTF8) -eq 'survivor') 'Deletion propagated or missing-side repair failed.'
    }
    Run-Audit 'Conflicts persist over multiple syncs and explicit baseline refresh' {
        $hostRoot=Join-Path $scratch 'sync2/host';$portable=Join-Path $scratch 'sync2/portable';$oc=Join-Path $scratch 'sync2/oc';$portableHome=Join-Path $portable 'StreetAdvisoryData'
        Write-StreetUtf8NoBom -Path (Join-Path $hostRoot 'record.txt') -Text 'base'
        [void](Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot $oc -SkipKnowledgeMerge)
        Write-StreetUtf8NoBom -Path (Join-Path $hostRoot 'record.txt') -Text 'host edit'
        Write-StreetUtf8NoBom -Path (Join-Path $portableHome 'record.txt') -Text 'portable edit'
        $r=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot $oc -SkipKnowledgeMerge
        Assert-Audit ($r.Conflicts -eq 1 -and -not $r.Success) 'Bilateral edits were not a conflict.'
        [void](Write-StreetPortableSyncBaseline -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot $oc)
        Write-StreetUtf8NoBom -Path (Join-Path $hostRoot 'record.txt') -Text 'later host edit'
        $r=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot $oc -SkipKnowledgeMerge
        Assert-Audit ($r.Conflicts -eq 1) 'Unresolved conflict was forgotten.'
        Assert-Audit ([System.IO.File]::ReadAllText((Join-Path $portableHome 'record.txt'),[System.Text.Encoding]::UTF8) -eq 'portable edit') 'Portable conflicting version was overwritten.'
        Write-StreetUtf8NoBom -Path (Join-Path $portableHome 'record.txt') -Text 'later host edit'
        $r=Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot $oc -SkipKnowledgeMerge
        Assert-Audit ($r.Success -and $r.Conflicts -eq 0) 'Explicitly equal resolution remained conflicted.'
    }
    Run-Audit 'Workflow lock refuses concurrent controller and releases cleanly' {
        $path=Join-Path $scratch 'locks/test.lock.json';$lock=Enter-StreetControllerLock -LockPath $path -ControllerName 'audit' -Mode 'test'
        try{Assert-AuditThrows {Enter-StreetControllerLock -LockPath $path -ControllerName 'second' -Mode 'test'}}finally{Exit-StreetControllerLock -LockPath $path -LockRecord $lock}
        Assert-Audit (-not(Test-Path -LiteralPath $path)) 'Owned lock did not release.'
    }
    Run-Audit 'Modern agents.entries workspace relocation retains other config' {
        $config=ConvertFrom-Json -InputObject '{"models":{"keep":"remote"},"agents":{"entries":{"street":{"workspace":"C:\\old\\workspace-street","agentDir":"C:\\old\\agents\\street"}}}}'
        $mapped=Update-StreetPortableOpenClawConfigPaths -Config $config -SourceStateRoot 'C:\old' -PortableStateRoot $scratch
        Assert-Audit ([string]$mapped.agents.entries.street.workspace -eq (Join-Path $scratch 'workspace-street')) 'entries workspace did not move.'
        Assert-Audit ([string]$mapped.models.keep -eq 'remote') 'Unrelated provider data changed.'
    }
    Run-Audit 'Cloned configuration rejects external workspace paths' {
        $config=[pscustomobject]@{agents=[pscustomobject]@{defaults=[pscustomobject]@{workspace=(Join-Path $scratch 'outside')}}}
        Assert-AuditThrows {Update-StreetPortableOpenClawConfigPaths -Config $config -SourceStateRoot (Join-Path $scratch 'source') -PortableStateRoot (Join-Path $scratch 'portable') -RequireContainedPaths}
    }
    Run-Audit 'Flash-drive relocation is idempotent and leaves capsules immutable' {
        $root=Join-Path $scratch 'relocated';$data=Join-Path $root 'StreetAdvisoryData'
        $manifest=[pscustomobject]@{exportedPortableRoot='C:\old-usb'}
        Write-StreetUtf8NoBom -Path (Join-Path $data 'learning/progress.json') -Text '{"path":"C:\\old-usb\\StreetAdvisoryData\\learning\\x"}'
        $capsule=Join-Path $data 'learning/knowledge/records/immutable.json';Write-StreetUtf8NoBom -Path $capsule -Text '{"immutable":"C:\\old-usb"}'
        $before=[System.IO.File]::ReadAllText($capsule,[System.Text.Encoding]::UTF8)
        Update-StreetPortableLocation -PortableRoot $root -Manifest $manifest
        Update-StreetPortableLocation -PortableRoot $root -Manifest $manifest
        $updated=[System.IO.File]::ReadAllText((Join-Path $data 'learning/progress.json'),[System.Text.Encoding]::UTF8)|ConvertFrom-Json
        Assert-Audit ([string]$updated.path -eq (Join-Path $data 'learning/x')) 'Mounted path was not updated.'
        Assert-Audit ([System.IO.File]::ReadAllText($capsule,[System.Text.Encoding]::UTF8) -ceq $before) 'Capsule was rewritten during relocation.'
    }
    Run-Audit 'Reference snapshot validates capsules and removes retired material' {
        $learner=Get-StreetAdvisoryLearnerDefaultProfile;$roots=Get-StreetKnowledgeTransferRoots -LearnerProfile $learner -HomeRoot (Join-Path $scratch 'snapshot')
        $capsule=[pscustomobject][ordered]@{schemaVersion=1;capsuleId='';contentHash='';integrityHash='';createdAt='2026-09-05T00:00:00Z';learnerId=$roots.Identity.LearnerId;objectiveId=$roots.Identity.ObjectiveId;learnerScope=$roots.Identity.LearnerScope;artifactType='research';status='accepted';core=[pscustomobject]@{question='fixture question';evidence=@('https://example.test/source');finding='fixture finding';uncertainty='synthetic';nextAction='verify'};review=[pscustomobject]@{louisDecision='ACCEPT';caineGate='PASS'};provenance=[pscustomobject]@{normalizedRecordPath='home:/fixture.json';rawArtifactPath='home:/fixture.md'}}
        $capsule.contentHash=Get-StreetKnowledgeCapsuleContentHash -Capsule $capsule;$capsule.capsuleId=$capsule.contentHash;$capsule.integrityHash=Get-StreetKnowledgeCapsuleIntegrityHash -Capsule $capsule
        $path=Join-Path $roots.RecordsRoot ($capsule.capsuleId+'.json')
        Write-StreetJsonAtomic -Path $path -Object $capsule -Depth 16
        $snapshot=Get-StreetRemoteReferenceSnapshot -LearnerProfile $learner -HomeRoot $roots.HomeRoot
        Assert-Audit ($snapshot.Included -eq 1 -and $snapshot.Text -match 'fixture finding') 'Valid reviewed capsule missing.'
        $index=New-StreetKnowledgeLifecycleIndex -StateRoot $roots.LearnerRoot -LearnerProfile $learner
        $index.entries=@([pscustomobject]@{capsuleId=$capsule.capsuleId;classification='CURRENT';retrievalState='RETIRED';supersededBy='';lastReviewedAt='2026-09-05T00:00:00Z'})
        [void](Save-StreetKnowledgeLifecycleIndex -Index $index -StateRoot $roots.LearnerRoot -LearnerProfile $learner)
        $snapshot=Get-StreetRemoteReferenceSnapshot -LearnerProfile $learner -HomeRoot $roots.HomeRoot
        Assert-Audit ($snapshot.Included -eq 0 -and $snapshot.Text -notmatch 'fixture finding') 'Retired material remained active.'
        $capsule.core.finding='tampered';Write-StreetJsonAtomic -Path $path -Object $capsule -Depth 16
        Assert-AuditThrows {Get-StreetRemoteReferenceSnapshot -LearnerProfile $learner -HomeRoot $roots.HomeRoot}
    }
    Run-Audit 'Legacy learning state can advance without nextWebQuestion property' {
        $legacy=[pscustomobject]@{webTopicCursor=0;recentWebQuestions=@();sourceLimitedWebQuestions=@();lastWebQuestionSelectionMode=''}
        $seed=Select-StreetCuriositySeedQuestion -SelectionMode Random
        $next=Advance-StreetLearningWebQuestion -State $legacy -CurrentQuestion ([string]$seed.Question) -SkipCuriosity
        Assert-Audit ($null -ne $legacy.PSObject.Properties['nextWebQuestion'] -and -not[string]::IsNullOrWhiteSpace([string]$next)) 'Older state could not acquire/advance nextWebQuestion.'
    }
    Run-Audit 'OpenClaw configuration validation timeout remains bounded' {
        $releaseDefaults=Get-StreetAdvisoryBaseReleaseProfile
        Assert-Audit ($releaseDefaults.OpenClawConfigValidationTimeoutSeconds -eq 240) 'Safety-critical OpenClaw config validation must remain bounded at 240 seconds.'
        $contextSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib/AgentContextProfile.ps1'),[System.Text.Encoding]::UTF8)
        $migrationSource=[System.IO.File]::ReadAllText((Join-Path $PackRoot 'lib/LearnerMigration.ps1'),[System.Text.Encoding]::UTF8)
        Assert-Audit ($contextSource -notmatch "@\('config','validate'\) -TimeoutSeconds 30") 'Runtime-policy validation still contains a 30-second hard limit.'
        Assert-Audit ($migrationSource -notmatch "@\('config','validate'\) -TimeoutSeconds 30") 'Learner migration/rollback validation still contains a 30-second hard limit.'
        Assert-Audit ($contextSource -match 'OpenClawConfigValidationTimeoutSeconds' -and $migrationSource -match 'OpenClawConfigValidationTimeoutSeconds') 'Safety-critical validators do not consume the shared release timeout.'
    }
    Run-Audit 'Release defaults retain adaptive 32K/50K policy and time-based review intervals' {
        $releaseDefaults=Get-StreetAdvisoryBaseReleaseProfile
        Assert-Audit ($releaseDefaults.Version -eq '25.9') 'Release identity changed.'
        Assert-Audit ($releaseDefaults.AdaptiveStandardContextTokens -eq 32000 -and $releaseDefaults.AdaptiveExtendedContextTokens -eq 50000 -and $releaseDefaults.PreferredContextTokens -eq 50000) 'Adaptive context defaults must remain 32K standard / 50K extended with a 50K certified ceiling.'
        Assert-Audit ($releaseDefaults.LouisDeepAuditHours -eq 24 -and $releaseDefaults.CaineDeepAuditHours -eq 72 -and $releaseDefaults.DeepAuditFailureRetryHours -eq 6) 'Time-based review intervals changed.'
        $small=Get-StreetAdaptiveContextPlan -AgentId 'street' -SessionLabel 'native-adaptive-small' -SystemPrompt 'system' -UserPrompt ('x'*4000) -MaxOutputTokens 1024 -ReleaseProfile $releaseDefaults
        $large=Get-StreetAdaptiveContextPlan -AgentId 'street' -SessionLabel 'native-adaptive-large' -SystemPrompt 'system' -UserPrompt ('x'*90000) -MaxOutputTokens 3072 -ReleaseProfile $releaseDefaults
        Assert-Audit ($small.ContextTokens -eq 32000 -and $small.Tier -eq 'STANDARD32K') 'Small packet did not select 32K standard context.'
        Assert-Audit ($large.ContextTokens -eq 50000 -and $large.Tier -eq 'EXTENDED50K') 'Large packet did not select 50K extended context.'
    }
}finally{
    $env:STREET_ADVISORY_HOME=$oldStreetHome
    if(Test-Path -LiteralPath $scratch -PathType Container){Remove-Item -LiteralPath $scratch -Recurse -Force}
}
$failed=@($results | Where-Object status -eq 'FAIL').Count
$report=[pscustomobject]@{schemaVersion=1;release=$releaseVersion;nativeExecuted=$true;powerShell=[string]$PSVersionTable.PSVersion;platform=(Get-StreetHostPlatform);scratchFilesystemPath=$base;passed=($results.Count-$failed);failed=$failed;liveModelOrPiTested=$false;results=@($results | ForEach-Object {$_})}
if(-not[string]::IsNullOrWhiteSpace($ReportPath)){Write-StreetJsonAtomic -Path ([System.IO.Path]::GetFullPath($ReportPath)) -Object $report -Depth 12;Write-Host ('Report: '+$ReportPath)}
Write-Host ('Native offline results: PASS='+($results.Count-$failed)+' FAIL='+$failed+'. This is not live certification.')
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
if($failed -gt 0){exit 1}else{exit 0}
