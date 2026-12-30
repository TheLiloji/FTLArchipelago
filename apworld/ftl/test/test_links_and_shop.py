from __future__ import annotations

import os
import random
import subprocess
import sys
from unittest import mock

from BaseClasses import ItemClassification

from .. import data, items, options, pricing
from .bases import FTLTestBase


class TestShopItemsOff(FTLTestBase):
    options = {"shop_weapons": 0, "shop_drones": 0, "shop_augments": 0}

    def test_no_shop_item_is_created(self) -> None:
        created = [item for item in self.world.enabled_items if item.kind == data.KIND_SHOP]
        self.assertEqual(created, [])

    def test_slot_data_says_nothing_is_locked(self) -> None:
        slot_data = self.world.fill_slot_data()
        self.assertEqual(slot_data["shop"].get("baseline", []), [])


class TestShopItemsLocked(FTLTestBase):
    options = {
        "shop_weapons": 20, "shop_drones": 10, "shop_augments": 0,
        "shop_unlock_mode": "locked", "weapon_bundle_size": 1, "drone_bundle_size": 1, "augment_bundle_size": 1,
        "shop_item_delivery": True,
        "sectorsanity": "full",
    }

    def test_exactly_the_requested_number_is_drawn(self) -> None:
        self.assertEqual(len(self.world.shop_items), 30)

    def test_every_drawn_object_can_actually_appear_in_a_shop(self) -> None:
        for shop_item in self.world.shop_items:
            self.assertGreater(shop_item.rarity, 0, shop_item.blueprint)

    def test_the_mod_is_told_what_is_locked(self) -> None:
        slot_data = self.world.fill_slot_data()
        baseline = slot_data["shop"]["baseline"]
        self.assertEqual(len(baseline), 30)
        self.assertEqual(
            sorted(baseline), sorted(item.blueprint for item in self.world.shop_items)
        )

    def test_every_locked_object_has_an_item_that_unlocks_it(self) -> None:
        slot_data = self.world.fill_slot_data()
        descriptors = slot_data["items"]
        unlockable = {
            descriptor["bp"] for descriptor in descriptors.values()
            if descriptor["k"] == data.KIND_SHOP
        }
        for blueprint in slot_data["shop"]["baseline"]:
            self.assertIn(blueprint, unlockable, blueprint)

    def test_shop_items_are_never_progression(self) -> None:
        for item in self.world.enabled_items:
            if item.kind == data.KIND_SHOP:
                self.assertEqual(item.classification, "useful", item.name)


class TestShopItemFamilies(FTLTestBase):
    options = {"shop_weapons": 37, "shop_drones": 0, "shop_augments": 0}

    def test_only_the_chosen_family_is_drawn(self) -> None:
        families = {item.family for item in self.world.shop_items}
        self.assertEqual(families, {"weapon"})

    def test_asking_for_more_than_exists_is_not_an_error(self) -> None:
        self.assertEqual(len(self.world.shop_items), len(data.SHOP_ITEMS_BY_FAMILY["weapon"]))


class TestLinks(FTLTestBase):
    options = {
        "death_link": True,
        "death_link_trigger": "crew_death",
        "death_link_effect": "varied",
        "energy_link": True,
        "trap_link": True,
    }

    def test_links_reach_the_mod_with_the_field_names_the_lua_expects(self) -> None:
        links = self.world.fill_slot_data()["links"]
        self.assertEqual(links["death"]["enabled"], True)
        self.assertEqual(links["death"]["trigger"], "crew_death")
        self.assertEqual(links["death"]["effect"], "varied")
        self.assertEqual(links["energy"]["enabled"], True)
        self.assertEqual(links["trap"]["enabled"], True)

    def test_crew_the_clone_bay_brings_back_is_not_a_death_by_default(self) -> None:
        self.assertIs(self.world.fill_slot_data()["links"]["death"]["cloned"], False)

    def test_the_old_trigger_names_still_read(self) -> None:
        from ..options import DeathLinkTrigger

        for old_name in ("run_lost", "hull_destroyed_only", "any_crew_death"):
            self.assertIn(f"alias_{old_name}", dir(DeathLinkTrigger), old_name)

    def test_the_default_covers_both_kinds_of_death(self) -> None:
        from ..options import DeathLinkTrigger

        self.assertEqual(DeathLinkTrigger.default, DeathLinkTrigger.option_both)

    def test_death_link_trigger_is_a_string_and_not_an_index(self) -> None:
        links = self.world.fill_slot_data()["links"]
        self.assertIsInstance(links["death"]["trigger"], str)
        self.assertIsInstance(links["death"]["effect"], str)


class TestLinksCountingClonedCrew(FTLTestBase):
    options = {"death_link": True, "death_link_cloned_crew": True}

    def test_the_mod_is_told_to_count_cloned_crew(self) -> None:
        self.assertIs(self.world.fill_slot_data()["links"]["death"]["cloned"], True)


class TestLinksOff(FTLTestBase):
    options = {"death_link": False, "energy_link": False, "trap_link": False}

    def test_everything_is_off_by_default(self) -> None:
        links = self.world.fill_slot_data()["links"]
        self.assertEqual(links["death"]["enabled"], False)
        self.assertEqual(links["energy"]["enabled"], False)
        self.assertEqual(links["trap"]["enabled"], False)


class TestSelectionIsReproducible(FTLTestBase):
    options = {"shop_weapons": 15, "shop_drones": 0, "shop_augments": 0}

    def test_the_same_options_and_seed_give_the_same_objects(self) -> None:
        first = [
            item.blueprint
            for item in items.selected_shop_items(self.world.options, random.Random(1234))
        ]
        second = [
            item.blueprint
            for item in items.selected_shop_items(self.world.options, random.Random(1234))
        ]
        self.assertEqual(first, second)
        self.assertTrue(first, "the selection is empty: the test would pass for nothing")

    def test_two_processes_choose_the_same_objects(self) -> None:
        snippet = (
            "import os, sys, random;"
            "sys.path.insert(0, os.environ['AP_SOURCE']);"
            "sys.path.append(os.path.join(os.environ['AP_ROOT'], 'lib', 'library.zip'));"
            "sys.path.append(os.path.join(os.environ['AP_ROOT'], 'lib'));"
            "os.chdir(os.environ['AP_SOURCE']);"
            "import types;"
            "stub = types.ModuleType('bsdiff4.core');"
            "stub.diff = stub.patch = lambda *a, **k: b'';"
            "sys.modules['bsdiff4.core'] = stub;"
            "from worlds.ftl import data, items;"
            "from worlds.ftl.options import ShopWeapons, ShopDrones, ShopAugments;"
            "o = types.SimpleNamespace("
            "shop_weapons=ShopWeapons(15),"
            "shop_drones=ShopDrones(0),"
            "shop_augments=ShopAugments(0));"
            "print(','.join(i.blueprint for i in "
            "items.selected_shop_items(o, random.Random(1234))))"
        )
        outputs = []
        for seed in ("0", "1"):
            env = dict(os.environ, PYTHONHASHSEED=seed)
            result = subprocess.run(
                [sys.executable, "-c", snippet], env=env, capture_output=True, text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr[-800:])
            outputs.append(result.stdout.strip())
        self.assertTrue(outputs[0], "empty selection: the test would pass for nothing")
        self.assertEqual(
            outputs[0], outputs[1],
            "two processes draw different objects: there is a `set` somewhere in the path, "
            "and two generations of the same seed would not give the same world",
        )

    def test_the_selection_is_sorted_for_readability(self) -> None:
        chosen = self.world.shop_items
        self.assertEqual(
            list(chosen), sorted(chosen, key=lambda item: (item.family, item.slot))
        )


class TestShopChecks(FTLTestBase):

    options = {"layout_count": 28, "shop_checks": 12, "systemsanity": "first_install", "shop_by_sector": True,
               "shop_per_ship": "off"}

    def test_exactly_the_requested_number_exists(self) -> None:
        shop = [
            location for location in self.multiworld.get_locations(self.player)
            if location.name.startswith("Archipelago Shop ")
        ]
        self.assertEqual(len(shop), 12)

    def test_they_are_reachable_from_the_start(self) -> None:
        state = self.multiworld.get_all_state(False)
        for location in self.multiworld.get_locations(self.player):
            if location.name.startswith("Archipelago Shop "):
                self.assertTrue(location.can_reach(state), location.name)

    def test_their_check_keys_are_what_the_mod_sends(self) -> None:
        keys = self.world.fill_slot_data()["loc"]
        for slot in range(1, 13):
            self.assertIn(f"shop:{slot}", keys)
        self.assertNotIn("shop:13", keys)

    def test_the_mod_is_told_how_many_slots_it_has(self) -> None:
        shop = self.world.fill_slot_data()["shop"]
        self.assertEqual(shop["slots"], 12)


class TestShopChecksOff(FTLTestBase):
    options = {"layout_count": 28, "shop_checks": 0, "archives": 0, "archives_required": 0, "systemsanity": "first_install"}

    def test_no_shop_location_exists(self) -> None:
        shop = [
            location for location in self.multiworld.get_locations(self.player)
            if location.name.startswith("Archipelago Shop ")
        ]
        self.assertEqual(shop, [])

    def test_the_mod_is_told_there_are_none(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["shop"]["slots"], 0)



def shop_hints(test, slots):
    hint_data: dict[int, dict[int, str]] = {}
    test.world.extend_hint_information(hint_data)
    found = hint_data.get(test.player, {})
    return [found.get(test.multiworld.get_location(f"Archipelago Shop {slot}", test.player).address)
            for slot in slots]


class TestShopPrices(FTLTestBase):

    options = {"layout_count": 28, "shop_checks": 12, "systemsanity": "first_install", "shop_by_sector": True,
               "shop_per_ship": "off"}

    def test_every_slot_is_priced_by_importance_and_sphere(self) -> None:
        from Fill import distribute_items_restrictive

        distribute_items_restrictive(self.multiworld)
        offers = self.world.fill_slot_data()["shop"]["offers"]
        self.assertEqual(len(offers), 12, "one price for every shop slot")
        for key, offer in offers.items():
            self.assertTrue(key.startswith("shop:"), key)
            self.assertGreater(offer["price"], 0, f"{key} must never be free")
            placed = self.multiworld.get_location(f"Archipelago Shop {key[5:]}", self.player).item
            self.assertEqual(offer["kind"], pricing.importance(placed))
            self.assertGreaterEqual(offer["sphere"], 1, "Archipelago counts the spheres of checks from 1")
            depth = max((offer["sphere"] - 1) or 1, data.shop_sector(int(key[5:])))
            self.assertEqual(offer["price"], pricing.price(pricing.price_tier(placed), depth))

    def test_a_later_sector_sells_dearer_than_the_first(self) -> None:
        from Fill import distribute_items_restrictive

        distribute_items_restrictive(self.multiworld)
        offers = self.world.fill_slot_data()["shop"]["offers"]
        for key, offer in offers.items():
            sector = data.shop_sector(int(key[5:]))
            placed = self.multiworld.get_location(f"Archipelago Shop {key[5:]}", self.player).item
            tier = pricing.price_tier(placed)
            self.assertGreaterEqual(offer["price"], pricing.price(tier, sector), f"{key} is in sector {sector}")
            if sector == data.SHOP_SECTORS:
                self.assertGreater(offer["price"], pricing.price(tier, 1), f"{key}: sector 7 costs more than sector 1")

    def test_an_important_item_always_costs_more_than_filler(self) -> None:
        for sphere in range(0, 12):
            self.assertGreater(pricing.price("progression", sphere), pricing.price("useful", 30))
            self.assertGreater(pricing.price("useful", sphere), pricing.price("filler", 30))

    def test_the_price_rises_with_the_sphere_up_to_a_cap(self) -> None:
        prices = [pricing.price("progression", sphere) for sphere in range(1, 30)]
        self.assertEqual(prices, sorted(prices))
        self.assertEqual(prices[-1], pricing.PRICE_CAP["progression"])

    def test_the_mod_falls_back_on_the_same_base_prices(self) -> None:
        import re
        from pathlib import Path

        lua = (Path(__file__).resolve().parents[3] / "mod" / "ArchipelagoFTL" / "data" / "archipelago"
               / "shopgift.lua").read_text(encoding="utf-8")
        table = re.search(r"local BASE_PRICE = \{([^}]*)\}", lua)
        self.assertIsNotNone(table, "the mod no longer has readable fallback prices")
        mod = {key: int(value) for key, value in re.findall(r"(\w+) = (\d+)", table.group(1))}
        self.assertEqual(mod, {kind: price for kind, price in pricing.BASE_PRICE.items() if kind != "bundle"},
                         "the mod is never told \"bundle\": a bundle's offer says progression")


class TestVictoryCollectsTheLayout(FTLTestBase):

    def test_on_by_default_and_told_to_the_mod(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["options"]["victory_collects_layout"], 1)


class TestVictoryCollectsTheLayoutOff(FTLTestBase):
    options = {"victory_collects_layout": False}

    def test_the_mod_is_told(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["options"]["victory_collects_layout"], 0)


class TestVictoryCollectsEverything(FTLTestBase):
    options = {"victory_collects_layout": "everything"}

    def test_the_mod_is_told(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["options"]["victory_collects_layout"], 2)


class TestShopBySector(FTLTestBase):
    options = {"shop_checks": 14, "sector_logic": "standard", "layout_count": 28, "shop_by_sector": True,
               "shop_per_ship": "off"}

    def test_each_slot_belongs_to_a_sector_from_one_to_seven(self) -> None:
        self.assertEqual([data.shop_sector(slot) for slot in range(1, 16)],
                         [1, 2, 3, 4, 5, 6, 7, 1, 2, 3, 4, 5, 6, 7, 1])
        self.assertEqual(self.world.fill_slot_data()["shop"]["sectors"], data.SHOP_SECTORS)

    def test_a_deep_package_waits_for_the_blueprints_of_its_sector(self) -> None:
        state = self.multiworld.state.copy()
        for name in ("Kestrel Cruiser Key",):
            state.collect(self.world.create_item(name), True)
        self.assertTrue(self.multiworld.get_location("Archipelago Shop 1", self.player).can_reach(state))
        self.assertFalse(self.multiworld.get_location("Archipelago Shop 6", self.player).can_reach(state))
        for system in ("Shields", "Engines", "Oxygen", "Weapon Control"):
            state.collect(self.world.create_item(f"{system} blueprint"), True)
        self.assertFalse(self.multiworld.get_location("Archipelago Shop 6", self.player).can_reach(state),
                         "sector 6 also wants two shield layers")
        for _ in range(2):
            state.collect(self.world.create_item("Progressive Shields"), True)
        self.assertTrue(self.multiworld.get_location("Archipelago Shop 6", self.player).can_reach(state))


class TestShopNotBySector(FTLTestBase):
    options = {"shop_checks": 14, "sector_logic": "standard", "shop_by_sector": False, "shop_per_ship": "off"}

    def test_the_whole_shop_is_open_from_the_start(self) -> None:
        self.assertNotIn("sectors", self.world.fill_slot_data()["shop"])
        self.assertEqual(shop_hints(self, (1, 6)), [None, None], "sold everywhere: hints add nothing")
        state = self.multiworld.state.copy()
        self.assertTrue(self.multiworld.get_location("Archipelago Shop 6", self.player).can_reach(state))


class TestShopPerClass(FTLTestBase):
    options = {"layout_count": 28, "shop_checks": 30, "shop_per_ship": "per_class", "shop_by_sector": True}

    def region(self, slot: int) -> str:
        return self.multiworld.get_location(f"Archipelago Shop {slot}", self.player).parent_region.name

    def test_each_package_is_flown_to_by_one_ship(self) -> None:
        owners = self.world.fill_slot_data()["shop"]["owners"]
        self.assertEqual(owners, [ship.blueprint for ship in data.SHIPS])
        self.assertEqual(self.world.fill_slot_data()["shop"]["per"], "per_class")
        self.assertEqual(self.region(1), "Lanius Cruiser A")
        self.assertEqual(self.region(7), "Lanius Cruiser A", "a whole round of sectors per ship")
        self.assertEqual(self.region(8), "Engi Cruiser A")

    def test_hints_say_which_ship_and_sector_sell_a_package(self) -> None:
        self.assertEqual(shop_hints(self, (1, 7, 8)),
                         ["Lanius Cruiser, sector 1", "Lanius Cruiser, sector 7", "Engi Cruiser, sector 1"])


class TestShopPerLayout(FTLTestBase):
    options = {"layout_count": 28, "shop_checks": 30, "shop_per_ship": "per_layout", "shop_by_sector": False}

    def test_each_package_belongs_to_one_layout(self) -> None:
        owners = self.world.fill_slot_data()["shop"]["owners"]
        self.assertEqual(len(owners), len(data.LAYOUTS))
        for slot in (1, 2, 3):
            region = self.multiworld.get_location(f"Archipelago Shop {slot}", self.player).parent_region.name
            self.assertEqual(region, data.LAYOUTS_BY_BLUEPRINT[owners[slot - 1]].display)

    def test_hints_name_the_layout_without_a_sector(self) -> None:
        owners = self.world.fill_slot_data()["shop"]["owners"]
        self.assertEqual(shop_hints(self, (1, 2)),
                         [data.LAYOUTS_BY_BLUEPRINT[owners[0]].display, data.LAYOUTS_BY_BLUEPRINT[owners[1]].display])


class TestShopForEveryShip(FTLTestBase):
    options = {"shop_checks": 30, "shop_per_ship": "off"}

    def test_the_whole_shop_is_for_every_ship(self) -> None:
        self.assertNotIn("owners", self.world.fill_slot_data()["shop"])
        region = self.multiworld.get_location("Archipelago Shop 1", self.player).parent_region.name
        self.assertEqual(region, "Menu")


class TestBundles(FTLTestBase):

    def test_bundles_replace_the_single_weapons_drones_and_augments(self) -> None:
        groups = {data.ITEMS_BY_NAME[item.name].group for item in self.multiworld.itempool}
        self.assertIn(data.GROUP_BUNDLES, groups)
        for single in (data.GROUP_SHOP_WEAPONS, data.GROUP_SHOP_DRONES, data.GROUP_SHOP_AUGMENTS):
            self.assertNotIn(single, groups)

    def test_each_bundle_holds_its_share_and_together_they_hold_every_chosen_item(self) -> None:
        descriptors = self.world.fill_slot_data()["items"]
        for family, size in (("weapon", 3), ("drone", 2), ("augment", 3)):
            label = data.BUNDLE_LABELS[family]
            held = []
            for name, descriptor in descriptors.items():
                if name.startswith(label + " "):
                    self.assertEqual(descriptor["k"], "bundle")
                    self.assertLessEqual(len(descriptor["bps"]), size)
                    self.assertEqual(len(descriptor["bps"]), len(descriptor["names"]))
                    held.extend(descriptor["bps"])
            chosen = [item.blueprint for item in self.world.shop_items if item.family == family]
            self.assertEqual(sorted(held), sorted(chosen), f"{label}s hold each chosen {family} once")

    def test_a_bundle_is_priced_as_an_important_package(self) -> None:
        bundle = next(item for item in self.multiworld.itempool
                      if data.ITEMS_BY_NAME[item.name].group == data.GROUP_BUNDLES)
        self.assertEqual(pricing.importance(bundle), "progression")
        self.assertEqual(pricing.price(pricing.price_tier(bundle), 1), 45, "but the first sector stays affordable")
        self.assertEqual(pricing.price(pricing.price_tier(bundle), 99), 120)
        self.assertGreater(pricing.price(pricing.price_tier(bundle), 1), pricing.price("useful", 1))


class TestNoBundles(FTLTestBase):
    options = {"weapon_bundle_size": 1, "drone_bundle_size": 1, "augment_bundle_size": 1}

    def test_size_one_keeps_every_item_on_its_own(self) -> None:
        groups = {data.ITEMS_BY_NAME[item.name].group for item in self.multiworld.itempool}
        self.assertNotIn(data.GROUP_BUNDLES, groups)
        self.assertIn(data.GROUP_SHOP_WEAPONS, groups)



class TestTheSpoilerStatesTheShopSize(FTLTestBase):

    def test_packages_and_their_total_price_are_written(self) -> None:
        import io
        from Fill import distribute_items_restrictive
        distribute_items_restrictive(self.multiworld)
        handle = io.StringIO()
        self.world.write_spoiler_header(handle)
        offers = self.world._shop_offers()
        self.assertIn(f"{len(offers)} packages", handle.getvalue())
        self.assertIn(f"{sum(offer['price'] for offer in offers.values())} scrap in all", handle.getvalue())
        self.assertGreater(len(offers), 0)


class TestALargeShopIsAnnounced(FTLTestBase):

    options = {"sectorsanity": "disabled", "ship_achievements": False, "general_achievements": "disabled"}
    auto_construct = False

    def test_the_host_is_told_the_game_moved_into_the_shop(self) -> None:
        # The test runner disables warnings: the call itself is watched.
        import logging
        from unittest import mock
        with mock.patch.object(logging.getLogger("FTL"), "warning") as warning:
            self.world_setup()
        said = [call.args[0] for call in warning.call_args_list]
        self.assertTrue(any("Archipelago shop holds" in line for line in said), said)


class TestAnUsualShopIsNotAnnounced(FTLTestBase):

    auto_construct = False

    def test_the_default_options_say_nothing_about_the_shop(self) -> None:
        import logging
        from unittest import mock
        with mock.patch.object(logging.getLogger("FTL"), "warning") as warning:
            self.world_setup()
        said = [call.args[0] for call in warning.call_args_list]
        self.assertFalse(any("Archipelago shop holds" in line for line in said), said)


class TestItemClassesForTheJournal(FTLTestBase):
    options = {"trap_chance": 30, "shop_per_ship": "off"}
    # About ten filler slots at 30 %: one draw in fifty has no trap at all (seen on Windows). A seed with one.
    fixed_seed = 1

    def test_each_item_tells_the_mod_its_class_in_this_seed(self) -> None:
        descriptors = self.world.fill_slot_data()["items"]
        expected = {"p": ItemClassification.progression, "u": ItemClassification.useful,
                    "t": ItemClassification.trap}
        seen = set()
        for item in self.multiworld.get_items():
            if item.player != self.player or item.name not in descriptors:
                continue
            code = descriptors[item.name]["c"]
            seen.add(code)
            if code == "f":
                self.assertEqual(item.classification, ItemClassification.filler, item.name)
            else:
                self.assertTrue(item.classification & expected[code], item.name)
        self.assertTrue({"p", "u", "t", "f"} <= seen, seen)


class TestCrewLinkOffByDefault(FTLTestBase):
    options = {"death_link": True}

    def test_no_crew_list_without_crew_link(self) -> None:
        self.assertNotIn("crew", self.world.fill_slot_data()["links"]["death"])


class TestCrewLink(FTLTestBase):
    options = {"death_link": True, "death_link_trigger": "crew-link-both"}

    def test_the_hyphenated_names_read(self) -> None:
        self.assertEqual(self.world.options.death_link_trigger.current_key, "crew_link_both")

    def test_only_players_with_death_link_and_never_this_slot(self) -> None:
        names = {1: "Tester", 2: "Nina", 3: "Berserker", 4: "Mika"}
        with mock.patch.object(type(self.multiworld), "player_ids", new=property(lambda _: (1, 2, 3, 4))), \
                mock.patch.object(self.multiworld, "get_player_name", side_effect=names.get), \
                mock.patch.object(type(self.world), "_has_death_link", lambda _, player: player == 3):
            crew = self.world._links_for_the_mod()["death"]["crew"]
        self.assertEqual(crew, [{"slot": 3, "name": "Berserker", "death_link": True}])

    def test_a_world_without_the_option_counts_as_off(self) -> None:
        self.assertFalse(self.world._has_death_link(99))
        self.assertIs(self.world._has_death_link(self.player), True)


class TestShopGrowsForEveryShip(FTLTestBase):
    options = {"layout_count": 28, "shop_checks": 20}

    def test_by_default_every_ship_has_a_package_at_each_archipelago_beacon(self) -> None:
        shop = self.world.fill_slot_data()["shop"]
        self.assertEqual(shop["per"], "per_class", "the shop is split by ship by default")
        self.assertEqual(shop["sectors"], data.SHOP_SECTORS)
        self.assertEqual(shop["slots"], data.SHOP_SECTORS * len(shop["owners"]), "20 packages grow to 7 per ship")
        sold = {(data.shop_owner(slot, len(shop["owners"]), True), data.shop_sector(slot))
                for slot in range(1, shop["slots"] + 1)}
        self.assertEqual(len(sold), len(shop["owners"]) * data.SHOP_SECTORS)


class TestShopGrowsForEveryLayoutWithoutSectors(FTLTestBase):
    options = {"layout_count": 28, "shop_checks": 5, "shop_per_ship": "per_layout", "shop_by_sector": False}

    def test_each_layout_gets_one_package(self) -> None:
        self.assertGreaterEqual(self.world.options.shop_checks.value, len(data.LAYOUTS))


class TestShopBySectorByDefault(FTLTestBase):
    options = {"shop_checks": 14, "sector_logic": "standard"}

    def test_a_deep_package_waits_for_its_sector(self) -> None:
        self.assertIn("sectors", self.world.fill_slot_data()["shop"])
        state = self.multiworld.state.copy()
        self.assertFalse(self.multiworld.get_location("Archipelago Shop 6", self.player).can_reach(state),
                         "the shop is no longer all in sphere 1")


def _pool_count(test: FTLTestBase, name: str) -> int:
    return sum(1 for item in test.multiworld.itempool if item.player == test.player and item.name == name)


class _RunStartCopies(FTLTestBase):
    copies = 2
    options = {"weapon_bundle_size": 1, "drone_bundle_size": 1, "shop_weapons": 10, "shop_drones": 4,
               "crew_members": True}

    def test_weapons_drones_and_crew_come_in_the_asked_copies(self) -> None:
        weapon = next(item for item in self.world.enabled_items if item.group == data.GROUP_SHOP_WEAPONS)
        drone = next(item for item in self.world.enabled_items if item.group == data.GROUP_SHOP_DRONES)
        self.assertEqual(_pool_count(self, weapon.name), self.copies, weapon.name)
        self.assertEqual(_pool_count(self, drone.name), self.copies, drone.name)
        for item in self.world.enabled_items:
            if item.group == data.GROUP_CREW_MEMBERS and item.tiers:
                expected = self.copies + (1 if item.skill else 0)
                # Extra crew members are spares: a full seed may leave some out, never asks for more.
                self.assertEqual(options.item_copies(self.world.options, item), expected, item.name)
                self.assertLessEqual(_pool_count(self, item.name), expected, item.name)

    def test_the_mod_is_told(self) -> None:
        self.assertEqual(self.world.fill_slot_data()["options"]["run_start_copies"], self.copies)


class TestRunStartCopiesOne(_RunStartCopies):
    copies = 1
    options = {**_RunStartCopies.options, "run_start_copies": 1}


class TestRunStartCopiesThree(_RunStartCopies):
    copies = 3
    options = {**_RunStartCopies.options, "run_start_copies": 3}


class TestRunStartCopiesInBundles(FTLTestBase):
    options = {"run_start_copies": 3, "shop_weapons": 9, "weapon_bundle_size": 3}

    def test_each_bundle_comes_three_times(self) -> None:
        self.assertEqual(_pool_count(self, "Weapon Bundle 1"), 3)
