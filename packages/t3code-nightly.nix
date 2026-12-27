{
  perSystem,
  pkgs,
  ...
}:
let
  upstream = perSystem.llm-agents.t3code;
  providerPackages = [
    perSystem.llm-agents.codex
    perSystem.llm-agents.claude-code
  ];
  # The default alias can lag a major behind even when nixpkgs already ships
  # the runtime required by nightlies. Sort names without evaluating old,
  # removed aliases, and resolve only the newest versioned package.
  electronPackages = pkgs.lib.naturalSort (
    builtins.filter (name: builtins.match "electron_[0-9]+" name != null) (builtins.attrNames pkgs)
  );
  electron = pkgs.${pkgs.lib.last electronPackages};
  # Nightlies use catalog: overrides, which pnpm 11 and early pnpm 12 reject
  # as an outdated lockfile. Build with the pnpm that upstream's
  # packageManager names until nixpkgs catches up.
  # Kept apart from `version`, which update-t3code.nu rewrites.
  pnpmVersion = "12.26.0";
  pnpm =
    if pkgs.lib.versionAtLeast pkgs.pnpm_12.version pnpmVersion then
      pkgs.pnpm_12
    else
      (pkgs.pnpm_12.override {
        version = pnpmVersion;
        srcHash = "sha256-2tfLwn9otsByuIEozksOVV9f7jcPhIkVveMd6CfkQdc=";
        cargoHash = "sha256-VIwECY9es+86zTHN6nI+E8AakBn+1aB1+U0jbcV2H88=";
        # nixpkgs' webpki bump targets 12.9.0's Cargo.lock.
        cargoPatches = [ ];
      }).overrideAttrs
        (oldAttrs: {
          # Newer releases link the system zstd.
          buildInputs = (oldAttrs.buildInputs or [ ]) ++ [ pkgs.zstd ];
        });
  upstreamUnwrapped = (upstream.unwrapped or upstream).override (
    args:
    let
      electronArgs = builtins.filter (name: builtins.match "electron(_[0-9]+)?" name != null) (
        builtins.attrNames args
      );
      pnpmArgs = builtins.filter (name: builtins.match "pnpm_[0-9]+" name != null) (
        builtins.attrNames args
      );
    in
    assert pkgs.lib.assertMsg (
      builtins.length electronArgs == 1
    ) "t3code-nightly: expected one upstream Electron argument";
    assert pkgs.lib.assertMsg (
      builtins.length pnpmArgs == 1
    ) "t3code-nightly: expected one upstream pnpm argument";
    # Follow upstream's argument names when stable T3 Code changes majors too.
    # Upstream pins its own pnpm with overrideAttrs on this argument, which
    # would turn ours into a source build without a Cargo.lock; keep ours.
    pkgs.lib.genAttrs electronArgs (_: electron)
    // pkgs.lib.genAttrs pnpmArgs (_: pnpm // { overrideAttrs = _: pnpm; })
  );
  cppRuntime = pkgs.lib.getLib (upstreamUnwrapped.stdenv or pkgs.stdenv).cc.cc;

  version = "0.1.19-nightly.20261227.6859";

  src = pkgs.fetchFromGitHub {
    owner = "pingdotgg";
    repo = "t3code";
    tag = "v${version}";
    hash = "sha256-XRIkejepIYMUZAFPXzYUnez7ARl2+Csa+M0gMHaZ/co=";
  };

  resourceMonitor = pkgs.rustPlatform.buildRustPackage {
    pname = "t3code-resource-monitor";
    inherit version src;
    sourceRoot = "${src.name}/native/resource-monitor";
    cargoHash = "sha256-QartZALjE2BxgfKcV3CJjtG6oSNE/Vcbz2ESx1UrRbk=";
  };

  hyprlandCapture = pkgs.rustPlatform.buildRustPackage {
    pname = "t3code-hyprland-capture";
    inherit version src;
    sourceRoot = "${src.name}/native/hyprland-snap-shot";
    cargoHash = "sha256-oki1DAzUJ/8YIFhaJlw2wOukiQMcAaexdJqxDcFXFW4=";
  };

  pnpmDeps = pkgs.fetchPnpmDeps {
    inherit pnpm;
    pname = "t3code";
    inherit version src;
    inherit (upstreamUnwrapped) pnpmWorkspaces;
    fetcherVersion = 4;
    hash = "sha256-/oqwhr8w63TnI9BLjlqciOVS65rctqYEwFdzt4gqI84=";
  };

  nightlyUnwrapped = upstreamUnwrapped.overrideAttrs (oldAttrs: {
    inherit
      version
      src
      pnpmDeps
      resourceMonitor
      ;

    # New nightlies build a libsecret helper that the inherited stable
    # derivation neither has build inputs for nor installs.
    nativeBuildInputs =
      (oldAttrs.nativeBuildInputs or [ ])
      ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        pkgs.pkg-config
        pkgs.patchelf
      ];

    buildInputs =
      (oldAttrs.buildInputs or [ ])
      ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        pkgs.libsecret
      ];

    # The upstream derivation interpolates its stable version into preBuild
    # before overrideAttrs runs, so update that embedded argument as well.
    preBuild = builtins.replaceStrings [ upstreamUnwrapped.version ] [ version ] oldAttrs.preBuild;

    installPhase =
      builtins.replaceStrings [ "${upstreamUnwrapped.resourceMonitor}" ] [ "${resourceMonitor}" ]
        oldAttrs.installPhase;

    postInstall =
      (oldAttrs.postInstall or "")
      + pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        install -Dm755 native/browser-secret/build/${pkgs.stdenv.hostPlatform.node.arch}/t3-browser-secret \
          "$desktop/libexec/t3code/apps/desktop/prod-resources/browser-secret/t3-browser-secret"

        # Capture setup copies this bundled helper into the user's data home.
        install -Dm755 ${hyprlandCapture}/bin/t3-hyprland-snap-shot \
          "$desktop/libexec/t3code/apps/desktop/prod-resources/hyprland-capture/t3-hyprland-snap-shot"
        cp -r native/hyprland-snap-shot/protocols \
          "$desktop/libexec/t3code/apps/desktop/prod-resources/hyprland-capture/protocols"

        # Stock Electron reports isPackaged=false and setup uses the native
        # build path under appRoot. It requires a regular file, not a symlink.
        install -Dm755 ${hyprlandCapture}/bin/t3-hyprland-snap-shot \
          "$desktop/libexec/t3code/native/hyprland-snap-shot/target/release/t3-hyprland-snap-shot"
      '';

    # Electron does not preload libstdc++ like Node.js does. The vendored tree
    # skips ELF fixup, so give the installed host addon an explicit library path.
    postFixup =
      (oldAttrs.postFixup or "")
      + pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        patchelf --add-rpath ${cppRuntime}/lib \
          "$out/libexec/t3code/apps/server/node_modules/node-pty/prebuilds/linux-${pkgs.stdenv.hostPlatform.node.arch}/pty.node"
      '';

    postInstallCheck =
      (oldAttrs.postInstallCheck or "")
      +
        pkgs.lib.optionalString
          (pkgs.stdenv.hostPlatform.isLinux && pkgs.stdenv.buildPlatform.canExecute pkgs.stdenv.hostPlatform)
          ''
            test -x "$desktop/libexec/t3code/apps/desktop/prod-resources/hyprland-capture/t3-hyprland-snap-shot"
            env -u LD_LIBRARY_PATH ELECTRON_RUN_AS_NODE=1 \
              T3CODE_PACKAGE_ROOT="$out" T3CODE_TEST_SHELL=${pkgs.stdenv.shell} \
              ${pkgs.lib.getExe electron} ${../tests/t3code-native.cjs}
            T3CODE_DESKTOP_ROOT="$desktop" \
              ${pkgs.lib.getExe pkgs.nodejs_24} ${../tests/t3code-hyprland.cjs}
          '';

    passthru = (oldAttrs.passthru or { }) // {
      inherit electron hyprlandCapture;
      # Exposed so update-t3code.nu can refresh the dependency hashes.
      inherit resourceMonitor;
      # The fixed-output part of each cargoHash. A hash, unlike reading
      # Cargo.lock from src, needs no build during evaluation (iets refuses one).
      resourceMonitorCargoDeps = resourceMonitor.cargoDeps.vendorStaging;
      hyprlandCaptureCargoDeps = hyprlandCapture.cargoDeps.vendorStaging;
    };

    meta = oldAttrs.meta // {
      changelog = "https://github.com/pingdotgg/t3code/releases/tag/v${version}";
    };
  });

  nightly =
    if upstream ? unwrapped then
      (upstream.override {
        t3code-unwrapped = nightlyUnwrapped;
        inherit providerPackages;
      }).overrideAttrs
        (oldAttrs: {
          # Expose the unwrapped build inputs on the wrapper as well, so the
          # updater and tests can address them as t3code-nightly.<input>.
          passthru = (oldAttrs.passthru or { }) // {
            inherit (nightlyUnwrapped)
              hyprlandCapture
              hyprlandCaptureCargoDeps
              pnpmDeps
              resourceMonitor
              resourceMonitorCargoDeps
              src
              ;
            unwrapped = nightlyUnwrapped;
          };
        })
    else
      nightlyUnwrapped;
in
nightly
