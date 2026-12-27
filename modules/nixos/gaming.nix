{
  config,
  lib,
  pkgs,
  ...
}:
let
  dualsense-udev = pkgs.writeTextDir "etc/udev/rules.d/70-dualsensectl.rules" ''
    # PS5 DualSense controller over USB hidraw
    KERNEL=="hidraw*", ATTRS{idVendor}=="054c", ATTRS{idProduct}=="0ce6", MODE="0660", TAG+="uaccess"
    # PS5 DualSense controller over bluetooth hidraw
    KERNEL=="hidraw*", KERNELS=="*054C:0CE6*", MODE="0660", TAG+="uaccess"
    # PS5 DualSense Edge controller over USB hidraw
    KERNEL=="hidraw*", ATTRS{idVendor}=="054c", ATTRS{idProduct}=="0df2", MODE="0660", TAG+="uaccess"
    # PS5 DualSense Edge controller over bluetooth hidraw
    KERNEL=="hidraw*", KERNELS=="*054C:0DF2*", MODE="0660", TAG+="uaccess"
  '';
in
{
  # Steam and Lutris
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true; # Open ports in the firewall for Steam Remote Play
    dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
    extraCompatPackages = [ pkgs.proton-ge-bin ];
    # Lets Steam Input map controllers to keyboard and mouse under Wayland.
    extest.enable = true;
    # Steam is an XWayland app and xwayland.force_zero_scaling hands it
    # unscaled pixels. Its UI is Chromium, which takes its scale from the
    # Xft.dpi X resource (the 64-bit client ignores
    # STEAM_FORCE_DESKTOPUI_SCALING), so set that to the focused monitor's
    # scale at launch. Steam reads it once: restart Steam after moving to a
    # monitor with another scale.
    package = pkgs.steam.override {
      extraPreBwrapCmds = ''
        if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ -n "''${DISPLAY:-}" ]; then
          dpi=$(${config.programs.hyprland.package}/bin/hyprctl monitors -j 2>/dev/null \
            | ${lib.getExe pkgs.jq} -r 'first(.[] | select(.focused) | .scale * 96 | round) // empty')
          if [ -n "$dpi" ]; then
            echo "Xft.dpi: $dpi" | ${lib.getExe pkgs.xorg.xrdb} -nocpp -merge
          fi
        fi
      '';
    };
  };

  environment.systemPackages = with pkgs; [
    # lutris
    dualsensectl
    (prismlauncher.override {
      jdks = with pkgs; [
        jdk25
        jdk21
        jdk17
        jdk8
      ];
    })
  ];

  services.udev.packages = [ dualsense-udev ];
  hardware.uinput.enable = true;

  # ntsync for wine
  boot.kernelModules = [ "ntsync" ];
}
