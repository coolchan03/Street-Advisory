function Invoke-StreetBestEffort {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Operation,
        [Parameter(Mandatory=$true)][scriptblock]$Body,
        [scriptblock]$OnFailure=$null
    )
    try{
        $value=& $Body
        return [pscustomobject]@{Success=$true;Operation=$Operation;Value=$value;Error=''}
    }catch{
        $message=[string]$_.Exception.Message
        if($null -ne $OnFailure){
            try{& $OnFailure $_}catch{Write-Warning ('Best-effort failure handler also failed for '+$Operation+': '+$_.Exception.Message)}
        }elseif(Get-Command Write-StreetOperatorLog -CommandType Function -ErrorAction SilentlyContinue){
            try{[void](Write-StreetOperatorLog -Component RELIABILITY -Status WARN -Text ($Operation+' failed: '+$message))}catch{Write-Warning ($Operation+' failed and operator logging was unavailable: '+$message)}
        }else{
            Write-Warning ($Operation+' failed: '+$message)
        }
        return [pscustomobject]@{Success=$false;Operation=$Operation;Value=$null;Error=$message}
    }
}

function Invoke-StreetRequiredOperation {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Operation,[Parameter(Mandatory=$true)][scriptblock]$Body)
    try{return (& $Body)}catch{throw ($Operation+' failed: '+$_.Exception.Message)}
}
