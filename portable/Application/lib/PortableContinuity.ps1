if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){
    . (Join-Path $PSScriptRoot 'AtomicFiles.ps1')
}

function Get-StreetPortableContinuityLedgerPath {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'PortableDiagnostics\continuity\ledger.json')
}

function Get-StreetPortableContinuityHashFromObject {
    param([Parameter(Mandatory=$true)]$Payload)
    $json=ConvertTo-Json -InputObject $Payload -Depth 12 -Compress
    $sha=[Security.Cryptography.SHA256]::Create()
    try{
        $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes($json)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()
    }finally{
        $sha.Dispose()
    }
}

function ConvertTo-StreetPortableContinuityPayload {
    param([Parameter(Mandatory=$true)]$Record)
    return [pscustomobject][ordered]@{
        schemaVersion=[int]$Record.schemaVersion
        sequence=[int]$Record.sequence
        recordedAt=[string]$Record.recordedAt
        hostLabel=[string]$Record.hostLabel
        label=[string]$Record.label
        learningRecordRelativePath=[string]$Record.learningRecordRelativePath
        learningRecordSha256=[string]$Record.learningRecordSha256
        workId=[string]$Record.workId
        commitId=[string]$Record.commitId
        previousRecordHash=[string]$Record.previousRecordHash
    }
}

function Read-StreetPortableContinuityLedger {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $path=Get-StreetPortableContinuityLedgerPath -PortableRoot $PortableRoot
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return @()}
    try{
        $parsed=Read-StreetJsonBounded -Path $path -MaximumBytes 4194304 -Description 'portable continuity ledger'
    }catch{
        throw ('PORTABLE_CONTINUITY_CORRUPT: continuity ledger is unreadable: '+$path+' | '+$_.Exception.Message)
    }
    return @($parsed)
}

function Get-StreetPortableLatestAcceptedWorkRecord {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $stateRoot=Join-Path $root 'StreetAdvisoryData'
    if(-not(Test-Path -LiteralPath $stateRoot -PathType Container)){
        throw ('PORTABLE_CONTINUITY_NO_STATE: StreetAdvisoryData is missing: '+$stateRoot)
    }

    # Accepted learning is immutable under learning\accepted-work. Learner-scoped
    # state may add parent directories, so find that exact path segment recursively.
    $needle=([IO.Path]::DirectorySeparatorChar+'learning'+[IO.Path]::DirectorySeparatorChar+'accepted-work'+[IO.Path]::DirectorySeparatorChar)
    $candidates=@(Get-ChildItem -LiteralPath $stateRoot -Recurse -File -Filter '*.json' -ErrorAction Stop|Where-Object{
        $_.FullName.IndexOf($needle,[StringComparison]::OrdinalIgnoreCase) -ge 0
    }|Sort-Object LastWriteTimeUtc,FullName -Descending)
    if($candidates.Count -lt 1){
        throw 'PORTABLE_CONTINUITY_NO_ACCEPTED_LEARNING: No immutable learning\accepted-work record exists yet. Complete one accepted learning event before recording this host.'
    }
    return $candidates[0]
}

function Test-StreetPortableContinuityChain {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $stateRoot=[IO.Path]::GetFullPath((Join-Path $root 'StreetAdvisoryData')).TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar))
    $statePrefix=$stateRoot+[IO.Path]::DirectorySeparatorChar
    $errors=New-Object System.Collections.Generic.List[string]
    $records=@()
    try{$records=@(Read-StreetPortableContinuityLedger -PortableRoot $root)}catch{$errors.Add([string]$_.Exception.Message);return [pscustomobject]@{Success=$false;RecordCount=0;Errors=$errors.ToArray();LedgerPath=(Get-StreetPortableContinuityLedgerPath -PortableRoot $root)}}

    $previous=''
    for($i=0;$i -lt $records.Count;$i++){
        $record=$records[$i]
        $sequence=$i+1
        if([int]$record.sequence -ne $sequence){$errors.Add('Sequence mismatch at continuity record '+[string]$sequence+'.')}
        if([string]$record.previousRecordHash -cne $previous){$errors.Add('previousRecordHash mismatch at continuity record '+[string]$sequence+'.')}
        $payload=ConvertTo-StreetPortableContinuityPayload -Record $record
        $expectedHash=Get-StreetPortableContinuityHashFromObject -Payload $payload
        if([string]$record.recordHash -cne $expectedHash){$errors.Add('recordHash mismatch at continuity record '+[string]$sequence+'.')}

        $relative=[string]$record.learningRecordRelativePath
        if([string]::IsNullOrWhiteSpace($relative) -or [IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)'){
            $errors.Add('Unsafe learning-record relative path at continuity record '+[string]$sequence+'.')
        }else{
            try{
                $learningPath=[IO.Path]::GetFullPath((Join-Path $stateRoot $relative))
                if(-not $learningPath.StartsWith($statePrefix,[StringComparison]::OrdinalIgnoreCase)){
                    $errors.Add('Learning record escaped StreetAdvisoryData at continuity record '+[string]$sequence+'.')
                }elseif(-not(Test-Path -LiteralPath $learningPath -PathType Leaf)){
                    $errors.Add('Accepted-learning record is missing at continuity record '+[string]$sequence+': '+$relative)
                }else{
                    $hash=([string](Get-FileHash -LiteralPath $learningPath -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
                    if($hash -cne [string]$record.learningRecordSha256){$errors.Add('Accepted-learning SHA256 mismatch at continuity record '+[string]$sequence+'.')}
                }
            }catch{$errors.Add('Accepted-learning verification failed at continuity record '+[string]$sequence+': '+$_.Exception.Message)}
        }
        $previous=[string]$record.recordHash
    }
    return [pscustomobject][ordered]@{Success=($errors.Count -eq 0);RecordCount=$records.Count;Errors=$errors.ToArray();LedgerPath=(Get-StreetPortableContinuityLedgerPath -PortableRoot $root);LastRecordHash=$previous}
}

function Add-StreetPortableContinuityRecord {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][ValidateNotNullOrEmpty()][string]$HostLabel,
        [string]$Label='accepted-learning-continuity'
    )
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $existing=Test-StreetPortableContinuityChain -PortableRoot $root
    if(-not[bool]$existing.Success){throw ('PORTABLE_CONTINUITY_CORRUPT: Existing continuity chain failed verification: '+(@($existing.Errors)-join ' | '))}
    $records=@(Read-StreetPortableContinuityLedger -PortableRoot $root)
    $learning=Get-StreetPortableLatestAcceptedWorkRecord -PortableRoot $root
    $stateRoot=[IO.Path]::GetFullPath((Join-Path $root 'StreetAdvisoryData')).TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar))
    $relative=$learning.FullName.Substring($stateRoot.Length).TrimStart([char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar))
    if($records.Count -gt 0){
        $lastRelative=[string]$records[$records.Count-1].learningRecordRelativePath
        if($relative.Equals($lastRelative,[StringComparison]::OrdinalIgnoreCase)){
            throw ('PORTABLE_CONTINUITY_NO_NEW_ACCEPTED_LEARNING: the newest immutable accepted-work record is already continuity record '+[string]$records.Count+'. Complete another accepted learning event before recording the next computer.')
        }
    }
    $learningHash=([string](Get-FileHash -LiteralPath $learning.FullName -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
    $accepted=$null
    try{$accepted=Read-StreetJsonBounded -Path $learning.FullName -MaximumBytes 4194304 -Description 'portable accepted-work record'}catch{throw ('PORTABLE_CONTINUITY_ACCEPTED_WORK_UNREADABLE: '+$learning.FullName+' | '+$_.Exception.Message)}
    $previous=if($records.Count -gt 0){[string]$records[$records.Count-1].recordHash}else{''}
    $payload=[pscustomobject][ordered]@{
        schemaVersion=1
        sequence=($records.Count+1)
        recordedAt=(Get-Date).ToString('o')
        hostLabel=$HostLabel.Trim()
        label=[string]$Label
        learningRecordRelativePath=$relative
        learningRecordSha256=$learningHash
        workId=$(if($null -ne $accepted.PSObject.Properties['workId']){[string]$accepted.workId}else{''})
        commitId=$(if($null -ne $accepted.PSObject.Properties['commitId']){[string]$accepted.commitId}else{''})
        previousRecordHash=$previous
    }
    $recordHash=Get-StreetPortableContinuityHashFromObject -Payload $payload
    $record=[pscustomobject][ordered]@{
        schemaVersion=[int]$payload.schemaVersion
        sequence=[int]$payload.sequence
        recordedAt=[string]$payload.recordedAt
        hostLabel=[string]$payload.hostLabel
        label=[string]$payload.label
        learningRecordRelativePath=[string]$payload.learningRecordRelativePath
        learningRecordSha256=[string]$payload.learningRecordSha256
        workId=[string]$payload.workId
        commitId=[string]$payload.commitId
        previousRecordHash=[string]$payload.previousRecordHash
        recordHash=$recordHash
    }
    $updated=@($records)+@($record)
    $ledgerPath=Get-StreetPortableContinuityLedgerPath -PortableRoot $root
    Write-StreetJsonAtomic -Path $ledgerPath -Object $updated -Depth 12 -Durable
    $verify=Test-StreetPortableContinuityChain -PortableRoot $root
    if(-not[bool]$verify.Success -or [int]$verify.RecordCount -ne $updated.Count){throw ('PORTABLE_CONTINUITY_WRITE_VERIFY_FAILED: '+(@($verify.Errors)-join ' | '))}
    return $record
}
