#!/usr/bin/env bash
# Install Plasticity into a Steam prefix, with a guard against spending a
# licence activation by accident.
#
# @wine@, @defaultMsi@, @installPath@ and @version@ are substituted at build
# time.

set -euo pipefail

WINE="@wine@"
DEFAULT_MSI="@defaultMsi@"
DEFAULT_INSTALL_PATH="@installPath@"
VERSION="@version@"

msi=""
prefix=""
new_prefix=0
assume_yes=0
dry_run=0
install_path="$DEFAULT_INSTALL_PATH"

usage() {
  cat <<EOF
Usage: plasticity-install [options]

Install Plasticity $VERSION into an existing Steam prefix.

Options:
  --prefix DIR        compatdata/<appid> directory (default: autodetect; must
                      resolve to exactly one initialised prefix)
  --msi PATH          installer to use (default: the pinned $VERSION build)
  --new-prefix        allow a prefix with no MachineGuid (costs an activation)
  --yes               confirm the activation cost of --new-prefix
  --install-path DIR  Windows install directory (default: $DEFAULT_INSTALL_PATH)
  --dry-run           print what would happen and write nothing
  -h, --help          this text
EOF
}

die() {
  echo "plasticity-install: $*" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --prefix)
      [ $# -ge 2 ] || die "--prefix needs a value"
      prefix=$2
      shift 2
      ;;
    --msi)
      [ $# -ge 2 ] || die "--msi needs a value"
      msi=$2
      shift 2
      ;;
    --install-path)
      [ $# -ge 2 ] || die "--install-path needs a value"
      install_path=$2
      shift 2
      ;;
    --new-prefix)
      new_prefix=1
      shift
      ;;
    --yes)
      assume_yes=1
      shift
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

[ -n "$msi" ] || msi="$DEFAULT_MSI"
[ -f "$msi" ] || die "MSI not found: $msi"
[ -x "$WINE" ] || die "wine not found: $WINE"

if [ -z "$prefix" ]; then
  compatdata="${STEAM_COMPATDATA:-$HOME/.local/share/Steam/steamapps/compatdata}"
  [ -d "$compatdata" ] || die "no Steam compatdata directory at $compatdata"

  shopt -s nullglob
  candidates=()
  for d in "$compatdata"/*/; do
    if [ -f "$d/pfx/system.reg" ]; then
      candidates+=("${d%/}")
    fi
  done
  shopt -u nullglob

  case ${#candidates[@]} in
    0)
      die "no initialised prefix under $compatdata; create the Steam entry first (see the README)"
      ;;
    1)
      prefix=${candidates[0]}
      ;;
    *)
      echo "multiple prefixes found; pass --prefix:" >&2
      printf '  %s\n' "${candidates[@]}" >&2
      exit 2
      ;;
  esac
fi

prefix=${prefix%/}
[ -d "$prefix/pfx" ] || die "not a prefix directory (no pfx/): $prefix"

guid=$(sed -n 's/.*"MachineGuid"="\([^"]*\)".*/\1/p' "$prefix/pfx/system.reg" 2>/dev/null | head -n1 || true)
if [ -z "$guid" ]; then
  if [ "$new_prefix" -eq 0 ]; then
    die "prefix has no MachineGuid: it is not initialised, and installing into a new prefix costs one licence activation. Re-run with --new-prefix if that is intended."
  fi
  if [ "$assume_yes" -eq 0 ]; then
    die "--new-prefix will consume one licence activation; re-run with --new-prefix --yes to confirm."
  fi
  echo "warning: installing into a new prefix; this will consume one licence activation" >&2
fi

win_to_unix() {
  case "$1" in
    [Cc]:\\*)
      local rest=${1#?:\\}
      # shellcheck disable=SC1003  # tr wants an escaped backslash
      printf '%s' "$prefix/pfx/drive_c/$(printf '%s' "$rest" | tr '\\' '/')"
      ;;
    *)
      return 1
      ;;
  esac
}

target_dir=$(win_to_unix "$install_path" || true)
log="$prefix/install-$VERSION.log"

if [ "$dry_run" -eq 1 ]; then
  cat <<EOF
prefix:        $prefix
MachineGuid:   ${guid:-<none: --new-prefix --yes would be required>}
wine:          $WINE
msi:           $msi
install path:  $install_path
log:           $log
command:       env -u LD_LIBRARY_PATH WINEPREFIX="$prefix/pfx" WINEDEBUG=-all "$WINE" msiexec /i "$msi" /qn APPLICATIONROOTDIRECTORY="$install_path" /l*v "$log"
repoint hint:  ${target_dir:-$prefix/pfx/drive_c/Plasticity}/Plasticity.exe
EOF
  exit 0
fi

echo "installing $(basename "$msi") into $prefix"
env -u LD_LIBRARY_PATH WINEPREFIX="$prefix/pfx" WINEDEBUG=-all "$WINE" wineboot -u
env -u LD_LIBRARY_PATH WINEPREFIX="$prefix/pfx" WINEDEBUG=-all "$WINE" msiexec /i "$msi" /qn APPLICATIONROOTDIRECTORY="$install_path" /l*v "$log"

info="${target_dir:-$prefix/pfx/drive_c/Plasticity}/.installInfo.json"
if [ -f "$info" ]; then
  installed=$(sed -n 's/.*"installVersion":"\([^"]*\)".*/\1/p' "$info" | head -n1 || true)
  echo "installed version: ${installed:-unknown}"
else
  echo "warning: $info not found; check $log" >&2
fi

echo
echo "Point the Steam shortcut at the stub (it follows .installInfo.json):"
echo "  ${target_dir:-$prefix/pfx/drive_c/Plasticity}/Plasticity.exe"
echo "or at the versioned executable:"
echo "  ${target_dir:-$prefix/pfx/drive_c/Plasticity}/app-$VERSION/Plasticity.exe"
