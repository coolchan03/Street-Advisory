# Stage 5: physical Computer A -> USB -> Computer B -> USB -> Computer A
# continuity certification. The USB portableInstanceId is identity; drive letters are
# recorded as observations only and may change freely between hosts.

if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){
    . (Join-Path $PSScriptRoot 'AtomicFiles.ps1')
}
if(-not(Get-Command Test-StreetPortableContinuityChain -CommandType Function -ErrorAction SilentlyContinue)){
    . (Join-Path $PSScriptRoot 'PortableContinuity.ps1')
}

function Get-StreetPortableStage5Root {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'PortableDiagnostics\stage5')
}

function Get-StreetPortableStage5TransactionPath {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return (Join-Path (Get-StreetPortableStage5Root -PortableRoot $PortableRoot) 'transaction.json')
}

function Read-StreetPortableStage5Transaction {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $path=Get-StreetPortableStage5TransactionPath -PortableRoot $PortableRoot
    if(-not(Test-Path -LiteralPath $path -PathType Leaf)){return $null}
    try{return ([IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop)}
    catch{throw ('STAGE5_TRANSACTION_CORRUPT: '+$_.Exception.Message)}
}

function Get-StreetPortableStage5FileSha256 {
    param([Parameter(Mandatory=$true)][string]$Path,[switch]$Optional)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){
        if($Optional){return ''}
        throw ('STAGE5_EVIDENCE_FILE_MISSING: '+$Path)
    }
    return ([string](Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()
}

function Get-StreetPortableStage5PackageRevision {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $candidate=Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'Application\PACKAGE-MANIFEST.json'
    if(-not(Test-Path -LiteralPath $candidate -PathType Leaf)){return ''}
    try{$package=[IO.File]::ReadAllText($candidate,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop;return [string]$package.revision}catch{return ''}
}

function Test-StreetPortableStage5ContinuityEvidence {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Evidence)
    $count=[int]$Evidence.continuityRecordCount
    $hash=[string]$Evidence.continuityLastRecordHash
    if($count -lt 1 -or [string]::IsNullOrWhiteSpace($hash)){throw 'STAGE5_CONTINUITY_EVIDENCE_INVALID'}
    $chain=Test-StreetPortableContinuityChain -PortableRoot $PortableRoot
    if(-not[bool]$chain.Success){throw ('STAGE5_CONTINUITY_CHAIN_FAILED: '+(@($chain.Errors)-join ' | '))}
    if([int]$chain.RecordCount -lt $count){throw 'STAGE5_CONTINUITY_RECORD_DISAPPEARED'}
    $records=@(Read-StreetPortableContinuityLedger -PortableRoot $PortableRoot)
    if($records.Count -lt $count){throw 'STAGE5_CONTINUITY_RECORD_DISAPPEARED'}
    if([string]$records[$count-1].recordHash -cne $hash){throw 'STAGE5_CONTINUITY_RECORD_HASH_MISMATCH'}
    return $true
}

function Get-StreetPortableStage5Evidence {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)][string]$HostName,
        [Parameter(Mandatory=$true)][string]$HostLabel,
        [Parameter(Mandatory=$true)]$ContinuityRecord
    )
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $chain=Test-StreetPortableContinuityChain -PortableRoot $root
    if(-not[bool]$chain.Success){throw ('STAGE5_CONTINUITY_CHAIN_FAILED: '+(@($chain.Errors)-join ' | '))}
    $integrity=Join-Path $root 'portable-integrity.json'
    $pluginStatus=Join-Path $root 'StreetAdvisoryData\openclaw-plugins\PLUGIN-PORTFOLIO-LATEST.json'
    $openClawConfig=Join-Path $root 'OpenClawState\openclaw.json'
    $driveRoot=[IO.Path]::GetPathRoot($root)
    return [pscustomobject][ordered]@{
        recordedAt=(Get-Date).ToString('o')
        hostName=$HostName
        hostLabel=$HostLabel
        driveRoot=$driveRoot
        portableInstanceId=[string]$Manifest.portableInstanceId
        continuityRecordCount=[int]$chain.RecordCount
        continuityLastRecordHash=[string]$ContinuityRecord.recordHash
        continuityLearningSha256=[string]$ContinuityRecord.learningRecordSha256
        pluginStatusSha256=(Get-StreetPortableStage5FileSha256 -Path $pluginStatus -Optional)
        openClawConfigSha256=(Get-StreetPortableStage5FileSha256 -Path $openClawConfig)
        portableIntegritySha256=(Get-StreetPortableStage5FileSha256 -Path $integrity)
    }
}

function Assert-StreetPortableStage5EvidenceCurrent {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Evidence,
        [switch]$RequireMutableStateMatch
    )
    [void](Test-StreetPortableStage5ContinuityEvidence -PortableRoot $PortableRoot -Evidence $Evidence)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $integrity=Get-StreetPortableStage5FileSha256 -Path (Join-Path $root 'portable-integrity.json')
    if($integrity -cne [string]$Evidence.portableIntegritySha256){throw 'STAGE5_PORTABLE_INTEGRITY_CHANGED'}
    if($RequireMutableStateMatch){
        $openClaw=Get-StreetPortableStage5FileSha256 -Path (Join-Path $root 'OpenClawState\openclaw.json')
        if($openClaw -cne [string]$Evidence.openClawConfigSha256){throw 'STAGE5_COMPUTER_B_OPENCLAW_STATE_NOT_PRESENT'}
        $expectedPlugin=[string]$Evidence.pluginStatusSha256
        if(-not[string]::IsNullOrWhiteSpace($expectedPlugin)){
            $plugin=Get-StreetPortableStage5FileSha256 -Path (Join-Path $root 'StreetAdvisoryData\openclaw-plugins\PLUGIN-PORTFOLIO-LATEST.json')
            if($plugin -cne $expectedPlugin){throw 'STAGE5_COMPUTER_B_PLUGIN_STATE_NOT_PRESENT'}
        }
    }
    return $true
}

function Test-StreetPortableStage5Transaction {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest,[Parameter(Mandatory=$true)]$Transaction)
    if($null -eq $Transaction){throw 'STAGE5_TRANSACTION_MISSING'}
    if([int]$Transaction.schemaVersion -ne 1){throw 'STAGE5_TRANSACTION_SCHEMA_UNSUPPORTED'}
    if([string]$Transaction.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'STAGE5_PORTABLE_INSTANCE_MISMATCH'}
    $currentRevision=Get-StreetPortableStage5PackageRevision -PortableRoot $PortableRoot
    if([string]::IsNullOrWhiteSpace($currentRevision) -or [string]$Transaction.releaseVersion -cne [string]$Manifest.releaseVersion -or [string]$Transaction.packageRevision -cne $currentRevision){throw ('STAGE5_EVIDENCE_STALE_FOR_CURRENT_RELEASE: transaction release/revision='+[string]$Transaction.releaseVersion+'/'+[string]$Transaction.packageRevision+' current='+[string]$Manifest.releaseVersion+'/'+$currentRevision+'. Repeat Stage 5 after this control-layer update.')}
    $currentIntegrity=Get-StreetPortableStage5FileSha256 -Path (Join-Path $PortableRoot 'portable-integrity.json')
    if($null -eq $Transaction.computerA -or [string]$Transaction.computerA.portableIntegritySha256 -cne $currentIntegrity){throw 'STAGE5_EVIDENCE_STALE_FOR_CURRENT_RELEASE: portable integrity identity changed after Stage 5 evidence was recorded. Repeat Stage 5 for this exact appliance build.'}
    if([string]$Transaction.status -notin @('A_RECORDED','B_RECORDED','PASS')){throw 'STAGE5_TRANSACTION_STATUS_INVALID'}
    if([string]::IsNullOrWhiteSpace([string]$Transaction.initialHostName)){throw 'STAGE5_INITIAL_HOST_MISSING'}
    if($null -eq $Transaction.computerA){throw 'STAGE5_COMPUTER_A_EVIDENCE_MISSING'}
    if([string]$Transaction.computerA.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'STAGE5_COMPUTER_A_INSTANCE_MISMATCH'}
    [void](Test-StreetPortableStage5ContinuityEvidence -PortableRoot $PortableRoot -Evidence $Transaction.computerA)
    if([string]$Transaction.status -in @('B_RECORDED','PASS')){
        if([string]::IsNullOrWhiteSpace([string]$Transaction.computerBHostName)){throw 'STAGE5_COMPUTER_B_HOST_MISSING'}
        if($null -eq $Transaction.computerB){throw 'STAGE5_COMPUTER_B_EVIDENCE_MISSING'}
        [void](Test-StreetPortableStage5ContinuityEvidence -PortableRoot $PortableRoot -Evidence $Transaction.computerB)
    }
    return $true
}

function Write-StreetPortableStage5Transaction {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Transaction)
    $path=Get-StreetPortableStage5TransactionPath -PortableRoot $PortableRoot
    $parent=Split-Path -Parent $path
    if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop|Out-Null}
    Write-StreetJsonAtomic -Path $path -Object $Transaction -Depth 20 -Durable
    return $path
}

function Start-StreetPortableStage5Certification {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)][string]$HostName,
        [Parameter(Mandatory=$true)][string]$HostLabel
    )
    if($null -ne (Read-StreetPortableStage5Transaction -PortableRoot $PortableRoot)){throw 'STAGE5_TRANSACTION_ALREADY_EXISTS'}
    $continuity=Add-StreetPortableContinuityRecord -PortableRoot $PortableRoot -HostLabel $HostLabel -Label 'stage5-computer-a'
    $evidence=Get-StreetPortableStage5Evidence -PortableRoot $PortableRoot -Manifest $Manifest -HostName $HostName -HostLabel $HostLabel -ContinuityRecord $continuity
    $transaction=[pscustomobject][ordered]@{
        schemaVersion=1
        status='A_RECORDED'
        portableInstanceId=[string]$Manifest.portableInstanceId
        releaseVersion=[string]$Manifest.releaseVersion
        packageRevision=(Get-StreetPortableStage5PackageRevision -PortableRoot $PortableRoot)
        startedAt=(Get-Date).ToString('o')
        updatedAt=(Get-Date).ToString('o')
        initialHostName=$HostName
        computerBHostName=''
        computerA=$evidence
        computerB=$null
        finalComputerA=$null
    }
    [void](Write-StreetPortableStage5Transaction -PortableRoot $PortableRoot -Transaction $transaction)
    return $transaction
}

function Advance-StreetPortableStage5CertificationOnComputerB {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)][string]$HostName,
        [Parameter(Mandatory=$true)][string]$HostLabel,
        [switch]$AllowSameHostSimulation
    )
    $transaction=Read-StreetPortableStage5Transaction -PortableRoot $PortableRoot
    [void](Test-StreetPortableStage5Transaction -PortableRoot $PortableRoot -Manifest $Manifest -Transaction $transaction)
    if([string]$transaction.status -cne 'A_RECORDED'){throw 'STAGE5_EXPECTED_A_RECORDED'}
    if(-not $AllowSameHostSimulation -and [string]$transaction.initialHostName -ceq $HostName){throw 'STAGE5_COMPUTER_B_MUST_BE_DIFFERENT_HOST'}
    [void](Assert-StreetPortableStage5EvidenceCurrent -PortableRoot $PortableRoot -Evidence $transaction.computerA)
    $continuity=Add-StreetPortableContinuityRecord -PortableRoot $PortableRoot -HostLabel $HostLabel -Label 'stage5-computer-b'
    $evidence=Get-StreetPortableStage5Evidence -PortableRoot $PortableRoot -Manifest $Manifest -HostName $HostName -HostLabel $HostLabel -ContinuityRecord $continuity
    $transaction.status='B_RECORDED'
    $transaction.computerBHostName=$HostName
    $transaction.computerB=$evidence
    $transaction.updatedAt=(Get-Date).ToString('o')
    [void](Write-StreetPortableStage5Transaction -PortableRoot $PortableRoot -Transaction $transaction)
    return $transaction
}

function Complete-StreetPortableStage5CertificationOnComputerA {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest,
        [Parameter(Mandatory=$true)][string]$HostName,
        [Parameter(Mandatory=$true)][string]$HostLabel,
        [switch]$AllowSameHostSimulation
    )
    $transaction=Read-StreetPortableStage5Transaction -PortableRoot $PortableRoot
    [void](Test-StreetPortableStage5Transaction -PortableRoot $PortableRoot -Manifest $Manifest -Transaction $transaction)
    if([string]$transaction.status -cne 'B_RECORDED'){throw 'STAGE5_EXPECTED_B_RECORDED'}
    if(-not $AllowSameHostSimulation -and [string]$transaction.initialHostName -cne $HostName){throw 'STAGE5_RETURN_MUST_BE_ORIGINAL_COMPUTER_A'}
    if([string]$transaction.computerBHostName -ceq [string]$transaction.initialHostName -and -not $AllowSameHostSimulation){throw 'STAGE5_COMPUTER_B_WAS_NOT_DISTINCT'}
    [void](Assert-StreetPortableStage5EvidenceCurrent -PortableRoot $PortableRoot -Evidence $transaction.computerA)
    [void](Assert-StreetPortableStage5EvidenceCurrent -PortableRoot $PortableRoot -Evidence $transaction.computerB -RequireMutableStateMatch)
    [void](Test-StreetPortableContinuityChain -PortableRoot $PortableRoot)
    $transaction.status='PASS'
    $transaction.updatedAt=(Get-Date).ToString('o')
    $transaction.completedAt=(Get-Date).ToString('o')
    $transaction.finalComputerA=[pscustomobject][ordered]@{hostName=$HostName;hostLabel=$HostLabel;driveRoot=[IO.Path]::GetPathRoot([IO.Path]::GetFullPath($PortableRoot));verifiedAt=(Get-Date).ToString('o')}
    [void](Write-StreetPortableStage5Transaction -PortableRoot $PortableRoot -Transaction $transaction)
    [void](Test-StreetPortableStage5Transaction -PortableRoot $PortableRoot -Manifest $Manifest -Transaction $transaction)
    return $transaction
}
