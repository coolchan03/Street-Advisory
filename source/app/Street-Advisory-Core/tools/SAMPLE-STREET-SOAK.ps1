[CmdletBinding()]
param(
    [int]$IntervalSeconds=60,
    [double]$DurationHours=24,
    [string]$OutputCsv='',
    [string]$ControllerPattern='RUN-STREET-(?:UNATTENDED|SUPERVISED|SOLO-LOOP|REGULAR-CYCLE)'
)
# Samples the learning controller once per interval into a CSV that tools\soak\soak_analyze.py judges (leaks, disk burn, stalls).
# Run it in a second window during a real 24h run:  powershell -File tools\SAMPLE-STREET-SOAK.ps1
$ErrorActionPreference='Stop'
$packRoot=Split-Path -Parent $PSScriptRoot
. (Join-Path $packRoot 'lib\ReleaseProfile.ps1')
$stateHome=Get-StreetAdvisoryHome
if([string]::IsNullOrWhiteSpace($OutputCsv)){$OutputCsv=Join-Path $stateHome ('runtime\soak-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.csv')}
New-Item -ItemType Directory -Path (Split-Path -Parent $OutputCsv) -Force|Out-Null
[System.IO.File]::WriteAllText($OutputCsv,'utc,controller_alive,working_set_mb,handles,threads,home_files,home_mb,free_disk_gb,cycles'+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
$statePath=Join-Path $stateHome 'learning\state.json'
$deadline=(Get-Date).AddHours($DurationHours)
Write-Host ('Sampling every '+$IntervalSeconds+'s for '+$DurationHours+'h -> '+$OutputCsv)
while((Get-Date) -lt $deadline){
    $alive=0;$ws=0.0;$handles=0;$threads=0
    try{
        $procs=@(Get-CimInstance Win32_Process -ErrorAction Stop|Where-Object{$_.CommandLine -match $ControllerPattern -and $_.Name -match '^(?:powershell|pwsh)'})
        foreach($p in $procs){$gp=Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue;if($null -ne $gp){$alive=1;$ws+=$gp.WorkingSet64/1MB;$handles+=$gp.HandleCount;$threads+=$gp.Threads.Count}}
    }catch{}
    $files=0;$bytes=0
    try{$items=@(Get-ChildItem -LiteralPath $stateHome -Recurse -File -ErrorAction SilentlyContinue);$files=$items.Count;$bytes=($items|Measure-Object Length -Sum).Sum}catch{}
    $free=0.0
    try{$free=(New-Object System.IO.DriveInfo ([System.IO.Path]::GetPathRoot($stateHome))).AvailableFreeSpace/1GB}catch{}
    $cycles=0
    try{if(Test-Path -LiteralPath $statePath -PathType Leaf){$st=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json;$cycles=[int]$st.webCycleCount+[int]$st.documentSectionCount+[int]$st.managerReviewCount}}catch{}
    $line=[string]::Format([System.Globalization.CultureInfo]::InvariantCulture,'{0},{1},{2:F1},{3},{4},{5},{6:F1},{7:F2},{8}',[datetime]::UtcNow.ToString('o'),$alive,$ws,$handles,$threads,$files,($bytes/1MB),$free,$cycles)
    [System.IO.File]::AppendAllText($OutputCsv,$line+[Environment]::NewLine,(New-Object System.Text.UTF8Encoding($false)))
    Start-Sleep -Seconds $IntervalSeconds
}
Write-Host ('Sampling finished. Analyze with:  python tools\soak\soak_analyze.py "'+$OutputCsv+'"')
