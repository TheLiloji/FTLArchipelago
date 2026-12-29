from __future__ import annotations

from typing import TYPE_CHECKING

from BaseClasses import Item, ItemClassification
from Options import OptionError

from . import data, locations, rules
from . import options as ftl_options

if TYPE_CHECKING:  # pragma: no cover
    from . import FTLWorld


class FTLItem(Item):
    game = data.GAME_NAME


CLASSIFICATIONS: dict[str, ItemClassification] = {
    "progression": ItemClassification.progression,
    "progression_skip_balancing": ItemClassification.progression_skip_balancing,
    "useful": ItemClassification.useful,
    "filler": ItemClassification.filler,
    "trap": ItemClassification.trap,
}

ITEM_NAME_TO_ID: dict[str, int] = {item.name: item.code for item in data.ITEMS}


def effective_classification(world: "FTLWorld", item: data.Item) -> str:
    if item.name in getattr(world, "system_unlocks", {}):
        return "progression"
    if item.group == data.GROUP_SYSTEM_LEVELS:
        options = getattr(world, "options", None)
        if options is not None and item.system in rules.systems_whose_levels_the_rules_read(options):
            return "progression"
        return item.classification
    if item.group == data.GROUP_SHIP_SYSTEM_LEVELS:
        if getattr(world, "created_locations", None) and item.name in rules.upgrades_the_rules_read(world):
            return "progression"
        return item.classification
    if item.group != data.GROUP_BLUEPRINTS:
        return item.classification
    plan = getattr(world, "logic", None)
    if plan is None:
        return item.classification
    return item.classification if item.name in plan.progression_blueprints else "useful"


def create_item(world: "FTLWorld", name: str) -> FTLItem:
    if name == data.VICTORY_ITEM_NAME:
        return FTLItem(name, ItemClassification.progression, None, world.player)
    item = data.ITEMS_BY_NAME.get(name)
    if item is None:
        raise OptionError(f"FTL: '{name}' is not an item of this world.")
    classification = CLASSIFICATIONS[effective_classification(world, item)]
    return FTLItem(name, classification, item.code, world.player)


def selected_shop_items(options, rng) -> tuple[data.ShopItem, ...]:
    requested = {
        "weapon": options.shop_weapons.value,
        "drone": options.shop_drones.value,
        "augment": options.shop_augments.value,
    }

    chosen: list[data.ShopItem] = []
    for family, count in requested.items():
        if count <= 0:
            continue
        catalogue = data.MV_SHOP_ITEMS_BY_FAMILY if locations.multiverse(options) else data.SHOP_ITEMS_BY_FAMILY
        pool = list(catalogue.get(family, ()))
        if len(pool) <= count:
            chosen.extend(pool)
        else:
            chosen.extend(rng.sample(pool, count))
    return tuple(sorted(chosen, key=lambda item: (item.family, item.slot)))


MV_SHOP_ITEMS_BY_BLUEPRINT: dict[str, data.ShopItem] = {item.blueprint: item for item in data.MV_SHOP_ITEMS}


def shop_item_named(options, blueprint: str) -> data.ShopItem:
    """A shop item of the seed's catalogue by its blueprint (Universal Tracker rebuilds the draws from slot_data)."""
    if locations.multiverse(options):
        return MV_SHOP_ITEMS_BY_BLUEPRINT[blueprint]
    return data.SHOP_ITEMS_BY_BLUEPRINT[blueprint]


def bundled_families(options, shop_items, rng=None) -> dict[str, list[tuple[data.ShopItem, ...]]]:
    bundles: dict[str, list[tuple[data.ShopItem, ...]]] = {}
    for family in data.SHOP_FAMILIES:
        size = ftl_options.bundle_size(options, family)
        if size <= 1:
            continue
        members = [item for item in shop_items if item.family == family]
        if rng is not None:
            rng.shuffle(members)
        bundles[family] = [tuple(members[start:start + size]) for start in range(0, len(members), size)]
    return bundles


def enabled_items(options, shop_items: tuple[data.ShopItem, ...] = ()) -> tuple[data.Item, ...]:
    layouts = {layout.blueprint for layout in locations.selected_layouts(options)}
    ships = locations.selected_ships(options)
    systems = locations.available_systems(options)
    ship_room = locations.ship_systems(options)
    per_ship = bool(options.progressive_systems_per_ship)
    layout_items = options.layout_unlocks in (options.layout_unlocks.option_items,
                                              options.layout_unlocks.option_independent)
    shop_names = {data.SHOP_ITEM_NAMES[item] for item in shop_items}
    bundle_counts = {family: len(chunk) for family, chunk in bundled_families(options, shop_items).items()}

    kept: list[data.Item] = []
    for item in data.ITEMS:
        group = item.group
        if item.system not in systems and group in (
                data.GROUP_BLUEPRINTS, data.GROUP_SYSTEM_LEVELS, data.GROUP_HEAD_STARTS):
            continue
        if group == data.GROUP_SHIP_KEYS:
            if item.ship in ships:
                kept.append(item)
        elif group == data.GROUP_SHIP_LAYOUTS:
            if layout_items and item.blueprint in layouts:
                kept.append(item)
        elif group == data.GROUP_BLUEPRINTS:
            if options.system_blueprints:
                kept.append(item)
        elif group == data.GROUP_SYSTEM_LEVELS:
            if options.progressive_systems and not per_ship:
                kept.append(item)
        elif group == data.GROUP_SHIP_SYSTEM_LEVELS:
            if options.progressive_systems and per_ship and item.system in ship_room.get(item.ship, ()):
                kept.append(item)
        elif group in (data.GROUP_HEAD_STARTS, data.GROUP_BONUSES):
            if options.head_starts:
                kept.append(item)
        elif group == data.GROUP_CREW_MEMBERS:
            if options.crew_members:
                kept.append(item)
        elif group == data.GROUP_ARCHIVES:
            if options.archives.value > 0:
                kept.append(item)
        elif group == data.GROUP_FILLER:
            kept.append(item)
        elif group == data.GROUP_TRAPS:
            if options.trap_chance.value > 0:
                kept.append(item)
        elif group in (data.GROUP_SHOP_WEAPONS, data.GROUP_SHOP_DRONES, data.GROUP_SHOP_AUGMENTS):
            if item.name in shop_names and ftl_options.bundle_size(options, item.family) == 1:
                kept.append(item)
        elif group == data.GROUP_MAGIC_HAT:
            mode = options.magic_hat
            wanted = {mode.option_by_group: "by_group", mode.option_by_sector: "by_sector"}.get(mode.value)
            if locations.multiverse(options) and item.family == wanted:
                kept.append(item)
        elif group == data.GROUP_SECTOR_PASSES:
            if options.sector_locks and item.blueprint in layouts and not ftl_options.passes_in_keys(options):
                kept.append(item)
        elif group == data.GROUP_FLAGSHIP:
            if options.hidden_flagship:
                kept.append(item)
        elif group == data.GROUP_SABOTAGE:
            if options.flagship_sabotage_items.value > 0:
                kept.append(item)
        elif group == data.GROUP_BUNDLES:
            if int(item.name.rsplit(" ", 1)[1]) <= bundle_counts.get(item.family, 0):
                kept.append(item)
        else:  # pragma: no cover
            raise ValueError(
                f"{item.name!r} belongs to group {group!r}, which items.enabled_items does not "
                "know how to filter"
            )
    covered = set(system_unlocks(kept, options).values())
    return tuple(item for item in kept if item.name not in covered)


def system_unlocks(enabled, options) -> dict[str, str]:
    """Progressive Unlocks the System: each Progressive item of the seed, and the blueprint its first copy gives."""
    if not (options.progressive_unlocks_system and options.system_blueprints and options.progressive_systems):
        return {}
    return {
        item.name: data.BLUEPRINT_ITEM_NAMES[item.system]
        for item in enabled
        if item.group in (data.GROUP_SYSTEM_LEVELS, data.GROUP_SHIP_SYSTEM_LEVELS)
        and item.system in data.BLUEPRINT_ITEM_NAMES
    }


# Nice to have but not needed: when a seed has far more items than checks, these go first instead of
# growing the Archipelago shop.
SPARE_GROUPS = (data.GROUP_HEAD_STARTS, data.GROUP_BONUSES, data.GROUP_CREW_MEMBERS)


def _is_spare(item: data.Item, rank: int) -> bool:
    # The first crew member of each race always stays: with crew_members on, a run must meet some.
    return item.group in SPARE_GROUPS and not (item.group == data.GROUP_CREW_MEMBERS and rank == 0)


def filler_like_items(world: "FTLWorld") -> int:
    """The crew members kept by _is_spare: extras like filler, they take filler slots before growing the shop."""
    return sum(
        1 for item in world.enabled_items
        if item.count and item.group == data.GROUP_CREW_MEMBERS
        and not effective_classification(world, item).startswith("progression")
    )


def filler_floor(world: "FTLWorld") -> int:
    return max(0, world.options.minimum_filler.value - filler_like_items(world))


def spare_items(world: "FTLWorld") -> int:
    return sum(
        1 for item in world.enabled_items
        if item.count and item.group in SPARE_GROUPS
        and not effective_classification(world, item).startswith("progression")
        for rank in range(ftl_options.item_copies(world.options, item))
        if _is_spare(item, rank)
    )


def items_wanting_a_place(world: "FTLWorld") -> int:
    options = world.options
    total = 0
    for item in world.enabled_items:
        if item.count == 0 or item.group in (data.GROUP_FILLER, data.GROUP_TRAPS):
            continue
        total += options.archives.value if item.group == data.GROUP_ARCHIVES else ftl_options.item_copies(options, item)
    return total - len(world.precollected_item_names)


# Excluded checks only take filler: there must be at least one filler item for each.
def reserved_filler(world: "FTLWorld") -> int:
    excluded = sum(1 for location in world.created_locations if ftl_options.filler_only(world.options, location))
    return max(filler_floor(world), excluded)


def build_item_pool(world: "FTLWorld") -> list[FTLItem]:
    options = world.options
    capacity = len(world.multiworld.get_unfilled_locations(world.player))
    precollected = list(world.precollected_item_names)

    required: list[str] = []
    optional: list[tuple[int, str]] = []

    for item in world.enabled_items:
        if item.count == 0:
            continue
        copies = ftl_options.item_copies(options, item)
        if item.group == data.GROUP_ARCHIVES:
            copies = options.archives.value
        while item.name in precollected and copies > 0:
            precollected.remove(item.name)
            copies -= 1
        if copies <= 0:
            continue
        if effective_classification(world, item).startswith("progression"):
            required.extend([item.name] * copies)
        else:
            optional.extend((_is_spare(item, rank), rank, item.name) for rank in range(copies))

    # Filler-only locations (rare Multiverse checks) take no progression: they do not count as room for it.
    capacity_for_progression = capacity - sum(
        1 for location in world.created_locations if ftl_options.filler_only(options, location))
    if len(required) > capacity_for_progression:
        raise OptionError(
            f"FTL: {len(required)} progression items for only {capacity_for_progression} locations. This "
            "combination of options creates more required items than there are checks. Turn on "
            "sectorsanity or the achievements, or turn off the system blueprints."
        )

    world.random.shuffle(optional)
    optional.sort(key=lambda entry: (entry[0], entry[1]))
    room = capacity - len(required)
    room -= min(reserved_filler(world), room)
    kept_optional = [name for _, _, name in optional[:room]]

    # Filler-only checks take filler or traps, never a useful item: make room for enough of them.
    excluded = sum(1 for location in world.created_locations if ftl_options.filler_only(options, location))

    def excludable(name: str) -> bool:
        return effective_classification(world, data.ITEMS_BY_NAME[name]) in ("filler", "trap")

    short = (excluded - (capacity - len(required) - len(kept_optional))
             - sum(1 for name in kept_optional if excludable(name)))
    for index in range(len(kept_optional) - 1, -1, -1):
        if short <= 0:
            break
        if not excludable(kept_optional[index]):
            del kept_optional[index]
            short -= 1

    filler_needed = capacity - len(required) - len(kept_optional)
    pool_names = required + kept_optional + roll_filler(world, filler_needed)
    return [create_item(world, name) for name in pool_names]


def chosen_weights(items: list, chosen: dict) -> list[int]:
    """The YAML's weights, the default for an item it leaves out; all at 0 falls back on the defaults."""
    weights = [int(chosen.get(item.name, item.weight)) for item in items]
    if items and sum(weights) <= 0:
        return [item.weight for item in items]
    return weights


def roll_filler(world: "FTLWorld", count: int) -> list[str]:
    if count <= 0:
        return []

    filler = [item for item in world.enabled_items if item.group == data.GROUP_FILLER]
    traps = [item for item in world.enabled_items if item.group == data.GROUP_TRAPS]
    filler_names = [item.name for item in filler]
    filler_weights = chosen_weights(filler, world.options.filler_weights.value)
    trap_names = [item.name for item in traps]
    trap_weights = chosen_weights(traps, world.options.trap_weights.value)
    trap_chance = world.options.trap_chance.value

    names: list[str] = []
    for _ in range(count):
        if trap_names and world.random.random() * 100 < trap_chance:
            names.append(world.random.choices(trap_names, trap_weights)[0])
        else:
            names.append(world.random.choices(filler_names, filler_weights)[0])
    return names
