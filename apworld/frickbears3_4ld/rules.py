"""Logic: what each animatronic, guard and check needs.

Rules read like this:  rule(state) -> True when the location can be reached with what the player has.
`state.has(name, player)` / `state.count(name, player)` see items received AND items started with.
"""
import math
from types import SimpleNamespace
from typing import TYPE_CHECKING, Any, Callable, Union

from BaseClasses import CollectionState, ItemClassification
from worlds.generic.Rules import set_rule

from .data import (ALL_CAM_NAMES, ANIMATRONIC_NAMES, ANIMATRONICS, BOBBIEDOTS, BROWBOY, CAM6_ITEM, CARNIE, CONTROLS,
                   EL_CHIP, ELEANOR, GOLDEN_FREDSWEEPER, GUARDS, KINGS_PRIZE_ITEM, MARIONETTE, MASK_ANIMATRONICS, MORSE,
                   NURSE_DOLLIE, OMC, PARTY_MODE_GUARDS, ROCKSTAR_BONNIE, ROCKSTAR_CHICA, ROCKSTAR_FOXY,
                   ROCKSTAR_FREDDY, SALLY, SHOPKEEPERS, THE_MIMIC, TIPSY_BIRD, TURNAROUND_ANIMATRONICS)
from .items import (DEAD_RINGER, DEAD_RINGER_ID, FREDSWEEPER_CARTRIDGE, PROGRESSIVE_SHOP_DISCOUNT, PROGRESSIVE_STARTING_MONEY, SHOP_DISCOUNT_COPIES, SHOP_DISCOUNT_STEP,
                    STARTING_CARTRIDGES, STOCK_NAMES as STOCK_NAMES_BY_ID, STOCK_SHOPS, ds_name, item_table)
from .stock_data import CARTRIDGE_NAMES
from .locations import location_table
from .stock_data import CARTRIDGE_PRICES, CONSUMABLE_PRICES, UPGRADE_PRICES, UPGRADE_STEP_DOWN

if TYPE_CHECKING:
    from . import FB3World

Rule = Callable[[CollectionState], bool]
Req = Union[str, list, dict]


# ------------------------------------------------------------------ how to write a requirement
# "Mask"                      that item
# ["Mask", "Cam 2"]           all of them (a plain list always means "all")
# ANY("Mask", "Cam 2")        any one of them
# AT_LEAST(2, "Cam 1", ...)   at least that many of them
# They nest: ANY("Mask", ALL("Vents Tab", "Heater")).
# Names: any control (Cameras Tab, Vents Tab, Shop Tab, Games Tab, Left Door, Right Door, Fan, Mask, Flashlight,
# Audio Lure, Heater, Controlled Shock, Turning Around), any cam ("Cam 1" ... "Cam 8", not 6), or any other item.
# "Left Door"/"Right Door" mean "Doors" when Split Doors is off. Anything not randomized in this seed counts as
# owned, so you never have to think about which options are on. Fan is never needed: it always starts unlocked.

def ANY(*reqs: Req) -> dict:
    return {"any": list(reqs)}


def ALL(*reqs: Req) -> dict:
    return {"all": list(reqs)}


def AT_LEAST(n: int, *reqs: Req) -> dict:
    return {"at_least": n, "of": list(reqs)}


BOTH_DOORS = ALL("Left Door", "Right Door")
EVERY_CAM = ALL(*ALL_CAM_NAMES)   # Cam 6 is only ever missing with Randomize Marionette


def CAMS(n: int, *cams: str) -> dict:
    """At least n of these cams (default: any of the 8)."""
    return AT_LEAST(n, *(cams or ALL_CAM_NAMES))
BEHIND = "Turning Around"
SHOCK = "Controlled Shock"


# ------------------------------------------------------------------ animatronics
# What each animatronic needs besides itself. Not listed = nothing.
# Soft reqs (doable with a glitch or funky play) are NOT in logic; they're kept as comments.
# AR Mask / Laser Doors (Rockstar Freddy upgrades) can stand in for Mask / doors if you have the tokens: soft.
ANIMATRONIC_CONTROLS: dict[str, list[Req]] = {
    "Marionette": ["Cam 6"],          # her music box (only matters with Randomize Marionette)
    "Freddy": [BOTH_DOORS],
    "Bonnie": ["Left Door"],
    "Chica": ["Right Door"],
    "Foxy": [ANY("Cam 3", "Left Door")],
    "Golden Freddy": ["Mask"],
    "Toy Freddy": ["Games Tab"],
    "Toy Bonnie": [ANY(ALL("Vents Tab", ANY("Audio Lure", "Heater")), "Mask")],  # soft: lure alone is chance-based
    "Withered Freddy": [BOTH_DOORS],
    "Withered Bonnie": ["Mask"],
    "Withered Chica": [ANY("Mask", ALL("Vents Tab", "Heater"))],
    "Withered Foxy": ["Flashlight"],
    "BB": [ANY("Mask", ALL("Vents Tab", "Heater"))],         # soft: often beatable with nothing
    "JJ": [ANY("Mask", ALL("Vents Tab", "Audio Lure"))],     # soft: same as BB, but she takes the doors
    "Shadow Freddy": ["Flashlight"],                         # soft: harmless unless he overlaps someone
    "RWQFSFASXC": ["Flashlight"],
    # Watching him on cam stalls him and the flashlight pushes him back a stage, so any cam on his path works.
    # Cam 8 is where he starts: it only stalls him while you keep watching it, so it isn't enough on its own.
    "Springtrap": [ANY(ALL("Flashlight", ANY("Cam 1", "Cam 2", "Cam 4")), "Left Door")],
    "Plushtrap": ["Flashlight"],
    # Roaming: with Randomize Room Cameras, the patch keeps these on cams you have, so they need that many.
    # Circus Baby: one Bidybab per AI level (4LD: about 12 on Easy floor 1, up to 17, 20 with some guards), 4 per cam.
    "Circus Baby": [CAMS(5)],
    "Funtime Freddy": ["Cam 4", "Cam 5", BOTH_DOORS],
    "Funtime Foxy": ["Right Door", "Cam 2"],                 # soft: Cam 2 (close the door every 15 min)
    "Ballora": [CAMS(4)],                                     # roaming: 4 slices, each on its own cam
    "Lefty": ["Vents Tab", ANY("Heater", "Audio Lure")],
    "Molten Freddy": [BOTH_DOORS],
    "Scrap Baby": ["Cam 8", SHOCK],
    "Chipper": ["Shop Tab", "Games Tab"],                    # soft: enough tokens from cash-cow animatronics
    "Sparky": [CAMS(1), SHOCK],                               # roaming: any one cam
    "Candy": ["Mask"],
    "Popgoes": [CAMS(1, "Cam 7", "Cam 8", "Cam 3", "Cam 2"), SHOCK],  # roaming; Cam 1 not needed (just easier)
    "Jack-O-Bonnie": [ANY(BOTH_DOORS, "Flashlight")],        # both doors = heavy power (heat)
    "Jack-O-Chica": ["Mask"],
    "Nightmare Mangle": ["Vents Tab", "Audio Lure"],
    "Deedee": ["Shop Tab"],
    "Yenndo": [BEHIND],
    "Electrobab": [ANY("Flashlight", CAMS(1, *[c for c in ALL_CAM_NAMES if c != "Cam 6"]))],  # roaming: never Cam 6
    "Happy Frog": [BEHIND],
    "Pigpatch": ["Vents Tab", "Heater"],
    "Nedd Bear": ["Vents Tab", ANY("Audio Lure", "Heater")],
    "Scraptrap": [BEHIND],
    "Grimm Foxy": [BEHIND, "Flashlight"],
    "Montgomery Gator": ["Flashlight"],
    "Glamrock Chica": [BEHIND],
    "Sun & Moon": [BEHIND],
    # roaming: his path is 3/7/8 -> 1 -> 2 (or 6 when he ends on 5) -> 4/5 -> office, and the patch skips
    # stops on cams you don't have. At least two stops, or he's in your office a second after he shows up.
    "M.X.E.S.": [SHOCK, AT_LEAST(2, ANY("Cam 3", "Cam 7", "Cam 8"), "Cam 1", ANY("Cam 2", ALL("Cam 6", "Cam 5")),
                                 ANY("Cam 4", "Cam 5"))],
    "Very Informative Pig": ["Games Tab"],                    # soft: cash-cow animatronics
    # roaming: every move puts all his suits on 4 cams (positions 1-4); with any 4 cams it's exactly vanilla
    "The Mimic": [CAMS(4), BEHIND],
    "Big Top": [BOTH_DOORS],
    "Captain Cobalt": ["Flashlight"],
    "Blank": [BEHIND],
    "Archie": [BEHIND],
    "Bon": [BEHIND],
    "The Reagent": [ANY("Cam 5", "Cam 4")],
    "Ignited Freddy": [BEHIND, "Flashlight"],
    "Spring-Bonnie?": [BEHIND],
    "Ralph": [AT_LEAST(2, "Cam 8", "Cam 7", "Cam 1", "Cam 2", "Cam 5", "Right Door")],  # soft: just one
    # Nothing on purpose:
    #   Mr. Hippo never kills. DJ Music Man reads the door keys directly, so he works with doors locked.
    #   Foxy.EXE only fakes tabs you have (the patch skips locked ones), and every tab you have can clear its fake.
    #   LolzHax: the patch only lets him summon animatronics whose requirements you meet.
}

_unknown = set(ANIMATRONIC_CONTROLS) - set(ANIMATRONIC_NAMES.values())
assert not _unknown, f"rules.py: not animatronic names: {_unknown}"


# ------------------------------------------------------------------ guards
# What WINNING a run as each guard needs, besides the guard. Not listed = nothing. Only counted where a win as that
# guard is what's needed (their Win checks, "win as N guards", the guard goals), not for just having guards.
GUARD_CONTROLS: dict[str, list[Req]] = {
    "The Boss": ["Games Tab"],
    "Sally": ["Games Tab"],
    "Strings": [BEHIND],
    "Cassie": ["Mask"],
}

_unknown = set(GUARD_CONTROLS) - set(GUARDS)
assert not _unknown, f"rules.py: not guard names: {_unknown}"


# ------------------------------------------------------------------ Phony Boss
# What BEATING the Phony Boss needs, besides Rockstar Freddy and Dead Ringer: Billy's unlock condition. He shows up
# whenever you buy Dead Ringer, whatever you have; only beating him is in logic. His SHOCK! attack hides him on 3
# cams (with Randomize Room Cameras, only cams you have: fewer when you have fewer).
PHONY_BOSS_CONTROLS: list[Req] = [BOTH_DOORS, CAMS(3), "Flashlight", BEHIND]
_ANIMATRONIC_IDS = {name: aid for aid, name in ANIMATRONIC_NAMES.items()}
FREDSWEEPER_GAME = next(g for g, n in CARTRIDGE_NAMES.items() if n == FREDSWEEPER_CARTRIDGE)


# ------------------------------------------------------------------ requirement plumbing (no need to edit)

def _dedupe(parts: list) -> list:
    out = []
    for p in parts:
        if p not in out:
            out.append(p)
    return out


def _simplify(req: Req, world: "FB3World") -> Any:
    """Drop everything this seed already owns. Returns True, an item name, or an all/any/at_least dict."""
    opts = world.options
    if isinstance(req, str):
        name = req
        if name in ALL_CAM_NAMES:
            # A cam is its own item with Randomize Room Cameras (and Shuffle Abilities; Cam 6 only with Randomize
            # Marionette too); otherwise it comes with the Cameras Tab (which is only ever locked with Randomize
            # Marionette). (The client's stub world has no room_cams: its options hold what the slot data says.)
            if name == CAM6_ITEM:
                if getattr(world, "cam6_item", False):
                    return name
            elif getattr(world, "room_cams", opts.randomize_room_cameras):
                return name
            return _simplify("Cameras Tab", world)
        if name in ("Left Door", "Right Door") and not opts.split_doors:
            name = "Doors"
        # Without Randomize Vent Abilities the Heater and Audio Lure come with the Vents Tab
        if name in ("Heater", "Audio Lure") and getattr(world, "vent_tools_with_tab", False):
            return _simplify("Vents Tab", world)
        # A tab that comes with the first thing in it instead of being an item: Vents (Heater / Audio
        # Lure), Games (Randomize Starting Games), Shop (Randomize Night Shop Items), Cameras (Randomize Marionette +
        # Randomize Room Cameras).
        auto = getattr(world, "auto_tabs", {}).get(name)
        if auto:
            return _simplify({"any": list(auto)}, world)
        if name in CONTROLS:
            # controls that are items (Difficultysanity: random starting ones too, they're yours on some difficulties
            # only); the client's stub world only has locked_controls, which the slot data fills the same way
            items = getattr(world, "item_controls", None)
            return name if name in (world.locked_controls if items is None else items) else True
        if name not in item_table:
            raise ValueError(f"rules.py: '{name}' is not an item name")
        return name  # guard / shopkeeper / animatronic: starting ones are precollected, so state.has is True
    if isinstance(req, list):
        req = {"all": req}
    if "all" in req:
        parts = _dedupe([p for p in (_simplify(r, world) for r in req["all"]) if p is not True])
        return True if not parts else parts[0] if len(parts) == 1 else {"all": parts}
    if "any" in req:
        parts = [_simplify(r, world) for r in req["any"]]
        if any(p is True for p in parts):
            return True
        parts = _dedupe(parts)
        return parts[0] if len(parts) == 1 else {"any": parts}
    parts = [_simplify(r, world) for r in req["of"]]
    need = req["at_least"] - sum(p is True for p in parts)
    rest = [p for p in parts if p is not True]
    return True if need <= 0 else {"at_least": need, "of": rest}


def _to_rule(req: Any, player: int, rename: Callable[[str], str] = lambda name: name) -> Rule:
    """`rename`: the item that stands for a name (Difficultysanity: that difficulty's "Name (Difficulty)")."""
    if req is True:
        return lambda state: True
    if isinstance(req, str):
        item = rename(req)
        return lambda state: state.has(item, player)
    if "all" in req:
        subs = [_to_rule(r, player, rename) for r in req["all"]]
        return lambda state: all(r(state) for r in subs)
    if "any" in req:
        subs = [_to_rule(r, player, rename) for r in req["any"]]
        return lambda state: any(r(state) for r in subs)
    subs = [_to_rule(r, player, rename) for r in req["of"]]
    at_least = req["at_least"]
    return lambda state: sum(1 for r in subs if r(state)) >= at_least


def animatronic_requirements(world: "FB3World") -> dict[str, Any]:
    """For the client (slot data): {animatronic id: what it still needs in this seed}. Left out = nothing."""
    out = {}
    for name, needs in ANIMATRONIC_CONTROLS.items():
        simple = _simplify(needs, world)
        if simple is not True:
            out[str(_ANIMATRONIC_IDS[name])] = simple
    return out


# ------------------------------------------------------------------ money
# A purchase is only in logic once a run can pay for it. A run's money = starting money + the salvage value of each
# animatronic you pick (paid when you pick it). Counted here: starting money plus the salvage
# value of EVERY animatronic you can field, since a run goes on past round 10 and you choose what to salvage.
# Three guards change the money (calc_price, the animatronic picker):
#   Edwin: starts with $250 (vanilla, instead of $30) and gets the Progressive Starting Money on top
#     (ap_on_run_start), but earns nothing from salvages, so with him it's $250 + starting money.
#   Clark Fixy: pays 80% of every price, 20% off (the Progressive Shop Discount comes off that: x(0.8 - 10% each)).
#   Henry: salvage values x1.25.
# Prices: calc_price = base x 0.75 (Easy) / 1 / 1.25 / 1.5 / 1.75 (Nightmare), to the nearest $0.50. Edwin's prices
# are base x 1 on every difficulty; his $250 is more than any price here, so the logic doesn't need that.
PRICE_SCALE = [0.75, 1.0, 1.25, 1.5, 1.75]
CLARK_FIXY = 6
HENRY = 10
EDWIN = 12
EDWIN_MONEY = 250
CLARK_PRICE = 0.8
HENRY_SALVAGE = 1.25
FOXY_CHEST_PRICES = {0: 5, 1: 10, 2: 20}


def full_salvage(floor: int, tier: int, henry: bool = False) -> int:
    """Animatronics in a run by the night of this floor when every pick was made (the picker's AnimatronicsByNow,
    counting Marionette / her replacement): 3/3/4/4/5 starter picks + 1 + 1/1.5/2/2.5/3 a floor after the first.
    Easy floor 10 = 13, Nightmare floor 2 = 9, Nightmare floor 10 = 33. Henry picks 0.5 fewer a floor (Easy floor
    10 = 9, Nightmare floor 10 = 29); no other guard changes it."""
    starter = int(3 + 2 * tier / 4)
    per_floor = 1 + 2 * tier / 4 - (0.5 if henry else 0)
    return starter + 1 + math.ceil((floor - 1) * per_floor)


def price_at(base: float, tier: int) -> float:
    return round(2 * base * PRICE_SCALE[tier]) / 2


def stock_price(sid: int, stock_id: int) -> float:
    """Base price of a Rockstar stock item. Freddy: the dearest step on the way to it, since each step's check is
    bought before the next one is for sale."""
    if sid == ROCKSTAR_FREDDY:
        return max([UPGRADE_PRICES[stock_id]] + [stock_price(sid, d) for d in UPGRADE_STEP_DOWN.get(stock_id, [])])
    if sid == ROCKSTAR_BONNIE:
        return CARTRIDGE_PRICES[stock_id]
    if sid == ROCKSTAR_CHICA:
        return CONSUMABLE_PRICES[stock_id]
    return FOXY_CHEST_PRICES[stock_id]


def _browboy_price() -> float:
    # his AP item costs the average of his 91 prices (5 + 1.5 x salvage value; animatronic 46 has no 5)
    return sum((0 if aid == 46 else 5) + 1.5 * value for aid, _n, _t, value, _l in ANIMATRONICS) / len(ANIMATRONICS)


# Base price of a shopkeeper's "AP Item #n" (ap_shop_entry in gml/ap_shop.gml); shops not listed are free.
# Freddy / Bonnie / Chica only have these with Randomize Rockstar Shops off: the average of their stock.
SHOP_ITEM_PRICES = {
    ROCKSTAR_FREDDY: sum(UPGRADE_PRICES.values()) / len(UPGRADE_PRICES),
    ROCKSTAR_BONNIE: sum(CARTRIDGE_PRICES.values()) / len(CARTRIDGE_PRICES),
    ROCKSTAR_CHICA: sum(CONSUMABLE_PRICES.values()) / len(CONSUMABLE_PRICES),
    ROCKSTAR_FOXY: 0,                                     # the Archipelago Chest: free
    NURSE_DOLLIE: 20,                                     # a heal
    BROWBOY: _browboy_price(),
    BOBBIEDOTS: 15,                                       # average of the regimens on sale: at most 15
    CARNIE: 8,                                            # a try at his + (Medium) game, the one that pays it
    MORSE: 5,                                             # the jump backwards (Repeat Round)
    TIPSY_BIRD: 20,                                       # her drink at the bar
}


# ------------------------------------------------------------------ rules

def set_rules(world: "FB3World") -> None:
    player = world.player
    opts = world.options
    # Difficultysanity (not progressive): split items come as one item per difficulty, "Name (Difficulty)",
    # so every rule below exists once per Enabled Difficulty, each needing only that difficulty's items. Off: one
    # tier (0), plain names.
    split: set[str] = getattr(world, "ds_split", set())
    tiers: list[int] = list(getattr(world, "tiers", [0]))
    ds: bool = getattr(world, "ds", False)
    # Runs are never below the Difficulty Gate (Difficultysanity: no such limit, min_difficulty 0), so what a check
    # costs or needs on an easier difficulty is what it costs or needs on the Difficulty Gate
    min_difficulty: int = getattr(world, "min_difficulty", 0)

    def played_on(tier: int) -> int:
        return max(tier, min_difficulty)

    def all_of(*rules: Rule) -> Rule:
        return lambda state: all(r(state) for r in rules)

    def any_of(*rules: Rule) -> Rule:
        return lambda state: any(r(state) for r in rules)

    # Party mode opens with 5 guards, on any difficulty
    if split & set(GUARDS):
        _any_tier_guards = [[ds_name(g, t) for t in tiers] for g in GUARDS]
        party_mode: Rule = lambda state: sum(1 for names in _any_tier_guards
                                             if state.has_any(names, player)) >= PARTY_MODE_GUARDS
    else:
        party_mode = lambda state: state.has_from_list_unique(GUARDS, player, PARTY_MODE_GUARDS)

    always: Rule = lambda state: True
    every_animatronic = list(ANIMATRONIC_NAMES)
    stock = set(world.stock_shops)

    # what you can pick (and so salvage): everything but the animatronics that start every run
    salvage_values = [(aid, value) for aid, _n, _t, value, _l in ANIMATRONICS if aid not in world.puppets]

    # True Ending: Old Man Consequences is no item. He unlocks once every other
    # guard has won a run on the Difficulty Gate or higher (Difficultysanity: each on any difficulty); with
    # Difficultysanity he's then yours on every difficulty. (ctx is filled in below; this only runs during the fill.)
    # His unlock is no check then. Starting with him (Custom Starting Guards, world.omc_start): he's yours from the
    # start, and one win as him is the goal.
    omc_free = getattr(world, "omc_free_items", False)
    omc_start = getattr(world, "omc_start", False)

    def omc_unlocked(state) -> bool:
        # (no run_ok here: with Difficultysanity that counts winnable guards, OMC too, so it would loop; the other 20
        # being winnable there already covers it)
        return all(any(c.guard_winnable[i](state) for c in ctxs) for i in range(OMC))

    def make(t: int) -> SimpleNamespace:
        """The rules on difficulty tier t (0 = Easy)."""

        def rename(name: str) -> str:
            return ds_name(name, t) if name in split else name

        def has(name: str) -> Rule:
            item = rename(name)
            return lambda state: state.has(item, player)

        def req(r: Req) -> Rule:
            return _to_rule(_simplify(r, world), player, rename)

        guard_items = [rename(g) for g in GUARDS]

        def guard_count(n: int) -> Rule:
            """Having n guards (unlocking them) on this difficulty."""
            return lambda state: state.has_from_list_unique(guard_items, player, n)

        # money a run can give you (see "money" above); the run bonuses are this difficulty's too
        money_item = rename(PROGRESSIVE_STARTING_MONEY)
        discount_item = rename(PROGRESSIVE_SHOP_DISCOUNT)

        def psm_money(state: CollectionState) -> int:
            return 25 * min(4, state.count(money_item, player))

        def start_money(state: CollectionState) -> int:
            return psm_money(state) if opts.progressive_starting_money else 30

        # Progressive Shop Discount: prices x(1 - 10% each), up to 50% off
        def discount(state: CollectionState) -> float:
            if not opts.progressive_shop_discount:
                return 1.0
            return 1 - SHOP_DISCOUNT_STEP * min(SHOP_DISCOUNT_COPIES, state.count(discount_item, player))

        # Winning a run as a guard: the guard + what it needs (GUARD_CONTROLS).
        guard_winnable: list[Rule] = []
        for gid, gname in enumerate(GUARDS):
            needs = _simplify(GUARD_CONTROLS.get(gname, []), world)
            if gid == OMC and omc_free:
                owned = always if omc_start else omc_unlocked
            else:
                owned = has(gname)
            guard_winnable.append(owned if needs is True else all_of(owned, _to_rule(needs, player, rename)))

        def guard_wins(n: int) -> Rule:
            """Being able to win runs as n different guards."""
            if n <= 0:
                return always
            return lambda state: state.has_from_list_unique(guard_items, player, n) and \
                sum(1 for r in guard_winnable if r(state)) >= n

        def shop(sid: int) -> Rule:
            return has(SHOPKEEPERS[sid])

        # "Beatable": you have it and everything it needs. Marionette (or her replacements with Randomize
        # Marionette) is always in your run, and you start with what it needs (on every difficulty).
        fieldable: dict[int, Rule] = {}
        for aid, name in ANIMATRONIC_NAMES.items():
            if aid in world.puppets:
                fieldable[aid] = always
            else:
                fieldable[aid] = all_of(has(name), req(ANIMATRONIC_CONTROLS.get(name, [])))

        def beatable_count(ids: list[int], n: int) -> Rule:
            subs = [fieldable[a] for a in ids]
            return lambda state: sum(1 for r in subs if r(state)) >= n

        has_edwin = has(GUARDS[EDWIN])
        has_clark = has(GUARDS[CLARK_FIXY])
        has_henry = has(GUARDS[HENRY])

        def edwin_money(state: CollectionState) -> int:
            if not has_edwin(state):
                return 0
            return EDWIN_MONEY + (psm_money(state) if opts.progressive_starting_money else 0)

        def pays(state: CollectionState, need: float, clark_need: float) -> bool:
            """One run has `need` (Clark Fixy's run: `clark_need`): Edwin's money, or starting money + salvages
            (Henry's x1.25)."""
            if edwin_money(state) >= need:
                return True
            if not has_clark(state):
                clark_need = need
            low = min(need, clark_need)
            have = start_money(state)
            if have >= low:
                return True
            henry = has_henry(state)
            have_henry = have
            for aid, value in salvage_values:
                if fieldable[aid](state):
                    have += value
                    if have >= low:
                        return True
                    if henry:
                        have_henry += value * HENRY_SALVAGE
                        if have_henry >= need:
                            return True
            return False

        def afford(base: float, price_tier: int) -> Rule:
            """Paying a price, the game's calc_price: base x the difficulty's scale x the guard's price multiplier,
            rounded to $0.50. The multiplier is 1 less 10% per Progressive Shop Discount; Clark Fixy's is 0.8 (he
            pays 80%: 20% off) less the same 10% per copy."""
            on = played_on(price_tier)
            full_price = price_at(base, on)
            if full_price <= (0 if opts.progressive_starting_money else 30):
                return always

            def rule(state: CollectionState) -> bool:
                off = 1 - discount(state)
                return pays(state, round(2 * base * PRICE_SCALE[on] * (1 - off)) / 2,
                            round(2 * base * PRICE_SCALE[on] * max(0.0, CLARK_PRICE - off)) / 2)
            return rule

        def saved_money(amount: float) -> Rule:
            """Having `amount` left at the end of a run (no price: no difficulty scale, no discount)."""
            return lambda state: pays(state, amount, amount)

        # ---------------------------------------------------------- Rockstar stock (Randomize Rockstar Shops)
        # On: Freddy's upgrades and Bonnie's cartridges are only ever yours as items (his shop sells checks instead).
        # Off: you buy them from the shopkeeper as in vanilla.
        def get_stock(sid: int, name: str) -> Rule:
            return has(name) if sid in stock else shop(sid)

        def any_upgrade() -> Rule:
            """Owning some upgrade in a run. Off: buy one from Freddy. On: received upgrades are yours every run;
            the logic only sees the upgrade items that are progression (every upgrade with + steps). Dead Ringer
            isn't counted: it's bought in his shop, not owned from the start."""
            if ROCKSTAR_FREDDY not in stock:
                return shop(ROCKSTAR_FREDDY)
            subs = [has(n) for n in STOCK_SHOPS[ROCKSTAR_FREDDY]
                    if n != DEAD_RINGER and item_table[n].classification & ItemClassification.progression]
            return lambda state: any(r(state) for r in subs)

        def get_all_stock(sid: int) -> Rule:
            """Owning everything a Rockstar sells. Off: bought from them, one run at a time, so the dearest one's
            money too (Rockstar Bonnie: cartridges stay yours once bought)."""
            if sid not in stock:
                if sid == ROCKSTAR_BONNIE:
                    return all_of(shop(sid), afford(max(CARTRIDGE_PRICES.values()), t))
                return shop(sid)
            return all_of(*[has(n) for n in world.stock_shop(sid)])

        def rockstar_check(sid: int, stock_id: int, tier: int) -> Rule:
            """Bought in the Rockstar's shop on that difficulty, with money a run can make. A + upgrade's check is
            for sale once the check of the step below it was bought (on that difficulty), whether or not you've
            received that upgrade, so it only needs that step's price too (stock_price). Dead Ringer's check is
            always for sale (the game's own Dead Ringer waits for wins with 4 guards: ap_rock_open_upgrades)."""
            rules = [shop(sid), afford(stock_price(sid, stock_id), tier)]
            if sid == ROCKSTAR_FOXY:
                # his chest checks are the first good reward out of that chest, so the chest itself has
                # to be for sale: received
                rules.append(has(STOCK_NAMES_BY_ID[ROCKSTAR_FOXY][stock_id]))
            return all_of(*rules)

        # ---------------------------------------------------------- minigames (Minigame Score Checks)
        def own_cart(game: int) -> Rule:
            """A minigame's cartridge in a run: every run starts with BB / Chica / Mangle unless Randomize Starting
            Games; with Randomize Rockstar Shops the others are items; without, bought from Bonnie, or a starting
            game: an item you start with."""
            cart = CARTRIDGE_NAMES[game]
            if game in STARTING_CARTRIDGES and not world.shuffle_games:
                return always
            if ROCKSTAR_BONNIE in stock or game in STARTING_CARTRIDGES:
                return has(cart)
            own = all_of(shop(ROCKSTAR_BONNIE), afford(CARTRIDGE_PRICES[game], t))
            if game in getattr(world, "all_start_carts", []):
                own = any_of(own, has(cart))
            return own

        def minigame_access(game: int) -> Rule:
            """Being able to play a minigame: its cartridge (own_cart), then it's in the Extras menu. Or Sally: her
            Games tab picks from every minigame, whatever cartridges you have."""
            return any_of(own_cart(game), all_of(has(GUARDS[SALLY]), req("Games Tab")))

        # ---------------------------------------------------------- shopkeeper extras
        shop_extra: dict[int, Rule] = {
            # his AP item is a trade for one of your upgrades, so you need an upgrade to trade
            EL_CHIP: any_upgrade(),
            TIPSY_BIRD: party_mode,           # the bar only opens in Party mode
        }

        # Difficultysanity: a run on this difficulty needs a guard you can win with there. (Off: your starting
        # guards always include one that can win, see generate_early.)
        run_ok = guard_wins(1) if ds else always

        # Beating the Phony Boss on this difficulty: he's round 10 once Dead Ringer is bought from Rockstar Freddy
        # in that run. Dead Ringer is for sale once received (Randomize Rockstar Shops), or after wins with 4
        # guards (off, vanilla). Then what fighting him needs (PHONY_BOSS_CONTROLS).
        phony_boss = all_of(shop(ROCKSTAR_FREDDY), afford(UPGRADE_PRICES[DEAD_RINGER_ID], t),
                            has(DEAD_RINGER) if ROCKSTAR_FREDDY in stock else guard_wins(4),
                            req(PHONY_BOSS_CONTROLS), run_ok)

        # ---------------------------------------------------------- floors
        # Clearing a floor with a full salvage: enough animatronics you can beat to fill every floor up to it, on
        # this difficulty (without Difficultysanity: on the Difficulty Gate). Henry needs fewer (full_salvage).
        def guard_floor_ok(gid: int, floor: int) -> Rule:
            """As this guard."""
            return beatable_count(every_animatronic, full_salvage(floor, played_on(t), henry=gid == HENRY))

        def floor_ok(floor: int) -> Rule:
            """As any guard: anyone's count, or Henry's with Henry."""
            return any_of(guard_floor_ok(-1, floor), all_of(guard_winnable[HENRY], guard_floor_ok(HENRY, floor)))

        return SimpleNamespace(tier=t, has=has, req=req, guard_winnable=guard_winnable, guard_wins=guard_wins,
                               shop=shop, fieldable=fieldable, beatable_count=beatable_count, afford=afford,
                               saved_money=saved_money, get_stock=get_stock, any_upgrade=any_upgrade,
                               get_all_stock=get_all_stock, rockstar_check=rockstar_check,
                               minigame_access=minigame_access, own_cart=own_cart, shop_extra=shop_extra, run_ok=run_ok,
                               guard_count=guard_count, phony_boss=phony_boss, guard_floor_ok=guard_floor_ok,
                               floor_ok=floor_ok)

    ctx = {t: make(t) for t in tiers}
    ctxs = list(ctx.values())

    def at(tier: int) -> SimpleNamespace:
        """The rules on a difficulty (Difficultysanity: one of the Enabled Difficulties; else the one tier)."""
        return ctx[tier] if ds else ctxs[0]

    def on_any(make_rule: Callable[[SimpleNamespace], Rule]) -> Rule:
        """Done on any one difficulty (without Difficultysanity there's only one)."""
        return any_of(*[make_rule(c) for c in ctxs])

    # a run on Hard or higher: without Difficultysanity, always open; with it, a guard you can win with on Hard,
    # Lunatic or Nightmare (only the Enabled ones exist)
    if ds:
        hard = [ctx[t].run_ok for t in tiers if t >= 2]
        hard_or_higher = any_of(*hard) if hard else (lambda state: False)
    else:
        hard_or_higher = always

    # -------------------------------------------------------------- guard unlock checks
    # Not split by difficulty: done on any one difficulty (on_any), except "a run on Hard or higher".
    guard_unlock: dict[int, Rule] = {
        3: lambda state: True,                                                # beat a run
        4: any_of(hard_or_higher, on_any(lambda c: c.guard_wins(10))),       # Hard+, or win as 10 guards
        5: on_any(lambda c: c.beatable_count(every_animatronic, 40)),         # 40 stickers (Marionette + 39)
        # a drink for him at Tipsy Bird's bar (calc_price(20))
        6: on_any(lambda c: all_of(c.shop(TIPSY_BIRD), party_mode, c.afford(20, c.tier))),
        # Carnie's ++ game (a try costs calc_price(12)), or Fredsweeper cleared 3 times in a round: its cartridge in
        # that run + the Games Tab, or Sally's Games tab rolling it (her tab has as many games as you have cartridges;
        # the Games Tab already needs one when it opens with your first game, Randomize Starting Games)
        7: on_any(lambda c: any_of(all_of(c.shop(CARNIE), c.afford(12, c.tier)),
                                   all_of(c.own_cart(FREDSWEEPER_GAME), c.req("Games Tab")),
                                   all_of(c.has(GUARDS[SALLY]), c.req("Games Tab")))),
        # a won run with $100 saved up (the patched game's, besides the Angel's Sanctum's), or 150 tokens at the
        # end of a night (minigames: the Games Tab)
        8: on_any(lambda c: any_of(all_of(c.run_ok, c.saved_money(100)), c.req("Games Tab"))),
        # Beat the Phony Boss, on any difficulty. Eleanor's Fredbear challenge also counts, but it only shows up
        # after the Phony Boss has been beaten once.
        9: on_any(lambda c: c.phony_boss),
        # all 91 stickers (no check with the every_animatronic goal and Randomize Guards: it's the goal itself)
        10: on_any(lambda c: c.beatable_count(every_animatronic, len(every_animatronic))),
        11: lambda state: True,                                               # any night won mid-jumpscare
        12: on_any(lambda c: c.fieldable[THE_MIMIC]),
        13: on_any(lambda c: all_of(*[c.shop(s) for s in range(len(SHOPKEEPERS))], party_mode)),  # every shopkeeper
        14: on_any(lambda c: c.shop(ELEANOR)),                                # survive an Eleanor + challenge
        15: on_any(lambda c: c.beatable_count(MASK_ANIMATRONICS, 5)),
        16: on_any(lambda c: all_of(*[c.guard_winnable[g] for g in (0, 1, 2, 3)])),
        17: on_any(lambda c: c.run_ok),                                       # lose a run after winning it
        18: on_any(lambda c: c.beatable_count(TURNAROUND_ANIMATRONICS, 5)),
        # every minigame = every cartridge: Bonnie's stock, or Carnie's prizes (his games aren't stock items); with
        # Randomize Starting Games also the three starting games, which are only ever items then
        19: on_any(lambda c: all_of(any_of(c.get_all_stock(ROCKSTAR_BONNIE), c.shop(CARNIE)),
                                    *[c.has(n) for n in world.shuffled_cart_items])),
        20: on_any(lambda c: all_of(*[c.guard_winnable[g] for g in range(20)])),   # win with the other 20
    }

    # -------------------------------------------------------------- assign
    for loc in world.multiworld.get_locations(player):
        data = location_table.get(loc.name)
        if data is None:
            continue
        if data.kind == "anim_win":
            c = at(data.tier)
            set_rule(loc, all_of(c.fieldable[data.game_id], c.run_ok))
        elif data.kind == "guard_win":
            set_rule(loc, at(data.tier).guard_winnable[data.game_id])
        elif data.kind == "guard_unlock":
            set_rule(loc, guard_unlock[data.game_id])
        elif data.kind == "guard_count":   # (Difficultysanity: n guards on that difficulty)
            set_rule(loc, at(data.tier).guard_count(data.game_id))
        elif data.kind == "shop":
            c = at(data.tier)
            set_rule(loc, all_of(c.shop(data.game_id), c.shop_extra.get(data.game_id, always),
                                 c.afford(SHOP_ITEM_PRICES.get(data.game_id, 0), data.tier),
                                 c.run_ok))
        elif data.kind == "rockstar":
            c = at(data.tier)
            set_rule(loc, all_of(c.rockstar_check(data.game_id, data.slot, data.tier), c.run_ok))
        elif data.kind == "floor":
            c = at(data.tier)
            set_rule(loc, all_of(c.run_ok, c.floor_ok(data.game_id)))
        elif data.kind == "guard_floor":   # (Floor Checks per_guard: that guard's run reaching the floor)
            c = at(data.tier)
            set_rule(loc, all_of(c.guard_winnable[data.game_id], c.guard_floor_ok(data.game_id, data.slot)))
        elif data.kind == "anim_count":   # n animatronics' Win checks (Difficultysanity: on that difficulty)
            c = at(data.tier)
            set_rule(loc, all_of(c.run_ok, c.beatable_count(every_animatronic, data.game_id)))
        elif data.kind == "golden_fredsweeper":
            set_rule(loc, ctxs[0].has(GOLDEN_FREDSWEEPER))   # played from the Extras menu (never split)
        elif data.kind == "minigame":
            set_rule(loc, on_any(lambda c: c.minigame_access(data.game_id)))
        elif data.kind == "kings_prize":
            # the King's Prize is bought in the in-night token shop (an item itself with Randomize Night Shop Items);
            # Difficultysanity: one per difficulty, in a night on it
            c = at(data.tier)
            rules = [c.req("Shop Tab"), c.run_ok]
            if opts.randomize_night_shop_items:
                rules.append(c.has(KINGS_PRIZE_ITEM))
            set_rule(loc, all_of(*rules))

    # -------------------------------------------------------------- goal
    # On the Difficulty Gate or higher (every run is); Difficultysanity: each part on any one difficulty.
    if opts.goal == opts.goal.option_guard_wins:
        # Goal Guard Count guards, each having beaten the Goal Floor after a full salvage (on some difficulty)
        need = opts.goal_guard_count.value
        goal_floor = opts.goal_floor.value
        goal_parts = [[all_of(c.guard_winnable[gid], c.guard_floor_ok(gid, goal_floor)) for c in ctxs]
                      for gid in range(len(GUARDS))]

        def goal_rule(state: CollectionState) -> bool:
            return sum(1 for rules in goal_parts if any(r(state) for r in rules)) >= need
    elif opts.goal == opts.goal.option_true_ending:
        # a run won as Old Man Consequences; he unlocks once the other 20 have won, or is yours from the start (his
        # guard_winnable says which). Any win counts, an Out of Animatronics one too: no floor or animatronic count.
        goal_rule = on_any(lambda c: c.guard_winnable[OMC])
    elif opts.goal == opts.goal.option_every_animatronic:
        # a won run with each animatronic salvaged, so each of the 91 must be beatable (on some difficulty)
        def goal_rule(state: CollectionState) -> bool:
            return all(any(c.fieldable[a](state) and c.run_ok(state) for c in ctxs) for a in every_animatronic)
    else:
        goal_rule = on_any(lambda c: c.run_ok)
    set_rule(world.multiworld.get_location("Goal", player), goal_rule)
    world.multiworld.completion_condition[player] = lambda state: state.has("Victory", player)
