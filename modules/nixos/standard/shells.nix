{
  lib,
  pkgs,
  ...
}:
let
  # TODO: drop once upstream nu_scripts stops using `update cells --columns` (deprecated in nu 0.117)
  nuScripts = pkgs.nu_scripts.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace custom-completions/gh/gh-completions.nu \
        --replace-fail "update cells --columns [starredAt] { \$in | into datetime }" \
                       "update cells { \$in | into datetime } starredAt"
    '';
  });

  completionNames = [
    "as"
    "cargo"
    "claude"
    "curl"
    "docker"
    "gh"
    "git"
    "just"
    "less"
    "man"
    "nano"
    "npm"
    "op"
    "pnpm"
    "rg"
    "rustup"
    "ssh"
    "tar"
    "tldr"
    "typst"
    "uv"
    "yarn"
    "zig"
    "zoxide"
  ];

  nuCompletions = pkgs.writeText "nushell-completions.nu" (
    lib.concatMapStringsSep "\n" (
      name:
      "export use ${nuScripts}/share/nu_scripts/custom-completions/${name}/${name}-completions.nu *"
    ) completionNames
  );

  fzfIntegration = pkgs.runCommand "fzf-nushell-integration.nu" { } ''
    ${pkgs.fzf}/bin/fzf --nushell > "$out"
  '';

  zoxideIntegration = pkgs.runCommand "zoxide-nushell-integration.nu" { } ''
    ${pkgs.zoxide}/bin/zoxide init nushell > "$out"
  '';

  intelliShellIntegration = pkgs.runCommand "intelli-shell-nushell-integration.nu" { } ''
    export XDG_CONFIG_HOME="$TMPDIR/config"
    export XDG_DATA_HOME="$TMPDIR/data"
    mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME"
    ${pkgs.intelli-shell}/bin/intelli-shell init nushell > "$out"
  '';
in
{
  # Nushell
  environment = {
    shells = [ pkgs.nushell ];

    systemPackages = with pkgs; [
      nushell
    ];

    variables.SHELL = "${pkgs.bash}/bin/bash";

    etc = {
      "nushell/plugins/skim".source = "${pkgs.nushellPlugins.skim}/bin/nu_plugin_skim";
      "nushell/scripts/ultimate_extractor.nu".source =
        "${nuScripts}/share/nu_scripts/modules/data_extraction/ultimate_extractor.nu";
      "nushell/scripts/completions.nu".source = nuCompletions;
      "nushell/scripts/fzf.nu".source = fzfIntegration;
      "nushell/scripts/zoxide.nu".source = zoxideIntegration;
      "nushell/scripts/intelli-shell.nu".source = intelliShellIntegration;
    };
  };

  programs = {
    direnv = {
      enable = true;
      enableBashIntegration = false;
      enableFishIntegration = false;
      nix-direnv.enable = true;
      settings.global.hide_env_diff = true;
      settings.whitelist.prefix = [
        "/home/teevik/Documents/Projects/"
      ];
    };

    # Fish
    fish = {
      enable = true;

      interactiveShellInit = ''
        set fish_greeting
      '';
    };

    # Bash, start Nu
    bash = {
      interactiveShellInit = ''
        if [[ $(${pkgs.procps}/bin/ps --no-header --pid=$PPID --format=comm) != "nu" && -z ''${BASH_EXECUTION_STRING} ]]
        then
          shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
          exec ${pkgs.nushell}/bin/nu $LOGIN_OPTION
        fi
      '';
    };
  };
}
