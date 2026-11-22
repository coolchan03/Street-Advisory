# Deterministic arithmetic checks for Street Advisory.
# This is controller code, not a model tool: it works even when the local Ollama
# model has no tool-calling template. It never executes source text as code.

function ConvertTo-StreetDecimalToken {
    param([Parameter(Mandatory=$true)][string]$Token)
    $clean=([string]$Token).Trim().Replace('$','').Replace(',','')
    $value=[decimal]0
    if(-not [decimal]::TryParse($clean,[System.Globalization.NumberStyles]::Number,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$value)){
        throw ('Invalid bounded numeric token: '+$Token)
    }
    return $value
}

function Format-StreetDecimalValue {
    param([Parameter(Mandatory=$true)][decimal]$Value)
    return $Value.ToString('0.############################',[System.Globalization.CultureInfo]::InvariantCulture)
}

function Invoke-StreetDeterministicBinaryMath {
    param(
        [Parameter(Mandatory=$true)][decimal]$Left,
        [Parameter(Mandatory=$true)][ValidateSet('add','subtract','multiply','divide')][string]$Operation,
        [Parameter(Mandatory=$true)][decimal]$Right
    )
    switch($Operation){
        'add' { return [decimal]($Left+$Right) }
        'subtract' { return [decimal]($Left-$Right) }
        'multiply' { return [decimal]($Left*$Right) }
        'divide' { if($Right -eq [decimal]0){throw 'Division by zero is not allowed.'};return [decimal]($Left/$Right) }
    }
}

function Get-StreetDecimalTolerance {
    param([Parameter(Mandatory=$true)][string]$StatedToken)
    $clean=([string]$StatedToken).Trim().Replace('$','').Replace(',','')
    $dot=$clean.IndexOf('.')
    if($dot -lt 0){return [decimal]0}
    $places=$clean.Length-$dot-1
    if($places -le 0){return [decimal]0}
    $unit=[decimal]1
    for($i=0;$i -lt $places;$i++){$unit=$unit/[decimal]10}
    return [decimal]($unit/[decimal]2)
}

function New-StreetArithmeticClaim {
    param(
        [Parameter(Mandatory=$true)][string]$Excerpt,
        [Parameter(Mandatory=$true)][string]$LeftToken,
        [Parameter(Mandatory=$true)][string]$Operation,
        [Parameter(Mandatory=$true)][string]$RightToken,
        [Parameter(Mandatory=$true)][string]$StatedToken,
        [switch]$PercentOf
    )
    $left=ConvertTo-StreetDecimalToken -Token $LeftToken
    $right=ConvertTo-StreetDecimalToken -Token $RightToken
    $stated=ConvertTo-StreetDecimalToken -Token $StatedToken
    if($PercentOf){$left=[decimal]($left/[decimal]100);$operation='multiply'}
    $computed=Invoke-StreetDeterministicBinaryMath -Left $left -Operation $Operation -Right $right
    $tolerance=Get-StreetDecimalTolerance -StatedToken $StatedToken
    $delta=[Math]::Abs([decimal]($computed-$stated))
    return [pscustomobject]@{
        Excerpt=$Excerpt.Trim();Left=$left;Operation=$Operation;Right=$right;Stated=$stated;Computed=$computed;Tolerance=$tolerance
        Correct=($delta -le $tolerance)
        DisplayLeft=(Format-StreetDecimalValue -Value $left);DisplayRight=(Format-StreetDecimalValue -Value $right)
        DisplayStated=(Format-StreetDecimalValue -Value $stated);DisplayComputed=(Format-StreetDecimalValue -Value $computed)
    }
}

function Get-StreetArithmeticAudit {
    param([AllowEmptyString()][string]$Text)
    $claims=New-Object 'System.Collections.Generic.List[object]'
    $errors=New-Object 'System.Collections.Generic.List[string]'
    if([string]::IsNullOrWhiteSpace($Text)){return [pscustomobject]@{Success=$true;Claims=@();Errors=@()}}
    $num='-?\$?\d[\d,]*(?:\.\d+)?'
    $patterns=@(
        [pscustomobject]@{Kind='symbol';Regex=('(?i)(?<a>'+ $num +')\s*(?<op>\+|\-|\*|/|x|\u00D7|\u2212)\s*(?<b>'+ $num +')\s*(?:=|equals?|is|gives?|yields?|produces?|results?\s+in|resulting\s+in)\s*(?<c>'+ $num +')')},
        [pscustomobject]@{Kind='natural';Regex=('(?i)(?<a>'+ $num +')(?:[^\d\r\n]{0,70})\b(?<op>plus|minus|less(?!\s+than)|times|multiplied\s+by|divided\s+by)\b(?:[^\d\r\n]{0,70})(?<b>'+ $num +')(?:[^\d\r\n]{0,70})(?:=|equals?|is|gives?|yields?|produces?|results?\s+in|resulting\s+in)(?:[^\d\r\n]{0,30})(?<c>'+ $num +')')},
        [pscustomobject]@{Kind='percent';Regex=('(?i)(?<a>-?\d+(?:\.\d+)?)\s*%\s+of\s+(?<b>'+ $num +')\s*(?:=|equals?|is|yields?|results?\s+in)\s*(?<c>'+ $num +')')}
    )
    $seen=@{}
    foreach($pattern in $patterns){
        foreach($m in [regex]::Matches($Text,[string]$pattern.Regex)){
            $key=([string]$m.Value).Trim().ToLowerInvariant()
            if($seen.ContainsKey($key)){continue};$seen[$key]=$true
            $opText=([string]$m.Groups['op'].Value).ToLowerInvariant()
            $operation=switch -Regex($opText){'^\+$|^plus$'{'add';break};'^-$|^\u2212$|^minus$|^less$'{'subtract';break};'^\*$|^x$|^\u00D7$|^times$|^multiplied\s+by$'{'multiply';break};'^/$|^divided\s+by$'{'divide';break};default{'multiply'}}
            try{
                $claim=New-StreetArithmeticClaim -Excerpt ([string]$m.Value) -LeftToken ([string]$m.Groups['a'].Value) -Operation $operation -RightToken ([string]$m.Groups['b'].Value) -StatedToken ([string]$m.Groups['c'].Value) -PercentOf:([string]$pattern.Kind -eq 'percent')
                # Do not excuse a wrong equation merely because an unrelated word such as
                # 'incorrect' appears nearby. A source conflict is accepted only when the
                # equation itself is explicitly called wrong/error/inconsistent, or when a
                # nearby recomputation states the deterministic result.
                $beforeStart=[Math]::Max(0,$m.Index-100)
                $before=if($m.Index -gt $beforeStart){$Text.Substring($beforeStart,$m.Index-$beforeStart)}else{''}
                $afterStart=$m.Index+$m.Length
                $afterLength=[Math]::Min(140,[Math]::Max(0,$Text.Length-$afterStart))
                $after=if($afterLength -gt 0){$Text.Substring($afterStart,$afterLength)}else{''}
                $computedPattern='(?<![0-9.])'+[regex]::Escape([string]$claim.DisplayComputed)+'(?![0-9.])'
                $preConflictMarker=($before -match '(?i)(?:arithmetic|math|calculation|equation)\s+(?:error|mistake|inconsisten\w*)[^.\r\n]{0,60}$')
                $postConflictMarker=($after -match '(?i)^\s*[,;:.\-]?\s*(?:but\s+)?(?:(?:that|this|the\s+(?:calculation|arithmetic|equation|result))\s+)?(?:is|was|appears\s+to\s+be)?\s*(?:incorrect|wrong|an?\s+(?:arithmetic|math|calculation)\s+(?:error|mistake)|inconsisten\w*|miscalculat\w*|does\s+not\s+(?:equal|yield|result))')
                $recomputedCorrection=(($before+' '+$after) -match '(?i)recomput\w*.{0,100}'+$computedPattern)
                $acknowledgedConflict=(-not $claim.Correct -and ($preConflictMarker -or $postConflictMarker -or $recomputedCorrection))
                $claim|Add-Member -NotePropertyName AcknowledgedConflict -NotePropertyValue ([bool]$acknowledgedConflict) -Force
                $claims.Add($claim)
                if(-not $claim.Correct -and -not $acknowledgedConflict){$errors.Add('Arithmetic contradiction: '+$claim.DisplayLeft+' '+$claim.Operation+' '+$claim.DisplayRight+' was stated as '+$claim.DisplayStated+'; deterministic result is '+$claim.DisplayComputed+'.')}
            }catch{
                $safeA=([string]$m.Groups['a'].Value).Replace('`r','').Replace('`n','')
                $safeB=([string]$m.Groups['b'].Value).Replace('`r','').Replace('`n','')
                $safeC=([string]$m.Groups['c'].Value).Replace('`r','').Replace('`n','')
                $errors.Add('Arithmetic claim could not be deterministically validated for operands '+$safeA+', '+$safeB+' and stated result '+$safeC+': '+$_.Exception.Message)
            }
        }
    }
    return [pscustomobject]@{Success=($errors.Count -eq 0);Claims=@($claims|ForEach-Object{$_});Errors=@($errors|ForEach-Object{$_})}
}

function Get-StreetControllerArithmeticReference {
    param([AllowEmptyString()][string]$Text,[string]$Label='supplied evidence',[int]$MaximumClaims=8)
    if($MaximumClaims -lt 1){$MaximumClaims=1};if($MaximumClaims -gt 20){$MaximumClaims=20}
    $audit=Get-StreetArithmeticAudit -Text $Text
    $lines=New-Object 'System.Collections.Generic.List[string]'
    foreach($claim in @($audit.Claims|Select-Object -First $MaximumClaims)){
        $normalized=$claim.DisplayLeft+' '+$claim.Operation+' '+$claim.DisplayRight+' -> source stated '+$claim.DisplayStated
        if([bool]$claim.Correct){$lines.Add('VERIFIED: '+$normalized+'; controller recomputation='+$claim.DisplayComputed+'.')}
        else{$lines.Add('SOURCE ARITHMETIC CONFLICT: '+$normalized+'; controller recomputation='+$claim.DisplayComputed+'. Preserve this as a source inconsistency; do not silently replace the source statement.')}
    }
    if($lines.Count -eq 0){return ''}
    return "CONTROLLER DETERMINISTIC ARITHMETIC CHECKS FOR $Label`r`nThese checks verify only arithmetic among values already present in the source; they do not create evidence or prove the operands.`r`n"+($lines -join "`r`n")
}
