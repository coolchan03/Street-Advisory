# v25.9: independent page-reading fallbacks. Search discovery and page reading are
# deliberately separate so a Firecrawl quota or OpenClaw fetch failure cannot sink
# an otherwise healthy research cycle.

function Test-StreetResearchPublicIpAddress {
    param([Parameter(Mandatory=$true)][Net.IPAddress]$Address)
    if([Net.IPAddress]::IsLoopback($Address)){return $false}
    if($Address.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork){
        $b=$Address.GetAddressBytes()
        if($b[0] -eq 10 -or $b[0] -eq 127 -or ($b[0] -eq 169 -and $b[1] -eq 254) -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or ($b[0] -eq 192 -and $b[1] -eq 168) -or ($b[0] -eq 0) -or ($b[0] -ge 224)){return $false}
        return $true
    }
    if($Address.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetworkV6){
        if($Address.IsIPv6LinkLocal -or $Address.IsIPv6SiteLocal -or $Address.IsIPv6Multicast){return $false}
        $bytes=$Address.GetAddressBytes()
        # fc00::/7 unique-local and ::/128 unspecified are never public research targets.
        if(($bytes[0] -band 0xFE) -eq 0xFC -or $Address.Equals([Net.IPAddress]::IPv6Any)){return $false}
        return $true
    }
    return $false
}

function Test-StreetResearchPublicUri {
    param([Parameter(Mandatory=$true)][Uri]$Uri)
    if(-not $Uri.IsAbsoluteUri -or $Uri.Scheme -cne 'https' -or -not[string]::IsNullOrWhiteSpace($Uri.UserInfo)){return $false}
    if(-not $Uri.IsDefaultPort -and $Uri.Port -ne 443){return $false}
    $researchHost=([string]$Uri.DnsSafeHost).Trim().ToLowerInvariant()
    if([string]::IsNullOrWhiteSpace($researchHost) -or $researchHost -eq 'localhost' -or $researchHost.EndsWith('.localhost')){return $false}
    $parsed=$null
    if([Net.IPAddress]::TryParse($researchHost,[ref]$parsed)){return (Test-StreetResearchPublicIpAddress -Address $parsed)}
    try{
        $addresses=@([Net.Dns]::GetHostAddresses($researchHost))
        if($addresses.Count -eq 0){return $false}
        foreach($address in $addresses){if(-not(Test-StreetResearchPublicIpAddress -Address $address)){return $false}}
        return $true
    }catch{return $false}
}

function Invoke-StreetBoundedHttpText {
    param(
        [Parameter(Mandatory=$true)][string]$Url,
        [ValidateRange(1,60)][int]$TimeoutSeconds=30,
        [ValidateRange(1024,10485760)][int]$MaximumBytes=5242880,
        [ValidateRange(100,200000)][int]$MaximumCharacters=30000,
        [string]$UserAgent='Mozilla/5.0 StreetAdvisory/25.9'
    )
    $uri=$null
    try{$uri=[Uri]$Url}catch{return [pscustomobject]@{Success=$false;Provider='direct-http';Evidence='';Failure=('invalid URL: '+$Url);Elapsed=[timespan]::Zero}}
    if(-not(Test-StreetResearchPublicUri -Uri $uri)){return [pscustomobject]@{Success=$false;Provider='direct-http';Evidence='';Failure=('URL is not an admissible public HTTPS target: '+$Url);Elapsed=[timespan]::Zero}}
    $clock=[Diagnostics.Stopwatch]::StartNew();$client=$null;$response=$null;$stream=$null;$cts=$null
    try{
        Add-Type -AssemblyName System.Net.Http
        $handler=[System.Net.Http.HttpClientHandler]::new()
        # Redirects are handled explicitly below so every hop is revalidated
        # against the same public-only SSRF boundary as the original target.
        $handler.AllowAutoRedirect=$false
        $client=[System.Net.Http.HttpClient]::new($handler)
        $client.Timeout=[Threading.Timeout]::InfiniteTimeSpan
        $client.DefaultRequestHeaders.UserAgent.ParseAdd($UserAgent)
        $cts=[Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds($TimeoutSeconds))
        $current=$uri
        for($redirectCount=0;$redirectCount -le 5;$redirectCount++){
            if(-not(Test-StreetResearchPublicUri -Uri $current)){throw ('redirect target is not an admissible public HTTPS URL: '+$current.AbsoluteUri)}
            if($null -ne $response){$response.Dispose();$response=$null}
            $response=$client.GetAsync($current,[System.Net.Http.HttpCompletionOption]::ResponseHeadersRead,$cts.Token).GetAwaiter().GetResult()
            $status=[int]$response.StatusCode
            if($status -in @(301,302,303,307,308)){
                if($redirectCount -ge 5){throw 'redirect limit exceeded'}
                $location=$response.Headers.Location
                if($null -eq $location){throw ('HTTP '+$status+' redirect without Location header')}
                $current=if($location.IsAbsoluteUri){$location}else{[Uri]::new($current,$location)}
                continue
            }
            break
        }
        if(-not $response.IsSuccessStatusCode){throw ('HTTP '+[int]$response.StatusCode+' '+[string]$response.ReasonPhrase)}
        $stream=$response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $buffer=New-Object byte[] 65536
        $memory=[IO.MemoryStream]::new()
        try{
            while(($read=$stream.ReadAsync($buffer,0,$buffer.Length,$cts.Token).GetAwaiter().GetResult()) -gt 0){
                if(($memory.Length+$read) -gt $MaximumBytes){throw ('response exceeds '+[string]$MaximumBytes+' byte limit')}
                $memory.Write($buffer,0,$read)
            }
            $text=[Text.Encoding]::UTF8.GetString($memory.ToArray())
        }finally{$memory.Dispose()}
        if($text.Length -gt $MaximumCharacters){$text=$text.Substring(0,$MaximumCharacters)}
        if([string]::IsNullOrWhiteSpace($text)){throw 'empty response body'}
        return [pscustomobject]@{Success=$true;Provider='direct-http';Evidence=$text;Failure='';Elapsed=$clock.Elapsed}
    }catch{return [pscustomobject]@{Success=$false;Provider='direct-http';Evidence='';Failure=$_.Exception.Message;Elapsed=$clock.Elapsed}}
    finally{if($null -ne $stream){$stream.Dispose()};if($null -ne $response){$response.Dispose()};if($null -ne $cts){$cts.Dispose()};if($null -ne $client){$client.Dispose()}}
}

function Invoke-StreetJinaReaderFetch {
    param([Parameter(Mandatory=$true)][string]$Url,[int]$MaximumCharacters=30000,[int]$TimeoutSeconds=30)
    $encodedUrl=[string]$Url
    $sourceUri=$null
    try{$sourceUri=[Uri]$encodedUrl}catch{return [pscustomobject]@{Success=$false;Provider='jina-reader';Evidence='';Failure='Jina source URL is invalid.';Elapsed=[timespan]::Zero}}
    if(-not(Test-StreetResearchPublicUri -Uri $sourceUri)){return [pscustomobject]@{Success=$false;Provider='jina-reader';Evidence='';Failure='Jina source URL must be an admissible public HTTPS target.';Elapsed=[timespan]::Zero}}
    $jina='https://r.jina.ai/'+$encodedUrl
    $result=Invoke-StreetBoundedHttpText -Url $jina -TimeoutSeconds $TimeoutSeconds -MaximumCharacters $MaximumCharacters -UserAgent 'Mozilla/5.0 StreetAdvisory/25.9 JinaReader'
    $result.Provider='jina-reader'
    if([bool]$result.Success){
        $sample=([string]$result.Evidence)
        if($sample -match '(?is)performing security verification|attention required.{0,40}cloudflare|requiring captcha'){
            return [pscustomobject]@{Success=$false;Provider='jina-reader';Evidence='';Failure='Jina Reader returned an anti-bot/challenge page.';Elapsed=$result.Elapsed}
        }
    }
    return $result
}

function Invoke-StreetResearchPageFetchPortfolio {
    param(
        [Parameter(Mandatory=$true)][string]$Url,
        [ValidateRange(100,200000)][int]$MaximumCharacters=30000,
        [scriptblock]$OpenClawFetch=$null
    )
    $attempts=New-Object 'System.Collections.Generic.List[object]'
    $jina=Invoke-StreetJinaReaderFetch -Url $Url -MaximumCharacters $MaximumCharacters
    $attempts.Add($jina)
    if([bool]$jina.Success){$jina|Add-Member -NotePropertyName Attempts -NotePropertyValue @($attempts.ToArray()) -Force;return $jina}

    $direct=Invoke-StreetBoundedHttpText -Url $Url -MaximumCharacters $MaximumCharacters
    $attempts.Add($direct)
    if([bool]$direct.Success){$direct|Add-Member -NotePropertyName Attempts -NotePropertyValue @($attempts.ToArray()) -Force;return $direct}

    if($null -ne $OpenClawFetch){
        try{$oc=& $OpenClawFetch}catch{$oc=[pscustomobject]@{Success=$false;Provider='openclaw-web-fetch';Evidence='';Failure=$_.Exception.Message;Elapsed=[timespan]::Zero}}
        $attempts.Add($oc)
        if([bool]$oc.Success){$oc|Add-Member -NotePropertyName Attempts -NotePropertyValue @($attempts.ToArray()) -Force;return $oc}
    }
    $detail=(@($attempts|ForEach-Object{[string]$_.Provider+': '+[string]$_.Failure}) -join ' | ')
    return [pscustomobject]@{Success=$false;Provider='portfolio';Evidence='';Failure=$detail;Elapsed=[timespan]::Zero;Attempts=@($attempts.ToArray())}
}
