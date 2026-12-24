# Central disk cleanup policy: every scheduled cleanup job and the thresholds
# it uses are configured in `cfg` below.
{ config, lib, pkgs, ... }:

let
  userName = "awfixer";
  userHome = "/home/awfixer";

  cfg = {
    # ---------------------------------------------------------------------------
    # Nix store
    # ---------------------------------------------------------------------------

    # Keep / from filling up (which breaks app settings and session state).
    # The Nix daemon auto-collects between these bounds during store pressure.
    minFreeGiB = 8;
    maxFreeGiB = 20;

    # Hardlink duplicate files as they are added; weekly optimise is the safety
    # net. Turn this off if build file-linking overhead costs too much time.
    autoOptimiseStore = true;

    # Scheduled GC removes old generations and unreachable store paths.
    gcEnable = true;
    keepGenerations = "7d";
    gcSchedule = "daily";
    gcRandomDelay = "30min";

    # `weekly` is implemented as a daily timer with a 7-day stamp: a busy day
    # is skipped by the gate and retried the next day. Optimise is CPU/I/O
    # heavy (it deduplicates the whole store), so it runs Nice=19/idle and only
    # when the machine is quiet.
    optimiseEnable = true;
    optimiseIntervalDays = 7;
    optimiseSchedule = "daily";
    optimiseRandomDelay = "30min";

    # Skip system GC/optimise when the 1-minute load is at or above this (2-core
    # fanless laptop). Auto-update lock and active builders are always checked.
    busyLoad = 1;

    # ---------------------------------------------------------------------------
    # Container + build cleanup
    # ---------------------------------------------------------------------------

    dockerPrune = true;
    dockerPruneSchedule = "daily";
    dockerPruneRandomDelay = "15min";
    # `--all` removes every image not used by a container (not just dangling
    # ones) and unused build cache. dockerPruneVolumes also deletes every unused
    # named and anonymous volume.
    dockerPruneFlags = [ "--all" ];
    dockerPruneVolumes = true;

    cargoSweep = true;
    cargoSweepDays = 7;
    cargoSweepSchedule = "daily";

    # ---------------------------------------------------------------------------
    # User caches (run as awfixer, low priority)
    # ---------------------------------------------------------------------------

    cacheClean = true;
    cacheSchedule = "daily";
    cacheRandomDelay = "30min";
    # Delete files under ~/.cache older than this. Some apps keep durable
    # webview state (localStorage/login) in XDG_CACHE_HOME, so excluded dirs
    # below are skipped. ~/.cache/kache is excluded because kache enforces its
    # own local_max_size cap.
    cacheMaxAgeDays = 14;
    cacheExcludeDirs = [
      "kache"
      # Nix keeps bare git repos under ~/.cache/nix/tarball-cache-v2; deleting
      # empty dirs there removes their refs/ and breaks flake fetching.
      "nix"
      # Readest's CEF profile lives here if it is ever launched outside the
      # wrapper in home-manager/readest.nix; never prune its auth/settings.
      "com.bilingify.readest"
    ];

    # OpenCode stores git snapshots per project under ~/.local/share/opencode/
    # snapshot; these accumulate indefinitely. Delete snapshots idle for longer
    # than this. Set pruneOpencodeSnapshots = false to keep all undo history.
    pruneOpencodeSnapshots = true;
    opencodeSnapshotMaxAgeDays = 30;

    # Built-in package-manager caches live outside ~/.cache.
    bunCachePrune = true;
    bunCacheMaxAgeDays = 30;
    # Clear npm's content cache once it grows above this; prune old self-
    # contained npx installs separately.
    npmCacheClean = true;
    npmCacheMaxMiB = 1024;
    npmNpxMaxAgeDays = 30;

    # Remove ~/.local/share/Trash entries older than this (0 disables).
    trashMaxAgeDays = 30;

    # ---------------------------------------------------------------------------
    # Logs
    # ---------------------------------------------------------------------------
    journalMaxUse = "200M";
    journalRuntimeMaxUse = "64M";
    journalMaxRetention = "14day";
    journalMaxFileSec = "7day";
  };

  cacheExcludes = lib.concatMapStringsSep " " (name: "! -path \"$cache/${name}\" ! -path \"$cache/${name}/*\"") cfg.cacheExcludeDirs;

  gcGate = pkgs.writeShellScript "awfixeros-gc-gate" ''
    set -u
    export PATH="${lib.makeBinPath [
      pkgs.coreutils
      pkgs.procps
      pkgs.util-linux
      pkgs.gnugrep
    ]}:$PATH"

    # Skip while an auto-update / flake-update / rebuild holds the shared lock.
    if ! flock -n /run/awfixeros-auto-update.lock true 2>/dev/null; then
      echo "awfixeros-gc: auto-update is running; skipping"
      exit 1
    fi

    if [ "$(cut -d. -f1 /proc/loadavg)" -ge ${toString cfg.busyLoad} ]; then
      echo "awfixeros-gc: load $(cat /proc/loadavg) is high; skipping"
      exit 1
    fi

    if ps -eo user= | grep -q '^nixbld'; then
      echo "awfixeros-gc: nix builders are active; skipping"
      exit 1
    fi

    if ps -eo args= | grep -q '[n]ix-store --optimise'; then
      echo "awfixeros-gc: nix-store --optimise is running; skipping"
      exit 1
    fi
    exit 0
  '';

  # `nix.gc` only trims root/system profiles; Home Manager keeps its own
  # generation links under ~/.local/state/nix/profiles for awfixer.
  pruneHomeManager = pkgs.writeShellScript "awfixeros-prune-home-manager" ''
    set -u
    export PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.util-linux ]}:$PATH"
    profile=${lib.escapeShellArg "${userHome}/.local/state/nix/profiles/home-manager"}
    if [ -e "$profile" ] && id -u ${lib.escapeShellArg userName} >/dev/null 2>&1; then
      if ! ${lib.getExe' pkgs.util-linux "runuser"} -u ${lib.escapeShellArg userName} -- \
        env HOME=${lib.escapeShellArg userHome} USER=${lib.escapeShellArg userName} \
        ${config.nix.package.out}/bin/nix-env \
        --profile "$profile" --delete-generations ${lib.escapeShellArg cfg.keepGenerations}; then
        echo "awfixeros-gc: could not prune home-manager generations" >&2
      fi
    fi
  '';

  optimiseStamp = "/var/lib/awfixeros-gc/optimise.stamp";
  optimiseGuard = pkgs.writeShellScript "awfixeros-optimise-guard" ''
    set -u
    export PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.findutils ]}:$PATH"
    if ! ${gcGate}; then
      exit 1
    fi
    if [ -e ${lib.escapeShellArg optimiseStamp} ]; then
      if [ -z "$(find ${lib.escapeShellArg optimiseStamp} \
        -mmin +${toString (cfg.optimiseIntervalDays * 24 * 60)} -print -quit)" ]; then
        echo "awfixeros-gc: optimise ran within ${toString cfg.optimiseIntervalDays} days; skipping"
        exit 1
      fi
    fi
    exit 0
  '';

  # cargo-sweep --time is whole days. On relatime, fingerprint atime stays at
  # creation until the file is rewritten, so a short window deletes artifacts
  # a build is still reading. Seven days keeps incremental state across a work
  # week. Kache holds the copy that survives a sweep.
  cargoSweep = pkgs.writeShellScript "cargo-sweep-projects" ''
    set -eu
    export PATH="${lib.makeBinPath [ pkgs.rust-nightly pkgs.procps pkgs.coreutils ]}:$PATH"
    if pgrep -x rustc >/dev/null 2>&1 || pgrep -x cargo >/dev/null 2>&1 || pgrep -x kache >/dev/null 2>&1; then
      echo "cargo, rustc, or kache is running; skipping sweep"
      exit 0
    fi
    root="$HOME/Projects"
    mkdir -p "$root"
    exec ${lib.getExe pkgs.cargo-sweep} sweep --recursive --time ${toString cfg.cargoSweepDays} "$root"
  '';

  cacheClean = pkgs.writeShellScript "awfixeros-cache-clean" ''
    set -u
    export PATH="${lib.makeBinPath [ pkgs.coreutils pkgs.findutils pkgs.nodejs ]}:$PATH"
    cache="$HOME/.cache"
    if [ -d "$cache" ]; then
      find "$cache" -type f -mtime +${toString cfg.cacheMaxAgeDays} \
        ${cacheExcludes} -delete
      find "$cache" -mindepth 1 -depth -type d -empty \
        ${cacheExcludes} -delete
    fi
    ${lib.optionalString cfg.pruneOpencodeSnapshots ''
      snapshots="$HOME/.local/share/opencode/snapshot"
      if [ -d "$snapshots" ]; then
        find "$snapshots" -mindepth 2 -maxdepth 2 -type d \
          -mtime +${toString cfg.opencodeSnapshotMaxAgeDays} -print |
          while IFS= read -r snapshot; do
            # Only remove when nothing inside was touched recently: the repo
            # root mtime stops changing once its top-level dirs exist.
            if [ -z "$(find "$snapshot" -mtime -${toString cfg.opencodeSnapshotMaxAgeDays} -print -quit)" ]; then
              rm -rf -- "$snapshot"
            fi
          done
        find "$snapshots" -mindepth 1 -maxdepth 1 -type d -empty -delete
      fi
    ''}
    ${lib.optionalString (cfg.trashMaxAgeDays > 0) ''
      trash="$HOME/.local/share/Trash"
      if [ -d "$trash/files" ]; then
        find "$trash/files" -mindepth 1 -maxdepth 1 \
          -mtime +${toString cfg.trashMaxAgeDays} -print |
          while IFS= read -r path; do
            name=$(basename -- "$path")
            rm -rf -- "$path"
            rm -f -- "$trash/info/$name.trashinfo"
          done
        if [ -d "$trash/info" ]; then
          find "$trash/info" -mindepth 1 -maxdepth 1 -type f \
            -mtime +${toString cfg.trashMaxAgeDays} -delete
        fi
      fi
    ''}
    ${lib.optionalString cfg.bunCachePrune ''
      bun="$HOME/.bun/bin/bun"
      if [ -x "$bun" ]; then
        BUN_INSTALL="$HOME/.bun" "$bun" pm cache prune \
          --max-age ${toString cfg.bunCacheMaxAgeDays} || \
          echo "awfixeros-gc: bun cache prune failed" >&2
      fi
    ''}
    ${lib.optionalString cfg.npmCacheClean ''
      npm_cache="$HOME/.npm/_cacache"
      if [ -d "$npm_cache" ]; then
        npm_used_kib=$(du -sk "$npm_cache" | cut -f1)
        if [ "$npm_used_kib" -gt ${toString (cfg.npmCacheMaxMiB * 1024)} ]; then
          echo "awfixeros-gc: clearing npm cache ($npm_used_kib KiB > ${toString cfg.npmCacheMaxMiB} MiB)"
          npm cache clean --force >/dev/null || \
            echo "awfixeros-gc: npm cache clean failed" >&2
        fi
      fi
      npx_cache="$HOME/.npm/_npx"
      if [ -d "$npx_cache" ]; then
        find "$npx_cache" -mindepth 1 -maxdepth 1 -type d \
          -mtime +${toString cfg.npmNpxMaxAgeDays} -exec rm -rf -- {} +
      fi
    ''}
  '';
in
{
  # Nix store pressure + deduplication.
  nix.settings = {
    min-free = cfg.minFreeGiB * 1024 * 1024 * 1024;
    max-free = cfg.maxFreeGiB * 1024 * 1024 * 1024;
    auto-optimise-store = cfg.autoOptimiseStore;
  };

  nix.gc = {
    automatic = cfg.gcEnable;
    dates = cfg.gcSchedule;
    randomizedDelaySec = cfg.gcRandomDelay;
    persistent = true;
    options = "--delete-older-than ${cfg.keepGenerations}";
  };

  systemd.services.nix-gc = lib.mkIf cfg.gcEnable {
    preStart = "${pruneHomeManager}";
    serviceConfig = {
      ExecCondition = "${gcGate}";
      Nice = 19;
      CPUSchedulingPolicy = "idle";
      IOSchedulingClass = "idle";
    };
  };

  nix.optimise = {
    automatic = cfg.optimiseEnable;
    dates = cfg.optimiseSchedule;
    randomizedDelaySec = cfg.optimiseRandomDelay;
    persistent = true;
  };

  systemd.services.nix-optimise.serviceConfig = lib.mkIf cfg.optimiseEnable {
    ExecCondition = "${optimiseGuard}";
    ExecStartPost = "${pkgs.coreutils}/bin/touch ${lib.escapeShellArg optimiseStamp}";
    StateDirectory = "awfixeros-gc";
  };

  # Docker image/volume cleanup (moved from modules/services.nix).
  virtualisation.docker.autoPrune = lib.mkIf cfg.dockerPrune {
    enable = true;
    dates = cfg.dockerPruneSchedule;
    randomizedDelaySec = cfg.dockerPruneRandomDelay;
    flags = cfg.dockerPruneFlags;
    allVolumes.enable = cfg.dockerPruneVolumes;
  };

  # Cargo target sweep (moved from home-manager/rust.nix).
  systemd.user.services.cargo-sweep = lib.mkIf cfg.cargoSweep {
    description = "Delete Cargo build artifacts older than ${toString cfg.cargoSweepDays} days under ~/Projects";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${cargoSweep}";
    };
  };

  systemd.user.timers.cargo-sweep = lib.mkIf cfg.cargoSweep {
    description = "Sweep Cargo target artifacts";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = cfg.cargoSweepSchedule;
      Persistent = true;
    };
  };

  # Disposable user cache/snapshot sweep (runs as awfixer via user systemd).
  systemd.user.services.gc-caches = lib.mkIf cfg.cacheClean {
    description = "Prune old user caches, opencode snapshots, package caches, and trash";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${cacheClean}";
      Nice = 19;
      IOSchedulingClass = "idle";
    };
  };

  systemd.user.timers.gc-caches = lib.mkIf cfg.cacheClean {
    description = "Daily user cache cleanup";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = cfg.cacheSchedule;
      RandomizedDelaySec = cfg.cacheRandomDelay;
      Persistent = true;
    };
  };

  # Journal retention (moved from modules/systemd.nix).
  services.journald.settings.Journal = {
    SystemMaxUse = cfg.journalMaxUse;
    RuntimeMaxUse = cfg.journalRuntimeMaxUse;
    MaxRetentionSec = cfg.journalMaxRetention;
    MaxFileSec = cfg.journalMaxFileSec;
    Storage = "persistent";
    Compress = "yes";
    RateLimitBurst = 100;
    RateLimitIntervalSec = "30s";
  };
}
