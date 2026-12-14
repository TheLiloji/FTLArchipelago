#!/usr/bin/env python3
"""Puts Trapper444's dashboard art (mod/art/trapper/) into the vanilla skin (img/archipelago/dash/vanilla/).

Trapper drew the window at full screen size. The dashboard keeps its own layout (mod/art/dashboard.md), so the
frame is cut down to it: columns and rows are taken out of the middle, the hex pattern of the body is then laid
again from one tile of his picture so no seam shows, and the ARCHIPELAGO block is squeezed to its height.
The word on his CLOSE button is wiped: the mod writes it in the player's language.
Run after gen_dash_theme.py, which would draw the vanilla skin over these files.
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "art/trapper"
OUT = ROOT / "ArchipelagoFTL/img/archipelago/dash/vanilla"

# His frame: outer light edge left at x 9, right at 1270; body top light edge at y 61, bottom at 706.
# The dashboard's: left 138, right 1142, top 98, bottom 646 (frame.png row in mod/art/dashboard.md).
SHIFT_X, SHIFT_Y = 129, 37
CUT_LEFT = (300, 97)      # columns taken out left of the ARCHIPELAGO block: block lands at x 914
CUT_BLOCK = (960, 160)    # columns taken out under the block: its right edge lands at 1142
CUT_ROWS = (300, 97)      # rows taken out of the body: bottom lands at 646
BLOCK_ROWS = (0, 61)      # above the body: squeezed so the block starts at y 59 like the mod's own
BLOCK_HEIGHT = 50
HEX_TILE = (300, 300, 39, 35)   # one repeat of his hex pattern (x, y, w, h), measured on his picture
HEX_INSET = 26            # past the shaded inner edge of the body


def cut_columns(im, start, count):
    out = Image.new("RGBA", (im.width - count, im.height))
    out.paste(im.crop((0, 0, start, im.height)), (0, 0))
    out.paste(im.crop((start + count, 0, im.width, im.height)), (start, 0))
    return out


def cut_rows(im, start, count):
    out = Image.new("RGBA", (im.width, im.height - count))
    out.paste(im.crop((0, 0, im.width, start)), (0, 0))
    out.paste(im.crop((0, start + count, im.width, im.height)), (0, start))
    return out


def frame():
    src = Image.open(SRC / "Frame.png").convert("RGBA")
    x, y, w, h = HEX_TILE
    tile = src.crop((x, y, x + w, y + h))

    im = cut_columns(src, *CUT_BLOCK)
    im = cut_columns(im, *CUT_LEFT)
    im = cut_rows(im, *CUT_ROWS)

    top, bottom = BLOCK_ROWS
    squeezed = im.crop((0, top, im.width, bottom)).resize((im.width, BLOCK_HEIGHT), Image.LANCZOS)
    body = im.crop((0, bottom, im.width, im.height))
    im = Image.new("RGBA", (im.width, BLOCK_HEIGHT + body.height))
    im.paste(squeezed, (0, 0))
    im.paste(body, (0, BLOCK_HEIGHT))
    shift_y = SHIFT_Y + (bottom - top - BLOCK_HEIGHT)

    out = Image.new("RGBA", (1280, 720))
    out.paste(im, (SHIFT_X, shift_y))

    # The body's hex pattern again, from one tile, so the cuts leave no seam.
    left, right = 138 + HEX_INSET, 1142 - HEX_INSET
    upper, lower = 98 + HEX_INSET, 646 - HEX_INSET
    for ty in range(upper - (upper - SHIFT_Y - y) % h, lower, h):
        for tx in range(left - (left - SHIFT_X - x) % w, right, w):
            piece = tile.crop((max(0, left - tx), max(0, upper - ty),
                               min(w, right - tx), min(h, lower - ty)))
            out.paste(piece, (max(tx, left), max(ty, upper)))
    out.save(OUT / "frame.png")


def close_buttons():
    for name, target in (("Close_Button.png", "close.png"), ("Close_Button_Hover.png", "close_hover.png")):
        im = Image.open(SRC / name).convert("RGBA")
        fill = im.getpixel((77, 26))
        # The letters sit in x 26-127, y 16-39, on the flat fill of the button.
        for px in range(26, 128):
            for py in range(16, 40):
                im.putpixel((px, py), fill)
        im.save(OUT / target)


def tabs_and_panel():
    for name, target in (("Tab_Normal.png", "tab_off.png"), ("Tab_Hover.png", "tab_hover.png"),
                         ("Tab_Selected.png", "tab_on.png"), ("Pannel_Boarder.png", "panel.png")):
        Image.open(SRC / name).convert("RGBA").save(OUT / target)

    # panel_ring: the panel's light outline alone, in white, for the mod to tint.
    panel = Image.open(SRC / "Pannel_Boarder.png").convert("RGBA")
    edge = panel.getpixel((0, 16))
    ring = Image.new("RGBA", panel.size)
    for px in range(panel.width):
        for py in range(panel.height):
            if panel.getpixel((px, py)) == edge:
                ring.putpixel((px, py), (255, 255, 255, 255))
    ring.save(OUT / "panel_ring.png")


if __name__ == "__main__":
    frame()
    close_buttons()
    tabs_and_panel()
    print("vanilla skin made from", SRC)
