#!/usr/bin/env python3
"""Draws img/ap_button_icon.png: the logo of Trapper444's AP button (img/ap_button.png) alone, at the size of
FTL's own top bar icons. hudbutton.lua puts it in the game's empty button, taken from the wrench button.

Run it again after a new ap_button.png."""
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
IMG = os.path.join(HERE, "..", "ArchipelagoFTL", "img")
INK = (53, 75, 89, 255)  # the dark of FTL's top bar icons, the same in Trapper's art
WIDTH = 25


def main():
    src = Image.open(os.path.join(IMG, "ap_button.png")).convert("RGBA")
    dark = {(x, y) for y in range(src.height) for x in range(src.width)
            if src.getpixel((x, y))[3] and src.getpixel((x, y))[0] < 100}
    # The frame is the biggest dark piece; the logo is every other one.
    seen, pieces = set(), []
    for start in dark:
        if start in seen:
            continue
        seen.add(start)
        stack, piece = [start], []
        while stack:
            x, y = stack.pop()
            piece.append((x, y))
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if (nx, ny) in dark and (nx, ny) not in seen:
                    seen.add((nx, ny))
                    stack.append((nx, ny))
        pieces.append(piece)
    pieces.sort(key=len, reverse=True)
    logo = [p for piece in pieces[1:] for p in piece]
    x0, x1 = min(p[0] for p in logo), max(p[0] for p in logo)
    y0, y1 = min(p[1] for p in logo), max(p[1] for p in logo)
    mask = Image.new("L", (x1 - x0 + 1, y1 - y0 + 1), 0)
    for x, y in logo:
        mask.putpixel((x - x0, y - y0), 255)
    height = round(WIDTH * mask.height / mask.width)
    mask = mask.resize((WIDTH, height), Image.BOX).point(lambda v: 255 if v >= 110 else 0)
    icon = Image.new("RGBA", mask.size, (0, 0, 0, 0))
    icon.paste(INK, (0, 0), mask)
    icon.save(os.path.join(IMG, "ap_button_icon.png"))
    print("ap_button_icon.png", icon.size)


if __name__ == "__main__":
    main()
