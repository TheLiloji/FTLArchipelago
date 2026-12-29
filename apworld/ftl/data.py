from __future__ import annotations

from dataclasses import dataclass

try:
    from .data_mv import (MV_ACHIEVEMENTS_RAW, MV_LAYOUT_EMPTY_SLOTS_RAW, MV_LAYOUT_START_LEVELS_RAW,
                          MV_LAYOUT_SYSTEMS_RAW, MV_SHIPS_RAW,
                          MV_SHOP_ITEMS_RAW, MV_CHARACTERS_RAW)
except ImportError:  # loaded on its own by the tools and the id tests
    import sys
    from pathlib import Path

    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from data_mv import (MV_ACHIEVEMENTS_RAW, MV_LAYOUT_EMPTY_SLOTS_RAW, MV_LAYOUT_START_LEVELS_RAW,
                         MV_LAYOUT_SYSTEMS_RAW, MV_SHIPS_RAW,
                         MV_SHOP_ITEMS_RAW, MV_CHARACTERS_RAW)

CONTRACT_VERSION = 3

# The Multiverse build is its own game, so a multiworld can hold base game and Multiverse players together.
GAME_NAME = "FTL Multiverse"

SECTOR_CHECK_FORMAT = "{layout}:sector:{sector}"
SHOP_CHECK_FORMAT = "shop:{slot}"
VICTORY_CHECK_FORMAT = "{layout}:victory"
ACHIEVEMENT_CHECK_FORMAT = "ach:{achievement}"
SYSTEM_CHECK_FORMAT = "sys:{system}"
CREW_CHECK_FORMAT = "crew:{race}"
SYSTEM_LEVEL_CHECK_FORMAT = "sys:{system}:{level}"
SHIP_SYSTEM_CHECK_FORMAT = "{ship}:sys:{system}"
FIGHT_CHECK_FORMAT = "{ship}:fight:{n}"
SECTOR_FIGHT_CHECK_FORMAT = "{ship}:sfight:{sector}:{n}"
EVENT_CHECK_FORMAT = "event:{n}"
REACTOR_CHECK_FORMAT = "reactor:{n}"
BEACON_CHECK_FORMAT = "beacons:{n}"
BLUE_CHOICE_CHECK_FORMAT = "blue:{n}"

KIND_SHIP = "ship"
KIND_CAP = "cap"
# Not an item kind: a seed where the first Progressive item unlocks its system asks the mod to know it.
KIND_CAP_UNLOCK = "cap_unlock"
# Required by seeds with cruiser-wide checks and goal credit.
KIND_SHIP_PROGRESSION = "ship_progression"
KIND_START = "start"
KIND_FILLER = "filler"
KIND_TRAP = "trap"
KIND_SHOP = "shop"
KIND_WEAPON = "weapon"
KIND_DRONE = "drone"
KIND_AUGMENT = "augment"
KIND_ARCHIVE = "archive"
KIND_CREW = "crew"
KIND_BUNDLE = "bundle"
# A Sector Pass (sector_locks): "bp" names the layout it lets past sectors 4 and 7.
KIND_PASS = "pass"
# hidden_flagship: without it, no ship can leave sector 7 for the Flagship.
KIND_FLAGSHIP = "flagship"
# flagship_sabotage_items: each copy weakens the Flagship one step more (on top of flagship_sabotage).
KIND_SABOTAGE = "sabotage"
# A Type B or C that needs no ship key (layout_unlocks: independent). A mod that does not know it refuses the seed.
KIND_LAYOUT = "layout"
# A ship key that comes once per layout (layout_unlocks: progressive): "bps" lists what each copy gives, in order.
KIND_PROGRESSIVE_SHIP = "progressive_ship"
# A Magic Hat item: "hat" lists the destinations it opens (Multiverse).
KIND_HAT = "hat"
# Not an item kind: a seed with beacon checks needs a mod that counts beacons, an older one refuses it.
KIND_BEACON_CHECKS = "beacon_checks"
# Not an item kind either: a seed with blue choice checks needs a mod that sees them.
KIND_BLUE_CHOICES = "blue_choices"

KINDS_IMPLEMENTED = (
    KIND_SHIP, KIND_CAP, KIND_START, KIND_FILLER, KIND_TRAP,
    KIND_SHOP, KIND_WEAPON, KIND_DRONE, KIND_AUGMENT, KIND_ARCHIVE, KIND_CREW, KIND_BUNDLE, KIND_LAYOUT,
    KIND_PROGRESSIVE_SHIP, KIND_HAT, KIND_PASS,
    KIND_CAP_UNLOCK,
    KIND_BEACON_CHECKS,
    KIND_BLUE_CHOICES,
    KIND_SHIP_PROGRESSION,
    KIND_FLAGSHIP,
    KIND_SABOTAGE,
)

REACTOR_TARGET = "reactor"

LAYOUT_SUFFIXES = ("", "_2", "_3")
LAYOUT_LETTERS = ("A", "B", "C")

SECTOR_COUNT = 8

ALWAYS_UNLOCKED_LAYOUTS = ("PLAYER_SHIP_HARD",)
MV_ALWAYS_UNLOCKED_LAYOUTS = ("PLAYER_SHIP_MVKESTREL",)

CROSS_RUN_ACHIEVEMENTS = ("ACH_SCRAP", "ACH_SHIPS", "ACH_UNLOCK_ALL")

# Ship achievements that only one layout makes fair: Ancestry is mostly luck without the Crystal crew
# member the Rock C starts with. Logic asks for that layout, and the check is left out when it is not in the seed.
ACHIEVEMENT_LAYOUT: dict[str, str] = {"ACH_ROCK_CRYSTAL": "PLAYER_SHIP_ROCK_3"}

BASE_ID = 0x46544C00
ITEM_ID_BASE = BASE_ID
LOCATION_ID_BASE = BASE_ID + 100_000

ITEM_OFFSET_SHIP_KEY = 0
ITEM_OFFSET_LAYOUT_B = 1_000
ITEM_OFFSET_LAYOUT_C = 2_000
ITEM_OFFSET_BLUEPRINT = 3_000
ITEM_OFFSET_SYSTEM_LEVEL = 4_000
ITEM_OFFSET_HEAD_START = 5_000
ITEM_OFFSET_BONUS = 6_000
ITEM_OFFSET_FILLER = 7_000
ITEM_OFFSET_TRAP = 8_000
ITEM_OFFSET_SHOP_WEAPON = 9_000
ITEM_OFFSET_SHOP_DRONE = 10_000
ITEM_OFFSET_SHOP_AUGMENT = 11_000
ITEM_OFFSET_ARCHIVE = 12_000
ITEM_OFFSET_CREW = 13_000
ITEM_OFFSET_SHIP_SYSTEM_LEVEL = 14_000
ITEM_OFFSET_BUNDLE = 16_000
ITEM_OFFSET_SECTOR_PASS = 17_000
ITEM_OFFSET_MV_SHOP_WEAPON = 20_000
ITEM_OFFSET_MV_SHOP_DRONE = 21_000
ITEM_OFFSET_MV_SHOP_AUGMENT = 22_000
ITEM_OFFSET_MV_MAGIC_HAT = 23_000
ITEM_OFFSET_FLAGSHIP = 18_000

LOCATION_OFFSET_SECTOR = 0
LOCATION_OFFSET_VICTORY = 10_000
LOCATION_OFFSET_SHIP_ACH = 20_000
LOCATION_OFFSET_GENERAL_ACH = 30_000
LOCATION_OFFSET_SHOP = 40_000
LOCATION_OFFSET_SYSTEM = 50_000
LOCATION_OFFSET_CREW = 60_000
LOCATION_OFFSET_SHIP_SYSTEM = 70_000
# Taken by the Multiverse achievements on the Multiverse branch, already released there: never reuse it.
LOCATION_OFFSET_MV_ACH = 80_000
LOCATION_OFFSET_MV_ENDING = 107_000
LOCATION_OFFSET_MV_QUEST = 108_000
LOCATION_OFFSET_MV_CHARACTER = 110_000
LOCATION_OFFSET_FIGHT = 90_000
LOCATION_OFFSET_SECTOR_FIGHT = 100_000
LOCATION_OFFSET_EVENT = 105_000
LOCATION_OFFSET_REACTOR = 106_000
LOCATION_OFFSET_BEACONS = 109_000
# Ship Victories (goal ship_victory_count): sector and Flagship checks shared by a cruiser's layouts.
LOCATION_OFFSET_CRUISER_SECTOR = 111_000
LOCATION_OFFSET_CRUISER_VICTORY = 112_000
LOCATION_OFFSET_BLUE_CHOICES = 113_000

# Combat checks: the first fights a ship wins in a run, at most this many per ship.
MAX_FIGHTS_PER_SHIP = 10
# Combat checks per sector: the first fights won in each sector of a run, at most this many per sector.
MAX_FIGHTS_PER_SECTOR = 5
# Archipelago events: the packages the relay and pirate events hand out, their own checks before the shop's.
MAX_EVENT_CHECKS = 20
# Reactor checks: the reactor power reached in a run, and the sector a run usually has it by.
REACTOR_THRESHOLDS = ((10, 2), (15, 4), (20, 6), (25, 7))
# Beacon checks: beacons explored across every run of the seed, every BEACON_STEP of them.
BEACON_STEP = 25
MAX_BEACON_CHECKS = 10
# Blue choice checks: blue event choices picked across every run of the seed, one per beacon at most.
MAX_BLUE_CHOICE_CHECKS = 10

MAX_ACHIEVEMENTS_PER_SHIP = 10

MAX_SHOP_SLOTS = 400

# Sectors 1 to 7 have an Archipelago beacon; the Last Stand has none.
SHOP_SECTORS = 7

ARCHIVE_ITEM_NAME = "Archipelago Archive"
MAX_ARCHIVES = 50

NEVER_SOLD_SYSTEMS: frozenset[str] = frozenset({"artillery"})

CREW_ITEMS_RAW: tuple[tuple[int, str, str, str | None], ...] = (
    (0, "Human Crew", "human", None),
    (1, "Engi Crew", "engi", None),
    (2, "Zoltan Crew", "energy", None),
    (3, "Mantis Crew", "mantis", None),
    (4, "Rock Crew", "rock", None),
    (5, "Slug Crew", "slug", None),
    (6, "Lanius Crew", "anaerobic", None),
    (7, "Crystal Crew", "crystal", None),
    (8, "Human Pilot Expert", "human", "pilot"),
    (9, "Engi Engine Expert", "engi", "engines"),
    (10, "Zoltan Shield Expert", "energy", "shields"),
    (11, "Slug Weapons Expert", "slug", "weapons"),
    (12, "Rock Repair Expert", "rock", "repair"),
    (13, "Mantis Combat Expert", "mantis", "combat"),
)

PROGRESSIVE_CREW_RAW: tuple[tuple[int, str, str, str | None], ...] = (
    (14, "Progressive Human Crew", "human", "pilot"),
    (15, "Progressive Engi Crew", "engi", "engines"),
    (16, "Progressive Zoltan Crew", "energy", "shields"),
    (17, "Progressive Mantis Crew", "mantis", "combat"),
    (18, "Progressive Rock Crew", "rock", "repair"),
    (19, "Progressive Slug Crew", "slug", "weapons"),
    (20, "Progressive Lanius Crew", "anaerobic", None),
    (21, "Progressive Crystal Crew", "crystal", None),
)

CREW_RACES: tuple[tuple[int, str, str], ...] = (
    (0, "human", "Human"),
    (1, "engi", "Engi"),
    (2, "energy", "Zoltan"),
    (3, "mantis", "Mantis"),
    (4, "rock", "Rock"),
    (5, "slug", "Slug"),
    (6, "anaerobic", "Lanius"),
)

# Multiverse's own races: each variant (Orchid Caretaker, Phantom Goul...) counts for its race. The rare ones
# only come through a few events or secrets: their checks hold filler, so nothing depends on finding them.
# Pony is not that rare (the vanilla pony event can give one): the pony_check option decides.
MV_CREW_RACES: tuple[tuple[int, str, str, bool], ...] = (
    (10, "crystal", "Crystal", False),
    (11, "orchid", "Orchid", False),
    (12, "shell", "Shell", False),
    (13, "leech", "Leech", False),
    (14, "phantom", "Phantom", False),
    (15, "spider", "Spider", False),
    (16, "lizard", "Lizard", False),
    (17, "cognitive", "Cognitive", True),
    (18, "siren", "Siren", True),
    (19, "pony", "Pony", False),
    (20, "obelisk", "Obelisk", True),
)

# --- BEGIN GENERATED BLOCK, extracted from ftl.dat, do not edit by hand ---

SHIPS_RAW: tuple[tuple[int, str, str, int], ...] = (
    (0, "PLAYER_SHIP_ANAEROBIC", "Lanius Cruiser", 2),
    (1, "PLAYER_SHIP_CIRCLE", "Engi Cruiser", 3),
    (2, "PLAYER_SHIP_CRYSTAL", "Crystal Cruiser", 2),
    (3, "PLAYER_SHIP_ENERGY", "Zoltan Cruiser", 3),
    (4, "PLAYER_SHIP_FED", "Federation Cruiser", 3),
    (5, "PLAYER_SHIP_HARD", "Kestrel Cruiser", 3),
    (6, "PLAYER_SHIP_JELLY", "Slug Cruiser", 3),
    (7, "PLAYER_SHIP_MANTIS", "Mantis Cruiser", 3),
    (8, "PLAYER_SHIP_ROCK", "Rock Cruiser", 3),
    (9, "PLAYER_SHIP_STEALTH", "Stealth Cruiser", 3),
)

LAYOUT_SYSTEMS_RAW: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("PLAYER_SHIP_ANAEROBIC",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "clonebay",
      "hacking")),
    ("PLAYER_SHIP_ANAEROBIC_2",
     ("pilot", "doors", "oxygen", "engines", "shields", "weapons", "clonebay", "teleporter",
      "mind")),
    ("PLAYER_SHIP_CIRCLE",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "drones", "medbay")),
    ("PLAYER_SHIP_CIRCLE_2",
     ("pilot", "doors", "oxygen", "engines", "shields", "weapons", "drones", "medbay")),
    ("PLAYER_SHIP_CIRCLE_3",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "drones",
      "clonebay", "hacking")),
    ("PLAYER_SHIP_CRYSTAL",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "medbay")),
    ("PLAYER_SHIP_CRYSTAL_2",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "medbay",
      "teleporter", "cloaking")),
    ("PLAYER_SHIP_ENERGY",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "medbay")),
    ("PLAYER_SHIP_ENERGY_2",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "medbay")),
    ("PLAYER_SHIP_ENERGY_3",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "drones",
      "clonebay", "battery")),
    ("PLAYER_SHIP_FED",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "medbay",
      "artillery")),
    ("PLAYER_SHIP_FED_2",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "medbay",
      "artillery")),
    ("PLAYER_SHIP_FED_3",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "clonebay",
      "teleporter", "artillery")),
    ("PLAYER_SHIP_HARD",
     ("pilot", "doors", "sensors", "medbay", "oxygen", "shields", "engines", "weapons")),
    ("PLAYER_SHIP_HARD_2",
     ("pilot", "doors", "sensors", "medbay", "oxygen", "shields", "engines", "weapons")),
    ("PLAYER_SHIP_HARD_3",
     ("pilot", "doors", "sensors", "clonebay", "oxygen", "shields", "engines", "weapons")),
    ("PLAYER_SHIP_JELLY",
     ("pilot", "doors", "oxygen", "engines", "shields", "weapons", "medbay")),
    ("PLAYER_SHIP_JELLY_2",
     ("pilot", "doors", "oxygen", "engines", "shields", "weapons", "teleporter")),
    ("PLAYER_SHIP_JELLY_3",
     ("pilot", "doors", "oxygen", "engines", "shields", "weapons", "clonebay", "mind", "hacking")),
    ("PLAYER_SHIP_MANTIS",
     ("pilot", "doors", "oxygen", "shields", "engines", "weapons", "medbay", "teleporter")),
    ("PLAYER_SHIP_MANTIS_2",
     ("pilot", "doors", "sensors", "oxygen", "shields", "engines", "weapons", "drones", "medbay",
      "teleporter")),
    ("PLAYER_SHIP_MANTIS_3",
     ("pilot", "doors", "sensors", "oxygen", "shields", "engines", "weapons", "clonebay",
      "teleporter")),
    ("PLAYER_SHIP_ROCK",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "medbay")),
    ("PLAYER_SHIP_ROCK_2",
     ("pilot", "sensors", "oxygen", "engines", "shields", "weapons", "medbay")),
    ("PLAYER_SHIP_ROCK_3",
     ("pilot", "doors", "sensors", "oxygen", "engines", "shields", "weapons", "clonebay")),
    ("PLAYER_SHIP_STEALTH",
     ("pilot", "doors", "sensors", "oxygen", "engines", "weapons", "medbay", "cloaking")),
    ("PLAYER_SHIP_STEALTH_2",
     ("pilot", "doors", "sensors", "oxygen", "engines", "weapons", "medbay", "cloaking")),
    ("PLAYER_SHIP_STEALTH_3",
     ("pilot", "doors", "oxygen", "engines", "weapons", "drones", "clonebay")),
)

LAYOUT_EMPTY_SLOTS_RAW: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("PLAYER_SHIP_ANAEROBIC", ("drones", "medbay", "teleporter", "cloaking", "battery", "mind")),
    ("PLAYER_SHIP_ANAEROBIC_2",
     ("sensors", "drones", "medbay", "cloaking", "battery", "hacking")),
    ("PLAYER_SHIP_CIRCLE", ("clonebay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_CIRCLE_2",
     ("sensors", "clonebay", "teleporter", "cloaking", "mind", "battery", "hacking")),
    ("PLAYER_SHIP_CIRCLE_3", ("medbay", "teleporter", "cloaking", "battery", "mind")),
    ("PLAYER_SHIP_CRYSTAL",
     ("drones", "clonebay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_CRYSTAL_2", ("drones", "clonebay", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_ENERGY",
     ("drones", "clonebay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_ENERGY_2",
     ("drones", "clonebay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_ENERGY_3", ("medbay", "teleporter", "cloaking", "mind", "hacking")),
    ("PLAYER_SHIP_FED",
     ("drones", "clonebay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_FED_2",
     ("drones", "clonebay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_FED_3", ("drones", "medbay", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_HARD",
     ("clonebay", "drones", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_HARD_2",
     ("clonebay", "drones", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_HARD_3",
     ("medbay", "drones", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_JELLY",
     ("clonebay", "sensors", "drones", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_JELLY_2",
     ("sensors", "medbay", "clonebay", "drones", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_JELLY_3", ("medbay", "sensors", "drones", "teleporter", "cloaking", "battery")),
    ("PLAYER_SHIP_MANTIS",
     ("sensors", "drones", "clonebay", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_MANTIS_2", ("clonebay", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_MANTIS_3", ("drones", "medbay", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_ROCK",
     ("drones", "clonebay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_ROCK_2",
     ("doors", "drones", "clonebay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_ROCK_3",
     ("drones", "medbay", "teleporter", "cloaking", "battery", "mind", "hacking")),
    ("PLAYER_SHIP_STEALTH",
     ("shields", "drones", "clonebay", "teleporter", "hacking", "battery", "mind")),
    ("PLAYER_SHIP_STEALTH_2",
     ("shields", "drones", "clonebay", "teleporter", "hacking", "battery", "mind")),
    ("PLAYER_SHIP_STEALTH_3",
     ("sensors", "shields", "medbay", "teleporter", "cloaking", "hacking", "battery", "mind")),
)

# (layout, shields, weapons, engines): start levels from ftl.dat, the systems the power sector logic reads.
LAYOUT_START_LEVELS_RAW: tuple[tuple[str, int, int, int], ...] = (
    ("PLAYER_SHIP_ANAEROBIC", 2, 3, 1),
    ("PLAYER_SHIP_ANAEROBIC_2", 2, 1, 1),
    ("PLAYER_SHIP_CIRCLE", 2, 3, 2),
    ("PLAYER_SHIP_CIRCLE_2", 2, 3, 1),
    ("PLAYER_SHIP_CIRCLE_3", 2, 1, 2),
    ("PLAYER_SHIP_CRYSTAL", 2, 3, 2),
    ("PLAYER_SHIP_CRYSTAL_2", 2, 1, 2),
    ("PLAYER_SHIP_ENERGY", 2, 3, 1),
    ("PLAYER_SHIP_ENERGY_2", 1, 4, 2),
    ("PLAYER_SHIP_ENERGY_3", 2, 2, 2),
    ("PLAYER_SHIP_FED", 2, 2, 2),
    ("PLAYER_SHIP_FED_2", 2, 2, 2),
    ("PLAYER_SHIP_FED_3", 2, 1, 2),
    ("PLAYER_SHIP_HARD", 2, 3, 2),
    ("PLAYER_SHIP_HARD_2", 2, 4, 2),
    ("PLAYER_SHIP_HARD_3", 2, 2, 2),
    ("PLAYER_SHIP_JELLY", 2, 3, 2),
    ("PLAYER_SHIP_JELLY_2", 2, 2, 2),
    ("PLAYER_SHIP_JELLY_3", 2, 2, 2),
    ("PLAYER_SHIP_MANTIS", 2, 1, 2),
    ("PLAYER_SHIP_MANTIS_2", 4, 1, 1),
    ("PLAYER_SHIP_MANTIS_3", 2, 2, 2),
    ("PLAYER_SHIP_ROCK", 2, 3, 2),
    ("PLAYER_SHIP_ROCK_2", 2, 3, 2),
    ("PLAYER_SHIP_ROCK_3", 2, 3, 2),
    ("PLAYER_SHIP_STEALTH", 0, 2, 4),
    ("PLAYER_SHIP_STEALTH_2", 0, 4, 2),
    ("PLAYER_SHIP_STEALTH_3", 0, 2, 3),
)

SYSTEMS_RAW: tuple[tuple[int, str, str, int], ...] = (
    (0, "artillery", "Artillery Beam", 4),
    (1, "battery", "Backup Battery", 2),
    (2, "cloaking", "Cloaking", 3),
    (3, "clonebay", "Clone Bay", 3),
    (4, "doors", "Door System", 3),
    (5, "drones", "Drone Control", 8),
    (6, "engines", "Engines", 8),
    (7, "hacking", "Hacking", 3),
    (8, "medbay", "Medbay", 3),
    (9, "mind", "Mind Control", 3),
    (10, "oxygen", "Oxygen", 3),
    (11, "pilot", "Piloting", 3),
    (12, "sensors", "Sensors", 3),
    (13, "shields", "Shields", 8),
    (14, "teleporter", "Crew Teleporter", 3),
    (15, "weapons", "Weapon Control", 8),
)

GENERAL_ACHIEVEMENTS_RAW: tuple[tuple[int, str, str, str], ...] = (
    (0, "ACH_BAD_DODGING", "Astronomically Low Odds", "feats"),
    (1, "ACH_BOARDING_DRONE", "BOARDING OBJECTIVE SUCCESSFUL", "feats"),
    (2, "ACH_BURNING", "Some people just like to watch ships burn", "feats"),
    (3, "ACH_INVADE_SHIP", "Trustworthy Auto-Pilot", "feats"),
    (4, "ACH_NO_BUYING", "Living off the Land", "distance"),
    (5, "ACH_NO_DEATH", "No Redshirts Here", "distance"),
    (6, "ACH_NO_DRONES", "Technophobia", "distance"),
    (7, "ACH_NO_MISSILES", "Ballistophobia", "distance"),
    (8, "ACH_NO_REPAIR", "On a Wing and a Prayer", "distance"),
    (9, "ACH_NO_UPGRADES", "I don't need no stinkin' upgrades!", "distance"),
    (10, "ACH_ONE_VOLLEY", "They never saw it coming", "feats"),
    (11, "ACH_PACIFIST", "Coming in for my Pacifism run!", "distance"),
    (12, "ACH_SCRAP", "Rule Ten: Greed is Eternal", "general"),
    (13, "ACH_SECTOR_5", "Just Getting Started", "general"),
    (14, "ACH_SECTOR_8", "Federation Base in Range", "general"),
    (15, "ACH_SHIPS", "Warlord", "general"),
    (16, "ACH_SLICE_DICE", "Slice and Dice", "feats"),
    (17, "ACH_SUFFOCATE", "Victory through Asphyxiation", "feats"),
    (18, "ACH_UNLOCK_ALL", "Your Own Fleet", "general"),
    (19, "ACH_WIN_EASY", "Federation Victory (Easy)", "general"),
    (20, "ACH_WIN_NORMAL", "Federation Victory (Normal)", "general"),
)

SHIP_ACHIEVEMENTS_RAW: tuple[tuple[int, str, str, str], ...] = (
    (0, "PLAYER_SHIP_ANAEROBIC", "ACH_LANIUS_ADVANCED", "Advanced Mastery"),
    (1, "PLAYER_SHIP_ANAEROBIC", "ACH_LANIUS_OXYGEN", "Loss of Cabin Pressure"),
    (2, "PLAYER_SHIP_ANAEROBIC", "ACH_LANIUS_SCRAP", "Scrap Hoarder"),
    (0, "PLAYER_SHIP_CIRCLE", "ACH_IONED", "The guns... They've stopped"),
    (1, "PLAYER_SHIP_CIRCLE", "ACH_ONLY_DRONES", "I hardly lifted a finger"),
    (2, "PLAYER_SHIP_CIRCLE", "ACH_ROBOTIC", "Robotic Warfare"),
    (0, "PLAYER_SHIP_CRYSTAL", "ACH_CRYSTAL_CLASH", "Clash of the Titans"),
    (1, "PLAYER_SHIP_CRYSTAL", "ACH_CRYSTAL_LOCKDOWN", "No Escape"),
    (2, "PLAYER_SHIP_CRYSTAL", "ACH_CRYSTAL_SHARD", "Sweet Revenge"),
    (0, "PLAYER_SHIP_ENERGY", "ACH_ENERGY_MANPOWER", "Manpower"),
    (1, "PLAYER_SHIP_ENERGY", "ACH_ENERGY_POWER", "Givin' her all she's got, Captain!"),
    (2, "PLAYER_SHIP_ENERGY", "ACH_ENERGY_SHIELDS", "Shields Holding"),
    (0, "PLAYER_SHIP_FED", "ACH_FED_DIPLOMACY", "Diplomatic Immunity"),
    (1, "PLAYER_SHIP_FED", "ACH_FED_PATIENCE", "Master of Patience"),
    (2, "PLAYER_SHIP_FED", "ACH_FED_UPGRADE", "Artillery Mastery"),
    (0, "PLAYER_SHIP_HARD", "ACH_FULL_ARSENAL", "Full Arsenal"),
    (1, "PLAYER_SHIP_HARD", "ACH_TOUGH_SHIP", "Tough Little Ship"),
    (2, "PLAYER_SHIP_HARD", "ACH_UNITED_FEDERATION", "The United Federation"),
    (0, "PLAYER_SHIP_JELLY", "ACH_SLUG_BIO", "Disintegration Ray"),
    (1, "PLAYER_SHIP_JELLY", "ACH_SLUG_NEBULA", "Home Sweet Home"),
    (2, "PLAYER_SHIP_JELLY", "ACH_SLUG_VISION", "We're in Position!"),
    (0, "PLAYER_SHIP_MANTIS", "ACH_MANTIS_CREW_DEAD", "Take no prisoners!"),
    (1, "PLAYER_SHIP_MANTIS", "ACH_MANTIS_SLAUGHTER", "Avast, ye scurvy dogs!"),
    (2, "PLAYER_SHIP_MANTIS", "ACH_MANTIS_SURVIVOR", "Battle Royale"),
    (0, "PLAYER_SHIP_ROCK", "ACH_ROCK_CRYSTAL", "Ancestry"),
    (1, "PLAYER_SHIP_ROCK", "ACH_ROCK_FIRE", "Is it warm in here?"),
    (2, "PLAYER_SHIP_ROCK", "ACH_ROCK_MISSILES", "Defense Drones Don't Do D'anything!"),
    (0, "PLAYER_SHIP_STEALTH", "ACH_STEALTH_AVOID", "Phase Shift"),
    (1, "PLAYER_SHIP_STEALTH", "ACH_STEALTH_DESTROY", "Bird of Prey"),
    (2, "PLAYER_SHIP_STEALTH", "ACH_STEALTH_TACTICAL", "Tactical Approach"),
)

ACHIEVEMENT_DESCRIPTIONS_RAW: tuple[tuple[str, str], ...] = (
    ("ACH_BAD_DODGING", "Fail to evade 5 shots in a row with a fully powered and upgraded engine."),
    ("ACH_BOARDING_DRONE", "Have a single boarding drone kill 4 crewmembers on one ship."),
    ("ACH_BURNING", "Have every square of an enemy ship on fire simultaneously."),
    ("ACH_CRYSTAL_CLASH", "Destroy 10 Rock Ships (pirates count) using the Crystal Cruiser."),
    ("ACH_CRYSTAL_LOCKDOWN", "While using the Crystal Cruiser, trap 4 enemy crew in a single room using the Crystal Being power or a Lockdown Bomb."),
    ("ACH_CRYSTAL_SHARD", "Destroy an enemy ship with a shard from the Crystal Vengeance augment (unique to the Crystal Cruiser)."),
    ("ACH_ENERGY_MANPOWER", "Get to sector 5 without upgrading your reactor in the Zoltan Cruiser."),
    ("ACH_ENERGY_POWER", "With the Zoltan Cruiser, have 29 power in systems at the same time."),
    ("ACH_ENERGY_SHIELDS", "Destroy a ship before it gets through the Zoltan Shield."),
    ("ACH_FED_DIPLOMACY", "While using the Federation Cruiser, use your crew in 4 special blue event choices by sector 5."),
    ("ACH_FED_PATIENCE", "Use only the Artillery Beam to destroy an enemy ship while taking no hull damage."),
    ("ACH_FED_UPGRADE", "Get to sector 5 in the Federation Cruiser without upgrading your Weapons system."),
    ("ACH_FULL_ARSENAL", "Have 11 systems installed on the Kestrel Cruiser at one time."),
    ("ACH_INVADE_SHIP", "Defeat an enemy ship with all of your crew aboard it."),
    ("ACH_IONED", "Have 4 enemy systems or subsystems ioned at the same time while using the Engi Cruiser."),
    ("ACH_LANIUS_ADVANCED", "Have Hacking, Mind Control and the Battery active at once."),
    ("ACH_LANIUS_OXYGEN", "Get to sector 8 without your ship's net oxygen levels exceeding 20 percent (starts after the first jump)."),
    ("ACH_LANIUS_SCRAP", "Have at least 600 scrap in your ship storage."),
    ("ACH_MANTIS_CREW_DEAD", "Kill the crew of 20 ships by sector 6 in the Mantis Cruiser."),
    ("ACH_MANTIS_SLAUGHTER", "Kill 5 enemy crew in a fight without taking hull damage or losing a crewmember while using the Mantis Cruiser."),
    ("ACH_MANTIS_SURVIVOR", "While using the Mantis Cruiser, kill the last enemy with your last crewmember on their ship."),
    ("ACH_NO_BUYING", "Get to sector 8 without buying at a store (Repairs are ok)."),
    ("ACH_NO_DEATH", "Get to sector 8 without losing a crewmember."),
    ("ACH_NO_DRONES", "Get to sector 8 without using drones."),
    ("ACH_NO_MISSILES", "Get to sector 8 without using missiles/bombs."),
    ("ACH_NO_REPAIR", "Get to sector 5 without repairing at a store."),
    ("ACH_NO_UPGRADES", "Get to sector 5 with no system/reactor upgrades."),
    ("ACH_ONE_VOLLEY", "Use the Weapon Pre-Igniter augmentation to destroy an enemy ship in one volley before the enemy can get a single shot off."),
    ("ACH_ONLY_DRONES", "With the Engi Cruiser, destroy an enemy ship using only drones (no weapons)."),
    ("ACH_PACIFIST", "Get to sector 5 without firing a shot, using an offensive drone, or teleporting."),
    ("ACH_ROBOTIC", "With the Engi Cruiser, have 3 drones functioning at the same time."),
    ("ACH_ROCK_CRYSTAL", "Find the secret sector with the Rock Cruiser."),
    ("ACH_ROCK_FIRE", "Have your crew kill a burning enemy on their ship while using the Rock Cruiser."),
    ("ACH_ROCK_MISSILES", "While using the Rock Cruiser, destroy an enemy ship which has a defense drone deployed using only missiles."),
    ("ACH_SCRAP", "Collect 10,000 scrap across all games."),
    ("ACH_SECTOR_5", "Get to sector 5."),
    ("ACH_SECTOR_8", "Get to sector 8."),
    ("ACH_SHIPS", "Defeat 1000 ships across all playthroughs."),
    ("ACH_SLICE_DICE", "Hit every room of a ship with at least one beam in under 5 seconds."),
    ("ACH_SLUG_BIO", "While using the Slug Cruiser, kill 3 enemy crewmembers with one shot from the Anti-Bio Beam."),
    ("ACH_SLUG_NEBULA", "Jump to 30 nebula locations before sector 8."),
    ("ACH_SLUG_VISION", "While using the Slug Cruiser, have vision of every room of the enemy ship without functioning sensors."),
    ("ACH_STEALTH_AVOID", "With the Stealth Cruiser, avoid 9 points of damage during a single cloak."),
    ("ACH_STEALTH_DESTROY", "Destroy a ship at full health during a single cloak in the Stealth Cruiser."),
    ("ACH_STEALTH_TACTICAL", "With the Stealth Cruiser, get to sector 8 without jumping to a beacon with an environmental danger."),
    ("ACH_SUFFOCATE", "Empty the oxygen (Net level less than 5 percent) of a non-automated, hostile enemy ship."),
    ("ACH_TOUGH_SHIP", "As the Kestrel Cruiser, repair back to full health when it only has 1 HP remaining."),
    ("ACH_UNITED_FEDERATION", "Have six unique aliens on the Kestrel Cruiser simultaneously."),
    ("ACH_UNLOCK_ALL", "Unlock the Type A layout for every playable ship."),
    ("ACH_WIN_EASY", "Beat the boss on Easy."),
    ("ACH_WIN_NORMAL", "Beat the boss on Normal."),
)

SHOP_ITEMS_RAW: tuple[tuple[int, str, str, str, int, int], ...] = (
    (0, "weapon", "BEAM_2", "Halberd Beam", 2, 65),
    (1, "weapon", "BEAM_3", "Glaive Beam", 5, 95),
    (2, "weapon", "BEAM_BIO", "Anti-Bio Beam", 5, 50),
    (3, "weapon", "BEAM_FIRE", "Fire Beam", 3, 50),
    (4, "weapon", "BEAM_HULL", "Hull Beam", 3, 70),
    (5, "weapon", "BEAM_LONG", "Pike Beam", 2, 55),
    (6, "weapon", "BOMB_1", "Small Bomb", 1, 45),
    (7, "weapon", "BOMB_BREACH_2", "Breach Bomb Mark II", 4, 60),
    (8, "weapon", "BOMB_FIRE", "Fire Bomb", 2, 50),
    (9, "weapon", "BOMB_HEAL", "Healing Burst", 3, 40),
    (10, "weapon", "BOMB_HEAL_SYSTEM", "Repair Burst", 3, 40),
    (11, "weapon", "BOMB_ION", "Ion Bomb", 3, 55),
    (12, "weapon", "BOMB_STUN", "Stun Bomb", 2, 45),
    (13, "weapon", "ION_1", "Ion Blast", 3, 30),
    (14, "weapon", "ION_2", "Heavy Ion", 3, 45),
    (15, "weapon", "ION_4", "Ion Blast Mark II", 4, 70),
    (16, "weapon", "ION_CHAINGUN", "Chain Ion", 4, 55),
    (17, "weapon", "ION_CHARGEGUN", "Ion Charger", 3, 50),
    (18, "weapon", "ION_STUN", "Ion Stunner", 4, 35),
    (19, "weapon", "LASER_BURST_2_A", "Burst Laser Mark I", 1, 50),
    (20, "weapon", "LASER_BURST_3", "Burst Laser Mark II", 4, 80),
    (21, "weapon", "LASER_BURST_5", "Burst Laser Mark III", 4, 95),
    (22, "weapon", "LASER_CHAINGUN", "Chain Burst Laser", 3, 65),
    (23, "weapon", "LASER_CHAINGUN_2", "Chain Vulcan", 5, 95),
    (24, "weapon", "LASER_CHARGEGUN", "Laser Charger", 3, 55),
    (25, "weapon", "LASER_CHARGEGUN_2", "Laser Charger Mark II", 3, 70),
    (26, "weapon", "LASER_HEAVY_1", "Heavy Laser Mark I", 2, 50),
    (27, "weapon", "LASER_HEAVY_2", "Heavy Laser Mark II", 4, 65),
    (28, "weapon", "LASER_HULL_1", "Hull Smasher Laser", 2, 55),
    (29, "weapon", "LASER_HULL_2", "Hull Smasher Laser Mark II", 3, 75),
    (30, "weapon", "MISSILES_3", "Hermes Missile", 2, 45),
    (31, "weapon", "MISSILES_BREACH", "Breach Missiles", 3, 65),
    (32, "weapon", "MISSILES_BURST", "Pegasus Missile", 3, 60),
    (33, "weapon", "MISSILES_HULL", "Hull Missile", 3, 65),
    (34, "weapon", "MISSILE_CHARGEGUN", "Swarm Missiles", 4, 65),
    (35, "weapon", "SHOTGUN", "Flak Gun Mark I", 1, 65),
    (36, "weapon", "SHOTGUN_2", "Flak Gun Mark II", 4, 80),
    (0, "drone", "ANTI_DRONE", "Anti-Combat Drone", 1, 35),
    (1, "drone", "BATTLE", "Anti-Personnel Drone", 2, 35),
    (2, "drone", "BOARDER", "Boarding Drone", 4, 70),
    (3, "drone", "BOARDER_ION", "Ion Intruder Drone", 4, 65),
    (4, "drone", "COMBAT_1", "Combat Drone Mark I", 2, 50),
    (5, "drone", "COMBAT_2", "Combat Drone Mark II", 5, 75),
    (6, "drone", "COMBAT_BEAM", "Anti-Ship Beam Drone I", 3, 50),
    (7, "drone", "COMBAT_BEAM_2", "Anti-Ship Beam Drone II", 5, 60),
    (8, "drone", "COMBAT_FIRE", "Anti-Ship Fire Drone", 4, 50),
    (9, "drone", "DEFENSE_1", "Defense Drone Mark I", 1, 50),
    (10, "drone", "DEFENSE_2", "Defense Drone Mark II", 3, 70),
    (11, "drone", "DRONE_SHIELD", "Shield Overcharger", 4, 60),
    (12, "drone", "REPAIR", "System Repair Drone", 1, 30),
    (13, "drone", "SHIP_REPAIR", "Hull Repair", 4, 85),
    (0, "augment", "ADV_SCANNERS", "Long-Ranged Scanners", 1, 30),
    (1, "augment", "AUTO_COOLDOWN", "Automated Re-loader", 2, 40),
    (2, "augment", "BACKUP_DNA", "Backup DNA Bank", 2, 40),
    (3, "augment", "BATTERY_BOOSTER", "Battery Charger", 2, 40),
    (4, "augment", "CLOAK_FIRE", "Stealth Weapons", 3, 50),
    (5, "augment", "DEFENSE_SCRAMBLER", "Defense Scrambler", 4, 80),
    (6, "augment", "DRONE_RECOVERY", "Drone Recovery Arm", 2, 50),
    (7, "augment", "EXPLOSIVE_REPLICATOR", "Explosive Replicator", 3, 60),
    (8, "augment", "FIRE_EXTINGUISHERS", "Fire Suppression", 3, 65),
    (9, "augment", "FLEET_DISTRACTION", "Distraction Buoys", 3, 55),
    (10, "augment", "FTL_BOOSTER", "FTL Recharge Booster", 2, 50),
    (11, "augment", "FTL_JAMMER", "FTL Jammer", 3, 30),
    (12, "augment", "FTL_JUMPER", "Adv. FTL Navigation", 3, 50),
    (13, "augment", "HACKING_STUN", "Hacking Stun", 3, 60),
    (14, "augment", "ION_ARMOR", "Reverse Ion Field", 2, 45),
    (15, "augment", "LIFE_SCANNER", "Lifeform Scanner", 3, 40),
    (16, "augment", "O2_MASKS", "Emergency Respirators", 2, 50),
    (17, "augment", "REPAIR_ARM", "Repair Arm", 3, 50),
    (18, "augment", "SCRAP_COLLECTOR", "Scrap Recovery Arm", 1, 50),
    (19, "augment", "SHIELD_RECHARGE", "Shield Charge Booster", 2, 45),
    (20, "augment", "TELEPORT_HEAL", "Reconstructive Teleport", 3, 70),
    (21, "augment", "WEAPON_PREIGNITE", "Weapon Pre-igniter", 4, 120),
    (22, "augment", "ZOLTAN_BYPASS", "Zoltan Shield Bypass", 3, 55),
)

# --- END GENERATED BLOCK ---

FILLER_RAW: tuple[tuple[int, str, str, int, int], ...] = (
    (0, "20 Scrap", "scrap", 20, 20),
    (1, "50 Scrap", "scrap", 50, 10),
    (2, "Fuel Cache", "fuel", 5, 12),
    (3, "Missile Crate", "missiles", 3, 12),
    (4, "Drone Parts", "drone_parts", 2, 10),
    (5, "Hull Repair", "hull", 5, 8),
    (6, "New Crew Member", "crew", 1, 6),
)

FILLER_ITEM_NAME = "20 Scrap"

TRAPS_RAW: tuple[tuple[int, str, str, int], ...] = (
    (0, "Fire Trap", "fire", 4),
    (1, "Hull Breach Trap", "breach", 4),
    (2, "Fuel Leak Trap", "fuel_leak", 3),
    (3, "System Damage Trap", "system_damage", 4),
    (4, "Rebel Fleet Trap", "fleet_advance", 2),
    (5, "Hull Damage Trap", "hull_damage", 3),
    (6, "Boarding Party Trap", "boarding", 2),
    (7, "Anti-Ship Battery Trap", "asb", 2),
    (8, "Power Surge Trap", "power_surge", 2),
    (9, "Hazard Trap", "hazard", 2),
    (10, "O2 Drain Trap", "o2_drain", 3),
    (11, "Super Shield Trap", "super_shield", 2),
    (12, "Mind Control Trap", "mind_control", 2),
    (13, "Hacking Trap", "hacking", 2),
)

RESOURCES_IMPLEMENTED = ("scrap", "fuel", "missiles", "drone_parts", "hull", "crew")
TRAP_EFFECTS_IMPLEMENTED = ("fire", "breach", "fuel_leak", "system_damage", "fleet_advance",
                            "hull_damage", "boarding", "asb", "power_surge", "hazard", "o2_drain",
                            "super_shield", "mind_control", "hacking")

BONUS_RAW: tuple[tuple[int, str, str, int, str], ...] = (
    (0, "Reactor Power", REACTOR_TARGET, 8, "useful"),
)

VICTORY_ITEM_NAME = "Victory"

GROUP_SHIP_KEYS = "Ship keys"
GROUP_SHIP_LAYOUTS = "Ship layouts"
GROUP_BLUEPRINTS = "System blueprints"
GROUP_SYSTEM_LEVELS = "System upgrades"
GROUP_SHIP_SYSTEM_LEVELS = "Ship system upgrades"
GROUP_HEAD_STARTS = "Head starts"
GROUP_BONUSES = "Permanent bonuses"
GROUP_FILLER = "Filler"
GROUP_TRAPS = "Traps"
GROUP_SHOP_WEAPONS = "Weapons"
GROUP_SHOP_DRONES = "Drones"
GROUP_SHOP_AUGMENTS = "Augmentations"
GROUP_ARCHIVES = "Archives"
GROUP_BUNDLES = "Bundles"
GROUP_MAGIC_HAT = "Magic Hat"
GROUP_SECTOR_PASSES = "Sector Passes"
GROUP_FLAGSHIP = "Flagship"
FLAGSHIP_ITEM_NAME = "Flagship Coordinates"
GROUP_SABOTAGE = "Flagship Sabotage"
SABOTAGE_ITEM_NAME = "Flagship Sabotage"

SHOP_FAMILIES: tuple[str, ...] = ("weapon", "drone", "augment")
SHOP_FAMILY_GROUPS: dict[str, str] = {
    "weapon": GROUP_SHOP_WEAPONS,
    "drone": GROUP_SHOP_DRONES,
    "augment": GROUP_SHOP_AUGMENTS,
}
SHOP_FAMILY_OFFSETS: dict[str, int] = {
    "weapon": ITEM_OFFSET_SHOP_WEAPON,
    "drone": ITEM_OFFSET_SHOP_DRONE,
    "augment": ITEM_OFFSET_SHOP_AUGMENT,
}
BUNDLE_FAMILY_OFFSETS: dict[str, int] = {"weapon": 0, "drone": 100, "augment": 200}
BUNDLE_LABELS: dict[str, str] = {"weapon": "Weapon Bundle", "drone": "Drone Bundle", "augment": "Augment Bundle"}
MV_SHOP_FAMILY_OFFSETS: dict[str, int] = {
    "weapon": ITEM_OFFSET_MV_SHOP_WEAPON,
    "drone": ITEM_OFFSET_MV_SHOP_DRONE,
    "augment": ITEM_OFFSET_MV_SHOP_AUGMENT,
}

GROUP_SYSTEMS = "Systems"
GROUP_SHIP_SYSTEMS = "Ship systems"
GROUP_CREW = "Crew"
GROUP_MV_CREW = "Multiverse crew"
GROUP_MV_CREW_RARE = "Multiverse rare crew"
GROUP_CREW_MEMBERS = "Crew members"
GROUP_SECTORS = "Sectors"
GROUP_VICTORIES = "Ship victories"
GROUP_SHIP_ACHIEVEMENTS = "Ship achievements"
GROUP_GENERAL_ACHIEVEMENTS = "General achievements"
GROUP_MV_ACHIEVEMENTS = "Multiverse achievements"
GROUP_MV_ENDINGS = "Multiverse endings"
GROUP_MV_ENDINGS_RARE = "Multiverse rare endings"
GROUP_MV_QUESTS = "Multiverse ship quests"
GROUP_MV_CHARACTERS = "Multiverse characters"
GROUP_SHOP_SLOTS = "Archipelago shop"
GROUP_FIGHTS = "Fights won"
GROUP_SECTOR_FIGHTS = "Fights won per sector"
GROUP_EVENTS = "Archipelago events"
GROUP_REACTOR = "Reactor power"
GROUP_BEACONS = "Beacons explored"
GROUP_BLUE_CHOICES = "Blue choices"
# Location groups that only ever hold filler: the logic does not count them as room for the items it needs.
# Blue choices depend on the crew and equipment a run happens to find.
FILLER_ONLY_GROUPS: frozenset[str] = frozenset({GROUP_MV_ACHIEVEMENTS, GROUP_MV_CREW_RARE, GROUP_MV_ENDINGS_RARE,
                                                    GROUP_MV_QUESTS, GROUP_MV_CHARACTERS, GROUP_BLUE_CHOICES})

TIER_GENERAL = "general"
TIER_DISTANCE = "distance"
TIER_FEATS = "feats"

TIER_DIFFICULTY = "difficulty"


@dataclass(frozen=True)
class Ship:

    blueprint: str
    slot: int
    display: str
    layout_count: int
    letters: tuple[str, ...] = ()
    multiverse: bool = False


@dataclass(frozen=True)
class Layout:

    blueprint: str
    ship: str
    variant: int
    letter: str
    display: str
    index: int
    start_systems: tuple[str, ...] = ()
    empty_slots: tuple[str, ...] = ()


@dataclass(frozen=True)
class System:

    system_id: str
    slot: int
    display: str
    max_level: int


@dataclass(frozen=True)
class Item:

    name: str
    code: int
    group: str
    classification: str
    kind: str
    blueprint: str | None = None
    system: str | None = None
    resource: str | None = None
    trap_effect: str | None = None
    amount: int = 1
    count: int = 1
    weight: int = 0
    ship: str | None = None
    family: str | None = None
    rarity: int = 0
    race: str | None = None
    skill: str | None = None
    tiers: int = 0
    hat: tuple[str, ...] = ()


@dataclass(frozen=True)
class ShopItem:

    blueprint: str
    family: str
    slot: int
    display: str
    rarity: int
    cost: int
    multiverse: bool = False


@dataclass(frozen=True)
class Location:
    name: str
    code: int
    check_id: str
    group: str
    ship: str | None = None
    layout: str | None = None
    sector: int | None = None
    achievement: str | None = None
    tier: str | None = None
    shop_slot: int | None = None
    system: str | None = None
    level: int | None = None
    race: str | None = None
    fight: int | None = None
    description: str = ""


def shop_sector(slot: int) -> int:
    return (slot - 1) % SHOP_SECTORS + 1


def shop_owner(slot: int, owners: int, by_sector: bool) -> int:
    return (slot - 1) // (SHOP_SECTORS if by_sector else 1) % owners


def item_descriptor(item: Item) -> dict[str, object]:
    descriptor: dict[str, object] = {"k": item.kind}
    if item.blueprint is not None:
        descriptor["bp"] = item.blueprint
    if item.system is not None:
        descriptor["sys"] = item.system
    if item.resource is not None:
        descriptor["res"] = item.resource
    if item.trap_effect is not None:
        descriptor["eff"] = item.trap_effect
    if item.amount != 1:
        descriptor["n"] = item.amount
    if item.race is not None:
        descriptor["race"] = item.race
    if item.skill is not None:
        descriptor["skill"] = item.skill
    if item.tiers:
        descriptor["tiers"] = item.tiers
    if item.kind == KIND_CAP and item.ship is not None:
        descriptor["ship"] = item.ship
    if item.hat:
        descriptor["hat"] = list(item.hat)
    return descriptor


def _build_ships() -> tuple[Ship, ...]:
    return tuple(
        Ship(blueprint=blueprint, slot=slot, display=display, layout_count=layout_count)
        for slot, blueprint, display, layout_count in SHIPS_RAW
    )


def _build_mv_ships() -> tuple[Ship, ...]:
    vanilla = {ship.display for ship in SHIPS}
    return tuple(
        Ship(blueprint=blueprint, slot=slot, display=f"{display} (MV)" if display in vanilla else display,
             layout_count=len(letters), letters=letters, multiverse=True)
        for slot, blueprint, display, letters in MV_SHIPS_RAW
    )


SHIPS: tuple[Ship, ...] = _build_ships()
MV_SHIPS: tuple[Ship, ...] = _build_mv_ships()
ALL_SHIPS: tuple[Ship, ...] = SHIPS + MV_SHIPS
SHIPS_BY_BLUEPRINT: dict[str, Ship] = {ship.blueprint: ship for ship in ALL_SHIPS}


LAYOUT_SYSTEMS: dict[str, tuple[str, ...]] = dict(LAYOUT_SYSTEMS_RAW + MV_LAYOUT_SYSTEMS_RAW)
LAYOUT_EMPTY_SLOTS: dict[str, tuple[str, ...]] = dict(LAYOUT_EMPTY_SLOTS_RAW + MV_LAYOUT_EMPTY_SLOTS_RAW)
POWER_SYSTEMS: tuple[str, ...] = ("shields", "weapons", "engines")
LAYOUT_START_LEVELS: dict[str, dict[str, int]] = {
    blueprint: dict(zip(POWER_SYSTEMS, levels))
    for blueprint, *levels in LAYOUT_START_LEVELS_RAW + MV_LAYOUT_START_LEVELS_RAW
}
ACHIEVEMENT_DESCRIPTIONS: dict[str, str] = dict(ACHIEVEMENT_DESCRIPTIONS_RAW)


def _build_layouts(ships: tuple[Ship, ...]) -> tuple[Layout, ...]:
    layouts = []
    for ship in ships:
        variants = [LAYOUT_LETTERS.index(letter) for letter in ship.letters] or range(ship.layout_count)
        for variant in variants:
            blueprint = ship.blueprint + LAYOUT_SUFFIXES[variant]
            layouts.append(Layout(
                blueprint=blueprint,
                ship=ship.blueprint,
                variant=variant,
                letter=LAYOUT_LETTERS[variant],
                display=f"{ship.display} {LAYOUT_LETTERS[variant]}",
                index=ship.slot * len(LAYOUT_SUFFIXES) + variant,
                start_systems=LAYOUT_SYSTEMS[blueprint],
                empty_slots=LAYOUT_EMPTY_SLOTS[blueprint],
            ))
    return tuple(layouts)


def _build_systems() -> tuple[System, ...]:
    return tuple(
        System(system_id=system_id, slot=slot, display=display, max_level=max_level)
        for slot, system_id, display, max_level in SYSTEMS_RAW
    )


def _build_shop_items(raw=None, multiverse=False) -> tuple[ShopItem, ...]:
    return tuple(
        ShopItem(blueprint=blueprint, family=family, slot=slot, display=display,
                 rarity=rarity, cost=cost, multiverse=multiverse)
        for slot, family, blueprint, display, rarity, cost in (SHOP_ITEMS_RAW if raw is None else raw)
    )


SHOP_ITEMS: tuple[ShopItem, ...] = _build_shop_items()
SHOP_ITEMS_BY_BLUEPRINT: dict[str, ShopItem] = {item.blueprint: item for item in SHOP_ITEMS}
SHOP_ITEMS_BY_FAMILY: dict[str, tuple[ShopItem, ...]] = {
    family: tuple(item for item in SHOP_ITEMS if item.family == family)
    for family in SHOP_FAMILIES
}
MV_SHOP_ITEMS: tuple[ShopItem, ...] = _build_shop_items(MV_SHOP_ITEMS_RAW, multiverse=True)
MV_SHOP_ITEMS_BY_FAMILY: dict[str, tuple[ShopItem, ...]] = {
    family: tuple(item for item in MV_SHOP_ITEMS if item.family == family)
    for family in SHOP_FAMILIES
}
SHOP_ITEM_NAMES: dict[ShopItem, str] = {}


LAYOUTS: tuple[Layout, ...] = _build_layouts(SHIPS)
MV_LAYOUTS: tuple[Layout, ...] = _build_layouts(MV_SHIPS)
ALL_LAYOUTS: tuple[Layout, ...] = LAYOUTS + MV_LAYOUTS
LAYOUTS_BY_BLUEPRINT: dict[str, Layout] = {layout.blueprint: layout for layout in ALL_LAYOUTS}
SYSTEMS: tuple[System, ...] = _build_systems()
SYSTEMS_BY_ID: dict[str, System] = {system.system_id: system for system in SYSTEMS}


# The Magic Hat's destinations, after ArchiHat by Trapper444: (key, menu, sector id, text). Slots never move
# once published: new destinations go at the end.
MAGIC_HAT_DESTINATIONS: tuple[tuple[str, str, str, str], ...] = (
    ('union_generic', 'generic', 'SECTOR_UNION', 'Go to a Union sector.'),
    ('federation_generic', 'generic', 'SECTOR_FEDERATION', 'Go to a Federation sector.'),
    ('engi_generic', 'generic', 'SECTOR_HARMONY', 'Go to a Harmony sector.'),
    ('zoltan_generic', 'generic', 'SECTOR_MINISTRY', 'Go to a Ministry sector.'),
    ('orchid_generic', 'generic', 'SECTOR_GATHERING', 'Go to a Gathering sector.'),
    ('vampweed_generic', 'generic', 'SECTOR_CONFEDERATE', 'Go to a Confederate sector.'),
    ('freemantis_generic', 'generic', 'SECTOR_FREEMANTIS', 'Go to a Free Mantis sector.'),
    ('crystal_generic', 'generic', 'SECTOR_IMPERIAL', 'Go to an Imperial sector.'),
    ('outcast_generic', 'generic', 'SECTOR_OUTCAST', 'Go to an Outcast sector.'),
    ('separatist_generic', 'generic', 'SECTOR_SEPARATIST', 'Go to a Separatist sector.'),
    ('abandoned_generic', 'generic', 'SECTOR_ABANDONED_GENERIC', 'Go to an Abandoned sector.'),
    ('pirate_generic', 'generic', 'SECTOR_PIRATE', 'Go to a Pirate sector.'),
    ('rebel_generic', 'generic', 'SECTOR_REBEL', 'Go to a Rebel sector.'),
    ('auto_generic', 'generic', 'SECTOR_AUTO', 'Go to an Auto sector.'),
    ('hive_generic', 'generic', 'SECTOR_HIVE', 'Go to a Hive sector.'),
    ('rock_generic', 'generic', 'SECTOR_THEOCRACY', 'Go to a Theocracy sector.'),
    ('dusk_generic', 'generic', 'SECTOR_DUSKBRINGER', 'Go to a Duskbringer sector.'),
    ('slug_generic', 'generic', 'SECTOR_KLEPTOCRACY', 'Go to a Kleptocracy sector.'),
    ('shell_generic', 'generic', 'SECTOR_GENIOCRACY', 'Go to a Geniocracy sector.'),
    ('leech_generic', 'generic', 'SECTOR_REPUBLIC', 'Go to an Eargen sector.'),
    ('ghost_generic', 'generic', 'SECTOR_VAGABOND', 'Go to a Vagabond sector.'),
    ('dynasty_generic', 'generic', 'SECTOR_DYNASTY', 'Go to a Dynasty sector.'),
    ('coalition_generic', 'generic', 'SECTOR_COALITION', 'Go to a Coalition sector.'),
    ('mining_generic', 'generic', 'SECTOR_ASTEROID_GENERIC', 'Go to a Mining sector.'),
    ('unexplored_generic', 'generic', 'SECTOR_UNEXPLORED_GENERIC', 'Go to an Unexplored sector.'),
    ('abandoned_sale', 'generic', 'SECTOR_ABANDONED_GENERIC_HEKTAR', 'Go to an Abandoned Sale sector.'),
    ('pirate_sale', 'generic', 'SECTOR_PIRATE_HEKTAR', 'Go to a Pirate Sale sector.'),
    ('slug_sale', 'generic', 'SECTOR_KLEPTOCRACY_HEKTAR', 'Go to a Kleptocracy Sale sector.'),
    ('leech_sale', 'generic', 'SECTOR_REPUBLIC_HEKTAR', 'Go to an Eargen Sale sector.'),
    ('union_unique', 'unique', 'SECTOR_UNION_UNIQUE', 'Go to the Union Coreworlds.'),
    ('militia_unique', 'unique', 'SECTOR_MILITIA_UNIQUE', 'Go to the Militia Encampment.'),
    ('fed_unique', 'unique', 'SECTOR_FEDERATION_UNIQUE', 'Go to the Federation Sector.'),
    ('engi_unique', 'unique', 'SECTOR_HARMONY_UNIQUE', 'Go to the Harmony Coreworlds.'),
    ('zoltan_unique', 'unique', 'SECTOR_MINISTRY_UNIQUE', 'Go to the Ministry Capital.'),
    ('orchid_unique', 'unique', 'SECTOR_GATHERING_UNIQUE', 'Go to the Gathering Gardenworlds.'),
    ('vampweed_unique', 'unique', 'SECTOR_CONFEDERATE_UNIQUE', 'Go to the Confederate Coreworlds.'),
    ('freemantis_unique', 'unique', 'SECTOR_FREEMANTIS_UNIQUE', 'Go to the Free Mantis Hunting Grounds.'),
    ('crystal_unique', 'unique', 'SECTOR_IMPERIAL_UNIQUE', 'Go to the Imperial New-Homelands.'),
    ('outcast_unique', 'unique', 'SECTOR_OUTCAST_UNIQUE', 'Go to the Theocracy Badlands.'),
    ('lostsun_unique', 'unique', 'SECTOR_LOSTSUN_UNIQUE', 'Go to the Lost Sun Stronghold.'),
    ('lanius_unique', 'unique', 'SECTOR_LANIUS_UNIQUE', 'Go to the Lanius Swarmlands.'),
    ('pirate_unique', 'unique', 'SECTOR_PIRATE_UNIQUE', 'Go to the Black Market.'),
    ('hacked_unique', 'unique', 'SECTOR_HACKER_UNIQUE', 'Go to the Hacked Union Sector.'),
    ('rebel_unique', 'unique', 'SECTOR_REBEL_UNIQUE', 'Go to the Rebel Stronghold.'),
    ('auto_unique', 'unique', 'SECTOR_AUTO_UNIQUE', 'Go to the Central Shipyards.'),
    ('hive_unique', 'unique', 'SECTOR_HIVE_UNIQUE', 'Go to the Hive Broodworlds.'),
    ('rock_unique', 'unique', 'SECTOR_THEOCRACY_UNIQUE', 'Go to the Theocracy Homeworlds.'),
    ('dusk_unique', 'unique', 'SECTOR_DUSKBRINGER_UNIQUE', 'Go to the Duskbringer Stronghold.'),
    ('slug_unique', 'unique', 'SECTOR_KLEPTOCRACY_UNIQUE', 'Go to the Kleptocracy Capital.'),
    ('clan_unique', 'unique', 'SECTOR_CLAN_UNIQUE', 'Go to the Guild Territory.'),
    ('stargrove', 'unique', 'SECTOR_STARGROVE_UNIQUE', 'Go to the Stargrove.'),
    ('shell_unique', 'unique', 'SECTOR_GENIOCRACY_UNIQUE', 'Go to the Geniocracy Coreworlds.'),
    ('morph_unique', 'unique', 'SECTOR_MORPH_UNIQUE', 'Go to the Geniocracy Science District.'),
    ('leech_unique', 'unique', 'SECTOR_REPUBLIC_UNIQUE', 'Go to the Eargen Republic Capital.'),
    ('monk_unique', 'unique', 'SECTOR_MONK_UNIQUE', 'Go to the Illesctrian Oasis.'),
    ('ghost_unique', 'unique', 'SECTOR_VAGABOND_UNIQUE', 'Go to the Spectral Wastelands.'),
    ('dynasty_unique', 'unique', 'SECTOR_DYNASTY_UNIQUE', 'Go to the Spectral Capital.'),
    ('coalition_unique', 'unique', 'SECTOR_COALITION_UNIQUE', 'Go to the Coalition Stronghold.'),
    ('spider_secret', 'secret', 'SECRET_SPIDER', 'Go to the Infested Sector.'),
    ('jerry_secret', 'secret', 'SECRET_JERRY', 'Go to the Jerome Protectorate.'),
    ('nights_secret', 'secret', 'SECRET_NIGHTS', 'Go to the Royal Nebula.'),
    ('hektar_secret', 'secret', 'SECRET_HEKTAR', 'Go to the Hektar Mega-Market.'),
    ('estate_secret', 'secret', 'SECRET_ESTATE', 'Go to the Wentworth Innovations HQ.'),
    ('origins_secret', 'secret', 'SECRET_ORIGINS', 'Go to the Crystalline Origins.'),
    ('augmented_secret', 'secret', 'SECRET_AUGMENTED', 'Go to the Ancient Recovery Site.'),
)

# The by_group items, each opening a family of destinations.
MAGIC_HAT_GROUPS: tuple[tuple[str, tuple[str, ...]], ...] = (
    ('Allied Sectors', ('union_generic', 'federation_generic', 'engi_generic', 'zoltan_generic', 'orchid_generic', 'freemantis_generic', 'crystal_generic', 'outcast_generic')),
    ('Neutral Sectors', ('vampweed_generic', 'separatist_generic', 'abandoned_generic', 'pirate_generic', 'abandoned_sale', 'pirate_sale')),
    ('Hostile Sectors', ('rebel_generic', 'auto_generic', 'hive_generic', 'rock_generic', 'dusk_generic', 'coalition_generic')),
    ('Hazard Sectors', ('slug_generic', 'shell_generic', 'leech_generic', 'ghost_generic', 'dynasty_generic', 'mining_generic', 'unexplored_generic', 'slug_sale', 'leech_sale')),
    ('Allied Homeworlds', ('union_unique', 'militia_unique', 'fed_unique', 'engi_unique', 'zoltan_unique', 'orchid_unique', 'freemantis_unique', 'crystal_unique', 'outcast_unique', 'hacked_unique')),
    ('Neutral Homeworlds', ('vampweed_unique', 'lostsun_unique', 'lanius_unique', 'pirate_unique')),
    ('Hostile Homeworlds', ('rebel_unique', 'auto_unique', 'hive_unique', 'rock_unique', 'dusk_unique')),
    ('Hazard Homeworlds', ('slug_unique', 'clan_unique', 'shell_unique', 'morph_unique', 'leech_unique', 'monk_unique', 'ghost_unique', 'dynasty_unique', 'coalition_unique')),
    ('Secret Sectors', ('stargrove', 'spider_secret', 'jerry_secret', 'nights_secret', 'hektar_secret', 'estate_secret', 'origins_secret', 'augmented_secret')),
)


# Multiverse's endings and the events that reach them (the mod's runend.lua): (slot, key, label, filler only).
MV_ENDINGS: tuple[tuple[int, str, str, bool], ...] = (
    (0, "flagship", "Flagship", False),
    (1, "true", "True Ending", False),
    (2, "nexus", "Nexus", True),
    (3, "her", "HER", True),
    (4, "rhymes", "The One Who Rhymes", True),
    (5, "chaos", "Chaos", True),
    (6, "heist", "Royal Heist", True),
)


def _build_items() -> tuple[Item, ...]:
    items: list[Item] = []

    for ship in ALL_SHIPS:
        items.append(Item(
            name=f"{ship.display} Key",
            code=ITEM_ID_BASE + ITEM_OFFSET_SHIP_KEY + ship.slot,
            group=GROUP_SHIP_KEYS,
            classification="progression",
            kind=KIND_SHIP,
            blueprint=ship.blueprint,
            ship=ship.blueprint,
        ))

    layout_offsets = (None, ITEM_OFFSET_LAYOUT_B, ITEM_OFFSET_LAYOUT_C)
    for layout in ALL_LAYOUTS:
        if layout.variant == 0:
            continue
        ship = SHIPS_BY_BLUEPRINT[layout.ship]
        items.append(Item(
            name=f"Layout {layout.letter} - {ship.display}",
            code=ITEM_ID_BASE + layout_offsets[layout.variant] + ship.slot,
            group=GROUP_SHIP_LAYOUTS,
            classification="progression",
            kind=KIND_SHIP,
            blueprint=layout.blueprint,
            ship=ship.blueprint,
        ))

    for system in SYSTEMS:
        items.append(Item(
            name=f"{system.display} blueprint",
            code=ITEM_ID_BASE + ITEM_OFFSET_BLUEPRINT + system.slot,
            group=GROUP_BLUEPRINTS,
            classification="progression",
            kind=KIND_CAP,
            system=system.system_id,
            amount=0,
        ))

        if system.max_level > 1:
            items.append(Item(
                name=f"Progressive {system.display}",
                code=ITEM_ID_BASE + ITEM_OFFSET_SYSTEM_LEVEL + system.slot,
                group=GROUP_SYSTEM_LEVELS,
                classification="useful",
                kind=KIND_CAP,
                system=system.system_id,
                count=system.max_level - 1,
            ))

        items.append(Item(
            name=f"Head Start: {system.display}",
            code=ITEM_ID_BASE + ITEM_OFFSET_HEAD_START + system.slot,
            group=GROUP_HEAD_STARTS,
            classification="useful",
            kind=KIND_START,
            system=system.system_id,
        ))

    for slot, name, target, count, classification in BONUS_RAW:
        items.append(Item(
            name=name,
            code=ITEM_ID_BASE + ITEM_OFFSET_BONUS + slot,
            group=GROUP_BONUSES,
            classification=classification,
            kind=KIND_START,
            system=target,
            count=count,
        ))

    items.append(Item(
        name=ARCHIVE_ITEM_NAME,
        code=ITEM_ID_BASE + ITEM_OFFSET_ARCHIVE,
        group=GROUP_ARCHIVES,
        classification="progression_skip_balancing",
        kind=KIND_ARCHIVE,
        count=MAX_ARCHIVES,
    ))

    for slot, name, resource, amount, weight in FILLER_RAW:
        items.append(Item(
            name=name,
            code=ITEM_ID_BASE + ITEM_OFFSET_FILLER + slot,
            group=GROUP_FILLER,
            classification="filler",
            kind=KIND_FILLER,
            resource=resource,
            amount=amount,
            count=0,
            weight=weight,
        ))

    taken = {item.name for item in items}
    family_suffix = {"weapon": "Weapon", "drone": "Drone", "augment": "Augment"}

    for shop_item in SHOP_ITEMS + MV_SHOP_ITEMS:
        name = shop_item.display
        if shop_item.multiverse and name in taken:
            name = f"{shop_item.display} (MV)"
        if name in taken:
            name = f"{name} ({family_suffix[shop_item.family]})"
        taken.add(name)
        SHOP_ITEM_NAMES[shop_item] = name
        offsets = MV_SHOP_FAMILY_OFFSETS if shop_item.multiverse else SHOP_FAMILY_OFFSETS
        items.append(Item(
            name=name,
            code=ITEM_ID_BASE + offsets[shop_item.family] + shop_item.slot,
            group=SHOP_FAMILY_GROUPS[shop_item.family],
            classification="useful",
            kind=KIND_SHOP,
            blueprint=shop_item.blueprint,
            family=shop_item.family,
            rarity=shop_item.rarity,
            count=2 if shop_item.family in ("weapon", "drone") else 1,
        ))

    for slot, name, race, skill in CREW_ITEMS_RAW:
        items.append(Item(
            name=name,
            code=ITEM_ID_BASE + ITEM_OFFSET_CREW + slot,
            group=GROUP_CREW_MEMBERS,
            classification="useful",
            kind=KIND_CREW,
            race=race,
            skill=skill,
            count=0,
        ))

    for slot, name, race, skill in PROGRESSIVE_CREW_RAW:
        tiers = 3 if skill is not None else 2
        items.append(Item(
            name=name,
            code=ITEM_ID_BASE + ITEM_OFFSET_CREW + slot,
            group=GROUP_CREW_MEMBERS,
            classification="useful",
            kind=KIND_CREW,
            race=race,
            skill=skill,
            tiers=tiers,
            count=tiers,
        ))

    for ship in ALL_SHIPS:
        for system in SYSTEMS:
            if system.max_level > 1:
                items.append(Item(
                    name=f"{ship.display}: Progressive {system.display}",
                    code=ITEM_ID_BASE + ITEM_OFFSET_SHIP_SYSTEM_LEVEL + ship.slot * 20 + system.slot,
                    group=GROUP_SHIP_SYSTEM_LEVELS,
                    classification="useful",
                    kind=KIND_CAP,
                    system=system.system_id,
                    ship=ship.blueprint,
                    count=system.max_level - 1,
                ))

    for slot, name, effect, weight in TRAPS_RAW:
        items.append(Item(
            name=name,
            code=ITEM_ID_BASE + ITEM_OFFSET_TRAP + slot,
            group=GROUP_TRAPS,
            classification="trap",
            kind=KIND_TRAP,
            trap_effect=effect,
            count=0,
            weight=weight,
        ))

    for family in SHOP_FAMILIES:
        family_size = sum(1 for shop_item in SHOP_ITEMS if shop_item.family == family)
        for number in range(1, (family_size + 1) // 2 + 1):
            items.append(Item(
                name=f"{BUNDLE_LABELS[family]} {number}",
                code=ITEM_ID_BASE + ITEM_OFFSET_BUNDLE + BUNDLE_FAMILY_OFFSETS[family] + number,
                group=GROUP_BUNDLES,
                classification="useful",
                kind=KIND_BUNDLE,
                family=family,
                count=2 if family in ("weapon", "drone") else 1,
            ))

    # Magic Hat (Multiverse): 9 items by family of destinations, or one item per destination.
    for slot, (group, keys) in enumerate(MAGIC_HAT_GROUPS):
        items.append(Item(
            name=f"Magic Hat: {group}",
            code=ITEM_ID_BASE + ITEM_OFFSET_MV_MAGIC_HAT + slot,
            group=GROUP_MAGIC_HAT,
            classification="useful",
            kind=KIND_HAT,
            family="by_group",
            hat=keys,
        ))
    for slot, (key, _menu, _sector, text) in enumerate(MAGIC_HAT_DESTINATIONS):
        place = text.removeprefix("Go to ").removeprefix("the ").removeprefix("an ").removeprefix("a ").rstrip(".")
        items.append(Item(
            name=f"Magic Hat: {place[0].upper()}{place[1:]}",
            code=ITEM_ID_BASE + ITEM_OFFSET_MV_MAGIC_HAT + 100 + slot,
            group=GROUP_MAGIC_HAT,
            classification="useful",
            kind=KIND_HAT,
            family="by_sector",
            hat=(key,),
        ))

    # sector_locks: two progressive passes per layout, one to go past sector 4, the second past sector 7.
    for layout in ALL_LAYOUTS:
        items.append(Item(
            name=f"Sector Pass ({layout.display})",
            code=ITEM_ID_BASE + ITEM_OFFSET_SECTOR_PASS + layout.index,
            group=GROUP_SECTOR_PASSES,
            classification="progression",
            kind=KIND_PASS,
            blueprint=layout.blueprint,
            ship=layout.ship,
            count=2,
        ))

    # hidden_flagship: one item for every ship.
    items.append(Item(
        name=FLAGSHIP_ITEM_NAME,
        code=ITEM_ID_BASE + ITEM_OFFSET_FLAGSHIP,
        group=GROUP_FLAGSHIP,
        classification="progression",
        kind=KIND_FLAGSHIP,
        count=1,
    ))
    # flagship_sabotage_items: up to 5 copies, how many is the option's.
    items.append(Item(
        name=SABOTAGE_ITEM_NAME,
        code=ITEM_ID_BASE + ITEM_OFFSET_FLAGSHIP + 1,
        group=GROUP_SABOTAGE,
        classification="useful",
        kind=KIND_SABOTAGE,
        count=5,
    ))

    return tuple(items)


def _build_locations() -> tuple[Location, ...]:
    locations: list[Location] = []

    for layout in ALL_LAYOUTS:
        for sector in range(1, SECTOR_COUNT + 1):
            locations.append(Location(
                name=f"{layout.display}: Reach sector {sector}",
                code=(LOCATION_ID_BASE + LOCATION_OFFSET_SECTOR
                      + layout.index * 10 + sector - 1),
                check_id=SECTOR_CHECK_FORMAT.format(layout=layout.blueprint, sector=sector),
                group=GROUP_SECTORS,
                ship=layout.ship,
                layout=layout.blueprint,
                sector=sector,
            ))

    for layout in ALL_LAYOUTS:
        locations.append(Location(
            name=f"{layout.display}: Defeat the Flagship",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_VICTORY + layout.index,
            check_id=VICTORY_CHECK_FORMAT.format(layout=layout.blueprint),
            group=GROUP_VICTORIES,
            ship=layout.ship,
            layout=layout.blueprint,
        ))

    for ship in SHIPS:
        for sector in range(1, SECTOR_COUNT + 1):
            locations.append(Location(
                name=f"{ship.display}: Reach sector {sector}",
                code=LOCATION_ID_BASE + LOCATION_OFFSET_CRUISER_SECTOR + ship.slot * 10 + sector - 1,
                check_id=f"cruiser:{ship.blueprint}:sector:{sector}",
                group=GROUP_SECTORS,
                ship=ship.blueprint,
                sector=sector,
            ))
        locations.append(Location(
            name=f"{ship.display}: Defeat the Flagship",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_CRUISER_VICTORY + ship.slot,
            check_id=f"cruiser:{ship.blueprint}:victory",
            group=GROUP_VICTORIES,
            ship=ship.blueprint,
        ))

    for slot, ship_blueprint, achievement, label in SHIP_ACHIEVEMENTS_RAW:
        ship = SHIPS_BY_BLUEPRINT[ship_blueprint]
        locations.append(Location(
            name=f"{ship.display}: {label}",
            code=(LOCATION_ID_BASE + LOCATION_OFFSET_SHIP_ACH
                  + ship.slot * MAX_ACHIEVEMENTS_PER_SHIP + slot),
            check_id=ACHIEVEMENT_CHECK_FORMAT.format(achievement=achievement),
            group=GROUP_SHIP_ACHIEVEMENTS,
            ship=ship_blueprint,
            achievement=achievement,
            description=ACHIEVEMENT_DESCRIPTIONS[achievement],
        ))

    for slot in range(1, MAX_SHOP_SLOTS + 1):
        locations.append(Location(
            name=f"Archipelago Shop {slot}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_SHOP + slot,
            check_id=SHOP_CHECK_FORMAT.format(slot=slot),
            group=GROUP_SHOP_SLOTS,
            shop_slot=slot,
        ))

    for system in SYSTEMS:
        locations.append(Location(
            name=f"Install {system.display}",
            code=(LOCATION_ID_BASE + LOCATION_OFFSET_SYSTEM + system.slot * 10),
            check_id=SYSTEM_CHECK_FORMAT.format(system=system.system_id),
            group=GROUP_SYSTEMS,
            system=system.system_id,
            level=1,
        ))
        for level in range(2, system.max_level + 1):
            locations.append(Location(
                name=f"{system.display} level {level}",
                code=(LOCATION_ID_BASE + LOCATION_OFFSET_SYSTEM
                      + system.slot * 10 + level - 1),
                check_id=SYSTEM_LEVEL_CHECK_FORMAT.format(
                    system=system.system_id, level=level),
                group=GROUP_SYSTEMS,
                system=system.system_id,
                level=level,
            ))

    for ship in ALL_SHIPS:
        for system in SYSTEMS:
            locations.append(Location(
                name=f"{ship.display}: Install {system.display}",
                code=LOCATION_ID_BASE + LOCATION_OFFSET_SHIP_SYSTEM + ship.slot * 20 + system.slot,
                check_id=SHIP_SYSTEM_CHECK_FORMAT.format(ship=ship.blueprint, system=system.system_id),
                group=GROUP_SHIP_SYSTEMS,
                ship=ship.blueprint,
                system=system.system_id,
                level=1,
            ))

    for ship in ALL_SHIPS:
        for n in range(1, MAX_FIGHTS_PER_SHIP + 1):
            locations.append(Location(
                name=f"{ship.display}: Fight {n} won",
                code=LOCATION_ID_BASE + LOCATION_OFFSET_FIGHT + ship.slot * 20 + n,
                check_id=FIGHT_CHECK_FORMAT.format(ship=ship.blueprint, n=n),
                group=GROUP_FIGHTS,
                ship=ship.blueprint,
                fight=n,
                description=f"Win {n} fight(s) in a single run with the {ship.display}.",
            ))

    for ship in ALL_SHIPS:
        for sector in range(1, SECTOR_COUNT + 1):
            for n in range(1, MAX_FIGHTS_PER_SECTOR + 1):
                locations.append(Location(
                    name=f"{ship.display}: Sector {sector} fight {n} won",
                    code=(LOCATION_ID_BASE + LOCATION_OFFSET_SECTOR_FIGHT + ship.slot * 40
                          + (sector - 1) * MAX_FIGHTS_PER_SECTOR + n),
                    check_id=SECTOR_FIGHT_CHECK_FORMAT.format(ship=ship.blueprint, sector=sector, n=n),
                    group=GROUP_SECTOR_FIGHTS,
                    ship=ship.blueprint,
                    sector=sector,
                    fight=n,
                    description=f"Win {n} fight(s) in sector {sector} of a run with the {ship.display}.",
                ))

    for power, sector in REACTOR_THRESHOLDS:
        locations.append(Location(
            name=f"Reactor Power {power}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_REACTOR + power,
            check_id=REACTOR_CHECK_FORMAT.format(n=power),
            group=GROUP_REACTOR,
            sector=sector,
            level=power,
            description=f"Have a reactor of {power} power in a run.",
        ))

    for n in range(1, MAX_BEACON_CHECKS + 1):
        count = n * BEACON_STEP
        locations.append(Location(
            name=f"Explore {count} Beacons",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_BEACONS + n,
            check_id=BEACON_CHECK_FORMAT.format(n=count),
            group=GROUP_BEACONS,
            fight=n,
            description=f"Explore {count} beacons in all, counted across every run of the seed.",
        ))

    for n in range(1, MAX_BLUE_CHOICE_CHECKS + 1):
        locations.append(Location(
            name=f"Blue Choice {n}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_BLUE_CHOICES + n,
            check_id=BLUE_CHOICE_CHECK_FORMAT.format(n=n),
            group=GROUP_BLUE_CHOICES,
            fight=n,
            description=f"Pick a blue choice in an event for the {n}th time, counted across every run of the seed.",
        ))

    for n in range(1, MAX_EVENT_CHECKS + 1):
        locations.append(Location(
            name=f"Archipelago Event {n}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_EVENT + n,
            check_id=EVENT_CHECK_FORMAT.format(n=n),
            group=GROUP_EVENTS,
            fight=n,
            description=f"Free the package of the {n}th Archipelago event (a relay or the pirates).",
        ))

    for slot, race, label in CREW_RACES:
        locations.append(Location(
            name=f"First {label} aboard",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_CREW + slot,
            check_id=CREW_CHECK_FORMAT.format(race=race),
            group=GROUP_CREW,
            race=race,
        ))

    for slot, race, label, rare in MV_CREW_RACES:
        locations.append(Location(
            name=f"First {label} aboard",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_CREW + slot,
            check_id=CREW_CHECK_FORMAT.format(race=race),
            group=GROUP_MV_CREW_RARE if rare else GROUP_MV_CREW,
            race=race,
        ))

    for slot, achievement, label, tier in GENERAL_ACHIEVEMENTS_RAW:
        locations.append(Location(
            name=f"Achievement: {label}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_GENERAL_ACH + slot,
            check_id=ACHIEVEMENT_CHECK_FORMAT.format(achievement=achievement),
            group=GROUP_GENERAL_ACHIEVEMENTS,
            achievement=achievement,
            tier=tier,
            description=ACHIEVEMENT_DESCRIPTIONS[achievement],
        ))

    for slot, achievement, label in MV_ACHIEVEMENTS_RAW:
        locations.append(Location(
            name=f"MV Achievement: {label}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_MV_ACH + slot,
            check_id=ACHIEVEMENT_CHECK_FORMAT.format(achievement=achievement),
            group=GROUP_MV_ACHIEVEMENTS,
            achievement=achievement,
        ))

    # Multiverse's endings: the Flagship and the true ending are checks like any; the others are long or hidden,
    # so they only ever hold filler. Slots never move once published.
    for slot, key, label, rare in MV_ENDINGS:
        locations.append(Location(
            name=f"Multiverse Ending: {label}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_MV_ENDING + slot,
            check_id=f"mvend:{key}",
            group=GROUP_MV_ENDINGS_RARE if rare else GROUP_MV_ENDINGS,
            description=f"Reach Multiverse's {label} ending and beat the boss it asks for.",
        ))

    # Multiverse's ship quests: the game unlocking a ship's Type A (a quest done), which Archipelago refuses but
    # counts. Long and random, so filler only.
    for ship in MV_SHIPS:
        locations.append(Location(
            name=f"Multiverse Quest: {ship.display}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_MV_QUEST + ship.slot,
            check_id=f"mvquest:{ship.blueprint}",
            group=GROUP_MV_QUESTS,
            ship=ship.blueprint,
        ))

    # Multiverse characters (unique crew): the first time each one joins. Most come from rare events: filler only.
    for slot, blueprint, label in MV_CHARACTERS_RAW:
        locations.append(Location(
            name=f"Recruit {label}",
            code=LOCATION_ID_BASE + LOCATION_OFFSET_MV_CHARACTER + slot,
            check_id=f"char:{blueprint}",
            group=GROUP_MV_CHARACTERS,
            description=f"Have {label}, a Multiverse character, join your crew.",
        ))

    return tuple(locations)


ITEMS: tuple[Item, ...] = _build_items()
ITEMS_BY_NAME: dict[str, Item] = {item.name: item for item in ITEMS}

LOCATIONS: tuple[Location, ...] = _build_locations()
LOCATIONS_BY_NAME: dict[str, Location] = {loc.name: loc for loc in LOCATIONS}


def _name_groups(entries) -> dict[str, set[str]]:
    groups: dict[str, set[str]] = {}
    for entry in entries:
        groups.setdefault(entry.group, set()).add(entry.name)
    return groups


ITEM_NAME_GROUPS: dict[str, set[str]] = _name_groups(ITEMS)
LOCATION_NAME_GROUPS: dict[str, set[str]] = _name_groups(LOCATIONS)

SHIP_KEY_NAMES: dict[str, str] = {
    item.blueprint: item.name for item in ITEMS if item.group == GROUP_SHIP_KEYS
}
LAYOUT_ITEM_NAMES: dict[str, str] = {
    item.blueprint: item.name for item in ITEMS if item.group == GROUP_SHIP_LAYOUTS
}
BLUEPRINT_ITEM_NAMES: dict[str, str] = {
    item.system: item.name for item in ITEMS if item.group == GROUP_BLUEPRINTS
}


def _check() -> None:
    def unique(values, label):
        seen = set()
        for value in values:
            if value in seen:
                raise ValueError(f"duplicate {label}: {value!r}")
            seen.add(value)

    unique([item.name for item in ITEMS], "item name")
    unique([item.code for item in ITEMS], "item id")
    unique([loc.name for loc in LOCATIONS], "location name")
    unique([loc.code for loc in LOCATIONS], "location id")
    unique([loc.check_id for loc in LOCATIONS], "check id")
    unique([ship.slot for ship in SHIPS], "ship slot")
    unique([system.slot for system in SYSTEMS], "system slot")

    required = {
        KIND_SHIP: "blueprint",
        KIND_CAP: "system",
        KIND_START: "system",
        KIND_FILLER: "resource",
        KIND_TRAP: "trap_effect",
        KIND_SHOP: "blueprint",
        KIND_WEAPON: "blueprint",
        KIND_DRONE: "blueprint",
        KIND_AUGMENT: "blueprint",
        KIND_CREW: "race",
    }
    for item in ITEMS:
        if item.kind not in KINDS_IMPLEMENTED:
            raise ValueError(f"{item.name!r} has a kind unknown to the contract: {item.kind!r}")
        if item.kind not in required:
            continue
        if getattr(item, required[item.kind]) is None:
            raise ValueError(
                f"{item.name!r} is of kind {item.kind!r} but has no "
                f"{required[item.kind]!r}"
            )

    for layout in ALL_LAYOUTS:
        unknown_systems = [s for s in layout.start_systems if s not in SYSTEMS_BY_ID]
        if unknown_systems:
            raise ValueError(
                f"{layout.blueprint} starts with unknown systems: {unknown_systems}"
            )
        unknown_slots = [s for s in layout.empty_slots if s not in SYSTEMS_BY_ID]
        if unknown_slots:
            raise ValueError(
                f"{layout.blueprint} has slots for unknown systems: {unknown_slots}"
            )
        both = set(layout.start_systems) & set(layout.empty_slots)
        if both:
            raise ValueError(f"{layout.blueprint} has {sorted(both)} both at start and as an empty slot")
        unsold = set(layout.empty_slots) & NEVER_SOLD_SYSTEMS
        if unsold:
            raise ValueError(
                f"{layout.blueprint} has an empty slot for {sorted(unsold)}, which no shop "
                "sells (rarity 0): the logic would assume an impossible purchase"
            )
    if set(LAYOUT_EMPTY_SLOTS) != {layout.blueprint for layout in ALL_LAYOUTS}:
        raise ValueError(
            "LAYOUT_EMPTY_SLOTS_RAW and the layout list do not match: "
            "regenerate the block from ftl.dat."
        )
    if set(LAYOUT_START_LEVELS) != {layout.blueprint for layout in ALL_LAYOUTS}:
        raise ValueError(
            "LAYOUT_START_LEVELS_RAW and the layout list do not match: "
            "regenerate the block from ftl.dat."
        )
    for layout in ALL_LAYOUTS:
        for system, level in LAYOUT_START_LEVELS[layout.blueprint].items():
            if (level > 0) != (system in layout.start_systems):
                raise ValueError(f"{layout.blueprint} starts with {system} at level {level}, "
                                 "which disagrees with its start systems")
    if set(LAYOUT_SYSTEMS) != {layout.blueprint for layout in ALL_LAYOUTS}:
        raise ValueError(
            "LAYOUT_SYSTEMS_RAW and the layout list do not match: "
            "regenerate the block from ftl.dat."
        )

    for slot, ship_blueprint, achievement, _ in SHIP_ACHIEVEMENTS_RAW:
        if slot >= MAX_ACHIEVEMENTS_PER_SHIP:
            raise ValueError(
                f"{achievement} occupies slot {slot} of {ship_blueprint}, beyond the "
                f"{MAX_ACHIEVEMENTS_PER_SHIP} reserved: widen LOCATION_OFFSET_SHIP_ACH."
            )

    for blueprint in ALWAYS_UNLOCKED_LAYOUTS:
        if blueprint not in LAYOUTS_BY_BLUEPRINT:
            raise ValueError(f"ALWAYS_UNLOCKED_LAYOUTS cites an unknown layout: {blueprint!r}")
    known_achievements = {loc.achievement for loc in LOCATIONS}
    for achievement in CROSS_RUN_ACHIEVEMENTS:
        if achievement not in known_achievements:
            raise ValueError(f"CROSS_RUN_ACHIEVEMENTS cites an unknown achievement: {achievement!r}")

    if ITEMS and LOCATIONS and max(item.code for item in ITEMS) >= LOCATION_ID_BASE:
        raise ValueError("the item id range overflows into the location id range")

    if LOCATIONS and max(loc.code for loc in LOCATIONS) >= 2 ** 31:
        raise ValueError("ids go past 2^31: 32-bit trackers will truncate them")

    if VICTORY_ITEM_NAME in ITEMS_BY_NAME:
        raise ValueError(f"{VICTORY_ITEM_NAME!r} must stay an event item, without a code")

    if FILLER_ITEM_NAME not in ITEMS_BY_NAME:
        raise ValueError(f"the default filler {FILLER_ITEM_NAME!r} does not exist")

    for item in ITEMS:
        if item.kind == KIND_FILLER and item.resource not in RESOURCES_IMPLEMENTED:
            raise ValueError(
                f"{item.name!r} uses resource {item.resource!r}, missing from "
                "RESOURCES_IMPLEMENTED: add it here AND in filler.lua."
            )
        if item.kind == KIND_TRAP and item.trap_effect not in TRAP_EFFECTS_IMPLEMENTED:
            raise ValueError(
                f"{item.name!r} uses effect {item.trap_effect!r}, missing from "
                "TRAP_EFFECTS_IMPLEMENTED: add it here AND in filler.lua."
            )

    for item in ITEMS:
        if item.kind != KIND_SHOP:
            continue
        shop_item = next((known for known, name in SHOP_ITEM_NAMES.items() if name == item.name), None)
        if shop_item is None:
            raise ValueError(f"{item.name!r} cites a blueprint missing from SHOP_ITEMS_RAW")
        if shop_item.rarity <= 0:
            raise ValueError(
                f"{item.name!r} has rarity zero: no shop will ever offer it, "
                "the item would have no visible effect."
            )


def _check_vanilla_totals() -> None:
    expected = {
        "ships": (len(SHIPS), 10),
        "layouts": (len(LAYOUTS), 28),
        "systems": (len(SYSTEMS), 16),
        "ship achievements": (len(SHIP_ACHIEVEMENTS_RAW), 30),
        "general achievements": (len(GENERAL_ACHIEVEMENTS_RAW), 21),
        "sellable items": (len(SHOP_ITEMS), 74),
        "locations": (len(LOCATIONS), 28 * SECTOR_COUNT + 28 + 30 + 21 + MAX_SHOP_SLOTS
                      + sum(system.max_level for system in SYSTEMS) + len(CREW_RACES) + len(MV_CREW_RACES)
                      + 10 * 16 + len(MV_LAYOUTS) * (SECTOR_COUNT + 1) + len(MV_SHIPS) * 16
                      + len(MV_ACHIEVEMENTS_RAW) + len(ALL_SHIPS) * MAX_FIGHTS_PER_SHIP
                      + len(ALL_SHIPS) * SECTOR_COUNT * MAX_FIGHTS_PER_SECTOR
                      + MAX_EVENT_CHECKS + len(REACTOR_THRESHOLDS) + len(MV_ENDINGS) + len(MV_SHIPS)
                      + MAX_BEACON_CHECKS + len(MV_CHARACTERS_RAW) + 10 * (SECTOR_COUNT + 1)
                      + MAX_BLUE_CHOICE_CHECKS),
    }
    wrong = {label: pair for label, pair in expected.items() if pair[0] != pair[1]}
    if wrong:
        details = ", ".join(f"{label}: {got} instead of {want}"
                            for label, (got, want) in wrong.items())
        raise ValueError(
            f"the table no longer matches vanilla FTL ({details}). "
            "Regenerate the block from ftl.dat."
        )


_check()
_check_vanilla_totals()
