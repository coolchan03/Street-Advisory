[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Root)

Set-StrictMode -Version 2
$ErrorActionPreference='Stop'
$Root=[IO.Path]::GetFullPath($Root).TrimEnd('\')
$maxBytes=16MB
$scanned=0
$wrappers=0
$unreadable=0
$examples=New-Object 'System.Collections.Generic.List[string]'

function Get-WrapperCount {
    param($Value)
    if($null -eq $Value){return 0}
    if($Value -is [string] -or $Value -is [ValueType]){return 0}
    $count=0
    if($Value -is [System.Management.Automation.PSCustomObject]){
        $props=@($Value.PSObject.Properties)
        $names=@($props|ForEach-Object{$_.Name})
        if($props.Count -eq 2 -and $names -contains 'value' -and $names -contains 'Count'){
            $inner=$Value.PSObject.Properties['value'].Value
            $declared=$Value.PSObject.Properties['Count'].Value
            if($declared -is [int] -or $declared -is [long]){
                if($inner -is [System.Array] -and [int64]$declared -eq [int64]$inner.Count){$count++}
                elseif($inner -is [System.Management.Automation.PSCustomObject]){$count+=Get-WrapperCount $inner}
            }
        }
        foreach($p in $props){$count+=Get-WrapperCount $p.Value}
        return $count
    }
    if($Value -is [System.Collections.IDictionary]){
        foreach($k in @($Value.Keys)){$count+=Get-WrapperCount $Value[$k]}
        return $count
    }
    if($Value -is [System.Collections.IEnumerable]){
        foreach($item in @($Value)){$count+=Get-WrapperCount $item}
    }
    return $count
}

foreach($relativeBase in @('StreetAdvisoryData\config','StreetAdvisoryData\learning','StreetAdvisoryData\runtime','StreetAdvisoryData\openclaw-plugins')){
    $base=Join-Path $Root $relativeBase
    if(-not(Test-Path -LiteralPath $base -PathType Container)){continue}
    $queue=New-Object 'System.Collections.Generic.Queue[string]'
    $queue.Enqueue($base)
    while($queue.Count -gt 0){
        $dir=$queue.Dequeue()
        foreach($child in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)){
            if($child.PSIsContainer){
                if($child.Name -match '^(?i)(node_modules|npm|cache|tmp)$'){continue}
                $queue.Enqueue([string]$child.FullName)
                continue
            }
            $file=$child
            if($file.Extension -ine '.json' -or $file.Length -gt $maxBytes){continue}
            if($file.Name -match '^(?i)openclaw(?:\.active)?\.json$'){continue}
            try{
                $obj=[IO.File]::ReadAllText($file.FullName,[Text.Encoding]::UTF8)|ConvertFrom-Json
                $scanned++
                $n=Get-WrapperCount $obj
                if($n -gt 0){
                    $wrappers+=$n
                    if($examples.Count -lt 10){$examples.Add(($file.FullName.Substring($Root.Length+1)+' wrappers='+$n))}
                }
            }catch{
                $unreadable++
                if($examples.Count -lt 10){$examples.Add(($file.FullName.Substring($Root.Length+1)+' unreadable='+$_.Exception.Message))}
            }
        }
    }
}

$nested=0
$statePath=Join-Path $Root 'StreetAdvisoryData\learning\state.json'
if(Test-Path -LiteralPath $statePath -PathType Leaf){
    try{
        $state=[IO.File]::ReadAllText($statePath,[Text.Encoding]::UTF8)|ConvertFrom-Json
        foreach($listName in @('documents','webReports')){
            $p=$state.PSObject.Properties[$listName]
            if($null -eq $p){continue}
            foreach($item in @($p.Value)){
                if($item -is [System.Array]){
                    $nested++
                    if($examples.Count -lt 10){$examples.Add(('learning/state.json '+$listName+' contains nested list element'))}
                }
            }
        }
    }catch{
        $unreadable++
        if($examples.Count -lt 10){$examples.Add(('learning/state.json unreadable='+$_.Exception.Message))}
    }
}

if($wrappers -gt 0 -or $nested -gt 0 -or $unreadable -gt 0){
    Write-Host ('JSON_HEALTH_FAIL scanned='+$scanned+' wrappers='+$wrappers+' nested='+$nested+' unreadable='+$unreadable) -ForegroundColor Red
    foreach($e in $examples){Write-Host ('  '+$e)}
    exit 1
}
Write-Host ('JSON_HEALTH_PASS scanned='+$scanned+' wrappers=0 nested=0 unreadable=0') -ForegroundColor Green
exit 0
