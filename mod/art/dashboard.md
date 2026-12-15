# Dashboard look

The dashboard (TAB) is drawn like FTL's own Options window and pause menu, with the game's pictures read at
run time. Nothing of the look is shipped with the mod: under Multiverse, its blue versions of these pictures
are used, so the window always matches the game it runs in.

| picture | what the dashboard takes from it |
|---|---|
| `optionsUI_new.png` (826x450) | the light body, its edge and glow, which wrap the page buttons and the page as in the pause menu |
| `optionsUI/escape_main.png` (162x295) | the dark slot around each button (page buttons, AP button, CLOSE), as in the pause menu, and the dark well the page lies in |

The buttons themselves are FTL's (`Hyperspace.TextButton`, in the game's button font): normal, hover and
selected look the way the game draws them. The panels of a page are drawn by the mod: plain dark cards with cut
corners and a thin dull rim, like the store's. A picture whose size differs from the table (a mod that redraws
it) is not cut up, and that part is drawn flat instead.

Positions are in screen pixels (FTL always draws on 1280x720); they are at the top of
`data/archipelago/dashboard.lua`, and the colours of the mod's own text in `THEME_COLORS` below them.

Trapper444's earlier drawings for the dashboard stay in `mod/art/trapper/`.
