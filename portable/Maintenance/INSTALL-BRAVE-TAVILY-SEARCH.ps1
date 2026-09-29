[CmdletBinding()]
param([switch]$PreflightOnly)

Set-StrictMode -Version 2
$ErrorActionPreference='Stop'
$Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
$OpenClaw=Join-Path $Root 'Runtime\OpenClaw\openclaw.cmd'
$NodeDir=Join-Path $Root 'Runtime\Node'
$Npm=Join-Path $NodeDir 'npm.cmd'
$CmdExe=Join-Path $env:SystemRoot 'System32\cmd.exe'
$State=Join-Path $Root 'OpenClawState'
$ActiveConfig=Join-Path $State 'openclaw.active.json'
$LegacyConfig=Join-Path $State 'openclaw.json'
$Config=if(Test-Path -LiteralPath $ActiveConfig -PathType Leaf){$ActiveConfig}else{$LegacyConfig}
$StatusPath=Join-Path $Root 'StreetAdvisoryData\openclaw-plugins\PLUGIN-PORTFOLIO-LATEST.json'
$Version='2026.9.2'
$DiagDir=Join-Path $Root 'PortableDiagnostics\maintenance\brave-tavily'
$RunStamp=(Get-Date).ToString('yyyyMMdd-HHmmss')
$RunLog=Join-Path $DiagDir ($RunStamp+'.txt')
$LatestLog=Join-Path $DiagDir 'LATEST.txt'

foreach($p in @($OpenClaw,$Npm,$CmdExe,$Config)){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Required file missing: '+$p)}}
New-Item -ItemType Directory -Path $DiagDir -Force|Out-Null
[IO.File]::WriteAllText($RunLog,'',(New-Object Text.UTF8Encoding($false)))
[IO.File]::WriteAllText($LatestLog,'',(New-Object Text.UTF8Encoding($false)))

$env:OPENCLAW_HOME=$State
$env:OPENCLAW_STATE_DIR=$State
$env:OPENCLAW_CONFIG_PATH=$Config
$env:Path=$NodeDir+';'+$env:Path

function Protect-DiagnosticText {
    param([AllowNull()][string]$Text)
    if($null -eq $Text){return ''}
    $x=$Text
    $x=$x -replace '(?i)(BRAVE_API_KEY|TAVILY_API_KEY)\s*[=:]\s*\S+','$1=<redacted>'
    $x=$x -replace '(?i)("?(?:apiKey|token|secret)"?\s*[:=]\s*")[^"]+','$1<redacted>'
    return $x
}
function Write-Diagnostic {
    param([string]$Message,[ValidateSet('INFO','PASS','WARN','FAIL')][string]$Level='INFO')
    $line=(Get-Date).ToString('o')+' ['+$Level+'] '+(Protect-DiagnosticText $Message)
    Write-Host $line
    foreach($p in @($RunLog,$LatestLog)){[IO.File]::AppendAllText($p,$line+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))}
}
function Invoke-BoundedOpenClaw {
    param([Parameter(Mandatory=$true)][string[]]$Arguments,[int]$TimeoutSeconds=180,[string]$Label='OpenClaw')
    $id=[guid]::NewGuid().ToString('N')
    $out=Join-Path $env:TEMP ('street-openclaw-'+$id+'.out.txt')
    $err=Join-Path $env:TEMP ('street-openclaw-'+$id+'.err.txt')
    $argsFile=Join-Path $env:TEMP ('street-openclaw-'+$id+'.args.json')
    $exitFile=Join-Path $env:TEMP ('street-openclaw-'+$id+'.exit.txt')
    $runner=Join-Path $env:TEMP ('street-openclaw-'+$id+'.runner.ps1')
    try{
        [IO.File]::WriteAllText($argsFile,(@($Arguments)|ConvertTo-Json -Compress),(New-Object Text.UTF8Encoding($false)))
        $runnerCode=@'
$ErrorActionPreference='Continue'
$OpenClaw=$env:STREET_OC_RUNNER_OPENCLAW
$ArgsFile=$env:STREET_OC_RUNNER_ARGS
$OutFile=$env:STREET_OC_RUNNER_OUT
$ErrFile=$env:STREET_OC_RUNNER_ERR
$ExitFile=$env:STREET_OC_RUNNER_EXIT
$argv=@((Get-Content -LiteralPath $ArgsFile -Raw|ConvertFrom-Json)|ForEach-Object{[string]$_})
$code=1
try{
    & $OpenClaw @argv 1> $OutFile 2> $ErrFile
    if($null -eq $LASTEXITCODE){$code=0}else{$code=[int]$LASTEXITCODE}
}catch{
    [IO.File]::AppendAllText($ErrFile,$_.Exception.ToString()+[Environment]::NewLine)
    $code=1
}
[IO.File]::WriteAllText($ExitFile,[string]$code)
'@
        [IO.File]::WriteAllText($runner,$runnerCode,(New-Object Text.UTF8Encoding($false)))
        $env:STREET_OC_RUNNER_OPENCLAW=$OpenClaw
        $env:STREET_OC_RUNNER_ARGS=$argsFile
        $env:STREET_OC_RUNNER_OUT=$out
        $env:STREET_OC_RUNNER_ERR=$err
        $env:STREET_OC_RUNNER_EXIT=$exitFile
        $p=Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$runner) -PassThru -NoNewWindow
        $sw=[Diagnostics.Stopwatch]::StartNew()
        while(-not $p.WaitForExit(500)){
            if($sw.Elapsed.TotalSeconds -ge $TimeoutSeconds){
                try{& taskkill.exe /PID ([int]$p.Id) /T /F 2>&1|Out-Null}catch{}
                throw ($Label+' timed out after '+$TimeoutSeconds+' seconds.')
            }
        }
        if(-not(Test-Path -LiteralPath $exitFile -PathType Leaf)){throw ($Label+' completed without an exit-code record.')}
        $exitCode=[int]([IO.File]::ReadAllText($exitFile,[Text.Encoding]::UTF8).Trim())
        $text='';foreach($f in @($out,$err)){if(Test-Path -LiteralPath $f){$text+=[IO.File]::ReadAllText($f,[Text.Encoding]::UTF8)+[Environment]::NewLine}}
        Write-Diagnostic ($Label+' exit='+$exitCode+' elapsed='+[Math]::Round($sw.Elapsed.TotalSeconds,1)+'s') $(if($exitCode -eq 0){'PASS'}else{'WARN'})
        if($exitCode -ne 0 -and -not[string]::IsNullOrWhiteSpace($text)){Write-Diagnostic ($Label+' output: '+$text.Trim()) 'WARN'}
        return [pscustomobject]@{ExitCode=$exitCode;Output=$text;Elapsed=$sw.Elapsed}
    }finally{
        foreach($name in @('STREET_OC_RUNNER_OPENCLAW','STREET_OC_RUNNER_ARGS','STREET_OC_RUNNER_OUT','STREET_OC_RUNNER_ERR','STREET_OC_RUNNER_EXIT')){Remove-Item ('Env:'+$name) -ErrorAction SilentlyContinue}
        foreach($f in @($out,$err,$argsFile,$exitFile,$runner)){Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue}
    }
}
function Read-MaskedSecret {
    param([Parameter(Mandatory=$true)][string]$Prompt)
    $secure=Read-Host $Prompt -AsSecureString
    $ptr=[IntPtr]::Zero
    try{
        $ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
        $plain=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
        if([string]::IsNullOrWhiteSpace($plain)){throw 'API key cannot be empty.'}
        return $plain
    }finally{if($ptr -ne [IntPtr]::Zero){[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)}}
}
function Set-ProtectedStoreSecret {
    param([string]$Name,[string]$AllowedHost,[string]$Value)
    $psi=New-Object Diagnostics.ProcessStartInfo
    $psi.FileName=$CmdExe
    $psi.Arguments='/d /s /c ""'+$OpenClaw+'" secrets store set '+$Name+' --kind secret --allow-host '+$AllowedHost+' --value-file -"'
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
    $psi.RedirectStandardInput=$true;$psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
    $p=New-Object Diagnostics.Process;$p.StartInfo=$psi;[void]$p.Start()
    $p.StandardInput.Write($Value);$p.StandardInput.Close()
    $stdout=$p.StandardOutput.ReadToEnd();$stderr=$p.StandardError.ReadToEnd()
    if(-not $p.WaitForExit(120000)){try{$p.Kill()}catch{};throw ('Secret store write timed out for '+$Name)}
    if($p.ExitCode -ne 0){throw ('Secret store write failed for '+$Name+': '+($stdout+' '+$stderr).Trim())}
    Write-Diagnostic ('Protected secret stored: '+$Name) 'PASS'
}
function Get-StoredSecretNames {
    $python=Join-Path (Join-Path (Join-Path $Root 'Runtime') 'Python') 'python.exe'
    $db=Join-Path (Join-Path $State 'state') 'openclaw.sqlite'
    if(-not(Test-Path -LiteralPath $python -PathType Leaf)){throw 'Bundled Python is missing; cannot inspect protected secret names safely.'}
    if(-not(Test-Path -LiteralPath $db -PathType Leaf)){return @()}
    $helper=Join-Path $env:TEMP ('street-secret-names-'+[guid]::NewGuid().ToString('N')+'.py')
    $code=@'
import sqlite3, sys
db=sys.argv[1]
con=sqlite3.connect(db)
try:
    exists=con.execute("select 1 from sqlite_master where type='table' and name='secret_store_entries'").fetchone()
    if exists:
        for (name,) in con.execute("select name from secret_store_entries where deleted_at_ms is null order by name"):
            print(name)
finally:
    con.close()
'@
    [IO.File]::WriteAllText($helper,$code,(New-Object Text.UTF8Encoding($false)))
    try{
        $names=@(& $python $helper $db 2>$null|ForEach-Object{[string]$_})
        if($LASTEXITCODE -ne 0){throw 'Could not inspect protected secret names.'}
        Write-Diagnostic ('Protected secret names detected: '+$(if($names.Count -gt 0){$names -join ','}else{'none'})) 'PASS'
        return $names
    }finally{Remove-Item -LiteralPath $helper -Force -ErrorAction SilentlyContinue}
}


function Stop-ActualStreetRuntime {
    $nodeMarker=(Join-Path $Root 'Runtime\OpenClaw\node_modules\openclaw\openclaw.mjs')
    $ollamaExe=(Join-Path $Root 'Runtime\Ollama\ollama.exe')
    $targets=@(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue|Where-Object{
        ($_.Name -ieq 'node.exe' -and -not[string]::IsNullOrWhiteSpace([string]$_.CommandLine) -and
            ([string]$_.CommandLine).IndexOf($nodeMarker,[StringComparison]::OrdinalIgnoreCase) -ge 0 -and
            [string]$_.CommandLine -match '(?i)\bgateway\b') -or
        ($_.Name -ieq 'ollama.exe' -and -not[string]::IsNullOrWhiteSpace([string]$_.ExecutablePath) -and
            ([IO.Path]::GetFullPath([string]$_.ExecutablePath)).Equals([IO.Path]::GetFullPath($ollamaExe),[StringComparison]::OrdinalIgnoreCase))
    })
    if($targets.Count -eq 0){Write-Diagnostic 'No active Street Gateway/Ollama runtime needs to be stopped.' 'PASS';return}
    foreach($p in $targets){
        Write-Diagnostic ('Stopping Street-owned runtime PID '+$p.ProcessId+' '+$p.Name) 'INFO'
        try{& taskkill.exe /PID ([int]$p.ProcessId) /T /F 2>&1|Out-Null}catch{}
    }
    $deadline=[DateTime]::UtcNow.AddSeconds(20)
    do{
        Start-Sleep -Milliseconds 300
        $alive=@($targets|Where-Object{Get-Process -Id ([int]$_.ProcessId) -ErrorAction SilentlyContinue})
    }while($alive.Count -gt 0 -and [DateTime]::UtcNow -lt $deadline)
    if($alive.Count -gt 0){throw ('Street runtime could not be stopped: PID(s) '+(($alive|ForEach-Object{$_.ProcessId}) -join ','))}
    Write-Diagnostic 'Street-owned Gateway/Ollama runtime stopped.' 'PASS'
}

function Assert-PackageVersion {
    param([string]$Package)
    $r=& $Npm view ($Package+'@'+$Version) version 2>&1
    if($LASTEXITCODE -ne 0 -or (@($r|ForEach-Object{[string]$_}) -notcontains $Version)){throw ('Official package '+$Package+'@'+$Version+' is unavailable. '+(@($r)-join ' '))}
    Write-Diagnostic ('Official package available: '+$Package+'@'+$Version) 'PASS'
}
function Test-PluginExists {
    param([string]$Id)
    $r=Invoke-BoundedOpenClaw -Arguments @('plugins','inspect',$Id,'--json') -TimeoutSeconds 120 -Label ('inspect '+$Id)
    return ($r.ExitCode -eq 0)
}
function Ensure-PluginInstalled {
    param([string]$Id,[string]$Package)
    if(Test-PluginExists $Id){Write-Diagnostic ($Id+' already installed; reusing it.') 'PASS';return}
    $spec='npm:'+$Package+'@'+$Version
    Write-Diagnostic ('Installing '+$spec+' with declared capabilities accepted.') 'INFO'
    $install=Invoke-BoundedOpenClaw -Arguments @('plugins','install',$spec,'--pin','--force','--accept-capabilities') -TimeoutSeconds 600 -Label ('install '+$Id)
    if($install.ExitCode -ne 0){throw ('Plugin install failed for '+$Id+'.')}
    if(-not(Test-PluginExists $Id)){throw ('Plugin '+$Id+' installation returned success but inspect still cannot find it.')}
}
function Set-SecretRefInPlace {
    param([string]$Id,[string]$SecretName)
    $text=[IO.File]::ReadAllText($Config,[Text.Encoding]::UTF8)
    $j=$text|ConvertFrom-Json
    if($null -eq $j.plugins -or $null -eq $j.plugins.entries){throw ('Plugin config map is missing while configuring '+$Id+'.')}
    $prop=$j.plugins.entries.PSObject.Properties[$Id]
    if($null -eq $prop){
        $entry=[pscustomobject][ordered]@{enabled=$true;config=[pscustomobject][ordered]@{}}
        $j.plugins.entries|Add-Member -MemberType NoteProperty -Name $Id -Value $entry
    }else{$entry=$prop.Value}
    if($null -eq $entry.PSObject.Properties['enabled']){$entry|Add-Member -MemberType NoteProperty -Name enabled -Value $true}else{$entry.enabled=$true}
    if($null -eq $entry.PSObject.Properties['config']){$entry|Add-Member -MemberType NoteProperty -Name config -Value ([pscustomobject][ordered]@{})}
    if($null -eq $entry.config.PSObject.Properties['webSearch']){$entry.config|Add-Member -MemberType NoteProperty -Name webSearch -Value ([pscustomobject][ordered]@{})}
    $ref=[pscustomobject][ordered]@{source='store';provider='default';id=$SecretName}
    if($null -eq $entry.config.webSearch.PSObject.Properties['apiKey']){$entry.config.webSearch|Add-Member -MemberType NoteProperty -Name apiKey -Value $ref}else{$entry.config.webSearch.apiKey=$ref}
    $newText=($j|ConvertTo-Json -Depth 20)+[Environment]::NewLine
    $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($newText)
    $fs=New-Object IO.FileStream($Config,[IO.FileMode]::Open,[IO.FileAccess]::Write,[IO.FileShare]::Read)
    try{$fs.SetLength(0);$fs.Write($bytes,0,$bytes.Length);$fs.Flush($true)}finally{$fs.Dispose()}
    $check=[IO.File]::ReadAllText($Config,[Text.Encoding]::UTF8)|ConvertFrom-Json
    $actual=$check.plugins.entries.$Id.config.webSearch.apiKey
    if([string]$actual.source -ne 'store' -or [string]$actual.provider -ne 'default' -or [string]$actual.id -ne $SecretName){throw ('In-place SecretRef verification failed for '+$Id+'.')}
    Write-Diagnostic ($Id+' SecretRef configured in place without replacing the USB config file identity.') 'PASS'
}
function Verify-PluginLoaded {
    param([string]$Id)
    $verify=Invoke-BoundedOpenClaw -Arguments @('plugins','inspect',$Id,'--runtime','--json') -TimeoutSeconds 240 -Label ('runtime verify '+$Id)
    if($verify.ExitCode -ne 0 -or $verify.Output -notmatch '"status"\s*:\s*"loaded"'){throw ('Runtime verification failed for '+$Id+'.')}
    Write-Diagnostic ($Id+' plugin loaded at runtime.') 'PASS'
}
function Test-ProviderCredential {
    param([ValidateSet('brave','tavily')][string]$Provider,[string]$SecretName)
    $python=Join-Path (Join-Path (Join-Path $Root 'Runtime') 'Python') 'python.exe'
    $db=Join-Path (Join-Path $State 'state') 'openclaw.sqlite'
    $helper=Join-Path $env:TEMP ('street-provider-check-'+[guid]::NewGuid().ToString('N')+'.py')
    $code=@'
import json, sqlite3, sys, urllib.error, urllib.request
db,provider,secret_name=sys.argv[1],sys.argv[2],sys.argv[3]
con=sqlite3.connect(db)
try:
    row=con.execute("select value from secret_store_entries where scope_kind='team' and scope_id='' and deleted_at_ms is null and name=?",(secret_name,)).fetchone()
finally:
    con.close()
if not row:
    print("MISSING_SECRET")
    raise SystemExit(2)
key=str(row[0])
if provider=="brave":
    req=urllib.request.Request("https://api.search.brave.com/res/v1/web/search?q=OpenClaw%20provider%20verification&count=1",headers={"Accept":"application/json","X-Subscription-Token":key})
else:
    body=json.dumps({"api_key":key,"query":"OpenClaw provider verification","max_results":1}).encode("utf-8")
    req=urllib.request.Request("https://api.tavily.com/search",data=body,headers={"Content-Type":"application/json","Accept":"application/json"},method="POST")
try:
    with urllib.request.urlopen(req,timeout=30) as response:
        print("HTTP="+str(response.status))
        raise SystemExit(0 if 200 <= response.status < 300 else 3)
except urllib.error.HTTPError as error:
    print("HTTP="+str(error.code))
    raise SystemExit(3)
except Exception:
    print("NETWORK_ERROR")
    raise SystemExit(4)
'@
    [IO.File]::WriteAllText($helper,$code,(New-Object Text.UTF8Encoding($false)))
    try{
        $output=@(& $python $helper $db $Provider $SecretName 2>$null|ForEach-Object{[string]$_})
        $exit=$LASTEXITCODE
        $status=(@($output|Where-Object{$_ -match '^(HTTP=\d+|MISSING_SECRET|NETWORK_ERROR)$'})|Select-Object -Last 1)
        if($exit -ne 0){throw ($Provider+' API credential verification failed'+$(if($status){' ('+$status+')'}else{''})+'.')}
        Write-Diagnostic ($Provider+' API credential verification PASS ('+$status+').') 'PASS'
    }finally{Remove-Item -LiteralPath $helper -Force -ErrorAction SilentlyContinue}
}
function Update-PortfolioStatus {
    $parent=Split-Path -Parent $StatusPath
    if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    $status=if(Test-Path -LiteralPath $StatusPath -PathType Leaf){[IO.File]::ReadAllText($StatusPath,[Text.Encoding]::UTF8)|ConvertFrom-Json}else{[pscustomobject][ordered]@{schemaVersion=1;updatedAt='';status='READY';openClawVersion='OpenClaw '+$Version;plugins=@()}}
    $list=New-Object 'System.Collections.Generic.List[object]'
    foreach($row in @($status.plugins)){if([string]$row.id -notin @('brave','tavily')){$list.Add($row)}}
    foreach($spec in @([pscustomobject]@{id='brave';package='@openclaw/brave-plugin'},[pscustomobject]@{id='tavily';package='@openclaw/tavily-plugin'})){
        $list.Add([pscustomobject][ordered]@{id=$spec.id;package=$spec.package;bundled=$false;ready=$true;installed=$true;enabled=$true;runtimeVerified=$true;detail=('pinned '+$spec.package+'@'+$Version+'; protected key in OpenClaw shared secret store; plugin runtime loaded; API credential verified')})
    }
    $status.plugins=@($list.ToArray());$status.updatedAt=(Get-Date).ToString('o');$status.status='READY'
    $text=($status|ConvertTo-Json -Depth 12)+[Environment]::NewLine
    $tmp=$StatusPath+'.tmp'
    [IO.File]::WriteAllText($tmp,$text,(New-Object Text.UTF8Encoding($false)))
    [void]([IO.File]::ReadAllText($tmp,[Text.Encoding]::UTF8)|ConvertFrom-Json)
    [IO.File]::WriteAllText($StatusPath,$text,(New-Object Text.UTF8Encoding($false)))
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    Write-Diagnostic 'Plugin portfolio status updated for Brave and Tavily.' 'PASS'
}


try{
    Write-Diagnostic 'Street Advisory Brave + Tavily installer started.' 'INFO'
    Assert-PackageVersion '@openclaw/brave-plugin'
    Assert-PackageVersion '@openclaw/tavily-plugin'
    if($PreflightOnly){
        $ih=Invoke-BoundedOpenClaw -Arguments @('plugins','install','--help') -TimeoutSeconds 90 -Label 'plugin install capability'
        $eh=Invoke-BoundedOpenClaw -Arguments @('plugins','enable','--help') -TimeoutSeconds 90 -Label 'plugin enable capability'
        if($ih.ExitCode -ne 0 -or $ih.Output -notmatch '--accept-capabilities'){throw 'OpenClaw plugin install capability-consent flag is unavailable.'}
        if($eh.ExitCode -ne 0 -or $eh.Output -notmatch '--accept-capabilities'){throw 'OpenClaw plugin enable capability-consent flag is unavailable.'}
        Write-Diagnostic 'BRAVE/TAVILY INSTALLER PREFLIGHT PASS - no keys or plugins changed.' 'PASS'
        exit 0
    }

    Stop-ActualStreetRuntime

    $backupDir=Join-Path $State 'backups';New-Item -ItemType Directory -Path $backupDir -Force|Out-Null
    $backup=Join-Path $backupDir ('openclaw.active.pre-brave-tavily-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.json')
    Copy-Item -LiteralPath $Config -Destination $backup -Force
    Write-Diagnostic ('Config backup created: '+$backup) 'PASS'

    $stored=@(Get-StoredSecretNames)
    $brave='';$tavily=''
    try{
        if($stored -notcontains 'BRAVE_API_KEY'){
            $brave=Read-MaskedSecret 'Paste Brave Search API key'
            Set-ProtectedStoreSecret -Name 'BRAVE_API_KEY' -AllowedHost 'api.search.brave.com' -Value $brave
            $brave=''
        }else{Write-Diagnostic 'BRAVE_API_KEY already stored; no re-entry needed.' 'PASS'}
        if($stored -notcontains 'TAVILY_API_KEY'){
            $tavily=Read-MaskedSecret 'Paste Tavily API key'
            Set-ProtectedStoreSecret -Name 'TAVILY_API_KEY' -AllowedHost 'api.tavily.com' -Value $tavily
            $tavily=''
        }else{Write-Diagnostic 'TAVILY_API_KEY already stored; no re-entry needed.' 'PASS'}

        Ensure-PluginInstalled -Id 'brave' -Package '@openclaw/brave-plugin'
        Set-SecretRefInPlace -Id 'brave' -SecretName 'BRAVE_API_KEY'
        Verify-PluginLoaded -Id 'brave'

        Ensure-PluginInstalled -Id 'tavily' -Package '@openclaw/tavily-plugin'
        Set-SecretRefInPlace -Id 'tavily' -SecretName 'TAVILY_API_KEY'
        Verify-PluginLoaded -Id 'tavily'

        Test-ProviderCredential -Provider 'brave' -SecretName 'BRAVE_API_KEY'
        Test-ProviderCredential -Provider 'tavily' -SecretName 'TAVILY_API_KEY'
        Update-PortfolioStatus
        Write-Diagnostic 'BRAVE + TAVILY INSTALLATION PASS' 'PASS'
        Write-Host ''
        Write-Host ('Success. Diagnostic log: '+$LatestLog) -ForegroundColor Green
        exit 0
    }finally{$brave='';$tavily=''}
}catch{
    $msg=$_.Exception.Message
    Write-Diagnostic $msg 'FAIL'
    Write-Host ''
    Write-Host 'BRAVE + TAVILY INSTALLATION FAILED' -ForegroundColor Red
    Write-Host ('A redacted copyable diagnostic was saved to: '+$LatestLog) -ForegroundColor Yellow
    Write-Host (Protect-DiagnosticText $msg) -ForegroundColor Red
    exit 1
}

