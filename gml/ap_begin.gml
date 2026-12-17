// oAP Begin Step: poll the client file twice a second, patch freshly created 4LD instances before they draw.
APPollTimer++;
if (APPollTimer >= 30)
{
    APPollTimer = 0;
    ap_poll();
}
ap_title_hooks();
ap_hooks();
if (ap_active() && instance_exists(oCamera) && room == Office) ap_block_locked_inputs();
