{ pkgs, ... }:

{
  # Aggregate package exposes both `hermes` (CLI/TUI) and `hermes-desktop`
  # (Electron app with its XDG launcher entry).
  home.packages = [
    pkgs.hermes-agent
  ];
}
