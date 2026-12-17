// =====================================================================
//  Traps that need more than one line (part of oAP Create; appended after ap_shop.gml).
//    Fake Audio Cues Trap (item 804): for the rest of the night, real audio cues
//      from the game play at random moments, mostly the cues of animatronics that are in the night. No text.
//    Rodney Trap: Rodney's friend, a mirrored Rodney in the bottom-LEFT corner. He works like Rodney (quips, and
//      his lines for minigame fails, purchases, tokens and the TV), shows up everywhere but the pause menu, and
//      stays until you beat a night with him there. No text: he just shows up.
// =====================================================================

// ---------------------------------------------------------------- Fake Audio Cues Trap
// Each animatronic's own warning cues (from its object's code; the ones that tell you to act, not its blocked /
// leaving / jumpscare sounds), [animatronic id, [sounds]]. Animatronics with no sound cue aren't listed.
APFakeCueTable = [
    [0, [sfxFreddyLaugh1, sfxFreddyLaugh2, sfxSteps]], [1, [sfxGrowl, sfxSteps]], [2, [sfxGrowl, sfxSteps]],
    [3, [sfxFoxyRun]], [4, [sfxGoldenFreddyGiggle]], [5, [sfxEndoCreak, sfxServo]],
    [7, [voc_ToyBonnie_ISeeYou, voc_ToyBonnie_ISpy, voc_ToyBonnie_OhSecurityGuy, voc_ToyBonnie_FindYouEventually]],
    [9, [sfxMangleGarble]], [10, [sfxMetalFootstep]],
    [12, [voc_WitheredChica_InHereSomewhere, voc_WitheredChica_SqueezePastHere, voc_WitheredChica_NeedAHug]],
    [13, [sfxFreddleScreech_Foxy]], [14, [voc_BB_Hi, voc_BB_Hello2, voc_BB_Hello3, voc_BB_Laugh1, voc_BB_Laugh2]],
    [15, [voc_JJ_Hello, voc_JJ_HelloThere2]], [17, [voc_ShadowFreddy_Laugh]], [18, [sfxRWQ]],
    [20, [sfxSpringtrapMove1, sfxSpringtrapMove2]], [21, [sfxPlushtrapScrape]],
    [23, [voc_NightmareBB_Laugh1, voc_NightmareBB_Laugh2, voc_NightmareBB_Laugh3]],
    [24, [sfxNightmarionneAppear, sfxNightmarionneGarble]], [25, [voc_Lolbit_Giggle, voc_Lolbit_Giggle2, voc_Lolbit_Giggle3]],
    [26, [sfxBaby]], [27, [voc_FuntimeFreddy_HereICome, voc_FuntimeFreddy_OverHere, voc_FuntimeFreddy_ComeOn1, voc_FuntimeFreddy_ASurprise]],
    [29, [sfxBalloraMusicBox, sfxBalloraWarning]], [30, [voc_Helpy_ClickHere, sfxWindowNotif]],
    [33, [voc_Lefty_Shhhhhhhhhh, sfxVentSqueak2]], [34, [sfxMoltenFreddyClatter]], [35, [sfxScrapBabyRun, sfxClatter]],
    [37, [sfxMalhareBlip, voc_Malhare_LaughAppear]], [40, [sfxCoffeeWarning, sfxCoffeeBounce]], [42, [voc_Chipper_SecretLaugh]],
    [43, [sfxSparkyCue, sfxBark]], [44, [sfxClockTickdown]], [45, [sfxPopgoesMove]], [47, [sfxJackOBonnieRun]],
    [48, [sfxBurning, sfxPlantFootstep]], [49, [sfxBiteOf87]], [53, [sfxSalvageGarble, sfxVentRumble, sfxVentSqueak]],
    [57, [sfxTrashGang_Clatter]], [58, [sfxMrHugsApproach]], [59, [sfxHappyFrogJingle, sfxHappyFrog_Rumble]],
    [62, [sfxOrvilleAppears, voc_Orville_PickACard]], [64, [sfxGrimmFoxyScreech]], [65, [sfxFrostbearWind]],
    [66, [sfxGlamrockFreddy_Footstep1, sfxGlamrockFreddy_Footstep2]], [67, [sfxRoxyCharge]], [68, [sfxMontyWhistle]],
    [71, [sfxMXES_Rise]], [72, [voc_VIP_Hmm1, voc_VIP_Hmm2, voc_VIP_Hmm3]], [73, [sfxMimicGarble, sfxMimicMove]],
    [74, [sfxJackie_Crank]], [75, [sfxBigTopMusicBox]], [78, [sfxMoonLaugh]], [82, [sfxBonJauntyTune, sfxBonClatter]],
    [84, [sfxReagentAppear, sfxReagentBubbling]], [85, [sfxIgnitedFreddy_Laugh]], [87, [sfxDJMMBeat]],
    [88, [sfxRalphMoan_Far1, sfxRalphMoan_Far2, sfxRalphMoan_Close]], [89, [sfxFoxyEXEMeow, voc_FoxyEXE_Laugh]]
];
// plus Music Man's own fake cues (oMusicMan Create), for the "anything" picks
APFakeCueExtra = [sfxPhoneRing, sfxKnocking, sfxFan, sfxWindowScare, sfxClatter];
APFakeCues = 0;          // Fake Audio Cues Traps going this night (more than one: cues come more often)
APFakeCueNext = 0;       // current_time of the next cue
APFakeCueSnd = undefined;
APFakeCueStop = 0;       // current_time to cut the playing cue off

ap_fakecue_start = function()
{
    APFakeCues++;
    if (APFakeCues == 1) APFakeCueNext = current_time + random_range(3000, 8000);   // the first one comes soon
    ap_log("Fake Audio Cues trap: " + string(APFakeCues) + " this night");
}

ap_fakecue_pick = function()
{
    var mine = [];
    var any = array_concat([], APFakeCueExtra);
    for (var i = 0; i < array_length(APFakeCueTable); i++)
    {
        var e = APFakeCueTable[i];
        any = array_concat(any, e[1]);
        if (character_active(e[0])) mine = array_concat(mine, e[1]);
    }
    // mostly the night's own animatronics
    var from = (array_length(mine) > 0 && random(1) < 0.75) ? mine : any;
    return from[irandom(array_length(from) - 1)];
}

ap_fakecue_tick = function()
{
    if (APFakeCues <= 0) return;
    // the night is over (cleared, a death, or quit): the trap is used up
    if (room != Office || !instance_exists(oCamera))
    {
        if (!is_undefined(APFakeCueSnd)) audio_stop_sound(APFakeCueSnd);
        APFakeCueSnd = undefined;
        APFakeCues = 0;
        return;
    }
    if (!is_undefined(APFakeCueSnd) && current_time >= APFakeCueStop)
    {
        audio_stop_sound(APFakeCueSnd);
        APFakeCueSnd = undefined;
    }
    var paused = instance_exists(oJumpscare);
    with (oPauser) if (Paused) paused = true;
    if (paused)
    {
        APFakeCueNext = max(APFakeCueNext, current_time + 1000);
        return;
    }
    if (current_time < APFakeCueNext || !is_undefined(APFakeCueSnd)) return;
    var snd = ap_fakecue_pick();
    APFakeCueSnd = audio_play_sound(snd, 50, false);
    // long sounds (music boxes, tunes) are cut off like Music Man cuts his: a couple of seconds is enough to fool you
    APFakeCueStop = current_time + 1000 * min(audio_sound_length(snd), random_range(1.5, 3.5));
    APFakeCueNext = current_time + random_range(12000, 35000) / APFakeCues;
}

// ---------------------------------------------------------------- Rodney Trap: Rodney's friend
// Sprites: the recoloured frames in art\rodney_friend\ (embedded at build time), else Rodney's own.
ap_load_png_at = function(b64, fname, xo, yo)
{
    if (string_length(b64) < 20) return -1;
    var path = "ap/" + fname;
    var b = buffer_base64_decode(b64);
    buffer_save(b, path);
    buffer_delete(b);
    var spr = sprite_add(path, 1, false, false, xo, yo);
    if (spr == -1) ap_log("could not load " + fname);
    return spr;
}

APRodHeadSpr = [sRodney_Head, sRodney_Head, sRodney_Head];
APRodHeadImg = [0, 1, 2];
APRodNeck = sRodney_Neck;
APRodBody = sRodney_Body;
var hx = sprite_get_xoffset(sRodney_Head);
var hy = sprite_get_yoffset(sRodney_Head);
var h0 = ap_load_png_at("@@RODNEY_HEAD_0@@", "rodney_friend_head_0.png", hx, hy);
var h1 = ap_load_png_at("@@RODNEY_HEAD_1@@", "rodney_friend_head_1.png", hx, hy);
var h2 = ap_load_png_at("@@RODNEY_HEAD_2@@", "rodney_friend_head_2.png", hx, hy);
if (h0 != -1 && h1 != -1 && h2 != -1)
{
    APRodHeadSpr = [h0, h1, h2];
    APRodHeadImg = [0, 0, 0];
}
var nk = ap_load_png_at("@@RODNEY_NECK@@", "rodney_friend_neck.png", sprite_get_xoffset(sRodney_Neck), sprite_get_yoffset(sRodney_Neck));
if (nk != -1) APRodNeck = nk;
var bd = ap_load_png_at("@@RODNEY_BODY@@", "rodney_friend_body.png", sprite_get_xoffset(sRodney_Body), sprite_get_yoffset(sRodney_Body));
if (bd != -1) APRodBody = bd;

APRod = undefined;          // his live state while he's out (APState.rodney says whether he's out)
APRodInNight = false;       // he has been there during the current night

ap_rodney_make = function()
{
    var ID = 46;
    APRod = {
        Frame: 0, BlinkFrames: 0, Position: 0, PositionSpeed: 0, PositionTarget: 0, BounceOffset: 128, BounceSpeed: 0,
        TimeToNextQuip: 999, Randomizer: random_range(0.75, 1.25), CurrentLine: undefined, YOffset: 0,
        SubtitleList: [], SubtitleTimingList: [], SubtitleEntry: 0,
        Quip: array_shuffle(skin_sound_generate_array(get_misc_voicelines(ID, "Quip"), ID, "voc_quip")),
        Fail: array_shuffle(skin_sound_generate_array(get_misc_voicelines(ID, "MinigameFail"), ID, "voc_minigamefail")),
        Item: array_shuffle(skin_sound_generate_array(get_misc_voicelines(ID, "Item"), ID, "voc_itempurchased")),
        Tokens: array_shuffle(skin_sound_generate_array(get_misc_voicelines(ID, "Tokens"), ID, "voc_tokensearned")),
        QuoteNum: 0, QuoteNumFail: 0, QuoteNumItem: 0, QuoteNumTokens: 0
    };
}

ap_rodney_free = function()
{
    if (!is_struct(APRod)) return;
    if (APRod.CurrentLine != undefined) audio_stop_sound(APRod.CurrentLine);
    skin_sound_delete_array(APRod.Quip);
    skin_sound_delete_array(APRod.Fail);
    skin_sound_delete_array(APRod.Item);
    skin_sound_delete_array(APRod.Tokens);
    APRod = undefined;
}

ap_rodney_say = function(snd)
{
    var r = APRod;
    var Subtitles = subtitle(snd);
    r.SubtitleList = Subtitles[0];
    r.SubtitleTimingList = Subtitles[1];
    r.CurrentLine = reverb_sound(snd, 0, 0, false, 3, 1, 0.05);
    r.SubtitleEntry = 0;
    r.PositionTarget = 1;
    r.BounceSpeed = 2;
    r.BlinkFrames = 5;
}

// Step: he leaves once a night is beaten with him there.
ap_rodney_tick = function()
{
    var out = variable_struct_exists(APState, "rodney") && APState.rodney;
    if (!out)
    {
        if (is_struct(APRod)) ap_rodney_free();
        APRodInNight = false;
        return;
    }
    if (room == Office) APRodInNight = true;
    if (APRodInNight && instance_exists(oNightClear_Endless))
    {
        APState.rodney = false;
        APRodInNight = false;
        ap_save_state();
        ap_rodney_free();
        ap_log("Rodney's friend left");
    }
}

// Draw GUI (640x360): Rodney's own oRodney Draw, mirrored to the bottom-left corner.
ap_rodney_draw = function()
{
    if (!variable_struct_exists(APState, "rodney") || !APState.rodney) return;
    // oPauser lives in every night; it's only paused when its Paused flag is set
    var paused = false;
    with (oPauser) if (Paused) paused = true;
    if (paused) return;
    if (!is_struct(APRod)) ap_rodney_make();
    var r = APRod;
    var AI = 10;
    var MousedOver = mouse_in_zone(0, 200, 160, 160);
    var QuipWait = lerp(30, 15, AI / 20) * r.Randomizer;
    r.TimeToNextQuip = min(r.TimeToNextQuip, QuipWait);
    var BodyX = 642;
    var BodyY = 360 + (dsin(r.Frame + 30) * 2) + r.BounceOffset + r.YOffset;
    var BodyAngle = 0;
    var NeckX = BodyX + rot_x(-22, -12, BodyAngle);
    var NeckY = BodyY + rot_y(-22, -12, BodyAngle);
    var NeckAngle = lerp((dsin(r.Frame) * 5) + 8, dsin(r.Frame) * 3, r.Position) + r.BounceOffset;
    var HeadX = NeckX + rot_x(-46, -53, NeckAngle);
    var HeadY = NeckY + rot_y(-46, -53, NeckAngle);
    var HeadAngle = lerp(dsin(r.Frame - 30) * 2, 15, r.Position);
    var HeadSize = 1 + (r.BounceOffset / 20);
    var HeadImage = 0;
    if (r.BlinkFrames > 0)
    {
        r.BlinkFrames--;
        HeadImage = 1;
    }
    else if (r.PositionTarget)
    {
        HeadImage = 2;
    }
    var A = MousedOver ? 0.75 : 1;
    // mirrored: x -> 640 - x, angles and x scales flipped
    draw_sprite_ext(APRodBody, 0, 640 - BodyX, BodyY, -1, 1, -BodyAngle, c_white, A);
    draw_sprite_ext(APRodNeck, 0, 640 - NeckX, NeckY, -1, 1, -NeckAngle, c_white, A);
    draw_sprite_ext(APRodHeadSpr[HeadImage], APRodHeadImg[HeadImage], 640 - HeadX, HeadY, -1 / HeadSize, HeadSize, -HeadAngle, c_white, A);
    if (irandom(100) == 0 && r.BlinkFrames == 0 && !r.PositionTarget)
    {
        r.BlinkFrames = 10;
        r.BounceSpeed = 0.25;
    }
    r.Position += r.PositionSpeed;
    r.PositionSpeed = lerp(r.PositionSpeed, (r.PositionTarget - r.Position) * 0.8, 0.2);
    r.BounceOffset += r.BounceSpeed;
    r.BounceSpeed = lerp(r.BounceSpeed, (0 - r.BounceOffset) * 0.8, 0.2);
    r.Frame++;
    if (r.TimeToNextQuip > 0 && r.CurrentLine == undefined)
    {
        r.TimeToNextQuip -= 1 / 60;
        if (r.TimeToNextQuip <= 0)
        {
            ap_rodney_say(r.Quip[r.QuoteNum % array_length(r.Quip)]);
            r.QuoteNum++;
        }
        if (r.CurrentLine == undefined && r.TimeToNextQuip < (QuipWait * 0.5) && (audio_is_playing(sfxBitExplosion) || audio_is_playing(sfxBitFail)) && r.QuoteNumFail < 6)
        {
            ap_rodney_say(r.Fail[r.QuoteNumFail % array_length(r.Fail)]);
            r.QuoteNumFail++;
        }
        if (r.CurrentLine == undefined && r.TimeToNextQuip < (QuipWait * 0.5) && audio_is_playing(sfxRegister) && r.QuoteNumItem < 4)
        {
            ap_rodney_say(r.Item[r.QuoteNumItem % array_length(r.Item)]);
            r.QuoteNumItem++;
        }
        if (r.CurrentLine == undefined && r.TimeToNextQuip < (QuipWait * 0.1) && audio_is_playing(sfxBitCollect) && r.QuoteNumTokens < 4)
        {
            ap_rodney_say(r.Tokens[r.QuoteNumTokens % array_length(r.Tokens)]);
            r.QuoteNumTokens++;
        }
        var RodneyTV = false;
        with (oOffice_TV)
        {
            if ((TVOn && OffsetSpeed < -2) && (CurrentAnimation == 13 || CurrentAnimation == 23 || CurrentAnimation == 24)) RodneyTV = true;
        }
        if (r.CurrentLine == undefined && r.TimeToNextQuip < (QuipWait * 0.9) && RodneyTV)
        {
            ap_rodney_say(choose(voc_Rodney_TV_LoveThisChannel, voc_Rodney_TV_SomethinGood));
        }
    }
    if (r.CurrentLine != undefined)
    {
        if (!audio_is_playing(r.CurrentLine))
        {
            r.TimeToNextQuip = QuipWait;
            r.CurrentLine = undefined;
            r.Randomizer = random_range(0.75, 1.25);
            r.PositionTarget = 0;
            r.BounceSpeed = 2;
            r.BlinkFrames = 5;
        }
        else if (subtitles_enabled() && r.SubtitleEntry < array_length(r.SubtitleList))
        {
            draw_set_halign(fa_center);
            draw_set_font(global.FontW97Black);
            var SubtitleText = string_upper(global.Descriptions[46][0]) + ": " + r.SubtitleList[r.SubtitleEntry];
            for (var FontDirection = 0; FontDirection < 360; FontDirection += 15)
            {
                for (var FontBold = 1; FontBold <= 3; FontBold++)
                {
                    draw_text_ext(320 + round(lengthdir_x(FontBold, FontDirection)), 314 + round(lengthdir_y(FontBold, FontDirection)), SubtitleText, 15, 400);
                }
            }
            draw_set_font(global.FontW97White);
            draw_text_ext(320, 314, SubtitleText, 15, 400);
            var SubtitleEndpoint = 999;
            if (r.SubtitleEntry < (array_length(r.SubtitleTimingList) - 1)) SubtitleEndpoint = r.SubtitleTimingList[r.SubtitleEntry + 1];
            if (audio_sound_get_track_position(r.CurrentLine) > SubtitleEndpoint) r.SubtitleEntry++;
            draw_set_halign(fa_left);
        }
    }
    if (MousedOver) r.YOffset += ((100 - r.YOffset) / 5);
    else r.YOffset -= (r.YOffset / 5);
}
