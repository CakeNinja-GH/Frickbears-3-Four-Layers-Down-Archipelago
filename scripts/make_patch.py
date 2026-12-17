"""Makes the client's game patches: for every game version in vanilla/ (vanilla/<version>.win, that version's own
data.win), a bsdiff4 of it -> its Archipelago data.win (build/patched/<version>.win, built by build_game.ps1).

    python -I scripts/make_patch.py

Writes apworld/frickbears3_4ld/data/fb3_ap_<version>.bsdiff4 for each version, and data/patch_info.json: the versions
(oldest first), each with its patch file and the sha256 of its vanilla and patched data.win. Nothing of the game itself
goes in the apworld: a patch only works on the player's own copy of that version.
"""
import hashlib
import json
import re
import sys
from pathlib import Path

AP = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(AP / "tools" / "pylib"))   # bsdiff4 (pip install --target tools/pylib bsdiff4)
import bsdiff4  # noqa: E402


def version_key(version: str) -> tuple:
    return tuple(int(n) for n in re.findall(r"\d+", version))


out = AP / "apworld" / "frickbears3_4ld" / "data"
out.mkdir(exist_ok=True)
for old in out.glob("fb3_ap*.bsdiff4"):
    old.unlink()
versions = []
for vanilla_file in sorted((AP / "vanilla").glob("*.win"), key=lambda p: version_key(p.stem)):
    version = vanilla_file.stem
    vanilla = vanilla_file.read_bytes()
    patched = (AP / "build" / "patched" / f"{version}.win").read_bytes()
    patch = bsdiff4.diff(vanilla, patched)
    assert bsdiff4.patch(vanilla, patch) == patched, f"{version}: patch does not round-trip"
    name = f"fb3_ap_{version}.bsdiff4"
    (out / name).write_bytes(patch)
    versions.append({
        "game_version": version,
        "patch": name,
        "vanilla_sha256": hashlib.sha256(vanilla).hexdigest(),
        "patched_sha256": hashlib.sha256(patched).hexdigest(),
    })
    print(f"{version}: patch {len(patch):,} bytes")
if not versions:
    sys.exit("no vanilla/<version>.win")
(out / "patch_info.json").write_text(json.dumps({"versions": versions}, indent=2) + "\n", encoding="utf-8")
print(f"-> {out}")
