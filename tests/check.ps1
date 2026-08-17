$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$required = @(
    'Makefile',
    'README.md',
    'AGENTS.md',
    'LICENSE',
    'src/wol-send.c',
    'files/etc/config/gl-wol',
    'files/etc/gl-wol/clients.conf',
    'files/etc/init.d/gl-wol',
    'files/etc/init.d/gl-wol-cloudflared',
    'files/usr/sbin/gl-wolctl',
    'files/usr/share/gl-wol/cloudflare-token.env.example',
    'files/www/cgi-bin/wol',
    'scripts/build-release.ps1',
    'scripts/pack-ipk.py',
    'scripts/url_decode.awk'
)
foreach ($relative in $required) {
    $path = Join-Path $root $relative
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing required file: $relative" }
}

$shellFiles = @(
    'files/etc/init.d/gl-wol',
    'files/etc/init.d/gl-wol-cloudflared',
    'files/usr/sbin/gl-wolctl',
    'files/www/cgi-bin/wol'
)
foreach ($relative in $shellFiles) {
    $text = Get-Content -Raw -LiteralPath (Join-Path $root $relative)
    if ($text -match "`r") { throw "$relative contains CRLF; OpenWrt scripts must use LF." }
    if ($text -match '\beval\b') { throw "$relative contains forbidden eval." }
    if (-not $text.StartsWith('#!')) { throw "$relative has no shebang." }
}

$source = Get-Content -Raw -LiteralPath (Join-Path $root 'src/wol-send.c')
foreach ($requiredText in @('SO_BROADCAST', 'SIOCGIFBRDADDR', 'LAN_INTERFACE', 'sendto(')) {
    if (-not $source.Contains($requiredText)) { throw "wol-send.c lacks expected guard: $requiredText" }
}

$python = Get-Command python -ErrorAction Stop
& $python.Source -c "import ast, pathlib; ast.parse(pathlib.Path(r'$root/scripts/pack-ipk.py').read_text(encoding='utf-8'))"
if ($LASTEXITCODE -ne 0) { throw 'IPK packer syntax check failed.' }

$errors = $null
[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'scripts/build-release.ps1'), [ref]$null, [ref]$errors) | Out-Null
if ($errors) { throw "Release builder syntax check failed: $($errors.Extent.Text -join ', ')" }

$nativeGcc = Get-Command gcc -ErrorAction SilentlyContinue
if ($nativeGcc) {
    $macros = (& gcc -dM -E -x c NUL 2>$null) -join "`n"
    if ($macros -notmatch '__MINGW32__') {
        & gcc -std=c11 -Wall -Wextra -Werror -D_DEFAULT_SOURCE -fsyntax-only (Join-Path $root 'src/wol-send.c')
        if ($LASTEXITCODE -ne 0) { throw 'C syntax check failed.' }
    } else {
        Write-Host 'Native MinGW lacks POSIX network headers; C compilation is deferred to the OpenWrt SDK.'
    }
}

Write-Host 'Repository source checks passed.'
