# UwU Shell

This configuration targets **Quickshell 0.3.2** on Hyprland/Wayland. It includes
Material You Light and Dark palettes. Choose one in **Settings → Appearance**.
The blue accent is shared by the two palettes.

## Install

Extract the archive into your existing Quickshell source directory and replace
matching files. The archive starts at the configuration root, with `shell.qml`
at the top level. Restart the Quickshell instance that uses this source. For a
configuration outside the default directory, use:

```sh
qs -p /path/to/quickshell-source
```

Shell preferences are saved in `config-user.json` beside `shell.qml`. If the
file is missing, the shell creates it on startup using preferences from the old
Quickshell state file when available. Updates can be extracted over the same
source directory without replacing `config-user.json`. The folder must be
writable by the account running Quickshell. Restart the shell after editing
the file by hand.

The existing Launcher, Clipboard and boot menu entry points continue to use the
same commands. Keep the executable permissions on the scripts in `scripts/`.
Launcher loads desktop icons when it opens and requests system theme icons on
the GUI thread to avoid the startup abort in Qt's background pixmap loader.

Clipboard **Show more** loads up to ten older entries below the current list
and keeps the viewport in place. New copies appear at the top when the
clipboard history is reopened.

In Launcher, type `>` to access **Next Boot** and **Logout**. Next Boot
accepts the current EFI entry, verifies the one-time firmware selection, and
asks separately before restarting. On a compatible boot loader, the launcher
also asks `bootctl` to select the exact current boot loader entry. The menu
uses `efibootmgr`, `lsblk`, `jq`, `pkexec`, and a working Polkit agent.
Logout uses `hyprshutdown` when available and falls back to the Hyprland IPC
dispatcher. It closes the graphical session after confirmation.

## Edge hover

The targets are four logical pixels thick. Rest the mouse at the edge briefly
and then move it into the panel. Move away to dismiss a small panel. The
full-screen workspace overview closes when you select a workspace, click the
backdrop outside the grid, press Escape, or leave and hover again at the
top-left edge.

| Menu | Edge target |
| --- | --- |
| Workspaces | Top-left 96 logical pixels |
| Navbar | Top-right 96 logical pixels |
| Dashboard | Top-center 200 logical pixels |
| Volume and brightness | Right-center 172 logical pixels |
| Quick Settings | Bottom-right 152 logical pixels |
| Launcher | Left 110 logical pixels of the bottom-center target |
| Clipboard | Right 110 logical pixels of the bottom-center target |

Targets scale down on narrow outputs. Launcher, Clipboard, Quick Settings,
and Navbar use the same Magic Lamp transition as Workspaces. Launcher and
Clipboard expand from their halves of the bottom-center edge. When switching
between them by hover or shortcut, the active panel finishes closing before
the next panel opens. Quick Settings stays attached to the bottom-right
corner, and Navbar stays attached to the top-right corner throughout their
animations. A closed panel uses no screen reservation, and the edge targets
are transparent. Disable all edge triggers
through **Settings → Appearance → Edge hover** or the appearance IPC actions
below. This setting is saved and applies across monitors. Panel shortcuts use
the same screen edges whether edge hover is on or off.

### Pause overlays

Use **Settings → Appearance → Overlay pause** or run one of these commands:

```sh
UwU-shell overlays toggle
UwU-shell overlays disable
UwU-shell overlays enable
```

Pausing closes the desktop panels and Lyrics, cancels script prompts, and
suspends edge targets, panel shortcuts, notification banners, and notification
sounds across monitors. Incoming notifications go to history when history is
enabled. To resume via Settings, open it directly with
`UwU-shell settings openPage appearance`. A full shell restart clears the pause.

### Animation settings

In **Settings → Appearance → Compiz animation**, set **Elasticity** from
0% to 100%. At 100%, panels use the full Magic Lamp shape. Lower values blend
in more of the smooth edge slide. At 0%, or when Compiz is off, panels and
notification toasts use an edge slide with a small overshoot and settle.
Slide panels keep their screen-facing border attached through the overshoot.
The toggle preserves the chosen elasticity. Workspace Overview and its
window picker use their own full Magic Lamp animations.

## Script prompts

`scripts/UwU-shell --dmenu` opens a prompt at the bottom center of the focused
monitor using the same theme and transition as the Launcher and Clipboard.
It waits for a response and prints the selected or typed line to stdout.
The Bash helper uses the running Quickshell instance's built-in IPC and waits
for a reply signal.

```sh
MENU="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/scripts/UwU-shell"

# Free text, with an empty input list.
ANSWER=$("$MENU" --dmenu --prompt "Type 'unlock' or 'justunlock'" </dev/null) || ANSWER=

# One option per line, with custom responses disabled.
ANSWER=$(printf '%s\n' unlock justunlock |
    "$MENU" --dmenu --prompt "Select a tablet action" --no-custom)
```

Type to filter the options, move the pointer or press **↑/↓** to highlight a
row, and press **Enter** or click to choose it. The highlight stretches and
settles according to **Compiz animation → Elasticity**. When custom responses
are allowed, **Shift+Enter** submits the typed text directly. **Escape**
cancels the prompt. Opening another overlay through its shortcut or the
screen edge cancels an active script prompt.
The command exits with `0` on selection, `1` on cancellation, or `2` if the
request fails. Only a successful selection writes to stdout. A second caller
receives an error while a prompt is active. Use
`UwU-shell -p /path/to/quickshell --dmenu` to select a different instance
configuration explicitly.

### Replacing Wofi commands

The same panel can read a list, launch desktop applications, or run an executable
from the calling shell's `PATH`. Start UwU-shell before invoking these commands.
The menu CLI uses `jq` to send its options to Quickshell.

```sh
printf '%s\n' First Second | UwU-shell --dmenu --prompt 'Choose' --no-custom-entry
UwU-shell --show drun --insensitive --allow-images
UwU-shell --show run --matching fuzzy
UwU-shell --show drun,run
```

Use `UwU-shell --dmenu --help` for the supported flags. Width and height accept
pixels or percentages. With automatic height, `--lines` limits visible rows.
`--password` masks free text in dmenu and `--search` preloads the search text.
Matching is case-insensitive. The menu is placed at the bottom of the requested
or focused monitor and uses the UwU-shell theme. It reads plain text from stdin
and runs without a history cache, so `--cache-file /dev/null` is accepted.
Wofi configuration files, stylesheets, Pango markup, and other Wofi-specific
flags are outside this CLI. Run mode accepts executable names and paths.

## Dashboard, side controls, and System tray

The top-center panel uses the curved edge frame and opening and closing
transition shared with the other hover panels.
Notifications on that monitor appear below the panel while it is visible.

- **Overview** shows a large profile photo and system details on the left,
  with the monthly calendar and 24-hour clock on the right. Narrow panels
  stack the two sections.
- **Media** shows album art, playback buttons, a seek bar, and a circular
  audio spectrum. Click the source chip under the playback controls to expand the list inside
  the panel. Click an app to control that player, or choose **Automatic** to
  follow a newly playing app. The list updates as players connect and disconnect.
  Play, pause, previous, next, and seek depend on the controls provided by the
  selected player.
  The seek bar sends its command after the drag ends. In **Settings → Sound →
  Spectrum artwork**, **From source** uses the selected player's album art or
  app icon. **Custom file** uses your own image or GIF in the visualizer, and
  **Replace** changes the file. The original file stays at its chosen location.
  GIF artwork loops while Media is open and Quickshell's PipeWire monitor
  detects audio on the default output. It pauses on silence, when output is
  muted, or when Media closes. The spectrum bars use CAVA with PipeWire
  input. On NixOS, add `pkgs.cava` to `environment.systemPackages` for the bars.
  The Lyrics overlay is off by default. Turn it on in **Settings → Lyrics →
  Lyrics overlay** to show the **Lyrics** button next to the Media source
  picker. Turning the overlay off hides the button and closes an open Lyrics
  window. Click **Lyrics** to open a separate window with
  playback controls, a source picker, and LRCLIB lyrics. It starts with the
  current Media source. Search by artist or title and select a match to use
  that version. Timed lyrics follow the player's position when it is available.
  **Follow** toggles automatic scrolling. Plain lyrics remain readable when a
  match has no timestamps. LRCLIB receives the track search or the terms you
  enter while the window is open. Media extensions such as `.mp4`, `.mkv`, and
  `.mp3` are removed from automatic and manual searches. The download arrow
  saves the selected lyrics locally. Playing another file with the same title
  reuses that copy, including after a shell restart. Manual search still lets
  you pick and save a different version. New downloads live in
  `$XDG_CACHE_HOME/lyrics-cache/` (normally `~/.cache/lyrics-cache/`). The shell
  can still read lyrics downloaded into the previous per-shell cache.

  While the selected source is Firefox or a supported Firefox derivative,
  the Media and Lyrics views refresh playback data through the session bus
  with `busctl`. If the browser hasn't published fresh timing, a local clock
  follows playback and resynchronizes when the next usable position arrives.
  A matching LRCLIB track can supply an approximate duration in Lyrics while
  the browser's duration is unavailable. Ambiguous results can be picked
  manually.

  The Lyrics window uses the same spectrum artwork setting. It centers the
  original proportions in a square, preserves GIF transparency, and rounds
  the artwork when it fills the square. The GIF pauses when the window is
  minimized or closed, or when the audio output is silent. Click **Lyrics**
  again to activate the same window. Edge hover stays available while the
  window is open.

  The audio visualizer sits below the playback controls along the bottom edge.
  Open **Settings → Lyrics** or click the gear in the Lyrics window to adjust
  the delay (−10,000 to +10,000 ms), text style, text size (12–36 px),
  auto-follow, and visualizer height (16–96 px, default 42 px). Positive delay shows lines later and negative
  delay shows them earlier. The **Reset** button restores those settings.
  Preferences are saved in `config-user.json`.
- **Performance** shows CPU and GPU usage and temperature, VRAM usage and
  capacity, RAM, and root filesystem (`/`) usage. GPU percentages show the
  latest reading while the rings animate. Select the adapter in
  **Settings → System → Performance GPU**.
  **Automatic** uses the first adapter reported by the backend. The selection
  is saved with the shell preferences.
  The panel uses NVTOP snapshots (`nvtop -s`) for utilization and falls back
  to `nvidia-smi` or Linux DRM and hwmon readings where available. Dedicated
  VRAM from the driver takes priority over the GPU memory reported by NVTOP.
  Missing readings show a dash or an unavailable label.
  Change the cadence in **Settings → System → Performance update interval**.
  It defaults to 2000 ms and can be adjusted from 500 to 10000 ms.
- **Notifications** shows the current shell session's notification history,
  newest first. Drag a row left with the mouse or select **×** to remove it.
  **Clear all** animates the rows out together. This history is shared with
  **Settings → Notifications**.

Drag a notification banner left to hide it and keep its history entry.
When stacked banners expire or are hidden, the remaining cards settle into
place.

The right-center panel shows two vertical sliders for output volume and
brightness. Use the mouse wheel over the volume slider to raise or lower
the output volume. The panel uses the same PipeWire and `brightnessctl`
integration as Quick Settings. Screen brightness is available when a
controllable backlight is present.

The top-right Navbar uses SVG icons for its shortcuts. Select the speaker to
slide open or close the output and per-app mixer. The mixer groups existing PipeWire
playback streams by app. Drag an app's slider to change its volume, or select
its speaker icon to mute or unmute it.

The download and upload indicators measure traffic on the default routing
interfaces while Navbar is open. Click either reading to switch between
**Mbps** and **MB/s**, or choose the unit in **Settings → Network & internet →
Navbar speed unit**. The unit is saved in `config-user.json`.

The System tray is part of the Launcher. Open the Launcher and type `!` to list
the registered StatusNotifier items using their desktop application icons when
available. Apps that are running but have not registered a tray item (Discord and
Sunshine) are detected by process name and listed as well. Press Enter or
left-click to focus the matching Hyprland window or request the app's primary
action. Menu-only apps and Sunshine open their menu when no window matches.
Middle-click and scrolling are forwarded to the app. Right-click or press the
menu key to show the app's actions, using the shell theme for submenus and
toggle states.

For media sources, start audio or video playback in Firefox with media controls
enabled. To expose mpv on NixOS, add `pkgs.mpvScripts.mpris` to the scripts on
your mpv package, for example `pkgs.mpv.override { scripts = [ pkgs.mpvScripts.mpris ]; }`.
Other apps appear in **Source** when they publish an MPRIS player on the session bus.
If the list stays empty while media is playing, run
`busctl --user --no-pager list | grep '^org\.mpris\.MediaPlayer2\.'` in the same
desktop session to see which apps are publishing a player.

## Workspace overview

Hover at the top-left edge to open the full-screen overview on the current
monitor. A thin line separates regular workspaces above from special workspaces
below when both groups exist. Click a card or use the arrow keys and Enter to
switch. Choosing a regular workspace closes any open special workspace on the
relevant source and destination monitors before activating the regular workspace.

A card with multiple windows shows up to three dots at its top-right corner.
Right-click it to replace the workspace overview with a full-screen grid of
individual window previews, including windows beyond the three-dot indicator.
Select a window to activate its workspace and focus it. Press Escape in the
window grid to return to the workspace cards. Cards with zero or one window
skip the window grid.

The full-screen overview bends outward from the top-left corner with a
[Compiz-inspired Magic Lamp effect](https://github.com/hermes83/compiz-alike-magic-lamp-effect)
and folds back into the corner when closed. The window grid unfurls from the
selected workspace card and returns to it on Escape. Native items are drawn
directly once each animation settles.

The archive includes the Qt 6 vertex shader and its compiled `.qsb` package.
Qt Quick software rendering uses an anchored scale animation. If you edit the
shader, regenerate its package from the source directory:

```sh
qsb --qt6 --qsbversion 64 -b -o ui/shaders/magic-lamp.vert.qsb ui/shaders/magic-lamp.vert
```

In **Settings → Appearance → Workspace background**, pick **Sky**, **Azure**,
**Indigo**, or **Blue** and adjust **Opacity** and **Blur** independently from
0 to 100%. The defaults are Azure, 63% opacity, and 0% blur. The choices
are saved with the other shell preferences.

With blur above 0%, the overview captures one frame of its monitor before
opening and blurs that frame behind the tint. App previews stay sharp. A
screenshot-capable Wayland compositor and GPU rendering are required for this
background effect. If capture is unavailable, the overview opens with its
blue tint. No screenshot file is written. Set blur before opening the
overview to enable the capture for that opening.

The preview captures a still frame for each available window as its card comes
into view. If a window cannot be captured, its layout, title and available icon
remain visible. Capture is limited to visible cards to reduce graphics load.

## Shortcut commands

Use `scripts/UwU-shell` for panel shortcuts, overlay pause, script prompts,
appearance, system controls, and notifications. Run it from its installed
path or add its directory to `PATH` to use the examples below.

```sh
UwU-shell TARGET [ACTION [ARGUMENT...]]
UwU-shell --help
```

### Panels and Settings

| Target | Toggle command | Other actions |
| --- | --- | --- |
| Launcher | `UwU-shell launcher toggle` | `open`, `close`, `focus` |
| Clipboard | `UwU-shell clipboard toggle` | `open`, `close`, `focus` |
| Quick Settings | `UwU-shell quicksettings toggle` | `open`, `close`, `focus` |
| Navbar | `UwU-shell navbar toggle` | `open`, `close`, `focus` |
| Dashboard | `UwU-shell dashboard toggle` | `open`, `close`, `openPage` |
| Volume and brightness | `UwU-shell edgelevels toggle` | `open`, `close` |
| Settings | `UwU-shell settings toggle` | `open`, `close`, `focus` |
| Workspaces | `UwU-shell workspaces toggle` | `open`, `close`, `focus` |

| Action | Command |
| --- | --- |
| Switch to a numbered workspace | `UwU-shell workspaces switchTo 2` |
| Switch to a named workspace | `UwU-shell workspaces switchTo "name:Writing"` |
| Switch to a special workspace | `UwU-shell workspaces switchTo "special:music"` |
| Open a Settings page | `UwU-shell settings openPage appearance` |
| Open the wallpaper picker | `UwU-shell settings chooseWallpaper` |
| Open the profile photo picker | `UwU-shell settings chooseProfilePhoto` |
| Remove the profile photo | `UwU-shell settings removeProfilePhoto` |
| Open the Media tab | `UwU-shell dashboard openPage media` |
| Open the Performance tab | `UwU-shell dashboard openPage performance` |
| Open the Dashboard Notifications tab | `UwU-shell dashboard openPage notifications` |

Settings page names are `appearance`, `network`, `bluetooth`, `sound`,
`notifications`, `apps`, and `system`. Use Tab and Shift+Tab to reach the
controls, Space or Enter to activate a button, and arrow keys to change a
slider or select a workspace. Workspace keybinds that use `workspaces switchTo`
use the same special-workspace closing behavior as clicking a card.

### Appearance and workspace background

| Action | Command |
| --- | --- |
| Switch between Light and Dark | `UwU-shell appearance toggleTheme` |
| Pick a theme | `UwU-shell appearance setTheme dark` |
| Toggle all edge hover | `UwU-shell appearance toggleEdgeHover` |
| Disable all edge hover | `UwU-shell appearance disableEdgeHover` |
| Enable all edge hover | `UwU-shell appearance enableEdgeHover` |
| Toggle Compiz for panels and toasts | `UwU-shell appearance toggleCompiz` |
| Set Compiz elasticity | `UwU-shell appearance setCompizElasticity 65` |
| Set workspace opacity | `UwU-shell appearance setWorkspaceOpacity 63` |
| Adjust workspace opacity | `UwU-shell appearance stepWorkspaceOpacity -5` |
| Set workspace blur | `UwU-shell appearance setWorkspaceBlur 45` |
| Adjust workspace blur | `UwU-shell appearance stepWorkspaceBlur -5` |
| Pick a blue tint | `UwU-shell appearance setWorkspaceBlue azure` |
| Set screen timeout in seconds | `UwU-shell appearance setScreenTimeout 300` |

Theme values are `light` and `dark`. Tint values are `sky`, `azure`, `indigo`, and `blue`. Screen timeout values are `0` (off), `60`, `180`, `300`, `600`,
and `900`. Use a positive or negative delta to raise or lower a level.

### Quick Settings and system controls

| Action | Command |
| --- | --- |
| Toggle Internet | `UwU-shell controls toggleInternet` |
| Toggle Wi-Fi | `UwU-shell controls toggleWifi` |
| Toggle Bluetooth | `UwU-shell controls toggleBluetooth` |
| Toggle hotspot | `UwU-shell controls toggleHotspot` |
| Toggle airplane mode | `UwU-shell controls toggleAirplane` |
| Set brightness | `UwU-shell controls setBrightness 60` |
| Adjust brightness | `UwU-shell controls stepBrightness 5` |
| Set output volume | `UwU-shell controls setVolume 40` |
| Adjust output volume | `UwU-shell controls stepVolume -5` |
| Toggle output mute | `UwU-shell controls toggleMute` |
| Cycle audio outputs | `UwU-shell controls nextAudioOutput` |
| Set microphone level | `UwU-shell controls setMicrophone 65` |
| Adjust microphone level | `UwU-shell controls stepMicrophone 5` |
| Toggle microphone mute | `UwU-shell controls toggleMicrophoneMute` |
| Toggle battery saver | `UwU-shell controls toggleBatterySaver` |
| Lock the session | `UwU-shell controls lock` |
| Open connection profiles and VPN editor | `UwU-shell controls openConnections` |
| Open Bluetooth manager | `UwU-shell controls openBluetoothManager` |
| Open Flatpak permissions | `UwU-shell controls openFlatpakPermissions` |
| Open Home | `UwU-shell controls openHome` |
| Open Cache | `UwU-shell controls openCache` |
| Open system updates | `UwU-shell controls openUpdates` |

### Notifications

| Action | Command |
| --- | --- |
| Open notification history | `UwU-shell notifications openHistory` |
| Toggle Do Not Disturb | `UwU-shell notifications toggleDnd` |
| Toggle saved session history | `UwU-shell notifications toggleHistory` |
| Toggle notification sound | `UwU-shell notifications toggleSound` |
| Toggle notifications from an app | `UwU-shell notifications toggleApp "App Name"` |
| Clear notification history | `UwU-shell notifications clearHistory` |
| Dismiss the latest notification | `UwU-shell notifications dismissLatest` |
| Expand or collapse the stack | `UwU-shell notifications toggleStack` |

Use the app name as shown in Settings. Hardware actions require the same
devices and services as their on-screen controls.

### Hyprland binding examples

For Hyprlang configuration, use the key combinations below as examples.
Use the installed script's absolute path in the bindings if Hyprland's
environment does not have `UwU-shell` on `PATH`.

```ini
bind = SUPER, W, exec, UwU-shell workspaces toggle
bind = SUPER, 2, exec, UwU-shell workspaces switchTo 2
bind = SUPER, comma, exec, UwU-shell settings openPage appearance
bind = SUPER SHIFT, H, exec, UwU-shell appearance toggleEdgeHover
bind = SUPER SHIFT, F11, exec, UwU-shell overlays toggle
bind = , XF86AudioLowerVolume, exec, UwU-shell controls stepVolume -5
```

For a Lua configuration, the equivalent examples are:

```lua
hl.bind("SUPER + W", hl.dsp.exec_cmd("UwU-shell workspaces toggle"))
hl.bind("SUPER + 2", hl.dsp.exec_cmd("UwU-shell workspaces switchTo 2"))
hl.bind("SUPER + comma", hl.dsp.exec_cmd("UwU-shell settings openPage appearance"))
hl.bind("SUPER + SHIFT + H", hl.dsp.exec_cmd("UwU-shell appearance toggleEdgeHover"))
hl.bind("SUPER + SHIFT + F11", hl.dsp.exec_cmd("UwU-shell overlays toggle"))
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("UwU-shell controls stepVolume -5"))
```

`UwU-shell` uses the configuration next to its `scripts/` directory by
default. Pass `-p` to select an instance running a different configuration.
Panel targets and `overlays` use `toggle` by default.

```sh
UwU-shell -p /path/to/quickshell-source overlays toggle
UwU-shell controls stepVolume -5
```

## Desktop notifications

```sh
notify-send "center atas"
```

The island appears at the top center of the focused display and is up to 680
logical pixels wide. When multiple notifications are active, the newest card
sits in front and up to two cards peek out underneath. New cards slide and fade
into position without restarting an entrance already in progress. An expiring
front card lifts away as its successor moves forward. If several cards expire
together, the visible layers close as a single stack. Use the notification
count to expand the stack and dismiss or act on an individual alert. UwU Shell needs
the `org.freedesktop.Notifications` session D-Bus name. Stop any other
notification daemon that owns the name, such as Dunst, Mako or SwayNotificationCenter,
before running this shell as the notification daemon. Notification history is
kept for the current shell session. Do Not Disturb, per-app controls and sounds
are in **Settings → Notifications**.

## User profile and device specifications

In **Settings → System**, select **Choose photo**, drag the image to adjust its
framing in the circular preview, and select **Save photo**. The avatar is
displayed in a circle. The square crop is saved as
`user-assets/profile-photo.png` under the shell configuration directory.
**Remove photo** removes the saved copy and returns to the account initials.
The profile name comes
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
