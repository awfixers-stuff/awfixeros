{ pkgs, ... }:

let
  # nixpkgs sddm-astronaut: theme dir is share/sddm/themes/sddm-astronaut-theme
  # Optional: .override { embeddedTheme = "purple_leaves"; }  # see Themes/*.conf
  # Optional: .override { themeConfig = { FormPosition = "left"; /* … */ }; }
  sddmTheme = pkgs.sddm-astronaut;
in
{
  # OOM policy lives in modules/systemd.nix (oomd/earlyoom off + sysctl + DefaultOOMPolicy)
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
    theme = "sddm-astronaut-theme";
    # Theme + its Qt6 QML deps (qtmultimedia, qtsvg, qtvirtualkeyboard) for the greeter
    extraPackages = [ sddmTheme ];
  };

  # libinput 1.33.0 aborts on this laptop's Apple SPI touchpad when the
  # tap-to-click state machine is active
  # (evdev-mt-touchpad-tap.c: tp_tap_handle_state assertion). SDDM's Wayland
  # greeter runs nixpkgs Weston linked against libinput 1.33.0, so a tap at
  # the greeter kills Weston and drops tty1 back to the boot console. The
  # NixOS SDDM module derives Weston's enable-tap from
  # services.libinput.mouse.tapping. acwm uses its own locked nixpkgs
  # (libinput 1.31.3), so it is unaffected.
  services.libinput.mouse.tapping = false;
  services.libinput.touchpad.tapping = false;

  # GTK settings and Dolphin trash://
  programs.dconf.enable = true;
  services.gvfs.enable = true;

  # Theme must also be on the system path so SDDM finds it under share/sddm/themes
  environment.systemPackages = with pkgs; [
    sddmTheme
  ];

  # Secret Service is oo7: programs.acwm.oo7 wires oo7-daemon, the secret
  # portal, the login-keyring PAM module, and SDDM unlock.

  # Battery + power status widgets / power profile switching
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;


  # Intel iGPU (MacBook9,1) — explicit so Wayland sessions always get mesa
  hardware.graphics.enable = true;

  # Hint Electron / Chromium forks (Helium) to use Wayland
  environment.sessionVariables.NIXOS_OZONE_WL = "1";
}
