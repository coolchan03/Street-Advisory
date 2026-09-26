# Coverage is over preserved text, never a claim to have read an entire remote
# document. Offsets are zero-based .NET UTF-16 character positions, end exclusive.
function Get-StreetCoverageHash {
    param([AllowEmptyString()][string]$Text='')
    $hash=[Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-','').ToLowerInvariant()}
    finally{$hash.Dispose()}
}

function New-StreetEvidenceCoverageObservation {
    param([AllowEmptyString()][string]$Original='',[AllowEmptyString()][string]$Selected='',
          [string]$SourceId='',[string]$SelectionKind='model-excerpt')
    $ranges=New-Object 'System.Collections.Generic.List[object]'
    $locatedCharacters=0
    if($Selected.Length -gt 0){
        $index=$Original.IndexOf($Selected,[StringComparison]::Ordinal)
        if($index -ge 0){$ranges.Add([pscustomobject]@{start=$index;end=($index+$Selected.Length)});$locatedCharacters=$Selected.Length}
        else{
            foreach($line in @($Selected -split '\r?\n')){
                $piece=([string]$line).TrimEnd()
                if($piece.Length -lt 8){continue}
                $index=$Original.IndexOf($piece,[StringComparison]::Ordinal)
                if($index -ge 0){$ranges.Add([pscustomobject]@{start=$index;end=($index+$piece.Length)});$locatedCharacters+=$piece.Length}
            }
        }
    }
    $merged=New-Object 'System.Collections.Generic.List[object]'
    foreach($range in @($ranges|Sort-Object start,end)){
        if($merged.Count -gt 0 -and [int]$range.start -le [int]$merged[$merged.Count-1].end){
            $merged[$merged.Count-1].end=[Math]::Max([int]$merged[$merged.Count-1].end,[int]$range.end)
        }else{$merged.Add([pscustomobject]@{start=[int]$range.start;end=[int]$range.end})}
    }
    $covered=0;foreach($range in $merged){$covered+=([int]$range.end-[int]$range.start)}
    return [pscustomobject][ordered]@{
        schemaVersion=1;sourceId=$SourceId;selectionKind=$SelectionKind
        offsetUnit='UTF16-character-zero-based-end-exclusive'
        preservedCharacters=$Original.Length;selectedCharacters=$Selected.Length
        matchedPreservedCharacters=$covered;omittedPreservedCharacters=($Original.Length-$covered)
        selectedUnmappedCharacters=[Math]::Max(0,($Selected.Length-$locatedCharacters))
        preservedSha256=(Get-StreetCoverageHash -Text $Original);selectedSha256=(Get-StreetCoverageHash -Text $Selected)
        selectedSpans=@($merged|ForEach-Object{$_})
        completePreservedText=($Original.Length -gt 0 -and $covered -eq $Original.Length)
        upstreamCompleteness='UNKNOWN: preserved text may itself be an excerpt or extraction'
        meaning='Text coverage only, not semantic comprehension, truth, tokenization, or approval.'
    }
}
