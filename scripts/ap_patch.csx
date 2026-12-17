// =====================================================================
//  Frickbear's 3 -- Archipelago patch for Four Layers Down (applied to each supported version's own data.win)
//
//  Adds ONE new object (oAP, persistent) and ONE new event on oSuperGameManager (Room Start) that
//  spawns it, and renames the save suffix string "_v2-0-0" -> "_ap_lobby" so this build can never
//  touch the player's real save files. Three guard unlock texts are reworded (The Boss's, William's, Mary's).
//  Three existing code entries are edited (the difficulty picker's Draw, the Games tab's Draw End, calc_price's
//  script: see below); nothing else of the game's own code is recompiled.
//  Run by build_game.ps1, which sets FB3AP_ROOT (the project folder: gml\ and art\ are read from there).
// =====================================================================
using System;
using System.IO;
using System.Linq;
using UndertaleModLib;
using UndertaleModLib.Models;
using UndertaleModLib.Compiler;

string apRoot = Environment.GetEnvironmentVariable("FB3AP_ROOT");
if (string.IsNullOrEmpty(apRoot)) throw new Exception("FB3AP_ROOT isn't set: run build_game.ps1");
string gmlDir = Path.Combine(apRoot, "gml");
string Src(string f) => File.ReadAllText(Path.Combine(gmlDir, f));

if (Data.GameObjects.ByName("oAP") != null) throw new Exception("oAP already exists -- patch a clean data.win.");

// --- save isolation: the only use of this string is global.CurrentVersion (SaveData script) ---
var ver = Data.Strings.Where(s => s.Content == "_v2-0-0").ToList();
if (ver.Count != 1) throw new Exception($"expected exactly one \"_v2-0-0\" string, found {ver.Count}");
ver[0].Content = "_ap_lobby";
Console.WriteLine("Save suffix: _v2-0-0 -> _ap_lobby");

// --- guard unlock texts (get_guard_unlock_description) for the conditions oAP widens ---
// The Boss: a won run with $100 saved up counts (oAP ap_on_results), not only the Angel's Sanctum; his whole text is
// replaced. William: a night won mid-jumpscare counts on any round (oAP night-clear hook), not round 10 only.
// Mary: a run lost after it was won counts (oAP ap_on_game_over).
var unlockTexts = new (string from, string to)[]
{
    ("Enter the Angel's Sanctum with $100 or more saved up... OR finish a night with 150 or more tokens saved up.",
     "Win a run with $100 or more, or finish a night with 150 or more tokens."),
    ("beat round 10 while in the middle of a jumpscare", "beat any round while in the middle of a jumpscare"),
    ("Lose a run on round 10 or later.", "Lose a run after winning the run."),
};
foreach (var (from, to) in unlockTexts)
{
    var hits = Data.Strings.Where(s => s.Content != null && s.Content.Contains(from)).ToList();
    if (hits.Count != 1) throw new Exception($"expected exactly one string with \"{from}\", found {hits.Count}");
    hits[0].Content = hits[0].Content.Replace(from, to);
    Console.WriteLine("Unlock text: " + hits[0].Content);
}

var ap = new UndertaleGameObject();
ap.Name = Data.Strings.MakeString("oAP");
ap.Persistent = true;
ap.Visible = true;
Data.GameObjects.Add(ap);

var mgr = Data.GameObjects.ByName("oSuperGameManager");
if (mgr == null) throw new Exception("oSuperGameManager missing");
if (mgr.Events[(int)EventType.Other].Any(e => e.EventSubtype == (uint)EventSubtypeOther.RoomStart))
    throw new Exception("oSuperGameManager already has Room Start -- aborting.");

var cCreate = ap.EventHandlerFor(EventType.Create, Data);
var cBegin  = ap.EventHandlerFor(EventType.Step, EventSubtypeStep.BeginStep, Data);
var cEnd    = ap.EventHandlerFor(EventType.Step, EventSubtypeStep.EndStep, Data);
var cGui    = ap.EventHandlerFor(EventType.Draw, EventSubtypeDraw.DrawGUIEnd, Data);
var cDrawB  = ap.EventHandlerFor(EventType.Draw, EventSubtypeDraw.DrawBegin, Data);
var cDrawE  = ap.EventHandlerFor(EventType.Draw, EventSubtypeDraw.DrawEnd, Data);
var cHook   = mgr.EventHandlerFor(EventType.Other, EventSubtypeOther.RoomStart, Data);

// The Create event = ap_create.gml + ap_shop.gml + ap_traps.gml, with the PNGs from art\ put in as base64.
string artDir = Path.Combine(apRoot, "art");
string createSrc = Src("ap_create.gml") + "\n" + Src("ap_shop.gml") + "\n" + Src("ap_traps.gml");
// The AP item icon, and its coloured version for the King's Prize wheel (which is in full colour).
createSrc = createSrc.Replace("@@AP_ITEM_32@@", Convert.ToBase64String(File.ReadAllBytes(Path.Combine(artDir, "ap_item_32_V2_NoShade.png"))));
createSrc = createSrc.Replace("@@AP_ITEM_32C@@", Convert.ToBase64String(File.ReadAllBytes(Path.Combine(artDir, "ap_item_32_V2_Colored_NoShade.png"))));
// the FazEnt Rep's 48x48 AP tile (missing = the 32x32 icon there)
string icon48 = Path.Combine(artDir, "ap_item_48.png");
createSrc = createSrc.Replace("@@AP_ITEM_48@@", File.Exists(icon48) ? Convert.ToBase64String(File.ReadAllBytes(icon48)) : "");
Console.WriteLine($"FazEnt AP tile: {(File.Exists(icon48) ? "48x48 icon" : "the 32x32 icon (no art\\ap_item_48.png yet)")}");
// Rodney's friend: the recoloured frames in art\rodney_friend\ (missing = Rodney's own sprites are used)
foreach (var part in new[] { "head_0", "head_1", "head_2", "neck", "body" })
{
    string p = Path.Combine(artDir, "rodney_friend", part + ".png");
    string token = "@@RODNEY_" + part.ToUpperInvariant() + "@@";
    createSrc = createSrc.Replace(token, File.Exists(p) ? Convert.ToBase64String(File.ReadAllBytes(p)) : "");
    Console.WriteLine($"Rodney's friend {part}: {(File.Exists(p) ? "custom" : "Rodney's own")}");
}
Console.WriteLine($"AP icons embedded ({createSrc.Length} chars of Create code)");

var group = new CodeImportGroup(Data);
group.QueueReplace(cCreate, createSrc);
group.QueueReplace(cBegin, Src("ap_begin.gml"));
group.QueueReplace(cEnd, Src("ap_end.gml"));
group.QueueReplace(cGui, Src("ap_gui.gml"));
group.QueueReplace(cDrawB, Src("ap_draw_begin.gml"));
group.QueueReplace(cDrawE, Src("ap_draw_end.gml"));
group.QueueReplace(cHook, "if (!instance_exists(oAP)) { instance_create_depth(0, 0, -100001, oAP); }");

// Vanilla code entries this patch changes. The first: the difficulty picker's buttons. A difficulty you
// haven't unlocked says "Locked" instead of its name and can't be clicked (oAP.ap_difficulty_locked).
var ddCode = Data.Code.ByName("gml_Object_oEndless_DifficultyPicker_Draw_0");
if (ddCode == null) throw new Exception("difficulty picker Draw missing");
string dd = GetDecompiledText(ddCode);
var ddRx = new System.Text.RegularExpressions.Regex(
    @"draw_text\(ButtonX \+ 6 \+ 17, ButtonY \+ 1, Difficulties\[i\]\);\s*if \(clicked\(ButtonX, ButtonY, ButtonWidth, ButtonHeight\) && !Confirmed\)");
int ddHits = ddRx.Matches(dd).Count;
if (ddHits != 1) throw new Exception($"difficulty picker: expected 1 match, found {ddHits}");
dd = ddRx.Replace(dd,
    "var APLockedDiff = instance_exists(oAP) && oAP.ap_difficulty_locked(i);\n" +
    "        draw_text(ButtonX + 6 + 17, ButtonY + 1, APLockedDiff ? \"Locked\" : Difficulties[i]);\n" +
    "        if (!APLockedDiff && clicked(ButtonX, ButtonY, ButtonWidth, ButtonHeight) && !Confirmed)");
group.QueueReplace(ddCode, dd);
Console.WriteLine("Difficulty picker: locked buttons say Locked");

// The second (Minigame Score Checks): the Games tab's own "SCORE TO BEAT: " line, empty unless Toy
// Freddy or Eleanor's score challenge is on, shows the selected minigame's next Hi-Score target
// (oAP.ap_minigame_target_text; nothing when its checks are done or off).
var gtCode = Data.Code.ByName("gml_Object_oCameraUI_Draw_73");
if (gtCode == null) throw new Exception("camera UI Draw End missing");
string gt = GetDecompiledText(gtCode);
var gtRx = new System.Text.RegularExpressions.Regex(
    @"if \(EnemyScore != ""-""\)\s*\{\s*EnemyScore = ""SCORE TO BEAT: "" \+ string\(EnemyScore\);");
int gtHits = gtRx.Matches(gt).Count;
if (gtHits != 1) throw new Exception($"Games tab: expected 1 match, found {gtHits}");
gt = gtRx.Replace(gt, m =>
    "if (EnemyScore == \"-\" && SelectedMinigame > -1 && instance_exists(oMinigameParent) && instance_exists(oAP))\n" +
    "    {\n" +
    "        var APTarget = oAP.ap_minigame_target_text(SelectedMinigame, false);\n" +
    "        if (APTarget != \"\") EnemyScore = APTarget;\n" +
    "    }\n" +
    "    " + m.Value);
group.QueueReplace(gtCode, gt);
Console.WriteLine("Games tab: SCORE TO BEAT shows the next Hi-Score target");

// The third (Progressive Shop Discount): calc_price lets a guard ability (Clark Fixy's 0.8, and the
// 0.6 / 1.8 abilities) replace GuardParameters.shop_discount, which is where the AP discount sits. Those guards get
// both, added: their own multiplier minus the AP discount (global.APDiscountOff = 0.1 per copy, set by oAP; it doesn't
// exist outside Archipelago, so vanilla prices are unchanged).
var cpCode = Data.Code.ByName("gml_GlobalScript_SimpleScripts");
if (cpCode == null) throw new Exception("SimpleScripts missing");
string cp = GetDecompiledText(cpCode);
var cpRx = new System.Text.RegularExpressions.Regex(
    @"return round\(2 \* arg0 \* \(guard_ability\(UnknownEnum\.Value_12\) \? 1 : \(\(\(global\.Difficulty - 1\) \* 0\.25\) \+ 1\)\) \* GuardDiscount\) / 2;");
int cpHits = cpRx.Matches(cp).Count;
if (cpHits != 1) throw new Exception($"calc_price: expected 1 match, found {cpHits}");
cp = cpRx.Replace(cp, m =>
    "if ((guard_ability(6) || guard_ability(24) || guard_ability(25)) && variable_global_exists(\"APDiscountOff\"))\n" +
    "    {\n" +
    "        GuardDiscount = max(0, GuardDiscount - global.APDiscountOff);\n" +
    "    }\n" +
    "    " + m.Value);
group.QueueReplace(cpCode, cp);
Console.WriteLine("calc_price: guard discounts add the AP discount");

group.Import(true);

// Art: the shop picker's centre-wall sign without its "(OR HOLD SPACE TO SKIP)" plank, which isn't true here:
// art\shoppicker_wall_0.png (the same size as the sprite's frame 0). Without that file, the game's own sign stays.
string signPath = Path.Combine(artDir, "shoppicker_wall_0.png");
if (File.Exists(signPath))
{
    var wallSpr = Data.Sprites.ByName("sShopPicker_Wall");
    if (wallSpr == null || wallSpr.Textures.Count < 3) throw new Exception("sShopPicker_Wall missing");
    using (var signImg = new ImageMagick.MagickImage(signPath))
    {
        var tpi = wallSpr.Textures[0].Texture;
        if (signImg.Width != tpi.BoundingWidth || signImg.Height != tpi.BoundingHeight)
            throw new Exception($"shoppicker_wall_0.png is {signImg.Width}x{signImg.Height}, the sprite {tpi.BoundingWidth}x{tpi.BoundingHeight}");
        tpi.ReplaceTexture(signImg);
    }
    Console.WriteLine("Shop picker sign: art\\shoppicker_wall_0.png");
}
else Console.WriteLine("Shop picker sign: the game's own (no art\\shoppicker_wall_0.png yet)");

Console.WriteLine($"oAP events: {cCreate.Name.Content} {cBegin.Name.Content} {cEnd.Name.Content} {cGui.Name.Content}");
Console.WriteLine($"Hook: {cHook.Name.Content}");
Console.WriteLine("AP PATCH APPLIED");
