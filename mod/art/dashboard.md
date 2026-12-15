# Dashboard look

The dashboard (TAB) is drawn like FTL's own Options window and pause menu, with the game's pictures read at
run time. Nothing of the look is shipped with the mod: under Multiverse, its blue versions of these pictures
are used, so the window always matches the game it runs in.

| picture | what the dashboard takes from it |
|---|---|
| `optionsUI_new.png` (826x450) | the light body, its edge and glow, which wrap the page buttons and the page as in the pause menu |
| `optionsUI/escape_main.png` (162x295) | the dark slot around each button (page buttons, CLOSE), as in the pause menu, and the dark well the page lies in |

The buttons themselves are FTL's (`Hyperspace.TextButton`, in the game's button font): normal, hover and
selected look the way the game draws them. The panels of a page are drawn by the mod: plain dark cards with cut
corners and a thin dull rim, like the store's. A picture whose size differs from the table (a mod that redraws
it) is not cut up, and that part is drawn flat instead.

Positions are in screen pixels (FTL always draws on 1280x720); they are at the top of
`data/archipelago/dashboard.lua`, and the colours of the mod's own text in `THEME_COLORS` below them.

Trapper444's earlier drawings for the dashboard stay in `mod/art/trapper/`.

## The other windows

The connection panel of the home screen, its status card and its questions (`data/archipelago/connect.lua`) use
the same frame, well and buttons, through `ui.gameWindow`, `ui.gameWell` and `ui.gameSlot` in `ui.lua`.

The AP button in the top right corner of a run (`data/archipelago/hudbutton.lua`) is one of the game's top bar
buttons: its box is cut from `statusUI/top_optionswrench_on.png` and `top_optionswrench_select2.png` (55x55,
yellow under the mouse) so the wrench is left out, and the logo on it, `img/ap_button_icon.png`, comes from
Trapper444's `img/ap_button.png` (`mod/tools/gen_ap_button_icon.py` makes it again). Without those game pictures,
Trapper444's whole button is drawn instead.
