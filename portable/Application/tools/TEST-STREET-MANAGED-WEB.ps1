[CmdletBinding()]
param(
    [string]$JsonReportPath='',
    [string]$CertificationHome='',
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @(
    'ReleaseProfile','AtomicFiles','PathCompat','HostAdapter','DeterministicMath',
    'FinanceEngine','EvidenceLedger','ArtifactRecord','AcceptedWorkStore','NativeStreetResearch','LearningLoop'
)){
    . (Join-Path $PackRoot ('lib/'+$name+'.ps1'))
}

$release=Get-StreetAdvisoryReleaseProfile
if([string]::IsNullOrWhiteSpace($CertificationHome)){
    $CertificationHome=Join-Path ([IO.Path]::GetTempPath()) ('Street-managed-web-certification-'+[guid]::NewGuid().ToString('N'))
}
$CertificationHome=[IO.Path]::GetFullPath($CertificationHome)
if(Test-Path -LiteralPath $CertificationHome){Remove-Item -LiteralPath $CertificationHome -Recurse -Force -ErrorAction Stop}
New-Item -ItemType Directory -Path $CertificationHome -Force|Out-Null
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path $CertificationHome 'managed-web-certification.json'}

$rows=New-Object 'System.Collections.Generic.List[object]'
$evidenceFiles=New-Object 'System.Collections.Generic.List[string]'
$evidenceBundlePath=Join-Path $CertificationHome 'EVIDENCE-BUNDLE'
New-Item -ItemType Directory -Path $evidenceBundlePath -Force|Out-Null

function Add-ManagedWebResult {
    param(
        [string]$Name,
        [ValidateSet('PASS','WARN','FAIL','INFO')][string]$Status,
        [string]$Detail
    )
    $rows.Add([pscustomobject]@{name=$Name;status=$Status;detail=$Detail})
    Write-Host ('['+$Status+'] '+$Name+' :: '+$Detail)
}

function Test-ManagedWebPathInsideCertificationHome {
    param([AllowEmptyString()][string]$Path='')
    if([string]::IsNullOrWhiteSpace($Path)){return $false}
    try{$full=[IO.Path]::GetFullPath($Path)}catch{return $false}
    $root=$CertificationHome.TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar))+[IO.Path]::DirectorySeparatorChar
    return $full.StartsWith($root,[StringComparison]::OrdinalIgnoreCase)
}

function Assert-ManagedWebArtifact {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Description,
        [int]$MinimumBytes=1
    )
    if(-not(Test-ManagedWebPathInsideCertificationHome -Path $Path)){throw ($Description+' escapes the isolated certification home: '+$Path)}
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ($Description+' is missing: '+$Path)}
    $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if($item.Length -lt $MinimumBytes){throw ($Description+' is unexpectedly empty/truncated: '+$Path)}
    return $item
}

function Copy-ManagedWebEvidenceFile {
    param(
        [AllowEmptyString()][string]$Source='',
        [Parameter(Mandatory=$true)][string]$Name
    )
    if([string]::IsNullOrWhiteSpace($Source) -or -not(Test-Path -LiteralPath $Source -PathType Leaf)){return ''}
    if(-not(Test-ManagedWebPathInsideCertificationHome -Path $Source)){return ''}
    $safeName=($Name -replace '[^A-Za-z0-9_.-]','_')
    $destination=Join-Path $evidenceBundlePath $safeName
    Copy-Item -LiteralPath $Source -Destination $destination -Force -ErrorAction Stop
    $evidenceFiles.Add($destination)
    return $destination
}

function Read-ManagedWebJson {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Description)
    [void](Assert-ManagedWebArtifact -Path $Path -Description $Description -MinimumBytes 2)
    try{return ([IO.File]::ReadAllText($Path,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop)}
    catch{throw ($Description+' is invalid JSON: '+$Path+' | '+$_.Exception.Message)}
}

# Defaults exist before the live controller starts so a harness exception can
# still produce an authoritative structured child result for the parent exam.
$exitCode=125
$webCount=0
$managerCount=0
$sourceLimited=$false
$semanticRejected=$false
$transientInfrastructure=$false
$reviewRejected=$false
$acceptedArtifactValidated=$false
$sourceProvenanceValidated=$false
$judgeArtifactValidated=$false
$durabilityValidated=$false
$managerArtifactValidated=$false
$acceptedEntry=$null
$runLog=@()
$script:ManagedWebStructuredResultWritten=$false

function Write-ManagedWebStructuredResult {
    if($script:ManagedWebStructuredResultWritten){return}
    $pass=@($rows|Where-Object status -eq 'PASS').Count
    $warn=@($rows|Where-Object status -eq 'WARN').Count
    $fail=@($rows|Where-Object status -eq 'FAIL').Count
    $report=[pscustomobject]@{
        schemaVersion=2
        releaseVersion=[string]$release.Version
        scope='MANAGED_WEBONLY_CERTIFICATION'
        passCount=$pass
        warnCount=$warn
        failCount=$fail
        results=@($rows|ForEach-Object{$_})
        liveChecks='EXECUTED'
        certificationHome=$CertificationHome
        controllerExitCode=$exitCode
        webCycleCount=$webCount
        managerReviewCount=$managerCount
        sourceLimited=$sourceLimited
        semanticRejected=$semanticRejected
        transientInfrastructure=$transientInfrastructure
        reviewRejected=$reviewRejected
        acceptedArtifactValidated=$acceptedArtifactValidated
        sourceProvenanceValidated=$sourceProvenanceValidated
        judgeArtifactValidated=$judgeArtifactValidated
        durabilityValidated=$durabilityValidated
        managerArtifactValidated=$managerArtifactValidated
        acceptedWorkId=$(if($null -ne $acceptedEntry){[string]$acceptedEntry.workId}else{''})
        runLog=$(if(@($runLog).Count -gt 0){$runLog[0].FullName}else{''})
        evidenceBundlePath=$evidenceBundlePath
        evidenceFiles=$evidenceFiles.ToArray()
    }
    Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 14
    $script:ManagedWebStructuredResultWritten=$true
    try{[void](Copy-ManagedWebEvidenceFile -Source $JsonReportPath -Name 'managed-web-certification.json')}catch{}
}

try{
$controller=Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1'
$launchError=''
try{
    # Run the exact dashboard option-2 WebOnly controller in isolated state.
    $exitCode=[int](Invoke-StreetPowerShellFile -ScriptPath $controller -Arguments @(
        '-Mode','WebOnly','-Once','-Compact','-NoPause','-CertificationHome',$CertificationHome,'-CaineEvery','1'
    ))
}catch{
    $launchError=[string]$_.Exception.Message
}

$paths=Get-StreetLearningPaths -Root $CertificationHome -DocumentDropPath (Join-Path $CertificationHome 'document-dropbox')
$statePath=$paths.State
$state=$null
if(Test-Path -LiteralPath $statePath -PathType Leaf){
    try{$state=[IO.File]::ReadAllText($statePath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}catch{}
}

$runLog=@(Get-ChildItem -LiteralPath (Join-Path $CertificationHome 'learning/runs') -Filter 'Unattended-*.txt' -File -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending|Select-Object -First 1)
$runText=if($runLog.Count -gt 0){[IO.File]::ReadAllText($runLog[0].FullName,[Text.Encoding]::UTF8)}else{''}
if($runLog.Count -gt 0){[void](Copy-ManagedWebEvidenceFile -Source $runLog[0].FullName -Name 'controller-run.txt')}
if(Test-Path -LiteralPath $statePath -PathType Leaf){[void](Copy-ManagedWebEvidenceFile -Source $statePath -Name 'learning-state.json')}

# Preserve the latest raw web-research child artifact set whether it passed, was
# source-limited, or was semantically rejected. This makes one overnight upload
# sufficient for model/source/report diagnosis without touching production state.
$webResearchRoot=Join-Path $CertificationHome 'dashboard/web-research'
$latestWebRun=@(Get-ChildItem -LiteralPath $webResearchRoot -Directory -Filter 'Web-Research-*' -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending|Select-Object -First 1)
if($latestWebRun.Count -gt 0){
    foreach($pair in @(
        @('REPORT.txt','web-research-REPORT.txt'),
        @('FINAL-STREET-WEB-REPORT.md','FINAL-STREET-WEB-REPORT.md'),
        @('FINAL-STREET-WEB-REPORT.raw.md','FINAL-STREET-WEB-REPORT.raw.md'),
        @('FINAL-STREET-WEB-REPORT.record.json','FINAL-STREET-WEB-REPORT.record.json'),
        @('FINAL-STREET-WEB-REPORT.brief.md','FINAL-STREET-WEB-REPORT.brief.md'),
        @('REVIEW-EVIDENCE.md','REVIEW-EVIDENCE.md'),
        @('SOURCE-MANIFEST.json','SOURCE-MANIFEST.json'),
        @('SOURCE-URLS.txt','SOURCE-URLS.txt'),
        @('SOURCE-COVERAGE.json','SOURCE-COVERAGE.json')
    )){
        [void](Copy-ManagedWebEvidenceFile -Source (Join-Path $latestWebRun[0].FullName ([string]$pair[0])) -Name ([string]$pair[1]))
    }
}

if($exitCode -eq 0){
    Add-ManagedWebResult 'Exact WebOnly controller exit' PASS 'RUN-STREET-UNATTENDED.ps1 completed one isolated WebOnly cycle with exit 0.'
}else{
    Add-ManagedWebResult 'Exact WebOnly controller exit' FAIL ('Controller exited '+[string]$exitCode+'. '+$launchError)
}

$normalHome=Get-StreetAdvisoryHome
$pathTrimChars=[char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
if($CertificationHome.TrimEnd($pathTrimChars) -ine $normalHome.TrimEnd($pathTrimChars) -and $runText -match 'CERTIFICATION ISOLATION'){
    Add-ManagedWebResult 'Certification state isolation' PASS ('State/source history/logs were isolated under '+$CertificationHome)
}else{
    Add-ManagedWebResult 'Certification state isolation' FAIL 'Certification home was not proven isolated from normal Street state.'
}

$sourceLimited=($runText -match 'No report produced; topic rotation saved\.' -or $runText -match 'source-limited-no-fresh-evidence')
$semanticRejected=($runText -match 'Report preserved but rejected after one bounded substantive repair' -or $runText -match 'semantic-rejected-no-acceptance')
$transientInfrastructure=($runText -match 'Transient web provider/runtime failure preserved the pending question' -or $runText -match 'transient-infrastructure-retry' -or $runText -match 'transient-infrastructure-rotated')
$reviewRejected=($runText -match 'Report preserved but not accepted after independent review')
$webCount=if($null -ne $state){[int]$state.webCycleCount}else{0}
$managerCount=if($null -ne $state){[int]$state.managerReviewCount}else{0}

$acceptedArtifactValidated=$false
$sourceProvenanceValidated=$false
$judgeArtifactValidated=$false
$durabilityValidated=$false
$managerArtifactValidated=$false
$acceptedEntry=$null

if($sourceLimited -or $semanticRejected -or $transientInfrastructure){
    $inconclusiveReason=if($sourceLimited){'fresh evidence was source-limited before an independent Judge decision'}elseif($semanticRejected){'the Learner report was safely rejected by the production substance/provenance gate after its one bounded repair'}else{'a bounded web-provider/runtime failure prevented a complete independent-review path'}
    Add-ManagedWebResult 'Learner/Judge managed path' WARN ('The exact controller ran safely but '+$inconclusiveReason+'; this is inconclusive certification evidence, not a fabricated pass.')
}elseif($reviewRejected -and $webCount -eq 0){
    # Safe rejection is valuable behavior evidence, but it cannot certify the accepted
    # web-report persistence path the overnight exam promises to cover.
    Add-ManagedWebResult 'Learner/Judge managed path' WARN 'Learner evidence/report reached independent Judge and was safely rejected; routing is proven, but no accepted web report exists to certify persistence/durability.'
}elseif($webCount -gt 0){
    Add-ManagedWebResult 'Learner/Judge managed path' PASS 'Learner evidence/report reached independent Judge and one accepted web cycle committed.'
}else{
    Add-ManagedWebResult 'Learner/Judge managed path' FAIL 'Controller returned without evidence of an accepted or safely rejected independent Judge path.'
}

if($webCount -gt 0 -and $null -ne $state){
    try{
        $acceptedRows=@($state.webReports|Where-Object{$null -ne $_ -and -not[string]::IsNullOrWhiteSpace([string]$_.workId)})
        if($acceptedRows.Count -lt 1){throw 'webCycleCount is positive but state.webReports contains no accepted record.'}
        $acceptedEntry=$acceptedRows[$acceptedRows.Count-1]

        foreach($propertyName in @('streetPath','streetRecordPath','louisPath','louisRecordPath','evidencePath','sourceManifestPath','sourceUrlsPath','capsuleId','workId','commitId')){
            if($null -eq $acceptedEntry.PSObject.Properties[$propertyName] -or [string]::IsNullOrWhiteSpace([string]$acceptedEntry.$propertyName)){throw ('Accepted web record is missing '+$propertyName+'.')}
        }

        [void](Assert-ManagedWebArtifact -Path ([string]$acceptedEntry.streetPath) -Description 'Accepted Street report' -MinimumBytes 220)
        [void](Assert-ManagedWebArtifact -Path ([string]$acceptedEntry.streetRecordPath) -Description 'Accepted Street normalized record' -MinimumBytes 50)
        $streetRecord=Read-StreetArtifactCoreRecord -Path ([string]$acceptedEntry.streetRecordPath) -RequireRawFile
        if([string]$streetRecord.role -cne 'street' -or [string]$streetRecord.artifactType -cne 'managed-web-analysis' -or [string]$streetRecord.status -cne 'accepted'){
            throw 'Accepted Street normalized record does not identify an accepted managed-web-analysis.'
        }
        $streetText=Read-StreetUtf8Text -Path ([string]$acceptedEntry.streetPath)
        $evidenceText=Read-StreetUtf8Text -Path ([string]$acceptedEntry.evidencePath)
        $reportValidation=Test-NativeStreetResearchOutput -Text $streetText -EvidenceText $evidenceText -ControllerEvidenceSourceCount @($acceptedEntry.sourceUrls).Count -ResearchQuestion ([string]$acceptedEntry.question)
        if(-not [bool]$reportValidation.Success){throw ('Accepted Street report no longer passes the production substantive validator: '+(@($reportValidation.Errors)-join ' | '))}
        $acceptedArtifactValidated=$true
        Add-ManagedWebResult 'Accepted report artifact chain' PASS ('Street accepted report + normalized record revalidated; workId='+[string]$acceptedEntry.workId+'.')
        [void](Copy-ManagedWebEvidenceFile -Source ([string]$acceptedEntry.streetPath) -Name 'accepted-street-report.md')
        [void](Copy-ManagedWebEvidenceFile -Source ([string]$acceptedEntry.streetRecordPath) -Name 'accepted-street-report.record.json')
    }catch{
        Add-ManagedWebResult 'Accepted report artifact chain' FAIL $_.Exception.Message
    }

    try{
        [void](Assert-ManagedWebArtifact -Path ([string]$acceptedEntry.evidencePath) -Description 'Accepted review evidence' -MinimumBytes 120)
        [void](Assert-ManagedWebArtifact -Path ([string]$acceptedEntry.sourceManifestPath) -Description 'Accepted source manifest' -MinimumBytes 40)
        [void](Assert-ManagedWebArtifact -Path ([string]$acceptedEntry.sourceUrlsPath) -Description 'Accepted source URL list' -MinimumBytes 20)
        $auditUrls=@(Get-StreetWebSourceAuditUrls -ManifestPath ([string]$acceptedEntry.sourceManifestPath) -EvidencePath ([string]$acceptedEntry.evidencePath) -UrlListPath ([string]$acceptedEntry.sourceUrlsPath))
        $entryUrls=@($acceptedEntry.sourceUrls|ForEach-Object{[string]$_})
        if(($auditUrls -join "`n") -cne ($entryUrls -join "`n")){throw 'Accepted state sourceUrls disagree with the controller-verified manifest/evidence/URL-list chain.'}
        $outside=@([regex]::Matches((Read-StreetUtf8Text -Path ([string]$acceptedEntry.streetPath)),'https?://[^\s\)\]\>"'']+')|ForEach-Object{$_.Value.TrimEnd('.',',',';',':')}|Where-Object{$_ -notin $auditUrls}|Select-Object -Unique)
        if($outside.Count -gt 0){throw ('Accepted Street report prints URL(s) outside preserved evidence: '+($outside -join ', '))}
        $sourceProvenanceValidated=$true
        Add-ManagedWebResult 'Exact source provenance chain' PASS ('Manifest, evidence ledger, URL list, accepted state, and printed report URLs agree across '+[string]$auditUrls.Count+' exact source URL(s).')
        [void](Copy-ManagedWebEvidenceFile -Source ([string]$acceptedEntry.evidencePath) -Name 'accepted-review-evidence.md')
        [void](Copy-ManagedWebEvidenceFile -Source ([string]$acceptedEntry.sourceManifestPath) -Name 'accepted-source-manifest.json')
        [void](Copy-ManagedWebEvidenceFile -Source ([string]$acceptedEntry.sourceUrlsPath) -Name 'accepted-source-urls.txt')
    }catch{
        Add-ManagedWebResult 'Exact source provenance chain' FAIL $_.Exception.Message
    }

    try{
        [void](Assert-ManagedWebArtifact -Path ([string]$acceptedEntry.louisPath) -Description 'Judge review' -MinimumBytes 40)
        [void](Assert-ManagedWebArtifact -Path ([string]$acceptedEntry.louisRecordPath) -Description 'Judge normalized record' -MinimumBytes 40)
        $louisRecord=Read-StreetArtifactCoreRecord -Path ([string]$acceptedEntry.louisRecordPath) -RequireRawFile
        if([string]$louisRecord.role -cne 'louis' -or [string]$louisRecord.artifactType -cne 'managed-web-review'){
            throw 'Judge normalized record has the wrong role/artifact type.'
        }
        if([string]$louisRecord.decision -notin @('ACCEPT','ACCEPT_WITH_CAUTION')){
            throw ('Accepted work has a non-accepting Judge decision: '+[string]$louisRecord.decision)
        }
        if($null -ne $acceptedEntry.PSObject.Properties['reviewAssurance'] -and [string]$acceptedEntry.reviewAssurance -cne 'routine-evidence-spot-check'){
            throw ('Accepted work has unexpected Judge assurance mode: '+[string]$acceptedEntry.reviewAssurance)
        }
        $judgeArtifactValidated=$true
        Add-ManagedWebResult 'Judge artifact and decision' PASS ('Independent Louis/Judge artifact is preserved and accepting; decision='+[string]$louisRecord.decision+'.')
        [void](Copy-ManagedWebEvidenceFile -Source ([string]$acceptedEntry.louisPath) -Name 'louis-review.md')
        [void](Copy-ManagedWebEvidenceFile -Source ([string]$acceptedEntry.louisRecordPath) -Name 'louis-review.record.json')
    }catch{
        Add-ManagedWebResult 'Judge artifact and decision' FAIL $_.Exception.Message
    }

    try{
        $acceptedWorkPath=Get-StreetAcceptedWorkRecordPath -Paths $paths -WorkId ([string]$acceptedEntry.workId)
        [void](Assert-ManagedWebArtifact -Path $acceptedWorkPath -Description 'Immutable accepted-work record' -MinimumBytes 40)
        $acceptedWork=Read-ManagedWebJson -Path $acceptedWorkPath -Description 'Immutable accepted-work record'
        if([string]$acceptedWork.workId -cne [string]$acceptedEntry.workId -or [string]$acceptedWork.commitId -cne [string]$acceptedEntry.commitId -or [string]$acceptedWork.capsuleId -cne [string]$acceptedEntry.capsuleId){throw 'Immutable accepted-work record identity does not match state.'}
        $capsulePath=Join-Path $paths.KnowledgeRecords ([string]$acceptedEntry.capsuleId+'.json')
        $capsule=Read-ManagedWebJson -Path $capsulePath -Description 'Accepted knowledge capsule'
        if([string]$capsule.capsuleId -cne [string]$acceptedEntry.capsuleId){throw 'Accepted knowledge capsule identity mismatch.'}
        $catalogPath=Join-Path (Join-Path $paths.LearningRoot 'catalog/web') ([string]$acceptedEntry.workId+'.json')
        $catalog=Read-ManagedWebJson -Path $catalogPath -Description 'Accepted web catalog record'
        if([string]$catalog.workId -cne [string]$acceptedEntry.workId -or [string]$catalog.commitId -cne [string]$acceptedEntry.commitId -or [string]$catalog.capsuleId -cne [string]$acceptedEntry.capsuleId){throw 'Accepted web catalog identity mismatch.'}
        if([string]$acceptedEntry.commitId -notin @($state.recentCommittedIds|ForEach-Object{[string]$_})){throw 'Accepted commitId is absent from the bounded state commit window.'}
        [void](Assert-ManagedWebArtifact -Path $paths.WebKnowledge -Description 'Durable Web knowledge view' -MinimumBytes 20)
        $knowledgeText=Read-StreetUtf8Text -Path $paths.WebKnowledge
        if($knowledgeText -notmatch [regex]::Escape('Web work '+[string]$acceptedEntry.workId+' -')){throw 'Durable Web knowledge view does not contain the accepted work heading.'}
        $durabilityValidated=$true
        Add-ManagedWebResult 'Accepted knowledge durability' PASS ('State, immutable accepted-work record, capsule, catalog, and durable Web knowledge view agree for workId='+[string]$acceptedEntry.workId+'.')
        [void](Copy-ManagedWebEvidenceFile -Source $acceptedWorkPath -Name 'accepted-work.json')
        [void](Copy-ManagedWebEvidenceFile -Source $capsulePath -Name 'accepted-knowledge-capsule.json')
        [void](Copy-ManagedWebEvidenceFile -Source $catalogPath -Name 'accepted-web-catalog.json')
        [void](Copy-ManagedWebEvidenceFile -Source $paths.WebKnowledge -Name 'WEB-RESEARCH.md')
    }catch{
        Add-ManagedWebResult 'Accepted knowledge durability' FAIL $_.Exception.Message
    }
}else{
    Add-ManagedWebResult 'Accepted report artifact chain' WARN 'No accepted web cycle exists in this isolated run; accepted-report artifact persistence was not exercised.'
    Add-ManagedWebResult 'Exact source provenance chain' WARN 'No accepted web cycle exists in this isolated run; accepted exact-source persistence was not exercised.'
    Add-ManagedWebResult 'Judge artifact and decision' WARN 'No accepted web cycle exists in this isolated run; an accepting Judge artifact was not exercised.'
    Add-ManagedWebResult 'Accepted knowledge durability' WARN 'No accepted web cycle exists in this isolated run; accepted state/capsule/catalog durability was not exercised.'
}

if($webCount -gt 0){
    if($managerCount -ge 1){
        try{
            $managerRecordFiles=@(Get-ChildItem -LiteralPath $paths.Reviews -Filter 'CAINE-MANAGER-*.record.json' -File -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending|Select-Object -First 1)
            $managerTextFiles=@(Get-ChildItem -LiteralPath $paths.Reviews -Filter 'CAINE-MANAGER-*.md' -File -ErrorAction SilentlyContinue|Where-Object{$_.Name -notlike '*.raw.md' -and $_.Name -notlike '*.gate-completion.raw.md' -and $_.Name -notlike '*.precondition-drift.md'}|Sort-Object LastWriteTime -Descending|Select-Object -First 1)
            if($managerRecordFiles.Count -lt 1 -or $managerTextFiles.Count -lt 1){throw 'managerReviewCount increased but a Caine manager record/text pair was not preserved.'}
            $managerRecord=Read-StreetArtifactCoreRecord -Path $managerRecordFiles[0].FullName -RequireRawFile
            if([string]$managerRecord.role -cne 'caine' -or [string]$managerRecord.artifactType -cne 'periodic-manager-review'){throw 'Caine manager normalized record has the wrong role/artifact type.'}
            if([string]$managerRecord.finalGate -notin @('PASS','PASS WITH CAUTION')){throw ('Caine manager final gate is not accepting: '+[string]$managerRecord.finalGate)}
            $managerArtifactValidated=$true
            Add-ManagedWebResult 'Manager artifact when due' PASS ('CaineEvery=1 caused Manager review and preserved a valid Caine artifact; managerReviewCount='+[string]$managerCount+'; gate='+[string]$managerRecord.finalGate+'.')
            [void](Copy-ManagedWebEvidenceFile -Source $managerTextFiles[0].FullName -Name 'manager-review.md')
            [void](Copy-ManagedWebEvidenceFile -Source $managerRecordFiles[0].FullName -Name 'manager-review.record.json')
        }catch{
            Add-ManagedWebResult 'Manager artifact when due' FAIL $_.Exception.Message
        }
    }else{
        Add-ManagedWebResult 'Manager artifact when due' FAIL 'An accepted web cycle committed with CaineEvery=1 but Manager review was not recorded.'
    }
}else{
    Add-ManagedWebResult 'Manager artifact when due' WARN 'No accepted work made the periodic Manager review due; Caine persistence was not exercised in this isolated run.'
}

}catch{
    Add-ManagedWebResult 'Managed Web certification harness' FAIL ($_.Exception.GetType().FullName+': '+$_.Exception.Message)
}finally{
    try{Write-ManagedWebStructuredResult}catch{Write-Host ('[FAIL] Managed Web structured result write :: '+$_.Exception.Message) -ForegroundColor Red}
}

$pass=@($rows|Where-Object status -eq 'PASS').Count
$warn=@($rows|Where-Object status -eq 'WARN').Count
$fail=@($rows|Where-Object status -eq 'FAIL').Count
Write-Host ('SUMMARY: PASS='+$pass+' WARN='+$warn+' FAIL='+$fail)
Write-Host ('Report: '+$JsonReportPath)
Write-Host ('Latest: '+$evidenceBundlePath)
if(-not $NoPause){[void](Read-Host 'Press Enter')}
if($fail -gt 0){exit 1}
exit 0
