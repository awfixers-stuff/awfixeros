# Mango SIGABRT crash after generation 377 rebuild

**Date:** 2026-12-17
**Status:** Fixed — libinput 1.33.0 touchpad tap regression pinned out in `flake.nix`
**Component:** `packages/mango` (custom mango fork) via `mangoLatest` in `flake.nix`

## Summary

Starting 2026-12-17, the custom mango build aborts with `SIGABRT` (`sig=6`), killing
the whole Wayland session and dropping back to the SDDM greeter. It crashed twice in
one boot:

- `14:42:14.430` — pid 1722
- `15:33:37.681` — pid 78822

Both were `/nix/store/620qkchbqsgyhh4dl0yvmaal7822dz2f-mango-nightly/bin/mango`.
The custom build had run for weeks without this. It started immediately after
rebuilding to generation 377 that morning.

Not an external kill: no OOM, no kernel panic/segfault, no thermal event. Mango
itself called `abort()` (failed assertion / fatal wlroots error).

## Evidence

```
Dec 17 13:15:24  generation 377 built (nixpkgs 27.05.20261216.23bf328, kernel 6.18.68)
Dec 17 13:20:56  boot
Dec 17 13:21:24  user session starts (mango pid 1722)
Dec 17 14:42:14.430  audit: ANOM_ABEND pid=1722 comm="mango" exe=".../620qk...-mango-nightly/bin/mango" sig=6 res=1
Dec 17 14:42:14.446  xdg-desktop-portal-gtk: Error reading events from display: Broken pipe
Dec 17 14:42:14.450  Telegram: The Wayland connection broke. Did the Wayland compositor die?
Dec 17 14:42:14.579  pipewire: X11 display (:0) has encountered a fatal I/O error
Dec 17 14:42:14.588  sddm-helper: [PAM] Closing session for awfixer
Dec 17 14:42:14.679  sddm: Auth: sddm-helper exited with 6
Dec 17 14:42:14.736  sddm: Greeter starting...
Dec 17 14:42:21.219  new session starts (mango pid 78822)
Dec 17 15:33:37.681  audit: ANOM_ABEND pid=78822 comm="mango" sig=6 res=1
Dec 17 15:33:37.722  sddm-helper: [PAM] Closing session
Dec 17 15:33:37.861  sddm: Greeter starting...
```

Ruled out:

- No OOM/`Out of memory`/`oom-kill`, no kernel `BUG:`/`segfault`/`panic` in the
  kernel log for that boot.
- `macbook-thermal` was reading 63–73 °C normally right up to the abort.
- No mango output in the journal before either abort (SDDM launches it via
  `wayland-session`, so stderr is not captured).
- No core dump: `modules/systemd.nix:76` sets `systemd.coredump.enable = false`,
  and `ulimit -c` is `0`.

## What changed

The local mango source and its config are unchanged:

- `packages/mango` last commit: `6b591b4` (2026-12-04, mlaunch only).
- `home-manager/mango.nix`, `modules/mango.nix`: unchanged; the generated
  `mango-config.conf` diffed identical between generations 376 and 377.

Generation 377 rebuilt mango against newer nixpkgs dependencies:

| | Gen 376 (working for weeks) | Gen 377 (crashing) |
| --- | --- | --- |
| Built | 2026-12-14 17:40 | 2026-12-17 13:15 |
| nixpkgs | `27.05.20261209.a349d4b` | `27.05.20261216.23bf328` |
| mango store path | `jddqlrys...-mango-nightly` | `620qkchb...-mango-nightly` |
| wlroots | 0.20.2 | **0.20.3** |
| libinput | 1.31.3 | **1.33.0** |
| glibc | 2.44-57 | **2.44-79** |
| scenefx | 0.5 | 0.5 |

`flake.lock` was bumped today (nixpkgs `a349d4b...` → `23bf328...`). Uncommitted
working-tree changes also exist for the rebuild (`modules/environment.nix` added
`lapce` + `chromium`, package pins refreshed), but none touch mango.

Prime suspect: **wlroots 0.20.3** (or libinput 1.33.0) tripping an abort in the
custom mango fork — likely an assertion mismatch in mango or wlroots. Needs a
backtrace / assertion message to confirm.

## Implementation plan

1. **Get the abort message first** (before changing behavior):
   - Enable coredumps: flip `systemd.coredump.enable = true` in
     `modules/systemd.nix:76` (or temporarily raise `ulimit -c unlimited`), then
     `coredumpctl info <pid>` after the next crash for the backtrace.
   - Capture mango's stderr: run mango from a TTY or wrap `Exec=` in the session
     desktop file so the wlroots/assert message goes to a file instead of being
     swallowed by SDDM.
   - Alternatively build with ASAN: in `flake.nix`, pass `debug = true` to
     `pkgs.callPackage ./packages/mango/nix { systemd = pkgs.systemd; debug = true; }`
     (`packages/mango/nix/default.nix` → meson `-Dasan=true`), which turns aborts
     into a readable ASAN/backtrace.
2. **Confirm the regression window**: switch back to generation 376
   (`jddqlrys...-mango-nightly`, wlroots 0.20.2 / libinput 1.31.3) or switch to
   it at the greeter; if the crashes stop, the trigger is in today's nixpkgs bump,
   not the custom mango source. Check wlroots 0.20.3 changes / newly active
   assertions.
3. **Fix**:
   - If it's a wlroots 0.20.3 regression: pin wlroots/scenefx back to the 0.20.2
     build for `mangoLatest` (or revert the nixpkgs lock to `a349d4b...` while
     keeping the other bumps), or patch the offending assert/check in
     `packages/mango/src`.
   - If it's a mango bug exposed by newer libs: patch it in `packages/mango/src`
     (only asserts in-tree today are `src/ext-protocol/text-input.c:378,468` and
     `src/layout/arrange.c:1103,1105`, but wlroots asserts also abort).
4. After a fix, confirm the coredump/ASAN build is no longer needed and restore
   `systemd.coredump.enable = false` if desired.

## Root cause

**libinput 1.33.0** (bumped in gen 377 from 1.31.3) contains a touchpad tap
state-machine regression introduced by `f4370cfd` ("touchpad: Ignore former
palms during tapping correcly"). A former palm that returns to
`TOUCH_HOVERING` is not counted in `tp->nfingers_down`, but the tap handler
still re-begins it, incrementing `tp->tap.nfingers_down` without a matching
touch. The next tap-state check aborts the process:

```
../libinput/src/evdev-mt-touchpad-tap.c:1367: tp_tap_handle_state:
Assertion `tp->tap.nfingers_down <= tp->nfingers_down' failed.
```

That is a `SIGABRT` raised inside `libinput_dispatch()` in the compositor
process (hence `audit` reports `comm="mango"` with no kernel/OOM event; the
assertion message went to SDDM's overwritten `wayland-session.log`). Mango
enables tap-to-click by default (`tap_to_click = 1`), and this laptop's Apple
SPI touchpad exercises the palm/hover path, so ordinary touchpad use aborts
Mango. The same regression caused a wave of compositor crashes on other
laptops (libinput issues #1389, #1393–#1399) and was fixed upstream in
libinput **1.33.1** by `f3260513` ("touchpad: don't re-begin tapping for
former palms that hover").

wlroots 0.20.3 was only a coincidental bump in the same nixpkgs update.

## Applied fix

`flake.nix` now overrides libinput to 1.33.1 for Mango's dependency chain
(libinput → wlroots → scenefx → `mangoLatest`) and passes the rebuilt
dependencies into `packages/mango/nix`. The override is version-gated so it
becomes a no-op once nixpkgs ships libinput >= 1.33.1. It intentionally does
not use a global nixpkgs overlay (which would rebuild unrelated consumers such
as Hyprland/Weston just for this compositor fix).

Verified:

- `mangoLatest` builds as `/nix/store/g6a01834...-mango-nightly`.
- `ldd` resolves `libinput.so.10` to `libinput-1.33.1`, with rebuilt
  `wlroots-0.20.3` and `scenefx-0.5`.
- New mango binary validates the current config (`mango -c ... -p` exits 0).

Coredumps/ASAN are no longer needed for this issue; `systemd.coredump.enable`
can stay `false`.
