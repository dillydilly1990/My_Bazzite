#!/usr/bin/env bash
# Post-copy permission fixups.
#
# Git only stores the executable bit, and sudo ignores sudoers drop-ins that
# are not mode 0440 -- so everything mode-sensitive is set explicitly here
# instead of trusting the copy step.
set -eou pipefail

# Custom binaries (copied via files/system, or by other modules)
chmod 0755 /usr/bin/session-switcher
chmod 0755 /usr/bin/nuvio-flatpak-install

# Root-owned helpers used by session-switcher's passwordless sudo rule
chmod 0755 /usr/local/sbin/sddm-set-session
chmod 0755 /usr/local/sbin/efi-boot-next

# Sudoers drop-in: must be 0440 or sudo silently ignores the rule.
chmod 0440 /etc/sudoers.d/session-switcher

# Syntax-check the rule at BUILD time: a bad rule fails the image build
# instead of breaking passwordless sudo (or sudo entirely) on real machines.
visudo -cf /etc/sudoers.d/session-switcher
