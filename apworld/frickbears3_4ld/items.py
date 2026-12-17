from typing import NamedTuple

from BaseClasses import Item, ItemClassification

from .data import (ANIMATRONICS, CAM6_ITEM, CAMERA_ITEMS, CONTROLS, DIFFICULTIES, FILLER, FOXY_CHEST_NAMES,
                   GAME_NAME, GOLDEN_FREDSWEEPER, GUARDS, ITEM_BASE, NIGHT_SHOP_ITEMS, ROCKSTAR_BONNIE,
                   ROCKSTAR_CHICA, ROCKSTAR_FOXY, ROCKSTAR_FREDDY, SHOPKEEPERS, TRAPS)
from .stock_data import CARTRIDGE_NAMES, CONSUMABLE_NAMES, UPGRADE_CHAINS, UPGRADE_NAMES

# Every run starts with $0 / 1 life; each copy adds $25 (4 copies, up to $100) / 1 life (3 copies, up to 4)
PROGRESSIVE_STARTING_MONEY = "Progressive Starting Money"
PROGRESSIVE_STARTING_LIVES = "Progressive Starting Lives"
STARTING_MONEY_COPIES = 4
STARTING_LIVES_COPIES = 3
# Progressive Shop Discount: each copy makes every shopkeeper price 10% cheaper (summed, not
# compounded: 5 copies = 50% off). It doesn't change what the FazEnt Representative pays. (Ids 400, 403 and 405
# are unused: don't reuse them.)
PROGRESSIVE_SHOP_DISCOUNT = "Progressive Shop Discount"
SHOP_DISCOUNT_COPIES = 5
SHOP_DISCOUNT_STEP = 0.1


class FB3Item(Item):
    game = GAME_NAME


class ItemData(NamedTuple):
    code: int
    classification: ItemClassification
    kind: str        # guard / shopkeeper / animatronic / control / filler / trap / ...
    game_id: int     # the game's own id (guard, shop, animatronic, control index, filler index)


item_table: dict[str, ItemData] = {}

for gid, name in enumerate(GUARDS):
    item_table[name] = ItemData(ITEM_BASE + gid, ItemClassification.progression, "guard", gid)

for sid, name in enumerate(SHOPKEEPERS):
    item_table[name] = ItemData(ITEM_BASE + 100 + sid, ItemClassification.progression, "shopkeeper", sid)

# Marionette (16) is only an item with Randomize Marionette (replacements start every run instead of her); the
# replacements then aren't items.
for aid, name, *_ in ANIMATRONICS:
    item_table[name] = ItemData(ITEM_BASE + 200 + aid, ItemClassification.progression, "animatronic", aid)

# the money logic counts these two: starting money and a discount can put a purchase in reach (the logic only
# sees progression items)
item_table[PROGRESSIVE_STARTING_MONEY] = ItemData(ITEM_BASE + 401, ItemClassification.progression_skip_balancing,
                                                  "run_start", 0)
item_table[PROGRESSIVE_STARTING_LIVES] = ItemData(ITEM_BASE + 402, ItemClassification.useful, "run_start", 1)
item_table[PROGRESSIVE_SHOP_DISCOUNT] = ItemData(ITEM_BASE + 404, ItemClassification.progression_skip_balancing,
                                                 "run_start", 3)

for cid, name in enumerate(CONTROLS):
    item_table[name] = ItemData(ITEM_BASE + 500 + cid, ItemClassification.progression, "control", cid)

for cam, name in CAMERA_ITEMS.items():
    item_table[name] = ItemData(ITEM_BASE + 600 + cam, ItemClassification.progression, "camera", cam)
item_table[CAM6_ITEM] = ItemData(ITEM_BASE + 606, ItemClassification.progression, "camera", 6)   # Randomize Marionette

# Golden Fredsweeper: unlocks it in the Extras menu (progression when its check is on: see FB3World.create_item)
item_table[GOLDEN_FREDSWEEPER] = ItemData(ITEM_BASE + 1100, ItemClassification.useful, "minigame", 7)

for fid, name in enumerate(FILLER):
    item_table[name] = ItemData(ITEM_BASE + 700 + fid, ItemClassification.filler, "filler", fid)

for tid, name in enumerate(TRAPS):
    item_table[name] = ItemData(ITEM_BASE + 800 + tid, ItemClassification.trap, "trap", tid)

# Randomize Night Shop Items: each one only shows up in the in-night Shop Tab once found. (King's Prize is made
# progression per world when the King's Prize Wheel Spin check is on: see FB3World.create_item.)
for nid, name in enumerate(NIGHT_SHOP_ITEMS):
    item_table[name] = ItemData(ITEM_BASE + 1000 + nid, ItemClassification.useful, "night_shop", nid)

# Randomize Rockstar Shops: the four Rockstars' stock as items. Item id = 2000 + shop * 100 + the first stock
# id of its chain; every copy received is the next step of the chain (Overcharge, then Overcharge+, ...). Where an
# upgrade branches, the "+" step comes first and the last copy adds the other branch; both are kept (3 Progressive
# Overcharge = Overcharge+ and Power Hour).
# Freddy's upgrades and Bonnie's cartridges are yours for every run once received; Chica's Ultras, Foxy's chests and
# Freddy's Dead Ringer can be bought in their shops once received (an Ultra also comes with one free copy). Dead
# Ringer makes round 10 the Phony Boss, so owning it every run would make every round 10 the Phony Boss.
# Every guard starts every run with the BB, Chica and Mangle cartridges (set_guard_parameters: minigames [1, 2, 8]),
# and Bonnie never sells a cartridge you own, so those three are not Bonnie's checks. With Shuffle Starting
# Games runs start with no games and those three are items only: no checks, and Bonnie never sells them.
# The tables below list all 15 (the three need item ids); FB3World.stock_shop() always leaves them out.
STARTING_CARTRIDGES = {1, 2, 8}
STOCK_SHOPS: dict[int, dict[str, list[int]]] = {   # shop id: {item name: chain of the game's stock ids}
    ROCKSTAR_FREDDY: {
        (f"Progressive {UPGRADE_NAMES[ch[0]]}" if len(ch) > 1 else UPGRADE_NAMES[ch[0]]): ch for ch in UPGRADE_CHAINS},
    ROCKSTAR_BONNIE: {n: [i] for i, n in CARTRIDGE_NAMES.items()},
    ROCKSTAR_CHICA: {n: [i] for i, n in CONSUMABLE_NAMES.items()},
    ROCKSTAR_FOXY: {n: [i] for i, n in FOXY_CHEST_NAMES.items()},
}
CARTRIDGE_ITEMS = list(STOCK_SHOPS[ROCKSTAR_BONNIE])
STARTING_CARTRIDGE_ITEMS = [CARTRIDGE_NAMES[i] for i in sorted(STARTING_CARTRIDGES)]
# Each stock id's own name (one location per stock id per difficulty)
STOCK_NAMES: dict[int, dict[int, str]] = {
    ROCKSTAR_FREDDY: {i: UPGRADE_NAMES[i] for ch in UPGRADE_CHAINS for i in ch},
    ROCKSTAR_BONNIE: dict(CARTRIDGE_NAMES),
    ROCKSTAR_CHICA: dict(CONSUMABLE_NAMES),
    ROCKSTAR_FOXY: dict(FOXY_CHEST_NAMES),
}
# Stock that the logic can need: Dead Ringer (Billy), cartridges (Fredsweeper, every minigame)
# Foxy's chests: each chest's check is its first good reward, so the chest item is needed for it
_PROGRESSION_STOCK = {ROCKSTAR_BONNIE, ROCKSTAR_FOXY}
DEAD_RINGER = "Dead Ringer"
DEAD_RINGER_ID = 60
FREDSWEEPER_CARTRIDGE = "Freddy Cartridge"

for _sid, _items in STOCK_SHOPS.items():
    for _name, _chain in _items.items():
        assert _name not in item_table, f"stock item name clash: {_name}"
        if _sid in _PROGRESSION_STOCK or _name == DEAD_RINGER:
            _cls = ItemClassification.progression
        elif len(_chain) > 1:
            # El Chip's AP trade needs an upgrade you own (rules.any_upgrade). (Owning a step doesn't matter for
            # Freddy's shop: buying a step's check is what puts the next step's check on sale.)
            _cls = ItemClassification.progression_skip_balancing
        else:
            _cls = ItemClassification.useful
        item_table[_name] = ItemData(ITEM_BASE + 2000 + _sid * 100 + _chain[0], _cls, "stock", _sid)


def stock_chain_of(sid: int, stock_id: int) -> tuple[str, int]:
    """(item name, steps needed before this stock id shows up) for one stock id."""
    for name, chain in STOCK_SHOPS[sid].items():
        if stock_id in chain:
            return name, chain.index(stock_id)
    raise KeyError(stock_id)


# ---------------------------------------------------------------- Difficultysanity
# Every guard, shopkeeper, animatronic, control, cam, night shop item, Rockstar stock item (each difficulty its own
# chains) and the Progressive Starting Money / Lives / Shop Discount items has one item per difficulty, named
# "Name (Difficulty)", id = its plain id + 10000 * (tier + 1). They're separate, not
# progressive: any difficulty's can come first. Not split: Golden Fredsweeper (an Extras game), filler, traps.
DS_KINDS = {"guard", "shopkeeper", "animatronic", "control", "camera", "night_shop", "stock"}
DS_RUN_START = {PROGRESSIVE_STARTING_MONEY, PROGRESSIVE_STARTING_LIVES, PROGRESSIVE_SHOP_DISCOUNT}


def ds_name(name: str, tier: int) -> str:
    return f"{name} ({DIFFICULTIES[tier]})"


DS_BASE: dict[str, tuple[str, int]] = {}   # "Jeremy (Hard)" -> ("Jeremy", 2)
for _name, _d in list(item_table.items()):
    if _d.kind in DS_KINDS or _name in DS_RUN_START:
        for _t in range(len(DIFFICULTIES)):
            _n = ds_name(_name, _t)
            assert _n not in item_table, f"Difficultysanity item name clash: {_n}"
            item_table[_n] = ItemData(_d.code + 10000 * (_t + 1), _d.classification, _d.kind, _d.game_id)
            DS_BASE[_n] = (_name, _t)


def base_name(name: str) -> str:
    """The plain item a Difficultysanity item is a copy of ("Jeremy (Hard)" -> "Jeremy"); others unchanged."""
    return DS_BASE[name][0] if name in DS_BASE else name


item_name_to_id = {name: data.code for name, data in item_table.items()}


def _with_ds(names: set[str]) -> set[str]:
    return names | {n for n, (b, _t) in DS_BASE.items() if b in names}


item_name_groups = {
    "Guards": _with_ds(set(GUARDS)),
    "Shopkeepers": _with_ds(set(SHOPKEEPERS)),
    "Animatronics": {name for name, d in item_table.items() if d.kind == "animatronic"},
    "Controls": _with_ds(set(CONTROLS)),
    "Cameras": _with_ds(set(CAMERA_ITEMS.values()) | {CAM6_ITEM}),
    "Filler": set(FILLER),
    "Traps": set(TRAPS),
    "Upgrades": _with_ds(set(STOCK_SHOPS[ROCKSTAR_FREDDY])),
    "Cartridges": _with_ds(set(STOCK_SHOPS[ROCKSTAR_BONNIE])),
    "Ultras": _with_ds(set(STOCK_SHOPS[ROCKSTAR_CHICA])),
    "Night Shop": _with_ds(set(NIGHT_SHOP_ITEMS)),
}
for _t, _diff in enumerate(DIFFICULTIES):
    item_name_groups[f"{_diff} Items"] = {n for n, (_b, t) in DS_BASE.items() if t == _t}

# Filler weights (relative). Edit freely; traps use the YAML weights instead. With Randomize Rockstar Shops
# on, Random Ultra Item is left out (Rockstar Chica's Ultras are real items then).
FILLER_WEIGHTS = {
    "Power +10%": 6, "Power +25%": 4, "Full Power": 1,
    "1 Token": 2, "5 Tokens": 4, "10 Tokens": 5, "25 Tokens": 2, "50 Tokens": 1,
    "$0.10": 2, "$1.00": 5, "$5.00": 4, "$10.00": 3, "$25.00": 1, "$50.00": 1,
    "Random Ultra Item": 3, "Full Heal": 1,
}
