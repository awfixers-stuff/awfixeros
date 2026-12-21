{
  lib,
  pkgs,
  ...
}:

let
  # Stable cargo 1.99.1 reads the Home Manager config and rejects
  # profile.codegen-backend. This wrapper is the cargo on PATH. It is the
  # nightly cargo, and it is the only place those profile values are set.
  cargoNightly = pkgs.writeShellScriptBin "cargo" ''
    exec -a cargo ${pkgs.rust-nightly}/bin/cargo \
      --config 'profile.dev.codegen-backend="cranelift"' \
      --config 'profile.debugging.codegen-backend="llvm"' \
      --config 'profile.dev.package."*".hint-mostly-unused=true' \
      "$@"
  '';

  # cargo-sweep --time is whole days. On relatime, fingerprint atime stays
  # at creation until the file is rewritten, so a short window deletes
  # artifacts a build is still reading. Seven days keeps incremental state
  # across a work week. Kache holds the copy that survives a sweep.
  cargoSweep = pkgs.writeShellScript "cargo-sweep-projects" ''
    set -eu
    export PATH="${lib.makeBinPath [ pkgs.rust-nightly pkgs.procps pkgs.coreutils ]}:$PATH"
    if pgrep -x rustc >/dev/null 2>&1 || pgrep -x cargo >/dev/null 2>&1 || pgrep -x kache >/dev/null 2>&1; then
      echo "cargo, rustc, or kache is running; skipping sweep"
      exit 0
    fi
    root="$HOME/Projects"
    mkdir -p "$root"
    exec ${lib.getExe pkgs.cargo-sweep} sweep --recursive --time 7 "$root"
  '';
in
{
  # useUserPackages installs home.packages only on nixos-rebuild.
  # ~/.local/bin is already ahead of the system path, and this link is
  # written by the Home Manager activation.
  home.file.".local/bin/cargo".source = "${cargoNightly}/bin/cargo";

  # rustc and rust-analyzer come from the system rust-nightly package.
  # package = null so Home Manager does not also link nixpkgs stable cargo.
  programs.cargo = {
    enable = true;
    package = null;
    settings = {
      unstable = {
        codegen-backend = true;
        # Boolean. false keeps metadata in .rmeta instead of copying it into every rlib.
        embed-metadata = false;
        profile-hint-mostly-unused = true;
      };

      build = {
        # One rustc-wrapper slot. Kache still caches while dev incremental
        # is on. Its scheduler, including memory pressure, is on by default
        # and is what serializes this cargo against rust-analyzer.
        rustc-wrapper = lib.getExe pkgs.kache;
        jobs = 1;
      };

      # Unused registry and git checkouts. Does not touch target/.
      cache.auto-clean-frequency = "1 day";

      # Line tables for workspace crates, no debuginfo on dependencies.
      # Cranelift is not set here. Stable cargo 1.99.1 rejects
      # profile.codegen-backend in this shared file. The rust-nightly cargo
      # wrapper passes it on the command line, and cargo test inherits it.
      profile.dev = {
        debug = "line-tables-only";
        codegen-units = 16;
        incremental = true;
        # hint-mostly-unused is not set here. Cargo 1.99.1 reads this file,
        # ignores the nightly unstable switch, and warns once per crate.
        # The nightly cargo wrapper passes the option.
        package."*" = {
          debug = false;
        };
      };

      # Workspace crates get full debuginfo. The nightly wrapper selects LLVM
      # so this profile does not inherit Cranelift. package."*" does not apply
      # to workspace members, so dependencies stay at debug = false.
      profile.debugging = {
        inherits = "dev";
        debug = true;
      };

      profile.release = {
        strip = "symbols";
        incremental = false;
        # Cross-crate optimization without fat-LTO build cost on this
        # 2-core fanless laptop. codegen-units = 1 trades release build time
        # for better runtime codegen.
        lto = "thin";
        codegen-units = 1;
      };

      # GCC 16 accepts -fuse-ld=mold and finds ld.mold on PATH.
      # A store path is rejected.
      # target-cpu=native enables this Skylake's AVX2/FMA/BMI2 features;
      # binaries are local-only. Nightly's parallel frontend defaults to 2
      # threads; use all 4 hardware threads while Cargo stays at jobs = 1.
      target."cfg(target_os = \"linux\")" = {
        rustflags = [
          "-C"
          "link-arg=-fuse-ld=mold"
          "-C"
          "target-cpu=native"
          "-Zunstable-options"
          "--jobs-frontend=4"
        ];
      };
    };
  };

  # ext4 has no reflink, so restores copy bytes. The cap is the whole store.
  xdg.configFile."kache/config.toml".text = ''
    [cache]
    local_max_size = "5GiB"
    local_only = true
  '';

  systemd.user.services.cargo-sweep = {
    Unit.Description = "Delete Cargo build artifacts older than 7 days under ~/Projects";
    Service = {
      Type = "oneshot";
      ExecStart = cargoSweep;
    };
  };

  systemd.user.timers.cargo-sweep = {
    Unit.Description = "Sweep Cargo target artifacts daily";
    Timer = {
      OnCalendar = "daily";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
