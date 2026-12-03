# `plasticity-steam-artwork`: compose Steam library artwork from the user's own
# installed executable, so no vendor images are redistributed.
{ writeShellApplication, imagemagick, icoutils, coreutils, dejavu_fonts }:

writeShellApplication {
  name = "plasticity-steam-artwork";

  runtimeInputs = [ coreutils ];

  text = builtins.replaceStrings
    [ "@magick@" "@wrestool@" "@font@" ]
    [
      "${imagemagick}/bin/magick"
      "${icoutils}/bin/wrestool"
      "${dejavu_fonts}/share/fonts/truetype/DejaVuSans-Bold.ttf"
    ]
    (builtins.readFile ./plasticity-steam-artwork.sh);
}
