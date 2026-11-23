# Street Advisory: re-seal the drive after an update (F142).
#
# The drive carries two tamper/completeness seals:
#   * portable-integrity.json (+ .sha256)  - every program/runtime/model file on the drive.
#     Knowledge sync, the dashboard's full verification (U3) and the exams refuse to run
#     when it no longer matches the files.
#   * Application\PACKAGE-MANIFEST.json + SHA256SUMS.txt - the Street program itself.
#     The self-test refuses live checks when it no longer matches.
# Any legitimate change (a fix, a new backup model) leaves both seals out of date. This
# tool tidies known leftovers, then rebuilds both seals from the files as they are now.
#
#   SEAL-STREET-DRIVE.bat            tidy + re-seal (Street is stopped first)
#   SEAL-STREET-DRIVE.ps1 -Check     report only; exit 1 when a seal is out of date
#   SEAL-STREET-DRIVE.ps1 -Full      re-hash everything (slow: ~13 GB) instead of the fast mode
#
# Fast mode hashes every program file, and reuses the recorded hash only for unchanged
# runtime/model files (same size and not modified since the last seal). Your knowledge,
# settings and OpenClaw state are never part of the seals and are never touched.
[CmdletBinding()]
param([switch]$Check,[switch]$Full,[switch]$NoTidy,[switch]$NoPause)

$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$Root=[IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\','/')
if(-not(Test-Path -LiteralPath (Join-Path $Root 'portable-runtime.json') -PathType Leaf)){$Root=Split-Path -Parent $Root}
$exitCode=0
function Stop-Seal([int]$Code){
    if(-not $NoPause -and -not $Check){try{[void](Read-Host 'Press Enter to close')}catch{Write-Verbose 'no console for pause'}}
    exit $Code
}
if(-not(Test-Path -LiteralPath (Join-Path $Root 'portable-runtime.json') -PathType Leaf)){Write-Host 'Run this from the Street Advisory drive (Maintenance folder).' -ForegroundColor Red;Stop-Seal 2}
$App=Join-Path $Root 'Application'
$Lib=Join-Path $App 'lib'
. (Join-Path $Lib 'PathCompat.ps1')
. (Join-Path $Lib 'PortableRuntime.ps1')

$InventoryPath=Join-Path $Root 'portable-integrity.json'
$InventoryShaPath=Join-Path $Root 'portable-integrity.sha256'
$ManifestPath=Join-Path $App 'PACKAGE-MANIFEST.json'
$SumsPath=Join-Path $App 'SHA256SUMS.txt'
$Stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$ReportRoot=Join-Path $Root 'PortableDiagnostics\seal'
$Report=New-Object 'System.Collections.Generic.List[string]'
function Write-Seal([string]$Text,[string]$Color='Gray'){Write-Host $Text -ForegroundColor $Color;$Report.Add($Text)}
$TransientPattern='(?i)(^|/)\.sa-(?:(?:tmp|fix)-[^/]*\.tmp|rb-[^/]*\.bak|rollback-[^/]*\.tmp|failed-destination-[^/]*\.bak)$'
$PortableIdentityPath=Join-Path $Root 'portable-runtime.json'
try{
    $initialIdentity=[IO.File]::ReadAllText($PortableIdentityPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    $ExpectedPortableInstanceId=[string]$initialIdentity.portableInstanceId
    if([string]::IsNullOrWhiteSpace($ExpectedPortableInstanceId)){throw 'portableInstanceId is missing or blank.'}
}catch{
    throw ('PORTABLE_MEDIA_IDENTITY_INIT_FAILED: could not capture initial portable identity. '+$_.Exception.Message)
}

function Assert-SealMediaContinuity {
    if(-not(Test-Path -LiteralPath $Root -PathType Container)){throw ('PORTABLE_MEDIA_DISCONNECTED: seal root disappeared: '+$Root)}
    if(-not(Test-Path -LiteralPath $PortableIdentityPath -PathType Leaf)){throw ('PORTABLE_MEDIA_DISCONNECTED: portable-runtime.json disappeared from '+$Root)}
    try{$identity=[IO.File]::ReadAllText($PortableIdentityPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop}
    catch{throw ('PORTABLE_MEDIA_UNREADABLE: could not read portable identity during seal. '+$_.Exception.Message)}
    $currentId=[string]$identity.portableInstanceId
    if([string]::IsNullOrWhiteSpace($currentId) -or $currentId -cne $ExpectedPortableInstanceId){
        throw ('PORTABLE_MEDIA_CHANGED: expected portableInstanceId '+$ExpectedPortableInstanceId+' but found '+$currentId)
    }
}
[void](Assert-SealMediaContinuity)

if(-not('StreetSealFileInfoComparer' -as [type])){
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Collections.Generic;
public sealed class StreetSealFileInfoComparer : IComparer<FileInfo> {
    public int Compare(FileInfo a, FileInfo b) {
        return StringComparer.OrdinalIgnoreCase.Compare(a == null ? "" : a.FullName, b == null ? "" : b.FullName);
    }
}
'@
}

if(-not('StreetSealTraversal' -as [type])){
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Collections.Generic;
public static class StreetSealTraversal {
    private static readonly HashSet<string> SkipTop = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
        "StreetAdvisoryData","OpenClawState","PortableDiagnostics","SyncConflicts",
        "sync-reports","HostArchive",".portable-runtime","Shortcuts","OpenClawManual"
    };
    private static readonly HashSet<string> SkipExact = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
        "sync-baseline.json","portable-integrity.sha256","portable-integrity.json","EXPORT-COMPLETE.txt",
        "portable-integrity.json.new","portable-integrity.sha256.new",
        "Application/PACKAGE-MANIFEST.json.new","Application/SHA256SUMS.txt.new"
    };
    private static bool Excluded(string relative) {
        string rel = relative.Replace('\\','/');
        if (SkipExact.Contains(rel)) return true;
        string leaf = Path.GetFileName(rel);
        if ((leaf.StartsWith(".sa-tmp-", StringComparison.OrdinalIgnoreCase) && leaf.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase)) ||
            (leaf.StartsWith(".sa-fix-", StringComparison.OrdinalIgnoreCase) && leaf.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase)) ||
            (leaf.StartsWith(".sa-rb-", StringComparison.OrdinalIgnoreCase) && leaf.EndsWith(".bak", StringComparison.OrdinalIgnoreCase)) ||
            (leaf.StartsWith(".sa-rollback-", StringComparison.OrdinalIgnoreCase) && leaf.EndsWith(".tmp", StringComparison.OrdinalIgnoreCase)) ||
            (leaf.StartsWith(".sa-failed-destination-", StringComparison.OrdinalIgnoreCase) && leaf.EndsWith(".bak", StringComparison.OrdinalIgnoreCase))) return true;
        int slash = rel.IndexOf('/');
        string top = slash < 0 ? rel : rel.Substring(0, slash);
        return SkipTop.Contains(top);
    }
    public static FileInfo[] Enumerate(string root) {
        string rootFull = Path.GetFullPath(root).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
        var pending = new Stack<DirectoryInfo>();
        var files = new List<FileInfo>(100000);
        pending.Push(new DirectoryInfo(rootFull));
        while (pending.Count > 0) {
            var directory = pending.Pop();
            foreach (var item in directory.EnumerateFileSystemInfos()) {
                string relative = item.FullName.Substring(rootFull.Length).TrimStart('\\','/').Replace('\\','/');
                if (Excluded(relative)) continue;
                if ((item.Attributes & FileAttributes.ReparsePoint) != 0)
                    throw new IOException("Immutable payload contains a reparse point: " + relative);
                var childDirectory = item as DirectoryInfo;
                if (childDirectory != null) pending.Push(childDirectory);
                else files.Add((FileInfo)item);
            }
        }
        files.Sort((x,y) => StringComparer.OrdinalIgnoreCase.Compare(x.FullName,y.FullName));
        return files.ToArray();
    }
}
'@
}

if(-not('StreetSealInventoryReader' -as [type])){
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections.Generic;
public sealed class StreetSealPriorEntry {
    public long length { get; set; }
    public string sha256 { get; set; }
}
public static class StreetSealInventoryReader {
    public static Dictionary<string,StreetSealPriorEntry> Read(string path) {
        string json = File.ReadAllText(path, Encoding.UTF8);
        Match schemaMatch = Regex.Match(json, @"""schemaVersion""\s*:\s*([0-9]+)", RegexOptions.CultureInvariant);
        if (!schemaMatch.Success) throw new InvalidDataException("Portable-integrity.json is missing schemaVersion.");
        int schema = Int32.Parse(schemaMatch.Groups[1].Value);
        if (schema != 1 && schema != 2) throw new InvalidDataException("Unsupported portable integrity schema: " + schema);
        Match algorithmMatch = Regex.Match(json, @"""algorithm""\s*:\s*""([^""]+)""", RegexOptions.CultureInvariant);
        if (!algorithmMatch.Success || !String.Equals(algorithmMatch.Groups[1].Value, "SHA256", StringComparison.Ordinal))
            throw new InvalidDataException("Portable integrity algorithm must be SHA256.");
        Match countMatch = Regex.Match(json, @"""fileCount""\s*:\s*([0-9]+)", RegexOptions.CultureInvariant);
        if (!countMatch.Success) throw new InvalidDataException("Portable-integrity.json is missing fileCount.");
        int expected = Int32.Parse(countMatch.Groups[1].Value);
        var map = new Dictionary<string,StreetSealPriorEntry>(expected, StringComparer.OrdinalIgnoreCase);
        var rx = new Regex(@"{\s*""relativePath""\s*:\s*""([^""]*)""\s*,\s*""length""\s*:\s*([0-9]+)\s*,\s*""sha256""\s*:\s*""([0-9a-fA-F]{64})""\s*}", RegexOptions.CultureInvariant);
        int parsed = 0;
        for (Match m = rx.Match(json); m.Success; m = m.NextMatch()) {
            string relative = m.Groups[1].Value.Replace('\\','/');
            if (String.IsNullOrWhiteSpace(relative) || relative.StartsWith("/") || Path.IsPathRooted(relative))
                throw new InvalidDataException("Invalid portable relative path: " + relative);
            foreach (string segment in relative.Split('/')) {
                if (segment == ".." || segment == ".") throw new InvalidDataException("Portable relative path escapes or aliases the root: " + relative);
            }
            if (map.ContainsKey(relative)) throw new InvalidDataException("Duplicate/case-colliding portable inventory record: " + relative);
            map.Add(relative, new StreetSealPriorEntry {
                length = Int64.Parse(m.Groups[2].Value),
                sha256 = m.Groups[3].Value.ToLowerInvariant()
            });
            parsed++;
        }
        if (parsed != expected || map.Count != expected)
            throw new InvalidDataException("Compact portable-integrity.json record count mismatch: declared " + expected + " parsed " + parsed + " unique " + map.Count);
        return map;
    }
}
'@
}

function Read-SealCompactInventoryFast {
    param([Parameter(Mandatory=$true)][string]$Path)
    [void](Assert-SealMediaContinuity)
    $clock=[Diagnostics.Stopwatch]::StartNew()
    Write-Host '  prior inventory: loading compact seal index with compiled parser...' -ForegroundColor DarkGray
    try{$map=[StreetSealInventoryReader]::Read($Path)}
    catch{
        try{[void](Assert-SealMediaContinuity)}catch{throw}
        throw
    }
    [void](Assert-SealMediaContinuity)
    $clock.Stop()
    Write-Host ('  prior inventory loaded: '+$map.Count+' records in '+[Math]::Round($clock.Elapsed.TotalSeconds,1)+'s') -ForegroundColor DarkGray
    return ,$map
}

function Test-SealPostWriteFast {
    param(
        [Parameter(Mandatory=$true)][string]$Root,
        [Parameter(Mandatory=$true)][string]$InventoryPath,
        [Parameter(Mandatory=$true)][string]$InventoryShaPath
    )
    $errors=New-Object 'System.Collections.Generic.List[string]'
    $records=$null
    try{[void](Assert-SealMediaContinuity)}catch{$errors.Add($_.Exception.Message)}
    if(-not(Test-Path -LiteralPath (Join-Path $Root 'EXPORT-COMPLETE.txt') -PathType Leaf)){$errors.Add('EXPORT-COMPLETE.txt is missing.')}
    if(-not(Test-Path -LiteralPath $InventoryPath -PathType Leaf)){$errors.Add('portable-integrity.json is missing.')}
    if(-not(Test-Path -LiteralPath $InventoryShaPath -PathType Leaf)){$errors.Add('portable-integrity.sha256 is missing.')}
    if($errors.Count -eq 0){
        try{
            $expected=([IO.File]::ReadAllText($InventoryShaPath,[Text.Encoding]::UTF8)).Trim().ToLowerInvariant()
            if($expected -notmatch '^[0-9a-f]{64}$'){$errors.Add('portable-integrity.sha256 is invalid.')}
            elseif($expected -cne (Get-SealSha $InventoryPath)){$errors.Add('portable-integrity.sha256 does not match portable-integrity.json.')}
        }catch{$errors.Add('Could not verify portable-integrity.sha256: '+$_.Exception.Message)}
        try{$records=[StreetSealInventoryReader]::Read($InventoryPath)}
        catch{$errors.Add('Portable integrity structure invalid: '+$_.Exception.Message)}
    }
    $critical=@(
        'portable-runtime.json',
        'Application/lib/KnowledgeTransfer.ps1',
        'Application/lib/PortableSync.ps1',
        'Application/tools/SYNC-STREET-PORTABLE.ps1'
    )
    $checked=0
    if($null -ne $records){
        foreach($relative in $critical){
            if(-not $records.ContainsKey($relative)){$errors.Add('Critical sync payload is absent from the immutable inventory: '+$relative);continue}
            try{$path=Resolve-StreetPortableRelativePath -Root $Root -RelativePath $relative}
            catch{$errors.Add($_.Exception.Message);continue}
            if(-not(Test-Path -LiteralPath $path -PathType Leaf)){$errors.Add('Critical sync payload is missing: '+$relative);continue}
            try{
                $item=Get-Item -LiteralPath $path -Force -ErrorAction Stop
                $record=$records[$relative]
                if([int64]$item.Length -ne [int64]$record.length){$errors.Add('Critical sync payload length mismatch: '+$relative)}
                $actual=Get-SealSha $path
                if($actual -ne ([string]$record.sha256).ToLowerInvariant()){$errors.Add('Critical sync payload SHA256 mismatch: '+$relative)}
                $checked++
            }catch{$errors.Add('Critical sync payload verification failed: '+$relative+' | '+$_.Exception.Message)}
        }
    }
    return [pscustomobject][ordered]@{
        Success=($errors.Count -eq 0)
        FileCount=if($null -ne $records){$records.Count}else{0}
        CheckedCriticalFiles=$checked
        Errors=@($errors|ForEach-Object{[string]$_})
    }
}

function Get-SealImmutableFilesFast {
    param([Parameter(Mandatory=$true)][string]$Root)
    [void](Assert-SealMediaContinuity)
    $rootFull=[IO.Path]::GetFullPath($Root).TrimEnd([char[]]@('\','/'))
    $clock=[Diagnostics.Stopwatch]::StartNew()
    Write-Host '  immutable inventory: enumerating with compiled exFAT-safe traversal...' -ForegroundColor DarkGray
    try{$fileArray=[StreetSealTraversal]::Enumerate($rootFull)}
    catch{
        try{[void](Assert-SealMediaContinuity)}catch{throw}
        throw
    }
    [void](Assert-SealMediaContinuity)
    $clock.Stop()
    Write-Host ('  immutable inventory complete: '+$fileArray.Length+' files in '+[Math]::Round($clock.Elapsed.TotalSeconds,1)+'s including deterministic sort') -ForegroundColor DarkGray
    return ,$fileArray
}

# A force-killed/interrupted seal can leave one of its exact staging files behind.
# Those files are transaction debris, never program/runtime payload. Clean them before
# every rebuild (including -NoTidy), and exclude them defensively during enumeration.
$SealStagePaths=@(
    $ManifestPath+'.new',
    $SumsPath+'.new',
    $InventoryPath+'.new',
    $InventoryShaPath+'.new'
)
$SealDestinations=@($ManifestPath,$SumsPath,$InventoryPath,$InventoryShaPath)
$SealBackupRoot=Join-Path $Root 'StreetAdvisoryData\runtime\seal-commit-backups'
function Test-SealFileLeaf {
    param([Parameter(Mandatory=$true)][string]$Path)
    try{return [IO.File]::Exists([IO.Path]::GetFullPath($Path))}catch{return $false}
}

if(-not $Check){
    # Recover an interrupted destination replacement before discarding stale staging.
    foreach($destination in $SealDestinations){
        $backup=Join-Path $SealBackupRoot (([IO.Path]::GetFileName($destination))+'.seal-backup')
        if(Test-SealFileLeaf -Path $backup){
            if(-not(Test-SealFileLeaf -Path $destination)){
                $parent=Split-Path -Parent $destination
                [IO.Directory]::CreateDirectory($parent)|Out-Null
                [IO.File]::Copy($backup,$destination,$false)
                $Report.Add('  restored interrupted seal destination: '+$destination)
            }
            if(Test-SealFileLeaf -Path $destination){try{[IO.File]::Delete($backup)}catch{}}
        }
    }
    foreach($stagePath in $SealStagePaths){
        if(Test-SealFileLeaf -Path $stagePath){
            [IO.File]::Delete($stagePath)
            $Report.Add('  recovered interrupted seal staging: '+$stagePath)
        }
    }
}

function Commit-SealStagedFile {
    param(
        [Parameter(Mandatory=$true)][string]$StagedPath,
        [Parameter(Mandatory=$true)][string]$DestinationPath
    )
    [void](Assert-SealMediaContinuity)
    if(-not(Test-SealFileLeaf -Path $StagedPath)){throw ('Seal staging file is missing: '+$StagedPath)}
    $destinationParent=Split-Path -Parent $DestinationPath
    [IO.Directory]::CreateDirectory($destinationParent)|Out-Null
    if(-not(Test-SealFileLeaf -Path $DestinationPath)){
        [IO.File]::Move($StagedPath,$DestinationPath)
        return
    }

    [IO.Directory]::CreateDirectory($SealBackupRoot)|Out-Null
    $backup=Join-Path $SealBackupRoot (([IO.Path]::GetFileName($DestinationPath))+'.seal-backup')
    if(Test-SealFileLeaf -Path $backup){try{[IO.File]::Delete($backup)}catch{}}

    $replaceError=$null
    for($attempt=1;$attempt -le 8;$attempt++){
        [void](Assert-SealMediaContinuity)
        try{
            # PowerShell's filesystem provider can return AccessDenied for ordinary
            # writable exFAT files. Use the .NET replacement primitive directly.
            [IO.File]::Replace($StagedPath,$DestinationPath,$backup,$true)
            $replaceError=$null
            break
        }catch [UnauthorizedAccessException]{
            $replaceError=$_.Exception
        }catch [IO.IOException]{
            $replaceError=$_.Exception
        }
        if($attempt -lt 8){Start-Sleep -Milliseconds 750}
    }

    if($null -ne $replaceError){
        if(-not(Test-SealFileLeaf -Path $DestinationPath) -and (Test-SealFileLeaf -Path $backup)){
            [IO.File]::Copy($backup,$DestinationPath,$false)
        }
        throw $replaceError
    }

    if(-not(Test-SealFileLeaf -Path $DestinationPath)){throw ('Seal replacement did not create destination: '+$DestinationPath)}
    if(Test-SealFileLeaf -Path $backup){try{[IO.File]::Delete($backup)}catch{}}
}

# ---- refuse while something is changing the drive ---------------------------------
if(-not $Check){
    $busy=@(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue|Where-Object{
        $cmd=[string]$_.CommandLine
        ($cmd -match '(?i)GET-STREET-MODEL-TIERS') -or ([string]$_.Name -ieq 'ollama.exe' -and $cmd -match '(?i)\bpull\b') -or
        (($cmd.IndexOf($Root,[StringComparison]::OrdinalIgnoreCase) -ge 0) -and ($cmd -match '(?i)(?:Street-Advisory-Dashboard|START-STREET-PORTABLE)\.ps1(?:[\"''\s]|$)'))
    })
    if($busy.Count -gt 0 -and -not $env:STREET_ADVISORY_SEAL_FROM_TIERS){
        Write-Host 'Street or a model download is still running from this drive. Close it (or use SEAL-STREET-DRIVE.bat, which stops Street first) and run this again.' -ForegroundColor Yellow
        Stop-Seal 1
    }
}

Write-Seal '==============================================================================='
Write-Seal ('  Street Advisory drive seal '+$(if($Check){'check'}else{'rebuild'})+' | '+$Root) 'Cyan'
Write-Seal '==============================================================================='

# ---- 1. tidy known leftovers (never data) ------------------------------------------
if(-not $Check -and -not $NoTidy){
    $tidy=New-Object 'System.Collections.Generic.List[string]'
    foreach($name in @('RUN-STREET-v25.3-QUICK-CERTIFICATION.bat','RUN-STREET-v25.3-QUICK-CERTIFICATION.ps1','RUN-STREET-v25.4-QUICK-CERTIFICATION.bat','RUN-STREET-v25.4-QUICK-CERTIFICATION.ps1','RUN-STREET-v25.5-QUICK-CERTIFICATION.bat','RUN-STREET-v25.5-QUICK-CERTIFICATION.ps1')){
        $p=Join-Path $App $name;if(Test-Path -LiteralPath $p -PathType Leaf){$tidy.Add($p)}   # replaced by RUN-STREET-QUICK-CERTIFICATION
    }
    foreach($name in @('REPAIR-STREET-WRAPPED-JSON.bat','REPAIR-STREET-WRAPPED-JSON.py','REPAIR-STREET-NESTED-LISTS.bat','REPAIR-STREET-NESTED-LISTS.py','GET-STREET-MODEL-TIERS.bat','GET-STREET-MODEL-TIERS.ps1','SET-STREET-MODEL-TIER.bat','SET-STREET-MODEL-TIER.ps1','COPY-OLLAMA-CHATS-TO-DRIVE.bat','COPY-OLLAMA-CHATS-TO-DRIVE.py','BACKUP-HOST-OPENCLAW-TO-DRIVE.bat','CLEANUP-STREET-DRIVE.bat','CLEANUP-STREET-DRIVE.ps1')){
        $p=Join-Path $Root $name   # old top-level copies; the current ones live in Maintenance
        if((Test-Path -LiteralPath $p -PathType Leaf) -and ($name -like 'CLEANUP-*' -or (Test-Path -LiteralPath (Join-Path $Root ('Maintenance\'+$name)) -PathType Leaf))){$tidy.Add($p)}
    }
    foreach($name in @('findstr.ps1','validate.ps1','INSTALL-BRAVE-TAVILY-SEARCH.bat','INSTALL-BRAVE-TAVILY-SEARCH.ps1')){$p=Join-Path $Root $name;if(Test-Path -LiteralPath $p -PathType Leaf){$tidy.Add($p)}}
    foreach($f in @(Get-ChildItem -LiteralPath $App -File -Recurse -Force -ErrorAction SilentlyContinue|Where-Object{$_.Name -match '^(?i)\.sa-(?:(?:tmp|fix)-.*\.tmp|rb-.*\.bak|rollback-.*\.tmp|failed-destination-.*\.bak)$' -or $_.Extension -ieq '.pyc'})){$tidy.Add($f.FullName)}
    $pyCaches=@(Get-ChildItem -LiteralPath $App -Directory -Recurse -Force -Filter '__pycache__' -ErrorAction SilentlyContinue)
    $diag=Join-Path $Root 'PortableDiagnostics'
    $startup=Join-Path $diag 'startup'
    if(Test-Path -LiteralPath $startup -PathType Container){
        foreach($f in @(Get-ChildItem -LiteralPath $startup -File -Force|Where-Object{$_.Name -match '^GATEWAY-FAILURE-\d{8}-.*\.json$' -or $_.Name -like '.sa-tmp-*.tmp'})){$tidy.Add($f.FullName)}
        $runs=@(Get-ChildItem -LiteralPath $startup -File -Filter 'startup-*' -Force|ForEach-Object{$_.BaseName}|Sort-Object -Unique -Descending)
        $keep=@($runs|Select-Object -First 10)
        foreach($f in @(Get-ChildItem -LiteralPath $startup -File -Filter 'startup-*' -Force)){if($keep -notcontains $f.BaseName){$tidy.Add($f.FullName)}}
    }
    if(Test-Path -LiteralPath $diag -PathType Container){
        foreach($f in @(Get-ChildItem -LiteralPath $diag -File -Force|Where-Object{$_.Name -match '^(json-unwrap|nested-list)-(scan|apply)-.*\.txt$'})){$tidy.Add($f.FullName)}
        foreach($f in @(Get-ChildItem -LiteralPath $diag -File -Filter 'model-tiers-*.txt' -Force|Sort-Object Name -Descending|Select-Object -Skip 3)){$tidy.Add($f.FullName)}
    }
    $removed=0
    foreach($p in $tidy){try{Remove-Item -LiteralPath $p -Force -ErrorAction Stop;$removed++;$Report.Add('  tidied: '+$p)}catch{Write-Seal ('  could not remove '+$p+': '+$_.Exception.Message) 'Yellow'}}
    foreach($d in $pyCaches){try{Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction Stop;$removed++;$Report.Add('  tidied: '+$d.FullName)}catch{Write-Seal ('  could not remove '+$d.FullName+': '+$_.Exception.Message) 'Yellow'}}
    Write-Seal ('Tidy: '+$removed+' leftover item(s) removed.') 'Green'
}

# Generated Python cache artifacts are never part of the immutable Street package.
# Refuse to seal them even under -NoTidy so a focused regression cannot accidentally
# legitimize interpreter residue in PACKAGE-MANIFEST.json or portable-integrity.json.
$bytecodeFiles=@(Get-ChildItem -LiteralPath $App -File -Recurse -Force -ErrorAction SilentlyContinue|Where-Object{$_.Extension -ieq '.pyc'})
$bytecodeDirs=@(Get-ChildItem -LiteralPath $App -Directory -Recurse -Force -Filter '__pycache__' -ErrorAction SilentlyContinue)
if($bytecodeFiles.Count -gt 0 -or $bytecodeDirs.Count -gt 0){
    throw ('PROGRAM_BYTECODE_RESIDUE: remove generated Python cache artifacts before sealing. pyc='+$bytecodeFiles.Count+' pycacheDirs='+$bytecodeDirs.Count)
}

# ---- 2. Street program seal (PACKAGE-MANIFEST.json + SHA256SUMS.txt) -----------------
function Get-SealSha([string]$Path){return ([string](Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()}
$releaseSource=[IO.File]::ReadAllText((Join-Path $Lib 'ReleaseProfile.ps1'))
$version=if($releaseSource -match "\`$script:StreetAdvisoryReleaseVersion\s*=\s*'([^']+)'"){$Matches[1]}else{throw 'Release version not found in ReleaseProfile.ps1'}
$revision=if($releaseSource -match "CompatibilityRevision\s*=\s*'([^']+)'"){$Matches[1]}else{throw 'Compatibility revision not found in ReleaseProfile.ps1'}
$packageName='Street-Advisory-Windows-v'+$version+'-'+$revision
# Same payload definition as the self-test: every non-hidden file under Application except the two seal files.
$payload=@(Get-ChildItem -LiteralPath $App -File -Recurse -ErrorAction Stop|Where-Object{$_.FullName -ne $ManifestPath -and $_.FullName -ne $SumsPath -and $_.FullName -ne ($ManifestPath+'.new') -and $_.FullName -ne ($SumsPath+'.new') -and $_.Name -ne 'All-Source-Code.txt' -and $_.Extension -ine '.pyc' -and $_.FullName -notmatch '(?i)[\\/]+__pycache__[\\/]'}|Sort-Object FullName)
$packageRows=New-Object 'System.Collections.Generic.List[object]'
$programHashedBytes=[int64]0
$programLastBeat=[DateTime]::UtcNow
foreach($f in $payload){
    $rel=$f.FullName.Substring($App.Length).TrimStart('\','/').Replace('/','\')
    if(($rel.Replace('\','/') -match $TransientPattern)){continue}
    $packageRows.Add([pscustomobject][ordered]@{path=$rel;size=[int64]$f.Length;sha256=(Get-SealSha $f.FullName)})
    $programHashedBytes+=[int64]$f.Length
    if(([DateTime]::UtcNow-$programLastBeat).TotalSeconds -ge 15){
        [void](Assert-SealMediaContinuity)
        Write-Host ('  program seal ...'+$packageRows.Count+' of '+$payload.Count+' files, '+[Math]::Round($programHashedBytes/1MB,1)+' MB hashed') -ForegroundColor DarkGray
        $programLastBeat=[DateTime]::UtcNow
    }
}
$packageStale=New-Object 'System.Collections.Generic.List[string]'
$oldManifest=$null
try{$oldManifest=[IO.File]::ReadAllText($ManifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json}catch{$packageStale.Add('PACKAGE-MANIFEST.json unreadable')}
$oldSums=@{}
if(Test-Path -LiteralPath $SumsPath -PathType Leaf){foreach($line in [IO.File]::ReadAllLines($SumsPath)){if($line -match '^([0-9a-fA-F]{64})\s+\*?(.+)$'){$oldSums[$Matches[2].Trim().Replace('/','\').ToLowerInvariant()]=$Matches[1].ToLowerInvariant()}}}
if($null -ne $oldManifest){
    if([string]$oldManifest.version -ne $version -or -not([string]$oldManifest.packageName).StartsWith('Street-Advisory-Windows-v'+$version)){$packageStale.Add('identity says v'+[string]$oldManifest.version+' (program is v'+$version+')')}
    $oldRows=@{};foreach($r in @($oldManifest.files)){$oldRows[([string]$r.path).Replace('/','\').ToLowerInvariant()]=$r}
    $seen=@{}
    foreach($r in $packageRows){
        $k=$r.path.ToLowerInvariant();$seen[$k]=$true
        if(-not $oldRows.ContainsKey($k)){$packageStale.Add('new: '+$r.path)}
        elseif(([string]$oldRows[$k].sha256).ToLowerInvariant() -ne $r.sha256 -or $oldSums[$k] -ne $r.sha256){$packageStale.Add('changed: '+$r.path)}
    }
    foreach($k in $oldRows.Keys){if(-not $seen.ContainsKey($k)){$packageStale.Add('gone: '+[string]$oldRows[$k].path)}}
}
if($packageStale.Count -eq 0){Write-Seal ('Program seal: current ('+$packageRows.Count+' files, v'+$version+').') 'Green'}
else{
    Write-Seal ('Program seal: '+$packageStale.Count+' difference(s).') $(if($Check){'Yellow'}else{'Gray'})
    foreach($s in @($packageStale|Select-Object -First 400)){$Report.Add('  program '+$s)}
    if(-not $Check){
        $utf8=New-Object System.Text.UTF8Encoding($false)
        $manifest=[pscustomobject][ordered]@{
            packageName=$packageName;version=$version;certificationPackageRevision=$revision;standalone=$true;requiresPriorStreetAdvisoryPackage=$false
            auditStatus='PORTABLE_DRIVE_SEALED_'+$Stamp;payloadFileCount=$packageRows.Count;package=$packageName;revision=$revision
            files=@($packageRows|ForEach-Object{$_})
        }
        $sumsText=(($packageRows|ForEach-Object{$_.sha256+'  '+$_.path}) -join "`r`n")+"`r`n"
        [IO.File]::WriteAllText($ManifestPath+'.new',($manifest|ConvertTo-Json -Depth 6),$utf8)
        [IO.File]::WriteAllText($SumsPath+'.new',$sumsText,$utf8)
        Commit-SealStagedFile -StagedPath ($ManifestPath+'.new') -DestinationPath $ManifestPath
        Commit-SealStagedFile -StagedPath ($SumsPath+'.new') -DestinationPath $SumsPath
        Write-Seal ('Program seal rebuilt: '+$packageRows.Count+' files, '+$packageName) 'Green'
    }
}

# ---- 3. drive seal (portable-integrity.json + .sha256) -----------------------------
$old=@{};$oldTime=[DateTime]::MinValue
if(Test-Path -LiteralPath $InventoryPath -PathType Leaf){
    $oldTime=(Get-Item -LiteralPath $InventoryPath).LastWriteTimeUtc
    try{$old=Read-SealCompactInventoryFast -Path $InventoryPath}
    catch{Write-Seal ('Drive seal unreadable: '+$_.Exception.Message) 'Yellow';$old=@{}}
}
$shaMatches=$false
if((Test-Path -LiteralPath $InventoryPath -PathType Leaf) -and (Test-Path -LiteralPath $InventoryShaPath -PathType Leaf)){$shaMatches=(([IO.File]::ReadAllText($InventoryShaPath)).Trim().ToLowerInvariant() -eq (Get-SealSha $InventoryPath))}
Write-Seal 'Drive seal: checking program, runtime and model files (a few minutes on USB)...' 'Cyan'
[void](Assert-SealMediaContinuity)
$files=Get-SealImmutableFilesFast -Root $Root
$rows=if($Check){$null}else{New-Object 'System.Collections.Generic.List[object]'}
$rowCount=0
$driveStale=New-Object 'System.Collections.Generic.List[string]'
$hashedBytes=[int64]0
$seen=[System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$lastBeat=[DateTime]::UtcNow
$sealRootFull=[IO.Path]::GetFullPath($Root).TrimEnd([char[]]@('\','/'))
foreach($f in $files){
    $rel=$f.FullName.Substring($sealRootFull.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
    if($rel -in @('portable-integrity.json','portable-integrity.sha256','portable-integrity.json.new','portable-integrity.sha256.new','sync-baseline.json','EXPORT-COMPLETE.txt')){continue}
    if($rel -match $TransientPattern){continue}
    if($Check -and $rel.EndsWith('.tmp',[StringComparison]::OrdinalIgnoreCase) -and $rel -match $TransientPattern){continue}
    [void]$seen.Add($rel)
    $prior=$old[$rel]
    $bulk=($rel.StartsWith('Runtime/',[StringComparison]::OrdinalIgnoreCase) -or $rel.StartsWith('OllamaModels/blobs/',[StringComparison]::OrdinalIgnoreCase) -or $rel.StartsWith('OpenClawBackup/',[StringComparison]::OrdinalIgnoreCase))
    $sha=$null
    if($null -ne $prior -and -not $Full -and $bulk -and [int64]$prior.length -eq [int64]$f.Length -and ($Check -or $f.LastWriteTimeUtc -le $oldTime)){$sha=([string]$prior.sha256).ToLowerInvariant()}
    else{$sha=Get-SealSha $f.FullName;$hashedBytes+=[int64]$f.Length}
    if($null -eq $prior){$driveStale.Add('new: '+$rel)}
    elseif([int64]$prior.length -ne [int64]$f.Length -or ([string]$prior.sha256).ToLowerInvariant() -ne $sha){$driveStale.Add('changed: '+$rel)}
    $rowCount++
    if(-not $Check){$rows.Add([pscustomobject]@{relativePath=$rel;length=[int64]$f.Length;sha256=$sha})}
    if(([DateTime]::UtcNow-$lastBeat).TotalSeconds -ge 20){[void](Assert-SealMediaContinuity);Write-Host ('  ...'+$rowCount+' of '+$files.Count+' files, '+[Math]::Round($hashedBytes/1GB,2)+' GB hashed') -ForegroundColor DarkGray;$lastBeat=[DateTime]::UtcNow}
}
foreach($k in $old.Keys){if(-not $seen.Contains([string]$k)){$driveStale.Add('gone: '+[string]$k)}}
if(-not $shaMatches){$driveStale.Add('portable-integrity.sha256 does not match portable-integrity.json')}
if($driveStale.Count -eq 0){Write-Seal ('Drive seal: current ('+$rowCount+' files).') 'Green'}
else{
    Write-Seal ('Drive seal: '+$driveStale.Count+' difference(s).') $(if($Check){'Yellow'}else{'Gray'})
    foreach($s in @($driveStale|Select-Object -First 400)){$Report.Add('  drive '+$s)}
    if(-not $Check){
        # Compact JSON written by hand: same schema the verifiers read, ~half the size, and
        # far faster than ConvertTo-Json on ~73,000 records under Windows PowerShell 5.1.
        $sb=New-Object System.Text.StringBuilder (($rows.Count*140)+256)
        [void]$sb.Append('{"schemaVersion":2,"algorithm":"SHA256","scope":"immutable-runtime-payload","createdAt":"').Append((Get-Date).ToString('o')).Append('","fileCount":').Append($rows.Count).Append(',"files":[')
        $first=$true
        foreach($r in $rows){
            if(-not $first){[void]$sb.Append(',')};$first=$false
            $escaped=$r.relativePath.Replace('\','\\').Replace('"','\"')
            [void]$sb.Append('{"relativePath":"').Append($escaped).Append('","length":').Append($r.length).Append(',"sha256":"').Append($r.sha256).Append('"}')
        }
        [void]$sb.Append(']}')
        $utf8=New-Object System.Text.UTF8Encoding($false)
        [IO.File]::WriteAllText($InventoryPath+'.new',$sb.ToString(),$utf8)
        $newSha=Get-SealSha ($InventoryPath+'.new')
        [IO.File]::WriteAllText($InventoryShaPath+'.new',$newSha,$utf8)
        Commit-SealStagedFile -StagedPath ($InventoryPath+'.new') -DestinationPath $InventoryPath
        Commit-SealStagedFile -StagedPath ($InventoryShaPath+'.new') -DestinationPath $InventoryShaPath
        $postVerify=Test-SealPostWriteFast -Root $Root -InventoryPath $InventoryPath -InventoryShaPath $InventoryShaPath
        if(-not $postVerify.Success){
            Write-Seal ('Drive seal was written but did not verify: '+(@($postVerify.Errors) -join ' | ')) 'Red'
            $exitCode=1
        }else{
            Write-Seal ('Drive seal rebuilt: '+$rows.Count+' files ('+[Math]::Round($hashedBytes/1GB,2)+' GB hashed) | structure '+$postVerify.FileCount+' records | critical '+$postVerify.CheckedCriticalFiles+'/4 verified.') 'Green'
        }
    }
}

$runtimeOnly=$false
if($Check -and ($packageStale.Count -gt 0 -or $driveStale.Count -gt 0)){
    # Runtime/ files can be touched by the running OpenClaw/Node; report that separately
    # so a check made while Street is running is not mistaken for a program problem.
    $programDrift=@($driveStale|Where-Object{$_ -notmatch '^(new|changed|gone): Runtime/'})
    if($packageStale.Count -eq 0 -and $programDrift.Count -eq 0){$runtimeOnly=$true;$exitCode=3}else{$exitCode=1}
}
try{
    New-Item -ItemType Directory -Path $ReportRoot -Force|Out-Null
    $reportPath=Join-Path $ReportRoot ('SEAL-'+$(if($Check){'CHECK-'}else{''})+$Stamp+'.txt')
    [IO.File]::WriteAllLines($reportPath,$Report.ToArray())
    foreach($oldReport in @(Get-ChildItem -LiteralPath $ReportRoot -File -Filter 'SEAL-*.txt'|Sort-Object Name -Descending|Select-Object -Skip 20)){Remove-Item -LiteralPath $oldReport.FullName -Force -ErrorAction SilentlyContinue}
    Write-Host ('Report: '+$reportPath) -ForegroundColor DarkGray
}catch{Write-Host ('(report not saved: '+$_.Exception.Message+')') -ForegroundColor DarkGray}
if($Check -and $runtimeOnly){Write-Host ('SEAL CHECK: RUNTIME-ONLY DRIFT ('+$driveStale.Count+' runtime file(s)) - see the report') -ForegroundColor Yellow}
elseif($Check -and $exitCode -ne 0){Write-Host 'SEAL CHECK: OUT OF DATE - run Maintenance\SEAL-STREET-DRIVE.bat' -ForegroundColor Yellow}
elseif($Check){Write-Host 'SEAL CHECK: CURRENT' -ForegroundColor Green}
elseif($exitCode -eq 0){Write-Host 'Done. The drive is sealed.' -ForegroundColor Green}
Stop-Seal $exitCode
