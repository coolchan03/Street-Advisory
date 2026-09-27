# F46 portable capability audit: identify host-bound optional dependencies before Gateway startup.

function Test-StreetPortableOpenClawConfigPortability {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$OpenClawStateRoot
    )
    $critical=New-Object 'System.Collections.Generic.List[string]'
    $optional=New-Object 'System.Collections.Generic.List[string]'
    $root=[IO.Path]::GetFullPath($PortableRoot)
    $state=[IO.Path]::GetFullPath($OpenClawStateRoot)
    function Classify-StreetPortablePathRef([string]$Label,[string]$Value,[string]$Severity){
        if([string]::IsNullOrWhiteSpace($Value)){return}
        $v=$Value.Trim()
        if($v.StartsWith('~')){if($Severity -eq 'CRITICAL'){$critical.Add($Label+' uses host-home path '+$v)}else{$optional.Add($Label+' uses host-home path '+$v)};return}
        if(-[IO.Path]::IsPathRooted($v)){return}
        if(Test-StreetPathWithinRoot -Root $root -Path $v -AllowRoot){return}
        if(Test-StreetPathWithinRoot -Root $state -Path $v -AllowRoot){return}
        if($Severity -eq 'CRITICAL'){$critical.Add($Label+' points outside portable roots: '+$v)}else{$optional.Add($Label+' points outside portable roots: '+$v)}
    }
    foreach($pair in @(@('agents.defaults.workspace','workspace'),@('agents.defaults.agentDir','agentDir'))){
        try{if($null -ne $Config.agents -and $null -ne $Config.agents.defaults -and $null -ne $Config.agents.defaults.PSObject.Properties[$pair[1]]){Classify-StreetPortablePathRef $pair[0] ([string]$Config.agents.defaults.($pair[1])) 'CRITICAL'}}catch{}
    }
    try{foreach($path in @($Config.plugins.load.paths)){Classify-StreetPortablePathRef 'plugins.load.paths' ([string]$path) 'OPTIONAL'}}catch{}
    try{if($null -ne $Config.browser -and $null -ne $Config.browser.PSObject.Properties['executablePath']){Classify-StreetPortablePathRef 'browser.executablePath' ([string]$Config.browser.executablePath) 'OPTIONAL'}}catch{}
    try{foreach($path in @($Config.memory.extraPaths)){Classify-StreetPortablePathRef 'memory.extraPaths' ([string]$path) 'OPTIONAL'}}catch{}
    # SecretRef provider paths can be machine-specific. Treat them as OPTIONAL here
    # unless a later OpenClaw activation proves the surface is required. This avoids
    # blocking local AI for an unused browser/web secret provider.
    try{
        if($null -ne $Config.secrets -and $null -ne $Config.secrets.providers){
            foreach($prop in @($Config.secrets.providers.PSObject.Properties)){
                $provider=$prop.Value;$source=[string]$provider.source
                if($source -eq 'file' -and $null -ne $provider.PSObject.Properties['path']){Classify-StreetPortablePathRef ('SecretRef file provider '+$prop.Name) ([string]$provider.path) 'OPTIONAL'}
                if($source -eq 'exec' -and $null -ne $provider.PSObject.Properties['command']){Classify-StreetPortablePathRef ('SecretRef exec provider '+$prop.Name) ([string]$provider.command) 'OPTIONAL'}
            }
        }
    }catch{}
    return [pscustomobject]@{Success=($critical.Count -eq 0);Critical=@($critical.ToArray());Optional=@($optional.ToArray());Status=$(if($critical.Count -gt 0){'CRITICAL'}elseif($optional.Count -gt 0){'OPTIONAL'}else{'PORTABLE'})}
}
