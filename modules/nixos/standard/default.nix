{
  inputs,
  config,
  pkgs,
  ...
}:
{
  imports = [
    inputs.nix-index-database.nixosModules.default
    ./sops
    ./apps
    ./hyprland
    ./cachix.nix
    ./noctalia.nix
    ./docker.nix
    ./fonts.nix
    ./packages.nix
    ./pipewire.nix
    ./polkit.nix
    ./shells.nix
    ./tailscale.nix
    ./eduvpn.nix
    ./rustdesk.nix
    ./agent-skills.nix
    ./dotfiles.nix
  ];

  agentSkills = {
    user = "teevik";
    inherit (config.users.users.teevik) home;
  };

  nix = {
    extraOptions = ''
      !include ${config.sops.secrets.nix-access-tokens-github.path}
    '';
    settings.extra-sandbox-paths = [ config.programs.ccache.cacheDir ];
  };

  programs = {
    # Persistent cache for project derivations that opt into ccache.
    ccache.enable = true;

    # GTK/dconf dark mode - run once or use dconf to set:
    # gsettings set org.gnome.desktop.interface color-scheme prefer-dark
    # gsettings set org.gnome.desktop.interface cursor-theme catppuccin-mocha-dark-cursors
    dconf.enable = true;

    # Sets AT-SPI's IsEnabled, without which Firefox and Qt apps don't expose
    # accessibility trees (T3 Code SnapShots and Codex Computer Use read them).
    # Chromium/Electron apps also need --force-renderer-accessibility, left off.
    # The bus itself is services.gnome.at-spi2-core, enabled below.
    dconf.profiles.user.databases = [
      { settings."org/gnome/desktop/interface".toolkit-accessibility = true; }
    ];
  };

  # Temporary: nixpkgs' wrapper integrity check rejects this setgid Perl script,
  # failing the system build. Inspect the cache with `sudo ccache -d /var/cache/ccache -s`.
  security.wrappers.nix-ccache.enable = false;

  # Boot
  boot = {
    tmp.useTmpfs = true;
    tmp.tmpfsSize = "150%";

    # Silent boot
    consoleLogLevel = 3;
    kernelParams = [
      "quiet"
      "splash"
      "boot.shell_on_fail"
      "udev.log_priority=3"
      "rd.systemd.show_status=auto"
    ];

    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 50;
      };

      efi = {
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot";
      };
    };
  };

  services = {
    # TimeZone
    automatic-timezoned.enable = true;

    gnome = {
      evolution-data-server.enable = true;
      glib-networking.enable = true;
      gnome-keyring.enable = true;
      gcr-ssh-agent.enable = false;
      gnome-online-accounts.enable = true;
      localsearch.enable = true;
      tinysparql.enable = true;
    };

    geoclue2 = {
      enable = true;
      geoProviderUrl = "https://api.beacondb.net/v1/geolocate";
      submissionUrl = "https://api.beacondb.net/v2/geosubmit";

      enableNmea = false;
    };
  };

  # AT-SPI bus for the toolkit-accessibility setting in programs.dconf above.
  services.gnome.at-spi2-core.enable = true;

  environment.localBinInPath = true;

  services.usbmuxd.enable = true;
  environment.systemPackages = with pkgs; [
    libimobiledevice
    ifuse
  ];
}
