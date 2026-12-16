# Dashboard look

The dashboard (TAB) is a set of FTL's own windows on a dark screen, like the hangar's "Current Ship
Achievements" box: on the left the logo, the page buttons in their window (like the pause menu) and a small
window of what matters now; on the right, each page made of a few windows. Every window has a brown label band
with its title and a dark well under it. The game's pictures are read at run time, so under Multiverse its blue
versions are used and the windows match the game they run in.

| picture | what the dashboard takes from it |
|---|---|
| `optionsUI_new.png` (826x450) | each window's light frame and glow, and the brown panel stretched into its label band |
| `optionsUI/escape_main.png` (162x295) | the dark well of each window, and the slot around each page button |
| `img/dash_hex.png` | Trapper444's honeycomb, faint in the wells |

The buttons themselves are FTL's (`Hyperspace.TextButton`, in the game's button font): normal, hover and
selected look the way the game draws them. A picture whose size differs from the table (a mod that redraws it)
is not cut up, and that part is drawn flat instead.

Positions are in screen pixels (FTL always draws on 1280x720); they are at the top of
`data/archipelago/dashboard.lua` (`pane` draws one window), and the colours of the mod's own text in
`THEME_COLORS` below them.

Trapper444's earlier drawings for the dashboard stay in `mod/art/trapper/`.

## The other windows

The connection panel of the home screen, its status card and its questions (`data/archipelago/connect.lua`) use
the same frame, well and buttons, through `ui.gameWindow`, `ui.gameWell` and `ui.gameSlot` in `ui.lua`.

The AP button in the top right corner of a run (`data/archipelago/hudbutton.lua`) is one of the game's top bar
buttons: its box is cut from `statusUI/top_optionswrench_on.png` and `top_optionswrench_select2.png` (55x55,
yellow under the mouse) so the wrench is left out, and the logo on it, `img/ap_button_icon.png`, comes from
Trapper444's `img/ap_button.png` (`mod/tools/gen_ap_button_icon.py` makes it again). Without those game pictures,
Trapper444's whole button is drawn instead.
