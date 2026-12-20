{
  lib,
  stdenv,
  fetchurl,
  brotli,
  buildFHSEnv,
  makeDesktopItem,
  writeShellScript,
  discord,
  gst_all_1,
  ...
}:

# Discord Phoenix (the Rust desktop client) for Linux x64. The official
# package is a brotli-compressed tar with a self-contained CEF runtime; the
# FHS wrapper provides the system libraries CEF and the media helper expect.
let
  source = lib.importJSON ./sources.json;

  app = stdenv.mkDerivation {
    pname = "discord-phoenix-unwrapped";
    inherit (source) version;
    src = fetchurl { inherit (source.distro) url hash; };

    nativeBuildInputs = [ brotli ];

    dontUnpack = true;
    # Keep Discord's $ORIGIN runpaths and the prebuilt CEF binaries untouched.
    dontPatchELF = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall

      mkdir -p $out/opt/discord-phoenix
      brotli -d < $src | tar x -C $out/opt/discord-phoenix --strip-components=1 files
      chmod +x $out/opt/discord-phoenix/Discord \
        $out/opt/discord-phoenix/bin/discord-phoenix

      runHook postInstall
    '';

    meta = {
      description = "Discord Phoenix desktop client";
      homepage = "https://discord.com/";
      license = lib.licenses.unfree;
      sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
    };
  };

  desktopItem = makeDesktopItem {
    name = "discord-phoenix";
    exec = "discord-phoenix %U";
    icon = "discord-phoenix";
    desktopName = "Discord Phoenix";
    comment = "Discord rebuilt in Rust";
    genericName = "Instant Messenger";
    categories = [
      "Network"
      "InstantMessaging"
    ];
    mimeTypes = [ "x-scheme-handler/discord" ];
    startupWMClass = "discord-phoenix";
  };

  # Phoenix uses the system GStreamer for video playback. The wrapper below
  # also points GStreamer at these plugins so codecs are found at runtime.
  gstPlugins = with gst_all_1; [
    gstreamer
    gst-plugins-base
    gst-plugins-good
    gst-plugins-bad
    gst-plugins-ugly
    gst-libav
  ];

  runScript = writeShellScript "discord-phoenix-run" ''
    export GST_PLUGIN_SYSTEM_PATH_1_0="${lib.makeSearchPath "lib/gstreamer-1.0" gstPlugins}"
    export GST_PLUGIN_SCANNER="${gst_all_1.gstreamer}/libexec/gstreamer-1.0/gst-plugin-scanner"
    exec ${app}/opt/discord-phoenix/Discord "$@"
  '';
in
buildFHSEnv {
  name = "discord-phoenix";

  targetPkgs =
    pkgs:
    (with pkgs; [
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
      gtk3
      libappindicator
      libdbusmenu
      libdrm
      libgbm
      libglvnd
      libnotify
      libpulseaudio
      libuuid
      libva
      libx11
      libxcb
      libxcomposite
      libxcursor
      libxdamage
      libxext
      libxfixes
      libxi
      libxkbcommon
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
      systemdLibs
      vulkan-loader
      wayland
    ])
    ++ gstPlugins
    ++ [
      (lib.getLib stdenv.cc.cc)
    ];

  inherit runScript;

  extraInstallCommands = ''
    mkdir -p $out/share/applications $out/share/icons/hicolor/256x256/apps
    cp ${desktopItem}/share/applications/discord-phoenix.desktop $out/share/applications/
    cp ${discord}/share/icons/hicolor/256x256/apps/discord.png \
      $out/share/icons/hicolor/256x256/apps/discord-phoenix.png
  '';

  meta = {
    description = "Discord Phoenix desktop client";
    homepage = "https://discord.com/";
    license = lib.licenses.unfree;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };
}
