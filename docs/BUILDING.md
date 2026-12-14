# Building from source

Everything is in this repo: the world in `apworld/`, the mod in `mod/`, and the small C++ part added to
Hyperspace in `hyperspace-patch/`. The Hyperspace library is built in Hyperspace's own Docker container, for
both systems:

```sh
hyperspace-patch/build-linux.sh --install      # or build-windows.sh, from Git Bash
mod/install.sh                                 # builds the .ftl and applies it with ftlman
python3 apworld/tools/build_apworld.py --output <Archipelago>/custom_worlds/ftl_mv.apworld
```

The build needs clones of [FTL-Hyperspace](https://github.com/FTL-Hyperspace/FTL-Hyperspace),
[apclientpp](https://github.com/black-sliver/apclientpp), [wswrap](https://github.com/black-sliver/wswrap) and
[websocketpp](https://github.com/zaphoyd/websocketpp) in `vendor/`, plus Docker and Python 3. On Windows, run
the scripts from Git Bash with Docker Desktop running and FTL closed, and give ftlman's path in `FTLMAN`.

`mod/build.sh --debug` (or `DEBUG=1 mod/install.sh`) keeps the test keys in the mod. Player builds leave them
out. `apworld/ftl/docs/setup_en.md` has the exact commands and more troubleshooting.

On GitHub, pushing a `v*` tag runs `.github/workflows/release.yml`: it builds both Hyperspace libraries, the
player mod, the `.apworld` and `presets.zip`, and attaches them to a draft release of that tag. Started by
hand (Run workflow), it only keeps them as a downloadable artifact.

## Repo layout

| Folder | What it is |
|---|---|
| `apworld/` | the Archipelago world (Python) |
| `mod/` | the FTL mod (Lua and XML, loaded by Hyperspace) |
| `hyperspace-patch/` | the C++ module added to Hyperspace, it talks to the Archipelago server |
| `presets/` | ready-made player YAML files |
| `docs/` | the wiki pages and the screenshots |
| `tests/` | `run_all.sh`, which runs every check |

## Tests

- `mod/test/run.sh`: the Lua mod against a fake Hyperspace, plus checks on language keys, fonts, events and
  wiring.
- `apworld/run_tests.sh`: the world (fetches Archipelago's sources the first time).
- `tests/run_all.sh`: both, plus the installed mod and the numbers in the presets and docs.
  `FULL=1 tests/run_all.sh` adds the long ones.

A check that cannot run prints `SKIPPED` with the reason and is never counted as passed.

### How long a seed takes

`python3 apworld/tools/seed_sim.py presets/sync_3h.yaml --seeds 300` generates 300 seeds of a preset and has a
simulated player play each one to the goal: one ship per run, sector after sector, dying more often where the logic
says the ship is too weak. It prints the hours to the goal (median, 10th and 90th percentile), the share of seeds
over `--limit` hours, the size of sphere 1 and the seeds that never reach the goal. `--profile fast|average|beginner`
changes the player, `--trace --first N` shows every run of seed N, `--json out.json` keeps every play. It is a model
with guessed numbers (see `PROFILES` in the file): use it to compare presets and to find seeds that stall, and real
games to know the actual hours. It needs the same Archipelago sources as `apworld/run_tests.sh`.

On Windows, clone Archipelago 0.6.7 somewhere, link `apworld/ftl` into its `worlds` folder (a junction:
`New-Item -ItemType Junction`), install the packages the tests import in a virtual environment (`PyYAML`,
`jellyfish`, `schema`, `platformdirs`, `orjson`, `websockets==13.1`, `jinja2`, `colorama`, `lxml`, `pillow`),
then run `apworld/tools/run_tests.py` and `mod/test/run.sh` with `AP_SOURCE` pointing to the clone and the
environment first in `PATH`.

## Conventions

Code, logs and comments are in English. Text shown to the player lives in `mod/lang/*.json`: edit it with
`python3 mod/tools/update_lang.py`, then run `python3 mod/gen_lang.py`. Keep the tests green and update the
docs when behaviour changes.
