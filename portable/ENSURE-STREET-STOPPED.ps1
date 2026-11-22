# Stops a running Street Advisory (from THIS drive) the same way a person would:
#  1. ask Street's own safe-stop to end active learning/research turns (grace period),
#  2. close the dashboard, which makes the launcher run its normal cleanup,
#  3. wait for the launcher and the drive's runtimes (node/ollama) to exit,
#  4. only if something is still alive after the wait, force-stop it.
# Exit 0 = nothing from this drive is running. Exit 1 = could not stop it.
[CmdletBinding()]
param([int]$CleanupWaitSeconds = 600)

$ErrorActionPreference = 'Stop'
$Root = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\')
$RuntimeRoot = $Root + '\Runtime\'
$helperNames = @('ENSURE-STREET-STOPPED','SYNC-STREET-PORTABLE','BACKUP-HOST-OPENCLAW-TO-DRIVE','INSTALL-BRAVE-TAVILY-SEARCH','GET-STREET-MODEL-TIERS','SET-STREET-MODEL-TIER','COPY-OLLAMA-CHATS-TO-DRIVE','SEAL-STREET-DRIVE','PUBLISH-STREET-TO-GITHUB')
$cmp = [StringComparison]::OrdinalIgnoreCase

function Test-StreetPowerShellCommandLine {
    param([string]$CommandLine)
    if([string]::IsNullOrWhiteSpace($CommandLine)){return $false}
    if($CommandLine.IndexOf($Root,$cmp) -lt 0){return $false}
    foreach($h in $helperNames){if($CommandLine.IndexOf($h,$cmp) -ge 0){return $false}}
    $patterns=@(
        '(?i)[\\/](?:START-STREET-PORTABLE|Street-Advisory-Dashboard|RUN-STREET-PORTABLE-OVERNIGHT-EXAM|RUN-STREET-SUPER-COMPREHENSIVE-OVERNIGHT|RUN-STREET-UNATTENDED|RUN-STREET-REGULAR-CYCLE|RUN-STREET-SOLO-LOOP|RUN-STREET-WEB-RESEARCH|RUN-STREET-SELF-TEST|RUN-STREET-DIET-COMPREHENSIVE|RUN-STREET-QUICK-CERTIFICATION)\.ps1(?:["''\s]|$)',
        '(?i)[\\/]Application[\\/]tools[\\/]workers[\\/]INVOKE-STREET-[A-Za-z0-9_.-]+\.ps1(?:["''\s]|$)'
    )
    foreach($pattern in $patterns){if($CommandLine -match $pattern){return $true}}
    return $false
}

function Get-StreetProcesses {
    $all=@(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)
    $found=@()
    foreach($p in $all){
        if([int]$p.ProcessId -eq $PID){continue}
        $exe=[string]$p.ExecutablePath
        $cmd=[string]$p.CommandLine
        $name=([string]$p.Name).ToLowerInvariant()
        if($exe -and $exe.StartsWith($RuntimeRoot,$cmp)){$found += $p;continue}
        if(($name -eq 'powershell.exe' -or $name -eq 'pwsh.exe') -and (Test-StreetPowerShellCommandLine -CommandLine $cmd)){$found += $p}
    }
    return $found
}

function Show-Processes($list) {
    foreach ($p in $list) {
        $label = [string]$p.Name
        $cmd = [string]$p.CommandLine
        if ($cmd -match '([A-Za-z0-9_.-]+\.ps1)') { $label += ' (' + $Matches[1] + ')' }
        Write-Host ('    PID ' + [string]$p.ProcessId + '  ' + $label) -ForegroundColor DarkGray
    }
}

$running = @(Get-StreetProcesses)
if ($running.Count -eq 0) {
    Write-Host 'Street Advisory is not running -- continuing.' -ForegroundColor Green
    exit 0
}

Write-Host 'Street Advisory is running from this drive. Stopping it safely first:' -ForegroundColor Yellow
Show-Processes $running

# 1. Street's own safe stop: ends active turns within their grace period.
$stopScript = Join-Path $Root 'Application\REQUEST-STREET-STOP.ps1'
if (Test-Path -LiteralPath $stopScript -PathType Leaf) {
    Write-Host '  Asking Street to finish its current work and stop...' -ForegroundColor Cyan
    try { & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File $stopScript -NoPause | Out-Null } catch {}
}

# 2. Close the dashboard; the launcher then runs its own normal cleanup.
foreach ($p in @(Get-StreetProcesses)) {
    if ([string]$p.CommandLine -match '(?i)Dashboard\.ps1') {
        Write-Host ('  Closing the dashboard (PID ' + [string]$p.ProcessId + ')...') -ForegroundColor Cyan
        try { Stop-Process -Id ([int]$p.ProcessId) -Force -ErrorAction Stop } catch {}
    }
}

# 3. Wait for the launcher's cleanup and the runtimes to exit.
$sw = [Diagnostics.Stopwatch]::StartNew()
$nextBeat = 30
while ($sw.Elapsed.TotalSeconds -lt $CleanupWaitSeconds) {
    if (@(Get-StreetProcesses).Count -eq 0) { break }
    Start-Sleep -Seconds 3
    if ($sw.Elapsed.TotalSeconds -ge $nextBeat) {
        Write-Host ('    ...Street is cleaning up (' + [int]$sw.Elapsed.TotalSeconds + 's; this can take several minutes off USB)') -ForegroundColor DarkGray
        $nextBeat += 30
    }
}

# 4. Last resort: force-stop whatever is left from this drive.
$left = @(Get-StreetProcesses)
if ($left.Count -gt 0) {
    Write-Host '  Street did not finish cleanup in time; force-stopping what is left:' -ForegroundColor Yellow
    Show-Processes $left
    foreach ($p in $left) {
        # try/catch: on Windows PowerShell 5.1, native stderr under ErrorActionPreference=Stop would abort the script
        try { & taskkill.exe /PID ([int]$p.ProcessId) /T /F 2>&1 | Out-Null } catch {}
    }
    # Windows may report a just-terminated USB-owned Node process for a short
    # interval after taskkill returns. Verify actual exit for a bounded 45s
    # instead of treating a three-second teardown race as a permanent failure.
    $postKillDeadline = (Get-Date).AddSeconds(45)
    do {
        Start-Sleep -Seconds 3
        $postKillRemaining = @(Get-StreetProcesses)
        if ($postKillRemaining.Count -eq 0) { break }
    } while ((Get-Date) -lt $postKillDeadline)
}

$left = @(Get-StreetProcesses)
if ($left.Count -gt 0) {
    Write-Host 'Could not stop these Street processes after the bounded post-kill verification:' -ForegroundColor Red
    Show-Processes $left
    exit 1
}
Write-Host 'Street Advisory is stopped -- continuing.' -ForegroundColor Green
exit 0
