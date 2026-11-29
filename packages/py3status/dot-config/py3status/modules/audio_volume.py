"""
Default output volume (PipeWire/PulseAudio via pactl), no dependencies.

Configuration parameters:
    cache_timeout: refresh interval in seconds (default 5)
    format: format with volume (default '♪ {percentage}%')
    format_muted: format when muted (default '♪ muted')
    script: control script; receives up/down/mute/popup (default 'volume')

Format placeholders:
    {percentage} volume in percent

Clicks: left opens the popup, right toggles mute, wheel adjusts.
Clicks are handled here (not in the config on_click) so they do not
depend on the module error state in py3status.
"""

import subprocess


class Py3status:
    cache_timeout = 5
    format = "♪ {percentage}%"
    format_muted = "♪ muted"
    script = "volume"

    def _pactl(self, *args):
        return subprocess.run(
            ["pactl", *args], capture_output=True, text=True, timeout=2
        ).stdout

    def audio_volume(self):
        try:
            vol = self._pactl("get-sink-volume", "@DEFAULT_SINK@")
            pct = int(vol.split("/")[1].strip().rstrip("%"))
            muted = "yes" in self._pactl("get-sink-mute", "@DEFAULT_SINK@")
        except Exception:
            # no audio server yet (e.g. right after login): try again
            return {"full_text": "", "cached_until": self.py3.time_in(2)}

        if muted:
            text, color = self.py3.safe_format(self.format_muted), self.py3.COLOR_BAD
        else:
            text = self.py3.safe_format(self.format, {"percentage": pct})
            color = self.py3.COLOR_DEGRADED if pct > 100 else self.py3.COLOR_GOOD
        return {
            "full_text": text,
            "color": color,
            "cached_until": self.py3.time_in(self.cache_timeout),
        }

    def _run(self, action):
        # detached: the popup stays open without blocking the bar
        subprocess.Popen(
            [self.script, action],
            start_new_session=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    def on_click(self, event):
        action = {1: "popup", 3: "mute", 4: "up", 5: "down"}.get(event["button"])
        if action:
            self._run(action)
