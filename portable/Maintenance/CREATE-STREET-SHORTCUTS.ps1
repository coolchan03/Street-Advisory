[CmdletBinding()]
param(
    [switch]$Desktop,
    [switch]$WhatIf
)
# Creates normal Windows shortcuts (.lnk) for Street and the tools that live on this drive (OpenClaw, Python, Node, Whisper, ...).
#  * Shortcuts\            .lnk files you can double-click, pin to Start, or copy to the Desktop (-Desktop does that for you)
#  * Shortcuts\Launchers\  small .bat launchers the .lnk files point at; they locate the drive relative to themselves,
#                          so they keep working if the drive letter changes (re-run this tool to refresh the .lnk files).
# Tool consoles use an ISOLATED OpenClaw state (OpenClawManual\) so a manual session can never touch Street's live state.
# Extra entries: Shortcuts\custom-shortcuts.json  =>  [ { "name":"My tool", "target":"Tools\\thing.exe", "arguments":"", "workingDirectory":"Tools" } ]
$ErrorActionPreference='Stop'
$Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')
$ShortcutDir=Join-Path $Root 'Shortcuts'
$LauncherDir=Join-Path $ShortcutDir 'Launchers'
$created=New-Object 'System.Collections.Generic.List[string]'
$skipped=New-Object 'System.Collections.Generic.List[string]'

function Resolve-RootPath([string]$Path){
    if([string]::IsNullOrWhiteSpace($Path)){return ''}
    $expanded=[Environment]::ExpandEnvironmentVariables($Path)
    if([IO.Path]::IsPathRooted($expanded)){return [IO.Path]::GetFullPath($expanded)}
    return [IO.Path]::GetFullPath((Join-Path $Root $expanded))
}
function Write-Launcher([string]$FileName,[string]$Body){
    $path=Join-Path $LauncherDir $FileName
    if(-not $WhatIf){
        New-Item -ItemType Directory -Path $LauncherDir -Force|Out-Null
        [IO.File]::WriteAllText($path,$Body.Replace("`r`n","`n").Replace("`n","`r`n"),(New-Object Text.ASCIIEncoding))
    }
    return $path
}
function New-StreetShortcut {
    param([string]$Name,[string]$Target,[string]$Arguments='',[string]$WorkingDirectory='',[string]$Icon='',[string]$Description='')
    if([string]::IsNullOrWhiteSpace($Target) -or -not (Test-Path -LiteralPath $Target)){$skipped.Add($Name+' (target not found: '+$Target+')');return}
    $lnkPath=Join-Path $ShortcutDir ($Name+'.lnk')
    if($WhatIf){$created.Add($Name+' -> '+$Target);return}
    New-Item -ItemType Directory -Path $ShortcutDir -Force|Out-Null
    $shell=New-Object -ComObject WScript.Shell
    try{
        $lnk=$shell.CreateShortcut($lnkPath)
        $lnk.TargetPath=$Target
        $lnk.Arguments=$Arguments
        $lnk.WorkingDirectory=$(if($WorkingDirectory){$WorkingDirectory}else{Split-Path -Parent $Target})
        $lnk.Description=$Description
        if($Icon){$lnk.IconLocation=$Icon}elseif($Target -match '\.exe$'){$lnk.IconLocation=$Target+',0'}
        $lnk.Save()
    }finally{[void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell)}
    $created.Add($Name+' -> '+$Target)
    if($Desktop){
        $desk=[Environment]::GetFolderPath('Desktop')
        if(Test-Path -LiteralPath $desk){Copy-Item -LiteralPath $lnkPath -Destination (Join-Path $desk ($Name+'.lnk')) -Force}
    }
}
function Get-RuntimeDir([string[]]$Candidates){
    foreach($c in $Candidates){$p=Join-Path $Root $c;if(Test-Path -LiteralPath $p -PathType Container){return $p}}
    return ''
}

# Header shared by tool-console launchers: finds the drive from the launcher's own location, builds PATH, isolates OpenClaw state.
$consoleHeader=@'
@echo off
setlocal EnableExtensions
for %%I in ("%~dp0..\..") do set "STREET_ROOT=%%~fI"
set "PATH=%STREET_ROOT%\Runtime\Node;%STREET_ROOT%\Runtime\OpenClaw;%STREET_ROOT%\Runtime\Python;%STREET_ROOT%\Runtime\Python\Scripts;%PATH%"
set "OPENCLAW_HOME=%STREET_ROOT%\OpenClawManual\home"
set "OPENCLAW_STATE_DIR=%STREET_ROOT%\OpenClawManual\state"
set "OPENCLAW_CONFIG_PATH=%STREET_ROOT%\OpenClawManual\state\openclaw.json"
set "OLLAMA_MODELS=%STREET_ROOT%\OllamaModels"
if not exist "%OPENCLAW_STATE_DIR%" mkdir "%OPENCLAW_STATE_DIR%"
if not exist "%OPENCLAW_HOME%" mkdir "%OPENCLAW_HOME%"
'@
$streetRunningCheck=@'
netstat -ano | findstr /R /C:":18790 .*LISTENING" >nul 2>&1
if not errorlevel 1 (
  echo.
  echo  Street Advisory appears to be running ^(port 18790 is in use^).
  echo  Stop Street first ^(dashboard: Q^) or use the OpenClaw dashboard option inside Street.
  echo.
  pause
  exit /b 1
)
'@

# 1. Street itself and its helpers
New-StreetShortcut -Name 'Street Advisory' -Target (Join-Path $Root 'START-STREET-PORTABLE.bat') -WorkingDirectory $Root -Icon 'shell32.dll,13' -Description 'Start Street Advisory from this drive'
New-StreetShortcut -Name 'Street Exams' -Target (Join-Path $Root 'Exams\RUN-EXAMS.bat') -WorkingDirectory $Root -Icon 'shell32.dll,21' -Description 'Street exams'
New-StreetShortcut -Name 'Street Maintenance' -Target $PSScriptRoot -Icon 'shell32.dll,3' -Description 'Occasional Street maintenance tools'
New-StreetShortcut -Name 'Street Drive Folder' -Target $Root -Icon 'shell32.dll,9' -Description 'Open the Street drive in Explorer'
$stopBat=Join-Path $Root 'Application\STOP-STREET-ADVISORY.bat'
New-StreetShortcut -Name 'Stop Street' -Target $stopBat -WorkingDirectory (Join-Path $Root 'Application') -Icon 'shell32.dll,27' -Description 'Ask Street to stop safely'

# 2. Tool consoles (only when the runtime exists on this drive)
if(Get-RuntimeDir @('Runtime\OpenClaw')){
    $bat=Write-Launcher 'OPEN-OPENCLAW.bat' ($consoleHeader+"`r`n"+$streetRunningCheck+@'
title OpenClaw (isolated manual state)
echo.
echo  OpenClaw console - uses its own state in OpenClawManual\ (Street's live state is NOT touched).
echo  Try:  openclaw --help      openclaw dashboard      openclaw gateway
echo.
cmd /k
'@)
    New-StreetShortcut -Name 'OpenClaw' -Target $bat -WorkingDirectory $Root -Icon 'shell32.dll,14' -Description 'OpenClaw console from this drive'
}
if(Get-RuntimeDir @('Runtime\Python')){
    $bat=Write-Launcher 'OPEN-PYTHON.bat' ($consoleHeader+"`r`n"+@'
title Python (Street drive)
echo  Python from the Street drive. Type python or pip.
cmd /k python --version
'@)
    New-StreetShortcut -Name 'Python (Street drive)' -Target $bat -WorkingDirectory $Root -Icon 'shell32.dll,15' -Description 'Python console from this drive'
}
if(Get-RuntimeDir @('Runtime\Node')){
    $bat=Write-Launcher 'OPEN-NODE.bat' ($consoleHeader+"`r`n"+@'
title Node (Street drive)
cmd /k node --version
'@)
    New-StreetShortcut -Name 'Node (Street drive)' -Target $bat -WorkingDirectory $Root -Icon 'shell32.dll,15' -Description 'Node console from this drive'
}

# 3. Whisper (and similar): discover rather than guess. Looks for folders named *whisper* up to 3 levels deep.
$whisperDirs=@()
foreach($base in @('Runtime','Tools','Apps','Applications','Whisper','whisper')){
    $p=Join-Path $Root $base
    if(-not (Test-Path -LiteralPath $p -PathType Container)){continue}
    if($base -match '(?i)whisper'){$whisperDirs+=$p}
    $whisperDirs+=@(Get-ChildItem -LiteralPath $p -Directory -Recurse -Depth 2 -ErrorAction SilentlyContinue|Where-Object{$_.Name -match '(?i)whisper'}|ForEach-Object{$_.FullName})
}
$whisperDirs=@($whisperDirs|Select-Object -Unique)
$whisperExe=$null
foreach($d in $whisperDirs){
    $whisperExe=Get-ChildItem -LiteralPath $d -File -Recurse -Depth 2 -Include '*.exe' -ErrorAction SilentlyContinue|Where-Object{$_.Name -match '(?i)whisper|main|server|gui|app'}|Select-Object -First 1
    if($null -ne $whisperExe){break}
}
if($null -ne $whisperExe){
    New-StreetShortcut -Name 'Whisper' -Target $whisperExe.FullName -WorkingDirectory (Split-Path -Parent $whisperExe.FullName) -Description 'Whisper from this drive'
}elseif(($whisperDirs.Count -gt 0) -or ((Test-Path -LiteralPath (Join-Path $Root 'Runtime\Python\Lib\site-packages') -PathType Container) -and (@(Get-ChildItem -LiteralPath (Join-Path $Root 'Runtime\Python\Lib\site-packages') -Directory -Filter '*whisper*' -ErrorAction SilentlyContinue).Count -gt 0))){
    $bat=Write-Launcher 'OPEN-WHISPER.bat' ($consoleHeader+"`r`n"+@'
title Whisper (Street drive)
echo  Whisper tools are on PATH from the Street drive. Examples:
echo    whisper "C:\path\audio.mp3" --model small
echo    python -m faster_whisper --help
echo.
cmd /k
'@)
    New-StreetShortcut -Name 'Whisper (console)' -Target $bat -WorkingDirectory $Root -Icon 'shell32.dll,16' -Description 'Whisper console from this drive'
}else{
    $skipped.Add('Whisper (nothing named *whisper* found under Runtime, Tools, Apps; add it via Shortcuts\custom-shortcuts.json)')
}

# 4. User-defined extras
$customPath=Join-Path $ShortcutDir 'custom-shortcuts.json'
if(Test-Path -LiteralPath $customPath -PathType Leaf){
    try{
        foreach($item in @(Get-Content -LiteralPath $customPath -Raw|ConvertFrom-Json)){
            $wd=if($item.PSObject.Properties['workingDirectory']){Resolve-RootPath ([string]$item.workingDirectory)}else{''}
            $lnkArgs=if($item.PSObject.Properties['arguments']){[string]$item.arguments}else{''}
            $ico=if($item.PSObject.Properties['icon']){[string]$item.icon}else{''}
            New-StreetShortcut -Name ([string]$item.name) -Target (Resolve-RootPath ([string]$item.target)) -Arguments $lnkArgs -WorkingDirectory $wd -Icon $ico
        }
    }catch{$skipped.Add('custom-shortcuts.json could not be read: '+$_.Exception.Message)}
}elseif(-not $WhatIf){
    New-Item -ItemType Directory -Path $ShortcutDir -Force|Out-Null
    [IO.File]::WriteAllText($customPath,'[]',(New-Object Text.UTF8Encoding($false)))
}

Write-Host ''
Write-Host ('Shortcut folder: '+$ShortcutDir) -ForegroundColor Cyan
foreach($c in $created){Write-Host ('  created  '+$c) -ForegroundColor Green}
foreach($s in $skipped){Write-Host ('  skipped  '+$s) -ForegroundColor Yellow}
if($created.Count -eq 0){exit 1}
exit 0
