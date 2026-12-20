#!/usr/bin/env python3
"""Refresh sources.json from the Discord desktop update service.

The desktop client asks updates.discord.com for a JSON manifest describing the
latest host build and its separately versioned modules; this script does the
same for Linux x64 and pins the URLs and SHA-256 hashes in sources.json.

Usage:
  ./update.py            # fetch the latest canary manifest and rewrite sources.json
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
    "https://updates.discord.com/distributions/app/manifests/latest"
    "?channel=canary&platform=linux&arch=x64"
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
        "modules": {
            name: {
                "version": module["full"]["module_version"],
                "url": module["full"]["url"],
                "hash": sri_sha256(module["full"]["package_sha256"]),
            }
            for name, module in sorted(manifest["modules"].items())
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
        print(f"discord-canary: up to date ({source['version']})")
        return 0

    if args.check:
        print(f"discord-canary: {old_version} -> {source['version']}")
        return 1

    SOURCES.write_text(json.dumps(source, indent=2, sort_keys=True) + "\n")
    print(f"discord-canary: {old_version} -> {source['version']}")
    print(f"wrote {SOURCES}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
