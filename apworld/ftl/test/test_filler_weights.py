from __future__ import annotations

from .. import data, items
from .bases import FTLTestBase

FILLER = [name for _, name, _, _, _ in data.FILLER_RAW]
TRAPS = [name for _, name, _, _ in data.TRAPS_RAW]


def pool_names(test: FTLTestBase, group: list[str]) -> list[str]:
    return [item.name for item in test.multiworld.itempool if item.player == test.player and item.name in group]


class TestFillerWeightsChooseTheFiller(FTLTestBase):
    options = {"minimum_filler": 60, "trap_chance": 0,
               "filler_weights": {name: (100 if name == "Hull Repair" else 0) for name in FILLER}}

    def test_only_hull_repairs_fill_the_seed(self) -> None:
        names = pool_names(self, FILLER)
        self.assertGreaterEqual(len(names), 10)
        self.assertEqual(set(names), {"Hull Repair"})


class TestTrapWeightsChooseTheTraps(FTLTestBase):
    options = {"minimum_filler": 40, "trap_chance": 100,
               "trap_weights": {"Fire Trap": 5, "Rebel Fleet Trap": 0}}

    def test_a_trap_at_zero_never_comes_and_one_left_out_keeps_its_default(self) -> None:
        names = pool_names(self, TRAPS)
        self.assertGreaterEqual(len(names), 10)
        self.assertNotIn("Rebel Fleet Trap", names)
        self.assertGreater(len(set(names)), 2, "the traps the YAML left out still come")


class TestWeightsAllZeroFallBackOnTheDefaults(FTLTestBase):
    options = {"minimum_filler": 40, "filler_weights": {name: 0 for name in FILLER}}

    def test_the_seed_still_has_filler(self) -> None:
        self.assertGreaterEqual(len(pool_names(self, FILLER)), 10)
        defaults = [item for item in data.ITEMS if item.name in FILLER] if hasattr(data, "ITEMS") else []
        if defaults:
            self.assertEqual(items.chosen_weights(defaults, {name: 0 for name in FILLER}),
                             [item.weight for item in defaults])
