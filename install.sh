#!/usr/bin/env bash
# Install the ASUS Zenbook Duo (UX8406) setup for Debian + GNOME.
# Run as your normal user (not root): it asks for sudo only where needed.
set -euo pipefail

REPO=$(cd "$(dirname "$0")" && pwd)
BINDIR="$HOME/.local/bin"
AUTOSTART="$HOME/.config/autostart"

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as your normal user, not with sudo." >&2
  exit 1
fi

step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

step "Installing packages"
sudo apt-get update
sudo apt-get install -y brightnessctl iio-sensor-proxy usbutils python3

if ! command -v gnome-monitor-config > /dev/null; then
  step "Building gnome-monitor-config (not packaged in Debian)"
  sudo apt-get install -y git meson ninja-build pkg-config gcc libglib2.0-dev libcairo2-dev
  tmp=$(mktemp -d)
  git clone --depth 1 https://github.com/jadahl/gnome-monitor-config.git "$tmp/gmc"
  meson setup "$tmp/gmc/build" "$tmp/gmc"
  ninja -C "$tmp/gmc/build"
  # upstream does not mark the binary as installable, so `ninja install` does nothing
  sudo install -m 755 "$tmp/gmc/build/src/gnome-monitor-config" /usr/local/bin/
  rm -rf "$tmp"
fi

step "Installing scripts in $BINDIR"
mkdir -p "$BINDIR"
install -m 755 "$REPO/bin/zenbook-duo-displays" "$BINDIR/"
install -m 755 "$REPO/bin/zenbook-duo-keyboard" "$BINDIR/"

step "Installing udev rules"
sudo install -m 644 "$REPO/udev/70-zenbook-duo-keyboard.rules" /etc/udev/rules.d/
if systemctl list-unit-files asusd.service > /dev/null 2>&1 \
   && systemctl list-unit-files asusd.service | grep -q asusd; then
  echo "asusd found: installing the hidraw leak workaround"
  sudo install -m 644 "$REPO/systemd/zenbook-duo-asusd-restart.service" /etc/systemd/system/
  sudo systemctl daemon-reload
  sudo install -m 644 "$REPO/udev/71-zenbook-duo-asusd.rules" /etc/udev/rules.d/
  sudo systemctl reset-failed asusd || true
  sudo systemctl restart asusd || true
fi
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=hidraw
sudo udevadm trigger --name-match=uinput
sudo udevadm trigger --subsystem-match=power_supply

step "Lowering Bluetooth LE latency (smooth touchpad when the keyboard is detached)"
# BlueZ defaults to a 30-50 ms connection interval, which makes the Bluetooth
# touchpad stutter. 6-9 units = 7.5-11.25 ms, like on Windows.
BTCONF=/etc/bluetooth/main.conf
if [ -f "$BTCONF" ] && ! grep -q '^MaxConnectionInterval=' "$BTCONF"; then
  sudo cp "$BTCONF" "$BTCONF.zenbook-duo.bak"
  sudo sed -i \
    -e 's/^#MinConnectionInterval=.*/MinConnectionInterval=6/' \
    -e 's/^#MaxConnectionInterval=.*/MaxConnectionInterval=9/' \
    -e 's/^#ConnectionLatency=.*/ConnectionLatency=0/' "$BTCONF"
  sudo systemctl restart bluetooth || true
else
  echo "Already configured (or $BTCONF missing), skipping"
fi

step "Mapping touchscreens to their screens"
# Both panels report the same EDID, so they are matched by connector name too
# (done again at every login by zenbook-duo-displays).
"$BINDIR/zenbook-duo-displays" map-touch || echo "GNOME not reachable: mapping will be done at login"

step "Installing the GNOME extension for the keyboard backlight bar"
EXT_UUID=zenbook-duo-osd@zenbook-duo-debian
EXT_DIR="$HOME/.local/share/gnome-shell/extensions/$EXT_UUID"
mkdir -p "$EXT_DIR"
cp "$REPO/gnome-extension/$EXT_UUID/"* "$EXT_DIR/"
# GNOME on Wayland only discovers new extensions at login: add it to the enabled list now.
python3 - "$EXT_UUID" <<'PY'
import ast, subprocess, sys
uuid = sys.argv[1]
raw = subprocess.check_output(["gsettings", "get", "org.gnome.shell", "enabled-extensions"], text=True).strip()
cur = ast.literal_eval(raw.removeprefix("@as "))
if uuid not in cur:
    subprocess.check_call(["gsettings", "set", "org.gnome.shell", "enabled-extensions", str(cur + [uuid])])
PY

step "Night Light fix (optional)"
# The two panels have identical EDIDs, so GNOME's Night Light / colour management
# does not work on them. night-light-fix.sh gives the top panel its own serial at boot.
if grep -q "drm.edid_firmware=eDP-1" /proc/cmdline; then
  echo "Already active"
else
  read -r -p "Fix Night Light? It changes the boot parameters (see README) [y/N] " ans || ans=n
  case "$ans" in
    [yYsS]*) "$REPO/night-light-fix.sh"; NEED_REBOOT=1 ;;
    *) echo "Skipped. You can run ./night-light-fix.sh later." ;;
  esac
fi

step "Enabling autostart"
mkdir -p "$AUTOSTART"
for f in "$REPO"/autostart/*.desktop; do
  sed "s|@BINDIR@|$BINDIR|g" "$f" > "$AUTOSTART/$(basename "$f")"
done

step "Starting services"
pkill -f "zenbook-duo-displays watch" 2>/dev/null || true
pkill -f "zenbook-duo-keyboard watch" 2>/dev/null || true
setsid "$BINDIR/zenbook-duo-displays" watch > /dev/null 2>&1 < /dev/null &
setsid "$BINDIR/zenbook-duo-keyboard" watch > /dev/null 2>&1 < /dev/null &

cat <<EOF

Done.
 - Detach and re-attach the keyboard once so the new permissions apply.
 - Log out and back in once to load the GNOME extension (keyboard backlight bar).
 - If the touchscreens are swapped, see "Troubleshooting" in README.md.
 - Charge limit: zenbook-duo-displays battery-home (80%) / battery-travel (100%).
EOF
[ "${NEED_REBOOT:-0}" = 1 ] && echo " - Reboot to apply the Night Light fix."
true
