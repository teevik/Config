# Easy Anti-Cheat Linux v2 on NixOS

EAC v2 only lets a protected game (Fortnite) run when the whole boot chain is
signed by a key on Epic's list. NixOS has no such key, so every boot uses
CachyOS's signed pieces, unchanged:

- the `linux-cachyos-eac` kernel and its `nvidia-open` modules;
- CachyOS's signed build of systemd-boot.

NixOS's systemd-boot module still writes the boot entries and copies the
kernels, byte for byte, so CachyOS's signature survives. An install hook swaps
the loader binary for CachyOS's and runs `sbverify` on it, so a rebuild fails
loudly instead of leaving an unsigned loader behind.

```
firmware ─→ EFI/systemd/systemd-bootx64.efi (CachyOS key)
              ├─ loader/entries/nixos-*.conf ─→ CachyOS kernel + NixOS initrd
              └─ Windows Boot Manager (Microsoft key)
```

Nothing is signed locally. Secure Boot only needs the CachyOS EAC CA added to
`db`, next to the Microsoft keys already there.

## One-time setup

Have these ready first:

- **BitLocker recovery key**, if Windows uses BitLocker. Changing `db`
  changes PCR 7, so Windows will ask for it once.
- **IOMMU** enabled in the firmware settings.

Then:

1. Rebuild with Secure Boot still off, and reboot.
   - `uname -r` should print `7.3.7-2-cachyos-eac`.
   - `eac-check` should fail only the Secure Boot line.
   - `sudo sbverify --list /boot/EFI/systemd/systemd-bootx64.efi` should name
     CachyOS.
2. Add the CachyOS EAC CA to `db`. There are two ways:
   - **Firmware menu (keeps the factory keys).** Copy the certificate to the
     ESP:
     `sudo cp /var/lib/sbctl/keys/custom/db/cachyos-eac-ca.der /boot/`
     Then run `systemctl reboot --firmware-setup`. In the Secure Boot key
     management menu, append it to "Authorized Signatures (db)". The exact
     wording depends on the firmware.
   - **sbctl (replaces the factory PK/KEK with your own).** Run
     `systemctl reboot --firmware-setup` and put Secure Boot into **Setup
     Mode**, then boot NixOS and run:
     `sudo sbctl create-keys && sudo sbctl enroll-keys --microsoft --custom`
     The keys only authorise this enrolment; nothing gets signed with them.
3. Enable Secure Boot in the firmware and boot. `bootctl status` should show
   Secure Boot as enabled, and `eac-check` should pass every check.

## Playing

- Run `eac-check` to see the requirements EAC checks.
- The Epic Games Launcher is a Linux AppImage beta. Others reported that it
  needed `steam-run` with the host `/tmp`, otherwise the EAC service install
  fails with `203`:
  `(steam.override { privateTmp = false; }).run`.
  The game installs its `easyanticheat_eos` service on first launch, through
  pkexec.

## What this costs day to day

- **Only CachyOS-signed modules load.** Anything from
  `boot.extraModulePackages` is dropped.
- **No hibernation** (lockdown blocks it) and **no kexec**.
- **Kernel and NVIDIA driver updates only arrive when `cachyos.nix` is
  bumped.**
- **Generations from before the switch use an unsigned kernel.** With Secure
  Boot on they won't boot. To roll back to one, turn Secure Boot off first.

## Bumping

`just update`, and the weekly CI update, bump the pins in `sources.json`
through `packages/update-cachyos-eac.nu`. `just update-apps` leaves them
alone, because a bump moves the kernel and needs a reboot.

The updater:

- reads the current release from the CachyOS mirror;
- prefetches the packages;
- takes the NVIDIA userspace version and the kernel config from the packages
  themselves, then prefetches that driver.

The validation build (the `cachyos-eac` update target) does three checks:

- every CachyOS signature;
- that the NVIDIA userspace builds;
- that the stored config still matches the signed image.

CachyOS moves superseded packages to `archive.cachyos.org`, so an old pin
keeps building.
