#!/usr/bin/env python3
"""Draws the dashboard skins (img/archipelago/dash/<theme>/*.png), after Trapper444's mock-up.

The look follows FTL's own store and upgrade windows: light tabs, a black body with a hex pattern, dark panels
with a light outline and cut corners, a yellow button. Each PNG can be replaced by hand: the sizes and positions
it must keep are in mod/art/dashboard.md.
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "ArchipelagoFTL/img/archipelago/dash"

# Where dashboard.lua draws the pieces (screen pixels, FTL's 1280x720).
X0, X1, TOP, BOT = 140, 1140, 100, 644
BLOCK_X = 914
TAB_TOP, TAB_W, TAB_H, TAB_CAP = 58, 64, 50, 20
CLOSE_X, CLOSE_Y, CLOSE_W, CLOSE_H = 984, 608, 154, 56
PANEL_SIZE, PANEL_CAP = 32, 8

THEMES = {
    "vanilla": dict(edge=(235, 245, 229), inner=[(30, 67, 71), (26, 55, 58), (18, 36, 38)], body=(18, 18, 18),
                    hexc=(26, 26, 26), glow=(123, 241, 255), glow_alpha=90,
                    tab_on=(240, 248, 235), tab_off=(196, 212, 194), tab_hover=(222, 236, 218), tab_line=(70, 150, 158),
                    panel=(55, 46, 47), panel_edge=(238, 241, 236), badge=(22, 26, 27),
                    button=(235, 245, 0), button_hover=(246, 252, 120), button_outline=(35, 69, 72),
                    button_border=(235, 245, 229), button_line=(47, 71, 85)),
    "multiverse": dict(edge=(205, 220, 255), inner=[(40, 90, 170), (30, 66, 130), (20, 44, 90)], body=(10, 16, 32),
                       hexc=(20, 34, 62), glow=(40, 140, 255), glow_alpha=200,
                       tab_on=(214, 228, 255), tab_off=(150, 176, 226), tab_hover=(184, 204, 245), tab_line=(50, 105, 200),
                       panel=(16, 30, 58), panel_edge=(150, 190, 255), badge=(10, 16, 32),
                       button=(120, 170, 255), button_hover=(160, 196, 255), button_outline=(14, 30, 64),
                       button_border=(225, 235, 255), button_line=(28, 48, 92)),
    "archipelago": dict(edge=(206, 198, 245), inner=[(66, 58, 112), (50, 44, 86), (34, 30, 58)], body=(20, 20, 29),
                        hexc=(32, 30, 48), glow=(150, 140, 219), glow_alpha=120,
                        tab_on=(206, 198, 245), tab_off=(140, 130, 205), tab_hover=(176, 168, 232),
                        tab_line=(86, 76, 156),
                        panel=(31, 28, 46), panel_edge=(150, 140, 219), badge=(20, 18, 32),
                        button=(150, 140, 219), button_hover=(186, 178, 240), button_outline=(40, 34, 72),
                        button_border=(220, 214, 250), button_line=(46, 40, 80)),
}


def bevel(x0, y0, x1, y1, c):
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c),
            (x0, y0 + c)]


def hexgrid(w, h, bg, line):
    tile = Image.new("RGBA", (w, h), bg + (255,))
    d = ImageDraw.Draw(tile)
    r = 5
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


def tabpoly(x, w, top, bottom, g=0):
    return [(x - g, bottom), (x + 16 - g, top - g), (x + w - 1 - 16 + g, top - g), (x + w - 1 + g, bottom)]


def glow(T):
    """A soft light around the window, its tabs and its button, drawn behind everything."""
    im = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    mask = Image.new("L", im.size, 0)
    md = ImageDraw.Draw(mask)
    md.polygon(bevel(X0 - 5, TOP - 5, X1 + 5, BOT + 5, 12), fill=T["glow_alpha"])
    md.polygon(bevel(146, TAB_TOP - 4, X1 + 5, TOP + 10, 4), fill=T["glow_alpha"])
    md.rounded_rectangle([CLOSE_X - 5, CLOSE_Y - 5, CLOSE_X + CLOSE_W + 5, CLOSE_Y + CLOSE_H + 5], 10,
                         fill=T["glow_alpha"])
    mask = mask.filter(ImageFilter.GaussianBlur(7))
    im.paste(Image.new("RGBA", im.size, T["glow"] + (255,)), (0, 0), mask)
    return im


def frame(T):
    """The window body (with its hex pattern) and the ARCHIPELAGO block. Tabs, logo and texts come from the mod."""
    im = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Its top right corner is cut like the window's corners.
    d.polygon([(BLOCK_X - 1, TOP + 6), (BLOCK_X + 15, TAB_TOP + 1), (X1 + 2 - 8, TAB_TOP + 1), (X1 + 2, TAB_TOP + 9),
               (X1 + 2, TOP + 6)], fill=T["tab_line"])
    d.polygon([(BLOCK_X, TOP + 6), (BLOCK_X + 16, TAB_TOP + 2), (X1 + 1 - 8, TAB_TOP + 2), (X1 + 1, TAB_TOP + 10),
               (X1 + 1, TOP + 6)], fill=T["edge"])
    d.polygon(bevel(X0 - 2, TOP - 2, X1 + 2, BOT + 2, 8), fill=T["edge"])
    for i, c in enumerate(T["inner"]):
        d.polygon(bevel(X0 + 1 + i, TOP + 1 + i, X1 - 1 - i, BOT - 1 - i, 7), fill=c)
    n = len(T["inner"]) + 1
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).polygon(bevel(X0 + n, TOP + n, X1 - n, BOT - n, 6), fill=255)
    pattern = Image.new("RGBA", im.size, (0, 0, 0, 0))
    pattern.paste(hexgrid(X1 - X0, BOT - TOP, T["body"], T["hexc"]), (X0, TOP))
    im.paste(pattern, (0, 0), mask)
    return im


def tab(T, fill, active):
    """One tab, stretched by the mod: TAB_CAP pixels on each side keep their slant, the middle is stretched.
    A teal line runs round its top and its slanted sides, as on FTL's store tabs."""
    im = Image.new("RGBA", (TAB_W, TAB_H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    base = TOP + 6 - TAB_TOP
    if active:
        # The selected tab is part of the window's light edge: same colour, drawn down to that edge and
        # joined to it, so the window seems to rise into it.
        edge = TOP - 2 - TAB_TOP
        d.polygon([(0, edge + 2), (15, 0), (TAB_W - 16, 0), (TAB_W - 1, edge + 2)], fill=T["tab_line"])
        d.polygon([(3, edge + 3), (17, 2), (TAB_W - 18, 2), (TAB_W - 4, edge + 3)], fill=T["edge"])
        return im
    d.polygon([(0, base), (15, 0), (TAB_W - 16, 0), (TAB_W - 1, base)], fill=T["tab_line"])
    d.polygon([(3, base), (17, 2), (TAB_W - 18, 2), (TAB_W - 4, base)], fill=fill)
    return im


def panel(T):
    """A panel, stretched by the mod: PANEL_CAP pixels on each side keep their cut corners."""
    im = Image.new("RGBA", (PANEL_SIZE, PANEL_SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    s = PANEL_SIZE - 1
    d.polygon(bevel(0, 0, s, s, 4), fill=T["panel_edge"])
    d.polygon(bevel(2, 2, s - 2, s - 2, 3), fill=T["panel"])
    return im


def panel_ring():
    """The panel's outline alone, in white: the mod tints it to colour a panel's whole edge."""
    im = Image.new("RGBA", (PANEL_SIZE, PANEL_SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    s = PANEL_SIZE - 1
    d.polygon(bevel(0, 0, s, s, 4), fill=(255, 255, 255, 255))
    d.polygon(bevel(2, 2, s - 2, s - 2, 3), fill=(0, 0, 0, 0))
    return im


def framed(x0, y0, x1, y1, dx, dy, c):
    """bevel() with a different inset on the sides (dx) and on the top and bottom (dy)."""
    return bevel(x0 + dx, y0 + dy, x1 - dx, y1 - dy, c)


def button(T, fill):
    """The CLOSE button, drawn like FTL's JUMP button: a thin dark outline, a light border (4 px on top and at
    the bottom, 3 on the sides), a dark line of 2 px, then the fill. All corners are cut."""
    im = Image.new("RGBA", (CLOSE_W, CLOSE_H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w, h = CLOSE_W - 1, CLOSE_H - 1
    d.polygon(framed(0, 0, w, h, 0, 0, 7), fill=T["button_outline"])
    d.polygon(framed(0, 0, w, h, 1, 1, 6), fill=T["button_border"])
    d.polygon(framed(0, 0, w, h, 4, 5, 4), fill=T["button_line"])
    d.polygon(framed(0, 0, w, h, 6, 7, 3), fill=fill)
    return im


def badge(T):
    """The Archipelago logo on a dark disc, as FTL draws its system icons: the logo's soft colours fade on the
    light block. Shrunk here with a smooth filter, the game would only pick one pixel in eight."""
    size = 40
    big = Image.new("RGBA", (size * 4, size * 4), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.ellipse([0, 0, size * 4 - 1, size * 4 - 1], fill=T["tab_line"])
    d.ellipse([8, 8, size * 4 - 9, size * 4 - 9], fill=T["badge"])
    im = big.resize((size, size), Image.LANCZOS)
    logo = Image.open(ROOT / "ArchipelagoFTL/img/ap_logo.png").convert("RGBA").resize((30, 30), Image.LANCZOS)
    im.alpha_composite(logo, (5, 5))
    return im


def main():
    for name, T in THEMES.items():
        out = OUT / name
        out.mkdir(parents=True, exist_ok=True)
        for old in out.glob("*.png"):
            old.unlink()
        glow(T).save(out / "glow.png")
        frame(T).save(out / "frame.png")
        tab(T, T["tab_on"], True).save(out / "tab_on.png")
        tab(T, T["tab_off"], False).save(out / "tab_off.png")
        tab(T, T["tab_hover"], False).save(out / "tab_hover.png")
        button(T, T["button"]).save(out / "close.png")
        button(T, T["button_hover"]).save(out / "close_hover.png")
        panel(T).save(out / "panel.png")
        panel_ring().save(out / "panel_ring.png")
        badge(T).save(out / "logo.png")
        print(out)


if __name__ == "__main__":
    main()
