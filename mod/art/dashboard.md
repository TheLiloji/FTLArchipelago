# Dashboard skins

The dashboard (TAB) has two looks after Trapper444's mock-up, made like FTL's own store and upgrade windows:
`vanilla` (light tabs, black body, dark panels, yellow button), `multiverse` (the same in blue) and `archipelago` (the same in the mod's own purple). The
Multiverse build opens on `multiverse`, the base build on `vanilla`; the switch in the dashboard footer
changes it and the choice is kept in the FTL profile.

The `vanilla` pieces are Trapper's own drawings (`mod/art/trapper/`), put in place by
`mod/tools/import_trapper_dash.py`: his full screen frame is cut down to the window below and the word on his
CLOSE button is wiped (the mod writes it in the player's language). Run it again after `gen_dash_theme.py`.

Each look is a folder of PNG files in `ArchipelagoFTL/img/archipelago/dash/<theme>/`.
`mod/tools/gen_dash_theme.py` draws them, but any file can be replaced by hand as long as it keeps its size.
A missing file is not an error: that piece is then drawn flat.

Positions are in screen pixels (FTL always draws on 1280x720).

| file | size | how the mod draws it |
|---|---|---|
| `glow.png` | 1280x720 | at 0,0, first (behind everything). |
| `frame.png` | 1280x720 | at 0,0, over the tabs not selected. The window body is x 140-1140, y 100-644 (its hex pattern is part of this picture); the ARCHIPELAGO block x 914-1140, y 58-106 (the logo and the word are drawn on it by the mod). |
| `tab_off.png`, `tab_hover.png`, `tab_on.png` | 64x50 | one per tab, top at y 58, stretched to the tab's width: the 20 px on each side keep their slant, the middle is stretched. `tab_on` is the selected tab, drawn over the frame: it has the colour of the window's edge and stops on it (y 101), so the two join. |
| `panel.png` | 32x32 | every panel (goal, checks, cards, list rows...), stretched to its box: the 8 px on each edge keep the outline and the cut corners, the middle is stretched. |
| `logo.png` | 40x40 | the Archipelago logo on its dark disc, at 932,63 in the ARCHIPELAGO block. |
| `panel_ring.png` | 32x32 | the outline of `panel.png` alone, in white, stretched the same way: the mod tints it green, teal... to colour the whole edge of a panel (a ship with checks to play, a complete system, the selected category). |
| `close.png`, `close_hover.png` | 154x56 | the CLOSE button at 984,608, drawn like FTL's JUMP button (dark outline, light border, dark line, fill); the word is drawn by the mod. |

The colours of texts, bars and outlines are in `THEME_COLORS` at the top of `data/archipelago/dashboard.lua`.
