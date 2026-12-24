# ACW's NixOS Conf

Single-flake NixOS configuration for one x86_64-linux laptop: the 12" Retina MacBook9,1 (m3-6Y30, 8 GiB RAM, fanless). OS modules, Home Manager setup, vendored package builds, and encrypted secrets all live in this repository.

The git remote is [`awfixer/osconf`](https://github.com/awfixer/osconf), but the checkout lives at `~/awfixeros` — that path is hardcoded in the auto-update service, shell aliases, and flake paths. The hostname is `nixos` and the user is `awfixer`.

## Rebuild

```sh
git -C ~/awfixeros pull
sudo nixos-rebuild switch --flake ~/awfixeros#laptop
```

`.#nixos` is an alias of the same config kept for older muscle memory. In zsh:

- `nrs` — garbage-collect old generations, then `nixos-rebuild switch` with `--fallback --verbose --no-reexec`, then restart the Home Manager user unit
- `hm-act` — restart `home-manager-awfixer.service` only
- `nfu` — `nix flake update` for the branch inputs `nixpkgs home-manager sops-nix nix-flatpak rust-overlay`

## Update pins

```sh
scripts/update-pins.py
```

The script finds every `packages/<name>/default.nix` and every `flake.nix`. It moves GitHub release, npm, redirect, `latest.json`, and apt-index pins to the newest matching release, refreshes hashes, then builds those packages and each NixOS configuration. Adding a package or a flake input does not require editing the script.

An apt pin is a comment `# update: apt <Packages URL>` above `version`. The index stanza is `Package: 1password` unless the comment adds a second word (`# update: apt <url> <package>`). A `~` in the Debian version is written as `-` so it matches the upstream tarball name. `packages/1password` tracks the Linux beta channel this way, including the bundled `1password-mcp`.

A pin stays where it is when a comment above it says `# update: skip`, when a flake URL contains a 40-character commit, or when the input tracks a branch. Branch inputs such as `nixpkgs` move with the `nfu` alias, or with `scripts/update-pins.py --inputs`. A `# update: skip` in the first 20 lines of a `flake.nix` freezes that whole flake.

`scripts/update-pins.py --check` prints the plan and does not write or build.

A package whose upstream is not a GitHub/npm/apt source can ship an executable `update.py` next to its `default.nix`; the update script discovers and runs it:

- `packages/discord-canary` — `updates.discord.com`; pin lives in `sources.json`, `update.py --check` reports without writing
- `packages/discord-phoenix` — stable Phoenix channel; same `sources.json` / `update.py` layout
- `packages/opencode-desktop` — opencode.ai desktop update API; `update.py` reads the `linux-x64-appimage` target's version, URL, and SHA-256 into `sources.json`

### Automatic updates

- `awfixeros-auto-update.timer` (defined in `modules/auto-update.nix`) runs `python3 scripts/update-pins.py --check` as root every hour on the hour. When the check flags a bump or a leftover fake hash to repair, the service runs `scripts/update-pins.py` and then `nixos-rebuild switch --flake /home/awfixer/awfixeros#laptop`. Follow it with `journalctl -u awfixeros-auto-update.service`; trigger it immediately with `sudo systemctl start awfixeros-auto-update.service`.
- `awfixeros-flake-update.timer` runs `nix flake update` daily. If `flake.lock` changes, the service runs `nixos-rebuild switch --flake /home/awfixer/awfixeros#laptop`. Logs: `journalctl -u awfixeros-flake-update.service`; trigger it with `sudo systemctl start awfixeros-flake-update.service`.
- Both services share `/run/awfixeros-auto-update.lock` so they never update or switch concurrently, and the GC/optimise/cache jobs skip while the lock is held or Nix builders are active.

## Repository layout

| Path | Contents |
| --- | --- |
| [`flake.nix`](flake.nix) | Flake entry point: inputs, exported packages, dev shell, `nixosConfigurations.laptop` |
| [`hosts/laptop/`](hosts/laptop/) | Machine-specific config: hardware, memory/zram/swap, kernel module pruning, thermal governor |
| [`modules/`](modules/) | NixOS modules, imported via `modules/default.nix` |
| [`home-manager/`](home-manager/) | Per-user Home Manager modules for user `awfixer` |
| [`packages/`](packages/) | Vendored derivations built via `callPackage` and exposed through the nixpkgs overlay |
| [`scripts/update-pins.py`](scripts/update-pins.py) | Pin updater and builder |
| [`secrets/secrets.yaml`](secrets/secrets.yaml) | sops-nix encrypted secrets |
| [`.sops.yaml`](.sops.yaml) | Public age key and creation rules for `secrets/` |

## Flake inputs

- **nixpkgs** — `nixos-unstable`, with `allowUnfree`
- **home-manager**, **sops-nix** — follow nixpkgs
- **nix-flatpak** — `v0.8.0` (Cohesion on Flathub, Orion GTK beta on its own remote)
- **acwm** — local path flake at `/home/awfixer/Projects/acwm` (`git+file:///home/awfixer/Projects/acwm`), the Zig Wayland compositor. It keeps its own locked nixpkgs (libinput 1.31.3 / wlroots 0.20.2) to avoid the system libinput 1.33.0 touchpad tap-state abort, and is not bumped by `update-pins.py` or `nfu`
- **rust-overlay** — nightly toolchain overlay (`nixpkgs` follows), moved by `nfu`
- **hermes-agent** — [Hermes Agent](https://github.com/NousResearch/hermes-agent) flake pinned to `v1.0.7` (tag input; `update-pins.py` bumps it). Builds the CLI (`hermes-cli`) and Electron desktop (`hermes-desktop`), combined as `hermes-agent`. Keeps upstream's locked nixpkgs for its patchelf patch.

## Hardware & system modules (`hosts/laptop`, `modules/`)

The host is a fanless MacBook9,1:

- `hosts/laptop/kernel.nix` codifies the hardware dump: initrd only loads `xhci_pci`/`nvme`, prunes unused SOF/AVS, PMC telemetry, and iTCO watchdog modules, pins legacy HDA with `dsp_driver=1`, and disables the NMI watchdog.
- `hosts/laptop/memory.nix` sets up 200% zram (zstd, capped at 16 GiB) plus a 12 GiB `/var/lib/swapfile`, disk-backed `/tmp`, and swap-friendly sysctls.
- `hosts/laptop/thermal.nix` installs `macbook-thermal`, a userspace governor that caps RAPL at 15/22 W and throttles above 85 °C, with the `balanced` power profile as default.

Imported modules in `modules/default.nix`:

- **environment** — systemd-boot, NetworkManager, Cloudflare timesync, `en_US.UTF-8`, `America/Los_Angeles`, daily CLI and GUI packages (Signal, Telegram, Ghostty, foot, Zed, Lapce, Chromium, Discord Canary/Phoenix, Readest, media/CLI tools)
- **desktop** — SDDM Wayland with the `sddm-astronaut` theme, dconf/gvfs, upower, power-profiles-daemon, Intel iGPU graphics, `NIXOS_OZONE_WL=1`. libinput tapping is disabled because nixpkgs Weston/libinput 1.33.0 aborts on this laptop's Apple SPI touchpad at the SDDM greeter; acwm uses its own locked libinput 1.31.3.
- **acwm** — Wayland session default, login entry, oo7 Secret Service/portal, and absolute-path overrides for the `acwm-portal` user units
- **1password** — browser support manifest, allowed browser list, and Chromium-family native messaging hosts (Helium, Orion GTK, Brave)
- **chromium** — system Chromium with the 1Password extension and `FIRECRAWL_CHROME_PATH`
- **firewall** — inbound traffic dropped, no open ports, ping disabled, OpenSSH server and initrd SSH disabled
- **security** — AppArmor, auditd rules, USBGuard, fwupd, sudo hardening, PAM fail delays, kernel hardening sysctls and cmdline params
- **privacy** — Tor Browser, Mullvad Browser, tor/torsocks/nyx and Mullvad VPN installed; all tor and mullvad daemons left off
- **flatpak** — `flathub` and `orion-beta` remotes with Cohesion and Orion GTK installed
- **nixpkgs** — the local package overlay, flakes enabled, `max-jobs = 1` (8 GiB machine)
- **nixld** — `programs.nix-ld` with GTK/X11/Wayland/GL libraries for unpatched binaries
- **playwright** — Playwright CLI, driver, browsers, and MCP server on one nixpkgs revision; session env points local npm/Bun installs at the store browsers
- **rust** — `rust-overlay` nightly toolchain with clippy, rustfmt, rust-analyzer, cranelift preview, plus mold, kache, and cargo-sweep
- **programming** — Go, Kotlin/Gradle/JDK, Android tools, protobuf, OpenTofu, just, Clang, PHP/Composer, Gleam, Erlang/Elixir, GCC/make, Python, Node, uv, watchman
- **hacking** — scanners and packet tools (nmap, nikto, Burp Suite, Metasploit, tcpdump, masscan, DNS recon tools, etc.)
- **services** — xkb `us`, PipeWire/WirePlumber, Docker, Bluetooth + Blueman, RTKit
- **systemd** — OOM killers disabled, `DefaultOOMPolicy=continue`, overcommit and panic-on-OOM sysctls, no IO/IP accounting
- **gc** — central disk-cleanup policy: 8–20 GiB free-store bounds, daily GC keeping 7 days of generations, weekly store optimise, Docker prune (volumes included), cargo-sweep, user cache cleanup with exclusions, OpenCode snapshot pruning, Bun/npm cache pruning, trash cleanup; all gated on load/builders/auto-update lock
- **auto-update** — the two timers and locked rebuild services described above
- **users** — `awfixer` in `networkmanager`, `wheel`, `docker`, shell `zsh`, core dumps disabled
- **programs** — zsh/htop/iftop enabled, atop CLI only
- **sops** — see [Secrets](#secrets)

## Home Manager (`home-manager/`)

Imported modules in `home-manager/default.nix` configure user `awfixer`:

- **acwm** — Wayland compositor settings (monitor scale 1.5, floating bar, tile layout, keybinds, 1Password autostart)
- **ghostty** — Ghostty config (JetBrains Mono, black background, zsh integration; binary installed system-wide)
- **helium** / **helium-devtools** — Helium wrapper with the devtools extension, remote-debugging seeding, and `helium-devtools` MCP server; activation generates the bridge token/config
- **rust** — nightly cargo wrapper (cranelift for dev, llvm for debugging) and cargo config
- **bun** / **bun-only** — pinned `bun add --global` CLIs plus the Bun-only guard: `node`, `nodejs`, `npm`, `npx`, `pnpm`, `pnpx`, `yarn`, `yarnpkg`, and `corepack` are shadowed in the user profile by a launcher that exits 127 with a JSON error naming the `bun`/`bunx` replacement (and transparently re-execs `#!/usr/bin/env node` CLIs under `~/.bun/install/global` with Bun)
- **grok-shebangs** — activation rewrites `#!/bin/bash` shebangs under `~/.grok` and Hyprland custom scripts so NixOS can exec plugin hooks
- **apps** — Gloomberb, Grok Bot, Grok Build, Hermes Agent (CLI + desktop), OpenCode Desktop, Kraken Desktop, Spotifast, Penguin Mail, Wispr Flow
- **readest** — wrapper persists Readest's CEF cache under `$XDG_STATE_HOME/readest` so cache cleanup doesn't log it out; desktop entry overridden
- **keyring** — oo7 Secret Service (gnome-keyring off), libsecret, Seahorse, sops/age; `SOPS_AGE_KEY_FILE` set
- **git** / **ssh** — active identity `awfixer` (switchable to `solved`), 1Password SSH agent for login and signing, `SSH_AUTH_SOCK` pointed at the 1Password agent
- **zsh** — oh-my-zsh, autosuggestions, syntax highlighting, history search, plugins, aliases (`nrs`, `hm-act`, `nfu`, etc.), extra PATH entries
- **direnv** — nix-direnv with zsh integration and `.env` autoload
- **screenshots** — `screenshot-region`, `screenshot-full`, `screenshot-window` (grim/slurp/satty → clipboard + `~/Pictures/Screenshots`)
- **appearance** — dark mode via GSettings/dconf
- **packages** — CLI/GUI utilities, session helpers (gnome-calendar, power stats, mission-center, wlogout), on-demand LibreOffice, OnlyOffice, Ente Auth/Desktop, Filen
- **user-dirs** — XDG user directories including `~/Projects`, locale `en_US`
- **default.nix** — XDG MIME defaults: Chromium for HTML, Helium for HTTP(S), OnlyOffice for MS Office formats, LibreOffice for ODF, plus deep links (`kraken`, `cursor`, `grokbot`, `sand`, `wispr-flow`, `opencode`, `readest`, `discord` → Discord Phoenix)

## Exported packages

Build any of these without switching the whole system:

```sh
nix build .#kraken-desktop
```

| Output | What it is |
| --- | --- |
| `helium-browser` | Helium browser (AppImage repackaged) |
| `helium-devtools` | Python MCP server / devtools bridge for Helium (`packages/helium-devtools`, pytest suite included) |
| `gloomberb` | [Gloomberb](https://github.com/gloom-sh/gloomberb) binary wrapper |
| `grok-build-desktop` | Grok Build desktop (Cursor "Golden" channel AppImage, built with `buildVscode`) |
| `grok-bot` | Grok Bot desktop agent (`.deb` repackaged) |
| `hermes-agent` | Hermes Agent CLI/TUI and Electron desktop app (`hermes` + `hermes-desktop`) |
| `hermes-cli`, `hermes-desktop` | Granular upstream Hermes Agent CLI and desktop outputs |
| `discord-canary` | Vanilla Discord Canary (latest Linux x64 build from updates.discord.com) |
| `discord-phoenix` | Discord Phoenix, the Rust client (latest stable Linux x64 build) |
| `kraken-desktop` | Kraken Desktop |
| `spotifast` | Spotifast native Spotify client |
| `penguin-mail` | Penguin Mail (GTK4 / WebKitGTK) |
| `wispr-flow` | Wispr Flow voice dictation (AppImage, patched for NixOS) |
| `opencode-desktop` | OpenCode desktop (latest Linux x64 AppImage from opencode.ai) |
| `rootapp` | Root community chat app (Linux x64 AppImage, patched for NixOS) |
| `omnidiff` | Content-aware diff for code, images, fonts, archives, PDFs; includes zsh completion |
| `onepassword-beta` | 1Password Linux beta, including `1password-mcp` |
| `playwright-test`, `playwright-browsers`, `playwright-driver`, `prisma`, `prisma-engines` | System Playwright/Prisma binaries reused outside the OS config |

`packages/` also holds `macbook-thermal`, which is exposed through the nixpkgs overlay and installed by `hosts/laptop/thermal.nix` rather than as a top-level flake package.

### Dev shell

```sh
nix develop ~/awfixeros
```

Provides Node.js, Playwright, Prisma, PHP with Composer, and exports `PLAYWRIGHT_BROWSERS_PATH`, `PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD`, `PRISMA_SCHEMA_ENGINE_BINARY`, `PRISMA_FMT_BINARY`, and related variables so project-local npm/Bun installs use the system binaries instead of downloading their own. Locally built Prisma engines under `~/.local/prisma/bin` are preferred when present.

## Secrets

Secrets are managed with [sops-nix](https://github.com/Mic92/sops-nix) using an age key:

- `~/.config/sops/age/keys.txt` — used by the `sops` CLI and by NixOS activation (`sops.age.keyFile` in `modules/sops.nix`)
- `.sops.yaml` — holds only the public age key and only encrypts files under `secrets/`

Edit with `sops secrets/secrets.yaml`. Declared secrets: `placeholder`, `nix-access-token-github`, `depot-token`. The age private key should be backed up in 1Password ("awfixeros — sops age key"); never commit key material.
