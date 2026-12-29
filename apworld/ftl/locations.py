from __future__ import annotations

from BaseClasses import Location

from . import data
from . import options as ftl_options
from .options import Goal, apply_sector_floor, excluded_layouts


class FTLLocation(Location):
    game = data.GAME_NAME


MENU_REGION = "Menu"

GOAL_LOCATION = "Mission Accomplished"

MILESTONE_SECTORS = (5, 8)

_ACHIEVEMENT_TIERS_BY_LEVEL: dict[int, tuple[str, ...]] = {
    0: (),
    1: (data.TIER_GENERAL,),
    2: (data.TIER_GENERAL, data.TIER_DISTANCE),
    3: (data.TIER_GENERAL, data.TIER_DISTANCE, data.TIER_FEATS, data.TIER_DIFFICULTY),
}

LOCATION_NAME_TO_ID: dict[str, int] = {loc.name: loc.code for loc in data.LOCATIONS}


def region_name(layout: data.Layout) -> str:
    return layout.display


def entrance_name(layout: data.Layout) -> str:
    return f"Fly the {layout.display}"


def multiverse(options) -> bool:
    return bool(getattr(options, "multiverse", False))


def always_unlocked(options) -> tuple[str, ...]:
    return data.MV_ALWAYS_UNLOCKED_LAYOUTS if multiverse(options) else ftl_options.always_unlocked_layouts(options)


def cruiser_region(ship: str) -> str:
    return data.SHIPS_BY_BLUEPRINT[ship].display


# Systems every FTL layout starts with (Engines, Piloting...): their Install check would always be free.
ON_EVERY_SHIP: frozenset[str] = frozenset.intersection(*(frozenset(layout.start_systems) for layout in data.LAYOUTS))
MV_ON_EVERY_SHIP: frozenset[str] = frozenset.intersection(
    *(frozenset(layout.start_systems) for layout in data.MV_LAYOUTS))


def on_every_ship(options) -> frozenset[str]:
    return MV_ON_EVERY_SHIP if multiverse(options) else ON_EVERY_SHIP


def allowed_layouts(options) -> tuple[data.Layout, ...]:
    if options.ship_layouts == options.ship_layouts.option_type_a_only:
        highest_variant = 0
    elif options.ship_layouts == options.ship_layouts.option_up_to_type_b:
        highest_variant = 1
    else:
        highest_variant = 2
    pool = data.MV_LAYOUTS if multiverse(options) else data.LAYOUTS
    excluded = excluded_layouts(options)
    return tuple(layout for layout in pool
                 if layout.variant <= highest_variant and layout.blueprint not in excluded)


def selected_layouts(options) -> tuple[data.Layout, ...]:
    drawn = getattr(options, "drawn_layouts", None)
    return tuple(layout for layout in allowed_layouts(options) if drawn is None or layout.blueprint in drawn)


def selected_ships(options) -> frozenset[str]:
    return frozenset(layout.ship for layout in selected_layouts(options))


def available_systems(options) -> frozenset[str]:
    return frozenset(system for layout in selected_layouts(options)
                     for system in (*layout.start_systems, *layout.empty_slots))


def ship_systems(options) -> dict[str, set[str]]:
    room: dict[str, set[str]] = {}
    for layout in selected_layouts(options):
        room.setdefault(layout.ship, set()).update(layout.start_systems, layout.empty_slots)
    return room


def draw_layouts(options, rng, forced: tuple[str, ...], wanted: int) -> frozenset[str] | None:
    # A Type B or C only comes with its ship's Type A: the hangar opens a ship by its Type A.
    allowed = allowed_layouts(options)
    if wanted >= len(allowed):
        return None
    picked = set(forced)
    picked.update(data.LAYOUTS_BY_BLUEPRINT[blueprint].ship for blueprint in forced)
    if options.goal == Goal.option_ship_victory_count:
        bases = [layout.blueprint for layout in allowed if layout.variant == 0 and layout.blueprint not in picked]
        required = options.victories_required.value
        represented = sum(layout.variant == 0 and layout.blueprint in picked for layout in allowed)
        picked.update(rng.sample(bases, max(0, required - represented)))
    while len(picked) < wanted:
        eligible = [
            layout.blueprint for layout in allowed
            if layout.blueprint not in picked and (layout.variant == 0 or layout.ship in picked)
        ]
        picked.add(rng.choice(eligible))
    return frozenset(picked)


def selected_sectors(options) -> tuple[int, ...]:
    if options.sectorsanity == options.sectorsanity.option_disabled:
        return ()
    if options.sectorsanity == options.sectorsanity.option_milestones:
        chosen: tuple[int, ...] = MILESTONE_SECTORS
    else:
        chosen = tuple(range(1, data.SECTOR_COUNT + 1))
    return apply_sector_floor(options, chosen)


def selected_locations(options) -> tuple[data.Location, ...]:
    layouts = {layout.blueprint for layout in selected_layouts(options)}
    ships = selected_ships(options)
    every_ship = ships >= {ship.blueprint for ship in data.SHIPS}
    systems = available_systems(options)
    per_ship = bool(options.systemsanity_per_ship)
    ship_room = ship_systems(options)
    ship_start: dict[str, set[str]] = {}
    for layout in selected_layouts(options):
        ship_start.setdefault(layout.ship, set()).update(layout.start_systems)
    sectors = set(selected_sectors(options))
    tiers = set(_ACHIEVEMENT_TIERS_BY_LEVEL[options.general_achievements.value])
    cross_run = bool(options.cross_run_achievements)
    ship_mode = options.goal == Goal.option_ship_victory_count

    # Systems every layout starts with: their Install check would be free. Not every_ship, the bool above.
    free_systems = on_every_ship(options)
    kept: list[data.Location] = []
    for location in data.LOCATIONS:
        if location.group in (data.GROUP_SECTORS, data.GROUP_VICTORIES):
            if location.sector is not None and location.sector not in sectors:
                continue
            if (location.layout is None and ship_mode and location.ship in ships
                    or location.layout is not None and not ship_mode and location.layout in layouts):
                kept.append(location)
        elif location.group == data.GROUP_SHOP_SLOTS:
            if location.shop_slot is not None and location.shop_slot <= options.shop_checks.value:
                kept.append(location)
        elif location.group == data.GROUP_SYSTEMS:
            mode = options.systemsanity.value
            if mode == options.systemsanity.option_disabled or location.system not in systems:
                continue
            if location.level == 1 and (per_ship or location.system in free_systems):
                continue
            if location.level == 1 or mode == options.systemsanity.option_every_level:
                kept.append(location)
        elif location.group == data.GROUP_SHIP_SYSTEMS:
            if options.systemsanity == options.systemsanity.option_disabled or not per_ship:
                continue
            room = ship_room.get(location.ship, set()) - ship_start.get(location.ship, set())
            if location.system in room:
                kept.append(location)
        elif location.group == data.GROUP_CREW:
            if options.crew_checks:
                kept.append(location)
        elif location.group in (data.GROUP_MV_CREW, data.GROUP_MV_CREW_RARE):
            if multiverse(options) and options.crew_checks:
                kept.append(location)
        elif location.group == data.GROUP_FIGHTS:
            # Cumulative fights use the same checks as per_run ones, only counted across runs.
            per_run = options.combat_checks_mode != options.combat_checks_mode.option_per_sector
            if per_run and location.ship in ships and (location.fight or 0) <= options.combat_checks.value:
                kept.append(location)
        elif location.group == data.GROUP_REACTOR:
            if options.reactor_checks:
                kept.append(location)
        elif location.group == data.GROUP_BEACONS:
            if (location.fight or 0) <= options.beacon_checks.value:
                kept.append(location)
        elif location.group == data.GROUP_BLUE_CHOICES:
            if (location.fight or 0) <= options.blue_choice_checks.value:
                kept.append(location)
        elif location.group == data.GROUP_EVENTS:
            if (location.fight or 0) <= options.event_checks.value:
                kept.append(location)
        elif location.group == data.GROUP_SECTOR_FIGHTS:
            per_sector = options.combat_checks_mode == options.combat_checks_mode.option_per_sector
            if (per_sector and options.combat_checks.value > 0 and location.ship in ships
                    and (location.fight or 0) <= options.fights_per_sector.value):
                kept.append(location)
        elif location.group == data.GROUP_SHIP_ACHIEVEMENTS:
            needed = data.ACHIEVEMENT_LAYOUT.get(location.achievement or "")
            if needed is not None and needed not in layouts:
                continue
            if options.ship_achievements and location.ship in ships:
                kept.append(location)
        elif location.group == data.GROUP_GENERAL_ACHIEVEMENTS:
            if location.tier not in tiers:
                continue
            if location.achievement in data.CROSS_RUN_ACHIEVEMENTS and not cross_run:
                continue
            if location.achievement == "ACH_UNLOCK_ALL" and not every_ship:
                continue
            kept.append(location)
        elif location.group == data.GROUP_MV_ACHIEVEMENTS:
            if multiverse(options) and options.multiverse_achievements:
                kept.append(location)
        elif location.group == data.GROUP_MV_QUESTS:
            if multiverse(options) and options.multiverse_quests and location.ship in ships:
                kept.append(location)
        elif location.group in (data.GROUP_MV_ENDINGS, data.GROUP_MV_ENDINGS_RARE):
            if multiverse(options) and options.multiverse_endings:
                kept.append(location)
        elif location.group == data.GROUP_MV_CHARACTERS:
            if multiverse(options) and options.multiverse_characters:
                kept.append(location)
        else:  # pragma: no cover
            raise ValueError(
                f"{location.name!r} belongs to group {location.group!r}, which "
                "locations.selected_locations does not know how to filter"
            )
    return tuple(kept)


def shop_owners(options) -> tuple[data.Layout, ...]:
    mode = options.shop_per_ship
    if mode == mode.option_per_layout:
        return selected_layouts(options)
    if mode == mode.option_per_class:
        return tuple(layout for layout in selected_layouts(options) if layout.variant == 0)
    return ()


def shop_place(location: data.Location, options) -> str | None:
    """Where an Archipelago shop slot is sold in this seed (ship, sector), for hints: None when anywhere."""
    if location.shop_slot is None:
        return None
    parts: list[str] = []
    owners = shop_owners(options)
    if owners:
        owner = owners[data.shop_owner(location.shop_slot, len(owners), bool(options.shop_by_sector))]
        per_class = options.shop_per_ship == options.shop_per_ship.option_per_class
        parts.append(data.SHIPS_BY_BLUEPRINT[owner.ship].display if per_class else owner.display)
    if options.shop_by_sector:
        parts.append(f"sector {data.shop_sector(location.shop_slot)}")
    return ", ".join(parts) or None


def region_of(location: data.Location, options=None) -> str:
    if location.shop_slot is not None and options is not None:
        owners = shop_owners(options)
        if owners:
            owner = owners[data.shop_owner(location.shop_slot, len(owners), bool(options.shop_by_sector))]
            return region_name(owner)
    needed = data.ACHIEVEMENT_LAYOUT.get(location.achievement or "")
    if needed is not None:
        return region_name(data.LAYOUTS_BY_BLUEPRINT[needed])
    if location.layout is not None:
        return region_name(data.LAYOUTS_BY_BLUEPRINT[location.layout])
    if location.ship is not None:
        if options is not None and options.goal == Goal.option_ship_victory_count:
            return cruiser_region(location.ship)
        return region_name(data.LAYOUTS_BY_BLUEPRINT[location.ship])
    return MENU_REGION


def location_plan(options) -> dict[str, dict[str, int]]:
    plan: dict[str, dict[str, int]] = {MENU_REGION: {}}
    for layout in selected_layouts(options):
        plan[region_name(layout)] = {}
    if options.goal == Goal.option_ship_victory_count:
        for ship in sorted(selected_ships(options)):
            plan[cruiser_region(ship)] = {}
    for location in selected_locations(options):
        plan[region_of(location, options)][location.name] = location.code
    return plan
