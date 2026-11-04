[CmdletBinding()]
param([string]$PortableRoot='', [switch]$Apply)
$ErrorActionPreference='Stop'
if(-not $PortableRoot){$PortableRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))}
$root=[IO.Path]::GetFullPath($PortableRoot)
if(-not $root.StartsWith('P:\',[StringComparison]::OrdinalIgnoreCase)){throw 'STREET_PONLY_PATCH_REQUIRES_P_DRIVE'}
$package=Join-Path $root 'Runtime\OpenClaw\node_modules\openclaw\node_modules\@openclaw\fs-safe'
$meta=Join-Path $package 'package.json'
$target=Join-Path $package 'dist\root-impl.js'
if(-not(Test-Path -LiteralPath $target -PathType Leaf)){throw 'STREET_FSSAFE_TARGET_NOT_FOUND'}
$version=([IO.File]::ReadAllText($meta,[Text.Encoding]::UTF8)|ConvertFrom-Json).version
if([string]$version -ne '0.8.1'){throw ('STREET_FSSAFE_UNREVIEWED_VERSION: '+$version)}
$oldBranch='(params.renameIdentity === "verify-content-with-lock" || !getNativeBinding())) {'
$newBranch='(params.renameIdentity !== "verify-content-with-lock" && !getNativeBinding())) {'
$oldDefaults='        this.defaults = defaults;'
$marker='const scope = process.env.STREET_ADVISORY_FSSAFE_PORTABLE_ROOT;'
$newDefaults=@'
        // The USB-only appliance opts into fs-safe's SHA-256 locked publication policy.
        // Exact file identity remains enforced outside the explicitly scoped root.
        const scope = process.env.STREET_ADVISORY_FSSAFE_PORTABLE_ROOT;
        const scopePath = scope ? path.resolve(scope).toLowerCase() : "";
        const activePath = path.resolve(context.rootReal).toLowerCase();
        const scoped = process.platform === "win32" && process.env.STREET_ADVISORY_P_ONLY === "1" &&
            !!scopePath && (activePath === scopePath || activePath.startsWith(scopePath + path.sep));
        this.defaults = scoped && defaults.renameIdentity === undefined
            ? { ...defaults, renameIdentity: "verify-content-with-lock" } : defaults;
'@
$source=[IO.File]::ReadAllText($target,[Text.Encoding]::UTF8)
if(-not $Apply){
    if(-not $source.Contains($marker) -or -not $source.Contains($newBranch)){throw 'STREET_FSSAFE_PONLY_PATCH_MISSING'}
    Write-Output 'STREET_FSSAFE_PONLY_PATCH: PASS'
    exit 0
}
$changed=$false
if(-not $source.Contains($marker)){
    if(([regex]::Matches($source,[regex]::Escape($oldDefaults))).Count -ne 1){throw 'STREET_FSSAFE_DEFAULTS_PATTERN_CHANGED'}
    $source=$source.Replace($oldDefaults,$newDefaults);$changed=$true
}
if(-not $source.Contains($newBranch)){
    if(([regex]::Matches($source,[regex]::Escape($oldBranch))).Count -ne 1){throw 'STREET_FSSAFE_WRITE_BRANCH_CHANGED'}
    $source=$source.Replace($oldBranch,$newBranch);$changed=$true
}
if($changed){
    $backup=Join-Path $root ('PortableDiagnostics\repairs\original-fssafe-0.8.1-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.js')
    Copy-Item -LiteralPath $target -Destination $backup -ErrorAction Stop
    [IO.File]::WriteAllText($target,$source,(New-Object Text.UTF8Encoding($false)))
    $node=Join-Path $root 'Runtime\Node\node.exe'
    & $node --check $target
    if($LASTEXITCODE -ne 0){
        Copy-Item -LiteralPath $backup -Destination $target -Force -ErrorAction Stop
        throw 'STREET_FSSAFE_SYNTAX_FAIL: original code restored'
    }
}
Write-Output ('STREET_FSSAFE_PONLY_PATCH: PASS changed='+$changed)
