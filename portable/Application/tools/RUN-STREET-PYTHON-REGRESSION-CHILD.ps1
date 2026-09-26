[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$RequestPath,
    [Parameter(Mandatory=$true)][string]$ResultPath
)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('PathCompat','AtomicFiles')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
$request=$null;$exitCode=125;$launchError='';$stdoutText='';$stderrText='';$nativeStdout='';$nativeStderr=''
$testsRoot=Join-Path $PackRoot 'tests'
$expectedRunnerPath=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'street_regression_runner.py'))
try{
    if(-not(Test-Path -LiteralPath $RequestPath -PathType Leaf)){throw ('Python regression request is missing: '+$RequestPath)}
    $request=Read-StreetJsonBounded -Path $RequestPath -MaximumBytes 65536 -Description 'Python regression request'
    if($null -eq $request.PSObject.Properties['schemaVersion'] -or [int]$request.schemaVersion -ne 3){throw 'Python test request schemaVersion=3 is required.'}
    if($null -eq $request.PSObject.Properties['requestId'] -or [string]$request.requestId -notmatch '^[a-f0-9]{32}$'){throw 'Python test request has no valid requestId.'}
    $PythonPath=[string]$request.pythonPath
    $testPath=[string]$request.testPath
    $stdoutPath=[string]$request.stdoutPath
    $stderrPath=[string]$request.stderrPath
    $runnerMode=[string]$request.runnerMode
    $runnerPath=[string]$request.runnerPath
    $sourceSelector=if($null -ne $request.PSObject.Properties['sourceSelector']){[string]$request.sourceSelector}else{''}
    if($sourceSelector -notmatch '^[A-Za-z0-9_.-]*$'){throw ('Python regression sourceSelector is invalid: '+$sourceSelector)}
    $requestFull=[IO.Path]::GetFullPath($RequestPath)
    $evidenceRoot=[IO.Path]::GetFullPath((Split-Path -Parent $requestFull))
    $testPath=[IO.Path]::GetFullPath($testPath)
    $stdoutPath=[IO.Path]::GetFullPath($stdoutPath)
    $stderrPath=[IO.Path]::GetFullPath($stderrPath)
    $resultFull=[IO.Path]::GetFullPath($ResultPath)
    try{[void](Assert-StreetPathWithinRoot -Root $testsRoot -Path $testPath -Description 'Python regression test path')}catch{throw ('PYTHON_REGRESSION_TEST_PATH_OUTSIDE_PACKAGE: '+$_.Exception.Message)}
    if([IO.Path]::GetFileName($testPath) -notmatch '^(?:test_|v)[A-Za-z0-9_.-]+\.py$'){throw ('PYTHON_REGRESSION_TEST_IDENTITY_INVALID: '+$testPath)}
    try{[void](Assert-StreetPathWithinRoot -Root $evidenceRoot -Path $stdoutPath -Description 'Python regression stdout path')}catch{throw ('PYTHON_REGRESSION_EVIDENCE_PATH_OUTSIDE_REQUEST_ROOT: '+$_.Exception.Message)}
    try{[void](Assert-StreetPathWithinRoot -Root $evidenceRoot -Path $stderrPath -Description 'Python regression stderr path')}catch{throw ('PYTHON_REGRESSION_EVIDENCE_PATH_OUTSIDE_REQUEST_ROOT: '+$_.Exception.Message)}
    try{[void](Assert-StreetPathWithinRoot -Root $evidenceRoot -Path $ResultPath -Description 'Python regression result path')}catch{throw ('PYTHON_REGRESSION_EVIDENCE_PATH_OUTSIDE_REQUEST_ROOT: '+$_.Exception.Message)}
    [void](Assert-StreetNoReparsePointAncestors -Path $evidenceRoot -Description 'Python regression evidence root')
    if($runnerMode -notin @('module-tests','standalone')){throw ('Python regression request has invalid runnerMode: '+$runnerMode)}
    if($runnerMode -eq 'module-tests'){
        if([string]::IsNullOrWhiteSpace($runnerPath) -or -not(Test-Path -LiteralPath $runnerPath -PathType Leaf)){throw ('Python module regression runner is missing: '+$runnerPath)}
        $runnerPath=[IO.Path]::GetFullPath($runnerPath)
        if($runnerPath -cne $expectedRunnerPath){throw ('PYTHON_REGRESSION_RUNNER_PATH_MISMATCH: expected '+$expectedRunnerPath+' but received '+$runnerPath)}
    }
    if([string]::IsNullOrWhiteSpace($PythonPath) -or -not(Test-Path -LiteralPath $PythonPath -PathType Leaf)){throw ('Python interpreter is missing: '+$PythonPath)}
    if([string]::IsNullOrWhiteSpace($testPath) -or -not(Test-Path -LiteralPath $testPath -PathType Leaf)){throw ('Python regression file is missing: '+$testPath)}
    $pythonArguments=@()
    foreach($arg in @($request.prefix)){if(-not[string]::IsNullOrWhiteSpace([string]$arg)){$pythonArguments+=([string]$arg)}}
    if($runnerMode -eq 'module-tests'){
        $pythonArguments+=@('-B',$runnerPath,'--test-file',$testPath)
        if(-not[string]::IsNullOrWhiteSpace($sourceSelector)){$pythonArguments+=@('--source-selector',$sourceSelector)}
    }else{$pythonArguments+=@('-B',$testPath)}
    $nativeStdout=$stdoutPath+'.native';$nativeStderr=$stderrPath+'.native'
    Remove-Item -LiteralPath $nativeStdout,$nativeStderr -Force -ErrorAction SilentlyContinue
    $previousErrorAction=$ErrorActionPreference
    try{
        $ErrorActionPreference='Continue'
        $env:PYTHONIOENCODING='utf-8'
        $env:PYTHONDONTWRITEBYTECODE='1'
        [Console]::OutputEncoding=New-Object System.Text.UTF8Encoding($false)
        $global:LASTEXITCODE=$null
        & $PythonPath @pythonArguments 1> $nativeStdout 2> $nativeStderr
        $exitCode=if($null -eq $LASTEXITCODE){125}else{[int]$LASTEXITCODE}
    }finally{$ErrorActionPreference=$previousErrorAction}
    if(Test-Path -LiteralPath $nativeStdout -PathType Leaf){$stdoutText=Read-StreetUtf8TextBounded -Path $nativeStdout -MaximumBytes 16777216 -Description 'Python regression native stdout'}
    if(Test-Path -LiteralPath $nativeStderr -PathType Leaf){$stderrText=Read-StreetUtf8TextBounded -Path $nativeStderr -MaximumBytes 16777216 -Description 'Python regression native stderr'}
    Write-StreetUtf8NoBom -Path $stdoutPath -Text ([string]$stdoutText)
    Write-StreetUtf8NoBom -Path $stderrPath -Text ([string]$stderrText)
}catch{
    $launchError=$_.Exception.Message
    if($null -ne $request){
        try{if(-not[string]::IsNullOrWhiteSpace([string]$request.stdoutPath)){Write-StreetUtf8NoBom -Path ([string]$request.stdoutPath) -Text ([string]$stdoutText)}}catch{}
        try{if(-not[string]::IsNullOrWhiteSpace([string]$request.stderrPath)){Write-StreetUtf8NoBom -Path ([string]$request.stderrPath) -Text (([string]$stderrText)+$(if([string]::IsNullOrWhiteSpace([string]$stderrText)){''}else{[Environment]::NewLine})+$launchError)}}catch{}
    }
    $exitCode=125
}finally{
    if(-not[string]::IsNullOrWhiteSpace($nativeStdout) -or -not[string]::IsNullOrWhiteSpace($nativeStderr)){
        Remove-Item -LiteralPath $nativeStdout,$nativeStderr -Force -ErrorAction SilentlyContinue
    }
}
$result=[pscustomobject]@{schemaVersion=2;requestId=$(if($null -ne $request){[string]$request.requestId}else{''});exitCode=[int]$exitCode;launchError=[string]$launchError;pythonPath=$(if($null -ne $request){[string]$request.pythonPath}else{''});testPath=$(if($null -ne $request){[string]$request.testPath}else{''});runnerMode=$(if($null -ne $request){[string]$request.runnerMode}else{''});sourceSelector=$(if($null -ne $request -and $null -ne $request.PSObject.Properties['sourceSelector']){[string]$request.sourceSelector}else{''})}
Write-StreetJsonAtomic -Path $ResultPath -Object $result -Depth 6
exit 0
