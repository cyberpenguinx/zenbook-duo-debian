// Exposes a tiny D-Bus method so zenbook-duo-keyboard can show GNOME's own
// on-screen bar for the keyboard backlight (ShowOSD on org.gnome.Shell is
// restricted to GNOME's own components).
//
//   gdbus call --session --dest org.zenbookduo.Osd --object-path /org/zenbookduo/Osd \
//     --method org.zenbookduo.Osd.ShowKeyboardBacklight 2 3

import Gio from 'gi://Gio';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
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
  </interface>
</node>`;

export default class ZenbookDuoOsd extends Extension {
    enable() {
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
    }

    ShowKeyboardBacklight(level, max) {
        const icon = Gio.ThemedIcon.new('keyboard-brightness-symbolic');
        const value = max > 0 ? Math.max(0, Math.min(level, max)) / max : 0;
        Main.osdWindowManager.show(-1, icon, null, value, 1);
    }
}
