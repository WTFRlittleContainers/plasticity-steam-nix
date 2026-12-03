#!/usr/bin/env bash
# Generate Steam library artwork for Plasticity from the user's own install.
#
# Nothing vendor-branded is shipped: the icon comes out of the installed exe and
# the rest is composed locally. Steam reads these filenames from
# <userdata>/<id>/config/grid/:
#
#   <appid>_icon.png   256x256
#   <appid>_hero.png   3840x1240
#   <appid>_logo.png   1280x720 (transparent)
#   <appid>p.png       600x900 (portrait)
#   <appid>.png        460x215 (header)
#
# @magick@, @wrestool@ and @font@ are substituted at build time.

set -euo pipefail

MAGICK="@magick@"
WRESTOOL="@wrestool@"
FONT="@font@"

appid=""
prefix=""
grid=""
dry_run=0

usage() {
  cat <<EOF
Usage: plasticity-steam-artwork [options]

Write Steam library artwork (icon, hero, logo, portrait, header) for Plasticity,
generated from the installed executable.

Options:
  --appid ID    Steam appid of the shortcut (default: basename of --prefix)
  --prefix DIR  compatdata/<appid> directory
  --grid DIR    Steam grid directory (default: the first userdata profile's)
  --dry-run     print what would be written, write nothing
  -h, --help    this text
EOF
}

die() {
  echo "plasticity-steam-artwork: $*" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --appid)
      [ $# -ge 2 ] || die "--appid needs a value"
      appid=$2
      shift 2
      ;;
    --prefix)
      [ $# -ge 2 ] || die "--prefix needs a value"
      prefix=$2
      shift 2
      ;;
    --grid)
      [ $# -ge 2 ] || die "--grid needs a value"
      grid=$2
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1 (try --help)"
      ;;
  esac
done

compatdata="${STEAM_COMPATDATA:-$HOME/.local/share/Steam/steamapps/compatdata}"

if [ -z "$prefix" ]; then
  [ -n "$appid" ] || die "pass --appid or --prefix"
  prefix="$compatdata/$appid"
fi

prefix=${prefix%/}
[ -d "$prefix/pfx" ] || die "not a prefix directory (no pfx/): $prefix"
appid=${appid:-$(basename "$prefix")}

exe="$prefix/pfx/drive_c/Plasticity/Plasticity.exe"
[ -f "$exe" ] || die "Plasticity.exe (stub) not found: $exe"

if [ -z "$grid" ]; then
  userdata=$(find "$HOME/.steam/steam/userdata" -maxdepth 1 -mindepth 1 -type d -print -quit 2>/dev/null || true)
  [ -n "$userdata" ] || die "no Steam userdata directory found; pass --grid"
  grid="$userdata/config/grid"
fi
grid=${grid%/}

if [ "$dry_run" -eq 1 ]; then
  echo "appid:  $appid"
  echo "prefix: $prefix"
  echo "grid:   $grid"
  echo "would write:"
  for f in "${appid}_icon.png" "${appid}_hero.png" "${appid}_logo.png" "${appid}p.png" "${appid}.png"; do
    echo "  $grid/$f"
  done
  exit 0
fi

mkdir -p "$grid"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The 256x256 icon is a raw DIB resource whose height field is doubled (the
# mask convention). Patch it to the true height so ImageMagick reads it, then
# compose every size from that one image.
"$WRESTOOL" -x --raw -t 3 -n 4 "$exe" > "$tmp/icon.dib" 2>/dev/null || true
[ -s "$tmp/icon.dib" ] || die "could not extract an icon from $exe"
printf '\x00\x01\x00\x00' | dd of="$tmp/icon.dib" bs=1 seek=8 conv=notrunc status=none
"$MAGICK" DIB:"$tmp/icon.dib" "$tmp/icon.png"

"$MAGICK" "$tmp/icon.png" -resize 256x256 "$grid/${appid}_icon.png"

"$MAGICK" -size 3840x1240 gradient:'#0f1319'-'#1a2432' \
  \( "$tmp/icon.png" -resize 700x700 \) -gravity center -composite \
  -font "$FONT" -pointsize 170 -fill '#e8ecf2' -gravity south -annotate +0+120 'Plasticity' \
  "$grid/${appid}_hero.png"

"$MAGICK" -size 1280x720 xc:none \
  -font "$FONT" -pointsize 132 -fill '#e8ecf2' -gravity center -annotate +0+0 'Plasticity' \
  "$grid/${appid}_logo.png"

"$MAGICK" -size 600x900 gradient:'#0f1319'-'#1a2432' \
  \( "$tmp/icon.png" -resize 360x360 \) -gravity center -composite \
  -font "$FONT" -pointsize 64 -fill '#e8ecf2' -gravity south -annotate +0+60 'Plasticity' \
  "$grid/${appid}p.png"

"$MAGICK" -size 460x215 gradient:'#0f1319'-'#1a2432' \
  \( "$tmp/icon.png" -resize 96x96 \) -gravity west -geometry +18+0 -composite \
  -font "$FONT" -pointsize 34 -fill '#e8ecf2' -gravity east -annotate +24+0 'Plasticity' \
  "$grid/${appid}.png"

echo "wrote artwork for appid $appid into $grid:"
for f in "${appid}_icon.png" "${appid}_hero.png" "${appid}_logo.png" "${appid}p.png" "${appid}.png"; do
  echo "  $f"
done
echo "Restart Steam to pick it up."
