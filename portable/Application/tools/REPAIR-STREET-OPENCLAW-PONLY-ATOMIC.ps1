[CmdletBinding()]
param([string]$PortableRoot='', [switch]$Apply)
$ErrorActionPreference='Stop'
if(-not $PortableRoot){$PortableRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))}
$root=[IO.Path]::GetFullPath($PortableRoot)
if(-not $root.StartsWith('P:\',[StringComparison]::OrdinalIgnoreCase)){throw 'STREET_PONLY_ATOMIC_REQUIRES_P'}
$pkg=Join-Path $root 'Runtime\OpenClaw\node_modules\openclaw\node_modules\@openclaw\fs-safe'
$version=([IO.File]::ReadAllText((Join-Path $pkg 'package.json'))|ConvertFrom-Json).version
if([string]$version -ne '0.8.1'){throw ('STREET_PONLY_ATOMIC_UNREVIEWED_VERSION: '+$version)}
$file=Join-Path $pkg 'dist\replace-file.js'
if(-not(Test-Path -LiteralPath $file -PathType Leaf)){throw 'STREET_PONLY_ATOMIC_SOURCE_MISSING'}
$source=[IO.File]::ReadAllText($file,[Text.Encoding]::UTF8)
$helperName='function withStreetPortableAtomicIdentity(options)'
$asyncNew='export async function replaceFileAtomicWithDirectorySync(options, syncParent) {'+"`n"+'    options = withStreetPortableAtomicIdentity(options);'
$syncNew='export function replaceFileAtomicSync(options) {'+"`n"+'    options = withStreetPortableAtomicIdentity(options);'
if(-not $Apply){
    if(-not $source.Contains($helperName) -or -not $source.Contains($asyncNew) -or -not $source.Contains($syncNew)){throw 'STREET_PONLY_ATOMIC_PATCH_MISSING'}
    Write-Output 'STREET_PONLY_ATOMIC_PATCH: PASS';exit 0
}
$helper=@'
// Under Street's private P-only session, fs-safe verifies published SHA-256
// content while holding its supported sidecar lock. Other targets stay strict.
function withStreetPortableAtomicIdentity(options) {
    const scope = process.env.STREET_ADVISORY_FSSAFE_PORTABLE_ROOT;
    if (process.platform !== "win32" || process.env.STREET_ADVISORY_P_ONLY !== "1" ||
        !scope || options.renameIdentity !== undefined || options.fileSystem !== undefined ||
        typeof options.filePath !== "string") return options;
    const scopePath = path.resolve(scope).toLowerCase();
    if (!scopePath.startsWith("p:" + path.sep)) return options;
    const target = path.resolve(options.filePath).toLowerCase();
    if (target !== scopePath && !target.startsWith(scopePath + path.sep)) return options;
    return { ...options, renameIdentity: "verify-content-with-lock" };
}
'@
$changed=$false
if(-not $source.Contains($helperName)){
    $anchor='function validateReplaceFilePath(filePath) {'
    if(([regex]::Matches($source,[regex]::Escape($anchor))).Count -ne 1){throw 'STREET_PONLY_ATOMIC_HELPER_ANCHOR_CHANGED'}
    $source=$source.Replace($anchor,$helper+$anchor);$changed=$true
}
foreach($branch in @(
    @('export async function replaceFileAtomicWithDirectorySync(options, syncParent) {',$asyncNew),
    @('export function replaceFileAtomicSync(options) {',$syncNew)
)){
    if(-not $source.Contains($branch[1])){
        if(([regex]::Matches($source,[regex]::Escape($branch[0]))).Count -ne 1){throw 'STREET_PONLY_ATOMIC_BRANCH_ANCHOR_CHANGED'}
        $source=$source.Replace($branch[0],$branch[1]);$changed=$true
    }
}
if($changed){
    $backup=Join-Path $root ('PortableDiagnostics\repairs\original-replace-file-'+(Get-Date -Format 'yyyyMMdd-HHmmssfff')+'.js')
    Copy-Item -LiteralPath $file -Destination $backup -ErrorAction Stop
    [IO.File]::WriteAllText($file,$source,(New-Object Text.UTF8Encoding($false)))
    & (Join-Path $root 'Runtime\Node\node.exe') --check $file
    if($LASTEXITCODE -ne 0){
        Copy-Item -LiteralPath $backup -Destination $file -Force -ErrorAction Stop
        throw 'STREET_PONLY_ATOMIC_SYNTAX_FAIL_ROLLED_BACK'
    }
}
Write-Output ('STREET_PONLY_ATOMIC_PATCH: PASS changed='+$changed)
