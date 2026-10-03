[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$SourceRoot,
    [Parameter(Mandatory=$true)][string]$PythonExe,
    [switch]$InstallTzdata
)
$ErrorActionPreference='Stop'
$ExpectedCommit='374939b888c8644b408b793fe42d584454631cec'
$ExpectedTzdata='2026.4'
$SourceRoot=[IO.Path]::GetFullPath($SourceRoot)
$PythonExe=[IO.Path]::GetFullPath($PythonExe)
if(-not(Test-Path -LiteralPath $SourceRoot -PathType Container)){throw ('SearXNG source root not found: '+$SourceRoot)}
if(-not(Test-Path -LiteralPath $PythonExe -PathType Leaf)){throw ('Python executable not found: '+$PythonExe)}
$gitDir=Join-Path $SourceRoot '.git'
if(Test-Path -LiteralPath $gitDir){
    $head=(& git -C $SourceRoot rev-parse HEAD 2>$null).Trim()
    if($LASTEXITCODE -ne 0 -or $head -cne $ExpectedCommit){throw ('Unexpected SearXNG commit: '+$head)}
}
$valkey=Join-Path $SourceRoot 'searx\valkeydb.py'
if(-not(Test-Path -LiteralPath $valkey -PathType Leaf)){throw ('Missing SearXNG valkey module: '+$valkey)}
$enc=New-Object Text.UTF8Encoding($false)
$text=[IO.File]::ReadAllText($valkey,[Text.Encoding]::UTF8)
$nl=[Environment]::NewLine
if($text -notmatch 'except ImportError:\s+# Windows portable runtime'){
    $oldImport=('import os'+$nl+'import pwd'+$nl+'import logging')
    $newImport=('import os'+$nl+'try:'+$nl+'    import pwd'+$nl+'except ImportError:  # Windows portable runtime'+$nl+'    pwd = None'+$nl+'import logging')
    if($text.IndexOf($oldImport,[StringComparison]::Ordinal) -lt 0){throw 'Pinned valkeydb.py import block no longer matches expected upstream text.'}
    $text=$text.Replace($oldImport,$newImport)
}
if($text -notmatch "if pwd is not None and hasattr\(os, 'getuid'\)"){
    $oldLog=('_pw = pwd.getpwuid(os.getuid())'+$nl+'        logger.exception("[%s (%s)] can''t connect valkey DB ...", _pw.pw_name, _pw.pw_uid)')
    $newLog=('if pwd is not None and hasattr(os, ''getuid''):'+$nl+'            _pw = pwd.getpwuid(os.getuid())'+$nl+'            logger.exception("[%s (%s)] can''t connect valkey DB ...", _pw.pw_name, _pw.pw_uid)'+$nl+'        else:'+$nl+'            logger.exception("can''t connect valkey DB ...")')
    if($text.IndexOf($oldLog,[StringComparison]::Ordinal) -lt 0){throw 'Pinned valkeydb.py exception block no longer matches expected upstream text.'}
    $text=$text.Replace($oldLog,$newLog)
}
[IO.File]::WriteAllText($valkey,$text,$enc)
& $PythonExe -c "import tzdata; print(tzdata.__version__)" 2>$null
$tzOk=($LASTEXITCODE -eq 0)
if(-not $tzOk -and $InstallTzdata){
    & $PythonExe -m pip install ('tzdata=='+$ExpectedTzdata)
    if($LASTEXITCODE -ne 0){throw 'tzdata installation failed.'}
    & $PythonExe -c "import tzdata; print(tzdata.__version__)"
    $tzOk=($LASTEXITCODE -eq 0)
}
if(-not $tzOk){throw ('tzdata is required. Re-run with -InstallTzdata or install tzdata=='+$ExpectedTzdata+' into the portable SearXNG Python runtime.')}
$actualTz=(& $PythonExe -c "import tzdata; print(tzdata.__version__)").Trim()
if($actualTz -cne $ExpectedTzdata){Write-Warning ('Current recovered runtime used tzdata '+$ExpectedTzdata+'; found '+$actualTz+'. Verify before resealing.')}
$verify=[IO.File]::ReadAllText($valkey,[Text.Encoding]::UTF8)
if($verify -notmatch 'except ImportError:\s+# Windows portable runtime' -or $verify -notmatch "if pwd is not None and hasattr\(os, 'getuid'\)"){throw 'Windows valkey compatibility patch did not verify.'}
Write-Host ('SEARXNG_WINDOWS_COMPAT_PASS | commit='+$ExpectedCommit+' | tzdata='+$actualTz) -ForegroundColor Green