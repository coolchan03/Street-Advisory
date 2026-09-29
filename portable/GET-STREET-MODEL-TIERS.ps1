# Street Advisory: install the smaller backup models (model tiers) onto this drive.
#
#   T2  same DeepSeek R1 Distill Llama 8B, 4-bit   (~4.9 GB)
#   T3  Qwen3 4B, 4-bit                            (~2.6 GB)
#   T4  Llama 3.2 3B, 4-bit, emergency only        (~2.0 GB, never used for learning)
#
# Each model is taken from this PC's own Ollama store when it is already there
# (no download), otherwise downloaded with the drive's own Ollama. It is then
# saved on the drive under Street's tier name (street-t2 / street-t3 / street-t4)
# and given a one-line test. The primary model is never touched.
# Street must be closed; the .bat wrapper closes it first.
[CmdletBinding()]
param([switch]$Yes)

$ErrorActionPreference = 'Stop'
$Root = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\')
$ModelsRoot = Join-Path $Root 'OllamaModels'
$OllamaExe = Join-Path $Root 'Runtime\Ollama\ollama.exe'
$CatalogPath = Join-Path $Root 'Application\data\model-tiers.json'
$Port = 11436
$BaseUrl = 'http://127.0.0.1:' + $Port
$LogPath = Join-Path $Root ('PortableDiagnostics\model-tiers-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')

function Write-Log([string]$Text, [string]$Color = 'Gray') {
    Write-Host $Text -ForegroundColor $Color
    try { Add-Content -LiteralPath $LogPath -Value ((Get-Date).ToString('HH:mm:ss') + ' ' + $Text) -Encoding UTF8 } catch {}
}

function Get-ManifestRelative([string]$Model) {
    $name = $Model; $tag = 'latest'
    if ($Model -match '^(?<n>.+):(?<t>[^:/]+)$') { $name = $Matches['n']; $tag = $Matches['t'] }
    if ($name -match '^[^/]+\.[^/]+/') { $rel = $name.Replace('/', '\') }             # e.g. hf.co\user\repo
    elseif ($name -match '/') { $rel = 'registry.ollama.ai\' + $name.Replace('/', '\') }
    else { $rel = 'registry.ollama.ai\library\' + $name }
    return ('manifests\' + $rel + '\' + $tag)
}

function Test-ModelInstalled([string]$Store, [string]$Model) {
    return (Test-Path -LiteralPath (Join-Path $Store (Get-ManifestRelative $Model)) -PathType Leaf)
}

function Copy-FromHostStore([string]$Model) {
    # Copies manifest + blobs from this PC's %USERPROFILE%\.ollama\models when present.
    $hostStore = Join-Path $env:USERPROFILE '.ollama\models'
    if (-not (Test-ModelInstalled $hostStore $Model)) { return $false }
    $rel = Get-ManifestRelative $Model
    $manifestPath = Join-Path $hostStore $rel
    $manifest = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
    $digests = @($manifest.config.digest) + @($manifest.layers | ForEach-Object { $_.digest })
    foreach ($d in $digests) {
        if ([string]::IsNullOrWhiteSpace([string]$d)) { continue }
        $blobName = ([string]$d).Replace(':', '-')
        $src = Join-Path $hostStore ('blobs\' + $blobName)
        $dst = Join-Path $ModelsRoot ('blobs\' + $blobName)
        if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { Write-Log ('    this PC''s copy is incomplete (missing ' + $blobName + '); will download instead') 'Yellow'; return $false }
        if ((Test-Path -LiteralPath $dst -PathType Leaf) -and (Get-Item -LiteralPath $dst).Length -eq (Get-Item -LiteralPath $src).Length) { continue }
        Write-Log ('    copying ' + $blobName + ' (' + [Math]::Round((Get-Item -LiteralPath $src).Length / 1GB, 2) + ' GB)...') 'DarkGray'
        Copy-Item -LiteralPath $src -Destination ($dst + '.partial') -Force
        Move-Item -LiteralPath ($dst + '.partial') -Destination $dst -Force
    }
    $dstManifest = Join-Path $ModelsRoot $rel
    New-Item -ItemType Directory -Path (Split-Path -Parent $dstManifest) -Force | Out-Null
    Copy-Item -LiteralPath $manifestPath -Destination $dstManifest -Force
    return $true
}

function Invoke-Ollama([string[]]$Arguments, [int]$TimeoutSeconds = 7200) {
    $env:OLLAMA_HOST = '127.0.0.1:' + $Port
    $env:OLLAMA_MODELS = $ModelsRoot
    $p = Start-Process -FilePath $OllamaExe -ArgumentList $Arguments -NoNewWindow -PassThru
    $null = $p.Handle
    if (-not $p.WaitForExit($TimeoutSeconds * 1000)) { try { $p.Kill() } catch {}; throw ('ollama ' + ($Arguments -join ' ') + ' timed out') }
    return [int]$p.ExitCode
}

# ---- checks ---------------------------------------------------------------
New-Item -ItemType Directory -Path (Split-Path -Parent $LogPath) -Force | Out-Null
if (-not (Test-Path -LiteralPath $OllamaExe -PathType Leaf)) { Write-Log ('[ERROR] The drive''s Ollama is missing: ' + $OllamaExe) 'Red'; exit 2 }
if (-not (Test-Path -LiteralPath $CatalogPath -PathType Leaf)) { Write-Log ('[ERROR] Model tier list is missing: ' + $CatalogPath) 'Red'; exit 2 }
$catalog = [IO.File]::ReadAllText($CatalogPath) | ConvertFrom-Json
$tiers = @($catalog.tiers | Where-Object { [string]$_.id -ne 'T1' -and $null -ne $_.profile })

$drive = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Root))
$freeGB = [Math]::Round($drive.AvailableFreeSpace / 1GB, 1)
Write-Log '==============================================================================='
Write-Log '  Street Advisory model tiers' 'Cyan'
Write-Log '==============================================================================='
Write-Log ('  Free space on the drive: ' + $freeGB + ' GB')
$todo = @()
foreach ($t in $tiers) {
    $tierTag = [string]$t.profile.runtimeModel
    $installed = Test-ModelInstalled $ModelsRoot $tierTag
    Write-Log ('  ' + [string]$t.id + '  ' + [string]$t.label + '  ~' + [string]$t.approxGB + ' GB  -> ' + $(if ($installed) { 'already installed' } else { 'not installed' }))
    if (-not $installed) { $todo += $t }
}
if ($todo.Count -eq 0) { Write-Log ''; Write-Log 'All backup models are already installed. Nothing to do.' 'Green'; exit 0 }
$needGB = ($todo | Measure-Object -Property approxGB -Sum).Sum + 1
Write-Log ''
Write-Log ('  To install: ' + (($todo | ForEach-Object { [string]$_.id }) -join ', ') + '  (needs about ' + [Math]::Round($needGB, 1) + ' GB including working space)')
if (-not $Yes) {
    $answer = Read-Host 'Type Y and press Enter to install them, or just press Enter to stop'
    if ($answer -notmatch '^(?i)y') { Write-Log 'Stopped -- nothing was changed.'; exit 0 }
}

# ---- private Ollama on a spare port ----------------------------------------
$env:OLLAMA_HOST = '127.0.0.1:' + $Port
$env:OLLAMA_MODELS = $ModelsRoot
$server = Start-Process -FilePath $OllamaExe -ArgumentList @('serve') -WindowStyle Hidden -PassThru
$failed = 0
try {
    $ready = $false
    for ($i = 0; $i -lt 90; $i++) {
        try { Invoke-RestMethod -Uri ($BaseUrl + '/api/version') -TimeoutSec 3 | Out-Null; $ready = $true; break } catch { Start-Sleep -Seconds 2 }
    }
    if (-not $ready) { throw 'The drive''s Ollama did not start.' }

    foreach ($t in $todo) {
        $id = [string]$t.id; $source = [string]$t.pullSource; $target = [string]$t.profile.runtimeModel
        Write-Log ''
        Write-Log ('--- ' + $id + ': ' + [string]$t.label) 'Cyan'
        try {
            $drive.Refresh()
            $freeNow = $drive.AvailableFreeSpace / 1GB
            if ($freeNow -lt ([double]$t.approxGB + 0.5)) { throw ('not enough free space (' + [Math]::Round($freeNow, 1) + ' GB free)') }
            if (Test-ModelInstalled $ModelsRoot $source) {
                Write-Log '    already on the drive under its original name'
            } elseif (Copy-FromHostStore $source) {
                Write-Log '    copied from this PC''s Ollama (no download needed)' 'Green'
            } else {
                Write-Log ('    downloading ' + $source + ' ...')
                $rc = Invoke-Ollama @('pull', $source)
                if ($rc -ne 0) { throw ('download failed (exit ' + $rc + ')') }
            }
            $rc = Invoke-Ollama @('cp', $source, $target) 600
            if ($rc -ne 0 -or -not (Test-ModelInstalled $ModelsRoot $target)) { throw ('could not save it as ' + $target) }
            $rc = Invoke-Ollama @('rm', $source) 600   # keeps the files; only the extra name is removed
            Write-Log ('    testing ' + $target + ' ...')
            $body = @{ model = $target; prompt = 'Reply with exactly: OK'; stream = $false; options = @{ num_predict = 8; num_ctx = 2048; temperature = 0 } } | ConvertTo-Json -Depth 5 -Compress
            $resp = Invoke-RestMethod -Method Post -Uri ($BaseUrl + '/api/generate') -ContentType 'application/json' -Body $body -TimeoutSec 900
            if ([string]::IsNullOrWhiteSpace([string]$resp.response)) { throw 'the model loaded but returned no text' }
            Write-Log ('    ' + $id + ' installed and working (' + $target + ').') 'Green'
        } catch {
            $failed++
            Write-Log ('    [FAIL] ' + $id + ': ' + $_.Exception.Message) 'Red'
        }
    }
} finally {
    try { Invoke-RestMethod -Method Post -Uri ($BaseUrl + '/api/generate') -ContentType 'application/json' -Body '{"model":"","keep_alive":0}' -TimeoutSec 5 | Out-Null } catch {}
    try { if (-not $server.HasExited) { & taskkill.exe /PID $server.Id /T /F 2>&1 | Out-Null } } catch {}
    Remove-Item Env:OLLAMA_HOST -ErrorAction SilentlyContinue
    Remove-Item Env:OLLAMA_MODELS -ErrorAction SilentlyContinue
}
Write-Log ''
if ($failed -eq 0) {
    Write-Log 'Done. Street now picks the right model for each computer automatically at startup.' 'Green'
    Write-Log 'Use SET-STREET-MODEL-TIER.bat if you ever want to force a tier on this computer.'
    exit 0
}
Write-Log ('Finished with ' + $failed + ' problem(s). Log: ' + $LogPath) 'Yellow'
exit 1
