#!/usr/bin/env bash
# Install the qylock SDDM themes at build time and set the initial default.
#
# The themes are pulled from upstream rather than vendored, because qylock's
# wallpapers are videos far too large to keep in this repo. A blob:none +
# sparse clone fetches only the themes/ tree.
#
# All 42 upstream themes are installed. Each ships a video wallpaper, so
# expect a large download at build time and a noticeably larger image. To
# trim the image down, delete entries from QYLOCK_THEMES.
#
# Theme switching happens at RUNTIME, not here:
#   * System Settings -> Colors & Themes -> Login Screen (SDDM), or
#   * edit Current= in /etc/sddm.conf.d/
# This script only sets the OUT-OF-BOX default. 00-qylock-theme.conf sorts
# before kde_settings.conf on purpose: SDDM reads drop-ins alphabetically and
# the last file wins, so Plasma's GUI settings always take precedence over
# this default. Do not rename it to sort after "kde_settings.conf".
#
# FONTS
# qylock can't redistribute 8 theme fonts (licensing). Supply your own:
#   * drop font files into ./fonts/ next to this script's repo checkout, or
#   * set QYLOCK_FONTS_URL to a base URL you control (the script appends the
#     expected filename, e.g. "$QYLOCK_FONTS_URL/minecraft.ttf").
# Anything missing is skipped with a warning; those themes fall back to a
# default font at the login screen. Missing fonts never fail the build.
# Watch the licenses: Minecraft/Torus/Steelfish are freely redistributable;
# the others are personal-use or commercial fonts -- only automate the ones
# you're entitled to, and keep them out of any PUBLIC fork.
#
# Requires git-core from an earlier dnf module; curl for QYLOCK_FONTS_URL.
set -euo pipefail

REPO="https://github.com/Darkkal44/qylock"
QYLOCK_REF="main"        # pin a tag/branch here for reproducible builds
DEFAULT_THEME="last-of-us"
THEME_ROOT="/usr/share/sddm/themes"
FONTS_DIR="${FONTS_DIR:-fonts}"             # local dir in this repo
QYLOCK_FONTS_URL="${QYLOCK_FONTS_URL:-}"    # optional: https://host/base/

# Every theme directory currently upstream (checked 2027-01). Upstream may
# rename or add dirs; if a build fails here, diff this list against
# https://github.com/Darkkal44/qylock/tree/main/themes
QYLOCK_THEMES=(
  Genshin R1999_1 R1999_2 bioshock-infinite clockwork dog-samurai
  enfield field forest girl-coffee girl-pillow last-of-us man-bicycle
  material-you material-you-dark minecraft ninesols ninja_gaiden nothing
  osu osumania paper-mario pixel-coffee pixel-cyberpunk pixel-dusk-city
  pixel-emerald pixel-hollowknight pixel-munchlax pixel-night-city
  pixel-rainyroom pixel-sakura pixel-skyscrapers pixel-waterfall skyrim
  star-rail sword terraria windows_7 winter women-umbrella wuwa
)

# Font file each theme expects inside its theme dir, per qylock's README.
# Filenames are matched literally except that '*' is a glob
# (bioshock-infinite accepts any steelfish*.otf/.ttf).
declare -A THEME_FONTS=(
  ["nier-automata"]="FOT-Rodin Pro DB.otf"
  ["terraria"]="Andy Bold.ttf"
  ["Genshin"]="zhcn.ttf"
  ["sword"]="The Last Shuriken.ttf"
  ["minecraft"]="minecraft.ttf"
  ["star-rail"]="font.ttf"
  ["osu"]="Torus Regular.otf"
  ["bioshock-infinite"]="steelfish*.otf steelfish*.ttf"
)

# Fail the build, not the login screen, if the default theme is bogus.
case " ${QYLOCK_THEMES[*]} " in
  *" ${DEFAULT_THEME} "*) ;;
  *) echo "ERROR: DEFAULT_THEME '${DEFAULT_THEME}' is not in QYLOCK_THEMES" >&2; exit 1 ;;
esac

missing_fonts=()

install_font() {
  local theme="$1" fname="$2" dest="$THEME_ROOT/$theme"
  local copied=0 src

  if [[ -n "$QYLOCK_FONTS_URL" ]]; then
    if curl -fsSL --retry 3 "${QYLOCK_FONTS_URL%/}/$fname" -o "$dest/$fname"; then
      chmod a+r "$dest/$fname"
      copied=1
    fi
  elif compgen -G "$FONTS_DIR/$fname" >/dev/null; then
    for src in $FONTS_DIR/$fname; do
      cp "$src" "$dest/"
      chmod a+r "$dest/$(basename "$src")"
      copied=1
    done
  fi

  [[ $copied -eq 1 ]] || missing_fonts+=("$theme ($fname)")
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

git clone -q --depth 1 --filter=blob:none --sparse --branch "$QYLOCK_REF" \
  "$REPO" "$tmp/qylock"
git -C "$tmp/qylock" sparse-checkout set themes

mkdir -p "$THEME_ROOT" /usr/etc/sddm.conf.d

for t in "${QYLOCK_THEMES[@]}"; do
  # Replace, don't merge: keeps rebuilds idempotent, no stale files
  # surviving from an older theme version.
  rm -rf "$THEME_ROOT/$t"
  cp -r "$tmp/qylock/themes/$t" "$THEME_ROOT/$t"
  # The greeter runs as the `sddm` user: theme dirs must be world-readable
  # or the login screen comes up black.
  chmod -R a+rX "$THEME_ROOT/$t"
done

# Optional fonts: install what we have, report what we don't.
for t in "${!THEME_FONTS[@]}"; do
  [[ -d "$THEME_ROOT/$t" ]] || { echo "WARN: font target '$t' not installed; skipping" >&2; continue; }
  for f in ${THEME_FONTS[$t]}; do
    install_font "$t" "$f"
  done
done

if ((${#missing_fonts[@]})); then
  echo "NOTE: no font found for ${#missing_fonts[@]} theme(s); they will use a fallback font:" >&2
  printf '  - %s\n' "${missing_fonts[@]}" >&2
fi

# Out-of-box default. Intentionally NOT "zz-": it must sort BEFORE
# kde_settings.conf so a theme chosen in System Settings wins.
printf '[Theme]\nCurrent=%s\n' "$DEFAULT_THEME" \
  > /usr/etc/sddm.conf.d/00-qylock-theme.conf
