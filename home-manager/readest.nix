{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Readest uses Tauri/CEF, which keeps its webview profile (including the
  # Supabase login token in localStorage and CEF cookies) under
  # $XDG_CACHE_HOME/com.bilingify.readest. The default ~/.cache location gets
  # wiped by cache cleanup, forcing a fresh login. Give Readest its own
  # persistent cache home under XDG_STATE_HOME instead.
  readestCacheHome = "${config.xdg.stateHome}/readest";

  readestWrapper = pkgs.writeShellScriptBin "readest" ''
    export XDG_CACHE_HOME=${lib.escapeShellArg readestCacheHome}
    ${lib.getExe' pkgs.coreutils "mkdir"} -p "$XDG_CACHE_HOME"
    exec ${lib.getExe pkgs.readest} "$@"
  '';
in
{
  # For terminal launches (~/.local/bin is ahead of the system path in zsh).
  home.file.".local/bin/readest".source = "${readestWrapper}/bin/readest";

  # The compositor's app launcher does not include ~/.local/bin in PATH, so
  # override the desktop entry with the absolute wrapper path. Keep the
  # original MIME types so document opens and readest:// auth callbacks still
  # reach the wrapper.
  xdg.desktopEntries.readest = {
    name = "Readest";
    comment = "Modern, feature-rich ebook reader";
    exec = "${readestWrapper}/bin/readest %U";
    icon = "readest";
    terminal = false;
    categories = [ "Office" ];
    mimeType = [
      "application/epub+zip"
      "application/x-mobipocket-ebook"
      "application/vnd.amazon.ebook"
      "application/vnd.amazon.mobi8-ebook"
      "application/x-fictionbook+xml"
      "application/comicbook+zip"
      "application/pdf"
      "text/plain"
      "text/markdown"
      "application/x-readest-books"
      "x-scheme-handler/readest"
      "x-scheme-handler/readest-onedrive"
      "x-scheme-handler/com.googleusercontent.apps.209390247301-ctpmep68ppfa56r1b8tr35e4qi4p60kq"
    ];
    settings.StartupWMClass = "readest";
  };
}
