# Street Advisory portable OpenClaw compatibility boundary.
#
# This module has one job: turn deterministic legacy OpenClaw configuration
# shapes into current schema-safe values inside an isolated candidate. It does
# not own Street's model route, timeout policy, Gateway lifecycle, or durable
# commit. Those remain in OpenClawConfigMutation.ps1 / portable startup.
#
# Important rule: PowerShell transport/serialization debris such as repeated
# { value, Count } wrappers is NOT semantic configuration. Optional model
# selectors may be removed in portable recovery mode when that debris prevents
# safe interpretation. Security-sensitive allow/deny arrays remain fail-closed.

function Get-StreetOpenClawObjectProperties {
    param([Parameter(Mandatory=$true)]$Value)
    $properties=@()
    if($Value -is [System.Collections.IDictionary]){
        foreach($key in @($Value.Keys)){
            $properties += [pscustomobject]@{Name=[string]$key;Value=$Value[$key]}
        }
    }elseif($Value -is [pscustomobject]){
        $properties=@($Value.PSObject.Properties | ForEach-Object {
            [pscustomobject]@{Name=[string]$_.Name;Value=$_.Value}
        })
    }
    return @($properties)
}

function Unwrap-StreetOpenClawTransportValue {
    param(
        $Value,
        [Parameter(Mandatory=$true)][string]$Context,
        [int]$MaxDepth = 16
    )

    $current=$Value
    for($depth=0;$depth -lt $MaxDepth;$depth++){
        if($null -eq $current -or -not(Test-StreetJsonObject -Value $current)){
            return [pscustomobject]@{Value=$current;Depth=$depth}
        }
        $properties=@(Get-StreetOpenClawObjectProperties -Value $current)
        if($properties.Count -ne 2){return [pscustomobject]@{Value=$current;Depth=$depth}}
        $valueProperties=@($properties|Where-Object{[string]$_.Name -ieq 'value'})
        $countProperties=@($properties|Where-Object{[string]$_.Name -ieq 'Count'})
        if($valueProperties.Count -ne 1 -or $countProperties.Count -ne 1){
            return [pscustomobject]@{Value=$current;Depth=$depth}
        }
        $parsedCount=0
        if(-not [int]::TryParse(([string]$countProperties[0].Value),[ref]$parsedCount) -or $parsedCount -lt 0){
            throw ($Context+' transport wrapper Count must be a non-negative integer; refusing malformed transport metadata.')
        }
        # Count is transport metadata only. Historical Windows/PowerShell
        # serialization produced stale/mismatched Count values and repeated
        # exact {value, Count} shells. Never use Count to infer semantic length.
        $current=$valueProperties[0].Value
    }

    # Exactly MaxDepth wrappers are allowed if the next value is semantic. A
    # further exact wrapper indicates corrupted/runaway transport nesting.
    if($null -ne $current -and (Test-StreetJsonObject -Value $current)){
        $properties=@(Get-StreetOpenClawObjectProperties -Value $current)
        if($properties.Count -eq 2){
            $hasValue=@($properties|Where-Object{[string]$_.Name -ieq 'value'}).Count -eq 1
            $hasCount=@($properties|Where-Object{[string]$_.Name -ieq 'Count'}).Count -eq 1
            if($hasValue -and $hasCount){throw ($Context+' transport wrapper depth exceeds '+[string]$MaxDepth+'; refusing runaway transport nesting.')}
        }
    }
    return [pscustomobject]@{Value=$current;Depth=$MaxDepth}
}

function ConvertTo-StreetOpenClawStringArray {
    param(
        $Value,
        [Parameter(Mandatory=$true)][string]$Context
    )

    if($null -eq $Value){
        $empty=[object[]]@()
        Write-Output -NoEnumerate $empty
        return
    }

    $normalized=@()
    if($Value -is [System.Array]){
        foreach($item in @($Value)){
            if(-not($item -is [string]) -or [string]::IsNullOrWhiteSpace(([string]$item).Trim())){
                throw ($Context+' contains a non-string or blank array item; refusing ambiguous migration.')
            }
            $normalized += ([string]$item).Trim()
        }
    }elseif($Value -is [string]){
        $single=([string]$Value).Trim()
        if([string]::IsNullOrWhiteSpace($single)){
            throw ($Context+' contains a blank scalar; refusing ambiguous migration.')
        }
        $normalized=@($single)
    }elseif(($Value -is [System.Collections.IDictionary]) -or ($Value -is [pscustomobject])){
        $properties=@(Get-StreetOpenClawObjectProperties -Value $Value)
        if($properties.Count -eq 0){
            $normalized=@()
        }else{
            $arrayLike=$true
            foreach($property in $properties){
                if((([string]$property.Name) -notmatch '^\d+$') -or -not($property.Value -is [string]) -or [string]::IsNullOrWhiteSpace(([string]$property.Value).Trim())){
                    $arrayLike=$false
                    break
                }
            }
            if($arrayLike){
                $normalized=@($properties | Sort-Object {[int]$_.Name} | ForEach-Object {([string]$_.Value).Trim()})
            }else{
                $booleanSet=$true
                foreach($property in $properties){
                    if(-not($property.Value -is [bool]) -or [string]::IsNullOrWhiteSpace(([string]$property.Name).Trim())){
                        $booleanSet=$false
                        break
                    }
                }
                if($booleanSet){
                    $normalized=@($properties | Where-Object {[bool]$_.Value} | ForEach-Object {([string]$_.Name).Trim()})
                }else{
                    $typeName=$Value.GetType().FullName
                    $keys=@($properties | ForEach-Object {[string]$_.Name})
                    $keySummary=if($keys.Count -gt 0){$keys -join ','}else{'<empty>'}
                    throw ($Context+' has unsupported legacy array shape '+$typeName+' with keys ['+$keySummary+']; refusing ambiguous migration.')
                }
            }
        }
    }else{
        $typeName=$Value.GetType().FullName
        throw ($Context+' has unsupported array value type '+$typeName+'; refusing ambiguous migration.')
    }

    $result=[object[]]@($normalized | Select-Object -Unique)
    Write-Output -NoEnumerate $result
}

function Repair-StreetOpenClawArrayProperty {
    param(
        [Parameter(Mandatory=$true)]$Owner,
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$Context
    )
    if(-not(Test-StreetObjectProperty -Object $Owner -Name $Name)){return $false}
    $current=Get-StreetObjectProperty -Object $Owner -Name $Name
    if($null -eq $current){
        Remove-StreetObjectProperty -Object $Owner -Name $Name
        Write-Verbose ($Context+'.'+$Name+': removed null optional array value.')
        return $true
    }
    $transport=Unwrap-StreetOpenClawTransportValue -Value $current -Context ($Context+'.'+$Name)
    $current=$transport.Value
    $normalized=ConvertTo-StreetOpenClawStringArray -Value $current -Context ($Context+'.'+$Name)
    Set-StreetObjectProperty -Object $Owner -Name $Name -Value ([object[]]@($normalized))
    return $true
}

function Remove-StreetInvalidOptionalModelSelector {
    param(
        [Parameter(Mandatory=$true)]$Owner,
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$Context,
        [Parameter(Mandatory=$true)][string]$Reason
    )
    Remove-StreetObjectProperty -Object $Owner -Name $Name
    Write-Warning ($Context+'.'+$Name+': removed invalid optional model selector from isolated portable candidate. '+$Reason)
    return $true
}

function Repair-StreetOpenClawModelSelector {
    param(
        [Parameter(Mandatory=$true)]$Owner,
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][string]$Context,
        [switch]$RemoveInvalidOptional
    )
    if(-not(Test-StreetObjectProperty -Object $Owner -Name $Name)){return $false}
    $value=Get-StreetObjectProperty -Object $Owner -Name $Name
    $transport=Unwrap-StreetOpenClawTransportValue -Value $value -Context ($Context+'.'+$Name)
    $value=$transport.Value
    $transportChanged=([int]$transport.Depth -gt 0)

    if($null -eq $value){
        Remove-StreetObjectProperty -Object $Owner -Name $Name
        Write-Verbose ($Context+'.'+$Name+': removed null optional model selector.')
        return $true
    }

    if($value -is [string]){
        $scalar=([string]$value).Trim()
        if([string]::IsNullOrWhiteSpace($scalar)){
            Remove-StreetObjectProperty -Object $Owner -Name $Name
            Write-Verbose ($Context+'.'+$Name+': removed blank optional model selector.')
            return $true
        }
        if($transportChanged -or $scalar -cne [string]$value){
            Set-StreetObjectProperty -Object $Owner -Name $Name -Value $scalar
            return $true
        }
        return $false
    }

    if(-not(Test-StreetJsonObject -Value $value)){
        $reason='unsupported model-selector type '+$value.GetType().FullName+'.'
        if($RemoveInvalidOptional){return (Remove-StreetInvalidOptionalModelSelector -Owner $Owner -Name $Name -Context $Context -Reason $reason)}
        throw ($Context+'.'+$Name+' has '+$reason+' refusing ambiguous migration.')
    }

    $hasPrimary=Test-StreetObjectProperty -Object $value -Name 'primary'
    $hasFallbacks=Test-StreetObjectProperty -Object $value -Name 'fallbacks'

    if($hasPrimary -or $hasFallbacks){
        $selectorProperties=@(Get-StreetOpenClawObjectProperties -Value $value | ForEach-Object {[string]$_.Name})
        foreach($selectorKey in $selectorProperties){
            if($selectorKey -notin @('primary','fallbacks')){
                $reason='contains unsupported selector key '+$selectorKey+'.'
                if($RemoveInvalidOptional){return (Remove-StreetInvalidOptionalModelSelector -Owner $Owner -Name $Name -Context $Context -Reason $reason)}
                throw ($Context+'.'+$Name+' '+$reason+' refusing ambiguous migration.')
            }
        }

        $primaryValue=if($hasPrimary){Get-StreetObjectProperty -Object $value -Name 'primary'}else{$null}
        if($null -ne $primaryValue -and -not($primaryValue -is [string])){
            $reason='primary is not a string.'
            if($RemoveInvalidOptional){return (Remove-StreetInvalidOptionalModelSelector -Owner $Owner -Name $Name -Context $Context -Reason $reason)}
            throw ($Context+'.'+$Name+'.primary is not a string; refusing ambiguous migration.')
        }
        $primary=if($null -eq $primaryValue){''}else{([string]$primaryValue).Trim()}

        $fallbacks=[object[]]@()
        if($hasFallbacks){
            $fallbackValue=Get-StreetObjectProperty -Object $value -Name 'fallbacks'
            if($null -ne $fallbackValue){
                try{
                    $fallbackTransport=Unwrap-StreetOpenClawTransportValue -Value $fallbackValue -Context ($Context+'.'+$Name+'.fallbacks')
                    $fallbackValue=$fallbackTransport.Value
                    $fallbacks=[object[]]@(ConvertTo-StreetOpenClawStringArray -Value $fallbackValue -Context ($Context+'.'+$Name+'.fallbacks'))
                }catch{
                    if($RemoveInvalidOptional){return (Remove-StreetInvalidOptionalModelSelector -Owner $Owner -Name $Name -Context $Context -Reason $_.Exception.Message)}
                    throw
                }
            }
        }

        if([string]::IsNullOrWhiteSpace($primary)){
            if($fallbacks.Count -eq 0){
                Remove-StreetObjectProperty -Object $Owner -Name $Name
                Write-Verbose ($Context+'.'+$Name+': removed empty optional model selector.')
                return $true
            }
            $primary=[string]$fallbacks[0]
            if($fallbacks.Count -gt 1){$fallbacks=[object[]]@($fallbacks[1..($fallbacks.Count-1)])}else{$fallbacks=[object[]]@()}
        }

        $selector=[pscustomobject][ordered]@{primary=$primary;fallbacks=[object[]]@($fallbacks)}
        Set-StreetObjectProperty -Object $Owner -Name $Name -Value $selector
        return $true
    }

    # Deterministic legacy selector maps (numeric keys / boolean sets) can still
    # be canonicalized after the separate transport-unwrapping boundary above.
    # Unsupported semantic shapes are removed only when the caller explicitly
    # marks this selector as optional portable state.
    try{
        $items=[object[]]@(ConvertTo-StreetOpenClawStringArray -Value $value -Context ($Context+'.'+$Name))
    }catch{
        if($RemoveInvalidOptional){return (Remove-StreetInvalidOptionalModelSelector -Owner $Owner -Name $Name -Context $Context -Reason $_.Exception.Message)}
        throw ($Context+'.'+$Name+' has an invalid legacy model selector; refusing ambiguous migration. '+$_.Exception.Message)
    }
    if($items.Count -eq 0){
        Remove-StreetObjectProperty -Object $Owner -Name $Name
        return $true
    }
    $primary=[string]$items[0]
    $fallbacks=if($items.Count -gt 1){[object[]]@($items[1..($items.Count-1)])}else{[object[]]@()}
    Set-StreetObjectProperty -Object $Owner -Name $Name -Value ([pscustomobject][ordered]@{primary=$primary;fallbacks=$fallbacks})
    return $true
}

function Repair-StreetOpenClawToolPolicyArrays {
    param(
        [Parameter(Mandatory=$true)]$Tools,
        [Parameter(Mandatory=$true)][string]$Context
    )
    foreach($name in @('allow','deny','alsoAllow')){
        [void](Repair-StreetOpenClawArrayProperty -Owner $Tools -Name $name -Context $Context)
    }
    if(Test-StreetObjectProperty -Object $Tools -Name 'byProvider'){
        $byProvider=Get-StreetObjectProperty -Object $Tools -Name 'byProvider'
        if($null -ne $byProvider){
            if(-not(Test-StreetJsonObject -Value $byProvider)){throw ($Context+'.byProvider is not an object.')}
            $providers=@(Get-StreetOpenClawObjectProperties -Value $byProvider)
            foreach($provider in $providers){
                if($null -eq $provider.Value){continue}
                if(-not(Test-StreetJsonObject -Value $provider.Value)){throw ($Context+'.byProvider.'+[string]$provider.Name+' is not an object.')}
                foreach($name in @('allow','deny','alsoAllow')){
                    [void](Repair-StreetOpenClawArrayProperty -Owner $provider.Value -Name $name -Context ($Context+'.byProvider.'+[string]$provider.Name))
                }
            }
        }
    }
}

function Repair-StreetOpenClawLegacySchemaShapes {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [switch]$RemoveInvalidOptionalSelectors
    )
    $before=ConvertTo-StreetOpenClawConfigJson -Config $Config

    if(Test-StreetObjectProperty -Object $Config -Name 'agents'){
        $agents=Get-StreetObjectProperty -Object $Config -Name 'agents'
        if($null -ne $agents -and (Test-StreetJsonObject -Value $agents)){
            if(Test-StreetObjectProperty -Object $agents -Name 'defaults'){
                $defaults=Get-StreetObjectProperty -Object $agents -Name 'defaults'
                if($null -ne $defaults -and (Test-StreetJsonObject -Value $defaults)){
                    [void](Repair-StreetOpenClawModelSelector -Owner $defaults -Name 'imageModel' -Context 'agents.defaults' -RemoveInvalidOptional:$RemoveInvalidOptionalSelectors)
                    [void](Repair-StreetOpenClawModelSelector -Owner $defaults -Name 'pdfModel' -Context 'agents.defaults' -RemoveInvalidOptional:$RemoveInvalidOptionalSelectors)
                }
            }

            $collection=Get-StreetOpenClawAgentCollection -Agents $agents
            $agentRows=@()
            if([string]$collection.Kind -eq 'list'){
                foreach($agent in @($collection.Value)){
                    if($null -eq $agent -or -not(Test-StreetJsonObject -Value $agent)){continue}
                    $agentId=Get-StreetOpenClawConfiguredAgentRecordId -Agent $agent
                    if([string]::IsNullOrWhiteSpace([string]$agentId)){continue}
                    $agentRows += [pscustomobject]@{Id=[string]$agentId;Agent=$agent}
                }
            }elseif([string]$collection.Kind -eq 'entries'){
                foreach($entry in @(Get-StreetOpenClawObjectProperties -Value $collection.Value)){
                    if([string]::IsNullOrWhiteSpace([string]$entry.Name) -or $null -eq $entry.Value -or -not(Test-StreetJsonObject -Value $entry.Value)){continue}
                    $agentRows += [pscustomobject]@{Id=[string]$entry.Name;Agent=$entry.Value}
                }
            }else{
                throw ('Unsupported OpenClaw agent collection kind: '+[string]$collection.Kind)
            }

            foreach($row in $agentRows){
                $agent=$row.Agent
                $agentId=[string]$row.Id
                if(Test-StreetObjectProperty -Object $agent -Name 'tools'){
                    $agentTools=Get-StreetObjectProperty -Object $agent -Name 'tools'
                    if($null -ne $agentTools){
                        if(-not(Test-StreetJsonObject -Value $agentTools)){throw ((Get-StreetOpenClawAgentContextName -Collection $collection -AgentId $agentId)+'.tools is not an object.')}
                        Repair-StreetOpenClawToolPolicyArrays -Tools $agentTools -Context ((Get-StreetOpenClawAgentContextName -Collection $collection -AgentId $agentId)+'.tools')
                    }
                }
            }
        }
    }

    if(Test-StreetObjectProperty -Object $Config -Name 'tools'){
        $tools=Get-StreetObjectProperty -Object $Config -Name 'tools'
        if($null -ne $tools){
            if(-not(Test-StreetJsonObject -Value $tools)){throw 'tools is not an object.'}
            Repair-StreetOpenClawToolPolicyArrays -Tools $tools -Context 'tools'
        }
    }

    if(Test-StreetObjectProperty -Object $Config -Name 'gateway'){
        $gateway=Get-StreetObjectProperty -Object $Config -Name 'gateway'
        if($null -ne $gateway -and (Test-StreetJsonObject -Value $gateway) -and (Test-StreetObjectProperty -Object $gateway -Name 'nodes')){
            $nodes=Get-StreetObjectProperty -Object $gateway -Name 'nodes'
            if($null -ne $nodes -and (Test-StreetJsonObject -Value $nodes) -and (Test-StreetObjectProperty -Object $nodes -Name 'commands')){
                $commands=Get-StreetObjectProperty -Object $nodes -Name 'commands'
                if($null -ne $commands){
                    if(-not(Test-StreetJsonObject -Value $commands)){throw 'gateway.nodes.commands is not an object.'}
                    foreach($name in @('allow','deny')){
                        [void](Repair-StreetOpenClawArrayProperty -Owner $commands -Name $name -Context 'gateway.nodes.commands')
                    }
                }
            }
        }
    }

    if(Test-StreetObjectProperty -Object $Config -Name 'plugins'){
        $plugins=Get-StreetObjectProperty -Object $Config -Name 'plugins'
        if($null -ne $plugins){
            if(-not(Test-StreetJsonObject -Value $plugins)){throw 'plugins is not an object.'}
            foreach($name in @('allow','deny')){
                [void](Repair-StreetOpenClawArrayProperty -Owner $plugins -Name $name -Context 'plugins')
            }
            if(Test-StreetObjectProperty -Object $plugins -Name 'load'){
                $load=Get-StreetObjectProperty -Object $plugins -Name 'load'
                if($null -ne $load){
                    if(-not(Test-StreetJsonObject -Value $load)){throw 'plugins.load is not an object.'}
                    [void](Repair-StreetOpenClawArrayProperty -Owner $load -Name 'paths' -Context 'plugins.load')
                }
            }
        }
    }

    $after=ConvertTo-StreetOpenClawConfigJson -Config $Config
    return [pscustomobject]@{Applied=$true;Changed=($after.Trim() -cne $before.Trim())}
}

function Repair-StreetOpenClawCompatibilityToFixedPoint {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [switch]$RemoveInvalidOptionalSelectors,
        [ValidateRange(1,8)][int]$MaxPasses=4
    )
    $previous=ConvertTo-StreetOpenClawConfigJson -Config $Config
    for($pass=1;$pass -le $MaxPasses;$pass++){
        [void](Repair-StreetOpenClawLegacySchemaShapes -Config $Config -RemoveInvalidOptionalSelectors:$RemoveInvalidOptionalSelectors)
        $current=ConvertTo-StreetOpenClawConfigJson -Config $Config
        if($current.Trim() -ceq $previous.Trim()){
            return [pscustomobject]@{Applied=$true;Stable=$true;Passes=$pass}
        }
        $previous=$current
    }
    throw ('OpenClaw compatibility canonicalization did not converge within '+[string]$MaxPasses+' bounded passes; refusing a self-mutating candidate.')
}

function Assert-StreetOpenClawCompatibilityIdempotent {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [switch]$RemoveInvalidOptionalSelectors
    )
    $before=ConvertTo-StreetOpenClawConfigJson -Config $Config
    $copy=Copy-StreetJsonValue -Value $Config
    [void](Repair-StreetOpenClawLegacySchemaShapes -Config $copy -RemoveInvalidOptionalSelectors:$RemoveInvalidOptionalSelectors)
    $after=ConvertTo-StreetOpenClawConfigJson -Config $copy
    if($before.Trim() -cne $after.Trim()){
        throw 'OpenClaw compatibility canonicalization is not idempotent; refusing to validate or commit a self-mutating candidate.'
    }
    return [pscustomobject]@{Success=$true;Stable=$true}
}
