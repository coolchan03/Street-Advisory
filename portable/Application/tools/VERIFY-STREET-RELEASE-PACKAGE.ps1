[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$CoreRoot,
    [Parameter(Mandatory=$true)][string]$ExpectedRevision
)
$ErrorActionPreference='Stop'

function Fail-StreetPackageVerification {
    param([Parameter(Mandatory=$true)][string]$Code,[AllowEmptyString()][string]$Message,[int]$ExitCode=1)
    if([string]::IsNullOrWhiteSpace($Message)){$Message='<empty diagnostic>'}
    Write-Host ('[FAIL] '+$Code+': '+$Message) -ForegroundColor Red
    exit $ExitCode
}

function Test-StreetPackageAtomicTransactionDebris {
    param([Parameter(Mandatory=$true)][string]$RelativePath)
    $normalized=([string]$RelativePath).Replace('\','/')
    return [bool]($normalized -match '(?i)(^|/)\.sa-(?:(?:tmp|fix)-[^/]*\.tmp|rb-[^/]*\.bak|rollback-[^/]*\.tmp|failed-destination-[^/]*\.bak)$')
}

try {
    $core=[IO.Path]::GetFullPath($CoreRoot)
    if(-not(Test-Path -LiteralPath $core -PathType Container)){Fail-StreetPackageVerification -Code 'PACKAGE_CORE_MISSING' -Message $core -ExitCode 10}
    if($core.Length -gt 190){
        Fail-StreetPackageVerification -Code 'PACKAGE_PATH_TOO_DEEP' -Message ('core path length='+$core.Length+' max=190') -ExitCode 23
    }

    $scan=@($core)
    for($i=0;$i -lt $scan.Count;$i++){
        $dir=[string]$scan[$i]
        $dirItem=Get-Item -LiteralPath $dir -Force -ErrorAction Stop
        if(($dirItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){Fail-StreetPackageVerification -Code 'PACKAGE_REPARSE_POINT' -Message $dir -ExitCode 21}
        foreach($item in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction Stop)){
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){Fail-StreetPackageVerification -Code 'PACKAGE_REPARSE_POINT' -Message $item.FullName -ExitCode 21}
            if($item.PSIsContainer){$scan += $item.FullName}
        }
    }

    $manifestPath=Join-Path $core 'PACKAGE-MANIFEST.json'
    $checksumsPath=Join-Path $core 'SHA256SUMS.txt'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){Fail-StreetPackageVerification -Code 'PACKAGE_MANIFEST_MISSING' -Message $manifestPath -ExitCode 10}
    if(-not(Test-Path -LiteralPath $checksumsPath -PathType Leaf)){Fail-StreetPackageVerification -Code 'PACKAGE_CHECKSUMS_MISSING' -Message $checksumsPath -ExitCode 10}
    $manifestItem=Get-Item -LiteralPath $manifestPath -Force -ErrorAction Stop
    if([int64]$manifestItem.Length -gt 8388608){Fail-StreetPackageVerification -Code 'PACKAGE_MANIFEST_TOO_LARGE' -Message ([string]$manifestItem.Length) -ExitCode 24}

    $manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    if([string]$manifest.certificationPackageRevision -cne $ExpectedRevision){
        Fail-StreetPackageVerification -Code 'WRONG_PACKAGE_REVISION' -Message ('expected='+$ExpectedRevision+' actual='+[string]$manifest.certificationPackageRevision) -ExitCode 11
    }

    $leaf=[IO.Path]::GetFileName($core)
    $parentLeaf=[IO.Path]::GetFileName([IO.Path]::GetDirectoryName($core))
    $isInstalledLayout=($leaf -ieq 'Application')
    $isSealedLayout=(($leaf -ieq 'Street-Advisory-Core') -and ($parentLeaf -ieq 'app'))
    if(-not($isInstalledLayout -or $isSealedLayout)){
        Fail-StreetPackageVerification -Code 'PACKAGE_LAYOUT_INVALID' -Message ('unsupported core layout: '+$core) -ExitCode 25
    }

    if($isSealedLayout){
        $packageRoot=[IO.Path]::GetFullPath((Join-Path $core '..\..'))
        $rootLaunchers=@($manifest.rootLaunchers)
        if($rootLaunchers.Count -lt 1){Fail-StreetPackageVerification -Code 'ROOT_LAUNCHER_MANIFEST_MISSING' -Message 'PACKAGE-MANIFEST.json has no rootLaunchers inventory.' -ExitCode 26}
        $rootSeen=@{}
        $quickLauncherSeen=$false
        foreach($launcher in $rootLaunchers){
            $relative=[string]$launcher.path
            if([string]::IsNullOrWhiteSpace($relative) -or [IO.Path]::IsPathRooted($relative) -or $relative -match '[\\/]' -or $relative -match '^\.\.?$'){
                Fail-StreetPackageVerification -Code 'UNSAFE_ROOT_LAUNCHER_PATH' -Message $relative -ExitCode 26
            }
            $key=$relative.ToLowerInvariant()
            if($rootSeen.ContainsKey($key)){Fail-StreetPackageVerification -Code 'DUPLICATE_ROOT_LAUNCHER' -Message $relative -ExitCode 26}
            $path=[IO.Path]::GetFullPath((Join-Path $packageRoot $relative))
            if([IO.Path]::GetDirectoryName($path) -cne $packageRoot){Fail-StreetPackageVerification -Code 'UNSAFE_ROOT_LAUNCHER_PATH' -Message $relative -ExitCode 26}
            if(-not(Test-Path -LiteralPath $path -PathType Leaf)){Fail-StreetPackageVerification -Code 'ROOT_LAUNCHER_MISSING' -Message $relative -ExitCode 27}
            $item=Get-Item -LiteralPath $path -Force -ErrorAction Stop
            if([int64]$item.Length -ne [int64]$launcher.size){Fail-StreetPackageVerification -Code 'ROOT_LAUNCHER_SIZE_MISMATCH' -Message $relative -ExitCode 28}
            $hash=(Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
            if($hash -cne ([string]$launcher.sha256).ToLowerInvariant()){Fail-StreetPackageVerification -Code 'ROOT_LAUNCHER_HASH_MISMATCH' -Message $relative -ExitCode 29}
            $rootSeen[$key]=$true
            if($relative -ceq 'RUN-STREET-QUICK-CERTIFICATION.bat'){$quickLauncherSeen=$true}
        }
        if(-not $quickLauncherSeen){Fail-StreetPackageVerification -Code 'ROOT_QUICK_LAUNCHER_NOT_ATTESTED' -Message 'RUN-STREET-QUICK-CERTIFICATION.bat' -ExitCode 30}
    }

    $corePrefix=$core
    $sep=[string][IO.Path]::DirectorySeparatorChar
    if(-not $corePrefix.EndsWith($sep)){$corePrefix += $sep}
    $expected=@{}
    $entryCount=0
    foreach($file in @($manifest.files)){
        $raw=[string]$file.path
        if([string]::IsNullOrWhiteSpace($raw) -or [IO.Path]::IsPathRooted($raw) -or $raw -match '(^|[\\/])\.\.([\\/]|$)'){
            Fail-StreetPackageVerification -Code 'UNSAFE_PACKAGE_PAYLOAD_PATH' -Message $raw -ExitCode 17
        }
        $relative=$raw.Replace('/','\')
        $key=$relative.ToLowerInvariant()
        if($expected.ContainsKey($key)){Fail-StreetPackageVerification -Code 'DUPLICATE_PACKAGE_PAYLOAD' -Message $relative -ExitCode 18}
        $path=[IO.Path]::GetFullPath((Join-Path $core $relative))
        if(-not $path.StartsWith($corePrefix,[StringComparison]::OrdinalIgnoreCase)){Fail-StreetPackageVerification -Code 'UNSAFE_PACKAGE_PAYLOAD_PATH' -Message $relative -ExitCode 17}
        if(-not(Test-Path -LiteralPath $path -PathType Leaf)){Fail-StreetPackageVerification -Code 'MISSING_PACKAGE_PAYLOAD' -Message $relative -ExitCode 12}
        $item=Get-Item -LiteralPath $path -Force -ErrorAction Stop
        if([int64]$item.Length -ne [int64]$file.size){Fail-StreetPackageVerification -Code 'PACKAGE_SIZE_MISMATCH' -Message $relative -ExitCode 13}
        $hash=(Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
        $declared=([string]$file.sha256).ToLowerInvariant()
        if($hash -cne $declared){Fail-StreetPackageVerification -Code 'PACKAGE_HASH_MISMATCH' -Message $relative -ExitCode 14}
        $expected[$key]=[pscustomobject]@{Relative=$relative;Sha256=$declared}
        $entryCount++
    }
    if([int]$manifest.payloadFileCount -ne $entryCount -or $expected.Count -ne $entryCount){
        Fail-StreetPackageVerification -Code 'PACKAGE_PAYLOAD_COUNT_MISMATCH' -Message ('declared='+[string]$manifest.payloadFileCount+' entries='+$entryCount+' unique='+$expected.Count) -ExitCode 16
    }

    $checksumEntries=@{}
    foreach($line in [IO.File]::ReadAllLines($checksumsPath,[Text.Encoding]::UTF8)){
        if([string]::IsNullOrWhiteSpace($line)){continue}
        if($line -notmatch '^([0-9A-Fa-f]{64})\s{2}(.+)$'){Fail-StreetPackageVerification -Code 'CHECKSUM_LINE_INVALID' -Message $line -ExitCode 19}
        $hash=$matches[1].ToLowerInvariant()
        $relative=([string]$matches[2]).Replace('/','\')
        $key=$relative.ToLowerInvariant()
        if([IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)'){Fail-StreetPackageVerification -Code 'UNSAFE_CHECKSUM_PATH' -Message $relative -ExitCode 19}
        if($checksumEntries.ContainsKey($key)){Fail-StreetPackageVerification -Code 'CHECKSUM_DUPLICATE_PATH' -Message $relative -ExitCode 19}
        $checksumEntries[$key]=[pscustomobject]@{Relative=$relative;Sha256=$hash}
    }
    foreach($key in $expected.Keys){
        if(-not $checksumEntries.ContainsKey($key)){Fail-StreetPackageVerification -Code 'CHECKSUM_MISSING_PATH' -Message ([string]$expected[$key].Relative) -ExitCode 19}
        if([string]$checksumEntries[$key].Sha256 -cne [string]$expected[$key].Sha256){Fail-StreetPackageVerification -Code 'CHECKSUM_MANIFEST_MISMATCH' -Message ([string]$expected[$key].Relative) -ExitCode 19}
    }
    foreach($key in $checksumEntries.Keys){
        if(-not $expected.ContainsKey($key)){Fail-StreetPackageVerification -Code 'CHECKSUM_UNEXPECTED_PATH' -Message ([string]$checksumEntries[$key].Relative) -ExitCode 19}
    }

    foreach($actual in @(Get-ChildItem -LiteralPath $core -File -Recurse -Force -ErrorAction Stop)){
        if($actual.FullName -ieq $manifestPath -or $actual.FullName -ieq $checksumsPath){continue}
        $relative=$actual.FullName.Substring($corePrefix.Length).Replace('/','\')
        if(Test-StreetPackageAtomicTransactionDebris -RelativePath $relative){continue}
        if(-not $expected.ContainsKey($relative.ToLowerInvariant())){Fail-StreetPackageVerification -Code 'UNEXPECTED_PACKAGE_PAYLOAD' -Message $relative -ExitCode 15}
    }

    $parsedPowerShellCount=0
    foreach($psFile in @(Get-ChildItem -LiteralPath $core -File -Recurse -Force -Filter '*.ps1' -ErrorAction Stop)){
        $tokens=$null;$errors=$null
        [void][System.Management.Automation.Language.Parser]::ParseFile($psFile.FullName,[ref]$tokens,[ref]$errors)
        if($null -ne $errors -and $errors.Count -gt 0){
            $relative=$psFile.FullName.Substring($corePrefix.Length).Replace('/','\')
            Fail-StreetPackageVerification -Code 'PACKAGE_POWERSHELL_PARSE_ERROR' -Message ($relative+': '+[string]$errors[0].Message) -ExitCode 22
        }
        $parsedPowerShellCount++
    }

    Write-Host ('[PASS] Package verified: '+$entryCount+' unique contained payload files; manifest/checksum sets agree; no unexpected payload files; PowerShell parsed='+$parsedPowerShellCount+'.') -ForegroundColor Green
    exit 0
}catch{
    Write-Host ('[FAIL] PACKAGE_VERIFICATION_EXCEPTION: '+$_.Exception.Message) -ForegroundColor Red
    exit 20
}
