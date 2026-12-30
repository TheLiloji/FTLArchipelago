from __future__ import annotations

import json
import logging
import pkgutil
import re
import zlib
from typing import Any, ClassVar, Iterator, Mapping

from BaseClasses import LocationProgressType, Region
from Options import OptionError, PerGameCommonOptions
from worlds.AutoWorld import World

from . import data, items, locations, options, pricing, rules
from .items import FTLItem
from .locations import FTLLocation
from .options import FTLOptions
from .web_world import FTLWeb


def _world_version() -> str:
    """The version in archipelago.json, sent to the mod so it can say when it does not match."""
    try:
        raw = pkgutil.get_data(__name__, "archipelago.json")
        return str(json.loads(raw.decode("utf-8")).get("world_version", "")) if raw else ""
    except (OSError, ValueError):
        return ""


WORLD_VERSION = _world_version()

CLASS_CODES = {"progression": "p", "progression_skip_balancing": "p", "useful": "u", "trap": "t", "filler": "f"}

# Past this many packages the Archipelago shop alone is hours of scrap to collect.
LARGE_SHOP = 80

# What the mod's connection panel can type (mod/ArchipelagoFTL/data/archipelago/connect.lua, character()).
SLOT_NAME_TYPABLE = re.compile(r"[A-Za-z0-9 :./;_?>-]+")


class FTLWorld(World):
    """FTL: Faster Than Light is a spaceship roguelike. Every ship, every alternate layout and
    every system blueprint is scattered across the multiworld; you earn checks by flying deeper
    into rebel space, by unlocking achievements and by destroying the Flagship. Items you receive
    make your *next* run stronger, which is what makes a roguelike playable in an Archipelago.
    """

    game = data.GAME_NAME
    web = FTLWeb()

    options_dataclass: ClassVar[type[PerGameCommonOptions]] = FTLOptions
    options: FTLOptions

    item_name_to_id = items.ITEM_NAME_TO_ID
    location_name_to_id = locations.LOCATION_NAME_TO_ID
    item_name_groups = {name: set(values) for name, values in data.ITEM_NAME_GROUPS.items()}
    location_name_groups = {
        name: set(values) for name, values in data.LOCATION_NAME_GROUPS.items()
    }

    origin_region_name = locations.MENU_REGION
    topology_present = False

    selected_layouts: tuple[data.Layout, ...]
    created_locations: tuple[data.Location, ...]
    enabled_items: tuple[data.Item, ...]
    shop_items: tuple[data.ShopItem, ...]
    bundles: dict[str, list[tuple[data.ShopItem, ...]]]
    start_ship: data.Ship
    logic: rules.LogicPlan
    sector_logic_level: int

    goal_location_name = locations.GOAL_LOCATION

    # Universal Tracker regenerates the world from slot_data["tracker"], without the player's YAML.
    ut_can_gen_without_yaml = True

    @staticmethod
    def interpret_slot_data(slot_data: dict[str, Any]) -> dict[str, Any]:
        return slot_data

    def _tracker_slot_data(self) -> dict[str, Any] | None:
        passthrough = getattr(self.multiworld, "re_gen_passthrough", None) or {}
        return (passthrough.get(self.game) or {}).get("tracker")

    def generate_early(self) -> None:
        tracker = self._tracker_slot_data()
        if tracker is not None:
            for name, value in tracker["options"].items():
                self._restore_option(name, value)
        self.start_ship = self._resolve_start_ship()
        self._check_option_combinations()
        if self.options.hidden_flagship == options.HiddenFlagship.option_with_hint:
            self.options.start_hints.value.add(data.FLAGSHIP_ITEM_NAME)
        self._draw_layouts()
        if tracker is not None:
            self.options.drawn_layouts = frozenset(tracker["layouts"])
        self.selected_layouts = locations.selected_layouts(self.options)
        self.created_locations = locations.selected_locations(self.options)
        if tracker is not None:
            self.shop_items = tuple(items.shop_item_named(self.options, name) for name in tracker["shop_items"])
        else:
            self.shop_items = items.selected_shop_items(self.options, self.random)
        self.enabled_items = items.enabled_items(self.options, self.shop_items)
        self.system_unlocks = items.system_unlocks(self.enabled_items, self.options)
        self.bundles = items.bundled_families(self.options, self.shop_items, self.random)
        if tracker is not None:
            self.bundles = {family: [tuple(items.shop_item_named(self.options, name) for name in bundle)
                                     for bundle in bundles]
                            for family, bundles in tracker["bundles"].items()}
        self._balance_shop_and_filler()

        rules.validate_goal(self)

        for name in self._starting_keys():
            self.push_precollected(self.create_item(name))

        self.logic = rules.plan(self)
        self.sector_logic_level = self.logic.sector_logic
        for name in self.logic.extra_ship_keys:
            self.push_precollected(self.create_item(name))
        for message in self.logic.warnings:
            logging.getLogger("FTL").warning("FTL (%s) : %s", self.player_name, message)

        # A blueprint given at the start stays a blueprint: its Progressive items only raise levels.
        self.system_unlocks = {source: blueprint for source, blueprint in self.system_unlocks.items()
                               if blueprint not in self.logic.starting_blueprints}
        for name in self.logic.starting_blueprints:
            self.push_precollected(self.create_item(name))

        for name in (*self.logic.early_blueprints, *self.logic.early_ship_keys):
            self.multiworld.local_early_items[self.player][self._unlocking_item(name)] = 1

    def _unlocking_item(self, name: str) -> str:
        """With Progressive Unlocks the System, a blueprint wanted early is the first Progressive item of its system,
        the starting ship's own one when upgrades are per ship."""
        sources = sorted(source for source, blueprint in self.system_unlocks.items() if blueprint == name)
        if not sources:
            return name
        own = f"{self.start_ship.display}: "
        return next((source for source in sources if source.startswith(own)), sources[0])

    def _check_option_combinations(self) -> None:
        """Refuses what would leave a slot unplayable, and says when an option is corrected or does nothing."""
        if not SLOT_NAME_TYPABLE.fullmatch(self.player_name):
            raise OptionError(
                f"FTL: the slot name {self.player_name!r} cannot be typed in the game's connection panel, which "
                "only knows letters a-z and A-Z, digits, spaces and : . - / ; _ ? >. Choose a name without "
                "accents or other symbols."
            )
        warn = logging.getLogger("FTL").warning
        # Random or weighted options can roll these: corrected with a warning so the seed still generates.
        first = self.options.sectorsanity_first_sector.value
        last = self.options.sectorsanity_last_sector.value
        if self.options.sectorsanity != self.options.sectorsanity.option_disabled and first > last:
            warn("FTL (%s): sectorsanity_first_sector (%d) is higher than sectorsanity_last_sector (%d): swapped.",
                 self.player_name, first, last)
            self.options.sectorsanity_first_sector.value = last
            self.options.sectorsanity_last_sector.value = first
        if self.options.goal == options.Goal.option_victory_selection and not self.options.victory_layouts.value:
            warn("FTL (%s): goal=victory_selection with no layout in victory_layouts: goal set to victory_count.",
                 self.player_name)
            self.options.goal.value = options.Goal.option_victory_count
        self._keep_required_layouts(warn)
        reachable = len(locations.allowed_layouts(self.options))
        if self.options.goal == options.Goal.option_ship_victory_count and locations.multiverse(self.options):
            # Its shared checks exist for the ten base cruisers only.
            warn("FTL (%s): goal ship_victory_count is for the base game only: victory_count instead.",
                 self.player_name)
            self.options.goal.value = options.Goal.option_victory_count
        if self.options.goal == options.Goal.option_ship_victory_count:
            cruisers = sum(layout.variant == 0 for layout in locations.allowed_layouts(self.options))
            if 0 < cruisers < self.options.victories_required.value:
                warn("FTL (%s): victories_required (%d) is higher than the %d cruisers ship_layouts and "
                     "excluded_layouts allow: lowered to %d.",
                     self.player_name, self.options.victories_required.value, cruisers, cruisers)
                self.options.victories_required.value = cruisers
            # Sector Passes and the sector skip go by layout, the shared sector checks by cruiser.
            if self.options.sector_locks or self.options.sector_skip:
                warn("FTL (%s): goal ship_victory_count shares sector checks between a cruiser's layouts: "
                     "sector_locks and sector_skip turned off.", self.player_name)
                self.options.sector_locks.value = 0
                self.options.sector_skip.value = 0
            if self.options.shop_per_ship == self.options.shop_per_ship.option_per_layout:
                warn("FTL (%s): goal ship_victory_count: shop_per_ship per_layout becomes per_class.",
                     self.player_name)
                self.options.shop_per_ship.value = self.options.shop_per_ship.option_per_class
        if self.options.sector_passes_in_keys and self.options.sector_locks:
            if not options.progressive_ship_keys(self.options):
                warn("FTL (%s): sector_passes_in_keys gives the layouts with the key: layout_unlocks becomes "
                     "progressive.", self.player_name)
                self.options.layout_unlocks.value = options.LayoutUnlocks.option_progressive
        elif self.options.sector_passes_in_keys:
            warn("FTL (%s): sector_passes_in_keys does nothing without sector_locks.", self.player_name)
        if (self.options.goal == options.Goal.option_victory_count
                and 0 < reachable < self.options.victories_required.value):
            warn("FTL (%s): victories_required (%d) is higher than the %d layouts ship_layouts and "
                 "excluded_layouts allow: lowered to %d.",
                 self.player_name, self.options.victories_required.value, reachable, reachable)
            self.options.victories_required.value = reachable
        if self.options.archives_required.value > self.options.archives.value:
            warn("FTL (%s): archives_required (%d) is higher than archives (%d): every Archive is needed.",
                 self.player_name, self.options.archives_required.value, self.options.archives.value)
        if self.options.free_upgrades and not self.options.progressive_systems:
            warn("FTL (%s): free_upgrades does nothing without progressive_systems.", self.player_name)
        if self.options.system_install.value and not self.options.system_blueprints:
            warn("FTL (%s): system_install does nothing without system_blueprints.", self.player_name)

    def _keep_required_layouts(self, warn) -> None:
        """Random or weighted options can leave out a layout the seed needs, or name a victory layout that
        ship_layouts does not reach: the exclusion is dropped and ship_layouts widened, with a warning."""
        self._keep_victory_layouts_of_this_game(warn)
        goal = options.goal_layouts(self.options) or ()
        required = {self.start_ship.blueprint, *locations.always_unlocked(self.options), *goal}
        dropped = sorted(key for key in self.options.excluded_layouts.value
                         if options.layouts_left_out_by(key) & required)
        if dropped:
            warn("FTL (%s): excluded_layouts named %s, which must be in the seed (the starting ship, the Kestrel "
                 "and the layouts of victory_layouts): kept in.", self.player_name, ", ".join(dropped))
            self.options.excluded_layouts.value = {
                key for key in self.options.excluded_layouts.value if key not in dropped}
        if goal:
            needed = max(data.LAYOUTS_BY_BLUEPRINT[blueprint].variant for blueprint in goal)
            if needed > self.options.ship_layouts.value:
                warn("FTL (%s): victory_layouts names a Type %s layout that ship_layouts %s leaves out: "
                     "ship_layouts widened to %s.", self.player_name, "ABC"[needed],
                     self.options.ship_layouts.current_key,
                     options.ShipLayouts.name_lookup[needed])
                self.options.ship_layouts.value = needed

    def _keep_victory_layouts_of_this_game(self, warn) -> None:
        """Random options can name base game layouts in victory_layouts under Multiverse, or Multiverse ones without
        it: they are left out with a warning, and with none left the goal counts victories instead."""
        if self.options.goal != options.Goal.option_victory_selection:
            return
        pool = {layout.blueprint for layout in (data.MV_LAYOUTS if locations.multiverse(self.options)
                                                 else data.LAYOUTS)}
        foreign = sorted(key for key in self.options.victory_layouts.value
                         if options.layout_named(key) is not None and options.layout_named(key).blueprint not in pool)
        if not foreign:
            return
        warn("FTL (%s): victory_layouts named %s, which this game does not play (%s): left out.", self.player_name,
             ", ".join(foreign), "Multiverse" if locations.multiverse(self.options) else "the base game")
        self.options.victory_layouts.value = {key for key in self.options.victory_layouts.value if key not in foreign}
        if not self.options.victory_layouts.value:
            warn("FTL (%s): no layout left in victory_layouts: goal set to victory_count.", self.player_name)
            self.options.goal.value = options.Goal.option_victory_count

    def _restore_option(self, name: str, value: Any) -> None:
        """Universal Tracker: an option back to the value the seed was made with. Generation can take it past what
        a YAML may ask (the shop grows past shop_checks' 100), and a seed made by another version can name an option
        this one no longer has: the value is taken as it is, never refused."""
        current = getattr(self.options, name, None)
        if current is None:
            return
        cls = type(current)
        try:
            setattr(self.options, name, cls.from_any(value))
            return
        except Exception:
            pass
        option = cls.from_any(cls.default)
        if isinstance(option.value, (set, frozenset)):
            value = type(option.value)(value)
        elif isinstance(option.value, int) and not isinstance(option.value, bool) and isinstance(value, (int, float)):
            value = int(value)
        option.value = value
        setattr(self.options, name, option)

    def _resolve_start_ship(self) -> data.Ship:
        by_slot = {ship.slot: ship for ship in data.ALL_SHIPS}
        slot = self.options.start_ship.value
        if slot not in by_slot:  # pragma: no cover
            raise OptionError(f"FTL: start_ship={slot} does not name any known ship.")
        chosen = by_slot[slot]
        if locations.multiverse(self.options):
            # Multiverse ships only: the MV Kestrel stays unlocked beside the chosen one, as the Kestrel does
            # in the base game. A base game ship (the default Kestrel among them) keeps the MV Kestrel.
            mv_kestrel = data.SHIPS_BY_BLUEPRINT[data.MV_ALWAYS_UNLOCKED_LAYOUTS[0]]
            if chosen.multiverse:
                return chosen
            if slot != self.options.start_ship.default:
                logging.getLogger("FTL").warning(
                    "FTL (%s): start_ship %s is not a Multiverse ship, the run starts on the %s.",
                    self.player_name, chosen.display, mv_kestrel.display)
            return mv_kestrel
        if chosen.multiverse:
            fallback = by_slot[self.options.start_ship.default]
            logging.getLogger("FTL").warning(
                "FTL (%s): start_ship %s is a Multiverse ship and multiverse is off, the run starts on the %s.",
                self.player_name, chosen.display, fallback.display)
            return fallback
        return chosen

    def _draw_layouts(self) -> None:
        forced = [self.start_ship.blueprint, *locations.always_unlocked(self.options)]
        forced.extend(options.goal_layouts(self.options) or ())
        refused = sorted(data.LAYOUTS_BY_BLUEPRINT[blueprint].display
                         for blueprint in dict.fromkeys(forced) if blueprint in options.excluded_layouts(self.options))
        if refused:
            raise OptionError(
                f"FTL: excluded_layouts leaves out {', '.join(refused)}, which must be in the seed: your starting "
                f"ship, the {data.LAYOUTS_BY_BLUEPRINT[locations.always_unlocked(self.options)[0]].display} and the layouts of "
                "victory_layouts are always in. Remove them from excluded_layouts."
            )
        wanted = max(self.options.layout_count.value, options.goal_victory_count(self.options))
        if wanted > self.options.layout_count.value:
            logging.getLogger("FTL").warning(
                "FTL (%s): layout_count raised from %d to %d, one layout per victory needed.",
                self.player_name, self.options.layout_count.value, wanted)
            # The spoiler prints the option: it then shows the layouts really in the seed.
            self.options.layout_count.value = min(wanted, self.options.layout_count.range_end)
        self.options.drawn_layouts = locations.draw_layouts(
            self.options, self.random, tuple(dict.fromkeys(forced)), wanted)
        # Fewer layouts allowed than asked (Ship Layouts, Excluded Ships and Layouts): the spoiler shows the real count.
        allowed = len(locations.allowed_layouts(self.options))
        if self.options.layout_count.value > allowed:
            self.options.layout_count.value = allowed

    def _starting_keys(self) -> tuple[str, ...]:
        always = {
            data.LAYOUTS_BY_BLUEPRINT[blueprint].ship for blueprint in locations.always_unlocked(self.options)
        }
        wanted = dict.fromkeys([self.start_ship.blueprint, *sorted(always)])
        return tuple(data.SHIP_KEY_NAMES[blueprint] for blueprint in wanted)

    @property
    def precollected_item_names(self) -> list[str]:
        return [item.name for item in self.multiworld.precollected_items[self.player]]

    def create_regions(self) -> None:
        plan = locations.location_plan(self.options)

        regions = {name: Region(name, self.player, self.multiworld) for name in plan}
        self.multiworld.regions += list(regions.values())

        for name, contents in plan.items():
            regions[name].add_locations(contents, FTLLocation)
        for location in self.created_locations:
            if options.filler_only(self.options, location):
                self.get_location(location.name).progress_type = LocationProgressType.EXCLUDED

        menu = regions[locations.MENU_REGION]
        for layout in self.selected_layouts:
            menu.connect(regions[locations.region_name(layout)], locations.entrance_name(layout))
            if self.options.goal == options.Goal.option_ship_victory_count:
                regions[locations.region_name(layout)].connect(regions[locations.cruiser_region(layout.ship)])

        menu.add_event(
            self.goal_location_name,
            data.VICTORY_ITEM_NAME,
            location_type=FTLLocation,
            item_type=FTLItem,
        )

    def create_item(self, name: str) -> FTLItem:
        return items.create_item(self, name)

    def get_filler_item_name(self) -> str:
        return data.FILLER_ITEM_NAME

    def create_items(self) -> None:
        self.multiworld.itempool += items.build_item_pool(self)

    def set_rules(self) -> None:
        rules.set_rules(self)

    def extend_hint_information(self, hint_data: dict[int, dict[int, str]]) -> None:
        # A shop slot's name cannot say where it is sold (its ship changes with each seed): hints say it instead.
        places: dict[int, str] = {}
        for location in self.created_locations:
            place = locations.shop_place(location, self.options)
            if place is not None:
                places[location.code] = place
        if places:
            hint_data.setdefault(self.player, {}).update(places)

    # Progressive Unlocks the System: the first copy of a Progressive item also counts as its system's blueprint,
    # once, however many Progressive items of that system (one per ship) are held.
    def _blueprint_credit(self, state, blueprint: str) -> int:
        counts = state.prog_items[self.player]
        return 1 if any(counts[name] > 0 for name, target in self.system_unlocks.items() if target == blueprint) else 0

    def collect(self, state, item) -> bool:
        blueprint = getattr(self, "system_unlocks", {}).get(item.name)
        before = self._blueprint_credit(state, blueprint) if blueprint else 0
        changed = super().collect(state, item)
        if changed and blueprint:
            state.prog_items[self.player][blueprint] += self._blueprint_credit(state, blueprint) - before
        return changed

    def remove(self, state, item) -> bool:
        blueprint = getattr(self, "system_unlocks", {}).get(item.name)
        before = self._blueprint_credit(state, blueprint) if blueprint else 0
        changed = super().remove(state, item)
        if changed and blueprint:
            counts = state.prog_items[self.player]
            counts[blueprint] += self._blueprint_credit(state, blueprint) - before
            if counts[blueprint] <= 0:
                del counts[blueprint]
        return changed

    def fill_slot_data(self) -> Mapping[str, Any]:
        descriptors = {item.name: data.item_descriptor(item) for item in self._items_in_seed()}
        # Multiverse and the base game share blueprints: name each one as this seed's catalogue does.
        shop_names = {item.blueprint: data.SHOP_ITEM_NAMES[item] for item in self.shop_items}
        independent = self.options.layout_unlocks == self.options.layout_unlocks.option_independent
        for name, descriptor in descriptors.items():
            item = data.ITEMS_BY_NAME[name]
            # The mod colours its journal by it.
            descriptor["c"] = CLASS_CODES[items.effective_classification(self, item)]
            if item.group == data.GROUP_SYSTEM_LEVELS and self.options.full_system_upgrades:
                descriptor["n"] = item.count
            if item.group == data.GROUP_SHIP_LAYOUTS and independent:
                descriptor["k"] = data.KIND_LAYOUT
            if item.group == data.GROUP_SHIP_KEYS and options.progressive_ship_keys(self.options):
                descriptor["k"] = data.KIND_PROGRESSIVE_SHIP
                descriptor["bps"] = list(options.key_copies(self.options, item.ship))
            if name in self.system_unlocks:
                descriptor["ub"] = True
            if item.kind == data.KIND_BUNDLE:
                members = self.bundles[item.family][int(name.rsplit(" ", 1)[1]) - 1]
                descriptor["bps"] = [member.blueprint for member in members]
                descriptor["names"] = [shop_names[member.blueprint] for member in members]

        kinds = {descriptor["k"] for descriptor in descriptors.values()}
        required_kinds = {
            descriptors[name]["k"]
            for name in descriptors
            if data.ITEMS_BY_NAME[name].classification in (
                "progression", "progression_skip_balancing", "useful")
        }
        # A mod that does not know it would never unlock these systems: it refuses the seed instead.
        if self.system_unlocks:
            kinds.add(data.KIND_CAP_UNLOCK)
            required_kinds.add(data.KIND_CAP_UNLOCK)
        if self.options.beacon_checks.value > 0:
            kinds.add(data.KIND_BEACON_CHECKS)
            required_kinds.add(data.KIND_BEACON_CHECKS)
        if self.options.blue_choice_checks.value > 0:
            kinds.add(data.KIND_BLUE_CHOICES)
            required_kinds.add(data.KIND_BLUE_CHOICES)
        if self.options.goal == options.Goal.option_ship_victory_count:
            kinds.add(data.KIND_SHIP_PROGRESSION)
            required_kinds.add(data.KIND_SHIP_PROGRESSION)

        slot_data: dict[str, Any] = {
            "contract": data.CONTRACT_VERSION,
            "world_version": WORLD_VERSION,
            "kinds": sorted(kinds),
            "kinds_required": sorted(required_kinds),
            "seed_name": self.multiworld.seed_name,
            "seed_hash": zlib.crc32(self.multiworld.seed_name.encode("utf-8")) & 0x7FFFFFFF,
            "start_ship": self.start_ship.blueprint,
            "multiverse": locations.multiverse(self.options),
            "all_layouts": ([layout.blueprint for layout in data.MV_LAYOUTS]
                            if locations.multiverse(self.options) else []),
            "layouts": [layout.blueprint for layout in self.selected_layouts],
            "language": options.mod_language(self.options),
            "event_beacons": self.options.event_beacons.current_key,
            "crew_names": self.options.crew_names.current_key,
            "players": self._other_player_names(),
            "goal": self._goal_for_the_mod(),
            "loc": self._check_key_table(),
            "items": descriptors,
            "caps": self._cap_totals(),
            "system_caps": bool(self.options.progressive_systems.value),
            "system_blueprints": bool(self.options.system_blueprints.value),
            "shop": self._shop_for_the_mod(),
            "links": self._links_for_the_mod(),
            "options": self.options.as_dict("death_link", "sectorsanity", "trap_chance",
                                            "victory_collects_layout", "free_upgrades",
                                            "system_install", "run_start_scrap", "combat_check_scrap",
                                            "shop_hints", "combat_checks_mode", "flagship_sabotage",
                                            "sector_skip", "shop_deal_scrap", "sector_locks", "event_checks",
                                            "run_start_copies", "hidden_flagship",
                                            "flagship_sabotage_items", "sector_passes_in_keys"),
            "tracker": self._tracker_data(),
            "logic": self._logic_for_the_mod(),
            "kestrel_locked": not locations.always_unlocked(self.options),
        }
        return slot_data

    def _logic_for_the_mod(self) -> dict[str, Any]:
        """A light copy of the logic for the dashboard's "in logic" marker. For each check: the layouts it can be
        done with, and for each of them the system blueprints still missing; how many blueprints it needs in all;
        how many Sector Passes its depth asks of the layout; for a system level, the Progressive items it needs. Power
        milestones are left out: the marker is a hint."""
        level = self.sector_logic_level
        by_sector = bool(self.options.shop_by_sector)
        gated = bool(self.options.system_blueprints)
        layouts = self.selected_layouts
        by_region = {locations.region_name(layout): layout for layout in layouts}
        checks = {}
        for location in self.created_locations:
            region = locations.region_of(location, self.options)
            able = [by_region[region]] if region in by_region else list(rules._layouts_able_to_try(self.options, location))
            ways = []
            upgrades = rules.upgrades_needed(self.options, location)
            if upgrades:
                # A system level or an achievement that maxes systems: the same ways as its rule, Progressive
                # items included (one name per copy needed).
                for layout, blueprints, needs in rules.upgrade_paths(self, location, upgrades):
                    items = list(blueprints) + [name for name, count in needs for _ in range(count)]
                    ways.append({"l": layout.blueprint, "i": items})
            else:
                needed = rules.systems_a_location_needs(location)
                for layout in able:
                    missing = [system for system in needed if system not in layout.start_systems]
                    if any(system not in layout.empty_slots for system in missing):
                        continue
                    items = [data.BLUEPRINT_ITEM_NAMES[system] for system in missing] if gated else []
                    ways.append({"l": layout.blueprint, "i": items})
            depth = rules.location_depth(location, by_sector)
            passes = 0
            if self.options.sector_locks:
                passes = 2 if depth >= 8 or rules.location_needs_flagship(location) else (1 if depth >= 5 else 0)
            if passes and location.shop_slot is not None:
                owners = {layout.blueprint for layout in rules.shop_slot_owners(self, location, layouts)}
                ways = [way for way in ways if way["l"] in owners]
            if rules.needs_flagship_coordinates(self, location):
                ways = [{"l": way["l"], "i": list(way["i"]) + [data.FLAGSHIP_ITEM_NAME]} for way in ways]
            checks[location.check_id] = {"ways": ways, "bp": rules.blueprints_required(level, location, by_sector),
                                         "pass": passes}
        return {
            "layouts": {layout.blueprint: list(rules.layout_requirements(self, layout)) for layout in layouts},
            "passes": {layout.blueprint: self._pass_for_the_mod(layout) for layout in layouts},
            "checks": checks,
            "blueprint_items": sorted(item.name for item in data.ITEMS if item.group == data.GROUP_BLUEPRINTS),
            "unlocks": dict(sorted(self.system_unlocks.items())),
        }

    def _pass_for_the_mod(self, layout: data.Layout) -> Any:
        """The item a layout's passes are, or with sector_passes_in_keys its key and how many copies each pass asks."""
        if not options.passes_in_keys(self.options):
            return f"Sector Pass ({layout.display})"
        copies = options.key_copies(self.options, layout.ship)
        wanted = "pass:" + layout.blueprint
        return {"k": data.SHIP_KEY_NAMES[layout.ship],
                "n": [position + 1 for position, entry in enumerate(copies) if entry == wanted]}

    def _tracker_data(self) -> dict[str, Any]:
        """What Universal Tracker needs to rebuild the same locations and logic: every option, and the random draws."""
        names = [name for name in FTLOptions.type_hints if name not in PerGameCommonOptions.type_hints]
        return {
            "options": self.options.as_dict(*names),
            "layouts": [layout.blueprint for layout in self.selected_layouts],
            "shop_items": [item.blueprint for item in self.shop_items],
            "bundles": {family: [[item.blueprint for item in bundle] for bundle in bundles]
                        for family, bundles in self.bundles.items()},
        }

    def _other_player_names(self) -> list[str]:
        # For the crew_names option: the mod names new crew after the other slots of the multiworld.
        return [self.multiworld.get_player_name(player) for player in self.multiworld.player_ids
                if player != self.player]

    def _crew_link_players(self) -> list[dict[str, Any]]:
        # For death_link_trigger crew_link: the players a crew member can be named after, those whose world has
        # Death Link on, since a targeted death only reaches a client with the DeathLink tag.
        players = []
        for player in self.multiworld.player_ids:
            if player == self.player:
                continue
            death_link = self._has_death_link(player)
            players.append({"slot": player, "name": self.multiworld.get_player_name(player),
                            "death_link": death_link})
        # A player without Death Link would lose nothing when their crew member dies: they are left out.
        return [entry for entry in players if entry["death_link"]]

    def _has_death_link(self, player: int) -> bool:
        # Most worlds call the option death_link; a world without one counts as off.
        world_options = getattr(self.multiworld.worlds.get(player), "options", None)
        return bool(getattr(world_options, "death_link", False))

    def _balance_shop_and_filler(self) -> None:
        items_needed = items.items_wanting_a_place(self)
        non_shop_checks = sum(
            1 for location in self.created_locations if location.shop_slot is None
        )
        reserved = items.reserved_filler(self)
        room = non_shop_checks + self.options.shop_checks.value - reserved
        dropped = min(items.spare_items(self), max(0, items_needed - room))
        if dropped:
            logging.getLogger("FTL").warning(
                "FTL (%s): %d Head Start, Reactor Power or extra crew item(s) left out: the seed has more "
                "items than checks. Turn on more checks or raise shop_checks to keep them.",
                self.player_name, dropped)
        wanted_slots = max(self.options.shop_checks.value,
                    items_needed - dropped + reserved - non_shop_checks)
        if wanted_slots:
            # With shop_per_ship, every owner gets a package at each Archipelago beacon (one per sector with
            # shop_by_sector): a small shop split between many ships would leave most of their beacons empty.
            per_owner = data.SHOP_SECTORS if self.options.shop_by_sector else 1
            wanted_slots = max(wanted_slots, min(data.MAX_SHOP_SLOTS,
                                                 per_owner * len(locations.shop_owners(self.options))))
        if wanted_slots > data.MAX_SHOP_SLOTS and self.options.progressive_systems_per_ship:
            left_out = items_needed - non_shop_checks - data.MAX_SHOP_SLOTS
            if left_out > 0:
                logging.getLogger("FTL").warning(
                    "FTL (%s): the Archipelago shop stops at %d slots, %d useful item(s) are left out.",
                    self.player_name, data.MAX_SHOP_SLOTS, left_out)
            wanted_slots = data.MAX_SHOP_SLOTS
        if wanted_slots > data.MAX_SHOP_SLOTS:
            raise OptionError(
                f"FTL: these options create {items_needed} items for {non_shop_checks} checks; "
                f"balancing them would need {wanted_slots} Archipelago shop slots, more than the "
                f"{data.MAX_SHOP_SLOTS} the world can hold. Lower Shop Weapons, Shop Drones or "
                "Shop Augments, or turn on more sectors."
            )
        if wanted_slots > LARGE_SHOP:
            logging.getLogger("FTL").warning(
                "FTL (%s): the Archipelago shop holds %d packages, all bought with scrap: a long game. Checks "
                "removed from sectors or achievements move their items there. To shorten the game, lower "
                "victories_required, layout_count or the shop_weapons/drones/augments options instead.",
                self.player_name, wanted_slots)
        if wanted_slots != self.options.shop_checks.value:
            logging.getLogger("FTL").info(
                "FTL (%s): %d items for %d checks outside the shop, the Archipelago shop grows from %d "
                "to %d slots.", self.player_name, items_needed, non_shop_checks,
                self.options.shop_checks.value, wanted_slots,
            )
            self.options.shop_checks.value = wanted_slots
            self.created_locations = locations.selected_locations(self.options)

    def _shop_for_the_mod(self) -> dict[str, Any]:
        mode = self.options.shop_unlock_mode.current_key
        shop: dict[str, Any] = {
            "mode": mode,
            "deliver": bool(self.options.shop_item_delivery),
            "slots": self.options.shop_checks.value,
        }
        if self.options.shop_by_sector:
            shop["sectors"] = data.SHOP_SECTORS
        owners = locations.shop_owners(self.options)
        if owners:
            shop["owners"] = [owner.blueprint for owner in owners]
            shop["per"] = self.options.shop_per_ship.current_key
        if mode == "locked":
            shop["baseline"] = [item.blueprint for item in self.shop_items]
        shop["offers"] = self._shop_offers()
        return shop

    def _shop_offers(self) -> dict[str, dict[str, Any]]:
        spheres = pricing.spheres_of(self.multiworld)
        offers: dict[str, dict[str, Any]] = {}
        for location in self.created_locations:
            if location.shop_slot is None:
                continue
            placed = self.multiworld.get_location(location.name, self.player)
            if placed.item is None:
                continue
            kind = pricing.importance(placed.item)
            sphere = spheres.get((self.player, location.name))
            # Spheres stay shallow in practice: a package sold in a later sector costs at least that sector's price.
            depth = sphere or 1
            if self.options.shop_by_sector:
                depth = max(depth, data.shop_sector(location.shop_slot))
            offers[location.check_id] = {
                "price": pricing.price(pricing.price_tier(placed.item), depth),
                # get_spheres starts at the locations open from the start, which Archipelago calls sphere 1.
                "sphere": None if sphere is None else sphere + 1,
                "kind": kind,
            }
        return offers

    def write_spoiler_header(self, spoiler_handle) -> None:
        offers = self._shop_offers()
        spoiler_handle.write(
            f"Archipelago Shop:                {len(offers)} packages, "
            f"{sum(offer['price'] for offer in offers.values())} scrap in all\n")

    def _links_for_the_mod(self) -> dict[str, Any]:
        return {
            "death": {
                "enabled": bool(self.options.death_link),
                "toggle": bool(self.options.death_link_toggle),
                "trigger": self.options.death_link_trigger.current_key,
                "cloned": bool(self.options.death_link_cloned_crew),
                "effect": self.options.death_link_effect.current_key,
                **({"crew": self._crew_link_players()}
                   if self.options.death_link_trigger.current_key in ("crew_link", "crew_link_both") else {}),
            },
            "energy": {
                "enabled": bool(self.options.energy_link),
            },
            "trap": {
                "enabled": bool(self.options.trap_link),
            },
        }

    def _goal_for_the_mod(self) -> dict[str, Any]:
        chosen = options.goal_layouts(self.options)
        goal: dict[str, Any] = {
            "kind": "victories",
            "count": options.goal_victory_count(self.options),
            "difficulty": self.options.victory_difficulty.current_key,
            "archives": options.archives_required(self.options),
        }
        if chosen is not None:
            goal["layouts"] = list(chosen)
        if self.options.goal == options.Goal.option_ship_victory_count:
            goal["by_ship"] = True
            goal["achievement_layouts"] = dict(data.ACHIEVEMENT_LAYOUT)
        return goal

    def _player_item_names(self) -> Iterator[str]:
        """Every item name this player ends up with: precollected, or placed anywhere in the
        multiworld. Used to build slot_data, which must describe items regardless of where the
        fill put them."""

        yield from self.precollected_item_names
        for location in self.multiworld.get_locations():
            item = location.item
            if item is not None and item.player == self.player:
                yield item.name

    def _items_in_seed(self) -> tuple[data.Item, ...]:
        names = {item.name for item in self.enabled_items}
        names.update(name for name in self._player_item_names() if name in data.ITEMS_BY_NAME)
        return tuple(item for item in data.ITEMS if item.name in names)

    def _cap_totals(self) -> dict[str, int]:
        totals: dict[str, int] = {}
        for name in self._player_item_names():
            entry = data.ITEMS_BY_NAME.get(name)
            if entry is not None and entry.group == data.GROUP_SYSTEM_LEVELS and entry.system is not None:
                levels = entry.count if self.options.full_system_upgrades else 1
                totals[entry.system] = totals.get(entry.system, 0) + levels
        return totals

    def _check_key_table(self) -> dict[str, str]:
        table: dict[str, str] = {}
        for location in self.get_locations():
            if location.address is None:
                continue
            table[data.LOCATIONS_BY_NAME[location.name].check_id] = location.name
        return table
