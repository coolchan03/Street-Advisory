[CmdletBinding()]
param([switch]$Live,[switch]$NoPause,[string]$JsonReportPath='')
$ErrorActionPreference='Stop';$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','HostAdapter','ControllerLock','DeterministicMath','FinanceEngine','EvidenceLedger','NativeStreetResearch','OpenClawAgentJson','RuntimeTelemetry','OpenClawMemory','DirectOllama','RoleRunner','AgentContextProfile')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
$run=Join-Path (Join-Path (Get-StreetAdvisoryHome) 'dashboard/evaluations') ([guid]::NewGuid().ToString('N'))
[void](Assert-StreetNoReparsePointAncestors -Path $run -AllowMissingLeaf -Description 'held-out assessment results')
New-Item -ItemType Directory -Path $run -Force|Out-Null
$python=Get-StreetPythonCommand;$pythonPrefix=@($python.Prefix);$tool=Join-Path $PSScriptRoot 'synthetic_pricing_exam.py'
$examPath=Join-Path $run 'synthetic-cases.json';$answersPath=Join-Path $run 'answers.json'
if(-not $JsonReportPath){$JsonReportPath=Join-Path $run 'assessment.json'}
$workflow=$null;$exitCode=1
try{
    $LASTEXITCODE=$null;& ([string]$python.Path) @pythonPrefix $tool --output $examPath
    if($null -eq $LASTEXITCODE -or $LASTEXITCODE -ne 0 -or -not(Test-Path $examPath)){throw 'Assessment case generation failed.'}
    if(-not $Live){Write-Host ('Synthetic cases generated without model calls: '+$examPath);$exitCode=0}
    else{
        if($null -ne (Get-StreetWorkflowLockOwner)){throw 'Stop the learning loop before running a held-out model assessment.'}
        $workflow=Enter-StreetWorkflowLock -Mode evaluation -ControllerName 'Held-out synthetic pricing assessment'
        $exam=Read-StreetUtf8Text -Path $examPath|ConvertFrom-Json -ErrorAction Stop
        $answers=@{}
        foreach($case in @($exam.cases)){
            Write-Host ('ASSESSMENT: '+[string]$case.id+' (synthetic, never ingested into learning)') -ForegroundColor Cyan
            $turn=Invoke-StreetAdvisoryAgentTurn -AgentId ([string](Get-StreetAdvisoryLearnerProfile).AgentId) -Prompt ([string]$case.prompt) -SessionLabel ('evaluation-heldout-'+[string]$case.id)
            if(-not [bool]$turn.Success){throw ('Assessment model transport failed at '+[string]$case.id+'. Earlier answers remain in '+$run)}
            $answers[[string]$case.id]=[string]$turn.AssistantText
            Write-StreetJsonAtomic -Path $answersPath -Object $answers -Depth 8
        }
        $LASTEXITCODE=$null;& ([string]$python.Path) @pythonPrefix $tool --output $JsonReportPath --exam $examPath --answers $answersPath
        if($null -eq $LASTEXITCODE -or $LASTEXITCODE -ne 0 -or -not(Test-Path $JsonReportPath)){throw 'Assessment scoring failed.'}
        $result=Read-StreetUtf8Text -Path $JsonReportPath|ConvertFrom-Json -ErrorAction Stop
        Write-Host ('Numeric/evidence-use indicators: '+$result.passCount+'/'+@($exam.cases).Count+'; human review needed: '+$result.reviewNeededCount)
        Write-Host 'This is not a certification of pricing expertise. Inspect the saved reasoning and source handling.' -ForegroundColor Yellow
        Write-StreetOperatorPath -Label 'Assessment (not accepted knowledge)' -Path $JsonReportPath
        $exitCode=0
    }
}catch{Write-Host ('Assessment failed safely: '+$_.Exception.Message) -ForegroundColor Red}
finally{if($null -ne $workflow){Exit-StreetWorkflowLock -WorkflowLock $workflow}}
if(-not $NoPause){[void](Read-Host 'Press Enter')};exit $exitCode
