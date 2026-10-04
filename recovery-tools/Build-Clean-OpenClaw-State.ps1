[CmdletBinding()]
param([string]$RecoveryRoot='')
if([string]::IsNullOrWhiteSpace($RecoveryRoot)){
  $scriptDir=[IO.Path]::GetFullPath((Split-Path -Parent $PSCommandPath))
  $candidates=@($scriptDir,(Split-Path -Parent $scriptDir),(Split-Path -Parent (Split-Path -Parent $scriptDir)))
  $foundRoot=$candidates|Where-Object{$_ -and (Test-Path -LiteralPath (Join-Path $_ 'rebuilt-portable\Application') -PathType Container)}|Select-Object -First 1
  if([string]::IsNullOrWhiteSpace([string]$foundRoot)){$RecoveryRoot=$scriptDir}else{$RecoveryRoot=[string]$foundRoot}
}
$RecoveryRoot=[IO.Path]::GetFullPath($RecoveryRoot)
$ErrorActionPreference='Stop'
$App=Join-Path $RecoveryRoot 'rebuilt-portable\Application'
$State=Join-Path $RecoveryRoot 'runtime-sources\OpenClawState'
if(Test-Path -LiteralPath $State){Remove-Item -LiteralPath $State -Recurse -Force}
New-Item -ItemType Directory -Path $State -Force|Out-Null
foreach($m in @('ReleaseProfile.ps1','PathCompat.ps1','AtomicFiles.ps1','HostAdapter.ps1','OpenClawConfigMutation.ps1','AgentContextProfile.ps1')){. (Join-Path $App ('lib\'+$m))}
$rp=Get-StreetAdvisoryReleaseProfile
$learner=Get-StreetAdvisoryLearnerDefaultProfile
$agentEntries=[pscustomobject][ordered]@{
  street=[pscustomobject][ordered]@{workspace=(Join-Path $State 'workspace-street');skills=@('street-advisory-research')}
  louis=[pscustomobject][ordered]@{workspace=(Join-Path $State 'workspace-louis');skills=@('street-advisory-peer-review')}
  caine=[pscustomobject][ordered]@{workspace=(Join-Path $State 'workspace-caine');skills=@('street-advisory-proactive')}
}
foreach($p in @($agentEntries.PSObject.Properties)){New-Item -ItemType Directory -Path $p.Value.workspace -Force|Out-Null;New-Item -ItemType Directory -Path (Join-Path $State ('agents\'+[string]$p.Name)) -Force|Out-Null}
$config=[pscustomobject][ordered]@{agents=[pscustomobject][ordered]@{ownership='explicit';defaults=[pscustomobject]@{};entries=$agentEntries};models=[pscustomobject]@{providers=[pscustomobject]@{}};memory=[pscustomobject]@{search=[pscustomobject]@{enabled=$false}};plugins=[pscustomobject]@{entries=[pscustomobject][ordered]@{browser=[pscustomobject]@{enabled=$true};'web-readability'=[pscustomobject]@{enabled=$true};'memory-wiki'=[pscustomobject]@{enabled=$true}}};gateway=[pscustomobject]@{mode='local';bind='loopback';port=18790};channels=[pscustomobject]@{}}
[void](Set-StreetOpenClawModelRoute -Config $config -OllamaModel ([string]$rp.CertificationModel) -ProviderModel ([string]$rp.CertificationProviderModel) -AgentIds @('street','louis','caine') -ContextTokens ([int]$rp.PreferredContextTokens) -ThinkingDefault 'off' -KeepAlive ([string]$rp.ModelKeepAlive) -Reasoning $true -ApplyAgentEfficiencyPolicy $false)
[void](Set-StreetOpenClawAgentEfficiencyPolicy -Config $config -AgentIds @('street','louis','caine') -LearnerProfile $learner)
$enc=New-Object Text.UTF8Encoding($false);$configPath=Join-Path $State 'openclaw.json'
[IO.File]::WriteAllText($configPath,(($config|ConvertTo-Json -Depth 64)+[Environment]::NewLine),$enc)
$env:OPENCLAW_STATE_DIR=$State;$env:OPENCLAW_HOME=$State;$env:OPENCLAW_CONFIG_PATH=$configPath
$oc=Join-Path $RecoveryRoot 'runtime-sources\OpenClaw\openclaw.cmd'
$validation=& $oc config validate 2>&1;$exit=$LASTEXITCODE
$validation|ForEach-Object{Write-Host ([string]$_)}
if($exit -ne 0){throw ('OpenClaw seed config validation failed with exit '+$exit)}
$contextRows=@(
  [pscustomobject]@{Id='street';Role='learner';Workspace=[string]$agentEntries.street.workspace},
  [pscustomobject]@{Id='louis';Role='louis';Workspace=[string]$agentEntries.louis.workspace},
  [pscustomobject]@{Id='caine';Role='caine';Workspace=[string]$agentEntries.caine.workspace}
)
$guideSource=Join-Path $App 'agent-guides'
if(-not(Test-Path -LiteralPath $guideSource -PathType Container)){throw 'Packaged agent-guides folder is missing.'}
$guideFiles=@(Get-ChildItem -LiteralPath $guideSource -File -Filter '*.md')
foreach($row in $contextRows){
  $guideTarget=Join-Path $row.Workspace '.street-advisory-guides'
  New-Item -ItemType Directory -Path $guideTarget -Force|Out-Null
  foreach($guide in $guideFiles){[IO.File]::Copy($guide.FullName,(Join-Path $guideTarget $guide.Name),$true)}
  $skillCount=[int](Copy-StreetAdvisoryManagedSkills -PackRoot $App -Role $row.Role -Workspace $row.Workspace)
  [void](Set-StreetAdvisoryManagedBlock -Path (Join-Path $row.Workspace 'AGENTS.md') -Role $row.Role -Block (Get-StreetAdvisoryManagedAgentBlock -Role $row.Role) -Kind AGENTS -AgentId $row.Id)
  [void](Set-StreetAdvisoryManagedBlock -Path (Join-Path $row.Workspace 'IDENTITY.md') -Role $row.Role -Block (Get-StreetAdvisoryManagedIdentityBlock -Role $row.Role) -Kind IDENTITY -AgentId $row.Id)
  if($skillCount -lt 1){throw ('Managed skill population failed for '+$row.Id)}
  if(@(Get-ChildItem -LiteralPath $guideTarget -File -Filter '*.md').Count -ne $guideFiles.Count){throw ('Managed guide population mismatch for '+$row.Id)}
}
$ids=@($config.agents.entries.PSObject.Properties|ForEach-Object{[string]$_.Name})
if(($ids -join ',') -ne 'street,louis,caine'){throw 'Agent topology mismatch'}
$provider=$config.models.providers.ollama
if($null -eq $provider){throw 'Ollama provider was not created'}
if($null -eq $config.memory -or $null -eq $config.memory.search -or [bool]$config.memory.search.enabled){throw 'OpenClaw memory.search must be explicitly disabled for the local-only Street seed.'}
if($null -eq $config.agents.defaults.systemAgent -or [string]$config.agents.defaults.systemAgent.agentId -ine 'street'){throw 'OpenClaw recovery seed must assign ambient/system ownership to the Street learner.'}
foreach($requiredPluginId in @('browser','web-readability','memory-wiki')){$prop=$config.plugins.entries.PSObject.Properties[$requiredPluginId];if($null -eq $prop -or -not[bool]$prop.Value.enabled){throw ('Required bundled OpenClaw plugin must be explicitly enabled in the recovery seed: '+$requiredPluginId)}}
Write-Host ('OPENCLAW_SEED_PASS | agents='+($ids -join ',')+' | systemAgent=street | model='+[string]$rp.CertificationProviderModel+' | context='+[string]$rp.PreferredContextTokens+' | memory.search.enabled=false | requiredPlugins=browser,web-readability,memory-wiki') -ForegroundColor Green
Write-Host ('STATE='+$State)