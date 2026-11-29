"""
Brilho da tela lido de /sys/class/backlight, sem dependências.

Configuration parameters:
    cache_timeout: intervalo de atualização em segundos (default 10)
    format: formato de saída (default '☼ {level}%')
    step_command: comando base para a roda do mouse; recebe 'up' ou 'down'
        (default 'brightness')

Format placeholders:
    {level} brilho em porcentagem

Clique: roda para cima/baixo ajusta o brilho; outros cliques ficam livres
para o 'on_click' da config (ex.: abrir popup).
"""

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
        button = event["button"]
        if button == 4:
            self.py3.command_run([self.step_command, "up"])
        elif button == 5:
            self.py3.command_run([self.step_command, "down"])
