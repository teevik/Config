{
  system ? builtins.currentSystem,
  lockFile ? ../../flake.lock,
}:
let
  lock = builtins.fromJSON (builtins.readFile lockFile);
  nixpkgsLocked = lock.nodes.${lock.nodes.root.inputs.nixpkgs}.locked;
  # fetchTree accepts locked metadata directly, including an optional narHash.
  # This supports both conventional and Determinate lazy lock files without
  # dropping hash verification when a hash is present.
  nixpkgs = builtins.fetchTree nixpkgsLocked;
  pkgs = import nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };
  cachyos = pkgs.callPackage ../../modules/nixos/eac/cachyos.nix { };
  targets = {
    roc-nightly = import ../roc-nightly.nix { inherit pkgs; };
    # Building this verifies every hash and CachyOS signature, and that the
    # stored kernel config matches the image. The updater reads `metadata`.
    cachyos-eac =
      pkgs.linkFarm "cachyos-eac" {
        inherit (cachyos)
          kernel
          nvidiaModules
          systemdBoot
          nvidia
          configCheck
          ;
      }
      // {
        inherit (cachyos) metadata;
      };
  };
in
builtins.mapAttrs (name: _: targets.${name}) (
  builtins.fromJSON (builtins.readFile ../update-packages.json)
)
