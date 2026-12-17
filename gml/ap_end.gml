// oAP End Step: catch instances created during this frame's Steps/Alarms, reconcile guards, flush checks.
ap_title_hooks();
ap_hooks();
ap_drop_trophy_popups();
if (ap_active())
{
    ap_guards_sync();
    if (instance_exists(oCamera) && room == Office)
    {
        ap_controls_enforce();
        ap_block_locked_inputs();
    }
    APNightFrames = (room == Office && instance_exists(oCamera)) ? (APNightFrames + 1) : 0;
    if (APNightFrames == 60) ap_quota_notice();   // (1 s in, once the office is up)
    ap_effects_tick();
}
if (APKey != "") ap_skins_tick();   // (in a seed's save only: the lobby's choices are never kept)
if (APOutDirty && APKey != "")
{
    APOutTimer++;
    if (APOutTimer >= 10)
    {
        APOutTimer = 0;
        ap_save_state();
        ap_write_out();
    }
}
