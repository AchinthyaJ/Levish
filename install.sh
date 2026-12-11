#!/usr/bin/env bash
# =============================================================
# Levish — installer
# Supports Arch Linux (and derivatives) and Ubuntu / Debian.
# Works both from a local git clone and standalone (`curl ... | bash`):
#   1. Installs system dependencies + Quickshell (noctalia-qs / quickshell)
#   2. Installs Levish to ~/.local/share/levish (preserving existing config/*.json)
#      or keeps it in place with --in-place
#   3. Creates CLI commands in ~/.local/bin (levish, levish-stop, levish-reload, levish-ipc)
#   4. Wires Hyprland autostart + keybinds safely (unless --no-hypr)
#   5. Runs the test suite
# =============================================================
set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

REPO_URL="${LEVISH_REPO_URL:-https://github.com/AchinthyaJ/Levish.git}"
NOCTALIA_QS_REPO="${LEVISH_QS_REPO_URL:-https://github.com/noctalia-dev/noctalia-qs.git}"
DEFAULT_INSTALL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/levish"
BIN_DIR="${HOME}/.local/bin"

IN_PLACE=0
NO_HYPR=0
NO_START=0
SKIP_QS=0
INSTALL_DIR="$DEFAULT_INSTALL_DIR"

for arg in "$@"; do
    case "$arg" in
        --in-place) IN_PLACE=1 ;;
        --no-hypr)  NO_HYPR=1 ;;
        --no-start) NO_START=1 ;;
        --skip-qs)  SKIP_QS=1 ;;
        -h|--help)
            cat <<EOF
Usage: install.sh [OPTIONS]
  --in-place   Configure from the current checkout without copying to ~/.local/share/levish
  --no-hypr    Do not modify ~/.config/hypr
  --no-start   Do not start/restart Levish after installation
  --skip-qs    Skip automatic Quickshell (qs) installation/build on Ubuntu/Debian
EOF
            exit 0
            ;;
        *)
            echo -e "${RED}Unknown option: $arg${NC}" >&2
            exit 1
            ;;
    esac
done

SOURCE_PATH="${BASH_SOURCE[0]:-}"
SCRIPT_DIR=""
if [ -n "$SOURCE_PATH" ] && [ -e "$SOURCE_PATH" ]; then
    SCRIPT_DIR="$(cd "$(dirname "$SOURCE_PATH")" && pwd)"
fi

echo -e "${BLUE}━━━ Levish installer ━━━${NC}"

run_tty() {
    if [ -r /dev/tty ]; then
        "$@" < /dev/tty
    else
        "$@"
    fi
}

DISTRO_ID=""
DISTRO_LIKE=""
if [ -r /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    DISTRO_ID="${ID:-}"
    DISTRO_LIKE="${ID_LIKE:-}"
fi

PKG_FAMILY=""
if command -v pacman &>/dev/null; then
    PKG_FAMILY="arch"
elif command -v apt-get &>/dev/null && [[ " ${DISTRO_ID} ${DISTRO_LIKE} " =~ [[:space:]](ubuntu|debian)[[:space:]] ]]; then
    PKG_FAMILY="apt"
else
    echo -e "${RED}Unsupported distribution (${DISTRO_ID:-unknown}).${NC}"
    echo "This installer supports Arch-based distributions (pacman) and Ubuntu/Debian (apt-get)."
    echo "On other distributions, install the packages listed in README.md → Requirements by hand."
    exit 1
fi

install_arch() {
    # Official repositories. Names are the Arch packages Levish was built and tested against.
    local official_packages=(
        git               # fetching updates when run via curl | bash
        hyprland          # compositor, hyprctl
        hyprpaper         # wallpaper
        hyprlock          # lock screen
        hypridle          # idle locking (optional, used only when auto-lock is on)
        hyprsunset        # night light
        python            # backend
        python-psutil     # CPU, memory and temperature metrics
        python-dbus       # Bluetooth (BlueZ over D-Bus)
        python-gobject    # Bluetooth event loop
        networkmanager    # nmcli: Wi-Fi
        bluez             # Bluetooth stack
        bluez-utils       # bluetoothctl
        pipewire          # audio + pw-play reminder sounds
        libpulse          # pactl (volume and mute)
        brightnessctl     # display brightness
        playerctl         # media controls (MPRIS)
        wl-clipboard      # wl-copy / wl-paste for clipboard history
    )

    # AUR. noctalia-qs provides the `qs` command that runs the Quickshell UI.
    local aur_packages=(noctalia-qs)

    local aur_helper=""
    if command -v yay &>/dev/null; then
        aur_helper="yay"
    elif command -v paru &>/dev/null; then
        aur_helper="paru"
    fi

    # ── 1. Official packages ────────────────────────────────────────
    echo -e "\n${YELLOW}[1/6] Official packages${NC}"
    local missing=()
    for pkg in "${official_packages[@]}"; do
        pacman -Qi "$pkg" &>/dev/null || missing+=("$pkg")
    done
    if [ ${#missing[@]} -gt 0 ]; then
        echo "Installing: ${missing[*]}"
        run_tty sudo pacman -S --needed "${missing[@]}"
    else
        echo -e "${GREEN}✓ All official packages are installed.${NC}"
    fi

    # ── 2. AUR packages ─────────────────────────────────────────────
    echo -e "\n${YELLOW}[2/6] AUR packages${NC}"
    local missing_aur=()
    for pkg in "${aur_packages[@]}"; do
        pacman -Qi "$pkg" &>/dev/null || missing_aur+=("$pkg")
    done
    if [ ${#missing_aur[@]} -eq 0 ]; then
        echo -e "${GREEN}✓ All AUR packages are installed.${NC}"
    elif [ -n "$aur_helper" ]; then
        echo "Installing with $aur_helper: ${missing_aur[*]}"
        run_tty "$aur_helper" -S --needed "${missing_aur[@]}"
    else
        echo -e "${RED}Missing AUR package(s): ${missing_aur[*]}${NC}"
        echo "Install an AUR helper (yay or paru), or build the package(s) by hand, then run this installer again."
        exit 1
    fi
}

apt_pkg_installed() {
    dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed"
}

apt_pkg_available() {
    apt-cache show "$1" &>/dev/null
}

build_noctalia_qs_ubuntu() {
    echo "Building noctalia-qs from source ($NOCTALIA_QS_REPO)..."
    local build_candidates=(
        g++
        cmake
        ninja-build
        pkg-config
        pkgconf
        qt6-base-dev
        qt6-base-private-dev
        qt6-declarative-dev
        qt6-declarative-private-dev
        qt6-wayland
        qt6-wayland-dev
        qt6-wayland-private-dev
        qt6-shadertools-dev
        qt6-shadertools
        qt6-svg-dev
        libqt6waylandclient6
        wayland-protocols
        libwayland-dev
        libpipewire-0.3-dev
        libdbus-1-dev
        libxkbcommon-dev
        libdrm-dev
        libgbm-dev
        libpam0g-dev
        libglib2.0-dev
        libpolkit-agent-1-dev
        libpolkit-gobject-1-dev
        libjemalloc-dev
        libcli11-dev
        libcpptrace-dev
        spirv-tools
    )
    local to_install=()
    for pkg in "${build_candidates[@]}"; do
        if ! apt_pkg_installed "$pkg" && apt_pkg_available "$pkg"; then
            to_install+=("$pkg")
        fi
    done
    if [ ${#to_install[@]} -gt 0 ]; then
        echo "Installing build dependencies: ${to_install[*]}"
        run_tty sudo apt-get install -y "${to_install[@]}"
    fi

    _LEVISH_BUILD_TMP="$(mktemp -d)"
    trap 'rm -rf "${_LEVISH_BUILD_TMP:-}"' RETURN
    git clone --depth 1 "$NOCTALIA_QS_REPO" "$_LEVISH_BUILD_TMP/noctalia-qs"
    cmake -B "$_LEVISH_BUILD_TMP/build" -S "$_LEVISH_BUILD_TMP/noctalia-qs" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr/local \
        -DDISTRIBUTOR="Ubuntu"
    cmake --build "$_LEVISH_BUILD_TMP/build"
    run_tty sudo cmake --install "$_LEVISH_BUILD_TMP/build"
}

install_ubuntu() {
    # ── 1. Ubuntu / Debian APT packages ─────────────────────────────
    echo -e "\n${YELLOW}[1/6] Ubuntu / Debian packages${NC}"
    local core_packages=(
        git
        python3
        python3-psutil
        python3-dbus
        python3-gi
        network-manager
        bluez
        pipewire
        pipewire-pulse
        pipewire-bin
        pulseaudio-utils
        wireplumber
        brightnessctl
        playerctl
        wl-clipboard
        power-profiles-daemon
    )
    local recommended_packages=(
        fonts-jetbrains-mono
        sound-theme-freedesktop
        imagemagick
    )
    local hypr_packages=(
        hyprland
        hyprpaper
        hyprlock
        hypridle
        hyprsunset
    )

    local apt_updated=0
    ensure_apt_updated() {
        if [ "$apt_updated" -eq 0 ]; then
            run_tty sudo apt-get update
            apt_updated=1
        fi
    }

    local missing_core=()
    for pkg in "${core_packages[@]}"; do
        apt_pkg_installed "$pkg" || missing_core+=("$pkg")
    done

    # Check if we need apt-cache metadata for optional/hypr packages
    if [ ${#missing_core[@]} -gt 0 ] || ! command -v Hyprland &>/dev/null; then
        ensure_apt_updated
    fi

    local missing_apt=("${missing_core[@]}")
    for pkg in "${recommended_packages[@]}"; do
        if ! apt_pkg_installed "$pkg" && apt_pkg_available "$pkg"; then
            missing_apt+=("$pkg")
        fi
    done

    local missing_hypr_apt=()
    for pkg in "${hypr_packages[@]}"; do
        if ! command -v "$pkg" &>/dev/null && ! ([ "$pkg" = "hyprland" ] && command -v Hyprland &>/dev/null); then
            if apt_pkg_available "$pkg"; then
                missing_apt+=("$pkg")
            else
                missing_hypr_apt+=("$pkg")
            fi
        fi
    done

    if [ ${#missing_apt[@]} -gt 0 ]; then
        echo "Installing via apt: ${missing_apt[*]}"
        ensure_apt_updated
        run_tty sudo apt-get install -y "${missing_apt[@]}"
    else
        echo -e "${GREEN}✓ All available apt packages are installed.${NC}"
    fi

    if ! command -v Hyprland &>/dev/null && ! command -v hyprland &>/dev/null; then
        echo -e "${RED}Hyprland is not installed and was not found in your configured apt repositories.${NC}"
        echo "  • On Ubuntu 25.10 / 26.04+: enable the 'universe' repository and run: sudo apt install hyprland"
        echo "  • On Ubuntu 24.04 LTS: install Hyprland via a Hyprland PPA, Nix, or build from source, then re-run ./install.sh"
        echo "  • To install Levish files without Hyprland checks, pass --no-hypr (not recommended for runtime)."
        exit 1
    fi

    if [ ${#missing_hypr_apt[@]} -gt 0 ]; then
        echo -e "${YELLOW}Note: Optional Hyprland tools not found in apt: ${missing_hypr_apt[*]}${NC}"
        echo "  Levish will still run; install them from a PPA/source if you need hyprlock/hypridle/hyprsunset."
    fi

    # ── 2. Quickshell (`qs`) ────────────────────────────────────────
    echo -e "\n${YELLOW}[2/6] Quickshell (qs)${NC}"
    if command -v qs &>/dev/null; then
        echo -e "${GREEN}✓ Quickshell is installed: $(command -v qs)${NC}"
    elif [ "$SKIP_QS" -eq 1 ]; then
        echo -e "${YELLOW}Skipped Quickshell installation (--skip-qs). Make sure 'qs' is on PATH before launching Levish.${NC}"
    elif apt_pkg_available quickshell; then
        echo "Installing quickshell via apt..."
        ensure_apt_updated
        run_tty sudo apt-get install -y quickshell
        echo -e "${GREEN}✓ Installed quickshell.${NC}"
    else
        local do_build="y"
        if [ -r /dev/tty ]; then
            echo "Quickshell ('qs') is not packaged in your configured apt repositories."
            echo "Options: build noctalia-qs from source now, or install via ppa:avengemedia/danklinux / Nix."
            read -r -p "Build and install noctalia-qs from source now? [Y/n] " do_build < /dev/tty || do_build="y"
        fi
        case "${do_build:-y}" in
            [nN]|[nN][oO])
                echo -e "${RED}Quickshell ('qs') is required to run Levish.${NC}"
                echo "Install it via ppa:avengemedia/danklinux, Nix (nixpkgs.quickshell), or build noctalia-qs from source, then re-run install.sh."
                exit 1
                ;;
            *)
                ensure_apt_updated
                if ! build_noctalia_qs_ubuntu; then
                    echo -e "${RED}Failed to build noctalia-qs from source.${NC}"
                    echo "You can also install Quickshell via ppa:avengemedia/danklinux or Nix (nixpkgs.quickshell), then re-run install.sh."
                    exit 1
                fi
                echo -e "${GREEN}✓ Built and installed noctalia-qs to /usr/local/bin/qs.${NC}"
                ;;
        esac
    fi
}

if [ "$PKG_FAMILY" = "arch" ]; then
    install_arch
else
    install_ubuntu
fi

# ── 3. Install / sync Levish files ──────────────────────────────
echo -e "\n${YELLOW}[3/6] Installing Levish files${NC}"
if [ "$IN_PLACE" -eq 1 ] && [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/quickshell/shell.qml" ]; then
    INSTALL_DIR="$SCRIPT_DIR"
    echo -e "${GREEN}✓ Using in-place checkout: $INSTALL_DIR${NC}"
elif [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/quickshell/shell.qml" ]; then
    if [ "$SCRIPT_DIR" != "$INSTALL_DIR" ]; then
        BACKUP_DIR=""
        if [ -d "$INSTALL_DIR/config" ]; then
            BACKUP_DIR="$(mktemp -d)"
            for cfg in config.json pinned-apps.json; do
                [ -f "$INSTALL_DIR/config/$cfg" ] && cp "$INSTALL_DIR/config/$cfg" "$BACKUP_DIR/$cfg"
            done
        fi
        mkdir -p "$INSTALL_DIR"
        for item in backend config docs quickshell scripts tests CHANGELOG.md LICENSE README.md VERSION install.sh; do
            if [ -e "$SCRIPT_DIR/$item" ]; then
                rm -rf "${INSTALL_DIR:?}/$item"
                cp -a "$SCRIPT_DIR/$item" "$INSTALL_DIR/$item"
            fi
        done
        if [ -n "$BACKUP_DIR" ]; then
            for cfg in config.json pinned-apps.json; do
                [ -f "$BACKUP_DIR/$cfg" ] && cp "$BACKUP_DIR/$cfg" "$INSTALL_DIR/config/$cfg"
            done
            rm -rf "$BACKUP_DIR"
        fi
    fi
    echo -e "${GREEN}✓ Installed to $INSTALL_DIR${NC}"
else
    if [ -d "$INSTALL_DIR/.git" ]; then
        git -C "$INSTALL_DIR" pull --ff-only
        echo -e "${GREEN}✓ Updated existing installation at $INSTALL_DIR${NC}"
    else
        rm -rf "$INSTALL_DIR"
        mkdir -p "$(dirname "$INSTALL_DIR")"
        git clone "$REPO_URL" "$INSTALL_DIR"
        echo -e "${GREEN}✓ Cloned Levish to $INSTALL_DIR${NC}"
    fi
fi

chmod +x "$INSTALL_DIR"/scripts/*.sh "$INSTALL_DIR/install.sh"
mkdir -p /tmp/levish

# ── 4. CLI commands in ~/.local/bin ─────────────────────────────
echo -e "\n${YELLOW}[4/6] Installing CLI commands to $BIN_DIR${NC}"
mkdir -p "$BIN_DIR"
write_wrapper() {
    local name="$1" target="$2"
    cat > "$BIN_DIR/$name" <<EOF
#!/usr/bin/env bash
exec "$target" "\$@"
EOF
    chmod +x "$BIN_DIR/$name"
}
write_wrapper levish        "$INSTALL_DIR/scripts/launch.sh"
write_wrapper levish-stop   "$INSTALL_DIR/scripts/stop.sh"
write_wrapper levish-reload "$INSTALL_DIR/scripts/reload.sh"
write_wrapper levish-ipc    "$INSTALL_DIR/scripts/levish-ipc.sh"
echo -e "${GREEN}✓ Installed commands: levish, levish-stop, levish-reload, levish-ipc${NC}"

# ── 5. Hyprland integration (safe & idempotent) ─────────────────
echo -e "\n${YELLOW}[5/6] Hyprland configuration${NC}"
HYPR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
if [ "$NO_HYPR" -eq 1 ]; then
    echo "Skipped (--no-hypr)."
elif [ -f "$HYPR_DIR/hyprland.lua" ]; then
    mkdir -p "$HYPR_DIR/config"
    if ! grep -qs 'levish/scripts/launch.sh\|Levish/scripts/launch.sh' "$HYPR_DIR"/*.lua "$HYPR_DIR"/config/*.lua 2>/dev/null; then
        AUTOSTART_LINE="hl.on(\"hyprland.start\", function () hl.exec_cmd(\"\\\"$INSTALL_DIR/scripts/launch.sh\\\"\") end)"
    else
        AUTOSTART_LINE="-- (launch.sh is already autostarted elsewhere in ~/.config/hypr)"
    fi

    if [ ! -f "$HYPR_DIR/config/levish.lua" ]; then
        cat > "$HYPR_DIR/config/levish.lua" <<EOF
-- Levish Hyprland integration (generated by install.sh)
$AUTOSTART_LINE

local levish = '"$INSTALL_DIR/scripts/levish-ipc.sh"'
local function lv(fn) return hl.dsp.exec_cmd(levish .. " " .. fn) end

hl.bind("SUPER + Space",         lv("toggleLauncher"))
hl.bind("SUPER + SHIFT + C",     lv("toggleControlCenter"))
hl.bind("SUPER + B",             lv("toggleDock"))
hl.bind("SUPER + Escape",        lv("togglePowerMenu"))
hl.bind("SUPER + SHIFT + S",     lv("toggleSettings"))
hl.bind("XF86MonBrightnessUp",   lv("brightnessUp"))
hl.bind("XF86MonBrightnessDown", lv("brightnessDown"))

hl.window_rule({ match = { title = "^Levish Settings$" }, float = true, center = true, size = { 980, 660 } })

hl.unbind("SUPER + mouse:272")
hl.bind("SUPER + mouse:272", hl.dsp.event("levish_drag_start"), { non_consuming = true })
hl.bind("SUPER + mouse:272", hl.dsp.event("levish_drag_end"), { release = true, non_consuming = true })
hl.bind("SUPER + mouse:272", hl.dsp.window.drag())
EOF
        echo -e "${GREEN}✓ Created $HYPR_DIR/config/levish.lua${NC}"
    else
        echo -e "${GREEN}✓ Preserved existing $HYPR_DIR/config/levish.lua${NC}"
    fi

    if ! grep -qs 'require(["'\'']config\.levish["'\''])' "$HYPR_DIR/hyprland.lua"; then
        cp "$HYPR_DIR/hyprland.lua" "$HYPR_DIR/hyprland.lua.levish.bak"
        printf '\nrequire("config.levish")\n' >> "$HYPR_DIR/hyprland.lua"
        echo -e "${GREEN}✓ Added require(\"config.levish\") to hyprland.lua (backup: hyprland.lua.levish.bak)${NC}"
    else
        echo -e "${GREEN}✓ hyprland.lua already loads config.levish${NC}"
    fi
elif [ -f "$HYPR_DIR/hyprland.conf" ]; then
    if [ ! -f "$HYPR_DIR/levish.conf" ]; then
        cat > "$HYPR_DIR/levish.conf" <<EOF
# Levish Hyprland integration (generated by install.sh)
exec-once = "$INSTALL_DIR/scripts/launch.sh"

bind = SUPER, SPACE, exec, "$INSTALL_DIR/scripts/levish-ipc.sh" toggleLauncher
bind = SUPER SHIFT, C, exec, "$INSTALL_DIR/scripts/levish-ipc.sh" toggleControlCenter
bind = SUPER, B, exec, "$INSTALL_DIR/scripts/levish-ipc.sh" toggleDock
bind = SUPER, ESCAPE, exec, "$INSTALL_DIR/scripts/levish-ipc.sh" togglePowerMenu
bind = SUPER SHIFT, S, exec, "$INSTALL_DIR/scripts/levish-ipc.sh" toggleSettings
bind = , XF86MonBrightnessUp, exec, "$INSTALL_DIR/scripts/levish-ipc.sh" brightnessUp
bind = , XF86MonBrightnessDown, exec, "$INSTALL_DIR/scripts/levish-ipc.sh" brightnessDown

windowrulev2 = float, title:^Levish Settings$
windowrulev2 = center, title:^Levish Settings$
EOF
        echo -e "${GREEN}✓ Created $HYPR_DIR/levish.conf${NC}"
    else
        echo -e "${GREEN}✓ Preserved existing $HYPR_DIR/levish.conf${NC}"
    fi

    if ! grep -qs 'levish\.conf' "$HYPR_DIR/hyprland.conf"; then
        cp "$HYPR_DIR/hyprland.conf" "$HYPR_DIR/hyprland.conf.levish.bak"
        printf '\nsource = %s/levish.conf\n' "$HYPR_DIR" >> "$HYPR_DIR/hyprland.conf"
        echo -e "${GREEN}✓ Sourced levish.conf in hyprland.conf (backup: hyprland.conf.levish.bak)${NC}"
    else
        echo -e "${GREEN}✓ hyprland.conf already sources levish.conf${NC}"
    fi
else
    echo "No ~/.config/hypr/hyprland.lua or hyprland.conf found — see README.md → Start Levish with Hyprland."
fi

# ── 6. Verification ─────────────────────────────────────────────
echo -e "\n${YELLOW}[6/6] Running tests${NC}"
python3 -m unittest discover -s "$INSTALL_DIR/tests" -p "test_*.py"
if command -v node &>/dev/null; then
    node --test "$INSTALL_DIR"/tests/*.test.js
fi

if [ "$NO_START" -eq 0 ] && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v qs &>/dev/null; then
    echo -e "\n${YELLOW}Starting Levish…${NC}"
    "$INSTALL_DIR/scripts/launch.sh"
fi

echo -e "\n${GREEN}━━━ Levish is installed ━━━${NC}"
echo -e "Install directory : ${BLUE}$INSTALL_DIR${NC}"
echo -e "Run / restart     : ${BLUE}levish${NC} (or $INSTALL_DIR/scripts/launch.sh)"
echo -e "Reload UI         : ${BLUE}levish-reload${NC}"
echo -e "Stop              : ${BLUE}levish-stop${NC}"
if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
    echo -e "${YELLOW}Tip: add $BIN_DIR to your PATH (e.g. export PATH=\"\$HOME/.local/bin:\$PATH\") or start a new login session.${NC}"
fi
