#!/usr/bin/env bash
# Explicit modes for files copied in by the `files` module, and for files
# generated later by qylock-themes.sh. Also validates the sudoers rule at
# build time so a syntax error fails the build instead of breaking sudo
# on installed systems.
#
# Runs in BOTH images; per-image binaries (komodo-init-env) are touched
# conditionally since they only exist in one tree.
set -euo pipefail

# Custom executables shipped in the image
install -m 0755 /usr/bin/session-switcher /usr/bin/session-switcher
if [[ -f /usr/bin/komodo-init-env ]]; then   # laptop tree only
  install -m 0755 /usr/bin/komodo-init-env  /usr/bin/komodo-init-env
fi

# Root-owned helpers (reachable via the /usr/local -> /var/usrlocal symlink)
install -m 0755 /usr/local/sbin/sddm-set-session /usr/local/sbin/sddm-set-session
install -m 0755 /usr/local/sbin/efi-boot-next    /usr/local/sbin/efi-boot-next

# Sudoers rule must be exactly 0440 and syntactically valid
chmod 0440 /etc/sudoers.d/session-switcher
visudo -cf /etc/sudoers.d/session-switcher

# SDDM themes (also set inside qylock-themes.sh; harmless to repeat)
chmod -R a+rX /usr/share/sddm/themes 2>/dev/null || true
