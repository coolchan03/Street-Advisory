# Street Advisory: publish the CODE to GitHub (https://github.com/coolchan03/Street-Advisory).
#
# What goes up (code only, a few MB):
#   portable\  -> this drive's launcher scripts + the Application folder (the live, fixed code)
#   source\    -> E:\Codex Projects\Street Advisory\Street-Advisory-v25.9-F128-... (the main source package)
#
# What never goes up: AI models, bundled runtimes, OpenClaw state (API keys and tokens),
# your learned knowledge (StreetAdvisoryData), PC backups (HostArchive), diagnostics,
# zips, and anything that looks like a key. The script refuses to push if it finds a key.
#
# The local git copy lives on this drive (next to the Street Advisory folder), so
# nothing is added to the PC except Git itself and your GitHub sign-in.
# Run it again any time to upload the latest changes.
[CmdletBinding()]
param(
    [string]$RepoUrl='https://github.com/coolchan03/Street-Advisory.git',
    [string]$SourcePackage='',
    [switch]$Yes
)
$ErrorActionPreference='Stop'
$DriveApp=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')).TrimEnd('\')  # E:\Street Advisory
$DriveRoot=[IO.Path]::GetPathRoot($DriveApp)                               # E:\
$Repo=Join-Path $DriveRoot 'Street-Advisory-GitHub'
if([string]::IsNullOrWhiteSpace($SourcePackage)){
    $codex=Join-Path $DriveRoot 'Codex Projects\Street Advisory'
    $foundPackages=@(Get-ChildItem -LiteralPath $codex -Directory -Filter 'Street-Advisory-*' -ErrorAction SilentlyContinue|Sort-Object LastWriteTime -Descending|Select-Object -First 1)
    $SourcePackage=if($foundPackages.Count -gt 0){[string]$foundPackages[0].FullName}else{''}
}

function Say([string]$Text,[string]$Color='Gray'){Write-Host $Text -ForegroundColor $Color}
function Stop-Publish([string]$Text){Say ('[STOPPED] '+$Text) 'Red';Say 'Nothing was uploaded.' 'Red';exit 1}

# Git with this repo marked safe (exFAT drives have no file owner, which Git otherwise rejects).
function Invoke-Git {
    $safe='safe.directory='+($Repo -replace '\\','/')
    $previous=$ErrorActionPreference;$ErrorActionPreference='Continue'
    try{$output=& git -c $safe -C $Repo @args 2>&1|ForEach-Object{[string]$_}}finally{$ErrorActionPreference=$previous}
    return [pscustomobject]@{Code=$LASTEXITCODE;Text=($output -join [Environment]::NewLine)}
}

function Invoke-Robocopy([string]$From,[string]$To,[string[]]$Extra){
    $previous=$ErrorActionPreference;$ErrorActionPreference='Continue'
    try{& robocopy.exe $From $To @Extra /R:1 /W:1 /NP /NFL /NDL /NJH /NJS|Out-Null}finally{$ErrorActionPreference=$previous}
    if($LASTEXITCODE -ge 8){Stop-Publish ('copying '+$From+' failed (robocopy code '+$LASTEXITCODE+')')}
}

Say '==============================================================================='
Say '  Publish Street Advisory code to GitHub' 'Cyan'
Say '==============================================================================='
Say ('  GitHub repo : '+$RepoUrl)
Say ('  Drive code  : '+$DriveApp)
Say ('  Main source : '+$(if($SourcePackage){$SourcePackage}else{'(not found - only the drive code will be uploaded)'}))
Say ('  Local copy  : '+$Repo)
Say ''

# ---- 1. Git ----------------------------------------------------------------
if(-not(Get-Command git -ErrorAction SilentlyContinue)){
    Say 'Git is not installed. Installing it with winget (you may see a Windows prompt)...' 'Yellow'
    if(-not(Get-Command winget -ErrorAction SilentlyContinue)){Stop-Publish 'Git is missing and winget is not available. Install Git from https://git-scm.com/download/win, then run this again.'}
    & winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
    $env:Path=[Environment]::GetEnvironmentVariable('Path','Machine')+';'+[Environment]::GetEnvironmentVariable('Path','User')
    if(-not(Get-Command git -ErrorAction SilentlyContinue)){Stop-Publish 'Git was installed but is not on PATH yet. Close this window and run the script again.'}
}
Say ('Git: '+((& git --version) -join ' ')) 'DarkGray'

# ---- 2. Fresh copy of the code (only code) --------------------------------
New-Item -ItemType Directory -Path $Repo -Force|Out-Null
foreach($part in @('portable','source')){$p=Join-Path $Repo $part;if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Recurse -Force}}
$skipFiles=@('*.tmp','*.zip','*.gguf','*.log','*.pyc','EXPORT-COMPLETE.txt','findstr.ps1','validate.ps1','HostProfile.json','portable-integrity.json','portable-integrity.sha256','sync-baseline.json','search-plugin-keys*.json','openclaw.json*','Street-Advisory-*-FULL-SOURCE.txt')
$skipDirs=@('__pycache__','node_modules','.git','.portable-runtime')
Say 'Copying the drive code...' 'Cyan'
Invoke-Robocopy $DriveApp (Join-Path $Repo 'portable') (@('*.ps1','*.bat','*.py','*.sh','*.txt','*.md','/LEV:1','/XF')+$skipFiles)
Invoke-Robocopy (Join-Path $DriveApp 'Application') (Join-Path $Repo 'portable\Application') (@('/E','/XF')+$skipFiles+@('/XD')+$skipDirs)
if($SourcePackage -and (Test-Path -LiteralPath $SourcePackage -PathType Container)){
    Say 'Copying the main source package...' 'Cyan'
    Invoke-Robocopy $SourcePackage (Join-Path $Repo 'source') (@('/E','/XF')+$skipFiles+@('/XD')+$skipDirs)
}

$gitignore=@'
# Street Advisory: never upload models, runtimes, private state, learned knowledge or backups.
OllamaModels/
Runtime/
OpenClawState/
OpenClawManual/
Shortcuts/
OpenClawBackup/
OpenClawPortable/
HostArchive/
StreetAdvisoryData/
PortableDiagnostics/
sync-reports/
.portable-runtime/
*.gguf
*.zip
*.tmp
*.log
__pycache__/
node_modules/
openclaw.json*
search-plugin-keys*.json
'@
[IO.File]::WriteAllText((Join-Path $Repo '.gitignore'),$gitignore,(New-Object Text.UTF8Encoding($false)))
# keep every file byte-for-byte (the .bat files must keep Windows line endings)
[IO.File]::WriteAllText((Join-Path $Repo '.gitattributes'),"* -text`n",(New-Object Text.UTF8Encoding($false)))
$readme=@'
# Street Advisory

Portable AI learning appliance (Windows, runs from a flash drive).

- `portable/` - the code as it runs on the drive: the launcher scripts at the drive root and the `Application` folder.
- `source/` - the main source package this was built from.

Not included on purpose: AI models, bundled runtimes (Ollama, OpenClaw, Node, Python), OpenClaw state and API keys,
learned knowledge, and PC backups. Those stay on the drive.
'@
[IO.File]::WriteAllText((Join-Path $Repo 'README.md'),$readme,(New-Object Text.UTF8Encoding($false)))

# ---- 3. Safety scan: no keys, no huge files --------------------------------
Say 'Checking for API keys, tokens and oversized files...' 'Cyan'
$knownSecrets=New-Object 'System.Collections.Generic.List[string]'
function Add-Secrets($Node,[string]$Name){
    if($null -eq $Node){return}
    if($Node -is [string]){if($Name -match '(?i)(key|token|secret|password|auth)' -and $Node.Length -ge 16 -and $Node -match '\d' -and $Node -notmatch '\s' -and $Node -notmatch '^\$\{'){$knownSecrets.Add($Node)};return}
    if($Node -is [System.Collections.IEnumerable] -and -not($Node -is [string])){foreach($i in $Node){Add-Secrets $i $Name};return}
    if($Node -is [pscustomobject]){foreach($prop in $Node.PSObject.Properties){Add-Secrets $prop.Value $prop.Name}}
}
foreach($secretFile in @('OpenClawState\openclaw.json','OpenClawState\search-plugin-keys.pending.json')){
    $sp=Join-Path $DriveApp $secretFile
    if(Test-Path -LiteralPath $sp -PathType Leaf){try{Add-Secrets ([IO.File]::ReadAllText($sp)|ConvertFrom-Json) ''}catch{Say ('  (could not read '+$secretFile+' for the key check)') 'Yellow'}}
}
$patterns=[ordered]@{'Tavily key'='tvly-[A-Za-z0-9_-]{16,}';'Brave key'='\bBSA[A-Za-z0-9_-]{20,}';'OpenAI-style key'='\bsk-[A-Za-z0-9_-]{20,}';'GitHub token'='\bgh[pousr]_[A-Za-z0-9]{30,}';'AWS key'='\bAKIA[0-9A-Z]{16}\b';'private key'='-----BEGIN [A-Z ]*PRIVATE KEY-----'}
$problems=New-Object 'System.Collections.Generic.List[string]'
foreach($file in @(Get-ChildItem -LiteralPath $Repo -Recurse -File -Force|Where-Object{$_.FullName -notmatch '\\\.git\\'})){
    $rel=$file.FullName.Substring($Repo.Length+1)
    if($file.Length -gt 90MB){$problems.Add($rel+' is too big for GitHub ('+[Math]::Round($file.Length/1MB)+' MB)');continue}
    if($file.Length -gt 20MB){continue}
    $text=$null;try{$text=[IO.File]::ReadAllText($file.FullName)}catch{continue}
    foreach($s in $knownSecrets){if($text.Contains($s)){$problems.Add($rel+' contains one of your real API keys/tokens')}}
    foreach($k in $patterns.Keys){if([regex]::IsMatch($text,$patterns[$k])){$problems.Add($rel+' looks like it contains a '+$k)}}
}
if($problems.Count -gt 0){
    foreach($p in ($problems|Select-Object -Unique)){Say ('  - '+$p) 'Red'}
    Stop-Publish 'Remove those from the files above (or tell Claude), then run this again.'
}
$fileCount=@(Get-ChildItem -LiteralPath $Repo -Recurse -File -Force|Where-Object{$_.FullName -notmatch '\\\.git\\'}).Count
$sizeMB=[Math]::Round((@(Get-ChildItem -LiteralPath $Repo -Recurse -File -Force|Where-Object{$_.FullName -notmatch '\\\.git\\'})|Measure-Object Length -Sum).Sum/1MB,1)
Say ('  OK: '+$fileCount+' files, '+$sizeMB+' MB, no keys found.') 'Green'

# ---- 4. Commit ---------------------------------------------------------------
if(-not(Test-Path -LiteralPath (Join-Path $Repo '.git'))){
    $r=Invoke-Git init -b main;if($r.Code -ne 0){$r=Invoke-Git init;[void](Invoke-Git checkout -b main)}
}
if([string]::IsNullOrWhiteSpace((Invoke-Git config user.name).Text)){[void](Invoke-Git config user.name 'coolchan03')}
if([string]::IsNullOrWhiteSpace((Invoke-Git config user.email).Text)){[void](Invoke-Git config user.email 'coolchan03@users.noreply.github.com')}
[void](Invoke-Git config core.autocrlf false)
$remote=Invoke-Git remote get-url origin
if($remote.Code -ne 0){[void](Invoke-Git remote add origin $RepoUrl)}elseif($remote.Text.Trim() -ne $RepoUrl){[void](Invoke-Git remote set-url origin $RepoUrl)}
[void](Invoke-Git add -A)
$status=Invoke-Git status --porcelain
if([string]::IsNullOrWhiteSpace($status.Text)){Say 'No changes since the last upload.' 'DarkGray'}
else{
    $changed=@($status.Text -split "`r?`n"|Where-Object{$_}).Count
    Say ('Changed files: '+$changed) 'Cyan'
    if(-not $Yes){
        $answer=Read-Host 'Type Y and press Enter to upload to GitHub'
        if($answer -notmatch '^(?i)y'){Stop-Publish 'you chose not to upload.'}
    }
    $c=Invoke-Git commit -m ('Street Advisory code update '+(Get-Date -Format 'yyyy-MM-dd HH:mm'))
    if($c.Code -ne 0){Stop-Publish ('git commit failed: '+$c.Text)}
}

# ---- 5. Push (a browser window may open once to sign in to GitHub) ----------
Say 'Uploading to GitHub (sign in if a browser window opens)...' 'Cyan'
$push=Invoke-Git push -u origin main
if($push.Code -ne 0 -and $push.Text -match '(?i)(rejected|fetch first|non-fast-forward)'){
    Say 'GitHub already has files (for example a README made on the website); merging them in...' 'Yellow'
    $pull=Invoke-Git pull origin main --allow-unrelated-histories --no-edit -X ours
    if($pull.Code -ne 0){Stop-Publish ('could not merge what is already on GitHub: '+$pull.Text)}
    $push=Invoke-Git push -u origin main
}
if($push.Code -ne 0){
    if($push.Text -match '(?i)(not found|repository .* does not exist)'){Stop-Publish ('GitHub says the repository does not exist. Create it first at https://github.com/new (name: Street-Advisory, Private recommended), then run this again.')}
    Stop-Publish ('push failed: '+$push.Text)
}
Say ''
Say ('Done. Your code is at '+($RepoUrl -replace '\.git$','')) 'Green'
exit 0
