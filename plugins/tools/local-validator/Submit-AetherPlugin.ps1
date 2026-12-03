[CmdletBinding()]
param([string]$Report,[string]$License)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$repo='2077-SA/FF14-Srank-Desktop-Releases'
$baseBranch='aether-submissions'
$licenses=@('MIT','Apache-2.0','BSD-2-Clause','BSD-3-Clause','CC0-1.0','CC-BY-4.0','GPL-3.0-only')
function Api([string]$method,[string]$endpoint,$body=$null){
  $argv=@('api','--hostname','github.com','--method',$method,$endpoint)
  $tmp=$null
  try {
    if($null -ne $body){$tmp=[IO.Path]::GetTempFileName();[IO.File]::WriteAllText($tmp,($body|ConvertTo-Json -Depth 20 -Compress),[Text.UTF8Encoding]::new($false));$argv+=@('--input',$tmp)}
    $result=& $script:gh @argv
    if($LASTEXITCODE -ne 0){throw "GitHub request failed: $method $endpoint"}
    if($result){return (($result -join [Environment]::NewLine)|ConvertFrom-Json)}
  } finally {if($tmp){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue}}
}
function Blob([string]$target,[byte[]]$bytes){
  return (Api 'POST' "repos/$target/git/blobs" @{content=[Convert]::ToBase64String($bytes);encoding='base64'}).sha
}
if(!$Report){$Report=(Read-Host 'Path to validation-report.json').Trim().Trim('"')}
$f=Get-Item -LiteralPath $Report
if($f.PSIsContainer -or $f.Name -cne 'validation-report.json' -or $f.Length -gt 65536 -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Select an ordinary validation-report.json.'}
$r=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8|ConvertFrom-Json
if($r.result -cne 'local-preflight-pass' -or $r.sdk -ne 1 -or $r.published -ne $false){throw 'Expected successful local SDK v1 report.'}
$id=[string]$r.plugin;$version=[string]$r.version;$hash=[string]$r.sha256
if($id.Length -gt 100 -or $id -cnotmatch '^[a-z0-9][a-z0-9-]{0,31}(\.[a-z0-9][a-z0-9-]{0,39})+$' -or $id -match '^(aether|srank)\.' -or $version -cnotmatch '^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$' -or $hash -cnotmatch '^[0-9a-f]{64}$'){throw 'Invalid identity, reserved namespace, version or hash.'}
$name="plugin-$id-$version.zip"
if($r.zip -cne $name){throw 'Unexpected ZIP name.'}
$zip=Get-Item -LiteralPath (Join-Path $f.DirectoryName $name)
if($zip.PSIsContainer -or ($zip.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $zip.Length -gt 20MB -or $zip.Length -le 0 -or $zip.Length -ne $r.size){throw 'ZIP size or type mismatch.'}
$bytes=[IO.File]::ReadAllBytes($zip.FullName)
$sha=[Security.Cryptography.SHA256]::Create()
try{$actual=([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
if($actual -cne $hash){throw 'ZIP changed since local validation.'}
Add-Type -AssemblyName System.IO.Compression
$mem=[IO.MemoryStream]::new($bytes,$false)
$archive=[IO.Compression.ZipArchive]::new($mem,[IO.Compression.ZipArchiveMode]::Read)
try{
  if($archive.Entries.Count -gt 100 -or $archive.Entries.Count -lt 3){throw 'Invalid ZIP entry count.'}
  $seen=@{};$total=0L
  foreach($e in $archive.Entries){
    if($e.FullName -cnotmatch '^[a-zA-Z0-9_-][a-zA-Z0-9_.-]{0,95}$' -or $seen.ContainsKey($e.FullName) -or $e.Length -gt 8MB){throw 'Unsafe ZIP entry.'}
    if($e.FullName -cne 'LICENSE' -and [IO.Path]::GetExtension($e.FullName) -notin @('.json','.js','.png','.ttf','.otf','.md','.txt')){throw 'Unexpected ZIP file type.'}
    $seen[$e.FullName]=$true;$total+=$e.Length
    if($total -gt 20MB){throw 'ZIP expansion exceeds budget.'}
  }
  $manifest=$archive.GetEntry('plugin.json')
  if(!$manifest -or $manifest.Length -gt 65536){throw 'Missing manifest.'}
  $reader=[IO.StreamReader]::new($manifest.Open(),[Text.Encoding]::UTF8)
  try{$m=$reader.ReadToEnd()|ConvertFrom-Json}finally{$reader.Dispose()}
  if($m.id -cne $id -or $m.version -cne $version -or $m.api -ne 1 -or $m.runtime -cnotin @('js','assets') -or $m.cover -cne 'cover.png' -or $m.entry -cnotmatch '^[a-zA-Z0-9_-]{1,64}\.(js|json)$' -or !$seen.ContainsKey($m.entry) -or !$seen.ContainsKey('cover.png') -or $null -eq $m.permissions -or @($m.permissions.PSObject.Properties).Count -ne 0){throw 'Manifest mismatch or unsupported permission.'}
}finally{$archive.Dispose();$mem.Dispose()}
if(!$License){Write-Host ('Supported licenses: '+($licenses -join ', '));$License=(Read-Host 'Enter the SPDX license for the plugin and resources').Trim()}
if($License -cnotin $licenses){throw 'Unsupported license: request manual review.'}
Write-Host "PUBLIC submission: $id $version | $hash | $License"
Write-Host 'ZIP source, assets, account and minimal metadata become public. Remove private data and secrets. Confirm distribution rights. Creates a review PR, not a stable release.'
if((Read-Host 'Enter PUBLISH-SOURCE to confirm') -cne 'PUBLISH-SOURCE'){throw 'Cancelled; local package retained.'}
if($env:GH_TOKEN -or $env:GITHUB_TOKEN -or $env:GH_ENTERPRISE_TOKEN){throw 'Clear token environment overrides and use your own GitHub CLI login.'}
$cmd=Get-Command gh.exe -CommandType Application -ErrorAction SilentlyContinue
if(!$cmd){throw 'Install official GitHub CLI: https://cli.github.com/ . No maintainer credential needed.'}
$script:gh=$cmd.Source
& $gh auth status --hostname github.com
if($LASTEXITCODE -ne 0){& $gh auth login --hostname github.com --web --git-protocol https;if($LASTEXITCODE -ne 0){throw 'Authorization incomplete.'}}
$user=Api 'GET' 'user'
$login=([string]$user.login).ToLowerInvariant()
if($login -cnotmatch '^[a-z0-9][a-z0-9-]{0,31}$' -or !$id.StartsWith("$login.",[StringComparison]::Ordinal)){throw "First plugin ID segment must match your lowercase GitHub login: $login."}
$target="$login/FF14-Srank-Desktop-Releases"
if($target -ine $repo){
  $fork=$null
  try{$fork=Api 'GET' "repos/$target"}catch{}
  if(!$fork){
    $null=Api 'POST' "repos/$repo/forks" @{default_branch_only=$false}
    for($i=0;$i -lt 20 -and !$fork;$i++){Start-Sleep -Seconds 3;try{$fork=Api 'GET' "repos/$target"}catch{}}
  }
  if(!$fork -or !$fork.fork -or $fork.parent.full_name -ine $repo){throw 'Expected your personal fork of the official public repository.'}
}
$base=(Api 'GET' "repos/$repo/git/ref/heads/$baseBranch").object.sha
$baseTree=(Api 'GET' "repos/$repo/git/commits/$base").tree.sha
$branch="aether-submission/$id/$version-$($hash.Substring(0,12))-$([Guid]::NewGuid().ToString('N').Substring(0,6))"
$path="plugins/submissions/$login/$id/$version"
$receipt=[ordered]@{schema=1;plugin=$id;version=$version;sha256=$hash;size=$bytes.Length;license=$License;rights_confirmed=$true;local_validation='local-preflight-pass'}
$utf=[Text.UTF8Encoding]::new($false)
$zipBlob=Blob $target $bytes
$receiptBlob=Blob $target ($utf.GetBytes(($receipt|ConvertTo-Json -Compress)))
$tree=(Api 'POST' "repos/$target/git/trees" @{base_tree=$baseTree;tree=@(@{path="$path/plugin.zip";mode='100644';type='blob';sha=$zipBlob},@{path="$path/submission.json";mode='100644';type='blob';sha=$receiptBlob})}).sha
$commit=(Api 'POST' "repos/$target/git/commits" @{message="Submit $id $version";tree=$tree;parents=@($base)}).sha
$null=Api 'POST' "repos/$target/git/refs" @{ref="refs/heads/$branch";sha=$commit}
$head=if($target -ieq $repo){$branch}else{$login+':'+$branch}
$pr=Api 'POST' "repos/$repo/pulls" @{title="Plugin submission: $id $version";head=$head;base=$baseBranch;body="Local validation passed (untrusted receipt). SHA-256: $hash. License: $License. Author confirms distribution rights. Request independent review.";maintainer_can_modify=$false}
if(!$pr.number -or $pr.html_url -notlike "https://github.com/$repo/pull/*"){throw 'No verified PR URL returned.'}
Write-Host "SUBMITTED: $($pr.html_url)"
Write-Host 'Pending independent review. Not installed or published.'
