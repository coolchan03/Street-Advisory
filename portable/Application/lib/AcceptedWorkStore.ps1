if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){. (Join-Path $PSScriptRoot 'AtomicFiles.ps1')}

function Get-StreetAcceptedWorkRoot {
    param([Parameter(Mandatory=$true)]$Paths)
    if($null -ne $Paths.PSObject.Properties['AcceptedWork'] -and -not [string]::IsNullOrWhiteSpace([string]$Paths.AcceptedWork)){
        return [System.IO.Path]::GetFullPath([string]$Paths.AcceptedWork)
    }
    return [System.IO.Path]::GetFullPath((Join-Path $Paths.LearningRoot 'accepted-work'))
}

function Get-StreetAcceptedWorkKey {
    param([Parameter(Mandatory=$true)][string]$WorkId)
    if([string]::IsNullOrWhiteSpace($WorkId)){throw 'Accepted work ID cannot be empty.'}
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{
        $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($WorkId)
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()
    }finally{
        $sha.Dispose()
    }
}

function Get-StreetAcceptedWorkRecordPath {
    param([Parameter(Mandatory=$true)]$Paths,[Parameter(Mandatory=$true)][string]$WorkId)
    $key=Get-StreetAcceptedWorkKey -WorkId $WorkId
    $root=Get-StreetAcceptedWorkRoot -Paths $Paths
    $first=Join-Path $root $key.Substring(0,2)
    $second=Join-Path $first $key.Substring(2,2)
    return (Join-Path $second ($key+'.json'))
}

function Get-StreetAcceptedWorkRecord {
    param([Parameter(Mandatory=$true)]$Paths,[Parameter(Mandatory=$true)][string]$WorkId)
    $path=Get-StreetAcceptedWorkRecordPath -Paths $Paths -WorkId $WorkId
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{
        $record=Read-StreetJsonBounded -Path $path -MaximumBytes 16777216 -Description 'accepted-work record'
    }catch{
        throw ('STATE_UNRECOVERABLE: accepted-work record is unreadable: '+$path+' | '+$_.Exception.Message)
    }
    if([string]$record.workId -cne $WorkId){throw ('STATE_UNRECOVERABLE: accepted-work hash path does not match workId '+$WorkId+'.')}
    return $record
}

function Write-StreetAcceptedWorkRecord {
    param([Parameter(Mandatory=$true)]$Paths,[Parameter(Mandatory=$true)]$Entry)
    $workId=if($null -ne $Entry.PSObject.Properties['workId']){[string]$Entry.workId}else{''}
    if([string]::IsNullOrWhiteSpace($workId)){throw 'Accepted work record requires workId.'}
    $path=Get-StreetAcceptedWorkRecordPath -Paths $Paths -WorkId $workId
    $existing=Get-StreetAcceptedWorkRecord -Paths $Paths -WorkId $workId
    if($null -ne $existing){
        foreach($identityProperty in @('commitId','capsuleId')){
            $left=if($null -ne $existing.PSObject.Properties[$identityProperty]){[string]$existing.$identityProperty}else{''}
            $right=if($null -ne $Entry.PSObject.Properties[$identityProperty]){[string]$Entry.$identityProperty}else{''}
            if(-not [string]::IsNullOrWhiteSpace($left) -and -not [string]::IsNullOrWhiteSpace($right) -and $left -cne $right){
                throw ('STATE_UNRECOVERABLE: accepted-work identity conflict for '+$workId+' property '+$identityProperty+'.')
            }
        }
        return $path
    }
    $parent=Split-Path -Parent $path
    New-Item -ItemType Directory -Path $parent -Force|Out-Null
    Write-StreetJsonAtomic -Path $path -Object $Entry -Depth 16 -Durable
    $verify=Get-StreetAcceptedWorkRecord -Paths $Paths -WorkId $workId
    if($null -eq $verify -or [string]$verify.workId -cne $workId){throw ('STATE_UNRECOVERABLE: accepted-work write did not verify for '+$workId+'.')}
    return $path
}

function Limit-StreetHotWebReports {
    param([Parameter(Mandatory=$true)]$State,[int]$Limit=256)
    if($Limit -lt 1){throw 'Hot web-report limit must be at least 1.'}
    if($null -eq $State.PSObject.Properties['webReports']){$State|Add-Member -NotePropertyName webReports -NotePropertyValue @() -Force}
    $all=@($State.webReports)
    if($all.Count -le $Limit){return $false}
    $State.webReports=@($all|Select-Object -Last $Limit)
    return $true
}
