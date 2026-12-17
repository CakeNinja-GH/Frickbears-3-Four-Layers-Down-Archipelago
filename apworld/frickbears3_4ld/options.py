from dataclasses import dataclass

from Options import (Accessibility, Choice, DeathLink, DefaultOnToggle, OptionGroup, OptionSet, PerGameCommonOptions,
                     ProgressionBalancing, Range, StartInventoryPool, Toggle)

from .data import ANIMATRONICS, CONTROLS, DIFFICULTIES, GUARDS, MARIONETTE, MINIGAMES, SHOPKEEPERS


class _DifficultyChoice(Choice):
    option_easy = 0
    option_normal = 1
    option_hard = 2
    option_lunatic = 3
    option_nightmare = 4


# ---------------------------------------------------------------- goal

class Goal(Choice):
    # (value 2 is unused: keep it free)
    """What finishes your seed.
    guard_wins: Beat the Goal Floor with a certain number of guards, without missing any salvages.
    true_ending: Reach the Angel while playing as Old Man Consequences. Unlocking him will not be randomized, so you
    must win a run with each other guard first.
    every_animatronic: Win runs with all 91 animatronics."""
    display_name = "Goal"
    option_guard_wins = 0
    option_true_ending = 1
    option_every_animatronic = 3
    alias_every_guard = 0
    default = 0


class GoalGuardCount(Range):
    """guard_wins goal: how many different guards you must beat the Goal Floor with."""
    display_name = "Goal Guard Count"
    range_start = 1
    range_end = 21
    default = 21


class GoalFloor(Range):
    # (true_ending doesn't use it)
    """The number of floors each guard must beat, when Guard Wins is the set goal."""
    display_name = "Goal Floor"
    range_start = 1
    range_end = 10
    default = 10


# ---------------------------------------------------------------- guards

class RandomizeGuards(DefaultOnToggle):
    """Guards are Archipelago items. Off: each guard unlocks from its own vanilla condition, as normal."""
    display_name = "Randomize Guards"


class StartingGuards(Choice):
    """Which guards you start with (when guards are randomized).
    vanilla: Jeremy, Mike, Vanessa.
    random_guards: A custom number of random guards.
    custom: you choose which guards to start with."""
    display_name = "Starting Guards"
    option_vanilla = 0
    option_random_guards = 1
    option_custom = 2
    default = 0


class StartingGuardCount(Range):
    """If Starting Guards is set to random_guards: how many Guards you start with."""
    display_name = "Starting Guard Count"
    range_start = 1
    range_end = 21
    default = 3


class CustomStartingGuards(OptionSet):
    """If Starting Guards is set to custom: which guards you start with."""
    display_name = "Custom Starting Guards"
    valid_keys = frozenset(GUARDS)
    default = frozenset({"Jeremy", "Mike", "Vanessa"})


class GuardCountChecks(Range):
    """Get a check every X guards you have unlocked. 0 means no checks."""
    display_name = "Guard Count Checks"
    range_start = 0
    range_end = 10
    default = 0


# ---------------------------------------------------------------- shops

class RandomizeShopkeepers(DefaultOnToggle):
    """Shopkeepers are Archipelago items. Off: every shopkeeper is available from the start."""
    display_name = "Randomize Shopkeepers"


class StartingShopkeeperCount(Range):
    """How many random shopkeepers you start with. Ignored if Custom Starting Shopkeepers lists any."""
    display_name = "Starting Shopkeeper Count"
    range_start = 0
    range_end = 13
    default = 1


class CustomStartingShopkeepers(OptionSet):
    """Start with exactly these shopkeepers (overrides Starting Shopkeeper Count)."""
    display_name = "Custom Starting Shopkeepers"
    valid_keys = frozenset(SHOPKEEPERS)
    default = frozenset()


class OtherShopkeeperChecks(Range):
    """How many Archipelago items each non-Rockstar shopkeeper offers."""
    display_name = "Other Shopkeeper Checks"
    range_start = 0
    range_end = 5
    default = 1


class ProgressiveShopDiscount(DefaultOnToggle):
    """Adds 5 Progressive Shop Discount items. Each one makes shopkeeper purchases 10% cheaper, to a max of 50% off."""
    display_name = "Progressive Shop Discount"


class RandomizeRockstarShops(DefaultOnToggle):
    """The four Rockstar shopkeepers' items are randomized. Chica's and Foxy's items are temporary and must be bought
    in their own shops once unlocked. Freddy's and Bonnie's items are permanent unlocks once found, except for Dead
    Ringer, which must still be bought each run once unlocked."""
    display_name = "Randomize Rockstar Shops"


class FoxyArchipelagoChest(DefaultOnToggle):
    """Rockstar Foxy sells an Archipelago Chest. It holds one Archipelago item, as well as filler and traps for your
    own game. Once the Archipelago item has been found, you can continue to buy the chest for filler or traps."""
    display_name = "Foxy's Archipelago Chest"


class APChestCheckChance(Range):
    """% chance to get the check in Foxy's AP Chest."""
    display_name = "AP Chest Check Chance"
    range_start = 0
    range_end = 100
    default = 50


class APChestTrapChance(Range):
    """% chance to get a trap from Foxy's AP Chest. The remaining %chance is filler"""
    display_name = "AP Chest Trap Chance"
    range_start = 0
    range_end = 100
    default = 20


# ---------------------------------------------------------------- minigames

class RandomizeStartingGames(Toggle):
    """You don't start with the vanilla videogames, and the three starting games are shuffled into the randomizer."""
    display_name = "Randomize Starting Games"


class RandomStartingGames(Range):
    """With Randomize Starting Games enabled: how many random games you start with."""
    display_name = "Random Starting Games"
    range_start = 0
    range_end = len(MINIGAMES)
    default = 0


class CustomStartingGames(OptionSet):
    """With Randomize Starting Games enabled: which games you start with. Overrides Random Starting Games."""
    display_name = "Custom Starting Games"
    valid_keys = frozenset(MINIGAMES.values())
    default = frozenset()


class MinigameScoreChecks(Range):
    """Each minigame has up to 3 Hi-Score targets. Reaching a target Hi-Score is a check. You can hit the Hi-Score
    during a run, or in the Extras menu. (0 = off)"""
    display_name = "Minigame Score Checks"
    range_start = 0
    range_end = 3
    default = 0


class GoldenFredsweeperCheck(Toggle):
    """Beating Golden Fredsweeper once is a check."""
    display_name = "Golden Fredsweeper Check"


# ---------------------------------------------------------------- abilities

class ShuffleAbilities(Toggle):
    """Office abilities like doors and the mask are locked until you find their item. You will always start with the
    Fan (you can't win without it) & the Cams Tab (required to beat Marionette)."""
    display_name = "Shuffle Abilities"


class AdditionalRandomStartingAbilities(Range):
    """How many random abilities you start with, besides the automatically given ones."""
    display_name = "Additional Random Starting Abilities"
    range_start = 0
    range_end = 11
    default = 0


class CustomStartingAbilities(OptionSet):
    """Which abilities you start with, besides the automatically given ones."""
    display_name = "Custom Starting Abilities"
    # not listed: the Fan (always yours), Controlled Shock (no item, it comes with the cameras), the Heater and Audio
    # Lure (items with Randomize Vent Abilities, otherwise part of the Vents Tab). "Doors" is both doors.
    valid_keys = frozenset(c for c in CONTROLS if c not in ("Fan", "Controlled Shock", "Heater", "Audio Lure"))
    default = frozenset()


class RandomizeVentAbilities(Toggle):
    """With Shuffle Abilities enabled: The Heater and Audio Lure are both randomized items. Once you get either ability,
    the Vents Tab will unlock automatically. Off: the Vents Tab is a single item with both the Heater and Audio Lure
    included."""
    display_name = "Randomize Vent Abilities"


class SplitDoors(DefaultOnToggle):
    """With Shuffle Abilities enabled: Left Door and Right Door are separate items. Off: one "Doors" item for both."""
    display_name = "Split Doors"


class RandomizeRoomCameras(Toggle):
    """With Shuffle Abilities enabled: Cams 1-8 are individual unlocks. Cam 6 always starts unlocked for Marionette."""
    display_name = "Randomize Room Cameras"


class RandomizeNightShopItems(Toggle):
    """The Shop Tab's items are Archipelago items. Each one only appears in the shop once found."""
    display_name = "Randomize Night Shop Items"


class ProgressiveStartingMoney(Toggle):  # off by default
    """Makes every run start with $0. Each Progressive Starting Money item adds $25, up to $100."""
    display_name = "Progressive Starting Money"


class ProgressiveStartingLives(Toggle):  # off by default
    """Makes every run start with 1 life. Each Progressive Starting Lives item adds a life, up to 4. Ignored in Party
    Mode runs."""
    display_name = "Progressive Starting Lives"


# ---------------------------------------------------------------- animatronics

class RandomizeAnimatronics(DefaultOnToggle):
    """Animatronics are Archipelago items. Off: all 91 are in the picker from the start.
    Marionette always starts in your run."""
    display_name = "Randomize Animatronics"


class StartingAnimatronicCount(Range):
    """How many random animatronics you start with (on top of Marionette)."""
    display_name = "Starting Animatronic Count"
    range_start = 0
    range_end = 90
    default = 3


class CustomStartingAnimatronics(OptionSet):
    """Start with exactly these animatronics (overrides Starting Animatronic Count)."""
    display_name = "Custom Starting Animatronics"
    # Marionette only counts with Randomize Marionette
    valid_keys = frozenset(name for aid, name, *_ in ANIMATRONICS)
    default = frozenset()


class RandomizeMarionette(Toggle):
    """A random animatronic joins every run from the start, replacing Marionette. If Shuffle Abilities is enabled, you
    start with any abilities required to survive it, instead of Marionette's Cam 6/Cameras Tab."""
    display_name = "Randomize Marionette"


class CustomMarionetteReplacement(OptionSet):
    """With Randomize Marionette enabled, you will start with each animatronic listed here rather than a random
    pick."""
    display_name = "Custom Marionette Replacement"
    valid_keys = frozenset(name for aid, name, *_ in ANIMATRONICS if aid != MARIONETTE)
    default = frozenset()


class AnimatronicsWonChecks(Range):
    """Get a check every X different animatronics you have won a run with. 0 means no checks."""
    display_name = "Animatronics Won Checks"
    range_start = 0
    range_end = 45
    default = 0


# ---------------------------------------------------------------- floors

class FloorChecks(Choice):
    """Clearing each floor (1 to 10) is a check. A floor only grants its check if you haven't missed any salvages that
    run.
    off: No Floor Checks.
    once: Each floor is one check, whichever guard clears it.
    per_guard: For each guard, clearing each floor with a full salvage grants a check, up to floor 10."""
    display_name = "Floor Checks"
    option_off = 0
    option_once = 1
    option_per_guard = 2
    alias_false = 0
    alias_true = 1
    default = 0


class OutOfAnimatronicsWin(DefaultOnToggle):
    """Beating a night after salvaging your last available animatronic immediately wins the run (saves a lot of time
    early game)"""
    display_name = "Out of Animatronics Win"


class SkipAngel(DefaultOnToggle):
    """Completely skips the Angel cutscene when a run is won. Off: The first time you win a run with a guard, it plays their Angel cutscene."""
    display_name = "Skip Angel"


# ---------------------------------------------------------------- King's Prize

class KingsPrizeCheck(DefaultOnToggle):
    """Enables one check, which can be gained by rolling it on The King's Prize wheel. It is removed from the wheel
    once won."""
    display_name = "King's Prize Check"


class KingsPrizeChance(Range):
    """% chance of getting the King's Prize check."""
    display_name = "King's Prize Chance"
    range_start = 1
    range_end = 100
    default = 10


# ---------------------------------------------------------------- difficulty

class DifficultyGate(_DifficultyChoice):
    """Every run must be played on this difficulty or higher."""
    display_name = "Difficulty Gate"
    alias_none = 0
    default = 0

    @classmethod
    def get_option_name(cls, value: int) -> str:
        # Easy is no gate at all
        return "Easy/None" if value == cls.option_easy else super().get_option_name(value)


class Difficultysanity(Toggle):
    """Overrides Difficulty Gate. Every single check and item is separated into individual checks and items for each
    difficulty. The only checks which are not separated by difficulty are Minigame Hi-Scores (if enabled) and guard
    unlock conditions. Randomized starting items (such as guards, animatronics, or abilities) are separately
    determined per difficulty as well, but custom starting items are given to every difficulty."""
    display_name = "Difficultysanity"


class DifficultysanityEnabledDifficulties(OptionSet):
    """Determines which difficulties are included in Difficultysanity. Any difficulties not included are unplayable
    and can't be unlocked."""
    display_name = "Difficultysanity: Enabled Difficulties"
    valid_keys = frozenset(DIFFICULTIES)
    default = frozenset(DIFFICULTIES)


# ---------------------------------------------------------------- traps

class TrapPercentage(Range):
    """Percentage of filler items that are traps."""
    display_name = "Trap Percentage"
    range_start = 0
    range_end = 100
    default = 10


class SummonTrapWeight(Range):
    """Summons a random animatronic at AI 10. If you have abilities randomized, it will always be one you can manage."""
    display_name = "Summon Trap Weight"
    range_start = 0
    range_end = 10
    default = 3


class PowerDrainTrapWeight(Range):
    """Drains 20% power."""
    display_name = "Power Drain Trap Weight"
    range_start = 0
    range_end = 10
    default = 3


class HeatTrapWeight(Range):
    """Spikes the office temperature."""
    display_name = "Heat Trap Weight"
    range_start = 0
    range_end = 10
    default = 3


class JumpscareTrapWeight(Range):
    """Get jumpscared and lose a life. Can trigger a Death Link."""
    display_name = "Jumpscare Trap Weight"
    range_start = 0
    range_end = 10
    default = 0


class FakeAudioCuesTrapWeight(Range):
    """Plays random audio cues at random intervals for the rest of the night."""
    display_name = "Fake Audio Cues Trap Weight"
    range_start = 0
    range_end = 10
    default = 2


class RodneyTrapWeight(Range):
    """Makes Rodney's friend show up until you beat a floor. Just ignore him."""
    display_name = "Rodney Trap Weight"
    range_start = 0
    range_end = 10
    default = 2


class DisableToolTrapWeight(Range):
    """Disables a random office tool for 20 seconds."""
    display_name = "Disable Tool Trap Weight"
    range_start = 0
    range_end = 10
    default = 3


# ---------------------------------------------------------------- Death Link

class DeathLinkSend(Choice):
    """When you send a Death Link. run_end: when you lose a run. every_life: when you lose a life.
    When you receive a Death Link, you get jumpscared and lose a life."""
    display_name = "Death Link Send"
    option_run_end = 0
    option_every_life = 1
    default = 0


@dataclass
class FB3Options(PerGameCommonOptions):
    goal: Goal
    goal_guard_count: GoalGuardCount
    goal_floor: GoalFloor
    randomize_guards: RandomizeGuards
    starting_guards: StartingGuards
    starting_guard_count: StartingGuardCount
    custom_starting_guards: CustomStartingGuards
    guard_count_checks: GuardCountChecks
    randomize_shopkeepers: RandomizeShopkeepers
    starting_shopkeeper_count: StartingShopkeeperCount
    custom_starting_shopkeepers: CustomStartingShopkeepers
    other_shopkeeper_checks: OtherShopkeeperChecks
    progressive_shop_discount: ProgressiveShopDiscount
    randomize_rockstar_shops: RandomizeRockstarShops
    foxy_archipelago_chest: FoxyArchipelagoChest
    ap_chest_check_chance: APChestCheckChance
    ap_chest_trap_chance: APChestTrapChance
    randomize_starting_games: RandomizeStartingGames
    random_starting_games: RandomStartingGames
    custom_starting_games: CustomStartingGames
    minigame_score_checks: MinigameScoreChecks
    golden_fredsweeper_check: GoldenFredsweeperCheck
    shuffle_abilities: ShuffleAbilities
    additional_random_starting_abilities: AdditionalRandomStartingAbilities
    custom_starting_abilities: CustomStartingAbilities
    randomize_vent_abilities: RandomizeVentAbilities
    split_doors: SplitDoors
    randomize_room_cameras: RandomizeRoomCameras
    randomize_night_shop_items: RandomizeNightShopItems
    progressive_starting_money: ProgressiveStartingMoney
    progressive_starting_lives: ProgressiveStartingLives
    randomize_animatronics: RandomizeAnimatronics
    starting_animatronic_count: StartingAnimatronicCount
    custom_starting_animatronics: CustomStartingAnimatronics
    randomize_marionette: RandomizeMarionette
    custom_marionette_replacement: CustomMarionetteReplacement
    animatronics_won_checks: AnimatronicsWonChecks
    floor_checks: FloorChecks
    out_of_animatronics_win: OutOfAnimatronicsWin
    skip_angel: SkipAngel
    kings_prize_check: KingsPrizeCheck
    kings_prize_chance: KingsPrizeChance
    difficulty_gate: DifficultyGate
    difficultysanity: Difficultysanity
    difficultysanity_enabled_difficulties: DifficultysanityEnabledDifficulties
    trap_percentage: TrapPercentage
    summon_trap_weight: SummonTrapWeight
    power_drain_trap_weight: PowerDrainTrapWeight
    heat_trap_weight: HeatTrapWeight
    jumpscare_trap_weight: JumpscareTrapWeight
    fake_audio_cues_trap_weight: FakeAudioCuesTrapWeight
    rodney_trap_weight: RodneyTrapWeight
    disable_tool_trap_weight: DisableToolTrapWeight
    death_link: DeathLink
    death_link_send: DeathLinkSend
    start_inventory_from_pool: StartInventoryPool


# Two groups of this world's options, then Archipelago's own Item & Location Options. Naming "Game Options" here
# replaces Archipelago's default group of that name, so its two options (Progression Balancing, Accessibility) are
# listed first by hand, and every option of this world must be in one of the groups.
option_groups = [
    OptionGroup("Game Options", [
        ProgressionBalancing, Accessibility,
        # goal
        Goal, GoalGuardCount, GoalFloor,
        # guards
        RandomizeGuards, StartingGuards, StartingGuardCount, CustomStartingGuards, GuardCountChecks,
        # abilities
        ShuffleAbilities, AdditionalRandomStartingAbilities, CustomStartingAbilities, RandomizeVentAbilities,
        SplitDoors, RandomizeRoomCameras, RandomizeNightShopItems, ProgressiveStartingMoney, ProgressiveStartingLives,
        # floors
        FloorChecks, OutOfAnimatronicsWin, SkipAngel,
        # difficulty
        DifficultyGate, Difficultysanity, DifficultysanityEnabledDifficulties,
        # death link
        DeathLink, DeathLinkSend,
    ]),
    OptionGroup("Locations", [
        # animatronics
        RandomizeAnimatronics, StartingAnimatronicCount, CustomStartingAnimatronics, RandomizeMarionette,
        CustomMarionetteReplacement, AnimatronicsWonChecks,
        # shops
        RandomizeShopkeepers, StartingShopkeeperCount, CustomStartingShopkeepers, OtherShopkeeperChecks,
        ProgressiveShopDiscount, RandomizeRockstarShops, FoxyArchipelagoChest, APChestCheckChance, APChestTrapChance,
        # minigames
        RandomizeStartingGames, RandomStartingGames, CustomStartingGames, MinigameScoreChecks, GoldenFredsweeperCheck,
        # King's Prize
        KingsPrizeCheck, KingsPrizeChance,
        # traps
        TrapPercentage, SummonTrapWeight, PowerDrainTrapWeight, HeatTrapWeight, JumpscareTrapWeight,
        FakeAudioCuesTrapWeight, RodneyTrapWeight, DisableToolTrapWeight,
    ]),
]
