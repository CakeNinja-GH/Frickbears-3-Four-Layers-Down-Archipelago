import logging
from typing import Any, Optional

from BaseClasses import ItemClassification, Region, Tutorial
from Options import OptionError
from worlds.AutoWorld import WebWorld, World
from worlds.LauncherComponents import Component, Type, components, launch_subprocess

from .data import (ALL_CAM_NAMES, ALWAYS_STARTING_CONTROLS, ANIMATRONICS, CAM6_ITEM, CAMERA_ITEMS, CONTROLS, DIFFICULTIES,
                   FILLER,
                   GAME_NAME, GOLDEN_FREDSWEEPER, GUARDS, KINGS_PRIZE_ITEM, MARIONETTE, MINIGAME_TARGETS, MINIGAMES,
                   NIGHT_SHOP_ITEMS, OMC, RETIRED_CONTROLS, ROCKSTAR_BONNIE, ROCKSTAR_CHICA, ROCKSTAR_FOXY, ROCKSTAR_FREDDY,
                   SHOPKEEPERS, TRAPS, VANILLA_STARTING_GUARDS)
from .stock_data import CARTRIDGE_NAMES
from .items import (FB3Item, FILLER_WEIGHTS, PROGRESSIVE_SHOP_DISCOUNT, PROGRESSIVE_STARTING_LIVES, PROGRESSIVE_STARTING_MONEY, SHOP_DISCOUNT_COPIES, SHOP_DISCOUNT_STEP,
                    STARTING_CARTRIDGE_ITEMS, STARTING_CARTRIDGES, STARTING_LIVES_COPIES, STARTING_MONEY_COPIES,
                    STOCK_NAMES, STOCK_SHOPS, DS_BASE, base_name, ds_name, item_name_groups, item_name_to_id, item_table)
from .locations import (FB3Location, GOLDEN_FREDSWEEPER_CHECK, KINGS_PRIZE, MAX_FLOOR, MAX_GUARDS, anim_count_ds_name,
                        anim_count_name, floor_ds_name, floor_name, guard_count_ds_name, guard_count_name,
                        guard_floor_ds_name, guard_floor_name, guard_unlock_name, kings_prize_ds_name,
                        location_name_groups, location_name_to_id, minigame_score_name, rockstar_item_ds_name,
                        rockstar_item_name, shop_item_ds_name, shop_item_name, win_ds_name, win_name)
from .options import FB3Options, option_groups
from .rules import ANIMATRONIC_CONTROLS, GUARD_CONTROLS, HENRY, _simplify, animatronic_requirements, set_rules

logger = logging.getLogger(GAME_NAME)

WORLD_VERSION = "1.0.0"
VENTS_TOOLS = ("Heater", "Audio Lure")   # only usable from the Vents tab (oCamButtonSpecial / the vent map)
ROCKSTARS = [ROCKSTAR_FREDDY, ROCKSTAR_BONNIE, ROCKSTAR_CHICA, ROCKSTAR_FOXY]


def launch_client(*args: str) -> None:
    from .client import launch
    launch_subprocess(launch, name="FB3Client", args=args)


components.append(Component("Frickbear's 3 4LD Client", func=launch_client, component_type=Type.CLIENT,
                            game_name=GAME_NAME, supports_uri=True))


class FB3Web(WebWorld):
    option_groups = option_groups
    tutorials = [Tutorial(
        "Setup Guide",
        "How to set up the Archipelago mod for Four Layers Down.",
        "English",
        "setup_en.md",
        "setup/en",
        ["CakeNinja"],
    )]


class FB3World(World):
    """Five Nights at Frickbear's 3: 4 Layers Down. A roguelike version of Frickbear's 3 where you have to beat 10
    nights, salvaging animatronics and visiting shops between each night."""

    game = GAME_NAME
    web = FB3Web()
    options_dataclass = FB3Options
    options: FB3Options
    topology_present = False

    item_name_to_id = item_name_to_id
    location_name_to_id = location_name_to_id
    item_name_groups = item_name_groups
    location_name_groups = location_name_groups

    def generate_early(self) -> None:
        opts = self.options

        # Difficultysanity (not progressive): every split item has a separate copy per enabled difficulty, "Name
        # (Difficulty)" (items.DS_BASE), and any of them can come first; each difficulty has its own Rockstar chains
        # and run bonuses. Checks split the same way (only Hi-Scores, guard unlock conditions and Golden Fredsweeper
        # don't), and a Win / floor only pays out the difficulty played. A guard on a difficulty is what opens it. A
        # difficulty left out of Enabled Difficulties has no items and no checks, so it can never be played. It
        # overrides the Difficulty Gate: no run is below it, and the goals count on any difficulty.
        # Starting items: only what's randomized splits per difficulty. What you picked by name (the vanilla or Custom
        # Starting Guards, Custom Starting ...), what's always yours (the Fan, the Cameras Tab) and what Marionette's
        # replacements need are yours on every difficulty; every "X random starting ..." is rolled for each difficulty
        # on its own (X per difficulty).
        self.ds = bool(opts.difficultysanity)
        if self.ds:
            self.tiers = sorted(DIFFICULTIES.index(d) for d in opts.difficultysanity_enabled_difficulties.value)
            if not self.tiers:
                raise OptionError(f"{self.player_name}: Difficultysanity: Enabled Difficulties is empty.")
        else:
            self.tiers = [0]   # one set of checks, from any difficulty
        self._all_tier = False                     # True while granting what's yours on every difficulty
        self._tier: Optional[int] = None           # Difficultysanity: the difficulty being granted / checked
        self.all_tier_controls: set[str] = set()   # Difficultysanity: controls owned on every difficulty
        self.all_tier_items: list[str] = []        # Difficultysanity: other items owned on every difficulty
        self.tier_controls: dict[int, set[str]] = {}    # Difficultysanity: controls (items) you start with, per difficulty
        self.tier_items: dict[int, list[str]] = {}      # ... other items you start with, per difficulty
        self.tier_guards: dict[int, list[int]] = {}     # ... random starting guards, per difficulty
        self.tier_shops: dict[int, list[int]] = {}      # ... random starting shopkeepers, per difficulty
        self.tier_animatronics: dict[int, list[int]] = {}   # ... random starting animatronics, per difficulty
        self.tier_carts: dict[int, list[int]] = {}      # ... random starting games, per difficulty
        self.usable_controls: list[str] = []
        self.ds_split: set[str] = set()            # Difficultysanity: the plain items that come per difficulty

        # no run below the Difficulty Gate (min_difficulty), and the goals count on it or higher (goal_difficulty).
        # Difficultysanity overrides it: 0 for both.
        self.min_difficulty = 0 if self.ds else opts.difficulty_gate.value
        self.goal_difficulty = 0 if self.ds else opts.difficulty_gate.value

        # True Ending: Old Man Consequences is never an item, and his unlock is no check (he isn't randomized). The
        # game unlocks him once every other guard has won a run (rules.omc_unlocked). Or you start with him: only if
        # he's in Custom Starting Guards (Random Starting Guards never picks him), and then one OMC win is the goal
        # (omc_start).
        self.omc_free = opts.goal == opts.goal.option_true_ending
        self.omc_free_items = self.omc_free   # (rules.py reads this name)
        # Guard unlock conditions that are no check: Old Man Consequences' with the True Ending goal (above); Henry's
        # (all 91 stickers) with the every_animatronic goal and Randomize Guards, since it's the goal itself (guards
        # not randomized: it holds Henry, so it stays)
        self.guard_unlock_skip: list[int] = []
        if self.omc_free:
            self.guard_unlock_skip.append(OMC)
        if opts.goal == opts.goal.option_every_animatronic and opts.randomize_guards:
            self.guard_unlock_skip.append(HENRY)

        # guards (Difficultysanity: the vanilla three or Custom Starting Guards on every difficulty; Random Starting
        # Guards that many on each difficulty, each picked on its own: tier_guards)
        if not opts.randomize_guards or opts.starting_guards == opts.starting_guards.option_vanilla:
            self.starting_guards = list(VANILLA_STARTING_GUARDS)
        elif opts.starting_guards == opts.starting_guards.option_random_guards:
            picks = [g for g in range(len(GUARDS)) if not (self.omc_free and g == OMC)]
            count = min(opts.starting_guard_count.value, len(picks))
            if self.ds:
                self.starting_guards = []
                for t in self.tiers:
                    self.tier_guards[t] = self.random.sample(picks, count)
            else:
                self.starting_guards = self.random.sample(picks, count)
        else:
            self.starting_guards = [GUARDS.index(g) for g in sorted(opts.custom_starting_guards.value)]
            if not self.starting_guards:
                raise OptionError(f"{self.player_name}: Custom Starting Guards is empty.")
        self.omc_start = self.omc_free and OMC in self.starting_guards

        # shopkeepers (Difficultysanity: Custom Starting Shopkeepers are yours on every difficulty; a random count is
        # that many for each difficulty, each picked on its own)
        if not opts.randomize_shopkeepers:
            self.starting_shops = list(range(len(SHOPKEEPERS)))
        elif opts.custom_starting_shopkeepers.value:
            self.starting_shops = [SHOPKEEPERS.index(s) for s in sorted(opts.custom_starting_shopkeepers.value)]
        elif self.ds:
            self.starting_shops = []
            for t in self.tiers:
                self.tier_shops[t] = self.random.sample(range(len(SHOPKEEPERS)), opts.starting_shopkeeper_count.value)
        else:
            self.starting_shops = self.random.sample(range(len(SHOPKEEPERS)), opts.starting_shopkeeper_count.value)

        # Randomize Marionette: replacements start every run instead of Marionette: EVERY one listed
        # in Custom Marionette Replacement, or one random pick of the other 90 when it's empty.
        # Marionette becomes an item; the replacements (self.puppets) never are.
        names = {aid: name for aid, name, *_ in ANIMATRONICS}
        self.puppets = [MARIONETTE]
        if opts.randomize_marionette:
            wanted_puppets = opts.custom_marionette_replacement.value
            if wanted_puppets:
                self.puppets = [aid for aid, n in names.items() if aid != MARIONETTE and n in wanted_puppets]
            else:
                self.puppets = [self.random.choice([aid for aid in names if aid != MARIONETTE])]

        # Shuffle Abilities: office abilities are items. Off: every one is yours, and Randomize Vent Abilities, Split
        # Doors and Randomize Room Cameras change nothing.
        shuffle = bool(opts.shuffle_abilities)
        self.room_cams = shuffle and bool(opts.randomize_room_cameras)   # (rules._simplify reads this name)
        # Cam 6 is an item only with Randomize Marionette + Randomize Room Cameras (else it comes with the
        # Cameras Tab)
        self.cam6_item = bool(opts.randomize_marionette) and self.room_cams

        # Randomize Rockstar Shops: the Rockstars' stock is items, and each stock item is a check
        self.stock_shops = list(ROCKSTARS) if opts.randomize_rockstar_shops else []
        # Randomize Starting Games: runs start with no games; the BB / Chica / Mangle cartridges are items (no checks,
        # and Bonnie never sells them), with or without Randomize Rockstar Shops. Random / Custom Starting Games: the
        # games (any of the 15 cartridges) every run starts with: Custom ones on every difficulty, or, when none are
        # listed, Random Starting Games random ones (Difficultysanity: that many on each difficulty). Each is an item
        # you start with; one of Bonnie's without Randomize Rockstar Shops is an item only then (the game gives it to
        # every run: slot data start_carts).
        self.shuffle_games = bool(opts.randomize_starting_games)
        self.shuffled_cart_items = list(STARTING_CARTRIDGE_ITEMS) if self.shuffle_games else []
        self.start_carts: list[int] = []
        if self.shuffle_games:
            self.start_carts = [g for g, n in MINIGAMES.items() if n in opts.custom_starting_games.value]
            rest = [g for g in MINIGAMES if g not in self.start_carts]
            count = 0 if self.start_carts else min(opts.random_starting_games.value, len(rest))
            if self.ds:
                for t in self.tiers:
                    self.tier_carts[t] = self.random.sample(rest, count)
            else:
                self.start_carts += self.random.sample(rest, count)
        self.all_start_carts = sorted(set(self.start_carts) | {g for picks in self.tier_carts.values() for g in picks})
        cart_items = self.shuffled_cart_items + (list(self.stock_shop(ROCKSTAR_BONNIE))
                                                 if ROCKSTAR_BONNIE in self.stock_shops else [])
        cart_items += [CARTRIDGE_NAMES[g] for g in self.all_start_carts if CARTRIDGE_NAMES[g] not in cart_items]

        # A tab is no item when what's in it is: it opens once you get anything in it ({tab: items that open it}).
        # Vents: the Heater or Audio Lure (if you start with either, it's simply
        # open; see the end). Games: Randomize Starting Games. Shop: Randomize Night Shop Items. Cameras: Randomize
        # Marionette + Randomize Room Cameras (Randomize Marionette alone: the Cameras Tab is an item with every
        # cam in it).
        # Vents: Randomize Vent Abilities makes the Heater and Audio Lure items and the tab opens with the
        # first; off, the Vents Tab is one control with both in it (like the Cameras Tab without Randomize Room Cameras).
        self.vent_items = shuffle and bool(opts.randomize_vent_abilities)
        self.vent_tools_with_tab = not self.vent_items   # read by rules._simplify
        self.auto_tabs: dict[str, list[str]] = {"Vents Tab": list(VENTS_TOOLS)} if self.vent_items else {}
        if self.shuffle_games:
            self.auto_tabs["Games Tab"] = cart_items
        if opts.randomize_night_shop_items:
            self.auto_tabs["Shop Tab"] = list(NIGHT_SHOP_ITEMS)
        if self.cam6_item:
            self.auto_tabs["Cameras Tab"] = list(ALL_CAM_NAMES)
        self.extra_starting_items: list[str] = []   # non-control items you start with (cams, a cartridge, ...)

        # controls
        unused = {"Doors"} if opts.split_doors else {"Left Door", "Right Door"}
        unused |= set(self.auto_tabs) | RETIRED_CONTROLS   # Controlled Shock comes with the cameras
        if not self.vent_items:
            unused |= set(VENTS_TOOLS)                      # they come with the Vents Tab
        usable = [c for c in CONTROLS if c not in unused]
        always = {"Fan"} if opts.randomize_marionette else set(ALWAYS_STARTING_CONTROLS)
        # Shuffle Abilities off: every one; on: Custom Starting Abilities (silently kept)
        starting = (set(opts.custom_starting_abilities.value) if shuffle else set(usable)) | always
        if self.vent_items:
            starting -= set(VENTS_TOOLS)                    # Randomize Vent Abilities: always items, like room cams
        if not opts.split_doors and ("Left Door" in starting or "Right Door" in starting):
            starting.add("Doors")
        if opts.split_doors and "Doors" in starting:
            starting |= {"Left Door", "Right Door"}
        self.locked_controls = [c for c in usable if c not in starting]
        self.usable_controls = usable
        # the Fan (and Cameras Tab) and Custom Starting Abilities: never items (Difficultysanity: yours on every
        # difficulty)
        self.all_tier_controls = set(starting) & set(usable)
        # Randomize Marionette: you start with what each replacement needs (one way, at random, where there's a
        # choice); with Difficultysanity on every difficulty
        self._all_tier = True
        for aid in self.puppets:
            if aid != MARIONETTE:
                self._grant_requirement(ANIMATRONIC_CONTROLS.get(names[aid], []))
        # the starting games: Custom ones on every difficulty, random ones on their own difficulty (Difficultysanity)
        for g in self.start_carts:
            self._grant_item(CARTRIDGE_NAMES[g])
        self._all_tier = False
        for t, picks in self.tier_carts.items():
            self._tier = t
            for g in picks:
                self._grant_item(CARTRIDGE_NAMES[g])
        self._tier = None
        # Some guards can't win a run without a control (rules.GUARD_CONTROLS). Custom Starting Guards: each one you
        # pick brings its control(s) (Difficultysanity: on every difficulty, like the guard). Done before the random
        # picks below, so those are never spent on a control you'd get anyway.
        if opts.randomize_guards and opts.starting_guards == opts.starting_guards.option_custom:
            needed = {c for g in self.starting_guards for c in GUARD_CONTROLS.get(GUARDS[g], [])}
            self._all_tier = True
            for c in sorted(needed):
                self._grant_control(c)
            self._all_tier = False
        # Additional Random Starting Abilities: that many picks from the locked ones are yours from the start. (With
        # Randomize Vent Abilities, picking the Heater or Audio Lure opens the Vents Tab.) Difficultysanity:
        # that many for each difficulty, each picked on its own.
        random_abilities = opts.additional_random_starting_abilities.value
        if self.ds:
            for t in self.tiers:
                own = self.tier_controls.setdefault(t, set())
                for _ in range(random_abilities):
                    choices = [c for c in self.locked_controls if c not in own]
                    if not choices:
                        break
                    own.add(self.random.choice(choices))
        else:
            for _ in range(random_abilities):
                if not self.locked_controls:
                    break
                pick = self.random.choice(self.locked_controls)
                self.locked_controls = [c for c in self.locked_controls if c != pick]
        # Random Starting Guards: if none of them can win with the starting controls, one of them (at random) gets
        # what it needs, so the first run can be won. (Difficultysanity: on each difficulty, with that difficulty's
        # guards and controls.)
        def can_win(g: int) -> bool:
            return all(self._has_control(c) for c in GUARD_CONTROLS.get(GUARDS[g], []))
        if self.tier_guards:
            for t, on_t in self.tier_guards.items():
                self._tier = t
                if not any(can_win(g) for g in on_t):
                    g = self.random.choice(on_t)
                    for c in GUARD_CONTROLS[GUARDS[g]]:
                        self._grant_control(c)
            self._tier = None
        elif not any(can_win(g) for g in self.starting_guards):
            self._all_tier = True
            g = self.random.choice(self.starting_guards)
            for c in GUARD_CONTROLS[GUARDS[g]]:
                self._grant_control(c)
            self._all_tier = False
        # Vents: starting with the Heater or Audio Lure means the tab is open from the start
        if self.vent_items and any(t not in self.locked_controls for t in VENTS_TOOLS):
            del self.auto_tabs["Vents Tab"]

        # animatronics (the ones that start every run are never items). Random ones: only ones you can
        # beat with what you start with, picked after every starting ability above; a custom list is taken as is
        # (Difficultysanity: on every difficulty). Difficultysanity, random: that many for each difficulty, each
        # picked on its own from what that difficulty starts with.
        pool = [aid for aid in names if aid not in self.puppets]
        if not opts.randomize_animatronics:
            self.starting_animatronics = pool
        elif opts.custom_starting_animatronics.value:
            wanted = opts.custom_starting_animatronics.value
            self.starting_animatronics = [aid for aid in pool if names[aid] in wanted]
        else:
            self.starting_animatronics = []
            for t in (self.tiers if self.ds else [None]):
                self._tier = t
                beatable = [aid for aid in pool if self._met_at_start(ANIMATRONIC_CONTROLS.get(names[aid], []))]
                count = min(opts.starting_animatronic_count.value, len(beatable))
                if count < opts.starting_animatronic_count.value:
                    where = "" if t is None else f" on {DIFFICULTIES[t]}"
                    logger.warning(f"{self.player_name}: only {count} animatronics can be beaten with the starting "
                                   f"abilities{where}, so you start with {count}{where}.")
                picks = self.random.sample(beatable, count)
                if t is None:
                    self.starting_animatronics = picks
                else:
                    self.tier_animatronics[t] = picks
            self._tier = None

        # guard count checks: every X guards you have, the starting ones included (a count you start at or above is a
        # check you get right away). Difficultysanity: the guards you have on each difficulty.
        # (True Ending: OMC is no item, so the counts stop at 20 and never count him)
        every = opts.guard_count_checks.value
        top_count = MAX_GUARDS - 1 if self.omc_free else MAX_GUARDS
        self.guard_count_marks = list(range(every, top_count + 1, every)) if every > 0 else []
        self.ds_guard_count_marks: dict[int, list[int]] = \
            {t: list(self.guard_count_marks) for t in self.tiers} if self.ds else {}
        # Animatronics Won Checks: every X animatronics' Win checks done (Difficultysanity: on each difficulty)
        every = opts.animatronics_won_checks.value
        self.anim_count_marks = list(range(every, len(ANIMATRONICS) + 1, every)) if every > 0 else []

        # Difficultysanity: the plain items that come once per difficulty instead. Only what's randomized in this
        # seed; Golden Fredsweeper (an Extras game), filler and traps don't split.
        if self.ds:
            split: set[str] = set()
            if opts.randomize_guards:
                split |= set(GUARDS)
            if opts.randomize_shopkeepers:
                split |= set(SHOPKEEPERS)
            if opts.randomize_animatronics:
                split |= {n for aid, n in names.items() if aid not in self.puppets}
            split |= set(self.item_controls)
            if self.room_cams:
                split |= set(CAMERA_ITEMS.values()) | ({CAM6_ITEM} if self.cam6_item else set())
            if opts.randomize_night_shop_items:
                split |= set(NIGHT_SHOP_ITEMS)
            split |= set(self.shuffled_cart_items) | {CARTRIDGE_NAMES[g] for g in self.all_start_carts}
            for sid in self.stock_shops:
                split |= set(self.stock_shop(sid))
            if opts.progressive_starting_money:
                split.add(PROGRESSIVE_STARTING_MONEY)
            if opts.progressive_starting_lives:
                split.add(PROGRESSIVE_STARTING_LIVES)
            if opts.progressive_shop_discount:
                split.add(PROGRESSIVE_SHOP_DISCOUNT)
            self.ds_split = split

    def _have_at_start(self, name: str) -> bool:
        """An item (after rules._simplify) you have at the start (Difficultysanity: on difficulty _tier)."""
        if self._owned_at_start(name):
            return True
        inventory = dict(self.options.start_inventory.value)
        inventory.update(self.options.start_inventory_from_pool.value)
        names = [name] + ([ds_name(name, self._tier)] if self.ds and self._tier is not None else [])
        return any(inventory.get(n, 0) > 0 for n in names)

    def _met_at_start(self, req) -> bool:
        """A requirement tree (rules.py) met by what you start with."""
        def met(r) -> bool:
            if r is True:
                return True
            if isinstance(r, str):
                return self._have_at_start(r)
            if "all" in r:
                return all(met(p) for p in r["all"])
            if "any" in r:
                return any(met(p) for p in r["any"])
            return sum(1 for p in r["of"] if met(p)) >= r["at_least"]
        return met(_simplify(req, self))

    def ds_item(self, name: str, tier: int) -> str:
        """The item for one difficulty: "Jeremy (Hard)" with Difficultysanity (for split items), else the plain one."""
        return ds_name(name, tier) if name in self.ds_split else name

    @property
    def item_controls(self) -> list[str]:
        """Controls that are items (rules._simplify): the locked ones. With Difficultysanity that's every one that
        isn't yours on every difficulty; the ones you start with on some difficulties only (Additional Random
        Starting Abilities, a random starting guard's needs) are items too, precollected on those difficulties
        (tier_controls)."""
        return self.locked_controls

    def _owned_at_start(self, name: str) -> bool:
        """Yours from the start. Difficultysanity: on every difficulty, or on difficulty _tier when one is set (never
        while granting what Marionette's replacements need: that has to be yours on every difficulty)."""
        if name in CONTROLS and name not in self.locked_controls:
            return True
        if name in self.all_tier_items:
            return True
        if not self.ds:
            return name in self.extra_starting_items
        if self._all_tier or self._tier is None:
            return False
        return name in self.tier_controls.get(self._tier, ()) or name in self.tier_items.get(self._tier, ())

    def _has_control(self, c: str) -> bool:
        """At the start: owned, or an auto tab with something in it you start with."""
        if c in self.auto_tabs:
            return any(self._owned_at_start(i) for i in self.auto_tabs[c])
        return self._owned_at_start(c)

    def _grant_control(self, c: str) -> None:
        """Start with this control. An auto tab comes with one thing in it, picked at random. (Difficultysanity: on
        every difficulty while _all_tier, else on difficulty _tier only.)"""
        if self._has_control(c):
            return
        if c in self.auto_tabs:
            self._grant_item(self.random.choice(self.auto_tabs[c]))
        elif self.ds and not self._all_tier:
            assert self._tier is not None, "Difficultysanity: a per-difficulty grant needs a difficulty"
            self.tier_controls.setdefault(self._tier, set()).add(c)
        else:
            self.locked_controls = [x for x in self.locked_controls if x != c]
            if self.ds:
                self.all_tier_controls.add(c)

    def _grant_item(self, name: str) -> None:
        if name in CONTROLS:
            self._grant_control(name)
        elif self.ds and self._all_tier:
            if name not in self.all_tier_items:
                self.all_tier_items.append(name)
        elif self.ds:
            assert self._tier is not None, "Difficultysanity: a per-difficulty grant needs a difficulty"
            items = self.tier_items.setdefault(self._tier, [])
            if name not in items:
                items.append(name)
        elif name not in self.extra_starting_items:
            self.extra_starting_items.append(name)

    def _grant_requirement(self, req) -> None:
        """Start with what a requirement tree (rules.py) needs: everything for "all", one at random for "any"."""
        r = _simplify(req, self)
        if r is True:
            return
        if isinstance(r, str):
            self._grant_item(r)
        elif "all" in r:
            for part in r["all"]:
                self._grant_requirement(part)
        elif "any" in r:
            self._grant_requirement(self.random.choice(r["any"]))
        else:
            for part in self.random.sample(r["of"], r["at_least"]):
                self._grant_requirement(part)

    def stock_shop(self, sid: int) -> dict[str, list[int]]:
        """This seed's stock items of one Rockstar: {item name: chain of stock ids}. Never Bonnie's BB / Chica /
        Mangle cartridges: every run starts with them, or with Randomize Starting Games they're items only (no
        checks, and Bonnie doesn't sell them)."""
        items = STOCK_SHOPS[sid]
        if sid == ROCKSTAR_BONNIE:
            return {n: ch for n, ch in items.items() if ch[0] not in STARTING_CARTRIDGES}
        return items

    # ------------------------------------------------------------------ regions and locations

    def _shop_slots(self, sid: int) -> int:
        """How many "AP Item #n" checks a shopkeeper has. Only the non-Rockstar shopkeepers have them,
        plus Rockstar Foxy's Archipelago Chest (its own option): exactly one."""
        if sid == ROCKSTAR_FOXY:
            return 1 if self.options.foxy_archipelago_chest else 0
        if sid in ROCKSTARS:
            return 0
        return self.options.other_shopkeeper_checks.value

    def _wanted_locations(self) -> list[str]:
        opts = self.options
        wanted = []
        # one Win check per animatronic and per guard (Difficultysanity: one per difficulty)
        win_names = [name for aid, name, *_ in ANIMATRONICS] + list(GUARDS)
        if self.ds:
            for tier in self.tiers:
                wanted += [win_ds_name(name, tier) for name in win_names]
        else:
            wanted += [win_name(name) for name in win_names]
        # guard unlock conditions are always checks (with guards not randomized, they hold the guards themselves),
        # except the ones in guard_unlock_skip
        wanted += [guard_unlock_name(g) for g in range(3, 21) if g not in self.guard_unlock_skip]
        if self.ds:   # Difficultysanity: n guards yours on each difficulty
            for tier, tier_marks in self.ds_guard_count_marks.items():
                wanted += [guard_count_ds_name(n, tier) for n in tier_marks]
        else:
            wanted += [guard_count_name(n) for n in self.guard_count_marks]
        # shopkeeper checks: one set per difficulty only with Difficultysanity
        for sid, name in enumerate(SHOPKEEPERS):
            slots = range(1, self._shop_slots(sid) + 1)
            if self.ds:
                wanted += [shop_item_ds_name(name, slot, tier) for tier in self.tiers for slot in slots]
            else:
                wanted += [shop_item_name(name, slot) for slot in slots]
        for sid in self.stock_shops:
            ids = {i for ch in self.stock_shop(sid).values() for i in ch}
            stock_ids = [stock_id for stock_id in STOCK_NAMES[sid] if stock_id in ids]
            if self.ds:
                wanted += [rockstar_item_ds_name(sid, stock_id, tier) for tier in self.tiers
                           for stock_id in stock_ids]
            else:
                wanted += [rockstar_item_name(sid, stock_id) for stock_id in stock_ids]
        # Animatronics Won Checks (Difficultysanity: one set per difficulty)
        if self.anim_count_marks:
            if self.ds:
                wanted += [anim_count_ds_name(n, tier) for tier in self.tiers for n in self.anim_count_marks]
            else:
                wanted += [anim_count_name(n) for n in self.anim_count_marks]
        floors = range(1, MAX_FLOOR + 1)
        if opts.floor_checks == opts.floor_checks.option_per_guard:
            if self.ds:
                wanted += [guard_floor_ds_name(g, floor, tier) for tier in self.tiers for g in range(MAX_GUARDS)
                           for floor in floors]
            else:
                wanted += [guard_floor_name(g, floor) for g in range(MAX_GUARDS) for floor in floors]
        elif opts.floor_checks:
            if self.ds:
                for tier in self.tiers:
                    wanted += [floor_ds_name(floor, tier) for floor in floors]
            else:
                wanted += [floor_name(floor) for floor in floors]
        if opts.kings_prize_check:
            if self.ds:   # an in-night thing, so one per difficulty
                wanted += [kings_prize_ds_name(tier) for tier in self.tiers]
            else:
                wanted.append(KINGS_PRIZE)
        if opts.golden_fredsweeper_check:
            wanted.append(GOLDEN_FREDSWEEPER_CHECK)
        for level in range(opts.minigame_score_checks.value):
            wanted += [minigame_score_name(game, level) for game in MINIGAMES]
        return wanted

    def create_regions(self) -> None:
        menu = Region("Menu", self.player, self.multiworld)
        game = Region("Four Layers Down", self.player, self.multiworld)
        self.multiworld.regions += [menu, game]
        menu.connect(game)

        for name in self._wanted_locations():
            game.locations.append(FB3Location(self.player, name, location_name_to_id[name], game))

        goal = FB3Location(self.player, "Goal", None, game)
        goal.place_locked_item(FB3Item("Victory", ItemClassification.progression, None, self.player))
        game.locations.append(goal)

    # ------------------------------------------------------------------ items

    def create_item(self, name: str) -> FB3Item:
        data = item_table[name]
        cls = data.classification
        if base_name(name) == KINGS_PRIZE_ITEM and self.options.kings_prize_check:
            cls = ItemClassification.progression   # buying one is how you spin for the King's Prize Wheel Spin check
        if name == GOLDEN_FREDSWEEPER and self.options.golden_fredsweeper_check:
            cls = ItemClassification.progression   # its check is beating it
        return FB3Item(name, cls, data.code, self.player)

    def _filler_weights(self) -> dict[str, int]:
        weights = dict(FILLER_WEIGHTS)
        if self.options.randomize_rockstar_shops:
            weights["Random Ultra Item"] = 0   # Rockstar Chica's Ultras are real items
        return weights

    def _trap_weights(self) -> dict[str, int]:
        opts = self.options
        return {
            "Summon Trap": opts.summon_trap_weight.value,
            "Power Drain Trap": opts.power_drain_trap_weight.value,
            "Heat Trap": opts.heat_trap_weight.value,
            "Jumpscare Trap": opts.jumpscare_trap_weight.value,
            "Fake Audio Cues Trap": opts.fake_audio_cues_trap_weight.value,
            "Disable Tool Trap": opts.disable_tool_trap_weight.value,
            "Rodney Trap": opts.rodney_trap_weight.value,
        }

    def get_filler_item_name(self) -> str:
        weights = self._filler_weights()
        names = [n for n, w in weights.items() if w > 0]
        return self.random.choices(names, weights=[weights[n] for n in names])[0]

    def create_items(self) -> None:
        opts = self.options
        pool: list[FB3Item] = []
        tiers = self.tiers

        def all_copies(name: str, copies: int = 1) -> list[FB3Item]:
            """Every copy of an item: with Difficultysanity, that many of "Name (Difficulty)" for each difficulty."""
            if name in self.ds_split:
                return [self.create_item(ds_name(name, t)) for t in tiers for _ in range(copies)]
            return [self.create_item(name) for _ in range(copies)]

        def start_with(name: str, on_tiers: Optional[list[int]] = None) -> list[FB3Item]:
            """You start with it. Difficultysanity: on these difficulties (default: every difficulty),
            precollected; the other difficulties' items go to the pool (returned)."""
            if on_tiers is not None and not on_tiers:
                return all_copies(name)
            if name not in self.ds_split:
                self.multiworld.push_precollected(self.create_item(name))
                return []
            own = set(tiers if on_tiers is None else on_tiers)
            rest: list[FB3Item] = []
            for t in tiers:
                item = self.create_item(ds_name(name, t))
                if t in own:
                    self.multiworld.push_precollected(item)
                else:
                    rest.append(item)
            return rest

        def picked_on(tier_picks: dict, key) -> list[int]:
            """Difficultysanity: the difficulties a random starting pick is yours on."""
            return [t for t, picks in tier_picks.items() if key in picks]

        # guards (Difficultysanity: picked by name = every difficulty; random = each difficulty's own picks)
        for gid, name in enumerate(GUARDS):
            if gid == OMC and self.omc_free:
                continue   # True Ending: the game unlocks him, or you start with him (slot data omc_start); no item
            if gid in self.starting_guards:
                pool += start_with(name)
            elif self.tier_guards:
                pool += start_with(name, picked_on(self.tier_guards, gid))
            elif opts.randomize_guards:
                pool += all_copies(name)
            else:  # vanilla: each guard sits on its own unlock condition
                loc = self.multiworld.get_location(guard_unlock_name(gid), self.player)
                loc.place_locked_item(self.create_item(name))

        # shopkeepers (Difficultysanity: picked by name = every difficulty; random = each difficulty's own picks)
        for sid, name in enumerate(SHOPKEEPERS):
            if sid in self.starting_shops:
                pool += start_with(name)
            elif self.tier_shops:
                pool += start_with(name, picked_on(self.tier_shops, sid))
            else:
                pool += all_copies(name)

        # animatronics (the same)
        animatronic_items: list[FB3Item] = []
        for aid, name, *_ in ANIMATRONICS:
            if aid in self.puppets:   # Marionette, or her replacements: in every run, never an item
                continue
            if aid in self.starting_animatronics:
                animatronic_items += start_with(name)
            elif self.tier_animatronics:
                animatronic_items += start_with(name, picked_on(self.tier_animatronics, aid))
            else:
                animatronic_items += all_copies(name)
        pool += animatronic_items

        # controls (Difficultysanity: the controls you start with on every difficulty are no items; the others are,
        # yours from the start on the difficulties they were picked for)
        for c in self.item_controls:
            pool += start_with(c, picked_on(self.tier_controls, c)) if self.ds else all_copies(c)
        if self.room_cams:
            for c in list(CAMERA_ITEMS.values()) + ([CAM6_ITEM] if self.cam6_item else []):
                pool += all_copies(c)
        if opts.randomize_night_shop_items:
            for n in NIGHT_SHOP_ITEMS:
                pool += all_copies(n)
        for n in self.shuffled_cart_items:   # Randomize Starting Games
            pool += all_copies(n)
        pool.append(self.create_item(GOLDEN_FREDSWEEPER))
        if opts.progressive_starting_money:
            pool += all_copies(PROGRESSIVE_STARTING_MONEY, STARTING_MONEY_COPIES)
        if opts.progressive_starting_lives:
            pool += all_copies(PROGRESSIVE_STARTING_LIVES, STARTING_LIVES_COPIES)
        if opts.progressive_shop_discount:
            pool += all_copies(PROGRESSIVE_SHOP_DISCOUNT, SHOP_DISCOUNT_COPIES)

        # Rockstar stock as items: one copy per step of each chain (Difficultysanity: each difficulty its own chain)
        stock_items: list[FB3Item] = []
        for sid in self.stock_shops:
            for name, chain in self.stock_shop(sid).items():
                stock_items += all_copies(name, len(chain))
        pool += stock_items

        def precollect_from_pool(name: str) -> None:
            item = next((i for i in pool if i.name == name), None)
            if item is not None:
                pool.remove(item)
                if item in stock_items:
                    stock_items.remove(item)
                if item in animatronic_items:
                    animatronic_items.remove(item)
            self.multiworld.push_precollected(item or self.create_item(name))

        # non-control items you start with: the starting games, and what a starting guard needs from an auto tab (a
        # cartridge for The Boss / Sally with Randomize Starting Games); Difficultysanity: on the difficulty they were
        # picked for (tier_items)
        done: set[str] = set()

        def precollect_once(name: str) -> None:
            if name not in done:
                done.add(name)
                precollect_from_pool(name)
        for name in self.extra_starting_items:
            precollect_once(name)
        for t, names_t in self.tier_items.items():
            for name in names_t:
                precollect_once(self.ds_item(name, t))
        # Difficultysanity: what's yours on every difficulty (Custom Starting Games, what Marionette's replacements
        # need)
        for name in self.all_tier_items:
            for t in (tiers if name in self.ds_split else tiers[:1]):
                precollect_once(self.ds_item(name, t))

        # too many items for the locations: start with some random animatronics / shop stock instead
        open_slots = len(self.multiworld.get_unfilled_locations(self.player))  # Goal and vanilla guards are filled
        excess = len(pool) - open_slots
        if excess > 0:
            spare = animatronic_items + stock_items
            if excess > len(spare):
                raise OptionError(f"{self.player_name}: {len(pool)} items but only {open_slots} checks. "
                                  f"Please enable more checks.")
            logger.warning(f"{self.player_name}: {excess} more items than checks, "
                           f"so you will start with {excess} additional random items.")
            # like the random starting animatronics: ones you can beat with what you start with first
            anim_names = {n for _aid, n, *_ in ANIMATRONICS}

            def usable(item: FB3Item) -> bool:
                plain = base_name(item.name)
                if plain not in anim_names:
                    return True
                self._tier = DS_BASE[item.name][1] if item.name in DS_BASE else None   # (that copy's difficulty)
                try:
                    return self._met_at_start(ANIMATRONIC_CONTROLS.get(plain, []))
                finally:
                    self._tier = None
            first = [i for i in spare if usable(i)]
            rest = [i for i in spare if not usable(i)]
            take = self.random.sample(first, min(excess, len(first)))
            take += self.random.sample(rest, excess - len(take))
            for item in take:
                pool.remove(item)
                self.multiworld.push_precollected(item)

        # filler and traps
        free = open_slots - len(pool)
        trap_weights = self._trap_weights()
        traps = [t for t in TRAPS if trap_weights[t] > 0]
        trap_count = round(free * opts.trap_percentage.value / 100) if traps else 0
        for _ in range(trap_count):
            pool.append(self.create_item(self.random.choices(traps, weights=[trap_weights[t] for t in traps])[0]))
        for _ in range(free - trap_count):
            pool.append(self.create_item(self.get_filler_item_name()))

        self.multiworld.itempool += pool

    def set_rules(self) -> None:
        set_rules(self)

    def _foxy_odds(self) -> list[int]:
        """Rockstar Foxy's Archipelago Chest: % [his AP item, filler, trap]. The AP item comes first: past 100%
        the trap gets what's left. Without an AP item left, the trap has its full % (slot data foxy_chest_trap_full)
        and filler the rest."""
        item = self.options.ap_chest_check_chance.value
        trap = min(self.options.ap_chest_trap_chance.value, 100 - item)
        return [item, 100 - item - trap, trap]

    def fill_slot_data(self) -> dict[str, Any]:
        opts = self.options
        return {
            "world_version": WORLD_VERSION,
            "goal": opts.goal.value,
            "omc_free": self.omc_free,   # True Ending: OMC unlocks in game, no item, no unlock check
            "omc_start": self.omc_start,   # ... or you start with him (Custom Starting Guards)
            "goal_guard_count": opts.goal_guard_count.value,
            # guard_wins / true_ending: a guard counts once it clears this floor on the Difficulty Gate or higher,
            # after a full salvage ("Beat Floor X", default 10)
            "goal_floor": opts.goal_floor.value,
            # goal_difficulty: what counts for the goal; min_difficulty: the lowest difficulty a run can be started on.
            # Both the Difficulty Gate (0 with Difficultysanity, which overrides it).
            "goal_difficulty": self.goal_difficulty,
            "min_difficulty": self.min_difficulty,
            "randomize_guards": bool(opts.randomize_guards),
            "randomize_shopkeepers": bool(opts.randomize_shopkeepers),
            "randomize_animatronics": bool(opts.randomize_animatronics),
            # a floor cleared with no animatronic left that could join the run = the run is won (the game treats a
            # missing key as on)
            "out_of_animatronics_win": bool(opts.out_of_animatronics_win),
            "skip_angel": bool(opts.skip_angel),   # (missing = skipped)
            "split_doors": bool(opts.split_doors),
            # controls that are items (Difficultysanity: the ones not yours on every difficulty; a random starting one
            # is precollected as "Name (Difficulty)" on the difficulties it was picked for)
            "locked_controls": self.item_controls,
            "randomize_room_cameras": self.room_cams,   # (only with Shuffle Abilities)
            "guard_unlock_checks": True,
            "guard_unlock_skip": self.guard_unlock_skip,   # guards whose unlock condition is no check
            "guard_count_marks": self.guard_count_marks,   # guard counts that are checks (location 750 + n)
            # one Win check per animatronic (location 6000 + id) and guard (6100 + id), one Floor check per floor
            # (6200 + floor), one set of shopkeeper AP items (6300 + shop*10 + slot) and Rockstar stock (6500 +
            # shop*100 + stock id), from any difficulty. Difficultysanity: one per difficulty instead, up to the top
            # tiers below (0 = Easy only); the game reads the tiers for seeds without this key.
            "any_difficulty_checks": not self.ds,
            "guard_win_top_tier": max(self.tiers),
            "animatronic_sticker_top_tier": max(self.tiers),
            "shopkeeper_top_tier": max(self.tiers),
            # Difficultysanity: items "Name (Difficulty)" = plain id + 10000 * (tier + 1), each yours on
            # that difficulty only; only the Enabled Difficulties can be played (ds_enabled; seeds without it: up to
            # ds_top_tier); checks only for the difficulty played; guard counts per difficulty ({tier: counts},
            # location 5400 + tier*25 + n); King's Prize per difficulty (5600 + tier)
            "difficultysanity": self.ds,
            "ds_top_tier": max(self.tiers),
            "ds_enabled": list(self.tiers),
            "ds_split": sorted(self.ds_split),
            "ds_guard_count_marks": {str(t): m for t, m in self.ds_guard_count_marks.items()},
            # Floor Checks: floor 1-10 cleared after a full salvage (Difficultysanity: location 5000 + tier*20 + floor);
            # -1 = off. floor_per_guard: one set per guard instead (8000 + guard*20 + floor; Difficultysanity: 9000 +
            # tier*500 + guard*20 + floor)
            "floor_top_tier": max(self.tiers) if opts.floor_checks else -1,
            "floor_per_guard": opts.floor_checks == opts.floor_checks.option_per_guard,
            # Animatronics Won Checks: these counts of animatronics' Win checks done are checks (location 7000 + n;
            # Difficultysanity: that difficulty's Win checks, 7100 + tier*100 + n)
            "anim_count_marks": self.anim_count_marks,
            # Randomize Marionette: the animatronics in every run ([16] = Marionette, vanilla); Cam 6 an item
            # (606) or not
            "puppets": self.puppets,
            "cam6_item": self.cam6_item,
            # Golden Fredsweeper (item 1100): unlocks it in Extras; beating it is location 960 when this is on
            "golden_fredsweeper_check": bool(opts.golden_fredsweeper_check),
            # Minigame Score Checks: how many targets per game are checks (0-3); location 5200 + level*20 + minigame
            # id. Targets by minigame id ([] = none): an All-Time Hi-Score of at least that (Fredsweeper and Hare
            # Pairs: a time of at most that many seconds)
            "minigame_score_levels": opts.minigame_score_checks.value,
            "minigame_targets": [list(MINIGAME_TARGETS.get(g, ())) for g in range(16)],
            # Progressive Shop Discount (item 404): prices x(1 - step x copies)
            "shop_discount_step": SHOP_DISCOUNT_STEP,
            "shop_discount_max": SHOP_DISCOUNT_COPIES,
            # Randomize Vent Abilities off: the Heater and Audio Lure come with the Vents Tab
            "vent_tools_with_tab": not self.vent_items,
            # Rockstar Foxy: the Archipelago Chest (its own option); with Randomize Rockstar Shops his three
            # chests' checks are each chest's first good reward
            "foxy_archipelago_chest": bool(opts.foxy_archipelago_chest),
            # "AP Item #n" checks per shopkeeper (index = shop id)
            "shop_slots": [self._shop_slots(sid) for sid in range(len(SHOPKEEPERS))],
            "shopkeeper_checks": opts.other_shopkeeper_checks.value,
            # Rockstar Foxy's Archipelago Chest: % AP item / filler / trap, and what the filler and traps can be
            "foxy_chest_odds": self._foxy_odds(),
            "foxy_chest_trap_full": self.options.ap_chest_trap_chance.value,
            "filler_weights": [self._filler_weights().get(n, 0) for n in FILLER],    # by filler index (item 700+)
            "trap_weights": [self._trap_weights().get(n, 0) for n in TRAPS],         # by trap index (item 800+)
            "filler_names": FILLER,
            "trap_names": TRAPS,
            # Randomize Rockstar Shops: {shop id: [chain of stock ids, ...]}; item 2000 + shop*100 + chain[0];
            # location 6500 + shop*100 + stock id (Difficultysanity: 3000 + tier*400 + shop*100 + stock id)
            "rockstar_shopkeepers": bool(opts.randomize_rockstar_shops),
            "shop_stock": {str(sid): list(self.stock_shop(sid).values()) for sid in self.stock_shops},
            # Randomize Starting Games: runs start with no cartridges; these are items (2100 + id), granted every run
            # once received, and Bonnie never sells them
            "shuffle_starting_games": self.shuffle_games,
            "shuffled_carts": sorted(STARTING_CARTRIDGES) if self.shuffle_games else [],
            # Random / Custom Starting Games: cartridges that are items you start with (2100 + id; Difficultysanity:
            # on some difficulties), granted every run once received (this difficulty's copy)
            "start_carts": self.all_start_carts,
            # tabs that open with their first item instead of being items: {"Games Tab": [cartridges], ...}
            "auto_tabs": self.auto_tabs,
            # Randomize Night Shop Items: Shop Tab items (by button text) that only show up once received
            "night_shop_locked": list(NIGHT_SHOP_ITEMS) if opts.randomize_night_shop_items else [],
            # runs start with $0 + $25 per Progressive Starting Money (item 401), and 1 life + 1 per Progressive
            # Starting Lives (item 402, not in Party mode)
            "progressive_starting_money": bool(opts.progressive_starting_money),
            "progressive_starting_lives": bool(opts.progressive_starting_lives),
            # the picker, LolzHax and the Summon trap only use animatronics whose requirements are met:
            # {animatronic id: requirement tree of item names}; ids not listed need nothing
            "animatronic_requirements": animatronic_requirements(self),
            "kings_prize_check": bool(opts.kings_prize_check),
            # King's Prize Chance: % of spins that land on the check while it's there
            "kings_prize_chance": opts.kings_prize_chance.value,
            "death_link": bool(opts.death_link),
            "death_link_send": opts.death_link_send.value,
        }
