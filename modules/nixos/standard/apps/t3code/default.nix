# T3 Code's Catppuccin theme. Its background image is the desktop wallpaper,
# converted here so the two never drift apart.
#
# T3 Code ignores symlinks in its themes directory, so both files are copied
# rather than linked. Activation overwrites edits made from T3 Code; keep them
# by saving the theme back into this directory.
{ pkgs, ... }:
let
  themeBackground = pkgs.runCommand "t3code-theme-background.webp" {
    nativeBuildInputs = [ pkgs.imagemagick ];
  } "magick ${../../hyprland/background.png} -resize 2560x -quality 82 $out";
  themeFile = source: {
    inherit source;
    type = "copy";
    permissions = "644";
    clobber = true;
  };
  themes = ".t3/userdata/themes";
in
{
  hjem.users.teevik.files = {
    "${themes}/catppuccin-mocha-maroon.json" = themeFile ./catppuccin-mocha-maroon.json;
    "${themes}/catppuccin-mocha-maroon.webp" = themeFile themeBackground;
  };
}
