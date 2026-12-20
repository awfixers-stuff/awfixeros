{
  stdenv,
  symlinkJoin,
  hermesFlake,
}:

let
  system = stdenv.hostPlatform.system;
  upstream = hermesFlake.packages.${system};

  cli = upstream.default;
  desktop = upstream.desktop;
in
# One installable that puts both `hermes` (CLI/TUI) and `hermes-desktop`
# (Electron app + XDG launcher entry) on PATH. Upstream's desktop wrapper
# already points HERMES_DESKTOP_HERMES at its Nix-built CLI runtime, so both
# interfaces share the same package build and state under ~/.hermes.
symlinkJoin {
  name = "hermes-agent-${cli.version}";
  inherit (cli) version;

  paths = [
    cli
    desktop
  ];

  passthru = {
    inherit cli desktop;
    hermesDesktop = desktop;
  };

  meta = cli.meta // {
    description = "Hermes Agent CLI and desktop app";
    mainProgram = "hermes";
  };
}
