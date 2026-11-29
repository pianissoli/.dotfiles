#!/usr/bin/env python3
"""Renderiza wallpaper/art.txt em PNG com as cores do tema (Catppuccin Mocha).

Uso: python3 render.py [largura altura]   (padrão 1920 1080)
Saída: packages/wallpaper/dot-config/wallpaper
"""
import sys
from pathlib import Path

import cairo
import gi

gi.require_version("Pango", "1.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import Pango, PangoCairo  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
ART = Path(__file__).with_name("art.txt")
OUT = ROOT / "packages/wallpaper/dot-config/wallpaper"

FONT = "JetBrainsMono Nerd Font"
BG = "#1e1e2e"
COLORS = {
    "*": "#f9e2af",  # estrelas
    ".": "#6c7086",  # estrelas fracas
    "/": "#89b4fa", "\\": "#89b4fa",  # montanhas
    "_": "#585b70",  # chão
    "[": "#a6e3a1", "]": "#a6e3a1", "~": "#a6e3a1", "$": "#a6e3a1",  # prompt
}
DEFAULT = "#cdd6f4"
MOON = {"color": "#f9e2af", "rows": range(1, 8), "cols": range(48, 64)}


def hex_rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def markup(text):
    lines = []
    for r, line in enumerate(text.split("\n")):
        out = []
        for c, ch in enumerate(line):
            esc = {"&": "&amp;", "<": "&lt;", ">": "&gt;"}.get(ch, ch)
            in_moon = r in MOON["rows"] and c in MOON["cols"] and ch != " "
            color = MOON["color"] if in_moon else COLORS.get(ch)
            out.append(f'<span foreground="{color}">{esc}</span>' if color else esc)
        lines.append("".join(out))
    return "\n".join(lines)


def main():
    w, h = (int(sys.argv[1]), int(sys.argv[2])) if len(sys.argv) == 3 else (1920, 1080)
    art = ART.read_text().rstrip("\n")
    cols = max(len(line) for line in art.splitlines())

    surface = cairo.ImageSurface(cairo.FORMAT_RGB24, w, h)
    ctx = cairo.Context(surface)
    ctx.set_source_rgb(*hex_rgb(BG))
    ctx.paint()

    layout = PangoCairo.create_layout(ctx)
    layout.set_line_spacing(0.85)  # linhas mais juntas: encostas contínuas
    # fonte dimensionada para a arte ocupar ~70% da largura
    size = 8.0
    while True:
        layout.set_font_description(Pango.FontDescription(f"{FONT} {size + 0.5}"))
        layout.set_markup(markup("M" * cols), -1)
        if layout.get_pixel_size()[0] > w * 0.70:
            break
        size += 0.5
    layout.set_font_description(Pango.FontDescription(f"{FONT} {size}"))
    layout.set_markup(markup(art), -1)

    tw, th = layout.get_pixel_size()
    ctx.move_to((w - tw) / 2, (h - th) / 2)
    ctx.set_source_rgb(*hex_rgb(DEFAULT))
    PangoCairo.show_layout(ctx, layout)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    surface.write_to_png(str(OUT))
    print(f"{OUT}  ({w}x{h}, fonte {size}pt)")


if __name__ == "__main__":
    main()
