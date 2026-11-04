# Offline startup-branch test. Does not run the production launcher.
$ErrorActionPreference='Stop'
$portable=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$file=Join-Path $portable 'START-STREET-PORTABLE.ps1'
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors)
if(@($errors).Count){throw 'Startup syntax error'}
$parts=@($ast.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.IfStatementAst] -and
    $node.Extent.StartLineNumber -ge 1340 -and
    $node.Extent.StartLineNumber -le 1360 -and
    $node.Extent.Text.Contains('STREET_ADVISORY_FORCE_STARTUP_WEB_CANARY')
},$true))
if($parts.Count -ne 1){throw ('Expected one canary branch; got '+$parts.Count)}
$branch=[scriptblock]::Create($parts[0].Extent.Text)
$startupDiagnosticRoot=Split-Path -Parent $portable
$openclaw=[pscustomobject]@{Path='MOCK_NO_EXEC'}
$hostTimingScale=1
$script:CanaryCalls=0
function Get-StreetPortableAdaptiveTimeoutSeconds {return 30}
function Invoke-StreetPortableCommandCapture {
    $script:CanaryCalls++
    return [pscustomobject]@{Success=$true;StdOut='{"ok":true}';ExitCode=0;Output='mock'}
}
$cases=@(
    @{Name='explicit-false';Ready='false';Cert=$false;Force='';Expected='false';Calls=0},
    @{Name='normal-deferred';Ready='true';Cert=$false;Force='';Expected='unknown';Calls=0},
    @{Name='forced-canary';Ready='true';Cert=$false;Force='1';Expected='true';Calls=1},
    @{Name='certification';Ready='true';Cert=$true;Force='';Expected='true';Calls=1}
)
foreach($case in $cases){
    $env:STREET_ADVISORY_INTERNET_RESEARCH_READY=$case.Ready
    $env:STREET_ADVISORY_FORCE_STARTUP_WEB_CANARY=$case.Force
    $CertificationMode=$case.Cert
    $script:CanaryCalls=0
    & $branch
    if($env:STREET_ADVISORY_INTERNET_RESEARCH_READY -ne $case.Expected -or $script:CanaryCalls -ne $case.Calls){
        throw ('Canary case failed '+$case.Name)
    }
    Write-Output ('PASS '+$case.Name)
}
Write-Output 'STREET_STARTUP_CANARY_DEFERRAL_TESTS_PASS'
