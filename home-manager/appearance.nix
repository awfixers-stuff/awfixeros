{ ... }:

{
  # Announce dark mode to the desktop. xdg-desktop-portal-gtk serves
  # org.freedesktop.portal.Settings from this GSettings schema, so GTK,
  # libadwaita, Chromium/Electron/CEF, and Flatpak apps all read
  # org.freedesktop.appearance color-scheme = prefer-dark (1).
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = "Adwaita-dark";
  };
}
