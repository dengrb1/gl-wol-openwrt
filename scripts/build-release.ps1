[CmdletBinding()]
param(
    [string] $Version = '1.0.0',
    [string] $Release = '1',
    [string] $Architecture = 'aarch64_cortex-a53_neon-vfpv4',
    [string] $Dependency = 'uhttpd, libustream-openssl20201210, openssl-util',
    [string] $ZigPath = 'zig'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dist = Join-Path $root 'dist'
$helper = Join-Path $dist 'wol-send'
$python = Get-Command python -ErrorAction Stop

if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'Version must be semantic, for example 1.0.0.' }
if ($Release -notmatch '^\d+$') { throw 'Release must be numeric.' }
if ($Architecture -notmatch '^[A-Za-z0-9_+-]+$') { throw 'Invalid package architecture.' }
New-Item -ItemType Directory -Force $dist | Out-Null

& $ZigPath cc -target aarch64-linux-musl -mcpu=cortex_a53 -static -Os -s -D_DEFAULT_SOURCE -o $helper (Join-Path $root 'src\wol-send.c')
if ($LASTEXITCODE -ne 0) { throw 'Zig cross-compilation failed.' }

$output = Join-Path $dist ("gl-wol_{0}-{1}_{2}.ipk" -f $Version, $Release, $Architecture)
& $python.Source (Join-Path $PSScriptRoot 'pack-ipk.py') --root $root --helper $helper --output $output --version ("{0}-{1}" -f $Version, $Release) --architecture $Architecture --depends $Dependency
if ($LASTEXITCODE -ne 0) { throw 'IPK assembly failed.' }

$hash = (Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath "$output.sha256" -Encoding ascii -NoNewline -Value "$hash  $([IO.Path]::GetFileName($output))"
Write-Host "Built $output"
Write-Host "SHA-256 $hash"
