from __future__ import annotations

import logging
from pathlib import Path
from unittest import mock

from BaseClasses import CollectionState
from Fill import distribute_items_restrictive
from Options import OptionError

from .. import data, items, locations, options, rules
from .bases import FTLTestBase

LANG_DIR = Path(__file__).resolve().parents[3] / "mod" / "lang"


def _a_ship_that_is_not_given_for_free(world) -> data.Ship:
    free = {world.start_ship.blueprint}
    free.update(
        data.LAYOUTS_BY_BLUEPRINT[blueprint].ship for blueprint in data.ALWAYS_UNLOCKED_LAYOUTS
    )
    return next(
        ship for ship in data.SHIPS if ship.layout_count > 1 and ship.blueprint not in free
    )


class TestMinimalSeed(FTLTestBase):

    options = {
        "layout_count": 28,
        "archives": 0,
        "archives_required": 0,
        "minimum_filler": 0,
        "shop_weapons": 0,
        "shop_drones": 0,
        "shop_augments": 0,
        "crew_members": False,
        "head_starts": False,
        "ship_layouts": "type_a_only",
        "sectorsanity": "disabled",
        "ship_achievements": False,
        "general_achievements": "disabled",
        "cross_run_achievements": False,
        "systemsanity": "disabled",
        "crew_checks": False,
        "system_blueprints": False,
        "progressive_systems": False,
        "shop_checks": 0,
        "event_checks": 0,
        "victories_required": 3,
    }

    def test_only_the_victories_remain(self) -> None:
        groups = {
            data.LOCATIONS_BY_NAME[location.name].group
            for location in self.addressed_locations()
        }
        self.assertEqual(groups, {data.GROUP_VICTORIES})
        self.assertEqual(len(self.addressed_locations()), len(data.SHIPS))

    def test_pool_size_still_matches(self) -> None:
        self.assertEqual(len(self.multiworld.itempool), len(self.addressed_locations()))

    def test_ship_keys_won_the_arbitration(self) -> None:
        pooled = {item.name for item in self.multiworld.itempool}
        pooled.update(self.world.precollected_item_names)
        for ship in data.SHIPS:
            self.assertIn(data.SHIP_KEY_NAMES[ship.blueprint], pooled)


class TestArchives(FTLTestBase):

    options = {
        "archives": 4,
        "archives_required": 4,
        "victories_required": 1,
        "sectorsanity": "full",
        "shop_checks": 20,
    }

    def test_every_archive_is_in_the_pool(self) -> None:
        names = [item.name for item in self.multiworld.itempool]
        self.assertEqual(names.count(data.ARCHIVE_ITEM_NAME), 4)

    def test_the_goal_needs_them_all(self) -> None:
        state = self.multiworld.get_all_state(False)
        self.assertTrue(self.multiworld.completion_condition[self.player](state))

        without = self.multiworld.get_all_state(False)
        without.remove(self.world.create_item(data.ARCHIVE_ITEM_NAME))
        self.assertFalse(
            self.multiworld.completion_condition[self.player](without),
            "one archive is missing: the game must not be winnable",
        )

    def test_the_mod_is_told_how_many(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["goal"]["archives"], 4)


class TestArchiveHunt(FTLTestBase):

    options = {
        "archives": 8,
        "archives_required": 5,
        "victories_required": 1,
        "sectorsanity": "full",
        "shop_checks": 20,
    }

    def test_the_multiworld_hides_more_than_the_goal_asks(self) -> None:
        names = [item.name for item in self.multiworld.itempool]
        self.assertEqual(names.count(data.ARCHIVE_ITEM_NAME), 8)

    def test_the_mod_is_told_what_the_goal_asks(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["goal"]["archives"], 5)

    def test_a_mod_that_ignores_archives_is_refused(self) -> None:
        self.assertIn(
            "archive", self.world.fill_slot_data()["kinds_required"],
            "a mod that cannot count archives must refuse the seed, not play it unfinishable",
        )

    def test_three_missing_archives_still_win(self) -> None:
        state = self.multiworld.get_all_state(False)
        for _ in range(3):
            state.remove(self.world.create_item(data.ARCHIVE_ITEM_NAME))
        self.assertTrue(
            self.multiworld.completion_condition[self.player](state),
            "five archives out of eight are enough: that is the whole point of the margin",
        )

    def test_four_missing_archives_do_not(self) -> None:
        state = self.multiworld.get_all_state(False)
        for _ in range(4):
            state.remove(self.world.create_item(data.ARCHIVE_ITEM_NAME))
        self.assertFalse(
            self.multiworld.completion_condition[self.player](state),
            "below five, the game is not winnable",
        )


class TestArchivesRequiredAboveTotal(FTLTestBase):

    options = {
        "archives": 3,
        "archives_required": 40,
        "victories_required": 1,
        "sectorsanity": "full",
        "shop_checks": 20,
    }

    def test_the_goal_is_lowered_to_what_exists(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["goal"]["archives"], 3)

    def test_the_seed_is_still_winnable(self) -> None:
        state = self.multiworld.get_all_state(False)
        self.assertTrue(self.multiworld.completion_condition[self.player](state))


class TestEverythingEnabled(FTLTestBase):

    options = {
        "layout_count": 28,
        "shop_checks": 60,
        "ship_layouts": "all_layouts",
        "sectorsanity": "full",
        "sectorsanity_first_sector": 1,
        "ship_achievements": True,
        "general_achievements": "all",
        "cross_run_achievements": True,
        "systemsanity": "every_level",
        "system_blueprints": True,
        "progressive_systems": True,
        "head_starts": True,
        "trap_chance": 50,
        "sector_logic": "strict",
        "victories_required": 3,
        "combat_checks": 10,
        "event_checks": 20,
        "reactor_checks": True,
        "beacon_checks": 10,
        "blue_choice_checks": 10,
    }

    def test_every_location_of_the_table_exists(self) -> None:
        unused_shop_slots = data.MAX_SHOP_SLOTS - self.world.options.shop_checks.value
        per_ship = len(data.LOCATION_NAME_GROUPS[data.GROUP_SHIP_SYSTEMS])
        mv_ships = {ship.blueprint for ship in data.MV_SHIPS}
        multiverse = sum(1 for location in data.LOCATIONS
                         if location.layout in {layout.blueprint for layout in data.MV_LAYOUTS}
                         or location.group in (data.GROUP_MV_ACHIEVEMENTS, data.GROUP_MV_CREW, data.GROUP_MV_CREW_RARE,
                                               data.GROUP_MV_ENDINGS, data.GROUP_MV_ENDINGS_RARE, data.GROUP_MV_QUESTS,
                                               data.GROUP_MV_CHARACTERS)
                         or (location.group == data.GROUP_FIGHTS and location.ship in mv_ships))
        always_free = len(locations.ON_EVERY_SHIP)
        # Per-run and per-sector fight checks exclude each other: this seed counts per run.
        per_sector = len(data.LOCATION_NAME_GROUPS[data.GROUP_SECTOR_FIGHTS])
        shared = len(data.SHIPS) * (data.SECTOR_COUNT + 1)
        self.assertEqual(len(self.addressed_locations()),
                         len(data.LOCATIONS) - unused_shop_slots - per_ship - multiverse - always_free - per_sector
                         - shared)

    def test_pool_size_still_matches(self) -> None:
        self.assertEqual(len(self.multiworld.itempool), len(self.addressed_locations()))

    def test_filler_was_added_and_some_of_it_is_trapped(self) -> None:
        traps = [
            item for item in self.multiworld.itempool
            if data.ITEMS_BY_NAME[item.name].group == data.GROUP_TRAPS
        ]
        filler = [
            item for item in self.multiworld.itempool
            if data.ITEMS_BY_NAME[item.name].group == data.GROUP_FILLER
        ]
        self.assertTrue(filler)
        self.assertTrue(traps)

    def test_strict_logic_actually_gates_the_deep_sectors(self) -> None:
        blueprints = tuple(data.BLUEPRINT_ITEM_NAMES.values())
        self.collect_all_but(blueprints)
        deep = next(
            location for location in self.addressed_locations()
            if data.LOCATIONS_BY_NAME[location.name].sector == data.SECTOR_COUNT
        )
        self.assertFalse(deep.can_reach(self.multiworld.state), deep.name)


class TestCombatChecksPerSector(FTLTestBase):

    options = {"combat_checks": 1, "combat_checks_mode": "per_sector", "fights_per_sector": 2,
               "ship_layouts": "all_layouts", "layout_count": 28}

    def test_each_ship_gets_its_fights_in_every_sector_and_no_per_run_ones(self) -> None:
        names = {location.name for location in self.addressed_locations()}
        per_sector = [location for location in data.LOCATIONS if location.group == data.GROUP_SECTOR_FIGHTS
                      and location.fight <= 2 and location.ship == "PLAYER_SHIP_HARD"]
        self.assertEqual(len(per_sector), 2 * data.SECTOR_COUNT)
        self.assertTrue(all(location.name in names for location in per_sector))
        self.assertFalse(any(location.group == data.GROUP_FIGHTS and location.name in names
                             for location in data.LOCATIONS))
        self.assertNotIn("Kestrel Cruiser: Sector 1 fight 3 won", names)

    def test_a_sector_fight_is_as_deep_as_its_sector(self) -> None:
        location = data.LOCATIONS_BY_NAME["Kestrel Cruiser: Sector 6 fight 1 won"]
        self.assertEqual(rules.location_depth(location), 6)


class TestVanillaLayoutUnlocks(FTLTestBase):

    options = {"layout_count": 28, "layout_unlocks": "vanilla", "ship_layouts": "all_layouts"}

    def test_no_layout_item_is_created(self) -> None:
        created = {item.name for item in self.multiworld.itempool}
        self.assertEqual(created & set(data.LAYOUT_ITEM_NAMES.values()), set())

    def test_the_ship_key_alone_opens_every_layout_of_that_ship(self) -> None:
        ship = _a_ship_that_is_not_given_for_free(self.world)
        self.collect_by_name(data.SHIP_KEY_NAMES[ship.blueprint])
        for layout in data.LAYOUTS:
            if layout.ship == ship.blueprint:
                self.assertTrue(
                    self.can_reach_region(locations.region_name(layout)), layout.blueprint
                )


class TestLayoutItems(FTLTestBase):

    options = {"layout_count": 28, "layout_unlocks": "items", "ship_layouts": "all_layouts"}

    def test_the_ship_key_alone_does_not_open_type_b(self) -> None:
        ship = _a_ship_that_is_not_given_for_free(self.world)
        layout_b = next(
            layout for layout in data.LAYOUTS
            if layout.ship == ship.blueprint and layout.variant == 1
        )
        self.collect_all_but(data.LAYOUT_ITEM_NAMES[layout_b.blueprint])
        self.assertTrue(self.can_reach_region(locations.region_name(
            data.LAYOUTS_BY_BLUEPRINT[ship.blueprint]
        )))
        self.assertFalse(self.can_reach_region(locations.region_name(layout_b)))


class TestIndependentLayouts(FTLTestBase):

    options = {"layout_count": 28, "layout_unlocks": "independent", "ship_layouts": "all_layouts"}

    def _layout_b(self) -> data.Layout:
        ship = _a_ship_that_is_not_given_for_free(self.world)
        return next(
            layout for layout in data.LAYOUTS if layout.ship == ship.blueprint and layout.variant == 1
        )

    def test_type_b_needs_its_item_but_not_the_ship_key(self) -> None:
        layout_b = self._layout_b()
        key = data.SHIP_KEY_NAMES[layout_b.ship]
        self.collect_all_but(key)
        self.assertTrue(self.can_reach_region(locations.region_name(layout_b)))
        self.assertFalse(self.can_reach_region(locations.region_name(data.LAYOUTS_BY_BLUEPRINT[layout_b.ship])))

    def test_the_ship_key_alone_gives_only_type_a(self) -> None:
        layout_b = self._layout_b()
        self.collect_all_but(data.LAYOUT_ITEM_NAMES[layout_b.blueprint])
        self.assertTrue(self.can_reach_region(locations.region_name(data.LAYOUTS_BY_BLUEPRINT[layout_b.ship])))
        self.assertFalse(self.can_reach_region(locations.region_name(layout_b)))

    def test_the_mod_is_told_with_a_kind_an_older_mod_refuses(self) -> None:
        slot = self.world.fill_slot_data()
        layout_b = self._layout_b()
        self.assertEqual(slot["items"][data.LAYOUT_ITEM_NAMES[layout_b.blueprint]]["k"], data.KIND_LAYOUT)
        self.assertEqual(slot["items"][data.SHIP_KEY_NAMES[layout_b.ship]]["k"], data.KIND_SHIP)
        self.assertIn(data.KIND_LAYOUT, slot["kinds_required"])


class TestProgressiveShipKeys(FTLTestBase):

    options = {"layout_count": 28, "layout_unlocks": "progressive", "ship_layouts": "all_layouts"}

    def _ship(self) -> data.Ship:
        return _a_ship_that_is_not_given_for_free(self.world)

    def _layouts(self, ship: data.Ship) -> list[data.Layout]:
        return sorted((layout for layout in data.LAYOUTS if layout.ship == ship.blueprint),
                      key=lambda layout: layout.variant)

    def test_one_key_per_layout_and_no_layout_item(self) -> None:
        ship = self._ship()
        names = [item.name for item in self.multiworld.itempool]
        self.assertEqual(names.count(data.SHIP_KEY_NAMES[ship.blueprint]), len(self._layouts(ship)))
        self.assertEqual(set(names) & set(data.LAYOUT_ITEM_NAMES.values()), set())

    def test_each_copy_opens_the_next_layout(self) -> None:
        ship = self._ship()
        key = data.SHIP_KEY_NAMES[ship.blueprint]
        layouts = self._layouts(ship)
        for copies in range(len(layouts) + 1):
            state = CollectionState(self.multiworld)
            for item in self.multiworld.itempool:
                if item.player == self.player and item.name != key:
                    state.collect(item, True)
            state.prog_items[self.player][key] = copies
            state.stale[self.player] = True
            for position, layout in enumerate(layouts):
                self.assertEqual(state.can_reach_region(locations.region_name(layout), self.player),
                                 position < copies, f"{layout.blueprint} with {copies} key(s)")

    def test_the_mod_gets_the_order_and_a_kind_an_older_mod_refuses(self) -> None:
        ship = self._ship()
        slot = self.world.fill_slot_data()
        descriptor = slot["items"][data.SHIP_KEY_NAMES[ship.blueprint]]
        self.assertEqual(descriptor["k"], data.KIND_PROGRESSIVE_SHIP)
        self.assertEqual(descriptor["bps"], [layout.blueprint for layout in self._layouts(ship)])
        self.assertIn(data.KIND_PROGRESSIVE_SHIP, slot["kinds_required"])


class TestSectorsanityFirstSector(FTLTestBase):

    FIRST = 4

    options = {
        "sectorsanity": "full",
        "sectorsanity_first_sector": FIRST,
        "ship_layouts": "type_a_only",
    }

    def test_the_shallow_sectors_send_nothing(self) -> None:
        sectors = {
            data.LOCATIONS_BY_NAME[location.name].sector
            for location in self.addressed_locations()
            if data.LOCATIONS_BY_NAME[location.name].group == data.GROUP_SECTORS
        }
        self.assertEqual(sectors, set(range(self.FIRST, data.SECTOR_COUNT + 1)))


_GATING_SYSTEMS = ("shields", "sensors", "medbay")

_KESTREL = data.SHIPS_BY_BLUEPRINT[
    data.LAYOUTS_BY_BLUEPRINT[data.ALWAYS_UNLOCKED_LAYOUTS[0]].ship
]


class TestGatingBlueprintLogic(FTLTestBase):

    options = {
        **{f"{system}_blueprint_logic": "required" for system in _GATING_SYSTEMS},
        "start_ship": _KESTREL.slot,
        "system_blueprints": True,
    }

    def test_the_sliders_are_really_set(self) -> None:
        for system in _GATING_SYSTEMS:
            option = getattr(self.world.options, f"{system}_blueprint_logic")
            self.assertEqual(option.current_key, "required")

    def test_blueprints_gating_an_always_free_ship_are_handed_over(self) -> None:
        given = set(self.world.precollected_item_names)
        free_layout = data.LAYOUTS_BY_BLUEPRINT[data.ALWAYS_UNLOCKED_LAYOUTS[0]]
        for system in _GATING_SYSTEMS:
            if system in free_layout.start_systems:
                self.assertIn(
                    data.BLUEPRINT_ITEM_NAMES[system], given,
                    f"{free_layout.blueprint} starts with {system} and stays playable no matter "
                    "what: its blueprint must be given, otherwise sphere 1 is empty",
                )

    def test_a_blueprint_given_at_the_start_is_not_also_in_the_pool(self) -> None:
        pooled = [item.name for item in self.multiworld.itempool]
        for name in self.world.precollected_item_names:
            if name in set(data.BLUEPRINT_ITEM_NAMES.values()):
                self.assertNotIn(name, pooled)


_CHOSEN_VICTORIES = tuple(
    layout for layout in data.LAYOUTS
    if layout.variant > 0 and layout.ship != _KESTREL.blueprint
)[:2]


class TestVictorySelection(FTLTestBase):

    options = {
        "goal": "victory_selection",
        "victory_layouts": [layout.display for layout in _CHOSEN_VICTORIES],
        "ship_layouts": "all_layouts",
        "start_ship": _KESTREL.slot,
    }

    def test_finishing_other_layouts_is_not_enough(self) -> None:
        withheld = data.LAYOUT_ITEM_NAMES[_CHOSEN_VICTORIES[0].blueprint]
        self.collect_all_but(withheld)
        self.assertFalse(self.can_reach_location(self.world.goal_location_name))

        self.collect_by_name(withheld)
        self.assertTrue(self.can_reach_location(self.world.goal_location_name))


class TestVictorySelectionOutsideTheSeed(FTLTestBase):

    options = {
        "goal": "victory_selection",
        "victory_layouts": [_CHOSEN_VICTORIES[0].display],
        "ship_layouts": "type_a_only",
    }

    def test_ship_layouts_is_widened_and_the_layout_drawn(self) -> None:
        self.assertGreaterEqual(self.world.options.ship_layouts.value, _CHOSEN_VICTORIES[0].variant)
        self.assertIn(_CHOSEN_VICTORIES[0].blueprint, self.world.options.drawn_layouts)


class TestGoalBeyondReach(FTLTestBase):

    options = {"ship_layouts": "type_a_only", "victories_required": len(data.SHIPS) + 1}

    def test_the_goal_is_lowered_to_the_layouts_the_seed_can_hold(self) -> None:
        reachable = len(locations.allowed_layouts(self.world.options))
        self.assertEqual(self.world.options.victories_required.value, reachable)
        self.assertEqual(self.world.options.layout_count.value, reachable)


class TestVictorySelectionWithoutAnyLayout(FTLTestBase):

    options = {"goal": "victory_selection", "victory_layouts": []}

    def test_the_goal_falls_back_to_victory_count(self) -> None:
        self.assertEqual(self.world.options.goal.value, options.Goal.option_victory_count)


class TestPlandoNamesAnItemThatDoesNotExist(FTLTestBase):

    def test_an_unknown_name_is_refused_by_name(self) -> None:
        with self.assertRaises(OptionError) as raised:
            self.world.create_item("Kestrel Deluxe Edition")
        self.assertIn("Kestrel Deluxe Edition", str(raised.exception))

    def test_a_real_name_still_works(self) -> None:
        item = self.world.create_item(data.FILLER_ITEM_NAME)
        self.assertEqual(item.name, data.FILLER_ITEM_NAME)


class TestPlandoBeforeTheWorldHasPlanned(FTLTestBase):

    def test_a_blueprint_falls_back_to_the_table_classification(self) -> None:
        name = next(iter(sorted(data.BLUEPRINT_ITEM_NAMES.values())))
        expected = data.ITEMS_BY_NAME[name].classification
        plan = self.world.logic
        del self.world.logic
        try:
            self.assertEqual(items.effective_classification(self.world, data.ITEMS_BY_NAME[name]),
                             expected)
        finally:
            self.world.logic = plan


class TestThePlanDoesChangeClassifications(FTLTestBase):

    options = {"sector_logic": "none", "systemsanity": "disabled", "ship_achievements": False}

    def test_some_blueprint_is_useful_with_the_plan_and_progression_without(self) -> None:
        changed = [
            name for name in sorted(data.BLUEPRINT_ITEM_NAMES.values())
            if items.effective_classification(self.world, data.ITEMS_BY_NAME[name])
            != data.ITEMS_BY_NAME[name].classification
        ]
        self.assertTrue(changed,
                        "the plan changes no blueprint's classification: the fallback would "
                        "then have no reason to exist")


class TestSectorsanityMilestones(FTLTestBase):

    options = {"sectorsanity": "milestones"}

    def test_only_the_milestone_sectors_carry_checks(self) -> None:
        self.assertEqual(locations.selected_sectors(self.world.options),
                         locations.MILESTONE_SECTORS)

    def test_the_floor_still_applies_on_top(self) -> None:
        chosen = set(locations.selected_sectors(self.world.options))
        self.assertTrue(chosen <= set(locations.MILESTONE_SECTORS))


class TestTheVictoryItemIsCreatedByName(FTLTestBase):

    def test_it_is_progression_and_carries_no_code(self) -> None:
        item = self.world.create_item(data.VICTORY_ITEM_NAME)
        self.assertEqual(item.name, data.VICTORY_ITEM_NAME)
        self.assertIsNone(item.code, "an event item must not carry any id")
        self.assertTrue(item.advancement)


class TestVictoriesBehindLockedShips(FTLTestBase):

    options = {
        "layout_count": 28,
        "minimum_filler": 0,
        "shop_weapons": 0,
        "shop_drones": 0,
        "shop_augments": 0,
        "crew_members": False,
        "head_starts": False,
        "goal": "victory_selection",
        "victory_layouts": ["Federation Cruiser A", "Lanius Cruiser A", "Rock Cruiser B"],
        "start_ship": "mantis_cruiser",
        "ship_layouts": "up_to_type_b",
        "layout_unlocks": "items",
        "sectorsanity": "disabled",
        "shop_checks": 0,
        "shop_per_ship": "off",
        "ship_achievements": False,
        "general_achievements": "basic",
        "cross_run_achievements": True,
        "system_blueprints": True,
        "progressive_systems": False,
        "sector_logic": "standard",
    }

    def test_the_logic_was_loosened_out_loud(self) -> None:
        self.assertLess(self.world.logic.sector_logic, self.world.options.sector_logic.value)
        self.assertTrue(self.world.logic.warnings, "a silent downgrade would be a surprise")

    def test_the_victories_are_not_the_only_way_to_find_a_blueprint(self) -> None:
        level = self.world.logic.sector_logic
        free = [
            location for location in self.world.created_locations
            if rules.blueprints_required(level, location, bool(self.world.options.shop_by_sector)) == 0
        ]
        self.assertGreater(len(free), len(self.world.logic.starting_blueprints))


class TestModLanguage(FTLTestBase):

    options = {}

    def test_the_default_leaves_the_choice_to_the_game(self) -> None:
        self.assertIsNone(self.world.fill_slot_data()["language"])

    def test_every_offered_language_maps_to_a_mod_language_file(self) -> None:
        carried = {path.stem for path in LANG_DIR.glob("*.json")}
        for value, code in options.ModLanguage.MOD_CODES.items():
            self.assertIn(code, carried, f"{code} (value {value}) does not exist in mod/lang/")

    def test_the_option_lists_exactly_game_plus_the_carried_languages(self) -> None:
        choices = set(options.ModLanguage.options) - {"game"}
        self.assertEqual(len(choices), len(options.ModLanguage.MOD_CODES))


class TestModLanguageForced(FTLTestBase):
    options = {"mod_language": "french"}

    def test_the_chosen_language_reaches_the_mod(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["language"], "fr")


class TestSectorCeiling(FTLTestBase):

    options = {"sectorsanity": "full", "sectorsanity_first_sector": 2,
               "sectorsanity_last_sector": 5}

    def test_no_sector_check_beyond_the_ceiling(self) -> None:
        deep = [
            location for location in self.addressed_locations()
            if (entry := data.LOCATIONS_BY_NAME.get(location.name))
            and entry.group == data.GROUP_SECTORS
            and entry.sector is not None
            and not 2 <= entry.sector <= 5
        ]
        self.assertEqual(deep, [])

    def test_the_kept_sectors_are_exactly_the_interval(self) -> None:
        kept = {
            entry.sector
            for location in self.addressed_locations()
            if (entry := data.LOCATIONS_BY_NAME.get(location.name))
            and entry.group == data.GROUP_SECTORS
        }
        self.assertEqual(kept, {2, 3, 4, 5})

    def test_victories_are_untouched(self) -> None:
        victories = [
            location for location in self.addressed_locations()
            if (entry := data.LOCATIONS_BY_NAME.get(location.name))
            and entry.group == data.GROUP_VICTORIES
        ]
        self.assertTrue(victories)


class TestSectorCeilingBelowFloor(FTLTestBase):

    options = {"sectorsanity": "full", "sectorsanity_first_sector": 6,
               "sectorsanity_last_sector": 3}

    def test_the_two_sectors_are_swapped(self) -> None:
        self.assertEqual(self.world.options.sectorsanity_first_sector.value, 3)
        self.assertEqual(self.world.options.sectorsanity_last_sector.value, 6)


class TestSectorCeilingBelowFloorWithoutSectorChecks(FTLTestBase):

    options = {"sectorsanity": "disabled", "sectorsanity_first_sector": 6,
               "sectorsanity_last_sector": 3}

    def test_nothing_to_refuse_when_sectors_send_nothing_anyway(self) -> None:
        self.assertTrue(self.addressed_locations())


class TestSlotNamesTheGameCanType(FTLTestBase):

    def test_a_name_the_connection_panel_cannot_type_is_refused(self) -> None:
        for name in ("Léa", "Zoë", "Player#1", "名前"):
            self.multiworld.player_name[self.player] = name
            with self.assertRaises(OptionError, msg=name) as raised:
                self.world._check_option_combinations()
            self.assertIn("connection panel", str(raised.exception))

    def test_usual_names_pass(self) -> None:
        for name in ("Tester", "Lea_2", "Big Ship", "a-b.c"):
            self.multiworld.player_name[self.player] = name
            self.world._check_option_combinations()


class TestEasyNamesAnyDifficulty(FTLTestBase):

    options = {"victory_difficulty": "easy"}

    def test_easy_is_read_as_any(self) -> None:
        self.assertEqual(self.world.options.victory_difficulty.value,
                         self.world.options.victory_difficulty.option_any)


class TestLayoutCountFollowsTheVictories(FTLTestBase):

    options = {"victories_required": 9, "layout_count": 4}

    def test_the_option_shows_the_layouts_really_drawn(self) -> None:
        self.assertEqual(self.world.options.layout_count.value, 9)
        self.assertGreaterEqual(len(self.world.selected_layouts), 9)


class TestSectorCeilingDefaultChangesNothing(FTLTestBase):

    options = {"sectorsanity": "full", "sectorsanity_first_sector": 1}

    def test_every_sector_is_still_a_check(self) -> None:
        kept = {
            entry.sector
            for location in self.addressed_locations()
            if (entry := data.LOCATIONS_BY_NAME.get(location.name))
            and entry.group == data.GROUP_SECTORS
        }
        self.assertEqual(kept, set(range(1, data.SECTOR_COUNT + 1)))


class TestStructurallyBlockedSeed(FTLTestBase):

    options = {
        "layout_count": 28,
        "archives": 0,
        "archives_required": 0,
        "minimum_filler": 0,
        "shop_weapons": 0,
        "shop_drones": 0,
        "shop_augments": 0,
        "crew_members": False,
        "head_starts": False,
        "sectorsanity": "full",
        "sectorsanity_first_sector": 5,
        "sectorsanity_last_sector": 8,
        "ship_layouts": "type_a_only",
        "ship_achievements": False,
        "general_achievements": "basic",
        "cross_run_achievements": True,
        "shop_checks": 0,
        "sector_logic": "strict",
        "systemsanity": "disabled",
        "system_blueprints": True,
        "layout_unlocks": "vanilla",
        "start_ship": "crystal_cruiser",
    }

    def test_it_generates_at_all(self) -> None:
        addressed = self.addressed_locations()
        pool = [item for item in self.multiworld.itempool if item.player == self.player]
        self.assertEqual(len(pool), len(addressed))

    def test_the_guard_says_what_it_did(self) -> None:
        self.assertTrue(self.world.logic.warnings, "no warning was logged")

    def test_the_logic_was_loosened_rather_than_the_seed_refused(self) -> None:
        self.assertLess(
            self.world.logic.sector_logic,
            self.world.options.sector_logic.option_strict,
        )


class TestTheGuardLeavesNormalSeedsAlone(FTLTestBase):

    # The shop sold everywhere: by sector, its deep packages wait for blueprints, and about one strict seed in
    # three with otherwise default options is lowered to standard (with its warning).
    options = {"sector_logic": "strict", "sectorsanity_first_sector": 1, "shop_by_sector": False}

    def test_strict_stays_strict(self) -> None:
        self.assertEqual(
            self.world.logic.sector_logic,
            self.world.options.sector_logic.option_strict,
        )
        self.assertEqual(self.world.logic.extra_ship_keys, ())
        self.assertEqual(self.world.logic.warnings, ())


class TestArchivesSurvivePoolTrimming(FTLTestBase):

    options = {
        "archives": 40,
        "archives_required": 40,
        "victories_required": 1,
        "shop_checks": 0,
        "sectorsanity": "milestones",
    }

    def test_no_archive_is_trimmed(self) -> None:
        names = [item.name for item in self.multiworld.itempool]
        self.assertEqual(
            names.count(data.ARCHIVE_ITEM_NAME), 40,
            "the goal expects 40: trimming one would make the seed unfinishable",
        )

    def test_the_seed_is_still_winnable(self) -> None:
        state = self.multiworld.get_all_state(False)
        self.assertTrue(self.multiworld.completion_condition[self.player](state))


class TestSystemUpgradesAddUp(FTLTestBase):

    options = {
        "system_blueprints": True,
        "progressive_systems": True,
        "systemsanity": "every_level",
        "shop_checks": 30,
        "sectorsanity": "full",
    }

    def test_a_blueprint_opens_level_one_only(self) -> None:
        for system in data.SYSTEMS:
            descriptor = data.item_descriptor(data.ITEMS_BY_NAME[f"{system.display} blueprint"])
            self.assertEqual(descriptor.get("n"), 0,
                             f"{system.display}: the blueprint must not raise the cap")

    def test_upgrades_reach_the_maximum_and_not_beyond(self) -> None:
        names = [item.name for item in self.multiworld.itempool] + list(self.world.precollected_item_names)
        for system in data.SYSTEMS:
            received = names.count(f"Progressive {system.display}")
            self.assertLessEqual(1 + received, system.max_level,
                                 f"{system.display}: an upgrade past the maximum is useless")

    def test_the_mod_knows_blueprints_and_caps_are_on(self) -> None:
        slot = self.world.fill_slot_data()
        self.assertTrue(slot["system_blueprints"])
        self.assertTrue(slot["system_caps"])


class TestNoBlueprintsNoCaps(FTLTestBase):

    options = {"system_blueprints": False, "progressive_systems": False}

    def test_the_mod_is_told_both_are_off(self) -> None:
        slot = self.world.fill_slot_data()
        self.assertFalse(slot["system_blueprints"], "otherwise the mod refuses to sell any system")
        self.assertFalse(slot["system_caps"], "otherwise the mod caps everything at level 1")


class TestCrewChecks(FTLTestBase):

    def test_seven_races_are_checks_by_default_and_crystal_is_not(self) -> None:
        crew = [location.name for location in self.addressed_locations()
                if data.LOCATIONS_BY_NAME[location.name].group == data.GROUP_CREW]
        self.assertEqual(len(crew), 7)
        self.assertIn("First Zoltan aboard", crew)
        self.assertFalse(any("Crystal" in name for name in crew))


class TestCrewChecksFollowTheRun(FTLTestBase):

    def test_a_rare_race_waits_for_a_deeper_run_and_a_human_does_not(self) -> None:
        level = self.world.sector_logic_level
        human = data.LOCATIONS_BY_NAME["First Human aboard"]
        lanius = data.LOCATIONS_BY_NAME["First Lanius aboard"]
        self.assertEqual(rules.blueprints_required(level, human), 0)
        self.assertGreater(rules.blueprints_required(level, lanius), 0)
        self.assertGreater(rules.location_depth(lanius), rules.location_depth(
            data.LOCATIONS_BY_NAME["First Engi aboard"]))


class TestFightChecksFollowTheRun(FTLTestBase):
    options = {"sector_logic": "strict", "combat_checks": 10}

    def test_the_tenth_fight_waits_for_a_deeper_run_and_the_first_does_not(self) -> None:
        level = self.world.sector_logic_level
        fights = sorted((location for location in data.LOCATIONS if location.group == data.GROUP_FIGHTS
                         and location.ship == data.LOCATIONS_BY_NAME[self.any_fight()].ship),
                        key=lambda location: location.fight)
        self.assertEqual(rules.blueprints_required(level, fights[0]), 0)
        self.assertGreater(rules.blueprints_required(level, fights[-1]), 0)
        depths = [rules.location_depth(location) for location in fights]
        self.assertEqual(depths, sorted(depths), "a later fight is never an earlier check")

    def any_fight(self) -> str:
        return next(location.name for location in self.addressed_locations()
                    if data.LOCATIONS_BY_NAME[location.name].group == data.GROUP_FIGHTS)


class TestMultiverseCrewChecksFollowTheRun(FTLTestBase):

    def test_every_multiverse_race_has_a_depth_and_the_rare_ones_are_deepest(self) -> None:
        for _, race, label, rare in data.MV_CREW_RACES:
            depth = rules.location_depth(data.LOCATIONS_BY_NAME[f"First {label} aboard"])
            self.assertGreater(depth, 0, label)
            if rare:
                self.assertGreaterEqual(depth, rules.CREW_RACE_DEPTH["anaerobic"], label)


class TestCrewChecksOff(FTLTestBase):
    options = {"crew_checks": False}

    def test_no_race_is_a_check(self) -> None:
        self.assertFalse([location for location in self.addressed_locations()
                          if data.LOCATIONS_BY_NAME[location.name].group == data.GROUP_CREW])


class TestCrewMembers(FTLTestBase):
    options = {"layout_count": 28}

    def test_each_race_is_progressive_with_an_expert_tier(self) -> None:
        names = [item.name for item in self.multiworld.itempool]
        self.assertEqual(names.count("Progressive Zoltan Crew"), 3, "normal, menu, expert")
        self.assertEqual(names.count("Progressive Lanius Crew"), 2, "no Lanius expert")
        self.assertNotIn("Zoltan Shield Expert", names, "the old items stay out of the pool")

    def test_the_mod_is_told_the_race_the_expert_skill_and_the_tiers(self) -> None:
        descriptor = dict(self.world.fill_slot_data()["items"]["Progressive Zoltan Crew"])
        self.assertIn(descriptor.pop("c"), ("p", "u"), "its class colors the dashboard log")
        self.assertEqual(descriptor, {"k": "crew", "race": "energy", "skill": "shields", "tiers": 3})


class TestCrewMembersOff(FTLTestBase):
    options = {"crew_members": False}

    def test_no_crew_member_is_in_the_pool(self) -> None:
        self.assertFalse([item for item in self.multiworld.itempool
                          if data.ITEMS_BY_NAME[item.name].group == data.GROUP_CREW_MEMBERS])


class TestWeaponsComeTwice(FTLTestBase):
    options = {"sectorsanity": "full", "shop_checks": 60, "general_achievements": "all", "weapon_bundle_size": 1, "drone_bundle_size": 1, "augment_bundle_size": 1}

    def test_a_weapon_has_two_copies_and_an_augment_one(self) -> None:
        names = [item.name for item in self.multiworld.itempool]
        weapon = next(item for item in data.ITEMS if item.family == "weapon")
        augment = next(item for item in data.ITEMS if item.family == "augment")
        self.assertEqual(names.count(weapon.name), 2, "the weapon, then its slot at the run start menu")
        self.assertEqual(names.count(augment.name), 1)


def _filler_count(test: FTLTestBase) -> int:
    # The first crew member of each race counts as filler (MinimumFiller).
    return len([item for item in test.multiworld.itempool
                if data.ITEMS_BY_NAME[item.name].group in (data.GROUP_FILLER, data.GROUP_TRAPS)]
               ) + items.filler_like_items(test.world)


def _real_items_expected(test: FTLTestBase) -> int:
    return items.items_wanting_a_place(test.world)


class TestMoreItemsThanChecksGrowsTheShop(FTLTestBase):
    options = {"sectorsanity": "milestones"}

    def test_the_shop_grows_and_filler_stays_at_its_floor(self) -> None:
        self.assertGreater(self.world.options.shop_checks.value, 20, "the shop grew")
        self.assertGreaterEqual(_filler_count(self), 20, "the minimum is respected")
        self.assertLessEqual(_filler_count(self), 24,
                             "and almost nothing above it: only items given at the start free up a slot")

    def test_no_item_is_left_out_but_the_spare_ones(self) -> None:
        places = {item.name for item in self.multiworld.itempool}
        places.update(self.world.precollected_item_names)
        skipped = (data.GROUP_FILLER, data.GROUP_TRAPS, data.GROUP_ARCHIVES, *items.SPARE_GROUPS)
        for item in self.world.enabled_items:
            if item.count and item.group not in skipped:
                self.assertIn(item.name, places, "every item has its place")

    def test_head_starts_and_crew_go_first_instead_of_growing_the_shop(self) -> None:
        crew = [item for item in self.world.enabled_items if item.count and item.group == data.GROUP_CREW_MEMBERS]
        kept = [item for item in self.multiworld.itempool
                if data.ITEMS_BY_NAME[item.name].group in items.SPARE_GROUPS and not item.advancement]
        self.assertLessEqual(len(kept), len(crew) + len(self.world.precollected_item_names),
                             "only the first crew member of each race and the slots freed by items "
                             "given at the start keep one")
        self.assertLess(len(kept), items.spare_items(self.world), "the others left the pool")

    def test_every_race_keeps_its_first_crew_member(self) -> None:
        names = [item.name for item in self.multiworld.itempool]
        for item in self.world.enabled_items:
            if item.count and item.group == data.GROUP_CREW_MEMBERS:
                self.assertIn(item.name, names, "crew_members on must bring each race at least once")


class TestMoreChecksThanItemsAddsFiller(FTLTestBase):
    options = {"sectorsanity": "full", "sectorsanity_first_sector": 1, "general_achievements": "all",
               "systemsanity": "every_level", "shop_weapons": 0, "shop_drones": 0, "shop_augments": 0,
               "crew_members": False, "shop_per_ship": "off"}

    def test_the_shop_stays_at_its_floor_and_filler_fills_the_gap(self) -> None:
        self.assertEqual(self.world.options.shop_checks.value, 20, "the shop stays at its minimum")
        self.assertGreater(_filler_count(self), 20, "filler makes up the gap")


class TestTheFloorsAreSettings(FTLTestBase):
    options = {"sectorsanity": "milestones", "minimum_filler": 40, "shop_checks": 35}

    def test_both_floors_are_respected(self) -> None:
        self.assertGreaterEqual(self.world.options.shop_checks.value, 35)
        self.assertGreaterEqual(_filler_count(self), 40)


class TestFullSystemUpgrades(FTLTestBase):
    options = {"full_system_upgrades": True, "systemsanity": "every_level", "layout_count": 28}

    def test_each_system_has_one_item_for_every_level(self) -> None:
        names = [item.name for item in self.multiworld.itempool]
        self.assertEqual(names.count("Progressive Shields"), 1)
        descriptor = self.world.fill_slot_data()["items"]["Progressive Shields"]
        self.assertEqual(descriptor["n"], data.SYSTEMS_BY_ID["shields"].max_level - 1)

    def test_a_high_level_check_needs_the_single_item(self) -> None:
        location = self.world.get_location("Shields level 8")
        state = self.multiworld.get_all_state(False)
        self.assertTrue(location.can_reach(state))
        state.remove(self.world.create_item("Progressive Shields"))
        self.assertFalse(location.can_reach(state))


class TestExcludedShipsAndLayouts(FTLTestBase):

    options = {"layout_count": 28, "excluded_layouts": ["Engi Cruiser", "Kestrel Cruiser B", "Zoltan A"]}

    def test_they_are_not_in_the_seed(self) -> None:
        drawn = {layout.blueprint for layout in self.world.selected_layouts}
        for blueprint in ("PLAYER_SHIP_CIRCLE", "PLAYER_SHIP_CIRCLE_2", "PLAYER_SHIP_CIRCLE_3",
                          "PLAYER_SHIP_HARD_2", "PLAYER_SHIP_ENERGY", "PLAYER_SHIP_ENERGY_2", "PLAYER_SHIP_ENERGY_3"):
            self.assertNotIn(blueprint, drawn)
        self.assertIn("PLAYER_SHIP_HARD", drawn, "the Kestrel A stays")
        self.assertIn("PLAYER_SHIP_HARD_3", drawn, "only the Kestrel B was named")
        self.assertEqual(self.world.options.layout_count.value, len(drawn), "the spoiler shows the real count")

    def test_no_key_and_no_check_of_theirs(self) -> None:
        names = {location.name for location in self.addressed_locations()}
        self.assertFalse([name for name in names if name.startswith(("Engi Cruiser", "Zoltan Cruiser"))])
        self.assertFalse([name for name in names if name.startswith("Kestrel Cruiser B")])
        pool = {item.name for item in self.multiworld.itempool}
        self.assertNotIn(data.SHIP_KEY_NAMES["PLAYER_SHIP_CIRCLE"], pool)


class TestExcludingAShipThatMustBeIn(FTLTestBase):

    options = {"excluded_layouts": ["Kestrel Cruiser", "Engi B"]}

    def test_the_kestrel_stays_in_and_the_rest_of_the_exclusion_holds(self) -> None:
        self.assertEqual(set(self.world.options.excluded_layouts.value), {"Engi B"})
        self.assertIn("PLAYER_SHIP_HARD", self.world.options.drawn_layouts)
        self.assertNotIn("PLAYER_SHIP_CIRCLE_2", self.world.options.drawn_layouts)


class TestExcludingTheStartingShip(FTLTestBase):

    options = {"start_ship": "engi_cruiser", "excluded_layouts": ["Engi A", "Zoltan Cruiser"]}

    def test_the_starting_ship_stays_in(self) -> None:
        self.assertEqual(set(self.world.options.excluded_layouts.value), {"Zoltan Cruiser"})
        self.assertEqual(self.world.start_ship.blueprint, "PLAYER_SHIP_CIRCLE")


class TestExcludingAVictoryLayout(FTLTestBase):

    options = {"goal": "victory_selection", "victory_layouts": ["Mantis Cruiser B"],
               "excluded_layouts": ["Mantis Cruiser"]}

    def test_the_victory_layout_stays_in(self) -> None:
        self.assertFalse(self.world.options.excluded_layouts.value)
        self.assertIn("PLAYER_SHIP_MANTIS_2", self.world.options.drawn_layouts)


class TestVictoryLayoutBeyondShipLayouts(FTLTestBase):

    options = {"goal": "victory_selection", "victory_layouts": ["Kestrel Cruiser C", "Engi B"],
               "ship_layouts": "type_a_only"}

    def test_ship_layouts_is_widened_to_reach_it(self) -> None:
        self.assertEqual(self.world.options.ship_layouts.value,
                         self.world.options.ship_layouts.option_all_layouts)
        self.assertIn("PLAYER_SHIP_HARD_3", self.world.options.drawn_layouts)
        self.assertIn("PLAYER_SHIP_CIRCLE_2", self.world.options.drawn_layouts)


class TestEventBeaconsDefault(FTLTestBase):

    def test_only_the_important_events_are_labelled_by_default(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["event_beacons"], "important")


class TestEventBeaconsHidden(FTLTestBase):

    options = {"event_beacons": "hidden"}

    def test_the_mod_is_told(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["event_beacons"], "hidden")


class TestCrewNamesDefault(FTLTestBase):

    def test_new_crew_is_named_after_the_multiworld_by_default(self) -> None:
        slot_data = self.world.fill_slot_data()
        self.assertEqual(slot_data["crew_names"], "multiworld")
        self.assertEqual(slot_data["players"], [], "alone in the multiworld: no one else to name a crew after")


class TestCrewNamesTeam(FTLTestBase):

    options = {"crew_names": "multiworld_and_team"}

    def test_the_mod_is_told(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["crew_names"], "multiworld_and_team")

    def test_the_other_slots_are_listed_without_this_one(self) -> None:
        names = {1: "Tester", 2: "Nina", 3: "Berserker"}
        with mock.patch.object(type(self.multiworld), "player_ids", new=property(lambda _: (1, 2, 3))), \
                mock.patch.object(self.multiworld, "get_player_name", side_effect=names.get):
            self.assertEqual(self.world._other_player_names(), ["Nina", "Berserker"])


class TestEarlyShipKeysDefault(FTLTestBase):

    def test_one_key_is_placed_in_the_first_checks(self) -> None:
        keys = self.world.logic.early_ship_keys
        self.assertEqual(len(keys), 1)
        owned = set(self.world.precollected_item_names)
        for key in keys:
            self.assertIn(key, data.SHIP_KEY_NAMES.values())
            self.assertNotIn(key, owned)
            self.assertEqual(self.multiworld.local_early_items[self.player].get(key), 1)

    def test_the_key_lands_in_a_check_reachable_from_the_start(self) -> None:
        distribute_items_restrictive(self.multiworld)
        state = CollectionState(self.multiworld)
        for key in self.world.logic.early_ship_keys:
            spots = [location for location in self.multiworld.get_locations(self.player)
                     if location.item is not None and location.item.name == key]
            self.assertEqual(len(spots), 1, key)
            self.assertTrue(spots[0].can_reach(state), f"{key} is at {spots[0].name}, out of reach at the start")


class TestEarlyShipKeysSeveral(FTLTestBase):

    options = {"early_ship_keys": 3, "layout_count": 15}

    def test_three_different_keys(self) -> None:
        keys = self.world.logic.early_ship_keys
        self.assertEqual(len(set(keys)), 3)
        for key in keys:
            self.assertEqual(self.multiworld.local_early_items[self.player].get(key), 1)


class TestEarlyShipKeysOff(FTLTestBase):

    options = {"early_ship_keys": 0}

    def test_no_key_is_forced_early(self) -> None:
        self.assertEqual(self.world.logic.early_ship_keys, ())
        early = self.multiworld.local_early_items[self.player]
        self.assertFalse(set(early) & set(data.SHIP_KEY_NAMES.values()))


class TestEarlyShipKeysWithNoOtherShip(FTLTestBase):

    options = {"layout_count": 1, "victories_required": 1, "early_ship_keys": 5}

    def test_only_the_ships_in_the_seed_can_come_early(self) -> None:
        in_seed = {data.SHIP_KEY_NAMES[layout.ship] for layout in self.world.selected_layouts}
        self.assertLessEqual(set(self.world.logic.early_ship_keys), in_seed)


class TestEarlyShipKeysProgressive(FTLTestBase):

    options = {"layout_unlocks": "progressive", "early_ship_keys": 2, "layout_count": 15}

    def test_one_copy_of_each_key_comes_early(self) -> None:
        for key in self.world.logic.early_ship_keys:
            self.assertEqual(self.multiworld.local_early_items[self.player].get(key), 1)


class TestKestrelNeedsItsKey(FTLTestBase):
    options = {"kestrel_key": True, "start_ship": "rock_cruiser", "layout_count": 6}

    def test_the_kestrel_key_is_not_given_at_the_start(self) -> None:
        start = [item.name for item in self.multiworld.precollected_items[self.player]]
        self.assertNotIn("Kestrel Cruiser Key", start)
        self.assertIn("Rock Cruiser Key", start)
        self.assertTrue(self.world.fill_slot_data()["kestrel_locked"])


class TestKestrelKeyIgnoredWhenStartingWithIt(FTLTestBase):
    options = {"kestrel_key": True, "start_ship": "kestrel_cruiser"}

    def test_the_kestrel_stays_given(self) -> None:
        start = [item.name for item in self.multiworld.precollected_items[self.player]]
        self.assertIn("Kestrel Cruiser Key", start)
        self.assertFalse(self.world.fill_slot_data()["kestrel_locked"])


class TestSectorLocksWithShopBySector(FTLTestBase):
    options = {"sector_locks": True, "layout_count": 4, "shop_by_sector": True, "shop_checks": 40,
               "shop_per_ship": "off"}

    def test_a_pass_only_counts_for_a_ship_whose_key_came(self) -> None:
        slot = next(location for location in self.world.created_locations
                    if location.shop_slot is not None and rules.location_depth(location, True) >= 5)
        rule = rules._sector_lock_rule(self.world, slot, self.world.selected_layouts)
        other = next(layout for layout in self.world.selected_layouts
                     if data.SHIP_KEY_NAMES[layout.ship] not in self.world.precollected_item_names)
        state = CollectionState(self.multiworld)
        for _ in range(2):
            state.collect(self.world.create_item(f"Sector Pass ({other.display})"), True)
        self.assertFalse(rule(state), "the pass of a ship not received opens nothing")
        for name in rules.layout_requirements(self.world, other):
            state.collect(self.world.create_item(name), True)
        self.assertTrue(rule(state), "once its key and blueprints are in, it does")


class TestSectorLocksWithShopPerShip(FTLTestBase):
    options = {"sector_locks": True, "layout_count": 4, "shop_by_sector": True, "shop_checks": 40,
               "shop_per_ship": "per_layout"}

    def test_only_the_owners_pass_opens_its_deep_slots(self) -> None:
        owners = locations.shop_owners(self.world.options)
        for slot in self.world.created_locations:
            if slot.shop_slot is None or rules.location_depth(slot, True) < 5:
                continue
            owner = owners[data.shop_owner(slot.shop_slot, len(owners), True)]
            other = next(layout for layout in self.world.selected_layouts if layout != owner)
            rule = rules._sector_lock_rule(self.world, slot, self.world.selected_layouts)
            state = CollectionState(self.multiworld)
            for layout in (owner, other):
                for name in rules.layout_requirements(self.world, layout):
                    state.collect(self.world.create_item(name), True)
            for _ in range(2):
                state.collect(self.world.create_item(f"Sector Pass ({other.display})"), True)
            self.assertFalse(rule(state), "another ship's pass does not open the owner's shop")
            for _ in range(2):
                state.collect(self.world.create_item(f"Sector Pass ({owner.display})"), True)
            self.assertTrue(rule(state), "the owner's pass does")
            return
        self.fail("no deep shop slot")


class TestSectorLocks(FTLTestBase):
    options = {"sector_locks": True, "layout_count": 4, "sector_logic": "strict"}

    def test_two_passes_per_layout_and_deep_checks_need_them(self) -> None:
        passes = [item.name for item in self.multiworld.itempool if item.name.startswith("Sector Pass (")]
        self.assertEqual(len(passes), 2 * len(self.world.selected_layouts))
        layout = self.world.selected_layouts[0]
        deep = self.world.get_location(f"{layout.display}: Reach sector 6")
        self.collect_all_but([f"Sector Pass ({layout.display})"])
        self.assertFalse(deep.can_reach(self.multiworld.state), "no pass, no sector 6")


class TestBeaconChecks(FTLTestBase):
    options = {"beacon_checks": 4}

    def test_four_beacon_checks_and_the_mod_must_count_them(self) -> None:
        names = sorted(location.name for location in self.multiworld.get_locations(self.player)
                       if location.name.startswith("Explore "))
        self.assertEqual(names, ["Explore 100 Beacons", "Explore 25 Beacons", "Explore 50 Beacons",
                                 "Explore 75 Beacons"])
        slot_data = self.world.fill_slot_data()
        self.assertIn(data.KIND_BEACON_CHECKS, slot_data["kinds_required"], "an older mod refuses the seed")
        self.assertEqual(slot_data["loc"].get("beacons:100"), "Explore 100 Beacons")


class TestNoBeaconChecksByDefault(FTLTestBase):
    def test_no_beacon_check_and_no_requirement(self) -> None:
        self.assertFalse(any(location.name.startswith("Explore ")
                             for location in self.multiworld.get_locations(self.player)))
        self.assertNotIn(data.KIND_BEACON_CHECKS, self.world.fill_slot_data()["kinds_required"])


class TestBlueChoiceChecks(FTLTestBase):
    options = {"blue_choice_checks": 3}

    def test_three_blue_choice_checks_that_only_hold_filler(self) -> None:
        from BaseClasses import LocationProgressType
        blue = [location for location in self.multiworld.get_locations(self.player)
                if location.name.startswith("Blue Choice ")]
        self.assertEqual(sorted(location.name for location in blue),
                         ["Blue Choice 1", "Blue Choice 2", "Blue Choice 3"])
        for location in blue:
            self.assertEqual(location.progress_type, LocationProgressType.EXCLUDED, location.name)
            if location.item is not None and location.item.player == self.player:
                self.assertFalse(location.item.advancement, f"{location.name} holds {location.item.name}")
        slot_data = self.world.fill_slot_data()
        self.assertIn(data.KIND_BLUE_CHOICES, slot_data["kinds_required"], "an older mod refuses the seed")
        self.assertEqual(slot_data["loc"].get("blue:3"), "Blue Choice 3")


class TestNoBlueChoiceChecksByDefault(FTLTestBase):
    def test_no_blue_choice_check_and_no_requirement(self) -> None:
        self.assertFalse(any(location.name.startswith("Blue Choice ")
                             for location in self.multiworld.get_locations(self.player)))
        self.assertNotIn(data.KIND_BLUE_CHOICES, self.world.fill_slot_data()["kinds_required"])


class TestCumulativeCombatChecks(FTLTestBase):
    options = {"combat_checks": 3, "combat_checks_mode": "cumulative"}

    def test_cumulative_fights_use_the_per_run_checks(self) -> None:
        names = {location.name for location in self.multiworld.get_locations(self.player)}
        self.assertTrue(any(name.endswith("Fight 3 won") for name in names), "the fight checks are there")
        self.assertFalse(any("Sector 2 fight" in name for name in names), "no per-sector ones")
        self.assertEqual(self.world.fill_slot_data()["options"]["combat_checks_mode"], 2,
                         "the mod is told to count across runs")


class TestBaseGameVictoryLayoutsUnderMultiverse(FTLTestBase):
    """Random options can name a base game layout in victory_layouts under Multiverse: it is left out, and with
    nothing left the goal counts victories, instead of refusing the seed."""

    options = {"multiverse": True, "goal": "victory_selection", "victory_layouts": ["Zoltan Cruiser B"]}

    def test_the_seed_generates_and_counts_victories(self) -> None:
        self.assertEqual(self.world.options.goal.value, options.Goal.option_victory_count)
        self.assertEqual(self.world.options.victory_layouts.value, set())


class TestMixedVictoryLayoutsUnderMultiverse(FTLTestBase):
    options = {"multiverse": True, "goal": "victory_selection",
               "victory_layouts": ["Zoltan Cruiser B", data.MV_LAYOUTS[0].display]}

    def test_only_the_multiverse_layout_stays(self) -> None:
        self.assertEqual(self.world.options.goal.value, options.Goal.option_victory_selection)
        self.assertEqual(options.goal_layouts(self.world.options), (data.MV_LAYOUTS[0].blueprint,))
