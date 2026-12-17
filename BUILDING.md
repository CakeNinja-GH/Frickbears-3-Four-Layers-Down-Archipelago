# Building from source (written by the AI that also wrote all the code)

You need:
- Five Nights at Frickbear's 3 v2.2.4 (and any other version you want to support)
- UndertaleModTool's command-line version (UndertaleModCli, 0.9.x)
- Python 3 with bsdiff4 (`pip install --target tools/pylib bsdiff4`)
- Archipelago 0.6.7 or newer, to try the result

Steps (PowerShell, from this folder):
1. Copy each version's `data.win` to `vanilla\<version>.win` (e.g. `vanilla\2.2.4.win`).
2. `.\build_game.ps1 -Cli <path to UndertaleModCli.exe>` builds the patched `data.win` of every version into
   `build\patched\` and writes one patch per version into `apworld\frickbears3_4ld\data`. To run a build yourself, put
   a copy of the game in `game\` with its own `data.win` also saved as `game\data.win.VANILLA`: the build of that
   version then goes to `game\data.win`.
3. `.\build_apworld.ps1` packs `build\frickbears3_4ld.apworld` (`-Install` also copies it into Archipelago's
   `custom_worlds` folder).

A new game version: put its `data.win` in `vanilla\` and build. The patch script stops with an error if any of the
game's own code it edits has changed; otherwise compare the new version's code with the last one's before shipping.

What's where:
- `apworld\frickbears3_4ld`: the Archipelago world (options, items, locations, logic in `rules.py`) and the client.
- `gml`: the game side. `scripts\ap_patch.csx` compiles it into a new persistent object (`oAP`) and edits three of the
  game's own code entries; nothing else of the game's code is recompiled.
- `art`: the sprites the patch puts into the game.
- `scripts`: the patch script and small helpers (`extract_stock.py` regenerates `stock_data.py` from the decompiled game
  code).
