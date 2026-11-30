# T3 Code's Catppuccin theme. The theme JSON lives in dotfiles/.t3; its
# background image is the desktop wallpaper, converted here so the two never
# drift apart.
{ pkgs, ... }:
let
  themeBackground = pkgs.runCommand "t3code-theme-background.webp" {
    nativeBuildInputs = [ pkgs.imagemagick ];
  } "magick ${../hyprland/background.png} -resize 2560x -quality 82 $out";
  themes = ".t3/userdata/themes";
in
{
  hjem.users.teevik.files = {
    "${themes}/catppuccin-mocha-maroon.webp" = {
      source = themeBackground;
      clobber = true;
    };
    # Saving the theme from T3 Code replaces the link with a plain file;
    # activation restores the tracked version instead of refusing to link.
    "${themes}/catppuccin-mocha-maroon.json".clobber = true;
  };
}
