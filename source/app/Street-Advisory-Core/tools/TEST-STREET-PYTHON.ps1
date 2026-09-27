[CmdletBinding()]
param([string]$JsonReportPath='',[string]$FileNamesCsv='',[switch]$NoPause)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','HostAdapter','ControllerLock','PortableSession','TestEvidence')){. (Join-Path $PackRoot ('lib/'+$name+'.ps1'))}
$python=Get-StreetPythonCommand
$helper=Join-Path $PSScriptRoot 'RUN-STREET-PYTHON-REGRESSION-CHILD.ps1'
$moduleRunner=Join-Path $PSScriptRoot 'street_regression_runner.py'
if(-not(Test-Path -LiteralPath $helper -PathType Leaf)){throw ('Python regression helper is missing: '+$helper)}
if(-not(Test-Path -LiteralPath $moduleRunner -PathType Leaf)){throw ('Python module regression runner is missing: '+$moduleRunner)}
$evidenceParent=Join-Path (Get-StreetAdvisoryHome) 'dashboard/python-tests'
function Remove-StreetOldPythonRegressionEvidence {
    param([Parameter(Mandatory=$true)][string]$Parent,[int]$KeepNewest=5)
    if($KeepNewest -lt 1){throw 'Python regression evidence retention must keep at least one prior run.'}
    if(-not(Test-Path -LiteralPath $Parent -PathType Container)){return}
    $candidates=@(Get-ChildItem -LiteralPath $Parent -Directory -Force -ErrorAction Stop|Where-Object{$_.Name -match '^[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$'}|Sort-Object Name -Descending)
    foreach($item in @($candidates|Select-Object -Skip $KeepNewest)){
        if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Refusing Python regression evidence cleanup through a reparse point: '+$item.FullName)}
        [void](Assert-StreetPathWithinRoot -Root $Parent -Path $item.FullName -Description 'Python regression evidence cleanup')
        [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $Parent -Target $item.FullName -Description 'Python regression evidence cleanup')
        Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
    }
}
if(-not(Test-Path -LiteralPath $evidenceParent -PathType Container)){New-Item -ItemType Directory -Path $evidenceParent -Force|Out-Null}
Remove-StreetOldPythonRegressionEvidence -Parent $evidenceParent -KeepNewest 5
$root=Join-Path $evidenceParent ((Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -ItemType Directory -Path $root -Force|Out-Null
$rows=New-Object 'System.Collections.Generic.List[object]'
$allPython=@(Get-ChildItem -LiteralPath (Join-Path $PackRoot 'tests') -Filter '*.py' -File|Sort-Object Name)
$allFiles=@($allPython|Where-Object{$_.Name -match '^test_[A-Za-z0-9_.-]+\.py$' -or $_.Name -match '^v[A-Za-z0-9_.-]+\.py$'})
$supportFiles=@($allPython|Where-Object{$_.Name -in @('conftest.py','_regression_bundle_loader.py')})
$unknown=@($allPython|Where-Object{$_.Name -notin @($supportFiles|ForEach-Object{$_.Name}) -and $_.Name -notin @($allFiles|ForEach-Object{$_.Name})})
if($unknown.Count -gt 0){throw ('Unclassified packaged Python regression file(s): '+(@($unknown|ForEach-Object{$_.Name}) -join ', '))}
if($allFiles.Count -eq 0){throw 'No packaged Python regression tests were found.'}
$regressionIndexPath=Join-Path (Join-Path $PackRoot 'tests') 'regression-index.json'
$regressionAliases=@{}
$portableInstalledSuites=@()
$sourceReleaseSuites=@()
if(Test-Path -LiteralPath $regressionIndexPath -PathType Leaf){
    $indexObject=Read-StreetJsonBounded -Path $regressionIndexPath -MaximumBytes 1048576 -Description 'Python regression alias index'
    if($null -ne $indexObject -and $null -ne $indexObject.PSObject.Properties['aliases']){
        foreach($property in @($indexObject.aliases.PSObject.Properties)){$regressionAliases[[string]$property.Name]=$property.Value}
    }
    if($null -ne $indexObject -and $null -ne $indexObject.PSObject.Properties['portableInstalledSuites']){
        $portableInstalledSuites=@($indexObject.portableInstalledSuites|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})
    }
    if($null -ne $indexObject -and $null -ne $indexObject.PSObject.Properties['sourceReleaseSuites']){
        $sourceReleaseSuites=@($indexObject.sourceReleaseSuites|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})
    }
}
$portableManifestPath=Join-Path (Split-Path -Parent $PackRoot) 'portable-runtime.json'
$portableInstalledMode=(Test-Path -LiteralPath $portableManifestPath -PathType Leaf)
$requested=@()
$files=@()
if(-not [string]::IsNullOrWhiteSpace($FileNamesCsv)){
    $requested=@($FileNamesCsv -split '[;,]'|ForEach-Object{([string]$_).Trim()}|Where-Object{$_})
    if($requested.Count -ne @($requested|Select-Object -Unique).Count){throw 'Python regression subset contains duplicate file names.'}
    foreach($name in $requested){
        if([IO.Path]::GetFileName($name) -cne $name -or $name -notmatch '^[A-Za-z0-9_.-]+\.py$'){throw ('Invalid Python regression file name: '+$name)}
        $direct=@($allFiles|Where-Object{$_.Name -ceq $name}|Select-Object -First 1)
        if($direct.Count -gt 0){
            $files+=,[pscustomobject]@{Name=$name;File=$direct[0];SourceSelector=''}
            continue
        }
        if($regressionAliases.ContainsKey($name)){
            $alias=$regressionAliases[$name]
            $targetName=[string]$alias.file
            $selector=[string]$alias.selector
            $target=@($allFiles|Where-Object{$_.Name -ceq $targetName}|Select-Object -First 1)
            if($target.Count -ne 1){throw ('Regression alias target is not packaged: '+$name+' -> '+$targetName)}
            $files+=,[pscustomobject]@{Name=$name;File=$target[0];SourceSelector=$selector}
            continue
        }
        throw ('Requested Python regression file(s) are not packaged: '+$name+' (no stable regression alias exists)')
    }
}elseif($portableInstalledMode){
    if($portableInstalledSuites.Count -eq 0){throw 'Installed portable Python regression index does not define portableInstalledSuites.'}
    if($portableInstalledSuites.Count -ne @($portableInstalledSuites|Select-Object -Unique).Count){throw 'Installed portable Python regression suite list contains duplicate file names.'}
    foreach($name in $portableInstalledSuites){
        if([IO.Path]::GetFileName($name) -cne $name -or $name -notmatch '^[A-Za-z0-9_.-]+\.py$'){throw ('Invalid installed-portable Python regression file name: '+$name)}
        $target=@($allFiles|Where-Object{$_.Name -ceq $name}|Select-Object -First 1)
        if($target.Count -ne 1){throw ('Installed-portable Python regression file is not packaged: '+$name)}
        $files+=,[pscustomobject]@{Name=$name;File=$target[0];SourceSelector=''}
    }
}elseif($sourceReleaseSuites.Count -gt 0){
    if($sourceReleaseSuites.Count -ne @($sourceReleaseSuites|Select-Object -Unique).Count){throw 'Source release Python regression suite list contains duplicate file names.'}
    foreach($name in $sourceReleaseSuites){
        if([IO.Path]::GetFileName($name) -cne $name -or $name -notmatch '^[A-Za-z0-9_.-]+\.py$'){throw ('Invalid source-release Python regression file name: '+$name)}
        $target=@($allFiles|Where-Object{$_.Name -ceq $name}|Select-Object -First 1)
        if($target.Count -ne 1){throw ('Source-release Python regression file is not packaged: '+$name)}
        $files+=,[pscustomobject]@{Name=$name;File=$target[0];SourceSelector=''}
    }
}else{
    $files=@($allFiles|ForEach-Object{[pscustomobject]@{Name=$_.Name;File=$_;SourceSelector=''}})
}
function Get-StreetPythonDiagnosticExcerpt {
    param([AllowEmptyString()][string]$Text='',[int]$MaximumCharacters=360)
    $value=([string]$Text -replace '\s+',' ').Trim()
    if($value.Length -gt $MaximumCharacters){$value=$value.Substring(0,$MaximumCharacters)+'...'}
    return $value
}
foreach($fileRecord in $files){
    $file=$fileRecord.File
    $displayName=[string]$fileRecord.Name
    $sourceSelector=[string]$fileRecord.SourceSelector
    $evidenceBase=([IO.Path]::GetFileNameWithoutExtension($displayName) -replace '[^A-Za-z0-9_.-]','_')
    $proc=$null;$identity=$null;$status='FAIL';$detail='';$cases=0;$skipped=0
    $stdout=Join-Path $root ($evidenceBase+'.stdout.txt');$stderr=Join-Path $root ($evidenceBase+'.stderr.txt')
    $requestPath=Join-Path $root ($evidenceBase+'.request.json');$resultPath=Join-Path $root ($evidenceBase+'.result.json')
    try{
        $requestId=[guid]::NewGuid().ToString('N')
        $runnerMode=if($file.Name -like 'test_*.py'){'module-tests'}else{'standalone'}
        $request=[pscustomobject]@{schemaVersion=3;requestId=$requestId;pythonPath=[string]$python.Path;prefix=@($python.Prefix|ForEach-Object{[string]$_});testPath=[string]$file.FullName;sourceSelector=$sourceSelector;runnerMode=$runnerMode;runnerPath=[string]$moduleRunner;stdoutPath=$stdout;stderrPath=$stderr}
        Write-StreetJsonAtomic -Path $requestPath -Object $request -Depth 6
        $proc=Start-StreetPowerShellFile -ScriptPath $helper -Arguments @('-RequestPath',$requestPath,'-ResultPath',$resultPath) -WorkingDirectory $PackRoot -Hidden
        $identity=[pscustomobject]@{pid=$proc.Id;startTicks=$proc.StartTime.ToUniversalTime().Ticks}
        if(-not $proc.WaitForExit(120000)){
            Stop-StreetPortableOwnedProcess -Record $identity
            throw 'Regression exceeded its 120-second deadline; only the owned helper/Python process tree was stopped.'
        }
        if(-not(Test-Path -LiteralPath $resultPath -PathType Leaf)){throw ('Python regression helper exited without structured result. Interpreter='+[string]$python.Path)}
        $child=(Read-StreetBoundedTestLog -Path $resultPath -MaximumBytes 65536)|ConvertFrom-Json -ErrorAction Stop
        $exitCode=Assert-StreetPythonChildResult -Result $child -ExpectedRequestId $requestId -ExpectedTestPath ([string]$file.FullName) -ExpectedPythonPath ([string]$python.Path)
        $stdoutText=Read-StreetBoundedTestLog -Path $stdout
        $stderrText=Read-StreetBoundedTestLog -Path $stderr
        $output=$stdoutText+[Environment]::NewLine+$stderrText
        if($exitCode -ne 0){
            $stderrExcerpt=Get-StreetPythonDiagnosticExcerpt -Text $stderrText
            $launchExcerpt=Get-StreetPythonDiagnosticExcerpt -Text ([string]$child.launchError)
            $diagnostic=if(-not[string]::IsNullOrWhiteSpace($stderrExcerpt)){$stderrExcerpt}elseif(-not[string]::IsNullOrWhiteSpace($launchExcerpt)){$launchExcerpt}else{'no stderr text'}
            throw ('Regression exited '+[string]$exitCode+'. Interpreter='+[string]$python.Path+'; stderrExcerpt='+$diagnostic+'; raw='+$stderr)
        }
        $executed=Get-StreetPythonExecutedEvidence -Output $output -ExitCode $exitCode
        $cases=[int]$executed.ObservedChecks;$skipped=[int]$executed.SkippedChecks
        $status=[string]$executed.Status
        $detail='Observed checks='+$cases+'; skipped checks='+$skipped+'. Counts include source guards; these are not live model scenarios.'
    }catch{$status='FAIL';$detail=$_.Exception.Message}
    finally{
        if($null -ne $proc){
            if(-not $proc.HasExited){try{Stop-StreetPortableOwnedProcess -Record $identity}catch{$status='FAIL';$detail+=' Cleanup failed: '+$_.Exception.Message}}
            $proc.Dispose()
        }
    }
    $rows.Add([pscustomobject]@{name=$displayName;packagedFile=$file.Name;sourceSelector=$sourceSelector;runnerMode=$runnerMode;status=$status;detail=$detail;observedChecks=$cases;skippedChecks=$skipped;stdoutPath=$stdout;stderrPath=$stderr;resultPath=$resultPath})
    Write-Host ('['+$status+'] '+$displayName+' :: '+$detail)
}
$passed=@($rows|Where-Object status -eq 'PASS').Count;$warned=@($rows|Where-Object status -eq 'WARN').Count;$failed=@($rows|Where-Object status -eq 'FAIL').Count
$moduleSuiteCount=@($files|Where-Object{$_.File.Name -like 'test_*.py'}).Count
$standaloneSuiteCount=@($files|Where-Object{$_.File.Name -like 'v*.py'}).Count
$supportFileCount=$supportFiles.Count
$classifiedFileCount=$files.Count
$reportScope=if($requested.Count -gt 0){'PYTHON_FILE_SUITES_SUBSET'}elseif($portableInstalledMode){'PYTHON_PORTABLE_INSTALLED_SUITES'}elseif($sourceReleaseSuites.Count -gt 0){'PYTHON_SOURCE_RELEASE_SUITES'}else{'PYTHON_FILE_SUITES'}
$report=[pscustomobject]@{schemaVersion=3;releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version;scope=$reportScope;interpreter=[string]$python.Path;moduleSuiteCount=$moduleSuiteCount;standaloneSuiteCount=$standaloneSuiteCount;supportFileCount=$supportFileCount;classifiedFileCount=$classifiedFileCount;packagedExecutableSuiteCount=$allFiles.Count;passCount=$passed;warnCount=$warned;failCount=$failed;results=@($rows|ForEach-Object{$_});liveChecks='NOT_TESTED'}
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path $root 'SUMMARY.json'}
Write-StreetJsonAtomic -Path $JsonReportPath -Object $report -Depth 12
Write-Host ('SUMMARY: PASS='+$passed+' WARN='+$warned+' FAIL='+$failed)
Write-Host ('Interpreter: '+[string]$python.Path)
Write-Host ('Report: '+$JsonReportPath)
if(-not $NoPause){[void](Read-Host 'Press Enter')}
if($failed -gt 0){exit 1};exit 0
