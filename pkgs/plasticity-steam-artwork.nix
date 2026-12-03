# `plasticity-steam-artwork`: compose Steam library artwork from the user's own
# installed executable, so no vendor images are redistributed.
{ python3Packages, writeShellApplication, icoutils, dejavu_fonts, work-sans }:

let
  python = python3Packages.python.withPackages (ps: [ ps.pillow ]);
in
writeShellApplication {
  name = "plasticity-steam-artwork";

  runtimeInputs = [ python icoutils ];

  text = ''
    export PLASTICITY_FONT_BOLD="${work-sans}/share/fonts/opentype/WorkSans-Bold.ttf"
    export PLASTICITY_FONT_MONO="${dejavu_fonts}/share/fonts/truetype/DejaVuSansMono.ttf"
    export PLASTICITY_WRESTOOL="${icoutils}/bin/wrestool"
    exec python3 ${./plasticity-steam-artwork.py} "$@"
  '';
}
