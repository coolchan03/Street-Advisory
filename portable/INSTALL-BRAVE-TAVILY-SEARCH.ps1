# PARKED 2026-09-25 after an independent audit. Do not run without reading this:
#  - Street's research portfolio (PortableOpenClawPluginPortfolio.ps1) only rotates
#    parallel-free / duckduckgo / exa, and tools.web.search.provider is pinned to
#    parallel-free, so installed Brave/Tavily plugins would not be used.
#  - `openclaw doctor --fix` (needed to clear OpenClaw's size-drop guard) may restore
#    OpenClaw's last-known-good config, re-adding the removed searxng/firecrawl plugins.
#  - Known defects if revived: no backup/hash guard around doctor; openclaw.json would be
#    rewritten with a BOM by Set-Content -Encoding UTF8 on 5.1; taskkill stderr under
#    ErrorActionPreference=Stop aborts the script; the quoted --query through a .cmd in a
#    path with spaces is unreliable; npm cache would land in the host profile.
# Keys: OpenClawState\search-plugin-keys.pending.json
[CmdletBinding()]
param([switch]$IUnderstandThisIsParked)

if (-not $IUnderstandThisIsParked) {
    Write-Host 'This installer is parked. See the comment block at the top of this file.' -ForegroundColor Yellow
    exit 0
}

$ErrorActionPreference = 'Stop'
$Root = [System.IO.Path]::GetFullPath($PSScriptRoot)
$stateDir     = Join-Path $Root 'OpenClawState'
$configPath   = Join-Path $stateDir 'openclaw.json'
$openclawCmd  = Join-Path $Root 'Runtime\OpenClaw\openclaw.cmd'
$nodeDir      = Join-Path $Root 'Runtime\Node'
$projectsDir  = Join-Path $stateDir 'npm\projects'
$logDir       = Join-Path $Root 'PortableDiagnostics\startup'

if (-not (Test-Path -LiteralPath $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
$logPath = Join-Path $logDir ('BRAVE-TAVILY-INSTALL-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')

function Write-Log {
    param([string]$Message, [string]$Color = 'Gray')
    $line = (Get-Date -Format 'HH:mm:ss') + '  ' + $Message
    Write-Host $line -ForegroundColor $Color
    Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
}

# The bundled CLI loads its plugins off the USB drive, which is slow (a single
# plugin install took 11+ minutes on the first attempt), and it has a known
# tendency to occasionally hang past when it has actually finished
# (openclaw/openclaw#18502). So every call runs as a child process with a
# generous hard timeout, prints a heartbeat so you can see it is alive, and
# gets its whole process tree killed if it truly stalls. Temp output files
# live on the drive, not in the host's %TEMP%.
$tmpDir = Join-Path $logDir 'install-tmp'
if (-not (Test-Path -LiteralPath $tmpDir)) { New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null }

function Invoke-OpenClawBounded {
    param(
        [Parameter(Mandatory=$true)][string[]]$Arguments,
        [int]$TimeoutSeconds = 600
    )
    $argString = ($Arguments | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $stamp   = [guid]::NewGuid().ToString('N')
    $outFile = Join-Path $tmpDir ($stamp + '.out.txt')
    $errFile = Join-Path $tmpDir ($stamp + '.err.txt')
    $proc = Start-Process -FilePath $openclawCmd -ArgumentList $argString -NoNewWindow -PassThru `
        -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    $null = $proc.Handle   # lets ExitCode be read reliably after exit on Windows PowerShell 5.1
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $timedOut = $false
    $nextBeat = 30
    while (-not $proc.HasExited) {
        Start-Sleep -Seconds 2
        $elapsed = [int]$sw.Elapsed.TotalSeconds
        if ($elapsed -ge $TimeoutSeconds) {
            & taskkill.exe /PID $proc.Id /T /F 2>&1 | Out-Null
            $timedOut = $true
            break
        }
        if ($elapsed -ge $nextBeat) {
            Write-Host ("    ...still working ({0}s elapsed; limit {1}s -- slow is normal off USB)" -f $elapsed, $TimeoutSeconds) -ForegroundColor DarkGray
            $nextBeat += 30
        }
    }
    Start-Sleep -Milliseconds 500
    $out = ''
    foreach ($f in @($outFile, $errFile)) {
        if (Test-Path -LiteralPath $f) {
            $out += (Get-Content -LiteralPath $f -Raw -ErrorAction SilentlyContinue)
            Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
        }
    }
    if ($timedOut) { $out += "`n[timed out after ${TimeoutSeconds}s -- stopped]" }
    $exitCode = if ($timedOut) { -1 } else { $proc.ExitCode }
    [pscustomobject]@{ Output = [string]$out; TimedOut = $timedOut; ExitCode = $exitCode }
}

Write-Host ''
Write-Host '=== Street Advisory: Brave + Tavily search plugin one-time install ===' -ForegroundColor Cyan
Write-Host ("Log: {0}" -f $logPath) -ForegroundColor DarkGray
Write-Host ''

if (-not (Test-Path -LiteralPath $openclawCmd)) { throw "Cannot find bundled OpenClaw at $openclawCmd. Run this script from the Street Advisory drive root." }
if (-not (Test-Path -LiteralPath $configPath))  { throw "Cannot find openclaw.json at $configPath." }
if (-not (Test-Path -LiteralPath $nodeDir))     { throw "Cannot find bundled Node runtime at $nodeDir." }

# Point the CLI at the real, persistent portable config -- not an ephemeral session copy --
# since this is a one-time provisioning step, not a live agent launch.
# OPENCLAW_HOME matters as much as the two below it: without it, OpenClaw's internal
# path defaults (plugin installer cache, credentials, onboarding workspace) fall back
# to the real Windows user profile's %USERPROFILE%\.openclaw instead of staying on
# the drive -- which is exactly what caused the duplicate-plugin-id conflicts last run.
$env:OPENCLAW_HOME        = $stateDir
$env:OPENCLAW_STATE_DIR   = $stateDir
$env:OPENCLAW_CONFIG_PATH = $configPath
$env:Path                 = $nodeDir + ';' + $env:Path

Write-Log ("OpenClaw CLI: {0}" -f $openclawCmd)
Write-Log ("Config:       {0}" -f $configPath)
Write-Log ''

# The CLI refuses to touch a config it thinks shrank unexpectedly (it compares
# against an internally tracked "last-known-good" size, and our earlier direct file
# edits bypassed the mechanism that would normally re-baseline it). Run the sanctioned
# repair path first so plugin installs below aren't blocked by that stale anomaly.
Write-Log 'Validating and repairing config baseline (openclaw config validate / doctor --fix) ...' 'Yellow'
Write-Log '  (Each step below can take several minutes off a USB drive. A heartbeat line prints every 30s.)' 'DarkGray'
$r = Invoke-OpenClawBounded -Arguments @('config','validate') -TimeoutSeconds 480
Add-Content -LiteralPath $logPath -Value $r.Output -Encoding UTF8
Write-Host $r.Output
if ($r.TimedOut) { Write-Log '  config validate timed out -- continuing.' 'Yellow' }

$r = Invoke-OpenClawBounded -Arguments @('doctor','--fix','--non-interactive','--yes') -TimeoutSeconds 900
Add-Content -LiteralPath $logPath -Value $r.Output -Encoding UTF8
Write-Host $r.Output
if ($r.TimedOut) {
    Write-Log '  doctor --fix did not finish within 15 min -- stopped and moving on. (Known upstream quirk: it can hang after finishing its work.)' 'Yellow'
} else {
    Write-Log ("  doctor --fix finished (exit code {0})." -f $r.ExitCode) 'Green'
}
Write-Log ''

$packages = @(
    [pscustomobject]@{ Id = 'brave';  Package = '@openclaw/brave-plugin'  },
    [pscustomobject]@{ Id = 'tavily'; Package = '@openclaw/tavily-plugin' }
)

$installResults = @()
foreach ($p in $packages) {
    Write-Log ("Installing {0} ..." -f $p.Package) 'Yellow'
    $r = Invoke-OpenClawBounded -Arguments @('plugins','install',$p.Package) -TimeoutSeconds 1500
    Add-Content -LiteralPath $logPath -Value $r.Output -Encoding UTF8
    Write-Host $r.Output
    $ok = (-not $r.TimedOut) -and ($r.ExitCode -eq 0)
    $installResults += [pscustomobject]@{ Id = $p.Id; Package = $p.Package; InstallOk = $ok }
    if ($r.TimedOut) { Write-Log ("  -> {0} install timed out." -f $p.Id) 'Red' }
    elseif ($ok) { Write-Log ("  -> {0} install command completed." -f $p.Id) 'Green' }
    else { Write-Log ("  -> {0} install command reported a problem -- see output above." -f $p.Id) 'Red' }
}
Write-Log ''

# Find where each package actually landed on disk (folder name includes a generated
# hash suffix, same pattern as the existing exa/parallel/duckduckgo installs) and make
# sure openclaw.json's plugins.load.paths points at it -- without that, the gateway
# will never attempt to load it even though it's enabled.
Write-Log 'Locating installed plugin folders...'
$foundPaths = @{}
foreach ($p in $packages) {
    $match = Get-ChildItem -LiteralPath $projectsDir -Directory -Filter ('openclaw-' + $p.Id + '-plugin-*') -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($null -ne $match) {
        $pluginDir = Join-Path $match.FullName ('node_modules\@openclaw\' + $p.Id + '-plugin')
        if (Test-Path -LiteralPath $pluginDir) {
            $foundPaths[$p.Id] = $pluginDir
            Write-Log ("  {0} -> {1}" -f $p.Id, $pluginDir) 'Green'
        } else {
            Write-Log ("  {0}: install folder found ({1}) but expected package path is missing: {2}" -f $p.Id, $match.FullName, $pluginDir) 'Red'
        }
    } else {
        Write-Log ("  {0}: no install folder found under {1} -- install likely failed above." -f $p.Id, $projectsDir) 'Red'
    }
}
Write-Log ''

if ($foundPaths.Count -gt 0) {
    Write-Log 'Updating openclaw.json plugins.load.paths ...'
    $configRaw = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
    $config = $configRaw | ConvertFrom-Json
    if ($null -eq $config.plugins.load) {
        $config.plugins | Add-Member -NotePropertyName 'load' -NotePropertyValue ([pscustomobject]@{ paths = @() }) -Force
    }
    $existing = @($config.plugins.load.paths)
    foreach ($id in $foundPaths.Keys) {
        $path = $foundPaths[$id]
        if ($existing -notcontains $path) {
            $existing += $path
            Write-Log ("  added load path for {0}" -f $id) 'Green'
        } else {
            Write-Log ("  load path for {0} already present" -f $id) 'DarkGray'
        }
    }
    $config.plugins.load.paths = $existing
    # Back up the config we're about to change, then write atomically-ish (temp + move).
    $backupPath = $configPath + ('.pre-brave-tavily-install-' + (Get-Date -Format 'yyyyMMddHHmmss'))
    Copy-Item -LiteralPath $configPath -Destination $backupPath -Force
    Write-Log ("  backed up prior config to {0}" -f $backupPath) 'DarkGray'
    $tmpPath = $configPath + '.tmp'
    ($config | ConvertTo-Json -Depth 30) | Set-Content -LiteralPath $tmpPath -Encoding UTF8
    Move-Item -LiteralPath $tmpPath -Destination $configPath -Force
    Write-Log '  openclaw.json updated.' 'Green'
} else {
    Write-Log 'Skipping config update -- no newly installed plugin folders were found.' 'Red'
}
Write-Log ''

Write-Log 'Checking plugin readiness (openclaw plugins list --json) ...'
$r = Invoke-OpenClawBounded -Arguments @('plugins','list','--json') -TimeoutSeconds 480
Add-Content -LiteralPath $logPath -Value $r.Output -Encoding UTF8
Write-Host $r.Output
if ($r.TimedOut) { Write-Log '  plugins list timed out.' 'Red' }
Write-Log ''

Write-Log 'Running a simple live search check (openclaw infer web search) ...'
$r = Invoke-OpenClawBounded -Arguments @('infer','web','search','--query','Street Advisory Brave Tavily provisioning canary','--json') -TimeoutSeconds 600
Add-Content -LiteralPath $logPath -Value $r.Output -Encoding UTF8
Write-Host $r.Output
$searchOk = (-not $r.TimedOut) -and ($r.Output -match '"results"' -or $r.Output -match '"success"\s*:\s*true')
if ($r.TimedOut) { Write-Log '  search check timed out.' 'Red' }
Write-Log ''

Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Log '=== SUMMARY ===' 'Cyan'
foreach ($r in $installResults) {
    $ready = if ($foundPaths.ContainsKey($r.Id)) { 'plugin files found' } else { 'plugin files NOT found' }
    Write-Log ("{0,-8} install-command-ok={1,-5}  {2}" -f $r.Id, $r.InstallOk, $ready)
}
Write-Log ("live search canary: {0}" -f $(if ($searchOk) { 'PASS' } else { 'could not confirm -- check log' })) $(if ($searchOk) { 'Green' } else { 'Yellow' })
Write-Log ''
Write-Log ("Full log saved to: {0}" -f $logPath) 'DarkGray'
Write-Log ''
Write-Log 'You can close this window, or run START-STREET-PORTABLE.bat now.' 'Cyan'
