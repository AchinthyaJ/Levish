"""Battery monitor reading /sys/class/power_supply/BAT0 with instant udev events."""
import asyncio
import json
import logging
from pathlib import Path
from typing import Any, Dict, Optional

logger = logging.getLogger(__name__)

STATE_DIR = Path("/tmp/levish")
BATTERY_FILE = STATE_DIR / "battery.json"
BAT_PATH = Path("/sys/class/power_supply/BAT0")
AC_PATH = Path("/sys/class/power_supply/AC")


def _read_sysfs(path: Path) -> Optional[str]:
    try:
        return path.read_text().strip()
    except OSError:
        return None


def _battery_icon(percent: int, charging: bool) -> str:
    if charging:
        suffix = "-charging"
    else:
        suffix = ""

    if percent >= 90:
        base = "battery-full"
    elif percent >= 50:
        base = "battery-good"
    elif percent >= 20:
        base = "battery-low"
    elif percent >= 5:
        base = "battery-caution"
    else:
        base = "battery-empty"

    return base + suffix


class BatteryMonitor:
    """Reads battery state from sysfs and writes /tmp/levish/battery.json."""

    def __init__(self, event_bus=None, interval: float = 5.0) -> None:
        self._bus = event_bus
        self._interval = interval
        self._running = False
        self._task: Optional[asyncio.Task] = None
        self._udev_task: Optional[asyncio.Task] = None
        self._udev_proc: Optional[asyncio.subprocess.Process] = None
        self._has_battery: Optional[bool] = None
        self._last_written: Optional[Dict[str, Any]] = None
        try:
            self._state: Dict[str, Any] = self._read_battery()
        except Exception:
            self._state = {}

    async def start(self) -> None:
        self._running = True
        self._has_battery = BAT_PATH.exists()
        if not self._has_battery:
            logger.info("BatteryMonitor: no battery found at %s", BAT_PATH)
        self._task = asyncio.create_task(self._loop())
        self._udev_task = asyncio.create_task(self._udev_loop())
        logger.info("BatteryMonitor started")

    async def stop(self) -> None:
        self._running = False
        if self._udev_proc and self._udev_proc.returncode is None:
            try:
                self._udev_proc.terminate()
            except ProcessLookupError:
                pass
        for t in (self._task, self._udev_task):
            if t:
                t.cancel()
                try:
                    await t
                except asyncio.CancelledError:
                    pass
        logger.info("BatteryMonitor stopped")

    def get_state(self) -> Dict[str, Any]:
        return dict(self._state)

    async def _loop(self) -> None:
        while self._running:
            try:
                await self._collect()
            except asyncio.CancelledError:
                raise
            except Exception as exc:
                logger.error("BatteryMonitor poll error: %s", exc)
            await asyncio.sleep(self._interval)

    async def _udev_loop(self) -> None:
        """Listen for kernel power_supply udev events so AC plug/unplug updates immediately."""
        while self._running:
            try:
                proc = await asyncio.create_subprocess_exec(
                    "udevadm",
                    "monitor",
                    "--udev",
                    "--subsystem-match=power_supply",
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.DEVNULL,
                )
                self._udev_proc = proc
                assert proc.stdout is not None
                while self._running:
                    line = await proc.stdout.readline()
                    if not line:
                        break
                    text = line.decode(errors="replace")
                    if "power_supply" not in text:
                        continue
                    await asyncio.sleep(0.05)
                    await self._collect()
                    # Follow-up read once ACPI settles BAT0/status after AC/online flips.
                    await asyncio.sleep(0.35)
                    await self._collect()
                await proc.wait()
            except FileNotFoundError:
                logger.debug("udevadm not found; relying on polling interval")
                return
            except asyncio.CancelledError:
                raise
            except Exception as exc:
                logger.debug("BatteryMonitor udev loop error: %s", exc)
            await asyncio.sleep(2.0)

    async def _collect(self) -> None:
        loop = asyncio.get_event_loop()
        state = await loop.run_in_executor(None, self._read_battery)
        self._state = state
        if state == self._last_written:
            return
        STATE_DIR.mkdir(parents=True, exist_ok=True)
        try:
            BATTERY_FILE.write_text(json.dumps(state, indent=2))
            self._last_written = dict(state)
        except OSError as exc:
            logger.error("Failed to write battery.json: %s", exc)
        if self._bus:
            await self._bus.emit("battery_update", state)

    def _read_battery(self) -> Dict[str, Any]:
        if not BAT_PATH.exists():
            # No battery hardware
            return {
                "percent": None,
                "charging": None,
                "status": "Unknown",
                "icon": "battery-missing",
                "has_battery": False,
            }

        percent_str = _read_sysfs(BAT_PATH / "capacity")
        try:
            percent = int(percent_str) if percent_str else 0
        except ValueError:
            percent = 0

        status = _read_sysfs(BAT_PATH / "status") or "Unknown"
        # status values: Charging, Discharging, Full, Not charging, Unknown

        # Check AC adapter: AC/online updates immediately on plug/unplug.
        ac_online_str = _read_sysfs(AC_PATH / "online")
        if ac_online_str is not None:
            ac_online = ac_online_str == "1"
            charging = ac_online and status != "Not charging"
        else:
            charging = status in ("Charging", "Full")

        # Some systems expose energy_full/energy_now instead of capacity
        if percent_str is None:
            energy_full_str = _read_sysfs(BAT_PATH / "energy_full")
            energy_now_str = _read_sysfs(BAT_PATH / "energy_now")
            try:
                if energy_full_str and energy_now_str:
                    ef = int(energy_full_str)
                    en = int(energy_now_str)
                    percent = int((en / ef) * 100) if ef > 0 else 0
            except (ValueError, ZeroDivisionError):
                percent = 0

        icon = _battery_icon(percent, charging)

        return {
            "percent": percent,
            "charging": charging,
            "status": status,
            "icon": icon,
            "has_battery": True,
        }
