# UwU Shell

This configuration targets **Quickshell 0.3.2** on Hyprland/Wayland. It includes
Material You Light and Dark palettes. Choose one in **Settings → Appearance**.
The selected theme, edge hover and notification preferences are saved in
Quickshell's state directory. The blue accent is shared by the two palettes.

## Install

Extract the archive into your existing Quickshell source directory and replace
matching files. The archive starts at the configuration root, with `shell.qml`
at the top level. Restart the Quickshell instance that uses this source. For a
configuration outside the default directory, use:

```sh
qs -p /path/to/quickshell-source
```

The existing Launcher, Clipboard and boot menu entry points continue to use the
same commands. Keep the executable permissions on the scripts in `scripts/`.

## Edge hover

The targets are four logical pixels high. Rest the mouse at the edge briefly
and then move it into the panel. Move away to dismiss the panel.

| Menu | Edge target |
| --- | --- |
| Navbar | Top-right 96 logical pixels |
| Quick Settings | The next 152 logical pixels immediately to the left of the Navbar target |
| Launcher | Bottom-center 220 logical pixels |

Targets scale down on narrow outputs. A closed panel uses no screen reservation,
and the edge targets are transparent. Edge hover can be switched off in
**Settings → Appearance**. An IPC-opened panel can also be closed with Escape.

## Shortcut commands

Bind the listed commands in your compositor configuration to the keys of your
choice. `toggle` is the default when the action is omitted from `UwU-shell`.

| Target | Toggle command | Other actions |
| --- | --- | --- |
| Launcher | `qs ipc call launcher toggle` | `open`, `close`, `focus` |
| Clipboard | `qs ipc call clipboard toggle` | `open`, `close`, `focus` |
| Quick Settings | `qs ipc call quicksettings toggle` | `open`, `close`, `focus` |
| Navbar | `qs ipc call navbar toggle` | `open`, `close`, `focus` |
| Settings | `qs ipc call settings toggle` | `open`, `close`, `focus` |

Example with the existing wrapper:

```sh
/path/to/quickshell-source/scripts/UwU-shell quicksettings toggle
```

If the running shell was started from a non-default path and the CLI cannot
find it, select the same configuration explicitly with
`qs -p /path/to/quickshell-source ipc call quicksettings toggle`.

## Desktop notifications

```sh
notify-send "center atas"
```

The island appears at the top center of the focused display. UwU Shell needs
the `org.freedesktop.Notifications` session D-Bus name. Stop any other
notification daemon that owns the name, such as Dunst, Mako or SwayNotificationCenter,
before running this shell as the notification daemon. Notification history is
kept for the current shell session. Do Not Disturb, per-app controls and sounds
are in **Settings → Notifications**.

## System integrations

| Feature | Service or command |
| --- | --- |
| Internet | NetworkManager and `nmcli` for the global networking switch |
| Wi-Fi and available networks | NetworkManager and the Quickshell Networking module |
| Hotspot | NetworkManager, `nmcli`, and a Wi-Fi adapter with access-point support |
| Bluetooth | BlueZ and the Quickshell Bluetooth module. Blueman can handle interactive pairing prompts. |
| Airplane mode | `rfkill` with permission to manage Wi-Fi, Bluetooth and mobile broadband radios |
| Volume, mute, microphone and audio output | PipeWire with a session manager, such as WirePlumber |
| Brightness | `brightnessctl` and a writable display backlight |
| Connection profiles and VPN | `nm-connection-editor` |
| Battery and battery saver | UPower and `powerprofilesctl` |
| Wallpaper | An active awww, swww or hyprpaper daemon |
| Screen timeout and lock | Hyprland DPMS, then `hyprlock` or a session with a loginctl lock listener |
| Notification sounds | `canberra-gtk-play` |
| Default apps and Flatpak permissions | `xdg-mime` and optionally Flatseal |
| Existing clipboard history | `cliphist`, `wl-clipboard`, and your clipboard watcher |

Controls reflect the services and devices available in the current session.
An unsupported control is disabled. Commands run as the current user and
respect the permissions provided by the desktop session.

[Quickshell 0.3.2 documentation](https://quickshell.org/docs/v0.3.2/types/)
