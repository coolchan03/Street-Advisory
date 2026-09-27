# Street Advisory F75: upstream portable OpenClaw integration.
# OpenClaw portability is delegated to the vendored OpenClaw-USB-Portable environment model.
# Street retains its already-certified bundled Node/OpenClaw runtime; no second portability project is required.

function Get-StreetPortableUpstreamOpenClawLayout {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$OpenClawStateRoot,
        [string]$EnvironmentRoot='',
        [string]$HostLocalRoot=''
    )
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $state=[IO.Path]::GetFullPath($OpenClawStateRoot)
    $hostLocal=(-not[string]::IsNullOrWhiteSpace($HostLocalRoot))
    if($hostLocal){
        $containment=[IO.Path]::GetFullPath($HostLocalRoot)
        [void](Assert-StreetPathWithinRoot -Root $containment -Path $state -Description 'host-local disposable OpenClaw state')
        if([string]::IsNullOrWhiteSpace($EnvironmentRoot)){$envRoot=[IO.Path]::Combine($containment,'E')}else{$envRoot=[IO.Path]::GetFullPath($EnvironmentRoot)}
        [void](Assert-StreetPathWithinRoot -Root $containment -Path $envRoot -Description 'host-local disposable OpenClaw environment')
    }else{
        [void](Assert-StreetPathWithinRoot -Root $portable -Path $state -Description 'USB OpenClaw state')
        $containment=$portable
        if([string]::IsNullOrWhiteSpace($EnvironmentRoot)){$envRoot=[IO.Path]::GetFullPath([IO.Path]::Combine($portable,'OpenClawPortable'))}else{$envRoot=[IO.Path]::GetFullPath($EnvironmentRoot)}
        [void](Assert-StreetPathWithinRoot -Root $portable -Path $envRoot -Description 'USB OpenClaw portable environment')
    }
    $data=[IO.Path]::Combine($envRoot,'data')
    $homeDir=[IO.Path]::Combine($data,'home')
    $workspace=[IO.Path]::Combine($data,'workspace')
    $temp=[IO.Path]::Combine($data,'temp')
    $configDirectory=[IO.Path]::Combine($data,'config')
    $packagesRoot=[IO.Path]::Combine($envRoot,'packages')
    $packages=[IO.Path]::Combine($packagesRoot,'windows-x64')
    $downloads=[IO.Path]::Combine($packagesRoot,'downloads')
    return [pscustomobject][ordered]@{
        PortableRoot=$portable
        ContainmentRoot=$containment
        HostLocal=[bool]$hostLocal
        EnvironmentRoot=$envRoot
        Home=$homeDir
        StateRoot=$state
        ConfigPath=[IO.Path]::Combine($state,'openclaw.json')
        ConfigDirectory=$configDirectory
        Workspace=$workspace
        Temp=$temp
        AppData=[IO.Path]::Combine($homeDir,'AppData','Roaming')
        LocalAppData=[IO.Path]::Combine($homeDir,'AppData','Local')
        XdgConfig=[IO.Path]::Combine($homeDir,'.config')
        XdgCache=[IO.Path]::Combine($homeDir,'.cache')
        XdgState=[IO.Path]::Combine($homeDir,'.local','state')
        XdgData=[IO.Path]::Combine($homeDir,'.local','share')
        NpmPrefix=[IO.Path]::Combine($packages,'npm-global')
        NpmCache=[IO.Path]::Combine($packages,'npm-cache')
        Downloads=$downloads
        Logs=[IO.Path]::Combine($envRoot,'logs')
    }
}

function ConvertTo-StreetPortableBatchSetLine {
    param([Parameter(Mandatory=$true)][string]$Name,[Parameter(Mandatory=$true)][string]$Value)
    if($Name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$'){throw ('Invalid portable environment variable name: '+$Name)}
    if($Value.Contains([char]13) -or $Value.Contains([char]10)){throw ('Portable environment value contains a newline: '+$Name)}
    if($Value.Contains('"')){throw ('Portable environment value contains a quote and cannot be represented safely in the wrapper: '+$Name)}
    return ('set "'+$Name+'='+$Value+'"')
}

function ConvertTo-StreetPortablePowerShellLiteral {
    param([Parameter(Mandatory=$true)][string]$Value)
    if($Value.Contains([char]13) -or $Value.Contains([char]10)){throw 'Portable PowerShell wrapper value contains a newline.'}
    return ("'"+($Value -replace "'","''")+"'")
}

function Enter-StreetPortableOpenClawRuntimeStage {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$HostLocalRoot,
        [int]$TimeoutSeconds=600
    )
    # F130/F136: collapse exFAT per-file cold-import cost by staging the
    # certified OpenClaw/Node runtime into a persistent Street-owned NTFS cache.
    # Mutable OpenClaw state/config remains per-launch and is never cached here.
    # The physical flash drive required more than 240 seconds for the OpenClaw
    # tree alone, so the old ceiling forced a direct-USB fallback. This cache is
    # keyed by the sealed portable inventory, verifies runtime anchor hashes,
    # and remains fail-soft if staging or validation cannot complete.
    $portable=[IO.Path]::GetFullPath($PortableRoot)
    $hostRoot=[IO.Path]::GetFullPath($HostLocalRoot)
    if($hostRoot.Equals($portable,(Get-StreetPathComparison)) -or $hostRoot.StartsWith($portable+[IO.Path]::DirectorySeparatorChar,(Get-StreetPathComparison))){
        return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail='Host-local root overlaps the portable root.'}
    }
    try{[void](Assert-StreetNoReparsePointAncestors -Path $hostRoot -Description 'host-local runtime stage root')}catch{return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail=('Host-local root rejected: '+$_.Exception.Message)}}
    $streetLocalRoot=[IO.Path]::GetFullPath((Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $hostRoot))))
    if([IO.Path]::GetFileName($streetLocalRoot) -cne 'StreetAdvisoryAI'){
        return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail=('Host-local runtime cache root could not be proven from '+$hostRoot)}
    }
    $cacheBase=[IO.Path]::GetFullPath([IO.Path]::Combine($streetLocalRoot,'runtime-cache'))
    try{
        [void](Assert-StreetNoReparsePointAncestors -Path $cacheBase -AllowMissingLeaf -Description 'host-local runtime cache')
        if(-not(Test-Path -LiteralPath $cacheBase -PathType Container)){New-Item -ItemType Directory -Path $cacheBase -Force -ErrorAction Stop|Out-Null}
        [void](Assert-StreetNoReparsePointAncestors -Path $cacheBase -Description 'host-local runtime cache')
    }catch{return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail=('Runtime cache rejected: '+$_.Exception.Message)}}
    $sealPath=[IO.Path]::Combine($portable,'portable-integrity.sha256')
    try{$integritySeal=([IO.File]::ReadAllText($sealPath,[Text.Encoding]::UTF8)).Trim().ToLowerInvariant()}catch{return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail=('Portable integrity seal could not be read: '+$_.Exception.Message)}}
    if($integritySeal -notmatch '^[0-9a-f]{64}$'){return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail='Portable integrity seal is invalid.'}}
    $manifestPath=[IO.Path]::Combine($portable,'portable-runtime.json')
    try{$runtimeManifest=Read-StreetPortableRuntimeJsonBounded -Path $manifestPath -MaximumBytes 262144 -Description 'portable runtime manifest for host runtime cache'}catch{return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail=('Runtime cache manifest read failed: '+$_.Exception.Message)}}
    $portableInstanceId=[string]$runtimeManifest.portableInstanceId
    if($portableInstanceId -notmatch '^[0-9a-fA-F]{32}$'){return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail='Portable instance id is invalid for runtime cache.'}}
    $stageRoot=[IO.Path]::GetFullPath([IO.Path]::Combine($cacheBase,('openclaw-'+$portableInstanceId.Substring(0,8).ToLowerInvariant())))
    try{[void](Assert-StreetPathWithinRoot -Root $cacheBase -Path $stageRoot -Description 'host-local persistent runtime stage')}catch{return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail=('Runtime stage rejected: '+$_.Exception.Message)}}
    $openClawSource=[IO.Path]::Combine($portable,'Runtime','OpenClaw')
    if(-not(Test-Path -LiteralPath $openClawSource -PathType Container)){return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail='USB Runtime\OpenClaw is missing.'}}
    try{[void](Assert-StreetNoReparsePointAncestors -Path $openClawSource -Description 'bundled OpenClaw runtime source')}catch{return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail=('Bundled runtime source rejected: '+$_.Exception.Message)}}
    try{
        $driveInfo=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($hostRoot))
        if($null -ne $driveInfo -and $driveInfo.IsReady -and [int64]$driveInfo.AvailableFreeSpace -lt [int64](2GB)){
            return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail='Host local drive has insufficient free space for runtime staging.'}
        }
    }catch{}
    $stagedOpenClaw=[IO.Path]::GetFullPath([IO.Path]::Combine($stageRoot,'OpenClaw'))
    $stagedCmd=[IO.Path]::Combine($stagedOpenClaw,'openclaw.cmd')
    $nodeSource=[IO.Path]::Combine($portable,'Runtime','Node')
    $stagedNode=[IO.Path]::GetFullPath([IO.Path]::Combine($stageRoot,'Node'))
    $marker=[IO.Path]::Combine($stageRoot,'.street-runtime-stage.json')
    $sourceCmd=[IO.Path]::Combine($openClawSource,'openclaw.cmd')
    $sourcePackage=[IO.Path]::Combine($openClawSource,'node_modules','openclaw','package.json')
    $sourceNode=[IO.Path]::Combine($nodeSource,'node.exe')
    try{
        $sourceCmdSha=Get-StreetPortableFileSha256 -Path $sourceCmd
        $sourcePackageSha=Get-StreetPortableFileSha256 -Path $sourcePackage
        $sourceNodeSha=if(Test-Path -LiteralPath $sourceNode -PathType Leaf){Get-StreetPortableFileSha256 -Path $sourceNode}else{''}
    }catch{return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot=$stageRoot;Detail=('Runtime source anchor hashing failed: '+$_.Exception.Message)}}
    $reuse=$false
    if((Test-Path -LiteralPath $stagedCmd -PathType Leaf) -and (Test-Path -LiteralPath $marker -PathType Leaf)){
        try{
            $existing=Read-StreetPortableRuntimeJsonBounded -Path $marker -MaximumBytes 65536 -Description 'portable runtime stage marker'
            $stagedPackage=[IO.Path]::Combine($stagedOpenClaw,'node_modules','openclaw','package.json')
            $stagedNodeExe=[IO.Path]::Combine($stagedNode,'node.exe')
            $reuse=(
                [int]$existing.schemaVersion -eq 2 -and
                [string]$existing.portableInstanceId -ceq $portableInstanceId -and
                [string]$existing.integritySeal -ceq $integritySeal -and
                [string]$existing.openClawCmdSha256 -ceq $sourceCmdSha -and
                [string]$existing.openClawPackageSha256 -ceq $sourcePackageSha -and
                [string]$existing.nodeExeSha256 -ceq $sourceNodeSha -and
                (Get-StreetPortableFileSha256 -Path $stagedCmd) -ceq $sourceCmdSha -and
                (Get-StreetPortableFileSha256 -Path $stagedPackage) -ceq $sourcePackageSha -and
                ([string]::IsNullOrWhiteSpace($sourceNodeSha) -or ((Get-StreetPortableFileSha256 -Path $stagedNodeExe) -ceq $sourceNodeSha))
            )
        }catch{$reuse=$false}
    }
    if(-not $reuse){
        $robocopy=Join-Path $env:SystemRoot 'System32\Robocopy.exe'
        if(-not(Test-Path -LiteralPath $robocopy -PathType Leaf)){return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot='';Detail='Robocopy.exe is unavailable.'}}
        try{
            $clock=[Diagnostics.Stopwatch]::StartNew()
            $proc=Start-Process -FilePath $robocopy -ArgumentList @('"'+$openClawSource+'"','"'+$stagedOpenClaw+'"','/MIR','/MT:16','/R:1','/W:1','/NFL','/NDL','/NJH','/NJS','/NP') -PassThru -Wait:$false -WindowStyle Hidden
            if(-not $proc.WaitForExit([int]($TimeoutSeconds*1000))){try{$proc.Kill()}catch{};return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot=$stageRoot;Detail='Runtime stage copy exceeded its time bound.'}}
            if([int]$proc.ExitCode -ge 8){return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot=$stageRoot;Detail=('Runtime stage copy failed with Robocopy exit '+[string]$proc.ExitCode+'.')}}
            if(-not(Test-Path -LiteralPath $stagedCmd -PathType Leaf)){return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot=$stageRoot;Detail='Runtime stage is missing openclaw.cmd.'}}
            if(Test-Path -LiteralPath $nodeSource -PathType Container){
                $proc2=Start-Process -FilePath $robocopy -ArgumentList @('"'+$nodeSource+'"','"'+$stagedNode+'"','/MIR','/MT:16','/R:1','/W:1','/NFL','/NDL','/NJH','/NJS','/NP') -PassThru -Wait:$false -WindowStyle Hidden
                if(-not $proc2.WaitForExit([int]($TimeoutSeconds*1000))){try{$proc2.Kill()}catch{};return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot=$stageRoot;Detail='Node stage copy exceeded its time bound.'}}
                if([int]$proc2.ExitCode -ge 8){return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot=$stageRoot;Detail=('Node stage copy failed with Robocopy exit '+[string]$proc2.ExitCode+'.')}}
            }
            $clock.Stop()
            try{[void](Assert-StreetNoReparsePointAncestors -Path $stagedCmd -Description 'host-local staged OpenClaw runtime command')}catch{
                return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot=$stageRoot;Detail=('Staged runtime rejected: '+$_.Exception.Message)}
            }
            if((Get-StreetPortableFileSha256 -Path $stagedCmd) -cne $sourceCmdSha){throw 'Staged OpenClaw command hash mismatch.'}
            $stagedPackage=[IO.Path]::Combine($stagedOpenClaw,'node_modules','openclaw','package.json')
            if((Get-StreetPortableFileSha256 -Path $stagedPackage) -cne $sourcePackageSha){throw 'Staged OpenClaw package hash mismatch.'}
            if(-not[string]::IsNullOrWhiteSpace($sourceNodeSha)){
                $stagedNodeExe=[IO.Path]::Combine($stagedNode,'node.exe')
                if((Get-StreetPortableFileSha256 -Path $stagedNodeExe) -cne $sourceNodeSha){throw 'Staged Node executable hash mismatch.'}
            }
            Write-StreetJsonAtomic -Path $marker -Object ([pscustomobject][ordered]@{schemaVersion=2;portableRoot=$portable;portableInstanceId=$portableInstanceId;integritySeal=$integritySeal;stageRoot=$stageRoot;openClawCmdSha256=$sourceCmdSha;openClawPackageSha256=$sourcePackageSha;nodeExeSha256=$sourceNodeSha;stagedAt=(Get-Date).ToString('o');copyElapsedSeconds=[math]::Round($clock.Elapsed.TotalSeconds,1);copiedBy=$PID;hostName=[Environment]::MachineName}) -Depth 6
        }catch{
            return [pscustomobject][ordered]@{Staged=$false;OpenClawCommand='';NodeDirectory='';StageRoot=$stageRoot;Detail=('Runtime stage copy threw: '+$_.Exception.Message)}
        }
    }
    $nodeDirectory=if(Test-Path -LiteralPath $stagedNode -PathType Container){$stagedNode}else{''}
    return [pscustomobject][ordered]@{Staged=$true;OpenClawCommand=$stagedCmd;NodeDirectory=$nodeDirectory;StageRoot=$stageRoot;Detail=$(if($reuse){'reused host stage'}else{'copied to host stage'})}
}

function Initialize-StreetPortableUpstreamOpenClawEnvironment {
    param(
        [Parameter(Mandatory=$true)][string]$PortableRoot,
        [Parameter(Mandatory=$true)][string]$OpenClawStateRoot,
        [Parameter(Mandatory=$true)][string]$RuntimeDirectory,
        [Parameter(Mandatory=$true)][string]$OriginalOpenClawCommand,
        [string]$EnvironmentRoot='',
        [string]$HostLocalRoot=''
    )
    $layout=Get-StreetPortableUpstreamOpenClawLayout -PortableRoot $PortableRoot -OpenClawStateRoot $OpenClawStateRoot -EnvironmentRoot $EnvironmentRoot -HostLocalRoot $HostLocalRoot
    if(-not(Test-Path -LiteralPath $layout.ConfigPath -PathType Leaf)){throw ('UPSTREAM_PORTABLE_OPENCLAW_CONFIG_MISSING: '+$layout.ConfigPath)}
    foreach($dir in @($layout.EnvironmentRoot,$layout.Home,$layout.ConfigDirectory,$layout.Workspace,$layout.Temp,$layout.AppData,$layout.LocalAppData,$layout.XdgConfig,$layout.XdgCache,$layout.XdgState,$layout.XdgData,$layout.NpmPrefix,$layout.NpmCache,$layout.Downloads,$layout.Logs)){
        [void](Assert-StreetPathWithinRoot -Root $layout.ContainmentRoot -Path $dir -Description 'upstream portable OpenClaw environment directory')
        # F75: prove existing ancestors are not reparses before the vendored script can create/write through them.
        [void](Assert-StreetNoReparsePointAncestors -Path $dir -AllowMissingLeaf -Description 'upstream portable OpenClaw environment directory')
        if(-not(Test-Path -LiteralPath $dir -PathType Container)){New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop|Out-Null}
        [void](Assert-StreetNoReparsePointAncestors -Path $dir -Description 'upstream portable OpenClaw environment directory')
    }
    $runtime=[IO.Path]::GetFullPath($RuntimeDirectory)
    [void](Assert-StreetPathWithinRoot -Root ([IO.Path]::Combine($layout.PortableRoot,'.portable-runtime')) -Path $runtime -Description 'portable runtime session')
    $original=[IO.Path]::GetFullPath($OriginalOpenClawCommand)
    if(-not(Test-Path -LiteralPath $original -PathType Leaf)){throw ('Portable OpenClaw runtime command is missing: '+$original)}
    [void](Assert-StreetPathWithinRoot -Root $layout.PortableRoot -Path $original -Description 'bundled OpenClaw runtime command')
    $originalUsb=$original

    # F130: collapse the exFAT per-file cold-import cost with a bounded, marker-skipped
    # NTFS runtime stage when this is a host-local disposable session (both launchers
    # pass HostLocalRoot in that mode, so this benefits probes, plugin preflight, and
    # the gateway child with zero launcher edits). Fail-soft: any stage failure leaves
    # the bridge pointing at the certified USB runtime exactly as before.
    $runtimeStaged=$false
    $runtimeStageRoot=''
    $runtimeStageDetail=''
    if([bool]$layout.HostLocal -and [string]$env:STREET_ADVISORY_PORTABLE_DISABLE_RUNTIME_STAGE -ne '1'){
        $staged=Enter-StreetPortableOpenClawRuntimeStage -PortableRoot $layout.PortableRoot -HostLocalRoot $layout.ContainmentRoot
        if([bool]$staged.Staged -and -not[string]::IsNullOrWhiteSpace([string]$staged.OpenClawCommand)){
            $stagedOriginal=[IO.Path]::GetFullPath([string]$staged.OpenClawCommand)
            # The runtime cache is persistent and separate from the disposable
            # OpenClaw session. Constrain execution to the exact seal-keyed stage
            # returned by the cache builder rather than the per-launch state root.
            $stagedContainment=[IO.Path]::GetFullPath([string]$staged.StageRoot)
            [void](Assert-StreetPathWithinRoot -Root $stagedContainment -Path $stagedOriginal -Description 'host-local staged OpenClaw runtime command')
            [void](Assert-StreetNoReparsePointAncestors -Path $stagedOriginal -Description 'host-local staged OpenClaw runtime command')
            if(-not(Test-Path -LiteralPath $stagedOriginal -PathType Leaf)){throw ('Host-local staged OpenClaw runtime command is missing: '+$stagedOriginal)}
            $original=$stagedOriginal
            $runtimeStaged=$true
            $runtimeStageRoot=[IO.Path]::GetFullPath([string]$staged.StageRoot)
            $runtimeStageDetail=[string]$staged.Detail
            Write-Host ('Portable startup: OpenClaw runtime staged to host-local NTFS (cold-import collapse): '+$runtimeStageDetail+' | '+$runtimeStageRoot) -ForegroundColor DarkCyan
        }else{
            $runtimeStageDetail=[string]$staged.Detail
            Write-Warning ('Portable startup: host-local OpenClaw runtime stage unavailable ('+($(if([string]::IsNullOrWhiteSpace($runtimeStageDetail)){'unknown'}else{$runtimeStageDetail}))+'); USB bundled runtime will absorb the cold import cost.')
        }
    }

    # F72 executes the exact vendored OpenClaw-USB-Portable environment script in
    # the OpenClaw child process. Street only overrides the state/config binding so
    # the existing USB OpenClawState is reused rather than migrated into data/openclaw.
    $thirdPartyRoot=[IO.Path]::GetFullPath([IO.Path]::Combine((Split-Path -Parent $PSScriptRoot),'third_party'))
    $upstreamEnvScript=[IO.Path]::Combine($thirdPartyRoot,'OpenClaw-USB-Portable','bin','portable-env.ps1')
    if(-not(Test-Path -LiteralPath $upstreamEnvScript -PathType Leaf)){throw ('UPSTREAM_PORTABLE_ENV_SCRIPT_MISSING: '+$upstreamEnvScript)}
    [void](Assert-StreetPathWithinRoot -Root ([IO.Path]::Combine((Split-Path -Parent $PSScriptRoot),'third_party','OpenClaw-USB-Portable')) -Path $upstreamEnvScript -Description 'vendored OpenClaw-USB-Portable environment script')
    $expectedUpstreamEnvSha='0c926dc922f953a0ef4ce0fe540a003e41ad804c3c77d13aa437754ca69e724c'
    $actualUpstreamEnvSha=Get-StreetPortableFileSha256 -Path $upstreamEnvScript
    if($actualUpstreamEnvSha -cne $expectedUpstreamEnvSha){throw ('UPSTREAM_PORTABLE_ENV_HASH_MISMATCH: expected '+$expectedUpstreamEnvSha+' but found '+$actualUpstreamEnvSha)}

    $nodeDir=if($runtimeStaged -and -not[string]::IsNullOrWhiteSpace([string]$staged.NodeDirectory)){
        $stagedNodeDir=[IO.Path]::GetFullPath([string]$staged.NodeDirectory)
        [void](Assert-StreetPathWithinRoot -Root $runtimeStageRoot -Path $stagedNodeDir -Description 'host-local staged Node runtime directory')
        $stagedNodeDir
    }else{[IO.Path]::Combine($layout.PortableRoot,'Runtime','Node')}
    $openClawDir=[IO.Path]::GetDirectoryName($original)
    $bridge=[IO.Path]::Combine($runtime,'openclaw-upstream-portable.ps1')
    $psLines=New-Object 'System.Collections.Generic.List[string]'
    $upstreamLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value $upstreamEnvScript
    $envRootLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value $layout.EnvironmentRoot
    $homeLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value $layout.Home
    $tempLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value $layout.Temp
    $stateLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value $layout.StateRoot
    $runtimeLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value $runtime
    $configLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value $layout.ConfigPath
    $pathPrefixLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value ($nodeDir+';'+$openClawDir+';')
    $originalLiteral=ConvertTo-StreetPortablePowerShellLiteral -Value $original
    $psLines.Add("`$ErrorActionPreference='Stop'")
    $psLines.Add("`$inheritedConfig=[string]`$env:OPENCLAW_CONFIG_PATH")
    $psLines.Add("`$inheritedState=[string]`$env:OPENCLAW_STATE_DIR")
    $psLines.Add("`$inheritedCacheRoot=[string]`$env:STREET_ADVISORY_PORTABLE_OPENCLAW_CACHE_ROOT")
    $psLines.Add("`$inheritedPath=[string]`$env:PATH")
    $psLines.Add("& $upstreamLiteral -Root $envRootLiteral -Platform 'windows-x64'")
    $psLines.Add("if([IO.Path]::GetFullPath([string]`$env:OPENCLAW_PORTABLE_ROOT) -cne $envRootLiteral){throw 'UPSTREAM_PORTABLE_ENV_ROOT_MISMATCH'}")
    $psLines.Add("if([IO.Path]::GetFullPath([string]`$env:HOME) -cne $homeLiteral){throw 'UPSTREAM_PORTABLE_HOME_MISMATCH'}")
    $psLines.Add("if([IO.Path]::GetFullPath([string]`$env:USERPROFILE) -cne $homeLiteral){throw 'UPSTREAM_PORTABLE_USERPROFILE_MISMATCH'}")
    $psLines.Add("if([IO.Path]::GetFullPath([string]`$env:TEMP) -cne $tempLiteral){throw 'UPSTREAM_PORTABLE_TEMP_MISMATCH'}")
    $psLines.Add("if([IO.Path]::GetFullPath([string]`$env:TMP) -cne $tempLiteral){throw 'UPSTREAM_PORTABLE_TMP_MISMATCH'}")
    $psLines.Add("`$resolvedState=$stateLiteral")
    $psLines.Add("if(-not[string]::IsNullOrWhiteSpace(`$inheritedState)){")
    $psLines.Add("  `$candidateState=[IO.Path]::GetFullPath(`$inheritedState)")
    $psLines.Add("  `$stateAllowed=`$candidateState.Equals($stateLiteral,[StringComparison]::OrdinalIgnoreCase)")
    $psLines.Add("  if(-not `$stateAllowed -and -not[string]::IsNullOrWhiteSpace(`$inheritedCacheRoot)){`$cacheRoot=[IO.Path]::GetFullPath(`$inheritedCacheRoot).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar);`$stateAllowed=`$candidateState.StartsWith(`$cacheRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)}")
    $psLines.Add("  if(-not `$stateAllowed){throw 'UPSTREAM_PORTABLE_STATE_PATH_OUTSIDE_ALLOWED_ROOTS'}")
    $psLines.Add("  `$resolvedState=`$candidateState")
    $psLines.Add("}")
    $psLines.Add("`$env:OPENCLAW_STATE_DIR=`$resolvedState")
    $psLines.Add("if(-not[string]::IsNullOrWhiteSpace(`$inheritedConfig)){")
    $psLines.Add("  `$resolvedConfig=[IO.Path]::GetFullPath(`$inheritedConfig)")
    $psLines.Add("  `$allowedConfig=`$false")
    $psLines.Add("  foreach(`$allowedRoot in @(`$resolvedState,$runtimeLiteral)){`$rootFull=[IO.Path]::GetFullPath(`$allowedRoot).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar);if(`$resolvedConfig.StartsWith(`$rootFull+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){`$allowedConfig=`$true;break}}")
    $psLines.Add("  if(-not `$allowedConfig){throw 'UPSTREAM_PORTABLE_CONFIG_PATH_OUTSIDE_ALLOWED_ROOTS'}")
    $psLines.Add("  `$env:OPENCLAW_CONFIG_PATH=`$resolvedConfig")
    $psLines.Add("}else{`$env:OPENCLAW_CONFIG_PATH=$configLiteral}")
    $psLines.Add("`$env:PATH=$pathPrefixLiteral+`$inheritedPath")
    $psLines.Add("& $originalLiteral @args")
    $psLines.Add('exit $LASTEXITCODE')
    Write-StreetUtf8NoBom -Path $bridge -Text (($psLines -join "`r`n")+"`r`n")

    $provenance=[pscustomobject][ordered]@{
        schemaVersion=2
        createdAt=(Get-Date).ToString('o')
        mode=$(if([bool]$layout.HostLocal){'upstream-disposable-host-session'}else{'upstream-usb-portable'})
        description=$(if([bool]$layout.HostLocal){'Street PowerShell bridge executing the certified bundled OpenClaw runtime from a seal-keyed persistent host runtime cache while OpenClaw mutable state remains a disposable short host-local session; durable intelligence remains in StreetAdvisoryData.'}else{'Street PowerShell bridge executing vendored OpenClaw-USB-Portable environment with Street certified bundled runtime; no generated cmd.exe wrapper boundary'})
        openClawUsbPortableRepository='https://github.com/techjarves/OpenClaw-USB-Portable'
        openClawUsbPortableCommit='8c8d1e09db616bb82604401d90185f930e097353'
        openClawUsbPortableEnvironmentScript=$upstreamEnvScript
        upstreamEnvironmentSha256=$expectedUpstreamEnvSha
        runtimeRole='Street certified bundled Node/OpenClaw runtime; upstream install/update path is not invoked'
        stateRoot=$layout.StateRoot
        configPath=$layout.ConfigPath
        environmentRoot=$layout.EnvironmentRoot
        bundledOpenClawCommand=$originalUsb
        executionOpenClawCommand=$original
        runtimeStaged=[bool]$runtimeStaged
        runtimeStageRoot=$(if($runtimeStaged){[string]$runtimeStageRoot}else{''})
        runtimeStageDetail=$runtimeStageDetail
        bridge=$bridge
        wrapper=$bridge
    }
    Write-StreetJsonAtomic -Path ([IO.Path]::Combine($layout.EnvironmentRoot,'UPSTREAM-INTEGRATION.json')) -Object $provenance -Depth 8 -Durable
    return [pscustomobject][ordered]@{
        Mode=$(if([bool]$layout.HostLocal){'upstream-disposable-host-session'}else{'upstream-usb-portable'})
        WrapperPath=$bridge
        BridgePath=$bridge
        OriginalOpenClawCommand=$original
        RuntimeStaged=[bool]$runtimeStaged
        RuntimeStageRoot=$(if($runtimeStaged){[string]$runtimeStageRoot}else{''})
        RuntimeStageDetail=$runtimeStageDetail
        EnvironmentRoot=$layout.EnvironmentRoot
        Home=$layout.Home
        StateRoot=$layout.StateRoot
        ConfigPath=$layout.ConfigPath
        Workspace=$layout.Workspace
        Temp=$layout.Temp
        UpstreamEnvironmentScript=$upstreamEnvScript
    }
}

function Assert-StreetPortableLegacyOpenClawCacheReadyForUsbDirectMode {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest)
    # F74 safeguard: normal USB-direct startup never performs the legacy multi-thousand-file
    # host-cache migration. Interrupted USB-side commit journals may be repaired because that
    # recovery uses bounded rename/delete operations, not a full host-cache copy.
    [void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $PortableRoot -Manifest $Manifest)
    $active=Read-StreetPortableOpenClawLocalActiveMarker -PortableRoot $PortableRoot
    if($null -eq $active){
        [void](Remove-StreetPortableAbandonedOpenClawCaches -PortableRoot $PortableRoot -Manifest $Manifest)
        return [pscustomobject]@{Ready=$true;LegacyCachePresent=$false;Detail='No unresolved legacy OpenClaw host-cache marker exists; normal startup will not copy a host cache.'}
    }
    if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'LEGACY_OPENCLAW_CACHE_IDENTITY_MISMATCH: active cache belongs to another portable instance.'}
    if([string]$active.hostName -cne [Environment]::MachineName){
        $activePath=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $PortableRoot
        $diagRoot=Join-Path $PortableRoot 'PortableDiagnostics\startup';New-Item -ItemType Directory -Path $diagRoot -Force|Out-Null
        Write-StreetJsonAtomic -Path (Join-Path $diagRoot 'F74-LEGACY-CACHE-SUPERSEDED-LATEST.json') -Object ([pscustomobject][ordered]@{createdAt=(Get-Date).ToString('o');portableInstanceId=[string]$Manifest.portableInstanceId;priorHost=[string]$active.hostName;sessionId=[string]$active.sessionId;detail='F74 USB-direct mode uses the USB master. A retained legacy cache marker from another host is not authority and was superseded without copying host data.'}) -Depth 6 -Durable
        Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
        [void](Remove-StreetPortableAbandonedOpenClawCaches -PortableRoot $PortableRoot -Manifest $Manifest)
        return [pscustomobject]@{Ready=$true;LegacyCachePresent=$false;Detail='Legacy cache marker from another host was superseded without a host-cache copy.'}
    }
    $cachePath=if($null -ne $active.PSObject.Properties['localRoot']){[string]$active.localRoot}else{''}
    $phase=if($null -ne $active.PSObject.Properties['phase']){[string]$active.phase}else{'unknown'}
    throw ('LEGACY_OPENCLAW_CACHE_RECOVERY_REQUIRED: unresolved same-host legacy OpenClaw cache evidence remains. Normal startup will not copy thousands of files automatically. Run MIGRATE-STREET-LEGACY-OPENCLAW-CACHE.bat explicitly to preserve/commit that recovery state, then restart Street. phase='+$phase+'; cache='+$cachePath)
}

function Migrate-StreetPortableLegacyOpenClawCacheToUsbDirectMode {
    param([Parameter(Mandatory=$true)][string]$PortableRoot,[Parameter(Mandatory=$true)]$Manifest,[switch]$ShowProgress)
    $active=Read-StreetPortableOpenClawLocalActiveMarker -PortableRoot $PortableRoot
    if($null -eq $active){
        [void](Repair-StreetPortableInterruptedOpenClawCommit -PortableRoot $PortableRoot -Manifest $Manifest)
        [void](Remove-StreetPortableAbandonedOpenClawCaches -PortableRoot $PortableRoot -Manifest $Manifest)
        return [pscustomobject]@{Migrated=$false;Detail='No legacy host OpenClaw cache marker exists.'}
    }
    if([string]$active.portableInstanceId -cne [string]$Manifest.portableInstanceId){throw 'LEGACY_OPENCLAW_CACHE_MIGRATION_IDENTITY_MISMATCH: active cache belongs to another portable instance.'}
    if([string]$active.hostName -cne [Environment]::MachineName){
        $activePath=Get-StreetPortableOpenClawLocalActivePath -PortableRoot $PortableRoot
        $diagRoot=Join-Path $PortableRoot 'PortableDiagnostics\startup';New-Item -ItemType Directory -Path $diagRoot -Force|Out-Null
        Write-StreetJsonAtomic -Path (Join-Path $diagRoot 'F72-LEGACY-CACHE-SUPERSEDED-LATEST.json') -Object ([pscustomobject][ordered]@{createdAt=(Get-Date).ToString('o');portableInstanceId=[string]$Manifest.portableInstanceId;priorHost=[string]$active.hostName;sessionId=[string]$active.sessionId;detail='F72 upstream direct-USB mode uses the USB master. A retained F71 cache on another host is superseded and is not authority.'}) -Depth 6
        Remove-Item -LiteralPath $activePath -Force -ErrorAction Stop
        return [pscustomobject]@{Migrated=$false;Detail='Legacy cache marker from another host was superseded by the USB master.'}
    }
    if($ShowProgress){Write-Host 'F72 migration: retained F71 OpenClaw host cache detected; committing it to the USB once before upstream direct-USB mode.' -ForegroundColor Yellow}
    $legacy=Start-StreetPortableOpenClawLocalSession -PortableRoot $PortableRoot -Manifest $Manifest -ShowProgress:$false
    if([bool]$legacy.Fresh){
        [void](Abort-StreetPortableOpenClawLocalSession -PortableRoot $PortableRoot -Manifest $Manifest -Session $legacy)
        return [pscustomobject]@{Migrated=$false;Detail='Legacy marker resolved without retained changes; no migration copy was needed.'}
    }
    [void](Complete-StreetPortableOpenClawLocalSession -PortableRoot $PortableRoot -Manifest $Manifest -Session $legacy -ShowProgress:$ShowProgress)
    return [pscustomobject]@{Migrated=$true;Detail='Retained F71 host OpenClaw state was transactionally committed to the USB and the old host cache was deleted.'}
}

function Clear-StreetPortableUpstreamOpenClawTemp {
    param([Parameter(Mandatory=$true)]$UpstreamEnvironment)
    if(-not(Get-Command Remove-StreetDirectoryTreeLongPathSafe -CommandType Function -ErrorAction SilentlyContinue) -or -not(Get-Command Remove-StreetFileLongPathSafe -CommandType Function -ErrorAction SilentlyContinue)){
        throw 'UPSTREAM_OPENCLAW_LONG_PATH_CLEANUP_UNAVAILABLE'
    }
    $temp=[IO.Path]::GetFullPath([string]$UpstreamEnvironment.Temp)
    $envRoot=[IO.Path]::GetFullPath([string]$UpstreamEnvironment.EnvironmentRoot)
    [void](Assert-StreetPathWithinRoot -Root $envRoot -Path $temp -Description 'upstream portable OpenClaw temp')
    if(Test-Path -LiteralPath $temp -PathType Container){
        foreach($item in @(Get-ChildItem -LiteralPath $temp -Force -ErrorAction Stop)){
            if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('UPSTREAM_OPENCLAW_TEMP_UNEXPECTED_REPARSE: '+$item.FullName)}
            if($item.PSIsContainer){
                [void](Assert-StreetSafeRecursiveDeleteTarget -ProtectedRoot $temp -Target $item.FullName -Description 'upstream portable OpenClaw temp cleanup')
                [void](Remove-StreetDirectoryTreeLongPathSafe -ProtectedRoot $temp -Target $item.FullName -Description 'upstream portable OpenClaw temp cleanup')
            }else{
                [void](Assert-StreetPathWithinRoot -Root $temp -Path $item.FullName -Description 'upstream portable OpenClaw temp file cleanup')
                [void](Remove-StreetFileLongPathSafe -Path $item.FullName)
            }
        }
    }else{New-Item -ItemType Directory -Path $temp -Force -ErrorAction Stop|Out-Null}
    if(@(Get-ChildItem -LiteralPath $temp -Force -ErrorAction Stop).Count -ne 0){throw 'UPSTREAM_OPENCLAW_TEMP_CLEANUP_FAILED: portable OpenClaw temp is not empty.'}
    return [pscustomobject]@{Completed=$true;Temp=$temp}
}
