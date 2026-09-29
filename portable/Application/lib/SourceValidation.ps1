function Get-StreetPowerShellSourceFiles {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Root)

    $fullRoot = [System.IO.Path]::GetFullPath($Root)
    if (-not (Test-Path -LiteralPath $fullRoot -PathType Container)) {
        throw ('Source validation root does not exist: ' + $fullRoot)
    }

    [array]$files = Get-ChildItem -LiteralPath $fullRoot -File -Recurse -ErrorAction Stop |
        Where-Object { $_.Extension -in @('.ps1','.psm1') } |
        Sort-Object FullName

    return $files
}

function Get-StreetSourceFunctionBodyText {
    param(
        [Parameter(Mandatory=$true)][string]$Text,
        [Parameter(Mandatory=$true)][string]$FunctionName
    )

    $pattern = '(?ims)^function\s+' + [regex]::Escape($FunctionName) + '\s*\{(?<body>.*?)(?=^function\s+|\z)'
    $match = [regex]::Match($Text,$pattern)
    if (-not $match.Success) { return '' }
    return [string]$match.Groups['body'].Value
}

function Get-StreetAstScopeKey {
    param(
        [Parameter(Mandatory=$true)]
        [System.Management.Automation.Language.Ast]$AstNode
    )

    $cursor = $AstNode
    while ($null -ne $cursor) {
        if ($cursor -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
            return ('function:' + ([string]$cursor.Name).ToLowerInvariant() + ':' + [string]$cursor.Extent.StartLineNumber)
        }
        $cursor = $cursor.Parent
    }
    return 'script'
}

function Get-StreetGenericListArraySubexpressionHazards {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][System.Management.Automation.Language.Ast]$Ast,
        [Parameter(Mandatory=$true)][string]$Path
    )

    $declaredGenericLists = @{}
    $scriptGenericLists = @{}
    $genericListIndexContainers = @{}
    [array]$assignments = $Ast.FindAll({
        param($node)
        return ($node -is [System.Management.Automation.Language.AssignmentStatementAst])
    },$true)

    foreach ($assignment in $assignments) {
        $rightText = [string]$assignment.Right.Extent.Text
        if ($rightText -notmatch '(?i)(?:System\.)?Collections\.Generic\.List\s*\[') { continue }
        $scopeKey = Get-StreetAstScopeKey -AstNode $assignment

        if ($assignment.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $rawVariableName = [string]$assignment.Left.VariablePath.UserPath
            $isScriptScoped = ($rawVariableName -match '(?i)^script:')
            $variableName = [regex]::Replace($rawVariableName,'(?i)^(?:script|local|global|private):','')
            if (-not [string]::IsNullOrWhiteSpace($variableName)) {
                $declaredGenericLists[$scopeKey + '|' + $variableName.ToLowerInvariant()] = $true
                if ($isScriptScoped) { $scriptGenericLists[$variableName.ToLowerInvariant()] = $true }
            }
            continue
        }

        if ($assignment.Left -is [System.Management.Automation.Language.IndexExpressionAst] -and $assignment.Left.Target -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $containerName = [string]$assignment.Left.Target.VariablePath.UserPath
            $containerName = [regex]::Replace($containerName,'(?i)^(?:script|local|global|private):','')
            if (-not [string]::IsNullOrWhiteSpace($containerName)) {
                $genericListIndexContainers[$scopeKey + '|' + $containerName.ToLowerInvariant()] = $true
            }
        }
    }

    $hazards = New-Object 'System.Collections.Generic.List[object]'
    [array]$arrayExpressions = $Ast.FindAll({
        param($node)
        return ($node -is [System.Management.Automation.Language.ArrayExpressionAst])
    },$true)

    foreach ($arrayExpression in $arrayExpressions) {
        $expressionText = [string]$arrayExpression.Extent.Text
        $scopeKey = Get-StreetAstScopeKey -AstNode $arrayExpression
        $match = [regex]::Match($expressionText,'(?is)^@\(\s*\$(?<name>(?:(?:script|local|global|private):)?[A-Za-z_][A-Za-z0-9_]*)\s*\)$')
        if ($match.Success) {
            $rawVariableName = [string]$match.Groups['name'].Value
            $isScriptReference = ($rawVariableName -match '(?i)^script:')
            $variableName = [regex]::Replace($rawVariableName,'(?i)^(?:script|local|global|private):','')
            $declarationKey = $scopeKey + '|' + $variableName.ToLowerInvariant()
            $knownGenericList = $declaredGenericLists.ContainsKey($declarationKey)
            if (-not $knownGenericList -and $isScriptReference) { $knownGenericList = $scriptGenericLists.ContainsKey($variableName.ToLowerInvariant()) }
            if ($knownGenericList) {
                $hazards.Add([pscustomobject]@{
                    Code='DLR_GENERIC_LIST_ARRAY_SUBEXPRESSION'
                    File=$Path
                    Line=[int]$arrayExpression.Extent.StartLineNumber
                    Column=[int]$arrayExpression.Extent.StartColumnNumber
                    Message=('Generic List variable $' + $variableName + ' is wrapped directly in @(...). Use .ToArray() or a strict CLR array cast to avoid PowerShell PSEnumerableBinder/MaybeDebase failures.')
                })
            }
            continue
        }

        $indexedMatch = [regex]::Match($expressionText,'(?is)^@\(\s*\$(?<name>(?:(?:script|local|global|private):)?[A-Za-z_][A-Za-z0-9_]*)\s*\[.+\]\s*\)$')
        if (-not $indexedMatch.Success) { continue }
        $containerName = [string]$indexedMatch.Groups['name'].Value
        $containerName = [regex]::Replace($containerName,'(?i)^(?:script|local|global|private):','')
        $containerKey = $scopeKey + '|' + $containerName.ToLowerInvariant()
        if (-not $genericListIndexContainers.ContainsKey($containerKey)) { continue }
        $hazards.Add([pscustomobject]@{
            Code='DLR_GENERIC_LIST_INDEX_ARRAY_SUBEXPRESSION'
            File=$Path
            Line=[int]$arrayExpression.Extent.StartLineNumber
            Column=[int]$arrayExpression.Extent.StartColumnNumber
            Message=('Indexed value from $' + $containerName + ' is assigned a Generic List and wrapped directly in @(...). Enumerate .ToArray() to avoid PowerShell PSEnumerableBinder/MaybeDebase failures.')
        })
    }

    [object[]]$hazardArray = $hazards.ToArray()
    return $hazardArray
}

function Get-StreetAutomaticVariableAssignmentHazards {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][System.Management.Automation.Language.Ast]$Ast,
        [Parameter(Mandatory=$true)][string]$Path
    )

    $automaticVariableNames=@('home','host','pid','profile','pshome','pwd','matches','args','input','error','event','eventargs','eventsubscriber','executioncontext','foreach','myinvocation','nestedpromptlevel','psboundparameters','pscmdlet','pscommandpath','psculture','psdebugcontext','psitem','psscriptroot','pssenderinfo','psuiculture','psversiontable','shellid','stacktrace','this')
    $hazards=New-Object 'System.Collections.Generic.List[object]'
    [array]$assignments=$Ast.FindAll({
        param($node)
        return ($node -is [System.Management.Automation.Language.AssignmentStatementAst])
    },$true)
    foreach($assignment in $assignments){
        if($assignment.Left -isnot [System.Management.Automation.Language.VariableExpressionAst]){continue}
        $variableName=[string]$assignment.Left.VariablePath.UserPath
        $variableName=[regex]::Replace($variableName,'(?i)^(?:script|local|global|private):','')
        if([string]::IsNullOrWhiteSpace($variableName)){continue}
        if($variableName.ToLowerInvariant() -notin $automaticVariableNames){continue}
        $hazards.Add([pscustomobject]@{
            Code='SOURCE_AUTOMATIC_VARIABLE_ASSIGNMENT'
            File=$Path
            Line=[int]$assignment.Left.Extent.StartLineNumber
            Column=[int]$assignment.Left.Extent.StartColumnNumber
            Message=('Assignment to PowerShell automatic variable $'+$variableName+' is not permitted for ordinary local state. Rename the local variable.')
        })
    }
    [array]$parameters=$Ast.FindAll({
        param($node)
        return ($node -is [System.Management.Automation.Language.ParameterAst])
    },$true)
    foreach($parameterAst in $parameters){
        $parameterName=[string]$parameterAst.Name.VariablePath.UserPath
        $parameterName=[regex]::Replace($parameterName,'(?i)^(?:script|local|global|private):','')
        if([string]::IsNullOrWhiteSpace($parameterName)){continue}
        if($parameterName.ToLowerInvariant() -notin $automaticVariableNames){continue}
        $hazards.Add([pscustomobject]@{
            Code='SOURCE_AUTOMATIC_VARIABLE_PARAMETER'
            File=$Path
            Line=[int]$parameterAst.Name.Extent.StartLineNumber
            Column=[int]$parameterAst.Name.Extent.StartColumnNumber
            Message=('Parameter shadows PowerShell automatic variable $'+$parameterName+'. Rename the parameter to keep automatic runtime state unambiguous.')
        })
    }

    [array]$foreachStatements=$Ast.FindAll({
        param($node)
        return ($node -is [System.Management.Automation.Language.ForEachStatementAst])
    },$true)
    foreach($foreachAst in $foreachStatements){
        if($null -eq $foreachAst.Variable){continue}
        $loopVariableName=[string]$foreachAst.Variable.VariablePath.UserPath
        $loopVariableName=[regex]::Replace($loopVariableName,'(?i)^(?:script|local|global|private):','')
        if([string]::IsNullOrWhiteSpace($loopVariableName)){continue}
        if($loopVariableName.ToLowerInvariant() -notin $automaticVariableNames){continue}
        $hazards.Add([pscustomobject]@{
            Code='SOURCE_AUTOMATIC_VARIABLE_FOREACH'
            File=$Path
            Line=[int]$foreachAst.Variable.Extent.StartLineNumber
            Column=[int]$foreachAst.Variable.Extent.StartColumnNumber
            Message=('foreach loop variable shadows PowerShell automatic variable $'+$loopVariableName+'. Rename the loop variable.')
        })
    }

    [object[]]$hazardArray=$hazards.ToArray()
    return $hazardArray
}

function Get-StreetFunctionParameterContracts {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][object[]]$Asts)

    $contracts=@{}
    foreach($ast in [object[]]$Asts){
        if($null -eq $ast){continue}
        [array]$functions=$ast.FindAll({param($node) return ($node -is [System.Management.Automation.Language.FunctionDefinitionAst])},$true)
        foreach($functionAst in $functions){
            $name=([string]$functionAst.Name).ToLowerInvariant()
            if([string]::IsNullOrWhiteSpace($name)){continue}
            if(-not $contracts.ContainsKey($name)){
                $contracts[$name]=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
            }
            foreach($parameterAst in [array]$functionAst.Parameters){
                $parameterName=[string]$parameterAst.Name.VariablePath.UserPath
                if(-not[string]::IsNullOrWhiteSpace($parameterName)){[void]$contracts[$name].Add($parameterName)}
            }
            $paramBlock=$functionAst.Body.ParamBlock
            if($null -ne $paramBlock){
                foreach($parameterAst in [array]$functionAst.Body.ParamBlock.Parameters){
                    $parameterName=[string]$parameterAst.Name.VariablePath.UserPath
                    if(-not[string]::IsNullOrWhiteSpace($parameterName)){[void]$contracts[$name].Add($parameterName)}
                }
            }
        }
    }
    return $contracts
}

function Get-StreetInvalidInternalNamedParameterHazards {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][System.Management.Automation.Language.Ast]$Ast,
        [Parameter(Mandatory=$true)][hashtable]$Contracts,
        [Parameter(Mandatory=$true)][string]$Path
    )

    $commonParameters=@('Verbose','Debug','ErrorAction','WarningAction','InformationAction','ErrorVariable','WarningVariable','InformationVariable','OutVariable','OutBuffer','PipelineVariable','WhatIf','Confirm','UseTransaction')
    $hazards=New-Object 'System.Collections.Generic.List[object]'
    [array]$commands=$Ast.FindAll({param($node) return ($node -is [System.Management.Automation.Language.CommandAst])},$true)
    foreach($commandAst in $commands){
        $commandName=[string]$commandAst.GetCommandName()
        if([string]::IsNullOrWhiteSpace($commandName)){continue}
        $commandParts=@($commandName -split '[\\/]')
        if($commandParts.Count -gt 0){$commandName=[string]$commandParts[$commandParts.Count-1]}
        $commandName=[regex]::Replace($commandName,'(?i)^(?:script|local|global|private):','')
        $key=$commandName.ToLowerInvariant()
        if(-not $Contracts.ContainsKey($key)){continue}
        $declared=$Contracts[$key]
        foreach($element in [array]$commandAst.CommandElements){
            if($element -isnot [System.Management.Automation.Language.CommandParameterAst]){continue}
            $parameterName=[string]$element.ParameterName
            if([string]::IsNullOrWhiteSpace($parameterName)){continue}
            if($parameterName -in $commonParameters){continue}
            if($declared.Contains($parameterName)){continue}
            $prefixMatches=0
            foreach($candidate in $declared){if(([string]$candidate).StartsWith($parameterName,[System.StringComparison]::OrdinalIgnoreCase)){$prefixMatches++}}
            if($prefixMatches -eq 1){continue}
            $hazards.Add([pscustomobject]@{
                Code='SOURCE_INVALID_NAMED_PARAMETER'
                File=$Path
                Line=[int]$element.Extent.StartLineNumber
                Column=[int]$element.Extent.StartColumnNumber
                Message=('Internal function '+$commandName+' is called with undeclared or ambiguous named parameter -'+$parameterName+'. This is a runtime parameter-binding failure that syntax parsing alone cannot catch.')
            })
        }
    }
    [object[]]$hazardArray=$hazards.ToArray()
    return $hazardArray
}

function Test-StreetPowerShellSourceTree {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [ValidateRange(120,1000)][int]$MaximumLineLengthWarning=240
    )

    $issues = New-Object 'System.Collections.Generic.List[object]'
    $warnings = New-Object 'System.Collections.Generic.List[object]'
    [array]$files = Get-StreetPowerShellSourceFiles -Root $Root

    $contractAsts=New-Object 'System.Collections.Generic.List[object]'
    foreach($contractFile in $files){
        $contractTokens=$null;$contractErrors=$null
        $contractAst=[System.Management.Automation.Language.Parser]::ParseFile($contractFile.FullName,[ref]$contractTokens,[ref]$contractErrors)
        if($null -ne $contractAst){$contractAsts.Add($contractAst)}
    }
    [object[]]$contractAstArray=$contractAsts.ToArray()
    $functionContracts=Get-StreetFunctionParameterContracts -Asts $contractAstArray

    foreach ($file in $files) {
        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$parseErrors)

        foreach ($parseError in [array]$parseErrors) {
            $issues.Add([pscustomobject]@{
                Code='SOURCE_PARSE_ERROR'
                File=$file.FullName
                Line=[int]$parseError.Extent.StartLineNumber
                Column=[int]$parseError.Extent.StartColumnNumber
                Message=[string]$parseError.Message
            })
        }

        [object[]]$dlrHazards = Get-StreetGenericListArraySubexpressionHazards -Ast $ast -Path $file.FullName
        foreach ($hazard in $dlrHazards) { $issues.Add($hazard) }

        [object[]]$automaticVariableHazards=Get-StreetAutomaticVariableAssignmentHazards -Ast $ast -Path $file.FullName
        foreach($hazard in $automaticVariableHazards){$issues.Add($hazard)}

        [object[]]$parameterHazards=Get-StreetInvalidInternalNamedParameterHazards -Ast $ast -Contracts $functionContracts -Path $file.FullName
        foreach($hazard in $parameterHazards){$issues.Add($hazard)}

        # If this source gate runs under PowerShell 7, fail closed on source-level
        # ternaries because the production target still includes Windows PowerShell 5.1.
        [array]$ternaries = $ast.FindAll({
            param($node)
            return ($node.GetType().Name -eq 'TernaryExpressionAst')
        },$true)
        foreach ($ternary in $ternaries) {
            $issues.Add([pscustomobject]@{
                Code='TARGET_PS51_TERNARY_UNSUPPORTED'
                File=$file.FullName
                Line=[int]$ternary.Extent.StartLineNumber
                Column=[int]$ternary.Extent.StartColumnNumber
                Message='Source-level ternary expression is not permitted in the Windows PowerShell 5.1 production tree.'
            })
        }

        $text = [System.IO.File]::ReadAllText($file.FullName,[System.Text.Encoding]::UTF8)
        $lines = $text -split "`r?`n"
        for ($index=0; $index -lt $lines.Count; $index++) {
            $lineText = [string]$lines[$index]
            if ($lineText.Length -gt $MaximumLineLengthWarning) {
                $warnings.Add([pscustomobject]@{
                    Code='SOURCE_LONG_LINE'
                    File=$file.FullName
                    Line=$index+1
                    Length=$lineText.Length
                    Message=('Line exceeds ' + [string]$MaximumLineLengthWarning + ' characters.')
                })
            }
        }

        $criticalFunctions = @(
            'Repair-StreetDerivedLearningState',
            'Append-StreetWebRetirementLedgerRecord',
            'Register-StreetWebSourceUse',
            'Write-StreetAcceptedWorkRecord',
            'Stop-StreetOwnedProcessTree',
            'Write-StreetPromptEfficiencyRecord'
        )
        foreach ($functionName in $criticalFunctions) {
            $body = Get-StreetSourceFunctionBodyText -Text $text -FunctionName $functionName
            if ([string]::IsNullOrWhiteSpace($body)) { continue }
            if ([regex]::IsMatch($body,'(?is)catch\s*\{\s*\}')) {
                $issues.Add([pscustomobject]@{
                    Code='CRITICAL_EMPTY_CATCH'
                    File=$file.FullName
                    Line=0
                    Column=0
                    Message=('Critical mutation/telemetry function contains a literal empty catch: ' + $functionName)
                })
            }
        }
    }

    [object[]]$issueArray = $issues.ToArray()
    [object[]]$warningArray = $warnings.ToArray()
    return [pscustomobject]@{
        Success=($issueArray.Count -eq 0)
        Root=[System.IO.Path]::GetFullPath($Root)
        FileCount=$files.Count
        ErrorCount=$issueArray.Count
        WarningCount=$warningArray.Count
        MaximumLineLengthWarning=$MaximumLineLengthWarning
        Issues=$issueArray
        Warnings=$warningArray
    }
}

function Assert-StreetPowerShellSourceTree {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [ValidateRange(120,1000)][int]$MaximumLineLengthWarning=240
    )

    $result = Test-StreetPowerShellSourceTree -Root $Root -MaximumLineLengthWarning $MaximumLineLengthWarning
    if (-not [bool]$result.Success) {
        $detailLines = New-Object 'System.Collections.Generic.List[string]'
        foreach ($issue in [object[]]$result.Issues) {
            $location = if ([int]$issue.Line -gt 0) {
                [string]$issue.File + ':' + [string]$issue.Line + ':' + [string]$issue.Column
            } else {
                [string]$issue.File
            }
            $detailLines.Add('[' + [string]$issue.Code + '] ' + $location + ' ' + [string]$issue.Message)
        }
        [string[]]$detailsArray = $detailLines.ToArray()
        throw ('Street Advisory PowerShell source gate failed with ' + [string]$result.ErrorCount + ' error(s).' + [Environment]::NewLine + ($detailsArray -join [Environment]::NewLine))
    }
    return $result
}
