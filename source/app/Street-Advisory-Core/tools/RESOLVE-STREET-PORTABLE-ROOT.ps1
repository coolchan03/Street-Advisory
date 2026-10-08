[CmdletBinding()]
param(
    [string]$ExplicitRoot='',
    [string]$ExpectedPortableInstanceId='',
    [switch]$PortableInstanceIdOnly
)
$ErrorActionPreference='Stop'
if(-not[string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId) -and $ExpectedPortableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){
    [Console]::Error.WriteLine('INVALID_EXPECTED_PORTABLE_INSTANCE_ID: ExpectedPortableInstanceId must be a 32-character hexadecimal portable instance ID.')
    exit 45
}

function New-StreetPortableCandidateResult {
    param(
        [Parameter(Mandatory=$true)][string]$Candidate,
        [Parameter(Mandatory=$true)][bool]$Valid,
        [string]$Root='',
        [string]$Reason='',
        [string]$PortableInstanceId=''
    )
    return [pscustomobject][ordered]@{Candidate=$Candidate;Valid=$Valid;Root=$Root;Reason=$Reason;PortableInstanceId=$PortableInstanceId}
}

function Resolve-StreetPortableCandidate {
    param([Parameter(Mandatory=$true)][string]$Candidate)
    try{
        $root=[IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Candidate))
    }catch{
        return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Reason ('INVALID_PATH: '+$_.Exception.Message)
    }
    if(-not(Test-Path -LiteralPath $root -PathType Container)){
        return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason 'NOT_PRESENT'
    }
    try{
        $rootItem=Get-Item -LiteralPath $root -Force -ErrorAction Stop
        if(($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){
            return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason 'ROOT_REPARSE_POINT'
        }
        foreach($relative in @('StreetAdvisoryData','OpenClawState','PortableDiagnostics','.portable-runtime')){
            $mutablePath=Join-Path $root $relative
            if(Test-Path -LiteralPath $mutablePath){
                $mutableItem=Get-Item -LiteralPath $mutablePath -Force -ErrorAction Stop
                if(($mutableItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){
                    return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason ('MUTABLE_ROOT_REPARSE_POINT: '+$relative)
                }
            }
        }
        $manifestPath=Join-Path $root 'portable-runtime.json'
        if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){
            return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason 'MISSING_PORTABLE_MANIFEST'
        }
        foreach($relative in @('Application','START-STREET-PORTABLE.bat','START-STREET-PORTABLE.ps1','portable-integrity.json','portable-integrity.sha256')){
            $path=Join-Path $root $relative
            if($relative -eq 'Application'){
                if(-not(Test-Path -LiteralPath $path -PathType Container)){
                    return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason ('MISSING_IDENTITY_COMPONENT: '+$relative)
                }
            }elseif(-not(Test-Path -LiteralPath $path -PathType Leaf)){
                return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason ('MISSING_IDENTITY_COMPONENT: '+$relative)
            }
        }
        $manifestItem=Get-Item -LiteralPath $manifestPath -Force -ErrorAction Stop
        # Safeguard: discovery must reject oversized portable identity records before allocation.
        if([int64]$manifestItem.Length -gt 262144){return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason 'PORTABLE_MANIFEST_TOO_LARGE'}
        $manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
        if([int]$manifest.schemaVersion -notin @(3,4,5)){
            return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason ('UNSUPPORTED_SCHEMA: '+[string]$manifest.schemaVersion)
        }
        $instanceId=[string]$manifest.portableInstanceId
        if([int]$manifest.schemaVersion -ge 5){
            if($instanceId -notmatch '^[0-9a-fA-F]{32}$'){
                return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason 'INVALID_PORTABLE_INSTANCE_ID'
            }
            if([string]$manifest.portableMode -eq 'fully-self-contained-windows' -and [string]$manifest.portableStatePolicy -notin @('usb-authoritative-mutable-state','hybrid-local-mutable-state')){
                return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason ('UNSUPPORTED_STATE_POLICY: '+[string]$manifest.portableStatePolicy) -PortableInstanceId $instanceId
            }
        }
        if(-not[string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId) -and $instanceId -cne $ExpectedPortableInstanceId){
            return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason ('PORTABLE_INSTANCE_ID_MISMATCH: expected='+$ExpectedPortableInstanceId+' actual='+$instanceId) -PortableInstanceId $instanceId
        }
        $trimChars=[char[]]@([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
        $resolved=$root.TrimEnd($trimChars)
        return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $true -Root $resolved -Reason 'PASS' -PortableInstanceId $instanceId
    }catch{
        $reason=('PROBE_EXCEPTION: '+$_.Exception.Message).Replace("`r",' ').Replace("`n",' ')
        return New-StreetPortableCandidateResult -Candidate $Candidate -Valid $false -Root $root -Reason $reason
    }
}

function Write-StreetPortableCandidateRejection {
    param([Parameter(Mandatory=$true)]$Result)
    $reason=[string]$Result.Reason
    if($reason -eq 'NOT_PRESENT'){return}
    [Console]::Error.WriteLine('CANDIDATE_REJECTED: '+[string]$Result.Root+' | Reason='+$reason)
}

function Write-StreetPortableResolvedResult {
    param([Parameter(Mandatory=$true)]$Result)
    if($PortableInstanceIdOnly){[Console]::Out.WriteLine([string]$Result.PortableInstanceId)}else{[Console]::Out.WriteLine([string]$Result.Root)}
}

if([string]::IsNullOrWhiteSpace($ExplicitRoot)){$ExplicitRoot=[string]$env:STREET_PORTABLE_ROOT}
if(-not[string]::IsNullOrWhiteSpace($ExplicitRoot)){
    $result=Resolve-StreetPortableCandidate -Candidate $ExplicitRoot
    if(-not[bool]$result.Valid){
        Write-StreetPortableCandidateRejection -Result $result
        [Console]::Error.WriteLine('INVALID_STREET_PORTABLE_ROOT: STREET_PORTABLE_ROOT was supplied but does not identify a valid Street Advisory portable appliance: '+$ExplicitRoot)
        exit 41
    }
    Write-StreetPortableResolvedResult -Result $result;exit 0
}

$found=@()
$scanDrives=@()
try{
    $scanDrives=@([IO.DriveInfo]::GetDrives() | Where-Object {
        $_.IsReady -and $_.DriveType -in @([IO.DriveType]::Fixed,[IO.DriveType]::Removable)
    } | Sort-Object Name)
}catch{
    [Console]::Error.WriteLine('PORTABLE_DRIVE_ENUMERATION_FAILED: '+$_.Exception.Message)
    exit 44
}
foreach($drive in $scanDrives){
    $driveRoot=[string]$drive.RootDirectory.FullName
    foreach($relativeCandidate in @('Street Advisory','AI Projects\\Street Advisory')){
        $candidate=Join-Path $driveRoot $relativeCandidate
        $result=Resolve-StreetPortableCandidate -Candidate $candidate
        if([bool]$result.Valid){
            if([string]$result.Root -notin $found){$found += [string]$result.Root}
        }else{
            Write-StreetPortableCandidateRejection -Result $result
        }
    }
}
if($found.Count -eq 0){
    if(-not[string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId)){[Console]::Error.WriteLine('NO_STREET_PORTABLE_ROOT: The expected Street Advisory portable appliance '+$ExpectedPortableInstanceId+' was not found on any ready local fixed/removable drive.')}
    else{[Console]::Error.WriteLine('NO_STREET_PORTABLE_ROOT: No valid Street Advisory portable appliance was found on any ready local fixed/removable drive.')}
    exit 42
}
if($found.Count -gt 1){[Console]::Error.WriteLine('MULTIPLE_STREET_PORTABLE_ROOTS: More than one valid Street Advisory portable appliance matched. Set STREET_PORTABLE_ROOT explicitly to the intended drive. Candidates: '+($found -join ' | '));exit 43}
$selected=Resolve-StreetPortableCandidate -Candidate ([string]$found[0])
if(-not[bool]$selected.Valid){[Console]::Error.WriteLine('PORTABLE_ROOT_CHANGED_DURING_RESOLUTION: '+[string]$found[0]);exit 46}
Write-StreetPortableResolvedResult -Result $selected
