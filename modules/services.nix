{ config, lib, pkgs, ... }:

{
  # xkb layout only — full X server stack is not required for Wayland SDDM/acwm,
  # but NixOS still wires xkb via this option for greeter/XWayland.
  services.xserver = {
    enable = true;
    xkb = {
      layout = "us";
      variant = "";
    };
    # No X desktop extras.
    excludePackages = [ ];
  };

  # PipeWire is required for Bluetooth A2DP (speakers/headsets).
  # Without it BlueZ fails with "a2dp-sink profile connect failed: Protocol not available".
  services.pipewire = {
    enable = true;
    audio.enable = true;
    alsa.enable = true;
    pulse.enable = true;
    jack.enable = false;
    wireplumber.enable = true;
  };
  virtualisation.docker = {
    enable = true;
    enableOnBoot = true;
    extraPackages = with pkgs; [
      docker-color-output
      docker-language-server
    ];
    # Aggressive daily cleanup via NixOS' built-in docker-prune timer.
    # `--all` removes every image not used by a container (not just dangling
    # ones) plus all unused build cache. allVolumes also runs
    # `docker volume prune --all`, deleting every unused named and anonymous
    # volume.
    autoPrune = {
      enable = true;
      dates = "daily";
      randomizedDelaySec = "15min";
      flags = [ "--all" ];
      allVolumes.enable = true;
    };
  };
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;

  # Bluetooth: root daemon + blueman tray. A2DP media endpoints come from WirePlumber.
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings.General = {
      Enable = "Source,Sink,Media,Socket";
    };
  };
  services.blueman.enable = true;
  environment.systemPackages = [ pkgs.bluez ];
}
