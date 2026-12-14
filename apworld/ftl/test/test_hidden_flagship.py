from __future__ import annotations

from BaseClasses import CollectionState

from .. import data, rules
from .bases import FTLTestBase


def pool_count(test: FTLTestBase) -> int:
    return sum(1 for item in test.multiworld.itempool
               if item.player == test.player and item.name == data.FLAGSHIP_ITEM_NAME)


class TestHiddenFlagshipOff(FTLTestBase):
    options = {}

    def test_no_coordinates_and_nothing_waits_for_them(self) -> None:
        self.assertEqual(pool_count(self), 0)
        self.assertFalse(any(rules.needs_flagship_coordinates(self.world, location)
                             for location in self.world.created_locations))


class TestHiddenFlagshipInPool(FTLTestBase):
    options = {"hidden_flagship": "in_pool", "sector_logic": "strict"}

    def test_one_item_in_the_pool_and_no_hint(self) -> None:
        self.assertEqual(pool_count(self), 1)
        self.assertNotIn(data.FLAGSHIP_ITEM_NAME, self.world.options.start_hints.value)

    def test_the_goal_and_sector_8_wait_for_the_coordinates(self) -> None:
        state = CollectionState(self.multiworld)
        for item in self.multiworld.itempool:
            if item.player == self.player and item.name != data.FLAGSHIP_ITEM_NAME:
                state.collect(item, True)
        goal = self.world.get_location(self.world.goal_location_name)
        self.assertFalse(goal.can_reach(state), "everything but the coordinates: no Flagship")
        deep = [location for location in self.world.created_locations
                if rules.needs_flagship_coordinates(self.world, location)]
        self.assertTrue(deep, "sector 8 checks wait for the coordinates")
        shallow = next(location for location in self.world.created_locations
                       if not rules.needs_flagship_coordinates(self.world, location)
                       and rules.location_depth(location, bool(self.world.options.shop_by_sector)) == 7)
        self.assertFalse(self.world.get_location(deep[0].name).can_reach(state))
        self.assertTrue(self.world.get_location(shallow.name).can_reach(state), "sector 7 does not")
        state.collect(self.world.create_item(data.FLAGSHIP_ITEM_NAME), True)
        self.assertTrue(goal.can_reach(state))

    def test_the_mod_is_told_and_sees_the_item_in_the_logic(self) -> None:
        slot = self.world.fill_slot_data()
        self.assertEqual(slot["options"]["hidden_flagship"], 1)
        ways = [way for entry in slot["logic"]["checks"].values() for way in entry["ways"]]
        self.assertTrue(any(data.FLAGSHIP_ITEM_NAME in way["i"] for way in ways))


class TestHiddenFlagshipWithHint(FTLTestBase):
    options = {"hidden_flagship": "with_hint"}

    def test_the_coordinates_are_hinted_from_the_start(self) -> None:
        self.assertEqual(pool_count(self), 1)
        self.assertIn(data.FLAGSHIP_ITEM_NAME, self.world.options.start_hints.value)


class TestFlagshipSabotageItems(FTLTestBase):
    options = {"flagship_sabotage_items": 3}

    def test_as_many_items_as_the_option_and_the_mod_is_told(self) -> None:
        count = sum(1 for item in self.multiworld.itempool
                    if item.player == self.player and item.name == data.SABOTAGE_ITEM_NAME)
        self.assertEqual(count, 3)
        self.assertEqual(self.world.fill_slot_data()["options"]["flagship_sabotage_items"], 3)


class TestFlagshipSabotageItemsOff(FTLTestBase):
    options = {}

    def test_none_by_default(self) -> None:
        self.assertFalse(any(item.name == data.SABOTAGE_ITEM_NAME for item in self.multiworld.itempool))
