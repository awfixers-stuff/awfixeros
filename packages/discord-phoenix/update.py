#!/usr/bin/env python3
"""Refresh sources.json from Discord's Phoenix update service.

Phoenix is distributed separately from the Electron client at
/distributions/phoenix/manifests/latest. This pins the newest Linux x64 build
on the stable channel.

Usage:
  ./update.py            # fetch the latest stable Phoenix manifest and rewrite sources.json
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

# The updater API rejects requests without a Discord-Updater user agent.
ENDPOINT = (
    "https://updates.discord.com/distributions/phoenix/manifests/latest"
    "?channel=stable&platform=linux&arch=x64"
)
USER_AGENT = "Discord-Updater/1"


def sri_sha256(hex_digest: str) -> str:
    """Convert the manifest's hex digest to the SRI form Nix expects."""
    return "sha256-" + base64.b64encode(bytes.fromhex(hex_digest)).decode()


def fetch_manifest() -> dict:
    request = urllib.request.Request(ENDPOINT, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def build_source(manifest: dict) -> dict:
    full = manifest["full"]
    return {
        "version": ".".join(str(part) for part in full["host_version"]),
        "distro": {
            "url": full["url"],
            "hash": sri_sha256(full["package_sha256"]),
        },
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
        print(f"discord-phoenix: up to date ({source['version']})")
        return 0

    if args.check:
        print(f"discord-phoenix: {old_version} -> {source['version']}")
        return 1

    SOURCES.write_text(json.dumps(source, indent=2, sort_keys=True) + "\n")
    print(f"discord-phoenix: {old_version} -> {source['version']}")
    print(f"wrote {SOURCES}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
