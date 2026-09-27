[CmdletBinding()]
param([string]$JsonReportPath='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','HostAdapter','ControllerLock','OpenClawConfigMutation','PortableRuntime','PortableSync','ArtifactRecord','Certification','PortableSession','RuntimeTelemetry')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
$rows=New-Object 'System.Collections.Generic.List[object]'
function Assert-Hardening([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Assert-HardeningThrows([scriptblock]$Body){$threw=$false;try{& $Body|Out-Null}catch{$threw=$true};Assert-Hardening $threw 'Expected a refusal.'}
function Test-Hardening([string]$Name,[scriptblock]$Body){
    try{& $Body|Out-Null;$rows.Add([pscustomobject]@{name=$Name;status='PASS';detail=''});Write-Host ('[PASS] '+$Name) -ForegroundColor Green}
    catch{$rows.Add([pscustomobject]@{name=$Name;status='FAIL';detail=$_.Exception.Message});Write-Host ('[FAIL] '+$Name+' :: '+$_.Exception.Message) -ForegroundColor Red}
}
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('StreetHardening-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $scratch -Force|Out-Null
$oldHome=$env:STREET_ADVISORY_HOME;$env:STREET_ADVISORY_HOME=Join-Path $scratch 'home'
function New-HardeningConfig {return ('{"models":{"providers":{"ollama":{}}},"agents":{"defaults":{},"entries":{"street":{"id":"street"},"louis":{"id":"louis"},"caine":{"id":"caine"}}},"diagnostics":{"enabled":true,"stuckSessionWarnMs":1,"stuckSessionAbortMs":2}}'|ConvertFrom-Json)}
try{
    Test-Hardening 'Native parser accepts all executable PS1 files' {
        $failures=New-Object 'System.Collections.Generic.List[string]'
        foreach($file in @(Get-ChildItem -LiteralPath $PackRoot -Filter '*.ps1' -Recurse -File)){
            $tokens=$null;$errors=$null;[void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
            foreach($errorRow in @($errors)){$failures.Add($file.Name+':'+$errorRow.Extent.StartLineNumber+' '+$errorRow.Message)}
        }
        Assert-Hardening ($failures.Count -eq 0) ($failures -join ' | ')
    }
    Test-Hardening 'Old schema omits optional diagnostics without guessing versions' {
        $schema='{"properties":{"diagnostics":{"properties":{"enabled":{"type":"boolean"}}}}}'|ConvertFrom-Json
        $caps=Get-StreetOpenClawRuntimeCapabilities -Schema $schema
        Assert-Hardening ($caps.SchemaKnown -and -not $caps.SupportsStuckSessionThresholds) 'Old schema was treated as supporting new keys.'
    }
    Test-Hardening 'New schema supports both optional diagnostics' {
        $schema='{"properties":{"diagnostics":{"properties":{"stuckSessionWarnMs":{"type":"number"},"stuckSessionAbortMs":{"type":"number"}}}}}'|ConvertFrom-Json
        Assert-Hardening ((Get-StreetOpenClawRuntimeCapabilities -Schema $schema).SupportsStuckSessionThresholds) 'Declared keys were not detected.'
    }
    Test-Hardening 'Schema local references and recursion are bounded' {
        $schema='{"properties":{"diagnostics":{"$ref":"#/$defs/diag"}},"$defs":{"diag":{"properties":{"stuckSessionWarnMs":{},"stuckSessionAbortMs":{}}}}}'|ConvertFrom-Json
        Assert-Hardening ((Get-StreetOpenClawRuntimeCapabilities -Schema $schema).SupportsStuckSessionThresholds) 'Local schema reference was missed.'
        $cycle='{"$ref":"#/definitions/loop","definitions":{"loop":{"$ref":"#/definitions/loop"}}}'|ConvertFrom-Json
        Assert-Hardening (-not(Test-StreetOpenClawSchemaPath -Schema $cycle -Path @('diagnostics','stuckSessionWarnMs'))) 'Cyclic schema was accepted.'
    }
    Test-Hardening 'Schema descriptions never masquerade as properties' {
        $schema='{"description":"diagnostics stuckSessionWarnMs stuckSessionAbortMs"}'|ConvertFrom-Json
        Assert-Hardening (-not(Get-StreetOpenClawRuntimeCapabilities -Schema $schema).SupportsStuckSessionThresholds) 'Description text was mistaken for schema support.'
    }
    Test-Hardening 'Compatibility policy preserves unrelated diagnostics and required timeouts' {
        $config=New-HardeningConfig
        [void](Set-StreetOpenClawRuntimeTimeoutPolicy -Config $config -SupportsStuckSessionThresholds $false)
        Assert-Hardening ($config.diagnostics.enabled -eq $true) 'Unrelated diagnostics were removed.'
        Assert-Hardening ($null -eq $config.diagnostics.PSObject.Properties['stuckSessionWarnMs'] -and $null -eq $config.diagnostics.PSObject.Properties['stuckSessionAbortMs']) 'Optional keys remain.'
        Assert-Hardening ((Test-StreetConfigRuntimeTimeoutPolicy -Config $config -SupportsStuckSessionThresholds $false).Success) 'Required compatible timeouts failed validation.'
    }
    Test-Hardening 'Supported diagnostics get intended values and are idempotent' {
        $config=New-HardeningConfig
        [void](Set-StreetOpenClawRuntimeTimeoutPolicy -Config $config -SupportsStuckSessionThresholds $true)
        $before=ConvertTo-StreetOpenClawConfigJson -Config $config
        [void](Set-StreetOpenClawRuntimeTimeoutPolicy -Config $config -SupportsStuckSessionThresholds $true)
        Assert-Hardening ($before -ceq (ConvertTo-StreetOpenClawConfigJson -Config $config)) 'Policy application changed identical state.'
        Assert-Hardening ((Test-StreetConfigRuntimeTimeoutPolicy -Config $config -SupportsStuckSessionThresholds $true).Success) 'Supported timeouts failed validation.'
    }
    # Deliberately fake only the external validator. Real candidate-file and
    # environment handling are exercised for both rejection and exceptions.
    function Invoke-StreetOpenClawCapture {
        param([string[]]$Arguments,[int]$TimeoutSeconds,[string]$Activity)
        if($env:OPENCLAW_CONFIG_PATH -eq $script:TestOriginalConfig){throw 'Candidate isolation failed.'}
        if(-not(Test-Path -LiteralPath $env:OPENCLAW_CONFIG_PATH -PathType Leaf)){throw 'No candidate file was written.'}
        $script:SeenValidationCandidate=$env:OPENCLAW_CONFIG_PATH
        if($script:ThrowValidation){throw 'SIMULATED_VALIDATOR_TIMEOUT'}
        return [pscustomobject]@{Success=$false;ExitCode=1;Output='SIMULATED_SCHEMA_REJECTION'}
    }
    Test-Hardening 'Rejected candidate leaves exact live config bytes and environment untouched' {
        $script:TestOriginalConfig=Join-Path $scratch 'openclaw.json';$original=' { "keep" : 1 } '
        Write-StreetUtf8NoBom -Path $script:TestOriginalConfig -Text $original
        $saved=$env:OPENCLAW_CONFIG_PATH;$env:OPENCLAW_CONFIG_PATH=$script:TestOriginalConfig
        try{
            $script:ThrowValidation=$false
            $result=Test-StreetOpenClawCandidateConfig -Config (New-HardeningConfig) -ActiveConfigPath $script:TestOriginalConfig
            Assert-Hardening (-not $result.Success) 'Rejection was promoted to success.'
            Assert-Hardening ([IO.File]::ReadAllText($script:TestOriginalConfig) -ceq $original) 'Live config changed.'
            Assert-Hardening ($env:OPENCLAW_CONFIG_PATH -ceq $script:TestOriginalConfig) 'Environment was not restored.'
            Assert-Hardening (-not(Test-Path -LiteralPath $script:SeenValidationCandidate)) 'Candidate file leaked.'
        }finally{$env:OPENCLAW_CONFIG_PATH=$saved}
    }
    Test-Hardening 'Validator timeout restores environment and removes candidate' {
        $saved=$env:OPENCLAW_CONFIG_PATH;$env:OPENCLAW_CONFIG_PATH=$script:TestOriginalConfig
        try{
            $script:ThrowValidation=$true
            Assert-HardeningThrows {Test-StreetOpenClawCandidateConfig -Config (New-HardeningConfig) -ActiveConfigPath $script:TestOriginalConfig}
            Assert-Hardening ($env:OPENCLAW_CONFIG_PATH -ceq $script:TestOriginalConfig) 'Timeout leaked candidate environment.'
            Assert-Hardening (-not(Test-Path -LiteralPath $script:SeenValidationCandidate)) 'Timeout leaked candidate file.'
        }finally{$script:ThrowValidation=$false;$env:OPENCLAW_CONFIG_PATH=$saved}
    }
    Test-Hardening 'Failed, skipped and stale certification records are never reused' {
        foreach($status in @('FAIL','SKIP','RUNNING')){
            Assert-Hardening (-not(Test-StreetReusableCertificationResult -Result ([pscustomobject]@{status=$status;fingerprint='a'}) -Fingerprint 'a')) ($status+' reused.')
        }
        Assert-Hardening (-not(Test-StreetReusableCertificationResult -Result ([pscustomobject]@{status='PASS';fingerprint='old'}) -Fingerprint 'new')) 'Stale pass reused.'
        Assert-Hardening (Test-StreetReusableCertificationResult -Result ([pscustomobject]@{status='PASS';fingerprint='new'}) -Fingerprint 'new') 'Matching pass not reusable.'
        Assert-Hardening (-not(Test-StreetReusableCertificationResult -Result ([pscustomobject]@{status='PASS'}) -Fingerprint 'new')) 'Unfingerprinted pass reused.'
    }
    Test-Hardening 'Sync preview writes neither destination state nor baseline' {
        $hostRoot=Join-Path $scratch 'preview-host';$portable=Join-Path $scratch 'preview-portable';$oc=Join-Path $scratch 'preview-oc'
        Write-StreetUtf8NoBom -Path (Join-Path $hostRoot 'durable.txt') -Text 'original'
        $preview=Get-StreetPortableSyncPreview -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot $oc -SkipKnowledgeMerge
        Assert-Hardening ($preview.PlannedCopies -eq 1 -and -not $preview.WritesPerformed) 'Incorrect preview.'
        Assert-Hardening (-not(Test-Path -LiteralPath $portable)) 'Preview created destination.'
        Assert-Hardening (-not(Test-Path -LiteralPath (Join-Path $hostRoot 'runtime'))) 'Preview acquired a write lock.'
    }
    Test-Hardening 'Learner mismatch is refused before any synchronization write' {
        $hostRoot=Join-Path $scratch 'identity-host';$portable=Join-Path $scratch 'identity-portable'
        $a=Get-StreetAdvisoryLearnerDefaultProfile
        # Persist the public configuration shape, not the resolved profile object.
        $learnerConfig=[pscustomobject]@{schemaVersion=[int]$a.SchemaVersion;agentId=[string]$a.AgentId;displayName='Street';objectiveId=[string]$a.ObjectiveId;compatibilityRoleKey='street'}
        Write-StreetJsonAtomic -Path (Join-Path $hostRoot 'config/learner-profile.json') -Object $learnerConfig
        $learnerConfig.agentId='another-learner';$learnerConfig.displayName='Another'
        Write-StreetJsonAtomic -Path (Join-Path $portable 'StreetAdvisoryData/config/learner-profile.json') -Object $learnerConfig
        $hostProfile=Get-StreetAdvisoryLearnerProfile -ConfigPath (Join-Path $hostRoot 'config/learner-profile.json')
        $portableProfile=Get-StreetAdvisoryLearnerProfile -ConfigPath (Join-Path $portable 'StreetAdvisoryData/config/learner-profile.json')
        Assert-Hardening ($hostProfile.AgentId -cne $portableProfile.AgentId) 'Fixture profiles are not distinct valid learners.'
        Assert-HardeningThrows {Invoke-StreetPortableBidirectionalSync -PortableRoot $portable -HostStreetRoot $hostRoot -HostOpenClawRoot (Join-Path $scratch 'identity-oc') -SkipKnowledgeMerge}
        Assert-Hardening (-not(Test-Path -LiteralPath (Join-Path $portable 'sync-baseline.json'))) 'Mismatch wrote baseline.'
        Assert-Hardening (-not(Test-Path -LiteralPath (Join-Path $hostRoot 'runtime'))) 'Mismatch created a lock.'
    }
    Test-Hardening 'Atomic byte restoration retains BOM and exact newline bytes' {
        $path=Join-Path $scratch 'byte-profile.json'
        $original=[byte[]]@(239,187,191,123,125,13,10)
        Write-StreetBytesAtomic -Path $path -Bytes $original
        Assert-Hardening ([Convert]::ToBase64String([IO.File]::ReadAllBytes($path)) -ceq [Convert]::ToBase64String($original)) 'Byte snapshot was re-encoded.'
    }
    Test-Hardening 'Portable rebasing includes managed replacement learner workspace' {
        $oc=Join-Path $scratch 'source-oc';$data=Join-Path $scratch 'source-data'
        $newOc=Join-Path $scratch 'dest-oc';$newData=Join-Path $scratch 'dest-data'
        $managed=Join-Path $data 'learner-workspaces/test-learner'
        $config=[pscustomobject]@{agents=[pscustomobject]@{entries=[pscustomobject]@{custom=[pscustomobject]@{workspace=$managed}}}}
        $result=Update-StreetPortableOpenClawConfigPaths -Config $config -SourceStateRoot $oc -PortableStateRoot $newOc -SourceStreetRoot $data -PortableStreetRoot $newData -RequireContainedPaths
        Assert-Hardening ($result.agents.entries.custom.workspace -eq (Join-Path $newData 'learner-workspaces/test-learner')) 'Replacement workspace not relocated.'
        $config.agents.entries.custom.workspace=Join-Path $data 'unapproved/outside'
        Assert-HardeningThrows {Update-StreetPortableOpenClawConfigPaths -Config $config -SourceStateRoot $oc -PortableStateRoot $newOc -SourceStreetRoot $data -PortableStreetRoot $newData -RequireContainedPaths}
    }
    Test-Hardening 'Payload fingerprint invalidates a changed implementation' {
        $root=Join-Path $scratch 'payload';Write-StreetUtf8NoBom -Path (Join-Path $root 'code.ps1') -Text 'one'
        $before=Get-StreetCertificationFingerprint -PackRoot $root -PayloadOnly
        Assert-Hardening ($before -ceq (Get-StreetCertificationFingerprint -PackRoot $root -PayloadOnly)) 'Unchanged bytes are not stable.'
        Write-StreetUtf8NoBom -Path (Join-Path $root 'code.ps1') -Text 'two'
        Assert-Hardening ($before -cne (Get-StreetCertificationFingerprint -PackRoot $root -PayloadOnly)) 'Changed implementation reused old evidence.'
    }
    Test-Hardening 'Local migration journals are excluded from cross-host synchronization' {
        Assert-Hardening (Test-StreetPortableSyncTransientRelativePath -RelativePath 'learner-migrations/old/transaction.json' -Scope street) 'Machine-bound rollback journal would be merged.'
    }
    Test-Hardening 'Owned process cleanup refuses reused identity and releases file handles' {
        $worker=Join-Path $scratch 'owned-worker.ps1';$held=Join-Path $scratch 'held-file.dat';$signal=Join-Path $scratch 'worker-ready'
        Write-StreetUtf8NoBom -Path $worker -Text 'param([string]$Held,[string]$Signal);$stream=[IO.File]::Open($Held,[IO.FileMode]::Create,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None);try{[IO.File]::WriteAllText($Signal,"ready");Start-Sleep -Seconds 90}finally{$stream.Dispose()}'
        $proc=Start-StreetPowerShellFile -ScriptPath $worker -Arguments @('-Held',$held,'-Signal',$signal) -Hidden
        $identity=[pscustomobject]@{pid=$proc.Id;startTicks=$proc.StartTime.ToUniversalTime().Ticks}
        try{
            $wait=[Diagnostics.Stopwatch]::StartNew()
            while(-not(Test-Path -LiteralPath $signal) -and $wait.Elapsed.TotalSeconds -lt 30){if($proc.HasExited){throw 'Owned fixture exited unexpectedly.'};Start-Sleep -Milliseconds 200}
            Assert-Hardening (Test-Path -LiteralPath $signal) 'Owned file-lock fixture did not become ready.'
            Assert-HardeningThrows {Stop-StreetPortableOwnedProcess -Record ([pscustomobject]@{pid=$identity.pid;startTicks=1})}
            $proc.Refresh();Assert-Hardening (-not $proc.HasExited) 'Mismatched identity killed the process.'
            Stop-StreetPortableOwnedProcess -Record $identity
            $opened=[IO.File]::Open($held,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None);$opened.Dispose()
            Remove-Item -LiteralPath $held -Force
        }finally{Stop-StreetPortableOwnedProcess -Record $identity}
    }
    Test-Hardening 'Portable service install is refused before any host operation' {
        $result=Invoke-StreetPortableGatewayControl -Action install
        Assert-Hardening (-not $result.Success -and $result.Output -match 'refuses installed') 'Portable mode tried installed service management.'
    }
    Test-Hardening 'Destination filesystem supports atomic replace and probe cleanup' {
        $dest=Join-Path $scratch 'destination-volume';New-Item -ItemType Directory -Path $dest|Out-Null
        Assert-Hardening ((Test-StreetPortableDestinationWriteSafety -Destination $dest).Success) 'Destination write probe failed.'
        Assert-Hardening (@(Get-ChildItem -LiteralPath $dest -Force).Count -eq 0) 'Probe left files behind.'
    }
    Test-Hardening 'Immutable inventory tolerates mutable changes but rejects added or changed code' {
        $root=Join-Path $scratch 'inventory-boundary';New-Item -ItemType Directory -Path $root|Out-Null
        Write-StreetUtf8NoBom -Path (Join-Path $root 'Application/main.ps1') -Text '# original'
        Write-StreetUtf8NoBom -Path (Join-Path $root 'StreetAdvisoryData/learning/example.txt') -Text 'mutable'
        [void](New-StreetPortableIntegrityInventory -Root $root -OutputPath (Join-Path $root 'portable-integrity.json'))
        Assert-Hardening ((Test-StreetPortableIntegrityInventory -Root $root).Success) 'Fresh inventory failed.'
        Write-StreetUtf8NoBom -Path (Join-Path $root 'StreetAdvisoryData/learning/example.txt') -Text 'changed legitimate state'
        Assert-Hardening ((Test-StreetPortableIntegrityInventory -Root $root).Success) 'Mutable changes invalidated code inventory.'
        $extra=Join-Path $root 'Application/unrecorded.ps1';Write-StreetUtf8NoBom -Path $extra -Text '# unexpected'
        Assert-Hardening (-not(Test-StreetPortableIntegrityInventory -Root $root).Success) 'Uninventoried code accepted.'
        Remove-Item -LiteralPath $extra
        Write-StreetUtf8NoBom -Path (Join-Path $root 'Application/main.ps1') -Text '# tampered'
        Assert-Hardening (-not(Test-StreetPortableIntegrityInventory -Root $root).Success) 'Modified code accepted.'
    }
    Test-Hardening 'Portable orphan cleanup and broad server recovery never touch host processes' {
        $before=$env:STREET_ADVISORY_PORTABLE_SESSION;$env:STREET_ADVISORY_PORTABLE_SESSION=Join-Path $scratch 'not-a-live-session'
        try{
            Assert-Hardening (@(Clear-StreetOrphanedOllamaModelRunners).Count -eq 0) 'Portable session attempted global orphan cleanup.'
            Assert-Hardening (-not(Reset-StreetOllamaService -Force).Success) 'Portable session accepted global recovery.'
            Assert-Hardening (-not(Repair-StreetOllamaDesktopSupervisorRace).Attempted) 'Portable session attempted global desktop race repair.'
        }finally{$env:STREET_ADVISORY_PORTABLE_SESSION=$before}
    }
    Test-Hardening 'Compact report extraction treats CRLF and LF identically' {
        $a="DECISION: PASS`r`n`r`nThis is a substantive pricing finding with a documented uncertainty.`r`n`r`nMore detail."
        $b=$a.Replace("`r`n","`n")
        $left=Get-StreetArtifactFirstSubstantiveParagraph -Text $a
        $right=Get-StreetArtifactFirstSubstantiveParagraph -Text $b
        Assert-Hardening ($left -ceq $right -and $left -match '^This is a substantive') 'Report normalization lost paragraph structure.'
    }
    $keepNativeNoPause=$NoPause
    . (Join-Path $PackRoot 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.ps1') -HarnessLibraryMode -NoPause
    $NoPause=$keepNativeNoPause
    Test-Hardening 'Overnight refuses empty success and unknown child statuses' {
        $path=Join-Path $scratch 'child-result.json'
        $record=[pscustomobject]@{schemaVersion=1;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;passCount=0;warnCount=0;failCount=0;results=@()}
        Write-StreetJsonAtomic -Path $path -Object $record
        Assert-Hardening ($null -eq (Get-StructuredChildResult -Path $path)) 'Empty result was accepted.'
        $record.results=@([pscustomobject]@{name='bad';status='UNKNOWN';detail=''})
        Write-StreetJsonAtomic -Path $path -Object $record
        Assert-Hardening ($null -eq (Get-StructuredChildResult -Path $path)) 'Unknown status was accepted.'
        $record.results=@([pscustomobject]@{name='real';status='PASS';detail=''});$record.passCount=1
        Write-StreetJsonAtomic -Path $path -Object $record
        Assert-Hardening ((Get-StructuredChildResult -Path $path).Pass -eq 1) 'Valid executed result was rejected.'
    }
}finally{
    $env:STREET_ADVISORY_HOME=$oldHome
    try{Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction Stop}catch{$rows.Add([pscustomobject]@{name='Scratch cleanup';status='FAIL';detail=$_.Exception.Message})}
}
$passed=@($rows|Where-Object status -eq 'PASS').Count;$failed=@($rows|Where-Object status -eq 'FAIL').Count
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) 'Street-hardening.json'}
$report=[pscustomobject]@{schemaVersion=1;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;scope='NATIVE_OFFLINE_HARDENING';passCount=$passed;warnCount=0;failCount=$failed;results=@($rows|ForEach-Object{$_});liveChecks='NOT_TESTED'}
Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 12
Write-Host ('SUMMARY: PASS='+$passed+' WARN=0 FAIL='+$failed)
Write-Host ('Report: '+$JsonReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter')}
if($failed -gt 0){exit 1};exit 0
