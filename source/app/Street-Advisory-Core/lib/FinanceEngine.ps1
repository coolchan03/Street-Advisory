function ConvertTo-StreetFinanceDecimal {
    param($Value,[string]$Name='value')
    try{return [decimal]$Value}catch{throw ('Finance engine could not parse '+$Name+' as a decimal: '+[string]$Value)}
}

function Get-StreetFinanceInput {
    param([Parameter(Mandatory=$true)][hashtable]$Inputs,[Parameter(Mandatory=$true)][string]$Name,[switch]$Optional,[decimal]$Default=0)
    if($Inputs.ContainsKey($Name)){return (ConvertTo-StreetFinanceDecimal -Value $Inputs[$Name] -Name $Name)}
    if($Optional){return $Default}
    throw ('Finance engine input is missing: '+$Name)
}

function Invoke-StreetFinanceCalculation {
    param(
        [Parameter(Mandatory=$true)][ValidateSet('utilization','standard-value','worked-value','worked-realization','billing-realization','collection-rate','worked-to-cash','effective-collected-rate','discount-rate','write-down','collection-shortfall','matter-contribution','contribution-margin','matter-margin','cost-to-serve','fixed-fee-burn','budget-variance','budget-variance-percent','price-floor','realization-lockup','collection-lockup','total-lockup','break-even-hours-fixed-fee','volume-discount-break-even')][string]$Metric,
        [Parameter(Mandatory=$true)][hashtable]$Inputs
    )
    $result=[decimal]0;$unit='number';$formula=''
    switch($Metric){
        'utilization' {$a=Get-StreetFinanceInput $Inputs 'billable_hours';$b=Get-StreetFinanceInput $Inputs 'available_hours';if($b -eq 0){throw 'available_hours cannot be zero.'};$result=$a/$b;$unit='ratio';$formula='billable_hours / available_hours'}
        'standard-value' {$a=Get-StreetFinanceInput $Inputs 'hours';$b=Get-StreetFinanceInput $Inputs 'standard_rate';$result=$a*$b;$unit='currency';$formula='hours * standard_rate'}
        'worked-value' {$a=Get-StreetFinanceInput $Inputs 'hours';$b=Get-StreetFinanceInput $Inputs 'worked_rate';$result=$a*$b;$unit='currency';$formula='hours * worked_rate'}
        'worked-realization' {$a=Get-StreetFinanceInput $Inputs 'worked_rate';$b=Get-StreetFinanceInput $Inputs 'standard_rate';if($b -eq 0){throw 'standard_rate cannot be zero.'};$result=$a/$b;$unit='ratio';$formula='worked_rate / standard_rate'}
        'billing-realization' {$a=Get-StreetFinanceInput $Inputs 'billed_value';$b=Get-StreetFinanceInput $Inputs 'worked_value';if($b -eq 0){throw 'worked_value cannot be zero.'};$result=$a/$b;$unit='ratio';$formula='billed_value / worked_value'}
        'collection-rate' {$a=Get-StreetFinanceInput $Inputs 'cash_collected';$b=Get-StreetFinanceInput $Inputs 'billed_value';if($b -eq 0){throw 'billed_value cannot be zero.'};$result=$a/$b;$unit='ratio';$formula='cash_collected / billed_value'}
        'worked-to-cash' {$a=Get-StreetFinanceInput $Inputs 'billing_realization';$b=Get-StreetFinanceInput $Inputs 'collection_rate';$result=$a*$b;$unit='ratio';$formula='billing_realization * collection_rate'}
        'effective-collected-rate' {$a=Get-StreetFinanceInput $Inputs 'cash_collected';$b=Get-StreetFinanceInput $Inputs 'hours';if($b -eq 0){throw 'hours cannot be zero.'};$result=$a/$b;$unit='currency_per_hour';$formula='cash_collected / hours'}
        'discount-rate' {$a=Get-StreetFinanceInput $Inputs 'proposed_rate';$b=Get-StreetFinanceInput $Inputs 'reference_rate';if($b -eq 0){throw 'reference_rate cannot be zero.'};$result=1-($a/$b);$unit='ratio';$formula='1 - proposed_rate / reference_rate'}
        'write-down' {$a=Get-StreetFinanceInput $Inputs 'worked_value';$b=Get-StreetFinanceInput $Inputs 'billed_value';$result=$a-$b;$unit='currency';$formula='worked_value - billed_value'}
        'collection-shortfall' {$a=Get-StreetFinanceInput $Inputs 'billed_value';$b=Get-StreetFinanceInput $Inputs 'cash_collected';$result=$a-$b;$unit='currency';$formula='billed_value - cash_collected'}
        'matter-contribution' {$a=Get-StreetFinanceInput $Inputs 'revenue_basis';$b=Get-StreetFinanceInput $Inputs 'direct_labor_cost';$c=Get-StreetFinanceInput $Inputs 'other_direct_costs';$result=$a-$b-$c;$unit='currency';$formula='revenue_basis - direct_labor_cost - other_direct_costs'}
        'contribution-margin' {$a=Get-StreetFinanceInput $Inputs 'contribution';$b=Get-StreetFinanceInput $Inputs 'revenue_basis';if($b -eq 0){throw 'revenue_basis cannot be zero.'};$result=$a/$b;$unit='ratio';$formula='contribution / revenue_basis'}
        'matter-margin' {$a=Get-StreetFinanceInput $Inputs 'revenue_basis';$b=Get-StreetFinanceInput $Inputs 'cost_to_serve';if($a -eq 0){throw 'revenue_basis cannot be zero.'};$result=($a-$b)/$a;$unit='ratio';$formula='(revenue_basis - cost_to_serve) / revenue_basis'}
        'cost-to-serve' {$a=Get-StreetFinanceInput $Inputs 'direct_labor';$b=Get-StreetFinanceInput $Inputs 'other_direct_costs';$c=Get-StreetFinanceInput $Inputs 'included_overhead';$result=$a+$b+$c;$unit='currency';$formula='direct_labor + other_direct_costs + included_overhead'}
        'fixed-fee-burn' {$a=Get-StreetFinanceInput $Inputs 'cost_incurred';$b=Get-StreetFinanceInput $Inputs 'budgeted_cost';if($b -eq 0){throw 'budgeted_cost cannot be zero.'};$result=$a/$b;$unit='ratio';$formula='cost_incurred / budgeted_cost'}
        'budget-variance' {$a=Get-StreetFinanceInput $Inputs 'actual_or_forecast';$b=Get-StreetFinanceInput $Inputs 'budget';$result=$a-$b;$unit='currency';$formula='actual_or_forecast - budget'}
        'budget-variance-percent' {$a=Get-StreetFinanceInput $Inputs 'actual_or_forecast';$b=Get-StreetFinanceInput $Inputs 'budget';if($b -eq 0){throw 'budget cannot be zero.'};$result=($a-$b)/$b;$unit='ratio';$formula='(actual_or_forecast - budget) / budget'}
        'price-floor' {$a=Get-StreetFinanceInput $Inputs 'cost_to_serve';$b=Get-StreetFinanceInput $Inputs 'target_margin';if($b -ge 1){throw 'target_margin must be below 1.0.'};$result=$a/(1-$b);$unit='currency';$formula='cost_to_serve / (1 - target_margin)'}
        'realization-lockup' {$a=Get-StreetFinanceInput $Inputs 'unbilled_value';$b=Get-StreetFinanceInput $Inputs 'annual_revenue';if($b -eq 0){throw 'annual_revenue cannot be zero.'};$result=($a/$b)*365;$unit='days';$formula='unbilled_value / annual_revenue * 365'}
        'collection-lockup' {$a=Get-StreetFinanceInput $Inputs 'accounts_receivable';$b=Get-StreetFinanceInput $Inputs 'annual_revenue';if($b -eq 0){throw 'annual_revenue cannot be zero.'};$result=($a/$b)*365;$unit='days';$formula='accounts_receivable / annual_revenue * 365'}
        'total-lockup' {$a=Get-StreetFinanceInput $Inputs 'realization_lockup_days';$b=Get-StreetFinanceInput $Inputs 'collection_lockup_days';$result=$a+$b;$unit='days';$formula='realization_lockup_days + collection_lockup_days'}
        'break-even-hours-fixed-fee' {$a=Get-StreetFinanceInput $Inputs 'fixed_fee';$b=Get-StreetFinanceInput $Inputs 'fully_loaded_cost_per_hour';if($b -eq 0){throw 'fully_loaded_cost_per_hour cannot be zero.'};$result=$a/$b;$unit='hours';$formula='fixed_fee / fully_loaded_cost_per_hour'}
        'volume-discount-break-even' {$a=Get-StreetFinanceInput $Inputs 'old_volume';$b=Get-StreetFinanceInput $Inputs 'old_effective_rate';$c=Get-StreetFinanceInput $Inputs 'new_effective_rate';if($c -eq 0){throw 'new_effective_rate cannot be zero.'};$result=($a*$b)/$c;$unit='volume';$formula='old_volume * old_effective_rate / new_effective_rate'}
    }
    return [pscustomobject]@{Metric=$Metric;Formula=$formula;Result=$result;Unit=$unit}
}

function Get-StreetFinanceEngineReference {
    param([AllowEmptyString()][string]$Text,[int]$MaximumItems=6)
    if([string]::IsNullOrWhiteSpace($Text)){return ''}
    $rows=@(
        [pscustomobject]@{Id='billing-realization';Keywords='realization|billed value|worked value';Formula='billing realization = billed value / worked value'},
        [pscustomobject]@{Id='collection-rate';Keywords='collection|cash collected|billed value';Formula='collection rate = cash collected / billed value'},
        [pscustomobject]@{Id='matter-contribution';Keywords='contribution|direct labor|revenue basis|billed value';Formula='matter contribution = revenue basis - direct labor cost - other direct costs'},
        [pscustomobject]@{Id='contribution-margin';Keywords='contribution margin';Formula='contribution margin = contribution / revenue basis'},
        [pscustomobject]@{Id='cost-to-serve';Keywords='cost to serve|overhead|direct labor';Formula='cost to serve = direct labor + other direct costs + included overhead'},
        [pscustomobject]@{Id='budget-variance';Keywords='budget variance|actual|forecast';Formula='budget variance = actual or forecast - budget'},
        [pscustomobject]@{Id='price-floor';Keywords='price floor|target margin';Formula='target-margin price floor = cost to serve / (1 - target margin)'},
        [pscustomobject]@{Id='write-down';Keywords='write-down|write down|worked value';Formula='write-down amount = worked value - billed value'},
        [pscustomobject]@{Id='effective-collected-rate';Keywords='effective collected rate|cash collected|hours';Formula='effective collected rate = cash collected / hours'},
        [pscustomobject]@{Id='lockup';Keywords='lockup|accounts receivable|unbilled';Formula='realization lockup = unbilled value / annual revenue * 365; collection lockup = A/R / annual revenue * 365; total lockup = realization + collection lockup'},
        [pscustomobject]@{Id='fixed-fee-burn';Keywords='fixed fee|burn|budgeted cost';Formula='fixed-fee cost burn = cost incurred / budgeted cost'},
        [pscustomobject]@{Id='discount-rate';Keywords='discount|proposed rate|reference rate';Formula='discount rate = 1 - proposed rate / reference rate'}
    )
    $selected=New-Object 'System.Collections.Generic.List[string]'
    foreach($row in $rows){
        if([string]$Text -match ('(?i)'+[string]$row.Keywords)){$selected.Add([string]$row.Formula)}
        if($selected.Count -ge $MaximumItems){break}
    }
    if($selected.Count -eq 0){return ''}
    return ('CONTROLLER FINANCE FORMULA REFERENCE (computation aid only; never supplies missing evidence):'+[Environment]::NewLine+(@($selected|ForEach-Object{'- '+$_}) -join [Environment]::NewLine))
}

function Get-StreetFinanceAudit {
    param([AllowEmptyString()][string]$Text,[decimal]$Tolerance=0.005)
    $errors=New-Object 'System.Collections.Generic.List[string]'
    $claims=New-Object 'System.Collections.Generic.List[object]'
    if([string]::IsNullOrWhiteSpace($Text)){return [pscustomobject]@{Success=$true;Errors=@();Claims=@()}}
    $patterns=@(
        [pscustomobject]@{Metric='collection-rate';Regex='(?i)collection\s+rate[^\r\n]{0,90}?(?<a>\d+(?:\.\d+)?)\s*/\s*(?<b>\d+(?:\.\d+)?)\s*=\s*(?<r>\d+(?:\.\d+)?)\s*%'},
        [pscustomobject]@{Metric='billing-realization';Regex='(?i)billing\s+realization[^\r\n]{0,90}?(?<a>\d+(?:\.\d+)?)\s*/\s*(?<b>\d+(?:\.\d+)?)\s*=\s*(?<r>\d+(?:\.\d+)?)\s*%'},
        [pscustomobject]@{Metric='contribution-margin';Regex='(?i)contribution\s+margin[^\r\n]{0,90}?(?<a>\d+(?:\.\d+)?)\s*/\s*(?<b>\d+(?:\.\d+)?)\s*=\s*(?<r>\d+(?:\.\d+)?)\s*%'},
        [pscustomobject]@{Metric='utilization';Regex='(?i)utilization(?:\s+rate)?[^\r\n]{0,90}?(?<a>\d+(?:\.\d+)?)\s*/\s*(?<b>\d+(?:\.\d+)?)\s*=\s*(?<r>\d+(?:\.\d+)?)\s*%'}
    )
    foreach($spec in $patterns){
        foreach($rx in [regex]::Matches([string]$Text,[string]$spec.Regex)){
            $a=[decimal]$rx.Groups['a'].Value;$b=[decimal]$rx.Groups['b'].Value;$reported=[decimal]$rx.Groups['r'].Value
            if($b -eq 0){$errors.Add(([string]$spec.Metric+' contains division by zero.'));continue}
            $expected=($a/$b)*100
            $claims.Add([pscustomobject]@{Metric=[string]$spec.Metric;A=$a;B=$b;ReportedPercent=$reported;ExpectedPercent=$expected})
            if([Math]::Abs([double]($expected-$reported)) -gt ([double]$Tolerance*100)){$errors.Add(([string]$spec.Metric+' is inconsistent with its stated operands: '+[string]$a+' / '+[string]$b+' = '+([Math]::Round([double]$expected,2)).ToString()+'%, not '+[string]$reported+'%.'))}
        }
    }
    return [pscustomobject]@{Success=($errors.Count -eq 0);Errors=@($errors|ForEach-Object{$_});Claims=@($claims|ForEach-Object{$_})}
}

function Get-StreetFinanceExplicitLabeledValue {
    param([AllowEmptyString()][string]$Text,[Parameter(Mandatory=$true)][string[]]$Labels,[switch]$Percent)
    foreach($label in $Labels){
        $pattern='(?i)\b'+$label+'\b\s*(?:amount\s*)?(?:=|:|was|is|of)\s*\$?\s*(?<v>-?\d[\d,]*(?:\.\d+)?)\s*(?<pct>%?)'
        $m=[regex]::Match([string]$Text,$pattern)
        if($m.Success){
            $raw=([string]$m.Groups['v'].Value).Replace(',','')
            try{
                $value=[decimal]$raw
                if($Percent -or [string]$m.Groups['pct'].Value -eq '%'){$value=$value/100}
                return [pscustomobject]@{Found=$true;Value=$value;Label=$label}
            }catch{}
        }
    }
    return [pscustomobject]@{Found=$false;Value=[decimal]0;Label=''}
}

function Get-StreetFinanceComputedReference {
    param([AllowEmptyString()][string]$Text,[int]$MaximumItems=6)
    if([string]::IsNullOrWhiteSpace($Text)){return ''}
    $rows=New-Object 'System.Collections.Generic.List[string]'
    $cash=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('cash collected','cash collections')
    $billed=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('billed value')
    if($cash.Found -and $billed.Found -and [decimal]$billed.Value -ne 0){$x=Invoke-StreetFinanceCalculation -Metric 'collection-rate' -Inputs @{cash_collected=$cash.Value;billed_value=$billed.Value};$rows.Add(('collection rate = '+([Math]::Round([double]([decimal]$x.Result*100),2)).ToString()+'% from explicitly labeled cash collected / billed value'))}

    $revenue=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('revenue basis','post-write-down billed value','billed value')
    $labor=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('direct labor cost','direct labor')
    $other=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('other direct costs','other direct cost')
    if($revenue.Found -and $labor.Found -and $other.Found){$inputs=@{revenue_basis=$revenue.Value;direct_labor_cost=$labor.Value;other_direct_costs=$other.Value};$x=Invoke-StreetFinanceCalculation -Metric 'matter-contribution' -Inputs $inputs;$rows.Add(('matter contribution = '+[string]$x.Result+' from explicitly labeled revenue basis - direct labor - other direct costs'))}

    $contribution=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('contribution','matter contribution')
    if($contribution.Found -and $revenue.Found -and [decimal]$revenue.Value -ne 0){$x=Invoke-StreetFinanceCalculation -Metric 'contribution-margin' -Inputs @{contribution=$contribution.Value;revenue_basis=$revenue.Value};$rows.Add(('contribution margin = '+([Math]::Round([double]([decimal]$x.Result*100),2)).ToString()+'% from explicitly labeled contribution / revenue basis'))}

    $actual=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('actual','forecast','actual or forecast')
    $budget=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('budget')
    if($actual.Found -and $budget.Found){$x=Invoke-StreetFinanceCalculation -Metric 'budget-variance' -Inputs @{actual_or_forecast=$actual.Value;budget=$budget.Value};$rows.Add(('budget variance = '+[string]$x.Result+' from explicitly labeled actual/forecast - budget'))}

    $cost=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('cost to serve','cost-to-serve')
    $margin=Get-StreetFinanceExplicitLabeledValue -Text $Text -Labels @('target margin')
    if($cost.Found -and $margin.Found -and [decimal]$margin.Value -lt 1){$x=Invoke-StreetFinanceCalculation -Metric 'price-floor' -Inputs @{cost_to_serve=$cost.Value;target_margin=$margin.Value};$rows.Add(('target-margin price floor = '+([Math]::Round([double]([decimal]$x.Result),2)).ToString()+' from explicitly labeled cost to serve / (1 - target margin)'))}

    if($rows.Count -eq 0){return ''}
    $take=@($rows|Select-Object -First ([Math]::Max(1,$MaximumItems)))
    return ('CONTROLLER VERIFIED FINANCE CALCULATIONS (only from explicitly labeled source operands; interpretation remains the agent''s job):'+[Environment]::NewLine+(@($take|ForEach-Object{'- '+$_}) -join [Environment]::NewLine))
}
