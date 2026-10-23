param(
    [string]$PackRoot=(Split-Path -Parent $PSScriptRoot),
    [switch]$NonInteractive,
    [switch]$SkipBaselineChecks,
    [switch]$SkipLiveChecks,
    [switch]$IncludePiPreview,
    [switch]$ReadinessOnly,
    [ValidateRange(8,2048)][int]$MinimumScratchFreeGB=20,
    [string]$JsonReportPath=''
)

$ErrorActionPreference='Stop'
$compiledUpgradeInventory=Join-Path $PackRoot 'lib\UpgradeDurableInventoryCompiled.ps1'
if(-not(Test-Path -LiteralPath $compiledUpgradeInventory -PathType Leaf)){throw ('Missing compiled upgrade inventory helper: '+$compiledUpgradeInventory)}
. $compiledUpgradeInventory
$PackRoot=[System.IO.Path]::GetFullPath(([string]$PackRoot).TrimEnd([char[]]@('\','/')))
if([string]::IsNullOrWhiteSpace($JsonReportPath)){$JsonReportPath=Join-Path ([System.IO.Path]::GetTempPath()) 'Street-v20.7-to-v25.9-upgrade-certification.json'}
$TextReportPath=[System.IO.Path]::ChangeExtension($JsonReportPath,'.txt')
$RunId=(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,8)
$ReportRoot=Join-Path ([System.IO.Path]::GetTempPath()) ('Street-v207-to-v253-cert-reports-'+$RunId)
# The certified exam launcher supplies a short scratch root on the portable drive.
# Never relocate or mutate the original durable Street/OpenClaw state.
$shortScratchOverride=([string]$env:SA_UPGRADE_SCRATCH_BASE).Trim()
$upgradePortableRoot=[IO.Path]::GetFullPath((Split-Path -Parent $PackRoot))
$upgradeHasPortableRoot=(Test-Path -LiteralPath (Join-Path $upgradePortableRoot 'portable-runtime.json') -PathType Leaf)
$defaultScratchBase=if($upgradeHasPortableRoot){Join-Path (Split-Path -Parent $upgradePortableRoot) 'SX'}else{Join-Path ([Environment]::GetFolderPath('UserProfile')) 'SX'}
$ShortScratchBase=if([string]::IsNullOrWhiteSpace($shortScratchOverride)){$defaultScratchBase}else{[IO.Path]::GetFullPath($shortScratchOverride)}
if($upgradeHasPortableRoot -and -not [IO.Path]::GetPathRoot($ShortScratchBase).Equals([IO.Path]::GetPathRoot($upgradePortableRoot),[StringComparison]::OrdinalIgnoreCase)){
    throw 'UPGRADE_SCRATCH_WRONG_VOLUME: Portable rehearsal clones must remain on the portable appliance drive.'
}
$ScratchRoot=Join-Path $ShortScratchBase ('x-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
$script:Results=New-Object 'System.Collections.Generic.List[object]'
$script:LiveModelTestsRun=$false
$script:LiveModelTestsSkipped=$false
$script:OriginalStreetHome=''
$script:OriginalOpenClawState=''
$script:OriginalOpenClawConfig=''
$script:OriginalStreetBefore=$null
$script:OriginalOpenClawBefore=$null
$script:OriginalOpenClawConfigHashBefore=''
$script:ScratchCreated=$false
$script:Python=$null

function Add-CertResult {
    param(
        [Parameter(Mandatory=$true)][ValidateSet('PASS','WARN','FAIL','SKIP')][string]$Status,
        [Parameter(Mandatory=$true)][string]$Name,
        [AllowEmptyString()][string]$Detail=''
    )
    $row=[pscustomobject][ordered]@{status=$Status;name=$Name;detail=$Detail;time=(Get-Date).ToString('o')}
    $script:Results.Add($row)
    $color=if($Status -eq 'PASS'){'Green'}elseif($Status -eq 'WARN'){'Yellow'}elseif($Status -eq 'FAIL'){'Red'}else{'DarkYellow'}
    Write-Host ('['+$Status+'] '+$Name+$(if(-not[string]::IsNullOrWhiteSpace($Detail)){' :: '+$Detail}else{''})) -ForegroundColor $color
    return $row
}

function Invoke-CertStage {
    param([Parameter(Mandatory=$true)][string]$Name,[Parameter(Mandatory=$true)][scriptblock]$Action)
    try{
        & $Action
        return $true
    }catch{
        Add-CertResult -Status FAIL -Name $Name -Detail ($_.Exception.GetType().FullName+': '+$_.Exception.Message)|Out-Null
        return $false
    }
}

function Write-CertUtf8 {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][AllowEmptyString()][string]$Text)
    $parent=Split-Path -Parent $Path
    if(-not[string]::IsNullOrWhiteSpace($parent) -and -not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
    [System.IO.File]::WriteAllText($Path,$Text,(New-Object System.Text.UTF8Encoding($false)))
}

function Write-CertJson {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$Object,[int]$Depth=32)
    Write-CertUtf8 -Path $Path -Text (($Object|ConvertTo-Json -Depth $Depth)+[Environment]::NewLine)
}

function Invoke-CertPowerShellFile {
    param([Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@())
    if(-not(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){throw ('Missing PowerShell test: '+$ScriptPath)}
    $argv=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$ScriptPath)+@($Arguments)
    & powershell.exe @argv | Out-Host
    return [int]$LASTEXITCODE
}

function Get-CertPython {
    try{return Get-StreetPythonCommand}catch{return $null}
}

function Invoke-CertPythonFile {
    param([Parameter(Mandatory=$true)]$Python,[Parameter(Mandatory=$true)][string]$ScriptPath,[string[]]$Arguments=@(),[switch]$CaptureOutput)
    if(-not(Test-Path -LiteralPath $ScriptPath -PathType Leaf)){throw ('Missing Python test/tool: '+$ScriptPath)}
    $argv=@($Python.Prefix)+@($ScriptPath)+@($Arguments)
    if($CaptureOutput){
        $output=& ([string]$Python.Path) @argv 2>&1
        $code=[int]$LASTEXITCODE
        return [pscustomobject]@{ExitCode=$code;Output=(@($output)-join [Environment]::NewLine)}
    }
    & ([string]$Python.Path) @argv | Out-Host
    return [int]$LASTEXITCODE
}

function Get-UpgradeFileHash {
    param([Parameter(Mandatory=$true)][string]$Path)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    $stream=[System.IO.File]::Open($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,[System.IO.FileShare]::ReadWrite)
    try{$hash=$sha.ComputeHash($stream)}finally{$stream.Dispose();$sha.Dispose()}
    return ([System.BitConverter]::ToString($hash)).Replace('-','').ToLowerInvariant()
}

function Get-UpgradeTextHash {
    param([Parameter(Mandatory=$true)][AllowEmptyString()][string]$Text)
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try{$hash=$sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text))}finally{$sha.Dispose()}
    return ([System.BitConverter]::ToString($hash)).Replace('-','').ToLowerInvariant()
}

function Test-UpgradeNonDurableRelativePath {
    param([Parameter(Mandatory=$true)][string]$RelativePath,[Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Scope)
    $normalized=([string]$RelativePath).Replace('\','/').Trim('/')
    $segments=@($normalized -split '/')
    foreach($segment in $segments){
        $name=([string]$segment).ToLowerInvariant()
        if($Scope -eq 'street' -and $name -in @('dashboard','runtime','tmp','temp')){return $true}
        if($Scope -eq 'openclaw' -and $name -in @('logs','log','tmp','temp','cache','caches','runtime','sessions','node_modules')){return $true}
    }
    # OpenClaw's npm tree is a machine-local package/runtime cache. It can contain
    # Windows junctions inside generated project dependency trees and is rebuilt by
    # npm/OpenClaw; it is not durable agent configuration, workspace knowledge, or
    # accepted Street knowledge, so certification deliberately does not clone it.
    if($Scope -eq 'openclaw' -and $segments.Count -gt 0 -and ([string]$segments[0]).ToLowerInvariant() -eq 'npm'){return $true}
    # OpenClaw publishes plugin-provided skills through a generated plugin-skills directory.
    # Those links are reconstructed from installed/enabled plugins and are not durable user state.
    if($Scope -eq 'openclaw' -and $segments.Count -gt 0 -and ([string]$segments[0]).ToLowerInvariant() -eq 'plugin-skills'){return $true}
    $leaf=if($segments.Count -gt 0){[string]$segments[$segments.Count-1]}else{''}
    if($Scope -eq 'street' -and $leaf -in @('unattended.lock.json','STOP-UNATTENDED.txt')){return $true}
    if($leaf -match '(?i)\.(pid|lock|sock)$'){return $true}
    return $false
}

function Get-UpgradeDurableTreeItems {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Scope)
    $full=[System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@('\','/'))
    if(-not[System.IO.Directory]::Exists($full)){throw ('Required state root does not exist: '+$full)}
    $rootAttributes=[System.IO.File]::GetAttributes($full)
    if(($rootAttributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Certification refuses a reparse-point state root: '+$full)}
    $queue=New-Object 'System.Collections.Generic.Queue[string]'
    $files=New-Object 'System.Collections.Generic.List[object]'
    $queue.Enqueue($full)
    while($queue.Count -gt 0){
        $current=$queue.Dequeue()
        $directory=[System.IO.DirectoryInfo]::new($current)
        foreach($item in $directory.GetFileSystemInfos()){
            $relative=$item.FullName.Substring($full.Length).TrimStart([char[]]@('\','/')).Replace('\','/')
            if(Test-UpgradeNonDurableRelativePath -RelativePath $relative -Scope $Scope){continue}
            if(($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Certification refuses durable state containing a reparse point: '+$item.FullName)}
            if($item -is [System.IO.DirectoryInfo]){$queue.Enqueue([string]$item.FullName)}else{$files.Add($item)}
        }
    }
    return @($files|ForEach-Object{$_})
}

function Get-UpgradeDurableInventory {
    param([Parameter(Mandatory=$true)][string]$Root,[Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Scope)
    return (Get-StreetUpgradeDurableInventoryCompiled -Root $Root -Scope $Scope)
}

function Compare-UpgradeInventory {
    param([Parameter(Mandatory=$true)]$Before,[Parameter(Mandatory=$true)]$After)
    $left=@{};$right=@{}
    foreach($row in @($Before.entries)){$left[[string]$row.path]=[string]$row.sha256+':'+[string]$row.length}
    foreach($row in @($After.entries)){$right[[string]$row.path]=[string]$row.sha256+':'+[string]$row.length}
    $keys=@(@($left.Keys)+@($right.Keys)|Sort-Object -Unique)
    $diff=New-Object 'System.Collections.Generic.List[string]'
    foreach($key in $keys){
        $lv=if($left.ContainsKey($key)){$left[$key]}else{'<missing>'}
        $rv=if($right.ContainsKey($key)){$right[$key]}else{'<missing>'}
        if($lv -cne $rv){$diff.Add($key+' :: before='+$lv+' :: after='+$rv)}
    }
    return [pscustomobject]@{equal=($diff.Count -eq 0);differenceCount=$diff.Count;differences=@($diff|ForEach-Object{$_})}
}

function Clone-UpgradeDurableTree {
    param([Parameter(Mandatory=$true)][string]$Source,[Parameter(Mandatory=$true)][string]$Destination,[Parameter(Mandatory=$true)][ValidateSet('street','openclaw')][string]$Scope)
    $sourceFull=[System.IO.Path]::GetFullPath($Source).TrimEnd([char[]]@('\','/'))
    [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetFullPath($Destination))
    $files=@(Get-UpgradeDurableTreeItems -Root $sourceFull -Scope $Scope)
    $copied=0;$copiedBytes=[int64]0;$started=Get-Date;$nextNotice=$started.AddSeconds(15)
    foreach($file in $files){
        $relative=$file.FullName.Substring($sourceFull.Length).TrimStart([char[]]@('\','/'))
        $target=Join-Path $Destination $relative
        $parent=[System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($target))
        if(-not[string]::IsNullOrWhiteSpace($parent)){[void][System.IO.Directory]::CreateDirectory($parent)}
        [System.IO.File]::Copy([string]$file.FullName,[string]$target,$true)
        $copied++;$copiedBytes+=[int64]$file.Length
        if((Get-Date) -ge $nextNotice){
            Write-Host ('Clone '+$Scope+': '+[string]$copied+'/'+[string]$files.Count+' files | '+[math]::Round($copiedBytes/1MB,1)+' MiB | elapsed '+[math]::Round(((Get-Date)-$started).TotalSeconds,0)+'s') -ForegroundColor DarkCyan
            $nextNotice=(Get-Date).AddSeconds(15)
        }
    }
    Write-Host ('Clone '+$Scope+': complete | files='+[string]$copied+' | '+[math]::Round($copiedBytes/1MB,1)+' MiB') -ForegroundColor DarkCyan
}

function Get-UpgradeAgentRecordJson {
    param([Parameter(Mandatory=$true)]$Config,[Parameter(Mandatory=$true)][string]$AgentId)
    $agents=Get-StreetRequiredObjectProperty -Object $Config -Name 'agents' -Context 'config'
    $collection=Get-StreetOpenClawAgentCollection -Agents $agents
    $agent=Get-StreetOpenClawAgentById -Collection $collection -AgentId $AgentId
    if($null -eq $agent){throw ('Missing required agent in cloned OpenClaw config: '+$AgentId)}
    return ($agent|ConvertTo-Json -Depth 64 -Compress)
}

function Save-UpgradeEnvironment {
    param([string[]]$Names)
    $saved=@{}
    foreach($name in $Names){$saved[$name]=[Environment]::GetEnvironmentVariable($name,'Process')}
    return $saved
}

function Restore-UpgradeEnvironment {
    param([hashtable]$Saved)
    foreach($name in @($Saved.Keys)){[Environment]::SetEnvironmentVariable([string]$name,$Saved[$name],'Process')}
}

function Set-CloneEnvironment {
    param([Parameter(Mandatory=$true)][string]$CloneStreet,[Parameter(Mandatory=$true)][string]$CloneLocalAppData,[Parameter(Mandatory=$true)][string]$CloneOpenClaw,[Parameter(Mandatory=$true)][string]$CloneConfig,[Parameter(Mandatory=$true)][string]$RuntimeRoot)
    $env:STREET_ADVISORY_HOME=$CloneStreet
    $env:LOCALAPPDATA=$CloneLocalAppData
    $env:OPENCLAW_STATE_DIR=$CloneOpenClaw
    $env:OPENCLAW_CONFIG_PATH=$CloneConfig
    $env:STREET_ADVISORY_RUNTIME_ROOT=$RuntimeRoot
}

function Assert-CertCondition {
    param([bool]$Condition,[Parameter(Mandatory=$true)][string]$Message)
    if(-not $Condition){throw $Message}
}

function Get-CertJsonFile {
    param([Parameter(Mandatory=$true)][string]$Path)
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){throw ('Expected JSON report was not created: '+$Path)}
    return ([System.IO.File]::ReadAllText($Path,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop)
}

function Test-OriginalDurableState {
    param([Parameter(Mandatory=$true)][string]$StageName)
    if($SkipBaselineChecks){
        # An intentionally absent baseline must never be compared to a fresh full inventory.
        # Preserve the independent, bounded config-hash safety check in this reduced mode.
        if(-not(Test-Path -LiteralPath $script:OriginalOpenClawConfig -PathType Leaf)){
            Add-CertResult -Status FAIL -Name $StageName -Detail 'Original OpenClaw config disappeared in skipped-baseline mode.'|Out-Null
            return $false
        }
        $configAfterHash=Get-UpgradeFileHash -Path $script:OriginalOpenClawConfig
        if($configAfterHash -cne $script:OriginalOpenClawConfigHashBefore){
            Add-CertResult -Status FAIL -Name $StageName -Detail ('Original OpenClaw config changed: before='+$script:OriginalOpenClawConfigHashBefore+' after='+$configAfterHash)|Out-Null
            return $false
        }
        Add-CertResult -Status SKIP -Name $StageName -Detail 'Full durable inventory checks explicitly skipped by -SkipBaselineChecks; original OpenClaw config hash unchanged.'|Out-Null
        return $true
    }
    $afterStreet=Get-UpgradeDurableInventory -Root $script:OriginalStreetHome -Scope street
    $afterOpenClaw=Get-UpgradeDurableInventory -Root $script:OriginalOpenClawState -Scope openclaw
    $streetCompare=Compare-UpgradeInventory -Before $script:OriginalStreetBefore -After $afterStreet
    $openClawCompare=Compare-UpgradeInventory -Before $script:OriginalOpenClawBefore -After $afterOpenClaw
    $configChanged=$false;$configDetail=''
    if(-not(Test-Path -LiteralPath $script:OriginalOpenClawConfig -PathType Leaf)){$configChanged=$true;$configDetail='OpenClaw config disappeared.'}
    else{
        $configAfterHash=Get-UpgradeFileHash -Path $script:OriginalOpenClawConfig
        if($configAfterHash -cne $script:OriginalOpenClawConfigHashBefore){$configChanged=$true;$configDetail=('OpenClaw config hash changed: before='+$script:OriginalOpenClawConfigHashBefore+' after='+$configAfterHash)}
    }
    if(-not $streetCompare.equal -or -not $openClawCompare.equal -or $configChanged){
        $details=@(@($streetCompare.differences)+@($openClawCompare.differences)+@($configDetail))|Where-Object{-not[string]::IsNullOrWhiteSpace([string]$_)}|Select-Object -First 20
        Add-CertResult -Status FAIL -Name 'Original durable state changed during certification' -Detail ($StageName+' :: '+($details -join ' | '))|Out-Null
        return $false
    }
    Add-CertResult -Status PASS -Name $StageName -Detail ('Street files='+$afterStreet.count+'; OpenClaw files='+$afterOpenClaw.count)|Out-Null
    return $true
}

function Complete-CertificationReport {
    $passCount=@($script:Results|Where-Object status -eq 'PASS').Count
    $warnCount=@($script:Results|Where-Object status -eq 'WARN').Count
    $failCount=@($script:Results|Where-Object status -eq 'FAIL').Count
    $skipCount=@($script:Results|Where-Object status -eq 'SKIP').Count
    $status=if($failCount -gt 0){'FAIL'}elseif($SkipLiveChecks){'PASS - OFFLINE REHEARSAL ONLY'}elseif($script:LiveModelTestsSkipped){'INCOMPLETE - LIVE MODEL TESTS SKIPPED'}elseif($warnCount -gt 0 -or $skipCount -gt 0){'PASS WITH CAUTION'}else{'PASS'}
    $report=[pscustomobject][ordered]@{
        schemaVersion=1
        releaseVersion=[string](Get-StreetAdvisoryReleaseProfile).Version
        coverageScope=$(if($SkipLiveChecks){'OFFLINE_REHEARSAL'}else{'UPGRADE_AND_OPTIONAL_LIVE'})
        testName='Street Advisory v20.7 to v25.9 upgrade certification'
        fromVersion='20.7'
        toVersion='25.9'
        generatedAt=(Get-Date).ToString('o')
        runId=$RunId
        status=$status
        passCount=$passCount
        warnCount=$warnCount
        failCount=$failCount
        skipCount=$skipCount
        liveModelTestsRun=[bool]$script:LiveModelTestsRun
        originalStreetHome=$script:OriginalStreetHome
        originalOpenClawState=$script:OriginalOpenClawState
        originalOpenClawConfig=$script:OriginalOpenClawConfig
        supportingReportRoot=$ReportRoot
        originalStreetAggregate=$(if($null -ne $script:OriginalStreetBefore){[string]$script:OriginalStreetBefore.aggregateSha256}else{''})
        originalOpenClawAggregate=$(if($null -ne $script:OriginalOpenClawBefore){[string]$script:OriginalOpenClawBefore.aggregateSha256}else{''})
        results=@($script:Results|ForEach-Object{$_})
    }
    Write-CertJson -Path $JsonReportPath -Object $report -Depth 32
    $lines=New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('STREET ADVISORY v20.7 -> v25.9 UPGRADE CERTIFICATION')
    $lines.Add(('='*76))
    $lines.Add('Status: '+$status)
    $lines.Add('Generated: '+[string]$report.generatedAt)
    $lines.Add('PASS='+$passCount+' WARN='+$warnCount+' FAIL='+$failCount+' SKIP='+$skipCount)
    $lines.Add('Live model tests run: '+[string]$script:LiveModelTestsRun)
    $lines.Add('')
    foreach($row in @($script:Results|ForEach-Object{$_})){$lines.Add('['+[string]$row.status+'] '+[string]$row.name+$(if(-not[string]::IsNullOrWhiteSpace([string]$row.detail)){' :: '+[string]$row.detail}else{''}))}
    $lines.Add('')
    $lines.Add('JSON report: '+$JsonReportPath)
    $lines.Add('Text report: '+$TextReportPath)
    $lines.Add('Supporting reports: '+$ReportRoot)
    Write-CertUtf8 -Path $TextReportPath -Text (($lines -join [Environment]::NewLine)+[Environment]::NewLine)
    Write-Host ''
    Write-Host ('='*76) -ForegroundColor Cyan
    Write-Host ('FINAL RESULT: '+$status) -ForegroundColor $(if($failCount -gt 0){'Red'}elseif($warnCount -gt 0 -or $script:LiveModelTestsSkipped){'Yellow'}else{'Green'})
    Write-Host ('PASS='+$passCount+' | WARN='+$warnCount+' | FAIL='+$failCount+' | SKIP='+$skipCount)
    Write-Host ('JSON: '+$JsonReportPath)
    Write-Host ('TEXT: '+$TextReportPath)
    Write-Host ('SUPPORTING REPORTS: '+$ReportRoot)
    Write-Host ('='*76) -ForegroundColor Cyan
    if($failCount -gt 0){return 1}
    if($script:LiveModelTestsSkipped -and -not $SkipLiveChecks){return 2}
    return 0
}

Write-Host ('='*88) -ForegroundColor Cyan
Write-Host 'STREET ADVISORY v20.7 -> v25.9 UPGRADE CERTIFICATION' -ForegroundColor Cyan
Write-Host ('='*88) -ForegroundColor Cyan
Write-Host 'This test treats your current shared Street/OpenClaw state as the v20.7-derived baseline.'
Write-Host 'Offline migration, learner replacement, portable export, sync, and Pi-bridge tests run only on TEMP clones.'
Write-Host 'The original durable state is hashed before/after. Live model tests are offered separately.'
Write-Host ''

# F144: block expensive full-state clones and exports before touching scratch.
$scratchDrive=[IO.Path]::GetPathRoot($ShortScratchBase).TrimEnd([char[]]@('\',':','/'))
$scratchVolume=Get-PSDrive -Name $scratchDrive -PSProvider FileSystem -ErrorAction Stop
$freeScratchGB=[math]::Round([double]$scratchVolume.Free/1GB,2)
$spaceReady=([double]$scratchVolume.Free -ge ([double]$MinimumScratchFreeGB*1GB))
$capacityStatus=if($spaceReady){'READY_TO_ATTEMPT'}else{'PENDING_INSUFFICIENT_DISK'}
$capacityMessage=('Scratch volume='+$scratchDrive+': free='+$freeScratchGB+' GB; conservative minimum='+$MinimumScratchFreeGB+' GB. This is a resource preflight, not a portable-export pass.')
if($ReadinessOnly -or -not $spaceReady){
    $capacityReport=[pscustomobject][ordered]@{
        schemaVersion=1
        kind='v25.9-F144-upgrade-capacity-preflight'
        status=$capacityStatus
        scratchDrive=$scratchDrive
        freeScratchGB=$freeScratchGB
        minimumScratchFreeGB=$MinimumScratchFreeGB
        sourceOriginalStateUntouched=$true
        scratchCreated=$false
        fullUpgradeCertified=$false
        checkedAt=(Get-Date).ToString('o')
        detail=$capacityMessage
    }
    Write-CertJson -Path $JsonReportPath -Object $capacityReport -Depth 8
    Write-Host ('[UPGRADE CAPACITY] '+$capacityStatus+' :: '+$capacityMessage) -ForegroundColor $(if($spaceReady){'Green'}else{'Yellow'})
    Write-Host ('Readiness report: '+$JsonReportPath)
    if(-not $spaceReady){exit 2}
    if($ReadinessOnly){exit 0}
}

$ExitCode=1
try{
    New-Item -ItemType Directory -Path $ReportRoot -Force|Out-Null
    New-Item -ItemType Directory -Path $ScratchRoot -Force|Out-Null
    $script:ScratchCreated=$true

    $required=@(
        'lib\ReleaseProfile.ps1','lib\AdaptiveContext.ps1','lib\PathCompat.ps1','lib\AtomicFiles.ps1','lib\HostAdapter.ps1','lib\ControllerLock.ps1',
        'lib\ArtifactRecord.ps1','lib\KnowledgeLifecycle.ps1','lib\KnowledgeTransfer.ps1','lib\PortableRuntime.ps1','lib\PortableSync.ps1',
        'lib\OpenClawConfigMutation.ps1','lib\OpenClawConfigCompatibility.ps1','lib\OpenClawMemory.ps1','lib\OpenClawAgentJson.ps1','lib\AgentContextProfile.ps1','lib\LearnerMigration.ps1',
        'lib\RemoteKnowledge.ps1','lib\RuntimeTelemetry.ps1','lib\DirectOllama.ps1','lib\RoleRunner.ps1',
        'tools\TEST-STREET-NATIVE.ps1','RUN-STREET-v21.0-CHANGES-RETEST.ps1','tools\EXPORT-STREET-PORTABLE-RUNTIME.ps1',
        'tools\VERIFY-STREET-PORTABLE.ps1','tools\street_knowledge_bridge.py','tools\ollama_store_subset.py','RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1',
        'RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1','CHECK-STREET-RUNTIME.ps1'
    )
    $missing=@($required|Where-Object{-not(Test-Path -LiteralPath (Join-Path $PackRoot $_) -PathType Leaf)})
    if($missing.Count -gt 0){throw ('Required v25.9 package files are missing: '+($missing -join ', '))}

    foreach($lib in @('ReleaseProfile','AdaptiveContext','PathCompat','AtomicFiles','HostAdapter','ControllerLock','ArtifactRecord','KnowledgeLifecycle','KnowledgeTransfer','PortableRuntime','PortableSync','OpenClawConfigMutation','OpenClawMemory','OpenClawAgentJson','AgentContextProfile','LearnerMigration','RemoteKnowledge','RuntimeTelemetry','DirectOllama','RoleRunner')){. (Join-Path $PackRoot ('lib\'+$lib+'.ps1'))}
    $release=Get-StreetAdvisoryReleaseProfile
    if($release.Version -ne '25.9'){throw ('This certification belongs to v25.9, but the folder reports '+[string]$release.Version+'.')}
    Add-CertResult -Status PASS -Name 'v25.9 package identity' -Detail ('release='+[string]$release.Version)|Out-Null

    $defaults=Get-StreetAdvisoryBaseReleaseProfile
    $timeBased=([int]$defaults.AdaptiveStandardContextTokens -eq 32000 -and [int]$defaults.AdaptiveExtendedContextTokens -eq 50000 -and [int]$defaults.PreferredContextTokens -eq 50000 -and [int]$defaults.LouisDeepAuditHours -eq 24 -and [int]$defaults.CaineDeepAuditHours -eq 72 -and [int]$defaults.DeepAuditFailureRetryHours -eq 6)
    if($timeBased){Add-CertResult -Status PASS -Name 'Adaptive 32K/50K and time-based review architecture retained' -Detail 'standard=32000; extended/certifiedMax=50000; Louis=24h; Caine=72h; failure retry=6h'|Out-Null}else{Add-CertResult -Status FAIL -Name 'Adaptive 32K/50K and time-based review architecture retained' -Detail 'Release defaults differ from certified 32000 / 50000 / 24h / 72h / 6h values.'|Out-Null}

    if(-not $SkipBaselineChecks){
    $nativeReport=Join-Path $ReportRoot 'native-v25.9.json'
    $nativeCode=Invoke-CertPowerShellFile -ScriptPath (Join-Path $PackRoot 'tools\TEST-STREET-NATIVE.ps1') -Arguments @('-NoPause','-ReportPath',$nativeReport)
    if($nativeCode -eq 0){Add-CertResult -Status PASS -Name 'Native v25.9 audit' -Detail 'TEST-STREET-NATIVE.ps1 returned 0.'|Out-Null}else{Add-CertResult -Status FAIL -Name 'Native v25.9 audit' -Detail ('exit='+$nativeCode)|Out-Null}

    $cumulativeCode=Invoke-CertPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-v21.0-CHANGES-RETEST.ps1') -Arguments @('-NoPause')
    if($cumulativeCode -eq 0){Add-CertResult -Status PASS -Name 'Cumulative v21 changes/errors retest' -Detail 'RUN-STREET-v21.0-CHANGES-RETEST.ps1 returned 0.'|Out-Null}else{Add-CertResult -Status FAIL -Name 'Cumulative v21 changes/errors retest' -Detail ('exit='+$cumulativeCode)|Out-Null}

    }
    $script:Python=Get-CertPython
    if($null -eq $script:Python){
        Add-CertResult -Status FAIL -Name 'Python 3.10+ prerequisite' -Detail 'Python 3.10+ is required for portability/Pi bridge certification.'|Out-Null
    }else{
        Add-CertResult -Status PASS -Name 'Python 3.10+ prerequisite' -Detail ([string]$script:Python.Path)|Out-Null
        if(-not $SkipBaselineChecks){
        foreach($testName in @('v20_8_learner_modularity_regressions.py','v20_9_portability_regressions.py','v21_stage3_regressions.py','v21_1_audit_regressions.py','test_knowledge_bridge.py','test_ollama_subset.py','test_release_regressions.py','test_upgrade_rehearsal.py')){
            $testPath=Join-Path (Join-Path $PackRoot 'tests') $testName
            $testCode=Invoke-CertPythonFile -Python $script:Python -ScriptPath $testPath
            if($testCode -eq 0){Add-CertResult -Status PASS -Name ('Source regression '+$testName) -Detail 'exit=0'|Out-Null}else{Add-CertResult -Status FAIL -Name ('Source regression '+$testName) -Detail ('exit='+$testCode)|Out-Null}
        }
        }
        $ollamaModelsRoot=if(-not[string]::IsNullOrWhiteSpace([string]$env:OLLAMA_MODELS)){[System.IO.Path]::GetFullPath([string]$env:OLLAMA_MODELS)}else{Join-Path (Join-Path (Get-StreetHostHomeDirectory) '.ollama') 'models'}
        if(Test-Path -LiteralPath $ollamaModelsRoot -PathType Container){
            $selectedModels=@(@([string]$release.OllamaRuntimeTag)|Select-Object -Unique)
            $modelPreviewArgs=@('--source',$ollamaModelsRoot,'--destination',(Join-Path $ScratchRoot 'model-preview-unused'),'--preview')
            foreach($selectedModel in $selectedModels){$modelPreviewArgs+=@('--model',$selectedModel)}
            $modelPreview=Invoke-CertPythonFile -Python $script:Python -ScriptPath (Join-Path $PackRoot 'tools\ollama_store_subset.py') -Arguments $modelPreviewArgs -CaptureOutput
            if($modelPreview.ExitCode -eq 0){
                try{
                    $modelPreviewJson=$modelPreview.Output|ConvertFrom-Json -ErrorAction Stop
                    Add-CertResult -Status PASS -Name 'Real active-model portable closure preview' -Detail ('models='+(@($modelPreviewJson.selectedModels)-join ',')+'; manifests='+[string]$modelPreviewJson.manifestCount+'; blobs='+[string]$modelPreviewJson.blobCount+'; referenced bytes='+[string]$modelPreviewJson.bytes)|Out-Null
                }catch{Add-CertResult -Status FAIL -Name 'Real active-model portable closure preview' -Detail ('Preview output was not valid JSON: '+$modelPreview.Output)|Out-Null}
            }else{
                $previewOutput=[string]$modelPreview.Output
                if($previewOutput -match '(?i)manifest missing or oversized|model store|upgrade in progress|could not connect|not found|missing referenced model blob'){
                    Add-CertResult -Status WARN -Name 'Real active-model portable closure preview' -Detail ('Model store unavailable or selected alias not pulled on this host; portable closure not proven here: '+$previewOutput)|Out-Null
                }else{Add-CertResult -Status FAIL -Name 'Real active-model portable closure preview' -Detail $previewOutput|Out-Null}
            }
        }else{Add-CertResult -Status WARN -Name 'Real active-model portable closure preview' -Detail ('Ollama model store not found on this host; portable closure not proven here: '+$ollamaModelsRoot)|Out-Null}
    }

    $script:OriginalStreetHome=Get-StreetAdvisoryHome
    $script:OriginalOpenClawState=Get-StreetOpenClawStateDirForRead
    $script:OriginalOpenClawConfig=Get-StreetOpenClawConfigPathForRead
    Assert-CertCondition (Test-Path -LiteralPath $script:OriginalStreetHome -PathType Container) ('Street data home does not exist: '+$script:OriginalStreetHome)
    Assert-CertCondition (Test-Path -LiteralPath $script:OriginalOpenClawState -PathType Container) ('OpenClaw state does not exist: '+$script:OriginalOpenClawState)
    Assert-CertCondition (Test-Path -LiteralPath $script:OriginalOpenClawConfig -PathType Leaf) ('OpenClaw config does not exist: '+$script:OriginalOpenClawConfig)
    [void](Assert-StreetNoReparsePointAncestors -Path $script:OriginalOpenClawConfig -Description 'upgrade-certification original OpenClaw config')
    $script:OriginalOpenClawConfigHashBefore=Get-UpgradeFileHash -Path $script:OriginalOpenClawConfig
    $owner=Get-StreetWorkflowLockOwner
    if($null -ne $owner){throw ('Close Street Advisory before upgrade certification. Active workflow owner PID='+[string]$owner.pid+' mode='+[string]$owner.mode+'.')}
    Add-CertResult -Status PASS -Name 'Real v20.7-derived baseline is idle' -Detail ('Street='+$script:OriginalStreetHome+'; OpenClaw='+$script:OriginalOpenClawState)|Out-Null

    if($SkipBaselineChecks){
        $script:OriginalStreetBefore=$null
        $script:OriginalOpenClawBefore=$null
        Add-CertResult -Status SKIP -Name 'Captured read-only durable v20.7-derived baseline' -Detail 'Skipped by -SkipBaselineChecks; upgrade rehearsal still runs entirely on TEMP clones.'|Out-Null
    }else{
        $script:OriginalStreetBefore=Get-UpgradeDurableInventory -Root $script:OriginalStreetHome -Scope street
        $script:OriginalOpenClawBefore=Get-UpgradeDurableInventory -Root $script:OriginalOpenClawState -Scope openclaw
        Add-CertResult -Status PASS -Name 'Captured read-only durable v20.7-derived baseline' -Detail ('Street files='+$script:OriginalStreetBefore.count+'; OpenClaw files='+$script:OriginalOpenClawBefore.count)|Out-Null
    }

    # Keep certification clone roots deliberately tiny. Real durable relative paths can
    # already consume most of the classic 259-character Windows file budget; verbose
    # rehearsal-only directory names previously added ~40 avoidable characters and could
    # make an otherwise valid source tree fail only inside certification.
    $CloneLocalAppData=Join-Path $ScratchRoot 'L'
    $CloneStreet=Join-Path $CloneLocalAppData 'S'
    $CloneOpenClaw=Join-Path $ScratchRoot 'O'
    $CloneConfig=Join-Path $CloneOpenClaw 'openclaw.json'
    $CloneRuntime=Join-Path $ScratchRoot 'R'
    $PortableRoot=Join-Path $ScratchRoot 'P'
    Clone-UpgradeDurableTree -Source $script:OriginalStreetHome -Destination $CloneStreet -Scope street
    Clone-UpgradeDurableTree -Source $script:OriginalOpenClawState -Destination $CloneOpenClaw -Scope openclaw
    if([System.IO.Path]::GetFullPath($script:OriginalOpenClawConfig) -cne [System.IO.Path]::GetFullPath((Join-Path $script:OriginalOpenClawState 'openclaw.json'))){Copy-Item -LiteralPath $script:OriginalOpenClawConfig -Destination $CloneConfig -Force}
    Assert-CertCondition (Test-Path -LiteralPath $CloneConfig -PathType Leaf) 'Cloned OpenClaw config is missing.'
    [void](Rebase-StreetPortableSyncTreeForDestination -Root $CloneStreet -SourceRoot $script:OriginalStreetHome -DestinationRoot $CloneStreet -Scope street -ShowProgress)
    [void](Rebase-StreetPortableSyncTreeForDestination -Root $CloneOpenClaw -SourceRoot $script:OriginalOpenClawState -DestinationRoot $CloneOpenClaw -Scope openclaw -ShowProgress)
    $cloneConfigObject=[System.IO.File]::ReadAllText($CloneConfig,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    $cloneConfigObject=Update-StreetPortableOpenClawConfigPaths -Config $cloneConfigObject -SourceStateRoot $script:OriginalOpenClawState -PortableStateRoot $CloneOpenClaw
    $packagePortableRoot=Split-Path -Parent $script:OriginalOpenClawState
    $locationPath=Join-Path $packagePortableRoot 'StreetAdvisoryData\config\portable-location.json'
    if(Test-Path -LiteralPath $locationPath -PathType Leaf){
        $portableLocation=[System.IO.File]::ReadAllText($locationPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
        foreach($priorRoot in @($portableLocation.priorRoots)){
            if([string]::IsNullOrWhiteSpace([string]$priorRoot)){continue}
            $cloneConfigObject=Update-StreetPortableOpenClawConfigPaths -Config $cloneConfigObject -SourceStateRoot (Join-Path ([string]$priorRoot) 'OpenClawState') -PortableStateRoot $CloneOpenClaw -SourceStreetRoot (Join-Path ([string]$priorRoot) 'StreetAdvisoryData') -PortableStreetRoot $CloneStreet
        }
    }
    Write-CertJson -Path $CloneConfig -Object $cloneConfigObject -Depth 64
    Add-CertResult -Status PASS -Name 'Cloned v20.7-derived StreetAdvisoryData and OpenClawState' -Detail 'Sensitive clone exists only under the generated TEMP scratch root.'|Out-Null

    $envNames=@('STREET_ADVISORY_HOME','LOCALAPPDATA','OPENCLAW_STATE_DIR','OPENCLAW_CONFIG_PATH','STREET_ADVISORY_RUNTIME_ROOT')
    $savedEnv=Save-UpgradeEnvironment -Names $envNames
    try{
        Set-CloneEnvironment -CloneStreet $CloneStreet -CloneLocalAppData $CloneLocalAppData -CloneOpenClaw $CloneOpenClaw -CloneConfig $CloneConfig -RuntimeRoot $CloneRuntime
        $cloneLearner=Get-StreetAdvisoryLearnerProfile
        $cloneRelease=Get-StreetAdvisoryReleaseProfile
        $cloneModel=Get-StreetAdvisoryActiveModelProfile
        $cloneIds=@([string]$cloneLearner.AgentId,'louis','caine')
        $normalConfig=Read-StreetOpenClawConfigObject -Path $CloneConfig
        [void](Set-StreetOpenClawModelRoute -Config $normalConfig -OllamaModel ([string]$cloneRelease.OllamaRuntimeTag) -ProviderModel ([string]$cloneRelease.CertificationProviderModel) -AgentIds $cloneIds -ContextTokens 50000 -ThinkingDefault ([string]$cloneRelease.ModelThinkingDefault) -KeepAlive ([string]$cloneRelease.ModelKeepAlive))
        Write-CertUtf8 -Path $CloneConfig -Text (ConvertTo-StreetOpenClawConfigJson -Config $normalConfig)
        $routeCheck=Test-StreetConfigModelRoute -Config (Read-StreetOpenClawConfigObject -Path $CloneConfig) -ExpectedProviderModel ([string]$cloneRelease.CertificationProviderModel) -AgentIds $cloneIds -ExpectedContextTokens 50000 -ExpectedThinkingDefault ([string]$cloneRelease.ModelThinkingDefault)
        Assert-CertCondition ([bool]$routeCheck.Success) ('v25.9 could not normalize the cloned v20.7-derived OpenClaw route: '+(@($routeCheck.Errors)-join ' | '))
        Add-CertResult -Status PASS -Name 'v20.7-derived clone normalizes to v25.9 model policy' -Detail ('provider='+[string]$cloneRelease.CertificationProviderModel+'; context=50000')|Out-Null

        $learnerProfilePath=Join-Path $CloneStreet 'config\learner-profile.json'
        Assert-CertCondition (Test-Path -LiteralPath $learnerProfilePath -PathType Leaf) 'Cloned learner profile was not initialized.'
        $configBeforeBytes=[System.IO.File]::ReadAllBytes($CloneConfig)
        $profileBeforeBytes=[System.IO.File]::ReadAllBytes($learnerProfilePath)
        $configBeforeHash=Get-UpgradeFileHash -Path $CloneConfig
        $profileBeforeHash=Get-UpgradeFileHash -Path $learnerProfilePath
        $modelProfilePath=[string]$cloneModel.ConfigPath
        $modelBeforeHash=if(-not[string]::IsNullOrWhiteSpace($modelProfilePath) -and (Test-Path -LiteralPath $modelProfilePath -PathType Leaf)){Get-UpgradeFileHash -Path $modelProfilePath}else{''}
        $beforeConfig=Read-StreetOpenClawConfigObject -Path $CloneConfig
        $louisBefore=Get-UpgradeAgentRecordJson -Config $beforeConfig -AgentId 'louis'
        $caineBefore=Get-UpgradeAgentRecordJson -Config $beforeConfig -AgentId 'caine'
        $legacyStateRoot=Get-StreetAdvisoryLearnerScopedStateRoot -LearnerProfile $cloneLearner -BasePath $CloneLocalAppData
        $legacyKnowledgePath=Join-Path $legacyStateRoot 'learning\knowledge'
        $legacyKnowledgeBefore=if(Test-Path -LiteralPath $legacyKnowledgePath -PathType Container){Get-UpgradeDurableInventory -Root $legacyKnowledgePath -Scope street}else{$null}

        $plan=New-StreetAdvisoryLearnerMigrationPlan -CandidateAgentId 'test-learner-v253-cert' -CandidateDisplayName 'Test Learner v25.9 Certification' -CandidateChatPersonality 'Temporary isolated certification learner. Do not inherit prior learner knowledge.' -StateBase $CloneLocalAppData -ConfigPath $CloneConfig -LearnerProfilePath $learnerProfilePath -TransactionId ('v253-cert-'+[Guid]::NewGuid().ToString('N').Substring(0,12))
        Assert-CertCondition ([bool]$plan.FreshState) 'Replacement learner state namespace was not fresh.'
        Assert-CertCondition ([bool]$plan.FreshDrop) 'Replacement learner document drop was not fresh.'
        Assert-CertCondition ([System.IO.Path]::GetFullPath([string]$plan.CandidateStateRoot) -cne [System.IO.Path]::GetFullPath($legacyStateRoot)) 'Replacement learner resolved to the original Street state root.'
        New-Item -ItemType Directory -Path ([string]$plan.CandidateWorkspace) -Force|Out-Null
        New-Item -ItemType Directory -Path ([string]$plan.CandidateStateRoot) -Force|Out-Null
        New-Item -ItemType Directory -Path ([string]$plan.CandidateDropPath) -Force|Out-Null
        Write-CertUtf8 -Path $CloneConfig -Text ([string]$plan.CandidateConfigJson)
        Write-CertUtf8 -Path $learnerProfilePath -Text ([string]$plan.CandidateProfileJson)
        Write-CertUtf8 -Path (Join-Path ([string]$plan.CandidateStateRoot) 'certification-state.txt') -Text 'isolated replacement learner state'
        Write-CertUtf8 -Path (Join-Path ([string]$plan.CandidateDropPath) 'certification-drop.txt') -Text 'isolated replacement learner drop'
        $candidateLearner=Get-StreetAdvisoryLearnerProfile
        Assert-CertCondition ([string]$candidateLearner.AgentId -eq 'test-learner-v253-cert') 'Candidate learner did not become authoritative inside the isolated rehearsal.'
        Add-CertResult -Status PASS -Name 'Learner replacement rehearsal activates Test Learner on clone' -Detail ([string]$candidateLearner.AgentId)|Out-Null

        $candidateConfig=Read-StreetOpenClawConfigObject -Path $CloneConfig
        $louisAfter=Get-UpgradeAgentRecordJson -Config $candidateConfig -AgentId 'louis'
        $caineAfter=Get-UpgradeAgentRecordJson -Config $candidateConfig -AgentId 'caine'
        if($louisAfter -ceq $louisBefore -and $caineAfter -ceq $caineBefore){Add-CertResult -Status PASS -Name 'Louis/Caine unchanged during learner replacement rehearsal' -Detail 'Reviewer and manager records are byte-equivalent after JSON normalization.'|Out-Null}else{Add-CertResult -Status FAIL -Name 'Louis/Caine unchanged during learner replacement rehearsal' -Detail 'Louis or Caine configuration changed during replacement.'|Out-Null}

        $candidateIds=@('test-learner-v253-cert','louis','caine')
        $candidateRoute=Test-StreetConfigModelRoute -Config $candidateConfig -ExpectedProviderModel ([string]$cloneRelease.CertificationProviderModel) -AgentIds $candidateIds -ExpectedContextTokens 50000 -ExpectedThinkingDefault ([string]$cloneRelease.ModelThinkingDefault)
        $modelAfterHash=if(-not[string]::IsNullOrWhiteSpace($modelProfilePath) -and (Test-Path -LiteralPath $modelProfilePath -PathType Leaf)){Get-UpgradeFileHash -Path $modelProfilePath}else{''}
        if([bool]$candidateRoute.Success -and $modelAfterHash -ceq $modelBeforeHash){Add-CertResult -Status PASS -Name 'Model route unchanged by learner replacement rehearsal' -Detail ('provider='+[string]$cloneRelease.CertificationProviderModel+'; context=50000')|Out-Null}else{Add-CertResult -Status FAIL -Name 'Model route unchanged by learner replacement rehearsal' -Detail ((@($candidateRoute.Errors)-join ' | ')+' modelProfileBefore='+$modelBeforeHash+' after='+$modelAfterHash)|Out-Null}

        $isolationOk=(Test-Path -LiteralPath ([string]$plan.CandidateStateRoot) -PathType Container) -and ([string]$plan.KnowledgePolicy -eq 'FRESH')
        if($null -ne $legacyKnowledgeBefore){$legacyKnowledgeAfter=Get-UpgradeDurableInventory -Root $legacyKnowledgePath -Scope street;$isolationOk=($isolationOk -and [string]$legacyKnowledgeBefore.aggregateSha256 -ceq [string]$legacyKnowledgeAfter.aggregateSha256)}
        if($isolationOk){Add-CertResult -Status PASS -Name 'Replacement learner starts with isolated knowledge namespace' -Detail ([string]$plan.CandidateStateRoot)|Out-Null}else{Add-CertResult -Status FAIL -Name 'Replacement learner starts with isolated knowledge namespace' -Detail 'Legacy learner knowledge changed or candidate scope was not fresh.'|Out-Null}

        [System.IO.File]::WriteAllBytes($CloneConfig,$configBeforeBytes)
        [System.IO.File]::WriteAllBytes($learnerProfilePath,$profileBeforeBytes)
        $rollbackLearner=Get-StreetAdvisoryLearnerProfile
        $rollbackOk=((Get-UpgradeFileHash -Path $CloneConfig) -ceq $configBeforeHash -and (Get-UpgradeFileHash -Path $learnerProfilePath) -ceq $profileBeforeHash -and [string]$rollbackLearner.AgentId -eq [string]$cloneLearner.AgentId)
        if($rollbackOk){Add-CertResult -Status PASS -Name 'Learner rollback restores exact config/profile bytes' -Detail ('learner='+[string]$rollbackLearner.AgentId)|Out-Null}else{Add-CertResult -Status FAIL -Name 'Learner rollback restores exact config/profile bytes' -Detail 'Exact baseline hashes or original learner identity were not restored.'|Out-Null}

        $exportStdout=Join-Path $ScratchRoot 'portable-export.stdout.txt';$exportStderr=Join-Path $ScratchRoot 'portable-export.stderr.txt'
        $exportArgs=@('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $PackRoot 'tools\EXPORT-STREET-PORTABLE-RUNTIME.ps1'),'-Destination',$PortableRoot,'-IncludeOpenClawState','-AcknowledgeSensitiveState')
        & powershell.exe @exportArgs 1> $exportStdout 2> $exportStderr
        $exportCode=[int]$LASTEXITCODE
        $stdoutText=if(Test-Path -LiteralPath $exportStdout -PathType Leaf){[IO.File]::ReadAllText($exportStdout,[Text.Encoding]::UTF8)}else{''}
        $stderrText=if(Test-Path -LiteralPath $exportStderr -PathType Leaf){[IO.File]::ReadAllText($exportStderr,[Text.Encoding]::UTF8)}else{''}
        $stdoutTail=if($stdoutText.Length -gt 4000){$stdoutText.Substring($stdoutText.Length-4000)}else{$stdoutText}
        $stderrTail=if($stderrText.Length -gt 4000){$stderrText.Substring($stderrText.Length-4000)}else{$stderrText}
        if($exportCode -eq 0 -and (Test-Path -LiteralPath $PortableRoot -PathType Container)){Add-CertResult -Status PASS -Name 'Portable export from v20.7-derived clone' -Detail $PortableRoot|Out-Null}else{throw ('Portable export from isolated clone failed with exit '+$exportCode+'. stdoutTail='+$stdoutTail.Trim()+' | stderrTail='+$stderrTail.Trim())}
        $verifyCode=Invoke-CertPowerShellFile -ScriptPath (Join-Path $PackRoot 'tools\VERIFY-STREET-PORTABLE.ps1') -Arguments @('-Root',$PortableRoot,'-NoPause')
        if($verifyCode -eq 0){Add-CertResult -Status PASS -Name 'Portable verifier accepts v20.7-derived export' -Detail 'integrity manifest and OpenClaw payload validated'|Out-Null}else{Add-CertResult -Status FAIL -Name 'Portable verifier accepts v20.7-derived export' -Detail ('exit='+$verifyCode)|Out-Null}

        $pStreet=Join-Path $PortableRoot 'StreetAdvisoryData'
        $pOpenClaw=Join-Path $PortableRoot 'OpenClawState'
        $hostOnly=Join-Path $CloneStreet 'cert-host-only.txt'
        Write-CertUtf8 -Path $hostOnly -Text 'host-only-v1'
        $sync1=Invoke-StreetPortableBidirectionalSync -PortableRoot $PortableRoot -HostStreetRoot $CloneStreet -HostOpenClawRoot $CloneOpenClaw -SkipKnowledgeMerge
        $hostOnlyOk=(Test-Path -LiteralPath (Join-Path $pStreet 'cert-host-only.txt') -PathType Leaf) -and [System.IO.File]::ReadAllText((Join-Path $pStreet 'cert-host-only.txt'),[System.Text.Encoding]::UTF8) -ceq 'host-only-v1' -and [int]$sync1.Conflicts -eq 0
        if($hostOnlyOk){Add-CertResult -Status PASS -Name 'host-only change synchronizes to portable' -Detail 'isolated clone only'|Out-Null}else{Add-CertResult -Status FAIL -Name 'host-only change synchronizes to portable' -Detail 'Expected portable copy was not produced cleanly.'|Out-Null}

        Write-CertUtf8 -Path (Join-Path $pStreet 'cert-portable-only.txt') -Text 'portable-only-v1'
        $sync2=Invoke-StreetPortableBidirectionalSync -PortableRoot $PortableRoot -HostStreetRoot $CloneStreet -HostOpenClawRoot $CloneOpenClaw -SkipKnowledgeMerge
        $portableOnlyOk=(Test-Path -LiteralPath (Join-Path $CloneStreet 'cert-portable-only.txt') -PathType Leaf) -and [System.IO.File]::ReadAllText((Join-Path $CloneStreet 'cert-portable-only.txt'),[System.Text.Encoding]::UTF8) -ceq 'portable-only-v1' -and [int]$sync2.Conflicts -eq 0
        if($portableOnlyOk){Add-CertResult -Status PASS -Name 'portable-only change synchronizes to host' -Detail 'isolated clone only'|Out-Null}else{Add-CertResult -Status FAIL -Name 'portable-only change synchronizes to host' -Detail 'Expected host-clone copy was not produced cleanly.'|Out-Null}

        $conflictHost=Join-Path $CloneStreet 'cert-conflict.txt';$conflictPortable=Join-Path $pStreet 'cert-conflict.txt'
        Write-CertUtf8 -Path $conflictHost -Text 'conflict-base'
        [void](Invoke-StreetPortableBidirectionalSync -PortableRoot $PortableRoot -HostStreetRoot $CloneStreet -HostOpenClawRoot $CloneOpenClaw -SkipKnowledgeMerge)
        Write-CertUtf8 -Path $conflictHost -Text 'conflict-host'
        Write-CertUtf8 -Path $conflictPortable -Text 'conflict-portable'
        $sync3=Invoke-StreetPortableBidirectionalSync -PortableRoot $PortableRoot -HostStreetRoot $CloneStreet -HostOpenClawRoot $CloneOpenClaw -SkipKnowledgeMerge
        $conflictOk=([int]$sync3.Conflicts -ge 1 -and [System.IO.File]::ReadAllText($conflictHost,[System.Text.Encoding]::UTF8) -ceq 'conflict-host' -and [System.IO.File]::ReadAllText($conflictPortable,[System.Text.Encoding]::UTF8) -ceq 'conflict-portable' -and (Test-Path -LiteralPath ([string]$sync3.ConflictRoot) -PathType Container))
        if($conflictOk){Add-CertResult -Status PASS -Name 'bilateral edit is preserved as conflict' -Detail ([string]$sync3.ConflictRoot)|Out-Null}else{Add-CertResult -Status FAIL -Name 'bilateral edit is preserved as conflict' -Detail 'One side was overwritten or conflict evidence was missing.'|Out-Null}
        Write-CertUtf8 -Path $conflictPortable -Text 'conflict-host'
        [void](Invoke-StreetPortableBidirectionalSync -PortableRoot $PortableRoot -HostStreetRoot $CloneStreet -HostOpenClawRoot $CloneOpenClaw -SkipKnowledgeMerge)

        $restoreHost=Join-Path $CloneStreet 'cert-restore.txt';$restorePortable=Join-Path $pStreet 'cert-restore.txt'
        Write-CertUtf8 -Path $restoreHost -Text 'restore-me'
        [void](Invoke-StreetPortableBidirectionalSync -PortableRoot $PortableRoot -HostStreetRoot $CloneStreet -HostOpenClawRoot $CloneOpenClaw -SkipKnowledgeMerge)
        Remove-Item -LiteralPath $restorePortable -Force
        $sync4=Invoke-StreetPortableBidirectionalSync -PortableRoot $PortableRoot -HostStreetRoot $CloneStreet -HostOpenClawRoot $CloneOpenClaw -SkipKnowledgeMerge
        $restoreOk=(Test-Path -LiteralPath $restorePortable -PathType Leaf) -and [System.IO.File]::ReadAllText($restorePortable,[System.Text.Encoding]::UTF8) -ceq 'restore-me'
        if($restoreOk){Add-CertResult -Status PASS -Name 'missing-side file is restored instead of deleted' -Detail ('conflicts='+[string]$sync4.Conflicts)|Out-Null}else{Add-CertResult -Status FAIL -Name 'missing-side file is restored instead of deleted' -Detail 'The surviving file did not restore the missing side.'|Out-Null}

        try{
            $knowledgeSync=Invoke-StreetPortableBidirectionalSync -PortableRoot $PortableRoot -HostStreetRoot $CloneStreet -HostOpenClawRoot $CloneOpenClaw
            if($null -ne $knowledgeSync.Knowledge -and [bool]$knowledgeSync.Knowledge.Success){
                Add-CertResult -Status PASS -Name 'Accepted knowledge uses dedicated merge path' -Detail ([string]$knowledgeSync.Knowledge.Detail)|Out-Null
            }else{
                $knowledgeDetail=if($null -eq $knowledgeSync.Knowledge){'Sync result did not expose a Knowledge status object.'}elseif($null -ne $knowledgeSync.Knowledge.PSObject.Properties['Detail'] -and -not [string]::IsNullOrWhiteSpace([string]$knowledgeSync.Knowledge.Detail)){[string]$knowledgeSync.Knowledge.Detail}else{'Knowledge status was present but did not report Success=True.'}
                if($null -ne $knowledgeSync.Knowledge -and $null -ne $knowledgeSync.Knowledge.PSObject.Properties['Skipped']){$knowledgeDetail+=' skipped='+[string][bool]$knowledgeSync.Knowledge.Skipped}
                if($null -ne $knowledgeSync.Knowledge -and $null -ne $knowledgeSync.Knowledge.PSObject.Properties['EvolutionConflicts']){$knowledgeDetail+=' evolutionConflicts='+[string][int]$knowledgeSync.Knowledge.EvolutionConflicts}
                Add-CertResult -Status WARN -Name 'Accepted knowledge uses dedicated merge path' -Detail $knowledgeDetail|Out-Null
            }
        }catch{Add-CertResult -Status FAIL -Name 'Accepted knowledge uses dedicated merge path' -Detail $_.Exception.Message|Out-Null}

        $relocatedPortable=Join-Path $ScratchRoot 'Q'
        Move-Item -LiteralPath $PortableRoot -Destination $relocatedPortable -Force
        $relocationManifestPath=Join-Path $relocatedPortable 'portable-runtime.json'
        Assert-CertCondition (Test-Path -LiteralPath $relocationManifestPath -PathType Leaf) 'Relocated portable manifest is missing.'
        $relocationManifest=[System.IO.File]::ReadAllText($relocationManifestPath,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
        Update-StreetPortableLocation -PortableRoot $relocatedPortable -Manifest $relocationManifest
        $relocationVerifyCode=Invoke-CertPowerShellFile -ScriptPath (Join-Path $PackRoot 'tools\VERIFY-STREET-PORTABLE.ps1') -Arguments @('-Root',$relocatedPortable,'-NoPause')
        if($relocationVerifyCode -eq 0){Add-CertResult -Status PASS -Name 'Relocated v20.7-derived portable export' -Detail 'Portable root moved, mutable paths rebased, and integrity revalidated.'|Out-Null}else{Add-CertResult -Status FAIL -Name 'Relocated v20.7-derived portable export' -Detail ('verifier exit='+$relocationVerifyCode)|Out-Null}
        $PortableRoot=$relocatedPortable

        if($null -ne $script:Python){
            $bridgeRoot=Join-Path $ScratchRoot 'B'
            $bridgeWorkspace=Join-Path $bridgeRoot 'workspace';$bridgeInbox=Join-Path $bridgeRoot 'inbox'
            $bridgeOutbox=Join-Path $bridgeWorkspace 'street-advisory-outbox'
            New-Item -ItemType Directory -Path $bridgeOutbox -Force|Out-Null
            New-Item -ItemType Directory -Path $bridgeInbox -Force|Out-Null
            Write-CertUtf8 -Path (Join-Path $bridgeOutbox 'pi-fixture-note.md') -Text "# Pi fixture note`nSynthetic unreviewed research for upgrade certification only.`n"
            $remoteConfig=Join-Path $bridgeWorkspace 'openclaw.json'
            Write-CertJson -Path $remoteConfig -Object ([pscustomobject]@{provider='chatgpt';secret='stay-local';agent='remote-fixture'}) -Depth 8
            $remoteConfigBefore=Get-UpgradeFileHash -Path $remoteConfig
            $snapshot=Get-StreetRemoteReferenceSnapshot -LearnerProfile (Get-StreetAdvisoryLearnerProfile) -HomeRoot $CloneStreet
            $snapshotPath=Join-Path $bridgeRoot 'snapshot.md';Write-CertUtf8 -Path $snapshotPath -Text ([string]$snapshot.Text)
            $bridgeConfigPath=Join-Path $bridgeRoot 'bridge.json'
            Write-CertJson -Path $bridgeConfigPath -Object ([pscustomobject][ordered]@{schemaVersion=1;transport='local';peerId='pi-cert';workspace=$bridgeWorkspace;inbox=$bridgeInbox}) -Depth 8
            $preview=Invoke-CertPythonFile -Python $script:Python -ScriptPath (Join-Path $PackRoot 'tools\street_knowledge_bridge.py') -Arguments @('--config',$bridgeConfigPath,'--snapshot',$snapshotPath) -CaptureOutput
            Assert-CertCondition ($preview.ExitCode -eq 0) ('Pi bridge preview failed: '+$preview.Output)
            Assert-CertCondition (@(Get-ChildItem -LiteralPath $bridgeInbox -Force -ErrorAction SilentlyContinue).Count -eq 0) 'Pi bridge preview wrote inbound material unexpectedly.'
            $apply=Invoke-CertPythonFile -Python $script:Python -ScriptPath (Join-Path $PackRoot 'tools\street_knowledge_bridge.py') -Arguments @('--config',$bridgeConfigPath,'--snapshot',$snapshotPath,'--apply') -CaptureOutput
            Assert-CertCondition ($apply.ExitCode -eq 0) ('Pi bridge apply fixture failed: '+$apply.Output)
            $metadataFiles=@(Get-ChildItem -LiteralPath $bridgeInbox -Filter '*.json' -File -Force -ErrorAction Stop)
            Assert-CertCondition ($metadataFiles.Count -ge 1) 'Pi bridge did not create inbound metadata.'
            $unreviewed=$false
            foreach($metaFile in $metadataFiles){$meta=[System.IO.File]::ReadAllText($metaFile.FullName,[System.Text.Encoding]::UTF8)|ConvertFrom-Json;if([string]$meta.status -eq 'unreviewed' -and [string]$meta.promotion -match 'independent evidence review'){$unreviewed=$true}}
            Assert-CertCondition $unreviewed 'Inbound Pi fixture material was not marked unreviewed with independent-review promotion policy.'
            Assert-CertCondition ((Get-UpgradeFileHash -Path $remoteConfig) -ceq $remoteConfigBefore) 'Pi bridge changed remote provider/configuration fixture.'
            Add-CertResult -Status PASS -Name 'Pi bridge local fixture' -Detail 'Preview is write-free; apply transfers snapshot and leaves inbound note unreviewed; remote config unchanged.'|Out-Null
        }else{Add-CertResult -Status SKIP -Name 'Pi bridge local fixture' -Detail 'Python 3.10+ unavailable.'|Out-Null}
    }finally{
        Restore-UpgradeEnvironment -Saved $savedEnv
    }

    [void](Test-OriginalDurableState -StageName 'Original state unchanged after rehearsal')

    $configuredPiBridge=Join-Path $script:OriginalStreetHome 'config\pi-knowledge-bridge.json'
    if($null -ne $script:Python -and (Test-Path -LiteralPath $configuredPiBridge -PathType Leaf)){
        try{
            $piBridgeConfig=[System.IO.File]::ReadAllText($configuredPiBridge,[System.Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
            if([string]$piBridgeConfig.transport -eq 'ssh'){
                $piAnswer=if($NonInteractive){if($IncludePiPreview){'y'}else{'n'}}else{Read-Host 'RUN REAL PI BRIDGE PREVIEW? Sends your reference snapshot without applying it. [y/N]'}
                $runPiPreview=([string]$piAnswer -match '^(?i)y(?:es)?$')
                if($runPiPreview){
                    $originalLearnerConfig=Join-Path $script:OriginalStreetHome 'config\learner-profile.json'
                    $originalLearner=if(Test-Path -LiteralPath $originalLearnerConfig -PathType Leaf){Get-StreetAdvisoryLearnerProfile -ConfigPath $originalLearnerConfig}else{Get-StreetAdvisoryLearnerDefaultProfile}
                    $realSnapshot=Get-StreetRemoteReferenceSnapshot -LearnerProfile $originalLearner -HomeRoot $script:OriginalStreetHome
                    $realSnapshotPath=Join-Path $ScratchRoot 'configured-pi-preview-snapshot.md'
                    Write-CertUtf8 -Path $realSnapshotPath -Text ([string]$realSnapshot.Text)
                    $realPiPreview=Invoke-CertPythonFile -Python $script:Python -ScriptPath (Join-Path $PackRoot 'tools\street_knowledge_bridge.py') -Arguments @('--config',$configuredPiBridge,'--snapshot',$realSnapshotPath) -CaptureOutput
                    if($realPiPreview.ExitCode -eq 0){Add-CertResult -Status PASS -Name 'Configured real Pi bridge preview' -Detail ('SSH preview succeeded; eligible capsules='+[string]$realSnapshot.Included+'; no apply requested.')|Out-Null}else{Add-CertResult -Status FAIL -Name 'Configured real Pi bridge preview' -Detail $realPiPreview.Output|Out-Null}
                }else{Add-CertResult -Status SKIP -Name 'Configured real Pi bridge preview' -Detail 'Operator skipped the write-free SSH preview.'|Out-Null}
            }else{Add-CertResult -Status SKIP -Name 'Configured real Pi bridge preview' -Detail ('pi-knowledge-bridge.json exists but transport is '+[string]$piBridgeConfig.transport+', not ssh.')|Out-Null}
        }catch{Add-CertResult -Status FAIL -Name 'Configured real Pi bridge preview' -Detail $_.Exception.Message|Out-Null}
    }else{Add-CertResult -Status SKIP -Name 'Configured real Pi bridge preview' -Detail 'No SSH pi-knowledge-bridge.json is configured yet, or Python 3.10+ is unavailable.'|Out-Null}

    [void](Test-OriginalDurableState -StageName 'Original state unchanged after Pi preview')

    $liveAnswer=if($SkipLiveChecks -or $NonInteractive){'n'}else{Read-Host 'RUN LIVE MODEL TESTS now? Calls your real Ollama/OpenClaw without promoting knowledge. [Y/n]'}
    $runLive=([string]::IsNullOrWhiteSpace($liveAnswer) -or [string]$liveAnswer -match '^(?i)y(?:es)?$')
    if(-not $runLive){
        $script:LiveModelTestsSkipped=$true
        Add-CertResult -Status SKIP -Name 'RUN LIVE MODEL TESTS' -Detail 'Operator skipped live Ollama/OpenClaw certification.'|Out-Null
    }else{
        $script:LiveModelTestsRun=$true
        $runtimeCode=Invoke-CertPowerShellFile -ScriptPath (Join-Path $PackRoot 'CHECK-STREET-RUNTIME.ps1') -Arguments @('-NoPause')
        if($runtimeCode -eq 0){Add-CertResult -Status PASS -Name 'Live runtime preflight' -Detail 'CHECK-STREET-RUNTIME.ps1 returned 0.'|Out-Null}else{Add-CertResult -Status FAIL -Name 'Live runtime preflight' -Detail ('exit='+$runtimeCode)|Out-Null}

        try{
            $liveRelease=Get-StreetAdvisoryReleaseProfile
            $routingPrompt='UPGRADE CERTIFICATION ROUTING ONLY. Evaluate this synthetic statement: the test preserves real durable state and uses a temporary clone for migration rehearsal. Return exactly one routing decision from PASS, PASS WITH CAUTION, or FAIL, followed by at most one short sentence. Do not use tools.'
            $routingTurn=Invoke-StreetAdvisoryAgentTurn -AgentId 'caine' -Prompt $routingPrompt -TimeoutSeconds ([int]$liveRelease.SelfTestAgentTimeoutSeconds) -SessionLabel 'upgrade-cert-caine-routing'
            $decisionText=([string]$routingTurn.AssistantText).Trim()
            $decisionUsable=($decisionText -match '(?i)\bPASS WITH CAUTION\b|\bPASS\b|\bFAIL\b')
            $maxOut=[int]$routingTurn.MaxOutputTokens
            $telemetry='max_output='+$maxOut+'; chars='+$decisionText.Length
            try{$telemetry+='; prompt_eval='+[string]$routingTurn.Parsed.PromptMetrics.PromptEvalCount}catch{}
            try{$telemetry+='; thinking_chunks='+[string]$routingTurn.Capture.Response.stream_thinking_chunks}catch{}
            if(-not [bool]$routingTurn.Success -or -not $decisionUsable){Add-CertResult -Status FAIL -Name 'Caine 1024-token routing visibility' -Detail ($telemetry+'; no usable routing decision')|Out-Null}
            elseif($maxOut -eq 1024){Add-CertResult -Status PASS -Name 'Caine 1024-token routing visibility' -Detail ($telemetry+'; routing result used the certified 1024-token visibility budget')|Out-Null}
            else{Add-CertResult -Status WARN -Name 'Caine 1024-token routing visibility' -Detail ($telemetry+'; usable decision but unexpected final output budget')|Out-Null}
            if($decisionUsable -and $decisionText -notmatch '(?i)\bPASS WITH CAUTION\b'){Add-CertResult -Status WARN -Name 'Caine synthetic routing wording' -Detail ('Transport passed, but model returned a different legal decision: '+$decisionText)|Out-Null}
        }catch{Add-CertResult -Status FAIL -Name 'Caine 1024-token routing visibility' -Detail $_.Exception.Message|Out-Null}

        $chatReport=Join-Path $ReportRoot 'live-chat.json'
        $chatCode=Invoke-CertPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-v19.0-R18-LIVE-CHAT-RETEST.ps1') -Arguments @('-NoPause','-JsonReportPath',$chatReport)
        try{
            $chat=Get-CertJsonFile -Path $chatReport
            if($chatCode -ne 0 -or [int]$chat.failCount -gt 0){Add-CertResult -Status FAIL -Name 'Live Street/Louis/Caine chat transport' -Detail ('PASS='+$chat.passCount+' WARN='+$chat.warnCount+' FAIL='+$chat.failCount)|Out-Null}
            elseif([int]$chat.warnCount -gt 0){Add-CertResult -Status WARN -Name 'Live Street/Louis/Caine chat transport' -Detail ('Transport passed with model-quality warnings. PASS='+$chat.passCount+' WARN='+$chat.warnCount)|Out-Null}
            else{Add-CertResult -Status PASS -Name 'Live Street/Louis/Caine chat transport' -Detail ('PASS='+$chat.passCount+' WARN=0')|Out-Null}
        }catch{Add-CertResult -Status FAIL -Name 'Live Street/Louis/Caine chat transport' -Detail $_.Exception.Message|Out-Null}

        for($rep=1;$rep -le 3;$rep++){
            $longReport=Join-Path $ReportRoot ('long-context-repetition-'+$rep+'.json')
            $longCode=Invoke-CertPowerShellFile -ScriptPath (Join-Path $PackRoot 'RUN-STREET-v19.0-R18-LONG-CONTEXT-RETEST.ps1') -Arguments @('-NoPause','-PracticalOnly','-JsonReportPath',$longReport)
            try{
                $long=Get-CertJsonFile -Path $longReport
                $actual=0
                try{$actual=[int]$long.ActualPromptTokens}catch{}
                $detail='actual_prompt_max='+$actual+'; PASS='+[string]$long.passCount+'; WARN='+[string]$long.warnCount+'; FAIL='+[string]$long.failCount
                if($longCode -ne 0 -or [int]$long.failCount -gt 0){Add-CertResult -Status FAIL -Name ('Long-context repetition '+$rep) -Detail $detail|Out-Null}
                elseif([int]$long.warnCount -gt 0){Add-CertResult -Status WARN -Name ('Long-context repetition '+$rep) -Detail ($detail+'; proven substantial-context processing remains a warning for output-limit/no-visible-text or imperfect marker echo, not an automatic failure')|Out-Null}
                else{Add-CertResult -Status PASS -Name ('Long-context repetition '+$rep) -Detail $detail|Out-Null}
            }catch{Add-CertResult -Status FAIL -Name ('Long-context repetition '+$rep) -Detail $_.Exception.Message|Out-Null}
        }

        [void](Test-OriginalDurableState -StageName 'Original durable state unchanged after live certification')
    }

}catch{
    $stack=([string]$_.ScriptStackTrace).Replace([char]13,' ').Replace([char]10,' ')
    $detail=$_.Exception.GetType().FullName+': '+$_.Exception.Message
    if(-not[string]::IsNullOrWhiteSpace($stack)){$detail+=' | stack='+$stack}
    Add-CertResult -Status FAIL -Name 'Upgrade certification fatal exception' -Detail $detail|Out-Null
}finally{
    # Even an interrupted/failed rehearsal must compare the protected originals.
    if($null -ne $script:OriginalStreetBefore -and $null -ne $script:OriginalOpenClawBefore){
        try{[void](Test-OriginalDurableState -StageName 'Original state unchanged at final cleanup')}
        catch{Add-CertResult -Status FAIL -Name 'Final original-state verification' -Detail $_.Exception.Message|Out-Null}
    }
    if($script:ScratchCreated){
        try{
            if(Test-Path -LiteralPath $ScratchRoot -PathType Container){Remove-Item -LiteralPath $ScratchRoot -Recurse -Force}
            if(Test-Path -LiteralPath $ScratchRoot){throw ('Generated scratch root still exists after cleanup: '+$ScratchRoot)}
            if((Test-Path -LiteralPath $ShortScratchBase -PathType Container) -and @(Get-ChildItem -LiteralPath $ShortScratchBase -Force -ErrorAction SilentlyContinue).Count -eq 0){Remove-Item -LiteralPath $ShortScratchBase -Force -ErrorAction SilentlyContinue}
            Add-CertResult -Status PASS -Name 'Sensitive scratch clone removed' -Detail 'Generated TEMP clone was removed before the final report was written.'|Out-Null
        }catch{
            Add-CertResult -Status FAIL -Name 'Sensitive scratch cleanup failed' -Detail ($ScratchRoot+' :: '+$_.Exception.Message)|Out-Null
        }
    }
}
try{$ExitCode=Complete-CertificationReport}catch{Write-Host ('Could not write final report: '+$_.Exception.Message) -ForegroundColor Red;$ExitCode=1}
exit $ExitCode
