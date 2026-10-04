function Test-StreetJsonObject {
    param($Value)
    if ($null -eq $Value) { return $false }
    if ($Value -is [System.Collections.IDictionary]) { return $true }
    return ($Value -is [pscustomobject])
}

function Test-StreetObjectProperty {
    param(
        [Parameter(Mandatory=$true)]$Object,
        [Parameter(Mandatory=$true)][string]$Name
    )
    if ($Object -is [System.Collections.IDictionary]) {
        return $Object.Contains($Name)
    }
    if ($null -eq $Object.PSObject) { return $false }
    return ($null -ne $Object.PSObject.Properties[$Name])
}

function Get-StreetObjectProperty {
    param(
        [Parameter(Mandatory=$true)]$Object,
        [Parameter(Mandatory=$true)][string]$Name
    )
    $value = $null
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { $value = $Object[$Name] }
    } elseif ($null -ne $Object.PSObject -and $null -ne $Object.PSObject.Properties[$Name]) {
        $value = $Object.$Name
    }
    # PowerShell normally enumerates arrays returned from functions. Config
    # properties such as provider model catalogs and model-policy allowlists must
    # retain their array identity even when they contain exactly one item.
    if ($value -is [System.Array]) { Write-Output -NoEnumerate $value }
    else { return $value }
}

function Set-StreetObjectProperty {
    param(
        [Parameter(Mandatory=$true)]$Object,
        [Parameter(Mandatory=$true)][string]$Name,
        $Value
    )
    if ($Object -is [System.Collections.IDictionary]) {
        $Object[$Name] = $Value
        return
    }
    if ($null -eq $Object.PSObject) {
        throw ('Cannot set property on a non-object value: ' + $Name)
    }
    if ($null -ne $Object.PSObject.Properties[$Name]) {
        $Object.$Name = $Value
    } else {
        $Object | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
    }
}

function Remove-StreetObjectProperty {
    param(
        [Parameter(Mandatory=$true)]$Object,
        [Parameter(Mandatory=$true)][string]$Name
    )
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { [void]$Object.Remove($Name) }
        return
    }
    if ($null -ne $Object.PSObject -and $null -ne $Object.PSObject.Properties[$Name]) {
        $Object.PSObject.Properties.Remove($Name)
    }
}

function Copy-StreetJsonValue {
    param([Parameter(Mandatory=$true)]$Value)
    return (($Value | ConvertTo-Json -Depth 100) | ConvertFrom-Json -ErrorAction Stop)
}

function Get-StreetRequiredObjectProperty {
    param(
        [Parameter(Mandatory=$true)]$Object,
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$Context
    )
    if (-not (Test-StreetObjectProperty -Object $Object -Name $Name)) {
        throw ($Context + ' is missing required object property: ' + $Name)
    }
    $value = Get-StreetObjectProperty -Object $Object -Name $Name
    if (-not (Test-StreetJsonObject -Value $value)) {
        throw ($Context + '.' + $Name + ' is not an object.')
    }
    return $value
}

function Get-StreetOrCreateObjectProperty {
    param(
        [Parameter(Mandatory=$true)]$Object,
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$Context
    )
    if (-not (Test-StreetObjectProperty -Object $Object -Name $Name)) {
        $created = [pscustomobject]@{}
        Set-StreetObjectProperty -Object $Object -Name $Name -Value $created
        return $created
    }
    $value = Get-StreetObjectProperty -Object $Object -Name $Name
    if ($null -eq $value) {
        $created = [pscustomobject]@{}
        Set-StreetObjectProperty -Object $Object -Name $Name -Value $created
        return $created
    }
    if (-not (Test-StreetJsonObject -Value $value)) {
        throw ($Context + '.' + $Name + ' is not an object; refusing to replace an unexpected value.')
    }
    return $value
}

function Read-StreetOpenClawConfigObject {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw ('OpenClaw config file does not exist: ' + $Path)
    }
    $raw = [System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($raw)) { throw ('OpenClaw config is empty: ' + $Path) }
    try {
        $config = $raw | ConvertFrom-Json -ErrorAction Stop
    } catch {
        $strictJsonError=$_.Exception.Message
        # OpenClaw accepts JSON5, while Windows PowerShell 5.1 does not. Street's
        # field-limited portable mutator deliberately refuses to implement its own
        # JSON5 parser or to round-trip a credential-bearing config through a
        # lossy text rewrite. Ask OpenClaw's bounded native validator whether the
        # file is valid for OpenClaw; if it is, fail early with an explicit format
        # boundary before any portable config write or Gateway/model startup.
        if(Get-Command Invoke-StreetOpenClawCapture -CommandType Function -ErrorAction SilentlyContinue){
            $oldConfigPath=[Environment]::GetEnvironmentVariable('OPENCLAW_CONFIG_PATH','Process')
            $nativeValidation=$null
            $nativeValidationProbeError=''
            try{
                [Environment]::SetEnvironmentVariable('OPENCLAW_CONFIG_PATH',[System.IO.Path]::GetFullPath($Path),'Process')
                try{$nativeValidation=Invoke-StreetOpenClawCapture -Arguments @('config','validate','--json') -TimeoutSeconds 30 -Activity 'Checking whether OpenClaw config uses JSON5-only syntax'}
                catch{$nativeValidationProbeError=$_.Exception.Message}
            }finally{
                [Environment]::SetEnvironmentVariable('OPENCLAW_CONFIG_PATH',$oldConfigPath,'Process')
            }
            if(-not[string]::IsNullOrWhiteSpace($nativeValidationProbeError)){
                throw ('OpenClaw config is not valid JSON. JSON parser: '+$strictJsonError+' | OpenClaw validation probe failed: '+$nativeValidationProbeError)
            }
            if($null -ne $nativeValidation -and [bool]$nativeValidation.Success){
                throw ('OPENCLAW_CONFIG_JSON5_PORTABLE_MUTATION_UNSUPPORTED: OpenClaw accepts this config, but it uses JSON5-only syntax that Windows PowerShell cannot safely mutate. Street will not strip comments, reserialize secrets/credentials, or guess at JSON5 semantics. Convert the authored config to standard JSON with an OpenClaw-owned workflow, then retry portable startup.')
            }
            $nativeDetail=if($null -ne $nativeValidation){([string]$nativeValidation.Output).Trim()}else{''}
            if(-not[string]::IsNullOrWhiteSpace($nativeDetail)){
                throw ('OpenClaw config is not valid JSON and OpenClaw validation also failed. JSON parser: '+$strictJsonError+' | OpenClaw: '+$nativeDetail)
            }
        }
        throw ('OpenClaw config is not valid JSON and cannot be safely migrated: ' + $strictJsonError)
    }
    if (-not (Test-StreetJsonObject -Value $config)) {
        throw 'OpenClaw config root is not a JSON object.'
    }
    return $config
}

function ConvertTo-StreetOpenClawConfigJson {
    param([Parameter(Mandatory=$true)]$Config)
    # ConvertTo-Json -Depth is available in Windows PowerShell 5.1. Keep a high
    # depth so unrelated nested OpenClaw settings are not truncated.
    return (($Config | ConvertTo-Json -Depth 100) + [Environment]::NewLine)
}

function Test-StreetModelPolicyMatch {
    param(
        [Parameter(Mandatory=$true)][string]$Pattern,
        [Parameter(Mandatory=$true)][string]$ModelRef
    )
    if ($Pattern -ieq $ModelRef) { return $true }
    if ($Pattern.EndsWith('*')) {
        $prefix = $Pattern.Substring(0,$Pattern.Length - 1)
        return $ModelRef.StartsWith($prefix,[System.StringComparison]::OrdinalIgnoreCase)
    }
    return $false
}

function Add-StreetModelToPolicyIfRestricted {
    param(
        [Parameter(Mandatory=$true)]$Owner,
        [Parameter(Mandatory=$true)][string]$ModelRef,
        [Parameter(Mandatory=$true)][string]$Context
    )
    if (-not (Test-StreetObjectProperty -Object $Owner -Name 'modelPolicy')) { return }
    $policy = Get-StreetObjectProperty -Object $Owner -Name 'modelPolicy'
    if ($null -eq $policy) { return }
    if (-not (Test-StreetJsonObject -Value $policy)) { throw ($Context + '.modelPolicy is not an object.') }
    if (-not (Test-StreetObjectProperty -Object $policy -Name 'allow')) { return }
    $allowValue = Get-StreetObjectProperty -Object $policy -Name 'allow'
    if ($null -eq $allowValue) { return }

    # F26 compatibility migration: current OpenClaw expects modelPolicy.allow
    # to be an array, but target Windows evidence shows two legacy shapes in the
    # field: a scalar string and an object/map descended from the pre-policy model
    # map. Preserve restrictions whenever their meaning is deterministic. During
    # the isolated portable policy worker only, an otherwise ambiguous object is
    # narrowed to Street's required model instead of broadening access.
    if ($allowValue -is [string]) {
        $legacyAllow = ([string]$allowValue).Trim()
        if ([string]::IsNullOrWhiteSpace($legacyAllow)) {
            throw ($Context + '.modelPolicy.allow contains a blank legacy scalar; refusing ambiguous migration.')
        }
        $normalizedAllow = [object[]]@($legacyAllow)
        Set-StreetObjectProperty -Object $policy -Name 'allow' -Value $normalizedAllow
        $allowValue = $normalizedAllow
        Write-Verbose ($Context + ': migrated legacy scalar modelPolicy.allow to a one-element array without broadening the restriction.')
    } elseif ($allowValue -is [System.Array]) {
        # Windows PowerShell exposes array members through PSObject as well. Classify
        # real arrays before legacy object-map migration so a valid allow-list is
        # never mistaken for a PSCustomObject with Count/Length/etc. properties.
        $allowValue = [object[]]@($allowValue)
    } elseif (($allowValue -is [PSCustomObject]) -or ($allowValue -is [System.Collections.IDictionary])) {
        $properties = @()
        if ($allowValue -is [System.Collections.IDictionary]) {
            foreach ($key in @($allowValue.Keys)) {
                $properties += [pscustomobject]@{ Name=[string]$key; Value=$allowValue[$key] }
            }
        } else {
            $properties = @($allowValue.PSObject.Properties | ForEach-Object { [pscustomobject]@{ Name=[string]$_.Name; Value=$_.Value } })
        }

        $normalizedAllow = @()
        $legacyObjectMap = ($properties.Count -gt 0)
        foreach ($property in $properties) {
            $candidate = ([string]$property.Name).Trim()
            if ([string]::IsNullOrWhiteSpace($candidate) -or $candidate -notmatch '^[^\s/]+/.+') { $legacyObjectMap = $false; break }
        }
        if ($legacyObjectMap) {
            $normalizedAllow = @($properties | ForEach-Object { ([string]$_.Name).Trim() } | Select-Object -Unique)
            Write-Verbose ($Context + ': migrated legacy object-map modelPolicy.allow keys to an array without dropping existing model restrictions.')
        } else {
            $arrayLikeObject = ($properties.Count -gt 0)
            foreach ($property in $properties) {
                if (([string]$property.Name) -notmatch '^\d+$' -or -not ($property.Value -is [string]) -or [string]::IsNullOrWhiteSpace(([string]$property.Value).Trim())) { $arrayLikeObject = $false; break }
            }
            if ($arrayLikeObject) {
                $normalizedAllow = @($properties | Sort-Object { [int]$_.Name } | ForEach-Object { ([string]$_.Value).Trim() } | Select-Object -Unique)
                Write-Verbose ($Context + ': migrated array-like legacy object modelPolicy.allow values to an array.')
            } elseif ([string]$env:STREET_ADVISORY_PORTABLE_POLICY_REPAIR -eq '1') {
                $normalizedAllow = [object[]]@($ModelRef)
                Write-Warning ($Context + ': narrowing ambiguous portable modelPolicy.allow to the required Street model only: ' + $ModelRef)
            } else {
                $typeName = $allowValue.GetType().FullName
                $keys = @($properties | ForEach-Object { [string]$_.Name })
                $keySummary = if ($keys.Count -gt 0) { ($keys -join ',') } else { '<empty>' }
                throw ($Context + '.modelPolicy.allow has unsupported modelPolicy.allow type ' + $typeName + ' with keys [' + $keySummary + ']; refusing ambiguous migration.')
            }
        }
        Set-StreetObjectProperty -Object $policy -Name 'allow' -Value ([object[]]@($normalizedAllow))
        $allowValue = [object[]]@($normalizedAllow)
    } elseif (-not ($allowValue -is [System.Array])) {
        $typeName = if ($null -eq $allowValue) { 'null' } else { $allowValue.GetType().FullName }
        throw ($Context + '.modelPolicy.allow has unsupported modelPolicy.allow type ' + $typeName + '; refusing ambiguous migration.')
    }
    $allow = @($allowValue | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    # An empty allow list is unrestricted; keep it empty.
    if ($allow.Count -eq 0) { return }
    foreach ($pattern in $allow) {
        if (Test-StreetModelPolicyMatch -Pattern $pattern -ModelRef $ModelRef) { return }
    }
    $allow += $ModelRef
    Set-StreetObjectProperty -Object $policy -Name 'allow' -Value @($allow | Select-Object -Unique)
}

function Set-StreetOllamaRuntimeParams {
    param(
        [Parameter(Mandatory=$true)]$Owner,
        [Parameter(Mandatory=$true)][int]$ContextTokens,
        [Parameter(Mandatory=$true)][bool]$Think,
        [Parameter(Mandatory=$true)][string]$KeepAlive,
        [Parameter(Mandatory=$true)][string]$Context
    )
    $params = Get-StreetOrCreateObjectProperty -Object $Owner -Name 'params' -Context $Context
    Set-StreetObjectProperty -Object $params -Name 'num_ctx' -Value $ContextTokens
    Remove-StreetObjectProperty -Object $params -Name 'think'
    Set-StreetObjectProperty -Object $params -Name 'thinking' -Value $Think
    Set-StreetObjectProperty -Object $params -Name 'keep_alive' -Value $KeepAlive
}

function Set-StreetOpenClawRuntimeTimeoutPolicy {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [int]$ProviderTimeoutSeconds = 2400,
        [int]$AgentTimeoutSeconds = 3600,
        [int]$StuckSessionWarnMs = 600000,
        [int]$StuckSessionAbortMs = 2400000,
        [string]$OllamaModel = 'deepseek',
        [int]$ContextTokens = 50000,
        [string]$KeepAlive = '15m',
        [bool]$SupportsStuckSessionThresholds = $false
    )
    if($ProviderTimeoutSeconds -lt 300){throw 'OpenClaw Ollama provider timeout must be at least 300 seconds.'}
    if($AgentTimeoutSeconds -lt $ProviderTimeoutSeconds){throw 'OpenClaw agent timeout must be at least the provider timeout.'}
    if($StuckSessionWarnMs -lt 120000){throw 'OpenClaw stuck-session warning threshold must be at least 120000 ms.'}
    if($StuckSessionAbortMs -lt ($StuckSessionWarnMs*3)){throw 'OpenClaw stuck-session abort threshold must be at least 3x the warning threshold.'}
    if($StuckSessionAbortMs -lt ($ProviderTimeoutSeconds*1000)){throw 'OpenClaw stuck-session abort threshold must not undercut the Ollama provider timeout.'}

    $agents=Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
    $defaults=Get-StreetOrCreateObjectProperty -Object $agents -Name 'defaults' -Context 'agents'
    Set-StreetObjectProperty -Object $defaults -Name 'timeoutSeconds' -Value $AgentTimeoutSeconds

    if($SupportsStuckSessionThresholds){
        $diagnostics=Get-StreetOrCreateObjectProperty -Object $Config -Name 'diagnostics' -Context 'config'
        Set-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionWarnMs' -Value $StuckSessionWarnMs
        Set-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionAbortMs' -Value $StuckSessionAbortMs
    }elseif(Test-StreetObjectProperty -Object $Config -Name 'diagnostics'){
        $diagnostics=Get-StreetObjectProperty -Object $Config -Name 'diagnostics'
        if($null -ne $diagnostics -and (Test-StreetJsonObject -Value $diagnostics)){
            Remove-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionWarnMs'
            Remove-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionAbortMs'
        }
    }

    # Street Advisory is a local Windows/Ollama package. An explicit provider
    # block disables OpenClaw auto-discovery, so never create a timeout-only provider.
    # If Ollama was implicit, create one complete native-Ollama model entry at the
    # same time; later route/catalog normalization may enrich it without losing the
    # timeout. This keeps the timeout hardening from accidentally making deepseek
    # disappear from the provider catalog.
    $models=Get-StreetOrCreateObjectProperty -Object $Config -Name 'models' -Context 'config'
    $providers=Get-StreetOrCreateObjectProperty -Object $models -Name 'providers' -Context 'models'
    $ollama=$null
    if(Test-StreetObjectProperty -Object $providers -Name 'ollama'){
        $ollama=Get-StreetObjectProperty -Object $providers -Name 'ollama'
        if($null -eq $ollama -or -not(Test-StreetJsonObject -Value $ollama)){throw 'models.providers.ollama is not an object.'}
    }else{
        $baseUrl=if(Get-Command Get-StreetOllamaBaseUri -CommandType Function -ErrorAction SilentlyContinue){Get-StreetOllamaBaseUri}else{'http://127.0.0.1:11434'}
        $modelEntry=[pscustomobject][ordered]@{
            id=$OllamaModel;name=$OllamaModel;reasoning=$true;input=@('text');contextWindow=$ContextTokens;maxTokens=8192;
            cost=[pscustomobject][ordered]@{input=0;output=0;cacheRead=0;cacheWrite=0};
            compat=[pscustomobject][ordered]@{supportsTools=$true;supportsUsageInStreaming=$true};
            params=[pscustomobject][ordered]@{num_ctx=$ContextTokens;thinking=$false;keep_alive=$KeepAlive}
        }
        $ollama=[pscustomobject][ordered]@{baseUrl=$baseUrl;apiKey='ollama-local';api='ollama';models=@($modelEntry)}
        Set-StreetObjectProperty -Object $providers -Name 'ollama' -Value $ollama
    }
    Set-StreetObjectProperty -Object $ollama -Name 'timeoutSeconds' -Value $ProviderTimeoutSeconds
    return [pscustomobject]@{Applied=$true;ProviderTimeoutSeconds=$ProviderTimeoutSeconds;AgentTimeoutSeconds=$AgentTimeoutSeconds;StuckSessionWarnMs=$StuckSessionWarnMs;StuckSessionAbortMs=$StuckSessionAbortMs}
}

function Test-StreetConfigRuntimeTimeoutPolicy {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [int]$ProviderTimeoutSeconds = 2400,
        [int]$AgentTimeoutSeconds = 3600,
        [int]$StuckSessionWarnMs = 600000,
        [int]$StuckSessionAbortMs = 2400000,
        [bool]$SupportsStuckSessionThresholds = $false
    )
    $errors=@()
    try{
        $agents=Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
        $defaults=Get-StreetRequiredObjectProperty -Object $agents -Name 'defaults' -Context 'agents'
        if(-not(Test-StreetObjectProperty -Object $defaults -Name 'timeoutSeconds') -or [int](Get-StreetObjectProperty -Object $defaults -Name 'timeoutSeconds') -ne $AgentTimeoutSeconds){$errors += 'agents.defaults.timeoutSeconds mismatch'}
        $models=Get-StreetRequiredObjectProperty -Object $Config -Name 'models' -Context 'config'
        $providers=Get-StreetRequiredObjectProperty -Object $models -Name 'providers' -Context 'models'
        $ollama=Get-StreetRequiredObjectProperty -Object $providers -Name 'ollama' -Context 'models.providers'
        if(-not(Test-StreetObjectProperty -Object $ollama -Name 'timeoutSeconds') -or [int](Get-StreetObjectProperty -Object $ollama -Name 'timeoutSeconds') -ne $ProviderTimeoutSeconds){$errors += 'models.providers.ollama.timeoutSeconds mismatch'}
        if($SupportsStuckSessionThresholds){
        $diagnostics=Get-StreetRequiredObjectProperty -Object $Config -Name 'diagnostics' -Context 'config'
        if(-not(Test-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionWarnMs') -or [int64](Get-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionWarnMs') -ne [int64]$StuckSessionWarnMs){$errors += 'diagnostics.stuckSessionWarnMs mismatch'}
        if(-not(Test-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionAbortMs') -or [int64](Get-StreetObjectProperty -Object $diagnostics -Name 'stuckSessionAbortMs') -ne [int64]$StuckSessionAbortMs){$errors += 'diagnostics.stuckSessionAbortMs mismatch'}
        }else{
            $diagnostics=Get-StreetObjectProperty -Object $Config -Name 'diagnostics'
            if($null -ne $diagnostics -and (Test-StreetJsonObject -Value $diagnostics)){
                foreach($key in @('stuckSessionWarnMs','stuckSessionAbortMs')){
                    if(Test-StreetObjectProperty -Object $diagnostics -Name $key){$errors += ('Unsupported optional diagnostics key still present: '+$key)}
                }
            }
        }
    }catch{$errors += $_.Exception.Message}
    return [pscustomobject]@{Success=($errors.Count -eq 0);Errors=@($errors|ForEach-Object{$_})}
}

function Set-StreetDefaultModelMetadata {
    param(
        [Parameter(Mandatory=$true)]$Defaults,
        [Parameter(Mandatory=$true)][string]$ProviderModel,
        [Parameter(Mandatory=$true)][int]$ContextTokens,
        [Parameter(Mandatory=$true)][bool]$Think,
        [Parameter(Mandatory=$true)][string]$KeepAlive
    )
    $modelMap = Get-StreetOrCreateObjectProperty -Object $Defaults -Name 'models' -Context 'agents.defaults'
    $entry = $null
    if (Test-StreetObjectProperty -Object $modelMap -Name $ProviderModel) {
        $entry = Get-StreetObjectProperty -Object $modelMap -Name $ProviderModel
        if ($null -ne $entry -and -not (Test-StreetJsonObject -Value $entry)) {
            throw ('agents.defaults.models[' + $ProviderModel + '] is not an object.')
        }
    }
    if ($null -eq $entry) {
        $entry = [pscustomobject]@{}
        Set-StreetObjectProperty -Object $modelMap -Name $ProviderModel -Value $entry
    }
    Set-StreetOllamaRuntimeParams -Owner $entry -ContextTokens $ContextTokens -Think $Think -KeepAlive $KeepAlive -Context ('agents.defaults.models[' + $ProviderModel + ']')
}

function ConvertTo-StreetPortableOllamaCatalog {
    param(
        $Existing,
        [Parameter(Mandatory=$true)][string]$RequiredModel
    )
    if ($null -eq $Existing) { return @() }
    if ($Existing -is [System.Array]) { return @($Existing) }

    # A scalar legacy model id is deterministic and can be lifted into the
    # current explicit-model object shape without inventing provider settings.
    if ($Existing -is [string]) {
        $legacyId = ([string]$Existing).Trim()
        if (-not [string]::IsNullOrWhiteSpace($legacyId)) {
            return @([pscustomobject][ordered]@{ id=$legacyId; name=$legacyId })
        }
    }

    if (Test-StreetJsonObject -Value $Existing) {
        # Some older/manual configs stored one model object directly instead of
        # wrapping it in the current models: [ ... ] array.
        if (Test-StreetObjectProperty -Object $Existing -Name 'id') {
            $singleId = ([string](Get-StreetObjectProperty -Object $Existing -Name 'id')).Trim()
            if (-not [string]::IsNullOrWhiteSpace($singleId)) { return @($Existing) }
        }

        # Other legacy shapes used an object map keyed by model id. Convert only
        # when every member is interpretable; this preserves existing donor fields.
        $properties = @()
        if ($Existing -is [System.Collections.IDictionary]) {
            foreach ($key in @($Existing.Keys)) {
                $properties += [pscustomobject]@{ Name=[string]$key; Value=$Existing[$key] }
            }
        } else {
            $properties = @($Existing.PSObject.Properties | ForEach-Object { [pscustomobject]@{ Name=[string]$_.Name; Value=$_.Value } })
        }
        $converted = @()
        $mapLike = ($properties.Count -gt 0)
        foreach ($property in $properties) {
            $modelId = ([string]$property.Name).Trim()
            if ([string]::IsNullOrWhiteSpace($modelId)) { $mapLike=$false; break }
            $value = $property.Value
            if ($null -eq $value) {
                $entry = [pscustomobject][ordered]@{ id=$modelId; name=$modelId }
            } elseif (Test-StreetJsonObject -Value $value) {
                $entry = Copy-StreetJsonValue -Value $value
                if (-not (Test-StreetObjectProperty -Object $entry -Name 'id')) { Set-StreetObjectProperty -Object $entry -Name 'id' -Value $modelId }
                if (-not (Test-StreetObjectProperty -Object $entry -Name 'name')) { Set-StreetObjectProperty -Object $entry -Name 'name' -Value $modelId }
            } elseif ($value -is [string] -and -not [string]::IsNullOrWhiteSpace(([string]$value).Trim())) {
                $entry = [pscustomobject][ordered]@{ id=$modelId; name=([string]$value).Trim() }
            } else {
                $mapLike=$false
                break
            }
            $converted += $entry
        }
        if ($mapLike) { return @($converted) }
    }

    # Only the isolated portable candidate may discard an unrecognizable legacy
    # catalog. Returning an empty catalog makes the caller rebuild exactly the
    # required Street model; it never broadens a policy or touches live host state.
    if ([string]$env:STREET_ADVISORY_PORTABLE_POLICY_REPAIR -eq '1') {
        $typeName = if ($null -eq $Existing) { 'null' } else { $Existing.GetType().FullName }
        Write-Warning ('models.providers.ollama.models: narrowing ambiguous portable Ollama model catalog ('+$typeName+') to the required Street model only: '+$RequiredModel)
        return @()
    }
    $type = if ($null -eq $Existing) { 'null' } else { $Existing.GetType().FullName }
    throw ('models.providers.ollama.models has unsupported type '+$type+'; refusing ambiguous migration outside isolated portable repair.')
}

function Update-StreetExplicitOllamaCatalogIfPresent {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$OllamaModel,
        [Parameter(Mandatory=$true)][int]$ContextTokens,
        [Parameter(Mandatory=$true)][bool]$Think,
        [Parameter(Mandatory=$true)][string]$KeepAlive,
        [bool]$Reasoning = $true
    )
    if (-not (Test-StreetObjectProperty -Object $Config -Name 'models')) { return [pscustomobject]@{ Explicit=$false; Added=$false; Donor='' } }
    $modelsRoot = Get-StreetObjectProperty -Object $Config -Name 'models'
    if ($null -eq $modelsRoot -or -not (Test-StreetJsonObject -Value $modelsRoot)) { return [pscustomobject]@{ Explicit=$false; Added=$false; Donor='' } }
    if (-not (Test-StreetObjectProperty -Object $modelsRoot -Name 'providers')) { return [pscustomobject]@{ Explicit=$false; Added=$false; Donor='' } }
    $providers = Get-StreetObjectProperty -Object $modelsRoot -Name 'providers'
    if ($null -eq $providers -or -not (Test-StreetJsonObject -Value $providers)) { return [pscustomobject]@{ Explicit=$false; Added=$false; Donor='' } }
    if (-not (Test-StreetObjectProperty -Object $providers -Name 'ollama')) { return [pscustomobject]@{ Explicit=$false; Added=$false; Donor='' } }
    $ollama = Get-StreetObjectProperty -Object $providers -Name 'ollama'
    if ($null -eq $ollama -or -not (Test-StreetJsonObject -Value $ollama)) { throw 'models.providers.ollama is not an object.' }

    $catalog = @()
    if (Test-StreetObjectProperty -Object $ollama -Name 'models') {
        $existing = Get-StreetObjectProperty -Object $ollama -Name 'models'
        $catalog = @(ConvertTo-StreetPortableOllamaCatalog -Existing $existing -RequiredModel $OllamaModel)
    }

    $foundIndex = -1
    $donor = $null
    $donorId = ''
    for ($i=0; $i -lt $catalog.Count; $i++) {
        $candidate = $catalog[$i]
        if (-not (Test-StreetJsonObject -Value $candidate)) { continue }
        $id = if (Test-StreetObjectProperty -Object $candidate -Name 'id') { [string](Get-StreetObjectProperty -Object $candidate -Name 'id') } else { '' }
        if ($id -ieq $OllamaModel) { $foundIndex = $i; break }
        # Any structurally valid existing Ollama entry can donate provider-specific
        # compatibility fields. Do not couple the active DeepSeek route to a retired model.
        if ($null -eq $donor) {
            $donor = $candidate
            $donorId = $id
        }
    }

    $added = $false
    if ($foundIndex -ge 0) {
        $entry = $catalog[$foundIndex]
    } else {
        # Explicit Ollama catalogs disable auto-discovery. New entries therefore
        # need the same complete shape as a model OpenClaw already resolves.
        # Clone one compatible existing local Ollama entry when available, then
        # change only the identity/capability/runtime fields needed for DeepSeek.
        if ($null -ne $donor) {
            $entry = Copy-StreetJsonValue -Value $donor
        } else {
            $entry = [pscustomobject][ordered]@{
                id = $OllamaModel
                name = $OllamaModel
                reasoning = $Reasoning
                input = @('text')
                cost = [pscustomobject][ordered]@{ input=0; output=0; cacheRead=0; cacheWrite=0 }
                contextWindow = $ContextTokens
                maxTokens = 8192
                compat = [pscustomobject][ordered]@{ supportsTools=$true; supportsUsageInStreaming=$true }
            }
        }
        $catalog += $entry
        $added = $true
    }

    Set-StreetObjectProperty -Object $entry -Name 'id' -Value $OllamaModel
    Set-StreetObjectProperty -Object $entry -Name 'name' -Value $OllamaModel
    Set-StreetObjectProperty -Object $entry -Name 'reasoning' -Value $Reasoning
    Set-StreetObjectProperty -Object $entry -Name 'input' -Value @('text')
    Set-StreetObjectProperty -Object $entry -Name 'contextWindow' -Value $ContextTokens
    # Preserve the full substantive output allowance proved by the release policy.
    # Routine brevity is prompt-guided; the model catalog must not silently impose
    # an older lower ceiling left behind by a previous package version.
    Set-StreetObjectProperty -Object $entry -Name 'maxTokens' -Value 8192
    if (-not (Test-StreetObjectProperty -Object $entry -Name 'cost')) {
        Set-StreetObjectProperty -Object $entry -Name 'cost' -Value ([pscustomobject][ordered]@{ input=0; output=0; cacheRead=0; cacheWrite=0 })
    }
    if (-not (Test-StreetObjectProperty -Object $entry -Name 'compat')) {
        Set-StreetObjectProperty -Object $entry -Name 'compat' -Value ([pscustomobject][ordered]@{ supportsTools=$true; supportsUsageInStreaming=$true })
    }
    # F46/current OpenClaw: the active input cap belongs on the per-model catalog.
    # Do not write deprecated agents.defaults.contextTokens.
    Set-StreetObjectProperty -Object $entry -Name 'contextTokens' -Value $ContextTokens
    Set-StreetOllamaRuntimeParams -Owner $entry -ContextTokens $ContextTokens -Think $Think -KeepAlive $KeepAlive -Context ('models.providers.ollama.models[' + $OllamaModel + ']')
    Set-StreetObjectProperty -Object $ollama -Name 'models' -Value @($catalog)
    return [pscustomobject]@{ Explicit=$true; Added=$added; Donor=$donorId }
}

function Get-StreetOpenClawAgentCollection {
    param([Parameter(Mandatory=$true)]$Agents)

    # Modern OpenClaw (including the current v2026.9.x line) uses agents.entries
    # for explicit multi-agent fleets. Prefer that authoritative map when both a
    # migrated entries map and an older agents.list are present; keep list support
    # only as a backward-compatibility fallback. Never invent agent records.
    if (Test-StreetObjectProperty -Object $Agents -Name 'entries') {
        $entries = Get-StreetObjectProperty -Object $Agents -Name 'entries'
        if (-not (Test-StreetJsonObject -Value $entries)) { throw 'agents.entries is not an object.' }
        return [pscustomobject]@{ Kind='entries'; Value=$entries }
    }
    if (Test-StreetObjectProperty -Object $Agents -Name 'list') {
        $list = Get-StreetObjectProperty -Object $Agents -Name 'list'
        if ($null -eq $list) { throw 'agents.list is null.' }
        if (-not ($list -is [System.Array])) { throw 'agents.list is not an array.' }
        return [pscustomobject]@{ Kind='list'; Value=$list }
    }
    throw 'agents has neither a configured list nor entries collection; refusing to invent agent records.'
}

function Get-StreetOpenClawConfiguredAgentRecordId {
    param($Agent,[string]$FallbackId='')
    if ($null -ne $Agent -and (Test-StreetJsonObject -Value $Agent)) {
        if (Test-StreetObjectProperty -Object $Agent -Name 'id') { return ([string](Get-StreetObjectProperty -Object $Agent -Name 'id')).Trim() }
        if (Test-StreetObjectProperty -Object $Agent -Name 'agentId') { return ([string](Get-StreetObjectProperty -Object $Agent -Name 'agentId')).Trim() }
    }
    return $FallbackId
}

function Assert-StreetOpenClawConfiguredAgentSet {
    param([Parameter(Mandatory=$true)]$Collection,[Parameter(Mandatory=$true)][string[]]$ExpectedAgentIds)
    $expected=@($ExpectedAgentIds|ForEach-Object{([string]$_).Trim().ToLowerInvariant()}|Where-Object{$_}|Sort-Object -Unique)
    $rawIds=@()
    if([string]$Collection.Kind -eq 'list'){
        $rawRows=@($Collection.Value)
        foreach($agent in $rawRows){
            if(-not(Test-StreetJsonObject -Value $agent)){throw 'OpenClaw agents.list contains a null/non-object record. Street Advisory requires exactly three valid named agent records.'}
            $id=(Get-StreetOpenClawConfiguredAgentRecordId -Agent $agent).Trim().ToLowerInvariant()
            if([string]::IsNullOrWhiteSpace($id)){throw 'OpenClaw agents.list contains a blank/missing agent id. Street Advisory requires exactly the configured learner, louis, and caine.'}
            $rawIds += $id
        }
    }elseif([string]$Collection.Kind -eq 'entries'){
        $properties=if($Collection.Value -is [System.Collections.IDictionary]){@($Collection.Value.Keys|ForEach-Object{[pscustomobject]@{Name=[string]$_;Value=$Collection.Value[$_]}})}else{@($Collection.Value.PSObject.Properties)}
        foreach($property in $properties){
            $id=([string]$property.Name).Trim().ToLowerInvariant()
            if([string]::IsNullOrWhiteSpace($id) -or $null -eq $property.Value){throw 'OpenClaw agents.entries contains a blank id or null record. Street Advisory requires exactly the configured learner, louis, and caine.'}
            $rawIds += $id
        }
    }else{throw ('Unsupported OpenClaw agent collection kind: '+[string]$Collection.Kind)}
    $configured=@($rawIds|Sort-Object -Unique)
    $duplicates=@($rawIds|Group-Object|Where-Object{$_.Count -gt 1}|ForEach-Object{[string]$_.Name})
    $missing=@($expected|Where-Object{$_ -notin $configured})
    $extra=@($configured|Where-Object{$_ -notin $expected})
    if($rawIds.Count -ne $expected.Count -or $configured.Count -ne $expected.Count -or $duplicates.Count -gt 0 -or $missing.Count -gt 0 -or $extra.Count -gt 0){
        throw ('OpenClaw agent registry must be exactly '+($expected -join ',')+'. rawCount='+[string]$rawIds.Count+'; configured='+($configured -join ',')+'; duplicates='+$(if($duplicates.Count -gt 0){$duplicates -join ','}else{'none'})+'; missing='+$(if($missing.Count -gt 0){$missing -join ','}else{'none'})+'; extra='+$(if($extra.Count -gt 0){$extra -join ','}else{'none'}))
    }
    return $true
}


function Get-StreetOpenClawAgentById {
    param(
        [Parameter(Mandatory=$true)]$Collection,
        [Parameter(Mandatory=$true)][string]$AgentId
    )
    $exact = $null
    if ([string]$Collection.Kind -eq 'list') {
        foreach ($agent in @($Collection.Value)) {
            if (-not (Test-StreetJsonObject -Value $agent)) { continue }
            $id = Get-StreetOpenClawConfiguredAgentRecordId -Agent $agent
            if ($id -ieq $AgentId) { $exact = $agent; break }
        }
    } elseif ([string]$Collection.Kind -eq 'entries') {
        if (Test-StreetObjectProperty -Object $Collection.Value -Name $AgentId) {
            $exact = Get-StreetObjectProperty -Object $Collection.Value -Name $AgentId
            if (-not (Test-StreetJsonObject -Value $exact)) { throw ('agents.entries.' + $AgentId + ' is not an object.') }
        }
    } else {
        throw ('Unsupported OpenClaw agent collection kind: ' + [string]$Collection.Kind)
    }
    # The current release does not alias `main` to Caine. A missing named Caine agent fails closed.
    return $exact
}

function Get-StreetOpenClawAgentContextName {
    param([Parameter(Mandatory=$true)]$Collection,[Parameter(Mandatory=$true)][string]$AgentId)
    if ([string]$Collection.Kind -eq 'list') { return ('agents.list[' + $AgentId + ']') }
    return ('agents.entries.' + $AgentId)
}

function Set-StreetOpenClawLocalModelLeanPolicy {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string[]]$AgentIds,
        [bool]$Enabled = $true
    )
    $agents=Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
    $defaults=Get-StreetOrCreateObjectProperty -Object $agents -Name 'defaults' -Context 'agents'
    $defaultExperimental=Get-StreetOrCreateObjectProperty -Object $defaults -Name 'experimental' -Context 'agents.defaults'
    Set-StreetObjectProperty -Object $defaultExperimental -Name 'localModelLean' -Value $Enabled
    $collection=Get-StreetOpenClawAgentCollection -Agents $agents
    foreach($agentId in $AgentIds){
        $agent=Get-StreetOpenClawAgentById -Collection $collection -AgentId $agentId
        if($null -eq $agent){throw ('Required OpenClaw agent is missing from agents.'+[string]$collection.Kind+': '+$agentId)}
        # Defaults are authoritative unless an agent already has an experimental block.
        # If one exists, set the same value there so an old per-agent override cannot defeat lean mode.
        if(Test-StreetObjectProperty -Object $agent -Name 'experimental'){
            $agentExperimental=Get-StreetOrCreateObjectProperty -Object $agent -Name 'experimental' -Context (Get-StreetOpenClawAgentContextName -Collection $collection -AgentId $agentId)
            Set-StreetObjectProperty -Object $agentExperimental -Name 'localModelLean' -Value $Enabled
        }
    }
}


function ConvertTo-StreetConfigStringArray {
    param($Value)
    if($null -eq $Value){return @()}
    if($Value -is [System.Array]){return @($Value | ForEach-Object{[string]$_})}
    return @([string]$Value)
}

function Set-StreetOpenClawAgentEfficiencyPolicy {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [string[]]$AgentIds=@(),
        $LearnerProfile=$null
    )
    if(@($AgentIds).Count -eq 0){if(-not(Get-Command Get-StreetAdvisoryRequiredAgentIds -CommandType Function -ErrorAction SilentlyContinue)){throw 'ReleaseProfile.ps1 must provide Get-StreetAdvisoryRequiredAgentIds before applying agent policy.'};$AgentIds=@(Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $LearnerProfile)}
    if(-not(Get-Command Get-StreetAdvisoryAgentEfficiencyProfile -CommandType Function -ErrorAction SilentlyContinue)){
        throw 'ReleaseProfile.ps1 must provide Get-StreetAdvisoryAgentEfficiencyProfile before applying agent efficiency policy.'
    }
    $agents=Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
    $collection=Get-StreetOpenClawAgentCollection -Agents $agents
    [void](Assert-StreetOpenClawConfiguredAgentSet -Collection $collection -ExpectedAgentIds $AgentIds)

    # Explicit multi-agent OpenClaw fleets require an ambient/system owner for
    # provider-backed CLI work (for example `infer web search`) and heartbeat/system
    # services. Street Advisory's learner is that owner; Louis and Caine remain
    # explicit named review/manager agents and are never aliased to the system role.
    $ambientOwnerId=''
    foreach($candidateId in $AgentIds){
        if(-not(Get-Command Get-StreetAdvisoryRoleForAgentId -CommandType Function -ErrorAction SilentlyContinue)){throw 'ReleaseProfile.ps1 must provide Get-StreetAdvisoryRoleForAgentId before applying agent policy.'}
        $candidateRole=Get-StreetAdvisoryRoleForAgentId -AgentId $candidateId -LearnerProfile $LearnerProfile
        if($candidateRole -eq 'learner'){
            if(-not[string]::IsNullOrWhiteSpace($ambientOwnerId)){throw 'Street Advisory agent policy resolved more than one learner/system owner.'}
            $ambientOwnerId=([string]$candidateId).Trim()
        }
    }
    if([string]::IsNullOrWhiteSpace($ambientOwnerId)){throw 'Street Advisory agent policy could not resolve the learner/system owner.'}
    $defaults=Get-StreetOrCreateObjectProperty -Object $agents -Name 'defaults' -Context 'agents'
    $systemAgent=Get-StreetOrCreateObjectProperty -Object $defaults -Name 'systemAgent' -Context 'agents.defaults'
    Set-StreetObjectProperty -Object $systemAgent -Name 'agentId' -Value $ambientOwnerId

    foreach($agentId in $AgentIds){
        if(-not(Get-Command Get-StreetAdvisoryRoleForAgentId -CommandType Function -ErrorAction SilentlyContinue)){throw 'ReleaseProfile.ps1 must provide Get-StreetAdvisoryRoleForAgentId before applying agent policy.'};$role=Get-StreetAdvisoryRoleForAgentId -AgentId $agentId -LearnerProfile $LearnerProfile
        if($role -notin @('learner','louis','caine')){throw ('Unsupported Street Advisory configured agent/role: '+$agentId)}
        $agent=Get-StreetOpenClawAgentById -Collection $collection -AgentId $agentId
        if($null -eq $agent){throw ('Required OpenClaw agent is missing: '+$agentId)}
        $contextName=Get-StreetOpenClawAgentContextName -Collection $collection -AgentId $agentId
        $policy=Get-StreetAdvisoryAgentEfficiencyProfile -Role $role

        # Explicit skill lists replace inherited/default skill exposure. This keeps
        # irrelevant skills out of the local 8B model's prompt while preserving the
        # small role-specific capability set Street Advisory actually uses.
        Set-StreetObjectProperty -Object $agent -Name 'skills' -Value @($policy.Skills)

        # A minimal base profile plus a tiny additive list is cheaper and less
        # distracting than sending every OpenClaw tool schema. Existing deny rules
        # remain authoritative. `allow` and `alsoAllow` cannot coexist in one scope.
        $tools=Get-StreetOrCreateObjectProperty -Object $agent -Name 'tools' -Context $contextName
        Remove-StreetObjectProperty -Object $tools -Name 'allow'
        Set-StreetObjectProperty -Object $tools -Name 'profile' -Value ([string]$policy.ToolProfile)
        Set-StreetObjectProperty -Object $tools -Name 'alsoAllow' -Value @($policy.AlsoAllow)

        # Per-agent maxTokens is also mirrored to Ollama's native num_predict so
        # a local reasoning-model runaway cannot consume the provider catalog's full
        # 8K ceiling. Explicit thinking=false reinforces the per-turn --thinking off
        # request. The 50K input/context remains unchanged.
        $params=Get-StreetOrCreateObjectProperty -Object $agent -Name 'params' -Context $contextName
        Set-StreetObjectProperty -Object $params -Name 'maxTokens' -Value ([int]$policy.MaxOutputTokens)
        Set-StreetObjectProperty -Object $params -Name 'num_predict' -Value ([int]$policy.MaxOutputTokens)
        Set-StreetObjectProperty -Object $params -Name 'thinking' -Value $false
    }
    return [pscustomobject]@{Applied=$true;AgentCollection=[string]$collection.Kind}
}

function Test-StreetConfigAgentEfficiencyPolicy {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [string[]]$AgentIds=@(),
        $LearnerProfile=$null
    )
    if(@($AgentIds).Count -eq 0){if(-not(Get-Command Get-StreetAdvisoryRequiredAgentIds -CommandType Function -ErrorAction SilentlyContinue)){throw 'ReleaseProfile.ps1 must provide Get-StreetAdvisoryRequiredAgentIds before applying agent policy.'};$AgentIds=@(Get-StreetAdvisoryRequiredAgentIds -LearnerProfile $LearnerProfile)}
    $errors=@()
    try{
        $agents=Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
        $collection=Get-StreetOpenClawAgentCollection -Agents $agents
        try{[void](Assert-StreetOpenClawConfiguredAgentSet -Collection $collection -ExpectedAgentIds $AgentIds)}catch{$errors += $_.Exception.Message}

        $expectedAmbientOwnerId=''
        foreach($candidateId in $AgentIds){
            if(-not(Get-Command Get-StreetAdvisoryRoleForAgentId -CommandType Function -ErrorAction SilentlyContinue)){throw 'ReleaseProfile.ps1 must provide Get-StreetAdvisoryRoleForAgentId before validating agent policy.'}
            if((Get-StreetAdvisoryRoleForAgentId -AgentId $candidateId -LearnerProfile $LearnerProfile) -eq 'learner'){$expectedAmbientOwnerId=([string]$candidateId).Trim();break}
        }
        $defaults=if(Test-StreetObjectProperty -Object $agents -Name 'defaults'){Get-StreetObjectProperty -Object $agents -Name 'defaults'}else{$null}
        $systemAgent=if($null -ne $defaults -and (Test-StreetObjectProperty -Object $defaults -Name 'systemAgent')){Get-StreetObjectProperty -Object $defaults -Name 'systemAgent'}else{$null}
        if([string]::IsNullOrWhiteSpace($expectedAmbientOwnerId)){$errors += 'learner/system owner could not be resolved'}
        elseif($null -eq $systemAgent -or -not(Test-StreetJsonObject -Value $systemAgent)){$errors += 'agents.defaults.systemAgent is missing'}
        elseif([string](Get-StreetObjectProperty -Object $systemAgent -Name 'agentId') -ine $expectedAmbientOwnerId){$errors += ('agents.defaults.systemAgent.agentId mismatch; expected '+$expectedAmbientOwnerId)}

        foreach($agentId in $AgentIds){
            if(-not(Get-Command Get-StreetAdvisoryRoleForAgentId -CommandType Function -ErrorAction SilentlyContinue)){throw 'ReleaseProfile.ps1 must provide Get-StreetAdvisoryRoleForAgentId before applying agent policy.'};$role=Get-StreetAdvisoryRoleForAgentId -AgentId $agentId -LearnerProfile $LearnerProfile
            if($role -notin @('learner','louis','caine')){$errors += ('unsupported configured agent/role '+$agentId);continue}
            $agent=Get-StreetOpenClawAgentById -Collection $collection -AgentId $agentId
            if($null -eq $agent){$errors += ('missing agent '+$agentId);continue}
            $policy=Get-StreetAdvisoryAgentEfficiencyProfile -Role $role
            $actualSkills=@();if(Test-StreetObjectProperty -Object $agent -Name 'skills'){$actualSkills=@(ConvertTo-StreetConfigStringArray -Value (Get-StreetObjectProperty -Object $agent -Name 'skills'))}
            $expectedSkills=@(ConvertTo-StreetConfigStringArray -Value $policy.Skills)
            if(($actualSkills.Count -ne $expectedSkills.Count) -or (@($expectedSkills|Where-Object{$_ -notin $actualSkills}).Count -gt 0)){$errors += ($agentId+' skills mismatch')}
            $tools=if(Test-StreetObjectProperty -Object $agent -Name 'tools'){Get-StreetObjectProperty -Object $agent -Name 'tools'}else{$null}
            if($null -eq $tools -or -not(Test-StreetJsonObject -Value $tools)){$errors += ($agentId+' tools object missing');continue}
            if([string](Get-StreetObjectProperty -Object $tools -Name 'profile') -ine [string]$policy.ToolProfile){$errors += ($agentId+' tool profile mismatch')}
            if(Test-StreetObjectProperty -Object $tools -Name 'allow'){$errors += ($agentId+' tools.allow conflicts with managed alsoAllow')}
            $actualTools=@();if(Test-StreetObjectProperty -Object $tools -Name 'alsoAllow'){$actualTools=@(ConvertTo-StreetConfigStringArray -Value (Get-StreetObjectProperty -Object $tools -Name 'alsoAllow'))}
            $expectedTools=@(ConvertTo-StreetConfigStringArray -Value $policy.AlsoAllow)
            if(($actualTools.Count -ne $expectedTools.Count) -or (@($expectedTools|Where-Object{$_ -notin $actualTools}).Count -gt 0)){$errors += ($agentId+' tools.alsoAllow mismatch')}
            $params=if(Test-StreetObjectProperty -Object $agent -Name 'params'){Get-StreetObjectProperty -Object $agent -Name 'params'}else{$null}
            if($null -eq $params -or -not(Test-StreetJsonObject -Value $params)){
                $errors += ($agentId+' params object missing')
            }else{
                if([int](Get-StreetObjectProperty -Object $params -Name 'maxTokens') -ne [int]$policy.MaxOutputTokens){$errors += ($agentId+' maxTokens mismatch')}
                if([int](Get-StreetObjectProperty -Object $params -Name 'num_predict') -ne [int]$policy.MaxOutputTokens){$errors += ($agentId+' num_predict mismatch')}
                $thinkingValue=Get-StreetObjectProperty -Object $params -Name 'thinking'
                if($null -eq $thinkingValue -or [bool]$thinkingValue){$errors += ($agentId+' thinking must be explicitly false')}
            }
        }
    }catch{$errors += $_.Exception.Message}
    return [pscustomobject]@{Success=($errors.Count -eq 0);Errors=@($errors|ForEach-Object{$_})}
}

function Set-StreetOpenClawModelRoute {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$OllamaModel,
        [Parameter(Mandatory=$true)][string]$ProviderModel,
        [Parameter(Mandatory=$true)][string[]]$AgentIds,
        [Parameter(Mandatory=$true)][int]$ContextTokens,
        [Parameter(Mandatory=$true)][string]$ThinkingDefault,
        [Parameter(Mandatory=$true)][string]$KeepAlive,
        [bool]$Reasoning = $true,
        [bool]$LocalModelLean = $true,
        [bool]$ApplyAgentEfficiencyPolicy = $true
    )
    $agents = Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
    $defaults = Get-StreetOrCreateObjectProperty -Object $agents -Name 'defaults' -Context 'agents'
    $collection = Get-StreetOpenClawAgentCollection -Agents $agents
    [void](Assert-StreetOpenClawConfiguredAgentSet -Collection $collection -ExpectedAgentIds $AgentIds)

    $resolvedAgents = @{}
    foreach ($agentId in $AgentIds) {
        $agent = Get-StreetOpenClawAgentById -Collection $collection -AgentId $agentId
        if ($null -eq $agent) {
            throw ('Required OpenClaw agent is missing from agents.' + [string]$collection.Kind + ': ' + $agentId)
        }
        $resolvedAgents[$agentId.ToLowerInvariant()] = $agent
    }

    Set-StreetDefaultModelMetadata -Defaults $defaults -ProviderModel $ProviderModel -ContextTokens $ContextTokens -Think $false -KeepAlive $KeepAlive
    Set-StreetObjectProperty -Object $defaults -Name 'model' -Value ([pscustomobject][ordered]@{ primary=$ProviderModel; fallbacks=@() })
    Set-StreetObjectProperty -Object $defaults -Name 'utilityModel' -Value $ProviderModel
    if(Test-StreetObjectProperty -Object $defaults -Name 'contextTokens'){$defaults.PSObject.Properties.Remove('contextTokens')}
    Set-StreetObjectProperty -Object $defaults -Name 'thinkingDefault' -Value $ThinkingDefault
    Set-StreetObjectProperty -Object $defaults -Name 'reasoningDefault' -Value 'off'
    Add-StreetModelToPolicyIfRestricted -Owner $defaults -ModelRef $ProviderModel -Context 'agents.defaults'
    Set-StreetOpenClawLocalModelLeanPolicy -Config $Config -AgentIds $AgentIds -Enabled $LocalModelLean
    if($ApplyAgentEfficiencyPolicy){[void](Set-StreetOpenClawAgentEfficiencyPolicy -Config $Config -AgentIds $AgentIds)}
    if(Get-Command Get-StreetAdvisoryReleaseProfile -CommandType Function -ErrorAction SilentlyContinue){
        $release=Get-StreetAdvisoryReleaseProfile
        [void](Set-StreetOpenClawRuntimeTimeoutPolicy -Config $Config -ProviderTimeoutSeconds ([int]$release.OpenClawProviderTimeoutSeconds) -AgentTimeoutSeconds ([int]$release.OpenClawDefaultAgentTimeoutSeconds) -StuckSessionWarnMs ([int]$release.OpenClawStuckSessionWarnMs) -StuckSessionAbortMs ([int]$release.OpenClawStuckSessionAbortMs) -OllamaModel $OllamaModel -ContextTokens $ContextTokens -KeepAlive $KeepAlive)
    }

    foreach ($agentId in $AgentIds) {
        $agent = $resolvedAgents[$agentId.ToLowerInvariant()]
        $contextName = Get-StreetOpenClawAgentContextName -Collection $collection -AgentId $agentId
        Set-StreetObjectProperty -Object $agent -Name 'model' -Value $ProviderModel
        Set-StreetObjectProperty -Object $agent -Name 'utilityModel' -Value $ProviderModel
        Set-StreetObjectProperty -Object $agent -Name 'thinkingDefault' -Value $ThinkingDefault
        Set-StreetObjectProperty -Object $agent -Name 'reasoningDefault' -Value 'off'
        Add-StreetModelToPolicyIfRestricted -Owner $agent -ModelRef $ProviderModel -Context $contextName
    }

    $catalogResult = Update-StreetExplicitOllamaCatalogIfPresent -Config $Config -OllamaModel $OllamaModel -ContextTokens $ContextTokens -Think $false -KeepAlive $KeepAlive -Reasoning $Reasoning
    Set-StreetObjectProperty -Object $defaults -Name 'pdfModel' -Value $ProviderModel
    return [pscustomobject]@{ Explicit=$catalogResult.Explicit; Added=$catalogResult.Added; Donor=[string]$catalogResult.Donor; AgentCollection=[string]$collection.Kind }
}

function Test-StreetConfigModelRoute {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$ExpectedProviderModel,
        [Parameter(Mandatory=$true)][string[]]$AgentIds,
        [Parameter(Mandatory=$true)][int]$ExpectedContextTokens,
        [Parameter(Mandatory=$true)][string]$ExpectedThinkingDefault,
        [bool]$ExpectedLocalModelLean = $true
    )
    $errors = @()
    try {
        $agents = Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
        $defaults = Get-StreetRequiredObjectProperty -Object $agents -Name 'defaults' -Context 'agents'
        $collection = Get-StreetOpenClawAgentCollection -Agents $agents
        try{[void](Assert-StreetOpenClawConfiguredAgentSet -Collection $collection -ExpectedAgentIds $AgentIds)}catch{$errors += $_.Exception.Message}
        $defaultModel = Get-StreetObjectProperty -Object $defaults -Name 'model'
        $primary = ''
        $fallbacks = @()
        if ($defaultModel -is [string]) {
            $primary = [string]$defaultModel
        } elseif (Test-StreetJsonObject -Value $defaultModel) {
            $primary = [string](Get-StreetObjectProperty -Object $defaultModel -Name 'primary')
            $fallbackValue = Get-StreetObjectProperty -Object $defaultModel -Name 'fallbacks'
            if ($null -ne $fallbackValue) { $fallbacks = @($fallbackValue) }
        }
        if ($primary -ine $ExpectedProviderModel) { $errors += ('agents.defaults.model primary is ' + $primary) }
        if ($fallbacks.Count -ne 0) { $errors += 'agents.defaults.model still contains fallbacks' }
        if ([string](Get-StreetObjectProperty -Object $defaults -Name 'utilityModel') -ine $ExpectedProviderModel) { $errors += 'agents.defaults.utilityModel mismatch' }
        if (Test-StreetObjectProperty -Object $defaults -Name 'contextTokens') { $errors += 'agents.defaults.contextTokens is deprecated and should be absent' }
        if ([string](Get-StreetObjectProperty -Object $defaults -Name 'thinkingDefault') -ine $ExpectedThinkingDefault) { $errors += 'agents.defaults.thinkingDefault mismatch' }
        if ([string](Get-StreetObjectProperty -Object $defaults -Name 'reasoningDefault') -ine 'off') { $errors += 'agents.defaults.reasoningDefault mismatch' }
        if ([string](Get-StreetObjectProperty -Object $defaults -Name 'pdfModel') -ine $ExpectedProviderModel) { $errors += 'agents.defaults.pdfModel mismatch' }
        $experimental=Get-StreetObjectProperty -Object $defaults -Name 'experimental'
        if($null -eq $experimental -or -not(Test-StreetJsonObject -Value $experimental) -or [bool](Get-StreetObjectProperty -Object $experimental -Name 'localModelLean') -ne $ExpectedLocalModelLean){$errors += 'agents.defaults.experimental.localModelLean mismatch'}
        foreach ($agentId in $AgentIds) {
            $agent = Get-StreetOpenClawAgentById -Collection $collection -AgentId $agentId
            if ($null -eq $agent) { $errors += ('missing agent ' + $agentId + ' from agents.' + [string]$collection.Kind); continue }
            $agentModel = Get-StreetObjectProperty -Object $agent -Name 'model'
            $agentPrimary = if ($agentModel -is [string]) { [string]$agentModel } elseif (Test-StreetJsonObject -Value $agentModel) { [string](Get-StreetObjectProperty -Object $agentModel -Name 'primary') } else { '' }
            if ($agentPrimary -ine $ExpectedProviderModel) { $errors += ($agentId + '.model mismatch') }
            if ([string](Get-StreetObjectProperty -Object $agent -Name 'utilityModel') -ine $ExpectedProviderModel) { $errors += ($agentId + '.utilityModel mismatch') }
            if ([string](Get-StreetObjectProperty -Object $agent -Name 'thinkingDefault') -ine $ExpectedThinkingDefault) { $errors += ($agentId + '.thinkingDefault mismatch') }
            if ([string](Get-StreetObjectProperty -Object $agent -Name 'reasoningDefault') -ine 'off') { $errors += ($agentId + '.reasoningDefault mismatch') }
        }
    } catch {
        $errors += $_.Exception.Message
    }
    return [pscustomobject]@{ Success=($errors.Count -eq 0); Errors=@($errors | ForEach-Object{$_}) }
}

. (Join-Path $PSScriptRoot 'OpenClawCapabilities.ps1')

# Legacy OpenClaw compatibility is intentionally isolated from the general
# Street model/runtime mutation code. Keep this load at the end so the shared
# JSON/agent helper functions above are available to the compatibility module.
$streetOpenClawCompatibilityPath=Join-Path $PSScriptRoot 'OpenClawConfigCompatibility.ps1'
if(-not(Test-Path -LiteralPath $streetOpenClawCompatibilityPath -PathType Leaf)){
    throw ('Required OpenClaw compatibility module is missing: '+$streetOpenClawCompatibilityPath)
}
. $streetOpenClawCompatibilityPath

