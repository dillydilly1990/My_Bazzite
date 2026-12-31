#!/usr/bin/env bash

# Git only stores the executable bit, and sudo ignores sudoers drop-ins that
# are not 0440, so set the modes explicitly during the build.
set -oue pipefail

chmod 0755 /usr/bin/session-switcher
chmod 0755 /usr/bin/nuvio-flatpak-install
chmod 0440 /etc/sudoers.d/session-switcher
