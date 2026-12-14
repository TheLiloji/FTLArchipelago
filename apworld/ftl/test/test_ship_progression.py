from BaseClasses import CollectionState

from .. import data, rules
from .bases import FTLTestBase


class TestShipProgression(FTLTestBase):
    options = {
        "goal": "ship_victory_count",
        "victories_required": 2,
        "layout_count": 28,
        "layout_unlocks": "progressive",
        "sector_logic": "none",
        "archives": 0,
        "archives_required": 0,
    }

    def state_with_keys(self, **counts: int) -> CollectionState:
        state = CollectionState(self.multiworld)
        for ship, copies in counts.items():
            name = data.SHIP_KEY_NAMES[f"PLAYER_SHIP_{ship}"]
            for _ in range(copies):
                state.collect(self.world.create_item(name), prevent_sweep=True)
        return state

    def test_two_layouts_of_one_cruiser_do_not_meet_the_goal(self) -> None:
        goal = rules._goal_rule(self.world)
        self.assertFalse(goal(self.state_with_keys(HARD=2)))
        self.assertTrue(goal(self.state_with_keys(HARD=1, ROCK=1)))

    def test_shared_checks_and_layout_specific_achievement(self) -> None:
        sector = self.world.get_location("Rock Cruiser: Reach sector 2")
        victory = self.world.get_location("Rock Cruiser: Defeat the Flagship")
        ancestry = self.world.get_location("Rock Cruiser: Ancestry")
        with_type_a = self.state_with_keys(ROCK=1)
        self.assertTrue(sector.can_reach(with_type_a))
        self.assertTrue(victory.can_reach(with_type_a))
        self.assertFalse(ancestry.can_reach(with_type_a))
        self.assertTrue(ancestry.can_reach(self.state_with_keys(ROCK=3)))
        slot = self.world.fill_slot_data()
        self.assertIn("ship_progression", slot["kinds_required"])
        self.assertIn("cruiser:PLAYER_SHIP_ROCK:victory", slot["loc"])
        self.assertNotIn("PLAYER_SHIP_ROCK_3:victory", slot["loc"])


class TestShipProgressionLayoutDraw(FTLTestBase):
    options = {"goal": "ship_victory_count", "victories_required": 6, "layout_count": 2}

    def test_small_layout_pool_reserves_distinct_cruisers(self) -> None:
        layouts = self.world.selected_layouts
        self.assertEqual(len(layouts), 6)
        self.assertEqual(len({layout.ship for layout in layouts}), 6)


class TestShipProgressionTurnsOffWhatGoesByLayout(FTLTestBase):
    options = {"goal": "ship_victory_count", "victories_required": 2, "sector_locks": True, "sector_skip": True,
               "shop_per_ship": "per_layout"}

    def test_layout_bound_options_give_way(self) -> None:
        self.assertFalse(self.world.options.sector_locks)
        self.assertFalse(self.world.options.sector_skip)
        self.assertEqual(self.world.options.shop_per_ship.value, self.world.options.shop_per_ship.option_per_class)


class TestShipProgressionIsForTheBaseGame(FTLTestBase):
    options = {"goal": "ship_victory_count", "victories_required": 2, "multiverse": True}

    def test_multiverse_counts_layouts_instead(self) -> None:
        self.assertEqual(self.world.options.goal.value, self.world.options.goal.option_victory_count)
