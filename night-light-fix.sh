#!/usr/bin/env bash
# Night Light / colour fix for the ASUS Zenbook Duo (UX8406).
#
# Both panels ship with the very same EDID, serial number included. GNOME (mutter)
# keys its colour devices by vendor/product/serial, so the two panels overwrite each
# other and neither gets Night Light; colord sees the duplicate too and stops
# assigning colour profiles to every screen.
#
# This gives the top panel (eDP-1) its own serial number: it loads a copy of its
# EDID with serial 1 at boot (drm.edid_firmware). Nothing else in the EDID changes.
#
#   ./night-light-fix.sh           install (then reboot)
#   ./night-light-fix.sh --remove  undo (then reboot)
set -euo pipefail

NAME=zenbook-duo-edp1.bin
FW=/lib/firmware/edid/$NAME
HOOK=/etc/initramfs-tools/hooks/zenbook-duo-edid
PARAM="drm.edid_firmware=eDP-1:edid/$NAME"
GRUB=/etc/default/grub

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as your normal user, not with sudo." >&2
  exit 1
fi

if [ "${1:-}" = --remove ]; then
  sudo rm -f "$FW" "$HOOK"
  if grep -q "$PARAM" "$GRUB"; then
    sudo sed -i "s| $PARAM||" "$GRUB"
    sudo update-grub
  fi
  sudo update-initramfs -u -k all
  echo "Night Light fix removed. Reboot to go back to the original EDID."
  exit 0
fi

top=$(ls /sys/class/drm/card*-eDP-1/edid 2>/dev/null | head -n 1)
bottom=$(ls /sys/class/drm/card*-eDP-2/edid 2>/dev/null | head -n 1)
if [ -z "$top" ] || [ -z "$bottom" ]; then
  echo "Could not find both internal panels (eDP-1 and eDP-2)." >&2
  exit 1
fi
if grep -q "$PARAM" /proc/cmdline; then
  echo "Already active."
  exit 0
fi
if ! cmp -s "$top" "$bottom"; then
  echo "The two panels already have different EDIDs: nothing to do."
  exit 0
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
python3 - "$top" "$tmp" <<'PY'
import sys
edid = bytearray(open(sys.argv[1], "rb").read())
if len(edid) < 128 or sum(edid[:128]) % 256:
    sys.exit("EDID of eDP-1 looks invalid, stopping.")
edid[12] ^= 1                                # serial number (bytes 12-15): flip the lowest bit
edid[127] = (-sum(edid[:127])) % 256         # base block checksum
open(sys.argv[2], "wb").write(edid)
PY

echo "==> Installing the modified EDID in $FW"
sudo install -D -m 644 "$tmp" "$FW"

echo "==> Adding it to the initramfs (the i915 driver loads from there)"
sudo tee "$HOOK" > /dev/null <<EOF
#!/bin/sh
PREREQ=""
prereqs() { echo "\$PREREQ"; }
case "\$1" in prereqs) prereqs; exit 0;; esac
. /usr/share/initramfs-tools/hook-functions
copy_file firmware $FW
EOF
sudo chmod 755 "$HOOK"
sudo update-initramfs -u -k all

echo "==> Adding the boot parameter to GRUB"
if ! grep -q "$PARAM" "$GRUB"; then
  sudo cp "$GRUB" "$GRUB.zenbook-duo.bak"
  sudo sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=\"\(.*\)\"|GRUB_CMDLINE_LINUX_DEFAULT=\"\1 $PARAM\"|" "$GRUB"
fi
grep '^GRUB_CMDLINE_LINUX_DEFAULT' "$GRUB"
sudo update-grub

cat <<EOF

Done. Reboot. The touchscreens are re-mapped automatically at login.
If the top screen stays black: in the GRUB menu press 'e', delete
  $PARAM
from the 'linux' line and press F10, then run: ./night-light-fix.sh --remove
EOF
