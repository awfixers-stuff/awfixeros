{ lib, ... }:

{
  # ---------------------------------------------------------------------------
  # OOM killers — userspace off; kernel OOM de-fanged; no cascade unit kills.
  # Real headroom comes from modules/memory.nix (zram + disk swap).
  # ---------------------------------------------------------------------------

  systemd.oomd = {
    enable = false;
    enableRootSlice = false;
    enableSystemSlice = false;
    enableUserSlices = false;
  };

  services.earlyoom.enable = false;

  # System manager: do not stop units when a child is OOM-killed.
  systemd.settings.Manager = {
    DefaultOOMPolicy = "continue";
    DefaultOOMScoreAdjust = 0;
    DefaultIOAccounting = false;
    DefaultIPAccounting = false;
  };

  # User manager (ghostty scopes, qs, etc.): same policy — this is what
  # previously mass-SIGKILLed grok after rustc died in the ghostty surface scope.
  systemd.user.settings.Manager = {
    DefaultOOMPolicy = "continue";
    DefaultIOAccounting = false;
    DefaultIPAccounting = false;
  };

  boot.kernel.sysctl = {
    "vm.panic_on_oom" = 0;
    "vm.oom_kill_allocating_task" = 0;
    "vm.overcommit_memory" = 1;
    "vm.oom_dump_tasks" = 0;
  };

  # Prefer not to OOM-pick the login session / secrets path first.
  systemd.services."user@" = {
    serviceConfig = {
      OOMPolicy = "continue";
      OOMScoreAdjust = -200;
    };
  };

  # ---------------------------------------------------------------------------
  # Slim background surface (keep display, net, keyring; audio/BT disabled)
  # Optional daemons: enable = false only — leave config for easy re-enable.
  # ---------------------------------------------------------------------------

  networking.modemmanager.enable = false;

  systemd.services.NetworkManager-wait-online.enable = false;
  systemd.network.wait-online.enable = false;

  services.packagekit.enable = false;
  services.speechd.enable = false;
  services.gnome.gnome-online-accounts.enable = false;
  services.gnome.gcr-ssh-agent.enable = false;
  services.gnome.evolution-data-server.enable = false;
  services.gnome.localsearch.enable = false;
  services.gnome.tinysparql.enable = false;

  # No printers on this laptop. mDNS/avahi is off.
  # Firmware updates are enabled in security.nix.
  services.printing.enable = false;
  services.colord.enable = false;
  services.sysprof.enable = false;
  services.tlp.enable = false;
  # Audio is PipeWire (modules/services.nix). Do not mask the user units.

  # Optional noise units.
  systemd.coredump.enable = false;
  systemd.services.systemd-pstore.enable = false;
  systemd.services.systemd-machined.enable = false;
  systemd.sockets.systemd-machined.enable = false;
  systemd.services.systemd-importd.enable = false;
  systemd.sockets.systemd-importd.enable = false;
  # Keep hostnamed available for socket/D-Bus activation. Masking the service
  # while systemd-hostnamed.socket is enabled makes boot fail to listen on the
  # socket and breaks org.freedesktop.hostname1 activation.

  # systemd 258-era units with zero users on this laptop:
  #  - pcrextend/pcrlock: measured-boot plumbing; there is no TPM composite
  #    attestation flow here
  #  - repart: this box has no repart-managed partitions to grow in
  #  - factory-reset-request: the factory data reset flow is not wired
  #  - prepare-kexec: kexec reboot is not used (and nixos keeps generations)
  systemd.sockets.systemd-pcrextend.enable = false;
  systemd.sockets.systemd-pcrlock.enable = false;
  systemd.sockets.systemd-repart.enable = false;
  systemd.services.systemd-factory-reset-request.enable = false;
  systemd.services.prepare-kexec.enable = false;

  services.journald = {
    settings.Journal = {
      SystemMaxUse = "200M";
      RuntimeMaxUse = "64M";
      MaxRetentionSec = "14day";
      MaxFileSec = "7day";
      Storage = "persistent";
      Compress = "yes";
      RateLimitBurst = 100;
      RateLimitIntervalSec = "30s";
    };
  };

  documentation = {
    enable = false;
    doc.enable = false;
    info.enable = false;
    man.enable = false;
    nixos.enable = false;
  };

  systemd.tmpfiles.rules = [
    "d /etc/atuin 0755 root root -"
  ];

  # ---------------------------------------------------------------------------
  # User session: kill leftover agents
  # ---------------------------------------------------------------------------
  systemd.user.services.gcr-ssh-agent.enable = false;
  systemd.user.sockets.gcr-ssh-agent.enable = false;
  systemd.user.services.speech-dispatcher.enable = false;
  systemd.user.sockets.speech-dispatcher.enable = lib.mkDefault false;
  # Bluetooth OBEX (file push) — off; obexd pulls in extra deps.
  systemd.user.services.obex.enable = false;


}

