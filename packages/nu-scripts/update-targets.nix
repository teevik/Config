{
  system ? builtins.currentSystem,
  lockFile ? ../../flake.lock,
}:
let
  lock = builtins.fromJSON (builtins.readFile lockFile);
  nixpkgsLocked = lock.nodes.${lock.nodes.root.inputs.nixpkgs}.locked;
  llmAgentsLocked = lock.nodes.${lock.nodes.root.inputs."llm-agents"}.locked;
  # fetchTree accepts locked metadata directly, including an optional narHash.
  # This supports both conventional and Determinate lazy lock files without
  # dropping hash verification when a hash is present.
  nixpkgs = builtins.fetchTree nixpkgsLocked;
  pkgs = import nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };
  llmAgents = builtins.getFlake "github:${llmAgentsLocked.owner}/${llmAgentsLocked.repo}/${llmAgentsLocked.rev}";
  # Match flake.nix: keep upstream's package set for cache compatibility,
  # but don't evaluate platform metadata for the entire agent catalog.
  agentPkgs = import llmAgents.inputs.nixpkgs { inherit system; };
  perSystem = {
    inherit (llmAgents.overlays.shared-nixpkgs agentPkgs agentPkgs) llm-agents;
  };
  cachyos = pkgs.callPackage ../../modules/nixos/eac/cachyos.nix { };
  targets = {
    roc-nightly = import ../roc-nightly.nix { inherit pkgs; };
    t3code-nightly = import ../t3code-nightly.nix { inherit perSystem pkgs; };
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
