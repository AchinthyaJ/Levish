# Installation guide

This is the step-by-step, by-hand version of [`install.sh`](../install.sh) for the two distribution
families Levish supports: **Arch-based** (Arch Linux, CachyOS, EndeavourOS, Manjaro, …) and
**Debian-based** (Debian, Ubuntu, Pop!_OS, …). Use it if you want to see exactly what gets installed
before running it, if `install.sh` doesn't recognise your distribution, or if you're scripting your
own setup (dotfiles, a VM image, …).

If you just want it working, the one-line installer does all of this for you — see the
[README → Installation](../README.md#installation) section. `install.sh` runs the same package lists
and commands shown below; it just automates the distro detection, skip-if-already-installed checks,
and Hyprland config wiring.

Everything here assumes you're already on **Hyprland**. Levish is a Quickshell-based desktop shell
for Hyprland specifically; it does not run as a standalone window manager.

---

## Arch-based installations

### 1. Official repository packages

```bash
sudo pacman -S --needed \
    git \
    hyprland \
    hyprpaper \
    hyprlock \
    hypridle \
    hyprsunset \
    python \
    python-psutil \
    python-dbus \
    python-gobject \
    networkmanager \
    bluez \
    bluez-utils \
    pipewire \
    libpulse \
    brightnessctl \
    playerctl \
    wl-clipboard
```

Recommended, but not required to run:

```bash
sudo pacman -S --needed ttf-jetbrains-mono sound-theme-freedesktop imagemagick
```

### 2. Quickshell (`qs`), from the AUR

Levish runs on top of Quickshell's `qs` binary. On Arch, install `noctalia-qs`, which provides it,
using an AUR helper:

```bash
yay -S noctalia-qs
# or
paru -S noctalia-qs
```

If you don't have an AUR helper yet, install one first (e.g. `yay`), or build `noctalia-qs` by hand
from <https://github.com/noctalia-dev/noctalia-qs>.

> **After any Qt update**, Arch's partial-upgrade model can leave `noctalia-qs` linked against an
> older Qt than what's installed, which the shell logs as a warning on startup. Rebuild it:
> `yay -S noctalia-qs` (or `paru -S noctalia-qs`).

### 3. Get Levish and run it

```bash
git clone https://github.com/AchinthyaJ/Levish.git ~/.local/share/levish
cd ~/.local/share/levish
./scripts/launch.sh
```

This starts the shell directly. To get the `levish`, `levish-stop`, `levish-reload`, and
`levish-ipc` CLI commands, and the Hyprland keybinds, continue with
[Wiring up Hyprland by hand](#wiring-up-hyprland-by-hand) below — or just run `./install.sh` from the
clone, which does both automatically and is safe to run even after a manual install (it skips
anything already present).

---

## Debian-based installations (Debian, Ubuntu, Pop!_OS, …)

### 1. Hyprland itself

Hyprland's availability depends on your release:

- **Ubuntu 25.10 / 26.04 and newer**: it's in the `universe` repository.
  ```bash
  sudo add-apt-repository universe
  sudo apt update
  sudo apt install hyprland
  ```
- **Ubuntu 24.04 LTS and older, or plain Debian**: Hyprland is not packaged in the default
  repositories. Install it first via a PPA (e.g. `ppa:cappelikan/ppa` or a Hyprland-focused PPA for
  your release), [Nix](https://nixos.org/download), or by building from source
  (<https://wiki.hyprland.org/Getting-Started/Installation/>), then come back here.

### 2. APT packages

```bash
sudo apt update
sudo apt install \
    git \
    python3 \
    python3-psutil \
    python3-dbus \
    python3-gi \
    network-manager \
    bluez \
    pipewire \
    pipewire-pulse \
    pipewire-bin \
    pulseaudio-utils \
    wireplumber \
    brightnessctl \
    playerctl \
    wl-clipboard \
    power-profiles-daemon
```

`hyprpaper`, `hyprlock`, `hypridle`, and `hyprsunset` are optional companions to Hyprland. Install
whichever are available for your release:

```bash
sudo apt install hyprpaper hyprlock hypridle hyprsunset
```

If any of them aren't packaged yet for your release, Levish still runs without them — it just means
no built-in wallpaper daemon, lock screen, idle locking, or night light respectively, unless you
install those from elsewhere.

Recommended, but not required to run:

```bash
sudo apt install fonts-jetbrains-mono sound-theme-freedesktop imagemagick
```

### 3. Quickshell (`qs`)

Debian/Ubuntu don't carry Quickshell in the default repositories, so pick one:

**Option A — PPA or Nix** (fastest, if available for your release):

```bash
sudo add-apt-repository ppa:avengemedia/danklinux
sudo apt update
sudo apt install quickshell
```

or install `nixpkgs.quickshell` via Nix.

**Option B — build `noctalia-qs` from source** (works everywhere, takes a few minutes):

```bash
sudo apt install \
    g++ cmake ninja-build pkg-config pkgconf \
    qt6-base-dev qt6-base-private-dev \
    qt6-declarative-dev qt6-declarative-private-dev \
    qt6-wayland qt6-wayland-dev qt6-wayland-private-dev \
    qt6-shadertools-dev qt6-shadertools qt6-svg-dev \
    libqt6waylandclient6 wayland-protocols libwayland-dev \
    libpipewire-0.3-dev libdbus-1-dev libxkbcommon-dev \
    libdrm-dev libgbm-dev libpam0g-dev libglib2.0-dev \
    libpolkit-agent-1-dev libpolkit-gobject-1-dev \
    libjemalloc-dev libcli11-dev libcpptrace-dev spirv-tools

git clone --depth 1 https://github.com/noctalia-dev/noctalia-qs.git /tmp/noctalia-qs
cmake -B /tmp/noctalia-qs-build -S /tmp/noctalia-qs -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr/local \
    -DDISTRIBUTOR="Ubuntu"
cmake --build /tmp/noctalia-qs-build
sudo cmake --install /tmp/noctalia-qs-build
rm -rf /tmp/noctalia-qs /tmp/noctalia-qs-build
```

This installs `qs` to `/usr/local/bin/qs`. Not every package listed above is available on every
Debian/Ubuntu release — `apt install` will simply skip any it doesn't recognise; the build still
works as long as the core Qt6/Wayland/PipeWire dev packages resolve.

### 4. Get Levish and run it

```bash
git clone https://github.com/AchinthyaJ/Levish.git ~/.local/share/levish
cd ~/.local/share/levish
./scripts/launch.sh
```

As on Arch, run `./install.sh` from the clone afterwards (or instead of this step) to also get the
CLI commands and Hyprland keybinds wired up automatically — see below.

---

## Wiring up Hyprland by hand

`install.sh` does the following for you, safely (it backs up any file it edits with a `.levish.bak`
suffix and never overwrites an existing `levish.conf`/`levish.lua`). Only do this manually if you're
not running `install.sh` at all.

**If you use Hyprland's Lua config** (`~/.config/hypr/hyprland.lua`, Hyprland 0.57+), create
`~/.config/hypr/config/levish.lua`:

```lua
hl.on("hyprland.start", function () hl.exec_cmd("\"/path/to/levish/scripts/launch.sh\"") end)

local levish = '"/path/to/levish/scripts/levish-ipc.sh"'
local function lv(fn) return hl.dsp.exec_cmd(levish .. " " .. fn) end

hl.bind("SUPER + Space",         lv("toggleLauncher"))
hl.bind("SUPER + SHIFT + C",     lv("toggleControlCenter"))
hl.bind("SUPER + B",             lv("toggleDock"))
hl.bind("SUPER + Escape",        lv("togglePowerMenu"))
hl.bind("SUPER + SHIFT + S",     lv("toggleSettings"))
hl.bind("XF86MonBrightnessUp",   lv("brightnessUp"))
hl.bind("XF86MonBrightnessDown", lv("brightnessDown"))

hl.window_rule({ match = { title = "^Levish Settings$" }, float = true, center = true, size = { 980, 660 } })
```

Then add `require("config.levish")` at the end of `~/.config/hypr/hyprland.lua`.

**If you use the classic Hyprland config** (`~/.config/hypr/hyprland.conf`), create
`~/.config/hypr/levish.conf`:

```ini
exec-once = "/path/to/levish/scripts/launch.sh"

bind = SUPER, SPACE, exec, "/path/to/levish/scripts/levish-ipc.sh" toggleLauncher
bind = SUPER SHIFT, C, exec, "/path/to/levish/scripts/levish-ipc.sh" toggleControlCenter
bind = SUPER, B, exec, "/path/to/levish/scripts/levish-ipc.sh" toggleDock
bind = SUPER, ESCAPE, exec, "/path/to/levish/scripts/levish-ipc.sh" togglePowerMenu
bind = SUPER SHIFT, S, exec, "/path/to/levish/scripts/levish-ipc.sh" toggleSettings
bind = , XF86MonBrightnessUp, exec, "/path/to/levish/scripts/levish-ipc.sh" brightnessUp
bind = , XF86MonBrightnessDown, exec, "/path/to/levish/scripts/levish-ipc.sh" brightnessDown

windowrulev2 = float, title:^Levish Settings$
windowrulev2 = center, title:^Levish Settings$
```

Then add `source = ~/.config/hypr/levish.conf` at the end of `~/.config/hypr/hyprland.conf`.

In both cases, replace `/path/to/levish` with wherever you cloned the repository (e.g.
`~/.local/share/levish` to match where `install.sh` would have put it).

For the drag-to-move gesture and other optional CLI commands (`levish`, `levish-stop`,
`levish-reload`, `levish-ipc`), see the relevant steps in [`install.sh`](../install.sh) — they're
just small wrapper scripts in `~/.local/bin` pointing at `scripts/*.sh`.

---

## Verifying the install

From inside the cloned repository:

```bash
python3 -m unittest discover -s tests -p "test_*.py"
node --test tests/*.test.js   # optional, needs Node.js
```

Then start Levish from inside a running Hyprland session: `./scripts/launch.sh` (or `levish`, if you
wired up the CLI commands).

See [README.md → Troubleshooting](../README.md#troubleshooting) for common startup issues.
