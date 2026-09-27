[CmdletBinding()]
param(
    [string]$StreetAgentId='',
    [string]$LouisAgentId='louis',
    [string]$ManagerAgentId='caine',
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$PackRoot=$PSScriptRoot
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\ArtifactRecord.ps1','lib\PathCompat.ps1','lib\ControllerLock.ps1','lib\DeterministicMath.ps1','lib\FinanceEngine.ps1','lib\EvidenceLedger.ps1','lib\NativeStreetResearch.ps1','lib\OpenClawAgentJson.ps1','lib\RuntimeTelemetry.ps1','lib\OpenClawMemory.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1','lib\AgentContextProfile.ps1','lib\KnowledgeLifecycle.ps1','lib\LearningLoop.ps1')){
    $path=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing textbook-preparation component: '+$relative)}
    . $path
}
$releaseProfile=Get-StreetAdvisoryReleaseProfile
if([string]::IsNullOrWhiteSpace($StreetAgentId)){$StreetAgentId=[string](Get-StreetAdvisoryLearnerProfile).AgentId}
$WorkflowLock=$null
$runtimeInit=$null
$managerWorkspace=Get-StreetOpenClawAgentWorkspace -AgentId $ManagerAgentId
if([string]::IsNullOrWhiteSpace([string]$managerWorkspace)){throw ('Could not resolve Caine workspace for agent '+$ManagerAgentId+'.')}
[void](Assert-StreetNoReparsePointAncestors -Path $managerWorkspace -Description 'Caine workspace')
$dropbox=Get-StreetAdvisoryLearnerDocumentDropPath -ManagerWorkspace $managerWorkspace -LearnerProfile (Get-StreetAdvisoryLearnerProfile)
$paths=Get-StreetLearningPaths -DocumentDropPath $dropbox
$state=$null
$python=Get-StreetLearningPython
$bookTool=Join-Path $PackRoot 'tools\book_pdf_tools.py'
$preparationRoot=Join-Path $paths.LearningRoot 'preparation'
[void](Assert-StreetNoReparsePointPath -Root $paths.LearningRoot -Path $preparationRoot -AllowMissingLeaf -Description 'textbook preparation root')
New-Item -ItemType Directory -Path $preparationRoot -Force|Out-Null
[void](Assert-StreetNoReparsePointPath -Root $paths.LearningRoot -Path $preparationRoot -Description 'textbook preparation root')
$runRoot=Join-Path $preparationRoot ('Prepare-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff'))
[void](Assert-StreetNoReparsePointPath -Root $preparationRoot -Path $runRoot -AllowMissingLeaf -Description 'textbook preparation run folder')
New-Item -ItemType Directory -Path $runRoot -Force|Out-Null
[void](Assert-StreetNoReparsePointPath -Root $preparationRoot -Path $runRoot -Description 'textbook preparation run folder')
$reportPath=Join-Path $runRoot 'REPORT.txt'
$operatorLogPath=Get-StreetOperatorLogPath
[void](Ensure-StreetOperatorLogSession -Workflow 'PDF preparation')
$lines=New-Object 'System.Collections.Generic.List[string]'

function Add-Line([string]$Status,[string]$Text){
    $line=(Get-Date).ToString('HH:mm:ss')+' ['+$Status+'] '+$Text
    $lines.Add($line)
    [void](Write-StreetOperatorLog -Component 'PDF' -Status $Status -Text $Text)
    if($Status -eq 'PASS'){Write-Host $line -ForegroundColor Green}elseif($Status -eq 'WARN'){Write-Host $line -ForegroundColor Yellow}elseif($Status -eq 'FAIL'){Write-Host $line -ForegroundColor Red}else{Write-Host $line}
}
function Save-Report{
    $text=('STREET ADVISORY v'+[string]$releaseProfile.Version+' - PDF PREPARATION'+[Environment]::NewLine+'Created: '+(Get-Date).ToString('o')+[Environment]::NewLine+'Dropbox: '+$paths.Incoming+[Environment]::NewLine+[Environment]::NewLine+($lines -join [Environment]::NewLine)+[Environment]::NewLine)
    Write-StreetLearningTextAtomic -Path $reportPath -Text $text
}

$lockRecord=$null
$failed=$false
try{
    $WorkflowLock=Enter-StreetWorkflowLock -Mode 'TextbookPreparation' -ControllerName 'Street Advisory textbook-preparation workflow'
    $runtimeInit=Initialize-StreetWorkflowRuntime
    Write-Host ('='*104)
    Write-Host ('STREET ADVISORY v'+[string]$releaseProfile.Version+' - PREPARE PDF LIBRARY')
    Write-Host ('='*104)
    Write-Host 'This does NOT ask Street to study yet. It preserves PDFs, derives bounded page plans, and pre-splits section PDFs.'
    Write-Host ('Dropbox : '+$paths.Incoming)
    Write-Host ('Learning: '+$paths.LearningRoot)
    Write-Host ''

    $sync=Sync-StreetAdvisoryAgentContextProfile -PackRoot $PackRoot -StreetAgentId $StreetAgentId -LouisAgentId $LouisAgentId -ManagerAgentId $ManagerAgentId
    if(-not $sync.Success){throw 'Learner/Louis/Caine managed work-context synchronization failed.'}
    Add-Line PASS 'Learner/Louis/Caine context verified.'
    if([int]$runtimeInit.UtilityOrphansRemoved -gt 0 -or [int]$runtimeInit.ModelOrphansRemoved -gt 0){Add-Line WARN ('Startup cleaned orphaned owned OpenClaw process trees: utility='+[string]$runtimeInit.UtilityOrphansRemoved+'; model='+[string]$runtimeInit.ModelOrphansRemoved+'.')}

    $lockRecord=Enter-StreetLearningLock -Paths $paths -Mode 'TextbookPreparation'
    $state=Read-StreetLearningState -Paths $paths -ReleaseVersion ([string]$releaseProfile.Version)
    Add-Line PASS ('Exclusive learning/preparation lock acquired at PID '+[string]$PID+'.')

    $pdfs=@(Get-ChildItem -LiteralPath $paths.Incoming -Filter '*.pdf' -File -ErrorAction SilentlyContinue|Sort-Object Name)
    $epubs=@(Get-ChildItem -LiteralPath $paths.Incoming -Filter '*.epub' -File -ErrorAction SilentlyContinue|Sort-Object Name)
    if($pdfs.Count -eq 0){Add-Line WARN 'No root-level PDFs are currently in the active learner PDF dropbox. Use dashboard B to open that folder and copy the books there.'}
    elseif($pdfs.Count -gt 0){
        $youngestAge=($pdfs|ForEach-Object{([datetime]::UtcNow-$_.LastWriteTimeUtc).TotalSeconds}|Measure-Object -Minimum).Minimum
        if($youngestAge -lt 10){$wait=[int][math]::Ceiling(10-$youngestAge)+1;Add-Line INFO ('Waiting '+[string]$wait+' second(s) for newly copied PDFs to finish writing...');Start-Sleep -Seconds $wait}
    }
    if($epubs.Count -gt 0){Add-Line WARN ([string]$epubs.Count+' EPUB file(s) were left untouched. The current page-provenance study pipeline is PDF-only; EPUBs are not silently converted or assigned fake page numbers.')}

    $beforeCount=@($state.documents).Count
    $added=Add-StreetIncomingDocuments -Paths $paths -State $state -PackRoot $PackRoot -ManagerAgentId $ManagerAgentId -TimeoutSeconds ([int]$releaseProfile.AgentTimeoutSeconds) -MaxSectionPages ([int]$releaseProfile.MaxStudySectionPages) -MaxSectionTextChars ([int]$releaseProfile.MaxStudySourceChars)
    Save-StreetLearningState -Paths $paths -State $state -ReleaseVersion ([string]$releaseProfile.Version)
    Add-Line PASS ('PDF registry updated; newly queued PDFs='+[string]$added+'; total registered='+[string]@($state.documents).Count+'.')

    $splitCreated=0;$splitExisting=0
    foreach($doc in @($state.documents|Sort-Object queuedAt)){
        try{
            $documentRoot=Assert-StreetLearningArtifactPath -Root ([string]$paths.Documents) -Path ([string]$doc.documentRoot) -Description 'prepared document root' -Directory
            $sourcePath=Assert-StreetLearningArtifactPath -Root $documentRoot -Path ([string]$doc.sourcePath) -Description 'preserved source PDF'
            $sectionsRoot=Assert-StreetLearningArtifactPath -Root $documentRoot -Path (Join-Path $documentRoot 'sections') -Description 'prepared section root' -Directory
        }catch{Add-Line WARN ('Preserved document state is not safe/readable; skipped pre-split: '+[string]$doc.sourceName+' | '+$_.Exception.Message);continue}
        $sectionCount=@($doc.sections).Count
        foreach($section in @($doc.sections|Sort-Object order)){
            $folder=Join-Path $sectionsRoot ('{0:D3}' -f [int]$section.order)
            if(-not(Test-Path -LiteralPath $folder)){[void](Assert-StreetNoReparsePointPath -Root $sectionsRoot -Path $folder -AllowMissingLeaf -Description 'prepared section folder');New-Item -ItemType Directory -Path $folder -Force|Out-Null}
            $folder=Assert-StreetLearningArtifactPath -Root $sectionsRoot -Path $folder -Description 'prepared section folder' -Directory
            $target=Join-Path $folder 'section.pdf'
            if(Test-Path -LiteralPath $target -PathType Leaf){
                [void](Assert-StreetLearningArtifactPath -Root $folder -Path $target -Description 'prepared section PDF')
                if(Test-StreetPdfFileLooksComplete -Path $target){$splitExisting++;continue}
                Add-Line WARN ('Incomplete/corrupt prepared section PDF will be regenerated: '+$target)
                Remove-Item -LiteralPath $target -Force -ErrorAction Stop
            }
            $split=Invoke-StreetLearningNative -Executable $python -Arguments @($bookTool,'split',$sourcePath,'--start-page',[string]$section.startPdfPage,'--end-page',[string]$section.endPdfPage,'--output',$target) -Quiet
            if(-not $split.Success -or -not(Test-StreetPdfFileLooksComplete -Path $target)){throw ('Could not pre-split '+[string]$doc.sourceName+' section '+[string]$section.order+' into a complete PDF: '+$split.Output)}
            $splitCreated++
        }
        Add-Line PASS ([string]$doc.sourceName+' | pages='+[string]$doc.pageCount+' | bounded sections='+[string]$sectionCount+' | plan='+[string]$doc.planningMethod)
    }
    Add-Line PASS ('Preparation complete. New section PDFs='+[string]$splitCreated+'; already prepared='+[string]$splitExisting+'. Originals and plans remain preserved.')
    Save-Report
    Write-Host ''
    Write-Host ('Detailed report: '+$reportPath) -ForegroundColor DarkGray
    Write-StreetOperatorPath -Label 'Primary log' -Path $operatorLogPath -Color 'Cyan'
}catch{
    $failed=$true
    Add-Line FAIL $_.Exception.Message
    try{Save-Report}catch{}
}finally{
    if($null -ne $lockRecord){Exit-StreetLearningLock -Paths $paths -LockRecord $lockRecord}
    if($null -ne $WorkflowLock){Exit-StreetWorkflowLock -WorkflowLock $WorkflowLock}
}
if($failed){
    if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
    exit 1
}
if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
exit 0
