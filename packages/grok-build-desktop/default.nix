{
  lib,
  stdenv,
  buildVscode,
  fetchurl,
  appimageTools,
  commandLineArgs ? "",
  useVSCodeRipgrep ? stdenv.hostPlatform.isDarwin,
}:

let
  pname = "grok-build-desktop";
  # Golden channel. The AppImage is still published as Cursor; the product
  # name is Grok Build. scripts/update-pins.py follows the redirect.
  # update: redirect https://api2.cursor.sh/updates/download/golden/linux-x64/cursor/latest
  version = "3.35.11";
  commit = "5f33098fd15d430a926ed47b4670d4ee2d1ee805";

  source = fetchurl {
    url = "https://downloads.cursor.com/production/${commit}/linux/x64/Cursor-${version}-x86_64.AppImage";
    hash = "sha256-zKnn2BIQuyx3zu7au9t8DWJePcneM/tT6bqZhacgB+s=";
  };
in
(buildVscode rec {
  inherit
    pname
    version
    commandLineArgs
    useVSCodeRipgrep
    ;
  # product.json reports 1.147. The builder only uses this to pick a ripgrep
  # path, and this AppImage does not ship that path. The cap keeps the
  # string stable so the postPatch below can retarget it.
  vscodeVersion = "1.121.0";

  # The unpacked ELF and launcher script are still named cursor.
  # StartupWMClass in the upstream desktop entry is Cursor.
  executableName = "cursor";
  longName = "Grok Build";
  shortName = "Cursor";
  libraryName = "cursor";
  iconName = "cursor";

  src = appimageTools.extract {
    inherit pname version;
    src = source;
  };

  sourceRoot = "${pname}-${version}-extracted/usr/share/cursor";

  tests = { };
  updateScript = null;

  # The launcher resolves VSCODE_PATH from its own location.
  patchVSCodePath = false;

  meta = {
    description = "Grok Build desktop app";
    homepage = "https://grok.com/product/build";
    changelog = "https://grok.com/news/cursor-is-now-grok-build";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "grok-build-desktop";
  };
}).overrideAttrs
  (oldAttrs: {
    autoPatchelfIgnoreMissingDeps =
      (oldAttrs.autoPatchelfIgnoreMissingDeps or [ ])
      ++ lib.optionals (stdenv.hostPlatform.isLinux && !stdenv.hostPlatform.isMusl) [
        "libc.musl-*.so.*"
      ];

    # Search loads @cursor/ripgrep-linux-x64/bin/rg. The builder would
    # replace @vscode/ripgrep/bin/rg, which this AppImage does not have.
    postPatch = lib.replaceStrings [ "resources/app/node_modules/@vscode/ripgrep/bin/rg" ] [
      "resources/app/node_modules/@cursor/ripgrep-linux-x64/bin/rg"
    ] (oldAttrs.postPatch or "");

    postInstall =
      (oldAttrs.postInstall or "")
      + ''
        install -Dm644 ../mime/packages/cursor-workspace.xml -t $out/share/mime/packages
        if [ -d ../icons ]; then
          mkdir -p $out/share/icons
          cp -a ../icons/. $out/share/icons/
        fi
        if [ -f ../pixmaps/co.anysphere.cursor.png ]; then
          install -Dm644 ../pixmaps/co.anysphere.cursor.png \
            $out/share/pixmaps/co.anysphere.cursor.png
        fi
        rm -f $out/lib/cursor/resources/appimageupdatetool.AppImage
      '';

    # After the gapps wrapper exists. Symlinks made earlier get wrapped
    # again and pass the Wayland flags twice.
    postFixup =
      (oldAttrs.postFixup or "")
      + ''
        ln -sfn cursor $out/bin/grok-build
        ln -sfn cursor $out/bin/grok-build-desktop
      '';

    preFixup =
      (oldAttrs.preFixup or "")
      + ''
        sed -i \
          -e '/^Keywords=/a MimeType=application/x-cursor-workspace;' \
          -e 's/^Comment=.*/Comment=The AI Code Editor./' \
          $out/share/applications/cursor.desktop
      '';
  })
