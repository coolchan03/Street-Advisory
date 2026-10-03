[CmdletBinding()]
param(
    [ValidateSet('Menu','Status','VerifyStage','Deploy','Backup','Start','GitSnapshot','Prepare')][string]$Action='Menu',
    [string]$TargetDrive='',
    [string]$RecoveryRoot=''
)
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($RecoveryRoot)){
    $scriptDir=[IO.Path]::GetFullPath((Split-Path -Parent $PSCommandPath))
    $candidates=@($scriptDir,(Split-Path -Parent $scriptDir),(Split-Path -Parent (Split-Path -Parent $scriptDir)))
    $foundRoot=$candidates|Where-Object{$_ -and (Test-Path -LiteralPath (Join-Path $_ 'rebuilt-portable\Application') -PathType Container) -and (Test-Path -LiteralPath (Join-Path $_ 'github') -PathType Container)}|Select-Object -First 1
    if([string]::IsNullOrWhiteSpace([string]$foundRoot)){$RecoveryRoot=$scriptDir}else{$RecoveryRoot=[string]$foundRoot}
}
$RecoveryRoot=[IO.Path]::GetFullPath($RecoveryRoot)
$GitRoot=Join-Path $RecoveryRoot 'github'
$RebuiltRoot=Join-Path $RecoveryRoot 'rebuilt-portable'
$ApplianceRoot=Join-Path $RecoveryRoot 'appliance'
$AssetsRoot=Join-Path $RecoveryRoot 'assets'
$LogsRoot=Join-Path $RecoveryRoot 'logs'
$BackupRoot=Join-Path $env:USERPROFILE 'Street-Advisory-Backups'
New-Item -ItemType Directory -Path $LogsRoot,$BackupRoot -Force|Out-Null
function Write-Section([string]$Text){Write-Host '';Write-Host ('='*76) -ForegroundColor DarkCyan;Write-Host (' '+$Text) -ForegroundColor Cyan;Write-Host ('='*76) -ForegroundColor DarkCyan}
function Get-TreeStats([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Container)){return [pscustomobject]@{Files=0;Bytes=0}}
    $files=@(Get-ChildItem -LiteralPath $Path -Recurse -File -Force -ErrorAction SilentlyContinue)
    return [pscustomobject]@{Files=$files.Count;Bytes=[int64](($files|Measure-Object Length -Sum).Sum)}
}
function Get-VolumeInfo([string]$Drive){
    $letter=([string]$Drive).Trim().TrimEnd(':','\').ToUpperInvariant()
    if($letter -notmatch '^[A-Z]$'){throw 'Target drive must be a single drive letter such as E:'}
    $vol=Get-Volume -DriveLetter $letter -ErrorAction Stop
    $logical=Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='"+$letter+":'") -ErrorAction SilentlyContinue
    $partition=Get-Partition -DriveLetter $letter -ErrorAction SilentlyContinue
    $disk=$null
    if($partition){$disk=Get-Disk -Number $partition.DiskNumber -ErrorAction SilentlyContinue}
    return [pscustomobject]@{Letter=$letter;Root=($letter+':\');FileSystem=[string]$vol.FileSystem;Health=[string]$vol.HealthStatus;Operational=(@($vol.OperationalStatus)-join ',');Size=[int64]$vol.Size;Free=[int64]$vol.SizeRemaining;DriveType=$(if($logical){[int]$logical.DriveType}else{0});BusType=$(if($disk){[string]$disk.BusType}else{''});DiskNumber=$(if($disk){[int]$disk.Number}else{-1});Label=[string]$vol.FileSystemLabel}
}
function Assert-HealthyTarget([string]$Drive){
    $v=Get-VolumeInfo $Drive
    if($v.Letter -eq 'C'){throw 'Refusing to deploy Street Advisory onto the Windows system drive.'}
    if($v.Letter -eq 'D'){throw 'TARGET_DRIVE_BLOCKED: D: is the known unsafe SanDisk recovery volume and must never be used for automatic Street deployment.'}
    if($v.BusType -ne 'USB'){throw ('TARGET_NOT_REMOVABLE_USB: '+$v.Letter+': bus='+$v.BusType+'. Automatic deployment is limited to a clearly removable USB target.')}
    if($v.Health -ne 'Healthy'){throw ('TARGET_DRIVE_UNHEALTHY: '+$v.Letter+': health='+$v.Health)}
    if($v.Operational -notmatch '(^|,)OK($|,)'){throw ('TARGET_DRIVE_NOT_READY: '+$v.Letter+': operational='+$v.Operational)}
    if($v.FileSystem -notin @('NTFS','exFAT')){throw ('TARGET_FILESYSTEM_UNSUPPORTED: '+$v.FileSystem+'. Street needs NTFS or exFAT because the DeepSeek model blob is larger than FAT32 4GB limits.')}
    if(-not(Test-Path -LiteralPath $v.Root -PathType Container)){throw ('Target root is unavailable: '+$v.Root)}
    if(-not(Test-Path -LiteralPath $ApplianceRoot -PathType Container)){throw 'The reconstructed appliance image is not ready on C: yet.'}
    $stats=Get-TreeStats $ApplianceRoot
    $reserve=[int64](2GB)
    if($v.Free -lt ($stats.Bytes+$reserve)){throw ('Not enough free space. Need appliance '+('{0:N2}' -f ($stats.Bytes/1GB))+' GB plus 2 GB reserve; available '+('{0:N2}' -f ($v.Free/1GB))+' GB.')}
    return $v
}
function Show-Status {
    Write-Section 'STREET ADVISORY RECOVERY STATUS'
    $repoOk=Test-Path -LiteralPath (Join-Path $GitRoot '.git') -PathType Container
    $rebuiltOk=Test-Path -LiteralPath (Join-Path $RebuiltRoot 'Application') -PathType Container
    $applianceOk=Test-Path -LiteralPath (Join-Path $ApplianceRoot 'Application') -PathType Container
    Write-Host ('GitHub v25.9 baseline : '+$(if($repoOk){'READY'}else{'MISSING'}))
    Write-Host ('Patched source tree   : '+$(if($rebuiltOk){'READY'}else{'MISSING'}))
    Write-Host ('Portable appliance    : '+$(if($applianceOk){'READY'}else{'BUILDING / NOT READY'}))
    foreach($name in @('Node','Python','OpenClaw','Ollama','SearXNG')){
        $path=Join-Path $AssetsRoot ('Runtime\'+$name)
        Write-Host (('{0,-22}: {1}' -f ($name+' runtime'),$(if(Test-Path -LiteralPath $path -PathType Container){'READY'}else{'MISSING'})))
    }
    if($applianceOk){
        $stats=Get-TreeStats $ApplianceRoot
        Write-Host ('Appliance files       : '+$stats.Files)
        Write-Host ('Appliance size        : '+('{0:N2}' -f ($stats.Bytes/1GB))+' GB')
        if(Test-Path -LiteralPath (Join-Path $ApplianceRoot 'portable-runtime.json')){
            $m=Get-Content -LiteralPath (Join-Path $ApplianceRoot 'portable-runtime.json') -Raw|ConvertFrom-Json
            Write-Host ('Release / mode        : '+[string]$m.releaseVersion+' / '+[string]$m.portableMode)
            Write-Host ('Required model        : '+[string]$m.requiredOllamaTag)
        }
    }
    Write-Host ''
    Write-Host 'Detected non-system volumes:'
    foreach($v in @(Get-Volume|Where-Object{$_.DriveLetter -and $_.DriveLetter -ne 'C'}|Sort-Object DriveLetter)){
        Write-Host ('  '+$v.DriveLetter+':  '+[string]$v.FileSystem+'  health='+[string]$v.HealthStatus+'  operational='+(@($v.OperationalStatus)-join ',')+'  free='+('{0:N1}' -f ($v.SizeRemaining/1GB))+' GB')
    }
}
function Verify-Stage {
    Write-Section 'LIGHTWEIGHT STAGED-APPLIANCE CHECK'
    if(-not(Test-Path -LiteralPath $ApplianceRoot -PathType Container)){throw 'Appliance image is not ready.'}
    $required=@(
        'Application\PACKAGE-MANIFEST.json','Application\SHA256SUMS.txt','Application\RUN-STREET-SELF-TEST.ps1',
        'START-STREET-PORTABLE.bat','START-STREET-PORTABLE.ps1','VERIFY-STREET-PORTABLE.ps1',
        'portable-runtime.json','portable-integrity.json','portable-integrity.sha256',
        'Runtime\Node\node.exe','Runtime\Python\python.exe','Runtime\OpenClaw\openclaw.cmd','Runtime\Ollama\ollama.exe',
        'Runtime\SearXNG\python\python.exe','Runtime\SearXNG\settings.yml','Runtime\SearXNG\searxng.commit','Runtime\SearXNG\searxng',
        'OpenClawState\openclaw.json','BACKUP-STREET-ESSENTIALS.bat','Maintenance\SEAL-STREET-DRIVE.ps1'
    )
    $missing=@($required|Where-Object{-not(Test-Path -LiteralPath (Join-Path $ApplianceRoot $_))})
    if($missing.Count){throw ('Missing required staged item(s): '+($missing -join ', '))}
    $manifest=Get-Content -LiteralPath (Join-Path $ApplianceRoot 'portable-runtime.json') -Raw|ConvertFrom-Json
    if([string]$manifest.requiredOllamaTag -ne 'deepseek:latest'){throw 'Unexpected required model tag.'}
    if(-not[bool]$manifest.verifiedOpenClawBackup){throw 'Recovered appliance does not declare a verified OpenClaw backup.'}
    $openClawBackupRoot=Join-Path $ApplianceRoot ([string]$manifest.openClawBackupRoot)
    if([string]::IsNullOrWhiteSpace([string]$manifest.openClawBackupRoot) -or -not(Test-Path -LiteralPath $openClawBackupRoot -PathType Container)){throw 'Verified OpenClaw backup root is missing from the recovered appliance.'}
    $openClawBackups=@(Get-ChildItem -LiteralPath $openClawBackupRoot -File -Filter '*openclaw-backup.tar.gz' -ErrorAction SilentlyContinue)
    if($openClawBackups.Count -lt 1){throw 'Recovered appliance declares a verified OpenClaw backup but no OpenClaw backup archive is present.'}
    $openClawConfig=Get-Content -LiteralPath (Join-Path $ApplianceRoot 'OpenClawState\openclaw.json') -Raw|ConvertFrom-Json
    if($null -eq $openClawConfig.PSObject.Properties['memory'] -or $null -eq $openClawConfig.memory.PSObject.Properties['search'] -or $null -eq $openClawConfig.memory.search.PSObject.Properties['enabled'] -or [bool]$openClawConfig.memory.search.enabled){throw 'OpenClaw memory.search must be explicitly disabled for the recovered local-only Street appliance.'}
    if($null -eq $openClawConfig.PSObject.Properties['plugins'] -or $null -eq $openClawConfig.plugins.PSObject.Properties['entries']){throw 'OpenClaw bundled plugin entries are missing from the recovered Street appliance config.'}
    foreach($requiredPluginId in @('browser','web-readability','memory-wiki')){$prop=$openClawConfig.plugins.entries.PSObject.Properties[$requiredPluginId];if($null -eq $prop -or -not[bool]$prop.Value.enabled){throw ('Required bundled OpenClaw plugin must be explicitly enabled in the recovered Street appliance config: '+$requiredPluginId)}}
    $managedWorkspaceFiles=@(
        'OpenClawState\workspace-street\AGENTS.md','OpenClawState\workspace-street\IDENTITY.md','OpenClawState\workspace-street\.street-advisory-guides\STREET-WEB-RESEARCH.md','OpenClawState\workspace-street\skills\street-advisory-research\SKILL.md',
        'OpenClawState\workspace-louis\AGENTS.md','OpenClawState\workspace-louis\IDENTITY.md','OpenClawState\workspace-louis\.street-advisory-guides\LOUIS-LOGIC-SOURCE-AUDIT.md','OpenClawState\workspace-louis\skills\street-advisory-peer-review\SKILL.md',
        'OpenClawState\workspace-caine\AGENTS.md','OpenClawState\workspace-caine\IDENTITY.md','OpenClawState\workspace-caine\.street-advisory-guides\CAINE-MANAGER-REVIEW.md','OpenClawState\workspace-caine\skills\street-advisory-proactive\SKILL.md','OpenClawState\workspace-caine\skills\street-advisory-self-improving\SKILL.md'
    )
    $missingManaged=@($managedWorkspaceFiles|Where-Object{-not(Test-Path -LiteralPath (Join-Path $ApplianceRoot $_) -PathType Leaf)})
    if($missingManaged.Count){throw ('Recovered OpenClaw managed workspace context is incomplete: '+($missingManaged -join ', '))}
    $searxCommit=(Get-Content -LiteralPath (Join-Path $ApplianceRoot 'Runtime\SearXNG\searxng.commit') -Raw).Trim()
    if($searxCommit -cne '374939b888c8644b408b793fe42d584454631cec'){throw ('Unexpected SearXNG commit: '+$searxCommit)}
    & (Join-Path $ApplianceRoot 'Runtime\SearXNG\python\python.exe') -c "import tzdata,searx; print('SearXNG runtime import PASS / tzdata '+tzdata.__version__)"
    if($LASTEXITCODE -ne 0){throw 'Portable SearXNG Python/source import failed.'}
    $deep=Join-Path $ApplianceRoot 'OllamaModels\manifests\registry.ollama.ai\library\deepseek\latest'
    if(-not(Test-Path -LiteralPath $deep -PathType Leaf)){throw 'deepseek:latest manifest is missing.'}
    $inv=Join-Path $ApplianceRoot 'portable-integrity.json'
    $sha=(Get-FileHash -LiteralPath $inv -Algorithm SHA256).Hash.ToLowerInvariant()
    $marker=(Get-Content -LiteralPath (Join-Path $ApplianceRoot 'portable-integrity.sha256') -Raw).Trim().ToLowerInvariant()
    if($sha -cne $marker){throw 'portable-integrity.json does not match its SHA marker.'}
    & (Join-Path $ApplianceRoot 'Runtime\Node\node.exe') --version
    & (Join-Path $ApplianceRoot 'Runtime\Python\python.exe') -c "import pymupdf,sys; print('Python '+sys.version.split()[0]+' / PyMuPDF PASS')"
    $oldPath=$env:PATH
    try{
        $env:PATH=(Join-Path $ApplianceRoot 'Runtime\Node')+';'+(Join-Path $ApplianceRoot 'Runtime\OpenClaw')+';'+$oldPath
        & (Join-Path $ApplianceRoot 'Runtime\OpenClaw\openclaw.cmd') --version
        $oldState=$env:OPENCLAW_STATE_DIR;$oldHome=$env:OPENCLAW_HOME;$oldConfig=$env:OPENCLAW_CONFIG_PATH
        try{
            $env:OPENCLAW_STATE_DIR=Join-Path $ApplianceRoot 'OpenClawState';$env:OPENCLAW_HOME=$env:OPENCLAW_STATE_DIR;$env:OPENCLAW_CONFIG_PATH=Join-Path $env:OPENCLAW_STATE_DIR 'openclaw.json'
            & (Join-Path $ApplianceRoot 'Runtime\OpenClaw\openclaw.cmd') config validate
            if($LASTEXITCODE -ne 0){throw 'Portable OpenClaw config validation failed.'}
        }finally{$env:OPENCLAW_STATE_DIR=$oldState;$env:OPENCLAW_HOME=$oldHome;$env:OPENCLAW_CONFIG_PATH=$oldConfig}
    }finally{$env:PATH=$oldPath}
    $inventoryText=[IO.File]::ReadAllText($inv,[Text.Encoding]::UTF8)
    if($inventoryText -notmatch 'Runtime/SearXNG/'){throw 'Final portable integrity inventory does not include the SearXNG runtime yet; re-seal the staged appliance.'}
    Write-Host 'STAGED_APPLIANCE_LIGHT_CHECK: PASS' -ForegroundColor Green
}
function Deploy-Appliance([string]$Drive){
    Write-Section 'DEPLOY RECONSTRUCTED STREET ADVISORY'
    $v=Assert-HealthyTarget $Drive
    Verify-Stage
    $target=Join-Path $v.Root 'Street Advisory'
    $stage=Join-Path $v.Root ('Street Advisory.__staging_'+[guid]::NewGuid().ToString('N'))
    $previous=Join-Path $v.Root ('Street Advisory.__previous_'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
    Write-Host ('Target volume: '+$v.Root+' '+$v.FileSystem+' health='+$v.Health+' free='+('{0:N2}' -f ($v.Free/1GB))+' GB')
    if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force}
    New-Item -ItemType Directory -Path $stage -Force|Out-Null
    Write-Host 'Copying the prepared appliance once. No full target re-hash will be run here.' -ForegroundColor Cyan
    & robocopy.exe $ApplianceRoot $stage /E /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XJ /MT:4 /NP
    $rc=$LASTEXITCODE
    if($rc -gt 7){throw ('Robocopy failed with code '+$rc)}
    $sourceStats=Get-TreeStats $ApplianceRoot
    $targetStats=Get-TreeStats $stage
    if($sourceStats.Files -ne $targetStats.Files -or $sourceStats.Bytes -ne $targetStats.Bytes){throw ('Copy metadata mismatch: source files/bytes='+$sourceStats.Files+'/'+$sourceStats.Bytes+' target='+$targetStats.Files+'/'+$targetStats.Bytes)}
    foreach($rel in @('portable-runtime.json','portable-integrity.json','portable-integrity.sha256','START-STREET-PORTABLE.ps1','Application\PACKAGE-MANIFEST.json','Application\SHA256SUMS.txt')){
        $a=(Get-FileHash -LiteralPath (Join-Path $ApplianceRoot $rel) -Algorithm SHA256).Hash
        $b=(Get-FileHash -LiteralPath (Join-Path $stage $rel) -Algorithm SHA256).Hash
        if($a -cne $b){throw ('Key-file hash mismatch after copy: '+$rel)}
    }
    if(Test-Path -LiteralPath $target){
        $recognized=(Test-Path -LiteralPath (Join-Path $target 'Application') -PathType Container) -and (Test-Path -LiteralPath (Join-Path $target 'START-STREET-PORTABLE.bat') -PathType Leaf)
        if(-not $recognized){throw ('Refusing to replace unrelated folder: '+$target)}
        Rename-Item -LiteralPath $target -NewName (Split-Path -Leaf $previous)
    }
    Rename-Item -LiteralPath $stage -NewName 'Street Advisory'
    Write-Host ('DEPLOYMENT PASS: '+$target) -ForegroundColor Green
    Write-Host 'The previous Street folder, if any, was retained beside it rather than deleted.' -ForegroundColor DarkCyan
}
function Backup-Essentials([string]$Drive){
    Write-Section 'BACK UP IRREPLACEABLE STREET DATA'
    $v=Get-VolumeInfo $Drive
    $street=Join-Path $v.Root 'Street Advisory'
    if(-not(Test-Path -LiteralPath $street -PathType Container)){throw ('Street Advisory folder not found at '+$street)}
    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
    $dest=Join-Path $BackupRoot $stamp
    New-Item -ItemType Directory -Path $dest -Force|Out-Null
    foreach($pair in @(
        @('StreetAdvisoryData','StreetAdvisoryData'),
        @('Application','Application')
    )){
        $src=Join-Path $street $pair[0]
        if(Test-Path -LiteralPath $src -PathType Container){
            $dst=Join-Path $dest $pair[1]
            & robocopy.exe $src $dst /E /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XJ /NFL /NDL /NP
            if($LASTEXITCODE -gt 7){throw ('Backup copy failed for '+$src)}
        }
    }
    foreach($name in @('portable-runtime.json','portable-integrity.json','portable-integrity.sha256')){
        $src=Join-Path $street $name
        if(Test-Path -LiteralPath $src -PathType Leaf){Copy-Item -LiteralPath $src -Destination (Join-Path $dest $name) -Force}
    }
    $oc=Join-Path $street 'OpenClawState\openclaw.json'
    if(Test-Path -LiteralPath $oc -PathType Leaf){New-Item -ItemType Directory -Path (Join-Path $dest 'OpenClawState') -Force|Out-Null;Copy-Item -LiteralPath $oc -Destination (Join-Path $dest 'OpenClawState\openclaw.json') -Force}
    [IO.File]::WriteAllText((Join-Path $dest 'BACKUP-INFO.txt'),('Created '+(Get-Date).ToString('o')+[Environment]::NewLine+'Source '+$street+[Environment]::NewLine+'Large replaceable models/runtimes/caches intentionally excluded.'),(New-Object Text.UTF8Encoding($false)))
    Write-Host ('BACKUP PASS: '+$dest) -ForegroundColor Green
}
function Start-Street([string]$Drive){
    $v=Get-VolumeInfo $Drive
    $street=Join-Path $v.Root 'Street Advisory'
    $bat=Join-Path $street 'START-STREET-PORTABLE.bat'
    if(-not(Test-Path -LiteralPath $bat -PathType Leaf)){throw ('Street launcher not found: '+$bat)}
    Start-Process -FilePath $bat -WorkingDirectory $street
    Write-Host ('Started Street Advisory from '+$street) -ForegroundColor Green
}
function Git-Snapshot {
    Write-Section 'SAVE RECONSTRUCTED CODE TO GITHUB RECOVERY BRANCH'
    if(-not(Test-Path -LiteralPath (Join-Path $GitRoot '.git') -PathType Container)){throw 'GitHub clone is missing.'}
    $branch='recovery/post-drive-loss-20261002'
    Push-Location $GitRoot
    try{
        git config user.name 'coolchan03'
        git config user.email 'coolchan03@users.noreply.github.com'
        git fetch origin | Out-Host;if($LASTEXITCODE -ne 0){throw 'git fetch origin failed'}
        git switch $branch | Out-Host;if($LASTEXITCODE -ne 0){throw 'git switch recovery branch failed; refusing to recreate/reset it'}
        git pull --ff-only origin $branch | Out-Host;if($LASTEXITCODE -ne 0){throw 'git pull recovery branch failed; refusing to rewrite branch history'}
        & robocopy.exe $RebuiltRoot (Join-Path $GitRoot 'portable') /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /XJ /NFL /NDL /NP | Out-Null
        if($LASTEXITCODE -gt 7){throw 'Failed to overlay reconstructed portable tree into Git branch.'}
        git add portable recovery-tools | Out-Host;if($LASTEXITCODE -ne 0){throw 'git add failed'}
        $changes=git status --porcelain
        if($changes){
            git commit -m 'Recover post-v25.9 Street Advisory fixes after drive loss' | Out-Host
            if($LASTEXITCODE -ne 0){throw 'git commit failed'}
            git push -u origin $branch | Out-Host
            if($LASTEXITCODE -ne 0){throw 'git push failed'}
        }else{Write-Host 'No new code changes to commit.'}
        Write-Host ('GITHUB RECOVERY SNAPSHOT: '+$branch) -ForegroundColor Green
    }finally{Pop-Location}
}
function Prepare-Info {
    Write-Section 'PREPARE / INSTALL MISSING ASSETS'
    Write-Host 'The hourly recovery task prepares assets on C: so the replacement flash drive only receives one controlled copy.'
    Show-Status
    if(-not(Test-Path -LiteralPath $ApplianceRoot)){
        Write-Host ''
        Write-Host 'The portable appliance is still being assembled. Leave the tunnel/server running; the scheduled recovery will continue.' -ForegroundColor Yellow
    }else{
        Verify-Stage
    }
}
function Resolve-DrivePrompt([string]$Value){
    if(-not[string]::IsNullOrWhiteSpace($Value)){return $Value}
    return (Read-Host 'Replacement drive letter (example E)')
}
function Show-Menu {
    while($true){
        Clear-Host
        Write-Host 'STREET ADVISORY RECOVERY CENTER' -ForegroundColor Cyan
        Write-Host 'Reconstruct from GitHub v25.9 + recovered post-GitHub fixes' -ForegroundColor DarkCyan
        Write-Host ''
        Write-Host '  1  Status'
        Write-Host '  2  Verify staged appliance (lightweight)'
        Write-Host '  3  Deploy to healthy NTFS/exFAT replacement drive'
        Write-Host '  4  Back up irreplaceable Street data to this PC'
        Write-Host '  5  Start Street from replacement drive'
        Write-Host '  6  Prepare/install missing assets status'
        Write-Host '  7  Save reconstructed code to GitHub recovery branch'
        Write-Host '  Q  Quit'
        Write-Host ''
        $choice=(Read-Host 'Select').Trim().ToUpperInvariant()
        try{
            switch($choice){
                '1'{Show-Status}
                '2'{Verify-Stage}
                '3'{Deploy-Appliance (Resolve-DrivePrompt '')}
                '4'{Backup-Essentials (Resolve-DrivePrompt '')}
                '5'{Start-Street (Resolve-DrivePrompt '')}
                '6'{Prepare-Info}
                '7'{Git-Snapshot}
                'Q'{return}
                default{Write-Host 'Unknown choice.' -ForegroundColor Yellow}
            }
        }catch{Write-Host ('ERROR: '+$_.Exception.Message) -ForegroundColor Red}
        Write-Host '';[void](Read-Host 'Press Enter to continue')
    }
}
switch($Action){
    'Menu'{Show-Menu}
    'Status'{Show-Status}
    'VerifyStage'{Verify-Stage}
    'Deploy'{Deploy-Appliance (Resolve-DrivePrompt $TargetDrive)}
    'Backup'{Backup-Essentials (Resolve-DrivePrompt $TargetDrive)}
    'Start'{Start-Street (Resolve-DrivePrompt $TargetDrive)}
    'GitSnapshot'{Git-Snapshot}
    'Prepare'{Prepare-Info}
}
