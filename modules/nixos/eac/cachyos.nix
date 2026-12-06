# CachyOS's prebuilt Easy Anti-Cheat Linux v2 boot chain, unpacked verbatim.
#
# Their value is CachyOS's Secure Boot signature, which Epic accepts and our own
# key never will, so nothing here is rebuilt or re-signed.
#
# sources.json holds every pin and is written by packages/update-cachyos-eac.nu
# (`just refresh`). The kernel and nvidia-open packages are one CachyOS split
# package and move together; the NVIDIA userspace must match the version the
# module was built for, and the kernel config is read from the signed image.
# `metadata` reads both from the packages, and `configCheck` fails when the
# stored config no longer matches. Superseded packages move to
# archive.cachyos.org, which is why every fetch lists both locations. The
# archive comes first: mirror nodes keep serving stale, differently built
# copies of a superseded release, and fetchurl does not fall back on a hash
# mismatch. Current packages 404 there and come from the mirror.
{
  lib,
  pkgs,
  stdenvNoCC,
  fetchurl,
  runCommand,
  writeText,
  zstd,
  kmod,
  sbsigntool,
  gzip,
  xz,
  bzip2,
  lzop,
  lz4,
}:
let
  sources = lib.importJSON ./sources.json;
  modDirVersion = "${sources.kernel.release}-cachyos-eac";

  fetchCachyos =
    file: hash:
    fetchurl {
      urls = [
        "https://archive.cachyos.org/archive/cachyos/${file}"
        "https://mirror.cachyos.org/repo/x86_64/cachyos/${file}"
      ];
      inherit hash;
    };

  kernelSrc = fetchCachyos "linux-cachyos-eac-${sources.kernel.release}-x86_64.pkg.tar.zst" sources.kernel.hash;
  nvidiaOpenSrc = fetchCachyos "linux-cachyos-eac-nvidia-open-${sources.kernel.release}-x86_64.pkg.tar.zst" sources.kernel.nvidiaOpenHash;

  unpack =
    name: src: installPhase:
    stdenvNoCC.mkDerivation {
      inherit name src installPhase;
      nativeBuildInputs = [
        zstd
        sbsigntool
      ];
      dontConfigure = true;
      dontBuild = true;
      dontFixup = true;
      unpackPhase = ''tar --zstd -xf "$src"'';
    };

  signingKey =
    unpack "cachyos-eac-signing-key-${sources.signingKey.version}"
      (fetchCachyos "cachyos-eac-signing-key-${sources.signingKey.version}-any.pkg.tar.zst" sources.signingKey.hash)
      ''
        install -Dm644 -t $out usr/share/cachyos-eac/cachyos-eac-ca.{crt,der}
      '';
  caCert = "${signingKey}/cachyos-eac-ca.crt";

  # Replaces NixOS's systemd-boot binary; it reads the same loader/entries.
  systemdBoot =
    unpack "systemd-boot-cachyos-signed-${sources.systemdBoot.version}"
      (fetchCachyos "systemd-boot-cachyos-signed-${sources.systemdBoot.version}-x86_64.pkg.tar.zst" sources.systemdBoot.hash)
      ''
        efi=usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed
        sbverify --cert ${caCert} "$efi"
        install -Dm644 "$efi" $out/systemd-bootx64.efi
      '';

  configfile = writeText "linux-cachyos-eac-${sources.kernel.release}-config" (
    lib.concatStrings (
      lib.mapAttrsToList (name: value: "CONFIG_${name}=${value}\n") sources.kernelConfig
    )
  );

  # Not callPackage: its .override would replace the kernel's own, which refuses rebuilds.
  kernel = import ./kernel.nix {
    inherit
      lib
      stdenvNoCC
      zstd
      kmod
      sbsigntool
      modDirVersion
      caCert
      configfile
      ;
    inherit (sources) kernelConfig;
    src = kernelSrc;
  };

  # lib/modules/<ver>/extramodules/nvidia*.ko.zst, signed when CachyOS built them.
  nvidiaModules = unpack "linux-cachyos-eac-nvidia-open-${sources.kernel.release}" nvidiaOpenSrc ''
    mkdir -p $out && cp -a usr/lib $out/
    # nixpkgs' module aggregator concatenates a .ko.cer per out-of-tree module
    for m in $out/lib/modules/*/extramodules/*.ko.zst; do touch "''${m%.zst}.cer"; done
  '';

  # Userspace at exactly the version the signed modules were built for. nixpkgs
  # builds the kernel modules only in passthru (.open), so swapping that out
  # leaves a kernel-independent userspace build.
  nvidia =
    (pkgs.linuxPackages.nvidiaPackages.mkDriver {
      inherit (sources.nvidia)
        version
        sha256_64bit
        openSha256
        settingsSha256
        persistencedSha256
        ;
    }).overrideAttrs
      (old: {
        passthru = old.passthru // {
          open = nvidiaModules;
        };
      });

  # What the updater reads from the packages: the NVIDIA userspace version the
  # module depends on, and the config embedded in the signed kernel image.
  metadata =
    runCommand "cachyos-eac-metadata-${sources.kernel.release}"
      {
        nativeBuildInputs = [
          zstd
          gzip
          xz
          bzip2
          lzop
          lz4
        ];
      }
      ''
        mkdir $out
        tar --zstd -xOf ${nvidiaOpenSrc} .PKGINFO | sed -n 's/^depend = nvidia-utils=//p' > $out/nvidia-version
        [ "$(wc -l < $out/nvidia-version)" = 1 ]
        tar --zstd -xf ${kernelSrc} usr/lib/modules/${modDirVersion}/vmlinuz
        sh ${pkgs.linux.dev}/lib/modules/${pkgs.linux.modDirVersion}/source/scripts/extract-ikconfig \
          usr/lib/modules/${modDirVersion}/vmlinuz | grep '^CONFIG_' > $out/config
      '';

  configCheck = runCommand "cachyos-eac-config-check-${sources.kernel.release}" { } ''
    diff <(sort ${metadata}/config) <(sort ${configfile})
    touch $out
  '';
in
{
  inherit
    caCert
    signingKey
    systemdBoot
    kernel
    nvidiaModules
    nvidia
    metadata
    configCheck
    ;

  linuxPackages = lib.makeExtensible (_: {
    inherit kernel;
    inherit (pkgs) stdenv;
    kernelAtLeast = lib.versionAtLeast kernel.version;
    kernelOlder = lib.versionOlder kernel.version;
    # Userspace that NixOS modules take from kernelPackages. nvidiaPackages only
    # lets hardware.nvidia's default evaluate before the override wins.
    inherit (pkgs.linuxPackages) nvidiaPackages cpupower;
  });
}
