# CachyOS's signed linux-cachyos-eac package, shaped like a nixpkgs kernel.
#
# The bzImage and every module keep the signature CachyOS applied. The only
# additions are depmod's index files, which the Arch package leaves to pacman
# and NixOS's initrd builder needs. Adapted from
# github:nonetrix/nix-cachyos-kernel-eac (GPL-2.0).
{
  lib,
  stdenvNoCC,
  zstd,
  kmod,
  sbsigntool,
  src,
  modDirVersion,
  caCert,
  # The config embedded in the signed image, as attributes without the CONFIG_
  # prefix and as a .config file. NixOS reads it at evaluation time, which a
  # binary package can't otherwise provide.
  kernelConfig,
  configfile,
}:
let
  version = lib.head (lib.splitString "-" modDirVersion);
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "linux-cachyos-eac";
  inherit version src;

  nativeBuildInputs = [
    zstd
    kmod
    sbsigntool
  ];

  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;

  unpackPhase = ''tar --zstd -xf "$src"'';

  installPhase = ''
    mkdir -p $out/lib/modules
    cp -a "usr/lib/modules/${modDirVersion}" $out/lib/modules/
    sbverify --cert ${caCert} "$out/lib/modules/${modDirVersion}/vmlinuz"

    depmod -b "$out" "${modDirVersion}"
    # The module aggregator reads modules.cer; a prebuilt kernel has none to give.
    touch "$out/lib/modules/${modDirVersion}/modules.cer"
    ln -s "lib/modules/${modDirVersion}/vmlinuz" $out/bzImage
  '';

  passthru = {
    inherit modDirVersion configfile;
    baseVersion = version;
    kernelOlder = lib.versionOlder version;
    kernelAtLeast = lib.versionAtLeast version;
    target = "bzImage";
    buildDTBs = false;
    # nixpkgs' x86_64 defaults, all confirmed in the kernel config.
    features = {
      efiBootStub = true;
      netfilterRPFilter = true;
      ia32Emulation = true;
    };
    config = rec {
      isSet = attr: kernelConfig ? ${attr};
      getValue = attr: kernelConfig.${attr} or null;
      isYes = attr: getValue attr == "y";
      isNo = attr: getValue attr == "n";
      isModule = attr: getValue attr == "m";
      isEnabled = attr: isModule attr || isYes attr;
      isDisabled = attr: !(isSet attr) || isNo attr;
    };
    # NixOS calls kernel.override; rebuilding would drop CachyOS's signature.
    override =
      args:
      if (args.kernelPatches or [ ]) != [ ] then
        throw "linux-cachyos-eac is a prebuilt signed kernel; boot.kernelPatches must be empty"
      else
        finalAttrs.finalPackage;
  };

  meta = {
    description = "CachyOS kernel for Easy Anti-Cheat Linux v2 (prebuilt, CachyOS-signed)";
    homepage = "https://github.com/CachyOS/linux-cachyos";
    license = lib.licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
