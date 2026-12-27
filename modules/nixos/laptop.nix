{ pkgs, ... }:
{
  services.upower = {
    enable = true;
    percentageLow = 15;
    percentageCritical = 5;
    percentageAction = 3;
    criticalPowerAction = "Hibernate";
  };

  # Switchable power-saver / balanced / performance profiles. Power-saver
  # sets the firmware's quiet platform profile and a power-leaning CPU
  # preference, which keeps the laptop cool on soft surfaces.
  services.power-profiles-daemon.enable = true;

  # Backlight control
  environment.systemPackages = with pkgs; [
    brightnessctl
  ];
}
