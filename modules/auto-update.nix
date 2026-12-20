{ config, pkgs, ... }:

let
  repo = "/home/awfixer/awfixeros";
  nixosRebuild = "${config.system.build.nixos-rebuild}/bin/nixos-rebuild";

  tools = [
    pkgs.coreutils
    pkgs.util-linux
    pkgs.python3
    pkgs.gh
    pkgs.curl
    pkgs.gitMinimal
    pkgs.gnugrep
    pkgs.systemd
    config.nix.package.out
  ];

  # Both timers can fire together at midnight, and each one may edit the repo
  # and run nixos-rebuild switch. Serialize them with one lock.
  takeLock = ''
    exec 9>/run/awfixeros-auto-update.lock
    flock 9
  '';

  serviceEnvironment =
    config.nix.envVars
    // {
      inherit (config.environment.sessionVariables) NIX_PATH;
      HOME = "/root";
      # The repo is owned by awfixer; allow git invocations as root.
      GIT_CONFIG_COUNT = "1";
      GIT_CONFIG_KEY_0 = "safe.directory";
      GIT_CONFIG_VALUE_0 = repo;
    }
    // config.networking.proxy.envVars;

  autoUpdate = pkgs.writeShellApplication {
    name = "awfixeros-auto-update";
    runtimeInputs = tools;
    text = ''
      ${takeLock}
      # update-pins.py --check exits 0 whether or not updates exist (nonzero
      # only on errors). Updates are flagged by "bump ...", "repair ...",
      # "lock ...", or an updater's "<name>: <old> -> <new>" line.
      check_status=0
      check_output=$(python3 scripts/update-pins.py --check 2>&1) || check_status=$?
      printf '%s\n' "$check_output"
      if [ "$check_status" -ne 0 ]; then
        printf 'awfixeros-auto-update: check failed (exit %s); skipping\n' "$check_status" >&2
        exit "$check_status"
      fi
      if ! grep -Eq '^(bump |repair |lock )| -> ' <<<"$check_output"; then
        printf 'awfixeros-auto-update: no updates flagged\n'
        exit 0
      fi
      printf 'awfixeros-auto-update: updates flagged; applying\n'
      python3 scripts/update-pins.py
      printf 'awfixeros-auto-update: pins applied; rebuilding and switching\n'
      ${nixosRebuild} switch --flake "${repo}#laptop"
      printf 'awfixeros-auto-update: switch complete\n'
    '';
  };

  flakeUpdate = pkgs.writeShellApplication {
    name = "awfixeros-flake-update";
    runtimeInputs = tools;
    text = ''
      ${takeLock}
      before=$(sha256sum flake.lock)
      printf 'awfixeros-flake-update: running nix flake update\n'
      nix flake update
      after=$(sha256sum flake.lock)
      if [ "$before" = "$after" ]; then
        printf 'awfixeros-flake-update: flake.lock unchanged\n'
        exit 0
      fi
      printf 'awfixeros-flake-update: flake.lock updated; rebuilding and switching\n'
      ${nixosRebuild} switch --flake "${repo}#laptop"
      printf 'awfixeros-flake-update: switch complete\n'
    '';
  };
in
{
  systemd.services.awfixeros-auto-update = {
    description = "Check pinned packages and flake inputs; update, rebuild and switch when updates are flagged";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    path = tools;
    environment = serviceEnvironment;
    serviceConfig = {
      Type = "oneshot";
      WorkingDirectory = repo;
      ExecStart = "${autoUpdate}/bin/awfixeros-auto-update";
      TimeoutStartSec = "infinity";
    };
    # The service triggers the switch that may rewrite unit files; never let
    # switch-to-configuration restart it while it is running.
    restartIfChanged = false;
    unitConfig.X-StopOnRemoval = false;
  };

  systemd.timers.awfixeros-auto-update = {
    description = "Hourly awfixeros pin update check";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* *:00:00";
      AccuracySec = "1s";
      Persistent = true;
    };
  };

  systemd.services.awfixeros-flake-update = {
    description = "Run nix flake update; rebuild and switch when flake.lock changes";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    path = tools;
    environment = serviceEnvironment;
    serviceConfig = {
      Type = "oneshot";
      WorkingDirectory = repo;
      ExecStart = "${flakeUpdate}/bin/awfixeros-flake-update";
      TimeoutStartSec = "infinity";
    };
    restartIfChanged = false;
    unitConfig.X-StopOnRemoval = false;
  };

  systemd.timers.awfixeros-flake-update = {
    description = "Daily awfixeros flake input update";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "daily";
      Persistent = true;
    };
  };
}
