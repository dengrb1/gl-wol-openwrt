#!/usr/bin/env python3
"""Assemble a small, reproducible OpenWrt .ipk from the package sources."""

import argparse
import gzip
import io
import os
import tarfile
from pathlib import Path, PurePosixPath


def tar_gzip(entries, epoch):
    """Return a gzip-compressed tarball made from (name, mode, bytes) entries."""
    buffer = io.BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=buffer, mtime=epoch) as compressed:
        with tarfile.open(mode="w", fileobj=compressed, format=tarfile.GNU_FORMAT) as archive:
            directories = set()
            for name, _, _ in entries:
                path = PurePosixPath(name)
                directories.update(path.parents)
            for directory in sorted((item for item in directories if str(item) != "."), key=str):
                info = tarfile.TarInfo(f"./{directory}/")
                info.type = tarfile.DIRTYPE
                info.mode = 0o755
                info.uid = info.gid = 0
                info.uname = info.gname = "root"
                info.mtime = epoch
                archive.addfile(info)
            for name, mode, payload in entries:
                info = tarfile.TarInfo(f"./{name}")
                info.size = len(payload)
                info.mode = mode
                info.uid = info.gid = 0
                info.uname = info.gname = "root"
                info.mtime = epoch
                archive.addfile(info, io.BytesIO(payload))
    return buffer.getvalue()


def read_source(root, relative):
    return (root / relative).read_bytes().replace(b"\r\n", b"\n")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--helper", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--architecture", required=True)
    parser.add_argument("--depends", required=True)
    args = parser.parse_args()

    root = args.root.resolve()
    helper = args.helper.resolve()
    if not helper.is_file():
        raise SystemExit(f"missing helper: {helper}")
    epoch = int(os.environ.get("SOURCE_DATE_EPOCH", "0"))

    source_files = [
        ("etc/config/gl-wol", 0o600, "files/etc/config/gl-wol"),
        ("etc/gl-wol/clients.conf", 0o600, "files/etc/gl-wol/clients.conf"),
        ("etc/init.d/gl-wol", 0o755, "files/etc/init.d/gl-wol"),
        ("etc/init.d/gl-wol-cloudflared", 0o755, "files/etc/init.d/gl-wol-cloudflared"),
        ("usr/sbin/gl-wolctl", 0o755, "files/usr/sbin/gl-wolctl"),
        ("usr/share/gl-wol/cloudflare-token.env.example", 0o644, "files/usr/share/gl-wol/cloudflare-token.env.example"),
        ("www/gl-wol/cgi-bin/wol", 0o755, "files/www/cgi-bin/wol"),
        ("usr/libexec/gl-wol/url_decode.awk", 0o644, "scripts/url_decode.awk"),
    ]
    data_entries = [(path, mode, read_source(root, source)) for path, mode, source in source_files]
    data_entries.append(("usr/libexec/gl-wol/wol-send", 0o755, helper.read_bytes()))
    installed_size = sum(len(payload) for _, _, payload in data_entries)
    control = (
        f"Package: gl-wol\nVersion: {args.version}\nArchitecture: {args.architecture}\n"
        f"Depends: {args.depends}\nInstalled-Size: {(installed_size + 1023) // 1024}\n"
        "Section: net\nPriority: optional\nMaintainer: dengrb1\nLicense: MIT\n"
        "Description: Private-network low-memory Wake-on-LAN panel for OpenWrt.\n"
    ).encode("utf-8")
    postinst = b"#!/bin/sh\n[ -n \"$IPKG_INSTROOT\" ] && exit 0\n/etc/init.d/gl-wol enable\n/etc/init.d/gl-wol setup\n/etc/init.d/gl-wol start\n"
    prerm = b"#!/bin/sh\n[ -n \"$IPKG_INSTROOT\" ] && exit 0\n/etc/init.d/gl-wol stop\n/etc/init.d/gl-wol disable\n"
    conffiles = b"/etc/config/gl-wol\n/etc/gl-wol/clients.conf\n"
    control_entries = [
        ("control", 0o644, control),
        ("conffiles", 0o644, conffiles),
        ("postinst", 0o755, postinst),
        ("prerm", 0o755, prerm),
    ]
    args.output.parent.mkdir(parents=True, exist_ok=True)
    control_archive = tar_gzip(control_entries, epoch)
    data_archive = tar_gzip(data_entries, epoch)
    # GL.iNet's QSDK opkg expects the modern tar-based IPK container rather
    # than the Debian ar container used by some older OpenWrt releases.
    args.output.write_bytes(
        tar_gzip(
            [
                ("debian-binary", 0o644, b"2.0\n"),
                ("data.tar.gz", 0o644, data_archive),
                ("control.tar.gz", 0o644, control_archive),
            ],
            epoch,
        )
    )


if __name__ == "__main__":
    main()
