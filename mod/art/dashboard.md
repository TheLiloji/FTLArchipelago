# Dashboard look

The dashboard (TAB) is drawn like FTL's own Options window and pause menu, with the game's pictures read at
run time. Nothing of the look is shipped with the mod: under Multiverse, its blue versions of these pictures
are used, so the window always matches the game it runs in.

| picture | what the dashboard takes from it |
|---|---|
| `optionsUI_new.png` (826x450) | the light body and its glow, the tab above it (title and page buttons), the brown panel under the page |
| `optionsUI/info_achievements.png` (293x129) | every panel: light rim, dark inside, the header bar of a panel with a title |
| `optionsUI/escape_main.png` (162x295) | the dark slot around each button, as in the pause menu |
| `optionsUI/defaults_base.png` (210x54) | the tab hanging under the body that holds CLOSE |

The buttons themselves are FTL's (`Hyperspace.TextButton`, in the game's button font): normal, hover and
selected look the way the game draws them. A picture whose size differs from the table (a mod that redraws
it) is not cut up, and that part is drawn flat instead.

Positions are in screen pixels (FTL always draws on 1280x720); they are at the top of
`data/archipelago/dashboard.lua`, and the colours of the mod's own text in `THEME_COLORS` below them.

Trapper444's earlier drawings for the dashboard stay in `mod/art/trapper/`.
