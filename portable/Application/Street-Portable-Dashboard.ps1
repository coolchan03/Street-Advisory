[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$PackRoot=Split-Path -Parent $MyInvocation.MyCommand.Path
foreach($name in @('ReleaseProfile','PathCompat','AtomicFiles','HostAdapter','PortableRuntime','PortableSync','KnowledgeTransfer','AgentContextProfile','LearningLoop')){
    $dependency=Join-Path $PackRoot ('lib/'+$name+'.ps1')
    if(-not(Test-Path -LiteralPath $dependency -PathType Leaf)){throw ('PORTABLE_DASHBOARD_DEPENDENCY_MISSING: '+$dependency)}
    . $dependency
}
if(-not(Get-Command Write-StreetJsonAtomic -CommandType Function -ErrorAction SilentlyContinue)){throw 'PORTABLE_DASHBOARD_ATOMIC_PERSISTENCE_UNAVAILABLE: AtomicFiles.ps1 did not provide Write-StreetJsonAtomic.'}
$streetHome=if(Get-Command Get-StreetAdvisoryHome -CommandType Function -ErrorAction SilentlyContinue){Get-StreetAdvisoryHome}else{Join-Path $env:LOCALAPPDATA 'StreetAdvisoryAI'}
$configRoot=Join-Path $streetHome 'config';New-Item -ItemType Directory -Path $configRoot -Force -ErrorAction Stop|Out-Null
$settingsPath=Join-Path $configRoot 'portable-settings.json'
$DefaultPiSshTarget='street@100.96.212.65'
function New-PortableSettingsDefaults {
    return [pscustomobject][ordered]@{schemaVersion=2;piSshTarget=$DefaultPiSshTarget;lastPortableRoot='';updatedAt=(Get-Date).ToString('o')}
}
if(-not(Test-Path -LiteralPath $settingsPath -PathType Leaf)){
    $seed=New-PortableSettingsDefaults
    Write-StreetJsonAtomic -Path $settingsPath -Object $seed -Depth 5 -Durable
}
function Read-PortableSettings {
    try{
        $value=Read-StreetJsonBounded -Path $settingsPath -MaximumBytes 262144 -Description 'portable dashboard settings'
        if($null -eq $value.PSObject.Properties['lastPortableRoot']){$value|Add-Member -NotePropertyName lastPortableRoot -NotePropertyValue ''}
        $migrated=$false
        if($null -eq $value.PSObject.Properties['piSshTarget']){$value|Add-Member -NotePropertyName piSshTarget -NotePropertyValue $DefaultPiSshTarget;$migrated=$true}
        elseif([string]$value.piSshTarget -ceq '100.96.212.65'){$value.piSshTarget=$DefaultPiSshTarget;$migrated=$true}
        if($migrated){$value.updatedAt=(Get-Date).ToString('o');Write-StreetJsonAtomic -Path $settingsPath -Object $value -Depth 6 -Durable}
        return $value
    }catch{
        $failure=$_.Exception.Message
        if(Test-Path -LiteralPath $settingsPath -PathType Leaf){
            $corrupt=Join-Path $configRoot ('portable-settings.corrupt-'+(Get-Date).ToString('yyyyMMdd-HHmmss-fff')+'.json')
            try{Move-Item -LiteralPath $settingsPath -Destination $corrupt -ErrorAction Stop}
            catch{throw ('PORTABLE_SETTINGS_CORRUPT_AND_COULD_NOT_BE_PRESERVED: '+$failure+' | preserve failed: '+$_.Exception.Message)}
            Write-Warning ('Portable settings were corrupt and were preserved at '+$corrupt+'. Defaults were regenerated. Original error: '+$failure)
        }
        $seed=New-PortableSettingsDefaults
        Write-StreetJsonAtomic -Path $settingsPath -Object $seed -Depth 6 -Durable
        return $seed
    }
}
function Save-PortableSettings {
    param([Parameter(Mandatory=$true)]$Value)
    $Value.updatedAt=(Get-Date).ToString('o')
    Write-StreetJsonAtomic -Path $settingsPath -Object $Value -Depth 6 -Durable
}
function Invoke-PortableTool([string]$Relative,[string[]]$ToolArguments=@()){$p=Join-Path $PackRoot $Relative;$code=Invoke-StreetPowerShellFile -ScriptPath $p -Arguments $ToolArguments -SuperviseControls;if($code -notin @(0,2)){throw ($Relative+' exited '+[string]$code)};return $code}
function Read-PortableRoot($Settings,[string]$Prompt='Portable root'){
    $hint=[string]$Settings.lastPortableRoot;$label=if([string]::IsNullOrWhiteSpace($hint)){$Prompt}else{$Prompt+' ['+$hint+']'}
    $value=(Read-Host $label).Trim();if([string]::IsNullOrWhiteSpace($value)){$value=$hint};if([string]::IsNullOrWhiteSpace($value)){throw 'Portable root is required.'}
    return $value
}
function Resolve-PortableRootForAction($Settings,[string]$Prompt='Portable root'){
    $hint=[string]$Settings.lastPortableRoot
    if(-not[string]::IsNullOrWhiteSpace($hint)){
        try{
            $hint=[System.IO.Path]::GetFullPath($hint)
            if(Test-Path -LiteralPath (Join-Path $hint 'portable-runtime.json') -PathType Leaf){
                Write-Host ('Using remembered portable root: '+$hint) -ForegroundColor DarkCyan
                return $hint
            }
        }catch{}
    }
    return (Read-PortableRoot -Settings $Settings -Prompt $Prompt)
}
function Invoke-KnowledgeSyncFlow($Settings){
    $root=Read-PortableRoot -Settings $Settings -Prompt 'Portable root'
    [void](Invoke-PortableTool -Relative 'tools/SYNC-STREET-PORTABLE.ps1' -ToolArguments @('-PortableRoot',$root,'-KnowledgeOnly','-Preview','-NoPause'))
    if((Read-Host 'Apply this governed knowledge-only merge? [Y/N]').Trim().ToUpperInvariant() -eq 'Y'){
        [void](Invoke-PortableTool -Relative 'tools/SYNC-STREET-PORTABLE.ps1' -ToolArguments @('-PortableRoot',$root,'-KnowledgeOnly','-NoPause'))
    }
    $Settings.lastPortableRoot=$root;Save-PortableSettings $Settings
}
while($true){
    $settings=Read-PortableSettings
    Clear-Host
    Write-Host ('='*75) -ForegroundColor Magenta
    Write-Host '              STREET ADVISORY - PORTABLE / TRANSFER' -ForegroundColor Magenta
    Write-Host ('='*75) -ForegroundColor Magenta
    Write-Host ('Pi SSH target: '+[string]$settings.piSshTarget) -ForegroundColor Cyan
    if(-not[string]::IsNullOrWhiteSpace([string]$settings.lastPortableRoot)){Write-Host ('Last portable root: '+[string]$settings.lastPortableRoot) -ForegroundColor DarkCyan}
    Write-Host ''
    Write-Host 'FLASH DRIVE' -ForegroundColor White
    Write-Host '[U1] Create / refresh fully portable Street Advisory'
    Write-Host '[U2] Sync governed knowledge (preview then apply)'
    Write-Host '[U3] Verify portable copy'
    Write-Host '[U4] Portability certification test'
    Write-Host '[U5] Repair/update portable launcher (no model recopy)'
    Write-Host '[UR] Restore protected upgrade snapshot'
    Write-Host ''
    Write-Host 'KNOWLEDGE / PI' -ForegroundColor White
    Write-Host '[K]  Knowledge backup / merge'
    Write-Host '[PK] Pi knowledge exchange'
    Write-Host '[PC] Check Pi reachability'
    Write-Host '[S]  Portable settings'
    Write-Host '[Enter] Return'
    $choice=(Read-Host 'Choice').Trim().ToUpperInvariant();if(!$choice){break}
    try{
        switch($choice){
            'U1'{
                Write-Host 'U1 creates a self-contained Windows copy from components already installed on this PC.' -ForegroundColor Cyan
                Write-Host 'It includes Street Advisory, selected Ollama models, Ollama, OpenClaw, Node, Python, private OpenClaw state, and a verified OpenClaw recovery backup.' -ForegroundColor Cyan
                Write-Host 'OpenClaw state can contain credentials. Use only a flash drive you control and protect.' -ForegroundColor Yellow
                if((Read-Host 'Continue with sensitive private state included? [Y/N]').Trim().ToUpperInvariant() -ne 'Y'){break}
                $dest=(Read-Host 'Destination folder on the flash drive (new or existing Street portable root)').Trim();if(!$dest){throw 'Destination is required.'}
                $toolArguments=@('-Destination',$dest,'-RefreshExisting','-AutoBundleHostRuntimes','-IncludeOllamaModels','-IncludeOpenClawState','-IncludeVerifiedOpenClawBackup','-AcknowledgeSensitiveState')
                if((Read-Host 'Copy only the active/certified Ollama model set? [Y/n]').Trim().ToUpperInvariant() -ne 'N'){$toolArguments+='-ActiveModelsOnly'}
                [void](Invoke-PortableTool -Relative 'tools/EXPORT-STREET-PORTABLE-RUNTIME.ps1' -ToolArguments $toolArguments)
                $settings.lastPortableRoot=$dest;Save-PortableSettings $settings
                Write-Host 'U1 complete. Next run U3, then U4, before launching from the flash drive.' -ForegroundColor Green
                Write-Host 'U1 state rule: new appliances seed durable Street/OpenClaw state from this host; refreshes preserve the USB-authoritative state already on the portable drive.' -ForegroundColor Green
                Write-Host 'Use U2/K deliberately to preview and merge knowledge between host and portable Street; U1 refresh does not overwrite portable-only learning.' -ForegroundColor DarkCyan
            }
            'U2'{Invoke-KnowledgeSyncFlow $settings}
            'U3'{$root=Resolve-PortableRootForAction -Settings $settings;Write-Host ('U3 starting full portable verification: '+$root) -ForegroundColor Cyan;[void](Invoke-PortableTool -Relative 'tools/VERIFY-STREET-PORTABLE.ps1' -ToolArguments @('-Root',$root,'-NoPause','-ShowProgress'));$settings.lastPortableRoot=$root;Save-PortableSettings $settings;Write-Host 'U3 full portable verification: PASS' -ForegroundColor Green}
            'U4'{$root=Resolve-PortableRootForAction -Settings $settings;Write-Host ('U4 starting portability certification: '+$root) -ForegroundColor Cyan;[void](Invoke-PortableTool -Relative 'tools/TEST-STREET-PORTABLE.ps1' -ToolArguments @('-PortableRoot',$root,'-NoPause'));$settings.lastPortableRoot=$root;Save-PortableSettings $settings;Write-Host 'U4 portability certification completed.' -ForegroundColor Green}
            'U5'{$root=Resolve-PortableRootForAction -Settings $settings;Write-Host ('U5 repairing portable launcher without model/runtime recopy: '+$root) -ForegroundColor Cyan;[void](Invoke-PortableTool -Relative 'tools/REPAIR-STREET-PORTABLE-LAUNCH.ps1' -ToolArguments @('-PortableRoot',$root,'-NoPause'));$settings.lastPortableRoot=$root;Save-PortableSettings $settings;Write-Host 'U5 portable launcher repair completed. You can now launch START-STREET-PORTABLE.bat from the flash drive.' -ForegroundColor Green}
            'UR'{$root=Resolve-PortableRootForAction -Settings $settings -Prompt 'Portable root containing upgrade snapshot';$snapshot=(Read-Host 'Upgrade snapshot ID to restore').Trim();if(!$snapshot){throw 'Upgrade snapshot ID is required.'};Write-Host 'Restoring a protected upgrade snapshot requires Street to be fully shut down and SAFE-TO-REMOVE present.' -ForegroundColor Yellow;[void](Invoke-PortableTool -Relative 'tools/RESTORE-STREET-PORTABLE-UPGRADE-SNAPSHOT.ps1' -ToolArguments @('-PortableRoot',$root,'-SnapshotId',$snapshot,'-NoPause'));$settings.lastPortableRoot=$root;Save-PortableSettings $settings}
            'K'{Invoke-KnowledgeSyncFlow $settings}
            'PK'{$toolArguments=@('-DefaultSshTarget',[string]$settings.piSshTarget);if((Read-Host 'Configure/change Pi knowledge destination? [Y/N]').Trim().ToUpperInvariant() -eq 'Y'){$toolArguments+='-Configure'};if((Read-Host 'Apply knowledge exchange? [Y/N]').Trim().ToUpperInvariant() -eq 'Y'){$toolArguments+='-Apply'};[void](Invoke-PortableTool -Relative 'tools/SYNC-STREET-KNOWLEDGE.ps1' -ToolArguments $toolArguments)}
            'PC'{$target=[string]$settings.piSshTarget;$piHost=if($target.Contains('@')){$target.Split('@',2)[1]}else{$target};Write-Host ('Checking '+$target+' ...') -ForegroundColor Cyan;$ok=$false;try{$r=Test-NetConnection -ComputerName $piHost -Port 22 -WarningAction SilentlyContinue;$ok=[bool]$r.TcpTestSucceeded}catch{};Write-Host $(if($ok){'Pi SSH: REACHABLE'}else{'Pi SSH: UNREACHABLE / NOT PROVEN'}) -ForegroundColor $(if($ok){'Green'}else{'Yellow'})}
            'S'{$new=(Read-Host ('Pi SSH target ['+[string]$settings.piSshTarget+']')).Trim();if($new){$settings.piSshTarget=$new};$portable=(Read-Host ('Default portable root ['+[string]$settings.lastPortableRoot+']')).Trim();if($portable){$settings.lastPortableRoot=$portable};Save-PortableSettings $settings}
            default{Write-Host 'Unknown choice.' -ForegroundColor Yellow}
        }
    }catch{Write-Host ('Operation failed: '+$_.Exception.Message) -ForegroundColor Red}
    Write-Host '';[void](Read-Host 'Press Enter to continue')
}
