[CmdletBinding()]
param([string]$PortableRoot='',[switch]$NoPause)
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($PortableRoot)){$PortableRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))}else{$PortableRoot=[IO.Path]::GetFullPath($PortableRoot)}
$models=Join-Path $PortableRoot 'OllamaModels'
$blobs=Join-Path $models 'blobs'
if(-not(Test-Path -LiteralPath $blobs -PathType Container)){throw ('DEEP-MODEL-VERIFICATION: model blob directory missing: '+$blobs)}
$records=New-Object 'System.Collections.Generic.List[object]';$fail=0
foreach($file in @(Get-ChildItem -LiteralPath $blobs -File -Filter 'sha256-*' -ErrorAction Stop)){
    $expected=([string]$file.Name).Substring(7).ToLowerInvariant()
    if($expected -notmatch '^[0-9a-f]{64}$'){continue}
    $actual=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $ok=($actual -eq $expected);if(-not $ok){$fail++}
    $records.Add([pscustomobject]@{file=$file.Name;bytes=[int64]$file.Length;expected=$expected;actual=$actual;success=$ok})
}
$receipt=[pscustomobject]@{schemaVersion=1;checkedAt=(Get-Date).ToString('o');status=$(if($fail -eq 0){'PASS'}else{'FAIL'});files=$records.Count;failures=$fail;records=@($records.ToArray())}
$outDir=Join-Path $PortableRoot 'StreetAdvisoryData\portable-certification';New-Item -ItemType Directory -Path $outDir -Force|Out-Null
$out=Join-Path $outDir 'DEEP-MODEL-VERIFICATION-LATEST.json';[IO.File]::WriteAllText($out,(($receipt|ConvertTo-Json -Depth 6)+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
if($fail -gt 0){throw ('DEEP-MODEL-VERIFICATION: '+[string]$fail+' model blob hash mismatch(es). Receipt: '+$out)}
Write-Host ('DEEP-MODEL-VERIFICATION: PASS | files='+[string]$records.Count+' | receipt='+$out) -ForegroundColor Green
if(-not $NoPause){Read-Host 'Press Enter to continue'|Out-Null}
return $receipt
