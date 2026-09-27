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
$TransientPattern='(?i)(^|/)\.sa-(tmp|fix)-[^/]*\.tmp$'

# ---- refuse while something is changing the drive ---------------------------------
if(-not $Check){
    $busy=@(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue|Where-Object{
        $cmd=[string]$_.CommandLine
        ($cmd -match '(?i)GET-STREET-MODEL-TIERS') -or ([string]$_.Name -ieq 'ollama.exe' -and $cmd -match '(?i)\bpull\b') -or
        (($cmd.IndexOf($Root,[StringComparison]::OrdinalIgnoreCase) -ge 0) -and ($cmd -match '(?i)Dashboard\.ps1|START-STREET-PORTABLE\.ps1'))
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
    foreach($f in @(Get-ChildItem -LiteralPath $App -File -Recurse -Force -ErrorAction SilentlyContinue|Where-Object{$_.Name -match '^\.sa-(tmp|fix)-.*\.tmp$' -or $_.Extension -ieq '.pyc'})){$tidy.Add($f.FullName)}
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

# ---- 2. Street program seal (PACKAGE-MANIFEST.json + SHA256SUMS.txt) -----------------
function Get-SealSha([string]$Path){return ([string](Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash).ToLowerInvariant()}
$releaseSource=[IO.File]::ReadAllText((Join-Path $Lib 'ReleaseProfile.ps1'))
$version=if($releaseSource -match "\`$script:StreetAdvisoryReleaseVersion\s*=\s*'([^']+)'"){$Matches[1]}else{throw 'Release version not found in ReleaseProfile.ps1'}
$revision=if($releaseSource -match "CompatibilityRevision\s*=\s*'([^']+)'"){$Matches[1]}else{throw 'Compatibility revision not found in ReleaseProfile.ps1'}
$packageName='Street-Advisory-Windows-v'+$version+'-'+$revision
# Same payload definition as the self-test: every non-hidden file under Application except the two seal files.
$payload=@(Get-ChildItem -LiteralPath $App -File -Recurse -ErrorAction Stop|Where-Object{$_.FullName -ne $ManifestPath -and $_.FullName -ne $SumsPath -and $_.Name -ne 'All-Source-Code.txt'}|Sort-Object FullName)
$packageRows=New-Object 'System.Collections.Generic.List[object]'
foreach($f in $payload){
    $rel=$f.FullName.Substring($App.Length).TrimStart('\','/').Replace('/','\')
    if($Check -and ($rel.Replace('\','/') -match $TransientPattern)){continue}
    $packageRows.Add([pscustomobject][ordered]@{path=$rel;size=[int64]$f.Length;sha256=(Get-SealSha $f.FullName)})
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
        Move-Item -LiteralPath ($ManifestPath+'.new') -Destination $ManifestPath -Force
        Move-Item -LiteralPath ($SumsPath+'.new') -Destination $SumsPath -Force
        Write-Seal ('Program seal rebuilt: '+$packageRows.Count+' files, '+$packageName) 'Green'
    }
}

# ---- 3. drive seal (portable-integrity.json + .sha256) -----------------------------
$old=@{};$oldTime=[DateTime]::MinValue
if(Test-Path -LiteralPath $InventoryPath -PathType Leaf){
    $oldTime=(Get-Item -LiteralPath $InventoryPath).LastWriteTimeUtc
    try{foreach($r in @((Read-StreetPortableRuntimeJsonBounded -Path $InventoryPath -MaximumBytes 67108864 -Description 'portable integrity inventory').files)){$old[[string]$r.relativePath]=$r}}catch{Write-Seal ('Drive seal unreadable: '+$_.Exception.Message) 'Yellow'}
}
$shaMatches=$false
if((Test-Path -LiteralPath $InventoryPath -PathType Leaf) -and (Test-Path -LiteralPath $InventoryShaPath -PathType Leaf)){$shaMatches=(([IO.File]::ReadAllText($InventoryShaPath)).Trim().ToLowerInvariant() -eq (Get-SealSha $InventoryPath))}
Write-Seal 'Drive seal: checking program, runtime and model files (a few minutes on USB)...' 'Cyan'
$files=@(Get-StreetPortableImmutableFiles -Root $Root|Sort-Object FullName)
$rows=New-Object 'System.Collections.Generic.List[object]'
$driveStale=New-Object 'System.Collections.Generic.List[string]'
$hashedBytes=[int64]0;$seen=@{};$lastBeat=[DateTime]::UtcNow
foreach($f in $files){
    $rel=Get-StreetPortableRelativePath -Root $Root -Path $f.FullName
    if($rel -in @('portable-integrity.json','portable-integrity.sha256','sync-baseline.json')){continue}
    if($Check -and $rel -match $TransientPattern){continue}
    $seen[$rel]=$true
    $prior=$old[$rel]
    $bulk=($rel -match '^(?i)(Runtime|OllamaModels/blobs|OpenClawBackup)/')
    $sha=$null
    if($null -ne $prior -and -not $Full -and $bulk -and [int64]$prior.length -eq [int64]$f.Length -and ($Check -or $f.LastWriteTimeUtc -le $oldTime)){$sha=([string]$prior.sha256).ToLowerInvariant()}
    else{$sha=Get-SealSha $f.FullName;$hashedBytes+=[int64]$f.Length}
    if($null -eq $prior){$driveStale.Add('new: '+$rel)}
    elseif([int64]$prior.length -ne [int64]$f.Length -or ([string]$prior.sha256).ToLowerInvariant() -ne $sha){$driveStale.Add('changed: '+$rel)}
    $rows.Add([pscustomobject]@{relativePath=$rel;length=[int64]$f.Length;sha256=$sha})
    if(([DateTime]::UtcNow-$lastBeat).TotalSeconds -ge 20){Write-Host ('  ...'+$rows.Count+' of '+$files.Count+' files, '+[Math]::Round($hashedBytes/1GB,2)+' GB hashed') -ForegroundColor DarkGray;$lastBeat=[DateTime]::UtcNow}
}
foreach($k in $old.Keys){if(-not $seen.ContainsKey($k)){$driveStale.Add('gone: '+$k)}}
if(-not $shaMatches){$driveStale.Add('portable-integrity.sha256 does not match portable-integrity.json')}
if($driveStale.Count -eq 0){Write-Seal ('Drive seal: current ('+$rows.Count+' files).') 'Green'}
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
        Move-Item -LiteralPath ($InventoryPath+'.new') -Destination $InventoryPath -Force
        Move-Item -LiteralPath ($InventoryShaPath+'.new') -Destination $InventoryShaPath -Force
        $structure=Test-StreetPortableIntegrityInventoryStructure -Root $Root -InventoryPath $InventoryPath
        $quick=Test-StreetPortableKnowledgeSyncPreflight -Root $Root
        if(-not $structure.Success -or -not $quick.Success){
            Write-Seal ('Drive seal was written but did not verify: '+((@($structure.Errors)+@($quick.Errors)) -join ' | ')) 'Red'
            $exitCode=1
        }else{Write-Seal ('Drive seal rebuilt: '+$rows.Count+' files ('+[Math]::Round($hashedBytes/1GB,2)+' GB hashed).') 'Green'}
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
