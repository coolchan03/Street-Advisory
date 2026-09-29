[CmdletBinding()]
param(
    [string]$HomeRoot='',
    [switch]$PullModel,
    [switch]$InitializeOnly
)
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $PSScriptRoot
if($PSVersionTable.PSEdition -ne 'Core' -or $PSVersionTable.PSVersion.Major -lt 7){throw 'EDGE-LITE requires PowerShell 7+ (pwsh).'}
if([string]::IsNullOrWhiteSpace($HomeRoot)){
    $base=if(-not[string]::IsNullOrWhiteSpace([string]$env:XDG_DATA_HOME)){[string]$env:XDG_DATA_HOME}else{Join-Path ([Environment]::GetFolderPath('UserProfile')) '.local/share'}
    $HomeRoot=Join-Path $base 'StreetAdvisoryAI-edge-lite'
}
$HomeRoot=[System.IO.Path]::GetFullPath($HomeRoot)
$env:STREET_ADVISORY_HOME=$HomeRoot
$env:STREET_ADVISORY_PLATFORM_PROFILE='EDGE-LITE'
$configRoot=Join-Path $HomeRoot 'config';New-Item -ItemType Directory -Path $configRoot -Force|Out-Null
$modelConfig=Join-Path $configRoot 'model-profile-r3.json'
$template=Join-Path $PackRoot 'data/model-profile.edge-lite.json'
if(-not(Test-Path -LiteralPath $template -PathType Leaf)){throw ('EDGE-LITE model template is missing: '+$template)}
# Existing edge state is never silently overwritten; qualification/rollback remains explicit.
if(-not(Test-Path -LiteralPath $modelConfig -PathType Leaf)){Copy-Item -LiteralPath $template -Destination $modelConfig -ErrorAction Stop}
$model=[System.IO.File]::ReadAllText($modelConfig,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
if($PullModel){
    if(-not(Get-Command ollama -CommandType Application -ErrorAction SilentlyContinue)){throw 'Ollama is not installed or not on PATH.'}
    & ollama pull ([string]$model.sourceModel)
    if($LASTEXITCODE -ne 0){throw ('Ollama pull failed for '+[string]$model.sourceModel)}
}
Write-Host ('EDGE-LITE home: '+$HomeRoot) -ForegroundColor Cyan
Write-Host ('EDGE-LITE model: '+[string]$model.runtimeModel+' | context cap: '+[string]$model.contextTokens) -ForegroundColor Cyan
if($InitializeOnly){return}
$dashboard=Join-Path $PackRoot 'Street-Advisory-Dashboard.ps1'
if(-not(Test-Path -LiteralPath $dashboard -PathType Leaf)){throw ('Dashboard is missing: '+$dashboard)}
& $dashboard
