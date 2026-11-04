# Process-local P-drive-only runtime paths. Never changes machine/user environment.
# This module must be loaded by the launcher before OpenClaw, npm, or TEMP access.
function Initialize-StreetPortablePOnlyEnvironment {
    param([Parameter(Mandatory=$true)][string]$PortableRoot)
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $volume=[IO.Path]::GetPathRoot($root)
    if($volume -notmatch '^[A-Za-z]:\\$'){throw 'P_ONLY_ROOT_DRIVE_REQUIRED'}
    $diag=Join-Path $root 'PortableDiagnostics'
    $base=Join-Path $diag 'exam-temp\p-only'
    foreach($path in @($root,$diag,(Join-Path $diag 'exam-temp'),$base)){
        if(Test-Path -LiteralPath $path){
            $item=Get-Item -LiteralPath $path -Force -ErrorAction Stop
            if(-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('P_ONLY_UNSAFE_SCRATCH_PATH: '+$path)}
        }
    }
    [void][IO.Directory]::CreateDirectory($base)
    $dirs=@{User='U';Local='L';Roaming='R';Temp='T';Npm='N';Pip='I';Cache='C'}
    foreach($name in @($dirs.Keys)){
        $path=Join-Path $base $dirs[$name]
        if(Test-Path -LiteralPath $path){
            $item=Get-Item -LiteralPath $path -Force -ErrorAction Stop
            if(-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('P_ONLY_UNSAFE_CHILD: '+$path)}
        }
        [void][IO.Directory]::CreateDirectory($path)
    }
    $user=Join-Path $base 'U'
    $env:STREET_ADVISORY_P_ONLY='1'
    # Opt the bundled OpenClaw fs-safe writer into its locked content-verification
    # mode only under this portable root. Nothing outside P is altered.
    $env:STREET_ADVISORY_FSSAFE_PORTABLE_ROOT=$root
    $fsSafe=Join-Path $root 'Runtime\OpenClaw\node_modules\openclaw\node_modules\@openclaw\fs-safe\dist\root-impl.js'
    if(-not(Test-Path -LiteralPath $fsSafe -PathType Leaf)){throw 'P_ONLY_FSSAFE_COMPAT_MISSING'}
    $fsSafeSource=[IO.File]::ReadAllText($fsSafe,[Text.Encoding]::UTF8)
    if(-not $fsSafeSource.Contains('STREET_ADVISORY_FSSAFE_PORTABLE_ROOT') -or -not $fsSafeSource.Contains('params.renameIdentity !== "verify-content-with-lock"')){throw 'P_ONLY_FSSAFE_COMPAT_UNPATCHED: run Application\tools\REPAIR-STREET-OPENCLAW-PONLY-FSSAFE.ps1 -Apply, then reseal and verify.'}
    $atomicPath=Join-Path $root 'Runtime\OpenClaw\node_modules\openclaw\node_modules\@openclaw\fs-safe\dist\replace-file.js'
    if(-not(Test-Path -LiteralPath $atomicPath -PathType Leaf)){throw 'P_ONLY_ATOMIC_COMPAT_MISSING'}
    $atomicSource=[IO.File]::ReadAllText($atomicPath,[Text.Encoding]::UTF8)
    if(-not $atomicSource.Contains('function withStreetPortableAtomicIdentity(options)') -or -not $atomicSource.Contains('options = withStreetPortableAtomicIdentity(options);')){throw 'P_ONLY_ATOMIC_COMPAT_UNPATCHED: run Application\tools\REPAIR-STREET-OPENCLAW-PONLY-ATOMIC.ps1 -Apply, then reseal and verify.'}
    $env:STREET_ADVISORY_PORTABLE_HOST_CACHE_ROOT=$base
    $env:USERPROFILE=$user
    $env:HOME=$user
    $env:HOMEDRIVE=$volume.Substring(0,2)
    $env:HOMEPATH=$user.Substring(2)
    $env:LOCALAPPDATA=Join-Path $base 'L'
    $env:APPDATA=Join-Path $base 'R'
    $env:TEMP=Join-Path $base 'T'
    $env:TMP=$env:TEMP
    $env:NPM_CONFIG_CACHE=Join-Path $base 'N'
    $env:PIP_CACHE_DIR=Join-Path $base 'I'
    $env:XDG_CACHE_HOME=Join-Path $base 'C'
    $env:XDG_CONFIG_HOME=$env:APPDATA
    $env:XDG_DATA_HOME=$env:LOCALAPPDATA
    $env:PYTHONDONTWRITEBYTECODE='1'
    foreach($name in @('USERPROFILE','HOME','LOCALAPPDATA','APPDATA','TEMP','TMP','NPM_CONFIG_CACHE','PIP_CACHE_DIR','XDG_CACHE_HOME')){
        $value=[Environment]::GetEnvironmentVariable($name,'Process')
        if(-not([IO.Path]::GetFullPath($value).StartsWith($volume,[StringComparison]::OrdinalIgnoreCase))){throw ('P_ONLY_ENV_ESCAPED_VOLUME: '+$name)}
    }
    return [pscustomobject]@{Mode='P-only';Volume=$volume;Scratch=$base}
}
