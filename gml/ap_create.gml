// =====================================================================
//  Frickbear's 3 - 4 Layers Down: Archipelago bridge  (object oAP, persistent)
//
//  Talks to the AP client through two JSON files in the save folder:
//    ap/ap_in.json   client -> game  (seed, slot data, received items, server-checked locations)
//    ap/ap_out.json  game -> client  (every location this save has checked, goal flag)
//  Each seed+slot gets its own save files (records_ap_<seed>_<slot>.wario etc.),
//  so the player's real save (records_v2-0-0.wario) is never written (its skin choices are read once: ap_skins_apply).
// =====================================================================
AP_BASE = 6440000;
AP_MARIONETTE = 16;
directory_create("ap");
APKey = "";
APPendingKey = "";
APSlotName = "";
APSlotData = undefined;
APConnected = false;
APInRaw = "";
APInPolled = false;
APSilentFrames = 0;
APPollTimer = 0;
APItemsLen = -1;
APItems = [];
APState = { checks: [], items_seen: 0, runs: [], guard_wins: array_create(21, -1), runs_won: 0, goal: false };
APCheckSet = {};
APServerChecked = {};
APOutDirty = true;
APOutTimer = 0;
RecvGuards = array_create(21, false);
RecvShops = array_create(13, false);
RecvAnims = array_create(91, false);
RecvNames = {};
// Difficultysanity: copies received per difficulty, so ownership can follow the difficulty (ap_apply_items,
// ap_rebuild_owned); filled in by ap_apply_items (each entry [5 difficulties, plain])
NameCount = {};
GuardCount = array_create(21, 0);
ShopCount = array_create(13, 0);
AnimCount = array_create(91, 0);
APOwnedTier = -2;
APRunStarting = false;
CondDone = array_create(21, false);
LastGuardVals = array_create(21, -1);
APBanner = "";
APBannerTimer = 0;

// ---------------------------------------------------------------- small helpers
ap_log = function(s)
{
    var f = file_text_open_append("ap/ap_log.txt");
    if (f != -1)
    {
        file_text_write_string(f, string(current_time) + " " + string(s));
        file_text_writeln(f);
        file_text_close(f);
    }
    show_debug_message("[AP] " + string(s));
}

ap_read_text = function(path)
{
    if (!file_exists(path)) return undefined;
    var b = buffer_load(path);
    if (b == -1) return undefined;
    var s = "";
    if (buffer_get_size(b) > 0)
    {
        buffer_seek(b, buffer_seek_start, 0);
        s = buffer_read(b, buffer_string);
    }
    buffer_delete(b);
    return s;
}

ap_write_text = function(path, s)
{
    var b = buffer_create(string_byte_length(s) + 1, buffer_fixed, 1);
    buffer_write(b, buffer_string, s);
    buffer_save(b, path);
    buffer_delete(b);
}

ap_sd = function(name, def)
{
    if (!is_struct(APSlotData)) return def;
    if (!variable_struct_exists(APSlotData, name)) return def;
    return variable_struct_get(APSlotData, name);
}

ap_say = function(text)
{
    notification(text);
    ap_log("MSG " + text);
}

// Once this slot has released (by hand or on goal), every remaining item comes in at once: received items and their
// filler/trap effects make no notification any more, only a log line. The client says so in the bridge
// ("released"); the state file keeps it.
ap_released = function()
{
    return variable_struct_exists(APState, "released") && APState.released;
}

ap_say_item = function(text)
{
    if (ap_released()) ap_log("MSG (released, not shown) " + text);
    else ap_say(text);
}

ap_active = function()
{
    return APKey != "" && global.FourLayersDownMode;
}

// ---------------------------------------------------------------- per-seed state file
ap_state_path = function()
{
    return "ap/state_" + APKey + ".json";
}

ap_load_state = function()
{
    // rock_granted: received items already given to the current run (Rockstar stock); rodney: his friend is out
    // anim_best: per animatronic, the highest difficulty of a won run it was in (every_animatronic goal)
    APState = { checks: [], items_seen: 0, runs: [], guard_wins: array_create(21, -1), runs_won: 0, goal: false, applied: 0, queue: [], dl_seen: 0, deaths: 0, rock_granted: 0, rodney: false, anim_best: array_create(91, -1) };
    var s = ap_read_text(ap_state_path());
    if (!is_undefined(s) && s != "")
    {
        try
        {
            var d = json_parse(s);
            if (is_struct(d))
            {
                // every saved field comes back (new fields included), not just a fixed list
                var keys = variable_struct_get_names(d);
                for (var k = 0; k < array_length(keys); k++) variable_struct_set(APState, keys[k], variable_struct_get(d, keys[k]));
            }
        }
        catch (e)
        {
            ap_log("state file unreadable, starting fresh");
        }
    }
    APCheckSet = {};
    for (var i = 0; i < array_length(APState.checks); i++)
    {
        variable_struct_set(APCheckSet, string(APState.checks[i]), true);
    }
    APOutDirty = true;
}

ap_save_state = function()
{
    if (APKey == "") return;
    ap_write_text(ap_state_path(), json_stringify(APState));
}

ap_write_out = function()
{
    if (APKey == "") return;
    var out = { v: 1, key: APKey, checks: APState.checks, goal: APState.goal, deaths: APState.deaths };
    ap_write_text("ap/ap_out.json", json_stringify(out));
    APOutDirty = false;
}

// ---------------------------------------------------------------- checks
ap_is_checked = function(loc)
{
    var k = string(loc);
    return variable_struct_exists(APCheckSet, k) || variable_struct_exists(APServerChecked, k);
}

ap_check = function(loc)
{
    var k = string(loc);
    if (variable_struct_exists(APCheckSet, k)) return false;
    variable_struct_set(APCheckSet, k, true);
    array_push(APState.checks, loc);
    APOutDirty = true;
    ap_log("CHECK " + k);
    return true;
}

ap_goal = function()
{
    if (APState.goal) return;
    APState.goal = true;
    APOutDirty = true;
    ap_save_state();
    ap_say("Archipelago: GOAL COMPLETE!");
}

// location ids (must match locations.py). Win and Floor checks: one per animatronic / guard / floor from any
// difficulty (slot data any_difficulty_checks), else one per difficulty (Difficultysanity, and seeds without that key)
ap_loc_anim_win = function(aid) { return AP_BASE + 6000 + aid; }
ap_loc_guard_win = function(gid) { return AP_BASE + 6100 + gid; }
ap_loc_floor = function(f) { return AP_BASE + 6200 + f; }
ap_loc_anim_win_tier = function(aid, tier) { return AP_BASE + tier * 100 + aid; }
ap_loc_guard_win_tier = function(gid, tier) { return AP_BASE + 500 + tier * 25 + gid; }
ap_loc_floor_tier = function(f, tier) { return AP_BASE + 5000 + tier * 20 + f; }
ap_loc_guard_unlock = function(gid) { return AP_BASE + 700 + gid; }
ap_loc_guard_count = function(n) { return AP_BASE + 750 + n; }
// Floor Checks per_guard: each guard's own floors; Animatronics Won Checks: n animatronics' Win checks done
ap_loc_guard_floor = function(gid, f) { return AP_BASE + 8000 + gid * 20 + f; }
ap_loc_guard_floor_tier = function(gid, f, tier) { return AP_BASE + 9000 + tier * 500 + gid * 20 + f; }
ap_loc_anim_count = function(n) { return AP_BASE + 7000 + n; }
ap_loc_anim_count_tier = function(n, tier) { return AP_BASE + 7100 + tier * 100 + n; }

// ---------------------------------------------------------------- save switching
ap_safe_to_switch = function()
{
    return APKey == "" || !global.FourLayersDownMode || room == TitleScreen4LD || room == TitleScreenMap;
}

// Custom skins: the skin files are in the skins folder next to the game's exe (the client copies your normal game's
// over at /play). Which skin each animatronic uses is in the records file, and every seed has its own, so the
// choices are kept for the whole AP copy in ap/skins.json and put into every seed's save. The first time they come
// from your real save (records_v2-0-0.wario: this is the only place it is read, and nothing ever writes it); after
// that, whatever you pick in the AP copy is kept (ap_skins_tick).
APSkinsFile = "ap/skins.json";
APSkinsLast = "";
APSkinsCheckAt = 0;

ap_skins_now = function()
{
    return json_stringify({ Skins: global.Skins, SkinOffice: global.SkinOffice, RandomizeSkins: global.RandomizeSkins, RandomizeOffice: global.RandomizeOffice });
}

// the skin fields of a JSON file ("_" prefix: a records file), or undefined
ap_skins_read = function(path, prefix)
{
    if (!file_exists(path)) return undefined;
    var d = undefined;
    try
    {
        var b = buffer_load(path);
        var s = buffer_read(b, buffer_string);
        buffer_delete(b);
        d = json_parse(s);
    }
    catch (e)
    {
        return undefined;
    }
    if (!is_struct(d) || !variable_struct_exists(d, prefix + "Skins")) return undefined;
    if (!is_array(variable_struct_get(d, prefix + "Skins"))) return undefined;
    return d;
}

ap_skins_apply = function()
{
    var p = "";
    var d = ap_skins_read(APSkinsFile, "");
    if (d == undefined)
    {
        p = "_";
        d = ap_skins_read("records_v2-0-0.wario", "_");
    }
    if (d == undefined) return;
    var src = variable_struct_get(d, p + "Skins");
    var sk = array_create(array_length(global.Skins), -1);   // (another game version's list may be shorter or longer)
    for (var i = 0; i < min(array_length(sk), array_length(src)); i++) sk[i] = src[i];
    global.Skins = sk;
    if (variable_struct_exists(d, p + "SkinOffice")) global.SkinOffice = variable_struct_get(d, p + "SkinOffice");
    if (variable_struct_exists(d, p + "RandomizeSkins")) global.RandomizeSkins = variable_struct_get(d, p + "RandomizeSkins");
    if (variable_struct_exists(d, p + "RandomizeOffice")) global.RandomizeOffice = variable_struct_get(d, p + "RandomizeOffice");
    ap_log("skins: " + ((p == "") ? "the AP copy's" : "from your real save"));
    if (p != "") ap_skins_save(ap_skins_now());   // from now on the AP copy's own
    APSkinsLast = ap_skins_now();
}

ap_skins_save = function(s)
{
    var b = buffer_create(string_byte_length(s) + 1, buffer_fixed, 1);
    buffer_write(b, buffer_string, s);
    buffer_save(b, APSkinsFile);
    buffer_delete(b);
}

// once a second: if the skin choices changed (the mod menu, in the lobby or in a seed), keep them for every seed
ap_skins_tick = function()
{
    if (current_time < APSkinsCheckAt) return;
    APSkinsCheckAt = current_time + 1000;
    var now = ap_skins_now();
    if (now == APSkinsLast) return;
    if (APSkinsLast != "") ap_skins_save(now);   // (the first look is just what was loaded)
    APSkinsLast = now;
}

ap_switch_save = function(key)
{
    ap_log("switching save to " + key);
    APKey = key;
    APPendingKey = "";
    var keep = global.Settings;
    global.CurrentVersion = "_ap_" + key;
    initialize_save_data();
    global.Settings = keep;
    initialize_endless_data();
    // A seed's first visit to Brave Tower would save initialize_endless_data()'s blank run (Normal difficulty,
    // marked continuable) and offer to "continue" it next time. Start its run file as "nothing to
    // continue" instead. Only when there's no file yet: an existing one may hold a real run in progress.
    if (!file_exists("endlessdata" + global.CurrentVersion + ".txt")) save_endless_data(EndlessSelection, false);
    load_save();
    load_permanent_data();
    // You've played the base game, so you've seen every animatronic: no "???" names (the FazEnt
    // Representative's menu, Extras, ...). Only the 91 animatronics; the flags after them are other things.
    for (var a = 0; a <= 90; a++) global.UnlockedAnimatronics[a] = true;
    global.Settings = keep;
    ap_skins_apply();
    apply_settings();
    if (!array_contains(global.UnlockFlags, "4LD_Opening_Seen"))
    {
        array_push(global.UnlockFlags, "4LD_Opening_Seen");
    }
    global.FreshSave = false;
    save_permanent_data();
    ap_load_state();
    APItemsLen = -1;
    for (var g = 0; g < 21; g++)
    {
        LastGuardVals[g] = -1;
    }
}

// ---------------------------------------------------------------- items
ap_apply_server_checked = function(arr)
{
    APServerChecked = {};
    if (!is_array(arr)) return;
    for (var i = 0; i < array_length(arr); i++)
    {
        variable_struct_set(APServerChecked, string(arr[i]), true);
    }
}

ap_apply_items = function(arr)
{
    if (!is_array(arr)) return;
    APItems = arr;
    // copies received per item: [Easy, Normal, Hard, Lunatic, Nightmare, plain]. A Difficultysanity item ("Jeremy
    // (Hard)", id = plain id + 10000 * (tier + 1)) counts under its plain name, on its own difficulty only; a plain
    // item counts on every difficulty.
    NameCount = {};
    GuardCount = array_create(21, undefined);
    ShopCount = array_create(13, undefined);
    AnimCount = array_create(91, undefined);
    for (var g = 0; g < 21; g++) GuardCount[g] = array_create(6, 0);
    for (var s = 0; s < 13; s++) ShopCount[s] = array_create(6, 0);
    for (var a = 0; a <= 90; a++) AnimCount[a] = array_create(6, 0);
    for (var i = 0; i < array_length(arr); i++)
    {
        var it = arr[i];
        var o = it[0] - AP_BASE;
        var nm = it[1];
        var slot = 5;
        if (o >= 10000)
        {
            slot = (o div 10000) - 1;
            o = o mod 10000;
            var cut = string_last_pos(" (", nm);
            if (cut > 0) nm = string_copy(nm, 1, cut - 1);
        }
        if (!variable_struct_exists(NameCount, nm)) variable_struct_set(NameCount, nm, array_create(6, 0));
        var nc = variable_struct_get(NameCount, nm);
        nc[@ slot] += 1;
        if (o >= 0 && o < 21) GuardCount[o][slot] += 1;
        else if (o >= 100 && o < 113) ShopCount[o - 100][slot] += 1;
        else if (o >= 200 && o <= 290) AnimCount[o - 200][slot] += 1;
    }
    ap_rebuild_owned();
    // news
    if (array_length(arr) > APState.items_seen)
    {
        var shown = 0;
        for (var i = APState.items_seen; i < array_length(arr); i++)
        {
            var it = arr[i];
            if (shown < 4)
            {
                var who = it[2];
                ap_say_item("Got " + string(it[1]) + ((who == "" || who == APSlotName) ? "" : (" from " + string(who))));
            }
            shown++;
        }
        if (shown > 4) ap_say_item("...and " + string(shown - 4) + " more items");
        APState.items_seen = array_length(arr);
        ap_save_state();
    }
    // guard count checks: slot data lists the counts that are checks (every X guards)
    var marks = ap_sd("guard_count_marks", []);
    if (ap_sd("difficultysanity", false))
    {
        // Difficultysanity: n guards yours on each difficulty ({tier: counts}, location 5400 + tier*25 + n)
        var dm = ap_sd("ds_guard_count_marks", undefined);
        if (is_struct(dm))
        {
            for (var t = 0; t <= ap_sd("ds_top_tier", 0); t++)
            {
                if (!variable_struct_exists(dm, string(t))) continue;
                var tm = variable_struct_get(dm, string(t));
                var n = 0;
                for (var g = 0; g < 21; g++) if (!(g == 20 && ap_omc_free()) && (ap_owned_on(GuardCount[g], t) || (!ap_sd("randomize_guards", true) && CondDone[g]))) n++;
                for (var k = 0; k < array_length(tm); k++) if (n >= tm[k]) ap_check(AP_BASE + 5400 + t * 25 + tm[k]);
            }
        }
    }
    else if (is_array(marks) && array_length(marks) > 0)
    {
        var n = 0;
        for (var g = 0; g < 21; g++) if (!(g == 20 && ap_omc_free()) && (RecvGuards[g] || (!ap_sd("randomize_guards", true) && CondDone[g]))) n++;   // (True Ending: OMC never counts)
        for (var k = 0; k < array_length(marks); k++) if (n >= marks[k]) ap_check(ap_loc_guard_count(marks[k]));
    }
    ap_anim_count_checks();   // (Win checks the server already has count too)
    APItemsLen = array_length(arr);
    ap_stock_rebuild();
    ap_queue_effects();
}

ap_has_name = function(n)
{
    return variable_struct_exists(RecvNames, n);
}

// ---------------------------------------------------------------- Difficultysanity
// Split items come as a separate item per Enabled Difficulty, "Name (Difficulty)" (id = plain id +
// 10000 * (tier + 1)), each yours on that difficulty only; any can come first (not progressive). In a run (or while
// it starts) what counts is the run's difficulty; outside a run, anything yours on any difficulty. The tables
// everything else reads (RecvNames, RecvShops, RecvAnims, the Rockstar stock, the discount) are rebuilt whenever that
// changes (ap_ds_tick). Guards count on any difficulty everywhere; the difficulty picker locks every difficulty that
// isn't one of the Enabled Difficulties and the ones the picked guard isn't yours on (ap_ds_guard_locked).
ap_tier = function()
{
    if (!ap_sd("difficultysanity", false)) return 0;
    // The night clear is a room of its own (NightClear_Endless) and still this run: the floor's checks and the Out of
    // Animatronics Win are decided there, so ownership stays on the run's difficulty there too (otherwise an
    // animatronic you own on another difficulty would count as one still to add, and the win would never come).
    if (!APRunStarting && !ap_in_run() && room != NightClear_Endless) return -1;
    return clamp(global.Difficulty, 0, ap_sd("ds_top_tier", 0));
}

// one item's counts ([5 difficulties, plain]): yours on tier t (-1 = any difficulty)?
ap_owned_on = function(c, t)
{
    if (!is_array(c)) return false;
    if (c[5] > 0) return true;
    if (t >= 0) return c[t] > 0;
    for (var i = 0; i < 5; i++) if (c[i] > 0) return true;
    return false;
}

// copies of an item (plain offset, e.g. 401 Starting Money, 2060 Dead Ringer) that count on the current difficulty:
// the plain ones, and this difficulty's
ap_count_tier = function(offset)
{
    var t = ap_tier();
    var dsId = (t >= 0) ? AP_BASE + offset + 10000 * (t + 1) : -1;
    var n = 0;
    for (var i = 0; i < array_length(APItems); i++)
    {
        var id0 = APItems[i][0];
        if (id0 == AP_BASE + offset || id0 == dsId) n++;
    }
    return n;
}

// a received item counts on the current difficulty (plain, or this difficulty's copy)
ap_item_on_tier = function(itemId)
{
    var o = itemId - AP_BASE;
    if (o < 10000) return true;
    var t = ap_tier();
    return t < 0 || (o div 10000) - 1 == t;
}

// steps of a chain of length L owned (the copies are already counted for this difficulty)
ap_tier_steps = function(have, L)
{
    return min(have, L);
}

ap_rebuild_owned = function()
{
    var t = ap_tier();
    APOwnedTier = t;
    RecvNames = {};
    var names = variable_struct_get_names(NameCount);
    for (var i = 0; i < array_length(names); i++)
    {
        if (ap_owned_on(variable_struct_get(NameCount, names[i]), t)) variable_struct_set(RecvNames, names[i], true);
    }
    for (var g = 0; g < 21; g++) RecvGuards[g] = ap_owned_on(GuardCount[g], -1);
    for (var s = 0; s < 13; s++) RecvShops[s] = ap_owned_on(ShopCount[s], t);
    for (var a = 0; a <= 90; a++) RecvAnims[a] = ap_owned_on(AnimCount[a], t);
    APBonusLen = -1;   // the discount is this difficulty's
    APDiscLen = -1;
    if (variable_instance_exists(id, "ap_stock_rebuild")) ap_stock_rebuild();
}

ap_ds_tick = function()
{
    if (APKey != "" && ap_tier() != APOwnedTier) ap_rebuild_owned();
}

// Difficultysanity: difficulty i can't be picked (not one of the Enabled Difficulties, or the picked guard isn't
// yours on it)
ap_ds_guard_locked = function(i)
{
    if (!ap_sd("difficultysanity", false) || i < 0) return false;
    var en = ap_sd("ds_enabled", undefined);
    if (is_array(en) ? !array_contains(en, i) : (i > ap_sd("ds_top_tier", 0))) return true;
    if (!ap_sd("randomize_guards", true)) return false;
    var g = -1;
    with (oEndless_DifficultyPicker) g = SelectedGuard;
    if (g < 0 || g >= 21) return false;
    if (g == 20 && ap_omc_free()) return !ap_omc_owned();   // True Ending: not an item, every difficulty once his
    return !ap_owned_on(GuardCount[g], i);
}

// requirement tree from slot data: "Item Name" | {all:[..]} | {any:[..]} | {at_least:n, of:[..]}
ap_req_met = function(r)
{
    if (is_string(r)) return ap_has_name(r);
    if (!is_struct(r)) return true;
    if (variable_struct_exists(r, "all"))
    {
        var parts = r.all;
        for (var i = 0; i < array_length(parts); i++) if (!ap_req_met(parts[i])) return false;
        return true;
    }
    if (variable_struct_exists(r, "any"))
    {
        var parts = r.any;
        for (var i = 0; i < array_length(parts); i++) if (ap_req_met(parts[i])) return true;
        return false;
    }
    if (variable_struct_exists(r, "at_least"))
    {
        var parts = r.of;
        var have = 0;
        for (var i = 0; i < array_length(parts); i++) if (ap_req_met(parts[i])) have++;
        return have >= r.at_least;
    }
    return true;
}

// requirements met for this animatronic (received or not)
ap_anim_beatable = function(aid)
{
    var reqs = ap_sd("animatronic_requirements", undefined);
    if (!is_struct(reqs)) return true;
    var k = string(aid);
    if (!variable_struct_exists(reqs, k)) return true;
    return ap_req_met(variable_struct_get(reqs, k));
}

// The animatronics that start every run: Marionette, or her replacements with Randomize Marionette (slot data
// "puppets", or a single "puppet")
ap_puppets = function()
{
    var p = ap_sd("puppets", undefined);
    if (is_array(p) && array_length(p) > 0) return p;
    return [ap_sd("puppet", AP_MARIONETTE)];
}

// may appear in the picker: received AND beatable
ap_anim_fieldable = function(aid)
{
    // the ones that start every run: you start with their needs
    if (array_contains(ap_puppets(), aid)) return true;
    if (ap_sd("randomize_animatronics", true) && !RecvAnims[aid]) return false;
    return ap_anim_beatable(aid);
}

// Out of Animatronics Win: every animatronic that could be offered (received + requirements met) is already in the run.
// Also counts the ones you've just earned but not received yet (a floor clear that gives you an animatronic means
// there's one more to add, not the end of the run): your own animatronic behind a check you've made, from the
// client's scouts (Difficultysanity: this difficulty's copy).
ap_out_of_animatronics = function()
{
    for (var a = 0; a <= 90; a++)
    {
        if (!array_contains(global.AllTimeSalvages, a) && ap_anim_fieldable(a)) return false;
    }
    return !ap_pending_anim();
}

ap_pending_anim = function()
{
    var t = ap_tier();
    for (var i = 0; i < array_length(APState.checks); i++)
    {
        var k = string(APState.checks[i]);
        if (!variable_struct_exists(APScouts, k)) continue;
        var s = variable_struct_get(APScouts, k);
        if (!is_array(s) || array_length(s) < 5 || !s[4]) continue;
        var o = s[3] - AP_BASE;
        if (o >= 10000)
        {
            if (t >= 0 && (o div 10000) - 1 != t) continue;
            o = o mod 10000;
        }
        if (o < 200 || o > 290) continue;
        var aid = o - 200;
        if (RecvAnims[aid] || array_contains(global.AllTimeSalvages, aid)) continue;
        if (ap_anim_beatable(aid)) return true;
    }
    return false;
}

// This run has already been won (its results screen was a victory: ap_on_results keeps it in APState.runs)
ap_run_won = function()
{
    return array_contains(APState.runs, string(global.Seed) + "_" + string(global.Guard) + "_" + string(global.Difficulty));
}

// below the Difficulty Gate (slot data min_difficulty; 0 with Difficultysanity and in seeds without it)
ap_below_min_difficulty = function(i)
{
    return i >= 0 && i < ap_sd("min_difficulty", 0);
}

// the difficulty picker's button i says "Locked" and can't be clicked (the patched vanilla Draw calls this)
ap_difficulty_locked = function(i)
{
    return ap_active() && (ap_below_min_difficulty(i) || ap_ds_guard_locked(i));
}

// ---------------------------------------------------------------- poll the client file
ap_poll = function()
{
    var s = ap_read_text("ap/ap_in.json");
    var first = !APInPolled;
    APInPolled = true;
    if (is_undefined(s))
    {
        APConnected = false;
        return;
    }
    // What the file holds when the game starts may be left from an earlier session, even another seed's: nothing in it
    // is used (no seed's save is loaded) until the client writes the file again (it rewrites it every 2 seconds).
    if (first)
    {
        APInRaw = s;
        return;
    }
    if (s == APInRaw)
    {
        APSilentFrames += 30;
        if (APSilentFrames > 600) APConnected = false;
        return;
    }
    APInRaw = s;
    APSilentFrames = 0;
    var d = undefined;
    try
    {
        d = json_parse(s);
    }
    catch (e)
    {
        return;
    }
    if (!is_struct(d)) return;
    APConnected = variable_struct_exists(d, "connected") ? d.connected : false;
    if (!variable_struct_exists(d, "seed") || string(d.seed) == "") return;
    var key = string(d.seed) + "_" + string(d.slot_num);
    if (key != APKey)
    {
        if (!ap_safe_to_switch())
        {
            if (APPendingKey != key) ap_say("Archipelago: new seed connected. Leave this run first");
            APPendingKey = key;
            return;
        }
        ap_switch_save(key);
    }
    APSlotName = d.slot;
    APSlotData = d.slot_data;
    ap_apply_server_checked(d.checked);
    if (variable_struct_exists(d, "released") && d.released && !ap_released())
    {
        APState.released = true;
        ap_save_state();
        ap_log("released: no more item notifications");
    }
    if (variable_struct_exists(d, "scouts") && is_struct(d.scouts)) APScouts = d.scouts;
    ap_apply_items(d.items);
    if (variable_struct_exists(d, "deathlinks")) ap_deathlink_receive(d.deathlinks);
}

// ---------------------------------------------------------------- guards (End Step)
// UnlockedGuards values are only ever read as true/false by the game, so they carry AP state:
//   0 = not received   2 = received, vanilla unlock condition not met yet   3 = received + condition met
// A vanilla unlock_guard() turns 0 -> 1 or 2 -> 3: that is the unlock condition firing.
ap_guards_sync = function()
{
    var randomized = ap_sd("randomize_guards", true);
    var unlockChecks = ap_sd("guard_unlock_checks", true);
    for (var g = 0; g < 21; g++)
    {
        var v = global.UnlockedGuards[g];
        var last = LastGuardVals[g];
        if (last != -1 && v != last && ((last == 0 && v != 0) || (last == 2 && v == 3)))
        {
            CondDone[g] = true;
            ap_log("unlock condition met: guard " + string(g));
            if (g == 20 && ap_omc_free())
            {
                // True Ending: his unlock is no check (he isn't randomized); the state file keeps it
                APState.omc_unlocked = true;
                ap_save_state();
            }
            else if (g >= 3 && unlockChecks)
            {
                // (slot data guard_unlock_skip: conditions that are no check in this seed; kept here all the same, and
                // the client only sends real checks)
                var skip = ap_sd("guard_unlock_skip", []);
                if (ap_check(ap_loc_guard_unlock(g)) && !(is_array(skip) && array_contains(skip, g)))
                    ap_say("Check: " + global.GuardNames[g] + " unlocked");
            }
            // drop the vanilla "guard unlocked" popup (not True Ending OMC's: his unlock is the vanilla one)
            if (!(g == 20 && ap_omc_free())) for (var q = array_length(global.TrophyQueue) - 1; q >= 0; q--)
            {
                var e = global.TrophyQueue[q];
                if ((e.UnlockType == "Guard" || e.UnlockType == "GuardCostume") && e.ID == g) array_delete(global.TrophyQueue, q, 1);
            }
        }
        if (g < 3 || ap_is_checked(ap_loc_guard_unlock(g)) || (g == 20 && ap_omc_unlocked_saved())) CondDone[g] = true;
        var recv = RecvGuards[g] || (!randomized && CondDone[g]) || (g == 20 && ap_omc_free() && (CondDone[20] || ap_sd("omc_start", false)));
        var nv = recv ? (CondDone[g] ? 3 : 2) : 0;
        global.UnlockedGuards[g] = nv;
        LastGuardVals[g] = nv;
    }
}

// ---------------------------------------------------------------- run results
// Animatronics Won Checks (slot data anim_count_marks): a count of animatronics whose Win check is done is a check
// (Difficultysanity: each Enabled Difficulty's own Win checks). Returns how many checks it sent.
ap_anim_count_checks = function()
{
    var marks = ap_sd("anim_count_marks", []);
    if (!is_array(marks) || array_length(marks) == 0) return 0;
    var sent = 0;
    if (ap_sd("difficultysanity", false))
    {
        var en = ap_sd("ds_enabled", []);
        for (var e = 0; e < array_length(en); e++)
        {
            var t = en[e];
            var n = 0;
            for (var a = 0; a <= 90; a++) if (ap_is_checked(ap_loc_anim_win_tier(a, t))) n++;
            for (var k = 0; k < array_length(marks); k++) if (n >= marks[k] && ap_check(ap_loc_anim_count_tier(marks[k], t))) sent++;
        }
    }
    else
    {
        var n = 0;
        for (var a = 0; a <= 90; a++) if (ap_is_checked(ap_loc_anim_win(a))) n++;
        for (var k = 0; k < array_length(marks); k++) if (n >= marks[k] && ap_check(ap_loc_anim_count(marks[k]))) sent++;
    }
    return sent;
}

ap_on_results = function(res)
{
    if (!res.Victory) return;
    var d = global.Difficulty;
    var runKey = string(global.Seed) + "_" + string(global.Guard) + "_" + string(d);
    var guard = global.Guard;
    var sent = 0;
    // Win checks for the guard and every animatronic in the run: one each from any difficulty (slot data
    // any_difficulty_checks); else one per difficulty, Difficultysanity paying out only the difficulty played and
    // seeds without that key this one and every lower one
    var single = ap_sd("any_difficulty_checks", false);
    var ds = ap_sd("difficultysanity", false);
    if (guard < 21)
    {
        if (single)
        {
            if (ap_check(ap_loc_guard_win(guard))) sent++;
        }
        else
        {
            var gt = min(d, ap_sd("guard_win_top_tier", 0));
            for (var t = (ds ? gt : 0); t <= gt; t++) if (ap_check(ap_loc_guard_win_tier(guard, t))) sent++;
        }
        APState.guard_wins[guard] = max(APState.guard_wins[guard], d);
    }
    // The Boss's unlock condition: the game checks for $100 in the Angel's Sanctum, which won runs here skip, so a
    // won run with $100 or more saved up counts too
    if (global.RunEarnings >= 100) unlock_guard(8);
    var at = min(d, ap_sd("animatronic_sticker_top_tier", 0));
    for (var i = 0; i < array_length(global.AllTimeSalvages); i++)
    {
        var aid = global.AllTimeSalvages[i];
        if (aid < 0 || aid > 90) continue;
        if (single)
        {
            if (ap_check(ap_loc_anim_win(aid))) sent++;
        }
        else
        {
            for (var t = (ds ? at : 0); t <= at; t++) if (ap_check(ap_loc_anim_win_tier(aid, t))) sent++;
        }
        APState.anim_best[aid] = max(APState.anim_best[aid], d);
    }
    sent += ap_anim_count_checks();
    var goalDiff = ap_sd("goal_difficulty", 0);
    if (!array_contains(APState.runs, runKey))
    {
        array_push(APState.runs, runKey);
        if (d >= goalDiff) APState.runs_won++;
    }
    var goal = ap_sd("goal", 0);
    var floorGoal = ap_sd("goal_floor", -1) >= 0;   // the guard goals go by the Goal Floor (ap_goal_floor)
    if (goal == 0 && !floorGoal)
    {
        var n = 0;
        for (var g = 0; g < 21; g++) if (APState.guard_wins[g] >= goalDiff) n++;
        if (n >= ap_sd("goal_guard_count", 21)) ap_goal();
    }
    else if (goal == 1 && !floorGoal)
    {
        if (guard == 20 && d >= goalDiff) ap_goal();
    }
    else if (goal == 2)   // win_runs: goal_run_count won runs on the Difficulty Gate
    {
        if (APState.runs_won >= ap_sd("goal_run_count", 10)) ap_goal();
    }
    else if (goal == 3)
    {
        // a won run with every animatronic, on the Difficulty Gate or higher
        var have = 0;
        for (var a = 0; a <= 90; a++) if (APState.anim_best[a] >= goalDiff) have++;
        if (have >= 91) ap_goal();
    }
    ap_save_state();
    if (sent > 0) ap_say("Archipelago: " + string(sent) + " checks sent");
}

// Floor Checks: clearing floor 1-10 is a check (slot data floor_top_tier: -1 = off; with Difficultysanity one per
// difficulty, up to that tier; floor_per_guard: one set per guard; see ap_on_floor_clear), but only after a FULL salvage: the run holds at least as many animatronics as the picker's quota says it should by this floor (the
// picker's own AnimatronicsByNow, guard abilities included). Too few animatronics to fill a floor = no check.
ap_full_salvage = function()
{
    var StarterPicks = floor(lerp(3, 5, global.Difficulty / 4));
    var PerRoundPicks = lerp(1, 3, global.Difficulty / 4);
    if (guard_ability(10)) PerRoundPicks -= 0.5;
    StarterPicks += global.GuardParameters.starting_quota_increase;
    PerRoundPicks += global.GuardParameters.nightly_quota_increase;
    var need = (StarterPicks + 1 + ceil((global.EndlessRound - 1) * PerRoundPicks)) - (array_length(global.EndlessInventory.WhackedChars) - global.EndlessInventory.MarkiplierPoints);
    var have = array_length(global.AllTimeSalvages);
    ap_log("floor " + string(global.EndlessRound) + ": " + string(have) + " animatronics, full salvage = " + string(need));
    return have >= need;
}

// The night after a picker without a full salvage, when Floor Checks or the Goal Floor are on: a pop-up 1 s into
// the night. Same rule as the floor clear's (ap_full_salvage), floors 1-10 only, so it shows exactly when this floor
// won't count. Only on the first such night of a run: APState.quota_noticed = the run it was said in (a new run
// says it again, a continued one doesn't).
ap_quota_notice = function()
{
    if (!ap_full_salvage_matters()) return;
    if (global.EndlessRound < 1 || global.EndlessRound > 10 || global.Difficulty < 0) return;
    if (ap_full_salvage()) return;
    var runKey = string(global.Seed) + "_" + string(global.Guard) + "_" + string(global.Difficulty);
    if (variable_struct_exists(APState, "quota_noticed") && APState.quota_noticed == runKey) return;
    APState.quota_noticed = runKey;
    ap_save_state();
    ap_say("Salvage quota missed. Floor Checks disabled.");
}

// A run that's already won: every night won after that gives this difficulty's Stickers, guard and animatronic, to
// everything in the run that doesn't have one yet, and sends their checks. Vanilla only gives Stickers on its results
// screen and on nights after round 10 (oNightClear_Endless, EndlessRound > 10), so a run won early by Out of
// Animatronics Win would give nothing for the animatronics added after the win. No full salvage needed (vanilla's
// Stickers never need one either). Called from the night-clear hook, before anything there could mark this run won.
ap_won_night_stickers = function()
{
    var d = global.Difficulty;
    if (d < 0) return;
    if (global.Guard < 21)
    {
        var gi = global.TrueAbilityIndex[global.Guard];
        global.EndlessGuardStickers[gi] = max(global.EndlessGuardStickers[gi], d);
    }
    for (var i = 0; i < array_length(global.AllTimeSalvages); i++)
    {
        var aid = global.AllTimeSalvages[i];
        if (aid >= 0 && aid < array_length(global.EndlessStickers)) global.EndlessStickers[aid] = max(global.EndlessStickers[aid], d);
    }
    // vanilla's own Sticker-count guard unlocks (its results screen and nights 11+ check these too)
    if (count_up_stickers(global.EndlessStickers) >= 40) unlock_guard(5);
    if (count_up_stickers(global.EndlessStickers) >= 91) unlock_guard(10);
    save_permanent_data();
    ap_on_results({ Victory: true });   // the checks (only new ones go out), the every_animatronic goal
    ap_log("won run, night " + string(global.EndlessRound) + " cleared: stickers for " + string(array_length(global.AllTimeSalvages)) + " animatronics");
}

ap_on_floor_clear = function()
{
    var top = ap_sd("floor_top_tier", -1);
    var f = global.EndlessRound;
    if (f < 1 || f > 10 || global.Difficulty < 0) return;
    if (!ap_full_salvage()) return;
    ap_goal_floor(f);
    if (top < 0) return;
    var sent = 0;
    if (ap_sd("floor_per_guard", false))
    {
        // one set of floors per guard: the guard playing this run (Difficultysanity: on the difficulty played)
        var g = global.Guard;
        if (g < 0 || g > 20) return;
        if (ap_sd("difficultysanity", false))
        {
            if (ap_check(ap_loc_guard_floor_tier(g, f, min(global.Difficulty, top)))) sent++;
        }
        else if (ap_check(ap_loc_guard_floor(g, f))) sent++;
    }
    else if (ap_sd("any_difficulty_checks", false))
    {
        if (ap_check(ap_loc_floor(f))) sent++;
    }
    else
    {
        // one per difficulty: Difficultysanity only the difficulty played; seeds without any_difficulty_checks this
        // one and every lower one
        var tFrom = ap_sd("difficultysanity", false) ? min(global.Difficulty, top) : 0;
        for (var t = tFrom; t <= min(global.Difficulty, top); t++) if (ap_check(ap_loc_floor_tier(f, t))) sent++;
    }
    if (sent > 0)
    {
        ap_save_state();
        ap_say("Archipelago: " + string(sent) + " checks sent");
    }
}

// True Ending (slot data "omc_free"): Old Man Consequences isn't an item. Once every other guard has won a run on
// the Difficulty Gate or higher (any win, an Out of Animatronics one too), the next results screen unlocks him
// (ap_omc_unlock_route: unlock_guard(20), which ap_guards_sync takes as his unlock; no unlock cutscene). A win as him
// on the Difficulty Gate or higher then goes on exactly like a vanilla first OMC win: the Angel's door
// (EndlessShopSelection_FinalNight), the Angel, the ending; the goal is sent at Credits (ap_true_ending_tick). A win
// as him on an easier difficulty: the normal results screen. With him as a Custom Starting Guard (slot data
// "omc_start") he's yours from the start, and one win as him on the Difficulty Gate is the goal. Slot data without
// "omc_free": OMC is an item and the ending comes from Floor 10 (ap_goal_floor).
ap_omc_free = function()
{
    return ap_sd("omc_free", false);
}

// his unlock cutscene has played in this seed (APState.omc_unlocked, set by ap_guards_sync)
ap_omc_unlocked_saved = function()
{
    return ap_omc_free() && variable_struct_exists(APState, "omc_unlocked") && APState.omc_unlocked;
}

// he's yours: unlocked by the cutscene, or a starting guard
ap_omc_owned = function()
{
    return CondDone[20] || ap_sd("omc_start", false);
}

ap_others_won_goal = function()
{
    var gd = ap_sd("goal_difficulty", 0);
    for (var i = 0; i < 20; i++) if (APState.guard_wins[i] < gd) return false;
    return true;
}

// the results screen (vanilla sends you to the cutscene at 20 Guard Stickers, ap_skip_omc_cutscene)
ap_omc_unlock_route = function(res)
{
    if (!ap_omc_free())
    {
        ap_skip_omc_cutscene(res);
        return;
    }
    // vanilla's 20-sticker trigger isn't the rule here, and there's no cutscene
    if (res.RoomDestination == OMCUnlock) res.RoomDestination = title_screen();
    if (!ap_omc_owned() && ap_others_won_goal())
    {
        // what the cutscene ends in: the game's own unlock and its "NEW GUARD UNLOCKED!" popup, here on the results
        // screen (ap_guards_sync takes it as his unlock and keeps it in the state file)
        unlock_guard(20);
        ap_log("true ending: every other guard has won; OMC unlocked (no cutscene)");
    }
}

// the night-clear hook: this win visits the Angel (Skip Angel off; slot data missing = skipped).
// Vanilla's rule: the guard's first win (no Guard Sticker yet; this seed's own save). Not a run already won, and not
// OMC with the True Ending goal: his visit is the ending (below), on the Difficulty Gate only.
ap_angel_visit_now = function()
{
    if (ap_sd("skip_angel", true) || ap_run_won()) return false;
    if (global.Guard == 20 && ap_omc_free()) return false;
    return global.EndlessGuardStickers[min(global.Guard, 22)] == -1;
}

// the night-clear hook: this win is OMC's ending (his round 10, or an Out of Animatronics win)
ap_omc_ending_now = function()
{
    return ap_omc_free() && global.Guard == 20 && global.Difficulty >= ap_sd("goal_difficulty", 0) && !APState.goal;
}

// Goal Floor (slot data goal_floor; seeds without it use run wins, ap_on_results): every_guard = this
// floor cleared after a full salvage, on the Difficulty Gate or higher, with Goal Guard Count different guards;
// true_ending without "omc_free" = Old Man Consequences clears Floor 10 (always Floor 10) once every
// other guard has: then that run goes straight into the vanilla ending (APTrueEndingNow, the night-clear hook: the
// Angel's Sanctum as OMC, the Angel, Credits), and the goal is only sent once Credits is reached
// (ap_true_ending_tick). Called from ap_on_floor_clear after its full-salvage test, so a run that skipped salvages
// never counts.
APTrueEndingNow = false;

ap_goal_floor = function(f)
{
    var goal = ap_sd("goal", 0);
    var gf = ap_sd("goal_floor", -1);
    if (gf < 0 || (goal != 0 && goal != 1)) return;
    if (goal == 1 && ap_omc_free()) return;   // True Ending: run wins, not floors
    if (goal == 1) gf = 10;
    var g = global.Guard;
    if (f < gf || global.Difficulty < ap_sd("goal_difficulty", 0) || g < 0 || g >= 21) return;
    if (!variable_struct_exists(APState, "floor_goal") || !is_array(APState.floor_goal)) APState.floor_goal = array_create(21, false);
    if (!APState.floor_goal[g])
    {
        APState.floor_goal[g] = true;
        ap_log("goal floor " + string(gf) + " beaten by guard " + string(g));
        ap_save_state();
    }
    if (goal == 0)
    {
        var n = 0;
        for (var i = 0; i < 21; i++) if (APState.floor_goal[i]) n++;
        if (n >= ap_sd("goal_guard_count", 21)) ap_goal();
    }
    else if (g == 20)
    {
        var others = true;
        for (var i = 0; i < 20; i++) if (!APState.floor_goal[i]) others = false;
        if (others && !APState.goal)
        {
            APTrueEndingNow = true;
            APState.te_pending = true;
            ap_save_state();
            ap_log("true ending: OMC beat Floor 10 after every other guard; playing the ending");
        }
    }
}

// The true_ending goal is sent once the ending's Credits come up (not before the Angel scene is done).
ap_true_ending_tick = function()
{
    if (variable_struct_exists(APState, "te_pending") && APState.te_pending && room == Credits)
    {
        APState.te_pending = false;
        ap_save_state();
        ap_goal();
    }
}

// Golden Fredsweeper (item 1100): it's in the Extras menu only once received (vanilla: the all-minigames trophy);
// beating it once is a check (location 960) when that option is on. No golden_fredsweeper_check in slot data: left alone.
ap_golden_fredsweeper_tick = function()
{
    if (ap_sd("golden_fredsweeper_check", -1) == -1 || APKey == "") return;
    if (variable_global_exists("UnlockedMinigames")) global.UnlockedMinigames[7] = ap_has_name("Golden Fredsweeper");
    if (!ap_sd("golden_fredsweeper_check", false)) return;
    with (oMinigame_GoldenFazsweep)
    {
        // Dead is only set in its first Draw (the Extras menu creates it mid-Draw): reading it before that crashes
        // the game
        var started = variable_instance_exists(id, "Dead") && variable_instance_exists(id, "TilesCleared");
        if (started && Dead && BoardSize - (Mines + TilesCleared) == 0 && !variable_instance_exists(id, "ap_won"))
        {
            ap_won = true;
            if (oAP.ap_check(oAP.AP_BASE + 960))
            {
                oAP.ap_save_state();
                oAP.ap_say("Archipelago: 1 checks sent");
            }
        }
    }
}

// Progressive Shop Discount (item 404): every copy makes every shopkeeper price 10% cheaper, up to 50%
// off (5 copies); like Clark's discount, it doesn't change what the FazEnt Rep pays. Prices: put on top of the guard's own
// GuardParameters.shop_discount, which the game's price formula (calc_price) uses for every shopkeeper (Dollie, Tipsy's
// bar, every shop's stock, Foxy's chests, ...). set_guard_parameters makes a new struct at every run start, so this
// re-applies whenever the struct or the item count changes. Clark Fixy (and the other guard abilities that set their
// own price multiplier): calc_price uses theirs instead, so the patch makes it subtract global.APDiscountOff too
// (both discounts, added).
APBonusLen = -1;
APDiscLen = -1;
global.APDiscountOff = 0;

ap_discount_copies = function()
{
    return min(ap_sd("shop_discount_max", 5), ap_count_tier(404));   // (Difficultysanity: this difficulty's)
}

ap_bonus_tick = function()
{
    if (APKey == "")
    {
        global.APDiscountOff = 0;
        APDiscLen = -1;
        return;
    }
    if (APDiscLen != array_length(APItems))
    {
        APDiscLen = array_length(APItems);
        global.APDiscountOff = ap_sd("shop_discount_step", 0.1) * ap_discount_copies();
    }
    if (!variable_global_exists("GuardParameters") || !is_struct(global.GuardParameters)) return;
    var gp = global.GuardParameters;
    if (APBonusLen == array_length(APItems) && variable_struct_exists(gp, "ap_bonus")) return;
    APBonusLen = array_length(APItems);
    if (!variable_struct_exists(gp, "ap_base")) gp.ap_base = gp.shop_discount;
    if (is_array(gp.ap_base))
    {
        // a run saved with the three-value form (tokens / discount / salvage bonus): put the other two back
        gp.starting_tokens = gp.ap_base[0];
        gp.salvage_bonus_multiplier = gp.ap_base[2];
        gp.ap_base = gp.ap_base[1];
    }
    gp.shop_discount = gp.ap_base * max(0, 1 - ap_sd("shop_discount_step", 0.1) * ap_discount_copies());
    gp.ap_bonus = true;
}

// FazEnt Representative: nothing to do. The Shop Discount works like Clark Fixy's discount, which never touches what
// the FazEnt Rep pays you (his calculate_value doesn't go through calc_price).
ap_fazent_tick = function()
{
}

// ---------------------------------------------------------------- minigames
// Received cartridges (items 2100 + id) show up in the Extras menu right away; the game itself
// unlocks a minigame there once a night starts with it in your run. With Randomize Starting Games, a shuffled cartridge
// you haven't received stays locked there (vanilla also unlocks Mangle Tangle Mania at the end of every 4LD run).
APMGUnlockLen = -1;
APMGLocked = [];   // shuffled cartridges not received yet
APMGWait = 0;      // ticks until the Hi-Score checks look again

// Minigame Score Checks: "Get an All-Time Hi-Score of ___". The All-Time Hi-Score is the game's own
// (global.HiScoresOverall, kept in the seed's save; every play anywhere raises it: Extras, Games tab, Carnie). Targets:
// slot data minigame_targets[minigame id] (data.MINIGAME_TARGETS); the first minigame_score_levels of each are checks
// (location 5200 + level*20 + id). Fredsweeper and Hare Pairs are times: at most that many seconds.
ap_hiscore_hits = function(g, target)
{
    var s = global.HiScoresOverall[g];
    if (timer_based_minigame(g)) return s <= target;
    return s >= target;
}

ap_minigame_tick = function()
{
    if (APKey == "" || ap_sd("vent_tools_with_tab", -1) == -1) return;
    if (variable_global_exists("UnlockedMinigames"))
    {
        if (APMGUnlockLen != array_length(APItems))
        {
            APMGUnlockLen = array_length(APItems);
            var got = array_create(16, false);
            for (var i = 0; i < array_length(APItems); i++)
            {
                var o = (APItems[i][0] - AP_BASE) mod 10000;   // (Difficultysanity: any difficulty's cartridge)
                if (o >= 2100 && o < 2116 && o != 2107)
                {
                    global.UnlockedMinigames[o - 2100] = true;
                    got[o - 2100] = true;
                }
            }
            APMGLocked = [];
            var sh = ap_sd("shuffled_carts", []);
            for (var i = 0; i < array_length(sh); i++) if (!got[sh[i]]) array_push(APMGLocked, sh[i]);
        }
        for (var i = 0; i < array_length(APMGLocked); i++) global.UnlockedMinigames[APMGLocked[i]] = false;
    }
    var levels = min(3, ap_sd("minigame_score_levels", 0));
    var targets = ap_sd("minigame_targets", undefined);
    if (levels <= 0 || !is_array(targets) || !variable_global_exists("HiScoresOverall")) return;
    APMGWait--;
    if (APMGWait > 0) return;
    APMGWait = 20;   // about 6 times a second (this runs in Begin and End Step)
    var sent = 0;
    for (var g = 0; g < min(16, array_length(targets)); g++)
    {
        var t = targets[g];
        if (!is_array(t)) continue;
        for (var L = 0; L < min(levels, array_length(t)); L++)
        {
            var loc = AP_BASE + 5200 + L * 20 + g;
            if (!ap_is_checked(loc) && ap_hiscore_hits(g, t[L]) && ap_check(loc)) sent++;
        }
    }
    if (sent > 0)
    {
        ap_save_state();
        ap_say("Archipelago: " + string(sent) + " checks sent");
    }
}

// The next target for a minigame (the lowest one whose check isn't done yet), or undefined. Shown in the game's own
// "SCORE TO BEAT" spot; it moves up to the next one once met.
ap_minigame_target = function(g)
{
    if (APKey == "" || g < 0) return undefined;
    var levels = min(3, ap_sd("minigame_score_levels", 0));
    var targets = ap_sd("minigame_targets", undefined);
    if (levels <= 0 || !is_array(targets) || g >= array_length(targets) || !is_array(targets[g])) return undefined;
    for (var L = 0; L < min(levels, array_length(targets[g])); L++)
    {
        if (!ap_is_checked(AP_BASE + 5200 + L * 20 + g)) return targets[g][L];
    }
    return undefined;
}

// as the game writes scores: times as a timer (the Games tab's format_as_timer(x), the Extras menu's (x, true))
ap_minigame_target_text = function(g, extras)
{
    var t = ap_minigame_target(g);
    if (is_undefined(t)) return "";
    if (!timer_based_minigame(g)) return string(t);
    return extras ? format_as_timer(t, true) : format_as_timer(t);
}

// ---------------------------------------------------------------- roaming animatronics
// With Randomize Room Cameras, the animatronics that pick a cam at random only pick cams you have (rules.py has how many
// each needs): Sparky (any cam), Electrobab (any but 6), Popgoes (2/3/7/8), Ballora (4 slices on 4 cams), Circus Baby
// (4 Bidybabs a cam), The Mimic (his 4 suit spots), M.X.E.S. (his path skips cams you don't have), and the Phony
// Boss's SHOCK! attack (his 3 cams).
ap_open_cams = function(from)
{
    var out = [];
    for (var i = 0; i < array_length(from); i++) if (!ap_cam_locked(from[i])) array_push(out, from[i]);
    return out;
}

ap_roam_tick = function()
{
    if (!ap_sd("randomize_room_cameras", false)) return;
    with (oSparky)
    {
        if (oAP.ap_cam_locked(CurrentCam))
        {
            var c1 = oAP.ap_open_cams([1, 2, 3, 4, 5, 6, 7, 8]);
            if (array_length(c1) > 0) CurrentCam = c1[irandom(array_length(c1) - 1)];
        }
    }
    with (oElectrobab)
    {
        if (TargetCam > 0 && oAP.ap_cam_locked(TargetCam))
        {
            var c2 = oAP.ap_open_cams([1, 2, 3, 4, 5, 7, 8]);
            if (array_length(c2) > 0) TargetCam = c2[irandom(array_length(c2) - 1)];
        }
    }
    with (oPopgoes)
    {
        if (TargetCam != 1 && oAP.ap_cam_locked(TargetCam))
        {
            var c3 = oAP.ap_open_cams([2, 3, 7, 8]);
            if (array_length(c3) > 0) TargetCam = c3[irandom(array_length(c3) - 1)];
        }
    }
    with (oBallora)
    {
        for (var s = 1; s <= 8; s++)
        {
            if (SliceLocations[s] != 1 || !oAP.ap_cam_locked(s)) continue;
            SliceLocations[s] = 0;
            var free = [];
            for (var f = 1; f <= 8; f++) if (SliceLocations[f] == 0 && !oAP.ap_cam_locked(f)) array_push(free, f);
            if (array_length(free) > 0) SliceLocations[free[irandom(array_length(free) - 1)]] = 1;
        }
    }
    with (oBidybab)
    {
        if (Camera > 0 && oAP.ap_cam_locked(Camera))
        {
            var spots = [];
            for (var c = 1; c <= 8; c++)
            {
                if (oAP.ap_cam_locked(c)) continue;
                for (var b = 0; b < 4; b++)
                {
                    var taken = false;
                    var me = id;
                    with (oBidybab) if (id != me && Camera == c && BabID == b) taken = true;
                    if (!taken) array_push(spots, c * 4 + b);
                }
            }
            if (array_length(spots) > 0)
            {
                var pick = spots[irandom(array_length(spots) - 1)];
                Camera = floor(pick / 4);
                BabID = pick % 4;
            }
            else
            {
                with (oBaby) BidybabsLeft--;
                instance_destroy();
            }
        }
    }
    with (oMimic)
    {
        if (!variable_instance_exists(id, "ap_roam"))
        {
            ap_roam = true;
            move_suits = method(id, oAP.ap_mimic_move_suits);
        }
    }
    with (oMXES)
    {
        if (!variable_instance_exists(id, "ap_roam"))
        {
            ap_roam = true;
            startup = method(id, oAP.ap_mxes_startup);
        }
    }
    // The Phony Boss's SHOCK! attack hides him on 3 of the 8 cams (AffectedCams, picked in its Create). Each one you
    // don't have is swapped for a cam you have that isn't picked yet, or dropped when there's none left. With no cams
    // at all, the picks stay as they are.
    with (oFredbearAttack_PowerOut)
    {
        if (PhonyMode && !variable_instance_exists(id, "ap_roam"))
        {
            ap_roam = true;
            var freeCams = array_shuffle(oAP.ap_open_cams([1, 2, 3, 4, 5, 6, 7, 8]));
            var picks = [];
            for (var k = 0; k < array_length(AffectedCams); k++)
            {
                var cam = AffectedCams[k];
                if (oAP.ap_cam_locked(cam))
                {
                    cam = -1;
                    for (var f = 0; f < array_length(freeCams); f++)
                    {
                        if (!array_contains(AffectedCams, freeCams[f]) && !array_contains(picks, freeCams[f]))
                        {
                            cam = freeCams[f];
                            break;
                        }
                    }
                }
                if (cam != -1) array_push(picks, cam);
            }
            if (array_length(picks) > 0) AffectedCams = picks;
        }
    }
}

// The Mimic's move_suits (an instance method), with his 4 spots on cams you have (vanilla when fewer than 4)
ap_mimic_move_suits = function()
{
    var PossibleCams = array_shuffle(oAP.ap_open_cams([1, 2, 3, 4, 5, 6, 7, 8]));
    if (array_length(PossibleCams) < 4) PossibleCams = array_shuffle([1, 2, 3, 4, 5, 6, 7, 8]);
    for (var i = 0; i < instance_number(oMimicSuit); i++)
    {
        var Suit = instance_find(oMimicSuit, i);
        Suit.Camera = PossibleCams[MovementPatterns[i][CurrentPosition] - 1];
    }
    CurrentPosition = (CurrentPosition + 1) % 4;
}

// M.X.E.S.'s startup (an instance method): vanilla path 3/7/8 -> 1 -> 2 (or 6 when ending on 5) -> 4/5, with the
// stops on cams you don't have left out
ap_mxes_startup = function()
{
    Speed = lerp(1, 2, global.AILevels[71] / 20);
    CamWait = lerp(3, 1, global.AILevels[71] / 20);
    Active = true;
    var firsts = oAP.ap_open_cams([3, 8, 7]);
    var ends = oAP.ap_open_cams([4, 5]);
    var EndCamera = (array_length(ends) > 0) ? ends[irandom(array_length(ends) - 1)] : -1;
    // ending on 5 also allows 6 in the middle: prefer that when 2 is missing
    if (oAP.ap_cam_locked(2) && !oAP.ap_cam_locked(6) && !oAP.ap_cam_locked(5)) EndCamera = 5;
    var mids = oAP.ap_open_cams((EndCamera == 5) ? [2, 6] : [2]);
    var MidCamera = (array_length(mids) > 0) ? mids[irandom(array_length(mids) - 1)] : -1;
    var InitialCamera = (array_length(firsts) > 0) ? firsts[irandom(array_length(firsts) - 1)] : -1;
    DestinationOrd = [];
    if (EndCamera != -1) array_push(DestinationOrd, EndCamera);
    if (MidCamera != -1) array_push(DestinationOrd, MidCamera);
    if (!oAP.ap_cam_locked(1)) array_push(DestinationOrd, 1);
    if (InitialCamera != -1) array_push(DestinationOrd, InitialCamera);
    set_destination();
    x = TargetX;
    y = TargetY;
    infect_camera();
    Size = 0;
    SizeSpeed = 0.5;
    FullSize = true;
    instance_create_depth(0, 0, 1, oMXES_Animation);
}

// At 20 guard wins the results screen sends you to the OMC unlock cutscene (it ends in unlock_guard(20)).
// When guards are items that cutscene would hand out a guard you haven't found: send his unlock check instead.
ap_skip_omc_cutscene = function(res)
{
    if (res.RoomDestination != OMCUnlock || !ap_sd("randomize_guards", true)) return;
    res.RoomDestination = title_screen();
    CondDone[20] = true;
    if (ap_sd("guard_unlock_checks", true) && ap_check(ap_loc_guard_unlock(20)))
    {
        ap_say("Check: Old Man Consequences unlocked");
        ap_save_state();
    }
    ap_log("OMC unlock cutscene skipped");
}

// ---------------------------------------------------------------- animatronic picker
// Replaces the picker's pick_choices (an instance method) with this copy. Differences from vanilla:
// only fieldable animatronics (received + requirements met) can be offered, and the rounds-ever-beaten
// salvage penalty in progress_check is gone.
ap_pick_choices = function()
{
    random_set_seed(RandomSeed);
    var ColumnLimit = 12;
    var RowLimit = 3;
    var StarterPicks = floor(lerp(3, 5, global.Difficulty / 4));
    var PerRoundPicks = lerp(1, 3, global.Difficulty / 4);
    if (guard_ability(10)) PerRoundPicks -= 0.5;
    StarterPicks += global.GuardParameters.starting_quota_increase;
    PerRoundPicks += global.GuardParameters.nightly_quota_increase;
    var AnimatronicsByNow = (StarterPicks + 1 + ceil((global.EndlessRound - 1) * PerRoundPicks)) - (array_length(global.EndlessInventory.WhackedChars) - global.EndlessInventory.MarkiplierPoints);
    AnimatronicQuota = max(AnimatronicsByNow - array_length(global.AllTimeSalvages), 0);
    var ChoiceAmount = array_length(UltraPickerChar) + (ceil(AnimatronicQuota * (guard_ability(13) ? 2 : 2.5)) + (has_upgrade(8) ? 1 : (has_upgrade(9) ? 2 : (has_upgrade(10) ? 3 : 0))));
    ChoiceAmount *= rerollMultiplier;
    ChoiceAmount = min(ChoiceAmount, ColumnLimit * RowLimit);
    RowCount = ceil(ChoiceAmount / ColumnLimit);
    if (AnimatronicQuota <= 0) ChoiceAmount = 0;
    else ChoiceAmount = ceil(ChoiceAmount / RowCount) * RowCount;
    AnimatronicList = [];
    var _Regimen = global.EndlessInventory.BobbiedotRegimen;
    random_set_seed(RandomSeed);
    FirstNewcomer = irandom_range(47, 90);
    for (var i = 0; i <= 90; i++)
    {
        if (!array_contains(global.AllTimeSalvages, i) && oAP.ap_anim_fieldable(i))
        {
            var _Progress = 0;
            if (i < 20 && global.EndlessRoundsBeaten == 0) _Progress = 2;
            else if (i > 46 && i == FirstNewcomer && global.EndlessRound == 3) _Progress = 10;
            var _Priority = irandom_range(-2, 2) + (array_contains(global.GuardParameters.boosted_animatronics, i) * 2) + (self.regimen_check(i, _Regimen) * 2) + (self.regimen_check(i, global.GuardParameters.natural_regimen) * 2) + self.ability_check(i) + _Progress + (array_contains(global.RepeatPrevention.Animatronics, i) * -2) + (array_contains(global.EndlessInventory.WhackedChars, i) * -10);
            var SalvageValue = guard_ability(26) ? AveragePrice : (guard_ability(12) ? 0 : (get_animatronic_data(i).SalvageValue / 100));
            SalvageValue *= global.GuardParameters.salvage_bonus_multiplier;
            if (guard_ability(10)) SalvageValue *= 1.25;
            if (guard_ability(25)) SalvageValue *= 2;
            if (guard_ability(24)) SalvageValue *= 0.5;
            array_push(AnimatronicList, { ID: i, Price: SalvageValue, Priority: _Priority });
        }
    }
    AnimatronicList = array_shuffle(AnimatronicList);
    array_sort(AnimatronicList, function(a, b) { return b.Priority - a.Priority; });
    Choices = [];
    array_copy(Choices, 0, AnimatronicList, 0, ChoiceAmount);
    // Fewer animatronics you can field than the choices vanilla wanted (it fills them from all 91): lay out the
    // ones actually offered, so 3 sit in one row instead of 2 + 1 (the Draw splits Choices over RowCount)
    RowCount = max(1, ceil(array_length(Choices) / ColumnLimit));
    if (PhonyMode)
    {
        Choices = [{ ID: 127, Price: 1, Priority: 999 }];
        AnimatronicQuota = 1;
        RowCount = 1;
        ChoiceAmount = 1;   // (as in the game's own code)
    }
    SelectedAnimatronics = array_create(ChoiceAmount, false);
    for (var i = 0; i < array_length(UltraPickerChar); i++) SelectedAnimatronics[i] = true;
    AnimatronicQuota = min(AnimatronicQuota, array_length(Choices));
    // Too few animatronics to offer a full quota: this floor won't be a full salvage, so it won't count for Floor
    // checks or the Goal Floor (only logged here; the night says so, ap_quota_notice).
    APShort = !PhonyMode && (array_length(global.AllTimeSalvages) + AnimatronicQuota < AnimatronicsByNow) && oAP.ap_full_salvage_matters();
    oAP.ap_log("picker: quota " + string(AnimatronicQuota) + ", " + string(array_length(Choices)) + " choices from " + string(array_length(AnimatronicList)) + " fieldable" + (APShort ? " (not a full salvage)" : ""));
}

// Full salvages only matter with Floor checks on, or the every_guard goal's Goal Floor
ap_full_salvage_matters = function()
{
    if (ap_sd("floor_top_tier", -1) >= 0) return true;
    return ap_sd("goal", 0) == 0 && ap_sd("goal_floor", -1) >= 0 && !APState.goal;
}

// ---------------------------------------------------------------- shop doors
ap_fix_shops = function(p)
{
    if (!ap_sd("randomize_shopkeepers", true)) return;
    var pool = [];
    for (var s = 0; s < 13; s++)
    {
        if (!RecvShops[s]) continue;
        if (s == 11 && !global.NuzlockeMode) continue;   // Tipsy Bird: Party mode only
        if (s == 4 && global.NuzlockeMode) continue;     // Nurse Dollie: Solo mode only
        // Nurse Dollie with nothing to sell: full lives (no heals) and none of her Archipelago items left
        if (s == 4 && lives_left() >= 3 && ap_shop_next_loc(4) == -1) continue;
        if (s == 12 && array_length(global.Upgrades) == 0) continue;   // El Chip: only trades upgrades you own
        array_push(pool, s);
    }
    var picks = [];
    var old = p.PickedShops;
    for (var i = 0; i < array_length(old); i++)
    {
        if (old[i] != 13 && array_contains(pool, old[i]) && !array_contains(picks, old[i])) array_push(picks, old[i]);
    }
    var rest = [];
    for (var i = 0; i < array_length(pool); i++) if (!array_contains(picks, pool[i])) array_push(rest, pool[i]);
    rest = array_shuffle(rest);
    var need = p.AngelMode ? 2 : 3;
    while (array_length(picks) < need && array_length(rest) > 0)
    {
        array_push(picks, rest[0]);
        array_delete(rest, 0, 1);
    }
    while (array_length(picks) > need) array_pop(picks);
    if (p.AngelMode)
    {
        while (array_length(picks) < 2) array_push(picks, 13);
        p.PickedShops = [picks[0], picks[1], 13];
    }
    else if (array_length(picks) == 0)
    {
        ap_log("no shopkeepers: skipping the shop room");
        room_goto(EndlessSelection);
        return;
    }
    else if (array_length(picks) == 1)
    {
        // one shopkeeper: centre door, the Angel's blank side walls (see ap_draw_begin / ap_draw_end)
        p.PickedShops = [picks[0], picks[0], picks[0]];
        p.ThirdShopAvailable = true;
        p.APOneDoor = true;
    }
    else if (array_length(picks) == 2)
    {
        p.PickedShops = picks;
        p.ThirdShopAvailable = false;
    }
    else
    {
        p.PickedShops = picks;
        p.ThirdShopAvailable = true;
    }
    global.RepeatPrevention.Shops = picks;
    ap_log("shops: " + json_stringify(p.PickedShops));
}

// ---------------------------------------------------------------- locked controls / cams (End Step, in nights)
APLastGoodCam = 6;
APMonitorLocked = false;

ap_locked = function(name)
{
    var lc = ap_sd("locked_controls", []);
    if (!is_array(lc) || !array_contains(lc, name)) return false;
    return !ap_has_name(name);
}

ap_cam_locked = function(n)
{
    if (n < 1 || n > 8) return false;
    if (n == 6 && !ap_sd("cam6_item", false)) return false;   // Cam 6 is only an item with Randomize Marionette
    if (!ap_sd("randomize_room_cameras", false)) return false;
    return !ap_has_name("Cam " + string(n));
}

// first cam you have (Cam 6 when nothing is locked)
ap_first_open_cam = function()
{
    if (!ap_cam_locked(6)) return 6;
    for (var c = 1; c <= 8; c++) if (!ap_cam_locked(c)) return c;
    return 6;
}

// the monitor tabs, in the game's order
APTabs = ["Cameras", "Vents", "Shop", "Games"];

// first tab you have, or "" when there's none
ap_first_open_tab = function()
{
    for (var i = 0; i < 4; i++) if (!ap_tab_locked(APTabs[i])) return APTabs[i];
    return "";
}

// A tab that opens with its first item instead of being an item, from slot data "auto_tabs":
// Games Tab (Randomize Starting Games: any cartridge, received or in this run) / Shop Tab (Randomize Night Shop Items:
// any Shop Tab item). -1 = not an auto tab in this seed, 0 = locked, 1 = open.
ap_auto_tab_open = function(tabName)
{
    var at = ap_sd("auto_tabs", undefined);
    if (!is_struct(at) || !variable_struct_exists(at, tabName)) return -1;
    var names = variable_struct_get(at, tabName);
    for (var i = 0; i < array_length(names); i++) if (ap_has_name(names[i])) return 1;
    if (tabName == "Games Tab" && variable_global_exists("EndlessInventory") && is_struct(global.EndlessInventory) && array_length(global.EndlessInventory.Cartridges) > 0) return 1;
    return 0;
}

ap_tab_locked = function(tab)
{
    var auto = -1;
    if (tab == "Cameras")
    {
        // only ever locked with Randomize Marionette: with Randomize Room Cameras it opens with your first Cam
        auto = ap_auto_tab_open("Cameras Tab");
        return (auto == -1) ? ap_locked("Cameras Tab") : (auto == 0);
    }
    if (tab == "Vents")
    {
        // opens with the Heater or Audio Lure (or is the Vents Tab item, when it isn't an auto tab)
        auto = ap_auto_tab_open("Vents Tab");
        return (auto == -1) ? ap_locked("Vents Tab") : (auto == 0);
    }
    if (tab == "Shop")
    {
        auto = ap_auto_tab_open("Shop Tab");
        return (auto == -1) ? ap_locked("Shop Tab") : (auto == 0);
    }
    if (tab == "Games")
    {
        auto = ap_auto_tab_open("Games Tab");
        return (auto == -1) ? ap_locked("Games Tab") : (auto == 0);
    }
    return false;
}

// Keys of locked tabs / room cams / Turning Around are blocked with the game's own global.BlockedInputs, so the game
// never switches to them, not even for one frame. The game clears BlockedInputs
// every End Step, so this runs in both Begin and End Step (it holds whichever order the objects run in).
ap_raw_pressed = function(idx)
{
    var k = global.Settings[0][idx];
    return (k < 6) ? mouse_check_button_pressed(k) : keyboard_check_pressed(k);
}

ap_locked_inputs = function()
{
    var out = [];
    if (ap_tab_locked("Cameras")) array_push(out, 21);   // "Hotkey - Camera System"
    if (ap_tab_locked("Vents")) array_push(out, 22);     // "Hotkey - Vents System"
    if (ap_tab_locked("Shop")) array_push(out, 23);
    if (ap_tab_locked("Games")) array_push(out, 24);
    for (var c = 1; c <= 8; c++) if (ap_cam_locked(c)) array_push(out, 12 + c);   // "Hotkey - Cam 0c" = 13..20
    if (ap_locked("Turning Around")) array_push(out, 12);
    return out;
}

ap_block_locked_inputs = function()
{
    var li = ap_locked_inputs();
    for (var i = 0; i < array_length(li); i++) global.BlockedInputs[li[i]] = true;
}

// Locks are re-applied every frame, so anything the game writes into global.Tools (power outages, DJ Music
// Man's 1/30 door override, ...) can never leave a locked tool usable.
ap_controls_enforce = function()
{
    ap_roam_tick();
    // a locked tab's or cam's key with the monitor up: the game's "can't use that" sound, like a locked door
    if (global.CamUp)
    {
        var li = ap_locked_inputs();
        for (var i = 0; i < array_length(li); i++)
        {
            if (li[i] != 12 && ap_raw_pressed(li[i]))
            {
                audio_play_sound(sfxError, 10, false);
                break;
            }
        }
    }
    var split = ap_sd("split_doors", true);
    if (split ? ap_locked("Left Door") : ap_locked("Doors"))
    {
        global.Tools.Doors[0] = infinity;
        global.Doors[0] = false;
    }
    if (split ? ap_locked("Right Door") : ap_locked("Doors"))
    {
        global.Tools.Doors[1] = infinity;
        global.Doors[1] = false;
    }
    if (ap_locked("Mask")) global.Tools.Mask = infinity;
    if (ap_locked("Flashlight"))
    {
        global.Tools.Flashlight = infinity;
        global.Flashlight = false;
    }
    if (ap_locked("Audio Lure"))
    {
        global.Tools.AudioLure[0] = infinity;
        global.Tools.AudioLure[1] = infinity;
    }
    if (ap_locked("Turning Around"))
    {
        // the game's "can't use that" sound, like a locked door or mask
        if (ap_raw_pressed(12) && !global.CamUp) audio_play_sound(sfxError, 10, false);   // (input 12 is blocked)
        global.TurnedAround = false;
        global.PanelUp = false;
    }
    // monitor tabs, Heater and Controlled Shock buttons: moved off-screen (they don't exist for the player)
    with (oCamButtonSpecial)
    {
        var hide = other.ap_tab_locked(Text);
        if (Text == "Heater (HOLD)" && other.ap_locked("Heater"))
        {
            hide = true;
            if (global.Heater)
            {
                global.Heater = false;
                audio_stop_sound(sfxHeater);
            }
        }
        if (Text == "Controlled Shock" && other.ap_locked("Controlled Shock")) hide = true;
        if (hide)
        {
            y = BaseY + 720;
            ap_hidden = true;
        }
        else if (variable_instance_exists(id, "ap_hidden") && ap_hidden)
        {
            // the tab buttons never move by themselves, so a button hidden at the start of the night is put back
            // here once its item comes in; the Heater / Shock buttons place themselves every Step anyway
            ap_hidden = false;
            y = BaseY;
        }
    }
    // No monitor tab at all yet (Randomize Marionette): the monitor doesn't come up; the game's own "disabled" state
    // plays its error sound. Put back as soon as a tab opens.
    var firstTab = ap_first_open_tab();
    if (firstTab == "")
    {
        global.Tools.Camera = infinity;
        global.CamUp = false;
        APMonitorLocked = true;
    }
    else if (APMonitorLocked)
    {
        if (global.Tools.Camera == infinity) global.Tools.Camera = 0;
        APMonitorLocked = false;
    }
    if (ap_cam_locked(APLastGoodCam)) APLastGoodCam = ap_first_open_cam();
    if (firstTab != "" && ap_tab_locked(global.MonitorSystem))   // switched by hotkey, or Cameras locked
    {
        global.MonitorSystem = firstTab;
        if (firstTab == "Cameras") global.Cam = APLastGoodCam;
    }
    // room cams
    with (oCamButton)
    {
        if (other.ap_cam_locked(CamNumber)) y = BaseY + 720;
    }
    if (global.MonitorSystem == "Cameras")
    {
        if (ap_cam_locked(global.Cam))
        {
            global.Cam = APLastGoodCam;
            global.SavedCam = APLastGoodCam;
        }
        else if (global.Cam >= 1)
        {
            APLastGoodCam = global.Cam;
        }
    }
    // Foxy.EXE never fakes a tab you don't have (it could never be cleared)
    if (ap_tab_locked("Cameras")) with (oFoxyEXE_FakeCamButton) instance_destroy();
    if (ap_tab_locked("Vents")) with (oFoxyEXE_FakeVentButton) instance_destroy();
    if (ap_tab_locked("Shop")) with (oFoxyEXE_FakeShopButton) instance_destroy();
    if (ap_tab_locked("Games")) with (oFoxyEXE_FakeMinigameButton) instance_destroy();
    // FredTV / FredTV+ (and Billy's): clicking a TV cycles global.TVCam[0/1] through 1-8; skip locked cams in the
    // direction it was turned (cam 6 is never locked, so there is always one to land on)
    if (variable_global_exists("TVCam") && is_array(global.TVCam))
    {
        for (var k = 0; k < min(2, array_length(global.TVCam)); k++)
        {
            var c = global.TVCam[k];
            if (ap_cam_locked(c))
            {
                var dir = 1;
                var last = APLastTV[k];
                if (last != -1 && (c - last == -1 || c - last == 7)) dir = -1;
                var tries = 0;
                while (ap_cam_locked(c) && tries < 8)
                {
                    c += dir;
                    if (c > 8) c = 1;
                    if (c < 1) c = 8;
                    tries++;
                }
                global.TVCam[k] = c;
            }
            APLastTV[k] = global.TVCam[k];
        }
    }
}
APLastTV = [-1, -1];

// ---------------------------------------------------------------- shopkeeper AP items (the rest is in ap_shop.gml)
// Next unchecked AP slot of this shopkeeper (slot data any_difficulty_checks: the one set, location 6300 + shop*10 +
// slot; else the current difficulty's, capped at the top tier), or -1.
ap_shop_next_loc = function(sid)
{
    var n = ap_sd("shopkeeper_checks", 0);
    var slots = ap_sd("shop_slots", undefined);
    if (is_array(slots) && sid >= 0 && sid < array_length(slots)) n = slots[sid];
    if (n <= 0) return -1;
    var base = ap_sd("any_difficulty_checks", false) ? AP_BASE + 6300
        : AP_BASE + 1000 + min(max(global.Difficulty, 0), ap_sd("shopkeeper_top_tier", 0)) * 200;
    for (var slot = 1; slot <= n; slot++)
    {
        var loc = base + sid * 10 + slot;
        if (!ap_is_checked(loc)) return loc;
    }
    return -1;
}

// LolzHax: only offers animatronics whose requirements you meet (received or not: he gives no sticker).
ap_lolz_summon_list = function()
{
    var Summonables = [];
    var FullRoster = global.FourLayersDownMode || (global.ShuffleMode && numbered_night());
    for (var i = 0; i <= (FullRoster ? 90 : 46); i++)
    {
        if (!character_active(i) && instance_exists(get_animatronic_object(i)) && oAP.ap_anim_beatable(i)) array_push(Summonables, i);
    }
    repeat (min(3, array_length(Summonables)))
    {
        var IDToAdd = irandom(array_length(Summonables) - 1);
        array_push(SummonList, Summonables[IDToAdd]);
        array_delete(Summonables, IDToAdd, 1);
    }
}

// The King's Prize check: 950; Difficultysanity: one per difficulty, 5600 + the run's difficulty
ap_kp_loc = function()
{
    if (!ap_sd("difficultysanity", false)) return AP_BASE + 950;
    return AP_BASE + 5600 + clamp(global.Difficulty, 0, ap_sd("ds_top_tier", 0));
}

// King's Prize: one Archipelago outcome, King's Prize Chance % of every spin (Midas Touch or not), gone once won.
ap_kings_prize = function(kp)
{
    // "Bad luck! An animatronic has been summoned" only summons ones whose requirements you meet (logic).
    if (kp.ItemChosen.Image == 9 && !ap_anim_beatable(kp.AnimatronicToSummon))
    {
        var pool = [];
        for (var a = 0; a <= 90; a++)
        {
            if (instance_exists(get_animatronic_object(a)) && !character_active(a) && ap_anim_beatable(a)) array_push(pool, a);
        }
        if (array_length(pool) > 0) kp.AnimatronicToSummon = pool[irandom(array_length(pool) - 1)];
        else kp.ItemChosen = { Description: "Bad luck! You win nothing.", Image: 0, Likelihood: 20, Function: function() { } };
        kp.CurrentImage = kp.ItemChosen.Image - 5;
    }
    var loc = ap_kp_loc();
    if (!ap_sd("kings_prize_check", false) || ap_is_checked(loc)) return;
    var w = ap_sd("kings_prize_chance", -1);
    if (w < 0)
    {
        // seeds from before King's Prize Chance: a weight against the vanilla wheel's ~55 good + 45 bad
        w = ap_sd("kings_prize_weight", 10);
        w = 100 * w / (55 + 45 * (has_upgrade(48) ? 0 : 1) + w);
    }
    if (random(100) < w)
    {
        kp.ItemChosen = { Description: "Score! You won " + ap_item_name(loc) + "!", Image: 2, Likelihood: w, Function: function() { audio_play_sound(sfxBitCollect, 10, false); oAP.ap_shop_bought({ APLoc: oAP.ap_kp_loc() }); } };
        kp.CurrentImage = kp.ItemChosen.Image - 5;
        kp.APPrize = true;
        ap_log("King's Prize: AP outcome chosen");
    }
}

// ---------------------------------------------------------------- filler, traps, DeathLink
// Every received filler/trap goes into APState.queue (persisted). Night effects wait for a night; run effects
// (money, Ultras, heals) apply anywhere in a run. A received DeathLink is a jumpscare like the Jumpscare Trap's.
// APLinkDeath: the jumpscare in progress came from a received DeathLink, so the death it causes is never sent out.
APLinkDeath = false;

APNightFrames = 0;

// in a night, and the night has been running for 3 s (nothing hits you before you've seen the office)
ap_in_night = function()
{
    return room == Office && instance_exists(oCamera) && !instance_exists(oJumpscare) && global.FourLayersDownMode && APNightFrames >= 180;
}

ap_in_run = function()
{
    return global.FourLayersDownMode && (room == Office || room == EndlessShopSelection || room == EndlessShop || instance_exists(oEndless_AnimatronicPicker));
}

ap_queue_effects = function()
{
    if (!variable_struct_exists(APState, "applied")) APState.applied = 0;
    if (!variable_struct_exists(APState, "queue")) APState.queue = [];
    for (var i = APState.applied; i < array_length(APItems); i++)
    {
        var o = (APItems[i][0] - AP_BASE) mod 10000;   // (a Difficultysanity Ultra: its plain id)
        if ((o >= 700 && o < 716) || (o >= 800 && o < 807)) array_push(APState.queue, o);
        // Randomize Rockstar Shops: a received Ultra comes with one free copy (2200 + Ultra id)
        if (o >= 2200 && o < 2212 && o != 2209) array_push(APState.queue, o);
    }
    APState.applied = array_length(APItems);
}

// A jumpscare that costs a life (the Jumpscare Trap, a received DeathLink). The game's own jumpscare() decides whether
// it lands: a Beartrap / Ultra Beartrap or the Ultra Gift Box blocks it like any other (and a Beartrap is used up).
// It only lands if it made an oJumpscare; fromLink marks that death as the DeathLink's (APLinkDeath).
ap_lose_a_life = function(why, fromItem = false, fromLink = false)
{
    jumpscare(16);
    var landed = instance_exists(oJumpscare);
    if (landed && fromLink) APLinkDeath = true;
    if (fromItem) ap_say_item(why + (landed ? "" : " (blocked!)"));
    else ap_say(why + (landed ? "" : " (blocked!)"));
}

// returns true when the effect was used up
ap_apply_effect = function(o)
{
    var night = ap_in_night();
    var run = ap_in_run();
    // Randomize Rockstar Shops: a received Ultra's free copy (2200 + Ultra id)
    if (o >= 2200 && o < 2212)
    {
        if (!run) return false;
        acquire_consumable(o - 2200);
        var ucd = get_consumables(o - 2200);
        ap_say_item("Archipelago: free" + ucd.Name);
        return true;
    }
    switch (o)
    {
        case 700: if (!night) return false; global.Power += 10; ap_say_item("Archipelago: +10% power"); return true;
        case 701: if (!night) return false; global.Power += 25; ap_say_item("Archipelago: +25% power"); return true;
        case 702: if (!night) return false; global.Power += max(0, 100 - global.Power); ap_say_item("Archipelago: full power"); return true;
        case 703: case 704: case 705: case 706: case 707:
            if (!night) return false;
            var toks = [1, 5, 10, 25, 50];
            global.Tokens += toks[o - 703];
            ap_say_item("Archipelago: +" + string(toks[o - 703]) + " tokens");
            return true;
        case 708: case 709: case 710: case 711: case 712: case 713:
            if (!run) return false;
            var cash = [0.1, 1, 5, 10, 25, 50];
            earn_money(cash[o - 708]);
            ap_say_item("Archipelago: +$" + string_format(cash[o - 708], 1, 2));
            return true;
        case 714:
            if (!run) return false;
            var ultras = [0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11];   // never 9, the Ultra Deathcoin
            var u = ultras[irandom(array_length(ultras) - 1)];
            acquire_consumable(u);
            var cdata = get_consumables(u);
            ap_say_item("Archipelago: free" + cdata.Name);
            return true;
        case 715:
            if (!run) return false;
            if (global.NuzlockeMode) { ap_say_item("Archipelago: lives restored"); return true; }   // Solo mode only
            while (array_length(global.Lives) < 3) array_push(global.Lives, global.Guard);
            ap_say_item("Archipelago: lives restored");
            return true;
        case 800:   // Summon Trap
            if (!night) return false;
            // Any animatronic you can beat with what you have, received or not (like LolzHax and the King's Prize: a
            // summon gives no sticker). Received ones alone are usually all in the night already.
            var pool = [];
            for (var a = 0; a <= 90; a++)
            {
                if (!character_active(a) && instance_exists(get_animatronic_object(a)) && ap_anim_beatable(a)) array_push(pool, a);
            }
            if (array_length(pool) > 0)
            {
                var s = pool[irandom(array_length(pool) - 1)];
                reverb_sound(global.SelectionLines[s], 0, 0, false, 1);   // as the game's own summons do
                global.AILevels[s] = 10;
                array_push(global.SummonedAnimatronics, s);
                ap_say_item("Trap!Summoned " + global.Descriptions[s][0] + "!");
            }
            else ap_say_item("Trap!Summoned nobody :(");
            return true;
        case 801: if (!night) return false; global.Power = max(0, global.Power - 20); ap_say_item("Trap!Power drain"); return true;
        case 802: if (!night) return false; global.Temperature = min(global.Temperature + 8, 35); ap_say_item("Trap!Heat spike"); return true;
        case 803: if (!night) return false; ap_lose_a_life("Trap! Jumpscared!", true); return true;
        case 804:   // Fake Audio Cues Trap (ap_traps.gml)
            if (!night) return false;
            ap_fakecue_start();
            return true;
        case 805:
            if (!night) return false;
            var tools = [];
            if (global.Tools.Doors[0] != infinity) array_push(tools, 0);
            if (global.Tools.Doors[1] != infinity) array_push(tools, 1);
            if (global.Tools.Mask != infinity) array_push(tools, 2);
            if (global.Tools.Flashlight != infinity) array_push(tools, 3);
            if (global.Tools.Fan != infinity) array_push(tools, 4);
            if (array_length(tools) > 0)
            {
                var t = tools[irandom(array_length(tools) - 1)];
                var names = ["Left Door", "Right Door", "Mask", "Flashlight", "Fan"];
                if (t == 0) { global.Tools.Doors[0] = max(global.Tools.Doors[0], 1200); global.Doors[0] = false; }
                if (t == 1) { global.Tools.Doors[1] = max(global.Tools.Doors[1], 1200); global.Doors[1] = false; }
                if (t == 2) global.Tools.Mask = max(global.Tools.Mask, 1200);
                if (t == 3) global.Tools.Flashlight = max(global.Tools.Flashlight, 1200);
                if (t == 4) { global.Tools.Fan = max(global.Tools.Fan, 1200); global.Fan = 0; }
                ap_say_item("Trap!" + names[t] + " disabled for 20 s");
            }
            return true;
        case 806:   // Rodney Trap: Rodney's friend shows up, wherever you are (ap_traps.gml)
            APState.rodney = true;
            APRodInNight = false;
            ap_log("Rodney trap: his friend is here");
            return true;
        case 900:   // received DeathLink
            if (!night) return false;
            ap_lose_a_life("Deathlink received!", false, true);
            return true;
    }
    return true;
}

ap_effects_tick = function()
{
    if (!variable_struct_exists(APState, "queue")) return;
    var q = APState.queue;
    if (array_length(q) == 0) return;
    // one effect per frame keeps notifications readable; a death ends the processing for this frame
    for (var i = 0; i < array_length(q); i++)
    {
        if (ap_apply_effect(q[i]))
        {
            array_delete(q, i, 1);
            ap_save_state();
            break;
        }
    }
}

ap_deathlink_receive = function(arr)
{
    if (!is_array(arr) || !ap_sd("death_link", false)) return;
    if (!variable_struct_exists(APState, "dl_seen")) APState.dl_seen = 0;
    if (!variable_struct_exists(APState, "queue")) APState.queue = [];
    for (var i = 0; i < array_length(arr); i++)
    {
        var e = arr[i];
        if (e.n > APState.dl_seen)
        {
            APState.dl_seen = e.n;
            array_push(APState.queue, 900);
            ap_say("Deathlink from " + string(e.source) + (e.cause == "" ? "" : (": " + string(e.cause))));
        }
    }
    ap_save_state();
}

// A 4LD life is lost in oGameOver's Create (it pops global.Lives into GuardsWhoDied). Barrier Booze (BoozeBlocked)
// takes the death instead and pops nothing; for Death Link it counts as a lost life all the same. A death a
// received DeathLink caused is never sent back out: not the life (every_life), and not the run it ends (run_end).
// Any other death is sent, a Jumpscare Trap's too.
ap_on_game_over = function(go)
{
    if (global.Night != "Endless") return;
    // Mary's unlock condition: a run lost after it was won
    if (lives_left() == 0 && ap_run_won()) unlock_guard(17);
    var fromLink = APLinkDeath;
    APLinkDeath = false;   // (this game over is that jumpscare's, whether or not a life was lost)
    var lost = variable_instance_exists(go, "GuardsWhoDied") ? array_length(go.GuardsWhoDied) : 0;
    if (variable_instance_exists(go, "BoozeBlocked") && go.BoozeBlocked) lost = max(lost, 1);
    if (lost <= 0 || fromLink) return;
    if (ap_sd("death_link", false) && (ap_sd("death_link_send", 0) == 1 || lives_left() == 0))
    {
        APState.deaths++;
        APOutDirty = true;
        ap_log("DEATH sent (lives left " + string(lives_left()) + ")");
    }
}

// ---------------------------------------------------------------- per-instance hooks (Begin + End Step)
// APMidJumpscare: a jumpscare has been playing this night and no game over came of it. If the night is won like
// that (the clock hit 6 AM mid-jumpscare: 4LD goes straight from the Office to NightClear_Endless), William's unlock
// condition is met on any floor (vanilla: round 10 only; see the night clear below).
APMidJumpscare = false;
ap_hooks = function()
{
    if (!ap_active()) return;
    if (room == Office && instance_exists(oJumpscare)) APMidJumpscare = true;
    if (instance_exists(oGameOver) || (room != Office && room != NightClear_Endless)) APMidJumpscare = false;
    ap_shop_hooks();
    ap_rock_tick();
    ap_fakecue_tick();
    ap_rodney_tick();
    with (oShopItem_KingsPrize)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            oAP.ap_kings_prize(id);
        }
    }
    with (oGameOver)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            oAP.ap_on_game_over(id);
        }
    }
    with (oLolzHax)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            generate_summon_list = method(id, oAP.ap_lolz_summon_list);
        }
    }
    // The Ultra item that adds an animatronic to the picker: the game lists every animatronic you've seen, and the AP
    // save counts all of them as seen, so it lists only the ones the picker could offer (received + beatable)
    with (oShopItemUltra_Picker)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            generate_selection_list = method(id, function()
            {
                Killables = [];
                for (var i = 0; i < 90; i++)
                {
                    if (!array_contains(global.AllTimeSalvages, i) && oAP.ap_anim_fieldable(i)) array_push(Killables, i);
                }
            });
        }
    }
    with (oEndless_AnimatronicPicker)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            pick_choices = method(id, oAP.ap_pick_choices);
            pick_choices();
        }
    }
    with (oEndless_ShopPickerRoom)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            oAP.ap_fix_shops(id);
        }
    }
    with (oEndless_ModePicker)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            // Daily Challenge is off in Archipelago: the game doesn't draw or handle its tile (only tiles up to
            // array_length(OptionTitles) exist); ap_draw_end.gml draws it as a locked tile with our own text.
            UnlockedArray[2] = false;
            if (array_length(OptionTitles) > 2) array_resize(OptionTitles, 2);
        }
    }
    // "Continue your run?" for a run below the Difficulty Gate (an old blank run file, see ap_switch_save): start a
    // new run instead, as the game does when there's nothing to continue
    with (oEndless_NewOrContinue)
    {
        // (own flag name: instance_change keeps variables, and the mode picker's hook checks ap_done)
        if (!variable_instance_exists(id, "ap_noc_done"))
        {
            ap_noc_done = true;
            if (global.CanContinue && oAP.ap_below_min_difficulty(global.Difficulty))
            {
                oAP.ap_log("blank/locked run file (difficulty " + string(global.Difficulty) + "): new run");
                initialize_endless_data();
                save_endless_data(EndlessSelection, false);
                instance_change(oEndless_ModePicker, true);
            }
        }
    }
    with (oEndless_DifficultyPicker)
    {
        // a new run was just started (vanilla set lives, money and the guard's kit during its Draw). Its Back
        // button also sets Confirmed; only starting a run sets alarm[0] (the voice line, then the shop hallway).
        if (Confirmed && alarm[0] > 0 && !variable_instance_exists(id, "ap_run_started"))
        {
            ap_run_started = true;
            oAP.ap_on_run_start();
        }
        if (!Confirmed)
        {
            if (SelectedGuard >= 21)
            {
                SelectedGuard = -1;
                oAP.ap_say("Not currently supported for Archipelago");
            }
            if (oAP.ap_active() && (oAP.ap_below_min_difficulty(global.Difficulty) || oAP.ap_ds_guard_locked(global.Difficulty)))
            {
                // below the Difficulty Gate, or (Difficultysanity) the picked guard isn't yours on this difficulty
                // (its button says Locked)
                global.Difficulty = -1;
            }
        }
    }
    with (oNightClear_Endless)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            if (oAP.APMidJumpscare)
            {
                oAP.APMidJumpscare = false;
                unlock_guard(11);   // William: a night won mid-jumpscare, any floor
            }
            oAP.ap_on_floor_clear();   // Floor Checks (global.EndlessRound is still the floor just cleared)
            // a night won in a run that's already won: its Stickers and their checks
            if (oAP.ap_run_won()) oAP.ap_won_night_stickers();
            // true_ending without omc_free: OMC just beat Floor 10 after every other guard: this run's checks now (no
            // results screen on this path), then straight into the ending, as vanilla does for OMC's first win
            // (the Angel's Sanctum as OMC, the Angel, Credits; the goal goes out at Credits)
            if (oAP.APTrueEndingNow)
            {
                oAP.APTrueEndingNow = false;
                oAP.ap_on_results({ Victory: true });
                DestinationRoom = EndlessShopOMC;
                global.EndlessRound++;
                save_endless_data(DestinationRoom);
                global.EndlessRound--;
            }
            // True Ending: OMC wins on the Goal
            // Difficulty or higher, on round 10 or by running out of animatronics: this run's checks now (there's no
            // results screen on this path), then the Angel's door, as for any first win; the goal goes out at Credits
            else if (oAP.ap_omc_ending_now() && (DestinationRoom == EndlessShopSelection_FinalNight || DestinationRoom == EndlessResults
                     || (DestinationRoom == EndlessShopSelection && oAP.ap_sd("out_of_animatronics_win", true) && oAP.ap_out_of_animatronics())))
            {
                oAP.ap_on_results({ Victory: true });
                oAP.APState.te_pending = true;
                oAP.ap_save_state();
                DestinationRoom = EndlessShopSelection_FinalNight;
                global.EndlessRound++;
                save_endless_data(DestinationRoom);
                global.EndlessRound--;
                oAP.ap_log("true ending: OMC won on the Difficulty Gate; the Angel's door is next");
            }
            // Angel visits (option Skip Angel off): a guard's first won run in this seed visits the
            // Angel like the normal game's first win (the Angel's door, then the Angel, then the results screen), on
            // any win, an Out of Animatronics one too, not just round 10. This run's checks go out now, before it.
            else if (oAP.ap_angel_visit_now() && (DestinationRoom == EndlessShopSelection_FinalNight || DestinationRoom == EndlessResults
                     || (DestinationRoom == EndlessShopSelection && oAP.ap_sd("out_of_animatronics_win", true) && oAP.ap_out_of_animatronics())))
            {
                if (DestinationRoom == EndlessShopSelection) oAP.ap_say("No animatronics left to add. You win the run!");
                oAP.ap_on_results({ Victory: true });
                DestinationRoom = EndlessShopSelection_FinalNight;
                global.EndlessRound++;
                save_endless_data(DestinationRoom);
                global.EndlessRound--;
                oAP.ap_log("angel visit: guard " + string(global.Guard) + "'s first win, round " + string(global.EndlessRound));
            }
            // A run that's already been won: no more results screens or "no animatronics left"; it just
            // carries on, like vanilla nights 11+, skipped salvages and all
            else if (oAP.ap_run_won() && (DestinationRoom == EndlessShopSelection_FinalNight || DestinationRoom == EndlessResults))
            {
                DestinationRoom = EndlessShopSelection;
                global.EndlessRound++;
                save_endless_data(DestinationRoom);
                global.EndlessRound--;
            }
            // Otherwise the results screen after round 10, never the Angel's Sanctum (only the true ending
            // visits the Angel, unless Skip Angel is off, above).
            else if (DestinationRoom == EndlessShopSelection_FinalNight)
            {
                DestinationRoom = EndlessResults;
                global.EndlessRound++;
                save_endless_data(DestinationRoom);
                global.EndlessRound--;
            }
            // Out of Animatronics Win (option, default on): no animatronic left that could join the run = the
            // run is won on this floor (the results screen, a normal victory; no later floors). Not once the run
            // is already won (above).
            else if (DestinationRoom == EndlessShopSelection && !oAP.ap_run_won() && oAP.ap_sd("out_of_animatronics_win", true) && oAP.ap_out_of_animatronics())
            {
                DestinationRoom = EndlessResults;
                global.EndlessRound++;
                save_endless_data(DestinationRoom);
                global.EndlessRound--;
                oAP.ap_say("No animatronics left to add. You win the run!");
                oAP.ap_log("out of animatronics: run won on round " + string(global.EndlessRound));
            }
        }
    }
    with (oEndlessResults)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            oAP.ap_on_results(id);
            // the game's "Continue to Round 11" button: an Out of Animatronics win can come before round 10, so it
            // names the real next round (global.EndlessRound is already the next one here; 11 after round 10)
            ButtonTitles[2] = "Continue to Round " + string(global.EndlessRound);
            // No "Visit Angel" / "View Credits" row until the seed's goal is done (nobody visits the
            // Angel before that; the true ending visits it by itself). The game's own layout for that row being off.
            ShowAngelButton = oAP.APState.goal;
            oAP.ap_omc_unlock_route(id);
        }
    }
    with (oResultsWindow_Endless)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            oAP.ap_omc_unlock_route(id);
        }
    }
    // Fiona's Any Door / the Ultra Doorway: shopkeepers you haven't found are greyed out
    // Randomize Night Shop Items: the Shop Tab only has the ones you've found. Its buttons and the Games tab's list
    // are made once, when the night starts, so anything received mid-night is put in by hand.
    with (oCameraUI)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            APShopHeld = [];   // the night shop items you don't have yet, as the game made them
            var ns = oAP.ap_sd("night_shop_locked", []);
            if (is_array(ns))
            {
                with (oCamButtonShopItem)
                {
                    if (array_contains(ns, Text) && !oAP.ap_has_name(Text))
                    {
                        array_push(other.APShopHeld, { Text: Text, Description: Description, Price: Price, Stock: Stock,
                            MimicItem: variable_instance_exists(id, "MimicItem") ? MimicItem : undefined, x: x, y: y, depth: depth });
                        instance_destroy();
                    }
                }
            }
            APCartsKnown = (global.Night == "Endless" && is_struct(global.EndlessInventory)) ? array_concat([], global.EndlessInventory.Cartridges) : [];
        }
        for (var i = array_length(APShopHeld) - 1; i >= 0; i--)
        {
            var h = APShopHeld[i];
            if (!oAP.ap_has_name(h.Text)) continue;
            with (instance_create_depth(h.x, h.y, h.depth, oCamButtonShopItem))
            {
                Text = h.Text;
                Description = h.Description;
                Price = h.Price;
                Stock = h.Stock;
                if (!is_undefined(h.MimicItem)) MimicItem = h.MimicItem;
            }
            array_delete(APShopHeld, i, 1);
            oAP.ap_log("night shop: " + h.Text + " put in mid-night");
        }
        if (global.Night == "Endless" && is_struct(global.EndlessInventory))
        {
            var carts = global.EndlessInventory.Cartridges;
            for (var i = 0; i < array_length(carts); i++)
            {
                var c = carts[i];
                if (array_contains(APCartsKnown, c)) continue;
                array_push(APCartsKnown, c);
                var g = c;
                if (global.GuardParameters.randomize_minigames)
                {
                    // that guard's cartridges are random games (oCameraUI Create): a random one not there yet
                    var free = [];
                    for (var m = 0; m < 16; m++) if (m != 7 && !array_contains(AvailableMinigames, m)) array_push(free, m);
                    g = (array_length(free) > 0) ? free[irandom(array_length(free) - 1)] : -1;
                }
                if (g >= 0 && !array_contains(AvailableMinigames, g) && array_length(AvailableMinigames) < 16)
                {
                    array_push(AvailableMinigames, g);
                    global.UnlockedMinigames[g] = true;
                    oAP.ap_log("games tab: cartridge " + string(c) + " put in mid-night");
                }
            }
        }
    }
    with (oUltraDoorwayMenu)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            if (oAP.ap_sd("randomize_shopkeepers", true))
            {
                for (var i = 0; i < array_length(Choices); i++)
                {
                    var sid = Choices[i].ShopID;
                    if (sid >= 0 && sid < 13 && !oAP.RecvShops[sid]) Available[i] = false;
                }
            }
        }
    }
    if (room == EndlessSelection && APKey == "")
    {
        room_goto(TitleScreen4LD);
    }
}

// No "TROPHY UNLOCKED!" popups. The trophies themselves still unlock (Extras >
// Trophies); "NEW GUARD UNLOCKED!" stays. End Step + Draw End, before oSuperGameManager's Draw GUI shows the queue.
ap_drop_trophy_popups = function()
{
    for (var q = array_length(global.TrophyQueue) - 1; q >= 0; q--)
    {
        if (global.TrophyQueue[q].UnlockType == "Trophy") array_delete(global.TrophyQueue, q, 1);
    }
}

// ---------------------------------------------------------------- title (Begin + End Step, always)
// The Archipelago build always opens on the Four Layers Down title and never leaves it for the base game:
// the warning screen goes there instead of the base title, and the 4LD menu has no "Play Frickbear's 3".
// It never offers the game's transfer of save data from an older version (oSaveDataTransfer, which runs
// records_data_transfer on "yes"): an Archipelago save only holds its own seed's progress. The older version's save
// is in the same folder as this build's, so on a first boot the game would otherwise offer it.
ap_title_hooks = function()
{
    if (room == WarningScreen && instance_exists(oWarningScreen) && input_check_pressed(0))
    {
        // what the warning screen does on Space, minus its room_goto(TitleScreenMap) and its transfer offer
        audio_play_sound(sfxClick, 10, false);
        apply_settings(false);
        instance_destroy(oWarningScreen);
        room_goto(TitleScreen4LD);
    }
    if (instance_exists(oSaveDataTransfer))
    {
        // the transfer offer, however it was opened: closed before its Draw can run the transfer
        instance_destroy(oSaveDataTransfer);
        room_goto(TitleScreen4LD);
    }
    // Extras: no Boss Rematch or Building Viewer. Its menu lists them only while these are true, and stops at the first
    // one that isn't.
    with (oExtras)
    {
        BossMenuUnlocked = false;
        BuildingViewerUnlocked = false;
    }
    if (room == TitleScreenMap)
    {
        // any other way onto the base title (none known) also ends up on the 4LD one
        audio_stop_sound(musTitleScreen);
        room_goto(TitleScreen4LD);
    }
    if (room == TitleScreen4LD)
    {
        if (audio_is_playing(musTitleScreen)) audio_stop_sound(musTitleScreen);
        with (oTitleMenu)
        {
            for (var i = array_length(CurrentOptions) - 1; i >= 0; i--)
            {
                // and no Custom Night: it has no checks
                if (is_string(CurrentOptions[i]) && (CurrentOptions[i] == "Play Frickbear's 3" || CurrentOptions[i] == "Custom Night"))
                {
                    array_delete(CurrentOptions, i, 1);
                    if (SelectedOption >= array_length(CurrentOptions)) SelectedOption = 0;
                }
            }
            // Extras from the first boot (you've played the base game). The game only lists it
            // once you have its trophy (a first full run); where it would be: just before Options.
            if (variable_instance_exists(id, "CurMenu") && CurMenu == "Title" && !array_contains(CurrentOptions, "Extras"))
            {
                var at = -1;
                for (var i = 0; i < array_length(CurrentOptions); i++) if (CurrentOptions[i] == "Options") at = i;
                if (at >= 0)
                {
                    array_insert(CurrentOptions, at, "Extras");
                    if (SelectedOption >= at) SelectedOption++;
                }
            }
        }
    }
}

ap_log("oAP created");
