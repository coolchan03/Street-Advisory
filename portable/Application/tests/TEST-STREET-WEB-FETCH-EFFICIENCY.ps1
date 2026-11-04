# Offline regression tests: only the staging copy and mocked fetches are used.
$ErrorActionPreference='Stop'
$module=Join-Path (Split-Path -Parent $PSScriptRoot) 'lib\ResearchProviderFallback.ps1'
$tok=$null;$errors=$null
[void][System.Management.Automation.Language.Parser]::ParseFile($module,[ref]$tok,[ref]$errors)
if(@($errors).Count){throw "PowerShell syntax errors: $(@($errors).Count)"}
. $module
$script:FetchMode='';$script:JinaCalls=0;$script:DirectCalls=0;$script:OpenClawCalls=0
function Invoke-StreetJinaReaderFetch {
    param($Url,$MaximumCharacters)
    $script:JinaCalls++
    $success=($script:FetchMode -eq 'jina-ok')
    $failure=if($script:FetchMode -eq 'timeout'){'HTTP 503 Service Unavailable'}else{'HTTP 401 Unauthorized'}
    return [pscustomobject]@{Success=$success;Provider='jina-reader';Evidence=$(if($success){'Valid evidence text'}else{''});Failure=$failure;Elapsed=[timespan]::Zero}
}
function Invoke-StreetBoundedHttpText {
    param($Url,$MaximumCharacters)
    $script:DirectCalls++
    $success=($script:FetchMode -eq 'direct-ok')
    return [pscustomobject]@{Success=$success;Provider='direct-http';Evidence=$(if($success){'Valid evidence text'}else{''});Failure='HTTP 403 Forbidden';Elapsed=[timespan]::Zero}
}
foreach($mode in @('denied','timeout','jina-ok','direct-ok')){
    $script:FetchMode=$mode;$script:JinaCalls=0;$script:DirectCalls=0;$script:OpenClawCalls=0
    $result=Invoke-StreetResearchPageFetchPortfolio -Url 'https://example.com/test' -OpenClawFetch {
        $script:OpenClawCalls++
        return [pscustomobject]@{Success=$false;Provider='unspecified';Evidence='';Failure='exit=124';Elapsed=[timespan]::Zero}
    }
    switch($mode){
        'denied' {if($script:OpenClawCalls -ne 0 -or @($result.Attempts).Count -ne 3){throw 'Access denial wasted OpenClaw rescue'}}
        'timeout' {if($script:OpenClawCalls -ne 1 -or @($result.Attempts|Where-Object{$_.Provider -match 'openclaw'}).Count -ne 1){throw 'Timeout not counted as OpenClaw rescue'}}
        'jina-ok' {if(-not $result.Success -or $script:DirectCalls -ne 0 -or $script:OpenClawCalls -ne 0){throw 'Jina success regression'}}
        'direct-ok' {if(-not $result.Success -or $script:OpenClawCalls -ne 0){throw 'Direct success regression'}}
    }
    Write-Output ('PASS '+$mode)
}
Write-Output 'STREET_WEB_FETCH_EFFICIENCY_TESTS_PASS'
