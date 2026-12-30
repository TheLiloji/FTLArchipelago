from __future__ import annotations

import os

from BaseClasses import CollectionState
from Fill import distribute_items_restrictive
from test.bases import WorldTestBase

from .. import FTLWorld, data


class FTLTestBase(WorldTestBase):
    game = data.GAME_NAME
    world: FTLWorld
    # A fixed multiworld seed for a test that needs a given draw; FTL_TEST_SEED replays a failure seen elsewhere.
    fixed_seed: int | None = None

    def world_setup(self, seed: int | None = None) -> None:
        if seed is None:
            seed = self.fixed_seed
        if seed is None and os.environ.get("FTL_TEST_SEED"):
            seed = int(os.environ["FTL_TEST_SEED"])
        super().world_setup(seed)

    # A failure names the multiworld seed, so a random draw that breaks a test can be replayed (FTL_TEST_SEED=...).
    def _callTestMethod(self, method) -> None:
        try:
            super()._callTestMethod(method)
        except AssertionError as error:
            multiworld = getattr(self, "multiworld", None)
            seed = getattr(multiworld, "seed", None)
            if seed is None:
                raise
            raise AssertionError(f"{error} [multiworld seed {seed}, replay with FTL_TEST_SEED={seed}]") from error

    def world_setup(self, *args, **kwargs) -> None:
        # Multiverse is on by default in this game: the tests written for the base game keep it off.
        self.options = {"multiverse": False, **self.options}
        super().world_setup(*args, **kwargs)

    def addressed_locations(self):
        return [
            location for location in self.multiworld.get_locations(self.player)
            if location.address is not None
        ]

    def event_locations(self):
        return [
            location for location in self.multiworld.get_locations(self.player)
            if location.address is None
        ]

    def test_the_seed_can_be_beaten_by_playing_it(self) -> None:
        if not self.run_default_tests:
            self.skipTest("class without options: nothing generated to check")
        if not getattr(self, "auto_construct", True):
            self.skipTest("class testing a generation refusal: no world built")
        distribute_items_restrictive(self.multiworld)
        state = CollectionState(self.multiworld)
        state.sweep_for_advancements()
        self.assertTrue(
            self.multiworld.has_beaten_game(state, self.player),
            "the goal stays out of reach starting from nothing: the seed cannot be finished",
        )
