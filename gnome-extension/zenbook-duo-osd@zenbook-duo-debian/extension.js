// Helper extension for zenbook-duo-keyboard. GNOME does not let other programs
// show its on-screen bars or move windows, so the script calls these D-Bus methods:
//
//   ShowKeyboardBacklight(level, max)  on-screen bar for the keyboard backlight (F4)
//   SwapScreens()                      swap the windows of the top and bottom screens (F8)
//   SetKeyboardBattery(percent)        keyboard battery in the top bar (-1 hides it)
//
//   gdbus call --session --dest org.zenbookduo.Osd --object-path /org/zenbookduo/Osd \
//     --method org.zenbookduo.Osd.ShowKeyboardBacklight 2 3

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import Meta from 'gi://Meta';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const BUS_NAME = 'org.zenbookduo.Osd';
const OBJECT_PATH = '/org/zenbookduo/Osd';
const IFACE = `
<node>
  <interface name="org.zenbookduo.Osd">
    <method name="ShowKeyboardBacklight">
      <arg type="i" direction="in" name="level"/>
      <arg type="i" direction="in" name="max"/>
    </method>
    <method name="SwapScreens"/>
    <method name="SetKeyboardBattery">
      <arg type="i" direction="in" name="percent"/>
    </method>
  </interface>
</node>`;

const TOP = 'eDP-1';
const BOTTOM = 'eDP-2';
const LOW_BATTERY = 15;

export default class ZenbookDuoOsd extends Extension {
    enable() {
        this._battery = new PanelMenu.Button(0.0, 'Zenbook Duo keyboard battery', true);
        const box = new St.BoxLayout({style_class: 'panel-status-menu-box'});
        box.add_child(new St.Icon({
            icon_name: 'input-keyboard-symbolic',
            style_class: 'system-status-icon',
        }));
        this._batteryLabel = new St.Label({y_align: Clutter.ActorAlign.CENTER});
        box.add_child(this._batteryLabel);
        this._battery.add_child(box);
        this._battery.visible = false;
        Main.panel.addToStatusArea(this.uuid, this._battery);

        this._dbus = Gio.DBusExportedObject.wrapJSObject(IFACE, this);
        this._dbus.export(Gio.DBus.session, OBJECT_PATH);
        this._nameId = Gio.bus_own_name(Gio.BusType.SESSION, BUS_NAME,
            Gio.BusNameOwnerFlags.NONE, null, null, null);
    }

    disable() {
        if (this._nameId) {
            Gio.bus_unown_name(this._nameId);
            this._nameId = 0;
        }
        this._dbus?.unexport();
        this._dbus = null;
        this._battery?.destroy();
        this._battery = null;
        this._batteryLabel = null;
    }

    ShowKeyboardBacklight(level, max) {
        const icon = Gio.ThemedIcon.new('keyboard-brightness-symbolic');
        const value = max > 0 ? Math.max(0, Math.min(level, max)) / max : 0;
        Main.osdWindowManager.show(-1, icon, null, value, 1);
    }

    SwapScreens() {
        const monitors = global.backend.get_monitor_manager();
        const top = monitors.get_monitor_for_connector(TOP);
        const bottom = monitors.get_monitor_for_connector(BOTTOM);
        if (top < 0 || bottom < 0)
            return; // bottom screen off (laptop mode): nothing to swap

        const windows = global.get_window_actors()
            .map(actor => actor.meta_window)
            .filter(w => w.get_window_type() === Meta.WindowType.NORMAL && !w.skip_taskbar);
        const onTop = windows.filter(w => w.get_monitor() === top);
        const onBottom = windows.filter(w => w.get_monitor() === bottom);
        onTop.forEach(w => w.move_to_monitor(bottom));
        onBottom.forEach(w => w.move_to_monitor(top));
    }

    SetKeyboardBattery(percent) {
        if (!this._battery)
            return;
        if (percent < 0) {
            this._battery.visible = false;
            return;
        }
        this._batteryLabel.text = ` ${percent}%`;
        this._batteryLabel.style = percent <= LOW_BATTERY ? 'color: #e01b24;' : null;
        this._battery.visible = true;
    }
}
