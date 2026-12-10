{
  flake,
  inputs,
  ...
}:
{
  imports = [
    ./hardware.nix

    inputs.disko.nixosModules.disko
    flake.nixosModules.minimal
    flake.nixosModules.standard
    flake.nixosModules.gaming
    flake.nixosModules.nvidia
    flake.nixosModules.binary-cache
    # Easy Anti-Cheat Linux v2 boot on CachyOS's signed kernel. Needs one-time
    # Secure Boot setup first: see modules/nixos/eac/README.md.
    # flake.nixosModules.eac
  ];

  nixpkgs.hostPlatform = "x86_64-linux";
  networking.hostName = "desktop";
  disko.devices = import ./disk-config.nix { disks = [ "/dev/nvme1n1" ]; };

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };
  services.blueman.enable = true;

  services.hypridle.settings = {
    general = {
      before_sleep_cmd = "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'";
      after_sleep_cmd = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'";
    };
    listener = [
      {
        timeout = 600;
        on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'";
        on-resume = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'";
      }
    ];
  };

  # Keep the RTC in UTC. Dual-booted Windows must match with
  # HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation\RealTimeIsUniversal=1,
  # otherwise every boot starts an hour off until NTP syncs.
  time.hardwareClockInLocalTime = false;

  # Infinite timeout for bootloader
  boot.loader.timeout = null;

  programs.noisetorch.enable = true;
  powerManagement.cpuFreqGovernor = "performance";
  system.stateVersion = "25.11";
}
