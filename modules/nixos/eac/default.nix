# Easy Anti-Cheat Linux v2 compatible boot, used for every boot: CachyOS's
# signed kernel and NVIDIA modules, started by CachyOS's signed systemd-boot.
# NixOS has no key on Epic's list, so this borrows CachyOS's. Secure Boot only
# needs the CachyOS EAC CA added to db; nothing is signed locally.
# One-time setup is in README.md.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cachyos = pkgs.callPackage ./cachyos.nix { };
  esp = config.boot.loader.efi.efiSysMountPoint;

  eac-check = pkgs.writeShellApplication {
    name = "eac-check";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      gnugrep
    ];
    runtimeEnv.MOD_DIR_VERSION = cachyos.kernel.modDirVersion;
    text = builtins.readFile ./eac-check.sh;
  };
in
{
  assertions = [
    {
      assertion = config.boot.loader.systemd-boot.enable;
      message = "eac: the CachyOS-signed boot loader replaces NixOS's systemd-boot binary, so systemd-boot must be enabled";
    }
  ];

  boot = {
    kernelPackages = lib.mkForce cachyos.linuxPackages;
    kernelPatches = lib.mkForce [ ];
    # module.sig_enforce means only CachyOS-signed modules load, so anything
    # else here would be dead weight.
    extraModulePackages = lib.mkForce [ cachyos.nvidiaModules ];

    # What EAC measures on the command line, as CachyOS's own EAC entry sets it.
    kernelParams = [
      "lockdown=integrity"
      "iommu.passthrough=0"
      "amd_iommu=on"
      "intel_iommu=on"
      "module.sig_enforce=1"
      "sysctl.kernel.kexec_load_disabled=1"
    ];
    kernel.sysctl."kernel.kexec_load_disabled" = 1;

    # NixOS's systemd-boot module keeps managing entries and copies kernels
    # verbatim, so CachyOS's signature survives. Only the loader binary is
    # swapped for CachyOS's signed build of the same systemd-boot. `bootctl
    # update` puts nixpkgs' unsigned one back when nixpkgs ships a newer
    # systemd, so this runs after every install. BOOTX64.EFI is only replaced
    # when it is systemd-boot, the same rule bootctl follows.
    loader.systemd-boot.extraInstallCommands = ''
      set -euo pipefail
      for f in "${esp}/EFI/systemd/systemd-bootx64.efi" "${esp}/EFI/BOOT/BOOTX64.EFI"; do
        [ -f "$f" ] && ${lib.getExe pkgs.gnugrep} -aq 'LoaderInfo: systemd-boot' "$f" || continue
        ${pkgs.diffutils}/bin/cmp -s "$f" ${cachyos.systemdBoot}/systemd-bootx64.efi ||
          ${pkgs.coreutils}/bin/install -m644 ${cachyos.systemdBoot}/systemd-bootx64.efi "$f"
      done
      ${pkgs.sbsigntool}/bin/sbverify --cert ${cachyos.caCert} "${esp}/EFI/systemd/systemd-bootx64.efi" >/dev/null
    '';
  };

  hardware.nvidia.package = lib.mkForce cachyos.nvidia;
  security.lsm = lib.mkForce [
    "landlock"
    "lockdown"
    "yama"
    "integrity"
    "bpf"
  ];

  # The game's EAC bootstrapper installs its easyanticheat_eos service on
  # first launch: the FHS binary into /usr/local/bin (run through nix-ld) and
  # its units into /usr/lib/systemd/system, which NixOS's systemd also reads.
  programs.nix-ld.enable = true;
  systemd.tmpfiles.rules = [
    "d /usr/local/bin 0755 root root -"
    "d /usr/lib/systemd/system/sockets.target.d 0755 root root -"
    # For `sbctl enroll-keys --custom`, which reads this directory and skips symlinks.
    "C+ /var/lib/sbctl/keys/custom/db/cachyos-eac-ca.der - - - - ${cachyos.signingKey}/cachyos-eac-ca.der"
  ];

  environment.systemPackages = [
    eac-check
    pkgs.sbctl
  ];
}
