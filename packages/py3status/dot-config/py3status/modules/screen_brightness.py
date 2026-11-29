"""
Screen brightness read from /sys/class/backlight, no dependencies.

Configuration parameters:
    cache_timeout: refresh interval in seconds (default 10)
    format: output format (default '☼ {level}%')
    step_command: base command for the mouse wheel; receives 'up' or 'down'
        (default 'brightness')

Format placeholders:
    {level} brightness in percent

Clicks: left opens the popup, wheel adjusts brightness. Handled here (not
in the config on_click) so they do not depend on the module error state.
"""

import subprocess
from pathlib import Path


class Py3status:
    cache_timeout = 10
    format = "☼ {level}%"
    step_command = "brightness"

    def post_config_hook(self):
        devices = sorted(Path("/sys/class/backlight").glob("*"))
        self.device = devices[0] if devices else None

    def _level(self):
        cur = int((self.device / "brightness").read_text())
        top = int((self.device / "max_brightness").read_text())
        return round(cur * 100 / top)

    def screen_brightness(self):
        if self.device is None:
            return {"full_text": "", "cached_until": self.py3.CACHE_FOREVER}
        return {
            "full_text": self.py3.safe_format(self.format, {"level": self._level()}),
            "cached_until": self.py3.time_in(self.cache_timeout),
        }

    def on_click(self, event):
        action = {1: "popup", 4: "up", 5: "down"}.get(event["button"])
        if action:
            # detached: the popup stays open without blocking the bar
            subprocess.Popen(
                [self.step_command, action],
                start_new_session=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
