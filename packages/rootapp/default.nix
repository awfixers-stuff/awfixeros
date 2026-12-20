{
  lib,
  stdenv,
  fetchurl,
  appimageTools,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  alsa-lib,
  bash,
  coreutils,
  dbus,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gsettings-desktop-schemas,
  gtk3,
  libglvnd,
  libice,
  libinput,
  libpulseaudio,
  libsm,
  libsoup_3,
  libx11,
  libxcb,
  libxcomposite,
  libxcursor,
  libxext,
  libxfixes,
  libxi,
  libxinerama,
  libxkbcommon,
  libxrandr,
  libxscrnsaver,
  libxshmfence,
  libxt,
  libxtst,
  libxxf86vm,
  openssl,
  pipewire,
  systemd,
  vulkan-loader,
  wayland,
  webkitgtk_4_1,
  xdg-utils,
}:

let
  pname = "rootapp";
  # The AppImage is served from an unversioned URL. The version follows the
  # AppImage's own sq.version / desktop metadata; refresh the hash with
  # `nix store prefetch-file --json --hash-type sha256 <url>` when it changes.
  # update: skip
  version = "1.0.0";

  src = fetchurl {
    url = "https://installer.rootapp.com/installer/Linux/X64/Root.AppImage";
    hash = "sha256-gF9FcIWLZ2e3UHdAELOxroQzDBa8NCN/0gcSmBE5pvw=";
  };

  appDir = appimageTools.extract {
    inherit pname version src;
  };

  # Root is a self-contained .NET/Avalonia app that dlopens most of its
  # dependencies (GTK for native dialogs, Skia/EGL for rendering, WebKitGTK for
  # apps and embeds, PulseAudio/PipeWire for calls, X11/Wayland for input).
  # Keep them all reachable through the wrapper's LD_LIBRARY_PATH and RPATH.
  # Several dependencies put their libraries in `lib` outputs (fontconfig,
  # glib, dbus, openssl); lib.getLib keeps the wrapper and RPATH on those.
  runtimeDeps = map lib.getLib [
    alsa-lib
    dbus
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libglvnd
    libice
    libinput
    libpulseaudio
    libsm
    libsoup_3
    libx11
    libxcb
    libxcomposite
    libxcursor
    libxext
    libxfixes
    libxi
    libxinerama
    libxkbcommon
    libxrandr
    libxscrnsaver
    libxshmfence
    libxt
    libxtst
    libxxf86vm
    openssl
    pipewire
    stdenv.cc.cc
    systemd
    vulkan-loader
    wayland
    webkitgtk_4_1
  ];

  runtimeLibs = lib.makeLibraryPath runtimeDeps;
  runtimeBin = lib.makeBinPath [
    bash
    coreutils
    xdg-utils
  ];

  # Keep the extracted AppImage layout: the Root binary resolves Resources and
  # its bundled native libraries relative to usr/bin.
  appRoot = "$out/lib/rootapp";
in
stdenv.mkDerivation {
  inherit pname version src;

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  # .NET single-file bundle plus native libraries; stripping them breaks the
  # bundle.
  dontStrip = true;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    wrapGAppsHook3
  ];

  buildInputs = runtimeDeps ++ [
    # wrapGAppsHook3 reads the settings schemas from buildInputs.
    gsettings-desktop-schemas
  ];

  # DLOPEN'd libraries are not in DT_NEEDED; put their paths in RUNPATH.
  runtimeDependencies = runtimeDeps;

  installPhase = ''
    runHook preInstall

    mkdir -p ${appRoot} $out/share
    cp -a ${appDir}/. ${appRoot}/
    chmod -R u+w ${appRoot}

    # 374 MB of symbols that only exist for crash reports; not needed at
    # runtime and far larger than the app binary itself.
    rm -f ${appRoot}/usr/bin/Root.dbg

    install -Dm644 ${appRoot}/Root.desktop $out/share/applications/Root.desktop
    substituteInPlace $out/share/applications/Root.desktop \
      --replace-fail 'Exec=Root' "Exec=$out/bin/rootapp" \
      --replace-fail 'Icon=Root' 'Icon=rootapp' \
      --replace-fail 'Categories=Utility;' 'Categories=Network;InstantMessaging;Chat;'

    install -Dm644 ${appRoot}/Root.png \
      $out/share/icons/hicolor/512x512/apps/rootapp.png

    # Do not point APPIMAGE/APPDIR at the launcher: Velopack would treat the
    # store copy as an installed AppImage and try to self-update inside /nix.
    # Without those variables Root skips its updater and updates come from Nix.
    makeWrapper ${appRoot}/usr/bin/Root $out/bin/rootapp \
      --prefix LD_LIBRARY_PATH : "${runtimeLibs}" \
      --prefix PATH : "${runtimeBin}" \
      --unset APPIMAGE \
      --unset APPDIR

    runHook postInstall
  '';

  meta = {
    description = "Root community chat with voice, video and apps";
    homepage = "https://www.rootapp.com/";
    downloadPage = "https://www.rootapp.com/download";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "rootapp";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
