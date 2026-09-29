[CmdletBinding()]
param([switch]$NoPause,[string]$JsonReportPath='')

$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
$validatorPath=Join-Path $PackRoot 'lib\SourceValidation.ps1'
if(-not(Test-Path -LiteralPath $validatorPath -PathType Leaf)){
    Write-Host '[FAIL] SOURCE-PARSE :: lib\SourceValidation.ps1 is missing.' -ForegroundColor Red
    exit 1
}
. $validatorPath

try{
    $result=Assert-StreetPowerShellSourceTree -Root $PackRoot
    Write-Host ('[PASS] SOURCE-PARSE :: parsed '+[string]$result.FileCount+' PowerShell source files; warnings='+[string]$result.WarningCount+'.') -ForegroundColor Green
    if(-not[string]::IsNullOrWhiteSpace($JsonReportPath)){
        $parent=Split-Path -Parent $JsonReportPath
        if(-not[string]::IsNullOrWhiteSpace($parent)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
        $releasePath=Join-Path $PackRoot 'lib/ReleaseProfile.ps1'
        $releaseVersion=''
        if(Test-Path -LiteralPath $releasePath -PathType Leaf){. $releasePath;$releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version}
        $structured=[pscustomobject]@{schemaVersion=1;releaseVersion=$releaseVersion;scope='SOURCE_PARSE_GATE';passCount=1;warnCount=0;failCount=0;skipCount=0;results=@([pscustomobject]@{Name='PowerShell source parse gate';Status='PASS';Detail=('files='+[string]$result.FileCount+'; warnings='+[string]$result.WarningCount)})}
        $structured|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $JsonReportPath -Encoding UTF8
        Write-Host ('Structured result: '+$JsonReportPath)
    }
    if(-not $NoPause){[void](Read-Host 'Source gate passed. Press Enter to close')}
    exit 0
}catch{
    Write-Host ('[FAIL] SOURCE-PARSE :: '+$_.Exception.Message) -ForegroundColor Red
    if(-not $NoPause){[void](Read-Host 'Source gate failed. Press Enter to close')}
    exit 1
}
