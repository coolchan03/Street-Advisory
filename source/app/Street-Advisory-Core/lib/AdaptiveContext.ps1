function Get-StreetAdaptiveContextPlan {
    param(
        [Parameter(Mandatory=$true)][string]$AgentId,
        [Parameter(Mandatory=$true)][string]$SessionLabel,
        [AllowEmptyString()][string]$SystemPrompt='',
        [AllowEmptyString()][string]$UserPrompt='',
        [int]$MaxOutputTokens=2048,
        [Parameter(Mandatory=$true)]$ReleaseProfile,
        [ValidateSet('auto','standard','extended')][string]$ContextHint='auto'
    )

    $preferred=[Math]::Max(1024,[int]$ReleaseProfile.PreferredContextTokens)
    $standard=if($null -ne $ReleaseProfile.PSObject.Properties['AdaptiveStandardContextTokens']){[int]$ReleaseProfile.AdaptiveStandardContextTokens}else{32000}
    $extended=if($null -ne $ReleaseProfile.PSObject.Properties['AdaptiveExtendedContextTokens']){[int]$ReleaseProfile.AdaptiveExtendedContextTokens}else{$preferred}
    $reserve=if($null -ne $ReleaseProfile.PSObject.Properties['AdaptiveContextSafetyReserveTokens']){[int]$ReleaseProfile.AdaptiveContextSafetyReserveTokens}else{4096}
    $trigger=if($null -ne $ReleaseProfile.PSObject.Properties['AdaptiveContextExtendedTriggerTokens']){[int]$ReleaseProfile.AdaptiveContextExtendedTriggerTokens}else{24000}
    $maximumRequired=if($null -ne $ReleaseProfile.PSObject.Properties['AdaptiveContextMaximumRequiredTokens']){[int]$ReleaseProfile.AdaptiveContextMaximumRequiredTokens}else{46000}

    $standard=[Math]::Min($preferred,[Math]::Max(8192,$standard))
    $extended=[Math]::Min($preferred,[Math]::Max($standard,$extended))
    $reserve=[Math]::Max(1024,$reserve)
    $trigger=[Math]::Max(8192,[Math]::Min($extended-$reserve,$trigger))
    $maximumRequired=[Math]::Max($trigger,[Math]::Min($extended-$reserve,$maximumRequired))
    $maxOutput=[Math]::Max(1,$MaxOutputTokens)

    $hostContextCap=0
    if(-not[string]::IsNullOrWhiteSpace([string]$env:STREET_ADVISORY_HOST_CONTEXT_CAP)){
        $parsedHostContextCap=0
        if(-not [int]::TryParse([string]$env:STREET_ADVISORY_HOST_CONTEXT_CAP,[ref]$parsedHostContextCap) -or $parsedHostContextCap -lt 4096){
            throw 'HOST_CONTEXT_LIMIT is invalid. Re-run portable startup so host admission can establish a safe context ceiling.'
        }
        $hostContextCap=[int]$parsedHostContextCap
        $standard=[Math]::Min($standard,$hostContextCap)
        $extended=[Math]::Min($extended,$hostContextCap)
        $maximumRequired=[Math]::Min($maximumRequired,$hostContextCap)
    }

    # Ollama returns authoritative prompt_eval_count after completion. Before launch,
    # use a conservative character estimate and keep a fixed reserve for tokenizer
    # variance, role policy, and response completion. The selector never truncates.
    $promptChars=([string]$SystemPrompt).Length+([string]$UserPrompt).Length
    $packet=[string]$SystemPrompt+[string]$UserPrompt
    $estimateMethod='character-heuristic-4'
    $estimatedPromptTokens=[int][Math]::Ceiling(([double]$promptChars)/4.0)
    $nonLatin=[regex]::Matches($packet,'[^\x00-\x7F]').Count
    $numeric=[regex]::Matches($packet,'[0-9|\t]').Count
    if($promptChars -gt 0 -and ($nonLatin/[double]$promptChars) -gt 0.05){
        $estimatedPromptTokens=[Text.Encoding]::UTF8.GetByteCount($packet);$estimateMethod='utf8-byte-conservative-bound'
    }elseif($promptChars -gt 0 -and ($numeric/[double]$promptChars) -gt 0.20){
        $estimatedPromptTokens=[int][Math]::Ceiling($promptChars/2.0);$estimateMethod='dense-numeric-character-heuristic-2'
    }
    $estimatedRequiredTokens=$estimatedPromptTokens+$maxOutput+$reserve

    if($hostContextCap -gt 0 -and $estimatedRequiredTokens -gt $hostContextCap){
        throw ('HOST_CONTEXT_LIMIT: estimated required context '+[string]$estimatedRequiredTokens+' exceeds this host context cap of '+[string]$hostContextCap+' tokens. Street will not truncate the prompt; use a stronger host or split the work into smaller evidence packets.')
    }
    if($estimatedRequiredTokens -gt $maximumRequired){
        throw ('Adaptive context refused an estimated required context of '+[string]$estimatedRequiredTokens+' tokens because the safe packet ceiling is '+[string]$maximumRequired+'. Split the PDF section or reduce controller-supplied evidence without discarding provenance.')
    }

    $label=([string]$SessionLabel).ToLowerInvariant()
    $forceExtended=($ContextHint -eq 'extended' -or $label -match 'self-test-long-context|book-final-|calibration-(?:louis|caine)-deep|deep-audit')
    $sizeExtended=($estimatedRequiredTokens -gt $trigger)
    $useExtended=($forceExtended -or $sizeExtended)
    $contextTokens=if($useExtended){$extended}else{$standard}
    if($hostContextCap -gt 0){$contextTokens=[Math]::Min($contextTokens,$hostContextCap)}
    $tier=if($useExtended){'EXTENDED50K'}else{'STANDARD32K'}

    $reasons=New-Object 'System.Collections.Generic.List[string]'
    if($ContextHint -eq 'extended'){$reasons.Add('workflow-complexity-hint')}
    elseif($ContextHint -eq 'standard'){$reasons.Add('workflow-standard-hint')}
    else{$reasons.Add('automatic')}
    if($label -match 'self-test-long-context|book-final-|calibration-(?:louis|caine)-deep|deep-audit'){$reasons.Add('consequential-or-long-session')}
    if($sizeExtended){$reasons.Add('packet-size')}
    if(-not $useExtended){$reasons.Add('packet-fits-standard-headroom')}

    return [pscustomobject]@{
        EstimateMethod=$estimateMethod
        ExactTokenCountAvailable=$false
        ContextTokens=[int]$contextTokens
        Tier=$tier
        EstimatedPromptTokens=[int]$estimatedPromptTokens
        EstimatedRequiredTokens=[int]$estimatedRequiredTokens
        SafetyReserveTokens=[int]$reserve
        MaximumRequiredTokens=[int]$maximumRequired
        HostContextCapTokens=[int]$hostContextCap
        Reason=($reasons -join ',')
        Hint=$ContextHint
    }
}
