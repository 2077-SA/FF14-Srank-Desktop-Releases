[CmdletBinding()]
param([string]$Manifest,[string]$Engine,[string]$License)
$ErrorActionPreference='Stop'
$root=Join-Path ([Environment]::GetFolderPath('MyDocuments')) ('Aether-Plugin-Validation\submission-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
& (Join-Path $PSScriptRoot 'Validate-AetherPlugin.ps1') -Manifest $Manifest -Engine $Engine -OutputRoot $root
$reports=@(Get-ChildItem -LiteralPath $root -Filter 'validation-report.json' -Recurse -File)
if($reports.Count -ne 1){throw 'Expected exactly one new successful report.'}
& (Join-Path $PSScriptRoot 'Submit-AetherPlugin.ps1') -Report $reports[0].FullName -License $License
