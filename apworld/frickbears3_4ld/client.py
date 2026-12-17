"""Frickbear's 3 - 4 Layers Down client.

Bridges the Archipelago server and the patched game through two JSON files in the game's save folder
(%LOCALAPPDATA%\\Frickbears3\\ap):
  ap_in.json   written here: seed, slot data, every received item, the server's checked locations
  ap_out.json  written by the game: every location it has checked, and the goal flag
The game polls ap_in.json twice a second; this client polls ap_out.json twice a second.

The patched game: /patch copies the player's own Frickbear's 3 folder into Archipelago's folder and applies the patch
for that game version to its data.win (data/patch_info.json lists the versions and their patch files; nothing of the
game ships with the apworld). /play starts that copy.
"""
import asyncio
import hashlib
import json
import os
import pkgutil
import shutil
import subprocess
import time
from typing import Any, Optional

import Utils
from CommonClient import ClientCommandProcessor, CommonContext, get_base_parser, gui_enabled, logger, server_loop
from MultiServer import mark_raw
from NetUtils import ClientStatus, NetworkItem

from .data import GAME_NAME, LOCATION_BASE

BRIDGE_DIR = os.path.join(os.environ.get("LOCALAPPDATA", os.path.expanduser("~")), "Frickbears3", "ap")
IN_FILE = os.path.join(BRIDGE_DIR, "ap_in.json")
OUT_FILE = os.path.join(BRIDGE_DIR, "ap_out.json")
GAME_EXE = "Frickbears3.exe"



# ---------------------------------------------------------------------- picker requirements
def current_animatronic_requirements(slot_data: dict) -> Optional[dict]:
    """What each animatronic needs before the picker offers it, from THIS apworld's table (rules.py) and the seed's
    own settings, instead of the copy baked into the seed. So a fix to the table reaches seeds already being played.
    None (keep the seed's copy) if the slot data doesn't have the settings it needs."""
    if "locked_controls" not in slot_data or "split_doors" not in slot_data:
        return None
    try:
        from types import SimpleNamespace
        from .rules import animatronic_requirements
        world = SimpleNamespace(
            options=SimpleNamespace(split_doors=bool(slot_data["split_doors"]),
                                    randomize_room_cameras=bool(slot_data.get("randomize_room_cameras", False))),
            locked_controls=list(slot_data["locked_controls"]),
            auto_tabs=dict(slot_data.get("auto_tabs", {})),
            cam6_item=bool(slot_data.get("cam6_item", False)),
            vent_tools_with_tab=bool(slot_data.get("vent_tools_with_tab", False)))
        return animatronic_requirements(world)
    except Exception as e:  # never stop the client over this
        logger.warning(f"Using the seed's own animatronic requirements ({e}).")
        return None


# ---------------------------------------------------------------------- patched game
def patched_game_dir() -> str:
    return os.path.join(Utils.user_path(), "frickbears3_4ld", "game")


def _sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def _patch_versions() -> list[dict]:
    """The game versions there's a patch for, oldest first: game_version, patch (its file in data/), vanilla_sha256,
    patched_sha256."""
    return json.loads(pkgutil.get_data(__package__, "data/patch_info.json").decode("utf-8"))["versions"]


def supported_versions() -> str:
    """The game versions there's a patch for, as they're named in the client's text: "v2.2.4" (two: "v2.2.4 or v2.2.5")."""
    names = ["v" + v["game_version"] for v in _patch_versions()]
    return names[0] if len(names) == 1 else ", ".join(names[:-1]) + " or " + names[-1]


def patched_game_ready() -> bool:
    data_win = os.path.join(patched_game_dir(), "data.win")
    if not os.path.isfile(data_win):
        return False
    return _sha256(data_win) in {v["patched_sha256"] for v in _patch_versions()}


def make_patched_game(source: str) -> str:
    """Copies the game folder `source` and patches the copy's data.win with the patch for its game version. Returns the
    copy's folder."""
    import bsdiff4
    src_win = os.path.join(source, "data.win")
    if not os.path.isfile(src_win) or not os.path.isfile(os.path.join(source, GAME_EXE)):
        raise ValueError("That folder doesn't have Frickbear's 3 in it.")
    src_hash = _sha256(src_win)
    info = next((v for v in _patch_versions() if v["vanilla_sha256"] == src_hash), None)
    if info is None:
        raise ValueError(f"That folder doesn't have Frickbear's 3 {supported_versions()} in it.")
    target = patched_game_dir()
    if os.path.abspath(target) == os.path.abspath(source):
        raise ValueError("That folder is already a patched copy.")
    if os.path.isdir(target):
        shutil.rmtree(target)
    shutil.copytree(source, target, ignore=shutil.ignore_patterns("data.win"))
    with open(src_win, "rb") as f:
        vanilla = f.read()
    patched = bsdiff4.patch(vanilla, pkgutil.get_data(__package__, "data/" + info["patch"]))
    if hashlib.sha256(patched).hexdigest() != info["patched_sha256"]:
        raise ValueError("Patching failed (the result doesn't match).")
    with open(os.path.join(target, "data.win"), "wb") as f:
        f.write(patched)
    with open(_source_file(), "w", encoding="utf-8") as f:
        f.write(os.path.abspath(source))
    return target


# Custom skins: the game reads them from the skins folder next
# to its own exe, so the patched copy only had the ones there when /patch ran. /play copies new and changed skin
# files over from the folder /patch was made from. Nothing is deleted, and that folder is only read. (Custom guards,
# the addons folder, aren't supported in Archipelago.)
def _source_file() -> str:
    return os.path.join(Utils.user_path(), "frickbears3_4ld", "source.txt")


def sync_skins() -> int:
    """Copies new or changed files from <the /patch folder>\\skins into the patched copy. Returns how many skins
    (folders right under skins\\) had anything copied."""
    try:
        with open(_source_file(), encoding="utf-8") as f:
            source = f.read().strip()
    except OSError:
        return 0
    src = os.path.join(source, "skins")
    dst = os.path.join(patched_game_dir(), "skins")
    if not source or not os.path.isdir(src) or os.path.abspath(src) == os.path.abspath(dst):
        return 0
    skins: set[str] = set()
    for root, _dirs, files in os.walk(src):
        rel = os.path.relpath(root, src)
        out = os.path.join(dst, rel) if rel != "." else dst
        for name in files:
            a, b = os.path.join(root, name), os.path.join(out, name)
            if os.path.isfile(b):
                sa, sb = os.stat(a), os.stat(b)
                if sa.st_size == sb.st_size and int(sa.st_mtime) <= int(sb.st_mtime):
                    continue
            os.makedirs(out, exist_ok=True)
            shutil.copy2(a, b)
            skins.add(rel.split(os.sep)[0] if rel != "." else name)
    return len(skins)


class FB3CommandProcessor(ClientCommandProcessor):
    def _cmd_bridge(self) -> bool:
        """Show where the game bridge files are kept and what the game last reported."""
        ctx: FB3Context = self.ctx  # type: ignore
        logger.info(f"Bridge folder: {BRIDGE_DIR}")
        logger.info(f"Game has reported {len(ctx.game_checks)} checks; goal={'yes' if ctx.game_goal else 'no'}")
        return True

    @mark_raw
    def _cmd_patch(self, folder: str = "") -> bool:
        """Make the patched copy of the game from your Frickbear's 3 folder."""
        folder = folder.strip().strip('"')
        if not folder:
            folder = Utils.open_directory(f"Frickbear's 3 {supported_versions()} folder") or ""
        if not folder:
            return False
        logger.info(f"Patching a copy of {folder} ...")

        async def run() -> None:
            try:
                target = await asyncio.to_thread(make_patched_game, folder)
                logger.info(f"Patched game ready: {target}. Type /play to start it.")
            except (OSError, ValueError) as e:
                logger.error(str(e))
        asyncio.create_task(run())
        return True

    def _cmd_play(self) -> bool:
        """Start the patched game."""
        if not patched_game_ready():
            logger.info("No patched game yet: type /patch first.")
            return False
        try:
            n = sync_skins()
            if n:
                logger.info(f"Copied {n} skins from your game folder.")
        except OSError as e:   # never stop the game from starting over this
            logger.warning(f"Couldn't copy your skins ({e}).")
        subprocess.Popen([os.path.join(patched_game_dir(), GAME_EXE)], cwd=patched_game_dir())
        return True


# /help shows /patch's docstring: name the game versions there's a patch for in it
try:
    FB3CommandProcessor._cmd_patch.__doc__ = (
        f"Make the patched copy of the game from your Frickbear's 3 {supported_versions()} folder.")
except Exception:  # never stop the client over this (the docstring then has no version)
    pass


class FB3Context(CommonContext):
    game = GAME_NAME
    items_handling = 0b111       # every item, including our own and starting inventory
    want_slot_data = True
    command_processor = FB3CommandProcessor

    def __init__(self, server_address: Optional[str], password: Optional[str]) -> None:
        super().__init__(server_address, password)
        self.slot_data: dict[str, Any] = {}
        self.game_checks: set[int] = set()
        self.game_goal = False
        self.dirty = True
        self.beat = 0
        self.room_seed = ""
        self.deathlinks: list[dict[str, Any]] = []   # received; the game keeps the last id it applied
        self.deaths_seen: Optional[int] = None      # game's death counter when we first read it
        self.scouts: dict[str, list] = {}            # shop / King's Prize location -> [item, owner, flags]
        self.release_seen = False                    # the server said this slot released (PrintJSON "Release")
        os.makedirs(BRIDGE_DIR, exist_ok=True)

    @property
    def seed_key(self) -> str:
        return f"{self.room_seed}_{self.slot}" if self.slot is not None and self.room_seed else ""

    async def server_auth(self, password_requested: bool = False) -> None:
        if password_requested and not self.password:
            await super().server_auth(password_requested)
        await self.get_username()
        await self.send_connect()

    def on_package(self, cmd: str, args: dict) -> None:
        if cmd == "RoomInfo":
            self.room_seed = str(args.get("seed_name") or "")
            logger.info(f"Seed: {self.room_seed}")
        if cmd == "Connected":
            self.slot_data = args.get("slot_data", {}) or {}
            reqs = current_animatronic_requirements(self.slot_data)
            if reqs is not None:
                self.slot_data["animatronic_requirements"] = reqs
            self.game_checks = set()
            self.game_goal = False
            self.release_seen = False
            if self.slot_data.get("death_link"):
                asyncio.create_task(self.update_death_link(True))
            # what every check holds (no hints are made): the shops and the King's Prize show "Player's Item", and
            # Out of Animatronics Win counts your own animatronic behind a check you just made before it arrives
            all_locs = set(args.get("missing_locations", [])) | set(args.get("checked_locations", []))
            if all_locs:
                asyncio.create_task(self.send_msgs([{"cmd": "LocationScouts", "locations": sorted(all_locs),
                                                     "create_as_hint": 0}]))
            logger.info("Connected. Start the 4 Layers Down in the patched game.")
            if not patched_game_ready():
                logger.info("No patched game yet: type /patch first.")
        if cmd == "LocationInfo":
            for raw in args.get("locations", []):
                net_item = NetworkItem(*raw)
                name = self.item_names.lookup_in_slot(net_item.item, net_item.player)
                owner = self.player_names.get(net_item.player, "")
                # + the item id and whether it's one of YOUR items: the game shows its own icon for those. Another
                # player's Frickbear's 3 item keeps the Archipelago icon.
                ours = net_item.player == self.slot
                self.scouts[str(net_item.location)] = [name, owner, net_item.flags, net_item.item, ours]
            self.dirty = True
        if cmd in ("Connected", "ReceivedItems", "RoomUpdate"):
            self.dirty = True

    def on_print_json(self, args: dict) -> None:
        super().on_print_json(args)
        # your release (by hand or on goal): the game stops popping up a notification per item
        if args.get("type") == "Release" and args.get("slot") == self.slot and args.get("team") == self.team:
            self.release_seen = True
            self.dirty = True

    @property
    def released(self) -> bool:
        # also true when every location of yours is checked (a release while this client was offline)
        return self.release_seen or (self.slot is not None and bool(self.checked_locations)
                                     and not self.missing_locations)

    def on_deathlink(self, data: dict[str, Any]) -> None:
        super().on_deathlink(data)
        # queued by the game until your next night (also when the game is closed right now)
        self.deathlinks.append({"n": int(time.time() * 1000), "source": str(data.get("source", "")),
                                "cause": str(data.get("cause", "") or "")})
        self.deathlinks = self.deathlinks[-20:]
        self.dirty = True

    async def disconnect(self, allow_autoreconnect: bool = False) -> None:
        await super().disconnect(allow_autoreconnect)
        self.dirty = True

    # ------------------------------------------------------------------ bridge
    def bridge_state(self) -> dict[str, Any]:
        connected = self.slot is not None and self.server is not None
        items = []
        if self.slot is not None:
            for net_item in self.items_received:
                name = self.item_names.lookup_in_slot(net_item.item, self.slot)
                own = net_item.player in (0, self.slot)   # 0 = starting inventory ("Archipelago")
                sender = "" if own else self.player_names.get(net_item.player, "")
                items.append([net_item.item, name, sender])
        return {
            "v": 1,
            "beat": self.beat,
            "connected": bool(connected),
            "seed": self.room_seed if self.slot is not None else "",
            "slot": self.auth or "",
            "slot_num": self.slot or 0,
            "team": self.team or 0,
            "slot_data": self.slot_data,
            "items": items,
            "checked": sorted(self.checked_locations),
            "released": self.released,
            "deathlinks": self.deathlinks,
            "scouts": self.scouts,
        }

    def write_bridge(self) -> None:
        data = json.dumps(self.bridge_state(), separators=(",", ":")).encode("utf-8") + b"\0"
        tmp = IN_FILE + ".tmp"
        with open(tmp, "wb") as f:
            f.write(data)
        os.replace(tmp, IN_FILE)

    def read_game(self) -> Optional[dict]:
        try:
            with open(OUT_FILE, "rb") as f:
                raw = f.read().rstrip(b"\0")
            return json.loads(raw.decode("utf-8"))
        except (OSError, ValueError):
            return None

    async def bridge_tick(self) -> None:
        self.beat += 1
        if self.dirty or self.beat % 4 == 0:   # heartbeat every 2 s so the game knows we're alive
            self.dirty = False
            self.write_bridge()
        if not self.seed_key:
            return
        out = self.read_game()
        if not out or out.get("key") != self.seed_key:
            return
        checks = {int(c) for c in out.get("checks", [])}
        new = checks - self.game_checks
        if new:
            self.game_checks |= new
            todo = [c for c in new if c in self.missing_locations]
            if todo:
                await self.check_locations(todo)
                logger.info(f"Sent {len(todo)} check(s) from the game.")
        deaths = int(out.get("deaths", 0) or 0)
        if self.deaths_seen is None:
            self.deaths_seen = deaths
        elif deaths > self.deaths_seen:
            self.deaths_seen = deaths
            if "DeathLink" in self.tags:
                await self.send_death(f"{self.auth} was jumpscared.")
                logger.info("Deathlink sent.")
        if out.get("goal") and not self.game_goal and not self.finished_game:
            self.game_goal = True
            await self.send_msgs([{"cmd": "StatusUpdate", "status": ClientStatus.CLIENT_GOAL}])
            self.finished_game = True
            logger.info("Goal complete!")

    def make_gui(self):
        ui = super().make_gui()
        ui.base_title = "Frickbear's 3 4LD Client"
        return ui


async def bridge_loop(ctx: FB3Context) -> None:
    while not ctx.exit_event.is_set():
        try:
            await ctx.bridge_tick()
        except Exception as e:   # never let the bridge kill the client
            logger.exception(f"Bridge error: {e}")
        await asyncio.sleep(0.5)


async def main(args, name: Optional[str] = None) -> None:
    ctx = FB3Context(args.connect, args.password)
    if name:
        ctx.auth = name   # slot name from the archipelago:// URL; otherwise the client asks for it
    ctx.server_task = asyncio.create_task(server_loop(ctx), name="server loop")
    # get_base_parser only adds --nogui when there is a console (sys.stdin), so the windowed Launcher has no args.nogui
    if gui_enabled and not getattr(args, "nogui", False):
        ctx.run_gui()
    ctx.run_cli()
    bridge = asyncio.create_task(bridge_loop(ctx), name="FB3 bridge")
    await ctx.exit_event.wait()
    ctx.server_address = None
    await ctx.shutdown()
    bridge.cancel()


def launch(*launch_args: str) -> None:
    import colorama
    parser = get_base_parser(description="Frickbear's 3 - 4 Layers Down client")
    parser.add_argument("url", default="", type=str, nargs="?", help="archipelago://name:pass@host:port")
    args = parser.parse_args(launch_args)
    name = None
    if args.url:
        from urllib.parse import unquote, urlparse
        url = urlparse(args.url)
        args.connect = url.netloc.split("@")[-1]
        if url.username:
            name = unquote(url.username)
        if url.password:
            args.password = unquote(url.password)
    Utils.init_logging("FB3Client", exception_logger="Client")
    colorama.just_fix_windows_console()
    asyncio.run(main(args, name))
    colorama.deinit()
