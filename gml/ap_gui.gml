// oAP Draw GUI End (GUI layer is 640x360, same coordinates as the game's menus)
if (!variable_instance_exists(id, "GuiProbeRoom") || GuiProbeRoom != room)
{
    GuiProbeRoom = room;
    ap_log("room " + room_get_name(room));
}
// Nothing to draw this frame: touch nothing. The game sometimes leaves its recolour shader on across frames, and
// relies on it: a dialogue box that closes during its Draw never reaches its Post Draw's shader_reset, so the Angel
// scenes (OMC's shop, the boat) stay red after anyone talks. A shader_reset here every frame would turn them green.
var showStatus = room == TitleScreen4LD || room == TitleScreenMap;   // only on the main menu
var apRodneyOut = variable_struct_exists(APState, "rodney") && APState.rodney;
var apKPIcon = false;
with (oShopItem_KingsPrize) if (variable_instance_exists(id, "APPrize") && Frame >= 200 && y > -56) apKPIcon = true;
if (!showStatus && !apRodneyOut && !apKPIcon) exit;
var apOldShader = shader_current();   // put back at the end

// The game renders in 3D and leaves its camera applied during the GUI events, so plain 2D draws in Draw GUI don't
// show up. Apply our own 640x360 camera and a clean GPU state (no depth test, identity matrices), undone afterwards.
gpu_push_state();
shader_reset();
gpu_set_ztestenable(false);
gpu_set_zwriteenable(false);
gpu_set_cullmode(cull_noculling);
gpu_set_blendmode(bm_normal);
gpu_set_colorwriteenable(true, true, true, true);
matrix_set(matrix_world, matrix_build_identity());
var apOldView = matrix_get(matrix_view);
var apOldProj = matrix_get(matrix_projection);
if (!variable_instance_exists(id, "APGuiCam")) APGuiCam = camera_create_view(0, 0, 640, 360);
camera_apply(APGuiCam);
draw_set_colour(c_white);
draw_set_alpha(1);
draw_set_halign(fa_left);
draw_set_valign(fa_top);
draw_set_font(global.FontW97White);

// Rodney Trap: Rodney's friend, bottom-left (ap_traps.gml)
ap_rodney_draw();
draw_set_colour(c_white);
draw_set_alpha(1);
draw_set_halign(fa_left);
draw_set_font(global.FontW97White);

// (showStatus, above: only on the main menu, not once you're picking a mode / difficulty / guard)
if (showStatus)
{
    var txt;
    if (APKey == "") txt = "Archipelago: start the client and connect";
    else txt = "Archipelago: " + APSlotName + (APConnected ? " (connected)" : " (client offline)");
    var w = string_width(txt) + 12;
    draw_set_alpha(0.75);
    draw_rectangle_color(2, 336, 2 + w, 357, c_black, c_black, c_black, c_black, false);
    draw_set_alpha(1);
    draw_text(8, 338, txt);
}

// (Minigame Score Checks' next target: the Games tab's own "SCORE TO BEAT" line, ap_patch.csx; Extras: ap_draw_end.gml)
// (Daily Challenge tile and locked difficulties: ap_draw_end.gml)
// (Rockstar Foxy's chest opened on an Archipelago item: drawn in ap_draw_end.gml, the chest's own pass)
// King's Prize stopped on the Archipelago outcome: its wheel tile shows the AP icon. Each wheel frame is 56x56: a ring
// around a black disc with a 32x32 prize picture in the middle. The wheel stops on the coin (the AP outcome borrows
// its Image 2), so the coin is covered with that same black (it reaches 21.3 px from the centre, the ring starts at
// 22.2) and the 32x32 AP icon goes where the prizes go, so it's the same size as the other prizes. It's the coloured
// version, as the wheel is in full colour.
with (oShopItem_KingsPrize)
{
    if (variable_instance_exists(id, "APPrize") && Frame >= 200 && y > -56)
    {
        draw_set_circle_precision(64);
        draw_circle_color(x, y, 22, c_black, c_black, false);
        draw_set_circle_precision(24);   // (GameMaker's default)
        draw_sprite(oAP.APItemSprKP, 0, x, y);   // (the coloured icon)
    }
}
draw_set_alpha(1);
matrix_set(matrix_view, apOldView);
matrix_set(matrix_projection, apOldProj);
gpu_pop_state();
if (apOldShader != -1) shader_set(apOldShader);   // (its uniforms are untouched: nothing here sets any)
