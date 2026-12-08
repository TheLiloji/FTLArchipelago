#!/usr/bin/env python3
"""Draws the dashboard skins (img/archipelago/dash/<theme>/*.png).

Each PNG can be replaced by hand: the sizes and positions it must keep are in mod/art/dashboard.md.
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "ArchipelagoFTL/img/archipelago/dash"

# Where dashboard.lua draws the pieces (screen pixels, FTL's 1280x720).
X0, X1, TOP, BOT = 140, 1140, 100, 644
BLOCK_X = 836
TAB_TOP, TAB_W, TAB_H, TAB_CAP = 58, 64, 50, 20
CLOSE_W, CLOSE_H = 154, 56
PANEL_ORIGIN, PANEL_SIZE = (140, 56), (1000, 608)

THEMES = {
    "vanilla": dict(body=(30, 28, 46), body_hi=(150, 140, 219), body_lo=(20, 18, 32), edge=(150, 140, 219),
                    tab_off=(50, 46, 78), tab_hover=(66, 60, 104), panel=(20, 20, 29), hexc=(30, 30, 44),
                    close_fill=(150, 140, 219), close_hover=(186, 178, 240)),
    "multiverse": dict(body=(14, 24, 44), body_hi=(120, 170, 255), body_lo=(8, 14, 28), edge=(205, 220, 255),
                       tab_off=(30, 52, 96), tab_hover=(42, 72, 130), panel=(10, 16, 32), hexc=(20, 38, 70),
                       close_fill=(205, 220, 255), close_hover=(235, 242, 255), glow=(40, 140, 255)),
}


def bevel(x0, y0, x1, y1, c):
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c),
            (x0, y0 + c)]


def hexgrid(w, h, bg, line):
    tile = Image.new("RGBA", (w, h), bg + (255,))
    d = ImageDraw.Draw(tile)
    r = 7
    dx, dy = r * math.sqrt(3), r * 1.5
    row, y = 0, 0
    while y < h + r:
        x = dx / 2 if row % 2 else 0
        while x < w + r:
            pts = [(x + r * math.cos(math.radians(60 * k + 30)), y + r * math.sin(math.radians(60 * k + 30)))
                   for k in range(6)]
            d.polygon(pts, outline=line)
            x += dx
        y += dy
        row += 1
    return tile


def glow(T):
    im = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    mask = Image.new("L", im.size, 0)
    md = ImageDraw.Draw(mask)
    md.polygon(bevel(X0 - 6, TOP - 6, X1 + 6, BOT + 6, 20), fill=200)
    md.polygon(bevel(146, TAB_TOP - 4, X1 + 6, TOP + 10, 4), fill=200)
    md.rounded_rectangle([984 - 6, BOT - 36 - 6, 984 + CLOSE_W + 6, BOT - 36 + CLOSE_H + 6], 14, fill=200)
    mask = mask.filter(ImageFilter.GaussianBlur(9))
    im.paste(Image.new("RGBA", im.size, T["glow"] + (255,)), (0, 0), mask)
    return im


def frame(T):
    """The window body and the ARCHIPELAGO block. The tabs, the logo and the texts are drawn by the mod."""
    im = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    bx = BLOCK_X
    d.polygon([(bx - 3, TOP + 6), (bx + 19, TAB_TOP + 1), (X1 + 3, TAB_TOP + 1), (X1 + 3, TOP + 6)], fill=T["edge"])
    d.polygon([(bx, TOP + 6), (bx + 22, TAB_TOP + 4), (X1, TAB_TOP + 4), (X1, TOP + 6)], fill=T["body"])
    d.line([bx + 23, TAB_TOP + 6, X1 - 2, TAB_TOP + 6], fill=T["body_hi"], width=2)
    d.polygon(bevel(X0 - 3, TOP - 3, X1 + 3, BOT + 3, 19), fill=T["edge"])
    d.polygon(bevel(X0, TOP, X1, BOT, 16), fill=T["body"])
    d.line([X0 + 16, TOP + 2, X1 - 16, TOP + 2], fill=T["body_hi"], width=2)
    d.line([X0 + 2, TOP + 16, X0 + 2, BOT - 16], fill=T["body_hi"], width=2)
    d.line([X0 + 16, BOT - 2, X1 - 16, BOT - 2], fill=T["body_lo"], width=2)
    d.line([X1 - 2, TOP + 16, X1 - 2, BOT - 16], fill=T["body_lo"], width=2)
    return im


def tab(T, fill, active):
    """One tab, stretched by the mod: TAB_CAP pixels on each side keep their slant, the middle is stretched."""
    im = Image.new("RGBA", (TAB_W, TAB_H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    base = TOP + 6 - TAB_TOP

    def poly(g):
        return [(-g, base), (16 - g, 4 - g), (TAB_W - 1 - 16 + g, 4 - g), (TAB_W - 1 + g, base)]

    d.polygon(poly(3), fill=T["edge"])
    d.polygon(poly(0), fill=fill)
    if active:
        # The selected tab opens into the window: it covers the window's top edge under it.
        d.rectangle([1, TOP - 4 - TAB_TOP, TAB_W - 2, TAB_H - 1], fill=fill)
        d.line([17, 6, TAB_W - 18, 6], fill=T["body_hi"], width=2)
    return im


def close(T, fill):
    im = Image.new("RGBA", (CLOSE_W, CLOSE_H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, CLOSE_W - 1, CLOSE_H - 1], 11, fill=T["edge"])
    d.rounded_rectangle([3, 3, CLOSE_W - 4, CLOSE_H - 4], 9, fill=T["body_hi"])
    d.rounded_rectangle([8, 8, CLOSE_W - 9, CLOSE_H - 9], 6, fill=fill)
    return im


def main():
    for name, T in THEMES.items():
        out = OUT / name
        out.mkdir(parents=True, exist_ok=True)
        if "glow" in T:
            glow(T).save(out / "glow.png")
        frame(T).save(out / "frame.png")
        tab(T, T["body"], True).save(out / "tab_on.png")
        tab(T, T["tab_off"], False).save(out / "tab_off.png")
        tab(T, T["tab_hover"], False).save(out / "tab_hover.png")
        close(T, T["close_fill"]).save(out / "close.png")
        close(T, T["close_hover"]).save(out / "close_hover.png")
        hexgrid(*PANEL_SIZE, T["panel"], T["hexc"]).save(out / "panel.png")
        print(out)


if __name__ == "__main__":
    main()
