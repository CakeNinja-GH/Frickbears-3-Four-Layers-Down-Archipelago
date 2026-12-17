// oAP Draw End: undo ap_draw_begin's AngelMode before the shop picker's Post Draw, and keep its targeting on the
// centre door (the side walls are blank).
with (oEndless_ShopPickerRoom)
{
    if (variable_instance_exists(id, "APAngelDrawOnly") && APAngelDrawOnly)
    {
        AngelMode = false;
        APAngelDrawOnly = false;
        CamRotationH = clamp(CamRotationH, -44, 44);
    }
}

// Rockstar Foxy's chest opened on an Archipelago item: the item's icon pops out of it, where and how the chest draws
// its own rewards (oRockstarFoxy_Chests Draw: centred on ChestX, 180 - ChestOffset, its fixed palette). The chest has
// no icon for these, and the GUI layer doesn't line up with it, so it's drawn here, in the chest's own pass.
with (oRockstarFoxy_Chests)
{
    if (Open && is_struct(Reward) && Reward.Type == "APItem")
    {
        var icon = oAP.ap_item_icon(variable_struct_exists(Reward, "Loc") ? Reward.Loc : -1);
        var spr = icon[0];
        var xo = (sprite_get_width(spr) / -2) + sprite_get_xoffset(spr);
        var yo = (sprite_get_height(spr) / -2) + (sprite_get_yoffset(spr) - ChestOffset);
        var apOldShader = shader_current();   // the chest's Draw leaves its recolour on: put it back after (below)
        gpu_push_state();
        gpu_set_ztestenable(false);
        gpu_set_zwriteenable(false);
        draw_set_colour(c_white);
        draw_set_alpha(1);
        shader_set(shRecolor);
        replace_color(13695200, 7389320, 5662772, 3354368, 16777215, 10461087, 1248964, 0);
        draw_sprite(spr, icon[1], ChestX + xo, 180 + yo);
        shader_reset();
        gpu_pop_state();
        if (apOldShader != -1) shader_set(apOldShader);   // (same palette as the chest's own, so same uniforms)
    }
}

// (Minigame Score Checks: the Games tab's SCORE TO BEAT line is edited in ap_patch.csx; the Extras menu only shows
// the game's own All-Time Hi-Score.)

// trophies unlocked by this frame's Draw events: no popup either (Steps' ones went in End Step)
ap_drop_trophy_popups();

// (A missed salvage quota is announced at the start of the night: ap_quota_notice.)

// Mode picker: drawn here, in the same pass and view as the game's own tiles, so it looks the same windowed and
// fullscreen (the GUI layer doesn't line up with them in windowed mode).
if (ap_active() && instance_exists(oEndless_ModePicker))
{
    var apOldShaderMP = shader_current();   // put back after (see ap_gui.gml)
    gpu_push_state();
    shader_reset();
    gpu_set_ztestenable(false);
    gpu_set_zwriteenable(false);
    gpu_set_blendmode(bm_normal);
    draw_set_colour(c_white);
    draw_set_alpha(1);

    // Daily Challenge: the game's locked tile (as for Party Mode before 5 guards), with our own text instead of
    // "Unlock N more guards to unlock this mode!". Same maths as oEndless_ModePicker's Draw for tile 2.
    with (oEndless_ModePicker)
    {
        if (array_length(OptionTitles) == 2 && variable_instance_exists(id, "APTileSizePre"))
        {
            var T = APTileSizePre;
            var bx = 28 + 400 + ((1 - T) * 92);
            var by = 115 + ((1 - T) * 65);
            var dir = APTimerPre + ((bx + by) / -4);
            bx = round(bx + round(lengthdir_x(2, dir)));
            by = round(by + round(lengthdir_y(2, dir)));
            // the difficulty picker's window is drawn over the tiles: don't draw the tile on top of it
            var covered = false;
            with (oEndless_DifficultyPicker)
            {
                var winTop = 2 + (variable_instance_exists(id, "APOffsetPre") ? APOffsetPre : Offset);
                if (by < winTop + 356 && by + (130 * T) > winTop && bx + (184 * T) > 322) covered = true;
            }
            if (!covered)
            {
                draw_sprite_ext(sEndless_ModeSelect, 3, bx, by, T, T, 0, c_white, 1);
                draw_set_font(global.FontW97White);
                draw_set_halign(fa_center);
                draw_set_valign(fa_middle);
                var txt = "Disabled for Archipelago";
                if (round(T * 50) < 50) draw_text_ext_transformed(bx + round(92 * T), by + round(65 * T), txt, 15, 170, T, T, 0);
                else draw_text_ext(bx + round(92 * T), by + round(65 * T), txt, 15, 170);
                draw_set_valign(fa_top);
                draw_set_halign(fa_left);
            }
        }
    }

    // (locked difficulties: the patched game's own Draw says "Locked" itself, see ap_patch.csx)
    gpu_pop_state();
    if (apOldShaderMP != -1) shader_set(apOldShaderMP);
}
