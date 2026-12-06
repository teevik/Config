# T3 Code from llm-agents.nix, the stable build that the llm-agents input moves.
# The homelab repository keeps its own copy of this file.
{ perSystem, pkgs, ... }:
let
  inherit (pkgs) lib;
  stable = perSystem.llm-agents.t3code;

  # Temporary: the desktop and homelab ran 0.1.15 nightlies before switching
  # to stable, and T3 Code's state may not open in an older build. Keep this
  # nightly until llm-agents ships 0.1.15, then delete the pin below.
  pin = rec {
    version = "0.1.15-nightly.20261205.5786";
    src = pkgs.fetchFromGitHub {
      owner = "pingdotgg";
      repo = "t3code";
      tag = "v${version}";
      hash = "sha256-IDp8/PWHuMMnv3kXXn3fHhYSDG1ygSL0EKL4pn3IUtE=";
    };
  };

  # Native helpers are let-bound in llm-agents, so rebuild them from the pinned
  # source and swap their store paths. Their cargo deps match 0.1.14, so the
  # vendored dependencies keep their hashes.
  helper =
    drv:
    drv.overrideAttrs {
      inherit (pin) version src;
    };

  unwrapped = stable.unwrapped.overrideAttrs (
    old:
    let
      helpers = {
        inherit (old.passthru) hyprlandSnapShot kdeSnapShot resourceMonitor;
      };
      rebuilt = builtins.mapAttrs (_: helper) helpers;
      replace = builtins.replaceStrings (map toString (builtins.attrValues helpers)) (
        map toString (builtins.attrValues rebuilt)
      );
    in
    {
      inherit (pin) version src;
      # pnpm-lock.yaml matches 0.1.14, so the stable dependency store applies.
      # The stable version is interpolated into preBuild before this override.
      preBuild = builtins.replaceStrings [ old.version ] [ pin.version ] old.preBuild;
      installPhase = replace old.installPhase;
      passthru = old.passthru // rebuilt;
      meta = old.meta // {
        changelog = "https://github.com/pingdotgg/t3code/releases/tag/v${pin.version}";
      };
    }
  );

  pinned = stable.override {
    t3code-unwrapped = unwrapped;
    # Only the agents in use, rather than llm-agents' full provider list.
    providerPackages = [
      perSystem.llm-agents.codex
      perSystem.llm-agents.claude-code
    ];
  };
in
assert lib.assertMsg (lib.versionOlder stable.version "0.1.15") ''
  llm-agents now ships T3 Code ${stable.version}: delete the nightly pin in
  packages/t3code.nix and use the stable build.
'';
pinned
