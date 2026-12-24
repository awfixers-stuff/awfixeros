{ config, pkgs, ... }:
{
  home.stateVersion = "25.11";

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = [ "chromium.desktop" ];
      "application/xhtml+xml" = [ "chromium.desktop" ];
      "x-scheme-handler/http" = [ "helium.desktop" ];
      "x-scheme-handler/https" = [ "helium.desktop" ];
      "x-scheme-handler/about" = [ "helium.desktop" ];
      "x-scheme-handler/unknown" = [ "helium.desktop" ];
      # OAuth / deep links for Kraken Desktop (see bundled README).
      "x-scheme-handler/kraken" = [ "kraken.desktop" ];
      "x-scheme-handler/cursor" = [ "cursor-url-handler.desktop" ];
      "x-scheme-handler/grokbot" = [ "grok-bot.desktop" ];
      "x-scheme-handler/sand" = [ "grok-bot.desktop" ];
      "x-scheme-handler/wispr-flow" = [ "ai.wispr.Flow.desktop" ];
      "x-scheme-handler/opencode" = [ "ai.opencode.desktop.desktop" ];
      # Readest OAuth callback (and other readest:// deep links).
      "x-scheme-handler/readest" = [ "readest.desktop" ];
      # Discord deep links.
      "x-scheme-handler/discord" = [ "discord-phoenix.desktop" ];

      # MS Office formats → OnlyOffice (better fidelity); LibreOffice remains installed
      "application/vnd.openxmlformats-officedocument.presentationml.presentation" = [
        "onlyoffice-desktopeditors.desktop"
      ];
      "application/vnd.openxmlformats-officedocument.wordprocessingml.document" = [
        "onlyoffice-desktopeditors.desktop"
      ];
      "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" = [
        "onlyoffice-desktopeditors.desktop"
      ];
      "application/vnd.ms-powerpoint" = [ "onlyoffice-desktopeditors.desktop" ];
      "application/msword" = [ "onlyoffice-desktopeditors.desktop" ];
      "application/vnd.ms-excel" = [ "onlyoffice-desktopeditors.desktop" ];
      "application/vnd.oasis.opendocument.presentation" = [ "libreoffice-impress.desktop" ];
      "application/vnd.oasis.opendocument.text" = [ "libreoffice-writer.desktop" ];
      "application/vnd.oasis.opendocument.spreadsheet" = [ "libreoffice-calc.desktop" ];
    };
  };

  imports = [
    ./keyring.nix
    ./appearance.nix
    ./acwm.nix
    ./readest.nix
    ./screenshots.nix
    ./direnv.nix
    ./zsh.nix
    ./packages.nix
    ./git.nix
    ./ssh.nix
    ./helium.nix
    ./helium-devtools.nix
    ./bun.nix
    ./bun-only.nix
    ./grok-shebangs.nix
    ./gloomberb.nix
    ./hermes-agent.nix
    ./grok-build-desktop.nix
    ./grok-bot.nix
    ./opencode-desktop.nix
    ./kraken.nix
    ./spotifast.nix
    ./penguin-mail.nix
    ./wispr-flow.nix
    ./ghostty.nix
    ./user-dirs.nix
    ./rust.nix
  ];
}
