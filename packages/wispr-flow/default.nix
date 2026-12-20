{
  lib,
  stdenv,
  fetchurl,
  appimageTools,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gsettings-desktop-schemas,
  gtk3,
  harfbuzz,
  libdrm,
  libgbm,
  libglvnd,
  libnotify,
  libpulseaudio,
  libsecret,
  libice,
  libsm,
  libx11,
  libxcb,
  libxcomposite,
  libxcursor,
  libxdamage,
  libxext,
  libxfixes,
  libxi,
  libxinerama,
  libxkbcommon,
  libxkbfile,
  libxrandr,
  libxrender,
  libxscrnsaver,
  libxshmfence,
  libxtst,
  nspr,
  nss,
  pango,
  pciutils,
  pipewire,
  speechd-minimal,
  systemd,
  vulkan-loader,
  wayland,
  bash,
  coreutils,
  gnugrep,
  gnused,
  procps,
  wl-clipboard,
  wtype,
}:

let
  pname = "wispr-flow";
  version = "1.6.1898";

  # update: json https://dl.wisprflow.com/wispr-flow/linux/x64/latest.json
  # The AppImage name carries the version, so refresh version and hash together
  # when latest.json moves.
  src = fetchurl {
    url = "https://dl.wisprflow.com/wispr-flow/linux/x64/WisprFlow-${version}-x64.AppImage";
    hash = "sha256-tZkpVOUVl4rjUHX4TUII6SQ3cUlEG+kXfnep/Yd8IXg=";
  };

  appDir = appimageTools.extract {
    inherit pname version src;
  };

  # AppRun is a shell script that finds the app next to itself and forces the
  # X11 ozone backend (the helper drives XTEST/AT-SPI; Wayland has no equivalent
  # global shortcut path here). Keep its helpers reachable from the desktop
  # launcher, where PATH is often just the system profile.
  runtimePath = lib.makeBinPath [
    bash
    coreutils
    dbus
    gnugrep
    glib
    gnused
    libpulseaudio
    pipewire
    procps
    wl-clipboard
    wtype
  ];
in
stdenv.mkDerivation {
  inherit pname version;

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  # Electron and the vendored helper are prebuilt; stripping has broken
  # similar Electron/AppImage bundles.
  dontStrip = true;

  # The bundled Fcitx5 addon is loaded by the user's Fcitx5 process, which
  # already has these libraries. Patching in another Fcitx5 would only bloat
  # the closure; the addon is inert when Fcitx5 is not installed.
  autoPatchelfIgnoreMissingDeps = [
    "libFcitx5Core.so.7"
    "libFcitx5Utils.so.2"
  ];

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gsettings-desktop-schemas
    gtk3
    harfbuzz
    libdrm
    libgbm
    libglvnd
    libnotify
    libpulseaudio
    libsecret
    libsm
    libice
    libx11
    libxcb
    libxcomposite
    libxcursor
    libxdamage
    libxext
    libxfixes
    libxi
    libxinerama
    libxkbcommon
    libxkbfile
    libxrandr
    libxrender
    libxscrnsaver
    libxshmfence
    libxtst
    nspr
    nss
    pango
    pciutils
    pipewire
    speechd-minimal
    stdenv.cc.cc
    systemd
    vulkan-loader
    wayland
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/wispr-flow
    cp -a ${appDir}/. $out/share/wispr-flow/
    chmod -R u+w $out/share/wispr-flow

    # The AppImage's desktop file points at AppRun, which only exists inside
    # the extracted tree. Point it at the wrapped launcher instead.
    install -Dm644 $out/share/wispr-flow/ai.wispr.Flow.desktop \
      $out/share/applications/ai.wispr.Flow.desktop
    substituteInPlace $out/share/applications/ai.wispr.Flow.desktop \
      --replace-fail 'Exec=AppRun' "Exec=$out/bin/wispr-flow"

    install -Dm644 $out/share/wispr-flow/wispr-flow.png \
      $out/share/icons/hicolor/512x512/apps/wispr-flow.png

    # The opt-in browser accessibility helper is a bash script with a /usr/bin/env
    # shebang, which does not exist on NixOS.
    substituteInPlace \
      $out/share/wispr-flow/resources/rust-native-helper/enable-browser-accessibility \
      --replace-fail '#!/usr/bin/env bash' '#!${bash}/bin/bash'

    # AppRun uses $0 to locate "Wispr Flow", so it must stay the entry point;
    # wrapping it with makeWrapper keeps that path intact. Pretend to be an
    # installed AppImage so the app's autostart entry and GNOME shortcut point
    # at the stable $out/bin wrapper instead of the versioned store path of
    # the unpacked binary. isInstalledAppImage stays false, so the built-in
    # AppImage updater is disabled and updates come from Nix.
    makeWrapper $out/share/wispr-flow/AppRun $out/bin/wispr-flow \
      --prefix PATH : ${runtimePath} \
      --set APPIMAGE $out/bin/wispr-flow \
      --set APPDIR $out/share/wispr-flow

    runHook postInstall
  '';

  # Chromium/Electron dlopen these; they are not in DT_NEEDED.
  runtimeDependencies = [
    libglvnd
    systemd
    vulkan-loader
  ];

  meta = {
    description = "Wispr Flow voice dictation for Linux";
    homepage = "https://wisprflow.ai/";
    downloadPage = "https://dl.wisprflow.com/wispr-flow/linux/x64/latest.json";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "wispr-flow";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
