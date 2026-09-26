[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$CoreRoot,
    [Parameter(Mandatory=$true)][string]$ExpectedRevision
)
$ErrorActionPreference='Stop'

function Fail-StreetPackageVerification {
    param([Parameter(Mandatory=$true)][string]$Code,[Parameter(Mandatory=$true)][string]$Message,[int]$ExitCode=1)
    Write-Host ('[FAIL] '+$Code+': '+$Message) -ForegroundColor Red
    exit $ExitCode
}

try{
    $core=[IO.Path]::GetFullPath($CoreRoot)
    if(-not(Test-Path -LiteralPath $core -PathType Container)){Fail-StreetPackageVerification -Code 'PACKAGE_CORE_MISSING' -Message $core -ExitCode 10}
    $pathBudget=190
    if($core.Length -gt 190){
        $pathOverBy=$core.Length-$pathBudget
        Fail-StreetPackageVerification -Code 'PACKAGE_PATH_TOO_DEEP' -Message ('Street-Advisory-Core path length='+[string]$core.Length+' max='+[string]$pathBudget+' overBy='+[string]$pathOverBy+'. The one-click Diet/Super launchers normally create a temporary short-path drive automatically. If this script was launched directly, extract closer to the drive root, for example C:\StreetF83.') -ExitCode 23
    }

    # Reject reparse points before reading any payload. A textual path can remain
    # under CoreRoot while a junction/symlink resolves elsewhere, so package
    # containment must be physical as well as lexical. Walk explicitly and never
    # descend through a reparse point.
    $scanDirectories=@($core)
    for($scanIndex=0;$scanIndex -lt $scanDirectories.Count;$scanIndex++){
        $scanDirectory=[string]$scanDirectories[$scanIndex]
        $scanDirectoryItem=Get-Item -LiteralPath $scanDirectory -Force -ErrorAction Stop
        if(($scanDirectoryItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){
            Fail-StreetPackageVerification -Code 'PACKAGE_REPARSE_POINT' -Message $scanDirectory -ExitCode 21
        }
        foreach($scanItem in @(Get-ChildItem -LiteralPath $scanDirectory -Force -ErrorAction Stop)){
            if(($scanItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){
                Fail-StreetPackageVerification -Code 'PACKAGE_REPARSE_POINT' -Message $scanItem.FullName -ExitCode 21
            }
            if($scanItem.PSIsContainer){$scanDirectories += [string]$scanItem.FullName}
        }
    }

    $manifestPath=Join-Path $core 'PACKAGE-MANIFEST.json'
    $checksumsPath=Join-Path $core 'SHA256SUMS.txt'
    if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){Fail-StreetPackageVerification -Code 'PACKAGE_MANIFEST_MISSING' -Message $manifestPath -ExitCode 10}
    if(-not(Test-Path -LiteralPath $checksumsPath -PathType Leaf)){Fail-StreetPackageVerification -Code 'PACKAGE_CHECKSUMS_MISSING' -Message $checksumsPath -ExitCode 10}
    $manifestItem=Get-Item -LiteralPath $manifestPath -Force -ErrorAction Stop
    if([int64]$manifestItem.Length -gt 8388608){Fail-StreetPackageVerification -Code 'PACKAGE_MANIFEST_TOO_LARGE' -Message ('PACKAGE-MANIFEST.json bytes='+[string]$manifestItem.Length+' exceeds 8388608.') -ExitCode 24}

    $manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    if([string]$manifest.certificationPackageRevision -cne $ExpectedRevision){Fail-StreetPackageVerification -Code 'WRONG_PACKAGE_REVISION' -Message ('expected='+$ExpectedRevision+' actual='+[string]$manifest.certificationPackageRevision) -ExitCode 11}

    # F113: operator-facing root launchers live outside Street-Advisory-Core, so the
    # core payload manifest must explicitly attest them too. This prevents a ZIP or
    # extraction from passing the package gate while the Quick BAT the operator needs
    # is absent, stale, or altered.
    $packageRoot=[IO.Path]::GetFullPath((Join-Path $core '..\..'))
    $expectedCore=[IO.Path]::GetFullPath((Join-Path $packageRoot 'app\Street-Advisory-Core'))
    if($core -cne $expectedCore){Fail-StreetPackageVerification -Code 'PACKAGE_LAYOUT_INVALID' -Message ('expected core='+$expectedCore+' actual='+$core) -ExitCode 25}
    $rootLaunchers=@($manifest.rootLaunchers)
    if($rootLaunchers.Count -lt 1){Fail-StreetPackageVerification -Code 'ROOT_LAUNCHER_MANIFEST_MISSING' -Message 'PACKAGE-MANIFEST.json has no rootLaunchers inventory.' -ExitCode 26}
    $rootSeen=@{};$quickLauncherSeen=$false
    foreach($launcher in $rootLaunchers){
        $relative=[string]$launcher.path
        if([string]::IsNullOrWhiteSpace($relative) -or [IO.Path]::IsPathRooted($relative) -or $relative -match '[\/]' -or $relative -match '^\.\.?$'){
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
    if(-not $quickLauncherSeen){Fail-StreetPackageVerification -Code 'ROOT_QUICK_LAUNCHER_NOT_ATTESTED' -Message 'RUN-STREET-QUICK-CERTIFICATION.bat must be present in rootLaunchers.' -ExitCode 30}

    $corePrefix=$core
    $directorySeparator=[string][IO.Path]::DirectorySeparatorChar
    if(-not $corePrefix.EndsWith($directorySeparator)){$corePrefix += $directorySeparator}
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
        Fail-StreetPackageVerification -Code 'PACKAGE_PAYLOAD_COUNT_MISMATCH' -Message ('declared='+[string]$manifest.payloadFileCount+' entries='+[string]$entryCount+' unique='+[string]$expected.Count) -ExitCode 16
    }

    $checksumEntries=@{}
    foreach($line in [IO.File]::ReadAllLines($checksumsPath,[Text.Encoding]::UTF8)){
        if([string]::IsNullOrWhiteSpace($line)){continue}
        if($line -notmatch '^([0-9A-Fa-f]{64})\s{2}(.+)$'){Fail-StreetPackageVerification -Code 'CHECKSUM_LINE_INVALID' -Message $line -ExitCode 19}
        $hash=$matches[1].ToLowerInvariant();$relative=([string]$matches[2]).Replace('/','\');$key=$relative.ToLowerInvariant()
        if([IO.Path]::IsPathRooted($relative) -or $relative -match '(^|[\\/])\.\.([\\/]|$)'){Fail-StreetPackageVerification -Code 'UNSAFE_CHECKSUM_PATH' -Message $relative -ExitCode 19}
        if($checksumEntries.ContainsKey($key)){Fail-StreetPackageVerification -Code 'CHECKSUM_DUPLICATE_PATH' -Message $relative -ExitCode 19}
        $checksumEntries[$key]=[pscustomobject]@{Relative=$relative;Sha256=$hash}
    }
    foreach($key in $expected.Keys){
        if(-not $checksumEntries.ContainsKey($key)){Fail-StreetPackageVerification -Code 'CHECKSUM_MISSING_PATH' -Message ([string]$expected[$key].Relative) -ExitCode 19}
        if([string]$checksumEntries[$key].Sha256 -cne [string]$expected[$key].Sha256){Fail-StreetPackageVerification -Code 'CHECKSUM_MANIFEST_MISMATCH' -Message ([string]$expected[$key].Relative) -ExitCode 19}
    }
    foreach($key in $checksumEntries.Keys){if(-not $expected.ContainsKey($key)){Fail-StreetPackageVerification -Code 'CHECKSUM_UNEXPECTED_PATH' -Message ([string]$checksumEntries[$key].Relative) -ExitCode 19}}

    foreach($actual in @(Get-ChildItem -LiteralPath $core -File -Recurse -Force -ErrorAction Stop)){
        if($actual.FullName -ieq $manifestPath -or $actual.FullName -ieq $checksumsPath){continue}
        $relative=$actual.FullName.Substring($corePrefix.Length).Replace('/','\')
        if(-not $expected.ContainsKey($relative.ToLowerInvariant())){Fail-StreetPackageVerification -Code 'UNEXPECTED_PACKAGE_PAYLOAD' -Message $relative -ExitCode 15}
    }

    # Native parse gate: package verification runs before U5 or any USB write, so a
    # malformed PowerShell source file is rejected while the extracted package is
    # still read-only. ParseFile performs syntax analysis only; it does not execute
    # the source being checked.
    $parsedPowerShellCount=0
    foreach($psFile in @(Get-ChildItem -LiteralPath $core -File -Recurse -Force -Filter '*.ps1' -ErrorAction Stop)){
        $parseTokens=$null
        $parseErrors=$null
        [void][System.Management.Automation.Language.Parser]::ParseFile($psFile.FullName,[ref]$parseTokens,[ref]$parseErrors)
        if($null -ne $parseErrors -and $parseErrors.Count -gt 0){
            $relative=$psFile.FullName.Substring($corePrefix.Length).Replace('/','\')
            $firstError=[string]$parseErrors[0].Message
            Fail-StreetPackageVerification -Code 'PACKAGE_POWERSHELL_PARSE_ERROR' -Message ($relative+': '+$firstError) -ExitCode 22
        }
        $parsedPowerShellCount++
    }

    Write-Host ('[PASS] Package verified: '+[string]$entryCount+' unique contained payload files; manifest/checksum sets agree; no unexpected payload files; PowerShell parsed='+[string]$parsedPowerShellCount+'.') -ForegroundColor Green
    exit 0
}catch{
    Write-Host ('[FAIL] PACKAGE_VERIFICATION_EXCEPTION: '+$_.Exception.Message) -ForegroundColor Red
    exit 20
}
