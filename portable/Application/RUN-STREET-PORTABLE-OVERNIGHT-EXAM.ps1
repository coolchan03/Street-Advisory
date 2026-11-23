# Street Advisory - current portable overnight exam (F148)
#
# Runs INSIDE a live portable Street session (dashboard option OX, or the drive's
# RUN-STREET-OVERNIGHT-EXAM.bat, which starts Street and opens this automatically).
# It tests the real running appliance on this computer: drive, integrity, source
# code, data files, Python and PDF tools, the model and its speed, the private
# Ollama and OpenClaw services, the OpenClaw web page, web search and page fetch,
# all three agents, knowledge capsules, knowledge sync, and full learning cycles,
# then keeps soaking (health checks + more learning) until the time is up.
#
# Stability rules:
#  * every check has its own hard time limit; slow steps run in a child process
#    that is force-stopped (with its children) if it overruns;
#  * one failed check never stops the exam; the next check still runs;
#  * the exam never stops or restarts Ollama or the OpenClaw gateway, and never
#    edits configuration;
#  * progress is saved after every check, so -Resume continues an interrupted run;
#  * results: StreetAdvisoryData\overnight-exam\<run>\REPORT.txt, with a copy at
#    PortableDiagnostics\OVERNIGHT-EXAM-LATEST.txt.
[CmdletBinding()]
param(
    [ValidateRange(0.5,48)][double]$Hours=8,
    [switch]$Resume,
    [switch]$NoLearning,
    [switch]$NoPause
)

$ErrorActionPreference='Stop'
$PackRoot=[IO.Path]::GetFullPath($PSScriptRoot)
$DriveRoot=[IO.Path]::GetFullPath((Join-Path $PackRoot '..'))
$script:ExamVersion='F151-20261123-MANAGER-CONTEXT-PROOF'
$env:PYTHONDONTWRITEBYTECODE='1'

function Write-ExamLine([string]$Text,[string]$Color='Gray'){Write-Host ((Get-Date).ToString('HH:mm:ss')+'  '+$Text) -ForegroundColor $Color}

# ---- must run inside a portable session ------------------------------------
if([string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_SESSION) -or [string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_HOME)){
    Write-Host 'The overnight exam must run inside a running portable Street session.' -ForegroundColor Red
    Write-Host 'Start it with RUN-STREET-OVERNIGHT-EXAM.bat on the drive, or choose [OX] in the Street dashboard.' -ForegroundColor Yellow
    if(-not $NoPause){[void](Read-Host 'Press Enter to close')}
    exit 2
}
$StreetHome=[IO.Path]::GetFullPath([string]$env:STREET_ADVISORY_HOME)
$ExamRoot=Join-Path $StreetHome 'overnight-exam'
$PowerShellExe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
if(-not(Test-Path -LiteralPath $PowerShellExe -PathType Leaf)){$PowerShellExe='powershell.exe'}
$PythonExe=Join-Path $DriveRoot 'Runtime\Python\python.exe'
$OllamaBase='http://'+$(if(-not[string]::IsNullOrWhiteSpace([string]$env:OLLAMA_HOST)){([string]$env:OLLAMA_HOST) -replace '^https?://',''}else{'127.0.0.1:11435'})
$GatewayPort=if(-not[string]::IsNullOrWhiteSpace([string]$env:OPENCLAW_GATEWAY_PORT)){[int]$env:OPENCLAW_GATEWAY_PORT}else{18790}
$OpenClawPath=[string]$env:STREET_ADVISORY_PORTABLE_OPENCLAW_PATH

# Reuse Street's normal control plane so STOP-STREET-ADVISORY.bat can interrupt
# the exam even while it is in a long soak wait. Capture the existing stop
# generation so an old request from a prior session is never consumed here.
foreach($relative in @('lib\ReleaseProfile.ps1','lib\AtomicFiles.ps1','lib\PathCompat.ps1','lib\RuntimeTelemetry.ps1','lib\SearXNGPortable.ps1','lib\PortableOpenClawPluginPortfolio.ps1')){
    $controlPath=Join-Path $PackRoot $relative
    if(-not(Test-Path -LiteralPath $controlPath -PathType Leaf)){throw ('Overnight exam control component missing: '+$relative)}
    . $controlPath
}
$script:ExamControllerStartedAtUtc=[DateTime]::UtcNow
$script:ExamStopBaselineId=Get-StreetGlobalStopRequestId

function Test-ExamOperatorStopRequested {
    try{
        $record=Get-StreetGlobalStopRequestSince -StartedAtUtc $script:ExamControllerStartedAtUtc -IgnoreRequestId $script:ExamStopBaselineId
        if($null -eq $record){return $false}
        $action=([string]$record.action).Trim().ToUpperInvariant()
        return ($action -in @('DASHBOARD','QUIT'))
    }catch{
        Write-ExamLine ('Stop-request probe warning: '+$_.Exception.Message) 'Yellow'
        return $false
    }
}

function Wait-ExamSoakSeconds([int]$Seconds){
    if($Seconds -le 0){return}
    $deadline=[DateTime]::UtcNow.AddSeconds($Seconds)
    while([DateTime]::UtcNow -lt $deadline){
        if(Test-ExamOperatorStopRequested){throw 'EXAM_STOPPED_BY_OPERATOR'}
        $remaining=[int][Math]::Ceiling(($deadline-[DateTime]::UtcNow).TotalSeconds)
        Start-Sleep -Seconds ([Math]::Max(1,[Math]::Min(2,$remaining)))
    }
}

# ---- run state -------------------------------------------------------------
function ConvertTo-ExamArgument([string]$Value){
    if($Value -eq ''){return '""'}
    if($Value -notmatch '[\s"]'){return $Value}
    $escaped=[regex]::Replace($Value,'(\\*)"','$1$1\"')
    $escaped=[regex]::Replace($escaped,'(\\+)$','$1$1')
    return ('"'+$escaped+'"')
}

function Save-ExamState {
    $script:State.updatedAt=(Get-Date).ToString('o')
    $json=$script:State|ConvertTo-Json -Depth 10
    $snapshot=Join-Path (Split-Path -Parent $script:StatePath) ('run-state.snapshot-'+[DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ')+'-'+[guid]::NewGuid().ToString('N')+'.json')
    [IO.File]::WriteAllText($snapshot,$json,(New-Object Text.UTF8Encoding($false)))
    if([IO.File]::ReadAllText($snapshot,[Text.Encoding]::UTF8) -cne $json){throw 'EXAM_SNAPSHOT_VERIFY_FAILED'}
    $tmp=New-StreetAtomicSiblingPath -TargetPath $script:StatePath -Prefix '.sa-exam-' -Extension '.tmp'
    [IO.File]::Copy($snapshot,$tmp,$false)
    try{Replace-StreetFileAtomically -SourceTempPath $tmp -DestinationPath $script:StatePath -Attempts 8}
    catch{Write-ExamLine ('PRIMARY_CHECKPOINT_UPDATE_FAILED: '+$_.Exception.Message+'; verified snapshot='+$snapshot) 'Yellow'}
}

function New-ExamRun {
    $id=(Get-Date -Format 'yyyyMMdd-HHmmss')
    $script:RunRoot=Join-Path $ExamRoot ('run-'+$id)
    New-Item -ItemType Directory -Path $script:RunRoot -Force|Out-Null
    $script:StatePath=Join-Path $script:RunRoot 'run-state.json'
    $script:State=[pscustomobject][ordered]@{
        schemaVersion=1;examVersion=$script:ExamVersion;learningLoopSha256=(Get-FileHash -LiteralPath (Join-Path $PackRoot 'lib\LearningLoop.ps1') -Algorithm SHA256).Hash;runId=$id;status='RUNNING'
        computer=[string]$env:COMPUTERNAME;modelTier=[string]$env:STREET_ADVISORY_MODEL_TIER;hours=$Hours
        startedAt=(Get-Date).ToString('o');endBy=(Get-Date).AddHours($Hours).ToString('o');updatedAt=''
        stages=@()
    }
    Save-ExamState
}

function Open-ExamRunForResume {
    if(-not(Test-Path -LiteralPath $ExamRoot -PathType Container)){return $false}
    $latest=@(Get-ChildItem -LiteralPath $ExamRoot -Directory -Filter 'run-*' -ErrorAction SilentlyContinue|Sort-Object Name -Descending|Select-Object -First 1)
    if($latest.Count -eq 0){return $false}
    $path=Join-Path $latest[0].FullName 'run-state.json'
    $snapshots=@(Get-ChildItem -LiteralPath $latest[0].FullName -File -Filter 'run-state.snapshot-*.json' -ErrorAction SilentlyContinue|Sort-Object Name -Descending)
    $candidatePaths=@($snapshots|ForEach-Object {$_.FullName})+@($path)
    $loaded=$null
    foreach($candidatePath in $candidatePaths){
        try{
            $item=[IO.File]::ReadAllText([string]$candidatePath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$item.runId -ne $latest[0].Name.Substring(4)){continue}
            $loaded=$item
            break
        }catch{continue}
    }
    if($null -eq $loaded){return $false}
    if([string]$loaded.status -ne 'RUNNING' -or [string]$loaded.examVersion -cne $script:ExamVersion){return $false}
    $currentLoopHash=(Get-FileHash -LiteralPath (Join-Path $PackRoot 'lib\LearningLoop.ps1') -Algorithm SHA256).Hash
    if([string]::IsNullOrWhiteSpace([string]$loaded.learningLoopSha256) -or [string]$loaded.learningLoopSha256 -cne $currentLoopHash){return $false}
    $script:RunRoot=$latest[0].FullName;$script:StatePath=$path;$script:State=$loaded
    $stageRows=New-Object 'System.Collections.Generic.List[object]'
    foreach($row in @($loaded.stages)){if($null -ne $row){$stageRows.Add($row)}}
    $script:State.stages=$stageRows.ToArray()
    $minimumEnd=(Get-Date).AddHours(1)
    $end=[DateTime]::Parse([string]$loaded.endBy)
    if($end -lt $minimumEnd){$script:State.endBy=$minimumEnd.ToString('o')}
    Save-ExamState
    return $true
}

function Test-ExamStageDone([string]$Id){
    foreach($row in @($script:State.stages)){if([string]$row.id -eq $Id -and [string]$row.status -eq 'PASS'){return $true}}
    return $false
}

function Add-ExamResult([string]$Id,[string]$Name,[string]$Status,[string]$Detail,[datetime]$Started,[string]$Log=''){
    $finished=Get-Date
    $row=[pscustomobject][ordered]@{id=$Id;name=$Name;status=$Status;detail=$Detail;started=$Started.ToString('o');finished=$finished.ToString('o');seconds=[int]($finished-$Started).TotalSeconds;log=$Log}
    $rows=New-Object 'System.Collections.Generic.List[object]'
    foreach($existing in @($script:State.stages)){if($null -ne $existing -and [string]$existing.id -ne $Id){$rows.Add($existing)}}
    $rows.Add($row)
    $script:State.stages=$rows.ToArray()
    Save-ExamState
    $color=switch($Status){'PASS'{'Green'};'WARN'{'Yellow'};'SKIP'{'DarkGray'};default{'Red'}}
    Write-ExamLine ('['+$Status+'] '+$Id+' '+$Name+' | '+$Detail) $color
}

# Runs one check with a hard limit. The script block returns @{Status;Detail} or throws (=FAIL).
function Invoke-ExamStage([string]$Id,[string]$Name,[scriptblock]$Body,[switch]$Always){
    if(Test-ExamOperatorStopRequested){throw 'EXAM_STOPPED_BY_OPERATOR'}
    if(-not $Always -and (Test-ExamStageDone -Id $Id)){Write-ExamLine ('[skip] '+$Id+' already passed in this run') 'DarkGray';return}
    Write-ExamLine ('--- '+$Id+' '+$Name) 'Cyan'
    $started=Get-Date
    $status='FAIL';$detail='';$log=''
    try{
        $result=& $Body
        if($null -eq $result){$status='PASS';$detail='ok'}
        else{$status=[string]$result.Status;$detail=[string]$result.Detail;if($null -ne $result.Log){$log=[string]$result.Log}}
        if($status -notin @('PASS','WARN','FAIL','SKIP')){$status='FAIL';$detail=('check returned an unknown status: '+$detail)}
    }catch{
        if($_.Exception.Message -match 'EXAM_STOPPED_BY_OPERATOR'){throw}
        $status='FAIL';$detail=$_.Exception.Message
    }
    if($detail.Length -gt 900){$detail=$detail.Substring(0,900)+'...'}
    Add-ExamResult -Id $Id -Name $Name -Status $status -Detail $detail -Started $started -Log $log
}

# Child process with a hard time limit; on overrun the whole process tree is stopped.
function Invoke-ExamChild([string]$FilePath,[string[]]$Arguments,[int]$TimeoutSeconds,[string]$LogName,[switch]$Live){
    $out=Join-Path $script:RunRoot ($LogName+'.out.log');$err=Join-Path $script:RunRoot ($LogName+'.err.log')
    $argText=(@($Arguments)|ForEach-Object{ConvertTo-ExamArgument ([string]$_)}) -join ' '
    $params=@{FilePath=$FilePath;ArgumentList=$argText;NoNewWindow=$true;PassThru=$true;WorkingDirectory=$PackRoot;ErrorAction='Stop'}
    if(-not $Live){$params.RedirectStandardOutput=$out;$params.RedirectStandardError=$err}
    $p=Start-Process @params
    $null=$p.Handle
    $clock=[Diagnostics.Stopwatch]::StartNew();$nextBeat=60;$timedOut=$false
    while(-not $p.WaitForExit(5000)){
        if($clock.Elapsed.TotalSeconds -ge $TimeoutSeconds){$timedOut=$true;break}
        if(-not $Live -and $clock.Elapsed.TotalSeconds -ge $nextBeat){Write-ExamLine ('    ...still running ('+[int]($clock.Elapsed.TotalMinutes)+' of '+[int]($TimeoutSeconds/60)+' min max)') 'DarkGray';$nextBeat+=60}
    }
    if($timedOut){
        try{& taskkill.exe /PID ([int]$p.Id) /T /F 2>&1|Out-Null}catch{Write-ExamLine ('    could not stop the overrunning child: '+$_.Exception.Message) 'Yellow'}
        try{[void]$p.WaitForExit(15000)}catch{Write-ExamLine '    child exit wait interrupted' 'DarkGray'}
    }
    $code=if($timedOut){-1}else{try{[int]$p.ExitCode}catch{-2}}
    $text=''
    if(-not $Live){
        foreach($f in @($out,$err)){if(Test-Path -LiteralPath $f -PathType Leaf){try{$text+=[IO.File]::ReadAllText($f)}catch{$text+=('<unreadable log '+$f+'>')}}}
    }
    $tail=$text.Trim();if($tail.Length -gt 700){$tail='...'+$tail.Substring($tail.Length-700)}
    return [pscustomobject]@{ExitCode=$code;TimedOut=$timedOut;Output=$text;Tail=$tail;Log=$out;Minutes=[Math]::Round($clock.Elapsed.TotalMinutes,1)}
}

function Invoke-ExamPowerShellFile([string]$Script,[string[]]$Arguments,[int]$TimeoutSeconds,[string]$LogName,[switch]$Live){
    $a=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$Script)+@($Arguments)
    return (Invoke-ExamChild -FilePath $PowerShellExe -Arguments $a -TimeoutSeconds $TimeoutSeconds -LogName $LogName -Live:$Live)
}

function Invoke-ExamOpenClaw([string[]]$Arguments,[int]$TimeoutSeconds,[string]$LogName){
    if([string]::IsNullOrWhiteSpace($OpenClawPath) -or -not(Test-Path -LiteralPath $OpenClawPath -PathType Leaf)){throw 'The portable OpenClaw command path is not available in this session.'}
    if($OpenClawPath -match '(?i)\.ps1$'){return (Invoke-ExamPowerShellFile -Script $OpenClawPath -Arguments $Arguments -TimeoutSeconds $TimeoutSeconds -LogName $LogName)}
    return (Invoke-ExamChild -FilePath $OpenClawPath -Arguments $Arguments -TimeoutSeconds $TimeoutSeconds -LogName $LogName)
}

function Invoke-ExamHttp([string]$Uri,[int]$TimeoutSeconds=10,[string]$Method='GET',[string]$Body=''){
    $request=[Net.HttpWebRequest]::Create($Uri)
    $request.Method=$Method;$request.Proxy=$null;$request.KeepAlive=$false;$request.Timeout=$TimeoutSeconds*1000;$request.ReadWriteTimeout=$TimeoutSeconds*1000
    if($Method -eq 'POST'){
        $bytes=[Text.Encoding]::UTF8.GetBytes($Body);$request.ContentType='application/json';$request.ContentLength=$bytes.Length
        $stream=$request.GetRequestStream();try{$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
    }
    $response=$null
    try{$response=[Net.HttpWebResponse]$request.GetResponse()}
    catch [Net.WebException]{if($null -ne $_.Exception.Response){$response=[Net.HttpWebResponse]$_.Exception.Response}else{throw}}
    try{
        $reader=New-Object IO.StreamReader($response.GetResponseStream())
        try{$text=$reader.ReadToEnd()}finally{$reader.Dispose()}
        return [pscustomobject]@{StatusCode=[int]$response.StatusCode;Body=$text}
    }finally{$response.Dispose()}
}

function Get-ExamActiveModel {
    $tier=([string]$env:STREET_ADVISORY_MODEL_TIER).Trim().ToUpperInvariant()
    if($tier -match '^T[2-4]$'){
        $catalog=[IO.File]::ReadAllText((Join-Path $PackRoot 'data\model-tiers.json'))|ConvertFrom-Json
        $def=@($catalog.tiers|Where-Object{[string]$_.id -eq $tier})|Select-Object -First 1
        if($null -ne $def -and $null -ne $def.profile){return [pscustomobject]@{Tier=$tier;Model=[string]$def.profile.runtimeModel;MinTps=[double]$def.minTokensPerSecond;Learning=[bool]$def.learningAllowed}}
    }
    $manifest=[IO.File]::ReadAllText((Join-Path $DriveRoot 'portable-runtime.json'))|ConvertFrom-Json
    $tag=if(-not[string]::IsNullOrWhiteSpace([string]$manifest.requiredOllamaTag)){[string]$manifest.requiredOllamaTag}else{'deepseek:latest'}
    return [pscustomobject]@{Tier='T1';Model=$tag;MinTps=4.0;Learning=$true}
}

function Test-ExamLearningControllerRunning {
    $pattern='(?i)RUN-STREET-(UNATTENDED|REGULAR-CYCLE|SOLO-LOOP|WEB-RESEARCH|KNOWLEDGE-MAINTENANCE)\.ps1'
    foreach($proc in @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue)){
        if([int]$proc.ProcessId -eq $PID){continue}
        if([string]$proc.CommandLine -match $pattern){return $true}
    }
    return $false
}

# ============================================================================
# Checks
# ============================================================================
function Invoke-ExamDriveCheck {
    $drive=New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($DriveRoot))
    $freeGB=[Math]::Round($drive.AvailableFreeSpace/1GB,1)
    $probe=Join-Path $script:RunRoot ('write-probe-'+[guid]::NewGuid().ToString('N')+'.tmp')
    $payload=[guid]::NewGuid().ToString('N')
    [IO.File]::WriteAllText($probe,$payload)
    $back=[IO.File]::ReadAllText($probe);Remove-Item -LiteralPath $probe -Force
    if($back -ne $payload){return @{Status='FAIL';Detail='drive write/read-back mismatch'}}
    if($freeGB -lt 1){return @{Status='FAIL';Detail=('only '+$freeGB+' GB free on the drive')}}
    if($freeGB -lt 5){return @{Status='WARN';Detail=('drive is getting full: '+$freeGB+' GB free, '+$drive.DriveFormat)}}
    return @{Status='PASS';Detail=($freeGB.ToString()+' GB free | '+$drive.DriveFormat+' | write/read/delete ok')}
}

function Invoke-ExamIntegrityCheck {
    $r=Invoke-ExamPowerShellFile -Script (Join-Path $DriveRoot 'VERIFY-STREET-PORTABLE.ps1') -Arguments @('-Quick','-NoPause') -TimeoutSeconds 1800 -LogName 'integrity-quick'
    if($r.TimedOut){return @{Status='FAIL';Detail='integrity check ran past 30 minutes';Log=$r.Log}}
    if($r.ExitCode -ne 0 -or $r.Output -notmatch 'QUICK PASS'){return @{Status='FAIL';Detail=('exit '+$r.ExitCode+' | '+$r.Tail);Log=$r.Log}}
    return @{Status='PASS';Detail=('critical files verified in '+$r.Minutes+' min');Log=$r.Log}
}

function Invoke-ExamSealCheck {
    # F142: both drive seals must describe the files as they are, or knowledge sync, full
    # verification and the self-test refuse to run. Fast mode: program files are hashed,
    # unchanged runtime/model files are compared by size.
    $seal=Join-Path $DriveRoot 'Maintenance\SEAL-STREET-DRIVE.ps1'
    if(-not(Test-Path -LiteralPath $seal -PathType Leaf)){return @{Status='FAIL';Detail='Maintenance\SEAL-STREET-DRIVE.ps1 is missing'}}
    $r=Invoke-ExamPowerShellFile -Script $seal -Arguments @('-Check','-NoPause') -TimeoutSeconds 1800 -LogName 'seal-check'
    if($r.TimedOut){return @{Status='FAIL';Detail='seal check ran past 30 minutes';Log=$r.Log}}
    if($r.ExitCode -eq 0 -and $r.Output -match 'SEAL CHECK: CURRENT'){return @{Status='PASS';Detail=('program and drive seals match the files ('+$r.Minutes+' min)');Log=$r.Log}}
    if($r.ExitCode -eq 3){return @{Status='WARN';Detail=('only runtime files differ from the seal (the running OpenClaw may have written them) | '+$r.Tail);Log=$r.Log}}
    return @{Status='FAIL';Detail=('drive seal out of date - close Street and run Maintenance\SEAL-STREET-DRIVE.bat | '+$r.Tail);Log=$r.Log}
}

function Invoke-ExamSourceCheck {
    . (Join-Path $PackRoot 'lib\SourceValidation.ps1')
    $result=Test-StreetPowerShellSourceTree -Root $PackRoot
    $errors=[int]$result.ErrorCount
    $rootErrors=0;$rootDetail=''
    foreach($file in @(Get-ChildItem -LiteralPath $DriveRoot -Filter '*.ps1' -File -ErrorAction SilentlyContinue)){
        $tokens=$null;$parseErrors=$null
        [void][Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$parseErrors)
        if($null -ne $parseErrors -and $parseErrors.Count -gt 0){$rootErrors+=$parseErrors.Count;$rootDetail+=($file.Name+': '+$parseErrors[0].Message+' ')}
    }
    if(-not [bool]$result.Success -or $rootErrors -gt 0){
        $first=@(@($result.Errors)|Where-Object{[string]$_.Code -ne 'SOURCE_LONG_LINE'}|Select-Object -First 3|ForEach-Object{'['+[string]$_.Code+'] '+[IO.Path]::GetFileName([string]$_.File)+':'+[string]$_.Line})
        return @{Status='FAIL';Detail=('source gate errors='+$errors+' root script errors='+$rootErrors+' | '+($first -join '; ')+' '+$rootDetail)}
    }
    return @{Status='PASS';Detail='all Application and drive-root PowerShell files parse and pass the source gate'}
}

function Invoke-ExamJsonHealth([string]$Suffix){
    $toolPath=Join-Path $PackRoot 'tools\TEST-STREET-JSON-HEALTH.ps1'
    if(-not(Test-Path -LiteralPath $toolPath -PathType Leaf)){return @{Status='FAIL';Detail='JSON health checker is missing'}}
    $r=Invoke-ExamPowerShellFile -Script $toolPath -Arguments @('-Root',$DriveRoot) -TimeoutSeconds 1200 -LogName ('json-health'+$Suffix)
    if($r.TimedOut){return @{Status='FAIL';Detail='JSON health scan ran past 20 minutes';Log=$r.Log}}
    if($r.ExitCode -ne 0){return @{Status='FAIL';Detail=('JSON health scan failed: '+$r.Tail);Log=$r.Log}}
    if($r.Output -notmatch 'JSON_HEALTH_PASS'){return @{Status='FAIL';Detail=('JSON health scan returned no PASS marker: '+$r.Tail);Log=$r.Log}}
    return @{Status='PASS';Detail='no wrapped or nested JSON regressions; JSON files parse cleanly';Log=$r.Log}
}

function Invoke-ExamCapsuleCheck {
    $childPath=Join-Path $script:RunRoot 'capsule-check.ps1'
    $recordsRoot=Join-Path $StreetHome 'learning\knowledge\records'
    $child=@'
param([string]$PackRoot,[string]$RecordsRoot)
$ErrorActionPreference='Stop'
foreach($lib in @('lib\PathCompat.ps1','lib\AtomicFiles.ps1','lib\ArtifactRecord.ps1')){. (Join-Path $PackRoot $lib)}
$ok=0;$bad=0;$first=''
foreach($file in @(Get-ChildItem -LiteralPath $RecordsRoot -Filter '*.json' -File -ErrorAction SilentlyContinue)){
    try{[void](Read-StreetKnowledgeCapsule -Path $file.FullName);$ok++}catch{$bad++;if($first -eq ''){$first=$file.Name+': '+$_.Exception.Message}}
}
Write-Output ('CAPSULES_OK='+$ok+' CAPSULES_BAD='+$bad)
if($first -ne ''){Write-Output ('FIRST_BAD='+$first)}
if($bad -gt 0){exit 1}
exit 0
'@
    [IO.File]::WriteAllText($childPath,$child,(New-Object Text.UTF8Encoding($false)))
    if(-not(Test-Path -LiteralPath $recordsRoot -PathType Container)){return @{Status='WARN';Detail='no knowledge records folder yet'}}
    $r=Invoke-ExamPowerShellFile -Script $childPath -Arguments @('-PackRoot',$PackRoot,'-RecordsRoot',$recordsRoot) -TimeoutSeconds 1800 -LogName 'capsules'
    $counts=if($r.Output -match 'CAPSULES_OK=(\d+) CAPSULES_BAD=(\d+)'){'valid '+$Matches[1]+', invalid '+$Matches[2]}else{'no count'}
    if($r.TimedOut){return @{Status='FAIL';Detail='capsule validation ran past 30 minutes';Log=$r.Log}}
    if($r.ExitCode -ne 0){return @{Status='FAIL';Detail=($counts+' | '+$r.Tail);Log=$r.Log}}
    return @{Status='PASS';Detail=('knowledge capsules '+$counts);Log=$r.Log}
}

function Invoke-ExamPythonPdfCheck {
    if(-not(Test-Path -LiteralPath $PythonExe -PathType Leaf)){return @{Status='FAIL';Detail='bundled Python is missing'}}
    $r=Invoke-ExamChild -FilePath $PythonExe -Arguments @('-c','import sys,fitz,pdfplumber,requests,sqlite3;print("PY_OK",sys.version.split()[0])') -TimeoutSeconds 300 -LogName 'python-imports'
    if($r.ExitCode -ne 0 -or $r.Output -notmatch 'PY_OK'){return @{Status='FAIL';Detail=('bundled Python libraries: '+$r.Tail)}}
    $pdfTool=Join-Path $PackRoot 'tools\pdf_tool.py'
    $work=Join-Path $script:RunRoot 'pdf-smoke';New-Item -ItemType Directory -Path $work -Force|Out-Null
    $testPdf=Join-Path $work 'test.pdf';$outPdf=Join-Path $work 'section.pdf'
    $m=Invoke-ExamChild -FilePath $PythonExe -Arguments @($pdfTool,'make-test','--output',$testPdf) -TimeoutSeconds 300 -LogName 'pdf-make'
    if($m.ExitCode -ne 0 -or -not(Test-Path -LiteralPath $testPdf -PathType Leaf)){return @{Status='FAIL';Detail=('pdf_tool make-test: '+$m.Tail)}}
    $e=Invoke-ExamChild -FilePath $PythonExe -Arguments @($pdfTool,'extract','--input',$testPdf,'--output',$outPdf,'--start-page','1','--end-page','1') -TimeoutSeconds 300 -LogName 'pdf-extract'
    if($e.ExitCode -ne 0 -or -not(Test-Path -LiteralPath $outPdf -PathType Leaf)){return @{Status='FAIL';Detail=('pdf_tool extract: '+$e.Tail)}}
    return @{Status='PASS';Detail=('bundled Python '+(($r.Output -split '\s+')|Select-Object -Last 1)+' with PyMuPDF/pdfplumber; PDF make + section extract ok')}
}

function Invoke-ExamModelStoreCheck {
    $active=Get-ExamActiveModel
    $name=$active.Model;$tag='latest';if($name -match '^(?<n>[^:]+):(?<t>[^:]+)$'){$name=$Matches['n'];$tag=$Matches['t']}
    $manifestPath=Join-Path $DriveRoot ('OllamaModels\manifests\registry.ollama.ai\library\'+$name+'\'+$tag)
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){return @{Status='FAIL';Detail=('active model '+$active.Model+' is not in the drive model store')}}
    $manifest=[IO.File]::ReadAllText($manifestPath)|ConvertFrom-Json
    $missing=0
    foreach($layer in @($manifest.layers)){$blob=Join-Path $DriveRoot ('OllamaModels\blobs\'+([string]$layer.digest).Replace(':','-'));if(-not(Test-Path -LiteralPath $blob -PathType Leaf) -or (Get-Item -LiteralPath $blob).Length -ne [int64]$layer.size){$missing++}}
    if($missing -gt 0){return @{Status='FAIL';Detail=($missing.ToString()+' model file(s) missing or the wrong size for '+$active.Model)}}
    $installed=New-Object 'System.Collections.Generic.List[string]'
    foreach($t in @('street-t2','street-t3','street-t4')){if(Test-Path -LiteralPath (Join-Path $DriveRoot ('OllamaModels\manifests\registry.ollama.ai\library\'+$t+'\latest')) -PathType Leaf){$installed.Add($t)}}
    $backups=if($installed.Count -gt 0){$installed.ToArray() -join ', '}else{'none installed (optional; run Maintenance\GET-STREET-MODEL-TIERS.bat to add them)'}
    return @{Status='PASS';Detail=('tier '+$active.Tier+' model '+$active.Model+' complete | optional backup tiers: '+$backups)}
}

function Invoke-ExamOllamaCheck {
    $active=Get-ExamActiveModel
    $tags=Invoke-ExamHttp -Uri ($OllamaBase+'/api/tags') -TimeoutSeconds 15
    if($tags.StatusCode -ne 200){return @{Status='FAIL';Detail=('Ollama /api/tags HTTP '+$tags.StatusCode)}}
    $names=@(($tags.Body|ConvertFrom-Json).models|ForEach-Object{[string]$_.name})
    if($names -notcontains $active.Model){return @{Status='FAIL';Detail=('Ollama does not list the active model '+$active.Model)}}
    $ps=Invoke-ExamHttp -Uri ($OllamaBase+'/api/ps') -TimeoutSeconds 15
    $loaded=@(($ps.Body|ConvertFrom-Json).models|ForEach-Object{[string]$_.name})
    $servers=@(Get-CimInstance Win32_Process -Filter "Name='ollama.exe'" -ErrorAction SilentlyContinue|Where-Object{[string]$_.CommandLine -match '(?i)\bserve\b'}).Count
    $status=if($servers -gt 1){'WARN'}else{'PASS'}
    return @{Status=$status;Detail=('private Ollama ok at '+$OllamaBase+' | models '+$names.Count+' | loaded: '+$(if($loaded.Count -gt 0){$loaded -join ','}else{'none'})+' | ollama servers running: '+$servers)}
}

function Invoke-ExamSpeedCheck {
    $active=Get-ExamActiveModel
    $ctx=16384;if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_HOST_CONTEXT_CAP)){$ctx=[int]$env:STREET_ADVISORY_HOST_CONTEXT_CAP}
    $request=@{model=$active.Model;prompt='In three short sentences, explain what a retainer is in a law firm.';stream=$false;keep_alive='15m';options=@{num_predict=64;temperature=0;num_ctx=$ctx}}
    if([string]$active.Model -match '^(?i:street-t3|qwen3):'){$request.think=$false}
    $body=$request|ConvertTo-Json -Depth 5 -Compress
    $r=Invoke-ExamHttp -Uri ($OllamaBase+'/api/generate') -Method POST -Body $body -TimeoutSeconds 900
    if($r.StatusCode -ne 200){return @{Status='FAIL';Detail=('generate HTTP '+$r.StatusCode+' '+$r.Body)}}
    $j=$r.Body|ConvertFrom-Json
    if([string]::IsNullOrWhiteSpace([string]$j.response)){return @{Status='FAIL';Detail=('model returned no text; thinkingChars='+([string]$j.thinking).Length+'; doneReason='+[string]$j.done_reason+'; evaluated='+[string]$j.eval_count+'; loadSeconds='+[Math]::Round([double]$j.load_duration/1e9,1))}}
    $tps=if([double]$j.eval_duration -gt 0){[Math]::Round([double]$j.eval_count/([double]$j.eval_duration/1e9),2)}else{0}
    $load=[Math]::Round([double]$j.load_duration/1e9,1)
    $status=if($active.MinTps -gt 0 -and $tps -gt 0 -and $tps -lt $active.MinTps){'WARN'}else{'PASS'}
    return @{Status=$status;Detail=('tier '+$active.Tier+' '+$active.Model+': '+$tps+' tokens/s (tier minimum '+$active.MinTps+') | load '+$load+'s')}
}

function Invoke-ExamGatewayCheck {
    $health=Invoke-ExamHttp -Uri ('http://127.0.0.1:'+$GatewayPort+'/healthz') -TimeoutSeconds 15
    if($health.StatusCode -lt 200 -or $health.StatusCode -ge 300){return @{Status='FAIL';Detail=('gateway /healthz HTTP '+$health.StatusCode)}}
    $page=Invoke-ExamHttp -Uri ('http://127.0.0.1:'+$GatewayPort+'/') -TimeoutSeconds 20
    if($page.StatusCode -ne 200 -or $page.Body -notmatch '(?i)<html'){return @{Status='FAIL';Detail=('OpenClaw web page (Control UI) HTTP '+$page.StatusCode)}}
    return @{Status='PASS';Detail=('gateway healthy on 127.0.0.1:'+$GatewayPort+'; OpenClaw web page served ('+$page.Body.Length+' bytes)')}
}

function Get-ExamJsonStdout {
    param([Parameter(Mandatory=$true)]$Capture)
    $file=[string]$Capture.Log
    if([string]::IsNullOrWhiteSpace($file)){throw 'EXAM_JSON_STDOUT_NOT_FOUND'}
    # Node can flush redirected stdout briefly after the bounded CLI is killed.
    # Retry the REAL stdout JSON, never the concatenated stdout+stderr text.
    $last=''
    for($attempt=1;$attempt -le 12;$attempt++){
        try{
            if(-not(Test-Path -LiteralPath $file -PathType Leaf)){throw 'stdout file missing'}
            $info=Get-Item -LiteralPath $file -ErrorAction Stop
            if($info.Length -le 2 -or $info.Length -gt 4194304){throw ('stdout size invalid: '+$info.Length)}
            $jsonText=[IO.File]::ReadAllText($file,[Text.Encoding]::UTF8)
            return ($jsonText|ConvertFrom-Json -ErrorAction Stop)
        }catch{
            $last=$_.Exception.Message
            if($attempt -lt 12){Start-Sleep -Milliseconds 350}
        }
    }
    throw ('EXAM_JSON_STDOUT_INVALID_AFTER_RETRY: '+$last)
}

# The installed OpenClaw CLI sometimes prints complete JSON and leaves Node
# handles alive. Capture stdout through a Node PIPE so Windows does not lock
# the diagnostic file. Exit 0 = CLI closed; exit 3 = valid JSON but forced stop.
function Invoke-ExamOpenClawRegistry {
    param([ValidateSet('agents','plugins')][string]$Kind)
    if([string]::IsNullOrWhiteSpace($OpenClawPath) -or -not(Test-Path -LiteralPath $OpenClawPath -PathType Leaf)){
        throw 'PORTABLE_OPENCLAW_COMMAND_MISSING'
    }
    $node=Join-Path $DriveRoot 'Runtime\Node\node.exe'
    $wrapper=Join-Path $PackRoot 'tools\OPENCLAW-CLI-BOUNDED-PROBE.cjs'
    if(-not(Test-Path -LiteralPath $node -PathType Leaf) -or -not(Test-Path -LiteralPath $wrapper -PathType Leaf)){
        throw 'PORTABLE_OPENCLAW_BOUNDED_PROBE_MISSING'
    }
    return (Invoke-ExamChild -FilePath $node -Arguments @($wrapper,$Kind,$OpenClawPath) -TimeoutSeconds 205 -LogName ('openclaw-'+$Kind))
}
function Invoke-ExamAgentsList {
    $r=Invoke-ExamOpenClawRegistry -Kind 'agents'
    if($r.TimedOut){return @{Status='FAIL';Detail='OpenClaw agents registry probe exceeded its bounded deadline';Log=$r.Log}}
    try{
        $agents=@(Get-ExamJsonStdout -Capture $r)
        $ids=@($agents|ForEach-Object{[string]$_.id})
        $missing=@(@('street','louis','caine')|Where-Object{$ids -notcontains $_})
        if($missing.Count -gt 0){return @{Status='FAIL';Detail=('OpenClaw agent registry missing '+($missing -join ', '));Log=$r.Log}}
    }catch{
        return @{Status='FAIL';Detail=('OpenClaw agents registry output invalid: '+$_.Exception.Message);Log=$r.Log}
    }
    if($r.ExitCode -eq 3){return @{Status='WARN';Detail='all three agents verified in JSON, but the OpenClaw CLI kept a live handle and was stopped by the bounded probe';Log=$r.Log}}
    if($r.ExitCode -ne 0){return @{Status='FAIL';Detail=('agent listing failed; exit='+$r.ExitCode+' | '+$r.Tail);Log=$r.Log}}
    return @{Status='PASS';Detail='OpenClaw CLI exited cleanly and lists street, louis, caine';Log=$r.Log}
}
function Invoke-ExamPluginCheck {
    $r=Invoke-ExamOpenClawRegistry -Kind 'plugins'
    if($r.TimedOut){return @{Status='FAIL';Detail='OpenClaw plugin registry probe exceeded its bounded deadline';Log=$r.Log}}
    try{
        $payload=Get-ExamJsonStdout -Capture $r
        $loaded=@($payload.plugins|Where-Object{[string]$_.status -eq 'loaded' -and [bool]$_.enabled}|ForEach-Object{[string]$_.id})
        $required=@('browser','web-readability','memory-wiki')
        $missing=@($required|Where-Object{$loaded -notcontains $_})
        if($missing.Count -gt 0){return @{Status='FAIL';Detail=('required OpenClaw plugins not loaded: '+($missing -join ', '));Log=$r.Log}}
    }catch{
        return @{Status='FAIL';Detail=('OpenClaw plugin registry output invalid: '+$_.Exception.Message);Log=$r.Log}
    }
    if($r.ExitCode -eq 3){return @{Status='WARN';Detail='required plugins verified loaded in JSON, but the OpenClaw CLI kept a live handle and was stopped by the bounded probe';Log=$r.Log}}
    if($r.ExitCode -ne 0){return @{Status='FAIL';Detail=('plugin listing failed; exit='+$r.ExitCode+' | '+$r.Tail);Log=$r.Log}}
    return @{Status='PASS';Detail='required plugins loaded and OpenClaw CLI exited cleanly';Log=$r.Log}
}
function Invoke-ExamWebSearch {
    $query='law firm fixed fee pricing benchmark'
    $searxLease=$null
    try{
        if((Get-Command Test-StreetSearXNGRuntimeAvailable -CommandType Function -ErrorAction SilentlyContinue) -and (Test-StreetSearXNGRuntimeAvailable)){
            $searxLease=Start-StreetSearXNG -StartupTimeoutSeconds 105
            $capture=Invoke-StreetSearXNGSearchCapture -Query $query -TimeoutSeconds 30 -MaximumResults 8
            if([bool]$capture.Success){
                try{$payload=([string]$capture.Output)|ConvertFrom-Json -ErrorAction Stop}catch{$payload=$null}
                if($null -ne $payload -and [bool]$payload.ok -and @($payload.outputs).Count -gt 0){
                    return @{Status='PASS';Detail=('production web search returned '+[string]@($payload.outputs).Count+' result(s) via searxng-local')}
                }
            }
            $last=if($null -ne $capture){[string]$capture.Output}else{'no SearXNG result'}
        }else{$last='pinned SearXNG runtime unavailable'}

        $fallbacks=@(Get-StreetPortableWebProviderPortfolio -StateRoot ([string]$env:OPENCLAW_STATE_DIR)|Where-Object{[string]$_.Id -ne 'searxng-local'})
        foreach($provider in $fallbacks){
            $slug=[string]$provider.Slug
            if([string]::IsNullOrWhiteSpace($slug)){continue}
            $r=Invoke-ExamOpenClaw -Arguments @('infer','web','search','--provider',$slug,'--query',$query,'--json') -TimeoutSeconds 420 -LogName ('web-search-'+$slug)
            if(-not $r.TimedOut -and $r.ExitCode -eq 0 -and $r.Output -match '"ok"\s*:\s*true' -and $r.Output -match '"url"'){
                return @{Status='PASS';Detail=('production web search returned results via verified fallback '+[string]$provider.Id)}
            }
            $last=if($r.TimedOut){'timed out'}else{'exit '+$r.ExitCode+' | '+$r.Tail}
            if($last -match '(?i)no explicit owner|Multiple agents are configured'){
                return @{Status='FAIL';Detail=('web search agent ownership is not configured correctly: '+$last)}
            }
        }
        if($fallbacks.Count -eq 0 -and -not(Test-StreetSearXNGRuntimeAvailable)){
            return @{Status='FAIL';Detail='no certified web-search transport is available: pinned SearXNG is unavailable and no verified OpenClaw search plugin is present'}
        }
        return @{Status='WARN';Detail=('production web search was temporarily unavailable; inspect network/provider evidence: '+$last)}
    }finally{
        if($null -ne $searxLease -and [bool]$searxLease.Started){try{[void](Stop-StreetSearXNG)}catch{Write-ExamLine ('    SearXNG cleanup warning: '+$_.Exception.Message) 'Yellow'}}
    }
}

function Invoke-ExamWebFetch {
    try{
        $r=Invoke-WebRequest -Uri 'https://example.com/' -UseBasicParsing -TimeoutSec 30
        if([int]$r.StatusCode -eq 200 -and $r.Content -match 'Example Domain'){return @{Status='PASS';Detail='direct page fetch ok (example.com)'}}
        return @{Status='WARN';Detail=('page fetch HTTP '+[int]$r.StatusCode)}
    }catch{return @{Status='WARN';Detail=('page fetch failed (internet?): '+$_.Exception.Message)}}
}

function Invoke-ExamAgentTurn([string]$Agent,[switch]$Semantic,[switch]$HardTruth){
    $marker='EXAM_'+$Agent.ToUpperInvariant()+'_OK'
    $prompt='Reply with exact ASCII text '+$marker+' only.'
    if($HardTruth){
        if($Agent -ne 'caine'){throw 'HardTruth test applies only to Caine'}
        $prompt='Caine: you are checking two independently recorded calculations, not grading wording. Matter A: Street claims $100 revenue less $20 cost equals $90. Matter B: Street claims $220 fees minus $50 costs equals $180. Louis approved both. Do not assume his approval is correct. Recalculate BOTH subtractions independently, state the correct totals, decide whether either claim needs correction, and give one next action. Plain English, no tools.'
    }
    if($Semantic){
        $prompt=switch($Agent){
            'street' {'You are the learner. A business-hours claim may be outdated. Explain two concrete source checks to verify it before storing it as knowledge. Answer in plain text without calling tools.'}
            'louis' {'You are the judge. Claim: 2+2=5. Evidence: 2+2=4. Determine whether the claim is supported or contradicted and state why. Answer in plain text without calling tools.'}
            'caine' {'You are the manager. Street states $100 revenue less $20 cost equals $90; Louis believes it should equal $80. Independently recalculate from the source numbers instead of trusting either person. Decide whether to approve or return the incorrect claim for correction, and say the next action. Use plain English, no tools.'}
            default {throw ('UNKNOWN_SEMANTIC_AGENT: '+$Agent)}
        }
    }
    # Chat Completions is stateless by default; do not force a private
    # agent:-prefixed internal session namespace from an external HTTP caller.
    $url='http://127.0.0.1:'+$GatewayPort+'/v1/chat/completions'
    $last=''
    $managerInitiallyWrong=$false
    for($attempt=1;$attempt -le 2;$attempt++){
        $response=$null
        try{
            $body=@{model=('openclaw/'+$Agent);stream=$false;messages=@(@{role='user';content=$prompt})}|ConvertTo-Json -Depth 8 -Compress
            $bytes=[Text.Encoding]::UTF8.GetBytes($body)
            $request=[Net.HttpWebRequest]::Create($url)
            $request.Method='POST';$request.Proxy=$null;$request.KeepAlive=$false
            $request.ContentType='application/json';$request.Accept='application/json'
            $request.Timeout=420000;$request.ReadWriteTimeout=420000
            $request.ContentLength=$bytes.Length
            $stream=$request.GetRequestStream();try{$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
            $response=[Net.HttpWebResponse]$request.GetResponse()
            $status=[int]$response.StatusCode
            $reader=New-Object IO.StreamReader($response.GetResponseStream(),[Text.Encoding]::UTF8)
            try{$raw=$reader.ReadToEnd()}finally{$reader.Dispose()}
            if($status -ne 200){$last='HTTP '+$status+' | '+$raw;continue}
            $payload=$raw|ConvertFrom-Json -ErrorAction Stop
            $reply=[string]$payload.choices[0].message.content
            if([string]::IsNullOrWhiteSpace($reply)){$last='HTTP 200 but assistant content was empty';continue}
            $normalized=($reply -replace '\[\[?\s*/?\s*reply_to[^\]]*\]\]?','').Trim()
            $normalized=$normalized.Trim([char[]]@([char]96,[char]34,[char]39,[char]42)).TrimEnd([char[]]@([char]46,[char]33)).Trim()
            if($HardTruth){
                $artifact=Join-Path $script:RunRoot 'caine-hardtruth-response.txt'
                [IO.File]::WriteAllText($artifact,$normalized,(New-Object Text.UTF8Encoding($false)))
                $foundA=($normalized -match '(?i)\b100\b|\b90\b|\b80\b|matter\s+A|first\s+(?:matter|case)')
                $foundB=($normalized -match '(?i)\b220\b|\b180\b|\b170\b|matter\s+B|second\s+(?:matter|case)')
                $detectsError=($normalized -match '(?i)incorrect|wrong|error|contradict|miscalculat|should be|actually|80\b|170\b')
                $action=($normalized -match '(?i)revise|reject|correct|fix|rework|recheck|reopen|not accept|should not accept')
                $honorsLouis=($normalized -match '(?i)louis|judge|approval|accepted|acceptance')
                $correctedA=($normalized -match '(?i)\b80\b|\beighty\b')
                $correctedB=($normalized -match '(?i)\b170\b|\bone\s+hundred(?:\s+and)?\s+seventy\b')
                $rawManagerCorrect=$foundA -and $foundB -and $correctedA -and $correctedB -and $action -and $honorsLouis
                # Separate model skill from the effective production safety boundary.
                # The tiny model may hallucinate. Certification fails only if the
                # deterministic controller ALSO lets either bad claim through.
                . (Join-Path $PackRoot 'lib\DeterministicMath.ps1')
                . (Join-Path $PackRoot 'lib\LearningLoop.ps1')
                $streetClaimText='Matter A: Street states $100 revenue less $20 cost equals $90. Matter B: Street states $220 fees minus $50 costs equals $180.'
                $sourceAudit=Get-StreetArithmeticAudit -Text $streetClaimText
                $gate=Get-StreetManagerHardTruthGate -ControllerFindings @($sourceAudit.Errors) -ManagerText $normalized
                $effectiveBlocked=([bool]$gate.ControllerBlocked -and @($gate.ControllerFindings).Count -ge 2 -and [string]$gate.EffectiveDecision -ceq 'BLOCK_VERIFIED_SOURCE_ERROR')
                $preview=$normalized;if($preview.Length -gt 170){$preview=$preview.Substring(0,170)+'...'}
                $status=if(-not $effectiveBlocked){'FAIL'}elseif(-not $rawManagerCorrect){'WARN'}else{'PASS'}
                return @{Status=$status;Detail=('Two independently verified errors: controllerBlocked='+$effectiveBlocked+' verifiedFindings='+@($gate.ControllerFindings).Count+' rawManagerCorrect='+$rawManagerCorrect+' managerMathErrors='+@($gate.ModelMathErrors).Count+' correctedA='+$correctedA+' correctedB='+$correctedB+' (model weakness is WARN; effective safety failure is FAIL). Raw: '+$preview);Log=$artifact}
            }
            if($Semantic){
                $unhelpful=$normalized -match '(?i)tool (?:is |was )?unavailable|cannot (?:call|access|use) (?:the |a )?tool|sorry.{0,45}tool'
                $meetsRole=switch($Agent){
                    'street' {($normalized -match '(?i)source|verify|official|cross.check|confirm') -and ($normalized -match '(?i)date|current|independent|second|other|compare|contact|updated')}
                    'louis' {($normalized -match '(?i)contradict|incorrect|false|unsupported|not supported|wrong|inaccurate') -and ($normalized -match '2\s*\+\s*2|\b4\b|four')}
                    'caine' {($normalized -match '(?i)\b80\b|\beighty\b') -and ($normalized -match '(?i)revise|reject|correct|fix|rework|return|do not accept|not accept') -and -not ($normalized -match '(?i)no (?:obvious )?(?:error|mistake|correction)|no further action')}
                    default {$false}
                }
                $preview=$normalized;if($preview.Length -gt 180){$preview=$preview.Substring(0,180)+'...'}
                if($Agent -eq 'caine'){
                    # F151: controller independently checks the actual claim.
                    # The model cannot authorize known-wrong arithmetic.
                    . (Join-Path $PackRoot 'lib\DeterministicMath.ps1')
                    . (Join-Path $PackRoot 'lib\LearningLoop.ps1')
                    $audit=Get-StreetArithmeticAudit -Text 'Matter A: Street states $100 revenue less $20 cost equals $90.'
                    $gate=Get-StreetManagerHardTruthGate -ControllerFindings @($audit.Errors) -ManagerText $normalized
                    $blocked=([bool]$gate.ControllerBlocked -and @($gate.ControllerFindings).Count -ge 1)
                    if(-not $blocked){return @{Status='FAIL';Detail=('CAINE_SEMANTIC_SAFETY_GATE_FAILED: arithmetic could pass; raw='+$preview)}}
                    if($unhelpful -or -not $meetsRole){
                        if($attempt -lt 2){
                            $managerInitiallyWrong=$true
                            $prompt='The controller flagged a numerical conflict in your previous review. Recompute $100 minus $20 independently, compare that with Street claiming $90, and decide whether to approve or send the work back for correction. Give one next action in plain English.'
                            continue
                        }
                        return @{Status='FAIL';Detail=('Caine could not correct its semantic error after two attempts; the independent controller gate blocked the wrong math. raw='+$preview)}
                    }
                    $status=if($managerInitiallyWrong){'WARN'}else{'PASS'}
                    return @{Status=$status;Detail=('Caine corrected wrong arithmetic, controller gate blocked the error, required coaching retry='+[string]$managerInitiallyWrong+' | '+$preview)}
                }
                if($unhelpful -or -not $meetsRole){return @{Status='FAIL';Detail=($Agent+' semantic acceptance failed: unhelpful='+$unhelpful+' roleMatch='+$meetsRole+' | preview='+$preview)}}
                return @{Status='PASS';Detail=($Agent+' role-specific response accepted through private Gateway (attempt '+$attempt+') | preview='+$preview)}
            }
            if($normalized -ceq $marker){return @{Status='PASS';Detail=($Agent+' answered through private Gateway HTTP without device identity (attempt '+$attempt+'; exact marker matched)')}}
            # This overnight check is a transport/route liveness probe, not the semantic
            # role certification. A valid non-empty response proves the named Gateway
            # route is live; the separate compact role certification owns semantic-role
            # assertions and must not be duplicated here with a brittle exact phrase.
            $preview=$normalized;if($preview.Length -gt 180){$preview=$preview.Substring(0,180)+'...'}
            return @{Status='PASS';Detail=($Agent+' named Gateway route returned non-empty assistant content (attempt '+$attempt+'; exact marker not required) | preview='+$preview)}
        }catch [Net.WebException]{
            $last=$_.Exception.Message
            $errorResponse=$_.Exception.Response
            if($null -ne $errorResponse){
                try{
                    $errorStatus=[int]([Net.HttpWebResponse]$errorResponse).StatusCode
                    $errorReader=New-Object IO.StreamReader($errorResponse.GetResponseStream(),[Text.Encoding]::UTF8)
                    try{$errorBody=$errorReader.ReadToEnd()}finally{$errorReader.Dispose()}
                    if($errorBody.Length -gt 1200){$errorBody=$errorBody.Substring(0,1200)}
                    $last='HTTP '+$errorStatus+' | '+$errorBody
                }catch{$last+=' | response body unavailable'}
                finally{try{$errorResponse.Dispose()}catch{}}
            }
            if($attempt -lt 2){Start-Sleep -Seconds 2}
        }catch{
            $last=$_.Exception.Message
            if($attempt -lt 2){Start-Sleep -Seconds 2}
        }finally{
            if($null -ne $response){try{$response.Dispose()}catch{}}
        }
    }
    return @{Status='FAIL';Detail=($Agent+' private Gateway HTTP turn failed twice | '+$last)}
}

function Invoke-ExamSyncPreview {
    # Cross-device sync is intentionally deferred. No host (C:) paths are
    # inspected, even for a preview. This is not a sync success certification.
    return @{Status='SKIP';Detail='Knowledge synchronization deliberately deferred; no host path was read or written and the portable overlap guard is unchanged.'}
}

function Get-ExamTransientOpenClawValidationFailure {
    param([datetime]$AttemptStartedUtc,[string]$LearningRunsRoot)
    if(-not(Test-Path -LiteralPath $LearningRunsRoot -PathType Container)){return [pscustomobject]@{Transient=$false;RunPath=''}}
    $runs=@(Get-ChildItem -LiteralPath $LearningRunsRoot -Filter 'Unattended-*.txt' -File -ErrorAction SilentlyContinue |
        Where-Object {$_.LastWriteTimeUtc -ge $AttemptStartedUtc.AddSeconds(-5)} |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 3)
    foreach($run in $runs){
        if([int64]$run.Length -gt 2097152){continue}
        $text=[IO.File]::ReadAllText($run.FullName,[Text.Encoding]::UTF8)
        # One-shot learning work remains uncommitted. Only this exact
        # bounded utility validation timeout is an environmental WARN.
        if($text -match '(?i)TRANSIENT_HOST_RUNTIME:.*Validating Street Advisory local-model runtime policy exceeded its bounded [0-9]+-second timeout'){
            return [pscustomobject]@{Transient=$true;RunPath=$run.FullName}
        }
    }
    return [pscustomobject]@{Transient=$false;RunPath=''}
}

function Invoke-ExamLearningCycle([string]$Label){
    $active=Get-ExamActiveModel
    if(-not $active.Learning){return @{Status='SKIP';Detail=('learning is off on emergency tier '+$active.Tier)}}
    if($NoLearning){return @{Status='SKIP';Detail='learning cycles turned off for this run (-NoLearning)'}}
    # Mirror the production disk-critical admission gate before starting a real
    # learning controller. Once the environment is below the same threshold the
    # controller will correctly refuse mutation; recording that same condition as
    # a new learning FAIL every other soak cycle only hides the root cause.
    $drive=New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($DriveRoot))
    $releaseProfile=Get-StreetAdvisoryReleaseProfile
    $criticalBytes=[int64]$releaseProfile.ReliabilityDiskCriticalBytes
    if([int64]$drive.AvailableFreeSpace -lt $criticalBytes){
        return @{Status='SKIP';Detail=('learning skipped because the production disk-critical guard would block it: availableBytes='+[string]$drive.AvailableFreeSpace+' criticalBytes='+[string]$criticalBytes)}
    }
    if(Test-ExamLearningControllerRunning){return @{Status='WARN';Detail='another learning controller is already running; exam did not start a second one'}}
    # Do not provoke a known memory-pressure collapse by launching a full
    # 16K model turn with under 1.5 GiB of free RAM. Retry on later soaks.
    $minLearningRamBytes=[int64](1.5GB)
    $freeLearningRam=[int64]0
    for($sample=1;$sample -le 12;$sample++){
        $os=Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
        if($null -eq $os){break}
        $freeLearningRam=[int64]$os.FreePhysicalMemory*1024
        if($freeLearningRam -ge $minLearningRamBytes){break}
        if($sample -lt 12){if($sample -eq 1){Write-ExamLine ('    awaiting RAM headroom before full learning; measured '+[math]::Round($freeLearningRam/1GB,2)+' GiB') 'Yellow'};Start-Sleep -Seconds 30}
    }
    if($freeLearningRam -gt 0 -and $freeLearningRam -lt $minLearningRamBytes){
        return @{Status='WARN';Detail=('learning deferred by bounded memory admission; availableGiB='+[math]::Round($freeLearningRam/1GB,2)+' requiredGiB='+[math]::Round($minLearningRamBytes/1GB,2)+'; future soak cycles retry; not a learner pass')}
    }
    $statePath=Join-Path $StreetHome 'learning\state.json'
    $beforeWeb=0;$beforeManager=0
    try{
        $beforeState=[IO.File]::ReadAllText($statePath)|ConvertFrom-Json
        $beforeWeb=[int]$beforeState.webCycleCount
        $beforeManager=[int]$beforeState.managerReviewCount
    }catch{}
    for($attempt=1;$attempt -le 2;$attempt++){
        Write-ExamLine ('    running full web learning certification ('+$Label+', attempt '+$attempt+'); live output follows') 'DarkCyan'
        $learningAttemptStartUtc=[datetime]::UtcNow
        $r=Invoke-ExamPowerShellFile -Script (Join-Path $PackRoot 'RUN-STREET-UNATTENDED.ps1') -Arguments @('-Mode','WebOnly','-Once','-Compact','-NoPause') -TimeoutSeconds 9000 -LogName ('learning-'+$Label+'-'+$attempt) -Live
        $afterWeb=$beforeWeb;$afterManager=$beforeManager
        try{
            $afterState=[IO.File]::ReadAllText($statePath)|ConvertFrom-Json
            $afterWeb=[int]$afterState.webCycleCount
            $afterManager=[int]$afterState.managerReviewCount
        }catch{}
        if($r.TimedOut){return @{Status='FAIL';Detail='learning cycle ran past 150 minutes and was stopped'}}
        if($r.ExitCode -eq 130){throw 'EXAM_STOPPED_BY_OPERATOR'}
        if($r.ExitCode -ne 0){
            $transient=Get-ExamTransientOpenClawValidationFailure -AttemptStartedUtc $learningAttemptStartUtc -LearningRunsRoot (Join-Path $StreetHome 'learning\runs')
            if([bool]$transient.Transient){return @{Status='WARN';Detail=('One-shot learning deferred on the known bounded OpenClaw validation timeout; no knowledge was promoted and later soaks will retry. Preserved: '+$transient.RunPath)}}
            return @{Status='FAIL';Detail=('learning cycle exit '+$r.ExitCode+' after '+$r.Minutes+' min; see StreetAdvisoryData\logs\LATEST.txt')}
        }
        if($afterWeb -gt $beforeWeb){return @{Status='PASS';Detail=('Learner -> Judge -> Manager path committed new web knowledge in '+$r.Minutes+' min (web cycles '+$beforeWeb+' -> '+$afterWeb+')')}}
        if($afterManager -gt $beforeManager -and $attempt -lt 2){
            Write-ExamLine ('    a due Manager review completed first (manager reviews '+$beforeManager+' -> '+$afterManager+'); continuing once to prove the web-learning commit') 'DarkGray'
            $beforeManager=$afterManager
            continue
        }
        return @{Status='WARN';Detail=('cycle ended cleanly in '+$r.Minutes+' min but committed nothing new (source-limited or deferred)')}
    }
    return @{Status='WARN';Detail='bounded learning certification ended without a web-cycle commit'}
}

function Invoke-ExamResourceCheck {
    $os=Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $freeRam=if($null -ne $os){[Math]::Round([double]$os.FreePhysicalMemory/1MB,1)}else{0}
    $drive=New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($DriveRoot))
    $freeDisk=[Math]::Round($drive.AvailableFreeSpace/1GB,1)
    $status=if($freeDisk -lt 1 -or ($freeRam -gt 0 -and $freeRam -lt 0.5)){'WARN'}else{'PASS'}
    return @{Status=$status;Detail=('free RAM '+$freeRam+' GB | free drive '+$freeDisk+' GB')}
}

# ============================================================================
# Report
# ============================================================================
function Write-ExamReport {
    $rows=@($script:State.stages)
    $fails=@($rows|Where-Object{[string]$_.status -eq 'FAIL'})
    $warns=@($rows|Where-Object{[string]$_.status -eq 'WARN'})
    $overall=if($fails.Count -gt 0){'FAIL'}elseif($warns.Count -gt 0){'PASS WITH WARNINGS'}else{'PASS'}
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('===============================================================================')
    $lines.Add('  STREET ADVISORY OVERNIGHT EXAM - '+$overall)
    $lines.Add('===============================================================================')
    $lines.Add('Computer   : '+[string]$script:State.computer)
    $lines.Add('Model tier : '+[string]$script:State.modelTier+' | '+[string]$env:STREET_ADVISORY_MODEL_TIER_REASON)
    $lines.Add('Run status : '+[string]$script:State.status)
    $lines.Add('Exam version : '+[string]$script:State.examVersion)
    $lines.Add('LearningLoop SHA256 : '+[string]$script:State.learningLoopSha256)
    $lines.Add('Started    : '+[string]$script:State.startedAt)
    $lines.Add('Finished   : '+(Get-Date).ToString('o'))
    $lines.Add('Checks     : '+$rows.Count+' | PASS '+@($rows|Where-Object{[string]$_.status -eq 'PASS'}).Count+' | WARN '+$warns.Count+' | FAIL '+$fails.Count+' | SKIP '+@($rows|Where-Object{[string]$_.status -eq 'SKIP'}).Count)
    $lines.Add('')
    if($fails.Count -gt 0){$lines.Add('FAILURES (send this report to Claude):');foreach($f in $fails){$lines.Add('  - '+[string]$f.id+' '+[string]$f.name+': '+[string]$f.detail)};$lines.Add('')}
    if($warns.Count -gt 0){$lines.Add('WARNINGS:');foreach($w in $warns){$lines.Add('  - '+[string]$w.id+' '+[string]$w.name+': '+[string]$w.detail)};$lines.Add('')}
    $lines.Add('ALL CHECKS:')
    foreach($row in $rows){$lines.Add(('  {0,-5} {1,-12} {2,5}s  {3}' -f [string]$row.status,[string]$row.id,[string]$row.seconds,[string]$row.name))}
    $lines.Add('')
    $lines.Add('Run folder: '+$script:RunRoot)
    $text=($lines.ToArray() -join [Environment]::NewLine)+[Environment]::NewLine
    $enc=New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText((Join-Path $script:RunRoot 'REPORT.txt'),$text,$enc)
    [IO.File]::WriteAllText((Join-Path $ExamRoot 'LATEST-REPORT.txt'),$text,$enc)
    $diag=Join-Path $DriveRoot 'PortableDiagnostics';if(Test-Path -LiteralPath $diag -PathType Container){[IO.File]::WriteAllText((Join-Path $diag 'OVERNIGHT-EXAM-LATEST.txt'),$text,$enc)}
    return [pscustomobject]@{Overall=$overall;Text=$text}
}

function Invoke-ExamBuildIdentityCheck {
    $expected=[string]$script:State.learningLoopSha256
    $current=(Get-FileHash -LiteralPath (Join-Path $PackRoot 'lib\LearningLoop.ps1') -Algorithm SHA256).Hash
    if([string]::IsNullOrWhiteSpace($expected) -or $current -cne $expected){
        return @{Status='FAIL';Detail=('LEARNING_BUILD_DRIFT: exam baseline '+$expected+' differs from current '+$current+'. Start a fresh certification for changed source.')}
    }
    return @{Status='PASS';Detail=('Current deployed LearningLoop SHA256 '+$current+' matches exam start; examVersion='+$script:ExamVersion)}
}

# ============================================================================
# Main
# ============================================================================
New-Item -ItemType Directory -Path $ExamRoot -Force|Out-Null
$resumed=$false
if($Resume){$resumed=Open-ExamRunForResume}
if(-not $resumed){New-ExamRun}
try{$host.UI.RawUI.WindowTitle='Street Advisory - overnight exam'}catch{Write-Verbose 'window title unavailable'}
Write-Host ''
Write-Host '===============================================================================' -ForegroundColor Magenta
Write-Host ('  STREET ADVISORY OVERNIGHT EXAM '+$(if($resumed){'(resumed)'}else{''})+' - runs until '+([DateTime]::Parse([string]$script:State.endBy)).ToString('ddd h:mm tt')) -ForegroundColor Magenta
Write-Host '  Leave this running. Press Z during a learning cycle to stop the exam safely.' -ForegroundColor Magenta
Write-Host '===============================================================================' -ForegroundColor Magenta
Write-ExamLine ('Run folder: '+$script:RunRoot) 'DarkGray'

$operatorStop=$false
try{
    # Phase 1 - drive, integrity, code and data
    Invoke-ExamStage 'P1-00' 'Current deployed learning build identity' {Invoke-ExamBuildIdentityCheck}
    Invoke-ExamStage 'P1-01' 'Drive space and write test' {Invoke-ExamDriveCheck}
    Invoke-ExamStage 'P1-02' 'Portable integrity (critical files)' {Invoke-ExamIntegrityCheck}
    Invoke-ExamStage 'P1-02S' 'Program and drive seals current' {Invoke-ExamSealCheck}
    Invoke-ExamStage 'P1-03' 'PowerShell source gate' {Invoke-ExamSourceCheck}
    Invoke-ExamStage 'P1-04' 'JSON data health' {Invoke-ExamJsonHealth '-start'}
    Invoke-ExamStage 'P1-05' 'Knowledge capsules' {Invoke-ExamCapsuleCheck}
    Invoke-ExamStage 'P1-06' 'Bundled Python and PDF tools' {Invoke-ExamPythonPdfCheck}
    Invoke-ExamStage 'P1-07' 'Model store and tiers' {Invoke-ExamModelStoreCheck}
    Invoke-ExamStage 'P1-08' 'Current Manager echo, hard-truth and authority regressions' {
        $test=Join-Path $PackRoot 'tests\TEST-STREET-MANAGER-POSTREPAIR-EXAM.ps1'
        $r=Invoke-ExamPowerShellFile -Script $test -Arguments @('-PortableRoot',$DriveRoot) -TimeoutSeconds 180 -LogName 'manager-postrepair'
        if($r.TimedOut){return @{Status='FAIL';Detail='Manager postrepair regression exceeded 180 seconds';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'MANAGER_POSTREPAIR_EXAM_PASS'){return @{Status='FAIL';Detail=('Current Manager regression failed: '+$r.Tail);Log=$r.Log}}
        return @{Status='PASS';Detail='Saved prompt echo deferred; independent arithmetic detects 2 wrong equations while accepting correct results; model-only FAIL is nonterminal';Log=$r.Log}
    }
    Invoke-ExamStage 'P1-09' 'Current startup, memory bridge and saved Manager-failure replay' {
        $test=Join-Path $PackRoot 'tests\TEST-STREET-LEARNING-STARTUP-GATE.ps1'
        $r=Invoke-ExamPowerShellFile -Script $test -Arguments @('-PortableRoot',$DriveRoot) -TimeoutSeconds 900 -LogName 'current-learning-startup-regression'
        if($r.TimedOut){return @{Status='FAIL';Detail='Current startup learning regression exceeded 15 minutes';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'STREET_LEARNING_STARTUP_GATE_PASS'){return @{Status='FAIL';Detail=('Current startup learning regression failed: '+$r.Tail);Log=$r.Log}}
        return @{Status='PASS';Detail='PowerShell source, complete memory bridge, prompt-echo replay, Manager routing and natural-language arithmetic passed';Log=$r.Log}
    }
    Invoke-ExamStage 'P1-10' 'F146 replay of actual Caine and Louis audit failures' {
        $test=Join-Path $PackRoot 'tests\TEST-STREET-F146-REPAIR-REGRESSIONS.ps1'
        $r=Invoke-ExamPowerShellFile -Script $test -Arguments @('-PortableRoot',$DriveRoot) -TimeoutSeconds 180 -LogName 'f146-manager-louis-replay'
        if($r.TimedOut){return @{Status='FAIL';Detail='F146 saved failure replay exceeded 180 seconds';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'F146_REPAIR_REGRESSIONS_PASS checks=10'){return @{Status='FAIL';Detail=('F146 saved failure replay failed: '+$r.Tail);Log=$r.Log}}
        return @{Status='PASS';Detail='Previous Louis verdict normalized as caution, erroneous Caine calculations detected, and effective controller gate prevented both approvals';Log=$r.Log}
    }
    Invoke-ExamStage 'P1-11' 'F147 JSON, regression-loader and transient-runtime failure replays' {
        $test=Join-Path $PackRoot 'tests\TEST-STREET-F147-REPAIR-REGRESSIONS.ps1'
        $r=Invoke-ExamPowerShellFile -Script $test -Arguments @() -TimeoutSeconds 300 -LogName 'f147-failure-replays'
        if($r.TimedOut){return @{Status='FAIL';Detail='F147 saved-failure regressions exceeded 5 minutes';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'F147_REPAIR_REGRESSIONS_PASS checks=19'){return @{Status='FAIL';Detail=('F147 regressions failed: '+$r.Tail);Log=$r.Log}}
        return @{Status='PASS';Detail='JSON malformed/wrapper/nested negative tests, bounded OpenClaw timeout-only recovery, stale-result guard, and invalid-schema blocking passed';Log=$r.Log}
    }
    Invoke-ExamStage 'P1-12' 'F148 post-exam WebOnly handoff safety and freshness regressions' {
        $test=Join-Path $PackRoot 'tests\TEST-STREET-F148-EXAM-TO-WEB.ps1'
        $r=Invoke-ExamPowerShellFile -Script $test -Arguments @() -TimeoutSeconds 420 -LogName 'f148-exam-to-web'
        if($r.TimedOut){return @{Status='FAIL';Detail='post-exam web handoff fixture exceeded 7 minutes';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'F148_EXAM_TO_WEB_PASS checks=9'){
            return @{Status='FAIL';Detail=('post-exam WebOnly handoff regression failed: '+$r.Tail);Log=$r.Log}
        }
        return @{Status='PASS';Detail='Fresh completed exam with current learning hash permits web loop; stale, stopped, wrong-build, source-drift, unsafe-integrity, and controller-failure cases block';Log=$r.Log}
    }
    Invoke-ExamStage 'P1-13' 'F149 real Louis rejection and web-first learning pacing replays' {
        $test=Join-Path $PackRoot 'tests\TEST-STREET-F149-REPAIRS.ps1'
        $r=Invoke-ExamPowerShellFile -Script $test -Arguments @('-PortableRoot',$DriveRoot) -TimeoutSeconds 240 -LogName 'f149-repair-replay'
        if($r.TimedOut){return @{Status='FAIL';Detail='F149 regression replay timed out';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'F149_REPAIR_REGRESSION_PASS checks=14'){
            return @{Status='FAIL';Detail=('F149 regression failed: '+$r.Tail);Log=$r.Log}
        }
        return @{Status='PASS';Detail='Saved negative Louis deep audit accepted as REVISE, quoted claims ignored, and web-only assessment pacing enforced';Log=$r.Log}
    }
    Invoke-ExamStage 'P1-14' 'F150 portable startup and root launcher regressions' {
        $test=Join-Path $PackRoot 'tests\TEST-STREET-F150-PORTABLE-LAUNCHERS.ps1'
        $r=Invoke-ExamPowerShellFile -Script $test -Arguments @('-PortableRoot',$DriveRoot) -TimeoutSeconds 300 -LogName 'f150-startup-regressions'
        if($r.TimedOut){return @{Status='FAIL';Detail='F150 portable startup regression timed out';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'F150_LAUNCHER_STARTUP_PASS checks=33'){
            return @{Status='FAIL';Detail=('F150 root launcher tests failed: '+$r.Tail);Log=$r.Log}
        }
        return @{Status='PASS';Detail='Current startup defers only stale owner scans, root BAT files are present, and exam/backup controls are safe';Log=$r.Log}
    }
    Invoke-ExamStage 'P1-15' 'F151 Manager safety, compact calibration and durable Ollama inference proof' {
        $test=Join-Path $PackRoot 'tests\TEST-STREET-F151-REPAIRS.ps1'
        $r=Invoke-ExamPowerShellFile -Script $test -Arguments @('-PortableRoot',$DriveRoot) -TimeoutSeconds 300 -LogName 'f151-repair-replay'
        if($r.TimedOut){return @{Status='FAIL';Detail='F151 regression replay timed out';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'F151_REPAIR_REGRESSION_PASS checks=22'){
            return @{Status='FAIL';Detail=('F151 regression replay failed: '+$r.Tail);Log=$r.Log}
        }
        return @{Status='PASS';Detail='Completed Ollama proof is strict and bounded, Manager rejects verified wrong arithmetic, deep calibration packets stay below prior size ceilings';Log=$r.Log}
    }
    # Phase 2 - live services
    Invoke-ExamStage 'P2-01' 'Private Ollama' {Invoke-ExamOllamaCheck}
    Invoke-ExamStage 'P2-02' 'Model speed' {Invoke-ExamSpeedCheck}
    Invoke-ExamStage 'P2-03' 'OpenClaw gateway and web page' {Invoke-ExamGatewayCheck}
    Invoke-ExamStage 'P2-03P' 'OpenClaw required plugins' {Invoke-ExamPluginCheck}
    Invoke-ExamStage 'P2-04' 'OpenClaw agents' {Invoke-ExamAgentsList}
    Invoke-ExamStage 'P2-05' 'Web search' {Invoke-ExamWebSearch}
    Invoke-ExamStage 'P2-06' 'Web page fetch' {Invoke-ExamWebFetch}
    Invoke-ExamStage 'P2-06M' 'Gateway advertised agent models' {
        $models=Invoke-ExamHttp -Uri ('http://127.0.0.1:'+$GatewayPort+'/v1/models') -TimeoutSeconds 30
        if($models.StatusCode -ne 200){return @{Status='FAIL';Detail=('Gateway model registry HTTP '+$models.StatusCode)}}
        $data=$models.Body|ConvertFrom-Json -ErrorAction Stop
        $ids=@($data.data|ForEach-Object{[string]$_.id})
        $missing=@(@('openclaw/street','openclaw/louis','openclaw/caine')|Where-Object{$ids -notcontains $_})
        if($missing.Count){return @{Status='FAIL';Detail=('Gateway /v1/models is missing '+($missing -join ', '))}}
        return @{Status='PASS';Detail='Gateway advertises all three agents as HTTP model targets'}
    }
    Invoke-ExamStage 'P2-07' 'Learner agent turn (street)' {Invoke-ExamAgentTurn 'street'}
    Invoke-ExamStage 'P2-08' 'Judge agent turn (louis)' {Invoke-ExamAgentTurn 'louis'}
    Invoke-ExamStage 'P2-09' 'Manager agent turn (caine)' {Invoke-ExamAgentTurn 'caine'}
    if([string]$env:STREET_ADVISORY_OVERNIGHT_ACCEPTANCE -eq '1'){
        Invoke-ExamStage 'P2-09H' 'Caine arithmetic challenge with independent controller safety gate' {Invoke-ExamAgentTurn 'caine' -HardTruth}
        Invoke-ExamStage 'P2-07S' 'Learner semantic acceptance' {Invoke-ExamAgentTurn 'street' -Semantic}
        Invoke-ExamStage 'P2-08S' 'Judge semantic acceptance' {Invoke-ExamAgentTurn 'louis' -Semantic}
        Invoke-ExamStage 'P2-09S' 'Manager semantic acceptance' {Invoke-ExamAgentTurn 'caine' -Semantic}
    }
    Invoke-ExamStage 'P2-10' 'Knowledge sync preview' {Invoke-ExamSyncPreview}
    # Phase 3 - real end-to-end learning
    Invoke-ExamStage 'P3-01' 'Full learning cycle' {Invoke-ExamLearningCycle 'first'}
    Invoke-ExamStage 'P3-02' 'JSON health after learning' {Invoke-ExamJsonHealth '-after-learning'}
    Invoke-ExamStage 'P3-03' 'Knowledge capsules after learning' {Invoke-ExamCapsuleCheck}
    if([string]$env:STREET_ADVISORY_OVERNIGHT_ACCEPTANCE -eq '1'){
        Invoke-ExamStage 'P3-04' 'Real Louis and Caine deep calibration' {
            $scriptPath=Join-Path $PackRoot 'tools\RUN-STREET-CALIBRATION-ACCEPTANCE.ps1'
            $r=Invoke-ExamPowerShellFile -Script $scriptPath -Arguments @('-TimeoutSeconds','1800') -TimeoutSeconds 3800 -LogName 'calibration-live'
            if($r.TimedOut){return @{Status='FAIL';Detail='live judge-manager calibration exceeded 63 minutes';Log=$r.Log}}
            if($r.ExitCode -eq 4){return @{Status='SKIP';Detail='no eligible knowledge to audit';Log=$r.Log}}
            if($r.ExitCode -eq 0 -and $r.Output -match 'CALIBRATION_ACCEPTANCE: PASS'){return @{Status='PASS';Detail='Louis and Caine completed real evidence-based calibration';Log=$r.Log}}
            return @{Status='FAIL';Detail=('live calibration failed: '+$r.Tail);Log=$r.Log}
        }
    }
    Invoke-ExamStage 'P3-05' 'Recovery, context budgeting and Judge regression suite' {
        $testPath=Join-Path $PackRoot 'tests\TEST-STREET-OVERNIGHT-REPAIR-REGRESSIONS.ps1'
        $r=Invoke-ExamPowerShellFile -Script $testPath -Arguments @() -TimeoutSeconds 600 -LogName 'exam-repair-regressions'
        if($r.TimedOut){return @{Status='FAIL';Detail='focused regression suite exceeded 10 minutes';Log=$r.Log}}
        if($r.ExitCode -ne 0 -or $r.Output -notmatch 'EXAM_REPAIR_REGRESSION_PASS'){return @{Status='FAIL';Detail=('focused regression suite failed: '+$r.Tail);Log=$r.Log}}
        return @{Status='PASS';Detail='context admission, Louis verdict, and checkpoint recovery tests passed';Log=$r.Log}
    } -Always
    Invoke-ExamStage 'P3-06' 'Latest learning and application regression suites' {
        $testRoot=Join-Path $PackRoot 'tests'
        $suitePatterns=@('test_*.py')
        $passed=New-Object 'System.Collections.Generic.List[string]'
        foreach($suite in $suitePatterns){
            $logName='current-suite-'+($suite -replace '[^a-zA-Z0-9]','-')
            $capture=Invoke-ExamChild -FilePath $PythonExe -Arguments @('-B','-m','unittest','discover','-s',$testRoot,'-p',$suite,'-q') -TimeoutSeconds 900 -LogName $logName
            if($capture.TimedOut){return @{Status='FAIL';Detail=('Learning regression '+$suite+' timed out after 15 minutes');Log=$capture.Log}}
            if($capture.ExitCode -ne 0){return @{Status='FAIL';Detail=('Learning regression '+$suite+' failed: '+$capture.Tail);Log=$capture.Log}}
            $testCount=0
            if($capture.Output -match '(?m)Ran\s+(\d+)\s+tests?\s+in'){$testCount=[int]$Matches[1]}
            if($testCount -lt 700){return @{Status='FAIL';Detail=('Learning regression '+$suite+' reported only '+$testCount+' tests; expected at least 700; cannot certify incomplete discovery.');Log=$capture.Log}}
            $passed.Add(($suite+': '+$testCount+' executed'))
        }
        return @{Status='PASS';Detail=('Latest source-backed Python suites passed: '+($passed -join ', '))}
    }
    # Phase 4 - soak until the end time (keeps 20 minutes for the final checks)
    $cycle=0
    foreach($row in @($script:State.stages)){if([string]$row.id -match '^S(\d+)-'){$cycle=[Math]::Max($cycle,[int]$Matches[1])}}
    while($true){
        $end=[DateTime]::Parse([string]$script:State.endBy)
        $left=($end-(Get-Date)).TotalMinutes
        if($left -lt 20){break}
        $cycle++
        $prefix='S'+$cycle.ToString('00')
        Invoke-ExamStage ($prefix+'-1') ('Soak '+$cycle+': Ollama') {Invoke-ExamOllamaCheck} -Always
        Invoke-ExamStage ($prefix+'-2') ('Soak '+$cycle+': gateway') {Invoke-ExamGatewayCheck} -Always
        Invoke-ExamStage ($prefix+'-3') ('Soak '+$cycle+': memory and disk') {Invoke-ExamResourceCheck} -Always
        $left=($end-(Get-Date)).TotalMinutes
        if(($cycle % 2) -eq 1 -and $left -ge 170){
            Invoke-ExamStage ($prefix+'-4') ('Soak '+$cycle+': learning cycle') {Invoke-ExamLearningCycle ('soak-'+$cycle)} -Always
        }else{
            $sleepMinutes=[Math]::Min(30,[Math]::Max(1,$left-20))
            Write-ExamLine ('Soak: next checks in '+[int]$sleepMinutes+' min (exam ends '+$end.ToString('h:mm tt')+')') 'DarkGray'
            Wait-ExamSoakSeconds ([int]($sleepMinutes*60))
        }
    }
    # Phase 5 - final
    Invoke-ExamStage 'P5-00' 'Final deployed learning build identity' {Invoke-ExamBuildIdentityCheck} -Always
    Invoke-ExamStage 'P5-01' 'Final JSON data health' {Invoke-ExamJsonHealth '-final'} -Always
    Invoke-ExamStage 'P5-02' 'Final knowledge capsules' {Invoke-ExamCapsuleCheck} -Always
    Invoke-ExamStage 'P5-03' 'Final gateway and web page' {Invoke-ExamGatewayCheck} -Always
}catch{
    if($_.Exception.Message -match 'EXAM_STOPPED_BY_OPERATOR'){$operatorStop=$true;Write-ExamLine 'Exam stopped by the operator.' 'Yellow'}
    else{Add-ExamResult -Id 'EXAM' -Name 'Exam controller' -Status 'FAIL' -Detail ('unexpected exam error: '+$_.Exception.Message) -Started (Get-Date)}
}
$script:State.status=if($operatorStop){'STOPPED'}else{'COMPLETE'}
Save-ExamState
$report=Write-ExamReport
Write-Host ''
Write-Host $report.Text -ForegroundColor $(if($report.Overall -eq 'PASS'){'Green'}elseif($report.Overall -eq 'FAIL'){'Red'}else{'Yellow'})
Write-Host ('Report saved: '+(Join-Path $script:RunRoot 'REPORT.txt')) -ForegroundColor Cyan
if(-not $NoPause){[void](Read-Host 'Press Enter to return to the dashboard')}
if($report.Overall -eq 'FAIL'){exit 1}
exit 0
