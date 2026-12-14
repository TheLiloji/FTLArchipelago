from __future__ import annotations

from BaseClasses import CollectionState

from .. import data, options, rules
from .bases import FTLTestBase


class TestSectorPassesInKeys(FTLTestBase):
    options = {"sector_locks": True, "sector_passes_in_keys": True, "layout_count": 4, "sector_logic": "strict"}

    def test_no_pass_items_and_three_key_copies_per_layout(self) -> None:
        self.assertEqual(self.world.options.layout_unlocks.value, options.LayoutUnlocks.option_progressive)
        names = [item.name for item in self.multiworld.itempool if item.player == self.player]
        self.assertFalse([name for name in names if name.startswith("Sector Pass (")])
        for ship in {layout.ship for layout in self.world.selected_layouts}:
            key = data.SHIP_KEY_NAMES[ship]
            layouts = options.progressive_layouts(self.world.options, ship)
            held = names.count(key) + list(self.world.precollected_item_names).count(key)
            self.assertEqual(held, 3 * len(layouts), key)

    def test_a_deep_check_waits_for_the_key_copy_carrying_its_pass(self) -> None:
        layout = self.world.selected_layouts[0]
        key = data.SHIP_KEY_NAMES[layout.ship]
        count = len(options.progressive_layouts(self.world.options, layout.ship))
        index = options.progressive_layouts(self.world.options, layout.ship).index(layout)
        deep = next(location for location in self.world.created_locations
                    if location.layout == layout.blueprint and rules.location_depth(location, False) == 6)
        rule = rules._sector_lock_rule(self.world, deep, [layout])
        state = CollectionState(self.multiworld)
        for name in rules.layout_requirements(self.world, layout):
            if name != key:
                state.collect(self.world.create_item(name), True)
        state.prog_items[self.player][key] = count + index
        self.assertFalse(rule(state), "one copy short of the first pass")
        state.prog_items[self.player][key] = count + index + 1
        self.assertTrue(rule(state), "the copy giving this layout's first pass")

    def test_the_mod_is_told_what_each_copy_gives(self) -> None:
        slot = self.world.fill_slot_data()
        layout = self.world.selected_layouts[0]
        key = data.SHIP_KEY_NAMES[layout.ship]
        descriptor = slot["items"][key] if "items" in slot else None
        bps = descriptor["bps"] if descriptor else list(options.key_copies(self.world.options, layout.ship))
        self.assertIn("pass:" + layout.blueprint, bps)
        passes = slot["logic"]["passes"][layout.blueprint]
        self.assertEqual(passes["k"], key)
        self.assertEqual(len(passes["n"]), 2)


class TestSectorPassesInKeysWithoutLocks(FTLTestBase):
    options = {"sector_passes_in_keys": True}

    def test_does_nothing(self) -> None:
        self.assertFalse(options.passes_in_keys(self.world.options))
        self.assertNotEqual(self.world.options.layout_unlocks.value, options.LayoutUnlocks.option_progressive)
