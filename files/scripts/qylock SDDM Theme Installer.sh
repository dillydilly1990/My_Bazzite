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
#   * the "Login Screen Theme (SDDM)" launcher this script also installs,
#     which lists every installed theme, previews it, and writes the choice
#     to /etc/sddm.conf.d/kde_settings.conf.
# This module only sets the OUT-OF-BOX default. 00-qylock-theme.conf sorts
# before kde_settings.conf on purpose: SDDM reads drop-ins alphabetically and
# the last file wins, so Plasma's GUI settings -- and the picker, which write
# the same file -- always take precedence over this default. Do not rename it
# to sort after "kde_settings.conf".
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
# The runtime picker needs kdialog, kwriteconfig6 and polkit (all present on
# a stock Bazzite/KDE image).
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

mkdir -p "$THEME_ROOT" /usr/etc/sddm.conf.d /usr/share/applications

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

# ---------------------------------------------------------------------------
# Runtime theme picker: .desktop launcher + script.
#
# Writes the choice to kde_settings.conf -- the file SDDM reads LAST -- so
# the picker behaves exactly like System Settings -> Login Screen and beats
# the 00- default drop-in. Needs a greeter restart to take effect: SDDM only
# re-reads sddm.conf.d when sddm.service starts, so logging out is NOT
# enough; the picker therefore offers a (session-ending) sddm restart.
# ---------------------------------------------------------------------------
cat > /usr/bin/sddm-theme-picker <<'PICKER'
#!/usr/bin/env bash
# Interactive SDDM theme picker. Launched from the app menu via
# sddm-theme-picker.desktop. Privileged parts run under pkexec.
set -uo pipefail

THEME_ROOT=/usr/share/sddm/themes
CONF=/etc/sddm.conf.d/kde_settings.conf

# Root-side apply step, re-entered via: pkexec /usr/bin/sddm-theme-picker __apply <theme>
if [[ "${1:-}" == "__apply" ]]; then
  set -e
  theme="${2:?usage: sddm-theme-picker __apply <theme-dir-name>}"
  [[ -d "$THEME_ROOT/$theme" ]] || { echo "no such theme: $theme" >&2; exit 1; }
  mkdir -p "$(dirname "$CONF")"
  exec kwriteconfig6 --file "$CONF" --group Theme --key Current "$theme"
fi

command -v kdialog >/dev/null || { echo "kdialog is required" >&2; exit 1; }
[[ -d "$THEME_ROOT" ]] || { kdialog --error "No SDDM theme dir at $THEME_ROOT"; exit 1; }

# Current effective theme, from SDDM's own merged view of all config files.
current="$(sddm --example-config 2>/dev/null | awk -F= '
  /^\[Theme\]/ {t=1; next} /^\[/ {t=0} t && $1=="Current" {print $2; exit}')"

mapfile -t themes < <(find "$THEME_ROOT" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | LC_ALL=C sort)
((${#themes[@]})) || { kdialog --error "No themes found in $THEME_ROOT"; exit 1; }

args=(--title "SDDM Theme Picker" --radiolist "Pick a login screen theme:")
for t in "${themes[@]}"; do
  label="$t"
  [[ "$t" == "$current" ]] && label="$t   (current)"
  status=off
  [[ "$t" == "$current" ]] && status=on
  args+=("$t" "$label" "$status")
done

choice="$(kdialog "${args[@]}")" || exit 0
[[ -n "$choice" ]] || exit 0

if kdialog --yesno "Preview \"$choice\" first?"; then
  if ! sddm-greeter --test-mode --theme "$THEME_ROOT/$choice"; then
    kdialog --sorry "Preview failed. The theme may be incompatible with this session (video codecs/GPU in the greeter)."
  fi
fi

kdialog --yesno "Set \"$choice\" as the login screen theme?" || exit 0

if pkexec /usr/bin/sddm-theme-picker __apply "$choice"; then
  notify-send -a "SDDM Theme Picker" "\"$choice\" set. Shows at the next greeter start." 2>/dev/null || true
  if kdialog --yesno "Restart the login screen now?\n\nWARNING: this immediately ENDS your current session (unsaved work will be lost). Otherwise it appears after a reboot."; then
    exec pkexec systemctl restart sddm
  fi
else
  kdialog --error "Could not apply the theme (polkit denied or kwriteconfig6 missing)."
fi
PICKER
chmod 755 /usr/bin/sddm-theme-picker

cat > /usr/share/applications/sddm-theme-picker.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Version=1.0
Name=Login Screen Theme (SDDM)
GenericName=Login Screen Theme Picker
Comment=Preview and switch the SDDM login screen theme (qylock and friends)
Exec=/usr/bin/sddm-theme-picker
TryExec=/usr/bin/sddm-theme-picker
Icon=preferences-desktop-theme
Terminal=false
Categories=Qt;KDE;Settings;DesktopSettings;
Keywords=sddm;login;lock;screen;theme;greeter;qylock;plasma;
StartupNotify=true
NoDisplay=false
DESKTOP
