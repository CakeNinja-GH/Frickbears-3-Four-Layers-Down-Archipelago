from typing import NamedTuple

from BaseClasses import Location

from .data import ANIMATRONICS, DIFFICULTIES, GAME_NAME, GUARDS, LOCATION_BASE, MINIGAMES, SHOPKEEPERS
from .items import STOCK_NAMES

MAX_SHOP_SLOTS = 5
MAX_GUARDS = len(GUARDS)
KINGS_PRIZE = "King's Prize Wheel Spin"   # the night-shop item is "King's Prize"
GOLDEN_FREDSWEEPER_CHECK = "Golden Fredsweeper"   # beat it once
MAX_FLOOR = 10


class FB3Location(Location):
    game = GAME_NAME


class LocationData(NamedTuple):
    code: int
    kind: str      # anim_win / guard_win / guard_unlock / guard_count / shop / rockstar / kings_prize / floor / ...
    game_id: int   # animatronic, guard, shop id, floor, or guard / animatronic count (guard_floor: the guard)
    tier: int      # difficulty tier (Difficultysanity checks, shop items), else 0
    slot: int = 0  # shop items: which of that shopkeeper's AP items (1-5); rockstar: the stock id; guard_floor: floor


def on_difficulty(name: str, tier: int) -> str:
    """Difficultysanity: every check that comes once per difficulty is its plain name + "(Difficulty)"."""
    return f"{name} ({DIFFICULTIES[tier]})"


def win_name(name: str) -> str:
    """A guard's or an animatronic's Win check: a won run as that guard / with that animatronic, any difficulty."""
    return f"{name} Win"


def win_ds_name(name: str, tier: int) -> str:
    return on_difficulty(win_name(name), tier)


def shop_item_name(name: str, slot: int) -> str:
    return f"{name} AP Item #{slot}"


def shop_item_ds_name(name: str, slot: int, tier: int) -> str:
    return on_difficulty(shop_item_name(name, slot), tier)


def rockstar_item_name(sid: int, stock_id: int) -> str:
    return f"{SHOPKEEPERS[sid]} {STOCK_NAMES[sid][stock_id]}"


def rockstar_item_ds_name(sid: int, stock_id: int, tier: int) -> str:
    return on_difficulty(rockstar_item_name(sid, stock_id), tier)


def guard_unlock_name(gid: int) -> str:
    return f"Unlock Condition for {GUARDS[gid]}"


def guard_count_name(n: int) -> str:
    return f"Unlock {n} Guards"


def guard_count_ds_name(n: int, tier: int) -> str:
    return on_difficulty(guard_count_name(n), tier)


def kings_prize_ds_name(tier: int) -> str:
    return on_difficulty(KINGS_PRIZE, tier)


def floor_name(floor: int) -> str:
    return f"Floor {floor} Clear"


def floor_ds_name(floor: int, tier: int) -> str:
    return on_difficulty(floor_name(floor), tier)


# Floor Checks per_guard: one set of floors per guard
def guard_floor_name(gid: int, floor: int) -> str:
    return f"{GUARDS[gid]} {floor_name(floor)}"


def guard_floor_ds_name(gid: int, floor: int, tier: int) -> str:
    return on_difficulty(guard_floor_name(gid, floor), tier)


def anim_count_name(n: int) -> str:
    return f"{n} Animatronics Won"


def anim_count_ds_name(n: int, tier: int) -> str:
    return on_difficulty(anim_count_name(n), tier)


def minigame_score_name(game: int, level: int) -> str:
    # "Air Adventure Hi-Score 1" / 2 / 3
    return f"{MINIGAMES[game]} Hi-Score {level + 1}"


location_table: dict[str, LocationData] = {}

# Win checks: one per animatronic (6000 + id) and per guard (6100 + id), from a won run on any difficulty.
# Difficultysanity: one per difficulty instead (animatronics tier*100 + id, guards 500 + tier*25 + id).
for aid, name, *_ in ANIMATRONICS:
    location_table[win_name(name)] = LocationData(LOCATION_BASE + 6000 + aid, "anim_win", aid, 0)
for gid, name in enumerate(GUARDS):
    location_table[win_name(name)] = LocationData(LOCATION_BASE + 6100 + gid, "guard_win", gid, 0)

for tier in range(5):
    for aid, name, *_ in ANIMATRONICS:
        location_table[win_ds_name(name, tier)] = LocationData(
            LOCATION_BASE + tier * 100 + aid, "anim_win", aid, tier)
    for gid, name in enumerate(GUARDS):
        location_table[win_ds_name(name, tier)] = LocationData(
            LOCATION_BASE + 500 + tier * 25 + gid, "guard_win", gid, tier)

for gid in range(3, 21):
    location_table[guard_unlock_name(gid)] = LocationData(LOCATION_BASE + 700 + gid, "guard_unlock", gid, 0)

for n in range(1, MAX_GUARDS + 1):
    location_table[guard_count_name(n)] = LocationData(LOCATION_BASE + 750 + n, "guard_count", n, 0)

# Shopkeepers' AP items (6300 + shop*10 + slot) and, with Randomize Rockstar Shops, every Rockstar stock item
# (6500 + shop*100 + stock id), bought on any difficulty. Difficultysanity: one set per difficulty instead (1000 +
# tier*200 + shop*10 + slot, 3000 + tier*400 + shop*100 + stock id), a purchase only paying out the difficulty it was
# bought on.
for sid, name in enumerate(SHOPKEEPERS):
    for slot in range(1, MAX_SHOP_SLOTS + 1):
        location_table[shop_item_name(name, slot)] = LocationData(
            LOCATION_BASE + 6300 + sid * 10 + slot, "shop", sid, 0, slot)
for sid, names in STOCK_NAMES.items():
    for stock_id in names:
        location_table[rockstar_item_name(sid, stock_id)] = LocationData(
            LOCATION_BASE + 6500 + sid * 100 + stock_id, "rockstar", sid, 0, stock_id)
for tier in range(5):
    for sid, name in enumerate(SHOPKEEPERS):
        for slot in range(1, MAX_SHOP_SLOTS + 1):
            location_table[shop_item_ds_name(name, slot, tier)] = LocationData(
                LOCATION_BASE + 1000 + tier * 200 + sid * 10 + slot, "shop", sid, tier, slot)
    for sid, names in STOCK_NAMES.items():
        for stock_id in names:
            location_table[rockstar_item_ds_name(sid, stock_id, tier)] = LocationData(
                LOCATION_BASE + 3000 + tier * 400 + sid * 100 + stock_id, "rockstar", sid, tier, stock_id)

location_table[KINGS_PRIZE] = LocationData(LOCATION_BASE + 950, "kings_prize", 0, 0)

# Difficultysanity: guard counts (5400 + tier*25 + n: n guards yours on that difficulty) and the King's Prize (5600 +
# tier), in place of the single ones
for tier in range(5):
    for n in range(1, MAX_GUARDS + 1):
        location_table[guard_count_ds_name(n, tier)] = LocationData(LOCATION_BASE + 5400 + tier * 25 + n,
                                                                    "guard_count", n, tier)
    location_table[kings_prize_ds_name(tier)] = LocationData(LOCATION_BASE + 5600 + tier, "kings_prize", 0, tier)
location_table[GOLDEN_FREDSWEEPER_CHECK] = LocationData(LOCATION_BASE + 960, "golden_fredsweeper", 7, 0)

# Floor Checks: clearing floor 1-10 after a full salvage, on any difficulty (6200 + floor). Difficultysanity: one
# per difficulty instead (5000 + tier*20 + floor).
for floor in range(1, MAX_FLOOR + 1):
    location_table[floor_name(floor)] = LocationData(LOCATION_BASE + 6200 + floor, "floor", floor, 0)
for tier in range(5):
    for floor in range(1, MAX_FLOOR + 1):
        location_table[floor_ds_name(floor, tier)] = LocationData(LOCATION_BASE + 5000 + tier * 20 + floor, "floor",
                                                                  floor, tier)

# Floor Checks per_guard: each guard's floor 1-10 cleared after a full salvage, on any difficulty (8000 + guard*20 +
# floor). Difficultysanity: one per difficulty instead (9000 + tier*500 + guard*20 + floor).
for gid in range(MAX_GUARDS):
    for floor in range(1, MAX_FLOOR + 1):
        location_table[guard_floor_name(gid, floor)] = LocationData(LOCATION_BASE + 8000 + gid * 20 + floor,
                                                                    "guard_floor", gid, 0, floor)
for tier in range(5):
    for gid in range(MAX_GUARDS):
        for floor in range(1, MAX_FLOOR + 1):
            location_table[guard_floor_ds_name(gid, floor, tier)] = LocationData(
                LOCATION_BASE + 9000 + tier * 500 + gid * 20 + floor, "guard_floor", gid, tier, floor)

# Animatronics Won Checks: n different animatronics' Win checks done (7000 + n). Difficultysanity: n of one
# difficulty's Win checks (7100 + tier*100 + n).
for n in range(1, len(ANIMATRONICS) + 1):
    location_table[anim_count_name(n)] = LocationData(LOCATION_BASE + 7000 + n, "anim_count", n, 0)
for tier in range(5):
    for n in range(1, len(ANIMATRONICS) + 1):
        location_table[anim_count_ds_name(n, tier)] = LocationData(LOCATION_BASE + 7100 + tier * 100 + n,
                                                                   "anim_count", n, tier)

# Minigame Score Checks: an All-Time Hi-Score of each game's target, per level (data.MINIGAME_TARGETS)
for level in range(3):
    for game in MINIGAMES:
        location_table[minigame_score_name(game, level)] = LocationData(LOCATION_BASE + 5200 + level * 20 + game,
                                                                        "minigame", game, level)

location_name_to_id = {name: data.code for name, data in location_table.items()}

location_name_groups = {
    "Animatronic Win Checks": {n for n, d in location_table.items() if d.kind == "anim_win"},
    "Guard Win Checks": {n for n, d in location_table.items() if d.kind == "guard_win"},
    "Guard Unlock Conditions": {n for n, d in location_table.items() if d.kind == "guard_unlock"},
    "Shopkeepers": {n for n, d in location_table.items() if d.kind in ("shop", "rockstar")},
    "Floors": {n for n, d in location_table.items() if d.kind in ("floor", "guard_floor")},
    "Animatronics Won": {n for n, d in location_table.items() if d.kind == "anim_count"},
    "Minigame Scores": {n for n, d in location_table.items() if d.kind == "minigame"},
}
