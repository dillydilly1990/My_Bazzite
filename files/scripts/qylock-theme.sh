#!/usr/bin/env bash
# Install the qylock SDDM themes at build time and select one.
#
# The themes are pulled from upstream rather than vendored, because qylock's
# wallpapers are videos far too large to keep in this repo. Sparse checkout
# limits the clone to the three folders we actually use.
#
# Requires `git-core` to be installed in an earlier dnf module.
set -euo pipefail

REPO="https://github.com/Darkkal44/qylock"
THEMES="themes/last-of-us themes/pixel-waterfall themes/winter"
SEEK="pixel-waterfall"   # <-- change this to switch login theme

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

git clone --depth 1 --filter=blob:none --sparse "$REPO" "$tmp/qylock"
git -C "$tmp/qylock" sparse-checkout set $THEMES

mkdir -p /usr/share/sddm/themes
for t in $THEMES; do
  cp -r "$tmp/qylock/$t" /usr/share/sddm/themes/
done

# The greeter runs as the `sddm` user, so the theme dirs must be world-readable
# or the login screen comes up black.
chmod -R a+rX /usr/share/sddm/themes

# Written to /usr/etc so it sits in the immutable layer. The `zz-` prefix sorts
# after Bazzite's own SDDM drop-ins and Plasma's kde_settings.conf.
mkdir -p /usr/etc/sddm.conf.d
printf '[Theme]\nCurrent=%s\n' "$SEEK" > /usr/etc/sddm.conf.d/zz-qylock.conf