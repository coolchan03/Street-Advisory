[CmdletBinding()]
param([string]$JsonReportPath='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
. (Join-Path $PackRoot 'lib/ReleaseProfile.ps1')
$releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('StreetAudit-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $scratch -Force|Out-Null
$oldHome=$env:STREET_ADVISORY_HOME
$oldSession=$env:STREET_ADVISORY_OPERATOR_SESSION
$env:STREET_ADVISORY_HOME=Join-Path $scratch 'home'
$env:STREET_ADVISORY_OPERATOR_SESSION=''
$rows=New-Object 'System.Collections.Generic.List[object]'
function Assert-ReleaseAudit([bool]$Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Assert-ReleaseAuditThrows([scriptblock]$Body){
    $threw=$false
    try{& $Body|Out-Null}catch{$threw=$true}
    Assert-ReleaseAudit $threw 'Expected an explicit refusal, but operation succeeded.'
}
function Test-ReleaseAudit([string]$Name,[scriptblock]$Body){
    try{& $Body|Out-Null;$status='PASS';$detail=''}catch{$status='FAIL';$detail=$_.Exception.Message}
    $rows.Add([pscustomobject]@{name=$Name;status=$status;detail=$detail})
    Write-Host ('['+$status+'] '+$Name+$(if($detail){' :: '+$detail}else{''}))
}
function New-ReleaseAuditProfile {return [IO.File]::ReadAllText((Join-Path $PackRoot 'data/learner-profile.default.json'),[Text.Encoding]::UTF8)|ConvertFrom-Json}
function New-ReleaseAuditChild {
    return [pscustomobject]@{schemaVersion=2;requestId=('a'*32);exitCode=0;launchError='';pythonPath=(Join-Path $scratch 'python.exe');testPath=(Join-Path $scratch 'test.py')}
}
function Invoke-ReleaseAuditEvidence($Result){
    return Assert-StreetPythonChildResult -Result $Result -ExpectedRequestId ('a'*32) -ExpectedPythonPath (Join-Path $scratch 'python.exe') -ExpectedTestPath (Join-Path $scratch 'test.py')
}
function Set-ReleaseAuditSources([string[]]$Urls){
    $manifest=Join-Path $scratch 'sources.json';$evidence=Join-Path $scratch 'evidence.md';$list=Join-Path $scratch 'urls.txt'
    $sourceRows=@($Urls|ForEach-Object{[pscustomobject]@{url=$_}})
    Write-StreetJsonAtomic -Path $manifest -Object ([pscustomobject]@{schemaVersion=1;sourceCount=$Urls.Count;sources=$sourceRows})
    Write-StreetUtf8NoBom -Path $evidence -Text (($Urls|ForEach-Object{'URL: '+$_}) -join "`n")
    $listRows=@();for($i=0;$i -lt $Urls.Count;$i++){$listRows+=('S'+($i+1)+' | '+$Urls[$i])}
    Write-StreetUtf8NoBom -Path $list -Text ($listRows -join "`n")
    return @(Get-StreetWebSourceAuditUrls -ManifestPath $manifest -EvidencePath $evidence -UrlListPath $list)
}
try{
    foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','HostAdapter','ControllerLock','RuntimeTelemetry','AgentContextProfile','LearningLoop','TestEvidence','ReportStatus','DiagnosticReports')){
        . (Join-Path $PackRoot ('lib/'+$name+'.ps1'))
    }
    Write-Host ('Street Advisory v'+$releaseVersion+' isolated native audit: no model, web, Gateway or user knowledge changes.')
    Test-ReleaseAudit 'Native PowerShell parser accepts every packaged PS1' {
        $problems=New-Object 'System.Collections.Generic.List[string]'
        foreach($file in @(Get-ChildItem -LiteralPath $PackRoot -Filter '*.ps1' -Recurse -File)){
            $tokens=$null;$errors=$null
            [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
            foreach($parseError in @($errors)){$problems.Add($file.Name+':'+$parseError.Extent.StartLineNumber+' '+$parseError.Message)}
        }
        Assert-ReleaseAudit ($problems.Count -eq 0) ($problems -join ' | ')
    }
    Test-ReleaseAudit 'New default is Learner with unchanged storage identity' {
        $p=Get-StreetAdvisoryLearnerDefaultProfile
        Assert-ReleaseAudit ($p.DisplayName -eq 'Learner' -and $p.AgentId -eq 'street' -and $p.CompatibilityRoleKey -eq 'street') 'Default identity changed incompatibly.'
    }
    Test-ReleaseAudit 'Legacy default label resolves without rewriting input or namespace' {
        $raw=New-ReleaseAuditProfile;$raw.displayName='Street'
        $before=ConvertTo-Json -InputObject $raw -Compress
        $p=ConvertTo-StreetAdvisoryLearnerProfile -Config $raw
        Assert-ReleaseAudit ($p.DisplayName -eq 'Learner' -and $p.ConfiguredDisplayName -eq 'Street' -and (ConvertTo-Json -InputObject $raw -Compress) -ceq $before) 'Display migration changed caller data.'
        Assert-ReleaseAudit ($p.StateScopeKey -eq (Get-StreetAdvisoryLearnerDefaultProfile).StateScopeKey) 'Display changed knowledge namespace.'
    }
    Test-ReleaseAudit 'Custom learner display names are preserved' {
        $raw=New-ReleaseAuditProfile;$raw.displayName='Student Avery'
        Assert-ReleaseAudit ((ConvertTo-StreetAdvisoryLearnerProfile -Config $raw).DisplayName -eq 'Student Avery') 'Custom name lost.'
    }
    Test-ReleaseAudit 'Neutral role aliases preserve managed routing IDs' {
        $p=Get-StreetAdvisoryLearnerDefaultProfile
        Assert-ReleaseAudit ((Get-StreetAdvisoryRoleDisplayName -Role student -LearnerProfile $p) -eq 'Learner') 'Student alias failed.'
        Assert-ReleaseAudit ((Get-StreetAdvisoryRoleDisplayName -Role judge) -eq 'Judge' -and (Get-StreetAdvisoryRoleDisplayName -Role manager) -eq 'Manager') 'Role labels failed.'
        Assert-ReleaseAudit (((Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $p) -join ',') -eq 'street,louis,caine') 'Routing IDs changed.'
    }
    Test-ReleaseAudit 'Display names cannot contain terminal escape controls' {
        $raw=New-ReleaseAuditProfile;$raw.displayName='bad'+[char]27+'name'
        Assert-ReleaseAuditThrows {ConvertTo-StreetAdvisoryLearnerProfile -Config $raw}
    }
    Test-ReleaseAudit 'Managed judge and manager identity blocks use neutral names' {
        $judge=Get-StreetAdvisoryManagedIdentityBlock -Role louis
        $manager=Get-StreetAdvisoryManagedIdentityBlock -Role caine
        Assert-ReleaseAudit ($judge -match 'Judge' -and $manager -match 'Manager') 'Managed identities are not neutral.'
    }
    Test-ReleaseAudit 'Diagnostic redaction removes complete quoted JSON secrets' {
        $sample='{"password": "my secret phrase", "api_key": "abc def ghi", token=''opaque secret token'', "safe": "visible"}'
        $redacted=Redact-StreetDiagnosticText -Text $sample
        Assert-ReleaseAudit ($redacted -notmatch 'my secret phrase|abc def ghi|opaque secret token') 'Quoted secret value leaked through redaction.'
        Assert-ReleaseAudit ($redacted -match '"password"\s*:\s*"\[REDACTED\]"' -and $redacted -match '"api_key"\s*:\s*"\[REDACTED\]"') 'Quoted secret value was only partially redacted.'
        Assert-ReleaseAudit ($redacted -match '"safe"\s*:\s*"visible"') 'Non-secret diagnostic value was unexpectedly removed.'
    }
    Test-ReleaseAudit 'Atomic JSON preserves an empty root array' {
        $path=Join-Path $scratch 'empty.json';Write-StreetJsonAtomic -Path $path -Object @()
        Assert-ReleaseAudit ((Read-StreetUtf8Text $path).Trim() -eq '[]') 'Empty array was removed.'
    }
    Test-ReleaseAudit 'Atomic JSON preserves singleton and nested array shapes' {
        $path=Join-Path $scratch 'one.json';Write-StreetJsonAtomic -Path $path -Object @([pscustomobject]@{a=@();b=@('one')})
        $text=Read-StreetUtf8Text $path
        Assert-ReleaseAudit ($text.Trim().StartsWith('[') -and $text -match '"a"\s*:\s*\[\s*\]' -and $text -match '"b"\s*:\s*\[') 'Array shape changed.'
    }
    Test-ReleaseAudit 'Native child exit 3 is not changed to successful zero' {
        $path=Join-Path $scratch 'child.ps1';Write-StreetUtf8NoBom -Path $path -Text "Write-Output 'child evidence'; exit 3"
        $child=Invoke-StreetPowerShellFile -ScriptPath $path -Capture
        Assert-ReleaseAudit ($child.ExitCode -eq 3 -and $child.Output -match 'child evidence') 'Child result was lost.'
    }
    Test-ReleaseAudit 'Valid current child evidence preserves numeric exit codes' {
        $row=New-ReleaseAuditChild
        Assert-ReleaseAudit ((Invoke-ReleaseAuditEvidence $row) -eq 0) 'Valid zero rejected.'
        $row.exitCode=2;Assert-ReleaseAudit ((Invoke-ReleaseAuditEvidence $row) -eq 2) 'Nonzero exit changed.'
    }
    Test-ReleaseAudit 'Missing and null child exits are never success' {
        $row=New-ReleaseAuditChild;$row.PSObject.Properties.Remove('exitCode')
        Assert-ReleaseAuditThrows {Invoke-ReleaseAuditEvidence $row}
        $row=New-ReleaseAuditChild;$row.exitCode=$null
        Assert-ReleaseAuditThrows {Invoke-ReleaseAuditEvidence $row}
    }
    Test-ReleaseAudit 'String boolean and fractional child exits are refused' {
        foreach($value in @('0',$true,0.5)){$row=New-ReleaseAuditChild;$row.exitCode=$value;Assert-ReleaseAuditThrows {Invoke-ReleaseAuditEvidence $row}}
    }
    Test-ReleaseAudit 'Stale request nonce is refused' {
        $row=New-ReleaseAuditChild;$row.requestId='b'*32;Assert-ReleaseAuditThrows {Invoke-ReleaseAuditEvidence $row}
    }
    Test-ReleaseAudit 'Wrong test or interpreter path is refused' {
        foreach($key in @('testPath','pythonPath')){$row=New-ReleaseAuditChild;$row.$key=Join-Path $scratch 'other';Assert-ReleaseAuditThrows {Invoke-ReleaseAuditEvidence $row}}
    }
    Test-ReleaseAudit 'Child launch errors override any zero exit claim' {
        $row=New-ReleaseAuditChild;$row.launchError='could not start';Assert-ReleaseAuditThrows {Invoke-ReleaseAuditEvidence $row}
    }
    Test-ReleaseAudit 'Unittest and static summaries both establish executed checks' {
        $unit=Get-StreetPythonExecutedEvidence -Output "Ran 2 tests in 0.123s`r`n`r`nOK`r`n" -ExitCode 0
        $static=Get-StreetPythonExecutedEvidence -Output 'FINAL SUMMARY: PASS=3 FAIL=0' -ExitCode 0
        Assert-ReleaseAudit ($unit.ObservedChecks -eq 2 -and $static.ObservedChecks -eq 3) 'Recognized summary counts were lost.'
    }
    Test-ReleaseAudit 'Zero exit without executed-test evidence cannot pass' {
        Assert-ReleaseAuditThrows {Get-StreetPythonExecutedEvidence -Output 'hello' -ExitCode 0}
        Assert-ReleaseAuditThrows {Get-StreetPythonExecutedEvidence -Output 'SUMMARY: PASS=0 FAIL=0' -ExitCode 0}
    }
    Test-ReleaseAudit 'Failed or all-skipped summaries cannot pass' {
        Assert-ReleaseAuditThrows {Get-StreetPythonExecutedEvidence -Output 'SUMMARY: PASS=3 FAIL=1' -ExitCode 0}
        Assert-ReleaseAuditThrows {Get-StreetPythonExecutedEvidence -Output "Ran 2 tests in 0.1s`nOK (skipped=2)" -ExitCode 0}
    }
    Test-ReleaseAudit 'Nonzero exit overrides a successful summary' {
        Assert-ReleaseAuditThrows {Get-StreetPythonExecutedEvidence -Output 'SUMMARY: PASS=2 FAIL=0' -ExitCode 2}
    }
    Test-ReleaseAudit 'Log size is bounded before contents are loaded' {
        $path=Join-Path $scratch 'large.txt';Write-StreetUtf8NoBom -Path $path -Text ('x'*100)
        Assert-ReleaseAuditThrows {Read-StreetBoundedTestLog -Path $path -MaximumBytes 20}
        Assert-ReleaseAudit ((Read-StreetBoundedTestLog -Path $path -MaximumBytes 1000).Length -eq 100) 'Bounded read failed.'
    }
    Test-ReleaseAudit 'Second operator session preserves existing log evidence' {
        [void](Start-StreetOperatorLogSession -Workflow 'audit-one')
        Write-StreetOperatorLog -Component 'STREET' -Status 'INFO' -Text 'unique-audit-evidence'
        [void](Start-StreetOperatorLogSession -Workflow 'audit-two')
        $path=Join-Path $env:STREET_ADVISORY_HOME 'logs/LATEST.txt'
        $text=Read-StreetUtf8Text $path
        Assert-ReleaseAudit ($text -match 'unique-audit-evidence' -and $text -match 'audit-two' -and $text -match '\[LEARNER\]') 'Log was truncated or role tag was not resolved.'
    }
    Test-ReleaseAudit 'Operator log rejects a directory as its target' {
        Assert-ReleaseAuditThrows {Assert-StreetOperatorLogTarget -Path $scratch}
    }
    Test-ReleaseAudit 'Managed provenance accepts configured two-source minimum' {
        $releaseAuditProfile=Get-StreetAdvisoryReleaseProfile
        Assert-ReleaseAudit ([int]$releaseAuditProfile.WebEvidenceSourceMinimum -eq 2) 'Release profile no longer advertises the F137 two-source minimum.'
        $urls=@(Set-ReleaseAuditSources @('https://a.example/a','https://b.example/b'))
        Assert-ReleaseAudit ($urls.Count -eq 2) 'Configured two-host provenance minimum was rejected.'
    }
    Test-ReleaseAudit 'Managed provenance rejects three URLs from one host' {
        Assert-ReleaseAuditThrows {Set-ReleaseAuditSources @('https://a.example/a','https://a.example/b','https://a.example/c')}
    }
    Test-ReleaseAudit 'Managed provenance accepts three matching distinct hosts' {
        $urls=@(Set-ReleaseAuditSources @('https://a.example/a','https://b.example/b','https://c.example/c'))
        Assert-ReleaseAudit ($urls.Count -eq 3) 'Three-host provenance was rejected.'
    }
    Test-ReleaseAudit 'Report viewer cannot open outside-scope or executable files' {
        $root=Join-Path $scratch 'reports';New-Item -ItemType Directory -Path $root -Force|Out-Null
        $outside=Join-Path $scratch 'outside.md';Write-StreetUtf8NoBom -Path $outside -Text 'outside'
        $scriptFile=Join-Path $root 'unsafe.ps1';Write-StreetUtf8NoBom -Path $scriptFile -Text 'exit 0'
        Assert-ReleaseAuditThrows {Resolve-StreetReportViewPath -Root $root -Path $outside}
        Assert-ReleaseAuditThrows {Resolve-StreetReportViewPath -Root $root -Path $scriptFile}
        $inside=Join-Path $root 'inside.md';Write-StreetUtf8NoBom -Path $inside -Text 'inside'
        Assert-ReleaseAudit ((Resolve-StreetReportViewPath -Root $root -Path $inside) -eq $inside) 'Valid report path refused.'
    }
    Test-ReleaseAudit 'Token viewer never assumes missing capacity is 50K' {
        $row=[pscustomobject]@{promptEvalCount=100;outputTokens=20;at='';agent='street';sessionLabel='audit';stopReason='stop'}
        $observation=Get-StreetReportTokenObservation -Record $row
        Assert-ReleaseAudit ($observation.TokenTotal -eq 120 -and $null -eq $observation.Capacity -and $null -eq $observation.Percent) 'Unknown capacity was invented.'
        $row|Add-Member -NotePropertyName selectedContextTokens -NotePropertyValue 32000
        $observation=Get-StreetReportTokenObservation -Record $row
        Assert-ReleaseAudit ($observation.Capacity -eq 32000 -and $observation.Percent -eq 0.4) 'Actual configured capacity ignored.'
    }
}catch{
    $rows.Add([pscustomobject]@{name='Audit setup';status='FAIL';detail=$_.Exception.Message})
}finally{
    $env:STREET_ADVISORY_HOME=$oldHome;$env:STREET_ADVISORY_OPERATOR_SESSION=$oldSession
    try{Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction Stop}catch{$rows.Add([pscustomobject]@{name='Scratch cleanup';status='FAIL';detail=$_.Exception.Message})}
}
$passed=@($rows|Where-Object status -eq 'PASS').Count;$failed=@($rows|Where-Object status -eq 'FAIL').Count
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([IO.Path]::GetTempPath()) ('Street-v'+$releaseVersion+'-native-audit.json')}
$report=[pscustomobject]@{schemaVersion=1;releaseVersion=$releaseVersion;nativeExecuted=$true;powerShell=[string]$PSVersionTable.PSVersion;passCount=$passed;warnCount=0;failCount=$failed;skipCount=0;liveModelOrPiTested=$false;results=@($rows|ForEach-Object{$_})}
# Report persistence cannot depend on setup succeeding or on an active data home.
$parent=Split-Path -Parent ([IO.Path]::GetFullPath($JsonReportPath));[void][IO.Directory]::CreateDirectory($parent)
[IO.File]::WriteAllText($JsonReportPath,(ConvertTo-Json -InputObject $report -Depth 12),(New-Object Text.UTF8Encoding($false)))
Write-Host ('SUMMARY: PASS='+$passed+' WARN=0 FAIL='+$failed+' SKIP=0')
Write-Host ('Report: '+$JsonReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter')}
if($failed -gt 0){exit 1};exit 0
