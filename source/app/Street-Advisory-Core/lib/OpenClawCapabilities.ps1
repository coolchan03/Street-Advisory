# Pure schema inspection plus one bounded installed-CLI probe. Never infer support
# from a version string, a copied config, a docs page, or text in a description.
function Test-StreetOpenClawSchemaPath {
    param($Schema,[Parameter(Mandatory=$true)][string[]]$Path,$Root=$null,[int]$Depth=0)
    if($null -eq $Schema -or $Path.Count -eq 0 -or $Depth -gt 24){return $false}
    if($null -eq $Root){$Root=$Schema}
    if(-not(Test-StreetJsonObject -Value $Schema)){return $false}
    $reference=Get-StreetObjectProperty -Object $Schema -Name '$ref'
    if($reference -is [string] -and ([string]$reference).StartsWith('#/')){
        $node=$Root
        foreach($part in ([string]$reference).Substring(2).Split('/')){
            if($null -eq $node -or -not(Test-StreetJsonObject -Value $node)){return $false}
            $node=Get-StreetObjectProperty -Object $node -Name ($part.Replace('~1','/').Replace('~0','~'))
        }
        return (Test-StreetOpenClawSchemaPath -Schema $node -Path $Path -Root $Root -Depth ($Depth+1))
    }
    $properties=Get-StreetObjectProperty -Object $Schema -Name 'properties'
    if($null -ne $properties -and (Test-StreetObjectProperty -Object $properties -Name $Path[0])){
        if($Path.Count -eq 1){return $true}
        $node=Get-StreetObjectProperty -Object $properties -Name $Path[0]
        return (Test-StreetOpenClawSchemaPath -Schema $node -Path @($Path | Select-Object -Skip 1) -Root $Root -Depth ($Depth+1))
    }
    foreach($union in @('allOf','anyOf','oneOf')){
        foreach($branch in @(Get-StreetObjectProperty -Object $Schema -Name $union)){
            if(Test-StreetOpenClawSchemaPath -Schema $branch -Path $Path -Root $Root -Depth ($Depth+1)){return $true}
        }
    }
    return $false
}

function Get-StreetOpenClawRuntimeCapabilities {
    param($Schema=$null,[ValidateRange(30,300)][int]$TimeoutSeconds=120)
    $known=($null -ne $Schema)
    $detail='Installed schema supplied.'
    if(-not $known){
        $detail='Installed schema could not be inspected; optional diagnostics are omitted. Whole-config validation remains mandatory.'
        if(-not [string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_PORTABLE_SESSION)){
            # F20 portable compatibility mode: this probe is optional and has
            # repeatedly hung the SYSTEM screen on the target laptop. Skip it in
            # portable sessions; mandatory candidate-config validation remains.
            $detail='Portable compatibility mode: optional OpenClaw schema capability probe skipped; whole-config validation remains mandatory.'
        }elseif(Get-Command Invoke-StreetOpenClawCapture -CommandType Function -ErrorAction SilentlyContinue){
            $probe=Invoke-StreetOpenClawCapture -Arguments @('config','schema','--json') -TimeoutSeconds $TimeoutSeconds -Activity 'Inspecting installed OpenClaw configuration capabilities'
            if([bool]$probe.Success){
                try{
                    # The documented machine-output mode returns the schema itself.
                    $Schema=([string]$probe.Output)|ConvertFrom-Json -ErrorAction Stop
                    $known=(Test-StreetJsonObject -Value $Schema)
                }catch{$known=$false}
            }
        }
    }
    $supported=$false
    if($known){
        $supported=(Test-StreetOpenClawSchemaPath -Schema $Schema -Path @('diagnostics','stuckSessionWarnMs')) -and
                   (Test-StreetOpenClawSchemaPath -Schema $Schema -Path @('diagnostics','stuckSessionAbortMs'))
        $detail=if($supported){'Installed schema declares both optional stuck-session thresholds.'}else{'Compatibility mode: installed schema does not declare both optional stuck-session thresholds; provider/agent timeouts and Street watchdog remain enforced.'}
    }
    return [pscustomobject]@{SchemaKnown=$known;SupportsStuckSessionThresholds=[bool]$supported;Detail=$detail}
}

function Test-StreetOpenClawCandidateConfig {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$ActiveConfigPath,
        [ValidateRange(30,300)][int]$TimeoutSeconds=120,
        [switch]$DisablePluginsForValidation,
        [switch]$DeferRuntimeAcceptanceToGateway
    )
    # An adjacent candidate preserves relative paths. The live config is not exposed
    # to a rejected candidate, even briefly. Portable validation may disable plugin
    # discovery/load in the validation-only projection so an unrelated managed plugin
    # cannot turn core config schema validation into a multi-minute hang.
    $parent=Split-Path -Parent ([System.IO.Path]::GetFullPath($ActiveConfigPath))
    $candidatePath=Join-Path $parent ('street-validation-'+[guid]::NewGuid().ToString('N')+'.json')
    $oldPath=[Environment]::GetEnvironmentVariable('OPENCLAW_CONFIG_PATH','Process')
    $oldReadOnly=[Environment]::GetEnvironmentVariable('OPENCLAW_CONFIG_READONLY','Process')
    try{
        $validationConfig=$Config
        if($DisablePluginsForValidation){
            $validationConfig=(ConvertTo-StreetOpenClawConfigJson -Config $Config)|ConvertFrom-Json -ErrorAction Stop
            $validationPlugins=Get-StreetObjectProperty -Object $validationConfig -Name 'plugins'
            if($null -eq $validationPlugins){
                $validationPlugins=[pscustomobject]@{}
                Set-StreetObjectProperty -Object $validationConfig -Name 'plugins' -Value $validationPlugins|Out-Null
            }
            Set-StreetObjectProperty -Object $validationPlugins -Name 'enabled' -Value $false|Out-Null
        }
        [void](Repair-StreetOpenClawCompatibilityToFixedPoint -Config $validationConfig -RemoveInvalidOptionalSelectors)
        [void](Assert-StreetOpenClawCompatibilityIdempotent -Config $validationConfig -RemoveInvalidOptionalSelectors)
        Write-StreetUtf8NoBom -Path $candidatePath -Text (ConvertTo-StreetOpenClawConfigJson -Config $validationConfig)
        [Environment]::SetEnvironmentVariable('OPENCLAW_CONFIG_PATH',$candidatePath,'Process')
        [Environment]::SetEnvironmentVariable('OPENCLAW_CONFIG_READONLY','1','Process')
        if($DeferRuntimeAcceptanceToGateway){
            # Physical F89 proved that bundled `openclaw config validate` can spend the
            # entire 240-second bound loading unrelated plugin/provider machinery even
            # when plugins.enabled=false. Portable startup therefore proves the exact
            # Street-owned policy structurally here and lets the bounded private Gateway
            # /startupz + runtime handoff be the authoritative OpenClaw runtime acceptance.
            $roundTrip=Read-StreetOpenClawConfigObject -Path $candidatePath
            [void](Assert-StreetOpenClawCompatibilityIdempotent -Config $roundTrip -RemoveInvalidOptionalSelectors)
            return [pscustomobject]@{Success=$true;ExitCode=0;Output='PORTABLE_STRUCTURAL_POLICY_VERIFIED: gateway /startupz remains the bounded OpenClaw runtime acceptance authority.'}
        }
        return (Invoke-StreetOpenClawCapture -Arguments @('config','validate','--json') -TimeoutSeconds $TimeoutSeconds -Activity 'Validating Street Advisory local-model runtime policy')
    }finally{
        [Environment]::SetEnvironmentVariable('OPENCLAW_CONFIG_PATH',$oldPath,'Process')
        [Environment]::SetEnvironmentVariable('OPENCLAW_CONFIG_READONLY',$oldReadOnly,'Process')
        if(Test-Path -LiteralPath $candidatePath -PathType Leaf){Remove-Item -LiteralPath $candidatePath -Force -ErrorAction Stop}
    }
}
