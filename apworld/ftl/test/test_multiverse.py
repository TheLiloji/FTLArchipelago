from __future__ import annotations

from .. import data
from .bases import FTLTestBase


class TestMultiverse(FTLTestBase):
    options = {"multiverse": True}

    def test_only_multiverse_ships_are_in_the_seed(self) -> None:
        self.assertEqual(len(self.world.selected_layouts), 7)
        for layout in self.world.selected_layouts:
            self.assertTrue(data.SHIPS_BY_BLUEPRINT[layout.ship].multiverse, layout.display)
        blueprints = {layout.blueprint for layout in self.world.selected_layouts}
        self.assertIn("PLAYER_SHIP_MVKESTREL", blueprints)

    def test_the_mod_is_told(self) -> None:
        slot_data = self.world.fill_slot_data()
        self.assertTrue(slot_data["multiverse"])
        self.assertEqual(slot_data["start_ship"], "PLAYER_SHIP_MVKESTREL")
        self.assertEqual(len(slot_data["all_layouts"]), len(data.MV_LAYOUTS), "to check the whole profile")

    def test_no_key_or_achievement_of_a_base_game_ship(self) -> None:
        vanilla = {ship.blueprint for ship in data.SHIPS}
        for item in self.world.enabled_items:
            self.assertNotIn(item.ship, vanilla, item.name)
        for location in self.world.created_locations:
            self.assertNotIn(location.ship, vanilla, location.name)

    def test_names_never_collide_with_the_base_game(self) -> None:
        self.assertEqual(data.SHIPS_BY_BLUEPRINT["PLAYER_SHIP_KESTREL"].display, "Kestrel Cruiser (MV)")


class TestMultiverseLargestSeed(FTLTestBase):
    options = {"multiverse": True, "layout_count": len(data.LAYOUTS), "victories_required": 10}

    def test_as_many_layouts_as_the_base_game_allows(self) -> None:
        self.assertEqual(len(self.world.selected_layouts), len(data.LAYOUTS))


class TestMultiverseVictorySelection(FTLTestBase):
    options = {"multiverse": True, "layout_count": 3, "goal": "victory_selection",
               "victory_layouts": ["Union Cruiser B"]}

    def test_a_multiverse_layout_can_be_the_goal(self) -> None:
        blueprints = {layout.blueprint for layout in self.world.selected_layouts}
        self.assertIn("PLAYER_SHIP_UNION_2", blueprints)
        self.assertEqual(self.world.fill_slot_data()["goal"]["layouts"], ["PLAYER_SHIP_UNION_2"])


class TestMultiverseShop(FTLTestBase):
    options = {"multiverse": True, "weapon_bundle_size": 1, "drone_bundle_size": 1, "augment_bundle_size": 1}

    def test_the_shop_items_are_multiverse_s(self) -> None:
        shop = [item for item in self.world.enabled_items if item.kind == data.KIND_SHOP]
        self.assertEqual(len(shop), 37 + 14 + 22, "the base game's counts, drawn from Multiverse's catalogue")
        mv_names = set(data.SHOP_ITEM_NAMES[item] for item in data.MV_SHOP_ITEMS)
        for item in shop:
            self.assertIn(item.name, mv_names)


class TestMultiverseBundles(FTLTestBase):
    options = {"multiverse": True}

    def test_bundles_hold_multiverse_items_under_their_own_names(self) -> None:
        descriptors = self.world.fill_slot_data()["items"]
        names = {data.SHOP_ITEM_NAMES[item]: item for item in data.MV_SHOP_ITEMS}
        bundles = [descriptor for descriptor in descriptors.values() if descriptor["k"] == "bundle"]
        self.assertTrue(bundles)
        held = []
        for descriptor in bundles:
            for blueprint, name in zip(descriptor["bps"], descriptor["names"]):
                self.assertIn(name, names, "named as Multiverse names it")
                self.assertEqual(names[name].blueprint, blueprint)
                held.append(name)
        chosen = sorted(data.SHOP_ITEM_NAMES[item] for item in self.world.shop_items)
        self.assertEqual(sorted(held), chosen, "every chosen Multiverse item is in one bundle")


class TestBaseGameBundlesKeepBaseNames(FTLTestBase):

    def test_a_base_game_bundle_names_its_items_as_the_base_game(self) -> None:
        base_names = {data.SHOP_ITEM_NAMES[item] for item in data.SHOP_ITEMS}
        descriptors = self.world.fill_slot_data()["items"]
        bundles = [descriptor for descriptor in descriptors.values() if descriptor["k"] == "bundle"]
        self.assertTrue(bundles)
        for descriptor in bundles:
            for name in descriptor["names"]:
                self.assertIn(name, base_names, "a Multiverse name in a base game seed")


class TestBaseGameRangesUnchanged(FTLTestBase):
    run_default_tests = False

    def test_the_shop_options_reach_the_whole_multiverse_catalogue(self) -> None:
        # The defaults stay the base game's counts; the sliders go as far as Multiverse's catalogue.
        from ..options import ShopAugments, ShopDrones, ShopWeapons
        self.assertEqual((ShopWeapons.range_end, ShopDrones.range_end, ShopAugments.range_end), (120, 25, 23))
        self.assertEqual((ShopWeapons.default, ShopDrones.default, ShopAugments.default), (37, 14, 23))

    def test_ftl_multiverse_offers_every_multiverse_layout(self) -> None:
        from ..options import LayoutCount, VictoriesRequired
        self.assertEqual(VictoriesRequired.range_end, len(data.MV_LAYOUTS))
        self.assertEqual(LayoutCount.range_end, len(data.MV_LAYOUTS))


class TestTooManyLayoutsWithoutMultiverse(FTLTestBase):
    options = {"multiverse": False, "layout_count": 100, "victories_required": 50}

    def test_the_counts_come_down_to_the_base_game(self) -> None:
        self.assertLessEqual(self.world.options.layout_count.value, len(data.LAYOUTS))
        self.assertLessEqual(self.world.options.victories_required.value, len(data.LAYOUTS))


class TestMultiverseAchievements(FTLTestBase):
    options = {"multiverse": True, "multiverse_achievements": True}

    def test_twenty_six_achievements_only_ever_hold_filler(self) -> None:
        from BaseClasses import LocationProgressType
        from Fill import distribute_items_restrictive
        distribute_items_restrictive(self.multiworld)
        mv = [location for location in self.multiworld.get_locations(self.player)
              if location.name.startswith("MV Achievement: ")]
        self.assertEqual(len(mv), len(data.MV_ACHIEVEMENTS_RAW))
        self.assertEqual(len(mv), 26)
        for location in mv:
            self.assertEqual(location.progress_type, LocationProgressType.EXCLUDED, location.name)
            self.assertFalse(location.item.advancement, f"{location.name} holds {location.item.name}")

    def test_the_mod_gets_their_check_keys(self) -> None:
        loc = self.world.fill_slot_data()["loc"]
        self.assertEqual(loc.get("ach:ACH_ACC_DATABASE"), "MV Achievement: Well Informed")


class TestMultiverseAchievementsOff(FTLTestBase):
    options = {"multiverse": True}

    def test_off_by_default(self) -> None:
        names = [location.name for location in self.multiworld.get_locations(self.player)]
        self.assertFalse(any(name.startswith("MV Achievement: ") for name in names))


class TestMultiverseAchievementsNeedMultiverse(FTLTestBase):
    options = {"multiverse_achievements": True}

    def test_the_base_game_ignores_them(self) -> None:
        names = [location.name for location in self.multiworld.get_locations(self.player)]
        self.assertFalse(any(name.startswith("MV Achievement: ") for name in names))


class TestMultiverseRaces(FTLTestBase):
    options = {"multiverse": True}

    def test_each_multiverse_race_has_its_first_crew_check(self) -> None:
        names = {location.name for location in self.multiworld.get_locations(self.player)}
        for _, _, label, _ in data.MV_CREW_RACES:
            self.assertIn(f"First {label} aboard", names)
        self.assertEqual(self.world.fill_slot_data()["loc"].get("crew:orchid"), "First Orchid aboard",
                         "the mod sends crew:<race>, variants included")

    def test_the_rare_races_only_ever_hold_filler(self) -> None:
        from BaseClasses import LocationProgressType
        from Fill import distribute_items_restrictive
        distribute_items_restrictive(self.multiworld)
        rare = {f"First {label} aboard" for _, _, label, hard in data.MV_CREW_RACES if hard}
        common = {f"First {label} aboard" for _, _, label, hard in data.MV_CREW_RACES if not hard}
        self.assertTrue(rare and common)
        for location in self.multiworld.get_locations(self.player):
            if location.name in rare:
                self.assertEqual(location.progress_type, LocationProgressType.EXCLUDED, location.name)
                self.assertFalse(location.item.advancement, f"{location.name} holds {location.item.name}")
            elif location.name in common:
                self.assertNotEqual(location.progress_type, LocationProgressType.EXCLUDED, location.name)


class TestPonyCheckFiller(FTLTestBase):
    options = {"multiverse": True, "pony_check": "filler"}

    def test_the_pony_check_holds_filler_only(self) -> None:
        from BaseClasses import LocationProgressType
        from Fill import distribute_items_restrictive
        distribute_items_restrictive(self.multiworld)
        pony = self.multiworld.get_location("First Pony aboard", self.player)
        self.assertEqual(pony.progress_type, LocationProgressType.EXCLUDED)
        self.assertFalse(pony.item.advancement, pony.item.name)


class TestPonyCheckNormalByDefault(FTLTestBase):
    options = {"multiverse": True}

    def test_the_pony_check_is_a_normal_check(self) -> None:
        from BaseClasses import LocationProgressType
        pony = self.multiworld.get_location("First Pony aboard", self.player)
        self.assertNotEqual(pony.progress_type, LocationProgressType.EXCLUDED)


class TestMultiverseRacesNeedMultiverse(FTLTestBase):
    options = {"crew_checks": True}

    def test_the_base_game_keeps_its_seven_races(self) -> None:
        names = {location.name for location in self.multiworld.get_locations(self.player)}
        self.assertNotIn("First Orchid aboard", names)
        self.assertIn("First Engi aboard", names)


class TestMultiverseRacesFollowCrewChecks(FTLTestBase):
    options = {"multiverse": True, "crew_checks": False}

    def test_no_race_check_without_crew_checks(self) -> None:
        names = {location.name for location in self.multiworld.get_locations(self.player)}
        self.assertNotIn("First Orchid aboard", names)
        self.assertNotIn("First Siren aboard", names)


class TestMultiverseExcludedShips(FTLTestBase):
    options = {"multiverse": True, "layout_count": 28, "excluded_layouts": ["Union Cruiser", "MV Union Cruiser A"]}

    def test_multiverse_ships_can_be_left_out(self) -> None:
        drawn = {layout.display for layout in self.world.selected_layouts}
        self.assertFalse([name for name in drawn if name.startswith("Union Cruiser")], drawn)
        self.assertNotIn("MV Union Cruiser A", drawn)


class TestMultiverseKestrelCannotBeLeftOut(FTLTestBase):
    options = {"multiverse": True, "excluded_layouts": ["MV Kestrel Cruiser"]}
    auto_construct = False

    def test_generation_is_refused_with_a_readable_message(self) -> None:
        from Options import OptionError
        with self.assertRaises(OptionError) as raised:
            self.world_setup()
        self.assertIn("MV Kestrel Cruiser", str(raised.exception))


class TestMultiverseLevelChecksCountTheStartingLevels(FTLTestBase):
    options = {"multiverse": True, "systemsanity": "every_level"}

    def test_the_mv_kestrel_starts_with_shields_2_and_engines_2(self) -> None:
        from BaseClasses import CollectionState
        state = CollectionState(self.multiworld)
        for item in self.multiworld.precollected_items[self.player]:
            state.collect(item, prevent_sweep=True)
        for name in ("MV Kestrel Cruiser Key", "Shields blueprint", "Engines blueprint",
                     "Progressive Shields", "Progressive Shields", "Progressive Engines"):
            state.collect(self.world.create_item(name), prevent_sweep=True)

        def reach(check: str) -> bool:
            return self.multiworld.get_location(check, self.player).can_reach(state)

        self.assertTrue(reach("Shields level 4"), "2 at the start, 2 received")
        self.assertFalse(reach("Shields level 5"))
        self.assertTrue(reach("Engines level 3"), "2 at the start, 1 received")


class TestMagicHatByGroup(FTLTestBase):
    options = {"multiverse": True, "magic_hat": "by_group", "layout_count": 20}

    def test_nine_family_items_cover_every_destination_once(self) -> None:
        hats = [item for item in self.multiworld.itempool if data.ITEMS_BY_NAME[item.name].group == data.GROUP_MAGIC_HAT]
        self.assertEqual(len(hats), 9)
        keys = [key for item in hats for key in data.ITEMS_BY_NAME[item.name].hat]
        self.assertEqual(sorted(keys), sorted(key for key, *_ in data.MAGIC_HAT_DESTINATIONS))
        self.assertTrue(all(item.useful for item in hats))
        descriptor = self.world.fill_slot_data()["items"]["Magic Hat: Hostile Sectors"]
        self.assertEqual(descriptor["k"], "hat")
        self.assertIn("rebel_generic", descriptor["hat"])


class TestMagicHatBySector(FTLTestBase):
    options = {"multiverse": True, "magic_hat": "by_sector", "layout_count": 40}

    def test_one_item_per_destination(self) -> None:
        hats = [item for item in self.multiworld.itempool if data.ITEMS_BY_NAME[item.name].group == data.GROUP_MAGIC_HAT]
        self.assertEqual(len(hats), len(data.MAGIC_HAT_DESTINATIONS))


class TestMagicHatWithoutMultiverse(FTLTestBase):
    options = {"multiverse": False, "magic_hat": "by_sector"}

    def test_no_hat_item_in_the_base_game(self) -> None:
        self.assertFalse(any(data.ITEMS_BY_NAME[item.name].group == data.GROUP_MAGIC_HAT
                             for item in self.multiworld.itempool))


class TestMultiverseEndings(FTLTestBase):
    options = {"multiverse": True, "multiverse_endings": True}

    def test_the_endings_are_checks_and_the_rare_ones_hold_filler(self) -> None:
        names = {location.name: location for location in self.multiworld.get_locations(self.player)}
        self.assertIn("Multiverse Ending: True Ending", names)
        self.assertIn(data.LOCATIONS_BY_NAME["Multiverse Ending: Nexus"].group, data.FILLER_ONLY_GROUPS)
        self.assertNotIn(data.LOCATIONS_BY_NAME["Multiverse Ending: True Ending"].group, data.FILLER_ONLY_GROUPS)


class TestMultiverseEndingsOffByDefault(FTLTestBase):
    options = {"multiverse": True}

    def test_no_ending_check(self) -> None:
        self.assertFalse(any(location.name.startswith("Multiverse Ending")
                             for location in self.multiworld.get_locations(self.player)))


class TestMultiverseQuests(FTLTestBase):
    options = {"multiverse": True, "multiverse_quests": True, "layout_count": 10}

    def test_each_ship_of_the_seed_has_its_quest_holding_filler(self) -> None:
        quests = [location for location in self.multiworld.get_locations(self.player)
                  if location.name.startswith("Multiverse Quest: ")]
        self.assertTrue(quests)
        self.assertTrue(all(data.LOCATIONS_BY_NAME[location.name].group in data.FILLER_ONLY_GROUPS
                            for location in quests))


class TestMultiverseCharacters(FTLTestBase):
    options = {"multiverse": True, "multiverse_characters": True}

    def test_each_character_has_its_filler_only_check(self) -> None:
        from BaseClasses import LocationProgressType
        from Fill import distribute_items_restrictive
        distribute_items_restrictive(self.multiworld)
        recruits = [location for location in self.multiworld.get_locations(self.player)
                    if location.name.startswith("Recruit ")]
        self.assertEqual(len(recruits), len(data.MV_CHARACTERS_RAW))
        self.assertIn("Recruit Turzil", {location.name for location in recruits})
        for location in recruits:
            self.assertEqual(location.progress_type, LocationProgressType.EXCLUDED, location.name)
            self.assertFalse(location.item.advancement, f"{location.name} holds {location.item.name}")
        self.assertEqual(self.world.fill_slot_data()["loc"].get("char:unique_turzil"), "Recruit Turzil")


class TestMultiverseCharactersOffByDefault(FTLTestBase):
    options = {"multiverse": True}

    def test_no_character_check(self) -> None:
        self.assertFalse(any(location.name.startswith("Recruit ")
                             for location in self.multiworld.get_locations(self.player)))


class TestMultiverseIgnoresKestrelKey(FTLTestBase):
    """Multiverse always starts on its own Kestrel: kestrel_key locks nothing there."""

    options = {"multiverse": True, "kestrel_key": True}

    def test_the_mod_is_not_told_the_kestrel_is_locked(self) -> None:
        self.assertFalse(self.world.fill_slot_data()["kestrel_locked"])


class TestMultiverseStartShip(FTLTestBase):
    options = {"multiverse": True, "start_ship": "duskbringer_cruiser"}

    def test_a_multiverse_ship_can_be_the_start(self) -> None:
        self.assertEqual(self.world.start_ship.blueprint, "PLAYER_SHIP_DUSKBRINGER")
        self.assertEqual(self.world.fill_slot_data()["start_ship"], "PLAYER_SHIP_DUSKBRINGER")
        blueprints = {layout.blueprint for layout in self.world.selected_layouts}
        self.assertIn("PLAYER_SHIP_DUSKBRINGER", blueprints, "its Type A is in the seed")
        self.assertIn("PLAYER_SHIP_MVKESTREL", blueprints, "and the MV Kestrel stays")
        start = self.world.precollected_item_names
        self.assertIn(data.SHIP_KEY_NAMES["PLAYER_SHIP_DUSKBRINGER"], start)
        self.assertIn(data.SHIP_KEY_NAMES["PLAYER_SHIP_MVKESTREL"], start)

    def test_the_mod_knows_every_key_in_the_seed(self) -> None:
        descriptors = self.world.fill_slot_data()["items"]
        for name in set(self.world.precollected_item_names) | {item.name for item in self.world.enabled_items}:
            if name.endswith(" Key"):
                self.assertIn(name, descriptors, name)


class TestMultiverseBaseStartShip(FTLTestBase):
    options = {"multiverse": True, "start_ship": "mantis_cruiser"}

    def test_a_base_game_ship_keeps_the_mv_kestrel(self) -> None:
        self.assertEqual(self.world.start_ship.blueprint, "PLAYER_SHIP_MVKESTREL")
