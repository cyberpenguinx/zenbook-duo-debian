# ASUS Zenbook Duo (UX8406) on Debian + GNOME

Scripts and config to make the **ASUS Zenbook Duo 2024 (UX8406MA)** work properly on
**Debian 13 (trixie)** with **GNOME on Wayland**.

*[Versione italiana più sotto.](#in-italiano)*

## What it fixes

| Problem | Fix |
| --- | --- |
| Bottom screen does not turn off when the keyboard is on it | Laptop mode: bottom screen off while the keyboard is attached |
| Screen layout does not follow the keyboard / rotation | Automatic layout: laptop, dual screen (stacked), book mode (rotated left/right), external monitor on the right |
| Bottom screen has its own brightness | Bottom screen always follows the top screen brightness |
| Touch on the bottom screen does not work / acts on the top screen | Each touchscreen is mapped to its own screen |
| Keyboard backlight never turns on | Backlight works, over **USB and Bluetooth** |
| F4 (backlight), F5/F6 (brightness) do nothing | F4 cycles backlight off → 1 → 2 → 3, F5/F6 change screen brightness, both with the GNOME on-screen bar |
| Keyboard stops responding after many attach/detach cycles (with `asusctl`) | Workaround for an `asusd` hidraw leak |
| Touchpad stutters when the keyboard is on Bluetooth | Shorter Bluetooth LE connection interval (7.5–11 ms) |
| F8–F12 and the key next to F12 do nothing | They do what their icon shows (see the table below) |
| No way to see the keyboard battery | Keyboard battery in the top bar (red at 15% or less) |
| Charge limit needs `sudo` and is lost on reboot | Set without password, re-applied at every login |
| Caps Lock / Num Lock LEDs never turn on | The keyboard gets the ASUS init it needs to accept the LED report |
| Keyboard backlight stays on under the closed lid / during suspend | Switched off when the lid closes (keyboard attached) or the PC suspends, restored on open/resume |
| Automatic brightness stops working after suspend | The light sensor is kept awake, so GNOME can always read it |
| Night Light does nothing on any screen | Optional fix: the top panel gets its own EDID serial number (see below) |

The keyboard is put in "special keys" mode like on Windows: F1–F12 do their special
function, **Fn + F1–F12** sends the normal F keys (e.g. Alt+Fn+F4 to close a window).

| Key | Function |
| --- | --- |
| F1 / F2 / F3 | Mute / volume down / volume up (handled by GNOME) |
| F4 | Keyboard backlight off → 1 → 2 → 3, with on-screen bar |
| F5 / F6 | Screen brightness, with on-screen bar (the bottom screen follows) |
| F7 | GNOME display mode switcher (Super+P). Note: it overrides the automatic layout until the keyboard or rotation changes |
| F8 | Swap the windows of the top and bottom screens |
| F9 | Microphone mute |
| F10 | Sends nothing over Bluetooth |
| F11 | Emoji picker (GNOME Characters) |
| F12 | GNOME Settings (the MyASUS key on Windows) |
| Key between F12 and PrtSc | Bottom screen off / on (when the keyboard is detached) |

## Install

```bash
git clone https://github.com/cyberpenguinx/zenbook-duo-debian.git
cd zenbook-duo-debian
./install.sh
```

Run it as your normal user; it asks for `sudo` when needed. Then detach and re-attach
the keyboard once, and log out and back in once (to load the GNOME extension).

It installs:

- `~/.local/bin/zenbook-duo-displays`: screen layout and bottom-screen brightness
- `~/.local/bin/zenbook-duo-keyboard`: keyboard backlight and special keys
- autostart entries in `~/.config/autostart/` (both start at login)
- udev rules in `/etc/udev/rules.d/`
- touchscreen mapping in GNOME settings
- a small GNOME extension (`zenbook-duo-osd`): on-screen bar for the keyboard backlight,
  window swap between the screens, keyboard battery in the top bar (GNOME does not let
  other programs do these)
- udev permissions for the logged-in user on the keyboard (`hidraw`) and `/dev/uinput`, and for
  the `sudo` group on the battery charge limit
- shorter Bluetooth LE connection interval in `/etc/bluetooth/main.conf` (backup in
  `main.conf.zenbook-duo.bak`); uses a bit more keyboard battery on Bluetooth
- packages: `brightnessctl`, `iio-sensor-proxy`, `usbutils`, and
  [`gnome-monitor-config`](https://github.com/jadahl/gnome-monitor-config) built from source if missing

To remove it: `./uninstall.sh`.

### Night Light fix (optional)

The two panels ship with the **same EDID, serial number included**. GNOME keys its colour
devices by vendor/product/serial, so the two panels overwrite each other and Night Light is
never applied to them; colord sees the duplicate too and stops assigning colour profiles to
any screen, external monitors included.

`install.sh` asks whether to apply the fix (or run `./night-light-fix.sh` later). It:

- copies the top panel's EDID with only the serial number changed (0 → 1) and the checksum
  updated to `/lib/firmware/edid/zenbook-duo-edp1.bin`, and adds it to the initramfs;
- adds `drm.edid_firmware=eDP-1:edid/zenbook-duo-edp1.bin` to `GRUB_CMDLINE_LINUX_DEFAULT`
  (backup in `/etc/default/grub.zenbook-duo.bak`).

Reboot afterwards. Resolution, refresh rate, brightness and colours do not change. The
touchscreens are re-mapped to the new serial automatically at login. To undo:
`./night-light-fix.sh --remove` and reboot.

## Usage

Everything runs by itself after login. Manual commands:

```bash
zenbook-duo-keyboard 0|1|2|3        # keyboard backlight level
zenbook-duo-keyboard up|down
zenbook-duo-displays battery-home   # charge limit 80%  (no password, kept across reboots)
zenbook-duo-displays battery-travel # charge limit 100%
```

## How it works

- **Screens**: both internal panels (`eDP-1` top, `eDP-2` bottom) are 2880×1800 at scale 2.
  `zenbook-duo-displays` checks every second whether the USB keyboard (`0b05:1b2c`) is
  present, reads the orientation from `monitor-sensor`, and sets the layout with
  `gnome-monitor-config`.
- **Bottom brightness**: the top panel uses `intel_backlight`; the bottom one has
  `card0-eDP-2-backlight` and `asus_screenpad`. Their percentage is kept equal to the top one.
- **Touch**: the two panels report the *same* EDID (`SDC 0x419d`), so GNOME cannot tell them
  apart. They are mapped with the 4-element form `[vendor, product, serial, connector]`:
  `04f3:425b` (ELAN9008) → `eDP-1`, `04f3:425a` (ELAN9009) → `eDP-2`. The values are read
  from GNOME at every login (`zenbook-duo-displays map-touch`).
- **Automatic brightness**: after a resume from suspend, GNOME's request for the light sensor
  can time out (25 s) while the sensor wakes up, and GNOME never retries until the next login.
  `zenbook-duo-displays` keeps a `monitor-sensor --light` running so the sensor stays awake.
- **Keyboard**: on kernel 6.12 the keyboard is handled by `hid-generic`, which ignores ASUS
  vendor reports, so no `kbd_backlight` LED exists. `zenbook-duo-keyboard` talks to it through
  `/dev/hidraw*` using the same feature reports as the kernel's `hid-asus` driver
  (`5A BA C5 C4 <level>` for the backlight, `5A D0 4E 00` for the special-keys mode) and
  listens for the ASUS key reports: `5A C7` (F4), `5A 10`/`5A 20` (F5/F6), `5A 9C` (F8),
  `5A 7C` (F9), `5A 7E` (F11), `5A 86` (F12), `5A 6A` (key next to F12) and `5A 3D <percent>`
  (battery, every ~30 s). F5/F6 and F9 press the standard brightness / mic-mute keys on a small
  `/dev/uinput` virtual keyboard, so GNOME handles them and shows its own on-screen feedback.
- **Caps Lock LED**: until it receives the ASUS init feature report (`5A` + `ASUS Tech.Inc.`, the
  same one `hid-asus` sends), the keyboard rejects the standard HID LED output report (`EPIPE`),
  so the kernel's LED updates are lost. The keyboard script sends the init on attach and on
  resume, then re-sends the current Num/Caps/Scroll Lock state.
- **Lid and suspend**: the keyboard script follows `PrepareForSleep` (logind) and `LidIsClosed`
  (UPower) with `gdbus monitor` and sends level 0 without saving it, then restores the saved level.
  With the keyboard detached the lid is ignored, since it may be in use with an external monitor.
- **GNOME extension**: `zenbook-duo-osd` exposes D-Bus methods (`ShowKeyboardBacklight`,
  `SwapScreens`, `SetKeyboardBattery`) that the keyboard script calls.
- **Charge limit**: a udev rule makes `charge_control_end_threshold` writable by the `sudo` group;
  the chosen value is saved in `~/.config/zenbook-duo-charge-limit` and re-applied at login,
  because the firmware resets it to 100% on reboot.
- **asusd leak**: `asusd` keeps old `/dev/hidraw*` files open after the keyboard is detached.
  After 64 of them the kernel can no longer create hidraw nodes for any new device. On every
  detach the udev rule starts `zenbook-duo-asusd-restart.service`, a oneshot that waits 3 s and
  restarts `asusd` once (a detach removes several hidraw nodes at once, and restarting `asusd`
  for each of them would kill it while it is starting). Installed only if `asusd` is present.

## Troubleshooting

**Touchscreens swapped** (touching the bottom acts on the top): run
`zenbook-duo-displays map-touch`. If they are still swapped, your panels are wired the other
way: swap `04f3:425b` and `04f3:425a` in `map_touch()` in `bin/zenbook-duo-displays`.

**Top screen black after the Night Light fix**: in the GRUB menu press `e`, delete
`drm.edid_firmware=eDP-1:edid/zenbook-duo-edp1.bin` from the `linux` line and press F10. Once
logged in, run `./night-light-fix.sh --remove`.

**Automatic brightness stopped working**: `pkill -KILL -x gsd-power` (GNOME restarts it at once).

**Keyboard backlight: "Permission denied"**: the udev rule must be named `70-…` (before
`73-seat-late.rules`), then detach and re-attach the keyboard.

**Keyboard backlight: "Keyboard not found"**: check `ls /sys/class/hidraw/`. If the keyboard has
no hidraw node and you use `asusctl`, run `sudo systemctl restart asusd` and re-attach the keyboard.

## Tested on

- ASUS Zenbook Duo UX8406MA (2024)
- Debian 13 (trixie), kernel 6.12, GNOME 48 (Wayland)

Other models / versions may need different IDs. Issues and pull requests are welcome.

## Credits

The display-switching approach is inspired by the work of the Zenbook Duo Linux community,
in particular [alesya-h/zenbook-duo-2024-ux8406ma-linux](https://github.com/alesya-h/zenbook-duo-2024-ux8406ma-linux).
Keyboard reports come from the Linux `hid-asus` driver.

---

## In italiano

Script e configurazioni per far funzionare bene l'**ASUS Zenbook Duo 2024 (UX8406MA)** su
**Debian 13** con **GNOME (Wayland)**:

- layout automatico degli schermi (laptop, doppio schermo, modalità libro, monitor esterno);
- schermo basso spento con la tastiera appoggiata, e con la stessa luminosità di quello alto;
- touch di ciascuno schermo associato allo schermo giusto;
- retroilluminazione tastiera funzionante, anche in Bluetooth;
- F4 = retroilluminazione, F5/F6 = luminosità, F8 = scambia le finestre tra gli schermi,
  F9 = muto microfono, F11 = emoji, F12 = Impostazioni, tasto accanto a F12 = schermo basso
  acceso/spento, come su Windows (Fn + Fx per i tasti F normali);
- batteria della tastiera sempre visibile nella barra in alto;
- soglia di carica della batteria senza password, mantenuta dopo il riavvio;
- correzione del blocco della tastiera causato da `asusd` dopo molti aggancia/stacca;
- trackpad fluido anche con la tastiera in Bluetooth;
- LED del Bloc Maiusc funzionante;
- retroilluminazione della tastiera spenta con il coperchio chiuso e durante la sospensione;
- luminosità automatica che continua a funzionare dopo la sospensione;
- luce notturna funzionante (facoltativo, `./night-light-fix.sh`): i due schermi hanno lo stesso
  EDID, anche il numero di serie, e GNOME non riesce a gestirne i colori. Lo script fa caricare
  all'avvio una copia dell'EDID dello schermo alto con solo il numero di serie cambiato. Se dopo
  il riavvio lo schermo alto resta nero: nel menu di GRUB premi `e`, cancella
  `drm.edid_firmware=...` e premi F10, poi `./night-light-fix.sh --remove`.

Installazione: `./install.sh` come utente normale (chiede `sudo` quando serve), poi stacca e
riaggancia la tastiera una volta ed esci e rientra nella sessione. Per rimuovere tutto: `./uninstall.sh`.

## License

[MIT](LICENSE)
