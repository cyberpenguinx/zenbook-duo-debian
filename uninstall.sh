#!/usr/bin/env bash
# Remove everything install.sh added (packages and gnome-monitor-config are kept).
set -uo pipefail

BINDIR="$HOME/.local/bin"

pkill -f "zenbook-duo-displays watch"
pkill -f "zenbook-duo-keyboard watch"

rm -f "$BINDIR/zenbook-duo-displays" "$BINDIR/zenbook-duo-keyboard"
rm -f "$HOME/.config/autostart/zenbook-duo-displays.desktop" \
      "$HOME/.config/autostart/zenbook-duo-keyboard.desktop"
rm -f "$HOME/.config/zenbook-duo-kbd-level" "$HOME/.config/zenbook-duo-charge-limit"
rm -f "${XDG_RUNTIME_DIR:-/tmp}/zenbook-duo-bottom-off"

gnome-extensions disable zenbook-duo-osd@zenbook-duo-debian 2>/dev/null
rm -rf "$HOME/.local/share/gnome-shell/extensions/zenbook-duo-osd@zenbook-duo-debian"

dconf reset -f /org/gnome/desktop/peripherals/touchscreens/04f3:425a/
dconf reset -f /org/gnome/desktop/peripherals/touchscreens/04f3:425b/

sudo rm -f /etc/udev/rules.d/70-zenbook-duo-keyboard.rules \
           /etc/udev/rules.d/71-zenbook-duo-asusd.rules
sudo udevadm control --reload
sudo rm -f /etc/systemd/system/zenbook-duo-asusd-restart.service
sudo systemctl daemon-reload

if [ -f /lib/firmware/edid/zenbook-duo-edp1.bin ]; then
  "$(dirname "$0")/night-light-fix.sh" --remove
fi

if [ -f /etc/bluetooth/main.conf.zenbook-duo.bak ]; then
  sudo mv /etc/bluetooth/main.conf.zenbook-duo.bak /etc/bluetooth/main.conf
  sudo systemctl restart bluetooth
fi

echo "Uninstalled."
