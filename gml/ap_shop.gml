// =====================================================================
//  Shopkeeper Archipelago items (part of oAP Create; ap_patch.csx appends this file to ap_create.gml).
//
//  The AP item is a real entry in each shop's own stock list, drawn with the AP item sprite:
//    Rockstar Freddy / Bonnie / Chica, The Bobbiedots: sold like the rest (price = average of the others)
//    Rockstar Foxy: an "Archipelago Chest" (AP item / treasure / trap), stays in stock for good
//    Nurse Dollie: price of a 1-life heal      Browboy: average over ALL animatronics
//    Morse: price of the jump backwards        FazEnt Rep: a free tile in his grid (he pays nothing)
//    Eleanor: one challenge's reward           El Chip: one of his trades
//    Carnie: extra reward for beating Medium   Tipsy Bird: her gift instead of the Barrier Booze
//  It works by swapping the shop objects' own instance methods (generate_inventory, draw_everything) for
//  copies of the vanilla code with the AP parts added. No vanilla code entry is recompiled.
// =====================================================================

// ---------------------------------------------------------------- the AP icon
// The sprites (ap\art\*.png) are put in here as base64 by ap_patch.csx at build time.
ap_load_png = function(b64, fname, w, h)
{
    if (string_length(b64) < 20) return -1;
    var path = "ap/" + fname;
    var b = buffer_base64_decode(b64);
    buffer_save(b, path);
    buffer_delete(b);
    var spr = sprite_add(path, 1, false, false, w div 2, h div 2);
    if (spr == -1) ap_log("could not load " + fname);
    return spr;
}
APItemSpr = ap_load_png("@@AP_ITEM_32@@", "ap_item_32.png", 32, 32);
// The King's Prize wheel is in full colour, so it gets the coloured 32x32 version.
APItemSprKP = ap_load_png("@@AP_ITEM_32C@@", "ap_item_32_colored.png", 32, 32);
// The FazEnt Rep's AP tile: the 48x48 icon, the size of his animatronic face tiles, in the 4 greens. -1 when
// art\ap_item_48.png doesn't exist at build time; then his menu shows the 32x32 one.
APItemSpr48 = ap_load_png("@@AP_ITEM_48@@", "ap_item_48.png", 48, 48);
if (APItemSpr == -1) APItemSpr = sNOTHING;
if (APItemSprKP == -1) APItemSprKP = APItemSpr;

// The 32x32 icon for a location's item: one of YOUR items with its own 32x32 shop icon (Rockstar
// Freddy's upgrades, Bonnie's cartridges, Chica's Ultras, Foxy's chests) shows that icon; anything else, including
// another player's Frickbear's 3 item, the AP icon. Item ids: 2000 + shop * 100 + stock id (a progressive upgrade
// shows its first step). The client's scouts give [name, owner, flags, item id, is yours]. The 56x56 King's Prize
// tile always keeps the AP icon.
ap_item_icon = function(loc)
{
    var k = string(loc);
    if (loc != -1 && variable_struct_exists(APScouts, k))
    {
        var s = variable_struct_get(APScouts, k);
        if (is_array(s) && array_length(s) >= 5 && s[4])
        {
            var o = (s[3] - AP_BASE) mod 10000;   // (a Difficultysanity item: its plain id)
            if (o >= 2000 && o < 2100) return [sShopItemSalvageIcons, o - 2000];
            if (o >= 2100 && o < 2200) return [sMinigameCarts, o - 2100];
            if (o >= 2200 && o < 2300) return [sShop_ConsumableIcons, o - 2200];
            if (o >= 2300 && o < 2400) return [sShop_ChestIcons, o - 2300];
        }
    }
    return [APItemSpr, 0];
}

ap_draw_item_icon = function(loc, xx, yy)
{
    var ic = ap_item_icon(loc);
    draw_sprite(ic[0], ic[1], xx, yy);
}

// Draw a shop-palette sprite (the 4 greens) straight to the screen in the current shop's colours.
ap_draw_shop_sprite = function(spr, img, xx, yy)
{
    var P = [16777215, 10461087, 1248964, 0];
    if (instance_exists(oScreenDrawer_Shop) && global.Shop >= 0 && global.Shop < 13) P = oScreenDrawer_Shop.Palettes[global.Shop];
    shader_set(shRecolor);
    replace_color(13695200, 7389320, 5662772, 3354368, P[0], P[1], P[2], P[3]);
    draw_sprite(spr, img, xx, yy);
    shader_reset();
}

// ---------------------------------------------------------------- what's behind a location (client scouts)
APScouts = {};

// "Your Cam 3" / "Bob's Hookshot" / "Something for someone..."
ap_item_name = function(loc)
{
    var k = string(loc);
    if (loc == -1 || !variable_struct_exists(APScouts, k)) return "Something for someone...";
    var s = variable_struct_get(APScouts, k);
    var what = string(s[0]);
    var who = string(s[1]);
    if (who == "" || who == APSlotName) return "Your " + what;
    return who + "'s " + what;
}

// the item behind a location is your own (known from the scouts)
ap_item_is_mine = function(loc)
{
    var k = string(loc);
    if (loc == -1 || !variable_struct_exists(APScouts, k)) return false;
    var s = variable_struct_get(APScouts, k);
    var who = string(s[1]);
    return who == "" || who == APSlotName;
}

// the same as a sentence (a full stop, unless it already ends in one)
ap_item_line = function(loc)
{
    var t = ap_item_name(loc);
    if (string_char_at(t, string_length(t)) == ".") return t;
    return t + ".";
}

// ---------------------------------------------------------------- AP stock entries
ap_round_price = function(p)
{
    return round(2 * p) / 2;
}

ap_shop_has_checks = function()
{
    return ap_sd("shopkeeper_checks", 0) > 0;
}

// The AP entry for a selling shop, or undefined. `stock` = that shop's other items (for the average price).
ap_shop_entry = function(sid, stock)
{
    var loc = ap_shop_next_loc(sid);
    if (loc == -1) return undefined;
    var price = 0;
    switch (sid)
    {
        case 0:
        case 1:
        case 2:
        case 6:
            var tot = 0;
            var cnt = 0;
            for (var i = 0; i < array_length(stock); i++)
            {
                var e = stock[i];
                if (e.Name == "Reroll" || e.Name == "Back" || e.Name == "Reset") continue;
                tot += e.Price;
                cnt++;
            }
            price = (cnt > 0) ? ap_round_price(tot / cnt) : calc_price(15);
            break;
        case 4:
            price = get_heal_price();
            break;
        case 5:
            var tot5 = 0;
            for (var a = 0; a <= 90; a++)
            {
                var ad = get_animatronic_data(a);
                tot5 += calc_price(((a == 46) ? 0 : 5) + ((ad.SalvageValue / 100) * 1.5));
            }
            price = ap_round_price(tot5 / 91);
            break;
        case 9:
            price = calc_price(5);
            break;
    }
    return { Name: "Archipelago Item", Desc: ap_item_line(loc), Price: price, ID: -100, APLoc: loc, APKind: "item" };
}

// Rockstar Foxy's Archipelago Chest: always in stock (his AP item while he has one, else filler or a trap).
ap_foxy_entry = function()
{
    if (!ap_sd("foxy_archipelago_chest", true)) return undefined;   // its own option
    var loc = ap_shop_next_loc(3);
    var price = 0;   // free
    var d = "Doesn't contain a check, but you can still gamble for positive or negative filler.";
    if (loc != -1)
    {
        // mid-sentence here, so the player's own "Your ..." gets a small y (only in this line)
        var nm = ap_item_name(loc);
        if (string_copy(nm, 1, 5) == "Your ") nm = "your " + string_delete(nm, 1, 5);
        d = "Try your luck to get " + nm + ", or just filler. Let's go gambling!";
    }
    return { Name: "Archipelago Chest", Desc: d, Price: price, ID: -100, APLoc: loc, APKind: "chest" };
}

// ---------------------------------------------------------------- Randomize Rockstar Shops
// Each Rockstar stock item is a check (location 3000 + tier*400 + shop*100 + stock id). The shop shows an AP item in
// that item's place, at its price, until the check is done; after that it's gone for good on that difficulty.
// Received: Freddy's upgrades and Bonnie's cartridges are yours at the start of every run; Chica's Ultras, Foxy's
// chests and Freddy's Dead Ringer show up in their shops (an Ultra also comes with one free copy). Dead Ringer makes
// round 10 the Phony Boss, so it's bought per run instead of always owned.
ap_rockstar_on = function()
{
    return ap_sd("rockstar_shopkeepers", false);
}

ap_shop_tier = function()
{
    return min(max(global.Difficulty, 0), ap_sd("shopkeeper_top_tier", 0));
}

// a Rockstar stock item's check (slot data any_difficulty_checks: the one set, location 6500 + shop*100 + stock id;
// else the current difficulty's)
ap_rock_loc = function(sid, stockId)
{
    if (ap_sd("any_difficulty_checks", false)) return AP_BASE + 6500 + sid * 100 + stockId;
    return AP_BASE + 3000 + ap_shop_tier() * 400 + sid * 100 + stockId;
}

ap_rock_entry = function(sid, stockId, price)
{
    var loc = ap_rock_loc(sid, stockId);
    if (ap_is_checked(loc)) return undefined;
    return { Name: "Archipelago Item", Desc: ap_item_line(loc), Price: price, ID: -100, APLoc: loc, APKind: "item", StockID: stockId };
}

// Rockstar Bonnie's cartridges whose check can be for sale (generate_inventory case 1): every cartridge in this seed's
// stock, OWNED OR NOT. Vanilla get_available_cartridge_ids() skips owned ones, and received cartridges are yours every
// run, so a cartridge received before its check was bought would hide that check for good. The game's
// own limits stay: none if this guard can't buy cartridges, none held as an Eleanor reward, never Golden Fredsweeper.
ap_rock_cart_ids = function()
{
    var out = [];
    if (!global.GuardParameters.cartridges_purchasable) return out;
    var hold = -1;
    if (any_challenge_active() && global.EleanorChallenge.Reward == 1) hold = global.EleanorChallenge.Value;
    var ss = ap_sd("shop_stock", undefined);
    if (!is_struct(ss) || !variable_struct_exists(ss, "1")) return out;
    var chains = variable_struct_get(ss, "1");
    for (var c = 0; c < array_length(chains); c++)
    {
        var cart = chains[c][0];
        if (cart == 7 || cart == hold) continue;
        if (ap_is_checked(ap_rock_loc(1, cart))) continue;
        array_push(out, cart);
    }
    return out;
}

// Rockstar Freddy's stock ids whose check is for sale now (generate_inventory case 0): not checked on this difficulty,
// and every step it comes after (StepDown) checked on this difficulty. The game's own limits stay: no 27/28/29/41 in
// 4LD, no FredTV for the guard who has one built in, Flashcart only if cartridges can be bought, nothing if this
// guard can't buy upgrades. Dead Ringer's check is always for sale (the game's own Dead Ringer waits for wins with 4
// guards).
ap_rock_open_upgrades = function()
{
    var out = [];
    if (!global.GuardParameters.upgrades_purchasable) return out;
    var ss = ap_sd("shop_stock", undefined);
    if (!is_struct(ss) || !variable_struct_exists(ss, "0")) return out;
    var chains = variable_struct_get(ss, "0");
    var list = get_upgrades();
    for (var c = 0; c < array_length(chains); c++)
    {
        var ch = chains[c];
        for (var s = 0; s < array_length(ch); s++)
        {
            var uid = ch[s];
            if (array_contains([27, 28, 29, 41], uid)) continue;
            if ((uid == 52 || uid == 53) && guard_ability(9)) continue;
            if (uid == 56 && !global.GuardParameters.cartridges_purchasable) continue;
            if (ap_is_checked(ap_rock_loc(0, uid))) continue;
            var down = list[uid].StepDown;
            var isOpen = true;
            for (var d = 0; d < array_length(down); d++)
            {
                if (!ap_is_checked(ap_rock_loc(0, down[d]))) isOpen = false;
            }
            if (isOpen) array_push(out, uid);
        }
    }
    return out;
}

// How many copies of each Rockstar chain have been received: { "<shop>_<chain root>": n } (Difficultysanity: the
// current difficulty's own chain only)
ap_rock_counts = function()
{
    var counts = {};
    for (var i = 0; i < array_length(APItems); i++)
    {
        if (!ap_item_on_tier(APItems[i][0])) continue;
        var o = (APItems[i][0] - AP_BASE) mod 10000;
        if (o >= 2000 && o < 2400)
        {
            var k = string((o - 2000) div 100) + "_" + string((o - 2000) mod 100);
            variable_struct_set(counts, k, (variable_struct_exists(counts, k) ? variable_struct_get(counts, k) : 0) + 1);
        }
    }
    return counts;
}

// Give the received upgrades and cartridges for this run. `from` = only items from that index of APItems on
// (0 = everything, at the start of a run).
ap_rock_grant = function(from)
{
    // Randomize Starting Games (any Rockstar setting): a received BB / Chica / Mangle cartridge (item
    // 2100 + id) is yours every run, and so is a received starting game (Random / Custom Starting Games)
    var sc = ap_sd("shuffled_carts", []);
    var stc = ap_sd("start_carts", []);
    if (is_array(sc) && is_array(stc))
    {
        sc = array_concat(sc, stc);
        for (var i = 0; i < array_length(sc); i++)
        {
            var scart = sc[i];
            if (ap_count_tier(2100 + scart) <= 0) continue;   // (Difficultysanity: this difficulty's)
            if (from > 0 && !ap_rock_new_since(from, 1, scart)) continue;
            if (!array_contains(global.EndlessInventory.Cartridges, scart))
            {
                acquire_cartridge(scart);
                ap_log("permanent cartridge " + string(scart));
            }
        }
    }
    if (!ap_rockstar_on()) return;
    var ss = ap_sd("shop_stock", undefined);
    if (!is_struct(ss)) return;
    var counts = ap_rock_counts();
    // upgrades: every step received of each chain that no other received step replaces (StepDown). A plain chain
    // gives its highest step (acquire_upgrade drops the steps below it). A branching one gives both branches once
    // both are received: Overcharge+ and Power Hour both replace Overcharge, neither replaces the other.
    var fc = variable_struct_exists(ss, "0") ? variable_struct_get(ss, "0") : [];
    for (var c = 0; c < array_length(fc); c++)
    {
        var ch = fc[c];
        if (ch[0] == 60) continue;   // Dead Ringer: sold in his shop instead (generate_inventory case 0)
        var k = "0_" + string(ch[0]);
        var have = variable_struct_exists(counts, k) ? variable_struct_get(counts, k) : 0;
        var steps = ap_tier_steps(have, array_length(ch));   // (Difficultysanity: this difficulty's chain)
        if (steps <= 0) continue;
        if (from > 0 && !ap_rock_new_since(from, 0, ch[0])) continue;
        for (var s = 0; s < steps; s++)
        {
            var uid = ch[s];
            var replaced = false;
            for (var t = 0; t < steps; t++)
            {
                if (t != s && array_contains(get_upgrades(ch[t]).StepDown, uid)) { replaced = true; break; }
            }
            if (!replaced && !array_contains(global.Upgrades, uid))
            {
                acquire_upgrade(uid);
                ap_log("permanent upgrade " + string(uid));
            }
        }
    }
    // cartridges
    var bc = variable_struct_exists(ss, "1") ? variable_struct_get(ss, "1") : [];
    for (var c = 0; c < array_length(bc); c++)
    {
        var cart = bc[c][0];
        var k = "1_" + string(cart);
        if (!variable_struct_exists(counts, k)) continue;
        if (ap_tier_steps(variable_struct_get(counts, k), 1) <= 0) continue;
        if (from > 0 && !ap_rock_new_since(from, 1, cart)) continue;
        if (!array_contains(global.EndlessInventory.Cartridges, cart))
        {
            acquire_cartridge(cart);
            ap_log("permanent cartridge " + string(cart));
        }
    }
}

ap_rock_new_since = function(from, sid, root)
{
    var want = AP_BASE + 2000 + sid * 100 + root;
    var t = ap_tier();   // (Difficultysanity: this difficulty's copy)
    var wantDs = (t >= 0) ? want + 10000 * (t + 1) : -1;
    for (var i = from; i < array_length(APItems); i++) if (APItems[i][0] == want || APItems[i][0] == wantDs) return true;
    return false;
}

ap_count_item = function(offset)
{
    var n = 0;
    for (var i = 0; i < array_length(APItems); i++) if (APItems[i][0] - AP_BASE == offset) n++;
    return n;
}

// Run start (difficulty picker confirmed): permanent Rockstar items, Progressive Starting Money / Lives.
ap_on_run_start = function()
{
    // Difficultysanity: what's owned on the difficulty just picked (still in the picker's room here)
    APRunStarting = true;
    APLinkDeath = false;   // (a new run: no DeathLink jumpscare is still waiting for its game over)
    ap_rebuild_owned();
    // Randomize Starting Games: no BB / Chica / Mangle cartridges; only the received ones (next line)
    if (ap_sd("shuffle_starting_games", false)) global.EndlessInventory.Cartridges = [];
    ap_rock_grant(0);
    // Randomize Marionette: the seed's replacements (every one listed in Custom Marionette Replacement)
    // start the run instead of Marionette
    var pups = ap_puppets();
    if (!array_contains(pups, 16))
    {
        for (var i = array_length(global.AllTimeSalvages) - 1; i >= 0; i--)
        {
            if (global.AllTimeSalvages[i] == 16) array_delete(global.AllTimeSalvages, i, 1);
        }
        for (var i = 0; i < array_length(pups); i++)
        {
            if (!array_contains(global.AllTimeSalvages, pups[i])) array_push(global.AllTimeSalvages, pups[i]);
        }
        ap_log("run start: starter animatronics " + string(pups));
    }
    // Progressive Starting Money: $0 instead of vanilla's $30 (+$20 in Party mode), +$25 per item, up to $100.
    // Edwin (his ability: start with $250) keeps his $250 and gets the items' money on top.
    if (ap_sd("progressive_starting_money", false))
    {
        if (!guard_ability(12)) global.RunEarnings = max(0, global.RunEarnings - (30 + (20 * global.NuzlockeMode)));
        global.RunEarnings += 25 * min(4, ap_count_tier(401));   // (Difficultysanity: this difficulty's)
    }
    // Progressive Starting Lives (Solo): 1 life instead of 3, +1 per item, up to 4.
    if (ap_sd("progressive_starting_lives", false) && !global.NuzlockeMode)
    {
        global.Lives = array_create(min(4, 1 + ap_count_tier(402)), global.Guard);
    }
    APState.rock_granted = array_length(APItems);
    ap_save_state();
    ap_log("run start: $" + string(global.RunEarnings) + ", " + string(array_length(global.Lives)) + " lives, tier " + string(ap_tier()));
    APRunStarting = false;
}

// Items received during a run: upgrades / cartridges right away. Ultras: one free copy (queued until a run).
ap_rock_tick = function()
{
    if (!variable_struct_exists(APState, "rock_granted")) APState.rock_granted = 0;
    if (APState.rock_granted >= array_length(APItems)) return;
    if (!ap_in_run()) return;
    ap_rock_grant(APState.rock_granted);
    APState.rock_granted = array_length(APItems);
    ap_save_state();
}

ap_shop_bought = function(entry)
{
    var loc = entry.APLoc;
    if (loc == -1) return;
    var line = ap_item_line(loc);
    if (ap_check(loc))
    {
        audio_play_sound(sfxBitCollect, 10, false);
        // your own item: its "Got ..." comes a moment later, so no "Sent: Your ..." first
        if (!ap_item_is_mine(loc)) ap_say("Sent: " + line);
        ap_save_state();
    }
}

// ---------------------------------------------------------------- shop stock as items
// slot_data "shop_stock": { "<shop id>": [[stock ids of one chain, in order], ...] } for every shop whose stock is
// randomized. The item for a chain is 2000 + shop*100 + chain[0]; each copy received opens the next step.
APStockOK = array_create(13, undefined);

ap_stock_rebuild = function()
{
    for (var s = 0; s < 13; s++) APStockOK[s] = undefined;
    var ss = ap_sd("shop_stock", undefined);
    if (!is_struct(ss)) return;
    var counts = {};
    for (var i = 0; i < array_length(APItems); i++)
    {
        if (!ap_item_on_tier(APItems[i][0])) continue;   // (Difficultysanity: this difficulty's own stock)
        var o = (APItems[i][0] - AP_BASE) mod 10000;
        if (o >= 2000 && o < 3300)
        {
            var k = string(o);
            variable_struct_set(counts, k, (variable_struct_exists(counts, k) ? variable_struct_get(counts, k) : 0) + 1);
        }
    }
    var keys = variable_struct_get_names(ss);
    for (var j = 0; j < array_length(keys); j++)
    {
        var sid = real(keys[j]);
        var ok = array_create(100, false);
        var chains = variable_struct_get(ss, keys[j]);
        for (var c = 0; c < array_length(chains); c++)
        {
            var ch = chains[c];
            if (array_length(ch) == 0) continue;
            var ik = string(2000 + sid * 100 + ch[0]);
            var have = variable_struct_exists(counts, ik) ? variable_struct_get(counts, ik) : 0;
            // (Difficultysanity: the steps owned on this difficulty; oAP rebuilds this when the difficulty changes)
            for (var n = 0; n < ap_tier_steps(have, array_length(ch)); n++) ok[ch[n]] = true;
        }
        APStockOK[sid] = ok;
    }
}

ap_stock_ok = function(sid, sidx)
{
    if (sid < 0 || sid > 12) return true;
    var ok = APStockOK[sid];
    if (!is_array(ok)) return true;
    if (sidx < 0 || sidx >= array_length(ok)) return true;
    return ok[sidx];
}

// ---------------------------------------------------------------- oInteraction_Shop.generate_inventory
// Copy of vanilla (oInteraction_Shop_Create_0) + stock filter + the AP entry. Runs bound to the shop instance.
ap_generate_inventory = function(arg0)
{
    Rerolls++;
    RerollPrice += 3;
    var SortFunction = function(a, b)
    {
        return a.Price - b.Price;
    };
    ShopInventory = [];
    var InventorySpace = 3;
    var EndlessMode = room == EndlessShop;
    var RerollsAvailable = true;
    var SortByPrice = true;
    var APEntry = undefined;
    switch (global.Shop)
    {
        case 0:
            InventorySpace = 7 + has_upgrade(41);
            var UpgradeList = get_upgrades();
            var AvailableUpgrades = get_available_upgrade_ids();
            var Rock0 = oAP.ap_active() && EndlessMode && oAP.ap_rockstar_on();
            if (Rock0)
            {
                // his upgrades are checks: an AP item in each stock id's place, at its price. Which ones are for sale
                // goes by the checks, not by what you own: a + step's check is on sale once the check of
                // the step below it was bought on this difficulty, whether or not you've received that upgrade.
                AvailableUpgrades = oAP.ap_rock_open_upgrades();
            }
            for (var i = 0; i < array_length(AvailableUpgrades); i++)
            {
                var UpgradeID = AvailableUpgrades[i];
                var Upgrade = UpgradeList[UpgradeID];
                if (array_contains(arg0, UpgradeID) || UpgradeID == 41) continue;
                if (Rock0)
                {
                    var RE0 = oAP.ap_rock_entry(0, UpgradeID, calc_price(Upgrade.Price));
                    if (is_struct(RE0)) array_push(ShopInventory, RE0);
                    continue;
                }
                array_push(ShopInventory, { Name: Upgrade.Name, Desc: Upgrade.Desc, Price: calc_price(Upgrade.Price), ID: UpgradeID });
            }
            ShopInventory = array_shuffle(ShopInventory);
            if (!has_upgrade(31))
            {
                repeat (array_length(ShopInventory) - InventorySpace)
                {
                    array_delete(ShopInventory, irandom(array_length(ShopInventory) - 1), 1);
                }
            }
            if (Rock0 && oAP.ap_count_tier(2060) > 0 && !has_upgrade(60, false))
            {
                // a received Dead Ringer is always for sale here (added after the trim so it never gets cut)
                var Up60 = UpgradeList[60];
                array_push(ShopInventory, { Name: Up60.Name, Desc: Up60.Desc, Price: calc_price(Up60.Price), ID: 60 });
            }
            if (!has_upgrade(41) && !EndlessMode)
            {
                var Up41 = UpgradeList[41];
                array_push(ShopInventory, { Name: Up41.Name, Desc: Up41.Desc, Price: calc_price(Up41.Price), ID: 41 });
            }
            break;
        case 1:
            InventorySpace = 6;
            RerollsAvailable = false;
            ItemIcons = global.GuardParameters.randomize_minigames ? sMinigameCarts_Mystery : sMinigameCarts;
            var CartList = get_shop_minigames();
            var AvailableCarts = get_available_cartridge_ids();
            var Rock1 = oAP.ap_active() && EndlessMode && oAP.ap_rockstar_on();
            if (Rock1) AvailableCarts = oAP.ap_rock_cart_ids();   // owned or not
            else if (oAP.ap_active() && EndlessMode)
            {
                // Randomize Starting Games: Bonnie never sells the shuffled BB / Chica / Mangle
                var SC = oAP.ap_sd("shuffled_carts", []);
                for (var i = array_length(AvailableCarts) - 1; i >= 0; i--)
                {
                    if (is_array(SC) && array_contains(SC, AvailableCarts[i])) array_delete(AvailableCarts, i, 1);
                }
            }
            for (var i = 0; i < array_length(AvailableCarts); i++)
            {
                var CartID = AvailableCarts[i];
                var Cart = CartList[CartID];
                if (Rock1)
                {
                    // his cartridges are checks (Sally's minigame slots = the cartridges you've received)
                    var RE1 = oAP.ap_rock_entry(1, CartID, calc_price(Cart.Price));
                    if (is_struct(RE1)) array_push(ShopInventory, RE1);
                    continue;
                }
                if (global.GuardParameters.randomize_minigames)
                {
                    InventorySpace = 3;
                    array_push(ShopInventory, { Name: "Minigame Slot", Desc: "One more minigame will be available to play each round.", Price: calc_price(15), ID: i });
                }
                else
                {
                    array_push(ShopInventory, { Name: Cart.Name, Desc: Cart.Desc, Price: calc_price(Cart.Price), ID: CartID });
                }
            }
            ShopInventory = array_shuffle(ShopInventory);
            repeat (array_length(ShopInventory) - InventorySpace)
            {
                array_delete(ShopInventory, irandom(array_length(ShopInventory) - 1), 1);
            }
            for (var i = 0; i < array_length(ShopInventory); i++)
            {
                if (array_length(ShopInventory) <= InventorySpace) break;
                if (ShopInventory[i].ID != -100 && array_contains(arg0, ShopInventory[i].Name))
                {
                    array_delete(ShopInventory, i, 1);
                    i = max(i - 1, 0);
                }
            }
            break;
        case 2:
            InventorySpace = 6;
            RerollsAvailable = false;
            ItemIcons = sShop_ConsumableIcons;
            var ConsList = get_consumables();
            var Rock2 = oAP.ap_active() && EndlessMode && oAP.ap_rockstar_on();
            // Randomize Rockstar Shops: her Ultra checks are a pool of their own, 6 of them a visit (Rock2Checks,
            // added after the trim), so the 6 slots below are only for the Ultras you've received
            var Rock2Checks = [];
            for (var i = 0; i < array_length(ConsList); i++)
            {
                var Include = true;
                var Cons = ConsList[i];
                if (i == 9) Include = false;
                if (Rock2 && i != 9)
                {
                    var RE2 = oAP.ap_rock_entry(2, i, calc_price(Cons.Price));
                    if (is_struct(RE2)) array_push(Rock2Checks, RE2);
                }
                for (var inv = 0; inv < array_length(global.EndlessInventory.Consumables); inv++)
                {
                    if (global.EndlessInventory.Consumables[inv].ID == i) Include = false;
                }
                if (!oAP.ap_stock_ok(2, i)) Include = false;
                if (Include)
                {
                    array_push(ShopInventory, { Name: Cons.Name, Desc: Cons.Desc, Price: calc_price(Cons.Price), Uses: Cons.Uses, ID: i });
                }
            }
            ShopInventory = array_shuffle(ShopInventory);
            repeat (array_length(ShopInventory) - InventorySpace)
            {
                array_delete(ShopInventory, irandom(array_length(ShopInventory) - 1), 1);
            }
            for (var i = 0; i < array_length(ShopInventory); i++)
            {
                if (array_length(ShopInventory) <= InventorySpace) break;
                if (ShopInventory[i].ID != -100 && array_contains(arg0, ShopInventory[i].Name))
                {
                    array_delete(ShopInventory, i, 1);
                    i = max(i - 1, 0);
                }
            }
            Rock2Checks = array_shuffle(Rock2Checks);
            repeat (array_length(Rock2Checks) - InventorySpace)
            {
                array_delete(Rock2Checks, irandom(array_length(Rock2Checks) - 1), 1);
            }
            ShopInventory = array_concat(ShopInventory, Rock2Checks);
            break;
        case 3:
            RerollsAvailable = false;
            ItemIcons = sShop_ChestIcons;
            var FoxyChests = [
                { Name: "Swashbuckler's Chest", Desc: "Guarantees a random, low-value reward. Cheap, but reliable!", Price: calc_price(5), ID: 0 },
                { Name: "First Mate's Chest", Desc: "Can grant a random, medium-value reward...but also has a chance of being empty.", Price: calc_price(10), ID: 1 },
                { Name: "Captain's Chest", Desc: "Can grant a random, high-value reward...but may also contain a trap. Not for the faint of heart!", Price: calc_price(20), ID: 2 }
            ];
            var Rock3 = oAP.ap_active() && EndlessMode && oAP.ap_rockstar_on();
            for (var c = 0; c < 3; c++)
            {
                if (Rock3)
                {
                    if (oAP.ap_sd("foxy_archipelago_chest", -1) == -1)
                    {
                        // no "foxy_archipelago_chest" in slot data: the chest's check is an AP entry in his list
                        var RE3 = oAP.ap_rock_entry(3, c, FoxyChests[c].Price);
                        if (is_struct(RE3)) array_push(ShopInventory, RE3);
                    }
                    // a chest is sold once received; its check is the first good reward out of it
                    if (!oAP.ap_stock_ok(3, c)) continue;
                    if (oAP.ap_foxy_chest_check_open(c)) FoxyChests[c].Desc = oAP.ap_foxy_chest_desc(c, FoxyChests[c].Desc);
                }
                array_push(ShopInventory, FoxyChests[c]);
            }
            break;
        case 5:
            ItemIcons = sNOTHING;
            var Killables = generate_kill_list(true);
            for (var i = 0; i < array_length(global.AllTimeSalvages); i++)
            {
                var Character = global.AllTimeSalvages[i];
                if (!array_contains(Killables, Character)) continue;
                var KD = get_animatronic_data(Character);
                array_push(ShopInventory, { Name: global.Descriptions[Character][0], Desc: "Who's givin' you trouble, kid?", Price: calc_price(((Character == 46) ? 0 : 5) + ((KD.SalvageValue / 100) * 1.5)), ID: i });
            }
            ShopInventory = array_shuffle(ShopInventory);
            RerollsAvailable = false;
            break;
        case 4:
            RerollsAvailable = false;
            ItemIcons = sShop_LifeIcons;
            if (lives_left() < 3)
            {
                array_push(ShopInventory, { Name: "Standard Heal", Desc: "Recover a single life.", Price: get_heal_price(), ID: 0 });
            }
            if (lives_left() <= 1)
            {
                array_push(ShopInventory, { Name: "Full Heal", Desc: "Heal yourself back to 3 lives.", Price: get_heal_price(1.5), ID: 1 });
            }
            break;
        case 6:
            InventorySpace = 99;
            RerollsAvailable = true;
            SortByPrice = false;
            ItemIcons = sShop_RegimenIcon;
            ShopInventory = [
                { Name: "Door Regimen", Desc: "Door animatronics are more likely to appear.", Price: calc_price(10), ID: 0 },
                { Name: "Vent Regimen", Desc: "Vent animatronics are more likely to appear.", Price: calc_price(10), ID: 1 },
                { Name: "Mask Regimen", Desc: "Mask animatronics are more likely to appear.", Price: calc_price(15), ID: 2 },
                { Name: "Office Regimen", Desc: "Office and Window animatronics are more likely to appear.", Price: calc_price(12), ID: 3 },
                { Name: "Camera Regimen", Desc: "Camera animatronics are more likely to appear.", Price: calc_price(8), ID: 4 },
                { Name: "Turnaround Regimen", Desc: "Turnaround animatronics are more likely to appear.", Price: calc_price(15), ID: 5 },
                { Name: "Click Regimen", Desc: "Point & Click animatronics are more likely to appear.", Price: calc_price(12), ID: 6 },
                { Name: "Token Regimen", Desc: "Token and Shop animatronics are more likely to appear.", Price: calc_price(10), ID: 7 },
                { Name: "Flashlight Regimen", Desc: "Flashlight animatronics are more likely to appear.", Price: calc_price(12), ID: 8 },
                { Name: "Sticker Regimen", Desc: "Animatronics whose stickers you have yet to collect are more likely to appear.", Price: calc_price(10), ID: 9 }
            ];
            array_push(ShopInventory, choose(
                { Name: "Lethal Regimen", Desc: "Lethal animatronics are more likely to appear.", Price: calc_price(8), ID: 10 },
                { Name: "Nonlethal Regimen", Desc: "Nonlethal animatronics are more likely to appear.", Price: calc_price(15), ID: 11 }));
            array_push(ShopInventory, choose(
                { Name: "Cheap Regimen", Desc: "Animatronics with salvage values of $10 or below are more likely to appear.", Price: calc_price(15), ID: 12 },
                { Name: "Pricey Regimen", Desc: "Animatronics with salvage values of $20 or higher are more likely to appear.", Price: calc_price(8), ID: 13 }));
            array_push(ShopInventory, choose(
                { Name: "Classic Regimen", Desc: "Animatronics introduced in Five Nights at Frickbear's 3 are more likely to appear.", Price: calc_price(10), ID: 14 },
                { Name: "Modern Regimen", Desc: "Animatronics introduced in Four Layers Down are more likely to appear.", Price: calc_price(10), ID: 15 }));
            array_push(ShopInventory, { Name: "Upgrade Regimen", Desc: "Rockstar Freddy's shop is guaranteed to appear every round.", Price: calc_price(10), ID: 16 });
            array_push(ShopInventory, { Name: "Consumable Regimen", Desc: "Rockstar Chica's shop is guaranteed to appear every round.", Price: calc_price(10), ID: 17 });
            array_push(ShopInventory, { Name: "Minigame Regimen", Desc: "Rockstar Bonnie and Carnie's shops are significantly more likely to appear.", Price: calc_price(10), ID: 18 });
            array_push(ShopInventory, { Name: "Challenge Regimen", Desc: "Challenge shops are significantly more likely to appear.", Price: calc_price(8), ID: 19 });
            if (irandom(4) == 0)
            {
                array_push(ShopInventory, { Name: "Green Regimen", Desc: "Green animatronics are more likely to appear.", Price: calc_price(3), ID: 20 });
            }
            for (var i = array_length(ShopInventory) - 1; i >= 0; i--)
            {
                if (!oAP.ap_stock_ok(6, ShopInventory[i].ID)) array_delete(ShopInventory, i, 1);
            }
            array_push(ShopInventory, { Name: "Reset", Desc: "Removes your current regimen.", Price: calc_price(0), ID: -1 });
            for (var i = 0; i < array_length(ShopInventory); i++)
            {
                if (array_length(ShopInventory) <= InventorySpace) break;
                if (array_contains(arg0, ShopInventory[i].Name))
                {
                    array_delete(ShopInventory, i, 1);
                    i = max(i - 1, 0);
                }
            }
            RerollsAvailable = false;
            break;
        case 8:
            InventorySpace = 4;
            RerollsAvailable = false;
            ItemIcons = sEleanorChallengeIcons_Shop;
            var AvailableChal = get_available_challenge_ids();
            var ChalList = get_eleanor_challenges();
            for (var i = 0; i < array_length(AvailableChal); i++)
            {
                var ChalID = AvailableChal[i];
                if (!oAP.ap_stock_ok(8, ChalID)) continue;
                var Chal = ChalList[ChalID];
                var PayoutVal = eleanor_challenge_calculate_price(ChalID, 1);
                array_push(ShopInventory, { Name: Chal.Name, Desc: Chal.Desc, Price: 0, ID: ChalID, Value: PayoutVal, Reward: 3, InternalValue: PayoutVal });
            }
            ShopInventory = array_shuffle(ShopInventory);
            repeat (array_length(ShopInventory) - InventorySpace)
            {
                array_delete(ShopInventory, irandom(array_length(ShopInventory) - 1), 1);
            }
            for (var i = 0; i < array_length(ShopInventory); i++)
            {
                if (array_length(ShopInventory) <= InventorySpace) break;
                if (array_contains(arg0, ShopInventory[i].Name))
                {
                    array_delete(ShopInventory, i, 1);
                    i = max(i - 1, 0);
                }
            }
            // the two last challenges become "+" (vanilla assumes 4 offered; guard it for a short stock list)
            var Plus = 2;
            var PIdx = min(InventorySpace, array_length(ShopInventory)) - 1;
            while (PIdx >= 0 && PIdx >= (InventorySpace - Plus))
            {
                var PE = ShopInventory[PIdx];
                var PD = get_eleanor_challenges(PE.ID, true);
                var PV = eleanor_challenge_calculate_price(PE.ID, 3);
                PE.Name += "+";
                PE.Desc = PD.Desc;
                PE.Value = PV;
                PE.InternalValue = PV;
                PIdx--;
            }
            SortFunction = function(a, b)
            {
                return a.InternalValue - b.InternalValue;
            };
            PossibleRewards = array_shuffle(get_eleanor_rewards());
            for (var i = 0; i < array_length(PossibleRewards); i++)
            {
                PossibleRewards[i].Priority = irandom(4) + (PossibleRewards[i].Reward == 2);
            }
            array_sort(PossibleRewards, function(a, b)
            {
                return b.Priority - a.Priority;
            });
            var GuaranteedCashSkip = irandom(1);
            var GuaranteedCashSkipAlt = irandom(1) + 2;
            // Archipelago: one of the challenges pays out the AP item
            var EleLoc = oAP.ap_shop_next_loc(8);
            var EleIdx = (EleLoc != -1 && array_length(ShopInventory) > 0) ? irandom(array_length(ShopInventory) - 1) : -1;
            for (var i = 0; i < array_length(ShopInventory); i++)
            {
                if (i == EleIdx)
                {
                    ShopInventory[i].Reward = 4;
                    ShopInventory[i].Value = 0;
                    ShopInventory[i].APLoc = EleLoc;
                    ShopInventory[i].APKind = "eleanor";
                    ShopInventory[i].Desc += " (REWARD: " + oAP.ap_item_name(EleLoc) + ")";
                    continue;
                }
                if (i == GuaranteedCashSkip || i == GuaranteedCashSkipAlt) continue;
                var ChallengePrice = ShopInventory[i].InternalValue;
                for (var pos = 0; pos < array_length(PossibleRewards); pos++)
                {
                    var ThisReward = PossibleRewards[pos];
                    var RewardPrice = ThisReward.Price;
                    if (RewardPrice >= min(ChallengePrice, calc_price(50)) && RewardPrice <= (ChallengePrice + 15))
                    {
                        ShopInventory[i].Reward = ThisReward.Reward;
                        ShopInventory[i].Value = floor(ThisReward.Value);
                        array_delete(PossibleRewards, pos, 1);
                        pos = array_length(PossibleRewards);
                    }
                }
                var DescAddon = "$" + string_format(ShopInventory[i].InternalValue, 1, 2);
                var RW = ShopInventory[i].Reward;
                if (RW == 0)
                {
                    var RU = get_upgrades(ShopInventory[i].Value);
                    DescAddon = RU.Name;
                }
                if (RW == 1)
                {
                    var RC = get_shop_minigames(ShopInventory[i].Value);
                    DescAddon = RC.Name;
                }
                if (RW == 2)
                {
                    var RK = get_consumables(ShopInventory[i].Value);
                    DescAddon = RK.Name;
                }
                ShopInventory[i].Desc += " (REWARD: " + DescAddon + ")";
            }
            break;
        case 12:
            RerollsAvailable = false;
            InventorySpace = 3;
            SortByPrice = false;
            RewardPool = array_shuffle(get_eleanor_rewards());
            var PotentialUpgrades = [];
            for (var i = 0; i < array_length(global.Upgrades); i++)
            {
                var upg = get_upgrades(global.Upgrades[i]);
                array_push(PotentialUpgrades, { Name: upg.Name, Desc: "", InternalValue: get_upgrade_true_value(global.Upgrades[i]), Price: 0, ID: global.Upgrades[i], Reward: -1, Value: -1, UpgradeLost: -1 });
            }
            var Exclude = [];
            for (var i = 0; i < array_length(PotentialUpgrades); i++)
            {
                var TR = oAP.ap_find_trade_reward(i, PotentialUpgrades, Exclude, RewardPool);
                if (TR != -1)
                {
                    array_push(Exclude, TR.Value);
                    array_push(ShopInventory, { UpgradeLost: PotentialUpgrades[i].ID, Desc: TR.Desc + " (LOSE: " + PotentialUpgrades[i].Name + ")", Name: TR.Name, Price: 0, ID: TR.Value, InternalValue: PotentialUpgrades[i].InternalValue, Reward: TR.Reward });
                }
            }
            repeat (array_length(ShopInventory) - InventorySpace)
            {
                array_delete(ShopInventory, irandom(array_length(ShopInventory) - 1), 1);
            }
            array_sort(ShopInventory, function(a, b)
            {
                return b.InternalValue - a.InternalValue;
            });
            // Archipelago: one more trade, an upgrade of yours for the AP item
            var ChipLoc = oAP.ap_shop_next_loc(12);
            if (ChipLoc != -1 && array_length(PotentialUpgrades) > 0)
            {
                var Lose = PotentialUpgrades[irandom(array_length(PotentialUpgrades) - 1)];
                array_push(ShopInventory, { UpgradeLost: Lose.ID, Desc: oAP.ap_item_name(ChipLoc) + " (LOSE: " + Lose.Name + ")", Name: "Archipelago Item", Price: 0, ID: -100, InternalValue: Lose.InternalValue, Reward: 4, APLoc: ChipLoc, APKind: "trade" });
            }
            break;
        case 7:
            global.CarnieItemReward = choose(4, 9, -1);
            InventorySpace = 3;
            RerollsAvailable = false;
            SortByPrice = false;
            ItemIcons = sMinigameCarts;
            var GameList = get_available_cartridge_ids();
            for (var i = 0; i < array_length(GameList); i++)
            {
                var GameID = GameList[i];
                var GUp = get_shop_minigames(GameID);
                var GData = get_minigame_data(GameID);
                array_push(ShopInventory, { Name: GData.Name, Desc: GUp.Desc, Price: calc_price(4), ID: GameID });
            }
            ShopInventory = array_shuffle(ShopInventory);
            repeat (array_length(ShopInventory) - InventorySpace)
            {
                array_delete(ShopInventory, irandom(array_length(ShopInventory) - 1), 1);
            }
            for (var i = 0; i < array_length(ShopInventory); i++)
            {
                if (array_length(ShopInventory) <= InventorySpace) break;
                if (array_contains(arg0, ShopInventory[i].Name))
                {
                    array_delete(ShopInventory, i, 1);
                    i = max(i - 1, 0);
                }
            }
            if (array_length(ShopInventory) > 0)
            {
                var G1 = min(array_length(ShopInventory) - 1, 1);
                ShopInventory[G1].Name = ShopInventory[G1].Name + "+";
                ShopInventory[G1].Price = calc_price(8);
                var G2 = min(array_length(ShopInventory) - 1, 2);
                ShopInventory[G2].Name = ShopInventory[G2].Name + "++";
                ShopInventory[G2].Price = calc_price(12);
            }
            break;
        case 9:
            RerollsAvailable = false;
            SortByPrice = false;
            ItemIcons = sNOTHING;
            ShopInventory = [];
            if (global.EndlessRound != 10)
            {
                array_push(ShopInventory, { Name: "Skip to Round " + string(global.EndlessRound + 1), Desc: "Skip the next round.", Price: calc_price(10), ID: 1 });
            }
            if (global.EndlessRound > 1)
            {
                array_push(ShopInventory, { Name: "Repeat Round " + string(global.EndlessRound - 1), Desc: "Repeat the last round.", Price: calc_price(5), ID: -1 });
            }
            if ((global.EndlessRound + 3) <= 10)
            {
                array_insert(ShopInventory, 0, { Name: "Skip to Round " + string(global.EndlessRound + 3), Desc: "Skip the next three rounds.", Price: calc_price(20), ID: 3 });
            }
            break;
        default:
            break;
    }
    if (SortByPrice)
    {
        array_sort(ShopInventory, SortFunction);
    }
    // Archipelago entry: last real item (before Reset / Reroll / Back)
    if (oAP.ap_active() && EndlessMode)
    {
        switch (global.Shop)
        {
            case 0: case 1: case 2: case 4: case 5: case 6: case 9:
                APEntry = oAP.ap_shop_entry(global.Shop, ShopInventory);
                break;
            case 3:
                APEntry = oAP.ap_foxy_entry();
                break;
        }
        if (is_struct(APEntry))
        {
            var At = array_length(ShopInventory);
            for (var r = 0; r < array_length(ShopInventory); r++)
            {
                if (ShopInventory[r].Name == "Reset")
                {
                    At = r;
                    break;
                }
            }
            array_insert(ShopInventory, At, APEntry);
        }
    }
    if (RerollsAvailable)
    {
        if (!has_upgrade(31))
        {
            array_push(ShopInventory, { Name: "Reroll", Desc: "Reset the shop's inventory.", Price: calc_price(RerollPrice) });
        }
    }
    array_push(ShopInventory, { Name: "Back", Desc: "", Price: 0 });
}

// El Chip's find_trade_reward (vanilla nested function), as a plain helper.
ap_find_trade_reward = function(arg0, arg1, arg2, Pool)
{
    var LowerBound = (calc_price(arg1[arg0].InternalValue) * 1.2) + 10;
    var UpperBound = (calc_price(arg1[arg0].InternalValue) * 1.25) + 30;
    for (var r = 0; r < array_length(Pool); r++)
    {
        var ThisReward = Pool[r];
        if (ThisReward.Reward == 0)
        {
            var TU = get_upgrades(ThisReward.Value);
            if (array_length(TU.StepDown) > 0) continue;
        }
        var Val = ThisReward.Price;
        if (Val > LowerBound && Val <= UpperBound && !array_contains(arg2, ThisReward.Value))
        {
            return ThisReward;
        }
        else if (ThisReward.Reward == 0)
        {
            var TU2 = get_upgrades(ThisReward.Value);
            var NextStep = TU2.StepUp;
            if (array_length(NextStep) == 0) continue;
            var Step1 = choose_from_array(NextStep);
            Val = calc_price(get_upgrade_true_value(Step1));
            var SU1 = get_upgrades(Step1);
            NextStep = SU1.StepUp;
            if (Val > LowerBound && Val <= UpperBound && !array_contains(arg2, Step1))
            {
                return { Name: SU1.Name, Desc: SU1.Desc, Price: Val, Value: Step1, Reward: 0 };
            }
            else if (array_length(NextStep) > 0)
            {
                var Step2 = choose_from_array(NextStep);
                Val = calc_price(get_upgrade_true_value(Step2));
                if (Val > LowerBound && Val <= UpperBound && !array_contains(arg2, Step2))
                {
                    var SU2 = get_upgrades(Step2);
                    return { Name: SU2.Name, Desc: SU2.Desc, Price: Val, Value: Step2, Reward: 0 };
                }
            }
        }
    }
    return -1;
}

// ---------------------------------------------------------------- oShopMenu.draw_everything
// Copy of vanilla (oShopMenu_Create_0) + AP entries. Runs bound to the menu instance, inside the shop's
// recolour shader + UI surface (so the AP icon takes the shop's colours like every other icon).
ap_shop_conclude = function()
{
    var TextboxDepth = oTextBox.depth;
    instance_destroy(oTextBox);
    with (instance_create_depth(0, 0, TextboxDepth, oTextBox))
    {
        game_text("Shop_Conclusion");
        CurrentTextboxY = 232;
    }
}

// One-purchase shopkeepers: Nurse Dollie, Browboy, The Bobbiedots, Morse and the FazEnt Representative only ever
// sell you one thing a visit, so buying their Archipelago item ends the visit too. They say these lines (any number,
// [speaker, text]; "{item}" = what was bought, e.g. "Bob's Hookshot"), then the shop closes like after any purchase
// of theirs. Speaker names are the game's own textbox names.
APShopEndLines = array_create(13, undefined);
APShopEndLines[5] = [
    ["Browboy", "You want that piece of junk? What do we look like, a pawn shop?"],
    ["Browboy", "Ah, fuggetaboutit. Just take it and scram!"]];
APShopEndLines[6] = [
    ["Olive", "Oh, I didn't know we, like, sold stuff."],
    ["Gemini", "Nothing wrong with a little side hustle!"],
    ["Rose", "We regularly commit massive tax frau-"],
    ["Gemini", "Zip it."],
    ["Gemini", "Thank you for shopping with us. We hope you enjoyed your experience."]];
APShopEndLines[9] = [
    ["Morse", "Yeh want that bit o' bruck? (Aye, well, as long as ye're payin'...)"]];
APShopEndLines[10] = [
    ["FazEnt Representative", "{item}?... I have no idea what that is. But hey, you want it, it's yours my friend!"],
    ["FazEnt Representative", "Thank you, and have a Faz-eriffic day!"]];
// Nurse Dollie
APShopEndLines[4] = [
    ["Dollie", "There you go! Have fun out there, and remember: Never Eat Shredded Wheat!"],
    ["Dollie", "It'll get you killed."]];

APFazEntLastLoc = -1;

// The shops in this list close after their AP item. One without APShopEndLines falls back to its vanilla
// Shop_Conclusion line (ap_shop_conclude).
APShopSingle = [4, 5, 6, 9, 10];

ap_shop_single = function(sid)
{
    return array_contains(APShopSingle, sid);
}

// After their AP item: the shopkeeper's lines in a new textbox. The shop room leaves once a textbox reaches its last
// page (oShop_UpgradeCadet), exactly as after vanilla's Shop_Conclusion; the caller destroys its menu.
ap_shop_end_talk = function(loc)
{
    var lines = APShopEndLines[global.Shop];
    var what = ap_item_name(loc);
    var TextboxDepth = instance_exists(oTextBox) ? oTextBox.depth : 0;
    instance_destroy(oTextBox);
    with (instance_create_depth(0, 0, TextboxDepth, oTextBox))
    {
        add_page(".", "");   // (vanilla game_text's own first page)
        for (var i = 0; i < array_length(lines); i++)
        {
            add_page(string_replace_all(lines[i][1], "{item}", what), lines[i][0]);
        }
        add_page("", "");
        CurrentTextboxY = 232;
    }
}

ap_shop_draw_everything = function()
{
    var ItemIcon = oInteraction_Shop.ItemIcons;
    var DescBoxY = 232;
    draw_set_font(global.FontHanddrawn);
    var TextColor = 3354368;
    var AltColor = 13695200;
    if (input_check_pressed(4) || input_check_pressed(2))
    {
        audio_play_sound(sfxBump, 5, false);
        if (PurchaseMessage != "") PurchaseTimer = 1 / 60;
    }
    if (WaitForConfirm)
    {
        if (input_check_pressed(4) || input_check_pressed(2)) ConfirmOption = !ConfirmOption;
        ConfirmBoxOffset += ((0 - ConfirmBoxOffset) / 5);
    }
    else
    {
        SelectedOption += (input_check_pressed(4) - input_check_pressed(2));
        ConfirmBoxOffset += ((180 - ConfirmBoxOffset) / 5);
    }
    if (SelectedOption >= array_length(ShopInventory)) SelectedOption = 0;
    if (SelectedOption < 0) SelectedOption = array_length(ShopInventory) - 1;
    draw_sprite_ext(sTextBox, 1, -64 - (480 * FadeIn), -32, 7, 6, 0, c_white, 1);
    OptionYOffset += (((32 * (SelectedOption - 3)) - OptionYOffset) / 5);
    var ItemPrice = ShopInventory[SelectedOption].Price;
    var SelEntry = ShopInventory[SelectedOption];
    var SelKind = variable_struct_exists(SelEntry, "APKind") ? SelEntry.APKind : "";
    if (input_check_pressed(0) && FadeIn <= 0.5)
    {
        audio_play_sound(sfxCamSwitch, 5, false);
        if (WaitForConfirm)
        {
            if (!ConfirmOption)
            {
                var DeleteAfterPurchase = true;
                global.RunEarnings -= ItemPrice;
                var CurrentItem = ShopInventory[SelectedOption];
                var CurrentItemID = variable_struct_exists(CurrentItem, "ID") ? CurrentItem.ID : -1;
                if (SelKind == "item")
                {
                    // Archipelago item: bought like any other, the shop stays open (one-purchase shopkeepers: their
                    // lines, then the shop closes)
                    oAP.ap_shop_bought(CurrentItem);
                    with (oShopkeepSprite)
                    {
                        purchase_made();
                        purchase_voiceclip();
                    }
                    array_delete(ShopInventory, SelectedOption, 1);
                    if (oAP.ap_shop_single(global.Shop))
                    {
                        if (is_array(oAP.APShopEndLines[global.Shop])) oAP.ap_shop_end_talk(CurrentItem.APLoc);
                        else oAP.ap_shop_conclude();   // (fallback: the shop's vanilla closing line)
                        instance_destroy();
                    }
                    else
                    {
                        PurchaseMessage = "Sent " + oAP.ap_item_line(CurrentItem.APLoc);
                        PurchaseTimer = 2.5;
                    }
                }
                else if (SelKind == "chest")
                {
                    // Rockstar Foxy's Archipelago Chest: opened like his own chests (oAP fills it in)
                    with (oShopkeepSprite)
                    {
                        purchase_made();
                        purchase_voiceclip();
                    }
                    global.Jumpscare = 1;
                    oAP.APFoxyChest = { loc: CurrentItem.APLoc };
                    oAP.ap_shop_conclude();
                    instance_destroy();
                }
                else if (CurrentItem.Name == "Reroll")
                {
                    var ExclusionList = [];
                    for (var i = 0; i < array_length(ShopInventory); i++)
                    {
                        if (ShopInventory[i].Name == "Reroll") break;
                        array_push(ExclusionList, ShopInventory[i].ID);
                    }
                    with (oInteraction_Shop)
                    {
                        generate_inventory(ExclusionList);
                    }
                    ShopInventory = oInteraction_Shop.ShopInventory;
                }
                else
                {
                    if (global.Shop == 0 && CurrentItemID == 60)
                    {
                        PurchaseMessage = "...";
                        PurchaseTimer = 2;
                        global.EndlessInventory.BossCall = true;
                    }
                    else
                    {
                        with (oShopkeepSprite)
                        {
                            purchase_made();
                            purchase_voiceclip();
                        }
                    }
                    switch (global.Shop)
                    {
                        case 0:
                            acquire_upgrade(CurrentItemID);
                            break;
                        case 1:
                            acquire_cartridge(CurrentItemID);
                            break;
                        case 2:
                            acquire_consumable(CurrentItemID);
                            break;
                        case 4:
                            if (CurrentItemID)
                            {
                                global.Lives = array_create(3, global.Guard);
                            }
                            else
                            {
                                array_push(global.Lives, global.Guard);
                            }
                            oAP.ap_shop_conclude();
                            instance_destroy();
                            break;
                        case 3:
                            global.Jumpscare = CurrentItemID;
                            oAP.ap_shop_conclude();
                            instance_destroy();
                            break;
                        case 5:
                            global.Jumpscare = global.AllTimeSalvages[CurrentItemID];
                            array_delete(global.AllTimeSalvages, CurrentItemID, 1);
                            array_push(global.EndlessInventory.WhackedChars, global.Jumpscare);
                            oAP.ap_shop_conclude();
                            instance_destroy();
                            break;
                        case 7:
                            global.Jumpscare = { ID: CurrentItemID, HardMode: SelectedOption };
                            DeleteAfterPurchase = false;
                            oAP.ap_shop_conclude();
                            instance_destroy();
                            break;
                        case 8:
                            apply_eleanor_challenge(CurrentItemID, CurrentItem.Value, CurrentItem.Reward, (string_pos("+", CurrentItem.Name) == 0) ? 1 : 3);
                            if (SelKind == "eleanor") global.EleanorChallenge.APLoc = CurrentItem.APLoc;
                            oAP.ap_shop_conclude();
                            instance_destroy();
                            break;
                        case 6:
                            global.EndlessInventory.BobbiedotRegimen = CurrentItemID;
                            oAP.ap_shop_conclude();
                            instance_destroy();
                            break;
                        case 9:
                            global.EndlessInventory.RoundDebt = CurrentItemID;
                            global.EndlessRound += CurrentItemID;
                            oAP.ap_shop_conclude();
                            instance_destroy();
                            break;
                        case 12:
                            switch (CurrentItem.Reward)
                            {
                                case 0:
                                    acquire_upgrade(CurrentItemID);
                                    break;
                                case 1:
                                    acquire_cartridge(CurrentItemID);
                                    break;
                                case 2:
                                    acquire_consumable(CurrentItemID);
                                    break;
                                case 4:
                                    oAP.ap_shop_bought(CurrentItem);
                                    break;
                            }
                            array_push(global.RepeatPrevention.Upgrades, { ID: CurrentItem.UpgradeLost, Duration: 3 });
                            for (var u = 0; u < array_length(global.Upgrades); u++)
                            {
                                if (global.Upgrades[u] == CurrentItem.UpgradeLost)
                                {
                                    array_delete(global.Upgrades, u, 1);
                                    break;
                                }
                            }
                            oAP.ap_shop_conclude();
                            instance_destroy();
                            break;
                    }
                    if (DeleteAfterPurchase)
                    {
                        array_delete(ShopInventory, SelectedOption, 1);
                    }
                    if (CurrentItemID == 31)
                    {
                        with (oInteraction_Shop)
                        {
                            generate_inventory([]);
                        }
                        ShopInventory = oInteraction_Shop.ShopInventory;
                    }
                    if (CurrentItemID == 30 && oInteraction_Shop.Rerolls == 0)
                    {
                        oInteraction_Shop.RerollPrice = 0;
                        if (array_length(ShopInventory) >= 2) ShopInventory[array_length(ShopInventory) - 2].Price = 0;
                    }
                }
                SelectedOption = 0;
                audio_play_sound(sfxRegister, 10, false);
            }
            WaitForConfirm = false;
        }
        else if (global.RunEarnings < ItemPrice && !(SelectedOption == (array_length(ShopInventory) - 1)) && ItemPrice > 0)
        {
            audio_play_sound(sfxError, 5, false);
        }
        else
        {
            if (SelectedOption == (array_length(ShopInventory) - 1))
            {
                with (oTextBox)
                {
                    ExternalPause = false;
                    CurrentTextboxY = 232;
                }
                instance_destroy();
            }
            WaitForConfirm = true;
            ConfirmOption = false;
            ConfirmHandY = 0;
        }
    }
    if (array_length(ShopInventory) == 0) return;
    if (SelectedOption >= array_length(ShopInventory)) SelectedOption = 0;
    var RerollPlacement = max(array_length(ShopInventory) - 2, 0);
    OptionPositions[array_length(ShopInventory) - 1] = 8;
    if (ShopInventory[RerollPlacement].Name == "Reroll")
    {
        OptionPositions[RerollPlacement] = 8;
    }
    for (var o = 0; o < array_length(ShopInventory); o++)
    {
        var Entry = ShopInventory[o];
        var EKind = variable_struct_exists(Entry, "APKind") ? Entry.APKind : "";
        if (o >= array_length(OptionPositions)) OptionPositions[o] = 8;
        var OptionY = (12 + (32 * o)) - OptionYOffset;
        if (SelectedOption != o)
        {
            AltColor = 5662772;
        }
        else
        {
            AltColor = 13695200;
        }
        var ItemName = Entry.Name;
        if (ItemName == "Dead Ringer" && irandom(60) == 0)
        {
            ItemName = choose("OBEY PHONY", "DO NOT BUY", "DE D RING R", "*!#$ &?$@", "LET US OUT");
        }
        draw_set_halign(fa_left);
        draw_text_color(OptionPositions[o] - (480 * FadeIn), OptionY, ItemName, AltColor, AltColor, AltColor, AltColor, 1);
        var HasIcon = ItemIcon != sNOTHING;
        if (o < (array_length(ShopInventory) - 1))
        {
            draw_set_halign(fa_right);
            if (global.Shop == 8)
            {
                switch (Entry.Reward)
                {
                    case 0:
                        draw_sprite(sShopItemSalvageIcons, Entry.Value, 352 - (480 * FadeIn), OptionY + 16);
                        break;
                    case 1:
                        draw_sprite(sMinigameCarts, Entry.Value, 352 - (480 * FadeIn), OptionY + 16);
                        break;
                    case 2:
                        draw_sprite(sShop_ConsumableIcons, Entry.Value, 352 - (480 * FadeIn), OptionY + 16);
                        break;
                    case 3:
                        draw_text_color(368 - (480 * FadeIn), OptionY, "+$" + string_format(Entry.Value, 1, 2), AltColor, AltColor, AltColor, AltColor, 1);
                        break;
                    case 4:
                        oAP.ap_draw_item_icon(variable_struct_exists(Entry, "APLoc") ? Entry.APLoc : -1, 352 - (480 * FadeIn), OptionY + 16);
                        break;
                }
            }
            else if (global.Shop == 12)
            {
                draw_sprite(sShopItemSalvageIcons, Entry.UpgradeLost, 352 - (480 * FadeIn), OptionY + 16);
                draw_text_color(368 - (480 * FadeIn), OptionY, "-   ", AltColor, AltColor, AltColor, AltColor, 1);
                switch (Entry.Reward)
                {
                    case 0:
                        ItemIcon = sShopItemSalvageIcons;
                        break;
                    case 1:
                        ItemIcon = sMinigameCarts;
                        break;
                    case 2:
                        ItemIcon = sShop_ConsumableIcons;
                        break;
                }
            }
            else
            {
                draw_text_color(368 - (480 * FadeIn), OptionY, (Entry.Price <= 0 && EKind != "") ? "Free" : ("$" + string_format(Entry.Price, 1, 2)), AltColor, AltColor, AltColor, AltColor, 1);
            }
            if (EKind == "item" || EKind == "chest" || EKind == "trade")
            {
                // own row's position: vanilla uses row 0's, which has no icon in Browboy's / Morse's lists
                oAP.ap_draw_item_icon(variable_struct_exists(Entry, "APLoc") ? Entry.APLoc : -1, OptionPositions[o] - 20 - (480 * FadeIn), OptionY + 16);
                HasIcon = true;
            }
            else if (!array_contains(["Reroll", "Reset", "Back"], Entry.Name) && ItemIcon != sNOTHING)
            {
                if (global.Shop == 0 && array_contains([27, 29, 28], Entry.ID))
                {
                    var minigameID = -1;
                    switch (Entry.ID)
                    {
                        case 27:
                            minigameID = 8;
                            break;
                        case 29:
                            minigameID = 10;
                            break;
                        case 28:
                            minigameID = 9;
                            break;
                    }
                    draw_sprite(sMinigameCarts, global.ShuffleData.Minigames[minigameID], OptionPositions[0] - 20 - (480 * FadeIn), OptionY + 16);
                }
                else
                {
                    draw_sprite(ItemIcon, Entry.ID, OptionPositions[0] - 20 - (480 * FadeIn), OptionY + 16);
                }
            }
            else
            {
                HasIcon = false;
            }
        }
        if (o == (array_length(ShopInventory) - 1))
        {
            OptionPositions[o] += (8 - OptionPositions[o]) / 5;
        }
        else
        {
            OptionPositions[o] += ((HasIcon ? 40 : 8) - OptionPositions[o]) / 5;
        }
    }
    var DescText = (PurchaseMessage != "") ? PurchaseMessage : ShopInventory[SelectedOption].Desc;
    if (WaitForConfirm)
    {
        var CE = ShopInventory[SelectedOption];
        var CKind = variable_struct_exists(CE, "APKind") ? CE.APKind : "";
        if (CE.Name == "Reroll")
        {
            DescText = "Reroll the shop's selection for $" + string_format(ItemPrice, 1, 2) + "?";
        }
        else if (CE.Name == "Back")
        {
            DescText = "";
        }
        else if (CKind == "item" && ItemPrice <= 0)
        {
            DescText = "Steal it?";
        }
        else if (CKind == "chest")
        {
            DescText = "Open the Archipelago Chest for $" + string_format(ItemPrice, 1, 2) + "?";
        }
        else
        {
            switch (global.Shop)
            {
                case 8:
                    DescText = "Take on this challenge?";
                    break;
                case 7:
                    DescText = "Take on this challenge for $" + string_format(ItemPrice, 1, 2) + "?";
                    break;
                case 12:
                    var LostU = get_upgrades(CE.UpgradeLost);
                    if (CKind == "trade")
                    {
                        DescText = "Trade " + LostU.Name + " for the Archipelago item?";
                    }
                    else
                    {
                        var GotR = get_reward(CE.ID, CE.Reward);
                        DescText = "Trade " + LostU.Name + " for " + GotR.Name + "?";
                    }
                    break;
                default:
                    DescText = "Buy this item for $" + string_format(ItemPrice, 1, 2) + "?";
                    break;
            }
        }
    }
    AltColor = 13695200;
    draw_rectangle_color(-1, DescBoxY - 1, 640, DescBoxY + 128, AltColor, AltColor, AltColor, AltColor, false);
    var ConfirmBoxX = 448;
    var ConfirmBoxY = 68 + ConfirmBoxOffset + (360 * FadeIn);
    draw_sprite_ext(sTextBox, 0, ConfirmBoxX, ConfirmBoxY, 2, 1.5, 0, c_white, 1);
    draw_text_color(ConfirmBoxX + 48, ConfirmBoxY + 16, "Yes", TextColor, TextColor, TextColor, TextColor, 1);
    draw_text_color(ConfirmBoxX + 48, ConfirmBoxY + 48, "No", TextColor, TextColor, TextColor, TextColor, 1);
    ConfirmHandY += (((32 * ConfirmOption) - ConfirmHandY) / 2);
    draw_sprite(sSelectionHand, 0, ConfirmBoxX + 28, ConfirmBoxY + 32 + ConfirmHandY);
    draw_set_halign(fa_left);
    draw_sprite_ext(sTextBox, 0, 0, DescBoxY, 10, 2, 0, c_white, 1);
    if (global.Shop == 7 && SelectedOption < 3 && SelectedOption < (array_length(ShopInventory) - 1))
    {
        draw_set_font(global.FontW97White);
        var MG = get_minigame_data(ShopInventory[SelectedOption].ID);
        DescText = MG.Desc;
        var CarnieData = get_carnie_scores(ShopInventory[SelectedOption].ID);
        var NS = CarnieData.NormalScore[SelectedOption];
        var NT = CarnieData.NormalTimer[SelectedOption];
        var GoalText;
        if (NS == infinity) GoalText = "Beat the minigame in " + string(NT) + " seconds to win!";
        else if (NT == infinity) GoalText = "Get " + string(NS) + " points to win!";
        else GoalText = "Get " + string(NS) + " points in " + string(NT) + " seconds to win!";
        DescText += ("\n\n" + GoalText);
        draw_text_ext_color(16, DescBoxY + 11, DescText, 15, 362.6666666666667, TextColor, TextColor, TextColor, TextColor, 1);
        draw_set_font(global.FontHanddrawn);
        DescText = "REWARDS:  ";
        if (SelectedOption >= 1)
        {
            DescText += ("$" + string_format(20, 1, 2));
        }
        draw_sprite(global.GuardParameters.randomize_minigames ? sMinigameCarts_Mystery : sMinigameCarts, ShopInventory[SelectedOption].ID, 608, DescBoxY + 32 + 64);
        if (SelectedOption == 1 && oAP.ap_shop_next_loc(7) != -1)
        {
            // Archipelago: the first Medium win also pays out an AP item. Always the AP icon here, never the item's own
            // shop icon (next to his rewards, an item's own icon wouldn't read as an Archipelago item)
            draw_sprite(oAP.APItemSpr, 0, 576, DescBoxY + 32 + 64);
        }
        if (SelectedOption == 2)
        {
            if (global.CarnieItemReward == -1)
            {
                DescText = "REWARDS:  $" + string_format(48, 1, 2);
            }
            else
            {
                draw_sprite(sShop_ConsumableIcons, global.CarnieItemReward, 576, DescBoxY + 32 + 64);
            }
        }
        draw_text_ext_color(320, DescBoxY + 84, DescText, 16, 362.6666666666667, TextColor, TextColor, TextColor, TextColor, 1);
    }
    else
    {
        draw_text_ext_color(16, DescBoxY + 16, DescText, 32, 544, TextColor, TextColor, TextColor, TextColor, 1);
    }
    FadeIn -= (FadeIn / 10);
    if (PurchaseTimer > 0)
    {
        PurchaseTimer -= 1 / 60;
        if (PurchaseTimer <= 0)
        {
            PurchaseMessage = "";
            with (oShopkeepSprite)
            {
                switch_pose(1);
            }
        }
    }
}

// ---------------------------------------------------------------- FazEnt Representative (his own grid menu)
// Only animatronics you could field are on his list; the AP item is a free tile at the front (he pays nothing).
ap_fazent_setup = function(fz)
{
    var keep = [];
    var arr = fz.SorterArray;
    for (var i = 0; i < array_length(arr); i++)
    {
        if (ap_anim_fieldable(arr[i])) array_push(keep, arr[i]);
    }
    var loc = ap_shop_next_loc(10);
    if (loc != -1) array_insert(keep, 0, -1);
    fz.APLoc = loc;
    fz.SorterArray = keep;
    fz.SelectedTile = (array_length(keep) > 0) ? keep[0] : -2;
}

// Copy of vanilla (oShopMenu_FazEntRep_Create_0) + the AP tile (-1) + an empty-list guard.
ap_fazent_draw = function()
{
    shader_set(shRecolor);
    var Pal = [16777215, 10461087, 1248964, 0];
    replace_color(13695200, 7389320, 5662772, 3354368, Pal[0], Pal[1], Pal[2], Pal[3]);
    var Dark = 3354368;
    var Light = 13695200;
    var BoxX = SelectionBoxOffset;
    var BoxY = 2;
    var BoxesPerRow = 8;
    var BoxWidth = BoxesPerRow * 48;
    var BoxHeight = 220;
    SelectionBoxOffset += ((8 - SelectionBoxOffset) / 10);
    var ConfirmBoxX = 448;
    var ConfirmBoxY = 68 + ConfirmBoxOffset;
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);
    draw_set_font(global.FontHanddrawn);
    draw_sprite_ext(sTextBox, 0, ConfirmBoxX, ConfirmBoxY, 2, 1.5, 0, c_white, 1);
    draw_text_color(ConfirmBoxX + 48, ConfirmBoxY + 16, "Yes", Dark, Dark, Dark, Dark, 1);
    draw_text_color(ConfirmBoxX + 48, ConfirmBoxY + 48, "No", Dark, Dark, Dark, Dark, 1);
    ConfirmHandY += (((32 * ConfirmOption) - ConfirmHandY) / 2);
    draw_sprite(sSelectionHand, 0, ConfirmBoxX + 28, ConfirmBoxY + 32 + ConfirmHandY);
    draw_rectangle_color(0, 240, 640, 360, Dark, Dark, Dark, Dark, false);
    draw_sprite_stretched(sTextBox, 1, BoxX, BoxY, BoxWidth + 20, BoxHeight + 20);
    if (!surface_exists(TileSurf))
    {
        TileSurf = surface_create(BoxWidth, BoxHeight);
    }
    surface_set_target(TileSurf);
    draw_clear_alpha(c_black, 0);
    var ListLength = array_length(SorterArray);
    var RowCount = max(1, ceil(ListLength / BoxesPerRow));
    var HorizontalShift = input_check_pressed(5) - input_check_pressed(3);
    var VerticalShift = input_check_pressed(4) - input_check_pressed(2);
    if (WaitForConfirm)
    {
        if (VerticalShift != 0)
        {
            ConfirmOption = !ConfirmOption;
        }
        ConfirmBoxOffset += ((0 - ConfirmBoxOffset) / 5);
        DescBoxY += ((232 - DescBoxY) / 5);
        if (input_check_pressed(0))
        {
            WaitForConfirm = false;
            audio_play_sound(sfxCamSwitch, 5, false);
            input_clear(0);
            if (!ConfirmOption)
            {
                if (SelectedTile == -1)
                {
                    oAP.ap_shop_bought({ APLoc: APLoc });
                    oAP.APFazEntLastLoc = APLoc;
                    APLoc = -1;
                    for (var q = array_length(SorterArray) - 1; q >= 0; q--)
                    {
                        if (SorterArray[q] == -1) array_delete(SorterArray, q, 1);
                    }
                    ListLength = array_length(SorterArray);
                    SelectedColumn = 0;
                    SelectedRow = 0;
                    SelectedTile = (ListLength > 0) ? SorterArray[0] : -2;
                    TileValue = (SelectedTile >= 0) ? calculate_value(SelectedTile) : 0;
                    with (oShopkeepSprite)
                    {
                        purchase_made();
                        purchase_voiceclip();
                    }
                    audio_play_sound(sfxRegister, 10, false);
                    DescText = "";
                    // he only ever does one deal a visit: his lines, then the shop closes
                    if (oAP.ap_shop_single(10))
                    {
                        oAP.ap_shop_end_talk(oAP.APFazEntLastLoc);
                        instance_destroy();
                    }
                }
                else if (SelectedTile >= 0)
                {
                    global.EndlessInventory.MarkiplierPoints++;
                    earn_money(TileValue);
                    global.Jumpscare = SelectedTile;
                    array_push(global.AllTimeSalvages, SelectedTile);
                    with (oShopkeepSprite)
                    {
                        purchase_made();
                        if (string_pos("Chica", global.Descriptions[global.Jumpscare][0]) != 0)
                        {
                            bitcrush_sound(voc_FazEntRep_BuyChica);
                        }
                        else
                        {
                            purchase_voiceclip();
                        }
                    }
                    audio_play_sound(sfxRegister, 10, false);
                    oAP.ap_shop_conclude();
                    instance_destroy();
                }
            }
        }
    }
    else
    {
        ConfirmBoxOffset += ((180 - ConfirmBoxOffset) / 5);
        DescBoxY += ((360 - DescBoxY) / 5);
        SelectedColumn = (SelectedColumn + HorizontalShift + BoxesPerRow) % BoxesPerRow;
        SelectedRow = (SelectedRow + VerticalShift + RowCount) % RowCount;
        if ((SelectedColumn + (SelectedRow * BoxesPerRow)) >= ListLength)
        {
            SelectedRow = 0;
        }
    }
    shader_reset();
    var AnimName = "But nobody came.";
    if (SelectedTile == -1) AnimName = "Archipelago Item";
    else if (SelectedTile >= 0) AnimName = global.UnlockedAnimatronics[SelectedTile] ? global.Descriptions[SelectedTile][0] : "???";
    for (var i = 0; i < ListLength; i++)
    {
        var TileX = (i % BoxesPerRow) * 48;
        var TileY = floor(i / BoxesPerRow) * 48;
        var TID = SorterArray[i];
        var Sel = (SelectedColumn + (SelectedRow * BoxesPerRow)) == i;
        if (Sel)
        {
            SelectedTile = TID;
            ViewOffsetTarget = clamp((BoxHeight / 2) - (TileY + 24), BoxHeight - (RowCount * 48), 0);
            if (input_check_pressed(0) && !WaitForConfirm)
            {
                WaitForConfirm = true;
                audio_play_sound(sfxCamSwitch, 5, false);
                if (TID == -1) DescText = "Take the Archipelago item?";
                else DescText = "Recruit " + AnimName + " for $" + string_format(TileValue, 1, 2) + "?";
                ConfirmOption = false;
            }
        }
        if (TID == -1)
        {
            var apic = oAP.ap_item_icon(APLoc);
            if (oAP.APItemSpr48 != -1 && apic[0] == oAP.APItemSpr)
            {
                // the 48x48 icon, drawn like a face tile (centre origin)
                draw_outline(Sel ? 1316072 : 5662772, oAP.APItemSpr48, 0, TileX + 24, TileY + 24 + ViewOffset);
                draw_sprite(oAP.APItemSpr48, 0, TileX + 24, TileY + 24 + ViewOffset);
            }
            else
            {
                draw_outline(Sel ? 1316072 : 5662772, sTileBase, 0, TileX, TileY + ViewOffset);
                draw_sprite(sTileBase, 0, TileX, TileY + ViewOffset);
                draw_sprite(apic[0], apic[1], TileX + 24, TileY + 24 + ViewOffset);
            }
        }
        else
        {
            draw_outline(Sel ? 1316072 : 5662772, global.IconTiles[TID], 2, TileX, TileY + ViewOffset);
            if (!global.UnlockedAnimatronics[TID])
            {
                shader_set(shFlash);
                draw_sprite_ext(global.IconTiles[TID], 2, TileX, TileY + ViewOffset, 1, 1, 0, Dark, 1);
            }
            else
            {
                draw_sprite(global.IconTiles[TID], 2, TileX, TileY + ViewOffset);
            }
            shader_reset();
        }
    }
    if (HorizontalShift != 0 || VerticalShift != 0)
    {
        TileValue = (SelectedTile >= 0) ? calculate_value(SelectedTile) : 0;
        audio_play_sound(sfxBump, 5, false);
    }
    ViewOffset += ((ViewOffsetTarget - ViewOffset) / 5);
    shader_set(shRecolor);
    replace_color(13695200, 7389320, 5662772, 3354368, Pal[0], Pal[1], Pal[2], Pal[3]);
    surface_reset_target();
    draw_surface(TileSurf, BoxX + 10, BoxY + 10);
    BoxY += (BoxHeight + 20);
    var Text = string_upper(AnimName) + ((SelectedTile == -2) ? "" : (" ($" + string_format(TileValue, 1, 2) + ")"));
    draw_sprite_stretched(sTextBox, 1, BoxX, BoxY, BoxWidth + 20, 116);
    draw_set_font(global.FontW97White);
    if (SelectedTile >= 0)
    {
        draw_sprite(sEndlessStickers_Gray, global.EndlessStickers[SelectedTile] + 1, BoxX + 6 + 5 + 8, BoxY + 1 + 8 + 10);
    }
    draw_text_ext_color(BoxX + 6 + 16 + 9, BoxY + 1 + 8, Text, 15, BoxWidth - 10, Light, Light, Light, Light, 1);
    if (SelectedTile == -1) Text = oAP.ap_item_line(APLoc);
    else if (SelectedTile >= 0) Text = global.Descriptions[SelectedTile][1];
    else Text = "All available animatronics have been salvaged.";
    draw_text_ext_color(BoxX + 6 + 8, BoxY + 1 + 8 + 30, Text, 15, BoxWidth - 10, Light, Light, Light, Light, 1);
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);
    draw_set_font(global.FontHanddrawn);
    draw_sprite_ext(sTextBox, 0, 0, DescBoxY, 10, 2, 0, c_white, 1);
    draw_text_ext_color(16, DescBoxY + 16, DescText, 32, 544, Dark, Dark, Dark, Dark, 1);
    if (input_check_pressed(1) && !WaitForConfirm)
    {
        with (oTextBox)
        {
            ExternalPause = false;
            CurrentTextboxY = other.DescBoxY;
        }
        instance_destroy();
    }
    shader_reset();
}

// ---------------------------------------------------------------- Rockstar Foxy's chests
APFoxyChest = undefined;     // { loc } once the Archipelago Chest is bought
APFoxyPending = undefined;   // { inst, kind (1 AP item, 2 trap), loc, done }

// Randomize Rockstar Shops: each of Foxy's three chests holds a check, paid out as the first GOOD
// reward (an upgrade, cartridge or Ultra) that chest rolls on this difficulty; after that the chest is back to normal.
// Without "foxy_archipelago_chest" in slot data, the chest checks are bought from his list instead.
ap_foxy_chest_check_open = function(size)
{
    if (!ap_rockstar_on() || ap_sd("foxy_archipelago_chest", -1) == -1) return false;
    return !ap_is_checked(ap_rock_loc(3, size));
}

// "{chance of getting the Archipelago item}% chance for (whose item)", with "your own"
// lowercase mid-sentence. The chance is the chest's own odds of a good reward (oRockstarFoxy_Chests Create): the
// Swashbuckler's always has one (100%), the First Mate's is empty 25% of the time (75%), the Captain's pays out a good
// reward on rolls 51-100 (50%).
ap_foxy_chest_desc = function(size, desc)
{
    var pct = (size == 0) ? 100 : ((size == 1) ? 75 : 50);
    var whose = ap_item_line(ap_rock_loc(3, size));
    if (string_copy(whose, 1, 5) == "Your ") whose = "your " + string_delete(whose, 1, 5);
    return desc + " " + string(pct) + "% chance for " + whose;
}

ap_foxy_chest_setup = function(ch)
{
    // A chest never hands out an animatronic you couldn't field (keeps the logic sound).
    if (ch.Reward.Type == "Animatronic" && !ap_anim_fieldable(ch.Reward.ID))
    {
        var pool = [];
        for (var a = 0; a < 90; a++)
        {
            if (!array_contains(global.AllTimeSalvages, a) && ap_anim_fieldable(a)) array_push(pool, a);
        }
        if (array_length(pool) > 0)
        {
            var pick = pool[irandom(array_length(pool) - 1)];
            ch.Reward = { Name: global.Descriptions[pick][0], Type: "Animatronic", Desc: global.Descriptions[pick][1], Price: 0, ID: pick };
        }
        else
        {
            ch.Reward = { Name: "Nothing", Type: "Nothing", Desc: "Try again.", Price: 0, ID: 0 };
        }
    }
    if (!is_struct(APFoxyChest))
    {
        // one of his own chests: its first good reward is the check (see ap_foxy_chest_check_open)
        var size = ch.RewardSize;
        if (array_contains(["Upgrade", "Cartridge", "Consumable"], ch.Reward.Type) && ap_foxy_chest_check_open(size))
        {
            var cloc = ap_rock_loc(3, size);
            ch.Reward = { Name: "Archipelago Item", Type: "APItem", Desc: ap_item_line(cloc), Price: 0, ID: 0, Loc: cloc };
            APFoxyPending = { inst: ch, kind: 1, loc: cloc, done: false, effect: -1 };
            ap_log("Foxy chest " + string(size) + ": first good reward -> check " + string(cloc));
        }
        return;
    }
    var loc = APFoxyChest.loc;
    APFoxyChest = undefined;
    var odds = ap_sd("foxy_chest_odds", [50, 35, 15]);
    var r = irandom(99);
    // no AP item left: the trap has its full AP Chest Trap Chance (slot data foxy_chest_trap_full), filler the rest
    // (seeds without it: the filler / trap split stays the same, over the whole 100%)
    var trapPct = odds[2];
    if (loc == -1)
    {
        trapPct = ap_sd("foxy_chest_trap_full", -1);
        if (trapPct < 0) trapPct = (odds[1] + odds[2] > 0) ? (100 * odds[2] / (odds[1] + odds[2])) : 0;
    }
    if (loc != -1 && r < odds[0])
    {
        ch.Reward = { Name: "Archipelago Item", Type: "APItem", Desc: ap_item_line(loc), Price: 0, ID: 0, Loc: loc };
        APFoxyPending = { inst: ch, kind: 1, loc: loc, done: false, effect: -1 };
    }
    else if (r >= 100 - trapPct && ap_pick_weighted(ap_sd("trap_weights", [])) != -1)
    {
        // a trap of the seed's own kinds and weights (local: nobody else gets it)
        var t = ap_pick_weighted(ap_sd("trap_weights", []));
        ch.Reward = { Name: "Bad Luck!", Type: "APTrap", Desc: ap_effect_name(800 + t), Price: 0, ID: 0 };
        APFoxyPending = { inst: ch, kind: 2, loc: -1, done: false, effect: 800 + t };
    }
    else
    {
        // filler of the seed's own kinds and weights (local)
        var f = ap_pick_weighted(ap_sd("filler_weights", []));
        if (f == -1) f = 9;   // $1.00
        ch.Reward = { Name: ap_effect_name(700 + f), Type: "APFiller", Desc: "", Price: 0, ID: 0 };
        APFoxyPending = { inst: ch, kind: 3, loc: -1, done: false, effect: 700 + f };
    }
    ap_log("Foxy AP chest: roll " + string(r) + " -> " + ch.Reward.Type + " " + ch.Reward.Name);
}

// index picked from a list of weights, or -1 when they're all 0
ap_pick_weighted = function(w)
{
    if (!is_array(w)) return -1;
    var tot = 0;
    for (var i = 0; i < array_length(w); i++) tot += max(0, w[i]);
    if (tot <= 0) return -1;
    var r = random(tot);
    for (var i = 0; i < array_length(w); i++)
    {
        r -= max(0, w[i]);
        if (r < 0) return i;
    }
    return array_length(w) - 1;
}

// a filler (700+) or trap (800+) item's name, from the seed's slot data
ap_effect_name = function(code)
{
    var list = (code >= 800) ? ap_sd("trap_names", []) : ap_sd("filler_names", []);
    var i = (code >= 800) ? code - 800 : code - 700;
    if (is_array(list) && i >= 0 && i < array_length(list)) return string(list[i]);
    return "";
}

ap_foxy_tick = function()
{
    if (!is_struct(APFoxyPending)) return;
    var ch = APFoxyPending.inst;
    if (!instance_exists(ch))
    {
        APFoxyPending = undefined;
        return;
    }
    if (APFoxyPending.done || ch.Frame <= 210) return;
    APFoxyPending.done = true;
    audio_stop_sound(sfxBitKnockout);
    if (APFoxyPending.kind == 1)
    {
        global.Jumpscare = 1;
        audio_play_sound(sfxBitCollect, 10, false);
        ap_shop_bought({ APLoc: APFoxyPending.loc });
    }
    else if (APFoxyPending.kind == 2)
    {
        // into the same queue as received traps: it springs when it can (most on your next night)
        global.Jumpscare = -2;
        array_push(APState.queue, APFoxyPending.effect);
        ap_save_state();
        ap_say("Bad Luck! Prepare for trouble...");
    }
    else
    {
        global.Jumpscare = 1;
        audio_play_sound(sfxBitCollect, 10, false);
        array_push(APState.queue, APFoxyPending.effect);
        ap_save_state();
    }
}

// ---------------------------------------------------------------- Carnie: beating Medium pays an AP item too
ap_carnie_aftermath = function()
{
    if (!MinigameFailed && HardMode == 1)
    {
        var loc = oAP.ap_shop_next_loc(7);
        if (loc != -1) oAP.ap_shop_bought({ APLoc: loc });
    }
    APOrigAftermath();
}

// ---------------------------------------------------------------- Tipsy Bird: her gift is the AP item
// Patches her "Bar_PickTipsy" text pages in place: the Barrier Booze page gives the AP item instead.
ap_tipsy_patch = function(tb)
{
    if (!variable_instance_exists(tb, "Text") || !is_array(tb.Text)) return;
    var n = array_length(tb.Text);
    var p = -1;
    for (var i = 0; i < n; i++)
    {
        if (tb.Text[i] == "Got a bottle of Barrier Booze!")
        {
            p = i;
            break;
        }
    }
    if (p == -1) return;
    var loc = ap_shop_next_loc(11);
    if (loc == -1)
    {
        tb.Text[p] = "Got a bottle of Barrier Booze! ";   // mark as seen
        return;
    }
    tb.Text[p] = "Got " + ap_item_name(loc) + "!";
    tb.Function[p] = method(tb, function()
    {
        oAP.ap_shop_bought({ APLoc: oAP.ap_shop_next_loc(11) });
    });
    for (var i = p + 1; i < n; i++)
    {
        var t = tb.Text[i];
        if (string_pos("Hold onto that!", t) == 1) tb.Text[i] = "I hope it was somethin' you were lookin' for. Good luck with the rest of the Archipelago!";
        else if (string_pos("...Well, it will once you take that pendant", t) == 1) tb.Text[i] = "And good luck with that Eleanor challenge too, hun.";
        else if (string_pos("I don't think it'll be of much use to YOU", t) == 1) tb.Text[i] = "Now get on outta here, Afton. And don't drink and drive.";
    }
    ap_log("Tipsy gift -> AP item " + string(loc));
}

// ---------------------------------------------------------------- Eleanor: a challenge paying out the AP item
APEleanorLoc = -1;

ap_eleanor_tick = function()
{
    var ch = global.EleanorChallenge;
    if (is_struct(ch))
    {
        APEleanorLoc = variable_struct_exists(ch, "APLoc") ? ch.APLoc : -1;
        // The night clear pays a challenge out in its own Draw at Frame 126, and the pop-up it makes there draws in that
        // same pass. An Archipelago challenge (Reward 4) has no payout there, so the pop-up would fall back to its
        // default text, "+$10.00" (oScorePopup DollarAmount 10), before anything here could relabel it. So pay it
        // out here, one step earlier, exactly as the game would: its own
        // block then finds no indicator and skips.
        if (APEleanorLoc != -1 && ch.Reward == 4 && instance_exists(oEleanorChallengeIndicator) && instance_exists(oNightClear_Endless) && oNightClear_Endless.Frame == 126)
        {
            with (instance_create_depth(oEleanorChallengeIndicator.x + 16, oEleanorChallengeIndicator.y, -1, oScorePopup))
            {
                TargetOffset = 32;
                CustomText = "Archipelago\nitem got!";
            }
            instance_destroy(oEleanorChallengeIndicator);
            audio_play_sound(sfxBitCollect, 10, false);
            if (ch.IsPlus) unlock_guard(14);   // (vanilla: surviving a "+" challenge)
            global.EleanorChallenge = undefined;
            ap_shop_bought({ APLoc: APEleanorLoc });
            APEleanorLoc = -1;
            ap_log("Eleanor: Archipelago challenge paid out");
        }
        return;
    }
    if (APEleanorLoc == -1) return;
    if (instance_exists(oNightClear_Endless) && oNightClear_Endless.Frame > 126)
    {
        ap_shop_bought({ APLoc: APEleanorLoc });
        with (oScorePopup)
        {
            if (variable_instance_exists(id, "CustomText") && CustomText == "") CustomText = "Archipelago\nitem got!";
        }
    }
    APEleanorLoc = -1;
}

// ---------------------------------------------------------------- hooks (called from ap_hooks every step)
ap_shop_hooks = function()
{
    ap_ds_tick();   // first: everything below reads what's owned on the current difficulty
    ap_true_ending_tick();
    ap_golden_fredsweeper_tick();
    ap_bonus_tick();
    ap_fazent_tick();
    ap_minigame_tick();
    ap_eleanor_tick();
    ap_foxy_tick();
    with (oEleanorChallengeIndicator)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            if (is_struct(global.EleanorChallenge) && global.EleanorChallenge.Reward == 4 && variable_instance_exists(id, "Desc"))
            {
                Desc = string_replace(Desc, "(REWARD: $0.00)", "(REWARD: Archipelago item)");
            }
        }
    }
    if (room != EndlessShop) return;
    with (oInteraction_Shop)
    {
        if (!variable_instance_exists(id, "ap_done") && variable_instance_exists(id, "generate_inventory"))
        {
            ap_done = true;
            generate_inventory = method(id, oAP.ap_generate_inventory);
            Rerolls -= 1;
            RerollPrice -= 3;
            generate_inventory([]);
        }
    }
    with (oShopMenu)
    {
        if (object_index == oShopMenu && !variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            draw_everything = method(id, oAP.ap_shop_draw_everything);
        }
    }
    with (oShopMenu_FazEntRep)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            oAP.ap_fazent_setup(id);
            TileValue = (SelectedTile >= 0) ? calculate_value(SelectedTile) : 0;
            draw_everything = method(id, oAP.ap_fazent_draw);
        }
    }
    with (oCarnieMinigame)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            APOrigAftermath = minigame_fail_aftermath;
            minigame_fail_aftermath = method(id, oAP.ap_carnie_aftermath);
        }
    }
    with (oRockstarFoxy_Chests)
    {
        if (!variable_instance_exists(id, "ap_done"))
        {
            ap_done = true;
            oAP.ap_foxy_chest_setup(id);
        }
    }
    if (global.Shop == 11)
    {
        with (oTextBox) oAP.ap_tipsy_patch(id);
    }
}
