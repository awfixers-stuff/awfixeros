#!/usr/bin/env python3
"""Refresh sources.json from OpenCode's desktop update API.

The Linux x64 desktop build is advertised by the same update service the app
checks. Its linux-x64-appimage target carries the versioned AppImage URL and
SHA-256, so this script does not need to download the 200 MB AppImage. The
AppImage alias at /update/api/latest/desktop/opencode/opencode-desktop-linux-x86_64.AppImage
redirects to that versioned URL; the JSON manifest at the parent path carries
the hash.

Usage:
  ./update.py            # fetch the latest desktop build and rewrite sources.json
  ./update.py --check    # exit 1 if a newer build is available, write nothing
  ./update.py --print    # print the generated sources.json
"""

from __future__ import annotations

import argparse
import base64
import json
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCES = HERE / "sources.json"

ENDPOINT = "https://opencode.ai/update/api/latest/desktop/opencode"
TARGET = "linux-x64-appimage"
USER_AGENT = "awfixeros-update"


def sri_sha256(hex_digest: str) -> str:
    """Convert the manifest's hex digest to the SRI form Nix expects."""
    return "sha256-" + base64.b64encode(bytes.fromhex(hex_digest)).decode()


def fetch_manifest() -> dict:
    request = urllib.request.Request(ENDPOINT, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def build_source(manifest: dict) -> dict:
    target = manifest["metadata"]["targets"][TARGET]
    return {
        "version": str(manifest["version"]),
        "url": target["url"],
        "hash": sri_sha256(target["sha256"]),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="report whether sources.json is current; write nothing",
    )
    parser.add_argument(
        "--print",
        dest="print_only",
        action="store_true",
        help="print the generated sources.json instead of writing it",
    )
    args = parser.parse_args()

    source = build_source(fetch_manifest())
    current = json.loads(SOURCES.read_text()) if SOURCES.exists() else None

    if args.print_only:
        print(json.dumps(source, indent=2, sort_keys=True))
        return 0

    old_version = (current or {}).get("version", "none")

    if current == source:
        print(f"opencode-desktop: up to date ({source['version']})")
        return 0

    if args.check:
        print(f"opencode-desktop: {old_version} -> {source['version']}")
        return 1

    SOURCES.write_text(json.dumps(source, indent=2, sort_keys=True) + "\n")
    print(f"opencode-desktop: {old_version} -> {source['version']}")
    print(f"wrote {SOURCES}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
