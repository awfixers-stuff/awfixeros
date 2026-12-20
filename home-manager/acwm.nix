# acwm Wayland compositor — user session config.
{
  config,
  lib,
  pkgs,
  acwm,
  ...
}:

{
  imports = [ acwm.hmModules.acwm ];

  wayland.windowManager.acwm = {
    enable = true;

    autostart_sh = ''
      1password --silent &
    '';

    settings = {
      # Laptop panel (MacBook9,1) — same 1.5 scale the Hyprland config used.
      monitor_rule = [ "name:eDP-1,scale:1.5" ];

      # Built-in floating bar (tag buttons + battery + clock + SNI tray).
      bar_enable = 1;

      # Animations/blur off on 8 GiB / m3-6Y30 — less compositor CPU/RAM churn.
      animations = 0;
      blur = 0;

      # Gaps + borders mirroring the old Hyprland look.
      gap_inner_horizontal = 4;
      gap_inner_vertical = 4;
      gap_outer_horizontal = 8;
      gap_outer_vertical = 8;
      border_px = 2;
      focus_color = "0x00ffccaa";
      border_color = "0x272727aa";

      # Input (matches the Hyprland input block).
      xkb_rules_layout = "us";
      sloppy_focus = 1;
      trackpad_natural_scrolling = 1;

      # Layouts: master-stack ("tile") on all tags, like upstream defaults.
      tag_rule = map (i: "id:${toString i},layout_name:tile") (lib.range 1 9);

      bind = [
        # Config / session
        "SUPER,R,reload_config"
        "SUPER,M,quit"

        # Launcher + apps.
        "SUPER,D,spawn,acwm-launch"
        "ALT,space,spawn,acwm-launch"
        "SUPER,Return,spawn,foot"
        "SUPER,B,spawn,helium"
        "SUPER,E,spawn,nautilus"
        "SUPER,K,spawn,kraken"

        # Window management
        "SUPER,Q,killclient,"
        "SUPER,F,togglefullscreen,"
        "SUPER+ALT,space,togglefloating,"
        "SUPER,N,switch_layout"

        # Focus (arrows + the same H/L/J chords Hyprland had)
        "SUPER,Tab,focusstack,next"
        "SUPER,Left,focusdir,left"
        "SUPER,Right,focusdir,right"
        "SUPER,Up,focusdir,up"
        "SUPER,Down,focusdir,down"
        "SUPER,H,focusdir,left"
        "SUPER,L,focusdir,right"
        "SUPER,J,focusdir,down"

        # Move windows
        "SUPER+SHIFT,Left,move_client,left"
        "SUPER+SHIFT,Right,move_client,right"
        "SUPER+SHIFT,Up,move_client,up"
        "SUPER+SHIFT,Down,move_client,down"

        # Tags 1-9: view / move-and-follow
        "SUPER,1,view,1,0"
        "SUPER,2,view,2,0"
        "SUPER,3,view,3,0"
        "SUPER,4,view,4,0"
        "SUPER,5,view,5,0"
        "SUPER,6,view,6,0"
        "SUPER,7,view,7,0"
        "SUPER,8,view,8,0"
        "SUPER,9,view,9,0"
        "SUPER+SHIFT,1,tag,1,0"
        "SUPER+SHIFT,2,tag,2,0"
        "SUPER+SHIFT,3,tag,3,0"
        "SUPER+SHIFT,4,tag,4,0"
        "SUPER+SHIFT,5,tag,5,0"
        "SUPER+SHIFT,6,tag,6,0"
        "SUPER+SHIFT,7,tag,7,0"
        "SUPER+SHIFT,8,tag,8,0"
        "SUPER+SHIFT,9,tag,9,0"

        # Screenshots — grim/slurp/satty scripts work on any wlroots
        # compositor (screenshot-window stays Hyprland-only: hyprctl).
        "SUPER+SHIFT,S,spawn,screenshot-region"
        "SUPER+SHIFT,F,spawn,screenshot-full"

        # Media keys — audio stack is disabled; these drive Spotify via MPRIS.
        "NONE,XF86AudioPlay,spawn,playerctl play-pause"
        "NONE,XF86AudioNext,spawn,playerctl next"
        "NONE,XF86AudioPrev,spawn,playerctl previous"

        # Brightness hardware keys (direct brightnessctl fallback).
        "NONE,XF86MonBrightnessUp,spawn,brightnessctl s 5%+"
        "NONE,XF86MonBrightnessDown,spawn,brightnessctl s 5%-"
      ];

      # Solo Super tap → launcher on release.
      bindr = [
        "Super,Super_L,spawn,acwm-launch"
        "Super,Super_R,spawn,acwm-launch"
      ];

      # Mouse-held window management.
      mousebind = [
        "SUPER,btn_left,moveresize,curmove"
        "SUPER,btn_right,moveresize,curresize"
      ];

      # SUPER + scroll → switch tags.
      axisbind = [
        "SUPER,UP,viewtoleft_have_client"
        "SUPER,DOWN,viewtoright_have_client"
      ];

      # 3-finger horizontal swipe → switch tags.
      gesturebind = [
        "none,left,3,viewtoleft,0"
        "none,right,3,viewtoright,0"
      ];
    };
  };

  # Only set browser Wayland hint here. Do not set XDG_SESSION_* —
  # SDDM/acwm own those; forcing them can break session registration.
  home.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    # Electron / Chromium WebRTC capture via XDG ScreenCast → PipeWire
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    # Qt apps follow the KDE color scheme (darkly) that ii manages
    QT_QPA_PLATFORMTHEME = "kde";
  };

  # Hyprland is gone — on every rebuild, clear the files its home-manager
  # setup dropped into ~/.config/hypr (hyprland.lua, bindings.lua,
  # .luarc.json, hypridle.conf and the stray .conf/.backup files).
  # Everything was backed up to ~/backups/hyprland-* first.
  home.activation.clearHyprlandHomeFiles = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    if [ -e "$HOME/.config/hypr" ]; then
      run rm -rf "$HOME/.config/hypr"
    fi
  '';
}
