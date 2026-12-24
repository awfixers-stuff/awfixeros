{ ... }:
{
  imports = [
    ./1password.nix
    ./auto-update.nix
    ./chromium.nix
    ./environment.nix
    ./hacking.nix
    ./programming.nix
    ./firewall.nix
    ./security.nix
    ./privacy.nix
    ./flatpak.nix
    ./gc.nix
    ./desktop.nix
    ./acwm.nix
    ./nixld.nix
    ./nixpkgs.nix
    ./playwright.nix
    ./programs.nix
    ./rust.nix
    ./services.nix
    ./sops.nix
    # memory / zram / swapfile live in hosts/laptop/memory.nix
    ./systemd.nix
    ./users.nix
  ];
}
