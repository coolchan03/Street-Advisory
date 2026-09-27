[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $MyInvocation.MyCommand.Path
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','HostAdapter','RuntimeTelemetry','ReliabilityGuard','RestorePoint','HostProfile')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
function Invoke-ToolScript([string]$Relative,[string[]]$ToolArguments=@()){
    $path=Join-Path $PackRoot $Relative
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing tool: '+$Relative)}
    $code=Invoke-StreetPowerShellFile -ScriptPath $path -Arguments $ToolArguments -SuperviseControls
    if($code -ne 0){throw ($Relative+' exited with code '+[string]$code)}
}
while($true){
    Clear-Host
    Write-Host ('='*75) -ForegroundColor Magenta
    Write-Host '                 STREET ADVISORY - SYSTEM TOOLS' -ForegroundColor Magenta
    Write-Host ('='*75) -ForegroundColor Magenta
    Write-Host '[F]  Quick health / runtime check'
    Write-Host '[D]  Save diagnostic bundle'
    Write-Host '[RT] FAST focused regression (2-5 min; no model/chat/web)'
    Write-Host '[LF] LIVE focused test (expensive model/chat/web; requires confirmation)'
    Write-Host '[ST] Full system test'
    Write-Host '[OT] Overnight certification'
    Write-Host '[MQ] Model qualification     [MR] Model rollback'
    Write-Host '[RP] Restore points          [O] Ollama recovery'
    Write-Host '[J]  Safe junk cleanup       [HW] Host capability detail'
    Write-Host '[EV] Held-out assessment     [SD] Structured financial CSV'
    Write-Host '[ER] Executive brief         [FB] Outcome / client feedback'
    Write-Host '[Enter] Return'
    $choice=(Read-Host 'Choice').Trim().ToUpperInvariant();if(-not $choice){break}
    try{
        switch($choice){
            'F'{Invoke-ToolScript 'CHECK-STREET-RUNTIME.ps1' @('-NoPause')}
            'D'{Invoke-ToolScript 'COLLECT-STREET-DIAGNOSTICS.ps1'}
            'RT'{Invoke-ToolScript 'tools/TEST-STREET-FOCUSED.ps1' @('-Stage','FinalCandidateFast','-NoPause')}
            'LF'{$confirm=(Read-Host 'LIVE focused test runs model/chat/web checks and may take a long time. Type LIVE to continue').Trim().ToUpperInvariant();if($confirm -ne 'LIVE'){Write-Host 'Cancelled. Use RT for the normal fast focused regression.' -ForegroundColor Yellow;break};Invoke-ToolScript 'tools/TEST-STREET-FOCUSED.ps1' @('-Stage','V251OvernightRepair','-NoPause')}
            'ST'{Invoke-ToolScript 'RUN-STREET-SELF-TEST.ps1' @('-NoPause')}
            'OT'{& (Join-Path $PackRoot 'RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT.bat')}
            'MQ'{$candidate=(Read-Host 'Candidate Ollama model/tag').Trim();if(!$candidate){throw 'Candidate model is required.'};Invoke-ToolScript 'tools/QUALIFY-STREET-MODEL.ps1' @('-CandidateModel',$candidate)}
            'MR'{Invoke-ToolScript 'tools/ROLLBACK-STREET-MODEL.ps1' @('-PreviewOnly')}
            'RP'{$points=@(Get-StreetAdvisoryRestorePoints);if(!$points.Count){Write-Host 'No restore points exist.' -ForegroundColor Yellow}else{$points|Select-Object -First 10|Format-Table Id,CreatedAt,Reason,FileCount -AutoSize|Out-Host;$id=(Read-Host 'Restore point ID (blank cancels)').Trim();if($id){$r=Restore-StreetAdvisoryRestorePoint -Id $id;Write-Host ('Restored '+$r.RestoredId) -ForegroundColor Green}}}
            'O'{$r=Reset-StreetOllamaService -VerifyGpu50K;if($r.Success){Write-Host ('Ollama recovery PASS: '+$r.Detail) -ForegroundColor Green}else{Write-Host ('Ollama recovery REFUSED/FAIL: '+$r.Detail) -ForegroundColor Red}}
            'J'{Invoke-ToolScript 'CLEAN-STREET-OLD-JUNK.ps1' @('-NoPause')}
            'HW'{Get-StreetHostCapabilityProfile|Format-List|Out-Host}
            'EV'{Invoke-ToolScript 'tools/TEST-STREET-EXPERTISE.ps1' @('-Live','-NoPause')}
            'SD'{$csv=(Read-Host 'Sanitized CSV path').Trim();if(!$csv){throw 'CSV path is required.'};Invoke-ToolScript 'RUN-STREET-STRUCTURED-DATA.ps1' @('-InputPath',$csv,'-NoPause')}
            'ER'{$record=(Read-Host 'Normalized record path').Trim();if(!$record){throw 'Record path is required.'};Invoke-ToolScript 'RUN-STREET-ADVISORY-REPORT.ps1' @('-InputPath',$record,'-NoPause')}
            'FB'{$id=(Read-Host 'Report ID').Trim();$feedback=(Read-Host 'Feedback').Trim();Invoke-ToolScript 'RUN-STREET-FEEDBACK.ps1' @('-ReportId',$id,'-Feedback',$feedback,'-NoPause')}
            default{Write-Host 'Unknown choice.' -ForegroundColor Yellow}
        }
    }catch{Write-Host ('Operation failed: '+$_.Exception.Message) -ForegroundColor Red}
    Write-Host '';[void](Read-Host 'Press Enter to continue')
}
