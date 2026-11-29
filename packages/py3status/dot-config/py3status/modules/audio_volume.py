"""
Volume da saída padrão (PipeWire/PulseAudio via pactl), sem dependências.

Configuration parameters:
    cache_timeout: intervalo de atualização em segundos (default 5)
    format: formato com volume (default '♪ {percentage}%')
    format_muted: formato quando mudo (default '♪ mudo')
    script: script de controle; recebe up/down/mute/popup (default 'volume')

Format placeholders:
    {percentage} volume em porcentagem

Cliques: esquerdo abre o popup, direito alterna mudo, roda ajusta.
Os cliques são tratados aqui (e não no on_click da config) para não
dependerem do estado de erro do módulo no py3status.
"""

import subprocess


class Py3status:
    cache_timeout = 5
    format = "♪ {percentage}%"
    format_muted = "♪ mudo"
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
            # sem servidor de áudio ainda (ex.: logo após o login): tenta de novo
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
        # desanexado: o popup fica aberto sem travar a barra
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
