[CmdletBinding()]
param([switch]$NoLiveSearch)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
$PortableRoot=Split-Path -Parent $PackRoot
$env:STREET_ADVISORY_PORTABLE_ROOT=$PortableRoot
. (Join-Path $PackRoot 'lib\SearXNGPortable.ps1')
. (Join-Path $PackRoot 'lib\PortableOpenClawPluginPortfolio.ps1')
try {
    if(-not(Test-StreetSearXNGRuntimeAvailable)){throw 'Pinned portable SearXNG runtime is unavailable or incomplete.'}
    Write-Host '[PASS] Runtime exists and pinned commit matches.'
    $ids=@(Get-StreetPortableWebProviderPortfolio -StateRoot (Join-Path $PortableRoot 'StreetAdvisoryData')|ForEach-Object{[string]$_.Id})
    if('searxng-local' -notin $ids){throw 'Street provider portfolio does not include searxng-local.'}
    Write-Host ('[PASS] Provider portfolio: '+($ids -join ','))
    if($NoLiveSearch){exit 0}
    try {
        $owned=Start-StreetSearXNG -StartupTimeoutSeconds 60
        Write-Host ('[PASS] Street-owned localhost SearXNG started. PID='+[string]$owned.Pid)
        $capture=Invoke-StreetSearXNGSearchCapture -Query 'OpenAI artificial intelligence research' -TimeoutSeconds 30 -MaximumResults 12
        if(-not[bool]$capture.Success){throw ('SearXNG search failed: '+[string]$capture.Output)}
        $json=[string]$capture.Output|ConvertFrom-Json
        $rows=@($json.outputs)
        if($rows.Count -lt 3){throw ('SearXNG returned too few normalized results: '+[string]$rows.Count)}
        $engines=@($rows|ForEach-Object{@($_.sourceEngines)}|ForEach-Object{$_}|Where-Object{$_}|Sort-Object -Unique)
        Write-Host ('[PASS] JSON search normalized '+[string]$rows.Count+' result(s); engines='+($engines -join ','))
    } finally {
        $stopped=Stop-StreetSearXNG
        if([bool]$stopped.WasRunning -and -not[bool]$stopped.Stopped){throw 'Street-owned SearXNG did not stop cleanly.'}
    }
    if(Get-NetTCPConnection -LocalPort 18888 -State Listen -ErrorAction SilentlyContinue){throw 'Port 18888 remains occupied after SearXNG test.'}
    Write-Host '[PASS] Owned shutdown and port release verified.'
    Write-Host '[PASS] STREET SEARXNG INTEGRATION TEST COMPLETE.'
} finally {
    Remove-Item Env:STREET_ADVISORY_PORTABLE_ROOT -ErrorAction SilentlyContinue
}
