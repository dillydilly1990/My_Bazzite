#!/usr/bin/env bash
# =============================================================================
# Qylock SDDM theme installer + runtime theme picker
# =============================================================================
# BUILD TIME (runs in the BlueBuild script module):
#   - Clones Darkkal44/qylock from GitHub (sparse, shallow, pinned by QYLOCK_REF)
#   - Copies every theme in QYLOCK_THEMES to /usr/share/sddm/themes/
#   - Installs /usr/bin/sddm-theme-picker and its .desktop entry (runtime
#     GUI to switch themes, writes to kde_settings.conf like Plasma's
#     "Login Screen" panel)
#   - Writes /usr/etc/sddm.conf.d/00-qylock-theme.conf as the OUT-OF-BOX
#     default. The 00- prefix sorts BEFORE kde_settings.conf so the GUI and
#     the picker win whenever they set Current=.
#
# TRIMMING IMAGE SIZE: delete entries from QYLOCK_THEMES. The themes are
# video-wallpaper based and add serious heft; you don't have to ship all 42.
#
# FONTS: eight upstream themes ship WITHOUT their fonts (licensing):
#   nier-automata, terraria, Genshin, sword, minecraft, star-rail, osu,
#   bioshock-infinite
# Supply fonts one of two ways (both optional; missing fonts only warn):
#   1. Local dir: files/scripts/fonts/ with upstream filenames e.g.
#      minecraft.ttf, "Torus Regular.otf", "FOT-Rodin Pro DB.otf",
#      "Andy Bold.ttf", "zhcn.ttf", "The Last Shuriken.ttf",
#      "font.ttf" (star-rail), steelfish*.otf/.ttf (bioshock-infinite)
#   2. Remote: set QYLOCK_FONTS_URL to a base URL you control; files are
#      fetched by upstream name into the right theme dir.
# Do NOT commit the restricted fonts (Rodin, Andy Bold, HYWenHei, Last
# Shuriken) to this PUBLIC repo. Use QYLOCK_FONTS_URL on a private host.
#
# REQUIRES: git-core, curl (installed by the dnf module in the recipes).
# NOTE: BlueBuild script modules run with files/scripts/ as CWD.
# =============================================================================

set -euo pipefail

REPO="https://github.com/Darkkal44/qylock"
QYLOCK_REF="main"        # pin a tag or commit SHA for reproducible builds

# Every theme currently published upstream. Trim to taste.
QYLOCK_THEMES=(
  themes/last-of-us
  themes/pixel-waterfall
  themes/winter
  # ... (full upstream list at build time; add/remove lines here)
  # The full 42-theme list lives here — copy the directory names from
  # https://github.com/Darkkal44/qylock/tree/main/themes when you finalize.
)

DEFAULT_THEME="last-of-us"   # build-time default, overridable at runtime

THEME_ROOT="/usr/share/sddm/themes"
DROPIN="/usr/etc/sddm.conf.d/00-qylock-theme.conf"

FONTS_DIR="./fonts"
QYLOCK_FONTS_URL="${QYLOCK_FONTS_URL:-}"

# ---------------------------------------------------------------------------
# Validate the default theme against what we're actually installing
# ---------------------------------------------------------------------------
default_dir=""
for t in "${QYLOCK_THEMES[@]}"; do
  [[ "$t" == "themes/$DEFAULT_THEME" ]] && default_dir="$t"
done
[[ -n "$default_dir" ]] || {
  echo "ERROR: DEFAULT_THEME '$DEFAULT_THEME' not in QYLOCK_THEMES" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# ---------------------------------------------------------------------------
# Clone (sparse, shallow, pinned) and copy themes. Idempotent: rm -rf first.
# ---------------------------------------------------------------------------
git clone --depth 1 --filter=blob:none --sparse --branch "$QYLOCK_REF" \
  "$REPO" "$tmp/qylock"
git -C "$tmp/qylock" sparse-checkout set themes/

for t in "${QYLOCK_THEMES[@]}"; do
  [[ -d "$tmp/qylock/$t" ]] || {
    echo "ERROR: theme '$t' missing upstream (renamed?) — build fails on purpose" >&2
    exit 1
  }
  rm -rf "$THEME_ROOT/$(basename "$t")"
  cp -r "$tmp/qylock/$t" "$THEME_ROOT/"
done

# Greeter runs as the `sddm` user: unreadable themes = black login screen.
chmod -R a+rX "$THEME_ROOT"

# ---------------------------------------------------------------------------
# Fonts (optional). install_font <theme-dir-name> <glob-or-filename>
# ---------------------------------------------------------------------------
missing_fonts=()

install_font() {
  local dest="$THEME_ROOT/$1"
  local copied=0 src

  if [[ -n "$QYLOCK_FONTS_URL" ]]; then
    if curl -fsSL --retry 3 "${QYLOCK_FONTS_URL%/}/$2" -o "$dest/$2"; then
      chmod a+r "$dest/$2"
      copied=1
    fi
  elif compgen -G "$FONTS_DIR/$2" >/dev/null; then
    for src in $FONTS_DIR/$2; do
      cp "$src" "$dest/"
      chmod a+r "$dest/$(basename "$src")"
      copied=1
    done
  fi

  [[ $copied -eq 1 ]] || missing_fonts+=("$1 ($2)")
}

install_font minecraft       "minecraft.ttf"
install_font osu             "Torus Regular.otf"
install_font nier-automata   "FOT-Rodin Pro DB.otf"
install_font terraria        "Andy Bold.ttf"
install_font sword           "The Last Shuriken.ttf"
install_font Genshin         "zhcn.ttf"
install_font star-rail       "font.ttf"
install_font bioshock-infinite "steelfish*.otf"

if [[ ${#missing_fonts[@]} -gt 0 ]]; then
  echo "NOTE: no font found for ${#missing_fonts[@]} theme(s); they will use a fallback font:"
  for m in "${missing_fonts[@]}"; do
    echo "  - $m"
  done
fi

# ---------------------------------------------------------------------------
# Build-time default theme (drop-in sorted BEFORE kde_settings.conf)
# ---------------------------------------------------------------------------
mkdir -p "$(dirname "$DROPIN")"
printf '[Theme]\nCurrent=%s\n' "$DEFAULT_THEME" > "$DROPIN"

# ---------------------------------------------------------------------------
# Runtime theme picker: /usr/bin/sddm-theme-picker + .desktop entry.
# Applies via pkexec to kde_settings.conf — same file Plasma's Login Screen
# panel writes, so GUI + picker stay one source of truth.
# ---------------------------------------------------------------------------
cat > /usr/bin/sddm-theme-picker <<'PICKER'
#!/usr/bin/env bash
set -euo pipefail

THEME_ROOT="/usr/share/sddm/themes"
CONF="/etc/sddm.conf.d/kde_settings.conf"

current="$(sddm --example-config 2>/dev/null \
  | awk -F= '/^\s*Current\s*=/{print $2}' | tr -d '[:space:]' || true)"

mapfile -t themes < <(find "$THEME_ROOT" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)

[[ ${#themes[@]} -gt 0 ]] || { kdialog --error "No SDDM themes found in $THEME_ROOT"; exit 1; }

args=()
for t in "${themes[@]}"; do
  label="$t"
  [[ "$t" == "$current" ]] && label="$t  (current)"
  args+=("$t" "$label" "off")
done

choice="$(kdialog --title "SDDM Theme Picker" \
  --radiolist "Select login screen theme:" "${args[@]}")" || exit 0
[[ -n "$choice" ]] || exit 0

if kdialog --yesno \
  "Apply theme '$choice'? The greeter will use it at the next login screen.\n\nPreview first?" ; then
  sddm-greeter --test-mode --theme "$THEME_ROOT/$choice" || true
fi

if ! kdialog --yesno "Set '$choice' as the SDDM theme?"; then
  exit 0
fi

pkexec /usr/bin/sddm-theme-picker __apply "$choice"

if kdialog --yesno "Theme set. Restart SDDM now to see it?\n\nWARNING: this ends your session immediately." ; then
  systemctl restart sddm
fi
exit 0

# Privileged entrypoint
__apply)
  t="${2:-}"
  [[ -d "$THEME_ROOT/$t" ]] || { echo "unknown theme: $t" >&2; exit 1; }
  mkdir -p /etc/sddm.conf.d
  kwriteconfig6 --file "$CONF" --group Theme --key Current "$t"
  ;;
PICKER
chmod 0755 /usr/bin/sddm-theme-picker

cat > /usr/share/applications/sddm-theme-picker.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Version=1.0
Name=SDDM Theme Picker
GenericName=Login Screen Theme Chooser
Comment=Pick the qylock SDDM login theme (preview and apply)
Exec=/usr/bin/sddm-theme-picker
Icon=preferences-desktop-user
Terminal=false
Categories=Settings;DesktopSettings;
Keywords=sddm;login;theme;greeter;
TryExec=/usr/bin/sddm-theme-picker
StartupNotify=false
DESKTOP
