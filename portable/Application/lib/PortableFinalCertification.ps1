# v25.9: aggregate physical/software portability certification evidence.
# This layer never fabricates Stage 5 cross-host evidence. It only accepts the
# durable transaction written by the real A -> B -> A certification.

if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){
    . (Join-Path $PSScriptRoot 'AtomicFiles.ps1')
}

function Get-StreetPortableHostScratchResidue {
    param([Parameter(Mandatory=$true)]$Manifest)
    $residue=New-Object 'System.Collections.Generic.List[string]'
    $f59=Get-StreetPortableF59OpenClawLocalSessionBase -Manifest $Manifest
    if(Test-Path -LiteralPath $f59){$residue.Add([IO.Path]::GetFullPath($f59))}
    foreach($legacy in @(
        (Get-StreetPortableLocalSessionBase -Manifest $Manifest),
        (Get-StreetPortableF57LocalSessionBase -Manifest $Manifest),
        (Get-StreetPortableLegacyLocalSessionBase -Manifest $Manifest)
    )){if(Test-Path -LiteralPath $legacy){$residue.Add([IO.Path]::GetFullPath($legacy))}}
    if(-not[string]::IsNullOrWhiteSpace([string]$env:LOCALAPPDATA) -and [string]$Manifest.portableInstanceId -match '^[0-9a-fA-F]{32}$'){
        $stage6Instance=Join-Path (Join-Path ([IO.Path]::GetFullPath([string]$env:LOCALAPPDATA)) 'SA-Stage6') ([string]$Manifest.portableInstanceId).ToLowerInvariant()
        if(Test-Path -LiteralPath $stage6Instance){$residue.Add([IO.Path]::GetFullPath($stage6Instance))}
    }
    # v25.9 uses unique per-run OpenClaw and TEMP leaves. Stable parents may remain.
    if(Get-Command Get-StreetPortableOwnedEphemeralOpenClawSessionRoots -CommandType Function -ErrorAction SilentlyContinue){
        foreach($ownedSession in @(Get-StreetPortableOwnedEphemeralOpenClawSessionRoots -Manifest $Manifest)){if(Test-Path -LiteralPath $ownedSession){$residue.Add([IO.Path]::GetFullPath($ownedSession))}}
    }
    $localApp=[string]$env:LOCALAPPDATA
    if([string]::IsNullOrWhiteSpace($localApp)){$localApp=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)}
    if(-not[string]::IsNullOrWhiteSpace($localApp)){
        $tempBase=[IO.Path]::GetFullPath((Join-Path $localApp 'StreetAdvisoryAI\work\T'))
        if(Test-Path -LiteralPath $tempBase -PathType Container){
            foreach($dir in @(Get-ChildItem -LiteralPath $tempBase -Directory -Force -ErrorAction SilentlyContinue)){
                if([string]$dir.Name -notmatch '^t-[0-9a-fA-F]{8}$'){continue}
                $ownerPath=Get-StreetPortableHostTempOwnerPath -Root ([string]$dir.FullName)
                if(Test-Path -LiteralPath $ownerPath -PathType Leaf){$residue.Add([IO.Path]::GetFullPath([string]$dir.FullName))}
            }
        }
    }
    # In P-only mode inspect only the process-bound P: sandbox, not the host profile.
    $userProfileRoot=if([string]$env:STREET_ADVISORY_P_ONLY -ceq '1'){[string]$env:USERPROFILE}else{[Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)}
    if(-not[string]::IsNullOrWhiteSpace($userProfileRoot)){
        $hostTemp=Join-Path $userProfileRoot 'ST\T'
        if((Test-Path -LiteralPath $hostTemp -PathType Container) -and (Test-Path -LiteralPath (Get-StreetPortableHostTempOwnerPath -Root $hostTemp) -PathType Leaf)){$residue.Add([IO.Path]::GetFullPath($hostTemp))}
        # Retired SA/SADV roots count as Street residue only when an ownership marker
        # or matching session owner record exists. Ambiguous user folders are preserved
        # and ignored rather than blocking the current LocalAppData runtime.
        foreach($legacyName in @('SA','SADV')){
            $legacyShortRoot=[IO.Path]::GetFullPath((Join-Path $userProfileRoot $legacyName))
            $legacyDisposable=Join-Path $legacyShortRoot 'O'
            $legacyMarker=Join-Path $legacyShortRoot '.street-owned.json'
            $legacyOwner=Join-Path $legacyDisposable 'owner.json'
            if((Test-Path -LiteralPath $legacyDisposable -PathType Container) -and ((Test-Path -LiteralPath $legacyMarker -PathType Leaf) -or (Test-Path -LiteralPath $legacyOwner -PathType Leaf))){
                $residue.Add([IO.Path]::GetFullPath($legacyDisposable))
            }
        }
    }
    $temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if(Test-Path -LiteralPath $temp -PathType Container){
        $patterns=@(
            '^StreetAdvisoryPortable-[0-9a-fA-F]{32}$',
            '^StreetAdvisory-OneClick-[0-9]+-[0-9]+$',
            '^SA-Role-[0-9a-fA-F]{8}$',
            '^SA-Util-[0-9a-fA-F]{8}$',
            '^SA-Mon-[0-9a-fA-F]{8}$',
            '^StreetEvolution-[0-9a-fA-F]{32}$',
            '^StreetEvolutionPreflight-[0-9a-fA-F]{32}$',
            '^StreetKnowledgeExport-[0-9a-fA-F]{32}$',
            '^StreetKnowledgeImport-[0-9a-fA-F]{32}$'
        )
        foreach($dir in @(Get-ChildItem -LiteralPath $temp -Directory -Force -ErrorAction SilentlyContinue)){
            $leaf=[string]$dir.Name
            if(@($patterns|Where-Object{$leaf -match $_}).Count -gt 0){$residue.Add([IO.Path]::GetFullPath([string]$dir.FullName))}
        }
    }
    return @($residue|Select-Object -Unique)
}

function Get-StreetPortableFinalCertificationRoot {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    return (Join-Path ([IO.Path]::GetFullPath($PortableRoot)) 'PortableDiagnostics\final-certification')
}

function Test-StreetPortableFinalPhysicalEvidence {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)]$Manifest
    )
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $stage5=Read-StreetPortableStage5Transaction -PortableRoot $root
    if($null -eq $stage5 -or [string]$stage5.status -cne 'PASS'){
        throw 'FINAL_CERT_REQUIRES_STAGE5_PASS: complete the real Computer A -> USB -> Computer B -> USB -> Computer A certification first.'
    }
    [void](Test-StreetPortableStage5Transaction -PortableRoot $root -Manifest $Manifest -Transaction $stage5)

    $stage6Path=Join-Path $root 'PortableDiagnostics\stage6\LATEST.json'
    if(-not(Test-Path -LiteralPath $stage6Path -PathType Leaf)){
        throw 'FINAL_CERT_REQUIRES_STAGE6_PASS: Stage 6 evidence is missing.'
    }
    if(-not(Get-Command Read-StreetJsonBounded -CommandType Function -ErrorAction SilentlyContinue)){throw 'FINAL_CERT_REQUIRES_STAGE6_PASS: bounded JSON reader is unavailable.'}
    try{$stage6=Read-StreetJsonBounded -Path $stage6Path -MaximumBytes 4194304 -Description 'Stage 6 certification evidence'}
    catch{throw ('FINAL_CERT_REQUIRES_STAGE6_PASS: Stage 6 evidence is unreadable or oversized. '+$_.Exception.Message)}
    if([string]$stage6.status -cne 'PASS' -or [int]$stage6.failed -ne 0 -or -not[bool]$stage6.scratchCleanupVerified){
        throw 'FINAL_CERT_REQUIRES_STAGE6_PASS: the most recent Stage 6 torture certification did not pass cleanly.'
    }
    if([string]$stage6.portableInstanceId -cne [string]$Manifest.portableInstanceId){
        throw 'FINAL_CERT_STAGE6_INSTANCE_MISMATCH: Stage 6 evidence belongs to another portable appliance.'
    }
    return [pscustomobject][ordered]@{
        physicalStage5Status='PASS'
        physicalStage6Status='PASS'
        stage5CompletedAt=[string]$stage5.completedAt
        stage5InitialHost=[string]$stage5.initialHostName
        stage5ComputerBHost=[string]$stage5.computerBHostName
        stage6CompletedAt=[string]$stage6.completedAt
        stage6PassedScenarios=[int]$stage6.passed
    }
}

function Write-StreetPortableFinalCertificationReport {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$SoftwareStatus,
        [Parameter(Mandatory=$true)]$PhysicalEvidence,
        [Parameter(Mandatory=$true)][object[]]$Components,
        [string]$ErrorMessage=''
    )
    $dir=Get-StreetPortableFinalCertificationRoot -PortableRoot $PortableRoot
    if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop|Out-Null}
    $report=[pscustomobject][ordered]@{
        schemaVersion=1
        certification='Street Advisory v25.9 portable certification'
        softwareStatus=$SoftwareStatus
        physicalStage5Status=[string]$PhysicalEvidence.physicalStage5Status
        physicalStage6Status=[string]$PhysicalEvidence.physicalStage6Status
        completedAt=(Get-Date).ToString('o')
        portableRoot=[IO.Path]::GetFullPath($PortableRoot)
        stage5InitialHost=[string]$PhysicalEvidence.stage5InitialHost
        stage5ComputerBHost=[string]$PhysicalEvidence.stage5ComputerBHost
        components=@($Components)
        error=$ErrorMessage
    }
    $path=Join-Path $dir 'LATEST.json'
    Write-StreetJsonAtomic -Path $path -Object $report -Depth 20 -Durable
    return $path
}
