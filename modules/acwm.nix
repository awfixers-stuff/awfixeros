{ config, lib, pkgs, ... }:

# acwm session entry + module wiring.
{
  programs.acwm = {
    enable = true;
    # Uses the acwm flake's locked nixpkgs (libinput 1.31.3 / wlroots 0.20.2),
    # avoiding the libinput 1.33.0 touchpad tap-state abort.
    addLoginEntry = true;
    # oo7 Secret Service provider (daemon + secret portal + pam_oo7 unlock).
    oo7.enable = true;
    greeter.enable = false;
  };

  # acwm's build.zig writes ExecStart=acwm-portal (bare command), but systemd
  # does not search /run/current-system/sw/bin for ExecStart and fails with
  # 203/EXEC. Override the package's user units with an absolute store path.
  systemd.user.services =
    let
      portalUnit = {
        description = "acwm screenshot portal backend";
        unitConfig = {
          After = [ "graphical-session.target" ];
          Requisite = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        wants = [ "xdg-desktop-portal.service" ];
        serviceConfig = {
          Type = "dbus";
          BusName = "org.freedesktop.impl.portal.desktop.acwm";
          ExecStart = "${config.programs.acwm.package}/bin/acwm-portal";
          StandardError = "journal";
        };
      };
    in
    {
      "acwm-portal" = portalUnit;
      "dbus-org.freedesktop.impl.portal.desktop.acwm" = portalUnit;
    };

  # SDDM's greeter currently has no usable pointer and its session selector
  # keyboard navigation is broken on this laptop, so a login always picks the
  # default session. Make acwm the default; boot a previous generation to
  # return to an older session.
  # NixOS appends ".desktop" when generating DefaultSession, so use "acwm".
  services.displayManager.defaultSession = lib.mkForce "acwm";
}
