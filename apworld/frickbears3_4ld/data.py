"""Static game data for Frickbear's 3 - Four Layers Down (game v2.2.4).

Everything here was read from the decompiled v2.2.4 code. Game ids (guard 0-20, shop 0-12,
animatronic 0-90) are the game's own, so the client can pass them straight to the patch.
"""
from .animatronic_table import ANIMATRONICS

GAME_NAME = "Frickbear's 3 - 4 Layers Down"

ITEM_BASE = 6_440_000
LOCATION_BASE = 6_440_000

DIFFICULTIES = ["Easy", "Normal", "Hard", "Lunatic", "Nightmare"]

# global.GuardNames order (generate_custom_guards). 0-2 are unlocked in a vanilla save.
GUARDS = [
    "Jeremy", "Mike", "Vanessa", "Fritz", "Michael", "Vannabelle", "Clark Fixy",
    "Fredsweeper Frank", "The Boss", "Billy", "Henry", "William", "Edwin", "Fiona",
    "Elizabeth", "Cassie", "Hudson", "Mary", "Strings", "Sally", "Old Man Consequences",
]
VANILLA_STARTING_GUARDS = [0, 1, 2]
OMC = 20

# Unlock condition per guard (get_guard_unlock_description), for location names / docs. 8, 11 and 17 are the patched
# game's: wider than vanilla's.
GUARD_UNLOCK_CONDITIONS = {
    3: "Beat a run",
    4: "Beat a run on Hard or higher, or as 10 different guards",
    5: "Sticker on 40+ animatronics",
    6: "Buy Clark a drink at Tipsy Bird's bar",
    7: "Beat one of Carnie's ++ minigames, or clear Fredsweeper 3 times in one round",
    8: "Win a run with $100+, or finish a night with 150+ tokens",
    9: "Beat a run with the Dead Ringer upgrade",
    10: "Sticker on all 91 animatronics",
    11: "Beat a run on Hard+ without losing a life, or win any night mid-jumpscare",
    12: "Beat a run with The Mimic salvaged",
    13: "Meet every shopkeeper",
    14: "Survive one of Eleanor's + challenges",
    15: "Beat a run with 5+ Mask animatronics salvaged",
    16: "Beat a run as Jeremy, Mike, Vanessa and Fritz",
    17: "Lose a run after winning it",
    18: "Finish a run with 5+ Turnaround animatronics salvaged",
    19: "Unlock every minigame",
    20: "Win a run with every other guard",
}

# Shop ids from oEndless_ShopPickerRoom (13 = Angel, final night only, never locked).
SHOPKEEPERS = [
    "Rockstar Freddy",       # 0  upgrades
    "Rockstar Bonnie",       # 1  minigame cartridges
    "Rockstar Chica",        # 2  Ultra consumables
    "Rockstar Foxy",         # 3  chests, rounds 4/7/13 only
    "Nurse Dollie",          # 4  heals, only after losing a life, never in Party mode
    "Browboy",               # 5  pay to remove a salvaged animatronic
    "The Bobbiedots",        # 6  regimens
    "Carnie",                # 7  minigame challenges (+ / ++)
    "Eleanor",               # 8  challenges for rewards
    "Morse the Mole",        # 9  skip / repeat rounds
    "FazEnt Representative", # 10
    "Tipsy Bird",            # 11 bar, Party mode only
    "El Chip",               # 12 trades upgrades
]
ROCKSTAR_FREDDY, ROCKSTAR_BONNIE, ROCKSTAR_CHICA, ROCKSTAR_FOXY, NURSE_DOLLIE, BROWBOY, BOBBIEDOTS, \
    CARNIE, ELEANOR, MORSE, FAZENT, TIPSY_BIRD, EL_CHIP = range(13)

MARIONETTE = 16   # salvaged at the start of every run; never an item
THE_MIMIC = 73
ANIMATRONIC_NAMES = {aid: name for aid, name, _tags, _value, _leth in ANIMATRONICS}
ANIMATRONIC_TAGS = {aid: tags for aid, _name, tags, _value, _leth in ANIMATRONICS}
MASK_ANIMATRONICS = [aid for aid, tags in ANIMATRONIC_TAGS.items() if "Mask" in tags]
TURNAROUND_ANIMATRONICS = [aid for aid, tags in ANIMATRONIC_TAGS.items() if "Turnaround" in tags]

# Office tools. global.Tools in oCamera: Camera, Doors[left, right], Fan, Mask, Flashlight, AudioLure[2];
# the monitor tabs are oCamButtonSpecial buttons (global.MonitorSystem).
# Turning Around = Shift: one input check in oCamera Step, toggles global.TurnedAround.
# New controls go at the END of this list: item ids are 500 + index.
CONTROLS = [
    "Cameras Tab", "Vents Tab", "Shop Tab", "Games Tab",
    "Left Door", "Right Door", "Doors",
    "Fan", "Mask", "Flashlight", "Audio Lure", "Heater", "Controlled Shock",
    "Turning Around",
]
# Cameras Tab: Marionette's music box is reset from cam 6, which only exists on the Cameras tab (not with Randomize
# Marionette: then a replacement starts every run instead of her, and the Cameras Tab can be locked too).
# Fan: without it the office overheats and no night can be won.
ALWAYS_STARTING_CONTROLS = ["Cameras Tab", "Fan"]
# Controlled Shock is never an item (it comes with the cameras); kept in CONTROLS for the item ids.
RETIRED_CONTROLS = {"Controlled Shock"}

# global.CamName in oCameraUI. Cam 6 (Entrance) holds Marionette's Reset Music, so it is never an item, except with
# Randomize Marionette + Randomize Room Cameras (CAM6_ITEM). Items are named by number ("Cam 3"): that's what players know
# them by.
ROOM_CAMERAS = {1: "Showroom", 2: "Dining Area", 3: "Pirate's Cove", 4: "Staff Hallway", 5: "Restroom Hallway",
                6: "Entrance", 7: "Arcade", 8: "Parts & Service"}
ALWAYS_UNLOCKED_CAM = 6
CAMERA_ITEMS = {cam: f"Cam {cam}" for cam in ROOM_CAMERAS if cam != ALWAYS_UNLOCKED_CAM}
CAM6_ITEM = "Cam 6"
ALL_CAM_NAMES = [f"Cam {cam}" for cam in ROOM_CAMERAS]

# Golden Fredsweeper (minigame 7): no cartridge; vanilla unlocks it (Extras) with the all-minigames trophy. An item in
# every seed, plus an optional check for beating it once.
GOLDEN_FREDSWEEPER = "Golden Fredsweeper"

# The 15 cartridge minigames (get_minigame_data), by minigame id = cartridge id. Golden Fredsweeper (7) isn't one.
MINIGAMES = {0: "Fredsweeper", 1: "Air Adventure", 2: "Chomping With Chica", 3: "Puppet Patrol", 4: "Hare Pairs",
             5: "Pirate Plunder", 6: "Circus Sorter", 8: "Mangle Tangle Mania", 9: "Cupcake Clicker",
             10: "Scott's Slots", 11: "Tipsy Tapper", 12: "Midnight Motorist", 13: "DoofPix", 14: "Trash Stacker",
             15: "Endo Chase"}
SALLY = 19   # her Games tab picks from every minigame, whichever cartridges you have (randomize_minigames)

# Minigame Score Checks: "Get an All-Time Hi-Score of ___", 3 targets per game. The All-Time Hi-Score
# is the game's own (global.HiScoresOverall: Extras menu, Statistics), kept in the seed's save, and goes up wherever
# the game is played. Fredsweeper and Hare Pairs are times in seconds (lower is better). Sent to the game in slot
# data, so changing a number here only needs a new seed, not a new game patch.
# Base-game references for the numbers: Carnie (get_carnie_scores), the arcade cabinet (get_cabinet_scores), Toy
# Freddy at AI 20 (get_toyfreddy_scores).
MINIGAME_TARGETS = {
    0: (45, 30, 15),          # Fredsweeper (secs): Carnie's 45 / 30 / 15
    4: (60, 45, 30),          # Hare Pairs (secs): Carnie's 60 / 45 / 30
    1: (10, 20, 30),          # Air Adventure: Carnie's
    2: (40, 80, 120),         # Chomping With Chica: Carnie's
    6: (40, 80, 120),         # Circus Sorter: Carnie's
    5: (20, 40, 75),          # Pirate Plunder: Carnie 20 / 35 / 50 had a 45 s limit
    8: (15, 30, 45),          # Mangle Tangle Mania: Carnie 15 / 25 / 30 had a 70-90 s limit
    11: (25, 75, 150),        # Tipsy Tapper: Carnie 10 / 30 / 75 had a 30-90 s limit; cabinet 25 / 75
    14: (250, 1000, 2500),    # Trash Stacker: Carnie 100 / 300 / 600 in 60 s; cabinet 250 / 1000
    15: (250, 750, 1500),     # Endo Chase: Carnie 250 / 500 / 1000 in 120 s; cabinet 200 / 750
    3: (50, 100, 200),        # Puppet Patrol (grows the longer you play): Carnie's best is 45 in 45 s
    9: (100, 250, 500),       # Cupcake Clicker (grows): about 3.6 clicks a second before the meter fills
    10: (100, 250, 500),      # Scott's Slots (grows): tokens won; Carnie's best is 20 in 5 s
    12: (50, 100, 200),       # Midnight Motorist (grows): Carnie's best is 30 in 30 s
    13: (5, 40, 60),          # DoofPix: Carnie's (60 = no mistakes, -10 each, 5 = any finish)
}

# Party mode (vanilla): 5 guards unlocked. Daily Challenge (10 guards) is disabled by the patch.
PARTY_MODE_GUARDS = 5

# Item ids are 700 + index (filler) and 800 + index (traps): only ever add at the END.
FILLER = [
    "Power +10%", "Power +25%", "Full Power",
    "1 Token", "5 Tokens", "10 Tokens", "25 Tokens", "50 Tokens",
    "$0.10", "$1.00", "$5.00", "$10.00", "$25.00", "$50.00",
    "Random Ultra Item", "Full Heal",
]
TRAPS = [
    "Summon Trap", "Power Drain Trap", "Heat Trap", "Jumpscare Trap",
    "Fake Audio Cues Trap", "Disable Tool Trap", "Rodney Trap",
]
# Rockstar Foxy's chests (his shop stock ids 0-2)
FOXY_CHEST_NAMES = {0: "Swashbuckler's Chest", 1: "First Mate's Chest", 2: "Captain's Chest"}

# The in-night token shop (Shop Tab, oCameraUI Create), by its own button text (the King's Prize location is
# "King's Prize Wheel Spin", so the item can keep its name). Item ids are 1000 + index: add at the END.
NIGHT_SHOP_ITEMS = [
    "Mimic Ball", "Rewind Clock", "Battery Pack", "Snowcone", "Golden Cupcake", "AR Mask", "Laser Doors", "Beartrap",
    "Deathcoin", "Distortion Clock", "Pickles", "King's Prize",
]
KINGS_PRIZE_ITEM = "King's Prize"
