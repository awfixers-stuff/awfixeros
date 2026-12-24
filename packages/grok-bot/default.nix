{
  lib,
  stdenv,
  fetchurl,
  dpkg,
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
  gtk3,
  libdrm,
  libgbm,
  libglvnd,
  libnotify,
  libsecret,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  libXScrnSaver,
  libXtst,
  nspr,
  nss,
  pango,
  pciutils,
  pipewire,
  libpulseaudio,
  systemd,
  util-linux,
  vulkan-loader,
  wayland,
  xdg-utils,
}:

let
  pname = "grok-bot";
  # Stable channel. scripts/update-pins.py follows the redirect.
  # The bare stable/linux-x64 URL 404s; the grok-bot build id is the download.
  # update: redirect https://api2.cursor.sh/updates/download/stable/linux-x64/grok-bot-fb0a830618be0c54
  version = "1.15.0";
  commit = "b05bb87942c0498c7e20d1a779a19aaae97b632f";

  rpath = lib.makeLibraryPath [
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
    libdrm
    libgbm
    libglvnd
    libnotify
    libsecret
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    libXScrnSaver
    libXtst
    nspr
    nss
    pango
    pipewire
    libpulseaudio
    systemd
    util-linux
    vulkan-loader
    wayland
  ];
in
stdenv.mkDerivation {
  inherit pname version;

  src = fetchurl {
    url = "https://downloads.cursor.com/grokbot/stable/${commit}/linux/x64/grok-bot_${version}_amd64.deb";
    hash = "sha256-wvVeI3BTIfLbAc/RmPign79FS++LlWr/knSz/WRogSo=";
  };

  nativeBuildInputs = [
    dpkg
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
    glib
    gtk3
    libdrm
    libgbm
    libnotify
    libsecret
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    libXScrnSaver
    libXtst
    nspr
    nss
    pango
    stdenv.cc.cc
    systemd
    util-linux
  ];

  # Wrap only the launcher. The Nix store cannot setuid chrome-sandbox.
  dontWrapGApps = true;
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/bin $out/share
    cp -a "opt/Grok Bot" $out/lib/grok-bot
    chmod -R u+w $out/lib/grok-bot
    rm -f $out/lib/grok-bot/chrome-sandbox

    if [ -e $out/lib/grok-bot/libvulkan.so.1 ]; then
      rm -f $out/lib/grok-bot/libvulkan.so.1
      ln -s ${lib.getLib vulkan-loader}/lib/libvulkan.so.1 $out/lib/grok-bot/libvulkan.so.1
    fi

    cp -a usr/share/. $out/share/
    substituteInPlace $out/share/applications/grok-bot.desktop \
      --replace-fail 'Exec=grok-bot' "Exec=$out/bin/grok-bot"

    runHook postInstall
  '';

  # gappsWrapperArgs is filled in preFixupPhases, before this hook.
  preFixup = ''
    makeWrapper $out/lib/grok-bot/grok-bot $out/bin/grok-bot \
      "''${gappsWrapperArgs[@]}" \
      --prefix LD_LIBRARY_PATH : "$out/lib/grok-bot:${rpath}" \
      --prefix PATH : ${
        lib.makeBinPath [
          pciutils
          xdg-utils
        ]
      } \
      --add-flags "--no-sandbox" \
      --add-flags "--ozone-platform-hint=auto" \
      --add-flags "--enable-features=WaylandWindowDecorations" \
      --add-flags "--enable-wayland-ime=true"
  '';

  meta = {
    description = "Grok Bot desktop agent";
    homepage = "https://grok.com/product/bot";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
