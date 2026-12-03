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
and then move it into the panel. Move away to dismiss a small panel. The
full-screen workspace overview stays open until you select a workspace, use
its close button, click the backdrop outside the grid, or press Escape.

| Menu | Edge target |
| --- | --- |
| Workspaces | Top-left 96 logical pixels |
| Navbar | Top-right 96 logical pixels |
| Quick Settings | Bottom-right 152 logical pixels |
| Launcher | Left 110 logical pixels of the bottom-center target |
| Clipboard | Right 110 logical pixels of the bottom-center target |

Targets scale down on narrow outputs. Navbar slides down from the top-right
corner, and Quick Settings slides up from the bottom-right corner. Their curved
edges merge with the screen edge while open. A closed panel uses no screen
reservation, and the edge targets are transparent. Edge hover can be switched off in
**Settings → Appearance**. An IPC-opened panel can also be closed with Escape.

## Workspace overview

Hover at the top-left edge to open the overview across the entire current
monitor. The reveal expands from the corner, with a light sweep and staggered
workspace cards. The grid includes workspaces reported by Hyprland across
connected monitors, including existing empty workspaces. Click a card or use
the arrow keys and Enter to switch. The overview animates out as Hyprland
applies its configured workspace transition.

The workspace cards use Quickshell's live window capture when the compositor
exposes the window export protocol and supplies frames. Streams are limited
to visible cards and capped per card to reduce graphics load. Otherwise, the
workspace preview shows the window layout, titles and available app icons.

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
| Workspaces | `qs ipc call workspaces toggle` | `open`, `close`, `focus` |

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

The island appears at the top center of the focused display and is up to 680
logical pixels wide. When multiple notifications are active, the newest card
sits in front and up to two cards peek out underneath. Use the notification
count to expand the stack and dismiss or act on an individual alert. UwU Shell needs
the `org.freedesktop.Notifications` session D-Bus name. Stop any other
notification daemon that owns the name, such as Dunst, Mako or SwayNotificationCenter,
before running this shell as the notification daemon. Notification history is
kept for the current shell session. Do Not Disturb, per-app controls and sounds
are in **Settings → Notifications**.

## User profile and device specifications

In **Settings → System**, choose a local image using **Choose photo**. The shell
keeps its own copy of the selected image in its state directory. **Remove photo**
removes that copy and returns to the account initials. The profile name comes
from the current Linux account. The System page shows the processor, memory,
graphics when available through `lspci`, operating system, kernel, architecture
and home storage.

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
