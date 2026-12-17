// oAP Draw Begin: runs before every instance's Draw event.
// One shopkeeper: the shop picker shows a single centre door between the Angel's blank side walls. The picker
// draws those walls only while AngelMode is set, so it is set here for its Draw event and cleared in Draw End
// (before its Post Draw, which reads AngelMode for the door text and the room it goes to).
with (oEndless_ShopPickerRoom)
{
    if (variable_instance_exists(id, "APOneDoor") && APOneDoor && !AngelMode)
    {
        AngelMode = true;
        APAngelDrawOnly = true;
    }
}
// Mode / difficulty pickers: their Draw moves Timer, TileSize and Offset after using them, so keep the values
// their buttons are drawn with for ap_draw_end.gml (Daily Challenge tile, locked difficulties).
with (oEndless_ModePicker)
{
    APTimerPre = Timer;
    APTileSizePre = TileSize;
}
with (oEndless_DifficultyPicker)
{
    APOffsetPre = Offset;
}
