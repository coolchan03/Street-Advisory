[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Root)

$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($Root).TrimEnd('\')
$statusPath=Join-Path $root 'StreetAdvisoryData\openclaw-plugins\PLUGIN-PORTFOLIO-LATEST.json'
$openclaw=Join-Path $root 'Runtime\OpenClaw\openclaw.cmd'
$nodeDir=Join-Path $root 'Runtime\Node'
$state=Join-Path $root 'OpenClawState'
$activeConfig=Join-Path $state 'openclaw.active.json'
$legacyConfig=Join-Path $state 'openclaw.json'
$config=if(Test-Path -LiteralPath $activeConfig -PathType Leaf){$activeConfig}else{$legacyConfig}
$required=@('browser','web-readability','memory-wiki')

if(-not(Test-Path -LiteralPath $statusPath -PathType Leaf)){throw 'Plugin portfolio status is missing.'}
if(-not(Test-Path -LiteralPath $openclaw -PathType Leaf)){throw 'Portable OpenClaw command is missing.'}
if(-not(Test-Path -LiteralPath $config -PathType Leaf)){throw 'Portable OpenClaw config is missing.'}

$status=[IO.File]::ReadAllText($statusPath,[Text.Encoding]::UTF8)|ConvertFrom-Json
foreach($id in $required){
    $row=@($status.plugins|Where-Object{[string]$_.id -eq $id})|Select-Object -First 1
    if($null -eq $row){throw ('Required plugin not present in portfolio status: '+$id)}
    if(-not[bool]$row.ready -or -not[bool]$row.runtimeVerified){throw ('Required plugin is not ready/runtime-verified: '+$id)}
}

$env:OPENCLAW_HOME=$state
$env:OPENCLAW_STATE_DIR=$state
$env:OPENCLAW_CONFIG_PATH=$config
$env:Path=$nodeDir+';'+$env:Path

$out=Join-Path ([IO.Path]::GetTempPath()) ('street-plugin-check-'+[guid]::NewGuid().ToString('N')+'.out.txt')
$err=Join-Path ([IO.Path]::GetTempPath()) ('street-plugin-check-'+[guid]::NewGuid().ToString('N')+'.err.txt')
try{
    $p=Start-Process -FilePath $openclaw -ArgumentList 'plugins list --json' -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError $err
    $null=$p.Handle
    $clock=[Diagnostics.Stopwatch]::StartNew()
    while(-not $p.WaitForExit(1000)){
        if($clock.Elapsed.TotalSeconds -ge 300){
            try{& taskkill.exe /PID ([int]$p.Id) /T /F 2>&1|Out-Null}catch{}
            throw 'openclaw plugins list exceeded 5 minutes.'
        }
    }
    $text=''
    foreach($f in @($out,$err)){if(Test-Path -LiteralPath $f){$text+=[IO.File]::ReadAllText($f)}}
    if([int]$p.ExitCode -ne 0){throw ('openclaw plugins list failed with exit '+[string]$p.ExitCode)}
    foreach($id in $required){if($text -notmatch ('(?i)'+[regex]::Escape($id))){throw ('OpenClaw live plugin list did not include '+$id)}}
    $optional=@('exa','brave','tavily','firecrawl')|Where-Object{$text -match ('(?i)'+[regex]::Escape($_))}
    Write-Host ('PLUGIN_READINESS_PASS required='+($required -join ',')+' optional='+$(if(@($optional).Count){$optional -join ','}else{'none'})) -ForegroundColor Green
    exit 0
}finally{
    foreach($f in @($out,$err)){Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue}
}
