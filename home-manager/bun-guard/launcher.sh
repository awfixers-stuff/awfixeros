#!/bin/sh
# Entry point for the Bun-only command guard. Symlinked as node, npm, npx,
# pnpm, pnpx, yarn, yarnpkg, and corepack; the invoked basename tells the
# guard which command was blocked.
tool="$(basename "$0")"
exec "${BUN_BINARY:-${HOME}/.bun/bin/bun}" "${BUN_ONLY_GUARD:-${HOME}/.local/share/bun-guard/guard.ts}" "$tool" "$@"
