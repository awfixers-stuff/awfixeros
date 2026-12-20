{ config, pkgs, ... }:

{
  # libsecret/Seahorse use the oo7 Secret Service (programs.acwm.oo7 in NixOS).
  # SSH agent stays with 1Password (see ssh.nix / git.nix), not gnome-keyring.ssh.
  services.gnome-keyring.enable = false;

  # sops CLI looks here for age keys when editing secrets/
  home.sessionVariables = {
    SOPS_AGE_KEY_FILE = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
  };

  home.packages = with pkgs; [
    libsecret
    seahorse
    sops
    age
  ];
}