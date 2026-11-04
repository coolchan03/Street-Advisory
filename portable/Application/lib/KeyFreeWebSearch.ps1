# Portable no-key research transport. All provider endpoints are fixed, public HTTPS.
# Retrieved snippets are untrusted discovery hints, not accepted research evidence.
# The caller still enforces relevance, source retirement, distinct hosts, and Louis/Caine review.
function ConvertFrom-StreetKeyFreeMcpJson {
    param([AllowEmptyString()][string]$Text,[string]$RequestId='')
    if([string]::IsNullOrWhiteSpace($Text)){return $null}
    $all=New-Object 'System.Collections.Generic.List[object]'
    $trimmed=$Text.Trim()
    if($trimmed.StartsWith('{') -or $trimmed.StartsWith('[')){
        try{$decoded=$trimmed|ConvertFrom-Json -ErrorAction Stop;foreach($m in @($decoded)){$all.Add($m)}}catch{}
    }else{
        $pending=New-Object 'System.Collections.Generic.List[string]'
        foreach($line in ($Text -split '\r?\n')){
            if($line -match '^data:\s?(.*)$'){$pending.Add([string]$Matches[1]);continue}
            if([string]::IsNullOrWhiteSpace($line) -and $pending.Count -gt 0){
                try{$decoded=($pending -join [Environment]::NewLine)|ConvertFrom-Json -ErrorAction Stop;foreach($m in @($decoded)){$all.Add($m)}}catch{}
                $pending.Clear()
            }
        }
        if($pending.Count -gt 0){try{$decoded=($pending -join [Environment]::NewLine)|ConvertFrom-Json -ErrorAction Stop;foreach($m in @($decoded)){$all.Add($m)}}catch{}}
    }
    $results=@($all|Where-Object{$null -ne $_.result -or $null -ne $_.error})
    if(-not[string]::IsNullOrWhiteSpace($RequestId)){$exact=@($results|Where-Object{[string]$_.id -ceq $RequestId});if($exact.Count -gt 0){return $exact[-1]}}
    if($results.Count -gt 0){return $results[-1]}
    return $null
}
function Invoke-StreetKeyFreeMcpPost {
    param([Parameter(Mandatory=$true)]$Body,[string]$SessionId='',[string]$Protocol='2025-06-18',[int]$TimeoutSeconds=16)
    $headers=@{'Accept'='application/json, text/event-stream'}
    if($SessionId){$headers['Mcp-Session-Id']=$SessionId}
    if($Protocol){$headers['MCP-Protocol-Version']=$Protocol}
    $json=$Body|ConvertTo-Json -Depth 15 -Compress
    $response=Invoke-WebRequest -Uri 'https://search.parallel.ai/mcp' -Method Post -UseBasicParsing -MaximumRedirection 0 -TimeoutSec $TimeoutSeconds -ContentType 'application/json' -Headers $headers -Body $json -ErrorAction Stop
    return [pscustomobject]@{Content=[string]$response.Content;Session=[string]$response.Headers['Mcp-Session-Id'];Status=[int]$response.StatusCode}
}
function Invoke-StreetParallelFreeNativeSearch {
    param([Parameter(Mandatory=$true)][string]$Query,[int]$TimeoutSeconds=18,[int]$MaximumResults=10)
    $initId=[guid]::NewGuid().ToString('N')
    $initBody=@{jsonrpc='2.0';id=$initId;method='initialize';params=@{protocolVersion='2025-06-18';capabilities=@{};clientInfo=@{name='street-advisory';version='2026.10'}}}
    $init=Invoke-StreetKeyFreeMcpPost -Body $initBody -TimeoutSeconds $TimeoutSeconds
    $envelope=ConvertFrom-StreetKeyFreeMcpJson -Text $init.Content -RequestId $initId
    if($null -eq $envelope -or $null -ne $envelope.error -or $null -eq $envelope.result){throw 'PARALLEL_MCP_INIT_FAILED: valid response missing'}
    $protocol=[string]$envelope.result.protocolVersion
    if(-not $protocol){$protocol='2025-06-18'}
    $session=[string]$init.Session
    [void](Invoke-StreetKeyFreeMcpPost -Body @{jsonrpc='2.0';method='notifications/initialized'} -SessionId $session -Protocol $protocol -TimeoutSeconds $TimeoutSeconds)
    # Parallel recommends 2-3 short keyword queries. Original question remains
    # the objective so research intent is not lost during query shortening.
    $words=@([regex]::Matches($Query,'[A-Za-z0-9][A-Za-z0-9-]*')|ForEach-Object{$_.Value}|Where-Object{$_ -notin @('for','what','which','with','would','could','should','how','the','that','this','when','from','during','into','under','among','about','their')}|Select-Object -Unique -First 7)
    $short=(@($words|Select-Object -First 6) -join ' ').Trim()
    if(-not $short){$short=$Query.Substring(0,[Math]::Min($Query.Length,160))}
    $queries=@($short)
    if($Query -match '(?i)law.firm|legal|pricing|fee|matter'){$queries+= 'law firm pricing profitability'}
    $callId=[guid]::NewGuid().ToString('N')
    $call=@{jsonrpc='2.0';id=$callId;method='tools/call';params=@{name='web_search';arguments=@{objective=$Query;search_queries=@($queries);session_id=[guid]::NewGuid().ToString('N')}}}
    $result=Invoke-StreetKeyFreeMcpPost -Body $call -SessionId $session -Protocol $protocol -TimeoutSeconds ([Math]::Min(28,$TimeoutSeconds+8))
    $answer=ConvertFrom-StreetKeyFreeMcpJson -Text $result.Content -RequestId $callId
    if($null -eq $answer){throw 'PARALLEL_MCP_EMPTY_RESPONSE'}
    if($null -ne $answer.error){throw ('PARALLEL_MCP_REMOTE_ERROR: '+(($answer.error|ConvertTo-Json -Compress).Substring(0,[Math]::Min(450,(($answer.error|ConvertTo-Json -Compress)).Length))))}
    if($null -eq $answer.result -or [bool]$answer.result.isError){throw 'PARALLEL_MCP_TOOL_ERROR'}
    $payload=$answer.result.structuredContent
    if($null -eq $payload){
        foreach($block in @($answer.result.content)){
            if([string]$block.type -cne 'text'){continue}
            try{$payload=([string]$block.text|ConvertFrom-Json -ErrorAction Stop);break}catch{}
        }
    }
    if($null -eq $payload){throw 'PARALLEL_MCP_NO_PARSEABLE_EVIDENCE'}
    $records=New-Object 'System.Collections.Generic.List[object]'
    foreach($item in @($payload.results)){
        if($records.Count -ge $MaximumResults){break}
        $uri=$null
        if(-not[Uri]::TryCreate([string]$item.url,[UriKind]::Absolute,[ref]$uri)){continue}
        if($uri.Scheme -notin @('http','https')){continue}
        $excerpt=(@($item.excerpts|ForEach-Object{[string]$_}|Where-Object{$_}) -join [Environment]::NewLine)
        if(-not $excerpt -and $null -ne $item.snippet){$excerpt=[string]$item.snippet}
        if($excerpt.Length -gt 3000){$excerpt=$excerpt.Substring(0,3000)}
        $records.Add([pscustomobject][ordered]@{url=[string]$uri.AbsoluteUri;title=[string]$item.title;content=$excerpt;sourceEngines=@('parallel-free');category='general';query=$Query})
    }
    if($records.Count -lt 1){throw 'PARALLEL_MCP_ZERO_RESULTS'}
    return @($records.ToArray())
}
function ConvertTo-StreetKeyFreeText {
    param([AllowEmptyString()][string]$Html,[int]$Limit=3500)
    $text=[regex]::Replace($Html,'<[^>]+>',' ')
    $text=[Net.WebUtility]::HtmlDecode($text)
    $text=[regex]::Replace($text,'\s+',' ').Trim()
    if($text.Length -gt $Limit){$text=$text.Substring(0,$Limit)}
    return $text
}
function Invoke-StreetDuckDuckGoNativeSearch {
    param([Parameter(Mandatory=$true)][string]$Query,[int]$TimeoutSeconds=18,[int]$MaximumResults=10)
    $url='https://html.duckduckgo.com/html/?q='+[Uri]::EscapeDataString($Query)+'&kp=-1'
    $headers=@{'User-Agent'='Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36'}
    $response=Invoke-WebRequest -Uri $url -Headers $headers -Method Get -MaximumRedirection 0 -TimeoutSec $TimeoutSeconds -UseBasicParsing -ErrorAction Stop
    $html=[string]$response.Content
    if($html.Length -gt 700000){throw 'DUCKDUCKGO_RESPONSE_EXCESSIVE'}
    $linkPattern='<a\b(?=[^>]*\bclass="[^"]*\bresult__a\b[^"]*")([^>]*)>([\s\S]*?)</a>'
    $matchesList=@([regex]::Matches($html,$linkPattern,[Text.RegularExpressions.RegexOptions]::IgnoreCase))
    if($matchesList.Count -lt 1 -and $html -match '(?i)captcha|are you a human|challenge-form|name="challenge"'){throw 'DUCKDUCKGO_BOT_CHALLENGE'}
    $records=New-Object 'System.Collections.Generic.List[object]'
    for($i=0;$i -lt $matchesList.Count -and $records.Count -lt $MaximumResults;$i++){
        $m=$matchesList[$i]
        $attrs=[string]$m.Groups[1].Value
        $hrefMatch=[regex]::Match($attrs,'\bhref="([^"]+)"',[Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if(-not $hrefMatch.Success){continue}
        $rawHref=[Net.WebUtility]::HtmlDecode([string]$hrefMatch.Groups[1].Value)
        if($rawHref.StartsWith('//')){$rawHref='https:'+$rawHref}
        $uri=$null
        if(-not[Uri]::TryCreate($rawHref,[UriKind]::Absolute,[ref]$uri)){continue}
        if($uri.Host -match '(?i)(?:^|\.)duckduckgo\.com$' -and $uri.Query -match '(?:\?|&)uddg=([^&]+)'){
            $rawHref=[Net.WebUtility]::UrlDecode([string]$Matches[1])
            if(-not[Uri]::TryCreate($rawHref,[UriKind]::Absolute,[ref]$uri)){continue}
        }
        if($uri.Scheme -notin @('http','https')){continue}
        $start=$m.Index+$m.Length
        $end=if($i+1 -lt $matchesList.Count){$matchesList[$i+1].Index}else{$html.Length}
        $section=$html.Substring($start,[Math]::Max(0,[Math]::Min(7000,$end-$start)))
        $snippetMatch=[regex]::Match($section,'<a\b(?=[^>]*\bclass="[^"]*\bresult__snippet\b[^"]*")[^>]*>([\s\S]*?)</a>',[Text.RegularExpressions.RegexOptions]::IgnoreCase)
        $snippet=if($snippetMatch.Success){ConvertTo-StreetKeyFreeText -Html ([string]$snippetMatch.Groups[1].Value) -Limit 2200}else{''}
        $title=ConvertTo-StreetKeyFreeText -Html ([string]$m.Groups[2].Value) -Limit 350
        if(-not $title){continue}
        $records.Add([pscustomobject][ordered]@{url=[string]$uri.AbsoluteUri;title=$title;content=$snippet;sourceEngines=@('duckduckgo');category='general';query=$Query})
    }
    if($records.Count -lt 1){throw 'DUCKDUCKGO_NO_RESULTS_OR_BLOCKED'}
    return @($records.ToArray())
}
function Invoke-StreetKeyFreeSearchCapture {
    param(
        [Parameter(Mandatory=$true)][ValidateSet('parallel-free','duckduckgo')][string]$ProviderId,
        [Parameter(Mandatory=$true)][ValidateLength(3,600)][string]$Query,
        [ValidateRange(6,45)][int]$TimeoutSeconds=18,
        [ValidateRange(1,16)][int]$MaximumResults=10
    )
    $watch=[Diagnostics.Stopwatch]::StartNew()
    try{
        $rows=if($ProviderId -ceq 'parallel-free'){
            @(Invoke-StreetParallelFreeNativeSearch -Query $Query -TimeoutSeconds $TimeoutSeconds -MaximumResults $MaximumResults)
        }else{
            @(Invoke-StreetDuckDuckGoNativeSearch -Query $Query -TimeoutSeconds $TimeoutSeconds -MaximumResults $MaximumResults)
        }
        if($rows.Count -lt 1){throw 'KEYFREE_SEARCH_EMPTY'}
        $envelope=[pscustomobject][ordered]@{
            ok=$true;provider=$ProviderId;outputs=@($rows);query=$Query;
            resultCount=$rows.Count;elapsedMs=[int]$watch.ElapsedMilliseconds;
            transport='native-official-no-key'
        }
        return [pscustomobject]@{Success=$true;ExitCode=0;Output=($envelope|ConvertTo-Json -Depth 12 -Compress);Elapsed=$watch.Elapsed}
    }catch{
        $message=[string]$_.Exception.Message
        if($message.Length -gt 500){$message=$message.Substring(0,500)}
        $failure=[pscustomobject][ordered]@{ok=$false;provider=$ProviderId;error=$message;query=$Query;elapsedMs=[int]$watch.ElapsedMilliseconds}
        return [pscustomobject]@{Success=$false;ExitCode=1;Output=($failure|ConvertTo-Json -Depth 5 -Compress);Elapsed=$watch.Elapsed}
    }finally{$watch.Stop()}
}
