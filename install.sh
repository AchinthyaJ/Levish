#!/usr/bin/env bash
# =============================================================
# Levish — installer
# Works both from a local git clone and standalone (`curl ... | bash`):
#   1. Installs Arch dependencies + noctalia-qs (AUR)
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
DEFAULT_INSTALL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/levish"
BIN_DIR="${HOME}/.local/bin"

IN_PLACE=0
NO_HYPR=0
NO_START=0
INSTALL_DIR="$DEFAULT_INSTALL_DIR"

for arg in "$@"; do
    case "$arg" in
        --in-place) IN_PLACE=1 ;;
        --no-hypr)  NO_HYPR=1 ;;
        --no-start) NO_START=1 ;;
        -h|--help)
            cat <<EOF
Usage: install.sh [OPTIONS]
  --in-place   Configure from the current checkout without copying to ~/.local/share/levish
  --no-hypr    Do not modify ~/.config/hypr
  --no-start   Do not start/restart Levish after installation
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

if ! command -v pacman &>/dev/null; then
    echo -e "${RED}This installer needs pacman (Arch Linux and derivatives).${NC}"
    echo "On other distributions, install the packages listed in README.md → Requirements by hand."
    exit 1
fi

run_tty() {
    if [ -r /dev/tty ]; then
        "$@" < /dev/tty
    else
        "$@"
    fi
}

# Official repositories. Names are the Arch packages Levish was built and tested against.
OFFICIAL_PACKAGES=(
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
AUR_PACKAGES=(
    noctalia-qs
)

AUR_HELPER=""
if command -v yay &>/dev/null; then
    AUR_HELPER="yay"
elif command -v paru &>/dev/null; then
    AUR_HELPER="paru"
fi

# ── 1. Official packages ────────────────────────────────────────
echo -e "\n${YELLOW}[1/6] Official packages${NC}"
MISSING=()
for pkg in "${OFFICIAL_PACKAGES[@]}"; do
    pacman -Qi "$pkg" &>/dev/null || MISSING+=("$pkg")
done
if [ ${#MISSING[@]} -gt 0 ]; then
    echo "Installing: ${MISSING[*]}"
    run_tty sudo pacman -S --needed "${MISSING[@]}"
else
    echo -e "${GREEN}✓ All official packages are installed.${NC}"
fi

# ── 2. AUR packages ─────────────────────────────────────────────
echo -e "\n${YELLOW}[2/6] AUR packages${NC}"
MISSING_AUR=()
for pkg in "${AUR_PACKAGES[@]}"; do
    pacman -Qi "$pkg" &>/dev/null || MISSING_AUR+=("$pkg")
done
if [ ${#MISSING_AUR[@]} -eq 0 ]; then
    echo -e "${GREEN}✓ All AUR packages are installed.${NC}"
elif [ -n "$AUR_HELPER" ]; then
    echo "Installing with $AUR_HELPER: ${MISSING_AUR[*]}"
    run_tty "$AUR_HELPER" -S --needed "${MISSING_AUR[@]}"
else
    echo -e "${RED}Missing AUR package(s): ${MISSING_AUR[*]}${NC}"
    echo "Install an AUR helper (yay or paru), or build the package(s) by hand, then run this installer again."
    exit 1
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

if [ "$NO_START" -eq 0 ] && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
    echo -e "\n${YELLOW}Starting Levish…${NC}"
    "$INSTALL_DIR/scripts/launch.sh"
fi

echo -e "\n${GREEN}━━━ Levish is installed ━━━${NC}"
echo -e "Install directory : ${BLUE}$INSTALL_DIR${NC}"
echo -e "Run / restart     : ${BLUE}levish${NC} (or $INSTALL_DIR/scripts/launch.sh)"
echo -e "Reload UI         : ${BLUE}levish-reload${NC}"
echo -e "Stop              : ${BLUE}levish-stop${NC}"
