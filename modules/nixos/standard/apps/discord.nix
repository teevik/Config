# Discord Phoenix, Discord's native Rust client, packaged by nixcord.
# Phoenix needs a Nitro account (not Nitro Basic) during early access.
# No plugin runtime: Sunbird pins Phoenix to an older build and made the
# client janky, so this tracks nixcord's default channel (Canary) instead.
{ inputs, ... }:
{
  hjem.extraModules = [ inputs.nixcord.hjemModules.nixcord ];

  hjem.users.teevik.programs.nixcord = {
    enable = true;
    # Don't install the Electron client alongside Phoenix.
    discord.electron.enable = false;

    discord.phoenix.enable = true;
  };
}
