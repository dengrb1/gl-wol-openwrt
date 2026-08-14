# GL-WOL contributor notes

## Scope

GL-WOL is an OpenWrt package for a dedicated, private-network Wake-on-LAN
panel. Keep the default listener on `127.0.0.1`; documentation may demonstrate
an explicit ZeroTier or Tailscale address, never a WAN or `0.0.0.0` binding.

## Compatibility

- Target OpenWrt 19.07 and newer on Linux targets with `uhttpd`, `procd`, and
  `openssl-util`.
- Keep shell code POSIX/BusyBox compatible. Do not require Bash, Python, Node,
  LuCI, or a container runtime on the router.
- Build the WOL helper through `$(TARGET_CC)` in the OpenWrt SDK. Do not commit
  target binaries or SDK output.
- Preserve the one-worker `uhttpd` model and the short-lived C helper. Avoid
  adding resident services or large runtimes.

## Security rules

- Never commit router addresses, SSH fingerprints, device MAC addresses,
  passwords, tunnel tokens, private keys, certificates, captures, or deployed
  configuration.
- Treat every HTTP field as hostile data. Do not use `eval`, command
  substitution with user data, or dynamically constructed shell code.
- Keep the CGI process unprivileged. The WOL helper must not use raw sockets or
  require root.
- Retain HTTPS, CSRF protection, secure cookies, session revocation after
  password changes, bounded request sizes, and strict MAC validation.
- New release content must be checked with the repository's secret scan before
  it is committed or published.

## Releases

- A prebuilt release `.ipk` is specific to its OpenWrt target ABI. Its filename
  and release notes must name the tested target.
- Build the release helper as static `aarch64-linux-musl`, then use
  `scripts/build-release.ps1`; publish the `.ipk` with a SHA-256 file.
- Do not upload any router configuration, generated initial password, TLS
  material, tunnel token, or test capture as a release asset.

## Validation

Run `make -C tests check` for local source checks, then build with an OpenWrt
SDK before releasing an `.ipk`. Test at desktop and narrow mobile widths after
changing the CGI markup or CSS. Check shell syntax with a BusyBox-compatible
shell when an OpenWrt device or SDK rootfs is available.
