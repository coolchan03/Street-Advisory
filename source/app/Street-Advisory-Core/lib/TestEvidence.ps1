# Test evidence is untrusted until tied to the current request and executable.
# This library has no runtime/model/network side effects.
function Read-StreetBoundedTestLog {
    param([Parameter(Mandatory=$true)][string]$Path,[long]$MaximumBytes=10485760)
    $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Invalid test-log file: '+$Path)}
    if($item.Length -gt $MaximumBytes){throw ('Test log exceeds its byte limit: '+$Path)}
    return [IO.File]::ReadAllText($item.FullName,[Text.Encoding]::UTF8)
}

function Assert-StreetPythonChildResult {
    param(
        [Parameter(Mandatory=$true)]$Result,
        [Parameter(Mandatory=$true)][string]$ExpectedRequestId,
        [Parameter(Mandatory=$true)][string]$ExpectedTestPath,
        [Parameter(Mandatory=$true)][string]$ExpectedPythonPath
    )
    foreach($key in @('schemaVersion','requestId','exitCode','launchError','pythonPath','testPath')){
        if($null -eq $Result.PSObject.Properties[$key] -or $null -eq $Result.$key){throw ('INVALID_CHILD_EVIDENCE: missing '+$key)}
    }
    if($Result.schemaVersion -isnot [int] -and $Result.schemaVersion -isnot [long]){throw 'INVALID_CHILD_EVIDENCE: schemaVersion is not an integer'}
    if([long]$Result.schemaVersion -ne 2){throw 'INVALID_CHILD_EVIDENCE: unsupported schemaVersion'}
    if($ExpectedRequestId -notmatch '^[a-f0-9]{32}$' -or $Result.requestId -isnot [string] -or $Result.requestId -cne $ExpectedRequestId){throw 'INVALID_CHILD_EVIDENCE: stale or different request'}
    if($Result.exitCode -isnot [int] -and $Result.exitCode -isnot [long]){throw 'EXIT_CODE_UNAVAILABLE: child exitCode is missing or not an integer'}
    if([long]$Result.exitCode -lt [int]::MinValue -or [long]$Result.exitCode -gt [int]::MaxValue){throw 'INVALID_CHILD_EVIDENCE: exitCode outside Int32 range'}
    $comparison=if([IO.Path]::DirectorySeparatorChar -eq '\'){[StringComparison]::OrdinalIgnoreCase}else{[StringComparison]::Ordinal}
    foreach($pair in @(@('testPath',$ExpectedTestPath),@('pythonPath',$ExpectedPythonPath))){
        $key=[string]$pair[0]
        if($Result.$key -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$Result.$key)){throw ('INVALID_CHILD_EVIDENCE: blank '+$key)}
        if(-not [IO.Path]::GetFullPath([string]$Result.$key).Equals([IO.Path]::GetFullPath([string]$pair[1]),$comparison)){throw ('INVALID_CHILD_EVIDENCE: different '+$key)}
    }
    if($Result.launchError -isnot [string]){throw 'INVALID_CHILD_EVIDENCE: launchError is not text'}
    if(-not [string]::IsNullOrWhiteSpace([string]$Result.launchError)){throw ('CHILD_LAUNCH_ERROR: '+[string]$Result.launchError)}
    return [int]$Result.exitCode
}

function Get-StreetPythonExecutedEvidence {
    param([Parameter(Mandatory=$true)][AllowEmptyString()][string]$Output,[int]$ExitCode)
    if($ExitCode -ne 0){throw ('Python regression exited '+[string]$ExitCode)}
    $unit=[regex]::Match($Output,'(?m)^Ran\s+(\d+)\s+tests?\s+in\s+[0-9.]+s\s*\r?$')
    $summary=[regex]::Match($Output,'(?m)^(?:FINAL\s+)?SUMMARY:\s*PASS=(\d+)\s+FAIL=(\d+)\s*\r?$')
    $cases=0;$skipped=0
    if($unit.Success){
        $cases=[int]$unit.Groups[1].Value
        $ok=[regex]::Match($Output,'(?m)^OK(?:\s*\(skipped=(\d+)\))?\s*\r?$')
        if(-not $ok.Success -or $Output -match '(?m)^FAILED\s*\('){throw 'Regression summary is not successful despite zero process exit'}
        if($ok.Groups[1].Success){$skipped=[int]$ok.Groups[1].Value}
    }elseif($summary.Success){
        $passed=[int]$summary.Groups[1].Value;$failed=[int]$summary.Groups[2].Value
        $summarySkipped=[regex]::Match($Output,'(?m)^SKIPPED:\s*(\d+)\s*?$')
        if($summarySkipped.Success){$skipped=[int]$summarySkipped.Groups[1].Value}
        $cases=$passed+$failed+$skipped
        if($failed -gt 0){throw 'Regression declared failures despite zero process exit'}
    }else{throw 'MISSING_EXECUTION_EVIDENCE: zero exit alone does not prove any tests ran'}
    if($cases -lt 1 -or $skipped -ge $cases){throw 'Regression executed zero non-skipped checks'}
    return [pscustomobject]@{ObservedChecks=$cases;SkippedChecks=$skipped;Status=$(if($skipped -gt 0){'WARN'}else{'PASS'})}
}
