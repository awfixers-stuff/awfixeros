{
  lib,
  stdenv,
  fetchurl,
  appimageTools,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  bash,
  coreutils,
  dbus,
  fontconfig,
  freetype,
  glib,
  libGL,
  libpulseaudio,
  libsecret,
  libx11,
  libxcb,
  libxcursor,
  libxext,
  libxfixes,
  libxi,
  libxinerama,
  libxkbcommon,
  libxrandr,
  libxrender,
  libxshmfence,
  libxxf86vm,
  vulkan-loader,
  wayland,
  xdg-utils,
}:

let
  pname = "opencode-desktop";
  # Maintained by ./update.py from opencode.ai's desktop update API.
  source = lib.importJSON ./sources.json;

  appDir = appimageTools.extract {
    inherit pname;
    inherit (source) version;
    src = fetchurl {
      inherit (source) url hash;
    };
  };

  # Everything except the glibc/libstdc++ libs is loaded with dlopen at runtime.
  runtimeDeps = [
    alsa-lib
    dbus
    fontconfig
    freetype
    glib
    libGL
    libpulseaudio
    libsecret
    libx11
    libxcb
    libxcursor
    libxext
    libxfixes
    libxi
    libxinerama
    libxkbcommon
    libxrandr
    libxrender
    libxshmfence
    libxxf86vm
    stdenv.cc.cc
    vulkan-loader
    wayland
  ];

  runtimeLibs = lib.makeLibraryPath runtimeDeps;
  runtimeBin = lib.makeBinPath [
    bash
    coreutils
    xdg-utils
  ];

  # Keep the extracted AppImage layout intact: the desktop binary finds the
  # bundled CLI at ../share/opencode/opencode-cli relative to itself.
  appRoot = "$out/lib/opencode-desktop";
in
stdenv.mkDerivation {
  inherit pname;
  inherit (source) version;

  src = fetchurl {
    inherit (source) url hash;
  };

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  # The desktop binary and bundled Bun CLI are prebuilt; stripping them has
  # been known to break similar self-contained binaries.
  dontStrip = true;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = runtimeDeps;

  installPhase = ''
    runHook preInstall

    mkdir -p ${appRoot} $out/share
    cp -a ${appDir}/. ${appRoot}/
    chmod -R u+w ${appRoot}

    install -Dm644 ${appRoot}/usr/share/applications/ai.opencode.desktop.desktop \
      $out/share/applications/ai.opencode.desktop.desktop
    substituteInPlace $out/share/applications/ai.opencode.desktop.desktop \
      --replace-fail 'Exec=opencode' "Exec=$out/bin/opencode-desktop"

    install -d $out/share/icons
    cp -a ${appRoot}/usr/share/icons/hicolor $out/share/icons/

    install -Dm644 ${appRoot}/usr/share/doc/opencode/LICENSE \
      $out/share/licenses/opencode-desktop/LICENSE
    install -Dm644 ${appRoot}/usr/share/doc/opencode/THIRD_PARTY_NOTICES.md \
      $out/share/licenses/opencode-desktop/THIRD_PARTY_NOTICES.md

    makeWrapper ${appRoot}/usr/bin/opencode $out/bin/opencode-desktop \
      --prefix LD_LIBRARY_PATH : "${runtimeLibs}" \
      --prefix PATH : "${runtimeBin}" \
      --set OPENCODE_DISABLE_AUTOUPDATE 1

    runHook postInstall
  '';

  meta = {
    description = "OpenCode desktop app";
    homepage = "https://opencode.ai/";
    changelog = "https://github.com/anomalyco/opencode/releases/tag/v${source.version}";
    downloadPage = "https://opencode.ai/update/api/latest/desktop/opencode";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "opencode-desktop";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
