#!/usr/bin/env python3
"""Builds mod/ArchipelagoFTL/fonts/JustinFont10.font for the Multiverse build.

Multiverse's JustinFont10 has no ä ö ü ß ñ á í ó ú ¿ ¡ œ... The base game's JustinFont10 has them, drawn on the
same grid (same heights, same baseline). This copies the missing letters from the base game's font into the free
rows of Multiverse's atlas, and keeps every glyph of Multiverse's font as it is.

    python3 mod/tools/merge_mv_font.py <Multiverse JustinFont10.font> <base game JustinFont10.font> [out]

The fonts come out of the Multiverse assets zip and ftl.dat (ftlman extract). Redo it when Multiverse changes its font.
"""
import struct
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "ArchipelagoFTL" / "fonts" / "JustinFont10.font"
WANTED = "áãäëíìñóòõöúüÁÃÄËÍÑÓÕÖÚÜßœŒ¿¡àâçéèêîïôùûÀÂÇÉÈÊÎÔÙÛ€"


def load(path):
    raw = Path(path).read_bytes()
    if raw[:4] != b"FONT":
        raise SystemExit(f"{path} is not an FTL font")
    count = struct.unpack_from(">H", raw, 0x0C)[0]
    tex = struct.unpack_from(">I", raw, 0x10)[0]
    width, height = struct.unpack_from(">HH", raw, tex + 8)
    pixels = bytearray(raw[tex + 32:tex + 32 + width * height])
    glyphs = {}
    for i in range(count):
        record = raw[24 + i * 16:40 + i * 16]
        cp, x, y, w, h = struct.unpack(">IHHBB", record[:10])
        rows = [bytes(pixels[(y + r) * width + x:(y + r) * width + x + w]) for r in range(h)]
        glyphs[cp] = {"record": record, "y": y, "w": w, "h": h, "rest": record[10:], "rows": rows}
    return raw, tex, width, height, pixels, glyphs


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    raw, tex, width, height, pixels, mv = load(sys.argv[1])
    base = load(sys.argv[2])[5]
    out = Path(sys.argv[3]) if len(sys.argv) > 3 else OUT
    added = {ord(c): base[ord(c)] for c in WANTED if ord(c) not in mv and ord(c) in base}
    records = [g["record"] for g in mv.values()]
    x, y, line = 0, max(g["y"] + g["h"] for g in mv.values()) + 1, 0
    for cp, glyph in sorted(added.items()):
        if x + glyph["w"] > width:
            x, y, line = 0, y + line + 1, 0
        if y + glyph["h"] > height:
            raise SystemExit("no room left in the atlas")
        for r, row in enumerate(glyph["rows"]):
            pixels[(y + r) * width + x:(y + r) * width + x + glyph["w"]] = row
        records.append(struct.pack(">IHHBB", cp, x, y, glyph["w"], glyph["h"]) + glyph["rest"])
        x, line = x + glyph["w"] + 1, max(line, glyph["h"])
    texture_at = (24 + len(records) * 16 + 63) // 64 * 64
    texture = raw[tex:tex + 32] + bytes(pixels)
    head = bytearray(raw[:24])
    struct.pack_into(">H", head, 0x0C, len(records))
    struct.pack_into(">II", head, 0x10, texture_at, len(texture))
    body = bytes(head) + b"".join(records)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(body + b"\0" * (texture_at - len(body)) + texture)
    print(f"{out}: {len(records)} glyphs, {len(added)} taken from the base game: "
          + "".join(chr(cp) for cp in sorted(added)))


if __name__ == "__main__":
    main()
