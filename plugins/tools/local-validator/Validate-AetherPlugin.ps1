[CmdletBinding()]
param(
    [string]$Manifest,
    [string]$Engine,
    [string]$ExpectedEngineSha256,
    [string]$OutputRoot = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Aether-Plugin-Validation')
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
function Read-PlainFile([string]$Path) {
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Expected ordinary file, not link/directory.' }
    return $item
}
function Write-Utf8([string]$Path,[string]$Text) {
    [IO.File]::WriteAllText($Path,$Text,[Text.UTF8Encoding]::new($false))
}
function Invoke-Native([string]$Step,[string[]]$Arguments) {
    $out=Join-Path $work "$Step.stdout.txt"
    $err=Join-Path $work "$Step.stderr.txt"
    # All arguments are fixed switches or Windows paths, which cannot contain quotes.
    $quoted=($Arguments | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $p=Start-Process -FilePath $engineFile.FullName -ArgumentList $quoted -WorkingDirectory $work -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -WindowStyle Hidden
    try {
        if (!$p.WaitForExit(120000)) { try { $p.Kill(); $p.WaitForExit() } catch {}; throw "Native $Step timed out." }
        $p.Refresh()
        if ($p.ExitCode -ne 0) {
            Write-Host "Native $Step failed (exit $($p.ExitCode)). See local logs."
            throw "Native SDK $Step failed."
        }
        Write-Host "[PASS] $Step"
    } finally { $p.Dispose() }
}
if (!$Manifest) { $Manifest=(Read-Host 'Path to plugin.json').Trim().Trim('"') }
if (!$Manifest) { throw 'Manifest is required.' }
$manifestFile=Read-PlainFile $Manifest
if ($manifestFile.Name -cne 'plugin.json' -or $manifestFile.Length -gt 65536) { throw 'Expected plugin.json (<=64 KiB).' }
$m=Get-Content -LiteralPath $manifestFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($required in @('id','name','author','version','api','runtime','entry','cover','owner','capabilities','dataVersion','permissions','settings')) {
    if ($null -eq $m.PSObject.Properties[$required]) { throw "Missing manifest field: $required" }
}
if ($m.id -cnotmatch '^[a-z0-9][a-z0-9-]{0,31}(\.[a-z0-9][a-z0-9-]{0,39})+$' -or $m.id.Length -gt 100 -or $m.id -clike 'srank.*') { throw 'Invalid or reserved plugin ID.' }
if ($m.version -cnotmatch '^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$') { throw 'Expected three-part plugin version.' }
if ($m.api -ne 1 -or $m.runtime -cnotin @('js','assets') -or $m.cover -cne 'cover.png') { throw 'Fast track supports SDK v1 JS/assets only; material and other SDKs require separate review.' }
if ($m.entry -cnotmatch '^[a-zA-Z0-9_-]{1,64}\.(js|json)$') { throw 'Unsafe entry path.' }
if ($null -eq $m.permissions -or $m.permissions -isnot [pscustomobject] -or @($m.permissions.PSObject.Properties).Count -ne 0) { throw 'Fast track accepts empty permissions only; use separate permission review.' }
$cap=@($m.capabilities)
$allow=@('status.page','status.canvas','timer','settings','storage','action','island.pinned','appearance.skin','appearance.pet','appearance.pet-body','appearance.lyrics','appearance.icon','appearance.font','navigation.shortcuts','card','calendar.marker')
if ($cap.Count -eq 0 -or @($cap | Where-Object { $_ -cnotin $allow }).Count -gt 0) { throw 'Capability requires separate review.' }
if (!$Engine) {
    $base=Join-Path $env:LOCALAPPDATA 'FF14 Srank Desktop\DynamicIsland\NativeBundles'
    $candidates=@(Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -cmatch '^[0-9a-f]{64}$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'daozai.exe') -PathType Leaf) } | ForEach-Object { Join-Path $_.FullName 'daozai.exe' })
    if ($candidates.Count -eq 1) { $Engine=$candidates[0] }
    else {
        Write-Host 'Choose the trusted daozai.exe belonging to the official installed Srank release:'
        $candidates | ForEach-Object { Write-Host $_ }
        $Engine=(Read-Host 'Native engine path').Trim().Trim('"')
    }
}
$engineFile=Read-PlainFile $Engine
if ($engineFile.Name -ine 'daozai.exe') { throw 'Choose the official installed daozai.exe.' }
$engineHash=(Get-FileHash -LiteralPath $engineFile.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
$pinVerified=$false
if ($ExpectedEngineSha256) {
    if ($ExpectedEngineSha256 -notmatch '^[0-9a-fA-F]{64}$' -or $engineHash -ne $ExpectedEngineSha256.ToLowerInvariant()) { throw 'Native engine SHA-256 mismatch.' }
    $pinVerified=$true
} else { Write-Warning 'No trusted engine digest supplied. This is local preflight only; the Store must independently revalidate using the official release.' }
Write-Host "Engine: $($engineFile.FullName)"
Write-Host "Engine SHA-256: $engineHash"
Write-Host "Plugin: $($m.id) $($m.version) ; runtime: $($m.runtime)"
Write-Host "Capabilities: $($cap -join ', ')"
if ((Read-Host 'Review source and trust the engine before local execution. Enter YES to continue') -cne 'YES') { throw 'Cancelled.' }
$work=Join-Path ([IO.Path]::GetTempPath()) ('aether-local-'+[Guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $work
$source=Join-Path $work 'source'
$catalogDir=Join-Path $work 'catalog'
$null=New-Item -ItemType Directory -Path $source,$catalogDir
$oldEnv=@{}
$ok=$false
try {
    # Only copy bounded ordinary resources. Never copy the original directory,
    # arbitrary binaries, credentials, hidden config, or existing ZIPs.
    $total=0L
    $files=@(Get-ChildItem -LiteralPath $manifestFile.DirectoryName -Force)
    if ($files.Count -gt 100) { throw 'Too many source directory entries.' }
    foreach ($f in $files) {
        if ($f.PSIsContainer -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Use a dedicated flat plugin project directory without links or subdirectories.' }
        if ($f.Name -cnotmatch '^[a-zA-Z0-9_.-]{1,96}$' -or $f.Name.StartsWith('.')) { throw 'Invalid or hidden source filename.' }
        if ($f.Name -notin @('LICENSE','OFL.txt') -and $f.Extension -notin @('.json','.js','.png','.ttf','.otf','.md','.txt')) { throw "Unsupported source file: $($f.Name)" }
        $total+=$f.Length
        if ($f.Length -gt 8MB -or $total -gt 20MB) { throw 'Source resource budget exceeded.' }
        Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $source $f.Name)
    }
    $stagedManifest=Join-Path $source 'plugin.json'
    $stagedEntry=Join-Path $source $m.entry
    $stagedCover=Join-Path $source 'cover.png'
    foreach ($p in @($stagedManifest,$stagedEntry,$stagedCover)) { $null=Read-PlainFile $p }
    if ((Get-FileHash -LiteralPath $manifestFile.FullName).Hash -ne (Get-FileHash -LiteralPath $stagedManifest).Hash) { throw 'Manifest changed while staging.' }
    foreach ($e in Get-ChildItem Env:) {
        if ($e.Name -match '(?i)^(SRANK_|DAOZAI_)|KEY|TOKEN|SECRET|PASSWORD|CREDENTIAL|PROXY') {
            $oldEnv[$e.Name]=$e.Value
            [Environment]::SetEnvironmentVariable($e.Name,$null,'Process')
        }
    }
    $env:DAOZAI_DATA_DIR=Join-Path $work 'isolated-profile'
    $zip=Join-Path $work 'candidate.zip'
    $catalog=Join-Path $catalogDir 'catalog.json'
    Write-Utf8 $catalog '{"format":1,"plugins":[]}'
    Invoke-Native 'test' @('--plugin-test',$stagedManifest)
    Invoke-Native 'pack' @('--plugin-pack',$stagedManifest,$zip)
    Invoke-Native 'submit-test' @('--plugin-submit',$zip,$catalog)
    $index=Get-Content -LiteralPath $catalog -Raw -Encoding UTF8 | ConvertFrom-Json
    $rows=@($index.plugins)
    if ($index.format -ne 1 -or $rows.Count -ne 1) { throw 'Invalid staged catalog.' }
    $row=$rows[0]
    if ($row.id -cne $m.id -or $row.version -cne $m.version) { throw 'Catalog identity mismatch.' }
    $name="plugin-$($m.id)-$($m.version).zip"
    $published=Read-PlainFile (Join-Path $catalogDir $name)
    $hash=(Get-FileHash -LiteralPath $published.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($hash -cne $row.sha256 -or $published.Length -ne $row.size -or $hash -ne (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()) { throw 'Package/catalog checksum mismatch.' }
    $dest=Join-Path $OutputRoot ($m.id+'-'+$m.version+'-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
    $null=New-Item -ItemType Directory -Path $dest -Force
    Copy-Item -LiteralPath $published.FullName -Destination (Join-Path $dest $name)
    Copy-Item -LiteralPath $catalog -Destination (Join-Path $dest 'catalog.preview.json')
    Write-Utf8 (Join-Path $dest "$name.sha256") "$hash  $name"
    $receipt=[ordered]@{schema=1;result='local-preflight-pass';plugin=$m.id;version=$m.version;sdk=$m.api;engineSha256=$engineHash;enginePinVerified=$pinVerified;zip=$name;size=$published.Length;sha256=$hash;checks=@('manifest','native-test','native-pack','native-submit-test','catalog-roundtrip');utc=[DateTime]::UtcNow.ToString('o');published=$false}
    Write-Utf8 (Join-Path $dest 'validation-report.json') ($receipt | ConvertTo-Json -Depth 6)
    $ok=$true
    Write-Host "PASS - output: $dest"
    Write-Host 'Local validation only. Nothing installed, uploaded, or published.'
} finally {
    [Environment]::SetEnvironmentVariable('DAOZAI_DATA_DIR',$null,'Process')
    foreach ($k in $oldEnv.Keys) { [Environment]::SetEnvironmentVariable($k,$oldEnv[$k],'Process') }
    if ($ok) { Remove-Item -LiteralPath $work -Recurse -Force }
    else { Write-Warning "Validation failed. Local diagnostic files retained: $work" }
}
