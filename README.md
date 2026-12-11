# Levish

**Levish** is a desktop shell for [Hyprland](https://hyprland.org) on Wayland. It is one coordinated set of panels rather than a pile of separate widgets: a floating top bar, an application dock, a launcher, a control center, a performance panel, notifications, an on-screen display, wallpaper management, a lock screen and a settings app. It is written in QML for [Quickshell](https://quickshell.org) (the `qs` command), with a Python backend for system state.

Version **1.0.0**. See [CHANGELOG.md](CHANGELOG.md) for what is in this release.

---

## Features

| Area | What you get |
|---|---|
| **Liquid Glass & Motion** | Switchable **Liquid Glass** and **Classic** surface styles. Liquid Glass pairs GLSL specular rim highlights (`glass.frag`) and refractive slider lenses (`liquid_lens.frag`) with spring-physics bounce and subtle whitish hover glows on buttons and cards (honouring reduced-motion settings). |
| **Top bar** | Floating islands or unified bar: system performance (CPU, memory, GPU, temperature), workspace dots with real-window & title drag-to-workspace, centered Live Bar, clock with optional date and seconds, and status indicators for network, Bluetooth, audio, brightness and battery. System tray icons with menus drawn in the Levish style. |
| **Live Bar** | Centered morphing pill & expandable overlay anchored to the focused app: per-app PipeWire volume capsule slider, MPRIS media player with seek bar and marquee title, per-app usage timer & Pomodoro ring, natural-language per-app reminders (`in 20 min stretch`, `on return`) with sound + shaking bell, and inline notification action buttons. |
| **Performance panel** | CPU, memory, GPU, storage, and network upload and download, with a network graph. Opens from the bar or with a keybind. |
| **Control center** | Quick-settings tiles (Wi-Fi scan/connect, Bluetooth pairing/devices, Night Light, Do Not Disturb), refractive volume and brightness sliders, instant power-profile switcher (`Saver` / `Balanced` / `Performance`), media controls, and Lock, Sleep, Restart and Power actions. |
| **Workspaces** | Interactive carousel overlay (`SUPER + Tab`) with live window layout previews, quick switching, and a new-workspace card. |
| **Power menu** | Lock, Suspend, Restart, Shutdown, Logout. |
| **Dock** | Pinned and running applications, running indicators, and optional auto-hide that reveals when the pointer reaches the bottom edge. Drag pinned apps to reorder them. Right-click an app for its own actions (such as New Window or New Private Window), Quit, and Keep or Remove in dock. |
| **Launcher** | Grid or list view with category chips. Searches installed desktop applications and recent apps. Pinning is kept in `config/pinned-apps.json`. |
| **Notifications** | Popups at a chosen screen corner with actions, expiry and hover-to-pause, plus a do-not-disturb switch and a history of the last 100 notifications. |
| **On-screen display** | Volume, mute, brightness and keyboard-layout changes, shown briefly. |
| **Wallpaper** | Applies images through hyprpaper, scans chosen folders, optional automatic rotation, and fit modes (cover, contain, stretch, tile). |
| **Clipboard history** | Opt-in. Text only, kept in memory, cleared when the shell restarts. Pin items, delete them, and copy them back. |
| **Night light and caffeine** | Night light through hyprsunset with a colour temperature setting. Caffeine keeps the screen from idling. |
| **Lock screen** | hyprlock with a generated Levish look (four layouts) and optional Liquid Glass status widgets (battery, media, network, weather). Authentication is hyprlock's own PAM. Optional auto-lock after idle and lock before sleep. |
| **Settings** | A separate settings window with an overview, a page per area, and a search that reaches individual settings. Keyboard navigation through the sidebar and results. Read-only views of Hyprland keybinds and monitors. |

Everything is configurable in Settings, and the settings are stored in one file (see [docs/CONFIGURATION.md](docs/CONFIGURATION.md)).

---

## Screenshots

**Liquid Glass — Performance panel, Control Center & Dock**

![Liquid Glass Performance panel and Control Center](screenshots/glass-perf-cc.png)

**Liquid Glass — Live Bar & Dock**

![Liquid Glass Live Bar](screenshots/glass-live-bar.png)

**Liquid Glass — Application launcher**

![Liquid Glass Application launcher](screenshots/glass-launcher-toggled.png)

**Top bar**

![Top bar](screenshots/top-bar.png)

**Live Bar**

![Live Bar](screenshots/live-bar.png)

**Dock**

![Dock](screenshots/dock.png)

**Performance panel**

![Performance panel](screenshots/performance-panel.png)

**Control center**

![Control center](screenshots/control-center.png)

**Power menu**

![Power menu](screenshots/power-menu.png)

**Application launcher**

![Application launcher](screenshots/launcher.png)

**Notifications**

![Notifications](screenshots/notifications.png)

**On-screen display**

![On-screen display](screenshots/osd.png)

**Lock screen**

![Lock screen](screenshots/lock-screen.png)

**Settings**

![Settings](screenshots/settings.png)

---

## Requirements

Levish was developed on **Arch Linux (CachyOS)** and also supports **Ubuntu / Debian** systems running Hyprland (both Hyprland `< 0.57` Hyprlang configs and `0.57+` Lua configs).

| Component | Package (Arch) | Package (Ubuntu) | Tested with (Arch) |
|---|---|---|---|
| Hyprland | `hyprland` | `hyprland` (25.10+/26.04+ `universe`, or PPA/source on 24.04) | 0.57.2 |
| Quickshell (the `qs` command) | `noctalia-qs` (AUR) | `quickshell` (PPA) or `noctalia-qs` (built from source) | 0.0.12 |
| Wallpaper | `hyprpaper` | `hyprpaper` (optional; shell also renders wallpapers) | 0.8.5 |
| Lock screen | `hyprlock` | `hyprlock` | 0.9.7 |
| Idle locking (optional) | `hypridle` | `hypridle` | 0.1.8 |
| Night light | `hyprsunset` | `hyprsunset` | 0.4.0 |
| Python 3 with psutil, D-Bus and GObject | `python`, `python-psutil`, `python-dbus`, `python-gobject` | `python3`, `python3-psutil`, `python3-dbus`, `python3-gi` | Python 3.14, psutil 7.2, dbus-python 1.5, PyGObject 3.58 |
| Wi-Fi | `networkmanager` (`nmcli`) | `network-manager` (`nmcli`) | 1.58 |
| Bluetooth | `bluez`, `bluez-utils` (`bluetoothctl`) | `bluez` | 5.88 |
| Audio | `pipewire`, `libpulse` (`pactl`) | `pipewire`, `pipewire-pulse`, `pipewire-bin`, `pulseaudio-utils`, `wireplumber` | PipeWire 1.6 |
| Brightness | `brightnessctl` | `brightnessctl` | 0.5.1 |
| Media controls | `playerctl` | `playerctl` | 2.4.1 |
| Clipboard history | `wl-clipboard` (`wl-copy`, `wl-paste`) | `wl-clipboard` | 2.3.0 |
| Power profiles (optional) | `power-profiles-daemon` | `power-profiles-daemon` | — |

Recommended: the **JetBrains Mono** font (`ttf-jetbrains-mono` on Arch, `fonts-jetbrains-mono` on Ubuntu), which is the default font family, plus `sound-theme-freedesktop` and `imagemagick` (for wallpaper accent extraction).

The official `quickshell` package also provides `qs`. On Arch, the installer uses `noctalia-qs`; on Ubuntu, it uses `quickshell` if available via `apt` (e.g. `ppa:avengemedia/danklinux`) or builds `noctalia-qs` from source.

---

## Installation

### Option 1: one-line install (Arch, CachyOS, EndeavourOS, Manjaro, Ubuntu, Debian)

```bash
curl -fsSL https://raw.githubusercontent.com/AchinthyaJ/Levish/main/install.sh | bash
```

Or from a cloned repository:

```bash
git clone https://github.com/AchinthyaJ/Levish.git && cd Levish && ./install.sh
```

The installer:
1. Installs required system packages (`pacman` + `yay`/`paru` on Arch; `apt` on Ubuntu/Debian, and builds `noctalia-qs` from source if `qs` is not already installed or available via `apt`).
2. Installs Levish to `~/.local/share/levish` (preserving any existing `config/*.json` files).
3. Installs `levish`, `levish-stop`, `levish-reload`, and `levish-ipc` wrappers in `~/.local/bin`.
4. Wires Hyprland autostart, keybinds, and drag hooks (`~/.config/hypr/config/levish.lua` or `~/.config/hypr/levish.conf`) safely with a `.levish.bak` backup if not already configured (pass `--no-hypr` to skip, `--in-place` to run directly from your clone, or `--skip-qs` to manage `qs` yourself on Ubuntu).
5. Runs the Python and JS test suites and starts Levish if you're inside a Hyprland session.

Make sure `~/.local/bin` is on your `PATH` (or run `~/.local/share/levish/scripts/launch.sh`).

> **Ubuntu notes:**
> - **Ubuntu 25.10 / 26.04+**: `hyprland` is available in `universe` (`sudo add-apt-repository universe`).
> - **Ubuntu 24.04 LTS**: `hyprland` is not in the default `noble` apt repositories — install Hyprland first (via a PPA, Nix, or source build), then run `./install.sh`.
> - **Quickshell (`qs`)**: You can install `quickshell` beforehand via `ppa:avengemedia/danklinux` or Nix, or let `./install.sh` build `noctalia-qs` from source into `/usr/local/bin/qs`.

### Option 2: by hand

Install the packages in [Requirements](#requirements), then clone the repository and run `./scripts/launch.sh`.
For the exact, copy-pasteable commands per distribution (including building Quickshell from source
on Debian/Ubuntu and wiring up Hyprland keybinds without the installer), see
[docs/INSTALLATION.md](docs/INSTALLATION.md).

### After a Qt update

If the shell logs `noctalia-qs was built against Qt … but the system has updated`, rebuild it:

```bash
yay -S noctalia-qs    # or: paru -S noctalia-qs
```

---

## Start Levish with Hyprland

Add this to your Hyprland config so Levish starts with your session.

**Hyprland Lua config** (`~/.config/hypr/hyprland.lua` and the files it requires):

```lua
hl.on("hyprland.start", function ()
    hl.exec_cmd("/path/to/Levish/scripts/launch.sh")
end)
```

**`hyprland.conf`** (older Hyprland versions):

```ini
exec-once = /path/to/Levish/scripts/launch.sh
```

---

## Keybinds

Levish does not register keys itself. Your Hyprland config binds each key to a function in the running shell through `scripts/levish-ipc.sh`. The examples below use the same bindings as a working Levish setup.

**Hyprland Lua:**

```lua
local levish = '"/path/to/Levish/scripts/levish-ipc.sh"'
local function lv(fn) return hl.dsp.exec_cmd(levish .. " " .. fn) end

hl.bind("SUPER + Space",         lv("toggleLauncher"))
hl.bind("SUPER + SHIFT + C",     lv("toggleControlCenter"))
hl.bind("SUPER + SHIFT + P",     lv("togglePerformance"))
hl.bind("SUPER + B",             lv("toggleDock"))
hl.bind("SUPER + Escape",        lv("togglePowerMenu"))
hl.bind("SUPER + SHIFT + S",     lv("toggleSettings"))
hl.bind("SUPER + Tab",           lv("toggleWorkspaceOverlay"))
hl.bind("SUPER + mouse_down",    lv("workspaceNext"))
hl.bind("SUPER + mouse_up",      lv("workspacePrev"))
hl.bind("SUPER + Super_L",       lv("closeWorkspaceOverlay"), { flags = "r" })
hl.bind("XF86MonBrightnessUp",   lv("brightnessUp"))
hl.bind("XF86MonBrightnessDown", lv("brightnessDown"))

-- The Settings window is a normal window; float and center it.
hl.window_rule({ match = { title = "^Levish Settings$" }, float = true, center = true, size = { 980, 660 } })
```

**`hyprland.conf` (older Hyprland versions):**

```ini
bind = SUPER, SPACE, exec, /path/to/Levish/scripts/levish-ipc.sh toggleLauncher
bind = SUPER SHIFT, C, exec, /path/to/Levish/scripts/levish-ipc.sh toggleControlCenter
bind = SUPER SHIFT, P, exec, /path/to/Levish/scripts/levish-ipc.sh togglePerformance
bind = SUPER, B, exec, /path/to/Levish/scripts/levish-ipc.sh toggleDock
bind = SUPER, ESCAPE, exec, /path/to/Levish/scripts/levish-ipc.sh togglePowerMenu
bind = SUPER SHIFT, S, exec, /path/to/Levish/scripts/levish-ipc.sh toggleSettings
bind = SUPER, TAB, exec, /path/to/Levish/scripts/levish-ipc.sh toggleWorkspaceOverlay
bind = SUPER, mouse_down, exec, /path/to/Levish/scripts/levish-ipc.sh workspaceNext
bind = SUPER, mouse_up, exec, /path/to/Levish/scripts/levish-ipc.sh workspacePrev
bindr = SUPER, Super_L, exec, /path/to/Levish/scripts/levish-ipc.sh closeWorkspaceOverlay
bind = , XF86MonBrightnessUp, exec, /path/to/Levish/scripts/levish-ipc.sh brightnessUp
bind = , XF86MonBrightnessDown, exec, /path/to/Levish/scripts/levish-ipc.sh brightnessDown
windowrulev2 = float, title:^Levish Settings$
windowrulev2 = center, title:^Levish Settings$
```

| Function | Does |
|---|---|
| `toggleLauncher` | Opens or closes the application launcher |
| `toggleControlCenter` | Opens or closes the control center |
| `toggleIsland` | Opens or closes the Live Bar overlay |
| `togglePerformance` | Opens or closes the performance panel |
| `togglePowerMenu` | Opens or closes the power menu |
| `toggleSettings` | Opens or closes Levish Settings |
| `toggleWorkspaceOverlay` | Opens or closes the workspace overview overlay |
| `openWorkspaceOverlay` / `closeWorkspaceOverlay` | Explicitly opens or closes the workspace overview overlay |
| `workspaceNext` / `workspacePrev` | Switches to the next or previous workspace and shows the workspace overlay |
| `toggleDock` | Shows or hides the dock (saved to the config) |
| `brightnessUp` / `brightnessDown` | Raises or lowers the display brightness by 5 % |
| `lock` / `unlock` / `isLocked` | Locks the screen, unlocks it (where possible), or reports the lock state |
| `toggleWallpaperRotate` | Turns automatic wallpaper rotation on or off |
| `wallpaperStatus` | Prints the current wallpaper and its fit mode |

Call any of them directly to test: `scripts/levish-ipc.sh toggleLauncher`.

---

## Running and managing Levish

| Command | Use |
|---|---|
| `scripts/launch.sh` | Start the backend and the shell (stops any running copy first) |
| `scripts/stop.sh` | Stop both |
| `scripts/reload.sh` | Restart only the UI, after you edit QML. The backend keeps running. |
| `scripts/dev.sh` | Run both in the foreground, with backend debug logging and QML errors on the terminal |

Configuration changes take effect without a restart. Edits to QML files need `reload.sh`.

---

## Settings

Open Settings with `toggleSettings` (by default `SUPER + SHIFT + S`). The sidebar lists:

Overview · Appearance · Top Bar · Dock · Application Launcher · Wallpaper · Notifications · On-Screen Display · Clipboard · Keyboard & Shortcuts · Displays · Night Light & Caffeine · Lock & Idle · About Levish

The search box finds pages and individual settings. Use the arrow keys to move through results and Enter to open one. Escape clears the search, or closes the window when the search is empty.

The **Keyboard & Shortcuts** and **Displays** pages are read-only. They show the Hyprland keybinds and monitors that are currently loaded. Changing either is not available yet.

---

## Configuration and data

| What | Where |
|---|---|
| Settings | `config/config.json` (reference: [docs/CONFIGURATION.md](docs/CONFIGURATION.md)) |
| Pinned and recent apps | `config/pinned-apps.json` |
| Runtime state (backend output, control socket, weather cache) | `/tmp/levish/` |
| Generated hyprpaper, hyprlock and hypridle configs | `~/.local/state/levish/` (your `~/.config/hypr` files are never written) |
| Backend log | `/tmp/levish-backend.log` (written by `launch.sh`) |
| Shell log | `/tmp/levish-quickshell.log` (written by `launch.sh` and `reload.sh`) |
| Quickshell's own log | `/run/user/$UID/quickshell/by-id/*/log.log` |

Clipboard history and the notification history are held in memory. Nothing from them is written to disk.

---

## Privacy and network use

- Levish sends nothing to any service by default. It has no telemetry and no update check.
- The **weather** module in the lock screen is off by default. When you turn it on, it requests conditions from `wttr.in` every 20 minutes. The request contains your configured location, or your IP address when no location is set. Turning the module off stops the requests.
- Everything else runs locally: Hyprland's IPC socket, NetworkManager, BlueZ, PipeWire and MPRIS over D-Bus.

---

## Troubleshooting

**Nothing appears.** Read `/tmp/levish-quickshell.log` and `/tmp/levish-backend.log`. Run `scripts/dev.sh` to see QML errors in the terminal.

**Notifications do not show.** Levish owns the `org.freedesktop.Notifications` name. Stop any other notification daemon (`mako`, `dunst`, `swaync`) before you start Levish.

**The shell logs `noctalia-qs was built against Qt …`.** Rebuild `noctalia-qs` (see [After a Qt update](#after-a-qt-update)).

**A new folder does not show up in the shell.** Quickshell only sees folders that exist when the UI starts. Run `scripts/reload.sh` after you create one.

**Brightness keys do nothing.** Check that `scripts/levish-ipc.sh brightnessDown` lowers the brightness. If that works, the problem is the Hyprland bind. If it fails, check that `brightnessctl g` prints a value. On some machines `brightnessctl` needs the `video` group or a udev rule to write to the backlight.

**The dock does not hide or show.** Auto-hide reveals the dock when the pointer reaches the bottom edge, and hides it 600 ms after the pointer leaves. Turn auto-hide off in Settings → Dock to confirm the dock itself works.

**Tray menus.** Levish registers the StatusNotifierItem watcher. Apps that only use the older freedesktop tray protocol do not appear.

---

## Known limitations

- The lock screen calls hyprlock with a Levish-generated config. Only reading the code has confirmed that path. Test it on your machine before you rely on it: press Lock, then unlock with your password.
- The installer supports Arch-based and Ubuntu/Debian-based distributions. On Ubuntu 24.04 LTS, install Hyprland beforehand (PPA, Nix, or source build); on other distributions, install the packages in [Requirements](#requirements) by hand.
- The bar is not per monitor. The dock can be shown on one monitor or on all of them (`dock.monitor`).
- Clipboard history is text only.
- There is no media on-screen display (track changes do not show a popup).
- Keybinds cannot be edited from Levish. Edit your Hyprland config instead.
- The example brightness binds do not set a repeat flag, so holding a key may not keep stepping. Check your Hyprland version's documentation for the repeat option.

---

## Repository layout

```
backend/        Python backend: metrics, battery, Wi-Fi, Bluetooth, audio, MPRIS, brightness,
                power actions, Hyprland IPC, application list
quickshell/     QML shell: shell.qml (entry point), bar/, dock/, launcher/, island/ (Live Bar),
                workspaces/, controls/ (Control Center & glass controls), dashboard/ (performance panel),
                settings/, osd/, notifications/, audio/, clipboard/, wallpaper/, lock/, session/,
                hypr/, common/ (theme store, GLSL glass shaders, spring bounce physics)
config/         config.json (settings) and pinned-apps.json
scripts/        launch, stop, reload, dev, levish-ipc, lock-screen helper scripts
tests/          Python and Node.js unit tests
docs/           Installation guide, configuration reference and the development feature audit
screenshots/    Images used in this README
install.sh      Installer for Arch and Ubuntu/Debian systems
LICENSE         MIT license
VERSION         Release version (kept in step with quickshell/common/Version.js)
```

Run the tests with:

```bash
node --test tests/
python3 -m unittest discover -s tests -p "test_*.py"
```

---

## Documentation

- [CHANGELOG.md](CHANGELOG.md): what changed in each release
- [docs/INSTALLATION.md](docs/INSTALLATION.md): step-by-step manual install for Arch-based and Debian-based systems
- [docs/CONFIGURATION.md](docs/CONFIGURATION.md): every setting, its type, default and range
- [docs/FEATURE_AUDIT.md](docs/FEATURE_AUDIT.md): the development audit and progress log, including what is verified and what is not

---

## License

Levish is released under the [MIT License](LICENSE).
