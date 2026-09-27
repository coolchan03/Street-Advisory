function Show-StreetTerminalReport {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [string]$Title='REPORT',
        [string]$Role='',
        [string]$Status='',
        [string]$Date='',
        [int]$PageSize=0
    )
    $full=[System.IO.Path]::GetFullPath($Path)
    if(-not(Test-Path -LiteralPath $full -PathType Leaf)){throw ('Report not found: '+$full)}
    $item=Get-Item -LiteralPath $full -Force -ErrorAction Stop
    if($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Report viewer accepts only a regular file.'}
    if($item.Length -gt 33554432){throw 'Report exceeds the 32 MiB terminal-viewer limit.'}
    $lines=@(Get-Content -LiteralPath $full -Encoding UTF8 -ErrorAction Stop)
    if($PageSize -le 0){try{$PageSize=[Math]::Max(8,[Console]::WindowHeight-13)}catch{$PageSize=24}}
    $PageSize=[Math]::Max(8,$PageSize)
    $pages=[Math]::Max(1,[Math]::Ceiling($lines.Count/[double]$PageSize));$page=0
    while($true){
        try{Clear-Host}catch{}
        Write-Host ('='*75) -ForegroundColor Cyan
        Write-Host (' '+$Title.ToUpperInvariant()) -ForegroundColor Cyan
        Write-Host ('='*75) -ForegroundColor Cyan
        if(-not[string]::IsNullOrWhiteSpace($Role)){Write-Host ('Role   : '+$Role)}
        if(-not[string]::IsNullOrWhiteSpace($Status)){Write-Host ('Status : '+$Status)}
        if(-not[string]::IsNullOrWhiteSpace($Date)){Write-Host ('Date   : '+$Date)}
        Write-Host ('File   : '+$full) -ForegroundColor DarkGray
        Write-Host ('Page   : '+[string]($page+1)+'/'+[string]$pages) -ForegroundColor DarkGray
        Write-Host ('-'*75)
        $start=$page*$PageSize;$end=[Math]::Min($lines.Count-1,$start+$PageSize-1)
        if($lines.Count -eq 0){Write-Host '(empty report)'}else{for($i=$start;$i -le $end;$i++){Write-Host ([string]$lines[$i])}}
        Write-Host ('-'*75)
        Write-Host '[N] Next  [P] Previous  [E] Open externally  [Enter] Return' -ForegroundColor DarkGray
        $choice=(Read-Host 'Choice').Trim().ToUpperInvariant()
        if([string]::IsNullOrWhiteSpace($choice)){return}
        if($choice -eq 'N' -and $page -lt ($pages-1)){$page++;continue}
        if($choice -eq 'P' -and $page -gt 0){$page--;continue}
        if($choice -eq 'E'){
            if(Get-Command Open-StreetHostPath -CommandType Function -ErrorAction SilentlyContinue){[void](Open-StreetHostPath -Path $full)}
            else{Write-Host 'External opener is unavailable in this host.' -ForegroundColor Yellow;[void](Read-Host 'Press Enter')}
        }
    }
}
